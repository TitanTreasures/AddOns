-- Захват клавиатуры и мыши для заброса и подсечки.
local _, ns = ...
local L = ns.L
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local capture, session, mouseButton, mouseCombo

local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

local function Finish(combo)
    local pending = session
    capture:Hide()
    if pending and combo and not InCombatLockdown() then pending.onKey(combo) end
end

local function CreateCapture()
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetAllPoints(UIParent)
    f:EnableMouse(true)
    f:EnableKeyboard(true)
    if f.SetPropagateKeyboardInput then pcall(f.SetPropagateKeyboardInput, f, false) end

    local shade = f:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.65)
    local prompt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    prompt:SetPoint("CENTER")
    prompt:SetWidth(360)
    prompt:SetText(L["Нажмите клавишу, среднюю или боковую кнопку мыши.\nEsc, левый или правый клик — отмена."])

    f:SetScript("OnHide", function(self)
        session, mouseButton, mouseCombo = nil, nil, nil
        -- Если скрыли родительское окно, не показываем захват при его открытии.
        if self:IsShown() then self:Hide() end
    end)
    f:SetScript("OnKeyDown", function(_, key)
        if MODIFIERS[key] then return end
        if key == "ESCAPE" then Finish() else Finish(WithModifiers(key)) end
    end)
    f:SetScript("OnMouseDown", function(_, button)
        if mouseButton then return end
        local number = button:match("^Button([0-9]+)$")
        if button == "MiddleButton" then number = "3" end
        mouseButton = button
        if number and tonumber(number) >= 3 then mouseCombo = WithModifiers("BUTTON" .. number) end
    end)
    f:SetScript("OnMouseUp", function(_, button)
        if mouseButton ~= button then return end
        if mouseCombo or button == "LeftButton" or button == "RightButton" then
            Finish(mouseCombo)
        else
            mouseButton = nil
        end
    end)
    return f
end

function ns.StartCastKeyCapture(owner, callback)
    if InCombatLockdown() then
        ns.Print(L["в бою менять клавишу нельзя."])
        return
    end
    if not capture then capture = CreateCapture() end
    capture:Hide()
    capture:SetParent(owner)
    if not owner:IsVisible() then return end
    local pending = { onKey = callback }
    session = pending
    capture:Show()
    C_Timer.After(15, function()
        if session == pending then capture:Hide() end
    end)
end

ns.On("PLAYER_REGEN_DISABLED", function()
    if capture then capture:Hide() end
end)
