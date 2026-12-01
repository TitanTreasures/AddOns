-- FishMate: контроллер (геймпад).
-- Отдельная кнопка контроллера работает вместе с клавишей клавиатуры: забросить, подсечь,
-- в бою надеть оружие. Плюс вибрация при тревоге и подсказка при подключении контроллера.
local _, ns = ...
local L = ns.L
local db

-- Кнопки, которые игра может держать как Shift/Ctrl/Alt: их ждём вместе с основной
local function PadModifiers()
    local set = {}
    if GetCVar then
        for _, cvar in ipairs({ "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }) do
            local ok, v = pcall(GetCVar, cvar)
            if ok and type(v) == "string" and v ~= "" and v ~= "NONE" then set[v] = true end
        end
    end
    return set
end

local capture
local function StopPadCapture()
    if capture then
        capture:SetScript("OnGamePadButtonDown", nil)
        capture:SetScript("OnKeyDown", nil)
        if capture.EnableGamePadButton then pcall(capture.EnableGamePadButton, capture, false) end
        capture:EnableKeyboard(false)
        capture:Hide()
    end
    ns.padCapturing = false
end

-- Ждём нажатия кнопки на контроллере (Esc на клавиатуре - отмена)
function ns.CapturePadButton(onDone, field)
    if InCombatLockdown() then
        ns.Print(L["в бою менять клавишу нельзя."])
        return false
    end
    if not capture then
        capture = CreateFrame("Frame", "FishMatePadCapture", UIParent)
        capture:SetAllPoints(UIParent)
        capture:SetFrameStrata("FULLSCREEN_DIALOG")
    end
    if not capture.EnableGamePadButton then
        ns.Print(L["эта версия игры не сообщает о кнопках контроллера. Назначьте вручную: /fm pad PAD1"])
        return false
    end
    ns.padCapturing = true
    capture:Show()
    capture:EnableKeyboard(true)
    pcall(capture.EnableGamePadButton, capture, true)
    if capture.SetPropagateKeyboardInput then pcall(capture.SetPropagateKeyboardInput, capture, false) end
    ns.Print(L["нажмите кнопку на контроллере (Esc - отмена)."])
    local mods = PadModifiers()
    capture:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            StopPadCapture()
            ns.Print(L["назначение отменено."])
            if onDone then onDone(nil) end
        end
    end)
    capture:SetScript("OnGamePadButtonDown", function(_, button)
        if mods[button] then return end -- это модификатор, ждём основную кнопку
        local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown() and "SHIFT-" or "") .. button
        StopPadCapture()
        local ok = ns.AssignPad(field or "padKey", combo)
        if onDone then onDone(ok and combo or nil) end
    end)
    return true
end


---------------------------------------------------------------------------
-- Привязки: какие кнопки контроллера свободны
---------------------------------------------------------------------------

-- Что игра делает по этой кнопке (пусто - кнопка свободна)
local function GameAction(combo)
    if not GetBindingAction then return "" end
    local ok, a = pcall(GetBindingAction, combo)
    return ok and a or ""
end

local function ActionName(action)
    if action == "" then return "" end
    local text = _G["BINDING_NAME_" .. action]
    return (type(text) == "string" and text ~= "") and text or action
end

local PAD_BUTTONS = { "PAD1", "PAD2", "PAD3", "PAD4", "PAD5", "PAD6", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
    "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK", "PADBACK", "PADFORWARD" }

-- Свободные кнопки и сочетания (сначала одиночные, потом с модификаторами)
function ns.FreePadButtons(limit)
    local out, mods = {}, PadModifiers()
    if not GetBindingAction then return out end -- не можем проверить - не обещаем
    for _, prefix in ipairs({ "", "SHIFT-", "CTRL-", "ALT-" }) do
        for _, b in ipairs(PAD_BUTTONS) do
            if not mods[b] then
                local combo = prefix .. b
                if GameAction(combo) == "" and combo ~= db.padKey and combo ~= db.padExitKey then
                    table.insert(out, combo)
                    if #out >= (limit or 6) then return out end
                end
            end
        end
    end
    return out
end

