-- FishMate: управление окнами аддона с контроллера.
-- Когда контроллер подключён и открыто окно FishMate (настройки, статистика, гид...),
-- крестовина выбирает кнопку, A нажимает, X - правый клик, B закрывает окно,
-- плечевые кнопки переключают окна. Панель FishMate открыта почти всегда, поэтому
-- в неё заходим отдельно: кнопкой "меню" (назначается в настройках) или /fm nav.
-- В бою управление выключается: игра не даёт менять кнопки в бою.
local _, ns = ...
local L = ns.L
local db

local owner = CreateFrame("Frame", "FishMateNavOwner", UIParent)
local active = false          -- кнопки контроллера перехвачены
local panelMode = false       -- зашли в панель кнопкой меню
local order = {}              -- открытые окна, последнее открытое - в конце
local current                 -- активное окно
local focus                   -- выбранная кнопка
local hinted = false
ns.navActive = false

---------------------------------------------------------------------------
-- Рамка вокруг выбранной кнопки
---------------------------------------------------------------------------

local glow = CreateFrame("Frame", "FishMateNavGlow", UIParent)
glow:SetFrameStrata("TOOLTIP")
glow:Hide()
glow.edges = {}
for i = 1, 4 do
    local t = glow:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0.82, 0, 0.95)
    glow.edges[i] = t
end
glow.edges[1]:SetPoint("TOPLEFT", -3, 3);    glow.edges[1]:SetPoint("TOPRIGHT", 3, 3);     glow.edges[1]:SetHeight(2)
glow.edges[2]:SetPoint("BOTTOMLEFT", -3, -3); glow.edges[2]:SetPoint("BOTTOMRIGHT", 3, -3); glow.edges[2]:SetHeight(2)
glow.edges[3]:SetPoint("TOPLEFT", -3, 3);    glow.edges[3]:SetPoint("BOTTOMLEFT", -3, -3);  glow.edges[3]:SetWidth(2)
glow.edges[4]:SetPoint("TOPRIGHT", 3, 3);    glow.edges[4]:SetPoint("BOTTOMRIGHT", 3, -3);  glow.edges[4]:SetWidth(2)

---------------------------------------------------------------------------
-- Окна и кнопки
---------------------------------------------------------------------------

local SKIP = { FishMatePadCapture = true, FishMateNavGlow = true, FishMateNavOwner = true,
               FishMateNavMenuOwner = true, FishMatePanel = true }

local function Call(f, method, ...)
    local fn = f and f[method]
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, f, ...)
    if ok then return v end
end

-- Открытые окна FishMate (панель - только в режиме меню)
local function ShownWindows()
    local list = {}
    if not UIParent.GetChildren then return list end
    for _, f in ipairs({ UIParent:GetChildren() }) do
        local name = Call(f, "GetName")
        if type(name) == "string" and name:find("^FishMate") and not name:find("^FishMateNav")
            and Call(f, "IsShown") then
            local w, h = Call(f, "GetWidth") or 0, Call(f, "GetHeight") or 0
            local isPanel = name == "FishMatePanel"
            if (isPanel and panelMode) or (not SKIP[name] and w >= 180 and h >= 100) then
                table.insert(list, f)
            end
        end
    end
    return list
end

local function Focusable(f, win)
    if f == win or not Call(f, "IsVisible") then return false end
    if Call(f, "IsMouseEnabled") == false then return false end
    local w, h = Call(f, "GetWidth") or 0, Call(f, "GetHeight") or 0
    if w < 6 or h < 6 then return false end
    local winW = Call(win, "GetWidth") or 1000
    if w > winW * 0.95 then return false end
    local isButton = Call(f, "IsObjectType", "Button")
    if isButton then return Call(f, "IsEnabled") ~= false end
    return Call(f, "GetScript", "OnEnter") ~= nil
end

local function Collect(frame, win, out)
    if not frame.GetChildren then return out end
    for _, c in ipairs({ frame:GetChildren() }) do
        if Focusable(c, win) then table.insert(out, c) end
        if Call(c, "IsVisible") then Collect(c, win, out) end
    end
    return out
end
ns.NavCollect = function(win) return Collect(win, win, {}) end

local function Center(f)
    local l, b, w, h = Call(f, "GetLeft"), Call(f, "GetBottom"), Call(f, "GetWidth"), Call(f, "GetHeight")
    if not (l and b and w and h) then return nil end
    return l + w / 2, b + h / 2
end

---------------------------------------------------------------------------
-- Фокус и кнопки контроллера
---------------------------------------------------------------------------

local function Leave()
    if focus then
        local fn = Call(focus, "GetScript", "OnLeave")
        if fn then pcall(fn, focus) end
    end
end

local BindAction -- ниже

