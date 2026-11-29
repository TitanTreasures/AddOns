-- Your healing on the HealKit tab: heals cast from HealKit frames, debuffs removed, players buffed by
-- Quick Buff, resurrections and bosses killed while healing (the last two counted, not shown), per character. A press on a frame tags the cast sent right after
-- it; the cast counts once it lands. A boss counts when the fight ends in a kill and you cast at
-- least one tagged heal during it.
local _, HK = ...
local issecret = HK.issecret or function() return false end

local pressedAt = 0
local tagged = {}          -- castGUID -> true while a cast started from a frame is on its way
local blindAt              -- (when the cast id can't be read: the time of the one tagged cast on its way)
local healedThisFight = false
local resNames

local function ledger()
  local c = HK.cdb
  if not c then return nil end
  c.ledger = c.ledger or { since = time(), heals = 0, res = 0, bosses = 0 }
  return c.ledger
end
HK.Ledger = ledger

-- Quick Buff calls this when a buff lands, with the number of players it covered
function HK:LedgerBuffed(n)
  local l = ledger()
  if not l or not n or n < 1 then return end
  l.buffs = (l.buffs or 0) + n
  if HK.AboutLedgerChanged then HK.AboutLedgerChanged() end
end

function HK:LedgerWatch(b)
  if b.ledgerHooked or b.fake then return end
  b.ledgerHooked = true
  b:HookScript("PreClick", function(self, button)
    if self.isTarget then return end
    if not self.rezMode and HK:IsReallyDead(self.unit) then return end -- (a dead player's spell click casts nothing)
    -- only a press that casts: a Target or Menu click, or an empty slot, tags nothing
    local kind = SecureButton_GetModifiedAttribute and SecureButton_GetModifiedAttribute(self, "type", button)
    if kind == "spell" or kind == "macro" then pressedAt = GetTime() end
  end)
end

local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return (GetSpellInfo(id))
end

-- the resurrection spells of every healing class, by name so every rank counts
local function isRes(id)
  if not resNames then
    resNames = {}
    -- (Resurrection, Redemption, Ancestral Spirit, Rebirth, and the druid's Revive)
    for _, base in ipairs({ 2006, 7328, 2008, 20484, 1237949 }) do
      local n = spellName(base)
      if n then resNames[n] = true end
    end
  end
  local n = spellName(id)
  return n and resNames[n] or false
end

-- the dispels of every healing class, by name so every rank counts: Dispel Magic, Cure and Abolish
-- Disease, Cure and Abolish Poison (priest, druid, shaman), Purify, Cleanse, Remove Curse and the
-- mage's Remove Lesser Curse
local dispelNames
local function isDispel(id)
  if not dispelNames then
    dispelNames = {}
    for _, base in ipairs({ 527, 528, 552, 8946, 2893, 526, 2870, 1152, 4987, 2782, 475 }) do
      local n = spellName(base)
      if n then dispelNames[n] = true end
    end
  end
  local n = spellName(id)
  return n and dispelNames[n] or false
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
events:RegisterEvent("ENCOUNTER_START")
events:RegisterEvent("ENCOUNTER_END")
events:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
  if event == "UNIT_SPELLCAST_SENT" then
    -- (unit, target, castGUID, spellID): sent within half a second of a press on a frame
    if GetTime() - pressedAt < 0.5 and a3 then
      if issecret(a3) then blindAt = GetTime() else tagged[a3] = true end
    end
    pressedAt = 0
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- (unit, castGUID, spellID)
    if not a2 then return end
    if issecret(a2) then
      -- (cast ids hidden: the first cast to land after a tagged one is it)
      if not blindAt or GetTime() - blindAt > 10 then return end
      blindAt = nil
    elseif tagged[a2] then
      tagged[a2] = nil
    else
      return
    end
    local l = ledger()
    if not l then return end
    if a3 and not issecret(a3) and isRes(a3) then l.res = l.res + 1
    elseif a3 and not issecret(a3) and isDispel(a3) then l.dispels = (l.dispels or 0) + 1
    else l.heals = l.heals + 1 end
    healedThisFight = true
    if HK.AboutLedgerChanged then HK.AboutLedgerChanged() end
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
    if a2 and not issecret(a2) then tagged[a2] = nil else blindAt = nil end
  elseif event == "ENCOUNTER_START" then
    healedThisFight = false
  elseif event == "ENCOUNTER_END" then
    -- (encounterID, name, difficultyID, groupSize, success)
    if a5 == 1 and healedThisFight then
      local l = ledger()
      if l then l.bosses = l.bosses + 1 end
      if HK.AboutLedgerChanged then HK.AboutLedgerChanged() end
    end
    healedThisFight = false
  end
end)
