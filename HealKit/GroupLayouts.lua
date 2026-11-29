-- A layout per group size: Solo, Party (2 to 5) and a raid up to 10, up to 20 and up to 40 each keep
-- everything on the Frames tab (sizes, position, arrangement, colors, glows, text) and the target
-- frame's own spot, and HealKit switches to the right one when your group changes (after the fight if
-- it changes mid-fight). Off by default: "Different look per group size" at the top of the Frames tab.
--
-- How: the settings everyone reads (HK.db.width...) always hold the layout in use
-- (db.activeLayout); switching saves them into db.layouts[that one] and loads the other. In the
-- settings window, the size menu picks the layout you edit (the preview follows it).
local _, HK = ...

-- everything on the Layout and Display tabs (only Hide Blizzard's frames and the minimap button,
-- on the Buffs tab, and the Target tab's settings are for every group size)
HK.LAYOUT_KEYS = { "frameScale", "width", "height", "spacing", "manaHeight", "iconSize", "dispelSize", "onlyDispellable", "keepBlizzard", "roleIconSize", "leaderIconSize", "classIconSize", "missingSize", "markerSize",
  "fontSize", "groupDirection", "groupsAcross", "sortBy", "growFrom", "targetPoint", "buffPoint", "showFrames", "petFrames", "petSide", "point",
  "classColors", "trimBrightness", "rangeFade", "fiveSecondRule", "healthText", "manaText", "barOpacity", "oocFade", "namePosition", "nameColor", "aggroGlow", "dispelGlow", "dispelColor", "targetGlow" }

-- the group sizes, in the size menu's order. Raids by the players in them: Forever's raids and
-- battlegrounds are 10, 15, 20 and 40
HK.LAYOUT_NAMES = { "solo", "party", "raid10", "raid20", "raid40" }
HK.RAID_LAYOUTS = { raid10 = true, raid20 = true, raid40 = true }

local function raidLayout(n)
  if n <= 10 then return "raid10" end
  if n <= 20 then return "raid20" end
  return "raid40"
end

-- the layout for a group size: 1 = solo, 2 to 5 = party, more = the raid size it fits
function HK:LayoutForSize(n)
  if n <= 1 then return "solo" end
  if n <= 5 then return "party" end
  return raidLayout(n)
end

-- the preview size a layout opens on (a raid up to 20: the last of 15 or 20 picked)
function HK:LayoutPreviewSize(name)
  if name == "solo" then return 1 end
  if name == "party" then return 5 end
  if name == "raid10" then return 10 end
  if name == "raid20" then return self.raidPreview == 15 and 15 or 20 end
  return 40
end

-- how many groups the look being edited can have (the settings' Groups side by side offers only the
-- numbers below it); nil with one look for every size
function HK:LookGroups()
  if not self:PerGroupShown() then return nil end
  local e = self:EditingLayout()
  return e == "raid10" and 2 or e == "raid20" and 4 or e == "raid40" and 8 or nil
end

-- the players in your raid; counted from the roster when the game keeps the number hidden
local function raidCount()
  local n = GetNumGroupMembers()
  if not HK.issecret(n) and type(n) == "number" and n > 0 then return n end
  n = 0
  for i = 1, 40 do
    local name = GetRaidRosterInfo(i)
    if HK.issecret(name) or name then n = n + 1 end
  end
  return n > 0 and n or 40
end

-- what the settings window shows: the per-group bar, and which layout is being edited (screenshot
-- mode shows the bar on Party or Raid without turning anything on or touching your layouts:
-- showcasePerGroup holds that layout's name)
function HK:PerGroupShown() return (self.db.perGroup or self.showcasePerGroup) and true or false end
function HK:EditingLayout() return self.showcasePerGroup or self.db.activeLayout or "solo" end

-- the layout for the group you're in now
function HK:CurrentLayout()
  if IsInRaid() then return raidLayout(raidCount()) end
  if IsInGroup() then return "party" end
  return "solo"
end

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = x end
  return t
end

local function save(db, name)
  local l = db.layouts[name] or {}
  for _, k in ipairs(HK.LAYOUT_KEYS) do l[k] = copy(db[k]) end
  db.layouts[name] = l
end

local function load(db, name)
  local l = db.layouts[name]
  if not l then return end
  for _, k in ipairs(HK.LAYOUT_KEYS) do
    -- (Groups side by side unset is a value of its own: the look's Columns or Rows default)
    if l[k] ~= nil or k == "groupsAcross" then db[k] = copy(l[k]) end
  end
end

-- make `name` the layout in use (the current one saved first); out of combat only
function HK:UseLayout(name)
  local db = self.db
  if not db or not db.perGroup or db.activeLayout == name then return end
  save(db, db.activeLayout or "solo")
  load(db, name)
  db.activeLayout = name
  self:PlaceAnchor()
  self:HideBlizzardFrames()
  self:Layout()
  if self.RedrawAllCells then self:RedrawAllCells() end -- (colors, glows, text: every frame now)
  if self.SyncSettingsPages then self:SyncSettingsPages() end
end

-- your group changed (or a fight ended): the layout for it, unless the settings window is open on
-- another one (it switches back when the window closes). A fight starting forces it (`force`): the
-- window stays open in combat, and you'd fight with the layout you were editing
function HK:ApplyGroupLayout(force)
  if not self.db or not self.db.perGroup then return end
  -- (not during the screenshots: their default look would be saved into your layout; the end of
  -- the sequence puts yours back, and the next group change switches as usual)
  if self.shotActive then return end
  if not force and HealKitConfig and HealKitConfig:IsShown() then return end
  self:Safe("groupLayout", function() self:UseLayout(self:CurrentLayout()) end)
end

-- the Frames tab's tick box: a look per group size, each starting from what you have now
function HK:SetPerGroup(on)
  local db = self.db
  if on == (db.perGroup and true or false) then return end
  if on then
    db.layouts = db.layouts or {}
    local now = self:CurrentLayout()
    -- your group's layout is always what you have now (back on after "Same for all groups": the
    -- changes made meanwhile stay); the others keep what they had, else start as a copy
    for _, name in ipairs(HK.LAYOUT_NAMES) do
      if name == now or not db.layouts[name] then
        save(db, name)
        -- per layout, Show frames is shown or not: "In a group" becomes off for Solo, on for the others
        local l = db.layouts[name]
        if l.showFrames == "group" then l.showFrames = name == "solo" and "never" or "always" end
      end
    end
    db.activeLayout = now
    load(db, now)
    db.perGroup = true
    self:PlaceAnchor()
  else
    save(db, db.activeLayout or "solo")
    -- back to one layout: Show frames and Pet frames take the single choice closest to every
    -- group size, not just the one open
    local l = db.layouts
    local shown = function(name) return (l[name] and l[name].showFrames or "always") ~= "never" end
    local anyRaid = function(test) return test("raid10") or test("raid20") or test("raid40") end
    if shown("solo") then db.showFrames = "always"
    elseif shown("party") or anyRaid(shown) then db.showFrames = "group"
    else db.showFrames = "never" end
    local partyPets = (l.party and l.party.petFrames or "party") ~= "off"
    local raidPets = anyRaid(function(name) return (l[name] and l[name].petFrames) == "both" end)
    db.petFrames = raidPets and "both" or partyPets and "party" or "off"
    db.perGroup = nil
    self:HideBlizzardFrames()
  end
  self:Layout()
  if self.SyncSettingsPages then self:SyncSettingsPages() end
end

-- Quick Buff's own spot (Buffs tab, Anywhere you like), kept per look since this update: every look
-- starts with the one you have now, so a look never picks it up from the one used before it
function HK:BuffPointPerLook(db)
  if db.buffPointPerLook then return end
  db.buffPointPerLook = true
  if type(db.layouts) ~= "table" then return end
  for _, l in pairs(db.layouts) do
    if type(l) == "table" and l.buffPoint == nil then l.buffPoint = copy(db.buffPoint) end
  end
end

-- one Raid layout became three (up to 10, 20 and 40): each starts as a copy of it, so nothing moves
-- until you change one. The old one stays saved, untouched
function HK:SplitRaidLayout(db)
  if db.raidSizes then return end
  db.raidSizes = true
  if type(db.layouts) ~= "table" then return end
  -- (the Raid look in use lives in the settings themselves: saved first, so the copies are today's)
  if db.perGroup and db.activeLayout == "raid" then save(db, "raid") end
  -- the target frame's spot, kept per look since this update: every look starts with the one you
  -- have now, so a look never picks it up from the one used before it. (Groups side by side needs
  -- nothing: unset means each look's own Columns or Rows default)
  for _, l in pairs(db.layouts) do
    if type(l) == "table" and l.targetPoint == nil then l.targetPoint = copy(db.targetPoint) end
  end
  local old = db.layouts.raid
  if type(old) == "table" then
    for name in pairs(self.RAID_LAYOUTS) do
      if not db.layouts[name] then
        local l = {}
        for k, v in pairs(old) do l[k] = copy(v) end
        db.layouts[name] = l
      end
    end
  end
  -- (in use: the settings now hold the Raid layout, which all three are a copy of)
  if db.activeLayout == "raid" then db.activeLayout = "raid40" end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do events:RegisterEvent(e) end
events:SetScript("OnEvent", function()
  HK:ApplyGroupLayout()
  if HK.SyncSettingsPages then HK:SyncSettingsPages() end -- (the window open: its "in use" banner follows)
end)
