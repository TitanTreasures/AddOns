-- The two frame tabs, built from the same row kinds (Blizzard's Settings-panel sliders, dropdowns
-- and checkboxes). Every change shows live on the preview frames; nothing to save or apply.
--   Frames: the boxes themselves (size, border, arrangement, which show).
--   Details: what's inside each box (text, icons, colors, glows).
-- Both follow the layout per group size (GroupLayouts.lua) when it's on.
local _, HK = ...
local L = HK.L

local LABEL_X = 40
local SLIDER_X = 210
local SLIDER_W = 220
local ROW_H = 30
local CHECK_H = 30
local CHECK_COL2 = 300 -- a checkbox with sameLine sits in this second column, on the row above's line

-- a slider with firstOn skips the useless low values (Off, then straight to sizes you can actually
-- see): its positions are Off, firstOn, firstOn+1...
-- a slider with stops has exactly those values, one position each (the glows: Off, Border, 10-100%;
-- step 1); `named` shows a word instead of a value (5 = Border)
local function toPos(row, v)
  if row.stops then
    for i, s in ipairs(row.stops) do if v <= s then return i - 1 end end
    return #row.stops - 1
  end
  if not row.firstOn or v == 0 then return v end
  return math.max(1, v - row.firstOn + 1)
end
local function fromPos(row, p)
  if row.stops then return row.stops[math.max(1, math.min(#row.stops, p + 1))] end
  if not row.firstOn or p == 0 then return p end
  return p + row.firstOn - 1
end
local GLOW_STOPS = { 0, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }
-- Fade out of combat (Frames, Look): Off, 10-90% faded, then Hidden
local OOC_STOPS = { 0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }
local OOC_HIDDEN = { [100] = L["Hidden"] }
-- the first step after Off: the color alone, no glow ("Outline" for the target's white outline)
local COLOR_ONLY = { [5] = L["Color"] }
local OUTLINE_ONLY = { [5] = L["Outline"] }

-- the Frames tab: the boxes themselves (how big, their border, where they go, which ones show)
local FRAMES_PAGE = {
  -- the master switch first: Never greys out the rest of the tab
  {
    rows = {
      { tip = L["Always: your own frame too when you're solo, to heal yourself while questing. Never: no group frames, only the Quick Buff button and your target if Show your target is on. To hide them for a moment, set a key for Toggle HealKit Frames in the game's Keybindings, or type /kit toggle."], key = "showFrames", label = L["Show frames"], choices = {
        { "always", L["Always"] }, { "group", L["In a group"] }, { "never", L["Never"] } },
        -- a layout per group size: "Show HealKit frames in a raid", ticked or not, in this row's place
        alt = { when = function() return HK:PerGroupShown() end,
          check = function() return L["Show HealKit frames"] end, -- (the tab above says which group size)
          tip = L["Unticked: no HealKit frames for this group size, and Blizzard's group frames come back. Show your target still works."],
          get = function() return HK.db.showFrames ~= "never" end,
          set = function(on) HK.db.showFrames = on and "always" or "never"; HK:HideBlizzardFrames(); HK:RefreshBuffs() end },
        -- Never: no HealKit frames, so Blizzard's come back (and hide again when HealKit's do); Quick
        -- Buff's sample shows or goes at once
        onChange = function() HK:HideBlizzardFrames(); HK:RefreshBuffs() end },
      -- both sets at once, for who wants Blizzard's too, off by default. Per group size,
      -- grayed on Solo: Blizzard shows no group frames solo
      { tip = L["Keeps Blizzard's party and raid frames on screen too, next to HealKit's."], key = "keepBlizzard", notSolo = true, check = L["Also show Blizzard's group frames"],
        onChange = function() HK:HideBlizzardFrames() end },
      -- hide and show the frames in one press (the same button as Quick Buff's key, BuffsTab.lua)
      { keybind = "HEALKIT_FRAMES", label = L["Hide or show in one press"],
        tip = L["A key that hides your frames and brings them back, anywhere in the game. /kit toggle does the same."] },
    },
  },
  {
    title = L["Size"],
    rows = {
      { tip = L["Everything bigger or smaller together: frames, trim, text and icons, without changing their shape."], key = "frameScale", hintTarget = "scaleSlider", hintDone = "scale", label = L["Scale"], min = 50, max = 200, step = 5, suffix = "%" },
      { key = "width", label = L["Width"], min = 40, max = 200, step = 2 },
      { key = "height", label = L["Height"], min = 40, max = 80, step = 1 },
      { tip = L["The gap between two frames, from trim to trim. With Bronze trim Off, 0 gives one shared thin border."], key = "spacing", label = L["Space between frames"], min = 0, max = 16, step = 1 },
      { tip = L["The bar under the health: mana, energy or rage, in its own color. Off hides it."], key = "manaHeight", label = L["Power bar"], min = 0, max = 14, step = 1, zero = L["Off"] },
    },
  },
  {
    title = L["Look"],
    rows = {
      -- the health bar's color, first in Look
      { tip = L["The health bar's color: each player's class color, the classic green, or by health: green at full, yellow at half, red when low."], key = "classColors", label = L["Health color"], choices = {
        { true, L["Class color"] }, { false, L["Green"] }, { "health", L["By health"] } } },
      -- Off first, then 40-100% (firstOn 36: position 5 is 40%); Off is stored as 0: a thin dark
      -- border, and the bars fill the frame
      { tip = L["How bright the bronze trim around each frame is. Off: a thin dark border, and the bars fill the frame."], key = "trimBrightness", label = L["Bronze trim"], min = 0, max = 100, step = 5, zero = L["Off"], firstOn = 36, suffix = "%" },
      -- the whole frame, range fade on top (FrameCells: the range check sets both)
      { tip = L["How solid your frames are, everything on them included: 100% is fully solid, lower lets the game show through. Players out of range fade further on top."], key = "barOpacity", label = L["Opacity"], min = 30, max = 100, step = 5, suffix = "%",
        onChange = function() if HK.RedrawAllCells then HK:RedrawAllCells() end end },
      -- out of a fight only: back to Opacity the moment a fight starts (FrameCells: HK:FrameOpacity);
      -- Hidden: the frames' show rules hide them out of combat (Frames.lua). The preview plays a fight;
      -- moving the slider shows the out-of-combat look on it for a moment
      { tip = L["Your frames fade by this much while you're out of combat, and come back as soon as a fight starts. Hidden: they only show in a fight."], key = "oocFade", demo = "ooc", label = L["Fade out of combat"], min = 0, max = 100, step = 1, stops = OOC_STOPS, named = OOC_HIDDEN, zero = L["Off"], suffix = "%",
        onChange = function() if HK.RedrawAllCells then HK:RedrawAllCells() end end },
      -- only faint values read as "too far": past about half, far players look like close ones
      { tip = L["How faded players look when they are too far for your heals. Lower is fainter."], key = "rangeFade", notSolo = true, label = L["Out-of-range fade"], min = 5, max = 50, step = 5, suffix = "%" },
    },
  },
  {
    title = L["Arrangement"],
    rows = {
      { tip = L["Columns: each group is a column, groups side by side. Rows: each group is a row, groups one under the other, unless you put more side by side."], key = "groupDirection", notSolo = true, label = L["Groups"], choices = {
        { "columns", L["Columns"] }, { "rows", L["Rows"] } },
        -- (Groups side by side goes back to the new choice's own default: all for Columns, one for Rows)
        onChange = function(before) if before ~= HK.db.groupDirection then HK.db.groupsAcross = nil end end },
      -- raids only (grayed for Solo and Party: one group). Each raid size offers only the numbers
      -- that change something; "all" is shown as that size's number of groups. A preview too small
      -- to show it jumps to the look's biggest size (Config.lua: ShowLinesPreview)
      { tip = L["How many groups sit next to each other across the screen. The next ones start a new line under them."], key = "groupsAcross", needs = "raidOnly", label = L["Groups side by side"], choices = {
        { 0, L["All"] }, { 4, L["%d groups"]:format(4) }, { 2, L["%d groups"]:format(2) }, { 1, L["1 group"] } },
        get = function()
          local v, max = HK:GroupsAcross(), HK:LookGroups()
          if max and v >= max then return 0 end -- (as many as the look has: that's all of them)
          return v
        end,
        offers = function(v) local max = HK:LookGroups() return not max or v == 0 or v < max end,
        choiceText = function(v, text) local max = HK:LookGroups() return (v == 0 and max) and L["%d groups"]:format(max) or text end,
        onChange = function() if HK.ShowLinesPreview then HK:ShowLinesPreview() end end },
      { tip = L["Group order keeps the game's order. Tanks, then healers puts them first in each group. You first or You last puts your own frame at the start or the end of your group, and in a raid your group first or last. You, then tanks and healers puts your own frame first, then the tanks and healers, your group first in a raid."], key = "sortBy", notSolo = true, label = L["Order in a group"], choices = {
        { "group", L["Group order"] }, { "role", L["Tanks, then healers"] }, { "meroles", L["You, then tanks and healers"] },
        { "mefirst", L["You first"] }, { "melast", L["You last"] } } },
      -- (one name and the same choices on every group size; the tooltip says what it does with
      -- one frame)
      { tip = L["Which way new frames are added from the Move bar. From the middle keeps them centered on it whatever the group's size. Solo, it puts the Quick Buff button above or below."], key = "growFrom", label = L["Grow direction"], choices = {
        { "TOPLEFT", L["Down and right"] }, { "TOPRIGHT", L["Down and left"] }, { "TOP", L["Down from the middle"] },
        { "BOTTOMLEFT", L["Up and right"] }, { "BOTTOMRIGHT", L["Up and left"] }, { "BOTTOM", L["Up from the middle"] } },
        onChange = function(before) HK:KeepFirstFrame(before) end },
      -- (Show your target is on its own Target tab: Config.lua)
      { tip = L["Hunter and warlock pets get a narrower frame next to their owner."], key = "petFrames", label = L["Pet frames"], choices = {
        { "party", L["In a party"] }, { "both", L["Party and raid"] }, { "off", L["Off"] } },
        -- a layout per group size: shown or not for this size (a raid's "on" is Party and raid)
        alt = { when = function() return HK:PerGroupShown() end,
          check = function() return L["Show pet frames"] end,
          tip = L["Hunter and warlock pets get a narrower frame next to their owner."],
          get = function()
            local v = HK.db.petFrames
            if HK.RAID_LAYOUTS[HK:EditingLayout()] then return v == "both" end
            return v ~= "off"
          end,
          set = function(on)
            local raid = HK.RAID_LAYOUTS[HK:EditingLayout()]
            HK.db.petFrames = not on and "off" or raid and "both" or "party"
          end } },
      -- the side on screen; greyed with pets off, or in Rows (pets sit under their owner there)
      { tip = L["Which side of their owner pet frames sit on. Left keeps the owner's right side free for Past the edge (Overheal and Shields)."], key = "petSide", needs = "petColumns", label = L["Pet side"], choices = {
        { "right", L["On the right"] }, { "left", L["On the left"] } } },
    },
  },
}

-- the Details tab: what's inside each box (text, icons, colors, glows)

local DETAILS_PAGE = {
  {
    title = L["Text"],
    rows = {
      { tip = L["The size of the names. Off hides them."], key = "fontSize", label = L["Name"], min = 0, max = 18, step = 1, zero = L["Off"], firstOn = 7 },
      { tip = L["Where the name and the health text sit. Top or bottom keeps them clear of the icons in the corners."], key = "namePosition", label = L["Text position"], choices = {
        { "top", L["Top"] }, { "middle", L["Middle"] }, { "bottom", L["Bottom"] } } },
      { tip = L["The names' color: white, or each player's class color."], key = "nameColor", label = L["Name color"], choices = {
        { "white", L["White"] }, { "class", L["Class color"] } } },
      { tip = L["A number under the name. Percent: 62%. Missing health: -354, how much a heal can fill (nothing at full health). Health: 1234. Health and percent: 1234 (62%)."], key = "healthText", label = L["Health text"], choices = {
        { "off", L["Off"] }, { "percent", L["Percent"] }, { "missing", L["Missing health"] }, { "health", L["Health"] }, { "both", L["Health and percent"] } } },
      -- on the power bar itself, for players who use mana; greyed out with the Power bar Off
      { tip = L["A number on the mana bar, for players who use mana. Percent: 62%. Mana: 1234. Missing mana: -354 (nothing at full mana). Mana and total: 1234 / 2000."], key = "manaText", needs = "manaHeight", label = L["Mana text"], choices = {
        { "off", L["Off"] }, { "percent", L["Percent"] }, { "mana", L["Mana"] }, { "missing", L["Missing mana"] }, { "both", L["Mana and total"] } } },
    },
  },
  {
    title = L["Icons"],
    rows = {
      { tip = L["How much each frame shows. Clean: health, the dispel glow, your heals over time and markers. Standard: adds roles, the leader, debuffs from enemies and missing buffs. Everything: adds class icons. The sliders below fine-tune it."],
        key = "iconDetail", label = L["Detail"], choices = { { "clean", L["Clean"] }, { "standard", L["Standard"] }, { "everything", L["Everything"] } },
        get = function() return HK:IconDetail() end, set = function(v) HK:SetIconDetail(v) end },
      { tip = L["Hover a buff or debuff icon, or a missing buff, to see what it does and how long it lasts. A click on an icon still casts on the player. Try it on the preview."],
        key = "iconTooltips", label = L["Icon info"], choices = { { "always", L["Always"] }, { "ooc", L["Out of combat"] }, { "off", L["Off"] } },
        onChange = function() HK:SyncIconMouse() end },
      -- the icons that don't count down first (role, leader and class top left, target markers, the missing-buff
      -- marks), then the timed ones (yours, the enemies' with its checkbox), then the seconds that
      -- go on those timed ones
      { tip = L["The tank or healer icon, top left."], key = "roleIconSize", notSolo = true, label = L["Role"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      { tip = L["A crown for the group leader, bottom right. In a raid, a badge for assistants, and a shield or swords for the main tank and main assist."], key = "leaderIconSize", notSolo = true, label = L["Leader"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      { tip = L["The class icon, top left next to the role, to tell classes apart without their colors."], key = "classIconSize", label = L["Class"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      -- target markers, in front of the name; the ready check shows there at the same size and never
      -- turns off (Off hides the markers only: a ready check is something a healer always wants)
      { tip = L["The target marker someone wears, like the star or the skull, in front of their name. The ready check shows there at the same size and takes its place while it runs. Off hides only the markers."], key = "markerSize", label = L["Target markers"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      { tip = L["Dimmed icons, bottom right: the buffs you can give that this player is missing. Out of combat."], key = "missingSize", label = L["Missing buffs"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      { tip = L["The ones you cast, top right: Fear Ward, Power Infusion and the like, then your heals over time. Bottom right: a big defensive on them, like Shield Wall or Blessing of Protection. On an enemy you target: your damage over time."], key = "iconSize", hintTarget = "displayTourTarget", label = L["Your buffs"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      -- one row of enemy debuffs (the color says whether you can remove it), and Blizzard's own
      -- "only dispellable" choice for who wants less
      { tip = L["Debuffs, bottom left. The ones you can remove show in their type's color, the others in grey, boss debuffs in gold, and the ones you caused, like Weakened Soul, in dark red."], key = "dispelSize", label = L["Debuffs"], min = 0, max = 24, step = 1, zero = L["Off"], firstOn = 10 },
      { tip = L["Hides the enemy debuffs you can't remove."], key = "onlyDispellable", check = L["Show only the ones you can dispel"], needs = "dispelSize" },
      { tip = L["Counts down the seconds left on each buff and debuff icon, in and out of combat."], key = "auraTimers", check = L["Show seconds left on every buff and debuff"] },
    },
  },
  {
    title = L["Highlights"],
    rows = {
      -- the overheal's look: the bronze steps stay the default, the two bars are for who
      -- wants to see the amount (Frames.lua: HK:BuildOverhealLooks)
      { tip = L["How a heal past full health shows. Bronze glow: the edge glows, more the more is wasted. Past the edge: the extra heal shows outside the frame (single column only, with pets on the left). Over the bar: the extra heal is drawn back over their health."], key = "overhealLook", label = L["Overheal"], choices = {
        { "glow", L["Bronze glow"] }, { "edge", L["Past the edge"] }, { "wrap", L["Over the bar"] } },
        note = function() return HK:OverhealNote("overhealLook") end,
        noteTip = L["Past the edge shows the extra heal in the free room on the right of each frame, so it needs one column of frames with nothing on their right. Frames show Over the bar instead with Groups on Rows, with pets on the right, and in a raid with groups side by side or its Pets column. Close to the right edge of the screen, part of it is cut off."] },
      -- the shield's part past full health, in the same places as the overheal (FrameBars.lua:
      -- HK:BuildOverhealLooks); the part that fits in missing health always shows in the bar
      { tip = L["How a shield past full health shows. Edge glow: the edge glows white. Past the edge: the rest of the shield shows outside the frame (single column only, with pets on the left). Over the bar: the rest of the shield is drawn back over their health."], key = "shieldLook", demo = "shield", label = L["Shields"], choices = {
        { "glow", L["Edge glow"] }, { "edge", L["Past the edge"] }, { "wrap", L["Over the bar"] } },
        note = function() return HK:OverhealNote("shieldLook") end,
        noteTip = L["Past the edge shows the rest of the shield in the free room on the right of each frame, so it needs one column of frames with nothing on their right. Frames show Over the bar instead with Groups on Rows, with pets on the right, and in a raid with groups side by side or its Pets column. Close to the right edge of the screen, part of it is cut off."] },
      -- the frame's looks, each Off, the color alone, then a glow of growing strength: your target,
      -- aggro, a debuff you can remove; then the dispel's bar, its own choice (it works with the trim Off)
      { tip = L["A white outline on your current target's frame. Outline: the outline alone. Glow: a glow around it too."], key = "targetGlow", demo = "target", label = L["Target outline"], valueFormat = L["Glow %s"], min = 0, max = 100, step = 1, stops = GLOW_STOPS, named = OUTLINE_ONLY, zero = L["Off"], suffix = "%" },
      { tip = L["Anyone a monster is attacking: their trim in the threat color. Color: the color alone. Glow: a glow around the frame too."], key = "aggroGlow", demo = "aggro", label = L["Aggro trim"], valueFormat = L["Glow %s"], min = 0, max = 100, step = 1, stops = GLOW_STOPS, named = COLOR_ONLY, zero = L["Off"], suffix = "%" },
      { tip = L["A debuff you can remove: the trim in the debuff's color. Color: the color alone. Glow: a glow around the frame too."], key = "dispelGlow", demo = "dispel", label = L["Dispel trim"], valueFormat = L["Glow %s"], min = 0, max = 100, step = 1, stops = GLOW_STOPS, named = COLOR_ONLY, zero = L["Off"], suffix = "%" },
      { tip = L["A debuff you can remove: the health bar takes the debuff's color."], key = "dispelColor", demo = "dispel", label = L["Dispel bar"], choices = {
        { "trim", L["Off"] }, { "bar", L["Debuff color"] } } },
      -- the light after a spell that costs mana: on or off, under Highlights with the other lights
      { tip = L["After you spend mana, your mana barely regenerates for 5 seconds (the five-second rule). With this on, the line between your own bars lights up over those 5 seconds: when it's lit to the end, full regeneration is back."], key = "fiveSecondRule", check = L["Five-second rule"], needs = "manaHeight",
        onChange = function() HK:UpdateFsrPreview() end },
      -- low mana: mana bars turn red below the level; your screen's edges glow blue (LowMana.lua)
      { tip = L["Mana bars turn red below this much mana: yours and everyone's in your group."], key = "lowManaAt", demo = "lowmana", label = L["Red mana bars"], valueFormat = L["Below %s"], min = 0, max = 50, step = 5, zero = L["Off"], suffix = "%" },
      { tip = L["The edges of your screen glow blue when your own mana drops below this much."], key = "manaGlowAt", demo = "lowmanaglow", label = L["Blue screen edges"], valueFormat = L["Below %s"], min = 0, max = 50, step = 5, zero = L["Off"], suffix = "%" },
      { tip = L["When a spell fails because you don't have enough mana, \"Out of mana!\" goes to your group's chat. At most once every 30 seconds, never in a battleground."], key = "oomMessage", check = L["Tell your group when you're out of mana"] },
    },
  },
}

-- (Show frames on Never: every other row of the Frames and Details tabs greyed out, nothing on
-- them does anything then)
for _, page in ipairs({ FRAMES_PAGE, DETAILS_PAGE }) do
  for _, section in ipairs(page) do
    for _, row in ipairs(section.rows) do
      if row.key ~= "showFrames" then row.needsFrames = true end
    end
  end
end

-- a one-line explanation on hover, for the settings that aren't obvious (Blizzard's settings style)
-- above: the tooltip sits over the hovered text instead of to its right (a label's hover area
-- reaches the control, so to its right the tooltip would cover the slider or the menu)
local function tipOn(f, title, text, above)
  if not text then return end
  f:EnableMouse(true)
  f:HookScript("OnEnter", function(self)
    if above then
      GameTooltip:SetOwner(self, "ANCHOR_NONE")
      GameTooltip:ClearAllPoints()
      GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT", 0, 2)
    else
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    end
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- hintKey: this page's first-time hint; it points at the first control and closes at the first
-- change the player makes
-- opts (the Frames tab's sections): noHint, resetPoint, onJump (search: open this section)
local function buildPage(self, page, sections, hintText, hintKey, top, tabName, opts)
  opts = opts or {}
  local syncs, keys, resets = {}, {}, {}
  -- a row with "needs" is grayed out while the setting it depends on is off (Show under Health
  -- text, Position under Name, the five-second rule without a power bar)
  local gates = {}
  local function applyGates() for _, fn in ipairs(gates) do fn() end end
  local function isOn(key)
    local v = self.db[key]
    if key == "showFrames" then return v ~= "never" end -- (the Frames tab's master switch)
    if key == "targetFrame" then return v == "above" or v == "own" end -- (Enemies too needs it on)
    if key == "petColumns" then return self.db.petFrames ~= "off" and self.db.groupDirection ~= "rows" end
    if key == "raidOnly" then -- (Groups side by side: raids only)
      local e = self:PerGroupShown() and self:EditingLayout()
      return e ~= "solo" and e ~= "party"
    end
    return (type(v) == "number" and v > 0) or v == true
  end
  -- grayed out: a row that needs another setting on (needs), or that does nothing for the group
  -- size being edited (notSolo: one frame has no groups, order or role); grayed rather than
  -- hidden, so rows don't jump when you switch tabs
  local function gate(row, control, text)
    -- the settings search (Search.lua): every row, once, with its name, tab, tooltip and choices;
    -- the glow spans the checkbox and its words, or the label and its control
    if HK.SearchAdd and row.key then
      local names = {}
      local keys = {}
      for _, c in ipairs(row.choices or {}) do names[#names + 1] = c[2]; keys[#keys + 1] = c[1] end
      local isCheck = control and control.GetObjectType and control:GetObjectType() == "CheckButton"
      -- its value now, in the words the control shows (a choice's name, On/Off, a number)
      local function value()
        local v = self.db[row.key]
        if row.get then local okG, r = pcall(row.get) if okG then v = r end end
        if row.check then return v and L["On"] or L["Off"] end
        for _, c in ipairs(row.choices or {}) do
          if c[1] == v then return row.choiceText and row.choiceText(c[1], c[2]) or c[2] end
        end
        if type(v) == "number" then
          if v == 0 and row.zero then return row.zero end
          if row.named and row.named[v] then return row.named[v] end
          return v .. (row.suffix or "")
        end
        return ""
      end
      HK.SearchAdd({ name = row.check or row.label, tab = opts.searchTab or tabName, section = opts.searchSection or row.hkSection, tip = row.tip, key = row.key,
        choices = names, choiceKeys = keys, value = value, target = isCheck and control or text, right = isCheck and text or control,
        onJump = opts.onJump })
    end
    if not row.needs and not row.notSolo and not row.needsFrames then return end
    gates[#gates + 1] = function()
      -- (Show your target stays usable with the frames off: the target frame keeps its own
      -- setting)
      local on = (not row.needs or isOn(row.needs)) and (not row.needsFrames or isOn("showFrames")
        or row.key == "targetFrame" or row.key == "targetEnemies")
      if row.notSolo and self:PerGroupShown() and self:EditingLayout() == "solo" then on = false end
      if control and control.SetEnabled then control:SetEnabled(on) end
      if text then text:SetFontObject(on and "GameFontHighlight" or "GameFontDisable") end
    end
    if row.notSolo and control then
      control:HookScript("OnEnter", function(c)
        if self:PerGroupShown() and self:EditingLayout() == "solo" then
          GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
          GameTooltip:AddLine(L["Not used when solo"], 1, 1, 1)
          GameTooltip:Show()
        end
      end)
      control:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
  end
  local function changed()
    if hintKey then self:HintDone(hintKey) end
    applyGates()
  end
  local function firstControl(f) end -- (the Details hint points at Buffs and debuffs: hintTarget)
  -- a row the onboarding points at (hintTarget = the key HK stores it under; Scale on
  -- Frames, Buffs and debuffs on Details)
  local function hintControl(row, f) if row.hintTarget then self[row.hintTarget] = f end end

  local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 70, -46) -- under the character name, like the Healing tab
  hint:SetPoint("RIGHT", -169, 0) -- (stops before the search box: 150 wide, 11 from the edge, 8 of air)
  hint:SetJustifyH("LEFT")
  hint:SetText(type(hintText) == "function" and hintText() or hintText)
  if opts.noHint then hint:Hide() end
  if type(hintText) == "function" then syncs[#syncs + 1] = function() hint:SetText(hintText()) end end

  -- left of Per group size / Same for all groups (140 wide, 16 from the edge), like Blizzard's
  -- Defaults next to a section; 90 wide so it clears the Solo/Party/Raid tabs at the narrowest window
  local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  reset:SetSize(90, 22)
  if opts.resetPoint then reset:SetPoint(unpack(opts.resetPoint)) else reset:SetPoint("TOPRIGHT", -(16 + 140 + 8), -72) end
  reset:SetText(L["Reset"])

  local y = -80 - (top or 0)
  for _, section in ipairs(sections) do
    -- (a section without a title: its rows first, no header; Show frames on the Frames tab)
    if section.title then
      local header = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      header:SetPoint("TOPLEFT", 24, y)
      header:SetText(section.title)
      if section.titleWhenPerGroup then
        syncs[#syncs + 1] = function() header:SetText(self:PerGroupShown() and section.titleWhenPerGroup or section.title) end
      end
      y = y - 25
    else
      y = y - 7 -- (centered between the line above and the next section's title)
    end
    for _, row in ipairs(section.rows) do
      row.hkSection = section.title or section.searchName -- (the search's "Frames › Arrangement")
      if row.key then keys[#keys + 1] = row.key end
      if row.check then
        local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        cb:SetSize(26, 26)
        -- sameLine: next to the checkbox above instead of under it (keeps the tab short)
        if row.sameLine then y = y + CHECK_H end
        cb:SetPoint("TOPLEFT", row.sameLine and CHECK_COL2 or (LABEL_X - 4), y + 6)
        cb.Text:SetFontObject("GameFontHighlight")
        cb.Text:ClearAllPoints()
        cb.Text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cb.Text:SetText(row.check)
        local get = row.get or function() return self.db[row.key] end
        cb:SetScript("OnClick", function(box)
          local on = box:GetChecked() and true or false
          if row.set then row.set(on) else self.db[row.key] = on end
          if row.onChange then row.onChange() end
          changed()
          self:Layout()
        end)
        firstControl(cb)
        tipOn(cb, row.check, row.tip)
        -- (grayed on the Solo tab, it also shows unticked: it does nothing there)
        syncs[#syncs + 1] = function()
          local soloOff = row.notSolo and self:PerGroupShown() and self:EditingLayout() == "solo"
          cb:SetChecked(get() and not soloOff)
        end
        gate(row, cb, cb.Text)
        -- after Reset: apply side effects too (Blizzard's frames, the minimap button)
        resets[#resets + 1] = function()
          if row.set and row.default ~= nil then row.set(row.default) end
          if row.onChange then row.onChange() end
        end
        y = y - CHECK_H
      else
        local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", LABEL_X, y)
        label:SetText(row.label)
        if row.soloLabel then
          syncs[#syncs + 1] = function()
            local solo = self:PerGroupShown() and self:EditingLayout() == "solo"
            label:SetText(solo and row.soloLabel or row.label)
          end
        end
        if row.tip then
          -- the label itself shows the tip (an invisible hover area over it)
          local hover = CreateFrame("Frame", nil, page)
          hover:SetPoint("TOPLEFT", label, "TOPLEFT", -4, 4)
          hover:SetSize(SLIDER_X - LABEL_X - 8, 22)
          tipOn(hover, row.label, row.tip, true)
          row.hover = hover
        end
        if row.keybind then
          -- a key for a game binding (the hide-frames key): Quick Buff's key button, a note line under it
          local show = HK.KeyButton and HK.KeyButton(page, SLIDER_X + 19, y + 5, row.keybind)
          if show then syncs[#syncs + 1] = show end
          if HK.SearchAdd then
            HK.SearchAdd({ id = row.keybind, name = row.label, tab = opts.searchTab or tabName, section = opts.searchSection or row.hkSection, tip = row.tip,
              target = label, words = "hide show toggle frames key keybind one press quickly", onJump = opts.onJump })
          end
          y = y - 16 -- (room for the note under the button)
        elseif row.choices then
          local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
          if ok and dd and dd.SetupMenu then
            -- (edge to edge with the sliders' arrows: they sit 4 in from the slider's left, 7 from its right)
            dd:SetWidth(SLIDER_W - 11)
            dd:SetPoint("LEFT", label, "LEFT", SLIDER_X - LABEL_X + 4, 0)
            row.hkDropdown = dd
            dd:SetupMenu(function(_, root)
              for _, choice in ipairs(row.choices) do
                local solo = row.soloChoices and self:PerGroupShown() and self:EditingLayout() == "solo"
                if not row.offers or row.offers(choice[1]) then
                local text = solo and row.soloChoices[choice[1]] or choice[2]
                if row.choiceText then text = row.choiceText(choice[1], text) end
                root:CreateRadio(text, function()
                  if row.get then return row.get() == choice[1] end
                  return self.db[row.key] == choice[1]
                end, function()
                  local before = self.db[row.key]
                  if row.set then row.set(choice[1]) else self.db[row.key] = choice[1] end
                  changed()
                  if row.set then for _, fn in ipairs(syncs) do fn() end end -- (the ladder moves the sliders)
                  if row.onChange then
                    row.onChange(before)
                    for _, fn in ipairs(syncs) do fn() end -- a choice can change other rows (Never unticks Hide Blizzard)
                  end
                  if HK.UpdatePreviewRow then HK.UpdatePreviewRow() end -- (Show frames on Never hides it)
                  self:Layout()
                  if row.demo then self:PreviewDemo(row.demo) end -- (shows on your stand-in for a moment)
                end)
                end
              end
              -- (a set of sliders that matches none of the choices reads as Custom)
              if row.get and row.get() == "custom" then
                root:CreateRadio(L["Custom"], function() return true end, function() end)
              end
            end)
            syncs[#syncs + 1] = function() dd:GenerateMenu() end
            gate(row, dd, label)
            firstControl(dd)
            -- its stand-in in another mode (a checkbox in the same spot)
            local alt = row.alt
            if alt then
              local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
              cb:SetSize(26, 26)
              cb:SetPoint("TOPLEFT", LABEL_X - 4, y + 6)
              cb.Text:SetFontObject("GameFontHighlight")
              cb.Text:ClearAllPoints()
              cb.Text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
              cb:SetScript("OnClick", function(box)
                alt.set(box:GetChecked() and true or false)
                changed()
                if HK.UpdatePreviewRow then HK.UpdatePreviewRow() end
                self:Layout()
              end)
              tipOn(cb, row.label, alt.tip)
              gate(row, cb, cb.Text)
              syncs[#syncs + 1] = function()
                local on = alt.when()
                cb:SetShown(on)
                label:SetShown(not on)
                dd:SetShown(not on)
                -- (the label's tooltip area too: left on, it sits over the checkbox and takes its clicks)
                if row.hover then row.hover:SetShown(not on) end
                cb.Text:SetText(alt.check())
                cb:SetChecked(alt.get())
              end
            end
          end
        else
          local ok, slider = pcall(CreateFrame, "Frame", nil, page, "MinimalSliderWithSteppersTemplate")
          if ok and slider and slider.Init then
            slider:SetWidth(SLIDER_W)
            slider:SetPoint("LEFT", label, "LEFT", SLIDER_X - LABEL_X, 0)
            local maxPos = toPos(row, row.max)
            slider:Init(toPos(row, self.db[row.key]), row.min, maxPos, (maxPos - row.min) / row.step, {
              [MinimalSliderWithSteppersMixin.Label.Right] = function(v)
                v = fromPos(row, math.floor(v + 0.5))
                if row.zero and v == 0 then return row.zero end
                if row.named and row.named[v] then return row.named[v] end
                local text = tostring(v) .. (row.suffix or "")
                -- (a value that reads as a phrase: "Below 30%", "Glow 40%")
                if row.valueFormat then text = row.valueFormat:format(text) end
                return text
              end,
            })
            slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
              if row.showingOff then return end -- (a display-only Off, never saved)
              v = fromPos(row, math.floor(v + 0.5))
              if self.db[row.key] ~= v then
                self.db[row.key] = v
                changed()
                if row.hintDone then self:HintDone(row.hintDone) end
                self:Layout()
                if row.demo then self:PreviewDemo(row.demo) end -- (shows on your stand-in while it moves)
              end
            end, slider)
            syncs[#syncs + 1] = function()
              -- not used on the Solo tab: shown at Off (what you get there), the saved value kept
              local off = row.notSolo and row.zero and self:PerGroupShown() and self:EditingLayout() == "solo"
              row.showingOff = off or nil
              slider:SetValue(off and 0 or toPos(row, self.db[row.key]))
              row.showingOff = nil
            end
            gate(row, slider, label)
            firstControl(slider)
            hintControl(row, slider)
          end
        end
        y = y - ROW_H
      end
      -- a warning sign beside the row's control when a choice can't show as picked (row.note: the
      -- reason, and the id of the setting that fixes it; nil when fine). Hover: the reason and
      -- row.noteTip; click: Show me, straight to that setting. Takes no room of its own
      if row.note and row.hkDropdown then
        local warn = CreateFrame("Button", nil, page)
        warn:SetSize(18, 18)
        warn:SetPoint("LEFT", row.hkDropdown, "RIGHT", 12, 0) -- (its sign starts where the sliders' values do)
        local icon = warn:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
        warn:SetHighlightTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew", "ADD")
        warn:SetScript("OnEnter", function(b)
          GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
          GameTooltip:AddLine(row.label)
          if b.text then GameTooltip:AddLine(b.text, 1, 0.82, 0, true) end
          if row.noteTip then GameTooltip:AddLine(" ") GameTooltip:AddLine(row.noteTip, 1, 1, 1, true) end
          if b.id then GameTooltip:AddLine(" ") GameTooltip:AddLine(L["Click to show the setting."], 0.5, 0.8, 1, true) end
          GameTooltip:Show()
        end)
        warn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        warn:SetScript("OnClick", function(b)
          GameTooltip:Hide()
          local e = b.id and HK.SearchById and HK.SearchById(b.id)
          if e and HK.SearchGo then HK.SearchGo(e) end
        end)
        local function show()
          local text, id = row.note()
          warn.text, warn.id = text, id
          warn:SetShown(text ~= nil)
        end
        syncs[#syncs + 1] = show
        gates[#gates + 1] = show
      end
    end
    y = y - (section.title and 10 or 3)
  end
  -- (the Frames tab's sections: Reset in one spot for all six, bottom right on the Preview row)
  if opts.resetBottom then
    reset:ClearAllPoints()
    reset:SetPoint("LEFT", page, "BOTTOMLEFT", 300, 31) -- (until Config.lua puts it after the Preview menu)
    HK.framesResets = HK.framesResets or {}
    table.insert(HK.framesResets, reset)
  end
  -- the window grows to fit the tallest settings page (see arrange() in Config.lua)
  HK.settingsPageHeight = math.max(HK.settingsPageHeight or 0, -y)

  local function sync()
    for _, fn in ipairs(syncs) do fn() end
    applyGates()
  end
  page:SetScript("OnShow", sync)
  -- (another layout loaded while the window is open: the controls show its values)
  HK.pageSyncs = HK.pageSyncs or {}
  HK.pageSyncs[#HK.pageSyncs + 1] = function() if page:IsShown() then sync() end end

  -- back to the defaults for this page's settings only
  local function doReset()
    for _, k in ipairs(keys) do
      local v = self.LAYOUT_DEFAULTS[k]
      if v == nil then v = self.SETTING_DEFAULTS[k] end
      if v ~= nil then self.db[k] = v end
      if k == "groupsAcross" then self.db[k] = nil end -- (unset: the Columns or Rows default)
    end
    for _, fn in ipairs(resets) do fn() end
    if self.SyncIconMouse then self:SyncIconMouse() end
    -- the Frames tab: their spot too (frames lost in a corner come back), the default /kit reset uses
    if page.resetsPosition then
      self.db.point = { "TOPLEFT", "CENTER", -420, 160 }
      self:Safe("anchor", function() self:PlaceAnchor() end)
    end
    sync()
    self:Layout()
  end
  -- what Reset touches, said before it happens: this tab only, and with a layout per group size
  -- only the one being edited
  local function scopeText()
    if self:PerGroupShown() then
      local editing = self:EditingLayout()
      if page.resetsPosition then
        return L["Reset the %s settings of your %s look, position included? The other group sizes stay as they are."]:format(
          tabName, self:LayoutText("tab", editing))
      end
      return L["Reset the %s settings of your %s look to the defaults? The other group sizes stay as they are."]:format(
        tabName, self:LayoutText("tab", editing))
    end
    if opts.resetBottom then -- (a Frames section)
      if page.resetsPosition then
        return L["Reset the %s settings, position included? The other sections stay as they are."]:format(tabName)
      end
      return L["Reset the %s settings to the defaults? The other sections stay as they are."]:format(tabName)
    end
    if page.resetsPosition then
      return L["Reset the %s settings, position included? Your other tabs stay as they are."]:format(tabName)
    end
    return L["Reset the %s settings to the defaults? Your other tabs stay as they are."]:format(tabName)
  end
  reset:SetScript("OnEnter", function(btn)
    GameTooltip:SetOwner(btn, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L["Reset"])
    GameTooltip:AddLine(scopeText(), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  reset:SetScript("OnClick", function()
    GameTooltip:Hide()
    self:Confirm(page, scopeText(), L["Reset"], doReset, opts.confirmArea)
  end)
end

function HK:SyncSettingsPages()
  for _, fn in ipairs(self.pageSyncs or {}) do fn() end
  if self.previewDropdown and self.previewDropdown.GenerateMenu then self.previewDropdown:GenerateMenu() end
  if self.UpdatePreviewRow then self.UpdatePreviewRow() end
end

-- each group size's name in the size menu, its Show frames line, and when it's used (its tooltip)
local RAID_MAX = { raid10 = 10, raid20 = 20, raid40 = 40 }
function HK:LayoutText(what, name)
  name = name or self:EditingLayout()
  local max = RAID_MAX[name] or 40
  if what == "tab" then
    return name == "solo" and L["Solo"] or name == "party" and L["Party"] or L["Raid up to %d"]:format(max)
  end
  if what == "show" then
    return name == "solo" and L["Show HealKit frames when solo"] or name == "party" and L["Show HealKit frames in a party"]
      or L["Show HealKit frames in a raid up to %d"]:format(max)
  end
  if name == "solo" then return L["Used when you're not in a group."] end
  if name == "party" then return L["Used in a group of 2 to 5."] end
  if name == "raid10" then return L["Used in a raid or battleground of up to 10."] end
  return L["Used in a raid or battleground of %d to %d."]:format(max == 20 and 11 or 21, max)
end
-- edit one layout: the preview shows that group size (a raid up to 20: the last of 15 or 20 picked)
function HK:EditLayout(name)
  -- (a section's Reset question names the layout you edit: another one picked cancels it)
  if self.HideConfirm then self:HideConfirm() end
  local size = self:LayoutPreviewSize(name)
  self.previewChoice = size
  self:SetPreview(size)
  self:SyncSettingsPages()
end

-- The Frames tab: Frames and Details in one tab, its six sections under Blizzard's
-- own top tabs (Forever's Friends window, Spellbook and Talents show sections the same way, inside
-- a window that has side tabs). Above them, the one choice that covers every section: one look for
-- every group size, or a different look for Solo, Party and Raid.
local SECTION_TABS_Y = -144 -- the line the section tabs stand on
local function untitled(section)
  -- (a section that is a whole top tab: the tab says its name, so no header; the search still does)
  section.searchName, section.title = section.title, nil
  return section
end

-- the Detail ladder (Icons): each step is a set of icon sizes; a mix that matches none reads as Custom
local DETAIL = {
  clean = { roleIconSize = 0, leaderIconSize = 0, classIconSize = 0, dispelSize = 0, missingSize = 0, iconSize = 12, markerSize = 14 },
  standard = { roleIconSize = 12, leaderIconSize = 12, classIconSize = 0, dispelSize = 14, missingSize = 12, iconSize = 12, markerSize = 14 },
  everything = { roleIconSize = 12, leaderIconSize = 12, classIconSize = 12, dispelSize = 14, missingSize = 12, iconSize = 12, markerSize = 14 },
}
function HK:IconDetail()
  for name, set in pairs(DETAIL) do
    local same = true
    for k, v in pairs(set) do
      if ((self.db[k] or 0) > 0) ~= (v > 0) then same = false break end
    end
    if same then return name end
  end
  return "custom"
end
function HK:SetIconDetail(name)
  for k, v in pairs(DETAIL[name] or {}) do
    if ((self.db[k] or 0) > 0) ~= (v > 0) then self.db[k] = v end
  end
end

function HK:BuildFramesPage(page)
  local SUBS = {
    { name = L["Layout"], sections = { FRAMES_PAGE[1], FRAMES_PAGE[4] }, position = true },
    { name = L["Size"], sections = { untitled(FRAMES_PAGE[2]) } },
    { name = L["Look"], sections = { untitled(FRAMES_PAGE[3]) } },
    { name = L["Text"], sections = { untitled(DETAILS_PAGE[1]) } },
    { name = L["Icons"], sections = { untitled(DETAILS_PAGE[2]) } },
    { name = L["Highlights"], sections = { untitled(DETAILS_PAGE[3]) } },
  }
  -- under the character name: what this tab does, or which group size you're editing
  local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 70, -46)
  hint:SetPoint("RIGHT", -169, 0)
  hint:SetJustifyH("LEFT")

  -- one look for every group size, or one each for Solo, Party and Raid
  local per = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  per:SetSize(26, 26)
  per:SetPoint("TOPLEFT", 18, -78)
  per.Text:SetFontObject("GameFontHighlight")
  per.Text:ClearAllPoints()
  per.Text:SetPoint("LEFT", per, "RIGHT", 4, 0)
  per.Text:SetText(L["Different look per group size"])
  tipOn(per, L["Different look per group size"],
    L["Give Solo, Party and raids up to 10, 20 and 40 their own size, position and arrangement. HealKit switches by itself when your group changes. Each starts as a copy of what you have now. Untick to use the one you're editing everywhere."])
  self.perGroupButton = per -- (the one-time Per group size hint points here)
  -- which group size you're editing: a dropdown (a list reads as a choice, not an action), the one
  -- your group uses now marked "in use"
  local LAYOUT_NAMES = HK.LAYOUT_NAMES
  local okSize, sizeDrop = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
  if okSize and sizeDrop and sizeDrop.SetupMenu then
    sizeDrop:SetWidth(150)
    sizeDrop:SetPoint("LEFT", per.Text, "RIGHT", 16, 0)
    sizeDrop:SetupMenu(function(_, root)
      local now = self:CurrentLayout()
      for _, name in ipairs(LAYOUT_NAMES) do
        local text = self:LayoutText("tab", name)
        if name == now then text = text .. " |cff4fd36a" .. L["(in use)"] .. "|r" end
        local radio = root:CreateRadio(text, function() return self:EditingLayout() == name end,
          function() self:EditLayout(name) end)
        if radio.SetTooltip then
          radio:SetTooltip(function(tip) tip:AddLine(self:LayoutText("line", name), 1, 1, 1, true) end)
        end
      end
    end)
  else
    sizeDrop = nil
  end
  per:SetScript("OnClick", function(box)
    if self.HideConfirm then self:HideConfirm() end
    if box:GetChecked() then
      self:HintDone("pergroup")
      self:SetPerGroup(true)
      self:EditLayout(self:CurrentLayout())
    else
      self:SetPerGroup(false)
      self:SyncSettingsPages()
    end
  end)

  -- the six sections: Blizzard's top tabs on a line, one page each, built like the other tabs' rows
  local line = page:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.8, 0.65, 0.35, 0.8)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", 16, SECTION_TABS_Y)
  line:SetPoint("RIGHT", -16, 0)
  local tabs, pages, current = {}, {}, 1
  -- what a section's Reset dims while it asks: its settings, under the tabs and above the Preview row
  local area = CreateFrame("Frame", nil, page)
  area:SetPoint("TOPLEFT", 10, SECTION_TABS_Y - 2)
  area:SetPoint("BOTTOMRIGHT", -10, 50)
  local function selectSection(i)
    current = i
    if i == 2 then self:HintDone("scale") end -- (the hint points at the Size tab: opened, it's done)
    if i == 5 then self:HintDone("display_inside") end
    for n, sub in ipairs(pages) do sub:SetShown(n == i) end
    for n, t in ipairs(tabs) do
      if t.hkTopTab then
        if n == i then PanelTemplates_SelectTab(t) else PanelTemplates_DeselectTab(t) end
      elseif n == i then t:LockHighlight() else t:UnlockHighlight() end
    end
  end
  self.ShowFramesSection = selectSection
  local x = 20
  for i, def in ipairs(SUBS) do
    local ok, t = pcall(CreateFrame, "Button", nil, page, "PanelTopTabButtonTemplate")
    if ok and t and PanelTemplates_SelectTab and PanelTemplates_TabResize then
      t.hkTopTab = true
      t:SetText(def.name)
      PanelTemplates_TabResize(t, 0)
    else
      t = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
      t:SetText(def.name)
      t:SetSize(math.max(56, math.ceil(t:GetFontString():GetStringWidth()) + 20), 22)
    end
    t:SetPoint("BOTTOMLEFT", page, "TOPLEFT", x, SECTION_TABS_Y)
    x = x + t:GetWidth() + 2
    -- (the side tabs' own click, so every tab in the window sounds the same)
    t:SetScript("OnClick", function()
      if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
      selectSection(i)
    end)
    tabs[i] = t
    if def.name == L["Size"] then self.scaleHintTarget = t end -- (the Scale hint points at its tab)
    if def.name == L["Icons"] then self.iconsHintTarget = t end -- (and the icon sizes hint at Icons)
    local sub = CreateFrame("Frame", nil, page)
    sub:SetAllPoints()
    sub:Hide()
    sub.resetsPosition = def.position or nil
    pages[i] = sub
    buildPage(self, sub, def.sections, nil, i == 5 and "display_inside" or nil, 80, def.name,
      { noHint = true, resetBottom = true, confirmArea = area, searchTab = L["Frames"], searchSection = def.name, onJump = function() selectSection(i) end })
  end
  -- (the window is at least this wide, so the six tabs always fit: Config.lua arrange)
  HK.framesTabsWidth = x + 18
  selectSection(1)

  local function update()
    local on = self:PerGroupShown()
    per:SetChecked(on)
    local editing = self:EditingLayout()
    if sizeDrop then
      sizeDrop:SetShown(on)
      if sizeDrop.GenerateMenu then sizeDrop:GenerateMenu() end
    end
    -- (with a look per group size: which one you're editing, and that the others don't change;
    -- when each is used is in the menu's tooltips)
    hint:SetText(on and L["Editing your %s look. The other group sizes keep theirs."]:format(self:LayoutText("tab", editing))
      or L["How your frames look and where they go."]) -- (one line: two run into the box below)
  end
  page:HookScript("OnShow", function() update() selectSection(current) end)
  HK.pageSyncs = HK.pageSyncs or {}
  HK.pageSyncs[#HK.pageSyncs + 1] = function() if page:IsShown() then update() end end
end
