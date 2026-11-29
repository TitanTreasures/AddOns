-- Your HoTs' healing still to come, for a fading segment on the health bar after the incoming heal.
-- Forever hides buffs from addons in combat and Blizzard's heal prediction ignores HoTs, so this
-- doesn't read the buff: it remembers what you cast. A press on one of your frames, or the target
-- name in the cast, says who; the successful cast says what (UNIT_SPELLCAST_SUCCEEDED), and the
-- spell says how much and how long. The heal per tick is learned from the buff's own tooltip out of combat
-- ("Heals 8 damage every 3 seconds", your +healing included), else from the spell description.
-- Limits: only your own HoTs, on people in your group; a dispel isn't seen (the segment just ends).
-- A death is (HoTRemaining forgets them).
local _, HK = ...
local issecret = HK.issecret or function() return false end

-- the HoTs we follow, by their English name (HK:Spell gives the player's language)
-- (Wild Growth isn't here: it jumps to several people and the game doesn't say who)
local FOLLOW = { Renew = true, Rejuvenation = true, Regrowth = true, Riptide = true }
local INTERVAL = 3 -- every classic HoT ticks every 3 seconds

local followed -- [localized name] = true
local function followedName(spellID)
  if not spellID or issecret(spellID) then return nil end
  if not followed then
    followed = {}
    for en in pairs(FOLLOW) do followed[HK:Spell(en)] = true end
  end
  local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
  local name = ok and info and info.name
  if name and not issecret(name) and followed[name] then return name end
end

-- what one rank of a HoT does: per tick and how long, learned per spell ID
-- kept per character (HK.cdb.hotTicks), so a reload or a new session starts with your real numbers
local learned = setmetatable({}, { __index = function(_, id) return HK.cdb and HK.cdb.hotTicks and HK.cdb.hotTicks[id] end })
-- spell descriptions load lazily: right after a login or /reload the first ask can come back
-- empty, and a HoT cast in combat then gets no segment. Ask for them early (on entering
-- the world), and again whenever one comes back empty.
local function requestLoad(spellID)
  if spellID and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, spellID) end
end
local function preload()
  for en in pairs(FOLLOW) do
    local ok, info = pcall(C_Spell.GetSpellInfo, HK:Spell(en))
    if ok and info and not issecret(info.spellID) then requestLoad(info.spellID) end
  end
end

-- the numbers in a text, in order. Other languages put them in another order and wrap them in
-- other words ("Alle 3 Sekunden 8 Punkte", "раз в 3 сек."), so only the numbers are read.
-- A thousands separator between digits (1,234 / 1.234 / 1 234) is dropped first, or one number would read as two.
local function noSeparators(text)
  text = text:gsub("(%d)[,%.' ]%f[%d](%d%d%d)%f[%D]", "%1%2")
  return (text:gsub("(%d)\194\160(%d%d%d)%f[%D]", "%1%2"):gsub("(%d)\226\128\175(%d%d%d)%f[%D]", "%1%2"))
