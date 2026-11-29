-- Minimap button: click opens the setup window, right-click shows or hides the Move bar, drag slides
-- it around the minimap edge.
local _, HK = ...
local L = HK.L

-- the button is made by LibDBIcon, like most addons' minimap buttons, so map and button addons can
-- scale, hide, move or gather it with the others (they only know buttons made that way). Its saved
-- spot is HK.db.minimap (minimapPos in degrees, hide), the library's own format
local BUTTON = "HealKit"
local ICON = "Interface\\AddOns\\HealKit\\Media\\LogoMinimap"

-- the tooltip opens toward the middle of the screen, wherever the minimap is
local function showTip(owner)
  local x, y = owner:GetCenter()
  local w, h = UIParent:GetWidth(), UIParent:GetHeight()
  local side = (x and x > w * 2 / 3) and "RIGHT" or (x and x < w / 3) and "LEFT" or ""
  local top = y and y > h / 2
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:SetPoint((top and "TOP" or "BOTTOM") .. side, owner, (top and "BOTTOM" or "TOP") .. side)
  HK:FillLauncherTip(true)
end

function HK:CreateMinimapButton()
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  local DBI = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (LDB and DBI) then return end
  local m = self.db.minimap
  -- (the spot saved before the library: the same angle, in its 0 to 360 form)
  if m.minimapPos == nil then m.minimapPos = (m.angle or 10) % 360 end
  local obj = LDB:NewDataObject(BUTTON, {
    type = "launcher",
    icon = ICON,
    -- (the logo's own edge trimmed; held down, the library zooms it out a touch, like a pressed button)
    iconCoords = { 0.03, 0.97, 0.03, 0.97 },
    OnClick = function(frame, mouse)
      if mouse == "RightButton" then HK:ToggleMoveBar() else HK:ToggleConfig() end
      if GameTooltip:IsOwned(frame) then showTip(frame) end -- (the right-click line follows)
    end,
    OnEnter = function(frame) showTip(frame) end,
    OnLeave = function() GameTooltip:Hide() end,
  })
  if not obj then return end
  DBI:Register(BUTTON, obj, m)
  -- the ring, background and icon placed for Forever's classic minimap ring, so the icon sits in its
  -- middle
  DBI:SetButtonBorder(BUTTON, "Interface\\Minimap\\MiniMap-TrackingBorder", 54, "TOPLEFT", -1, 1)
  -- (the ring's hole isn't centered in its art: measured at 20, 19.5 of 64, it sits 0.8 right and
  -- 0.4 down of the button's middle at this size, so the disc and the icon sit there too)
  DBI:SetButtonBackground(BUTTON, "Interface\\Minimap\\UI-Minimap-Background", 20, "CENTER", 0.8, -0.4)
  DBI:SetButtonIcon(BUTTON, ICON, 18, "CENTER", 0.8, -0.4)
  -- (nothing of our own when a map addon resizes or rearranges the minimap: like every other button the
  -- library places, it's left to that addon, so a minimap button bar keeps it where it put it)
  self:UpdateMinimapButton()
end

-- the minimap button's tooltip, shared with the AddOns menu's line (onMinimap: the lines about the
-- button itself)
function HK:FillLauncherTip(onMinimap)
  -- short lines, action in Blizzard's tooltip gold and what it does in white (like other addons)
  -- the name in the tooltip's own gold, then the version in grey, for bug reports
  GameTooltip:AddLine("HealKit")
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HealKit", "Version")
  if version then GameTooltip:AddLine("v" .. version, 0.6, 0.6, 0.6) end
  GameTooltip:AddLine(" ") -- a little air between the name and the actions
  GameTooltip:AddLine(L["|cffffd100Click|r  Open or close"], 1, 1, 1)
  local moving = HK.handle and HK.handle:IsShown()
  GameTooltip:AddLine(moving and L["|cffffd100Right-click|r  Lock your frames"]
    or L["|cffffd100Right-click|r  Unlock your frames"], 1, 1, 1)
  if onMinimap then
    GameTooltip:AddLine(L["|cffffd100Drag|r  Move this button"], 1, 1, 1)
    GameTooltip:AddLine(L["|cffffd100/kit minimap|r  Hide this button"], 1, 1, 1)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["|cffffd100healkit.gg|r  Features, patch notes and Discord"], 0.75, 0.75, 0.75)
  GameTooltip:Show()
end

-- HealKit's line in the game's AddOns menu, next to the minimap: the .toc's
-- AddonCompartmentFunc lines name these three globals, the menu shows the .toc's IconTexture.
-- Click like the minimap button: open or close, right-click locks or unlocks the frames. The game
-- passes the addon's name first, then the mouse button (click) or the menu's line (hover).
function HealKit_OnAddonCompartmentClick(_, mouseButton)
  if not HK.db then return end
  if mouseButton == "RightButton" then HK:ToggleMoveBar() else HK:ToggleConfig() end
end
function HealKit_OnAddonCompartmentEnter(_, owner)
  if not HK.db then return end
  GameTooltip:SetOwner(owner or UIParent, "ANCHOR_LEFT")
  HK:FillLauncherTip(false)
end
function HealKit_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

-- shown or hidden (/kit minimap), and put back on its saved spot (/kit minimap reset)
function HK:UpdateMinimapButton()
  local DBI = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (DBI and DBI:IsRegistered(BUTTON)) then return end
  DBI:Refresh(BUTTON, self.db.minimap)
  if self.db.minimap.hide then DBI:Hide(BUTTON) else DBI:Show(BUTTON) end
end
