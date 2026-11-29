-- HealKit: shared state, saved settings, combat-safe queue, slash command.
local ADDON, HK = ...
_G.HealKit = HK
local L = HK.L

-- Forever hides combat numbers (health, power...) from addons as "secret values". We can hand
-- them to Blizzard widgets (a StatusBar draws them fine) but never compare or do math on them.
HK.issecret = issecretvalue or function() return false end

-- every click slot is modifier prefix + mouse button number, e.g. "shift-2" = Shift + Right
HK.MODS = {
  { prefix = "",       label = L["No key"] },
  { prefix = "shift-", label = L["Shift"] },
  { prefix = "ctrl-",  label = L["Ctrl"] },
  -- Alt is labeled Option on a Mac keyboard
  { prefix = "alt-",   label = (IsMacClient and IsMacClient()) and L["Option"] or L["Alt"] },
}
-- Command on a Mac: the game calls it META. Blizzard's click code only knows Shift/Ctrl/Alt, so
-- Bindings.lua opts in through the buttons' "modifiers" attribute. Only offered when the game
-- accepts META here, so a missing key can never break the other clicks.
HK.META = IsMacClient and IsMacClient() and pcall(IsModifiedClick, "META") or false
if HK.META then
  table.insert(HK.MODS, { prefix = "meta-", label = L["Cmd"] })
end
-- each column's keys, its key-chord prefix (keyboard keys: the game writes ALT-CTRL-SHIFT-META-) and
-- its place in the order the game builds click prefixes (alt-ctrl-shift-, meta- last)
local KEYS = {
  { id = "alt", chord = "ALT-" }, { id = "ctrl", chord = "CTRL-" },
  { id = "shift", chord = "SHIFT-" }, { id = "meta", chord = "META-" },
}
for _, m in ipairs(HK.MODS) do
  m.keys = {}
  local id = m.prefix:match("^(%a+)%-$")
  if id then m.keys[id] = true end
  m.chord = id and (id:upper() .. "-") or ""
end
-- Combos: two or more keys held together, each its own column, off until
-- ticked in the Keys menu's Combos submenu. In the menu's order: two keys, then three, then four.
-- Shift, Ctrl and Alt combos use the game's own click prefixes ("alt-shift-type1"); combos with Cmd
-- go through the frames' "modifiers" list like Cmd itself (Bindings.lua), so they only exist when
-- the game takes that combo there (checked once, here)
local LABEL = { shift = L["Shift"], ctrl = L["Ctrl"], meta = L["Cmd"],
  alt = (IsMacClient and IsMacClient()) and L["Option"] or L["Alt"] }