local function FreeText()
    local list = {}
    for _, c in ipairs(ns.FreePadButtons(6)) do table.insert(list, ns.KeyName(c)) end
    if #list == 0 then return L["свободных кнопок не нашлось - освободите одну в назначениях клавиш игры."] end
    return L["свободны: "] .. table.concat(list, ", ")
end

local function SaveGameBindings()
    if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end

-- Обе кнопки контроллера работают только в режиме рыбалки (временные привязки),
-- после рыбалки кнопки снова делают то, что обычно. Свободные искать не нужно.
local PAD_FIELDS = { padKey = true, padExitKey = true }

function ns.AssignPad(field, combo)
    if InCombatLockdown() then
        ns.Print(L["в бою менять клавишу нельзя."])
        return false
    end
    if not PAD_FIELDS[field] then return false end
    local other = field == "padKey" and db.padExitKey or db.padKey
    if combo == other then
        ns.Print(L["эта кнопка уже занята FishMate. Нужна другая."])
        return false
    end
    db[field] = combo
    ns.ApplyBindings()
    if ns.RefreshUI then ns.RefreshUI() end
    local current = GameAction(combo)
    if field == "padKey" then
        ns.Print(L["кнопка контроллера для заброса и подсечки: "] .. ns.KeyName(combo))
    else
        ns.Print(L["кнопка контроллера для выхода из рыбалки: "] .. ns.KeyName(combo))
    end
    if current ~= "" and not current:find("^FISHMATE") then
        ns.Print((L["во время рыбалки она заменяет \"%s\", после рыбалки - снова как было."]):format(ActionName(current)))
    end
    return true
end

function ns.ClearPad(field)
    if InCombatLockdown() then return end
    db[field] = nil
    ns.ApplyBindings()
    if ns.RefreshUI then ns.RefreshUI() end
end

-- Привязки игры, которые ставили версии 1.9.3-1.9.7 (вкл/выкл и меню), снимаем один раз
local function MigrateOldBindings()
    if db.padBindsCleaned or InCombatLockdown() then return end
    db.padBindsCleaned = true
    local changed = false
    for field, action in pairs({ padToggleKey = "FISHMATE_TOGGLE", padMenuKey = "FISHMATE_PADMENU" }) do
        local key = db[field]
        if key and GameAction(key) == action and SetBinding then
            pcall(SetBinding, key)
            changed = true
        end
        db[field] = nil
    end
    if changed then SaveGameBindings() end
end

---------------------------------------------------------------------------
-- Сочетание для открытия FishMate: LB + RB + крестовина вниз (меняется /fm padcombo).
-- Кнопки не перехватываем: раз в кадр смотрим, какие зажаты. Так работает с любым
-- интерфейсом - родным для геймпада, ConsolePort или без них.
---------------------------------------------------------------------------
local comboWatch = CreateFrame("Frame")
local held, comboLatched = {}, false

local function ParseCombo(text)
    local list = {}
    for part in (text or ""):gmatch("[^+]+") do table.insert(list, part:upper()) end
    return list
end

local function ReadButtons()
    wipe(held)
    if not (C_GamePad and C_GamePad.GetActiveDeviceID and C_GamePad.GetDeviceMappedState) then return false end
    local ok, id = pcall(C_GamePad.GetActiveDeviceID)
    if not ok or not id then return false end
    local ok2, state = pcall(C_GamePad.GetDeviceMappedState, id)
    if not ok2 or type(state) ~= "table" or type(state.buttons) ~= "table" then return false end
    for i, down in ipairs(state.buttons) do
        if down and C_GamePad.ButtonIndexToBinding then
            local ok3, name = pcall(C_GamePad.ButtonIndexToBinding, i - 1)
            if ok3 and name then held[name] = true end
        end
    end
    return true
end

function ns.PadComboPressed()
    local combo = ParseCombo(db.padCombo)
    if #combo < 2 then return false end
    for _, b in ipairs(combo) do if not held[b] then return false end end
    return true
end

local comboAcc, testUntil, testSeen = 0, 0, {}
-- /fm padtest: 8 секунд пишем в чат, какие кнопки видит FishMate
function ns.PadTest()
    testUntil = GetTime() + 8
    wipe(testSeen)
    ns.Print(L["нажимайте кнопки на контроллере 8 секунд - FishMate напишет, что видит."])