end
local function numbersIn(text)
  text = noSeparators(text)
  local list = {}
  for n in text:gmatch("%d+") do list[#list + 1] = tonumber(n) end
  return list
end
HK.HoTNumbersIn = numbersIn -- (for tools/hot_text_test.lua)

local function fromDescription(spellID)
  local ok, desc = pcall(C_Spell.GetSpellDescription, spellID)
  if not ok or not desc or issecret(desc) then return nil end
  if desc == "" then requestLoad(spellID) return nil end
  -- (1,085 is one number: read with its comma, only the 085 after it was taken)
  desc = noSeparators(desc)
  -- "Heals the target for 32 over 12 sec." (Rejuvenation), "Heals the target of 45 damage over
  -- 15 sec." (Renew), Regrowth: "... and another 98 over 21 sec.": the number before "over"
  local total, secs = desc:match("(%d+)%D-over (%d+) sec")
  total, secs = tonumber(total), tonumber(secs)
  -- other languages: a description with exactly two numbers is a total and a duration, the
  -- duration the smaller one (a HoT always heals more than its seconds). Regrowth's four numbers
  -- (its direct heal first) stay unread there: its buff teaches the numbers after the first cast
  if not (total and secs) then
    local n = numbersIn(desc)
    if #n == 2 then total, secs = math.max(n[1], n[2]), math.min(n[1], n[2]) end
  end
  if not (total and secs) or secs < INTERVAL or secs % INTERVAL ~= 0 then return nil end
  -- (no +healing added: Forever's descriptions already include it)
  return { tick = total / (secs / INTERVAL), duration = secs }
end

-- out of combat, the buff on the target tells the real numbers: learn them for this rank
local function learnFromBuff(unit, spellID)
  if InCombatLockdown() then return end
  local ok, list = pcall(C_UnitAuras.GetUnitAuras, unit, "HELPFUL|PLAYER", 40)
  for _, a in ipairs(ok and type(list) == "table" and list or {}) do
    if a.spellId == spellID and a.auraInstanceID then
      local okT, tip = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, unit, a.auraInstanceID)
      for _, l in ipairs(okT and tip and tip.lines or {}) do
        local text = l.leftText
        -- "Heals 8 damage every 3 seconds." / "Alle 3 Sekunden 8 Punkte Heilung.": a line with two
        -- numbers, one of them the 3-second interval, the other the heal per tick (any order)
        local tick, every
        if text and not issecret(text) then
          local n = numbersIn(text)
          if #n == 2 then
            if n[2] == INTERVAL then tick, every = n[1], n[2] else tick, every = n[2], n[1] end
          end
        end
        if tick and every == INTERVAL then
          local d = a.duration
          local info = { tick = tick, duration = (d and not issecret(d) and d > 0) and d
            or (learned[spellID] and learned[spellID].duration) or 12 }
          if HK.cdb then HK.cdb.hotTicks = HK.cdb.hotTicks or {} HK.cdb.hotTicks[spellID] = info end
          return
        end
      end
      return
    end
  end
end

-- who a HoT goes to. A press on one of your frames says it directly (PreClick). Cast any other way
-- (action bar, macro, self-cast), the "spell sent" event names the target; that name is readable
-- even in combat, and matched to a unit through the group's names, learned out of
-- combat when the group changes. Forever's names can carry more than the first name, so the first
-- word matches too.
local byName = {}
local nameOf = {} -- [unit] = full name, the other way round
local function addName(unit)
  local ok, name = pcall(UnitName, unit)
  if not ok or not name or issecret(name) then return end
  byName[name] = byName[name] or unit
  nameOf[unit] = nameOf[unit] or name
  local first = name:match("^(%S+)")
  if first then byName[first] = byName[first] or unit end
end
local function learnNames()
  if InCombatLockdown() then return end
  wipe(byName)
  wipe(nameOf)
  addName("player")
  addName("pet") -- pets have frames too (a cast on one by name, from the action bar)
  if IsInRaid() then
    for i = 1, 40 do
      if UnitExists("raid" .. i) then addName("raid" .. i) end
      if UnitExists("raidpet" .. i) then addName("raidpet" .. i) end
    end
  else
    for i = 1, 4 do
      if UnitExists("party" .. i) then addName("party" .. i) end
      if UnitExists("partypet" .. i) then addName("partypet" .. i) end
    end
  end
end
local function unitFor(target)
  if target == nil then return "player" end -- no target: the game casts it on you
  if issecret(target) then return nil end
  return byName[target] or byName[target:match("^(%S+)") or ""] or byName[(target:match("^([^-]+)") or "")]
end

-- running HoTs: [unit] = { [name] = { start, duration, tick } }, and who that unit was when cast
local running = {}
local enteredAt = 0 -- when the last loading screen ended (gear signals during loading are ignored)
local owner = {} -- [unit] = the person's name

-- the group changed: party1 may now be someone else, so move each person's HoTs to their new unit
-- (not wiped: in dungeons the game says "group changed" for much more than people joining or
-- leaving). Names can't be read in combat: a change
-- there is caught up when combat ends.
local function remap()
  if InCombatLockdown() then return end
  local old, oldOwner = running, owner
  running, owner = {}, {}
  for unit, list in pairs(old) do
    local who = oldOwner[unit]
    local now = who and (byName[who] or byName[who:match("^(%S+)") or ""])
    if not now and unit == "player" then now = "player" end
    if now then
      running[now] = list
      owner[now] = who
    end
  end
end
local pressed -- { unit, time } of the last press on one of your frames
local sent -- { unit, time } of the last followed HoT sent, by any means

function HK:WatchHoTPress(b)
  if b.hotHooked or b.fake then return end
  b.hotHooked = true
  b:HookScript("PreClick", function(self)
    if not self.rezMode and HK:IsReallyDead(self.unit) then return end -- (casts nothing on a dead player)
    pressed = { unit = self.unit, t = GetTime() }
  end)
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function(_, event, _, a2, a3, a4)
  if event == "PLAYER_EQUIPMENT_CHANGED" then
    -- new gear may change your +healing: forget the learned ticks; the description (which follows
    -- your +healing) stands in until the next out-of-combat cast learns them again. Not during a
    -- loading screen: the game may report your gear then, which would forget them on every /reload
    if GetTime() - enteredAt < 5 then return end
    if HK.cdb then HK.cdb.hotTicks = nil end
    return
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_REGEN_ENABLED" then
    learnNames() -- (a group change during combat is caught up when it ends)
    remap()
    return
  elseif event == "PLAYER_ENTERING_WORLD" then
    enteredAt = GetTime()
    learnNames()
    preload()
    return
  elseif event == "UNIT_SPELLCAST_SENT" then
    -- (unit, target, castGUID, spellID): a press on a frame a moment ago wins, else the target name
    if not followedName(a4) then return end
    local unit = pressed and GetTime() - pressed.t < 0.5 and pressed.unit or unitFor(a2)
    pressed = nil
    sent = unit and { unit = unit, t = GetTime() } or nil
    return
  end
  -- UNIT_SPELLCAST_SUCCEEDED (unit, castGUID, spellID): the HoT is on; a send within 4 s
  -- (a 2 s Regrowth cast plus lag)
  local spellID = a3
  if not sent or GetTime() - sent.t > 4 then return end
  local name = followedName(spellID)
  if not name then return end
  local unit = sent.unit
  sent = nil
  local info = learned[spellID] or fromDescription(spellID)
  if not info then
    -- nothing to go on yet: learn from the buff (out of combat), so the next cast works
    C_Timer.After(0.3, function() learnFromBuff(unit, spellID) end)
    return
  end
  running[unit] = running[unit] or {}
  owner[unit] = nameOf[unit] or owner[unit]
  running[unit][name] = { start = GetTime(), duration = info.duration, tick = info.tick }
  -- learn the exact numbers from the buff once it's on (out of combat only)
  C_Timer.After(0.3, function() learnFromBuff(unit, spellID) end)
end)

