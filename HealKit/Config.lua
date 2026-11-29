-- The setup window: a grid of click slots (mouse buttons and keys down the side x modifier keys
-- across the top, trimmed by the Keys menu).
--   Click an empty slot or right-click any slot for the picker: spells, Target, Menu, Macros, Clear.
--   Drag a spell in from the spellbook, or drag/click a spell slot to pick it up; dropping it on
--   another spell puts that one in your hand, dropping it on Target or Menu swaps the two.
-- Frames can be dragged around while this window is open.
local _, HK = ...
local L = HK.L

-- (inputs as rows and modifiers as columns, so up to 8 keys of your own fit; the window grows
-- for many keys)
local SLOT = 36
local COLW = 118
local ROWH = 52 -- (more air between rows: the default grid has 3 or 4 of them)
local LEFTW = 94
local TOP = 132 -- (Keys and Spellbook sit above the grid)
local CARD_ROW = 60 -- the Spell tooltip and Player tooltip lines, right under the grid (26 each, 8 between)

local cfg
local slots = {}
-- Two grids of the same slots: the Healing tab's (cdb.binds, what each click casts on a
-- friend) and the Target tab's Clicks on enemies (cdb.harmBinds, applied through the secure
-- template's harmbutton, Bindings.lua). harmView = the grid being used: set by each slot's own
-- handlers and by the two tabs, so picking up, dropping and the picker work on that grid's table
HK.harmView = false
local eslots = {} -- the Target tab's slots, same keys as slots
local function B()
  if HK.showcaseBinds then return HK.showcaseBinds end -- (/kit shot: the made-up friendly grid)
  if HK.harmView then return HK.cdb.harmBinds end
  return HK.cdb.binds
end
-- a removed key's slot put back (Keys menu): "harm:shift-" is the Enemies side's Shift slot
function HK.RestoreKeptSlot(prefix, key, v)
  local harm = prefix:match("^harm:(.*)$")
  if harm then HK.cdb.harmBinds[harm .. "k" .. key] = v else HK.cdb.binds[prefix .. "k" .. key] = v end
end
HK.previewChoice = 5

local function cursorSpell()
  local kind, a, b, c = GetCursorInfo()
  if kind ~= "spell" then return nil end
  if type(c) == "number" then return c end
  if C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
    local info = C_SpellBook.GetSpellBookItemInfo(a, b)
    return info and (info.spellID or info.actionID)
  end
end

-- Mac: "Command left click as right click" (Options > Keyboard) turns Cmd + left-click into a right
-- click before addons see it, so the Cmd / Left slot can never fire; every Cmd combo on
-- Left too, like Shift + Cmd (it arrives as Shift + Cmd + Right). Their prefixes end in "meta-"
local function cmdLeftBlocked(key)
  return key:find("meta%-1$") and HK.META and GetCVarBool and GetCVarBool("MacUseCommandLeftClickAsRightClick")
end