end

comboWatch:SetScript("OnUpdate", function(_, elapsed)
    comboAcc = comboAcc + (elapsed or 0)
    if comboAcc < 0.05 then return end
    comboAcc = 0
    if not db then return end
    local testing = GetTime() < testUntil
    if not testing and (not db.padCombo or db.padCombo == "") then return end
    if not testing and not (ns.PadActive and ns.PadActive()) then return end
    if not ReadButtons() then return end
    if testing then
        for name in pairs(held) do
            if not testSeen[name] then testSeen[name] = true; ns.Print("pad: " .. name .. " (" .. ns.KeyName(name) .. ")") end
        end
        for name in pairs(testSeen) do if not held[name] then testSeen[name] = nil end end
    end
    if not db.padCombo or db.padCombo == "" then return end
    local pressed = ns.PadComboPressed()
    if pressed and not comboLatched then
        comboLatched = true
        if not InCombatLockdown() then ns.OpenFromGameMenu() end
    elseif not pressed then
        comboLatched = false
    end
end)
ns.PadHeld = held
ns.padComboWatch = comboWatch

function ns.PadComboText()
    local parts = {}
    for _, b in ipairs(ParseCombo(db.padCombo)) do table.insert(parts, ns.KeyName(b)) end
    return table.concat(parts, " + ")
end

---------------------------------------------------------------------------
-- Вибрация
---------------------------------------------------------------------------

function ns.PadVibrate(strength, seconds)
    if not db or not db.padVibrate then return end
    if not (C_GamePad and C_GamePad.SetVibration) then return end
    if not (ns.PadActive and ns.PadActive()) then return end
    pcall(C_GamePad.SetVibration, "High", strength or 1)
    C_Timer.After(seconds or 0.4, function()
        if C_GamePad.StopVibration then pcall(C_GamePad.StopVibration) end
    end)
end

---------------------------------------------------------------------------
-- Подсказка при подключении контроллера
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Мастер настройки: открывается сам при первом подключении контроллера.
-- Окно FishMate - значит, по нему уже можно ходить крестовиной (PadNav), без клавиш.
---------------------------------------------------------------------------

local setupWin
local function SetupRefresh()
    if not setupWin then return end
    for _, r in ipairs(setupWin.rows) do
        local key = db[r.field]
        r.value:SetText(key and ("|cff40ff40" .. ns.KeyName(key) .. "|r") or ("|cff999999" .. L["не назначена"] .. "|r"))
    end
end

-- Подобрать: A - рыбачить, B - выйти из рыбалки (обе - только пока идёт рыбалка)
function ns.PadAutoSetup()
    if InCombatLockdown() then return end
    if not db.padKey then ns.AssignPad("padKey", db.padExitKey == "PAD1" and "PAD3" or "PAD1") end
    if not db.padExitKey then ns.AssignPad("padExitKey", db.padKey == "PAD2" and "PAD4" or "PAD2") end
    SetupRefresh()
end

function ns.PadKeysReady() return db.padKey ~= nil and db.padExitKey ~= nil end