local function SetFocus(f)
    Leave()
    focus = f
    if not f then glow:Hide(); return end
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    glow:Show()
    local fn = Call(f, "GetScript", "OnEnter")
    if fn then pcall(fn, f) end
    BindAction()
end
ns.NavFocus = function() return focus end
ns.NavSetFocus = function(f) SetFocus(f) end

local function FirstIn(win)
    local list = Collect(win, win, {})
    -- сверху вниз, слева направо
    table.sort(list, function(a, b)
        local ax, ay = Center(a); local bx, by = Center(b)
        if not ax or not bx then return false end
        if math.abs(ay - by) > 8 then return ay > by end
        return ax < bx
    end)
    -- начинаем с кнопки с подписью (крестик закрытия и значки - потом)
    for _, f in ipairs(list) do
        local t = Call(f, "GetText")
        if type(t) == "string" and t ~= "" then return f end
    end
    return list[1]
end

local DIRS = { up = { 0, 1 }, down = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }

function ns.NavMove(dir)
    if not current then return end
    if not focus or not Call(focus, "IsVisible") then SetFocus(FirstIn(current)); return end
    local fx, fy = Center(focus)
    if not fx then return end
    local d = DIRS[dir]
    local fl, fb = Call(focus, "GetLeft"), Call(focus, "GetBottom")
    local fw, fh = Call(focus, "GetWidth") or 0, Call(focus, "GetHeight") or 0
    -- насколько промежутки [a1,a2] и [b1,b2] расходятся (0 - перекрываются)
    local function Gap(a1, a2, b1, b2)
        if a2 < b1 then return b1 - a2 end
        if b2 < a1 then return a1 - b2 end
        return 0
    end
    local best, bestScore
    for _, c in ipairs(Collect(current, current, {})) do
        if c ~= focus then
            local cx, cy = Center(c)
            local cl, cb = Call(c, "GetLeft"), Call(c, "GetBottom")
            local cw, ch = Call(c, "GetWidth") or 0, Call(c, "GetHeight") or 0
            if cx and cl and fl then
                local dx, dy = cx - fx, cy - fy
                local along = dx * d[1] + dy * d[2]          -- насколько в нужную сторону
                -- вбок считаем по краям, а не по центрам: широкая кнопка прямо под нами - "под нами"
                local across
                if d[1] == 0 then across = Gap(fl, fl + fw, cl, cl + cw)
                else across = Gap(fb, fb + fh, cb, cb + ch) end
                if along > 2 then
                    local score = along + across * 3
                    if not bestScore or score < bestScore then best, bestScore = c, score end
                end
            end
        end
    end
    if best then SetFocus(best) end
end

local function Press(button)
    if not focus then return end
    if Call(focus, "IsObjectType", "Button") then
        pcall(focus.Click, focus, button or "LeftButton")
    end
    -- окно могло перестроиться после нажатия
    C_Timer.After(0.05, function()
        if focus and not Call(focus, "IsVisible") and current then SetFocus(FirstIn(current)) end
    end)
end
ns.NavPress = Press

function ns.NavBack()
    if not current then return end
    if Call(current, "GetName") == "FishMatePanel" then
        -- B на панели: выйти из управления и закрыть панель (открыть снова - то же сочетание)
        panelMode = false
        if ns.SetPanelShown then ns.SetPanelShown(false) end
    else
        Call(current, "Hide")
    end
    ns.NavUpdate()
end

