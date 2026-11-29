-- Hide Blizzard's own party and raid frames so you don't see two sets (except while Edit Mode is
-- open, or with "Also show Blizzard's group frames" or Show frames: Never).
--
-- How: the game's own "always hidden" tag (roleset "alwaysBlocked") on the two top frames,
-- PartyFrame and CompactRaidFrameContainer. Everything inside follows them, including the
-- raid-style party frames Blizzard builds later under PartyFrame, so nothing else is touched:
-- no opacity, no walk over their pieces, no timer, no reading values that can be secret.
-- It runs none of Blizzard's code and writes nothing of Blizzard's, so it can't taint Edit Mode
-- or the action bars, and taking the tag off brings the frames back as they were.
-- Adding or removing the tag is blocked in combat: a change asked for in a fight waits for its end.
local _, HK = ...

local TAG = "alwaysBlocked"
local BLIZZARD_GROUP_FRAMES = { "PartyFrame", "CompactRaidFrameContainer" }
local tagged = {} -- frame -> true (we added the tag)
local inEditMode -- Edit Mode is open: Blizzard's frames are shown so they can be moved as usual
local waiting -- a change was asked for in combat

local function wanted(self)
  return self.db.showFrames ~= "never" and not inEditMode and not self.db.keepBlizzard
end

function HK:HideBlizzardFrames()
  if not self.db then return end
  if InCombatLockdown() then waiting = true return end
  waiting = nil
  local hide = wanted(self)
  for _, name in ipairs(BLIZZARD_GROUP_FRAMES) do
    local f = _G[name]
    if f and f.AddRoleset then
      if hide and not tagged[f] then
        if pcall(f.AddRoleset, f, TAG) then tagged[f] = true end
      elseif not hide and tagged[f] then
        if pcall(f.RemoveRoleset, f, TAG) then tagged[f] = nil end
      end
    elseif f then
      -- (a client without rolesets: opacity on the top frame only, never its pieces)
      pcall(f.SetAlpha, f, hide and 0 or 1)
    end
  end
end

-- at login (saved settings are read by then: Core.lua's login runs first), again when entering
-- the world (the raid container can load after us), and a change asked for in combat waits for its end
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" and not waiting then return end
  HK:HideBlizzardFrames()
end)

if EditModeManagerFrame then
  -- Edit Mode: Blizzard's frames come back while it is open, so its Party/Raid Frames options work
  -- and they can be moved like without HealKit; closing Edit Mode hides them again
  EditModeManagerFrame:HookScript("OnShow", function()
    inEditMode = true
    HK:HideBlizzardFrames()
  end)
  EditModeManagerFrame:HookScript("OnHide", function()
    inEditMode = nil
    HK:HideBlizzardFrames()
  end)
end
