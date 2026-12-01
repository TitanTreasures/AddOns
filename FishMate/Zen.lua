-- FishMate: режим "дзен" - на экране только вода, поплавок и FishMate.
-- Интерфейс не скрывается, а становится прозрачным: так его можно вернуть и в бою.
local _, ns = ...
local L = ns.L
local db

-- Эти окна оставляем: подсказки, ошибки, тревоги, всплывающие вопросы
local KEEP = {
    GameTooltip = true, ItemRefTooltip = true, UIErrorsFrame = true, RaidWarningFrame = true,
    RaidBossEmoteFrame = true, ActionStatus = true, LootFrame = true, MovieFrame = true,
    CinematicFrame = true, GameMenuFrame = true, DropDownList1 = true, DropDownList2 = true,
}

local faded = {}       -- кадр -> прежняя прозрачность
local savedZoom        -- расстояние камеры до входа
ns.zenOn = false

local function Keep(f)
    if not f or f:IsForbidden() then return true end
    local name = f.GetName and f:GetName()
    if name then
        if KEEP[name] then return true end
        if name:find("^FishMate") or name:find("^StaticPopup") or name:find("^GroupLootFrame") then return true end
    end
    return false
end

local function Fade()
    if not UIParent or not UIParent.GetChildren then return end
    for _, f in ipairs({ UIParent:GetChildren() }) do
        -- только то, что на экране сейчас: окна, открытые потом (карта, сумки), видны как обычно
        if not faded[f] and not Keep(f) and f.GetAlpha and f.SetAlpha and f:IsShown() then
            local ok, a = pcall(f.GetAlpha, f)
            if ok and pcall(f.SetAlpha, f, 0) then faded[f] = a or 1 end
        end
    end
    -- панель FishMate остаётся, но не мешает: полупрозрачная, при наведении - целиком
    if ns.panel then ns.panel:SetAlpha(0.35) end
end

-- visible: в бою всё видно целиком, даже то, что спрятала настройка "Прятать панели"
local function Unfade(visible)
    for f, a in pairs(faded) do pcall(f.SetAlpha, f, visible and 1 or a) end
    wipe(faded)
    if ns.panel then ns.panel:SetAlpha(1) end
end

local function ZoomIn()
    if not db.zenCamera or not GetCameraZoom or not CameraZoomIn then return end
    local ok, z = pcall(GetCameraZoom)
    if not ok or type(z) ~= "number" then return end
    local target = 6
    if z > target + 0.5 then
        savedZoom = z
        pcall(CameraZoomIn, z - target)
    end
end

local function ZoomBack()
    if savedZoom and GetCameraZoom and CameraZoomOut then
        local ok, z = pcall(GetCameraZoom)
        if ok and type(z) == "number" and savedZoom > z then pcall(CameraZoomOut, savedZoom - z) end
    end
    savedZoom = nil
end

-- ESC: невидимое окно в списке тех, что закрываются по ESC. Игра прячет его
-- вместо открытия меню, а мы по этому сигналу выходим из дзена.
local escFrame
local function EscFrame()
    if escFrame then return escFrame end
    escFrame = CreateFrame("Frame", "FishMateZenEsc", UIParent)
    escFrame:SetSize(1, 1)
    escFrame:SetPoint("CENTER")
    escFrame:Hide()
    escFrame:SetScript("OnHide", function()
        if ns.zenOn then ns.SetZen(false) end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateZenEsc") end
    return escFrame
end

-- надпись в центре экрана при входе: пара секунд - и тает
local hint
local function ShowHint()
    if not hint then
        hint = CreateFrame("Frame", "FishMateZenHint", UIParent)
        hint:SetSize(600, 80)
        hint:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        hint:SetFrameStrata("HIGH")
        hint.title = hint:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        hint.title:SetPoint("TOP")
        hint.title:SetTextColor(0.55, 0.85, 1)
        hint.sub = hint:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        hint.sub:SetPoint("TOP", hint.title, "BOTTOM", 0, -6)
        hint:SetScript("OnUpdate", function(self, elapsed)
            self.t = self.t + elapsed
            if self.t > 3.5 then self:Hide()
            elseif self.t > 2.5 then self:SetAlpha(3.5 - self.t) end
        end)
    end
    hint.title:SetText(L["Режим дзен"])
    hint.sub:SetText(L["ESC - вернуть интерфейс"])
    hint.t = 0
    hint:SetAlpha(1)
    hint:Show()
end

local function UpdateButton()
    if ns.zenButton then
        ns.zenButton:SetText(ns.zenOn and L["Выйти"] or L["Дзен"])
    end
end

function ns.SetZen(on, visible)
    if on == ns.zenOn then return end
    ns.zenOn = on
    if on then
        Fade()
        ZoomIn()
        EscFrame():Show()
        ShowHint()
        ns.Print(L["режим дзен: на экране только вода. Выйти - ESC, кнопка \"Выйти\" на панели или /fm zen."])
    else
        Unfade(visible)
        ZoomBack()
        if escFrame and escFrame:IsShown() then escFrame:Hide() end
        if hint then hint:Hide() end
    end
    UpdateButton()
end

function ns.ToggleZen() ns.SetZen(not ns.zenOn) end

-- выход сам собой: бой, тревога, конец рыбалки
function ns.ExitZen() if ns.zenOn then ns.SetZen(false) end end

ns.On("PLAYER_REGEN_DISABLED", function() if ns.zenOn then ns.SetZen(false, true) end end)
ns.On("PLAYER_LOGOUT", function() Unfade() end)
ns.OnModeChange(function(on) if not on then ns.ExitZen() end end)

ns.OnInit(function()
    db = ns.db
    -- панель в дзене: проявляется при наведении
    C_Timer.After(0, function()
        local p = ns.panel
        if p and p.HookScript then
            p:HookScript("OnEnter", function(self) if ns.zenOn then self:SetAlpha(1) end end)
            p:HookScript("OnLeave", function(self)
                if ns.zenOn and not self:IsMouseOver() then self:SetAlpha(0.35) end
            end)
        end
        UpdateButton()
    end)
end)