local SHOW_ORDER = { "shift", "ctrl", "alt", "meta" } -- (how players say them: Shift + Ctrl + Alt)
local COMBOS = {
  { "shift", "ctrl" }, { "shift", "alt" }, { "ctrl", "alt" },
  { "shift", "meta" }, { "ctrl", "meta" }, { "alt", "meta" },
  { "shift", "ctrl", "alt" }, { "shift", "ctrl", "meta" }, { "shift", "alt", "meta" }, { "ctrl", "alt", "meta" },
  { "shift", "ctrl", "alt", "meta" },
}
for _, ids in ipairs(COMBOS) do
  local keys = {}
  for _, id in ipairs(ids) do keys[id] = true end
  if HK.META or not keys.meta then
    local prefix, chord, names = "", "", {}
    for _, k in ipairs(KEYS) do
      if keys[k.id] then prefix, chord = prefix .. k.id .. "-", chord .. k.chord end
    end
    for _, id in ipairs(SHOW_ORDER) do if keys[id] then names[#names + 1] = LABEL[id] end end
    local m = { prefix = prefix, label = table.concat(names, " + "), keys = keys, chord = chord,
      combo = true, size = #ids }
    if keys.meta then
      -- the "modifiers" clause: a held combo the game recognizes by its chord, e.g. "SHIFT-META"
      m.clause = chord:sub(1, -2)
      if not pcall(IsModifiedClick, m.clause) then m = nil end
    end
    if m then table.insert(HK.MODS, m) end
  end
end
HK.MOD_BY_PREFIX = {}
for _, m in ipairs(HK.MODS) do HK.MOD_BY_PREFIX[m.prefix] = m end

-- a slot key's two halves: its column and its input ("alt-shift-kE" -> "alt-shift-", "kE").
-- Read from the modifier words at the start, never cut at the last "-": the minus key can be a
-- hover key too ("k-", "shift-k-"), and cutting there would find no input at all
local MOD_WORD = { alt = true, ctrl = true, shift = true, meta = true }
function HK:SplitSlot(key)
  local at = 1
  while true do
    local word = key:match("^(%a+)%-", at)
    if not (word and MOD_WORD[word]) then break end
    at = at + #word + 1
  end
  return key:sub(1, at - 1), key:sub(at)
end

-- the column of the keys held right now ("" for none), or nil when no column matches
function HK:HeldPrefix()
  local held = { alt = IsAltKeyDown(), ctrl = IsControlKeyDown(), shift = IsShiftKeyDown(),
    meta = IsMetaKeyDown and IsMetaKeyDown() or false }
  local prefix = ""
  for _, k in ipairs(KEYS) do if held[k.id] then prefix = prefix .. k.id .. "-" end end
  return self.MOD_BY_PREFIX[prefix] and prefix or nil
end

-- the mouse buttons as the grid lists them: Middle between Left and Right, where it sits on the mouse.
-- n = the game's button number, which every saved click is keyed by (so the order is only the look)
HK.BUTTONS = {
  { n = 1, label = L["Left"], full = L["Left button"] },
  { n = 3, label = L["Middle"], full = L["Middle button"] },
  { n = 2, label = L["Right"], full = L["Right button"] },
  { n = 4, label = L["Mouse 4"], full = L["Mouse 4 button"] },
  { n = 5, label = L["Mouse 5"], full = L["Mouse 5 button"] },
}
HK.BUTTON_BY_N = {}
for _, b in ipairs(HK.BUTTONS) do HK.BUTTON_BY_N[b.n] = b end

-- Hover inputs: the mouse wheel and up to 12 keyboard keys that cast on the frame under the cursor
-- (hover casting; see Bindings.lua). Each is one more row of the grid, after the mouse buttons:
-- n = the slot id ("shift-" .. n), key = the game's key name, button = the virtual mouse button
-- its press is turned into (the click attributes use it: "type-hkwu", "shift-spell-hkwu").
HK.WHEEL = {
  { n = "wu", label = L["Wheel up"], key = "MOUSEWHEELUP", hover = true },
  { n = "wd", label = L["Wheel down"], key = "MOUSEWHEELDOWN", hover = true },
}
HK.MAX_HOVER_KEYS = 12 -- (12-button MMO mice; the grid scrolls past the screen's height)
for _, w in ipairs(HK.WHEEL) do w.button = "hk" .. w.n end

-- every row the grid can have, in order: mouse buttons, wheel, then this character's keys
function HK:Inputs()
  local list = {}
  for _, b in ipairs(self.BUTTONS) do list[#list + 1] = b end
  for _, w in ipairs(self.WHEEL) do list[#list + 1] = w end
  self.keyInputs = self.keyInputs or {}
  for _, key in ipairs(self.cdb and self.cdb.hoverKeys or {}) do
    local inp = self.keyInputs[key]
    if not inp then
      inp = { n = "k" .. key, key = key, hover = true, button = "hkk" .. key,
        label = GetBindingText and GetBindingText(key) or key }
      self.keyInputs[key] = inp
    end
    list[#list + 1] = inp
  end
  return list
end

-- is this row in use: mouse buttons unless hidden, the wheel when turned on, keys once added
function HK:InputShown(inp)
  local d = self.cdb
  if not inp.hover then return not d.hiddenButtons[inp.n] end
  if inp.key == "MOUSEWHEELUP" or inp.key == "MOUSEWHEELDOWN" then return d.wheel[inp.n] and true or false end
  return true
end

-- on/off and pick-one settings from the Layout and Display tabs (their Reset buttons go back to
-- these too): groups as columns or rows, group order or tanks/healers first, when the frames
-- show, Blizzard's frames hidden, class colors, where the name sits
HK.SETTING_DEFAULTS = {
  groupDirection = "columns",
  sortBy = "group",
  growFrom = "TOPLEFT", -- where the frames grow from: TOPLEFT, TOPRIGHT, BOTTOMLEFT, BOTTOMRIGHT, or TOP / BOTTOM (from the middle), Frames, Layout
  showFrames = "always", -- "always" (your frame too when solo), "group" (only in a group), "never" (Quick Buff only)
  classColors = true, -- health bars in class color; off = classic green
  namePosition = "middle", -- or "top" / "bottom"
  dispelColor = "trim", -- a debuff you can remove colors "trim" (the frame's trim) or "bar" (the health bar too), Frames > Highlights
  nameColor = "white", -- the name on each frame: "white" or "class" (its class color), Frames > Text
  percentSize = 0,
  manaText = "off", -- a number on the power bar, mana users only: "off", "percent", "mana", "missing" or "both" (Details, Text)
  barOpacity = 100, -- percent: how solid the whole frames are, 30-100, range fade on top (Frames, Look: Opacity)
  oocFade = 0, -- percent the frames fade while you're out of combat, on top of Opacity: 0 = Off, 10-90, 100 = Hidden (shown only in a fight) (Frames, Look: Fade out of combat)
  healthText = "off", -- the number under the name: "off", "percent" (62%) or "missing" (-354); its size follows the name (Display tab)
  petFrames = "party", -- pet frames next to their owner: "party", "both" (party and raid) or "off" (Layout tab)
  petSide = "right", -- which side of their owner pets sit on, on screen: "right" or "left" (Frames, Arrangement)
  auraTimers = false, -- seconds left on the icons (Details tab; off like Blizzard's raid frames)
  onlyDispellable = false, -- enemy debuffs row: only the ones you can dispel (Details tab)
  keepBlizzard = false, -- Blizzard's group frames on screen too, next to HealKit's (Frames tab)
  fiveSecondRule = true, -- the divider lights up for 5 s after you spend mana (Details > Highlights)
  targetFrame = "off", -- Show your target: "off", "above" (your frames) or "own" (its own spot, db.targetPoint), Frames tab
  targetFriends = true, -- Show your target for friends outside your group (Target tab)
  targetEnemies = false, -- Show your target for enemies (any target you can attack), Target tab
  targetEveryone = false, -- Who it shows: Anyone you target (Target tab): you, your group, friends, enemies
  iconTooltips = "always", -- hovering a buff or debuff icon shows what it is: always, ooc or off (Frames, Icons, Icon info)
  quickBuffTarget = false, -- Quick Buff for your target too (a friendly player outside the group), Buffs tab
}

-- every size and strength the Layout and Display tabs can change, and what Reset goes back to
HK.LAYOUT_DEFAULTS = {
  frameScale = 100, -- percent: the whole set of frames bigger or smaller (Layout tab)
  width = 110,
  height = 54,
  spacing = 2, -- from trim to trim
  manaHeight = 7,
  iconSize = 12,
  markerSize = 14, -- target markers and the ready check, in front of the name (Frames, Icons); 0 = no markers
  fontSize = 12,
  lowManaAt = 0, -- percent: mana bars turn red below it (Frames, Highlights: Red mana bars); 0 = Off (off to start)
  oomMessage = false, -- a line in your group's chat when a spell fails for lack of mana (Frames, Highlights)
  manaGlowAt = 0, -- percent: your screen's edges glow blue below it, yours only (Frames, Highlights); 0 = Off (off to start)
  aggroGlow = 40, -- percent; 0 turns it off (with its 1.3 gain, 80 and up draws past full)
  dispelGlow = 40, -- percent; 0 turns it off, 5 = Color (the color only, no glow)
  unitTooltip = "always", -- Player tooltip (Healing tab): the game's tooltip on a hovered frame, "always", "ooc" (out of combat) or "off"
  bindingCard = "auto", -- Spell tooltip (Healing tab): "auto" (the side with more room), "left", "right", "above", "below" or "off"
  overhealLook = "glow", -- Overheal (Details tab): "glow" (the bronze steps), "edge" (the heal past the frame), "wrap" (the wasted part back over the bar)
  shieldLook = "glow", -- Shields (Details tab): "glow" (the white light at the edge), "edge" (the shield past the frame), "wrap" (the part past full health back over the bar)
  targetGlow = 5, -- your target's frame in white (Details tab): 0 off, 5 Outline (the default, like Blizzard's own frames), 10-100 a glow too
  roleIconSize = 12, -- 0 turns it off
  leaderIconSize = 12, -- the leader's crown (a raid assistant's badge, main tank, main assist), bottom right; 0 turns it off
  classIconSize = 0, -- the class icon, top left after the role; 0 = off
  rangeFade = 25, -- percent opacity of someone out of range
  dispelSize = 14, -- 0 turns it off
  missingSize = 12, -- the missing-buff marks, Details tab; 0 turns them off
  trimBrightness = 85, -- percent of the bronze trim's brightness (Blizzard's art at 100)
}

-- Two saved tables: HealKitDB is shared by all your characters (sizes, position, buff
-- options), HealKitCharDB belongs to one character (click bindings, visible keys, watched
-- buffs), so an alt doesn't inherit your priest's spells.
function HK:InitDB()
  HealKitDB = HealKitDB or {}
  HealKitCharDB = HealKitCharDB or {}
  local db, cdb = HealKitDB, HealKitCharDB
  -- bindings saved account-wide (older saves): the first character to log in keeps them (that's
  -- the one they were made on, in practice); every other character starts fresh
  if not cdb.binds and db.binds and not db.bindsMovedToCharacter then
    cdb.binds = db.binds
    cdb.hiddenButtons, cdb.hiddenMods, cdb.buffsOff = db.hiddenButtons, db.hiddenMods, db.buffsOff
    db.bindsMovedToCharacter = true
  end
  db.binds, db.hiddenButtons, db.hiddenMods, db.buffsOff = nil, nil, nil, nil
  cdb.hiddenButtons = cdb.hiddenButtons or { [4] = true, [5] = true }
  -- hover inputs this character uses (off until turned on in the Keys menu)
  cdb.wheel = cdb.wheel or {}
  cdb.hoverKeys = cdb.hoverKeys or {}
  cdb.hiddenMods = cdb.hiddenMods or {}
  cdb.combos = cdb.combos or {} -- (combo columns ticked in the Keys menu, prefix -> true)
  -- Mac: the Cmd column starts hidden (Cmd + left-click is a right-click by default, and Cmd + keys
  -- clash with macOS shortcuts); once per character, and only if nothing is in that column yet
  if self.META and not cdb.cmdRowHidden then
    cdb.cmdRowHidden = true
    local used = false
    for key in pairs(cdb.binds or {}) do
      if key:find("^meta%-") then used = true break end
    end
    if not used then cdb.hiddenMods["meta-"] = true end
  end
  cdb.buffsOff = cdb.buffsOff or {}
  -- what each slot casts on an enemy (the Healing tab's Enemies side), same keys as binds
  cdb.harmBinds = cdb.harmBinds or {}
  self.cdb = cdb
  db.point = db.point or { "TOPLEFT", "CENTER", -420, 160 }
  -- frames are taller and a bit wider for the bronze rim; older saved sizes move over once
  if not db.size2 then
    db.width, db.height, db.size2 = 110, 46, true
  end
  -- the minimap button starts on the right edge, a little above the middle (10): bottom left (225,
  -- the old default) is where Forever puts the battleground and dungeon queue eye, which covers it,
  -- and bottom right (about 310-325) is where its zoom buttons show on hover (Blizzard_Minimap
  -- ZoomIn/ZoomOut anchors). Buttons never dragged move there once; a spot you chose stays
  db.minimap = db.minimap or { angle = 10, hide = false }
  if not db.minimapMoved2 then
    if db.minimap.angle == 225 or db.minimap.angle == 320 then db.minimap.angle = 10 end
    db.minimapMoved1, db.minimapMoved2 = nil, true
  end
  -- settings that no longer exist, cleared once: the icon picker (Target and Menu icons are fixed
  -- now), the group-buff switch (each group buff has its own tick) and "short buffs only" (always)
  if not db.removedSettings1 then
    db.actionIcons, db.groupBuffs, db.shortBuffsOnly = nil, nil, nil
    db.removedSettings1 = true
  end
  -- the old "Show your frame while solo" checkbox maps onto the Show frames choice (Always / In a group / Never)
  if db.showFrames == nil and db.showSolo ~= nil then db.showFrames = db.showSolo and "always" or "group" end
  db.showSolo = nil
  -- Show your target saved as a checkbox: on = above
  local function targetMode(l) if type(l.targetFrame) == "boolean" then l.targetFrame = l.targetFrame and "above" or "off" end end
  targetMode(db)
  for _, l in pairs(db.layouts or {}) do targetMode(l) end
  -- (Enemies too: a layout saved without a value would keep the current one when switching layouts,
  -- so a tick on Solo would leak into Party and Raid)
  for _, l in pairs(db.layouts or {}) do
    if type(l) == "table" and l.targetEnemies == nil then l.targetEnemies = false end
    if type(l) == "table" and l.targetFriends == nil then l.targetFriends = true end
    -- (Name color and Dispel bar too: a layout saved without them starts at their defaults)
    if type(l) == "table" and l.nameColor == nil then l.nameColor = "white" end
    if type(l) == "table" and l.dispelColor == nil then l.dispelColor = "trim" end
    if type(l) == "table" and l.manaText == nil then l.manaText = "off" end
    if type(l) == "table" and l.barOpacity == nil then l.barOpacity = 100 end
    if type(l) == "table" and l.oocFade == nil then l.oocFade = 0 end
  end
  -- a saved target markers checkbox becomes a size: each layout starts at the size it had
  -- (Blizzard's raid frames' 15 on 72 x 36, grown with the frame), 0 if it was unticked (only
  -- where that checkbox was ever saved: a new install gets the default 23)
  local function markerFrom(l)
    if l.markerSize ~= nil or db.raidMarkers == nil then return end
    if db.raidMarkers == false then l.markerSize = 0 return end
    local k = math.min((l.height or db.height or 54) / 36, (l.width or db.width or 110) / 72)
    l.markerSize = math.min(24, math.floor(15 * (k > 0 and k or 1) + 0.5))
  end
  markerFrom(db)
  for _, l in pairs(db.layouts or {}) do markerFrom(l) end
  db.raidMarkers = nil
  -- the target markers' range is Off, 10 to 24 (was Off, 15 to 30, default 23): the old default
  -- becomes the new one, a bigger size the new top
  if not db.markerScale14 then
    db.markerScale14 = true
    db.markerScale24 = nil
    local function rescale(l)
      if l.markerSize == 23 or l.markerSize == 16 then l.markerSize = 14 elseif (l.markerSize or 0) > 24 then l.markerSize = 24 end
    end
    rescale(db)
    for _, l in pairs(db.layouts or {}) do rescale(l) end
  end
  -- (Show your target is one setting for every group size. Per-size copies from older saves fold
  -- into it: on if any size had it on, Solo first, so nobody loses the frame because they logged out
  -- in a raid where it was off; the per-size copies go)
  if not db.targetOneForAll then
    db.targetOneForAll = true
    if db.layouts and db.targetFrame ~= "above" and db.targetFrame ~= "own" then
      for _, name in ipairs({ "solo", "party", "raid" }) do
        local l = db.layouts[name]
        if type(l) == "table" and (l.targetFrame == "above" or l.targetFrame == "own") then db.targetFrame = l.targetFrame break end
      end
    end
    for _, l in pairs(db.layouts or {}) do
      if type(l) == "table" then l.targetFrame, l.targetFriends, l.targetEnemies = nil, nil, nil end
    end
  end
  HK:SplitRaidLayout(db) -- (one Raid layout becomes one per raid size: GroupLayouts.lua)
  HK:BuffPointPerLook(db) -- (Quick Buff's own spot, per look from now on: GroupLayouts.lua)
  -- (a saved enemies setting on the target frame means "Anyone you target")
  if db.targetEveryone == nil and db.targetEnemies then db.targetEveryone = true end
  -- Pet side: pets used to sit on the side the frames grow toward, so frames growing left start
  -- with pets on the left and nothing moves
  local function petSide(l)
    if type(l) == "table" and l.petSide == nil then
      l.petSide = (type(l.growFrom) == "string" and l.growFrom:find("RIGHT")) and "left" or "right"
    end
  end
  petSide(db)
  for _, l in pairs(db.layouts or {}) do petSide(l) end
  for k, v in pairs(HK.SETTING_DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  -- buff helper: on/off, buffs you turned off, minutes left that count as "needs a refresh"
  if db.buffHelper == nil then db.buffHelper = true end
  db.buffRefresh = db.buffRefresh or 5
  -- group buffs (Prayer of Fortitude...): used once this many in your party or raid need the buff
  db.groupBuffMin = db.groupBuffMin or 3
  -- keys Quick Buff took over, and what they did before, so Clear can give them back
  db.replacedBindings = db.replacedBindings or {}
  -- a small mark on people missing a buff you can give
  -- the marks: a size on the Details tab (a saved "Mark who needs a buff" checkbox drew them at the
  -- buff icons' size): off stays off, on keeps that size
  if db.missingSize == nil then
    db.missingSize = db.buffMarkers == false and 0 or (db.iconSize or 12)
  end
  db.buffMarkers = nil
  -- settings that are automatic or a command: Blizzard's group frames hide while
  -- HealKit's show; the minimap button is hidden with /kit minimap
  db.hideBlizzard, db.hideBlizzardBeforeNever = nil, nil
  -- icon sizes start at 10 (smaller ones were hard to read): sizes 1-9 move up to 10 once
  if not db.iconMin10 then
    local keys = { "roleIconSize", "leaderIconSize", "classIconSize", "markerSize", "missingSize", "iconSize", "dispelSize" }
    local function lift(t)
      for _, k in ipairs(keys) do
        local v = t[k]
        if type(v) == "number" and v > 0 and v < 10 then t[k] = 10 end
      end
    end
    lift(db)
    for _, l in pairs(db.layouts or {}) do lift(l) end
    db.iconMin10 = true
  end
  -- frames are 54 tall by default; the old default 46 moves to 54 once
  if not db.height54 then
    if db.height == 46 then db.height = 54 end
    db.height54 = true
  end
  -- the out-of-range slider runs 5-50%; the old default 40% becomes the new 25% once
  if not db.rangeFade2 then
    if db.rangeFade == nil or db.rangeFade == 40 or db.rangeFade > 50 then db.rangeFade = 25 end
    db.rangeFade2 = true
  end
  -- first-time hints: everyone gets the first-login experience once more (window opening by
  -- itself, then the first-time hints)
  -- developer: /kit firstrun makes every login or /reload a first login (card and hints)
  if db.devFirstRun then db.welcomed, db.hints = nil, nil end
  if not db.firstRun6 then
    db.welcomed, db.hints, db.firstRun6 = nil, nil, true
  end
  -- the old dispel glow default 60 moves up to 80 (60 reads too faint)
  if not db.dispelGlow2 then
    if db.dispelGlow == 60 then db.dispelGlow = 80 end
    db.dispelGlow2 = true
  end
  -- the aggro and dispel glows' old default 80 moves to 40 (80 is too bright). Only the
  -- untouched default moves, in the live settings and in each saved layout per group size
  if not db.glows40 then
    if db.aggroGlow == 80 then db.aggroGlow = 40 end
    if db.dispelGlow == 80 then db.dispelGlow = 40 end
    for _, l in pairs(type(db.layouts) == "table" and db.layouts or {}) do
      if type(l) == "table" then
        if l.aggroGlow == 80 then l.aggroGlow = 40 end
        if l.dispelGlow == 80 then l.dispelGlow = 40 end
      end
    end
    db.glows40 = true
  end
  -- Show your target doesn't go off with Show frames on Never (or a group size's box unticked).
  -- Older saves with both keep the screen they had: their target frame goes off once
  if not db.targetOwn then
    local function keep(l)
      if l.showFrames == "never" and (l.targetFrame == "above" or l.targetFrame == "own") then l.targetFrame = "off" end
    end
    keep(db)
    for _, l in pairs(type(db.layouts) == "table" and db.layouts or {}) do
      if type(l) == "table" then keep(l) end
    end
    db.targetOwn = true
  end
  -- the hover card's saved checkbox maps onto the choice: unticked = Off
  if db.hideBindingCard then db.bindingCard, db.hideBindingCard = "off", nil end
  -- space counts from rim to rim in even 1 px steps (0 = one shared rim); older values sit
  -- 4 higher on this scale, so nothing moves on screen
  if not db.spacingRims then
    if db.spacing ~= nil then db.spacing = db.spacing + 4 end
    db.spacingRims = true
  end
  -- the bronze trim reaches the frame's edge (the old ring sat 2 in): space now counts from trim to
  -- trim, 4 less for the same look on screen
  if not db.spacingTrim then
    if db.spacing ~= nil then db.spacing = math.max(0, db.spacing - 4) end
    db.spacingTrim = true
  end
  -- (the range starts at 0: Bronze trim Off gives the borderless look; old negative values
  -- become 0, in every layout per group size too)
  if db.spacing and db.spacing < 0 then db.spacing = 0 end
  -- (a number saved for the five-second rule means on)
  local function fsr(v) if type(v) == "number" then return v > 0 end return v end
  db.fiveSecondRule = fsr(db.fiveSecondRule)
  for _, l in pairs(db.layouts or {}) do
    if type(l) == "table" then l.fiveSecondRule = fsr(l.fiveSecondRule) end
  end
  -- the five-second rule is on by default. Older saves get it on once, in the live settings and
  -- in each saved layout per group size; turning it off after that stays off
  if not db.fsrOnByDefault then
    db.fiveSecondRule = true
    for _, l in pairs(type(db.layouts) == "table" and db.layouts or {}) do
      if type(l) == "table" then l.fiveSecondRule = true end
    end
    db.fsrOnByDefault = true
  end
  for _, l in pairs(db.layouts or {}) do
    if type(l) == "table" and l.spacing and l.spacing < 0 then l.spacing = 0 end
  end
  -- once: a glow that is on gets its own level (the red bars' level, 30% when unset); red bars at
  -- 30% go off, any other level stays
  if not db.manaWarningSplit then
    local at = db.lowManaAt
    if at == nil then at = 30 end
    if (db.lowManaGlow or 0) > 0 and at > 0 then db.manaGlowAt = at end
    if at == 30 then db.lowManaAt = 0 end
    db.lowManaGlow = nil
    db.manaWarningSplit = true
  end
  for k, v in pairs(HK.LAYOUT_DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  db.healNumbers = nil -- (heal numbers under the cursor: no longer a setting)
  -- a saved Health % checkbox becomes a size: on means size 9
  if db.healthPercent ~= nil then
    if db.healthPercent and (db.percentSize or 0) == 0 then db.percentSize = 9 end
    db.healthPercent = nil
  end
  -- a saved Health % size + Show choice becomes one Health text choice (Off / Percent /
  -- Missing health), its size following the name's: a size above 0 means on
  if not db.healthTextMerged then
    db.healthText = (db.percentSize or 0) > 0 and (db.healthText == "missing" and "missing" or "percent") or "off"
    db.healthTextMerged = true
  end
  -- sizes saved under older, lower minimums come up to today's (40 for both)
  if db.width and db.width < 40 then db.width = 40 end
  if db.height and db.height < 40 then db.height = 40 end
  self.db = db
end

-- a column is in use: single keys unless unticked in the Keys menu; combos only once ticked, and
-- those with Cmd only while the Cmd column is on (their spells stay saved while hidden)
function HK:ModShown(prefix)
  local m, c = self.MOD_BY_PREFIX[prefix], self.cdb
  if not m or not c then return false end
  if m.combo then
    if not (c.combos and c.combos[prefix]) then return false end
    return not (m.keys.meta and c.hiddenMods["meta-"])
  end
  return not c.hiddenMods[prefix]
end

function HK:IsActive(prefix, inp)
  return self:InputShown(inp) and self:ModShown(prefix)
end

-- dead or a ghost, readable, and not a hunter's Feign Death (the game can report a feigning
-- hunter as dead: they kept their HoTs and buffs, but showed "Dead" with empty bars)
function HK:IsReallyDead(u)
  local ok, dead = pcall(UnitIsDeadOrGhost, u)
  if not ok or issecretvalue and issecretvalue(dead) or not dead then return false end
  if UnitIsFeignDeath then
    local ok2, feign = pcall(UnitIsFeignDeath, u)
    if ok2 and not (issecretvalue and issecretvalue(feign)) and feign then return false end
  end
  return true
end

-- (the game's gold, like the window's titles and the minimap tooltip)
function HK:Print(msg)
  print("|cffffd100HealKit|r " .. msg)
end

-- Protected frames (anything that casts) can't be changed in combat. Anything that touches them
-- goes through here: it runs now, or once combat ends. Same key = only the latest version runs.
local queued = {}
function HK:Safe(key, fn)
  if InCombatLockdown() then
    queued[key] = fn
    return false
  end
  fn()
  return true
end

-- one failing job must not drop the others queued with it (bindings, layout...). "login" builds
-- the frames, so it goes first (after a /reload in combat the others need them).
local function runQueued(run)
  local function go(key, fn)
    local ok, err = pcall(fn)
    if not ok then HK:Print(L["couldn't finish %s after combat: %s"]:format(key, tostring(err))) end
  end
  if run.login then go("login", run.login); run.login = nil end
  for key, fn in pairs(run) do go(key, fn) end
end

-- events that come in bursts (a 40-player raid forming, a spellbook update): do the work once,
-- a moment after the last one
local soonPending = {}
function HK:Soon(key, fn)
  if soonPending[key] then return end
  soonPending[key] = true
  C_Timer.After(0.2, function()
    soonPending[key] = nil
    fn()
  end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    HK:InitDB()
    -- a new character starts from its class's suggested layout, which then follows its level;
    -- a character that already had bindings keeps exactly what it had
    local cdb = HK.cdb
    if cdb.binds and not cdb.touched then cdb.noSuggestions = true end
    cdb.binds = cdb.binds or {}
    cdb.touched = cdb.touched or {}
    -- a new character gets its suggestions now; the others wait for SPELLS_CHANGED, once the
    -- spellbook has loaded (at login it can be half there)
    if next(cdb.binds) == nil then HK:UpdateSuggestedBinds() end
    HK:SeedEnemyBinds() -- (after the suggestions: a new character's Select and Menu are copied too)
    -- the frames are secure buttons: after a /reload in combat, build them once combat ends
    HK:Safe("login", function()
      HK:CreateFrames()
      HK:CreateMinimapButton()
      HK:CreateBuffHelper()
      HK:ApplyBindings()
      HK:Layout()
      -- first login: a small card next to the frames with your three clicks (Welcome.lua)
      if not HK.db.welcomed then
        HK.db.welcomed = true
        C_Timer.After(1, function() HK:ShowWelcome() end)
      end
    end)
    HK:Print(L["loaded. /healkit to set up your healing."])
    -- hidden with the hide/show key last time: say so, so nobody thinks HealKit broke
    if HK.cdb and HK.cdb.framesHidden then HK:Print(L["your frames are hidden. Type /kit toggle to show them."]) end
  elseif event == "SPELLS_CHANGED" then
    -- learned a spell or a rank: suggested slots may upgrade
    if HK.cdb and HK:UpdateSuggestedBinds() then
      HK:ApplyBindings()
      if HK.RefreshConfig then HK.RefreshConfig() end
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    -- combat is about to lock the frames: never get stuck with the preview's stand-ins (they all
    -- point at you) instead of your real group. This still runs before the lock.
    if HK.StopMoving and HK.anchor then HK:StopMoving() end
    -- a Move bar from the minimap's right-click goes away with the fight (nothing moves in combat);
    -- the setup window and the welcome card keep theirs
    if HK.handle and HK.handle:IsShown() and not (_G.HealKitConfig and _G.HealKitConfig:IsShown())
      and not (_G.HealKitWelcome and _G.HealKitWelcome:IsShown()) then
      HK.handle:Hide()
    end
    if HK.preview and HK.preview > 0 and HK.anchor then
      HK.previewPaused = HK.preview
      HK:SetPreview(0)
    end
    if HK.ApplyGroupLayout and HK.anchor then HK:ApplyGroupLayout(true) end
  elseif event == "PLAYER_REGEN_ENABLED" then
    local run = queued
    queued = {}
    runQueued(run)
    -- back to the preview if the window is still open on Layout or Display
    if HK.previewPaused then
      if HK.WantsPreview and HK.WantsPreview() then HK:SetPreview(HK.previewPaused) end
      HK.previewPaused = nil
    end
  elseif HK.db and HK.anchor then
    HK:Soon("layout", function() HK:Layout() end)
  end
end)

-- names shown in Options > Keybindings (the binding itself is in Bindings.xml)
BINDING_HEADER_HEALKIT = "HealKit"
_G["BINDING_NAME_CLICK HealKitBuffButton:LeftButton"] = L["HealKit Quick Buff"]
BINDING_NAME_HEALKIT_TOGGLE = L["Toggle HealKit"]
BINDING_NAME_HEALKIT_FRAMES = L["Toggle HealKit Frames"]

SLASH_HEALKIT1 = "/healkit"
SLASH_HEALKIT2 = "/kit"
-- developer commands (store screenshots, timing, first-login testing) answer only after "/kit dev"
-- on this account; for everyone else they behave like a plain /kit
local DEV = { shot = true, perf = true, firstrun = true, hints = true, newtest = true, unread = true, plate = true, atlas = true, atlaszoom = true, findspell = true, readyicons = true, icons = true, stacks = true }
SlashCmdList.HEALKIT = function(msg)
  local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd ~= "atlas" then arg = arg:lower() end -- (atlas takes a frame name: PlayerFrame keeps its capitals)
  if DEV[cmd] and not HK.db.dev then cmd = "" end
  if cmd == "dev" then
    HK.db.dev = not HK.db.dev or nil
    if not HK.db.dev then HK.db.devFirstRun = nil end -- nothing left on that can't be turned off
    HK:Print(HK.db.dev and "developer commands on: /kit shot, /kit perf, /kit firstrun, /kit hints, /kit newtest, /kit unread. /kit dev again to hide them."
      or "developer commands off.")
  elseif cmd == "test" or cmd == "debug" then -- HealKit Debug (Debug.lua): /kit debug [on|off] (/kit test too)
    HK:DebugCommand(arg)
  elseif cmd == "stacks" then -- the preview's sample icons wear a stack count (26 on buffs, 3 on debuffs)
    HK.fakeStacks = not HK.fakeStacks or nil
    HK:SetSampleAuras(HK.sampleAuras)
    HK:Print(HK.fakeStacks and "sample stacks on: open HealKit, Frames tab (the preview)." or "sample stacks off.")
  elseif cmd == "mark" then -- a screenshot + snapshot of this moment in the debug report, with an optional note
    HK:DebugMark(arg)
  elseif cmd == "report" then -- the debug report, ready to copy
    HK:DebugReport()
  elseif cmd == "toggle" then -- (hide or show the frames, like the keybind)
    HK:ToggleFramesHidden()
  elseif cmd == "minimap" then
    if arg == "reset" then -- (back to its default spot on the right edge, and shown)
      HK.db.minimap.angle, HK.db.minimap.minimapPos, HK.db.minimap.hide = 10, 10, false
    else
      HK.db.minimap.hide = not HK.db.minimap.hide
    end
    HK:UpdateMinimapButton()
  elseif cmd == "plate" then
    -- the Thanks page as a listed tipper sees it: your own name on the plate up top (this session only)
    HK.devPlate = not HK.devPlate or nil
    HK:Print(HK.devPlate and "Thanks page: your name on the plate (type /kit plate again to stop)." or "Thanks page: plate preview off.")
    if HK.AboutRefresh then HK.AboutRefresh() end
  elseif cmd == "firstrun" then
    HK.db.devFirstRun = not HK.db.devFirstRun or nil
    HK:Print(HK.db.devFirstRun and "every /reload is now a first login (type /kit firstrun again to stop)."
      or "first-login test mode off.")
  elseif cmd == "unread" then
    -- the HealKit tab's "!" back on, as if the latest marked release were still unread
    HK.db.aboutSeen, HK.db.aboutTabSeen = "", ""
    if HK.RefreshAboutBadge then HK.RefreshAboutBadge() end
    HK:Print("the HealKit tab's ! is back on (only if a release is marked with ! in CHANGELOG.md).")
  elseif cmd == "newtest" then
    -- mark every filled slot "New", to see the tag without waiting for a new rank
    HK.cdb.newKeys = HK.cdb.newKeys or {}
    for key in pairs(HK.cdb.binds or {}) do HK.cdb.newKeys[key] = true end
    if HK.RefreshConfig then HK.RefreshConfig() end
    HK:Print("every filled slot is marked New; hover a slot to clear it.")
  elseif cmd == "hints" then
    HK:ResetHints()
    HK:ShowWelcome(true)
  elseif cmd == "shot" then
    HK:Shot(arg ~= "" and arg or nil)
  elseif cmd == "atlas" then
    -- list every texture inside a Blizzard frame (default: the player frame) with its atlas or file,
    -- size and layer, saved in HealKitDB.atlasDump after /reload: to reuse
    -- Blizzard's exact art
    local root = _G[arg ~= "" and arg or "PlayerFrame"]
    if not root then HK:Print("no frame named " .. tostring(arg)) return end
    local out, seen = {}, {}
    local function walk(f, path, depth)
      if seen[f] or depth > 8 then return end
      seen[f] = true
      for _, r in ipairs({ f:GetRegions() }) do
        if r.GetTexture and r:GetObjectType() == "Texture" then
          local atlas = r.GetAtlas and r:GetAtlas()
          local file = r:GetTexture()
          local w, h = r:GetSize()
          local layer, sub = r:GetDrawLayer()
          out[#out + 1] = ("%s | %s | atlas=%s | file=%s | %.0fx%.0f | %s %s | shown=%s"):format(path,
            r:GetDebugName() or "?", tostring(atlas), tostring(file), w or 0, h or 0, tostring(layer),
            tostring(sub), tostring(r:IsShown()))
        elseif r:GetObjectType() == "FontString" then
          -- labels too: font object, file, size, flags, and the game string holding the same text
          local text = r:GetText()
          local fo = r:GetFontObject()
          local file, size, flags = r:GetFont()
          local global = "?"
          if text and text ~= "" then
            for k, v in pairs(_G) do
              if v == text and type(k) == "string" and k:upper() == k then global = k break end
            end
          end
          out[#out + 1] = ("%s | %s | text=%s | global=%s | fontobj=%s | font=%s %s %s | shown=%s"):format(path,
            r:GetDebugName() or "?", tostring(text), global, tostring(fo and fo:GetName()), tostring(file),
            tostring(size), tostring(flags), tostring(r:IsShown()))
        end
      end
      for _, ch in ipairs({ f:GetChildren() }) do
        walk(ch, path .. "/" .. (ch:GetDebugName() or "?"), depth + 1)
      end
    end
    walk(root, root:GetDebugName() or "root", 0)
    HK.db.atlasDump = out
    HK:Print(#out .. " textures saved. /reload to keep them.")
  elseif cmd == "icons" then
    -- the click actions' icon candidates (Select, Menu, Assist), slot-sized on a dark strip, numbered,
    -- to pick by eye. Atlas names, files or file IDs; "missing" when this client lacks one
    local v = HK.actionIcons
    if v and v:IsShown() then v:Hide() return end
    local ROWS = {
      { "Select", "Interface\\Cursor\\Point", "clickcast-icon-mouse", "newplayertutorial-icon-mouse-leftbutton",
        "Interface\\Icons\\Ability_Paladin_HandOfLight", "Interface\\Icons\\INV_Misc_Map_01", 132212 },
      { "Menu", 134331, "Interface\\Cursor\\Speak", "newplayertutorial-icon-mouse-rightbutton",
        "Interface\\Cursor\\Inspect", "common-search-magnifyingglass", "communities-icon-searchmagnifyingglass" },
      { "Assist", 132147, "Interface\\Cursor\\Attack", "Interface\\Icons\\Ability_Hunter_MasterMarksman",
        "Interface\\Icons\\INV_Misc_GroupLooking", "Interface\\Icons\\Ability_Warrior_BattleShout", "Interface\\Icons\\Ability_DualWield" },
    }
    if not v then
      v = CreateFrame("Frame", nil, UIParent)
      v:SetFrameStrata("TOOLTIP")
      v:SetSize(90 + 6 * 58, #ROWS * 62 + 20)
      v:SetPoint("CENTER", 0, 80)
      local bg = v:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints()
      bg:SetColorTexture(0.09, 0.07, 0.05, 0.96)
      for i, row in ipairs(ROWS) do
        local y = -12 - (i - 1) * 62
        local fs = v:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("TOPLEFT", 12, y - 12)
        fs:SetText(row[1])
        for j = 2, #row do
          local slot = v:CreateTexture(nil, "BORDER")
          slot:SetSize(40, 40)
          slot:SetPoint("TOPLEFT", 90 + (j - 2) * 58, y)
          slot:SetColorTexture(0, 0, 0, 0.7)
          local t = v:CreateTexture(nil, "ARTWORK")
          t:SetSize(36, 36)
          t:SetPoint("CENTER", slot)
          local name = row[j]
          local ok
          if type(name) == "number" or name:find("\\", 1, true) then ok = t:SetTexture(name)
          elseif C_Texture.GetAtlasInfo(name) then ok = t:SetAtlas(name) end
          local num = v:CreateFontString(nil, "OVERLAY", ok and "GameFontHighlightSmall" or "GameFontRedSmall")
          num:SetPoint("TOP", slot, "BOTTOM", 0, -2)
          num:SetText(ok and tostring(j - 1) or (j - 1) .. " missing")
        end
      end
      HK.actionIcons = v
    end
    v:Show()
    HK:Print("click action icons: Select, Menu, Assist, numbered 1 to 6 (6 on Select and 1 on Menu and Assist are today's). /kit icons again to hide.")
  elseif cmd == "readyicons" then
    -- the ready-check icon sets this client has, side by side on a frame-grey strip, to pick one
    -- (UI-LFG-ReadyMark's dark halo looks heavy on the frames). Atlas names or files.
    local v = HK.readyIcons
    if v and v:IsShown() then v:Hide() return end
    local SETS = {
      { "1 current (UI-LFG-*Mark)", "UI-LFG-ReadyMark", "UI-LFG-DeclineMark", "UI-LFG-PendingMark" },
      { "2 raid (UI-LFG-*Mark-Raid)", "UI-LFG-ReadyMark-Raid", "UI-LFG-DeclineMark-Raid", "UI-LFG-PendingMark-Raid" },
      { "3 classic files (ReadyCheck-*)", "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady", "Interface\\RaidFrame\\ReadyCheck-Waiting" },
      { "4 common-icon-*", "common-icon-checkmark", "common-icon-redx", "common-icon-undo" },
      { "5 checkbox + loot pass", "Interface\\Buttons\\UI-CheckBox-Check", "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Interface\\RaidFrame\\ReadyCheck-Waiting" },
      { "6 dots (Indicator-*)", "Interface\\COMMON\\Indicator-Green", "Interface\\COMMON\\Indicator-Red", "Interface\\COMMON\\Indicator-Yellow" },
      { "7 checkmark-minimal", "checkmark-minimal", "common-icon-redx", "UI-LFG-PendingMark" },
      { "8 quest tracker", "UI-QuestTracker-Tracker-Check", "UI-QuestTracker-Objective-Fail", "UI-QuestTracker-Objective-Nub" },
    }
    if not v then
      v = CreateFrame("Frame", nil, UIParent)
      v:SetFrameStrata("TOOLTIP")
      v:SetSize(420, #SETS * 34 + 16)
      v:SetPoint("CENTER", 0, 80)
      local bg = v:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints()
      bg:SetColorTexture(0.62, 0.62, 0.62, 1) -- (about a full health bar in class grey)
      for i, set in ipairs(SETS) do
        local y = -8 - (i - 1) * 34
        local fs = v:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", 10, y - 8)
        fs:SetShadowOffset(1, -1)
        fs:SetText(set[1])
        for j = 2, 4 do
          local t = v:CreateTexture(nil, "ARTWORK")
          t:SetSize(22, 22)
          t:SetPoint("TOPLEFT", 260 + (j - 2) * 50, y - 4)
          local name = set[j]
          local isFile = name:find("\\", 1, true)
          local ok = isFile and t:SetTexture(name) or (not isFile and C_Texture.GetAtlasInfo(name) and t:SetAtlas(name))
          if not ok and not (isFile or C_Texture.GetAtlasInfo(name)) then
            local miss = v:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
            miss:SetPoint("CENTER", t)
            miss:SetText("missing")
          end
        end
      end
      HK.readyIcons = v
    end
    v:Show()
    HK:Print("ready-check icons: ready, not ready, waiting per row. /kit readyicons again to hide.")
  elseif cmd == "atlaszoom" then
    -- the right end of the player frame's trim, straight from Blizzard's file at its real resolution
    -- (the atlas is 2x: 396x142 px in a 2048x1024 file, 8036209), each source pixel a sharp block,
    -- with a grid line every 10 px (numbers = file px from the atlas' top-left), to cut exact pieces
    local v = HK.atlasZoom
    if v and v:IsShown() then v:Hide() return end
    local FILE, FW, FH = 8036209, 2048, 1024
    local X0, Y0, W, H, Z = 1203 + 336, 1, 60, 142, 5 -- atlas x 336..395, all rows
    if not v then
      v = CreateFrame("Frame", nil, UIParent)
      v:SetFrameStrata("TOOLTIP")
      v:SetSize(W * Z, H * Z)
      v:SetPoint("CENTER")
      local bg = v:CreateTexture(nil, "BACKGROUND")
      bg:SetPoint("TOPLEFT", -40, 20)
      bg:SetPoint("BOTTOMRIGHT", 10, -10)
      bg:SetColorTexture(1, 0, 1, 1)
      local t = v:CreateTexture(nil, "ARTWORK")
      t:SetAllPoints()
      t:SetTexture(FILE, "CLAMP", "CLAMP", "NEAREST")
      t:SetTexCoord(X0 / FW, (X0 + W) / FW, Y0 / FH, (Y0 + H) / FH)
      for i = 0, W, 10 do
        local l = v:CreateTexture(nil, "OVERLAY")
        l:SetColorTexture(0, 1, 1, 0.5)
        l:SetSize(1, H * Z)
        l:SetPoint("TOPLEFT", i * Z, 0)
        local n = v:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        n:SetPoint("BOTTOM", v, "TOPLEFT", i * Z, 2)
        n:SetText(336 + i)
      end
      for j = 0, H, 10 do
        local l = v:CreateTexture(nil, "OVERLAY")
        l:SetColorTexture(0, 1, 1, 0.5)
        l:SetSize(W * Z, 1)
        l:SetPoint("TOPLEFT", 0, -j * Z)
        local n = v:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        n:SetPoint("RIGHT", v, "TOPLEFT", -4, -j * Z)
        n:SetText(j)
      end
      HK.atlasZoom = v
    end
    v:Show()
    HK:Print("trim zoom: right end of the player frame, source pixels. /kit atlaszoom again to hide.")
  elseif cmd == "perf" and arg == "login" then
    HealKitDB.perfAtLogin = true
    HK:Print("the next /reload or login is measured from the start (30 s). /reload now, then /reload again after it ends.")
  elseif cmd == "perf" then
    HK:StartPerf(tonumber(arg))
  elseif cmd == "findspell" then
    HK:FindSpell(arg)
  elseif cmd == "reset" then
    HK.db.point = nil
    HK:InitDB()
    HK:Safe("anchor", function() HK:PlaceAnchor() end)
    HK:Print(L["frames moved back to the default spot."])
  else
    HK:ToggleConfig()
  end
end