local function hasAtlas(name)
  return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- how the two cursor icons sit in a slot (Select: the game's pointer, Menu: the inspect cursor)
local CURSOR_LOOK = {
  ["Interface\\Cursor\\Point"] = { inset = 4, coords = { 0.02, 0.9, 0, 0.84 } },
  ["Interface\\Cursor\\Inspect"] = { inset = 4 },
  default = { inset = 5 },
}
local function refresh()
  if not cfg or not cfg:IsShown() then return end
  -- /kit shot can show a made-up setup (a raid priest's) without touching yours
  -- (both grids: Healing's from your clicks, the Target tab's from your clicks on enemies)
  local function paintSlots(list, binds, harm)
    for key, s in pairs(list) do
      local v = binds[key]
      local inherited -- (none: the enemy grid holds its own copies, SeedEnemyBinds)
      local name, sub, icon = HK:Describe(v or inherited)
      s.icon:SetTexture(icon or 134400)
      -- (Select and Menu wear the game's mouse cursors: drawn whole, the icons' crop and corner cut
      -- would clip the pointer's fingertip)
      local cursor = type(icon) == "string" and icon:find("^Interface\\Cursor\\") ~= nil
      -- (a cursor is a symbol, not a picture: smaller, with the slot's dark around it; each
      -- tuned by eye: the pointer's art has empty room under the hand, trimmed so it sits centered)
      local look = cursor and (CURSOR_LOOK[icon] or CURSOR_LOOK.default) or nil
      if look ~= s.hkCursor then
        s.hkCursor = look
        local inset = look and look.inset or 1
        s.icon:ClearAllPoints()
        s.icon:SetPoint("TOPLEFT", inset, -inset)
        s.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
        local c = look and look.coords or { 0, 1, 0, 1 }
        s.icon:SetTexCoord(c[1], c[2], c[3], c[4])
        -- (only when it changes: Select to Menu, both cursors, would remove it twice)
        local masked = look == nil
        if s.iconMask and masked ~= (s.hkMasked ~= false) then
          if masked then s.icon:AddMaskTexture(s.iconMask) else s.icon:RemoveMaskTexture(s.iconMask) end
        end
        s.hkMasked = masked
      end
      s.icon:SetShown((v or inherited) ~= nil)
      s.icon:SetAlpha(inherited and 0.45 or 1)
      s.label:SetText(name or "")
      s.label:SetAlpha(inherited and 0.6 or 1)
      if inherited then sub = L["Healing"] end -- ("From Healing" doesn't fit in the slot)
      -- a slot the suggestions just changed says "New" on its second line, in place of the rank (which
      -- comes back once you hover it), in the same green as the "slots upgraded" note by Reset
      local blocked = cmdLeftBlocked(key) and not HK.showcaseBinds
      s:SetAlpha(blocked and 0.4 or 1)
      local new = not harm and not HK.showcaseBinds and HK.cdb.newKeys and HK.cdb.newKeys[key]
      if new and v then
        s.sub:SetText("|cff99e699" .. L["New"] .. "|r")
      else
        s.sub:SetText(sub or "")
      end
    end
  end
  paintSlots(slots, HK.showcaseBinds or HK.cdb.binds, false)
  paintSlots(eslots, HK.cdb.harmBinds or {}, true)
  if cfg.selfCastCheck then cfg.selfCastCheck() end
  -- what changed by itself this session (a new rank or spell learned), next to Reset
  if cfg.upgradeLine then
    local notes = HK.upgradeNotes or {}
    if #notes == 1 then
      cfg.upgradeLine:SetText(notes[1])
    elseif #notes > 1 then
      cfg.upgradeLine:SetFormattedText(L["%d slots upgraded to new spells, marked New."], #notes)
    else
      cfg.upgradeLine:SetText("")
    end
  end
end
HK.RefreshConfig = refresh

local function setBind(key, v)
  if HK.showcaseBinds then return end -- /kit shot: the grid is make-believe, nothing changes yours
  -- anything you place yourself is yours, even a suggested spell you moved
  if v and v.suggested then v = { kind = v.kind, name = v.name, id = v.id } end
  B()[key] = v
  -- your own change: suggestions never touch this slot again (the Enemies side has none)
  if not HK.harmView then HK.cdb.touched[key] = true end
  HK:HintDone("slots")
  -- in combat this queues; the window's combat banner already says so
  HK:ApplyBindings()
  -- rank text can arrive a moment after a spell is first looked up
  C_Timer.After(0.3, refresh)
end

-- "In your hand": a spell rides the real game cursor (you see its icon move with the mouse).
-- Target and Menu can't ride the game cursor (it only holds spells), so they ride our own: a small
-- icon that follows the mouse, dropped with a click or at the end of a drag, like a spell.
local origin -- slot the binding in your hand came from, so a cancel or a swap can use it
local heldOther -- Target or Menu in your hand (our own cursor), else nil
local follower, slotUnderMouse, dropHeld, throwHeld -- (set up below; the drop needs dropInto)
-- the game's own pick-up and put-down sounds for an action icon, as with spells
-- (by number when the name is missing: the pick-up one doesn't play on Forever)
local function iconSound(drop)
  local kit = SOUNDKIT and (drop and SOUNDKIT.IG_ABILITY_ICON_DROP or SOUNDKIT.IG_ABILITY_ICON_PICKUP)
  PlaySound(kit or (drop and 838 or 837))
end
local function showFollower(v)
  iconSound(false)
  if not follower then
    follower = CreateFrame("Frame", nil, UIParent)
    follower:SetFrameStrata("TOOLTIP")
    follower:SetSize(28, 28)
    -- the icon in hand looks like a slot: the slot's dark background and frame, so Select
    -- and Menu, drawn with the game's transparent cursors, don't float bare under the mouse
    follower.box = CreateFrame("Frame", nil, follower)
    follower.box:SetSize(32, 32)
    local bg = follower.box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if hasAtlas("ui-hud-actionbar-iconframe-slot") then bg:SetAtlas("ui-hud-actionbar-iconframe-slot")
    else bg:SetColorTexture(0, 0, 0, 0.85) end
    follower.tex = follower.box:CreateTexture(nil, "ARTWORK")
    if hasAtlas("UI-HUD-ActionBar-IconFrame") then
      local border = follower.box:CreateTexture(nil, "OVERLAY")
      border:SetAtlas("UI-HUD-ActionBar-IconFrame")
      border:SetPoint("TOPLEFT")
      border:SetSize(32 * 46 / 45, 32)
    end
    follower:SetScript("OnUpdate", function(self)
      -- our icon follows the mouse with its top-left corner at the pointer, so the game's gold
      -- pointer sits on its corner like on a held spell (SetCursor shows nothing)
      local x, y = GetCursorPosition()
      local k = UIParent:GetEffectiveScale()
      self.box:ClearAllPoints()
      self.box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / k - 2, y / k + 2)
      -- a drag that started on a slot ends where the button is let go
      if self.dragging and not IsMouseButtonDown("LeftButton") then
        self.dragging = nil
        local target = slotUnderMouse and slotUnderMouse()
        if target and dropHeld then dropHeld(target.key) end
      end
      -- a right-click anywhere but a slot throws it away, like a spell on the game's cursor; a
      -- left-click outside keeps it, as with spells
      local down = IsMouseButtonDown("RightButton")
      if down and not self.wasDown and not self.dragging and not (slotUnderMouse and slotUnderMouse()) then
        if throwHeld then throwHeld() end
      end
      self.wasDown = down
    end)
  end
  local _, _, icon = HK:Describe(v)
  follower.tex:SetTexture(icon)
  -- (sized like in a slot: a cursor smaller, trimmed the same way; a picture whole, 1 px in)
  local look = type(icon) == "string" and icon:find("^Interface\\Cursor\\") and (CURSOR_LOOK[icon] or CURSOR_LOOK.default) or nil
  local inset = look and math.max(2, math.floor(look.inset * 32 / SLOT + 0.5)) or 1
  follower.tex:ClearAllPoints()
  follower.tex:SetPoint("TOPLEFT", inset, -inset)
  follower.tex:SetPoint("BOTTOMRIGHT", -inset, inset)
  local c = look and look.coords or { 0, 1, 0, 1 }
  follower.tex:SetTexCoord(c[1], c[2], c[3], c[4])
  follower.wasDown = IsMouseButtonDown("RightButton")
  follower:Show()
end
local function hideFollower()
  if follower and follower:IsShown() then
    follower.dragging = nil
    follower:Hide()
  end
end

-- the binding riding the cursor, so a "highest rank" binding stays one when you move it
local cursorValue, cursorId

-- put a spell binding on the cursor; false if the game wouldn't pick it up
local function hold(v)
  ClearCursor()
  cursorValue, cursorId = nil, nil
  if v.kind ~= "spell" then return false end
  local id = HK:SpellID(v)
  local pickup = C_Spell and C_Spell.PickupSpell or PickupSpell
  pcall(pickup, id)
  if not cursorSpell() then return false end
  cursorValue, cursorId = v, id
  return true
end

local function inHand()
  if heldOther then return heldOther end
  -- a macro dragged from the game's macro window (it comes as an index: keep the name)
  local kind, index = GetCursorInfo()
  if kind == "macro" then
    local name = GetMacroInfo(index)
    return name and { kind = "macro", name = name } or nil
  end
  local id = cursorSpell()
  if not id then return nil end
  if id == cursorId then return cursorValue end
  return HK:BindingForSpell(id)
end

local function pickUp(key)
  local v = B()[key]
  if not v then return false end
  -- Target or Menu: into our own hand. In a fight a spell too: the game blocks addons from putting
  -- a spell on its cursor then ("Interface action failed"), and our hand looks the same
  if v.kind ~= "spell" or InCombatLockdown() then
    setBind(key, nil)
    heldOther = v
    showFollower(v)
    origin = key
    return true
  end
  setBind(key, nil)
  if not hold(v) then
    setBind(key, v)
    return false
  end
  origin = key
  return true
end

-- drop the spell in your hand into a slot. A spell that was there comes into your hand; Target or
-- Menu moves to the slot your spell came from (when that slot is free).
local function dropInto(key)
  local v = inHand()
  if not v then return false end
  -- the Enemies side takes no heals or buffs (the picker doesn't list them; a drag from the spellbook
  -- could still bring one): it stays in your hand, nothing changes
  if HK.harmView and not HK.showcaseBinds and v.kind == "spell" then
    local id = HK:SpellID(v)
    local helps = id and C_Spell.IsSpellHelpful and C_Spell.IsSpellHelpful(id)
    local hurts = id and C_Spell.IsSpellHarmful and C_Spell.IsSpellHarmful(id)
    if helps and not hurts then
      HK:Print(L["heals and buffs can't go in Clicks on enemies."])
      return true
    end
  end
  ClearCursor()
  cursorValue, cursorId = nil, nil
  if heldOther then iconSound(true) end
  heldOther = nil
  hideFollower()
  local from = origin
  origin = nil
  local displaced = B()[key]
  setBind(key, v)
  if displaced then
    -- what was there comes into your hand, whatever it is (a spell on the game cursor, Target or
    -- Menu on ours), so you can put it somewhere else
    if displaced.kind == "spell" and not InCombatLockdown() and hold(displaced) then
      origin = from
    elseif displaced.kind ~= "spell" or InCombatLockdown() then
      heldOther = displaced
      showFollower(displaced)
      origin = from
    elseif from and not B()[from] then
      setBind(from, displaced)
    end
  end
  return true
end

local function cancelHand()
  local v = inHand()
  -- (put back only what came out of a slot: our own hand, or the very spell picked up from it, never
  -- something else the cursor took meanwhile, like a heal from the spellbook over an enemy slot)
  local held, picked = heldOther, cursorValue
  ClearCursor()
  cursorValue, cursorId = nil, nil
  heldOther = nil
  hideFollower()
  if v and origin and not B()[origin] and (held or v == picked) then setBind(origin, v) end
  origin = nil
end
dropHeld = function(key) dropInto(key) refresh() end
throwHeld = function()
  iconSound(true) -- (the same put-down sound as a drop on a slot)
  heldOther, origin = nil, nil
  hideFollower()
  refresh()
end
slotUnderMouse = function()
  for _, sl in pairs(slots) do
    if sl:IsVisible() and sl:IsMouseOver() then return sl end
  end
  for _, sl in pairs(eslots) do
    if sl:IsVisible() and sl:IsMouseOver() then return sl end
  end
end

-- a confirmation inside HealKit's window: the window dimmed, a small trimmed panel centered on it
-- with the question and two buttons; it closes with its tab (owner) or the window (Blizzard's
-- popup sits in the middle of the screen, away from the window)
local veil
-- area: dim only that part of the window (a Frames section's settings, so it's plain what
-- Reset touches); the whole window otherwise
function HK:HideConfirm() if veil then veil:Hide() end end
function HK:Confirm(owner, text, okLabel, onAccept, area)
  local cfg = HealKitConfig
  if not cfg then return end
  if not veil then
    veil = CreateFrame("Frame", nil, cfg)
    veil:SetAllPoints()
    veil:EnableMouse(true) -- (clicks stop here while it's open)
    local dim = veil:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.55)
    local box = CreateFrame("Frame", nil, veil)
    box:SetWidth(360)
    box:SetPoint("CENTER", 0, 20)
    HK:AddTrim(box, 0.92)
    veil.box = box
    veil.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    veil.text:SetPoint("TOP", 0, -18)
    veil.text:SetWidth(324) -- (a fixed width: measured while hidden, anchors give one line)
    veil.text:SetJustifyH("CENTER")
    veil.text:SetSpacing(2)
    veil.yes = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    veil.yes:SetSize(120, 22)
    veil.yes:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -6, 16)
    veil.yes:SetScript("OnClick", function() veil:Hide() if veil.onAccept then veil.onAccept() end end)
    local no = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    no:SetSize(120, 22)
    no:SetPoint("BOTTOMLEFT", box, "BOTTOM", 6, 16)
    no:SetText(L["Cancel"])
    no:SetScript("OnClick", function() veil:Hide() end)
    cfg:HookScript("OnHide", function() veil:Hide() end)
    veil:Hide()
  end
  veil:ClearAllPoints()
  veil:SetAllPoints(area or cfg)
  veil.box:ClearAllPoints()
  veil.box:SetPoint("CENTER", 0, area and 0 or 20)
  veil:SetFrameLevel(cfg:GetFrameLevel() + 60)
  veil.onAccept = onAccept
  veil.yes:SetText(okLabel or L["Reset"])
  -- (room first, then the text's real height once shown, or a long question is cut to "...")
  veil.text:SetHeight(400)
  veil.text:SetText(text)
  veil:Show()
  local h = veil.text:GetStringHeight()
  veil.text:SetHeight(h + 2)
  veil.box:SetHeight(math.max(96, h + 72))
  if owner and not owner.hkConfirmHooked then
    owner.hkConfirmHooked = true
    owner:HookScript("OnHide", function() veil:Hide() end) -- (another tab: cancelled)
  end
  veil:Show()
end

-- "PRIEST" -> "Priest", the spelling Blizzard's ClassIcon_ files use
function HK:ClassFileName()
  local _, token = UnitClass("player")
  token = token or "PRIEST"
  return token:sub(1, 1) .. token:sub(2):lower()
end


-- your spellbook as menu data: one group per spellbook tab, one entry per spell, its ranks inside.
-- Lower ranks only appear if the game's "show all spell ranks" option is on, same as the book.
local function spellbookGroups(harm)
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo) then return {} end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local spellType = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
  local groups = {}
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide then
      local spells, byName = {}, {}
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local info = SB.GetSpellBookItemInfo(idx, bank)
        -- damage spells (Smite, Shadow Word: Pain) make no sense on a friendly frame; heals, buffs
        -- and no-target spells like Psychic Scream stay. A spell that both hurts and heals (Holy Nova,
        -- Penance) counts as a heal
        local harmful = info and info.spellID and C_Spell.IsSpellHarmful and C_Spell.IsSpellHarmful(info.spellID)
          and not (C_Spell.IsSpellHelpful and C_Spell.IsSpellHelpful(info.spellID))
          and info.name ~= HK:Spell("Holy Nova") and info.name ~= HK:Spell("Penance")
        -- the Enemies side lists the other way round: everything but the spells that only
        -- help (heals and buffs can't land on an enemy). Spells that do both, like Dispel Magic or
        -- Holy Nova, and no-target ones like Psychic Scream, are on both sides
        local onlyHelps = info and info.spellID and C_Spell.IsSpellHelpful and C_Spell.IsSpellHelpful(info.spellID)
          and not (C_Spell.IsSpellHarmful and C_Spell.IsSpellHarmful(info.spellID))
        local skip = harm and onlyHelps or (not harm and harmful)
        if info and info.spellID and not info.isPassive and not skip
          and (not spellType or info.itemType == spellType) then
          local entry = byName[info.name]
          if not entry then
            entry = { name = info.name, ranks = {} }
            byName[info.name] = entry
            spells[#spells + 1] = entry
          end
          entry.ranks[#entry.ranks + 1] = { id = info.spellID, sub = info.subName }
        end
      end
      if #spells > 0 then groups[#groups + 1] = { name = line.name, spells = spells, icon = line.iconID } end
    end
  end
  return groups
end

-- a menu line with its icon in front, like the macro list (spells, their spellbook tab and
-- the three actions)
local function withIcon(icon, text)
  if not icon then return text end
  return "|T" .. tostring(icon) .. ":16:16|t " .. text
end
local function spellIcon(id)
  local info = id and C_Spell.GetSpellInfo(id)
  return info and info.iconID
end

local function addSpellMenus(root, key)
  local function bind(v) return function() setBind(key, v); refresh() end end
  local groups = HK.showcaseBinds and HK:ShowcaseBook() or spellbookGroups(HK.harmView)
  for _, group in ipairs(groups) do
    local groupMenu = root:CreateButton(withIcon(group.icon, group.name))
    for _, spell in ipairs(group.spells) do
      local highest = { kind = "spell", name = spell.name }
      if #spell.ranks == 1 then
        groupMenu:CreateButton(withIcon(spellIcon(spell.ranks[1] and spell.ranks[1].id), spell.name), bind(highest))
      else
        local spellMenu = groupMenu:CreateButton(withIcon(spellIcon(spell.ranks[#spell.ranks].id), spell.name))
        spellMenu:CreateButton(L["Highest rank"], bind(highest))
        spellMenu:CreateDivider()
        for n, r in ipairs(spell.ranks) do
          spellMenu:CreateButton((r.sub and r.sub ~= "") and r.sub or L["Rank %d"]:format(n), bind({ kind = "spell", id = r.id }))
        end
      end
    end
  end
end

-- right-click on a slot: Blizzard's own context menu, your spells plus the non-spell actions
local function openSlotMenu(slot)
  local key = slot.key
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    setBind(key, nil)
    return
  end
  MenuUtil.CreateContextMenu(slot, function(_, root)
    -- Actions first, then your spells, then macros
    root:CreateTitle(L["Actions"])
    local function actionIcon(kind) local _, _, icon = HK:Describe({ kind = kind }) return icon end
    root:CreateButton(withIcon(actionIcon("target"), L["Select the player"]), function() setBind(key, { kind = "target" }); refresh() end)
    root:CreateButton(withIcon(actionIcon("menu"), L["Open the player menu"]), function() setBind(key, { kind = "menu" }); refresh() end)
    root:CreateButton(withIcon(actionIcon("assist"), L["Assist the player"]), function() setBind(key, { kind = "assist" }); refresh() end)
    root:CreateDivider()
    root:CreateTitle(L["Spells"])
    addSpellMenus(root, key)
    root:CreateDivider()
    -- your own macros, account-wide first then this character's, as in the game's macro window
    local macros = root:CreateButton(L["Macros"])
    local numAccount, numChar = GetNumMacros()
    local first = (MAX_ACCOUNT_MACROS or 120) + 1
    local any = false
    local function add(i)
      local name = GetMacroInfo(i)
      if not name then return end
      any = true
      macros:CreateButton("|T" .. HK:MacroIcon(name) .. ":16:16|t " .. name, function()
        setBind(key, { kind = "macro", name = name }); refresh()
      end)
    end
    for i = 1, numAccount or 0 do add(i) end
    for i = first, first + (numChar or 0) - 1 do add(i) end
    if not any then macros:CreateTitle(L["No macros yet"]) end
    macros:CreateDivider()
    macros:CreateButton(L["Open the macro window"], function() if ShowMacroFrame then ShowMacroFrame() end end)
    if B()[key] then
      root:CreateDivider()
      root:CreateButton(L["Clear"], function() setBind(key, nil); refresh() end)
    end
  end)
end

local function onSlotClick(self, button)
  HK.harmView = self.harm and true or false
  if button == "RightButton" then
    if inHand() then cancelHand() else openSlotMenu(self) end
  elseif not dropInto(self.key) then
    -- a spell, Target or Menu gets picked up; an empty slot opens the same picker as right-click
    if not pickUp(self.key) then openSlotMenu(self) end
  end
  refresh()
end

local function onSlotDragStart(self)
  HK.harmView = self.harm and true or false
  if not inHand() then
    pickUp(self.key)
    if heldOther and follower then follower.dragging = true end -- (dropped on release, see showFollower)
  end
  refresh()
end

local function onSlotReceiveDrag(self)
  HK.harmView = self.harm and true or false
  dropInto(self.key)
  refresh()
end

local function onSlotEnter(self)
  HK.harmView = self.harm and true or false
  -- seen: drop the "New" tag
  if not HK.showcaseBinds and not HK.harmView and HK.cdb.newKeys and HK.cdb.newKeys[self.key] then
    HK.cdb.newKeys[self.key] = nil
    refresh()
  end
  local v = B()[self.key]
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if v and v.kind == "spell" then
    GameTooltip:SetSpellByID(HK:SpellID(v) or (v.showcase and HK.SPELL_IDS[v.name]) or 0)
  elseif v and v.kind == "macro" then
    GameTooltip:AddLine(v.name)
    -- the slot's mouse button ("shift-2" -> 2; hover keys and the wheel have none) and column, for
    -- [btn:N] and [mod:shift]: "alt-shift-1" -> 1 and "alt-shift" (combos: every key counts)
    local prefix, input = HK:SplitSlot(self.key)
    local words, notes = HK:MacroWords(v.name, tonumber(input), prefix:sub(1, -2))
    if words then
      -- what the macro does, in words, line by line: green is what lands on the player you click
      local COLORS = { green = { 0.43, 0.83, 0.43 }, normal = { 0.9, 0.9, 0.9 }, dim = { 0.6, 0.6, 0.6 }, warn = { 1, 0.5, 0.25 } }
      for _, w in ipairs(words) do
        local rgb = COLORS[w.color] or COLORS.normal
        GameTooltip:AddLine(w.text, rgb[1], rgb[2], rgb[3], true)
      end
      for _, n in ipairs(notes) do GameTooltip:AddLine(n, 1, 0.82, 0, true) end
      -- the macro as you wrote it, dim at the bottom: to check what HealKit read
      local _, _, body = HK:MacroInfo(v.name)
      if body and body ~= "" then
        GameTooltip:AddLine(" ")
        for line in (body .. "\n"):gmatch("(.-)\r?\n") do
          if line ~= "" then GameTooltip:AddLine(line, 0.5, 0.5, 0.5, true) end
        end
      end
    else
      GameTooltip:AddLine(L["This macro no longer exists: pick another one."], 1, 0.5, 0.25, true)
    end
  elseif v then
    GameTooltip:AddLine((HK:Describe(v)))
    -- what the two non-spell slots do
    if v.kind == "target" then
      GameTooltip:AddLine(L["Makes the player you click your target."], 0.9, 0.9, 0.9, true)
    elseif v.kind == "menu" then
      GameTooltip:AddLine(L["Opens the menu of the player you click: invite, inspect, trade, whisper and more."], 0.9, 0.9, 0.9, true)
    elseif v.kind == "assist" then
      GameTooltip:AddLine(L["Targets what the player you click is targeting, like the tank's enemy."], 0.9, 0.9, 0.9, true)
    end
  elseif HK.harmView and not HK.showcaseBinds then
    -- the Target tab's grid: an empty slot does nothing on an enemy
    GameTooltip:AddLine(L["Empty"])
    GameTooltip:AddLine(L["Does nothing on enemies."], 0.9, 0.9, 0.9, true)
  else
    GameTooltip:AddLine(L["Empty"])
  end
  if v and v.suggested then
    GameTooltip:AddLine(L["Suggested: upgrades as you learn new spells, until you change it."], 0.43, 0.83, 0.43, true)
  end
  if cmdLeftBlocked(self.key) then
    GameTooltip:AddLine(L["Your Mac turns Cmd + left-click into a right-click, so this slot can't be used. Turn off \"Command left click as right click\" in Options > Keyboard to use it."], 1, 0.5, 0.25, true)
  end
  -- how slots work: only on an empty one, where you wonder what to do (on every slot it would bury
  -- what the slot holds); the window's subtitle says it once for all
  if not v then
    GameTooltip:AddLine(L["Click an empty slot or right-click any slot to pick a spell, a macro, Target or Menu. Drag spells and macros here, or between slots."], 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

-- slots wear the action bar's art, so they read as "a button you put a spell on"
local function createSlot(parent, key, x, y, harm)
  local s = CreateFrame("Button", nil, parent)
  s:SetSize(SLOT, SLOT)
  s:SetPoint("TOPLEFT", x, y)
  s.key = key
  local bg = s:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  if hasAtlas("ui-hud-actionbar-iconframe-slot") then bg:SetAtlas("ui-hud-actionbar-iconframe-slot")
  else bg:SetColorTexture(0, 0, 0, 0.5) end
  s.icon = s:CreateTexture(nil, "ARTWORK")
  s.icon:SetPoint("TOPLEFT", 1, -1)
  s.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  -- the whole icon, like Blizzard's own action buttons (a crop makes every slot look more
  -- zoomed in than the same spell on your action bars)
  s.icon:SetTexCoord(0, 1, 0, 1)
  s.hkCursor = nil -- (a spell icon, corner-cut; cursors are smaller and uncut, see refresh)
  -- corners cut to sit under the slot art's rounded frame (square icon corners poke out of
  -- it; Blizzard's action-button mask, made for its own inset, draws a dark ring): HealKit's 45-degree
  -- cut at 12.5% of the slot (IconCut12 stretched), about the frame's corner
  if HK.IconCutFile then
    local mask = s:CreateMaskTexture()
    s.iconMask = mask
    mask:SetTexture(HK.IconCutFile(12), "CLAMPTOWHITE", "CLAMPTOWHITE")
    mask:SetAllPoints(s.icon)
    s.icon:AddMaskTexture(mask)
  end
  if hasAtlas("UI-HUD-ActionBar-IconFrame") then
    local border = s:CreateTexture(nil, "OVERLAY")
    border:SetAtlas("UI-HUD-ActionBar-IconFrame")
    border:SetPoint("TOPLEFT")
    border:SetSize(SLOT * 46 / 45, SLOT * 45 / 45)
  end
  local hl = s:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  if hasAtlas("UI-HUD-ActionBar-IconFrame-Mouseover") then hl:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
  else hl:SetColorTexture(1, 1, 1, 0.15) end
  s.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  s.label:SetPoint("TOPLEFT", s, "TOPRIGHT", 5, -3)
  s.label:SetWidth(COLW - SLOT - 15) -- (10 of air before the next column)
  s.label:SetJustifyH("LEFT")
  -- a long name like Power Word: Shield wraps to a second line (the rows have room for it), and
  -- only past two lines ends in "...": the slot's tooltip has it in full
  s.label:SetWordWrap(true)
  if s.label.SetMaxLines then s.label:SetMaxLines(2) end
  s.sub = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  s.sub:SetPoint("TOPLEFT", s.label, "BOTTOMLEFT", 0, -2)
  s.sub:SetWidth(COLW - SLOT - 15)
  s.sub:SetJustifyH("LEFT")
  s.sub:SetWordWrap(false)
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:SetScript("OnClick", onSlotClick)
  s:RegisterForDrag("LeftButton")
  s:SetScript("OnDragStart", onSlotDragStart)
  s:SetScript("OnReceiveDrag", onSlotReceiveDrag)
  s:SetScript("OnEnter", onSlotEnter)
  s:SetScript("OnLeave", function() GameTooltip:Hide() end)
  s.harm = harm or nil
  if harm then eslots[key] = s else slots[key] = s end
end

local function text(parent, template, value, point, x, y)
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  fs:SetPoint(point, x, y)
  fs:SetText(value)
  return fs
end

-- the little mouse icons before Left, Middle and Right (by button number). Left and Right are the
-- game's; it has no middle click, so Middle has HealKit's own, made from the game's wheel icon in
-- the same style (tools/make_mouse_middle.py)
local MOUSE_ATLAS = { "housing-hotkey-icon-leftclick", "housing-hotkey-icon-rightclick" }
local MOUSE_MIDDLE = "Interface\\AddOns\\HealKit\\Media\\MouseMiddle"

-- a row's name on the left edge. mouse = the mouse button number (1-3
-- get the little mouse icons before the name), nil for hover inputs; a long name (a key, the
-- French wheel) takes two lines, then ends in "..."
local function rowLabel(page, mouse, inp)
  local h = { fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal") }
  h.fs:SetText(inp.label)
  h.fs:SetJustifyH("LEFT")
  local atlas = mouse and MOUSE_ATLAS[mouse]
  if (atlas and hasAtlas(atlas)) or mouse == 3 then
    h.icon = page:CreateTexture(nil, "ARTWORK")
    if mouse == 3 then h.icon:SetTexture(MOUSE_MIDDLE) else h.icon:SetAtlas(atlas) end
    h.icon:SetSize(16, 16)
    h.icon:SetPoint("RIGHT", h.fs, "LEFT", -3, 0)
  end
  h.fs:SetWidth(LEFTW - 24 - (h.icon and 19 or 0))
  h.fs:SetWordWrap(true)
  if h.fs.SetMaxLines then h.fs:SetMaxLines(2) end
  return h
end

-- the window never gets smaller than this, so every tab (Buffs is the tallest) fits with room
-- to spare and switching tabs never resizes it (four columns of 124, seven rows of 48)
local MIN_W, MIN_GRID_H = 586, 7 * 48 - 28 -- (the grid gets 28 less: Keys sits above it)

-- Solo, then Forever's group sizes: dungeons 5, raids 10/20/40, battlegrounds 10/15/40
local PREVIEW_SIZES = { 1, 5, 10, 15, 20, 40 }

local function previewLabel(n)
  return n == 1 and L["Solo"] or L["%d players"]:format(n)
end
-- the sizes the preview offers: all of them, or with a layout per group size only the ones of
-- the tab being edited (the tab picks the layout, the menu only the raid's size)
local function previewSizes()
  if not (HK.db and HK:PerGroupShown()) then return PREVIEW_SIZES end
  local editing = HK:EditingLayout()
  if editing == "solo" then return { 1 } end
  if editing == "party" then return { 5 } end
  if editing == "raid10" then return { 10 } end
  if editing == "raid20" then return { 15, 20 } end
  if editing == "raid40" then return { 40 } end
  return { 10, 15, 20, 40 }
end

-- Groups side by side changed while the preview has too few groups to show it (Solo, a party, or no
-- more groups than the number picked): the preview shows the biggest size of the look being edited
function HK:ShowLinesPreview()
  local across = self:GroupsAcross()
  local groups = self.previewChoice and math.ceil(self.previewChoice / 5) or 0
  if not self.previewChoice or (groups > 1 and (across == 0 or groups > across)) then return end
  local sizes = previewSizes()
  local big = sizes[#sizes]
  if big <= self.previewChoice then return end
  self.previewChoice = big
  if big > 5 then self.raidPreview = big end
  -- (a fight paused the preview: it comes back at this size; no preview showing: only the menu changes)
  if self.previewPaused then self.previewPaused = big
  elseif (self.preview or 0) > 0 then self:SetPreview(big) end
  if self.SyncSettingsPages then self:SyncSettingsPages() end
end

-- Blizzard's dropdown; if this client lacks it, fall back to plain buttons
local function previewControl(row, x)
  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, row, "WowStyle1DropdownTemplate")
  if ok and dd and dd.SetupMenu then
    HK.previewDropdown = dd
    dd:HookScript("OnMouseDown", function() HK:HintDone("layout_inside") end)
    dd:SetWidth(140)
    dd:SetPoint("TOPLEFT", x, 0)
    dd:SetupMenu(function(_, root)
      for _, n in ipairs(previewSizes()) do
        root:CreateRadio(previewLabel(n), function() return HK.previewChoice == n end, function()
          HK.previewChoice = n
          if n > 5 then HK.raidPreview = n end
          HK:SetPreview(n)
          if HK.SyncSettingsPages then HK:SyncSettingsPages() end
        end)
      end
    end)
    return
  end
  for i, n in ipairs(PREVIEW_SIZES) do
    local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(42, 22)
    b:SetPoint("TOPLEFT", x + (i - 1) * 44, 0)
    b:SetText(n == 1 and L["Solo"] or tostring(n))
    b:SetScript("OnClick", function() HK.previewChoice = n; HK:SetPreview(n) end)
  end
end

local function build()
  -- Blizzard's own window template (the Friends window uses it): on Forever it comes with the
  -- copper frame art, title bar, close button and the round portrait, so we match the game
  cfg = CreateFrame("Frame", "HealKitConfig", UIParent, "ButtonFrameTemplate")
  -- the X closes us with a plain Hide: Blizzard's own path (HideUIPanel) goes through its secure
  -- panel manager, which an addon window may not drive in combat ("Interface action failed")
  cfg.onCloseCallback = function() cfg:Hide() return false end
  cfg:SetPoint("CENTER", 0, 60)
  cfg:SetFrameStrata("DIALOG")
  -- a top-level window like Blizzard's: opened or clicked, it comes in front of other windows as a
  -- whole (not some of its pieces in front of another addon's window and some behind)
  cfg:SetToplevel(true)
  cfg:HookScript("OnShow", function(self) self:Raise() end)
  -- Esc closes it, like Blizzard's windows (and the welcome card). While "Add a key..." waits for a
  -- key, the capture box takes Esc first and only cancels that
  tinsert(UISpecialFrames, "HealKitConfig")
  cfg:SetTitle("HealKit")
  -- center the title on the whole window, like Blizzard's windows
  if cfg.TitleContainer then
    cfg.TitleContainer:ClearAllPoints()
    cfg.TitleContainer:SetPoint("TOPLEFT", 24, -1)
    cfg.TitleContainer:SetPoint("TOPRIGHT", -24, -1)
  end
  -- portrait version: the shield a bit smaller and centered
  cfg:SetPortraitToAsset("Interface\\AddOns\\HealKit\\Media\\LogoPortrait")
  -- Blizzard's default spot (62 px at -5, 7) isn't quite centered in Forever's copper ring; tuned
  -- with the symmetric cross, which shows any offset
  if cfg.SetPortraitTextureSizeAndOffset then cfg:SetPortraitTextureSizeAndOffset(62, -6, 9) end
  -- no buttons along the bottom: stretch the dark inner panel down over the template's button strip
  if cfg.Inset then
    cfg.Inset:ClearAllPoints()
    cfg.Inset:SetPoint("TOPLEFT", 4, -60)
    cfg.Inset:SetPoint("BOTTOMRIGHT", -6, 4)
  end
  cfg:EnableMouse(true)
  cfg:SetMovable(true)
  cfg:SetClampedToScreen(true)
  cfg:RegisterForDrag("LeftButton")
  cfg:SetScript("OnDragStart", cfg.StartMoving)
  cfg:SetScript("OnDragStop", cfg.StopMovingOrSizing)

  -- pages, switched by icon tabs down the right edge like Forever's Professions window
  local clicks = CreateFrame("Frame", nil, cfg)
  clicks:SetAllPoints()
  local framesPage = CreateFrame("Frame", nil, cfg)
  framesPage:SetAllPoints()
  framesPage:Hide()
  HK:BuildFramesPage(framesPage)
  -- the preview lives on Layout and Display only, the two tabs about how frames look; it comes
  -- back at the last size picked there. Healing and Buffs show just your real frames.
  local previewRow
  local previewWanted = false
  -- the preview size menu: hidden with a layout per group size when the look has one size (Solo,
  -- Party, raids up to 10 and up to 40: the size menu says it); shown for a raid up to 20 (15 or 20)
  HK.UpdatePreviewRow = function()
    if not previewRow then return end
    local single = HK:PerGroupShown() and #previewSizes() <= 1
    -- (and not with Show frames on Never: there's nothing to preview)
    previewRow:SetShown(previewWanted and not single and HK.db.showFrames ~= "never")
  end
  local function showPreview(on)
    previewWanted = on
    HK:SetPreview(on and HK.previewChoice or 0)
    HK.UpdatePreviewRow()
  end
  -- after a fight pauses the preview (Core.lua), it comes back only if you're still on these tabs
  HK.WantsPreview = function() return cfg:IsShown() and previewWanted end
  local buffs = CreateFrame("Frame", nil, cfg)
  buffs:SetAllPoints()
  buffs:Hide()
  HK:BuildBuffsPage(buffs)
  -- /kit shot: the Buffs tab as a level 60 paladin, on any character (Showcase.lua). A second page
  -- built as a paladin covers the real one; the header and tab icons follow. Nothing is saved.
  local palBuffs
  HK.ShowcasePaladin = function(on)
    HK.showcasePaladin = on or nil
    if on and not palBuffs then
      palBuffs = CreateFrame("Frame", nil, cfg)
      palBuffs:SetAllPoints()
      palBuffs:SetFrameLevel(buffs:GetFrameLevel() + 20)
      palBuffs:EnableMouse(true) -- (the real page under it would keep its tooltips and clicks)
      palBuffs:Hide()
      HK:BuildBuffsPage(palBuffs, "PALADIN")
      buffs:HookScript("OnShow", function() palBuffs:SetShown(HK.showcasePaladin and true or false) end)
      buffs:HookScript("OnHide", function() palBuffs:Hide() end)
    end
    if not palBuffs then return end
    buffs:SetAlpha(on and 0 or 1)
    palBuffs:SetShown(on and buffs:IsShown() or false)
    local tabs = cfg.sideTabs
    if tabs then
      tabs[1].Icon:SetTexture("Interface\\Icons\\ClassIcon_" .. (on and "Paladin" or HK:ClassFileName()))
      tabs[4].Icon:SetTexture("Interface\\Icons\\" .. (on and "Spell_Holy_FistOfJustice" or HK:ClassBuffIcon())) -- (Buffs: the 4th tab)
    end
    if HK.RefreshOwner then HK.RefreshOwner() end
  end
  -- every tab's title carries the addon's name (readable on a stream or a screenshot): "HealKit · Buffs"
  HK.WindowTitle = function(tab) return "HealKit  " .. HK.DOT .. "  " .. tab end
  -- Target: your target's frame and what your clicks do on it when it's an enemy. Built
  -- further down (it reuses the slots of the Healing grid); a tab of its own so enemies live where
  -- they show, never as a switch on the Healing grid
  local targetPage = CreateFrame("Frame", nil, cfg)
  targetPage:SetAllPoints()
  targetPage:Hide()
  local healingTab = {
    -- your own class's icon: it's your healing that this tab sets up
    page = clicks, icon = "Interface\\Icons\\ClassIcon_" .. HK:ClassFileName(), tooltip = L["Healing"],
    title = HK.WindowTitle(L["Healing"]), onShow = function()
      -- (a spell picked up on the Target tab's grid goes back there first)
      if origin or heldOther then cancelHand() end
      if HK.PlaceBook then HK.PlaceBook(false) end
      HK.harmView = false
      refresh()
      showPreview(false)
      -- first-time hint: the spell grid's first slot, pointing past its spell name (pointing at the
      -- icon puts the bubble over the name). The bubble belongs to the tab, not the slot:
      -- inside the rows' scroll area its top gets cut off at the scroll area's edge
      local first = slots["1"]
      if first then
        if not first.hkHintCell then
          first.hkHintCell = CreateFrame("Frame", nil, first)
          first.hkHintCell:SetPoint("TOPLEFT")
          first.hkHintCell:SetSize(COLW - 10, SLOT)
        end
        HK:HintTarget("slots", clicks, HK.TipPoint.RightEdgeCenter, first.hkHintCell)
      end
      -- then the Keys menu (Mouse 4 and 5, the wheel, any key), once the first one is done
      -- (on its left: Spellbook sits on its right)
      if HK.keysDropdown then HK:HintTarget("keys", HK.keysDropdown, HK.TipPoint.LeftEdgeCenter) end
    end,
  }
  -- the gold cross: About (Ozwald, the patch notes, the coffee link) and Thanks (AboutTab.lua)
  local aboutTab = HK:BuildAboutTab(cfg)
  -- (like Target and Buffs: no frame preview or Preview menu on this tab)
  local aboutOnShow = aboutTab.onShow
  aboutTab.onShow = function()
    if origin or heldOther then cancelHand() end
    showPreview(false)
    aboutOnShow()
  end
  -- (Healing, Frames, Target, Buffs, then HealKit. Frames has its own section
  -- tabs; Buffs after the frames, it's set up once; HealKit last, it holds no settings)
  local reselectTab, selectTab = HK:BuildTabs(cfg, {
    healingTab,
    { page = framesPage, icon = "Interface\\Icons\\INV_Garrison_Blueprints3", tooltip = L["Frames"], title = HK.WindowTitle(L["Frames"]),
      -- the full preview (auras, glows, states) like Display: icon sizes and the rest show here too
      onShow = function()
        showPreview(true); HK:SetPlainPreview(false); HK:SetSampleAuras(true)
        -- (Frames has section tabs: the hints point at the tabs)
        if HK.scaleHintTarget then HK:HintTarget("scale", HK.scaleHintTarget, HK.TipPoint.BottomEdgeCenter) end
        if HK.previewDropdown then HK:HintTarget("layout_inside", HK.previewDropdown, HK.TipPoint.TopEdgeCenter) end
        if HK.perGroupButton then HK:HintTarget("pergroup", HK.perGroupButton, HK.TipPoint.BottomEdgeCenter) end
        if HK.iconsHintTarget then HK:HintTarget("display_inside", HK.iconsHintTarget, HK.TipPoint.BottomEdgeCenter) end
      end,
      onHide = function() HK:SetPlainPreview(true); HK:SetSampleAuras(false) end },
    -- (an archery target, Focused Aim's icon: the Target action's own, a demon in a red crosshair,
    -- read as violent for a tab)
    { page = targetPage, icon = "Interface\\Icons\\Ability_Hunter_FocusedAim", tooltip = L["Target"], title = HK.WindowTitle(L["Target"]),
      onShow = function()
        if origin or heldOther then cancelHand() end
        HK:HintDone("target_tab") -- (the callout on its icon: opened, it's done)
        if HK.PlaceBook then HK.PlaceBook(true) end
        if HK.targetShowDrop then HK:HintTarget("target_inside", HK.targetShowDrop, HK.TipPoint.RightEdgeCenter) end
        HK.harmView = true
        showPreview(false)
        if HK.SyncTargetPage then HK.SyncTargetPage() end
        refresh()
      end },
    { page = buffs, icon = "Interface\\Icons\\" .. HK:ClassBuffIcon(), tooltip = L["Buffs"], title = HK.WindowTitle(L["Buffs"]),
      onShow = function()
        showPreview(false)
        -- Quick Buff's sample (Show frames on Never) shows here too: this is the tab that sets it up
        HK.buffsTabOpen = true
        HK:RefreshBuffs()
        -- points at the first tick box (a paladin's first blessing menu); classes with nothing
        -- to pick skip this step
        if HK.buffsTourTarget then
          HK:HintTarget("buffs_inside", HK.buffsTourTarget, HK.TipPoint.LeftEdgeCenter, nil,
            HK.buffsTourPaladin and "buffs_inside_paladin")
        else
          HK:HintDone("buffs_inside")
        end
        -- then the key button, unless Quick Buff already has a key
        if GetBindingKey(HK.BUFF_ACTION) then
          HK:HintDone("buffkey")
        elseif HK.buffKeyButton then
          HK:HintTarget("buffkey", HK.buffKeyButton, HK.TipPoint.RightEdgeCenter)
        end
      end,
      -- (after the next tab has set its preview: refreshing at once hides the sample for a moment
      -- on the way to Frames or Details, a blink)
      onHide = function() HK.buffsTabOpen = nil; HK:Soon("buffs", function() HK:RefreshBuffs() end) end },
    aboutTab,
  })

  HK.SelectConfigTab = selectTab
  if HK.RefreshAboutBadge then HK.RefreshAboutBadge() end

  -- (under the grid, next to Keys: you drag its spells into the grid; Reset takes the top right
  -- corner, where every tab has it)
  local book = CreateFrame("Button", nil, clicks, "UIPanelButtonTemplate")
  book:SetSize(96, 22)
  book:SetText(L["Spellbook"])
  -- The spellbook must be opened by the game's own spellbook button, never by our code: opened from
  -- an addon, Blizzard's spellbook runs as that addon's code until a /reload (even when opened with
  -- P later), so opening or closing it in a fight gets every action bar's hide and MainActionBar's
  -- re-anchor blocked "for HealKit": bars vanish or jump, plus secret-value
  -- cooldown errors. So an invisible secure button sits over ours and clicks SpellbookMicroButton
  -- for real (toggles, like P). It is put on only out of combat and taken off as a fight starts:
  -- a secure button inside this window would lock the whole window in combat.
  local overlay
  local function detach()
    if overlay and not InCombatLockdown() then
      overlay:Hide()
      overlay:ClearAllPoints()
      book:UnlockHighlight()
      book:SetButtonState("NORMAL")
    end
  end
  local function attach()
    if InCombatLockdown() or not book:IsVisible() then return end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end -- (greyed out there, below)
    local target = _G.SpellbookMicroButton or _G.PlayerSpellsMicroButton
    if not target then return end
    if not overlay then
      overlay = CreateFrame("Button", "HealKitSpellbookButton", UIParent, "SecureActionButtonTemplate")
      overlay:RegisterForClicks("AnyUp", "AnyDown") -- (the game acts on one of the two, per "cast on key down")
      overlay:SetAttribute("type", "click")
      overlay:SetAttribute("clickbutton", target)
      overlay:SetScript("OnEnter", function() book:LockHighlight() end)
      overlay:SetScript("OnLeave", function() book:UnlockHighlight() book:SetButtonState("NORMAL") end)
      overlay:SetScript("OnMouseDown", function() book:SetButtonState("PUSHED") end)
      overlay:SetScript("OnMouseUp", function() book:SetButtonState("NORMAL") end)
    end
    overlay:SetFrameStrata(book:GetFrameStrata())
    overlay:SetFrameLevel(book:GetFrameLevel() + 10)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(book)
    overlay:Show()
  end
  book:HookScript("OnShow", attach)
  book:HookScript("OnHide", detach)
  -- the window goes up a layer while Edit Mode is open (EditMode.lua): the overlay follows, or it
  -- would sit under the window and the click would reach our own button instead
  hooksecurefunc(cfg, "SetFrameStrata", function() if overlay and overlay:IsShown() then attach() end end)
  clicks:HookScript("OnShow", attach) -- (also when the tab comes back with the button already shown)
  C_Timer.After(0, attach) -- (built while already on screen: no OnShow comes)
  local fightWatch = CreateFrame("Frame")
  fightWatch:RegisterEvent("PLAYER_REGEN_DISABLED") -- (still before the lock)
  fightWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
  -- in a fight the button is greyed out (the overlay is off); its tooltip says which key opens the book
  local function keyLine()
    local key = GetBindingKey and GetBindingKey("TOGGLESPELLBOOK")
    if key then return L["Press %s to open your spellbook."]:format(GetBindingText and GetBindingText(key) or key) end
    return L["Open your spellbook from the menu bar."]
  end
  -- Edit Mode open: greyed out too, since the game opens no other window while it's open (P doesn't
  -- either: UIPanelWindows' neverAllowOtherPanels); the overlay comes off so the tooltip can show
  local fighting = InCombatLockdown()
  local function editing() return EditModeManagerFrame and EditModeManagerFrame:IsShown() end
  local function refreshBook()
    if fighting or editing() then detach() else attach() end
    book:SetEnabled(not fighting and not editing())
  end
  fightWatch:SetScript("OnEvent", function(_, event)
    fighting = event == "PLAYER_REGEN_DISABLED"
    refreshBook()
  end)
  if EditModeManagerFrame then
    EditModeManagerFrame:HookScript("OnShow", refreshBook)
    EditModeManagerFrame:HookScript("OnHide", refreshBook)
  end
  book:HookScript("OnShow", refreshBook)
  refreshBook()
  if book.SetMotionScriptsWhileDisabled then book:SetMotionScriptsWhileDisabled(true) end
  book:SetScript("OnEnter", function(self)
    if self:IsEnabled() then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if fighting then
      GameTooltip:SetText(L["In combat"])
      GameTooltip:AddLine(keyLine(), 1, 1, 1, true)
    else
      GameTooltip:SetText(L["Close Edit Mode to open your spellbook."], 1, 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  book:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- (only reached if the overlay couldn't attach, e.g. no spellbook button in the menu bar)
  book:SetScript("OnClick", function() HK:Print(keyLine()) end)

  -- which mouse buttons and modifier keys you use; the grid only shows those
  local arrange
  local ok, keys = pcall(CreateFrame, "DropdownButton", nil, clicks, "WowStyle1DropdownTemplate")
  if not (ok and keys and keys.SetupMenu) then keys = nil end
  if keys then
    keys:SetWidth(150) -- (sized to its text by hkSummary below)
    HK.keysDropdown = keys
    keys:HookScript("OnMouseDown", function() HK:HintDone("keys") end)
    -- what's on, in a few words ("3 buttons, wheel, 2 keys"): "Keys" is its label on the left,
    -- like Preview on the Frames tab. Set again in arrange, after any change
    keys.hkSummary = function()
      if HK.showcaseBinds then -- (/kit shot: the grid shows Left to Mouse 4, no wheel, no keys)
        local t = L["%d buttons"]:format(4)
        if keys.OverrideText then keys:OverrideText(t) elseif keys.SetDefaultText then keys:SetDefaultText(t) end
        return
      end
      local d, buttons = HK.cdb, 0
      for _, b in ipairs(HK.BUTTONS) do if not d.hiddenButtons[b.n] then buttons = buttons + 1 end end
      local up, down = d.wheel and d.wheel.wu, d.wheel and d.wheel.wd
      local n = #(d.hoverKeys or {})
      local parts = { (buttons == 1 and L["1 button"] or L["%d buttons"]:format(buttons)) }
      -- (which wheel rows: "2 wheels" reads like a second wheel)
      if up and down then parts[#parts + 1] = L["wheel up/down"]
      elseif up then parts[#parts + 1] = L["wheel up"]
      elseif down then parts[#parts + 1] = L["wheel down"] end
      if n > 0 then parts[#parts + 1] = n == 1 and L["1 key"] or L["%d keys"]:format(n) end
      -- combos in use: by name when there's one ("3 buttons, Shift + Alt"), else how many
      local combos = {}
      for _, m in ipairs(HK.MODS) do if m.combo and HK:ModShown(m.prefix) then combos[#combos + 1] = m.label end end
      if #combos == 1 then parts[#parts + 1] = combos[1]
      elseif #combos > 1 then parts[#parts + 1] = L["%d combos"]:format(#combos) end
      local text = table.concat(parts, ", ")
      if keys.OverrideText then keys:OverrideText(text) elseif keys.SetDefaultText then keys:SetDefaultText(text) end
      -- as wide as its words plus the arrow, in any language (a fixed width is too wide
      -- for "3 buttons" and too narrow for the longest French)
      local fs = keys.Text
      local w = fs and (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth())
      if w and w > 0 then keys:SetWidth(math.max(110, math.ceil(w) + 48)) end
    end
    keys.hkSummary()
    local function count(list, hidden, field)
      local n = 0
      for _, item in ipairs(list) do if not hidden[item[field]] then n = n + 1 end end
      return n
    end
    -- (modifier keys first, then mouse buttons, then Mouseover; "+ Add a key..." set apart
    -- under a divider, an action rather than one more checkbox)
    -- (Blizzard's flat gold "add" plus, as in its Communities window: the text "+" reads tiny in the
    -- menu's font, the character sheet's plus button too heavy)
    local ADD_KEY = "|A:communities-icon-addchannelplus:12:12|a  " .. L["Add a key..."]
    keys:SetupMenu(function(_, root)
      if HK.showcaseBinds then
        -- /kit shot: the menu matches the grid in the picture (Left to Mouse 4, no Cmd column, no
        -- hover keys); ticking does nothing
        local function nop() end
        root:CreateTitle(L["Modifier keys"])
        for _, m in ipairs(HK.MODS) do
          if m.prefix ~= "meta-" and not m.combo then
            root:CreateCheckbox(m.prefix == "alt-" and L["Alt"] or m.label, function() return true end, nop)
          end
        end
        root:CreateDivider()
        root:CreateTitle(L["Mouse buttons"])
        for _, btn in ipairs(HK.BUTTONS) do
          root:CreateCheckbox(btn.label, function() return btn.n ~= 5 end, nop)
        end
        root:CreateDivider()
        root:CreateTitle(L["Mouseover"])
        for _, w in ipairs(HK.WHEEL) do root:CreateCheckbox(w.label, function() return false end, nop) end
        root:CreateDivider()
        root:CreateButton(ADD_KEY, nop)
        return
      end
      local d = HK.cdb
      root:CreateTitle(L["Modifier keys"])
      local singles = {}
      for _, m in ipairs(HK.MODS) do if not m.combo then singles[#singles + 1] = m end end
      for _, m in ipairs(singles) do
        root:CreateCheckbox(m.label, function() return not d.hiddenMods[m.prefix] end, function()
          if d.hiddenMods[m.prefix] or count(singles, d.hiddenMods, "prefix") > 1 then
            d.hiddenMods[m.prefix] = not d.hiddenMods[m.prefix] or nil
            HK:ApplyBindings()
            arrange()
            -- Cmd decides which combos the submenu lists: rebuild the open menu (a moment later, once
            -- this click is done), or the Combos list stays as it was until the menu is reopened
            if m.prefix == "meta-" and keys.GenerateMenu then
              C_Timer.After(0, function() if not keys.IsMenuOpen or keys:IsMenuOpen() then keys:GenerateMenu() end end)
            end
          end
        end)
      end
      -- Combos: one line here, the combos in its submenu, each a column once ticked. Cmd
      -- combos only while the Cmd column is on, so a Mac player who doesn't use Cmd sees the same
      -- four as on Windows
      -- "Combos (2)": how many are in use, so you see from the main menu that some are on.
      -- Updated each time the menu redraws a line (ticking one in the submenu redraws it)
      local function combosLabel()
        local n = 0
        for _, m in ipairs(HK.MODS) do if m.combo and HK:ModShown(m.prefix) then n = n + 1 end end
        -- (the count in the checkmarks' gold)
        return n > 0 and ("%s |cffffd100(%d)|r"):format(L["Combos"], n) or L["Combos"]
      end
      local combos = root:CreateButton(combosLabel())
      if combos.AddInitializer then
        combos:AddInitializer(function(button)
          local fs = button.fontString or (button.GetFontString and button:GetFontString())
          if fs then fs:SetText(combosLabel()) end
        end)
      end
      local cmdOff = HK.META and d.hiddenMods["meta-"]
      local GROUP = { L["Two keys"], L["Three keys"], L["All four"] }
      local lastSize, grouped = nil, HK.META and not cmdOff
      for _, m in ipairs(HK.MODS) do
        if m.combo and not (m.keys.meta and cmdOff) then
          if grouped and m.size ~= lastSize then combos:CreateTitle(GROUP[m.size - 1]) end
          lastSize = m.size
          combos:CreateCheckbox(m.label, function() return d.combos[m.prefix] and true or false end, function()
            d.combos[m.prefix] = not d.combos[m.prefix] or nil
            HK:ApplyBindings()
            arrange()
          end)
        end
      end
      if cmdOff then combos:CreateTitle("|cff8c8c8c" .. L["Turn on Cmd for its combos"] .. "|r") end
      root:CreateDivider()
      root:CreateTitle(L["Mouse buttons"])
      for _, btn in ipairs(HK.BUTTONS) do
        root:CreateCheckbox(btn.label, function() return not d.hiddenButtons[btn.n] end, function()
          -- always keep at least one button
          if d.hiddenButtons[btn.n] or count(HK.BUTTONS, d.hiddenButtons, "n") > 1 then
            d.hiddenButtons[btn.n] = not d.hiddenButtons[btn.n] or nil
            HK:ApplyBindings()
            arrange()
          end
        end)
      end
      -- hover inputs: cast on the frame under the cursor, no click ("Mouseover", the word
      -- known from mouseover macros)
      root:CreateDivider()
      root:CreateTitle(L["Mouseover"])
      for _, w in ipairs(HK.WHEEL) do
        root:CreateCheckbox(w.label, function() return d.wheel[w.n] and true or false end, function()
          d.wheel[w.n] = not d.wheel[w.n] or nil
          if d.wheel[w.n] then HK:HoverHint(L["The mouse wheel"]) end
          HK:ApplyBindings()
          arrange()
        end)
      end
      local function has(key)
        for _, k in ipairs(d.hoverKeys) do if k == key then return true end end
        return false
      end
      for _, key in ipairs(d.hoverKeys) do
        -- unticking a key removes its row (and what was on it); the box then shows unticked until
        -- the menu closes, and ticking it again brings the row back
        root:CreateCheckbox((GetBindingText(key)), function() return has(key) end, function()
          -- (its spells are kept aside: ticking it again in the same menu puts them back, so an
          -- accidental untick costs nothing)
          keys.hkRemoved = keys.hkRemoved or {}
          if has(key) then
            for i, k in ipairs(d.hoverKeys) do
              if k == key then table.remove(d.hoverKeys, i) break end
            end
            -- (both sides: friends and enemies; "harm:" marks an Enemies slot)
            local kept = {}
            for _, m in ipairs(HK.MODS) do
              kept[m.prefix] = d.binds[m.prefix .. "k" .. key]
              d.binds[m.prefix .. "k" .. key] = nil
              kept["harm:" .. m.prefix] = d.harmBinds[m.prefix .. "k" .. key]
              d.harmBinds[m.prefix .. "k" .. key] = nil
            end
            keys.hkRemoved[key] = kept
          elseif #d.hoverKeys < HK.MAX_HOVER_KEYS then
            d.hoverKeys[#d.hoverKeys + 1] = key
            for prefix, v in pairs(keys.hkRemoved[key] or {}) do HK.RestoreKeptSlot(prefix, key, v) end
            keys.hkRemoved[key] = nil
          end
          HK:ApplyBindings()
          arrange()
          refresh()
        end)
      end
      if #d.hoverKeys < HK.MAX_HOVER_KEYS then
        root:CreateDivider()
        root:CreateButton(ADD_KEY, function() HK.StartKeyCapture() end)
      end
    end)
  end

  -- "Add a key...": the next key you press becomes a row (Esc cancels). Keyboard capture is
  -- on only while waiting, or the window would swallow every key (no moving, no jumping).
  local capture = CreateFrame("Frame", nil, clicks)
  capture:SetSize(300, 54)
  capture:SetPoint("CENTER", 0, -20)
  capture:SetFrameStrata("FULLSCREEN_DIALOG")
  HK:AddTrim(capture, 0.9) -- the frames' bronze trim
  local captureText = capture:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  captureText:SetPoint("CENTER")
  capture:Hide()
  local ESC_LINE = "\n|cff9d9d9d" .. L["Esc to cancel"] .. "|r"
  local IGNORE = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }
  local function stopCapture()
    capture:EnableKeyboard(false)
    capture:Hide()
  end
  capture:SetScript("OnKeyDown", function(_, key)
    if IGNORE[key] then return end
    if key == "ESCAPE" or InCombatLockdown() then stopCapture() return end
    local d = HK.cdb
    if key:find("^BUTTON") or key:find("^MOUSEWHEEL") then
      captureText:SetText(L["That's a mouse button: pick a keyboard key."] .. ESC_LINE)
      return
    end
    for _, k in ipairs(d.hoverKeys) do
      if k == key then captureText:SetText(L["%s is already a row."]:format(GetBindingText(key)) .. ESC_LINE) return end
    end
    table.insert(d.hoverKeys, key)
    cfg.scrollToEnd = true
    -- (a key unticked earlier this session comes back with its spells, like re-ticking it)
    local kept = HK.keysDropdown and HK.keysDropdown.hkRemoved and HK.keysDropdown.hkRemoved[key]
    if kept then
      for prefix, v in pairs(kept) do HK.RestoreKeptSlot(prefix, key, v) end
      HK.keysDropdown.hkRemoved[key] = nil
    end
    stopCapture()
    HK:HoverHint(GetBindingText(key))
    HK:ApplyBindings()
    arrange()
    refresh()
  end)
  capture:SetScript("OnHide", function(self) self:EnableKeyboard(false) end)
  capture:EnableKeyboard(false)
  HK.StartKeyCapture = function()
    if InCombatLockdown() then return end
    captureText:SetText(L["Press the key for the new row"] .. ESC_LINE)
    -- (on top of the grid every time: the window changing its layer, Edit Mode for one, takes its
    -- children along, this box included)
    capture:SetFrameStrata("FULLSCREEN_DIALOG")
    capture:Raise()
    capture:Show()
    capture:EnableKeyboard(true)
  end

  -- on every tab: whose setup this is (it's saved per character)
  local owner = text(cfg, "GameFontNormal", "", "TOPLEFT", 70, -30)
  local function showOwner()
    -- full name: Forever has surnames, and Blizzard's helper joins them the way the game shows them
    local name = NameUtil and NameUtil.FormatUnitNameForDisplay and NameUtil.FormatUnitNameForDisplay("player")
      or UnitName("player")
    if HK.shotActive then name = UnitName("player") end -- store shots: first name only
    local _, cls = UnitClass("player")
    if HK.showcasePaladin then name, cls = "Brightwell", "PALADIN" end -- /kit shot: the paladin page
    local color = RAID_CLASS_COLORS[cls or ""]
    local className = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls or ""]) or cls or ""
    -- this character's own setup: name in class color, class in grey
    name = name or "?"
    owner:SetText(("%s|cff9d9d9d  %s  %s|r"):format(color and color:WrapTextInColorCode(name) or name, HK.DOT, className))
  end
  showOwner()
  HK.RefreshOwner = showOwner
  local hint = text(clicks, "GameFontHighlightSmall", L["Click a slot to choose a spell or macro, or drag one onto it."], "TOPLEFT", 70, -46)
  hint:SetJustifyH("LEFT")

  -- clicks can't change mid-fight (a Blizzard rule for every addon); say so instead of failing silently
  -- a small gold-trimmed banner with Blizzard's crossed-swords combat icon
  local combat = CreateFrame("Frame", nil, cfg)
  HK.combatBanner = combat -- (the Layout tab's "in use" banner takes the same spot, GroupLayouts)
  combat:SetSize(236, 36)
  HK:AddTrim(combat, 0.75)
  local swords = combat:CreateTexture(nil, "ARTWORK")
  swords:SetSize(22, 22)
  swords:SetPoint("LEFT", 8, 0)
  if hasAtlas("UI-HUD-UnitFrame-Player-CombatIcon") then
    swords:SetAtlas("UI-HUD-UnitFrame-Player-CombatIcon")
  else
    swords:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    swords:SetTexCoord(0.5, 1, 0, 0.49)
  end
  local title = combat:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", swords, "TOPRIGHT", 8, 2)
  title:SetText(L["In combat"])
  local sub = combat:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  sub:SetText(L["Changes take effect after the fight."])
  combat:Hide()
  cfg:RegisterEvent("PLAYER_REGEN_DISABLED")
  cfg:RegisterEvent("PLAYER_REGEN_ENABLED")
  cfg:SetScript("OnEvent", function(_, event) combat:SetShown(event == "PLAYER_REGEN_DISABLED") end)
  -- the combat banner takes the feedback line's place while it shows; nothing resets mid-fight
  combat:SetScript("OnShow", function() if HK.feedbackLine then HK.feedbackLine:Hide() end if HK.UpdateTabLink then HK.UpdateTabLink() end end)
  combat:SetScript("OnHide", function() if HK.feedbackLine then HK.feedbackLine:Show() end if HK.UpdateTabLink then HK.UpdateTabLink() end end)

  -- rows: mouse buttons, then hover inputs (wheel, keys); columns: the modifier keys (so
  -- more keys fit by growing down). Row labels and slots are made the first time a row
  -- is needed, since keys can be added later.
  local rowLabels, colHeaders = {}, {}
  -- the rows scroll when they don't fit on screen (Mouse 4 and 5, the wheel and 12 keys make 19,
  -- make 19); the column headers stay put above them
  local ok, gridScroll = pcall(CreateFrame, "ScrollFrame", nil, clicks, "UIPanelScrollFrameTemplate")
  if not ok then gridScroll = CreateFrame("ScrollFrame", nil, clicks) end
  gridScroll.scrollBarHideable = true -- (the template hides its bar when there's nothing to scroll)
  -- ...but it decides on its own when the scroll range changes, and can show the bar half behind the
  -- window's edge with nothing to scroll: our own rule wins
  gridScroll:HookScript("OnScrollRangeChanged", function(self)
    if self.ScrollBar then self.ScrollBar:SetShown(self.hkScrolls or false) end
  end)
  local grid = CreateFrame("Frame", nil, gridScroll)
  gridScroll:SetScrollChild(grid)
  gridScroll:SetPoint("TOPLEFT", clicks, "TOPLEFT", 0, -TOP)
  if not gridScroll.ScrollBar then
    gridScroll:EnableMouseWheel(true)
    gridScroll:SetScript("OnMouseWheel", function(self, delta)
      local v = self:GetVerticalScroll() - delta * (SLOT + 4) * 2
      self:SetVerticalScroll(math.max(0, math.min(v, self:GetVerticalScrollRange())))
    end)
  end
  local function ensureRow(inp)
    if not rowLabels[inp.n] then
      rowLabels[inp.n] = rowLabel(grid, not inp.hover and inp.n or nil, inp)
      for _, m in ipairs(HK.MODS) do createSlot(grid, m.prefix .. inp.n, 0, 0) end
    end
  end
  for c, m in ipairs(HK.MODS) do
    colHeaders[c] = text(clicks, "GameFontNormal", m.label, "TOPLEFT", 0, 0)
    -- (a 3- or 4-key name goes on two lines, growing up, instead of widening the column)
    colHeaders[c]:SetWidth(COLW - 8)
    colHeaders[c]:SetJustifyH("LEFT")
    colHeaders[c]:SetJustifyV("BOTTOM")
  end
  -- holding Shift, Ctrl, Alt (Option) or Cmd lights its column: a soft gold band behind it, so you
  -- see at a glance what that key does. One key at a time; placed in arrange
  local colBands = {}
  for c in ipairs(HK.MODS) do
    local band = clicks:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetColorTexture(1, 0.82, 0.3, 0.12)
    band:Hide()
    colBands[c] = band
  end
  local function lightHeld()
    -- (combos too: Shift + Alt held lights the Shift + Alt column)
    local held = HK:HeldPrefix()
    if held == "" then held = nil end
    for c, m in ipairs(HK.MODS) do
      colBands[c]:SetShown(colBands[c].hkPlaced and held == m.prefix and clicks:IsVisible() or false)
    end
  end
  local modWatch = CreateFrame("Frame", nil, clicks)
  modWatch:SetScript("OnEvent", lightHeld)
  -- (listening only while the tab shows, not on every Shift in combat)
  clicks:HookScript("OnShow", function() modWatch:RegisterEvent("MODIFIER_STATE_CHANGED") lightHeld() end)
  clicks:HookScript("OnHide", function() modWatch:UnregisterEvent("MODIFIER_STATE_CHANGED") end)
  for _, inp in ipairs(HK:Inputs()) do ensureRow(inp) end

  -- bottom row: Preview on the Layout and Display tabs, Keys and Reset on the Healing tab, both
  -- in the same spot
  previewRow = CreateFrame("Frame", nil, cfg)
  previewRow:SetSize(1, 26)
  previewRow:Hide()
  text(previewRow, "GameFontNormal", L["Preview"], "TOPLEFT", 0, -6)
  previewControl(previewRow, LEFTW - 8)
  -- the Frames sections' Reset, right after the Preview menu, the same spot for all six (the bug
  -- link keeps the right corner)
  -- Keys and Reset sit right under the grid (placed in arrange), next to what they act on; Keys
  -- lines up with the row labels on the left edge
  local controls = CreateFrame("Frame", nil, clicks)
  controls:SetSize(1, 26)
  -- "Keys" in the row labels' column, its menu lined up with the first column
  local keysLabel = text(controls, "GameFontNormal", L["Keys"], "LEFT", 0, 0)
  keysLabel:ClearAllPoints()
  keysLabel:SetPoint("LEFT", controls, "TOPLEFT", 0, -13)
  if keys then keys:SetPoint("TOPLEFT", controls, "TOPLEFT", LEFTW - 18, 0) end

  -- on the right edge, on the Keys row (Reset sits left of it)
  book:SetPoint("TOPRIGHT", clicks, "TOPRIGHT", -12, -76)
  -- back to the class's suggested clicks, which then follow this character's level: left of
  -- Spellbook, like Blizzard's Defaults next to a section
  local reset = CreateFrame("Button", nil, clicks, "UIPanelButtonTemplate")
  reset:SetSize(90, 22)
  reset:SetPoint("RIGHT", book, "LEFT", -8, 0)
  reset:SetText(L["Reset"])
  hint:SetPoint("RIGHT", clicks, "RIGHT", -169, 0) -- (stops before the search box: 150 wide, 11 from the edge, 8 of air)
  -- the bottom line: where to report a bug or ask for a feature (hidden while "In combat" shows)
  local feedback = clicks:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  feedback:SetJustifyH("LEFT")
  feedback:SetTextColor(0.75, 0.75, 0.75)
  feedback:SetText(L["Found a bug or want a feature? Tell us at |cffffd100healkit.gg/discord|r or |cffffd100healkit.gg/curseforge|r."])
  HK.feedbackLine = feedback
  -- the other tabs: a short version bottom right, in the combat banner's spot (the banner wins), so
  -- the way to report is on every tab
  -- with no Preview on the row (Buffs), the Healing tab's full sentence in the Healing tab's spot;
  -- next to Preview (Frames, Details), the short one on the right
  local tabLink = cfg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  tabLink:SetTextColor(0.75, 0.75, 0.75)
  function HK.UpdateTabLink()
    tabLink:SetShown(not clicks:IsShown() and not combat:IsShown() and not (HK.aboutPage and HK.aboutPage:IsShown()))
    tabLink:ClearAllPoints()
    -- (the Frames tab always has its section Reset on this row, Preview or not: the short link on the
    -- right; the long sentence on the left would run under Reset with Solo or Party picked)
    local framesRow = framesPage:IsShown()
    if (previewRow and previewRow:IsShown()) or framesRow then
      tabLink:SetJustifyH("RIGHT")
      tabLink:SetPoint("RIGHT", cfg, "BOTTOMRIGHT", -18, 31) -- (the middle of the Preview row: 18 up, 26 tall)
      tabLink:SetText(L["Bugs or ideas? |cffffd100healkit.gg/discord|r"])
    else
      tabLink:SetJustifyH("LEFT")
      tabLink:SetPoint("LEFT", cfg, "BOTTOMLEFT", 18, 31)
      tabLink:SetText(feedback:GetText())
    end
    -- the sections' Reset: after the Preview menu, or in its place when Preview hides (Solo, Party)
    local after = previewRow and previewRow:IsShown() and HK.previewDropdown
    for _, r in ipairs(HK.framesResets or {}) do
      r:ClearAllPoints()
      if after then r:SetPoint("LEFT", after, "RIGHT", 12, 0)
      else r:SetPoint("LEFT", cfg, "BOTTOMLEFT", 18, 31) end
    end
  end
  clicks:HookScript("OnShow", HK.UpdateTabLink)
  clicks:HookScript("OnHide", HK.UpdateTabLink)
  framesPage:HookScript("OnShow", HK.UpdateTabLink) -- (its Reset and the short link, Preview shown or not)
  framesPage:HookScript("OnHide", HK.UpdateTabLink)
  previewRow:HookScript("OnShow", HK.UpdateTabLink)
  previewRow:HookScript("OnHide", HK.UpdateTabLink)
  HK.UpdateTabLink()
  -- after Reset: the slots that upgraded by themselves since you logged in (cleared once seen)
  -- the bindings card beside your frames on hover (Bindings.lua), on its own line right under the
  -- grid it describes: on by
  -- default, one account-wide setting for players who know their setup by heart
  -- (beside your frames where there's room, a side you
  -- pick, or Off; Bindings.lua places the card)
  local cardRow = CreateFrame("Frame", nil, clicks)
  cardRow:SetSize(420, 26)
  local cardLabel = cardRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cardLabel:SetPoint("LEFT", 4, 0)
  cardLabel:SetText(L["Spell tooltip"])
  local function cardTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Spell tooltip"])
    GameTooltip:AddLine(L["Hover a player and a small tooltip beside your frames shows what each slot casts on them. Hold %s to see that column."]
      :format(L["Shift"]), 1, 1, 1, true)
    GameTooltip:Show()
  end
  local cardHover = CreateFrame("Frame", nil, cardRow)
  cardHover:SetAllPoints(cardLabel)
  cardHover:EnableMouse(true)
  cardHover:SetScript("OnEnter", cardTip)
  cardHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local CARD_SIDES = { { "auto", L["Where there's room"] }, { "left", L["Left of your frames"] },
    { "right", L["Right of your frames"] }, { "above", L["Above your frames"] },
    { "below", L["Below your frames"] }, { "off", L["Off"] } }
  local okDrop, cardDrop = pcall(CreateFrame, "DropdownButton", nil, cardRow, "WowStyle1DropdownTemplate")
  if okDrop and cardDrop and cardDrop.SetupMenu then
    cardDrop:SetWidth(200)
    cardDrop:SetPoint("LEFT", cardLabel, "RIGHT", 12, 0)
    cardDrop:SetupMenu(function(_, root)
      for _, c in ipairs(CARD_SIDES) do
        root:CreateRadio(c[2], function() return (HK.db.bindingCard or "auto") == c[1] end, function()
          if HK.showcaseBinds then return end -- (/kit shot)
          HK.db.bindingCard = c[1]
        end)
      end
    end)
  else
    cardDrop = nil
  end
  HK.cardSideName = function()
    for _, c in ipairs(CARD_SIDES) do if (HK.db.bindingCard or "auto") == c[1] then return c[2] end end
    return ""
  end
  -- Player tooltip: the game's own tooltip when you hover a frame (name, level, class), under the
  -- Spell tooltip, the other thing a hover shows
  local tipRow = CreateFrame("Frame", nil, clicks)
  tipRow:SetSize(420, 26)
  tipRow:SetPoint("TOPLEFT", cardRow, "BOTTOMLEFT", 0, -8)
  local tipLabel = tipRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  tipLabel:SetPoint("LEFT", 4, 0)
  tipLabel:SetText(L["Player tooltip"])
  local tipHover = CreateFrame("Frame", nil, tipRow)
  tipHover:SetAllPoints(tipLabel)
  tipHover:EnableMouse(true)
  tipHover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Player tooltip"])
    GameTooltip:AddLine(L["The game's tooltip with the player's name, level and class when you hover their frame."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  tipHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local TIP_MODES = { { "always", L["Always"] }, { "ooc", L["Out of combat"] }, { "off", L["Off"] } }
  local okTip, tipDrop = pcall(CreateFrame, "DropdownButton", nil, tipRow, "WowStyle1DropdownTemplate")
  if okTip and tipDrop and tipDrop.SetupMenu then
    tipDrop:SetWidth(200)
    tipDrop:SetupMenu(function(_, root)
      for _, c in ipairs(TIP_MODES) do
        root:CreateRadio(c[2], function() return (HK.db.unitTooltip or "always") == c[1] end, function()
          HK.db.unitTooltip = c[1]
        end)
      end
    end)
  else
    tipDrop = nil
  end
  -- both dropdowns start at the same spot, after the wider of the two labels (French labels are
  -- longer: "Infobulle du joueur")
  local dropX = math.ceil(math.max(cardLabel:GetStringWidth(), tipLabel:GetStringWidth())) + 4 + 12
  if cardDrop then cardDrop:ClearAllPoints() cardDrop:SetPoint("LEFT", cardRow, "LEFT", dropX, 0) end
  if tipDrop then tipDrop:SetPoint("LEFT", tipRow, "LEFT", dropX, 0) end
  HK.tipModeName = function()
    for _, c in ipairs(TIP_MODES) do if (HK.db.unitTooltip or "always") == c[1] then return c[2] end end
    return ""
  end
  cfg.upgradeLine = clicks:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  -- (between the Keys menu and Spellbook)
  cfg.upgradeLine:SetPoint("LEFT", keys or controls, "RIGHT", 14, 0)
  cfg.upgradeLine:SetPoint("RIGHT", book, "LEFT", -12, 0)
  cfg.upgradeLine:SetJustifyH("LEFT")
  cfg.upgradeLine:SetWordWrap(false)
  cfg.upgradeLine:SetTextColor(0.6, 0.9, 0.6)
  -- the game's self-cast key (Alt by default: Options > Combat > Self Cast "Auto and Key Press") sends
  -- every friendly spell to you while it's held, whatever frame you click: nothing an addon does
  -- changes that. When a column of yours uses that key, say so here, with a button that
  -- turns the key off (your choice, never silently). Takes the upgrade line's spot while it shows.
  local warn = CreateFrame("Frame", nil, clicks)
  -- (placed in arrange: right under the grid, above Keys and Reset, which move down for it)
  warn:SetPoint("RIGHT", cfg, "RIGHT", -16, 0)
  warn:SetHeight(22)
  cfg.selfCastWarn = warn
  local fix = CreateFrame("Button", nil, warn, "UIPanelButtonTemplate")
  fix:SetSize(100, 22)
  fix:SetPoint("RIGHT")
  fix:SetText(L["Set to Auto"])
  local warnText = warn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  warnText:SetPoint("LEFT")
  warnText:SetPoint("RIGHT", fix, "LEFT", -8, 0)
  warnText:SetJustifyH("LEFT")
  warnText:SetWordWrap(false)
  warnText:SetTextColor(1, 0.6, 0.3)
  -- (the game's Self Cast "Auto" is two settings: no self-cast key (NONE) and the autoSelfCast
  -- option on; your own frames and the action bars still self-cast a friendly spell when you have
  -- no friendly target; only the held key goes. With the key gone and the option off, the game
  -- shows None)
  fix:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Set to Auto"])
    GameTooltip:AddLine(HK.selfCastPrefix
      and L["Sets Self Cast to Auto in the game's options (Combat). Friendly spells still land on you when you have no friendly target; holding the key no longer forces them on you."]
      or L["Sets Self Cast to Auto in the game's options (Combat): a friendly spell with no friendly target lands on you instead of waiting for you to pick someone. Your Self Cast key, if you have one, stays."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  fix:SetScript("OnLeave", function() GameTooltip:Hide() end)
  fix:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    if HK.selfCastPrefix then
      -- your Self Cast key's column: the key goes and Auto comes on (the game shows Auto)
      if not SetModifiedClick then return end
      SetModifiedClick("SELFCAST", "NONE")
      if SetCVar then SetCVar("autoSelfCast", "1") end
      if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
      HK:Print(L["Self Cast set to Auto: spells in that column now land on the frame you click."])
    else
      -- Self Cast off (None, or Key Press alone): Auto comes on, your key stays (Key Press
      -- becomes Auto and Key Press)
      if SetCVar then SetCVar("autoSelfCast", "1") end
      HK:Print(L["Self Cast set to Auto: a friendly spell with no friendly target now lands on you."])
    end
    refresh()
  end)
  warn:Hide()
  local function selfCastRow()
    local key = GetModifiedClick and GetModifiedClick("SELFCAST")
    if not key or key == "NONE" then return nil end
    local id = key:lower():gsub("^l", ""):gsub("^r", "") -- "ALT" -> "alt"
    -- (any column with that key, combos too: Alt + Shift self-casts like Alt; a hidden
    -- column casts nothing)
    for k, v in pairs(HK.cdb.binds or {}) do
      local m = HK.MOD_BY_PREFIX[(HK:SplitSlot(k))]
      if v and v.kind == "spell" and m and m.keys[id] and HK:ModShown(m.prefix) then return key end
    end
  end
  -- inLayout: called from the layout itself (a column shown or hidden in the Keys menu), which then
  -- carries on with the new state; otherwise lay out again when the warning comes or goes
  cfg.selfCastCheck = function(inLayout)
    local key = not HK.showcaseBinds and selfCastRow()
    local prefix = key and (key:lower() .. "-") or nil
    local off = not key and not HK.showcaseBinds and HK.SelfCastOff() or false
    if prefix ~= HK.selfCastPrefix or off ~= HK.selfCastOffShown then
      HK.selfCastPrefix = prefix
      HK.selfCastOffShown = off
      warn:SetShown((key or off) and true or false)
      if not inLayout and HK.ArrangeGrid then HK.ArrangeGrid() end
    end
    if off then
      warnText:SetText(L["The game's Self Cast is off: with no friendly target, friendly spells wait for one."])
    elseif key then
      -- the column's own name, as the grid shows it (Shift, Ctrl, Alt or Option)
      local label = key
      for _, m in ipairs(HK.MODS) do if m.prefix == prefix then label = m.label end end
      warnText:SetText(L["%s is your Self Cast key: spells in this column go to you."]:format(label))
    end
  end
  reset:SetScript("OnClick", function(self)
    if InCombatLockdown() or HK.showcaseBinds then return end -- /kit shot: the grid is make-believe
    GameTooltip:Hide()
    HK:Confirm(self:GetParent(), L["Replace this character's clicks with your class's suggested setup?"],
      L["Reset"], function() HK:ResetToSuggested() end)
  end)
  reset:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Reset to suggested"])
    GameTooltip:AddLine(L["Your class's suggested setup. It upgrades by itself as you level, slot by slot, until you change a slot yourself."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  reset:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- the Spellbook button serves both grids: on Healing's top row, and on the Target tab's
  -- Clicks on enemies line. One button that moves, so its secure overlay (attach, above) follows it:
  -- hidden with one page it detaches, shown on the other it attaches again
  function HK.PlaceBook(onTarget)
    book:SetParent(onTarget and targetPage or clicks)
    book:ClearAllPoints()
    if onTarget then book:SetPoint("TOPRIGHT", targetPage, "TOPRIGHT", -12, -186)
    else book:SetPoint("TOPRIGHT", clicks, "TOPRIGHT", -12, -76) end
  end
  -- Reset on the Target tab: the enemy grid starts again from your Select, Menu and Assist
  local eReset = CreateFrame("Button", nil, targetPage, "UIPanelButtonTemplate")
  eReset:SetSize(90, 22)
  eReset:SetPoint("TOPRIGHT", targetPage, "TOPRIGHT", -12 - 96 - 8, -186)
  eReset:SetText(L["Reset"])
  local function enemyResetText() return L["Clear your clicks on enemies? They start again from Select, Menu and Assist on your Healing tab."] end
  eReset:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Reset"])
    GameTooltip:AddLine(enemyResetText(), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  eReset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  eReset:SetScript("OnClick", function(self)
    if InCombatLockdown() then return end
    GameTooltip:Hide()
    HK:Confirm(self:GetParent(), enemyResetText(), L["Reset"], function()
      if InCombatLockdown() then return end
      wipe(HK.cdb.harmBinds)
      HK.cdb.harmSeeded = nil
      HK:SeedEnemyBinds()
      HK:ApplyBindings()
      refresh()
    end)
  end)

  -- "How it works" under the grid, in four lines: there is room to spare there (the window is as
  -- tall as the tallest settings page); hidden when the grid leaves no room for it
  local guideTitle = text(clicks, "GameFontNormal", L["How it works"], "TOPLEFT", 0, 0)
  local guideLines = {}
  for i = 1, 4 do
    local fs = clicks:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(2)
    guideLines[i] = fs
  end
  -- "Shift, Ctrl or Alt", from the columns you have
  local function orList(items)
    if #items <= 1 then return items[1] or "" end
    return table.concat(items, ", ", 1, #items - 1) .. L[" or "] .. items[#items]
  end
  local function placeGuide(gridTop, gridBottom, hidden)
    local mods = {}
    for _, m in ipairs(HK.MODS) do
      if m.prefix ~= "" and not m.combo and not hidden[m.prefix] then
        mods[#mods + 1] = HK.showcaseBinds and m.prefix == "alt-" and L["Alt"] or m.label
      end
    end
    local texts = {
      #mods > 0 and L["Click a frame to cast that slot's spell. Hold %s for the other columns."]:format(orList(mods))
        or L["Click a frame to cast that slot's spell."],
      L["|cffffd100%s|r moves up as you learn new ranks. A set rank, like |cffffd100%s|r, stays."]
        :format(L["Highest rank"], L["Rank %d"]:format(3)),
      L["|cffffd100%s|r adds Mouse 4 and 5, the wheel, or any key."]
        :format(L["Keys"]),
      L["The wheel and keys cast on the frame under your cursor, and work as usual everywhere else."],
    }
    local width = cfg:GetWidth() - 36
    local need = guideTitle:GetStringHeight() + 8
    for i, fs in ipairs(guideLines) do
      fs:SetWidth(width)
      fs:SetText(texts[i])
      need = need + fs:GetStringHeight() + (i > 1 and 6 or 0)
    end
    -- bottom-up, ending just above the Keys row
    local last = #guideLines
    guideLines[last]:ClearAllPoints()
    guideLines[last]:SetPoint("BOTTOMLEFT", clicks, "TOPLEFT", 18, -gridBottom + 12)
    for i = last - 1, 1, -1 do
      guideLines[i]:ClearAllPoints()
      guideLines[i]:SetPoint("BOTTOMLEFT", guideLines[i + 1], "TOPLEFT", 0, 6)
    end
    guideTitle:ClearAllPoints()
    guideTitle:SetPoint("BOTTOMLEFT", guideLines[1], "TOPLEFT", 0, 8)
    local fits = (gridBottom - 12) - gridTop >= need + 24
    guideTitle:SetShown(fits)
    for _, fs in ipairs(guideLines) do fs:SetShown(fits) end
  end

  -- ---------- the Target tab ----------
  -- Your target: Show it (Off / Above your frames / In its own frame) and Show it for (friends outside
  -- your group, enemies), then Clicks on enemies: the Healing grid's rows and columns, with what each
  -- click casts on an enemy. Its settings live with the layout like the other frame settings.
  local tHint = text(targetPage, "GameFontHighlightSmall", L["Your target's frame, and your clicks on enemies."], "TOPLEFT", 70, -46)
  tHint:SetPoint("RIGHT", targetPage, "RIGHT", -169, 0)
  tHint:SetJustifyH("LEFT")
  local T_LABEL, T_CONTROL = 40, 200
  text(targetPage, "GameFontNormal", L["Your target"], "TOPLEFT", 24, -80)
  -- Who it shows and Where it shows (the same two questions as Quick Buff's on the Buffs tab,
  -- its words too). Off is a "who".
  -- Stored as targetFrame off/above/own, targetFriends, targetEnemies; targetPlace remembers
  -- the spot while it's Off
  local whoLabel = text(targetPage, "GameFontHighlight", L["Who it shows"], "TOPLEFT", T_LABEL, -110)
  -- (a ladder: Off, then what the frame was made for, then a real target frame like Blizzard's;
  -- friends / enemies / your group as separate choices make too many combinations)
  local WHO = { { "off", L["Off"] }, { "friends", L["Friends outside your group"] }, { "everyone", L["Anyone you target"] } }
  local function targetOn() return HK.db.targetFrame == "above" or HK.db.targetFrame == "own" end
  local syncTarget -- (set below)
  local function targetChanged()
    HK:Layout()
    HK:ApplyBindings() -- (Enemies on or off turns the clicks on enemies on or off)
    if HK.SyncSettingsPages then HK:SyncSettingsPages() end
    if syncTarget then syncTarget() end
  end
  local function whoValue()
    if not targetOn() then return "off" end
    return HK.db.targetEveryone and "everyone" or "friends"
  end
  local WHO_TIPS = {
    friends = L["Players and NPCs you can help who aren't in your group: your clicks heal and buff them like your party."],
    everyone = L["Anyone you target that you can heal or attack: you, your group, friends and enemies. Enemies get your Clicks on enemies below."],
  }
  local okWho, whoDrop = pcall(CreateFrame, "DropdownButton", nil, targetPage, "WowStyle1DropdownTemplate")
  if okWho and whoDrop and whoDrop.SetupMenu then
    whoDrop:SetWidth(200)
    whoDrop:HookScript("OnMouseDown", function() HK:HintDone("target_inside") end)
    whoDrop:SetPoint("LEFT", whoLabel, "LEFT", T_CONTROL - T_LABEL, 0)
    whoDrop:SetupMenu(function(_, root)
      for _, c in ipairs(WHO) do
        local radio = root:CreateRadio(c[2], function() return whoValue() == c[1] end, function()
          if c[1] == "off" then
            if targetOn() then HK.db.targetPlace = HK.db.targetFrame end
            HK.db.targetFrame = "off"
          else
            local all = c[1] == "everyone"
            HK.db.targetEveryone, HK.db.targetEnemies, HK.db.targetFriends = all, all, true
            if not targetOn() then HK.db.targetFrame = HK.db.targetPlace == "own" and "own" or "above" end
          end
          targetChanged()
        end)
        if WHO_TIPS[c[1]] and radio.SetTooltip then
          radio:SetTooltip(function(t) t:AddLine(WHO_TIPS[c[1]], 1, 1, 1, true) end)
        end
      end
    end)
  else
    whoDrop = nil
  end
  local whereLabel = text(targetPage, "GameFontHighlight", L["Where it shows"], "TOPLEFT", T_LABEL, -144)
  local WHERE = { { "above", L["With your frames"] }, { "own", L["Anywhere you like"] } }
  local function whereValue()
    if targetOn() then return HK.db.targetFrame end
    return HK.db.targetPlace == "own" and "own" or "above"
  end
  local okWhere, whereDrop = pcall(CreateFrame, "DropdownButton", nil, targetPage, "WowStyle1DropdownTemplate")
  if okWhere and whereDrop and whereDrop.SetupMenu then
    whereDrop:SetWidth(200)
    whereDrop:SetPoint("LEFT", whereLabel, "LEFT", T_CONTROL - T_LABEL, 0)
    whereDrop:SetupMenu(function(_, root)
      for _, c in ipairs(WHERE) do
        local radio = root:CreateRadio(c[2], function() return whereValue() == c[1] end, function()
          HK.db.targetPlace = c[1]
          if targetOn() then HK.db.targetFrame = c[1] end
          targetChanged()
        end)
        if radio.SetTooltip then
          local tip = c[1] == "above" and L["Right above your frames, moving with them."]
            or L["Its own spot: drag its Move bar anywhere while this window is open."]
          radio:SetTooltip(function(t) t:AddLine(tip, 1, 1, 1, true) end)
        end
      end
    end)
  else
    whereDrop = nil
  end
  -- (beside "Your target": on a line of its own it would leave a gap above Clicks on enemies)
  local perSizeNote = text(targetPage, "GameFontDisableSmall", "", "TOPLEFT", 130, -82)

  -- Clicks on enemies: the same rows and columns as the Healing grid, the Target tab's own slots
  local ETOP = 262 -- where its rows start, under its title, line and column names
  local eTitle = text(targetPage, "GameFontNormal", L["Clicks on enemies"], "TOPLEFT", 24, -192)
  local eLine = text(targetPage, "GameFontHighlightSmall", L["What each click casts on an enemy."], "TOPLEFT", 40, -212)
  eLine:SetPoint("RIGHT", targetPage, "RIGHT", -24, 0)
  eLine:SetJustifyH("LEFT")
  local okE, eScroll = pcall(CreateFrame, "ScrollFrame", nil, targetPage, "UIPanelScrollFrameTemplate")
  if not okE then eScroll = CreateFrame("ScrollFrame", nil, targetPage) end
  eScroll.scrollBarHideable = true
  eScroll:HookScript("OnScrollRangeChanged", function(self)
    if self.ScrollBar then self.ScrollBar:SetShown(self.hkScrolls or false) end
  end)
  local egrid = CreateFrame("Frame", nil, eScroll)
  eScroll:SetScrollChild(egrid)
  eScroll:SetPoint("TOPLEFT", targetPage, "TOPLEFT", 0, -ETOP)
  if not eScroll.ScrollBar then
    eScroll:EnableMouseWheel(true)
    eScroll:SetScript("OnMouseWheel", function(self, delta)
      local v = self:GetVerticalScroll() - delta * (SLOT + 4) * 2
      self:SetVerticalScroll(math.max(0, math.min(v, self:GetVerticalScrollRange())))
    end)
  end
  local eRows, eHeads = {}, {}
  for c, m in ipairs(HK.MODS) do
    eHeads[c] = text(targetPage, "GameFontNormal", m.label, "TOPLEFT", 0, 0)
    eHeads[c]:SetWidth(COLW - 8)
    eHeads[c]:SetJustifyH("LEFT")
    eHeads[c]:SetJustifyV("BOTTOM")
  end
  local E_ROWH = SLOT + 8
  local function ensureERow(inp)
    if not eRows[inp.n] then
      eRows[inp.n] = rowLabel(egrid, not inp.hover and inp.n or nil, inp)
      for _, m in ipairs(HK.MODS) do createSlot(egrid, m.prefix .. inp.n, 0, 0, true) end
    end
  end
  -- whether its rows will scroll in a window this tall (the window then makes room for the bar)
  function HK.TargetGridScrolls(winH)
    local count = 0
    for _, inp in ipairs(HK:Inputs()) do if HK:InputShown(inp) then count = count + 1 end end
    return count * E_ROWH > winH - ETOP - 64
  end
  -- how tall the Target tab wants the window: its top part and up to six rows (more rows scroll)
  function HK.TargetPageNeed()
    local count = 0
    for _, inp in ipairs(HK:Inputs()) do if HK:InputShown(inp) then count = count + 1 end end
    return ETOP + math.min(count, 6) * E_ROWH + 16
  end
  local function arrangeEnemy()
    -- (Enemies unticked: shown greyed and not clickable, the clicks on enemies are off then,
    -- Bindings.lua; not hidden: you couldn't see what ticking it gives you)
    local live, show, a = true, true, 1
    eTitle:SetAlpha(a)
    eLine:SetAlpha(a)
    eScroll:SetAlpha(a)
    for _, sl in pairs(eslots) do sl:EnableMouse(live) end
    local col, colOf = 0, {}
    for c, m in ipairs(HK.MODS) do
      local shown = show and HK:ModShown(m.prefix)
      local h = eHeads[c]
      h:SetShown(shown)
      h:SetAlpha(a)
      if shown then
        h:ClearAllPoints()
        h:SetPoint("BOTTOMLEFT", targetPage, "TOPLEFT", LEFTW + col * COLW, -ETOP + 20 - 13)
        colOf[c] = col
        col = col + 1
      end
    end
    local row, current = 0, {}
    for _, inp in ipairs(HK:Inputs()) do
      ensureERow(inp)
      current[inp.n] = true
      local shown = HK:InputShown(inp)
      local h = eRows[inp.n]
      h.fs:SetShown(shown)
      if h.icon then h.icon:SetShown(shown) end
      local y = -row * E_ROWH
      if shown then h.fs:SetPoint("LEFT", egrid, "TOPLEFT", 18 + (h.icon and 19 or 0), y - SLOT / 2) end
      for c, m in ipairs(HK.MODS) do
        local sl = eslots[m.prefix .. inp.n]
        local on = shown and colOf[c] ~= nil
        sl:SetShown(on)
        if on then sl:SetPoint("TOPLEFT", LEFTW + colOf[c] * COLW, y) end
      end
      if shown then row = row + 1 end
    end
    for n, h in pairs(eRows) do
      if not current[n] then
        h.fs:Hide()
        if h.icon then h.icon:Hide() end
        for _, m in ipairs(HK.MODS) do eslots[m.prefix .. n]:Hide() end
      end
    end
    local fullH = row * E_ROWH
    -- (64 off the bottom: the feedback line and, in a fight, the In combat banner sit there)
    local avail = math.max(E_ROWH, math.floor(cfg:GetHeight() - ETOP - 64))
    local viewH = math.max(math.min(fullH, avail), 1)
    local gridW = LEFTW + col * COLW
    egrid:SetSize(math.max(gridW, 1), math.max(fullH, 1))
    eScroll:SetSize(math.max(gridW, 1), viewH)
    eScroll.hkScrolls = fullH > viewH
    if eScroll.ScrollBar then eScroll.ScrollBar:SetShown(eScroll.hkScrolls) end
    if not eScroll.hkScrolls then eScroll:SetVerticalScroll(0) end
  end
  HK.ArrangeEnemyGrid = arrangeEnemy
  -- the controls follow the settings (and the layout being edited, with Per group size on)
  syncTarget = function()
    local on = targetOn()
    local function showText(drop, list, value)
      if not drop then return end
      for _, c in ipairs(list) do
        if value == c[1] then
          if drop.OverrideText then drop:OverrideText(c[2]) elseif drop.SetDefaultText then drop:SetDefaultText(c[2]) end
        end
      end
    end
    showText(whoDrop, WHO, whoValue())
    -- the one place the two meet: where enemies show, said under Clicks on enemies when they don't
    local who = whoValue()
    eLine:SetText(who == "everyone" and L["What each click casts on an enemy."]
      or L["Your target frame shows enemies with Anyone you target."])
    showText(whereDrop, WHERE, whereValue())
    -- (Where is greyed while Who is Off: nothing to place)
    if whereDrop then whereDrop:SetEnabled(on) end
    whereLabel:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    perSizeNote:SetText("")
    arrangeEnemy()
  end
  HK.SyncTargetPage = syncTarget
  HK.targetShowDrop, HK.targetEnemiesBox = whoDrop or whoLabel, eTitle
  HK.pageSyncs = HK.pageSyncs or {}
  table.insert(HK.pageSyncs, function() if targetPage:IsShown() then syncTarget() end end)

  -- which rows the grid shows; the store shot shows Left to Mouse 4 whatever you use (display
  -- only: your real clicks always follow HK:InputShown). The wheel stays off in the shots: shot 5
  -- shows it in the Keys menu, where players turn it on
  local function rowShown(inp)
    if HK.showcaseBinds then return not inp.hover and inp.n ~= 5 end
    return HK:InputShown(inp)
  end
  -- lay the grid out from the visible rows and columns, and size the window around it
  arrange = function()
    if cfg.selfCastCheck then cfg.selfCastCheck(true) end -- (the warning's line and column mark)
    local d = HK.cdb
    -- columns: the modifier keys you use; store shots show the grid as Windows players see it:
    -- Alt, no Cmd column
    local hidden = HK.showcaseBinds and { ["meta-"] = true } or d.hiddenMods
    local col, colOf = 0, {}
    for c, m in ipairs(HK.MODS) do
      -- (combos: never in the store shots; otherwise ticked, and Cmd ones only with Cmd on)
      local shown
      if HK.showcaseBinds then shown = not m.combo and not hidden[m.prefix]
      else shown = HK:ModShown(m.prefix) end
      local label = HK.showcaseBinds and m.prefix == "alt-" and L["Alt"] or m.label
      local h = colHeaders[c]
      -- the game's Self Cast key column (see the warning under the grid): marked in orange
      if HK.selfCastPrefix == m.prefix then
        h:SetText("|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14:0:-9|t " .. label)
        h:SetTextColor(1, 0.6, 0.3)
      else
        h:SetText(label)
        h:SetTextColor(1, 0.82, 0)
      end
      h:SetShown(shown)
      if shown then
        h:ClearAllPoints()
        h:SetPoint("BOTTOMLEFT", clicks, "TOPLEFT", LEFTW + col * COLW, -TOP + 20 - 13)
        colOf[c] = col
        col = col + 1
      end
    end
    -- rows: mouse buttons, then the wheel and your keys. Many rows pull closer so the window stays
    -- on screen, never under the icon's height (15 rows would run off it); past that they
    -- scroll
    local count = 0
    for _, inp in ipairs(HK:Inputs()) do if rowShown(inp) then count = count + 1 end end
    local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale() / cfg:GetEffectiveScale()
    local avail = math.floor(screenH - TOP - 140)
    -- (from 10 rows they go tight straight away, the icon's height: 19 rows at 52 fill a tall
    -- screen)
    local rowH = count >= 10 and SLOT + 4
      or math.max(SLOT + 4, math.min(ROWH, math.floor(avail / math.max(count, 1))))
    local row = 0
    local current = {}
    for _, inp in ipairs(HK:Inputs()) do
      ensureRow(inp)
      current[inp.n] = true
      local shown = rowShown(inp)
      local h = rowLabels[inp.n]
      h.fs:SetShown(shown)
      if h.icon then h.icon:SetShown(shown) end
      local y = -row * rowH
      -- (centered on the slots' height, two-line names included)
      if shown then h.fs:SetPoint("LEFT", grid, "TOPLEFT", 18 + (h.icon and 19 or 0), y - SLOT / 2) end
      for c, m in ipairs(HK.MODS) do
        local s = slots[m.prefix .. inp.n]
        local on = shown and colOf[c] ~= nil
        s:SetShown(on)
        if on then s:SetPoint("TOPLEFT", LEFTW + colOf[c] * COLW, y) end
      end
      if shown then row = row + 1 end
    end
    -- rows of keys that were removed
    for n, h in pairs(rowLabels) do
      if not current[n] then
        h.fs:Hide()
        for _, m in ipairs(HK.MODS) do slots[m.prefix .. n]:Hide() end
      end
    end
    local fullH = row * rowH
    local viewH = math.min(fullH, math.max(avail, rowH))
    local scrolls = fullH > viewH
    local gridW = LEFTW + col * COLW
    grid:SetSize(gridW, math.max(fullH, 1))
    gridScroll:SetSize(gridW, math.max(viewH, 1))
    gridScroll.hkScrolls = scrolls
    if gridScroll.ScrollBar then gridScroll.ScrollBar:SetShown(scrolls) end
    if not scrolls then
      gridScroll:SetVerticalScroll(0)
    elseif cfg.scrollToEnd then -- (a key just added: show its new row at the bottom)
      gridScroll:SetVerticalScroll(fullH - viewH)
    end
    cfg.scrollToEnd = nil
    local gridEnd = TOP + viewH
    if HK.keysDropdown and HK.keysDropdown.hkSummary then HK.keysDropdown.hkSummary() end
    -- the held key's band: from its header to the last row
    for c in ipairs(HK.MODS) do
      local band = colBands[c]
      band.hkPlaced = colOf[c] ~= nil
      if band.hkPlaced then
        band:ClearAllPoints()
        band:SetPoint("TOPLEFT", clicks, "TOPLEFT", LEFTW + colOf[c] * COLW - 6, -TOP + 26)
        -- (6 of air on each side of the longest text, not right to the end of the words;
        -- it reaches into the next column's gap, fine since only one column lights)
        band:SetSize(COLW + 2, viewH + 30)
      end
    end
    lightHeld()
    -- the self-cast warning sits right under the grid, Keys and Reset under it
    local warnH = (cfg.selfCastWarn and cfg.selfCastWarn:IsShown()) and 28 or 0
    -- the window's usual height; taller only when the rows need it (up to the screen's height, then
    -- they scroll), so Keys and Reset never reach the feedback line
    local gridBottom = math.max(TOP + MIN_GRID_H, gridEnd + warnH + 30 + CARD_ROW, (HK.settingsPageHeight or 0) + 8,
      HK.TargetPageNeed and HK.TargetPageNeed() or 0)
    showOwner()
    previewRow:ClearAllPoints()
    previewRow:SetPoint("TOPLEFT", 18, -gridBottom - 4)
    -- Keys and Spellbook on top, above the column headers (the rows grow down freely); the
    -- feedback line on the bottom row
    controls:ClearAllPoints()
    if warnH > 0 then
      cfg.selfCastWarn:ClearAllPoints()
      cfg.selfCastWarn:SetPoint("TOPLEFT", clicks, "TOPLEFT", 18, -gridEnd - 6)
      cfg.selfCastWarn:SetPoint("RIGHT", cfg, "RIGHT", -16, 0)
    end
    controls:SetPoint("TOPLEFT", 18, -76) -- (18 under the title band, like the 18 on the left)
    feedback:ClearAllPoints()
    feedback:SetPoint("LEFT", cfg, "TOPLEFT", 18, -gridBottom - 4 - 13)
    -- the hover checkbox under the grid's last row (and the self-cast warning), the box's edge
    -- lined up with the row labels
    cardRow:ClearAllPoints()
    cardRow:SetPoint("TOPLEFT", clicks, "TOPLEFT", 14, -gridEnd - warnH - 6)
    -- the combat note sits bottom right, on the Preview row, as far from the corner as the
    -- Preview row is from its own (18 from the side and the bottom)
    combat:ClearAllPoints()
    combat:SetPoint("BOTTOMRIGHT", -18, 18)
    -- grow and shrink from the top-left corner so the window doesn't jump around
    local left, top = cfg:GetLeft(), cfg:GetTop()
    local eScrolls = HK.TargetGridScrolls and HK.TargetGridScrolls(gridBottom + 48)
    cfg:SetSize(math.max(MIN_W, HK.framesTabsWidth or 0, gridW + 20 + ((scrolls or eScrolls) and 22 or 0)), gridBottom + 48)
    if left and top then
      cfg:ClearAllPoints()
      cfg:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    placeGuide(gridEnd + 8 + warnH + CARD_ROW, gridBottom, hidden) -- below the grid (warning, checkbox)
    -- the Target tab's grid: the same rows and columns, in the window's new size
    if HK.ArrangeEnemyGrid then HK.ArrangeEnemyGrid() end
  end
  arrange()
  HK.ArrangeGrid = arrange

  -- the preview only exists while this window is open (and only on Layout and Display)
  -- the game's own window sounds (Character, Talents): one on opening, one on closing. Not when
  -- Alt+Z brings the interface back with the window still open, nor during the screenshot sequence
  local isOpen = false -- (the window is hidden once when built: no closing sound for that)
  local function windowSound(open)
    if HK.shotActive or isOpen == open then return end
    isOpen = open
    local kit = SOUNDKIT and (open and SOUNDKIT.IG_CHARACTER_INFO_OPEN or SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    if kit then PlaySound(kit) end
  end
  cfg:SetScript("OnShow", function()
    windowSound(true)
    combat:SetShown(InCombatLockdown())
    -- not built yet after a /reload in combat; never during the screenshot sequence (Alt+Z lifts
    -- the window above the hidden interface, which counts as showing it again)
    if HK.handle and not HK.shotActive then HK.handle:Show() end
    HK:SetPlainPreview(true)
    -- a layout per group size: open on the one your game uses now (its preview size)
    if HK.db.perGroup and not HK.shotActive then
      local now = HK:CurrentLayout()
      HK.previewChoice = HK:LayoutPreviewSize(now)
    end
    reselectTab()
    refresh()
    HK:PrebuildPreview()
    -- the Target tab's icon (3rd side tab): one callout for everyone, players updating included
    local tabs = cfg.sideTabs
    if tabs and tabs[3] then HK:HintTarget("target_tab", tabs[3], HK.TipPoint.RightEdgeCenter) end
  end)
  cfg:SetScript("OnHide", function(self)
    -- Alt+Z hides the whole interface without closing the window: nothing to tidy up then
    if self:IsShown() then return end
    windowSound(false)
    if HK.handle then HK.handle:Hide() end
    HK:SetSampleAuras(false)
    -- the upgrade line has been seen: start fresh next time
    HK.upgradeNotes = nil
    if inHand() then cancelHand() end
    HK:SetPreview(0)
  end)

  -- the settings search (Search.lua): the box, and the Healing and Buffs tabs' settings by hand
  -- (the Frames and Details rows register themselves as they're built)
  if HK.AttachSearch then
    local add = HK.SearchAdd
    local function onOff(on) return on and L["On"] or L["Off"] end
    add({ id = "slots", name = L["Spells on each click"], tab = L["Healing"], target = slots and slots["1"],
      words = "click casting clicks spells slots bind binding left right middle rank ranks macro target select menu assist change spell" })
    add({ id = "keys", name = L["Keys"], tab = L["Healing"], target = HK.keysDropdown,
      value = function() return HK.keysDropdown and HK.keysDropdown.Text and HK.keysDropdown.Text:GetText() or "" end,
      words = "keys mouse buttons modifier modifiers shift ctrl control alt option cmd mouse 4 5 mouse4 mouse5 wheel scroll mouseover hover keybind add a key keyboard" })
    add({ id = "spellbook", name = L["Spellbook"], tab = L["Healing"], target = book, words = "spells drag spellbook spell list" })
    add({ id = "about", name = L["About HealKit"], tab = L["HealKit"], onJump = function() if HK.AboutSelect then HK.AboutSelect(1) end end,
      words = "about ozwald author maker who made" })
    add({ id = "help", name = L["Record a problem"], tab = L["HealKit"], onJump = function() if HK.AboutSelect then HK.AboutSelect(3) end end,
      words = "help bug problem report record debug discord contact error" })
    add({ id = "coffee", name = L["Buy Ozwald a coffee"], tab = L["HealKit"], onJump = function() if HK.AboutSelect then HK.AboutSelect(4) end end,
      words = "tip tips coffee support supporter donate donation money pay thank" })
    add({ id = "patchnotes", name = L["Patch notes"], tab = L["HealKit"], onJump = function() if HK.AboutSelect then HK.AboutSelect(2) end end,
      words = "patch notes changelog what's new whats new update updates version changes release" })
    add({ id = "thanks", name = L["Thanks"], tab = L["HealKit"], onJump = function() if HK.AboutSelect then HK.AboutSelect(5) end end,
      words = "thanks supporters board names wall credits exalted friends workshop" })
    add({ id = "targetFrame", name = L["Show your target"], tab = L["Target"], target = HK.targetShowDrop,
      value = function()
        for _, c in ipairs(WHO) do if c[1] == whoValue() then return c[2] end end
        return ""
      end,
      words = "target frame show your target outside group friendly enemy enemies hostile mob focus" })
    add({ id = "enemies", name = L["Clicks on enemies"], tab = L["Target"], target = HK.targetEnemiesBox,
      words = "enemy enemies hostile harm harmful damage attack offensive dps smite purge dispel silence interrupt mob monster target" })
    add({ id = "card", name = L["Spell tooltip"], tab = L["Healing"], target = cardDrop or cardRow,
      value = function() return HK.cardSideName() end,
      words = "hover card tooltip popup bindings list what each click casts side left right move position off" })
    add({ id = "unitTooltip", name = L["Player tooltip"], tab = L["Healing"], target = tipDrop or tipRow,
      value = function() return HK.tipModeName() end,
      words = "tooltip player name level class race hover mouseover popup hide off remove combat annoying over frames" })
    add({ id = "quickBuff", name = L["Quick Buff"], tab = L["Buffs"], target = HK.searchQuickBuff,
      value = function() local d = HK.searchQuickBuff return d and d.Text and d.Text:GetText() or "" end,
      words = "quick buff button buffs reminder missing cast rebuff fortitude blessing oath light paladin tank fear ward fearward priest" })
    add({ id = "buffPlace", name = L["Where it shows"] .. " (" .. L["Quick Buff"] .. ")", tab = L["Buffs"], target = HK.searchBuffPlace,
      value = function() local d = HK.searchBuffPlace return d and d.Text and d.Text:GetText() or "" end,
      words = "quick buff button move position place drag anywhere detach separate own spot where" })
    add({ id = "buffKey", name = L["Keybind"] .. " (" .. L["Quick Buff"] .. ")", tab = L["Buffs"], target = HK.buffKeyButton,
      value = function() return GetBindingKey(HK.BUFF_ACTION) or L["Off"] end,
      words = "quick buff key keybind binding hotkey shortcut" })
    add({ id = "whichBuffs", name = L["Which buffs Quick Buff casts"], tab = L["Buffs"], target = HK.buffsTourTarget,
      words = "buffs blessings fortitude which choose pick class" })
    add({ id = "perGroup", name = L["Different look per group size"], tab = L["Frames"], target = HK.perGroupButton,
      value = function() return onOff(HK:PerGroupShown()) end,
      words = "per group size layout layouts party raid solo profile profiles different each own look raid size 10 20 40 battleground 10-man 20-man 40-man" })
    add({ id = "preview", name = L["Preview"], tab = L["Frames"], target = HK.previewDropdown, words = "preview raid size players test" })
    -- (no tab: the Move bar is above your frames while this window is open)
    HK.SearchTarget("handle", HK.handle)
    HK:AttachSearch(cfg, selectTab)
  end
  cfg:Hide()
end

function HK:ToggleConfig()
  if not cfg then build() end
  cfg:SetShown(not cfg:IsShown())
end

-- open the window on a given tab (1 Healing, 2 Frames, 3 Target, 4 Buffs), or close it
function HK:ShowConfigTab(i)
  if not cfg then build() end
  if not i then cfg:Hide() return end
  cfg:Show()
  HK.SelectConfigTab(i)
end

-- the game's Self Cast has four settings: Auto, Auto and Key Press, Key Press, None. The last two
-- have the autoSelfCast option off: a friendly spell cast with no friendly target (from the action
-- bars, a macro) puts up the "pick a target" cursor and waits. Clicks on your frames still work
-- (they name the player). The Healing tab says so under the grid (selfCastCheck); at login, once
-- per account, one chat line too, since the waiting cursor alone doesn't say why
function HK.SelfCastOff()
  local v = GetCVar and GetCVar("autoSelfCast")
  return v == "0"
end
local selfCastWatch = CreateFrame("Frame")
selfCastWatch:RegisterEvent("CVAR_UPDATE")
selfCastWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
selfCastWatch:SetScript("OnEvent", function(_, event, a)
  if event == "CVAR_UPDATE" then
    -- (changed in the game's options while the window is open: the line follows it)
    if type(a) == "string" and a:lower() == "autoselfcast" and cfg and cfg:IsShown() and cfg.selfCastCheck then
      cfg.selfCastCheck()
    end
    return
  end
  if not a then return end -- (the first login only, not every loading screen)
  C_Timer.After(8, function()
    if HK.db and not HK.db.selfCastOffTold and HK.SelfCastOff() then
      HK.db.selfCastOffTold = true
      HK:Print(L["The game's Self Cast is off, so a friendly spell from your action bars waits for you to pick a target. Open HealKit, Healing tab, and press Set to Auto to turn it on."])
    end
  end)
end)
