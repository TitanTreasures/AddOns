-- FishMate: кнопка на миникарте.
-- Левый клик - панель, правый - настройки, Shift+левый - режим рыбалки,
-- Ctrl+левый - "что тут ловится". Кнопку можно таскать по краю миникарты.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local db
local btn


local function UpdatePosition()
    if not btn then return end
    local angle = math.rad(db.minimapAngle or 200)
    local w = (Minimap:GetWidth() or 140) / 2 + 5
    local h = (Minimap:GetHeight() or 140) / 2 + 5
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * w, math.sin(angle) * h)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    cx, cy = cx / scale, cy / scale
    local deg = math.deg(math.atan2(cy - my, cx - mx))
    if deg < 0 then deg = deg + 360 end
    db.minimapAngle = math.floor(deg)
    UpdatePosition()
end

local function Tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("FishMate")
    GameTooltip:AddLine(ns.modeOn and L["|cff33ff33Режим рыбалки включён|r"] or L["Режим рыбалки выключен"], 1, 1, 1)
    local s = ns.session
    if s and s.catches > 0 then
        local value, perHour = ns.SessionGoldPerHour()
        GameTooltip:AddLine((L["Сессия %s: улов %d, %s (%s в час)"]):format(
            ns.FormatDuration(ns.SessionSeconds(s)), s.catches, ns.Money(value), ns.Money(perHour)), 0.9, 0.9, 0.9)
    end
    if ns.TimeAdvice then
        local _, _, short = ns.TimeAdvice()
        GameTooltip:AddLine(L["Сейчас: "] .. short, 0.8, 0.8, 0.8, true)
    end
    if ns.DerbyText then GameTooltip:AddLine(ns.DerbyText(), 0.8, 0.8, 0.8, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Левый клик - панель"], 0.6, 0.8, 1)
    GameTooltip:AddLine(L["Правый клик - настройки"], 0.6, 0.8, 1)
    GameTooltip:AddLine(L["Shift+клик - режим рыбалки"], 0.6, 0.8, 1)
    GameTooltip:AddLine(L["Ctrl+клик - что тут ловится"], 0.6, 0.8, 1)
    GameTooltip:Show()
end

local function Create()
    btn = CreateFrame("Button", "FishMateMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
    btn.icon:SetSize(17, 17)
    btn.icon:SetPoint("TOPLEFT", 7, -6)
    btn.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    btn:SetScript("OnClick", function(_, button)
        if ns.FlushChat then pcall(ns.FlushChat) end
        if button == "RightButton" then
            ns.ToggleSettings()
        elseif IsShiftKeyDown() then
            ns.ToggleMode()
        elseif IsControlKeyDown() then
            ns.ToggleWhatHere()
        else
            ns.TogglePanel()
        end
    end)
    btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
    btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnEnter", Tooltip)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UpdatePosition()
end

-- Подсветка иконки, пока включён режим рыбалки
function ns.UpdateMinimapButton()
    if not btn then return end
    if db.showMinimap then btn:Show() else btn:Hide() end
    btn.icon:SetVertexColor(ns.modeOn and 0.6 or 1, 1, ns.modeOn and 0.6 or 1)
end

ns.OnInit(function() db = ns.db end)
ns.OnLogin(function()
    if not Minimap then return end
    Create()
    ns.UpdateMinimapButton()
end)
ns.OnModeChange(function() ns.UpdateMinimapButton() end)
