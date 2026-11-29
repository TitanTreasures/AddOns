-- The Buffs tab: switch the buff helper on or off, pick which of your buffs it watches, set its
-- key right here (no trip to the Keybindings menu), and how early it asks for a refresh.
local _, HK = ...
local L = HK.L

local LEFT = 24

local function checkbox(page, label, x, y, get, set)
  local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  cb:SetSize(26, 26)
  cb:SetPoint("TOPLEFT", x, y)
  cb.Text:SetFontObject("GameFontHighlight")
  cb.Text:ClearAllPoints()
  cb.Text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  cb.Text:SetText(label)
  cb:SetScript("OnClick", function(self)
    if HK.showcaseBuffs then return end -- /kit shot: the tab is make-believe, nothing is saved
    set(self:GetChecked())
  end)
  cb.get = get
  return cb
end

-- a one-line explanation on hover (Blizzard's settings style)
-- a buff's own tooltip from the game (rank, duration, what it does, in the player's language), and
-- under it what HealKit does with it when that isn't the obvious
-- (name: a spell, or a function giving it on each hover, for rows whose spell can change)
-- a row with alternatives (Water Shield or Lightning Shield, Demon Armor or Demon Skin): the one
-- Quick Buff will cast, the first you know; its own name until you know one
local function castName(buff)
  local pick = buff.pick and HK.cdb[buff.pick]
  if pick == "Frost Armor" and HK:KnownBuff("Ice Armor") then pick = "Ice Armor" end -- (as in BuffSpell)
  if pick and HK:KnownBuff(pick) then return pick end
  if buff.any and buff.name ~= "Armor" then
    for _, n in ipairs(buff.any) do if HK:KnownBuff(n) then return n end end
  end
  return buff.name
end

local function spellTip(f, name, note)
  f:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local name = type(name) == "function" and name() or name -- (a fresh answer on every hover)
    local info = HK:KnownBuff(name)
    local id = info and info.spellID or HK.SPELL_IDS[name]
    if id and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(id) else GameTooltip:AddLine(HK:Spell(name) or name) end
    if note then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(note, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
  end)
  f:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function tip(f, title, text)
  f:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function header(page, label, y)
  local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", LEFT, y)
  fs:SetText(label)
  return fs
end

-- what each key did before we took it. Kept with the bindings themselves: per character when the
-- player uses character-specific key bindings, account-wide otherwise
local function replacedTable()
  if GetCurrentBindingSet() == (CHARACTER_BINDINGS or 2) then
    HK.cdb.replacedBindings = HK.cdb.replacedBindings or {}
    return HK.cdb.replacedBindings
  end
  return HK.db.replacedBindings
end

-- give our keys back: unbind them and restore whatever each one did before we took it
-- (action: the binding a key button sets; Quick Buff's by default; the hide-frames key on the
-- Frames tab uses the same button)
local function releaseKeys(action)
  action = action or HK.BUFF_ACTION
  local replaced = replacedTable()
  for _, old in ipairs({ GetBindingKey(action) }) do
    SetBinding(old, replaced[old])
    replaced[old] = nil
  end
end

local function bindKey(chord, action)
  action = action or HK.BUFF_ACTION
  releaseKeys(action)
  local before = GetBindingAction(chord)
  if before and before ~= "" and before ~= action then
    replacedTable()[chord] = before
  end
  SetBinding(chord, action)
  SaveBindings(GetCurrentBindingSet())
end

-- the key the player just pressed, with every modifier held (Shift, Ctrl, Alt, Cmd), spelled the
-- way the Key Bindings page spells it; nil while only modifiers are down
local function chordFor(key)
  if IsMetaKey and IsMetaKey(key) then return nil end
  if CreateKeyChordStringUsingMetaKeyState then return CreateKeyChordStringUsingMetaKeyState(key) end
  return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
    .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