function ns.NavCycle(step)
    local wins = ShownWindows()
    if #wins < 2 or not current then return end
    local idx = 1
    for i, w in ipairs(wins) do if w == current then idx = i end end
    current = wins[(idx - 1 + step) % #wins + 1]
    if current.Raise then pcall(current.Raise, current) end
    SetFocus(FirstIn(current))
end

-- кнопки-посредники для привязок
local function Proxy(name, fn)
    local b = CreateFrame("Button", name, UIParent)
    b:SetSize(1, 1)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", fn)
    return b
end
Proxy("FishMateNavUp", function() ns.NavMove("up") end)
Proxy("FishMateNavDown", function() ns.NavMove("down") end)
Proxy("FishMateNavLeft", function() ns.NavMove("left") end)
Proxy("FishMateNavRight", function() ns.NavMove("right") end)
Proxy("FishMateNavOK", function() Press("LeftButton") end)
Proxy("FishMateNavAlt", function()
    -- X - это и часть сочетания LB + RB + X: тогда не жмём
    local held = ns.PadHeld or {}
    if held.PADLSHOULDER and held.PADRSHOULDER then return end
    Press("RightButton")
end)
Proxy("FishMateNavBack", function() ns.NavBack() end)
Proxy("FishMateNavPrev", function() ns.NavCycle(-1) end)
Proxy("FishMateNavNext", function() ns.NavCycle(1) end)
Proxy("FishMateNavMenu", function() ns.NavMenu() end)

local NAV_KEYS = {
    PADDUP = "FishMateNavUp", PADDDOWN = "FishMateNavDown",
    PADDLEFT = "FishMateNavLeft", PADDRIGHT = "FishMateNavRight",
    PAD2 = "FishMateNavBack", PADLSHOULDER = "FishMateNavPrev", PADRSHOULDER = "FishMateNavNext",
}

-- A и X ведём прямо на выбранную кнопку, если у неё есть имя:
-- так работают и защищённые кнопки (приманка, оружие, кулинария)
BindAction = function()
    if not active or InCombatLockdown() then return end
    local name = focus and Call(focus, "GetName")
    local isButton = focus and Call(focus, "IsObjectType", "Button")
    if name and isButton then
        SetOverrideBindingClick(owner, true, "PAD1", name, "LeftButton")
        SetOverrideBindingClick(owner, true, "PAD3", "FishMateNavAlt")
    else
        SetOverrideBindingClick(owner, true, "PAD1", "FishMateNavOK")
        SetOverrideBindingClick(owner, true, "PAD3", "FishMateNavAlt")
    end
end

local function Activate()
    if active then return end
    active, ns.navActive = true, true
    for key, btn in pairs(NAV_KEYS) do SetOverrideBindingClick(owner, true, key, btn) end
    BindAction()
    if ns.ApplyBindings then ns.ApplyBindings() end -- кнопка рыбалки на время меню отпускается
    if not hinted then
        hinted = true
        ns.Print(L["контроллер в меню: крестовина - выбор, A - нажать, X - правый клик, B - закрыть, плечи - другое окно."])
    end
end

local function Deactivate()
    if not active then return end
    Leave()
    focus, current = nil, nil
    glow:Hide()
    active, ns.navActive = false, false
    if not InCombatLockdown() then
        ClearOverrideBindings(owner)
        if ns.ApplyBindings then ns.ApplyBindings() end
    end
end

---------------------------------------------------------------------------
-- Когда включать
---------------------------------------------------------------------------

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
ns.PadActive = PadActive

local lastPad
function ns.NavUpdate()
    if not db then return end
    -- интерфейс контроллера включился или выключился: кнопки рыбалки и подсказки - заново
    local padNow = PadActive()
    if padNow ~= lastPad then
        lastPad = padNow
        if not InCombatLockdown() and ns.ApplyBindings then ns.ApplyBindings() end
        if ns.RefreshUI then ns.RefreshUI() end
    end
    if InCombatLockdown() or not db.padNav or not PadActive() then
        Deactivate()
        return
    end
    -- идёт рыбалка: кнопки контроллера нужны для заброса и выхода, меню ждёт
    if ns.modeOn then
        Deactivate()
        return
    end
    local wins = ShownWindows()
    -- новые окна - наверх
    local seen = {}
    for _, w in ipairs(wins) do seen[w] = true end
    for i = #order, 1, -1 do if not seen[order[i]] then table.remove(order, i) end end
    for _, w in ipairs(wins) do
        local known = false
        for _, o in ipairs(order) do if o == w then known = true end end
        if not known then table.insert(order, w) end
    end
    if #order == 0 then Deactivate(); return end
    local top = order[#order]
    Activate()
    if top ~= current then
        current = top
        SetFocus(FirstIn(current))
    elseif focus and not Call(focus, "IsVisible") then
        SetFocus(FirstIn(current))
    end
end

-- Кнопка меню: зайти в панель FishMate (открыть, если скрыта) или выйти
function ns.NavMenu()
    if InCombatLockdown() then return end
    if panelMode then
        panelMode = false
    else
        panelMode = true
        if ns.panel and not ns.panel:IsShown() and ns.TogglePanel then ns.TogglePanel() end
    end
    ns.NavUpdate()
end
function FishMate_PadMenu() ns.NavMenu() end
BINDING_NAME_FISHMATE_PADMENU = L["Меню FishMate на контроллере"]

-- кнопка меню - обычная привязка игры (FISHMATE_PADMENU), её ставит ns.AssignPad
function ns.ApplyMenuBinding() end

local acc = 0
owner:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.25 then return end
    acc = 0
    ns.NavUpdate()
end)

ns.On("PLAYER_REGEN_DISABLED", function()
    -- приходит до блокировки: успеваем отпустить кнопки
    panelMode = false
    Deactivate()
end)
-- рыбалка включилась или выключилась - сразу пересчитать (без ожидания таймера)
ns.OnModeChange(function()
    if not InCombatLockdown() then C_Timer.After(0, function() ns.NavUpdate() end) end
end)

ns.OnInit(function() db = ns.db end)