-- the HoTs recorded for this frame's unit: under its own token, or under another token for the same
-- person (your own frame in a raid is "raid5" while a self-cast is recorded as "player")
local function listFor(unit)
  if running[unit] then return running[unit] end
  for key, list in pairs(running) do
    local ok, same = pcall(UnitIsUnit, unit, key)
    if ok and not issecret(same) and same then return list end
  end
end

-- is any of your HoTs still running on anyone? (the frames redraw the HoT segment only while one is)
function HK:HoTsRunning()
  local now = GetTime()
  for _, list in pairs(running) do
    for _, h in pairs(list) do
      if h.start + h.duration > now then return true end
    end
  end
  return false
end

-- healing still to come from your HoTs on this unit (a plain number, 0 when none)
function HK:HoTRemaining(unit)
  local list = listFor(unit)
  if not list then return 0 end
  -- a death ends every HoT: forget them (or they keep showing on a dead player, and come back after
  -- the rez)
  if HK:IsReallyDead(unit) then wipe(list) return 0 end
  local now, total = GetTime(), 0
  for name, h in pairs(list) do
    local left = h.start + h.duration - now
    if left <= 0 then
      list[name] = nil
    else
      -- ticks still to land: one every 3 s, the last one at the very end
      total = total + h.tick * math.ceil(left / INTERVAL - 0.001)
    end
  end
  return total
end
