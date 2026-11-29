-- Turns the saved click slots into secure button attributes. The game then does the casting.
-- A spell binding is either a fixed rank ({ id = spellID }, for downranking) or the highest rank
-- you know ({ name = "Lesser Heal" }): casting by name always uses your best rank, so it
-- upgrades by itself when you learn a new one.
local _, HK = ...
local L = HK.L

-- (assist: the game's own secure action, AssistUnit on the frame's player: you target what they target)
local KIND_TO_TYPE = { spell = "spell", target = "target", menu = "togglemenu", assist = "assist", macro = "macro" }
local MOUSE_NAMES = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }

-- out of combat, every spell click on a dead player resurrects them instead.
-- Druids use Revive (Forever's out-of-combat rez), never Rebirth: a long-cooldown battle rez is
-- not something to fire by accident.
local REZ = { PRIEST = "Resurrection", PALADIN = "Redemption", SHAMAN = "Ancestral Spirit", DRUID = "Revive" }
function HK:RezSpell()
  local name = HK:Spell(REZ[select(2, UnitClass("player")) or ""])
  local info = name and C_Spell.GetSpellInfo(name)
  return info and info.name or nil
end

-- (each frame remembers the click settings it already has and only rewrites the ones that
-- change: rewriting all of them on every frame (party, raid, pets,
-- target) freezes the game for 100-240 ms on each slot change. Only this function sets them, so the
-- memory can't go stale; a frame starts with none, and nil means "not set" both ways)
local function setA(b, key, value)
  local known = b.hkAttr
  if not known then known = {} b.hkAttr = known end
  if known[key] == value then return end
  b:SetAttribute(key, value)
  known[key] = value
end

-- What every slot does, worked out once for all the frames (worked out per frame, for each of the
-- 80-odd frames, a slot change takes about 90 ms). Only macros
-- differ per frame (they name the frame's player), so the plan keeps their names and each frame
-- fills them in. Attribute names are built here once too.
function HK:ClickPlan()
  local plan = { entries = {} }
  -- held Command gives the "meta-" attributes; with no match the game falls back to Shift/Ctrl/Alt.
  -- Cmd combos in use go first, most keys first ("SHIFT-META:shift-meta" gives "shift-meta-"), so
  -- Shift + Cmd isn't read as Cmd alone
  if self.META then
    local clauses = {}
    for size = 4, 2, -1 do
      for _, m in ipairs(self.MODS) do
        if m.clause and m.size == size and self:ModShown(m.prefix) then
          clauses[#clauses + 1] = m.clause .. ":" .. m.prefix:sub(1, -2)
        end
      end
    end
    clauses[#clauses + 1] = "META:meta"
    plan.modifiers = table.concat(clauses, ",")
  end
  local binds = self.cdb.binds
  local inputs = self:Inputs()
  local usedButtons = {} -- (mouse buttons with something on them, for passThrough below)
  for _, m in ipairs(self.MODS) do
    for _, inp in ipairs(inputs) do
      local key = m.prefix .. inp.n
      local e = {}
      local v = self:IsActive(m.prefix, inp) and binds[key] or nil
      e.isSpell = v and v.kind == "spell" or false
      e.spell = e.isSpell and (v.id or v.name) or nil
      -- each frame may cast a lower rank, the best one its player's level can hold: below your best rank
      -- for a highest-rank spell, below the set rank for a set one (never above it)
      e.rankName = e.isSpell and not v.id and v.name or nil
      e.rankID = e.isSpell and v.id or nil
      -- a highest-rank click casts your best rank by its spell ID from your own spellbook: by name, the
      -- game can match another spell with the same name (a mind-controlled mob's Renew) until relog
      e.bestID = e.rankName and self:BestRankID(e.rankName) or nil
      if e.rankName or e.rankID then plan.ranked = true end
      e.typ = v and KIND_TO_TYPE[v.kind] or nil
      e.macro = v and v.kind == "macro" and v.name or nil
      -- On an enemy: the game's own secure template swaps the button for its "harmbutton"
      -- when you can attack the frame's unit (SecureTemplates.lua, GetConvertedButtonUnitAndActionType),
      -- so the same click casts the slot's enemy spell there, in combat too, nothing to change
      -- mid-fight. A slot with nothing for enemies does nothing on one (never a heal sent at an
      -- enemy, which the game can turn into a heal on you); Select, Menu and Assist keep their job.
      -- Every slot in use gets the swap, so no friendly spell is ever cast at an enemy.
      local ev = self:EnemyBinding(key, m.prefix, inp)
      e.etyp = ev and KIND_TO_TYPE[ev.kind] or nil
      e.espell = ev and ev.kind == "spell" and (ev.id or self:BestRankID(ev.name) or ev.name) or nil
      e.emacro = ev and ev.kind == "macro" and ev.name or nil
      e.used = (v ~= nil) or (ev ~= nil)
      -- which frames a hover chord is taken on: "help" (friends only), "harm" (enemies only) or "all".
      -- A key with only a heal stays the action bar's key over an enemy (the same key can be a damage
      -- spell on your bars), and an Enemies-only key stays free over your group
      e.side = (v and ev) and "all" or v and "help" or "harm"
      local plain = m.prefix:gsub("%-", "")
      if inp.hover then
        -- a hover input's press arrives as a virtual button, one per modifier ("hkkE",
        -- "hkkEshift"...), read through "*" attributes ("*type-hkkEshift"). The template's own
        -- modifier detection gets Shift and Option wrong on key-binding clicks (Cmd works), so
        -- each chord carries its modifier in the button name instead.
        local vbutton = inp.button .. plain
        e.hover, e.vbutton, e.chord = true, vbutton, m.chord .. inp.key
        e.typeKey, e.spellKey, e.macroKey = "*type-" .. vbutton, "*spell-" .. vbutton, "*macrotext-" .. vbutton
        -- (a virtual button's name is read with a "-" before it: "*harmbutton-hkkEshift")
        e.harmKey, e.hb = "*harmbutton-" .. vbutton, "hkh" .. vbutton
      else
        -- a mouse button reads "shift-type2"; on an enemy, "shift-harmbutton2" swaps Shift + Right
        -- for "hkhshift2", read through "*" attributes like the hover keys ("*type-hkhshift2")
        e.typeKey, e.spellKey, e.macroKey = m.prefix .. "type" .. inp.n, m.prefix .. "spell" .. inp.n, m.prefix .. "macrotext" .. inp.n
        e.harmKey, e.hb = m.prefix .. "harmbutton" .. inp.n, "hkh" .. plain .. inp.n
        -- (binding middle, 4 and 5 to a do-nothing click while the cursor is on a frame does not
        -- stop the game's ping: a ping on a mouse button can't be stopped this way)
      end
      e.htypeKey, e.hspellKey, e.hmacroKey = "*type-" .. e.hb, "*spell-" .. e.hb, "*macrotext-" .. e.hb
      -- on a dead player DEAD_CLICK renames the press "hkd" + its button ("hkdLeftButton",
      -- "hkdhkkEshift"), read with a "-" before it like any named button: "shift-type-hkdLeftButton"
      local dname = "-hkd" .. (inp.hover and e.vbutton or MOUSE_NAMES[inp.n])
      local dpre = inp.hover and "*" or m.prefix
      e.dtypeKey, e.dspellKey, e.dmacroKey = dpre .. "type" .. dname, dpre .. "spell" .. dname, dpre .. "macrotext" .. dname
      plan.entries[#plan.entries + 1] = e
      if e.used and not inp.hover then usedButtons[inp.n] = true end
    end
  end
  -- Mouse 4 and 5 with nothing on them, with any key, on friends or enemies: the frames let those
  -- presses through, so the game's own binds and other addons' still get them over the frames
  plan.passThrough = {}
  if not usedButtons[4] then plan.passThrough[#plan.passThrough + 1] = "Button4" end
  if not usedButtons[5] then plan.passThrough[#plan.passThrough + 1] = "Button5" end
  plan.passKey = table.concat(plan.passThrough, ",")
  return plan
end

function HK:ApplyToCell(b, rez, plan)
  plan = plan or self:ClickPlan()
  if plan.modifiers then setA(b, "modifiers", plan.modifiers) end
  local hovers = 0
  for _, e in ipairs(plan.entries) do
    local typ, spell = e.typ, e.spell
    local text = e.macro and self:MacroText(e.macro, b.unit) or nil
    if e.macro and not text then typ = nil end -- (deleted: does nothing)
    -- a dead player: spells and macros resurrect, Select and Menu keep their job; offline or out of
    -- sight: spells and macros do nothing
    if (rez == HK.OFFLINE or rez == HK.AWAY) and (spell or text) then typ, spell, text = nil, nil, nil
    elseif rez and (spell or text) then typ, spell, text = "spell", rez, nil end
    if e.rankName and spell == e.rankName then spell = self:ClickRank(e.bestID or e.rankName, b) or e.bestID or spell
    elseif e.rankID and spell == e.rankID then spell = self:ClickRank(e.rankID, b) or spell end
    local etyp = e.etyp
    local etext = e.emacro and self:MacroText(e.emacro, b.unit) or nil
    if e.emacro and not etext then etyp = nil end
    local used = e.used
    setA(b, e.typeKey, typ)
    setA(b, e.spellKey, spell)
    setA(b, e.macroKey, text)
    setA(b, e.harmKey, used and e.hb or nil)
    setA(b, e.htypeKey, used and etyp or nil)
    setA(b, e.hspellKey, used and e.espell or nil)
    setA(b, e.hmacroKey, used and etext or nil)
    -- the same click on a player who died during a fight (DEAD_CLICK): a spell on a dead player
    -- would land on you (the game's Self Cast Auto), so only resurrections stay; Select, Menu,
    -- Assist and macros keep their job
    local dtyp, dspell = typ, spell
    if typ == "spell" and not (HK.IsRezSpell and HK.IsRezSpell(spell)) then dtyp, dspell = nil, nil end
    setA(b, e.dtypeKey, dtyp)
    setA(b, e.dspellKey, dspell)
    setA(b, e.dmacroKey, dtyp == "macro" and text or nil)
    -- the chords to bind while the cursor is on this frame: only the ones with something on
    -- them, so other keys keep their normal job even over the frames
    if e.hover and used then
      hovers = hovers + 1
      setA(b, "hk-key" .. hovers, e.chord)
      setA(b, "hk-button" .. hovers, e.vbutton)
      setA(b, "hk-side" .. hovers, e.side)
    end
  end
  setA(b, "hk-hovers", hovers)
  -- (out of combat only, like every change to the frames; the plan is the same for every frame)
  if plan.passKey and b.hkPassKey ~= plan.passKey and b.SetPassThroughButtons and not InCombatLockdown() then
    if pcall(b.SetPassThroughButtons, b, unpack(plan.passThrough)) then b.hkPassKey = plan.passKey end
  end
  -- (a frame already switched to resurrect, offline or out of sight: DEAD_CLICK leaves its clicks alone)
  setA(b, "hk-rez", rez and 1 or nil)
  HK:MarkHunter(b)
  b.rezMode = rez
  b.hkRankLevel = plan.ranked and self:UnitLevelOrNil(b.unit) or nil
end

-- a unit's level, or nil when there's no one, it's hidden or the game doesn't know it
function HK:UnitLevelOrNil(u)
  if not u then return nil end
  local exists = UnitExists(u)
  if HK.issecret(exists) or not exists then return nil end
  local lvl = UnitLevel(u)
  if HK.issecret(lvl) or not lvl or lvl <= 0 then return nil end
  return lvl
end

-- the spell a click casts on this frame: the ID of a lower rank when the player's level can't hold the
-- click's rank (your best one for a spell name, the set one for a spell ID), else nil (the click as set).
-- The ranks offered are the ones under it, so a set rank never goes up.
function HK:ClickRank(spell, b)
  if b.fake or not self.RankFor then return nil end
  local best = spell
  if type(spell) ~= "number" then
    local info = C_Spell.GetSpellInfo(spell)
    best = info and info.spellID
  end
  if not best or HK.issecret(best) then return nil end
  -- (the click's rank fits: left as set)
  local tl = self:UnitLevelOrNil(b.unit)
  local need = C_Spell.GetSpellLevelLearned and C_Spell.GetSpellLevelLearned(best)
  if not tl or not need or HK.issecret(need) or need <= 0 or tl >= need - 10 then return nil end
  local id = self:RankFor(best, b.unit)
  if id and id ~= best then return id end
  return nil
end

-- a hunter's Feign Death can read as dead: their frames keep their clicks as they are (DEAD_CLICK),
-- so a heal on a feigning hunter still lands. Set out of combat, when the frame's player can change
function HK:MarkHunter(b)
  if InCombatLockdown() or b.fake then return end
  local _, cls = UnitClass(b.unit)
  setA(b, "hk-nodead", (not HK.issecret(cls) and cls == "HUNTER") and 1 or nil)
end

-- out of combat, a frame whose player's level changed (someone else in that spot, a level up, a new
-- target) gets its clicks again so its ranks fit; in a fight the clicks stay as they are
local rankWatch = CreateFrame("Frame")
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_LEVEL", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED",
  "SPELLS_CHANGED" }) do
  rankWatch:RegisterEvent(ev)
end
local function refitRanks(all)
  if InCombatLockdown() or not HK.cells or not HK.cdb then return end
  local plan
  for _, b in ipairs(HK.cells) do
    if not b.fake and (all or b.hkRankLevel ~= HK:UnitLevelOrNil(b.unit)) then
      plan = plan or HK:ClickPlan()
      if not plan.ranked then return end
      HK:ApplyToCell(b, b.rezMode, plan)
    end
  end
end
-- (a spell learned or ranked up: every frame, a moment later, once the known ranks are read again;
-- during a fight, every frame once it ends)
local spellsChanged = false
rankWatch:SetScript("OnEvent", function(_, event)
  if event == "SPELLS_CHANGED" then
    spellsChanged = true
    if HK.bestRanks then wipe(HK.bestRanks) end
    C_Timer.After(0.2, function()
      if InCombatLockdown() then return end
      spellsChanged = false
      refitRanks(true)
    end)
  elseif event == "PLAYER_REGEN_ENABLED" and spellsChanged then
    spellsChanged = false
    refitRanks(true)
  else
    refitRanks(false)
  end
  if not InCombatLockdown() and HK.cells then
    for _, b in ipairs(HK.cells) do HK:MarkHunter(b) end
  end
end)

-- Hover casting: entering a frame binds its hover keys to "click this
-- frame with virtual button X"; leaving (or the frame hiding) gives the keys back. These are
-- secure snippets, so they keep working in combat; the list comes from the attributes above.
-- (only the chords for the side the frame's player is on, friend or enemy, see "hk-side";
-- PlayerCanAttack is the restricted environment's UnitCanAttack)
-- The game runs these only when the mouse itself moved: a frame that slides out from under a still
-- cursor (something opening over it) gets no leave, and keeps its keys. So entering a frame first
-- takes the keys off the last frame that had them (HOVER_HELD, shared by every frame through the
-- header's environment): only one frame ever holds them. hk-bound / hk-harm say what the last enter
-- did (read by the Debug recorder)
local HOVER_ENTER = [[
  if HOVER_HELD and HOVER_HELD ~= self then
    HOVER_HELD:ClearBindings()
    HOVER_HELD:SetAttribute("hk-bound", 0)
  end
  HOVER_HELD = self
  local n = self:GetAttribute("hk-hovers") or 0
  local unit = self:GetAttribute("unit")
  local harm = (unit and PlayerCanAttack(unit)) and true or false
  local bound = 0
  for i = 1, n do
    local side = self:GetAttribute("hk-side" .. i)
    if side ~= "help" and side ~= "harm" or (side == "harm") == harm then
      self:SetBindingClick(true, self:GetAttribute("hk-key" .. i), self, self:GetAttribute("hk-button" .. i))
      bound = bound + 1
    end
  end
  self:SetAttribute("hk-bound", bound)
  self:SetAttribute("hk-harm", harm)
]]
local HOVER_LEAVE = [[ self:ClearBindings() self:SetAttribute("hk-bound", 0) ]]
-- the first time a hover input is turned on: one line about what happens to that key
function HK:HoverHint(what)
  if self.db.hoverHintShown then return end
  self.db.hoverHintShown = true
  self:Print(L["%s keeps its normal job everywhere, except while your cursor is on one of your frames."]
    :format(what))
end

-- A frame that ends up under a cursor that isn't moving (the cursor moved onto something that then
-- went away, or the frames shifted under it) gets an enter from the game, but not the secure one
-- above: its keys stay off until the mouse moves. Two catch-ups:
-- - out of combat, HealKit runs the same enter itself (allowed outside a fight)
-- - in a fight, a state driver on the game's mouseover (words, not 1 and 0: a state that reads as a
--   number arrives as one): each time the cursor goes on or off a unit, or from a friend to an enemy,
--   the frame under the cursor (if one of HealKit's) gets the enter. HOVER_ENTER is safe to run twice
-- (the same check both ways: the keys go on the HealKit frame under the cursor, and come off the
-- frame that had them once the cursor isn't over it: keys put on here don't get the game's own
-- leave. In a fight a window opened over that frame doesn't count as leaving it)
local HOVER_RECHECK = [[
  local held = HOVER_HELD
  if newstate ~= "off" then
    local body = self:GetAttribute("hk-enter")
    -- (the frame that has the keys first: where frames overlap, the loop could pick the other one)
    if held and held:IsVisible() and held:IsUnderMouse(true) then
      control:RunFor(held, body)
      self:SetAttribute("hk-recheck", "kept")
      return
    end
    for i = 1, self:GetAttribute("hk-cells") or 0 do
      local c = self:GetFrameRef("hkc" .. i)
      if c and c:IsVisible() and c:IsUnderMouse(true) then
        control:RunFor(c, body)
        self:SetAttribute("hk-recheck", "on #" .. i)
        return
      end
    end
  end
  if held and not held:IsUnderMouse(true) then
    held:ClearBindings()
    held:SetAttribute("hk-bound", 0)
    HOVER_HELD = nil
    self:SetAttribute("hk-recheck", "off")
  else
    self:SetAttribute("hk-recheck", "none")
  end
]]
local HOVER_CATCH_UP = [[ control:RunFor(self:GetFrameRef("hkcur"), self:GetAttribute("hk-enter")) ]]
local HOVER_CATCH_LEAVE = [[
  local c = self:GetFrameRef("hkcur")
  if c then
    c:ClearBindings()
    c:SetAttribute("hk-bound", 0)
    if HOVER_HELD == c then HOVER_HELD = nil end
  end
]]
-- a click (or hover key) on a player who is dead right now, in a fight too: the press becomes its
-- "hkd" version (ApplyToCell), where only resurrections, Select, Menu, Assist and macros do anything.
-- In a fight the frames keep their normal clicks (see rezReset), and a spell sent at a dead player
-- lands on you with the game's Self Cast on Auto. A frame already on resurrect, offline or out of
-- sight (hk-rez), a hunter's frame (hk-nodead, Feign Death) and an enemy keep their clicks as they are.
local DEAD_CLICK = [[
  if self:GetAttribute("hk-rez") or self:GetAttribute("hk-nodead") then return end
  local u = self:GetAttribute("unit")
  if u and SecureCmdOptionParse("[@" .. u .. ",dead,noharm] d") == "d" then return "hkd" .. button end
]]
local hoverHeader
function HK:EnableHover(b)
  if not hoverHeader then
    hoverHeader = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    hoverHeader:SetAttribute("hk-enter", HOVER_ENTER)
    hoverHeader:SetAttribute("hk-cells", 0)
    hoverHeader:SetAttribute("_onstate-hkmo", HOVER_RECHECK)
    RegisterStateDriver(hoverHeader, "hkmo", "[@mouseover,help] help; [@mouseover,harm] harm; [@mouseover,exists] other; off")
    HK.hoverHeader = hoverHeader -- (the Debug recorder logs what it does)
  end
  local n = (hoverHeader:GetAttribute("hk-cells") or 0) + 1
  hoverHeader:SetFrameRef("hkc" .. n, b)
  hoverHeader:SetAttribute("hk-cells", n)
  hoverHeader:WrapScript(b, "OnEnter", HOVER_ENTER)
  hoverHeader:WrapScript(b, "OnLeave", HOVER_LEAVE)
  hoverHeader:WrapScript(b, "OnHide", HOVER_LEAVE)
  hoverHeader:WrapScript(b, "OnClick", DEAD_CLICK)
  b:HookScript("OnEnter", function(self, motion)
    if motion or InCombatLockdown() then return end
    hoverHeader:SetFrameRef("hkcur", self)
    hoverHeader:Execute(HOVER_CATCH_UP)
  end)
  -- (out of combat the game itself says what's under the cursor: a window opened over the frame
  -- takes it, though the frame's area still holds the cursor)
  b:HookScript("OnLeave", function(self)
    if InCombatLockdown() then return end
    local foci = GetMouseFoci and GetMouseFoci()
    local f = foci and foci[1]
    while f do
      if f == self then return end
      f = f.GetParent and f:GetParent()
    end
    hoverHeader:SetFrameRef("hkcur", self)
    hoverHeader:Execute(HOVER_CATCH_LEAVE)
  end)
end

-- called by the frame update: switch a frame between its normal clicks and "resurrect" when its
-- player dies or comes back (out of combat only; attributes are locked in combat). Offline: spells
-- and macros do nothing (the game sends a heal on an offline player to your target instead);
-- it lasts through a fight, since a click going to someone else is worse than one doing nothing.
-- Away: online but out of sight (another instance, or beyond about 100 yards): the game can't target
-- them and a heal goes to you instead, so spells and macros do nothing too, until the next fight starts
HK.OFFLINE = {}
HK.AWAY = {}
function HK:SetRezMode(b, dead, offline, away)
  if InCombatLockdown() or b.fake then return end
  local rez = offline and HK.OFFLINE or dead and self:RezSpell() or away and HK.AWAY or nil
  if rez ~= b.rezMode then self:ApplyToCell(b, rez) end
end

function HK:ApplyBindings()
  return self:Safe("bindings", function()
    -- (a dead player keeps "resurrect": a macro edit doesn't switch them back before their next update)
    local plan = self:ClickPlan() -- (once for every frame)
    for _, b in ipairs(self.cells) do self:ApplyToCell(b, b.rezMode, plan) end
  end)
end

-- a frame's unit is no one right now (a hidden value counts as someone: Offline stays)
function HK:NoOneThere(u)
  local exists = UnitExists(u)
  return not HK.issecret(exists) and not exists
end

-- combat about to start (still unlocked): every frame back to its normal clicks
local rezReset = CreateFrame("Frame")
rezReset:RegisterEvent("PLAYER_REGEN_DISABLED")
rezReset:SetScript("OnEvent", function()
  if InCombatLockdown() then return end
  for _, b in ipairs(HK.cells or {}) do
    -- (the target frame always, and frames for no one: whoever you target, or whoever joins,
    -- during the fight gets your clicks)
    if b.rezMode and (b.rezMode ~= HK.OFFLINE or b.isTarget or HK:NoOneThere(b.unit)) then HK:ApplyToCell(b) end
  end
end)

-- Enemies: what a slot does on an enemy. Its own enemy spell (cdb.harmBinds, the Healing
-- tab's Enemies side), else Target, Menu or Assist from the friendly side, which work on anyone;
-- else nothing. Hidden rows and columns do nothing, like on friends.
local ANYONE = { target = true, menu = true, assist = true }
function HK:EnemyBinding(key, prefix, inp)
  if not self:IsActive(prefix, inp) then return nil end
  -- the enemy grid alone, an empty slot does nothing (it starts with copies of your Select, Menu
  -- and Assist, SeedEnemyBinds, so they move and clear like any slot). Always the enemy grid: it's
  -- what your clicks do on any enemy frame, your target or a mind-controlled group member, never
  -- switched off by another setting
  return self.cdb.harmBinds and self.cdb.harmBinds[key] or nil
end

-- once per character: the enemy grid starts with the Healing tab's Select, Menu and Assist
function HK:SeedEnemyBinds()
  local cdb = self.cdb
  if not cdb or cdb.harmSeeded then return end
  cdb.harmBinds = cdb.harmBinds or {}
  for key, v in pairs(cdb.binds or {}) do
    if v and ANYONE[v.kind] and not cdb.harmBinds[key] then cdb.harmBinds[key] = { kind = v.kind } end
  end
  cdb.harmSeeded = true
end

-- a unit you can attack (an enemy, a neutral monster, a mind-controlled player). UnitCanAttack is
-- never a hidden value on Forever (no secret tag in the game's API docs), checked anyway.
function HK:IsEnemy(u)
  if not u then return false end
  local ok, can = pcall(UnitCanAttack, "player", u)
  return ok and not HK.issecret(can) and can == true
end

-- name, rank text and icon for whatever sits in a slot
function HK:Describe(v)
  if not v then return nil end
  if v.kind == "target" then
    -- the icons of the game's own click-casting window (Blizzard_ClickBindingUI), by file ID
    -- "Select", with the game's own mouse pointer: the
    -- gauntlet you click with. Menu: the inspect cursor, same family
    return L["Select"], "", "Interface\\Cursor\\Point"
  elseif v.kind == "menu" then
    return L["Menu"], "", "Interface\\Cursor\\Inspect"
  elseif v.kind == "assist" then
    -- crossed swords (Dual Wield's icon, 132147): fight alongside them. (not Hunter's Mark:
    -- it's the same picture as Target's, 132212)
    return L["Assist"], "", 132147
  elseif v.kind == "macro" then
    -- (a slot's second line holds a word or two; the tooltip explains)
    if not HK:MacroInfo(v.name) then return v.name, L["Missing"], 134400 end
    return v.name, L["Macro"], self:MacroIcon(v.name)
  elseif v.showcase then
    -- a made-up slot for the screenshots: any spell, known or not, by its ID
    local info = C_Spell.GetSpellInfo(self.SPELL_IDS[v.name])
    return self:Spell(v.name), v.sub or L["Highest rank"], info and info.iconID
  end
  local id = self:SpellID(v)
  local info = id and C_Spell.GetSpellInfo(id)
  local name = v.name or (info and info.name) or L["Spell %s"]:format(tostring(v.id))
  local icon = info and info.iconID
  if v.name then return name, L["Highest rank"], icon end
  local sub = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(v.id)
  return name, sub or "", icon
end

-- the spell ID a binding casts right now (for a "highest rank" binding, your current best rank)
function HK:SpellID(v)
  if v.id then return v.id end
  local info = C_Spell.GetSpellInfo(v.name)
  return info and info.spellID
end

-- a spell ID dropped from the spellbook: the best rank you know becomes "highest rank" so it keeps
-- upgrading; any lower rank stays that exact rank
function HK:BindingForSpell(id)
  local info = C_Spell.GetSpellInfo(id)
  local best = info and C_Spell.GetSpellInfo(info.name)
  if best and best.spellID == id then return { kind = "spell", name = info.name } end
  return { kind = "spell", id = id }
end

-- Suggested bindings that follow your level. Each slot lists spells best first; a slot holds the
-- best one you know, as "highest rank". When you learn something better (Lesser Heal, later Flash
-- Heal) the slot upgrades itself, until you change that slot yourself: then it's yours for good.
-- Alt + Left targets and Alt + Right opens the player menu for every class.
-- Same idea in every class so switching characters feels familiar: Left fast heal, Right main heal
-- or HoT, Middle shield or big/group heal, Shift+Left the efficient (downranked) heal, Ctrl+Middle
-- the biggest heal, Ctrl+Left the signature talent, Shift+Right and Ctrl+Right dispels,
-- Shift+Middle resurrect. Spells you don't know yet
-- are skipped, so the layout grows with your level. Left out on purpose: costly misclicks
-- (Rebirth, Lay on Hands), totems, self-only buffs.
--
-- Downranking (Classic healing guides): a plain name means your best rank, which upgrades as you
-- learn ranks; { name, "low" } is about half your best rank (Heal 1-4 -> rank 2), cheap and with
-- less overheal; { name, "first" } is rank 1 (Greater Heal rank 1, the guides' efficient big
-- heal). Lower ranks need the game's "show all spell ranks" option, or the slot falls back.
-- Slots are listed in priority order: a slot that would repeat an earlier slot's exact spell and
-- rank takes its next option instead.
local SUGGESTED = {
  PRIEST = {
    { "1", { "Flash Heal", "Heal", "Lesser Heal" } },
    { "2", { "Renew" } },
    { "3", { "Power Word: Shield" } },
    -- the efficient heal: once Left has moved on to Flash Heal, Heal (a lower rank once you know
    -- two); while Left is Heal, Lesser Heal at its best rank (no repeat); before that, a lower rank
    -- of Lesser Heal
    { "shift-1", { { "Greater Heal", "first" }, { "Heal", "low" }, "Heal", "Lesser Heal", { "Lesser Heal", "low" } } },
    { "ctrl-1", { "Penance", "Prayer of Mending" } },
    { "shift-2", { "Dispel Magic" } },
    { "ctrl-2", { "Abolish Disease", "Cure Disease" } },
    { "shift-3", { "Resurrection" } },
    { "ctrl-3", { "Greater Heal" } },
    -- Forever priest racial heals: each priest only has their own race's
    { "alt-3", { "Divine Grace", "Contingency Plan", "Desperate Prayer" } },
  },
  DRUID = {
    { "1", { "Regrowth", "Healing Touch" } },
    { "2", { "Rejuvenation" } },
    { "3", { "Healing Touch" } },
    { "shift-1", { "Swiftmend" } },
    { "ctrl-1", { "Wild Growth" } },
    { "shift-2", { "Remove Curse" } },
    { "ctrl-2", { "Abolish Poison", "Cure Poison" } },
    { "shift-3", { "Revive" } },
    { "ctrl-3", { { "Healing Touch", "low" } } },
  },
  PALADIN = {
    { "1", { "Flash of Light", { "Holy Light", "low" }, "Holy Light" } }, -- level 1: Holy Light, left click never empty
    { "2", { "Holy Light" } },
    { "3", { "Cleanse", "Purify" } },
    { "shift-1", { "Holy Shock" } },
    { "ctrl-1", { "Light's Vigil" } },
    { "shift-2", { "Blessing of Protection" } },
    { "ctrl-2", { "Blessing of Freedom" } },
    { "shift-3", { "Redemption" } },
    { "ctrl-3", { { "Holy Light", "low" } } },
  },
  SHAMAN = {
    { "1", { "Lesser Healing Wave", { "Healing Wave", "low" }, "Healing Wave" } }, -- level 1: Healing Wave on the left
    { "2", { "Healing Wave" } },
    { "3", { "Chain Heal" } },
    { "shift-1", { "Riptide" } },
    { "shift-2", { "Cure Poison" } },
    { "ctrl-2", { "Cure Disease" } },
    { "shift-3", { "Ancestral Spirit" } },
    { "ctrl-3", { { "Healing Wave", "low" } } },
  },
}

-- every rank of a spell your spellbook lists, lowest first (all ranks show only with the game's
-- "show all spell ranks" option; otherwise just the best one)
local function ranksOf(name)
  name = HK:Spell(name)
  local list = {}
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines) then return list end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local spellType = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide then
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local info = SB.GetSpellBookItemInfo(idx, bank)
        if info and info.spellID and info.name == name and not info.isPassive
          and (not spellType or info.itemType == spellType) then
          list[#list + 1] = { id = info.spellID, rank = tonumber((info.subName or ""):match("(%d+)")) or #list + 1 }
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.rank < b.rank end)
  return list
end

-- the spell ID of your highest known rank of a spell, from your spellbook (the one learned at the
-- highest level), or nil when it isn't there; kept until your spells change
local function known(id)
  local k = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)
  if k == nil and IsSpellKnown then k = IsSpellKnown(id) end
  return k and true or false
end
function HK:BestRankID(name)
  if not name then return nil end
  self.bestRanks = self.bestRanks or {}
  local hit = self.bestRanks[name]
  if hit ~= nil then return hit or nil end
  local best, bestLvl
  for _, r in ipairs(ranksOf(name)) do
    if known(r.id) then
      local lvl = C_Spell.GetSpellLevelLearned and C_Spell.GetSpellLevelLearned(r.id) or 0
      if HK.issecret(lvl) then lvl = 0 end
      if not best or lvl >= bestLvl then best, bestLvl = r.id, lvl end
    end
  end
  self.bestRanks[name] = best or false
  return best
end

-- one suggestion entry -> a binding, or nil if you don't have it (or that rank)
local function resolve(entry)
  local name, want = entry, "max"
  if type(entry) == "table" then name, want = entry[1], entry[2] end
  name = HK:Spell(name) -- the player's-language name
  local best = C_Spell.GetSpellInfo(name)
  if not best then return nil end
  if want == "max" then
    -- the id of your highest rank, from the spellbook: right after login the game can answer a spell's
    -- name with its Rank 1 for a moment, so Rank 1 would look taken and the slot that wants it
    -- would be emptied and filled again
    local ranks = ranksOf(name)
    return { kind = "spell", name = name }, ranks[#ranks] and ranks[#ranks].id or best.spellID
  end
  local ranks = ranksOf(name)
  -- a downrank only makes sense with at least two ranks to choose from
  if #ranks < 2 then return nil end
  local pick = want == "first" and ranks[1] or ranks[math.max(1, math.floor((#ranks + 1) / 2))]
  return { kind = "spell", id = pick.id }, pick.id
end

local function sameBinding(a, b)
  return a and b and a.kind == b.kind and a.name == b.name and a.id == b.id
end

local function describeSpell(v)
  local name, sub = HK:Describe(v)
  if v.id and sub and sub ~= "" then return name .. " (" .. sub .. ")" end
  return name
end

-- wipe this character's clicks and start again from the class suggestions
function HK:ResetToSuggested()
  local cdb = self.cdb
  cdb.binds, cdb.touched, cdb.newKeys, cdb.noSuggestions = {}, {}, {}, nil
  -- the suggestions are one layout: bring back the standard keys too (Mouse 4 and 5 stay hidden)
  -- (on a Mac the Cmd column starts hidden too, see InitDB)
  cdb.hiddenButtons, cdb.hiddenMods = { [4] = true, [5] = true }, self.META and { ["meta-"] = true } or {}
  cdb.combos = {}
  cdb.wheel, cdb.hoverKeys = {}, {}
  self:UpdateSuggestedBinds()
  self:ApplyBindings()
  if self.ArrangeGrid then self.ArrangeGrid() end
  if self.RefreshConfig then self.RefreshConfig() end
end

-- "Shift + Left" style name for a slot key like "shift-1", "shift-wu" or "kE"
function HK:SlotLabel(key)
  local prefix, n = self:SplitSlot(key)
  local mod, button, hover, full
  for _, m in ipairs(self.MODS) do if m.prefix == prefix then mod = m.label end end
  for _, inp in ipairs(self:Inputs()) do
    if tostring(inp.n) == n then button, hover, full = inp.label, inp.hover, inp.full end
  end
  if prefix == "" then return hover and (button or n) or full or L["%s button"]:format(button or n) end
  return (mod or prefix) .. " + " .. (button or n)
end

-- fill or upgrade every suggested slot you haven't changed yourself; true if anything changed
function HK:UpdateSuggestedBinds()
  local cdb = self.cdb
  if cdb.noSuggestions then return false end
  local _, cls = UnitClass("player")
  local changed = false
  local firstTime = next(cdb.binds) == nil
  cdb.newKeys = cdb.newKeys or {}
  local used = {} -- spell IDs earlier slots already cast, so no two slots do the same thing
  -- every rank of the suggested spells seen before (saved): a filled slot changes, and says so, only
  -- when a suggested spell has a rank you hadn't seen, i.e. you just learned it (even while HealKit
  -- was off). Right after login the spellbook can answer half-loaded, which used to swap a slot and
  -- back with two "is now" lines on every login. The first run after an update only takes note.
  -- (one learned rank lets the whole layout move on, as before: a slot can free up for another)
  local seen = cdb.seenRanks
  local nowSeen, learned = {}, false
  for _, slot in ipairs(SUGGESTED[cls or ""] or {}) do
    for _, entry in ipairs(slot[2]) do
      for _, r in ipairs(ranksOf(type(entry) == "table" and entry[1] or entry)) do
        nowSeen[r.id] = true
        if seen and not seen[r.id] then learned = true end
      end
    end
  end
  for _, slot in ipairs(SUGGESTED[cls or ""] or {}) do
    local key, entries = slot[1], slot[2]
    local cur = cdb.binds[key]
    if cdb.touched[key] then
      -- your own slot still counts as taken (a highest-rank one by its id in the spellbook, like
      -- resolve: right after login the game can answer the name with Rank 1, which makes a suggested
      -- Rank 1 slot look taken and prints "is now" again)
      local id = cur and cur.kind == "spell" and self:SpellID(cur)
      if id and not cur.id and cur.name then
        local ranks = ranksOf(cur.name)
        if ranks[#ranks] then id = ranks[#ranks].id end
      end
      if id then used[id] = true end
    else
      local best, bestId
      for _, entry in ipairs(entries) do
        local binding, id = resolve(entry)
        if binding and not used[id] then
          best, bestId = binding, id
          used[id] = true
          break
        end
      end
      if best and cur and not sameBinding(cur, best) and not firstTime and not learned then
        -- nothing new learned: keep the slot as it is. Its own spell counts as taken, not the one it
        -- would have moved to (a highest-rank one by its id in the spellbook, as above)
        best = nil
        used[bestId] = nil
        local id = cur.kind == "spell" and self:SpellID(cur)
        if id and not cur.id and cur.name then
          local ranks = ranksOf(cur.name)
          if ranks[#ranks] then id = ranks[#ranks].id end
        end
        if id then used[id] = true end
      elseif best and not sameBinding(cur, best) then
        best.suggested = true
        cdb.binds[key] = best
        changed = true
        -- tell the player, once per change (a brand-new character gets one summary line instead)
        if not firstTime then
          cdb.newKeys[key] = true
          local note = L["%s is now %s."]:format(self:SlotLabel(key), describeSpell(best))
          if cur and cur.kind == "spell" then
            self:Print(L["%s is now %s (was %s)."]:format(self:SlotLabel(key), describeSpell(best), describeSpell(cur)))
          else
            self:Print(note)
          end
          -- also shown on the Healing tab's bottom row until you've seen it
          self.upgradeNotes = self.upgradeNotes or {}
          table.insert(self.upgradeNotes, note)
        end
      elseif not best and cur and cur.suggested and (firstTime or learned) then
        -- nothing fits any more (e.g. it would now repeat another slot): free the slot
        cdb.binds[key] = nil
        changed = true
      end
    end
  end
  -- (added to, never trimmed: a rank missing from a half-loaded spellbook stays seen)
  seen = seen or {}
  for id in pairs(nowSeen) do seen[id] = true end
  cdb.seenRanks = seen
  for key, v in pairs({ ["alt-1"] = "target", ["alt-2"] = "menu" }) do
    if not cdb.touched[key] and not cdb.binds[key] then
      cdb.binds[key] = { kind = v }
      changed = true
    end
  end
  -- only worth announcing if a spell landed somewhere (classes with no healing spells just get
  -- Target and Menu)
  local anySpell = false
  for _, v in pairs(cdb.binds) do
    if v.kind == "spell" then anySpell = true break end
  end
  if firstTime and changed and anySpell then
    self:Print(L["your class's suggested healing setup is ready. Type /healkit to see it."])
  end
  return changed
end

-- The bindings card: hovering a frame shows, beside your frames, what your slots cast on that
-- player. Only the row of the modifier you hold (none: the plain row; hold Shift: the Shift row),
-- so it stays a few lines and follows Shift, Ctrl and Alt live. It sits outside your frames, on
-- the side with more room (or the side picked in Spell tooltip, Healing tab), level with the
-- hovered frame: near your eyes, never over a frame.
-- The player's own tooltip stays where the game puts it.
local card, cardFor, modWatch

-- the keys held right now as a column's prefix ("" for none, "alt-shift-" for a combo), or nil
local function heldPrefix() return HK:HeldPrefix() end

-- what a slot casts on this frame right now, or nil (empty, hidden, or a deleted macro)
local function slotText(b, prefix, inp)
  local v
  -- an enemy: what the click casts on enemies (their own side, else Target, Menu or Assist)
  if not b.fake and HK:IsEnemy(b.unit) then
    v = HK:EnemyBinding(prefix .. inp.n, prefix, inp)
    if not v or (v.kind == "macro" and not HK:MacroInfo(v.name)) then return nil end
    return describeSpell(v)
  end
  v = HK:IsActive(prefix, inp) and HK.cdb.binds[prefix .. inp.n] or nil
  if not v or (v.kind == "macro" and not HK:MacroInfo(v.name)) then return nil end
  -- a dead player: spells and macros resurrect, like the clicks themselves
  if b.rezMode == HK.AWAY then return nil end
  if b.rezMode and (v.kind == "spell" or v.kind == "macro") then return b.rezMode end
  return describeSpell(v)
end

-- the frames around the hovered one, in screen units: the edges of the block, with what's attached to
-- it (the target frame and the Quick Buff button when they sit with your frames, the Move bar), so a card placed
-- above or below the block never covers them
local function blockEdges(b)
  local left, right, top, bottom
  local function add(f)
    if not (f and f:IsVisible() and f:GetLeft()) then return end
    local s = f:GetEffectiveScale()
    left = math.min(left or math.huge, f:GetLeft() * s)
    right = math.max(right or 0, f:GetRight() * s)
    top = math.max(top or 0, f:GetTop() * s)
    bottom = math.min(bottom or math.huge, f:GetBottom() * s)
  end
  local attached = HK:TargetMode() == "above"
  for _, c in ipairs(HK.cells) do
    local sameKind = (c.fake == nil) == (b.fake == nil)
    local same = c == b or (not b.isTarget and sameKind and (not c.isTarget or attached))
    if same then add(c) end
  end
  if not b.isTarget and not b.fake then
    if HK:BuffPlace() == "frames" then add(_G.HealKitBuffButton) end
    add(HK.handle) -- (the Move bar, while your frames are unlocked)
  end
  return left, right, top, bottom
end

local function place(b)
  local ts = card:GetEffectiveScale()
  local left, right, bTop, bBottom = blockEdges(b)
  local top = b:GetTop() * b:GetEffectiveScale() / ts
  left, right = left / ts, right / ts
  card:ClearAllPoints()
  local side = HK.db.bindingCard
  -- Above / Below your frames: the whole block's edge, lined up with its left side
  if side == "above" then
    card:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bTop / ts + 6)
    return
  elseif side == "below" then
    card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bBottom / ts - 6)
    return
  end
  local toRight = side == "right" or (side ~= "left" and UIParent:GetWidth() * UIParent:GetEffectiveScale() / ts - right >= left)
  if toRight then
    card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right + 6, top)
  else
    card:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - 6, top)
  end
end

local function fill(b)
  -- (offline or out of sight: no card, their spells do nothing)
  if b.rezMode == HK.OFFLINE or b.rezMode == HK.AWAY then card:Hide() return end
  local held = heldPrefix()
  card:SetOwner(UIParent, "ANCHOR_NONE")
  local any = false
  -- a dead player: every spell click resurrects, so one line says it (not the same spell on each button);
  -- Select, Menu and Assist keep their job and stay listed under it
  if b.rezMode and not b.fake and not HK:IsEnemy(b.unit) then
    card:AddLine(L["Spell clicks: %s"]:format("|cffffffff" .. b.rezMode .. "|r"), 1, 0.82, 0)
    for _, inp in ipairs(HK:Inputs()) do
      local what = not inp.hover and slotText(b, held or "", inp)
      if what and what ~= b.rezMode then
        local label = (held or "") == "" and inp.label or HK:SlotLabel((held or "") .. inp.n)
        card:AddLine(label .. ": |cffffffff" .. what .. "|r", 1, 0.82, 0)
      end
    end
    any, held = true, nil
  end
  if held then
    for _, inp in ipairs(HK:Inputs()) do
      local what = slotText(b, held, inp)
      if what then
        -- plain mouse buttons read "Left", like "Shift + Left"
        local label = held == "" and not inp.hover and inp.label or HK:SlotLabel(held .. inp.n)
        card:AddLine(label .. ": |cffffffff" .. what .. "|r", 1, 0.82, 0)
        any = true
      end
    end
  end
  -- nothing held: say which modifiers have more ("Hold Shift, Ctrl or Alt for more"); not on a dead
  -- player (held is nil there)
  if held == "" then
    local more = {}
    for _, m in ipairs(HK.MODS) do
      if m.prefix ~= "" then
        for _, inp in ipairs(HK:Inputs()) do
          if slotText(b, m.prefix, inp) then more[#more + 1] = m.label break end
        end
      end
    end
    if #more > 0 then
      local list = #more == 1 and more[1]
        or table.concat(more, ", ", 1, #more - 1) .. L[" or "] .. more[#more]
      card:AddLine(L["Hold %s for more"]:format(list), 0.6, 0.6, 0.6)
      any = true
    end
  end
  if not any then card:Hide() return end
  -- on the frames' own layer, just above them: the settings window and the game's panels cover
  -- it like they cover the frames (a tooltip's layer sits over everything)
  card:SetFrameStrata(b:GetFrameStrata())
  card:SetFrameLevel(math.min(b:GetFrameLevel() + 50, 10000))
  place(b)
  card:Show()
end

function HK:ShowBindingCard(b)
  -- (Healing tab: Spell tooltip on Off)
  if not self.cdb or self.db.bindingCard == "off" then return end
  if not card then
    card = CreateFrame("GameTooltip", "HealKitBindingCard", UIParent, "GameTooltipTemplate")
    card:SetClampedToScreen(true)
    -- every line the same size (a tooltip's first line is a big title otherwise)
    _G.HealKitBindingCardTextLeft1:SetFontObject(GameTooltipText)
    modWatch = CreateFrame("Frame")
    modWatch:SetScript("OnEvent", function() if cardFor then fill(cardFor) end end)
    -- gone with the frame too (a frame hiding under the cursor gets no OnLeave)
    card:HookScript("OnUpdate", function()
      if cardFor and not (cardFor:IsVisible() and cardFor:IsMouseOver()) then HK:HideBindingCard() end
    end)
  end
  cardFor = b
  -- (listening only while the card shows: Shift in combat costs nothing otherwise)
  modWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
  fill(b)
end

function HK:HideBindingCard()
  cardFor = nil
  if card then
    modWatch:UnregisterEvent("MODIFIER_STATE_CHANGED")
    card:Hide()
  end
end