function ns.TogglePadSetup(show)
    if not setupWin then
        setupWin = ns.MakeWindow("FishMatePadSetup", 440, 300, L["FishMate: контроллер"])
        setupWin.body:SetText(L["Выберите две кнопки: одной рыбачить (заброс и подсечка), другой выходить из рыбалки. Обе работают только в режиме рыбалки - в остальное время кнопки делают то же, что обычно.\nКрестовина - выбор, A - нажать, B - закрыть."])
        setupWin.rows = {}
        local y = -110
        local function Row(field, title)
            local r = { field = field }
            local label = setupWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 20, y - 4)
            label:SetText(title)
            r.value = setupWin:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.value:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 190, y - 4)
            local b = CreateFrame("Button", nil, setupWin, "UIPanelButtonTemplate")
            b:SetSize(110, 22)
            b:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 310, y)
            b:SetText(L["Назначить"])
            b:SetScript("OnClick", function(self)
                self:SetText(L["Нажмите..."])
                if not ns.CapturePadButton(function() self:SetText(L["Назначить"]); SetupRefresh() end, field) then
                    self:SetText(L["Назначить"])
                end
            end)
            table.insert(setupWin.rows, r)
            y = y - 30
        end
        Row("padKey", L["Рыбачить: "])
        Row("padExitKey", L["Выйти из рыбалки: "])
        local auto = CreateFrame("Button", nil, setupWin, "UIPanelButtonTemplate")
        auto:SetSize(180, 24)
        auto:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 20, y - 10)
        auto:SetText(L["Подобрать (A и B)"])
        auto:SetScript("OnClick", function() ns.PadAutoSetup() end)
        local done = CreateFrame("Button", nil, setupWin, "UIPanelButtonTemplate")
        done:SetSize(110, 24)
        done:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 310, y - 10)
        done:SetText(L["Готово"])
        done:SetScript("OnClick", function() setupWin:Hide() end)
        setupWin.note = setupWin:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        setupWin.note:SetPoint("TOPLEFT", setupWin, "TOPLEFT", 20, y - 46)
        setupWin.note:SetWidth(400)
        setupWin.note:SetJustifyH("LEFT")
        setupWin:SetScript("OnShow", function()
            SetupRefresh()
            setupWin.note:SetText((L["FishMate открывается сочетанием %s. Там \"Рыбалка: ВЫКЛ\" - начать рыбалку."]):format(ns.PadComboText()))
        end)
        setupWin:Hide()
    end
    if show == true then setupWin:Show() return end
    if setupWin:IsShown() then setupWin:Hide() else setupWin:Show() end
end

local hinted = false
local function PadHint()
    if hinted or not db then return end
    hinted = true
    ns.Print(L["контроллер подключён. FishMate открывается сочетанием "] .. ns.PadComboText() .. ".")
end

-- Включён "Интерфейс контроллера" WoW Forever (Настройки -> Контроллер) и контроллер подключён.
-- Отдельной настройки для этого интерфейса аддонам не видно, зато видно его панели:
-- с ним панель действий геймпада и прицел показаны, без него - скрыты.
local function GamepadUIShown()
    local seen = false
    for _, name in ipairs({ "GamepadMainActionBarFrame", "GamepadReticle" }) do
        local f = _G[name]
        if type(f) == "table" and type(f.IsShown) == "function" then
            seen = true
            local ok, sh = pcall(f.IsShown, f)
            if ok and sh then return true end
        end
    end
    if seen then return false end
    -- клиента без такого интерфейса: смотрим на обычную настройку геймпада
    if GetCVar then
        local okc, v = pcall(GetCVar, "GamePadEnable")
        if okc and v ~= nil and v ~= "1" then return false end
    end
    return true
end

local function PadActive()
    if not (C_GamePad and C_GamePad.IsEnabled) then return false end
    if not GamepadUIShown() then return false end
    local ok, on = pcall(C_GamePad.IsEnabled)
    if not ok or not on then return false end
    local ok2, id = pcall(C_GamePad.GetActiveDeviceID)
    return ok2 and id ~= nil
end

ns.On("GAME_PAD_CONNECTED", function() if PadActive() then PadHint() end end)
ns.On("GAME_PAD_ACTIVE_CHANGED", function(active) if active and PadActive() then PadHint() end end)
ns.On("PLAYER_REGEN_DISABLED", function() if ns.padCapturing then StopPadCapture() end end)

ns.OnInit(function() db = ns.db end)
ns.OnLogin(function()
    -- данные временных исследований (biteprobe, paddiag) больше не нужны
    db.biteLog, db.biteProbe, db.padDiag = nil, nil, nil
    MigrateOldBindings()
    -- старое сочетание LB + RB + вниз открывало чат
    if db.padCombo == "PADLSHOULDER+PADRSHOULDER+PADDDOWN" then db.padCombo = "PADLSHOULDER+PADRSHOULDER+PAD3" end
    -- панели интерфейса контроллера появляются чуть позже входа - подождём
    C_Timer.After(3, function() if PadActive() then PadHint() end end)
end)