-- click, press a key, done. If that key already does something, ask before taking it over.
local function keyButton(page, x, y, action)
  local buff = not action or action == HK.BUFF_ACTION
  action = action or HK.BUFF_ACTION
  local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  b:SetSize(150, 24)
  b:SetPoint("TOPLEFT", x, y)
  if buff then HK.buffKeyButton = b end -- (the Buffs tab's key hint points here)

  local clear = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  clear:SetSize(56, 24)
  clear:SetPoint("LEFT", b, "RIGHT", 6, 0)
  clear:SetText(L["Clear"])

  local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 2, -6)
  note:SetPoint("RIGHT", -14, 0)
  note:SetJustifyH("LEFT")

  local replace = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  replace:SetSize(80, 22)
  replace:SetText(L["Replace"])
  local cancel = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  cancel:SetSize(70, 22)
  cancel:SetText(L["Cancel"])
  -- while asking, Replace and Cancel take Clear's place (the window is narrow)
  replace:SetPoint("LEFT", b, "RIGHT", 6, 0)
  cancel:SetPoint("LEFT", replace, "RIGHT", 4, 0)
  replace:Hide()
  cancel:Hide()

  local pending

  -- the key's name shrinks to fit inside the button ("SHIFT-Mouse Wheel Down" is wider than it;
  -- French names are longer still), never below 60%
  local function setKeyText(text)
    b:SetText(text)
    local fs = b:GetFontString()
    if not (fs and fs.SetTextScale and fs.GetUnboundedStringWidth) then return end
    fs:SetTextScale(1)
    local w, room = fs:GetUnboundedStringWidth(), b:GetWidth() - 16
    if w > room and room > 0 then fs:SetTextScale(math.max(0.6, room / w)) end
  end

  local function show()
    local key = GetBindingKey(action)
    if buff and HK.showcaseBuffs then key = "SHIFT-F" end -- /kit shot: a Windows-style key, not yours
    setKeyText(key and GetBindingText(key) or L["Not set"])
    clear:SetEnabled(key ~= nil)
  end

  -- while waiting, the wheel counts anywhere over the HealKit window, not only over the button
  -- (keys already do: the button listens to the keyboard wherever the cursor is; Blizzard's own
  -- Keybindings page forwards the wheel the same way). An invisible layer over the window
  -- that only takes the wheel: clicks go through it. Made on first use, hidden when not waiting
  local catcher
  local function wheelCatch(on)
    local win = _G.HealKitConfig
    if on and not catcher and win then
      catcher = CreateFrame("Frame", nil, win)
      catcher:SetAllPoints(win)
      catcher:EnableMouse(false)
      catcher:SetScript("OnMouseWheel", function(_, delta) b:GetScript("OnMouseWheel")(b, delta) end)
      catcher:Hide()
    end
    if not catcher then return end
    if on then catcher:SetFrameLevel(win:GetFrameLevel() + 50) end
    catcher:EnableMouseWheel(on and true or false)
    catcher:SetShown(on and true or false)
  end

  local function idle(msg)
    b.waiting, pending = false, nil
    b:EnableKeyboard(false)
    b:EnableMouseWheel(false)
    wheelCatch(false)
    replace:Hide()
    cancel:Hide()
    clear:Show()
    note:SetText(msg or "")
    show()
  end

  b:SetScript("OnClick", function()
    if buff and HK.showcaseBuffs then return end -- /kit shot: the key shown is make-believe
    if buff then HK:HintDone("buffkey") end
    if InCombatLockdown() then
      note:SetText(L["Keys can't change in combat."])
      return
    end
    pending = nil
    replace:Hide()
    cancel:Hide()
    b.waiting = true
    setKeyText(L["Press a key..."])
    note:SetText(L["Esc to cancel"])
    b:EnableKeyboard(true)
    b:EnableMouseWheel(true)
    wheelCatch(true)
  end)

  -- a key, the mouse wheel or a mouse button (middle, 4, 5...) over the button, with Shift/Ctrl/Alt
  local function take(key)
    if not b.waiting then return end
    if key == "ESCAPE" then idle() return end
    -- pulled while waiting for a key: bindings can't change in combat
    if InCombatLockdown() then idle(L["Keys can't change in combat."]) return end
    local chord = chordFor(key)
    if not chord then return end
    b.waiting = false
    b:EnableKeyboard(false)
    b:EnableMouseWheel(false)
    wheelCatch(false)
    local before = GetBindingAction(chord)
    if before and before ~= "" and before ~= action then
      -- already used: nothing changes until you say so
      pending = chord
      setKeyText(GetBindingText(chord))
      note:SetText(L["%s is used for |cffffd200%s|r. Replace it?"]:format(GetBindingText(chord), GetBindingName(before)))
      clear:Hide()
      replace:Show()
      cancel:Show()
      return
    end
    bindKey(chord, action)
    idle()
  end
  b:SetScript("OnKeyDown", function(_, key) take(key) end)
  -- the wheel and the mouse buttons get the game's own key names (MOUSEWHEELUP, BUTTON3...), the
  -- way its Keybindings page reads them; left and right stay the button's own click
  local function onWheel(_, delta) take(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
  b:SetScript("OnMouseWheel", onWheel)
  local function mouseKey(button)
    local key = GetConvertedKeyOrButton and GetConvertedKeyOrButton(button)
      or (button == "MiddleButton" and "BUTTON3") or (button:match("^Button%d+$") and button:upper())
    if not key or key == "BUTTON1" or key == "BUTTON2" or not key:match("^BUTTON%d+$") then return nil end
    return key
  end
  -- (hooked, not set: the button's template draws its pressed look in its own OnMouseDown)
  b:HookScript("OnMouseDown", function(_, button)
    if not b.waiting then return end
    local key = mouseKey(button)
    if key then take(key) end
  end)
  -- giving a frame a key or wheel handler turns its capture on; keep both off until the button is
  -- clicked, or this tab would swallow every key (no moving, no jumping) and the window's scrolling
  b:EnableKeyboard(false)
  b:EnableMouseWheel(false)

  replace:SetScript("OnClick", function()
    if pending and not InCombatLockdown() then bindKey(pending, action) end
    idle(L["Done. Clear gives that key its old job back."])
  end)
  cancel:SetScript("OnClick", function() idle() end)
  b:SetScript("OnHide", function() if b.waiting or pending then idle() end end)
  -- combat starting while waiting for a key: stop listening (and give the keyboard back)
  b:RegisterEvent("PLAYER_REGEN_DISABLED")
  b:SetScript("OnEvent", function() if b.waiting or pending then idle(L["Keys can't change in combat."]) end end)

  clear:SetScript("OnClick", function()
    if (buff and HK.showcaseBuffs) or InCombatLockdown() then return end
    releaseKeys(action)
    SaveBindings(GetCurrentBindingSet())
    idle()
  end)

  return show
end
HK.KeyButton = keyButton -- (the Frames tab's hide-frames key, LayoutTab.lua)

-- /kit shot: a level 60 paladin's usual blessings, for the page built as a paladin (fakeClass)
local SHOT_BLESSINGS = {
  TANK = "Blessing of Kings", HEALER = "Blessing of Wisdom",
  WARRIOR = "Blessing of Might", ROGUE = "Blessing of Might", HUNTER = "Blessing of Wisdom",
  PRIEST = "Blessing of Wisdom", MAGE = "Blessing of Wisdom", WARLOCK = "Blessing of Wisdom",
  DRUID = "Blessing of Might", SHAMAN = "Blessing of Might", PALADIN = "Blessing of Might",
}

-- fakeClass (screenshot mode only): build the page as that class, with make-believe choices that
-- are never saved
function HK:BuildBuffsPage(page, fakeClass)
  local checks = {}
  local refreshAll

  local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 70, -46) -- under the character name, like the Healing tab
  hint:SetPoint("RIGHT", -169, 0) -- (stops before the search box: 150 wide, 11 from the edge, 8 of air)
  hint:SetJustifyH("LEFT")
  hint:SetText(L["Quick Buff casts missing buffs, one press at a time."])

  local y = -80
  local cls = fakeClass or select(2, UnitClass("player"))
  local blessingSyncs = {}
  header(page, cls == "PALADIN" and L["Blessings"] or L["Buffs to watch"], y)
  y = y - 22
  local list = self.CLASS_BUFFS[cls] or {}
  if cls == "PALADIN" then
    -- who counts as a tank or healer: said once, under the title, where the question comes up
    local rule = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rule:SetPoint("TOPLEFT", LEFT + 16, y + 2)
    rule:SetWidth(530) -- set now, so its height can be measured while the window is being built
    rule:SetJustifyH("LEFT")
    rule:SetText(L["Tanks and Healers follow each player's group role; everyone else follows their class."])
    y = y - math.ceil(rule:GetStringHeight()) - 10 -- one line, or two in a longer language
    -- one blessing per role (tanks, healers) and per class, two columns of label + dropdown
    local COL_W = 260
    for i, slot in ipairs(self.BLESSING_SLOTS) do
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      label:SetPoint("TOPLEFT", LEFT + 16 + col * COL_W, y - row * 30 - 5)
      -- classes in their class color; You in yours; Tanks and Healers (roles, not classes) in
      -- Blizzard's gold with the role icon the frames use
      local color = RAID_CLASS_COLORS[slot == "PLAYER" and cls or slot]
      local name = slot == "PLAYER" and L["You"] or slot == "TANK" and L["Tanks"] or slot == "HEALER" and L["Healers"]
        or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[slot]) or slot
      local roleAtlas = slot == "TANK" and "icons_16x16_tank" or slot == "HEALER" and "icons_16x16_heal"
      if roleAtlas then
        local icon = (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(roleAtlas))
          and ("|A:%s:14:14|a "):format(roleAtlas) or ""
        label:SetText(icon .. "|cffffd100" .. name .. "|r")
      else
        label:SetText(color and color:WrapTextInColorCode(name) or name)
      end
      local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
      if ok and dd and dd.SetupMenu then
        dd:SetWidth(150)
        dd:SetPoint("LEFT", label, "LEFT", 90, 0) -- room for a role icon
        dd:SetupMenu(function(_, root)
          -- the choice in use, read each time the menu asks (not once when it's built: the button
          -- would keep showing the old choice after a pick)
          local function current()
            if slot == "PLAYER" then
              -- your own line starts on "Like the others": your role or class line decides
              local raw = self.cdb.blessings and self.cdb.blessings.PLAYER
              return fakeClass and "like" or raw or "like"
            end
            if fakeClass then return SHOT_BLESSINGS[slot] or "like" end
            return self:BlessingFor(slot) or "none"
          end
          if slot == "PLAYER" then
            root:CreateRadio(L["Like the others"], function() return current() == "like" end, function()
              if fakeClass then return end
              self.cdb.blessings = self.cdb.blessings or {}
              self.cdb.blessings.PLAYER = nil
              self:RefreshBuffs()
            end)
          end
          for _, blessing in ipairs(self.BLESSINGS) do
            if fakeClass or self:KnownBuff(blessing) then
              -- "Blessing of Might" -> "Might" (in French "Bénédiction de puissance" -> "Puissance")
              local short = HK:Spell(blessing):gsub(L["^Blessing of "], ""):gsub("^%l", string.upper)
              root:CreateRadio(short, function() return current() == blessing end,
                function()
                  if fakeClass then return end
                  self.cdb.blessings = self.cdb.blessings or {}
                  self.cdb.blessings[slot] = blessing
                  self:RefreshBuffs()
                end)
            end
          end
          root:CreateRadio(L["None"], function() return current() == "none" end, function()
            if fakeClass then return end
            self.cdb.blessings = self.cdb.blessings or {}
            self.cdb.blessings[slot] = "none"
            self:RefreshBuffs()
          end)
        end)
        blessingSyncs[#blessingSyncs + 1] = function() dd:GenerateMenu() end
        dd:HookScript("OnMouseDown", function() HK:HintDone("buffs_inside") end)
        if not HK.buffsTourTarget then HK.buffsTourTarget, HK.buffsTourPaladin = dd, true end
      end
    end
    y = y - math.ceil(#self.BLESSING_SLOTS / 2) * 30
  elseif #list == 0 then
    local none = page:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    none:SetPoint("TOPLEFT", LEFT + 16, y - 4)
    none:SetText(L["No buffs for your class yet."])
    y = y - 28
  end
  -- two columns: a buff with a group version sits next to it on one row (Fortitude | Prayer of
  -- Fortitude), the others pair up after. Unticking a group buff means Quick Buff never uses it.
  local COL_W = 260
  local rows, rest = {}, {}
  local hasGroup = false
  for _, buff in ipairs(list) do
    if buff.one then
      -- (its own row below: one choice, Off included, instead of a checkbox plus a choice)
    elseif buff.racial and not self:BuffSpell(buff) then
      -- another race's spell: not shown at all (a talent you haven't taken shows greyed, with
      -- how to get it, like a spell you haven't learned yet)
    elseif buff.group then
      hasGroup = true
      rows[#rows + 1] = { buff, { name = buff.group.name } }
    else
      rest[#rest + 1] = buff
    end
  end
  for i = 1, #rest, 2 do rows[#rows + 1] = { rest[i], rest[i + 1] } end
  local thornsSync -- greys out the "Thorns on" row while Thorns is unticked (set further down)
  for r, row in ipairs(rows) do
    for col = 1, 2 do
      local buff = row[col]
      if buff then
        -- shown in the player's language (the "Armor" entry is a group of spells, not one spell)
        local label = (buff.name == "Armor" or buff.weapon) and L[buff.name] or self:Spell(castName(buff))
        local cb = checkbox(page, label, LEFT + 12 + (col - 1) * COL_W, y - (r - 1) * 28,
          function() return self:Watching(buff) end,
          function(on) self.cdb.buffsOff[buff.name] = not on; self:RefreshBuffs() end)
        cb.buff = buff
        -- on hover: the spell's own tooltip, then who it goes to when that isn't everyone
        local who = buff.talent and not self:BuffSpell(buff) and L["A talent: take it to use it here."]
          or (buff.tank or buff.one) and L["Who gets it: pick it below."]
          or buff.mana and L["Only on players who use mana."]
          or buff.notTank and L["Never on tanks: it lowers their threat."]
          or buff.self and L["On you only."]
          -- (the right-hand box of a group buff's row is its group version)
          or (col == 2 and row[1].group and row[1].group.name == buff.name)
            and L["Cast when enough people in your party or raid need it (Group buff minimum)."]
          or nil
        if buff.name == "Armor" or buff.weapon then
          if who then tip(cb, label, who) end -- (a set of spells: no single tooltip)
        else
          spellTip(cb, buff.any and function() return castName(buff) end or buff.name, who)
        end
        cb:HookScript("OnClick", function()
          HK:HintDone("buffs_inside")
          if buff.tank and thornsSync then thornsSync() end
        end)
        HK.buffsTourTarget = HK.buffsTourTarget or cb
        checks[#checks + 1] = cb
      end
    end
  end
  y = y - #rows * 28

  -- shamans: which weapon enchant Quick Buff keeps on the main hand
  local weaponBuff
  for _, buff in ipairs(list) do if buff.weapon then weaponBuff = buff end end
  if weaponBuff then
    y = y - 6 -- the dropdown is taller than a checkbox: the same air above it as below
    local wl = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    wl:SetPoint("TOPLEFT", LEFT + 16, y - 5)
    wl:SetText(L["Weapon enchant"])
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
      dd:SetWidth(189) -- (edge to edge with the sliders' arrows)
      dd:SetPoint("LEFT", wl, "LEFT", 214, 0)
      dd:SetupMenu(function(_, root)
        -- (read the saved choice live: a copy taken here goes stale once a choice is clicked, and
        -- the button would keep showing the old one until the menu is opened again)
        root:CreateRadio(L["Best you know"], function() return self.cdb.weaponEnchant == nil end, function()
          self.cdb.weaponEnchant = nil
          self:RefreshBuffs()
        end)
        for _, name in ipairs(weaponBuff.choices) do
          if self:KnownBuff(name) then
            root:CreateRadio(self:Spell(name), function() return self.cdb.weaponEnchant == name end, function()
              self.cdb.weaponEnchant = name
              self:RefreshBuffs()
            end)
          end
        end
      end)
    end
    y = y - 28
  end

  -- shamans: which shield Quick Buff casts; mages: which armor (either one up counts as done)
  for _, pickBuff in ipairs(list) do
    if pickBuff.pick then
      local key = pickBuff.pick
      y = y - 6 -- the dropdown is taller than a checkbox: the same air above it as below
      local pl = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      pl:SetPoint("TOPLEFT", LEFT + 16, y - 5)
      pl:SetText(L[pickBuff.pickLabel])
      local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
      if ok and dd and dd.SetupMenu then
        dd:SetWidth(189) -- (edge to edge with the sliders' arrows)
        dd:SetPoint("LEFT", pl, "LEFT", 214, 0)
        dd:SetupMenu(function(_, root)
          -- (the saved choice read live, like the weapon enchant's)
          root:CreateRadio(L["Best you know"], function() return self.cdb[key] == nil end, function()
            self.cdb[key] = nil
            self:RefreshBuffs()
          end)
          for _, name in ipairs(pickBuff.any) do
            -- (Frost Armor is Ice Armor's low-level version: not offered once you know Ice Armor)
            if self:KnownBuff(name) and not (name == "Frost Armor" and self:KnownBuff("Ice Armor")) then
              root:CreateRadio(self:Spell(name), function()
              local p = self.cdb[key]
              if p == "Frost Armor" and self:KnownBuff("Ice Armor") then p = "Ice Armor" end
              return p == name
            end, function()
                self.cdb[key] = name
                self:RefreshBuffs()
              end)
            end
          end
        end)
      end
      y = y - 28
    end
  end

  -- buffs for one player at a time (holy paladins: Oath of Light; priests: Fear Ward): who gets it. A
  -- tank by default (you without one), tanks only (nobody without one), only you, or one player of
  -- your group by name (the names are read when the menu opens); Off is Buffs to watch's own switch
  for _, oneBuff in ipairs(list) do
    if oneBuff.one then
      local key = oneBuff.one
      y = y - 6 -- the dropdown is taller than a checkbox: the same air above it as below
      local ol = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      ol:SetPoint("TOPLEFT", LEFT + 16, y - 5)
      ol:SetText(self:Spell(oneBuff.name))
      -- the spell's own tooltip on the name, and how to get it while you don't know it
      local olHover = CreateFrame("Frame", nil, page)
      olHover:SetAllPoints(ol)
      olHover:EnableMouse(true)
      spellTip(olHover, oneBuff.name, oneBuff.talent and not self:BuffSpell(oneBuff) and L["A talent: take it to use it here."]
        or not self:BuffSpell(oneBuff) and L["Not learned yet."]
        or oneBuff.cooldown and L["Who gets it, or Off. Offered when it's ready, and never while it's on someone."]
        or L["Who gets it, or Off."])
      local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
      if ok and dd and dd.SetupMenu then
        dd:SetWidth(189) -- (edge to edge with the sliders' arrows)
        dd:SetPoint("LEFT", ol, "LEFT", 214, 0)
        dd:SetupMenu(function(_, root)
          local function pick(value, text)
            root:CreateRadio(text, function() return self:Watching(oneBuff) and self.cdb[key] == value end, function()
              self.cdb.buffsOff[oneBuff.name] = false
              self.cdb[key] = value
              self:RefreshBuffs()
            end)
          end
          pick(nil, L["Tanks, or you if none"])
          pick("tanks", L["Tanks only"])
          pick("me", L["Only you"])
          -- the players in your group right now (and the one picked before, if they left)
          local names, seenNames = {}, {}
          local raid = IsInRaid()
          for i = 1, (IsInGroup() and GetNumGroupMembers() or 0) do
            local u = raid and ("raid" .. i) or ("party" .. i)
            local name = UnitExists(u) and not UnitIsUnit(u, "player") and UnitName(u)
            if name and not HK.issecret(name) and not seenNames[name] then
              seenNames[name] = true
              names[#names + 1] = name
            end
          end
          local saved = self.cdb[key]
          if saved and saved ~= "me" and saved ~= "tanks" and not seenNames[saved] then names[#names + 1] = saved end
          if #names > 0 then root:CreateDivider() end
          for _, name in ipairs(names) do pick(name, name) end
          root:CreateDivider()
          root:CreateRadio(L["Off"], function() return not self:Watching(oneBuff) end, function()
            self.cdb.buffsOff[oneBuff.name] = true
            self:RefreshBuffs()
          end)
        end)
        dd:HookScript("OnMouseDown", function() HK:HintDone("buffs_inside") end)
        -- (greyed until you know the spell: a talent you haven't taken, a spell you haven't learned)
        local function sync()
          local on = (fakeClass or self:BuffSpell(oneBuff)) and true or false
          dd:SetEnabled(on)
          ol:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
        end
        sync()
        dd:HookScript("OnShow", sync)
      end
      y = y - 28
    end
  end

  -- druids: who gets Thorns (tanks by default; a group with no tank may want it on everyone)
  local tankBuff
  for _, buff in ipairs(list) do if buff.tank then tankBuff = buff end end
  if tankBuff then
    y = y - 6 -- the dropdown is taller than a checkbox: the same air above it as below
    local tl = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tl:SetPoint("TOPLEFT", LEFT + 16, y - 5)
    tl:SetText(L["%s on"]:format(self:Spell(tankBuff.name)))
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
      dd:SetWidth(189) -- (edge to edge with the sliders' arrows)
      dd:SetPoint("LEFT", tl, "LEFT", 214, 0)
      dd:SetupMenu(function(_, root)
        for _, choice in ipairs({ { "me", L["Only you"] }, { nil, L["Tanks, or you if none"] },
          { "all", L["Everyone"] } }) do
          root:CreateRadio(choice[2], function() return self.cdb.thornsOn == choice[1] end, function()
            self.cdb.thornsOn = choice[1]
            self:RefreshBuffs()
          end)
        end
      end)
      dd:HookScript("OnMouseDown", function() HK:HintDone("buffs_inside") end)
      -- only while Thorns is ticked: unticked, there's nothing to choose
      thornsSync = function()
        local on = self:Watching(tankBuff)
        dd:SetEnabled(on)
        tl:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
      end
      thornsSync()
      dd:HookScript("OnShow", thornsSync)
    end
    y = y - 28
  end

  -- how early a buff counts as needing a rebuff; applies to the marks and the button alike
  y = y - 6
  local refreshLabel = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  refreshLabel:SetPoint("TOPLEFT", LEFT + 16, y - 5)
  refreshLabel:SetText(L["Rebuff with less than"])
  local ok, slider = pcall(CreateFrame, "Frame", nil, page, "MinimalSliderWithSteppersTemplate")
  if ok and slider and slider.Init then
    slider:SetWidth(200)
    slider:SetPoint("LEFT", refreshLabel, "LEFT", 210, 0)
    slider:Init(self.db.buffRefresh, 0, 15, 15, {
      [MinimalSliderWithSteppersMixin.Label.Right] = function(v)
        v = math.floor(v + 0.5)
        return v == 0 and L["Only if missing"] or L["%d min"]:format(v)
      end,
    })
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)

      if HK.showcaseBuffs then return end -- /kit shot: nothing is saved
      self.db.buffRefresh = math.floor(v + 0.5)
      self:RefreshBuffs()
    end, slider)
  else
    slider = nil
  end

  -- the group buff minimum: for classes with group buffs, greyed until you know one
  local afterRefresh = y
  local function band(top, height)
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("TOPLEFT", page, "TOPLEFT", 0, top)
    f:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, top)
    f:SetHeight(height)
    return f
  end
  local minLabel, groupSlider
  if hasGroup then
    local groupBand = band(afterRefresh - 32, 30)
    minLabel = groupBand:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    minLabel:SetPoint("TOPLEFT", LEFT + 16, -5)
    minLabel:SetText(L["Group buff minimum"])
    local okG, sg = pcall(CreateFrame, "Frame", nil, groupBand, "MinimalSliderWithSteppersTemplate")
    if okG and sg and sg.Init then
      sg:SetWidth(200)
      sg:SetPoint("LEFT", minLabel, "LEFT", 210, 0)
      sg:Init(self.db.groupBuffMin, 2, 5, 3, {
        [MinimalSliderWithSteppersMixin.Label.Right] = function(v)
          return L["%d people"]:format(math.floor(v + 0.5))
        end,
      })
      sg:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)

        if HK.showcaseBuffs then return end -- /kit shot: nothing is saved
        self.db.groupBuffMin = math.floor(v + 0.5)
        self:RefreshBuffs()
      end, sg)
      groupSlider = sg
    end
  end

  -- the two ways of being reminded, both fed by the list above
  -- Quick Buff in one row: Off, your group, or your group and your target; its key under
  -- it, greyed out while Quick Buff is off (nothing moves: rows jumping around read as unsettled)
  local reminders = band(afterRefresh - (hasGroup and 74 or 42), 134) -- (134: room for Where it shows)
  header(reminders, L["Quick Buff"], 0)
  local qbLabel = reminders:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  qbLabel:SetPoint("TOPLEFT", LEFT + 16, -27)
  qbLabel:SetText(L["Who it buffs"]) -- (under the Quick Buff title)
  local function qbMode()
    if not self.db.buffHelper then return "off" end
    return self.db.quickBuffTarget and "target" or "group"
  end
  local keyRow = CreateFrame("Frame", nil, reminders)
  keyRow:SetAllPoints()
  local keyLabel, showKey, placeLabel
  local function placeReminders()
    local on = qbMode() ~= "off"
    keyRow:SetAlpha(on and 1 or 0.5)
    -- the key's own refresh first (its text, and Clear only with a key set), then
    -- off greys every piece of it
    for _, c in ipairs({ keyRow:GetChildren() }) do
      if c.SetEnabled then c:SetEnabled(true) end
    end
    if showKey then showKey() end
    if not on then
      for _, c in ipairs({ keyRow:GetChildren() }) do
        if c.SetEnabled then c:SetEnabled(false) end
      end
    end
    if keyLabel then keyLabel:SetFontObject(on and "GameFontHighlight" or "GameFontDisable") end
    if placeLabel then placeLabel:SetFontObject(on and "GameFontHighlight" or "GameFontDisable") end
  end
  local okQ, qbDd = pcall(CreateFrame, "DropdownButton", nil, reminders, "WowStyle1DropdownTemplate")
  if okQ and qbDd then HK.searchQuickBuff = qbDd end -- (the settings search lights it up)
  if okQ and qbDd and qbDd.SetupMenu then
    qbDd:SetWidth(189) -- (edge to edge with the sliders' arrows)
    qbDd:SetPoint("LEFT", qbLabel, "LEFT", 214, 0)
    qbDd:SetupMenu(function(_, root)
      for _, c in ipairs({ { "off", L["Off"] }, { "group", L["Your group"] }, { "target", L["Your group and target"] } }) do
        root:CreateRadio(c[2], function() return qbMode() == c[1] end, function()
          if HK.showcaseBuffs then return end -- /kit shot: nothing is saved
          self.db.buffHelper = c[1] ~= "off"
          self.db.quickBuffTarget = c[1] == "target"
          placeReminders()
          self:RefreshBuffs()
          -- (in its own spot, its Move bar and Edit Mode box come and go with Quick Buff)
          if self.SyncTargetBars then self:SyncTargetBars() end
          if self.RefreshEditBoxes then self:RefreshEditBoxes() end
        end)
      end
    end)
    tip(qbDd, L["Quick Buff"], L["A button under your frames that casts the next missing buff. Works out of combat. With your target: a friendly player outside your group gets your buffs once your group has all of theirs."])
  end
  -- Where it shows: with your frames, or anywhere you like
  -- with its own Move bar, like Show your target in its own frame. Greyed with the key while Quick
  -- Buff is off (it lives in keyRow)
  placeLabel = keyRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  placeLabel:SetPoint("TOPLEFT", LEFT + 16, -61)
  placeLabel:SetText(L["Where it shows"])
  local okP, placeDd = pcall(CreateFrame, "DropdownButton", nil, keyRow, "WowStyle1DropdownTemplate")
  if okP and placeDd and placeDd.SetupMenu then
    HK.searchBuffPlace = placeDd -- (the settings search lights it up)
    placeDd:SetWidth(189) -- (edge to edge with the sliders' arrows)
    placeDd:SetPoint("LEFT", placeLabel, "LEFT", 214, 0)
    placeDd:SetupMenu(function(_, root)
      for _, c in ipairs({ { "frames", L["With your frames"] }, { "own", L["Anywhere you like"] } }) do
        root:CreateRadio(c[2], function() return (self.db.buffPlace or "frames") == c[1] end, function()
          if HK.showcaseBuffs then return end -- /kit shot: nothing is saved
          if (self.db.buffPlace or "frames") == c[1] then return end
          -- the first time: its own spot starts exactly where the button is now (nothing jumps)
          if c[1] == "own" and not self.db.buffPoint and not InCombatLockdown() then
            self:BuffAttachNow() -- (placed with the frames even with nothing to buff, then read)
            self.db.buffPoint = self:BuffCurrentSpot()
          end
          self.db.buffPlace = c[1] == "own" and "own" or nil
          self:BuffPlaceChanged()
        end)
      end
    end)
    tip(placeDd, L["Where it shows"], L["With your frames, the button stays next to them and moves with them. Anywhere you like gives it its own Move bar while this window is open, so you can drag it wherever you want, with a spot for each group size when your frames have a look per group size."])
  end
  keyLabel = keyRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  keyLabel:SetPoint("TOPLEFT", LEFT + 16, -95) -- (in line with the rows above: three equal rows)
  keyLabel:SetText(L["Keybind"])
  showKey = keyButton(keyRow, LEFT + 226, -90) -- (under the Where it shows dropdown)
  placeReminders()


  -- the space under Reminders: how this tab works, in three or four lines (like the Healing tab's);
  -- hidden if a long list (a paladin's blessings) leaves no room for it
  local guideTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  guideTitle:SetText(L["How it works"])
  local guideTexts = {
    cls == "PALADIN" and L["Pick a blessing per class, and Quick Buff casts it on whoever is missing it."]
      or L["Quick Buff casts the ticked buffs. Grayed ones unlock when you learn them."],
    L["|cffffd100Rebuff with less than|r renews a buff before it runs out."],
  }
  if hasGroup then
    guideTexts[#guideTexts + 1] = L["|cffffd100Group buff minimum|r casts the group version once that many people in your party or raid need it."]
  end
  guideTexts[#guideTexts + 1] = L["Missing buffs show as marks on your frames, with the Quick Buff button under them. Both work out of combat."]
  local guideLines = {}
  for i, text in ipairs(guideTexts) do
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(2)
    fs:SetText(text)
    guideLines[i] = fs
  end
  -- bottom-up from the window's bottom edge
  local last = #guideLines
  guideLines[last]:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 18, 60) -- (60: the Healing tab's gap above the "Found a bug" line)
  for i = last - 1, 1, -1 do guideLines[i]:SetPoint("BOTTOMLEFT", guideLines[i + 1], "TOPLEFT", 0, 6) end
  guideTitle:SetPoint("BOTTOMLEFT", guideLines[1], "TOPLEFT", 0, 8)
  local placeGuide
  placeGuide = function()
    -- a long page (a paladin's blessings): the window grows until the keybind row clears the
    -- "Found a bug" line at the bottom (Config.lua sizes the window from HK.settingsPageHeight)
    local keyBottom, pageBottom = keyLabel:GetBottom(), page:GetBottom()
    if keyBottom and pageBottom and HK.ArrangeGrid then
      local short = (pageBottom + 56) - keyBottom
      if short > 1 then
        HK.settingsPageHeight = (HK.settingsPageHeight or 0) + math.ceil(short)
        HK.ArrangeGrid()
        C_Timer.After(0, placeGuide)
        return
      end
    end
    local width = page:GetWidth() - 36
    for _, fs in ipairs(guideLines) do fs:SetWidth(width) end
    -- room check once laid out: keep clear of the keybind row and its note line
    -- (from the keybind row, the last control; 40 covers its note)
    local top, floor = guideTitle:GetTop(), keyLabel:GetBottom()
    local fits = not (top and floor) or top < floor - 40
    guideTitle:SetShown(fits)
    for _, fs in ipairs(guideLines) do fs:SetShown(fits) end
  end

  -- /kit shot: a level 60 priest who watches the usual raid buffs (Shadow Protection only when needed)
  local SHOT_BUFFS = { ["Power Word: Fortitude"] = true, ["Prayer of Fortitude"] = true,
    ["Divine Spirit"] = true, ["Prayer of Spirit"] = true, ["Inner Fire"] = true }
  refreshAll = function()
    local shot = HK.showcaseBuffs
    for _, cb in ipairs(checks) do
      -- buffs you haven't learned yet: unticked, greyed, and saying so (your choice is kept for
      -- when you learn them)
      local usable = shot or not cb.buff or self:BuffSpell(cb.buff)
      local on = cb.get()
      if shot and cb.buff then on = SHOT_BUFFS[cb.buff.name] or false end
      cb:SetChecked(usable and on)
      cb:SetEnabled(usable and true or false)
      cb.Text:SetFontObject(usable and "GameFontHighlight" or "GameFontDisable")
      -- (a row with alternatives names the one it will cast now: you may have learned the other)
      if cb.buff and cb.buff.any and cb.buff.name ~= "Armor" and not shot then cb.Text:SetText(self:Spell(castName(cb.buff))) end
    end
    placeReminders() -- (greys the key row when Quick Buff is off; on, it runs the key's own refresh)
    if slider then slider:SetValue(self.db.buffRefresh) end
    for _, fn in ipairs(blessingSyncs) do fn() end
    if groupSlider then groupSlider:SetValue(self.db.groupBuffMin) end
    -- the group buff minimum lights up once you know a group buff
    if groupSlider then
      local known = shot and true or false -- a boolean: the slider's SetEnabled refuses nil
      for _, buff in ipairs(list) do
        if buff.group and self:KnownBuff(buff.group.name) then known = true end
      end
      if groupSlider.SetEnabled then groupSlider:SetEnabled(known) end
      minLabel:SetFontObject(known and "GameFontHighlight" or "GameFontDisable")
    end
  end
  page:SetScript("OnShow", function()
    refreshAll()
    -- (here, not in a hook added earlier: this SetScript would replace it)
    C_Timer.After(0, placeGuide) -- positions are known one frame after showing
  end)
end
