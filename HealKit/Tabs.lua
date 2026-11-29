-- Icon tabs down the right edge of a window, using the same side tab template as Forever's
-- Professions window. Each def: { page, icon, tooltip, title?, onShow?, onHide? }; the window's
-- title follows the selected tab, like Blizzard's own windows.
local _, HK = ...

-- Blizzard's own side tabs leave this unset, which the template treats as 50: the icon fills the tab
local ICON_EXTENT = 50

local function createTab(parent)
  local ok, tab = pcall(CreateFrame, "Frame", nil, parent, "LargeSideTabButtonTemplate")
  if ok and tab and tab.Icon then return tab end
  -- plain fallback if this client lacks the template: an icon square
  tab = CreateFrame("Frame", nil, parent)
  tab:SetSize(40, 40)
  tab.Icon = tab:CreateTexture(nil, "ARTWORK")
  tab.Icon:SetPoint("CENTER")
  tab.Icon:SetSize(ICON_EXTENT, ICON_EXTENT)
  tab.SelectedTexture = tab:CreateTexture(nil, "OVERLAY")
  tab.SelectedTexture:SetAllPoints()
  tab.SelectedTexture:SetColorTexture(1, 0.82, 0, 0.25)
  tab:SetScript("OnMouseUp", function(self, button)
    if self.customMouseUpHandler then self.customMouseUpHandler(self, button, true) end
  end)
  tab:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltipText)
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
  tab.SetCustomOnMouseUpHandler = function(self, fn) self.customMouseUpHandler = fn end
  return tab
end

function HK:BuildTabs(frame, defs)
  local tabs, current = {}, 1

  local function select(i)
    current = i
    for n, def in ipairs(defs) do
      local on = n == i
      def.page:SetShown(on)
      if tabs[n].SelectedTexture then tabs[n].SelectedTexture:SetShown(on) end
      if on and def.title and frame.SetTitle then frame:SetTitle(def.title) end
      if on and def.onShow then def.onShow() end
      if not on and def.onHide then def.onHide() end
    end
  end

  for i, def in ipairs(defs) do
    local tab = createTab(frame)
    tab:EnableMouse(true)
    tab.Icon:SetTexture(def.icon)
    if tab.SetFillToInterior then
      tab:SetFillToInterior(true, ICON_EXTENT)
    else
      tab.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    tab.tooltipText = def.tooltip
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
      if button == "LeftButton" and upInside ~= false then select(i) end
    end)
    if i == 1 then
      tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, -48)
    else
      tab:SetPoint("TOP", tabs[i - 1], "BOTTOM", 0, -3)
    end
    tabs[i] = tab
  end

  select(1)
  -- reopening the window re-runs the current tab's onShow (preview, sample icons); the second
  -- function jumps to a tab by number (used by the screenshot sequence)
  frame.sideTabs = tabs -- for the first-visit hints that point at a tab
  return function() select(current) end, select
end
