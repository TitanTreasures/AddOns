-- FishMate: панель, окно статистики и команды /fm.

local _, ns = ...
local L = ns.L
local data = ns.data
local db, char
local panel, statsFrame
local t = {}

---------------------------------------------------------------------------
-- Конструкторы
---------------------------------------------------------------------------

local function CreateWindow(name, width, height, title)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", name, UIParent, template)
    f:SetSize(width, height)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    -- в окне есть защищённые кнопки: в бою его нельзя двигать и скрывать
    f:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.OnMoved then self:OnMoved() end
    end)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.85)
    end

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        if InCombatLockdown() then
            ns.Print(L["в бою окно скрыть нельзя."])
        else
            f:Hide()
            if f == panel then db.showPanel = false end
        end
    end)

    local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOP", 0, -12)
    header:SetText(title)

    f:Hide()
    return f
end

local function Text(parent, x, y, width, height, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width)
    if height then fs:SetHeight(height) end
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    return fs
end

local function Button(parent, label, x, y, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Защищённая кнопка (использование предметов): действует при отпускании мыши
local function SecureButton(parent, name, x, y, width)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetScript("PostClick", function(self) ns.D("нажата", self:GetName()) end)
    return b
end

-- Захват бинда на основной и мини-панели.
local function StartPanelKeyCapture(button)
    ns.StartCastKeyCapture(button, function(combo)
        db.key = combo
        ns.ApplyBindings()
        ns.Print(L["клавиша заброса и подсечки: "] .. combo .. L[" (работает в режиме рыбалки)."])
        local action = GetBindingAction and GetBindingAction(combo)
        if type(action) == "string" and action ~= "" then
            ns.Print((L["обычно на %s - %s; в режиме рыбалки она будет забрасывать, а вне его - работать как раньше."])
                :format(combo, (GetBindingText and GetBindingText(action, "BINDING_NAME_")) or action))
        end
        ns.RefreshUI()
    end)
end

---------------------------------------------------------------------------
-- Панель
---------------------------------------------------------------------------

local function CreatePanel()
    panel = CreateWindow("FishMatePanel", 300, 530, "FishMate")
    ns.panel = panel
    panel.OnMoved = function(self)
        local point, _, relPoint, x, y = self:GetPoint()
        char.panelPos = { point, relPoint, x, y }
    end

    local settingsBtn = Button(panel, L["Настройки"], 10, -8, 76, function() ns.ToggleSettings() end)
    settingsBtn:SetHeight(18)
    -- зелёная точка: в настройках есть новое
    t.settingsDot = ns.NewDot(settingsBtn)

    t.modeBtn = Button(panel, L["Рыбалка: ВЫКЛ"], 14, -34, 272, function() ns.ToggleMode() end)
    -- клавиша не назначена - предлагаем сразу под кнопкой рыбалки
    t.assignKey = Button(panel, L["Назначить клавишу рыбалки"], 14, -58, 272, StartPanelKeyCapture)
    t.assignKey:Hide()
    -- что нажимать: строки во всю ширину под кнопкой, только в режиме рыбалки
    t.key = Text(panel, 14, -60, 272, nil, "GameFontHighlightSmall")
    if t.key.SetWordWrap then t.key:SetWordWrap(true) end
    -- подсказка сверху, пока рыбалка выключена
    t.startHint = Text(panel, 14, -60, 272, nil, "GameFontHighlightSmall")
    if t.startHint.SetWordWrap then t.startHint:SetWordWrap(true) end

    t.bobber = Text(panel, 14, -62, 272)
    t.skill = Text(panel, 14, -80, 272)
    t.zone  = Text(panel, 14, -110, 272)

    -- галка "автоприманка" отдельной строкой под приманкой, со своей подписью:
    -- выкл. - клавиша не ставит приманку (кнопка "Приманка" работает всегда)
    t.autoLure = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    t.autoLure:SetSize(22, 22)
    t.autoLure:SetPoint("TOPLEFT", 10, -164)
    t.autoLureLabel = t.autoLure:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.autoLureLabel:SetPoint("LEFT", t.autoLure, "RIGHT", 2, 0)
    t.autoLureLabel:SetWidth(250)
    t.autoLureLabel:SetJustifyH("LEFT")
    if t.autoLureLabel.SetWordWrap then t.autoLureLabel:SetWordWrap(false) end
    t.autoLureLabel:SetText(L["Ставить приманку автоматически"])
    -- щелчок по подписи - как по галке
    t.autoLure:SetHitRectInsets(0, -(t.autoLureLabel:GetStringWidth() + 4), 0, 0)
    t.autoLure:SetScript("OnClick", function(self) ns.SetAutoLure(self:GetChecked()) end)
    t.autoLure:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Ставить приманку автоматически"])
        GameTooltip:AddLine(L["Выкл. - клавиша рыбалки не тратит приманки: только удочка и заброс. Кнопка \"Приманка\" справа ставит приманку вручную."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    t.autoLure:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t.lure = Text(panel, 14, -146, 150)
    ns.lureButton = SecureButton(panel, "FishMateLureButton", 166, -140, 120)
    ns.lureButton:SetText(L["Приманка"])

    local poleBtn
    poleBtn = Button(panel, L["Удочка"], 14, -166, 134, function()
        if IsShiftKeyDown() then ns.ToggleGear() else ns.EquipFishing() end
    end)
    poleBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Надеть удочку"])
        GameTooltip:AddLine(L["Одна удочка в сумках - наденется. Несколько - аддон спросит, какую."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Оружие запоминается и вернётся после рыбалки или при нападении."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Shift+клик - снаряжение для рыбалки"], 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    poleBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- "Оружие" - защищённая кнопка с макросом /equipslot: работает даже в бою
    ns.weaponButton = SecureButton(panel, "FishMateWeaponButton", 152, -166, 134)
    ns.weaponButton:SetText(L["Оружие"])
    ns.weaponButton:SetScript("PostClick", function()
        if not ns.WeaponMacro() then
            ns.Print(L["оружие ещё не запомнено: оно запомнится, когда аддон наденет удочку."])
        end
    end)
    ns.UpdateWeaponButton()

    -- "Снаряжение для рыбалки": шляпа, сапоги и прочее. Пока окно ни разу не открывали - метка "НОВОЕ"
    local gearBtn = Button(panel, L["Снаряжение для рыбалки"], 14, -190, 272, function() ns.ToggleGear() end)
    gearBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Снаряжение для рыбалки"])
        GameTooltip:AddLine(L["Удочка, шляпа, сапоги и прочее: что надевать на время рыбалки. Аддон подскажет лучшие вещи."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    gearBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t.gearNew = gearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.gearNew:SetPoint("RIGHT", gearBtn, "RIGHT", -8, 0)
    t.gearNew:SetText(L["НОВОЕ"])
    t.gearNew:SetTextColor(0.25, 1, 0.45)
    t.gearNew:Hide()
    t.gearBtn = gearBtn

    t.session = Text(panel, 14, -194, 272)
    t.now     = Text(panel, 14, -252, 272)
    t.goal    = Text(panel, 14, -268, 272)
    t.derby   = Text(panel, 14, -284, 272)
    t.camp    = Text(panel, 14, -314, 272)

    ns.campButtons = {}
    for i = 1, 3 do
        local b = SecureButton(panel, "FishMateCampButton" .. i, 14 + (i - 1) * 92, -330, 88)
        b:Hide()
        ns.campButtons[i] = b
    end

    local openBtn = ns.CreateContainerButton(panel, 14, -356, 136)
    local sellBtn = Button(panel, L["Продать серое"], 154, -356, 132, function() ns.SellJunk(true) end)

    t.pools = Text(panel, 14, -384, 272)

    local bottom = {
        { { Button(panel, L["Статистика"], 14, 0, 82, function() ns.ToggleStats() end), 14 } },
        {}, {},
    }
    t.pricesBtn = Button(panel, L["Цены (аук)"], 98, 0, 74, function() ns.ScanPrices() end)
    t.pricesBtn:SetMotionScriptsWhileDisabled(true)
    t.pricesBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if ns.HasAuctionator and ns.HasAuctionator() then
            GameTooltip:SetText(L["Цены аукциона берутся из Auctionator"])
            GameTooltip:AddLine(L["FishMate сам аукцион не опрашивает. Обновить цены - сканирование в Auctionator."], 1, 1, 1, true)
        else
            GameTooltip:SetText(L["Цены (аук)"])
            GameTooltip:AddLine(L["У аукциониста: узнать цены вашего улова. Если поставить Auctionator, FishMate будет брать цены из него."], 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    t.pricesBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    table.insert(bottom[1], { t.pricesBtn, 98 })
    table.insert(bottom[1], { Button(panel, L["Сброс"], 174, 0, 54, function()
        ns.StartSession()
        ns.Print(L["новая сессия."])
        ns.RefreshUI()
    end), 174 })
    ns.zenButton = Button(panel, L["Дзен"], 230, 0, 56, function() ns.ToggleZen() end)
    ns.zenButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Режим дзен"])
        GameTooltip:AddLine(L["Прячет весь интерфейс, кроме FishMate, и приближает камеру к воде. В бою и при тревоге выключается сам."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    ns.zenButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    table.insert(bottom[1], { ns.zenButton, 230 })
    local row2 = {
        { L["Что тут"], 14, 66, function() ns.ToggleWhatHere() end },
        { L["Где ловить"], 82, 68, function() ns.ToggleZones() end },
        { L["Повар"], 152, 60, function() ns.ToggleCook() end },
        { L["Коллекция"], 214, 72, function() ns.ToggleCollection() end },
    }
    local row3 = {
        { L["Цели"], 14, 66, function() ns.ToggleGoals() end },
        { L["История"], 82, 68, function() ns.ToggleHistory() end },
        { L["Гид"], 152, 60, function() ns.ToggleGuide() end },
        { L["Маршрут"], 214, 72, function()
            if IsShiftKeyDown() then ns.StopRoute() else ns.StartRoute() end
        end },
    }
    for i, list in ipairs({ row2, row3 }) do
        for _, b in ipairs(list) do
            table.insert(bottom[i + 1], { Button(panel, b[1], b[2], 0, b[3], b[4]), b[2] })
        end
    end

    -- порядок блоков сверху вниз: текст ("fs") или ряд кнопок ("row": { {кнопка, x}, ... })
    panel.layout = {
        { row = { { t.assignKey, 14 } }, optional = true },
        { fs = t.startHint }, { fs = t.key },
        { divider = true },
        { fs = t.bobber }, { fs = t.skill }, { fs = t.zone },
        { divider = true },
        { row = { { t.lure, 14, 4 }, { ns.lureButton, 166 } } },
        { row = { { t.autoLure, 10 } } },
        { row = { { poleBtn, 14 }, { ns.weaponButton, 152 } } },
        { row = { { t.gearBtn, 14 } } },
        { divider = true },
        { fs = t.session }, { fs = t.now }, { fs = t.goal }, { fs = t.derby },
        { divider = true },
        { fs = t.camp },
        { row = { { ns.campButtons[1], 14 }, { ns.campButtons[2], 106 }, { ns.campButtons[3], 198 } }, optional = true },
        { row = { { openBtn, 14 }, { sellBtn, 154 } } },
        { fs = t.pools },
        { divider = true },
        { row = bottom[1] }, { row = bottom[2] }, { row = bottom[3] },
    }

    panel:SetScript("OnShow", function() ns.RefreshUI() end)

    -- позиция
    panel:ClearAllPoints()
    local pos = char.panelPos
    if pos then
        panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        panel:SetPoint("RIGHT", UIParent, "RIGHT", -60, 0)
    end
end

local function Pct(part, total)
    if not total or total <= 0 then return "-" end
    return ("%d%%"):format(math.floor(part / total * 100 + 0.5))
end

local BOBBER_TEXT = {
    idle    = L["|cff999999Поплавок: удочка не заброшена|r"],
    landing = L["|cffccccccПоплавок: летит...|r"],
    bobber  = L["|cff33ff33Поплавок: ваш, захвачен - клавиша подсечёт|r"],
    target  = L["|cffffaa33Выбрана цель %s - нажмите Esc, иначе клавиша сработает на неё|r"],
    blocked = L["|cffffaa33Мешает %s - отойдите от него|r"],
    other   = L["|cffffaa33Захвачен другой объект: %s|r"],
    missing = L["|cffff5555Поплавок слишком далеко - клавиша забросит заново|r"],
    unknown = L["|cff999999Поплавок: игра не сообщает состояние|r"],
}

function ns.BobberStatusText()
    local text = BOBBER_TEXT[ns.bobberState] or BOBBER_TEXT.unknown
    if text:find("%s", 1, true) then text = text:format(ns.bobberName or "?") end
    return text
end

-- Раскладка панели по реальной высоте текстов. Защищённые кнопки в бою двигать
-- нельзя - тогда раскладка ждёт конца боя.
local function TextHeight(fs)
    local text = fs:GetText()
    if not text or text == "" then return 0 end
    -- снять прежнюю высоту, иначе длинный текст меряется в одну строку и обрезается "..."
    if fs.SetHeight then fs:SetHeight(0) end
    local h = fs.GetStringHeight and fs:GetStringHeight()
    if not h or h <= 0 then
        local _, lines = text:gsub("\n", "")
        h = (lines + 1) * 12
    end
    return h
end

function ns.LayoutPanel()
    if not panel or not panel.layout then return end
    if InCombatLockdown() then panel.layoutDirty = true; return end
    panel.layoutDirty = false
    local y = -58
    for _, item in ipairs(panel.layout) do
        if item.fs then
            local h = TextHeight(item.fs)
            if h > 0 then
                item.fs:ClearAllPoints()
                item.fs:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
                item.fs:SetHeight(h)
                item.fs:Show()
                y = y - h - 6
            else
                item.fs:Hide()
            end
        elseif item.gap then
            y = y - item.gap
        elseif item.divider then
            if not item.tex then
                item.tex = panel:CreateTexture(nil, "ARTWORK")
                item.tex:SetColorTexture(1, 0.82, 0, 0.3)
            end
            item.tex:ClearAllPoints()
            item.tex:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y - 1)
            item.tex:SetSize(272, 1)
            y = y - 8
        elseif item.row then
            local any = false
            for _, e in ipairs(item.row) do
                if e[1] and e[1]:IsShown() then any = true end
            end
            if any or not item.optional then
                for _, e in ipairs(item.row) do
                    if e[1] then
                        e[1]:ClearAllPoints()
                        e[1]:SetPoint("TOPLEFT", panel, "TOPLEFT", e[2], y - (e[3] or 0))
                    end
                end
                y = y - 26
            end
        end
    end
    panel:SetHeight(-y + 8)
end

ns.On("PLAYER_REGEN_ENABLED", function()
    if panel and panel.layoutDirty then ns.LayoutPanel() end
end)

---------------------------------------------------------------------------
-- Панель во время рыбалки: не прятать, только статистика (маленькое окно) или скрыть.
-- После рыбалки панель возвращается. Если панель закрыли сами - не трогаем.
---------------------------------------------------------------------------
local mini
local hiddenByMode = false
local pendingPanel -- в бою панель (в ней защищённые кнопки) не спрятать - сделаем после боя

local function BuildMini()
    if mini then return mini end
    mini = CreateFrame("Frame", "FishMateMini", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    mini:SetSize(280, 60)
    mini:SetFrameStrata("MEDIUM")
    mini:SetClampedToScreen(true)
    mini:SetMovable(true)
    mini:EnableMouse(true)
    mini:RegisterForDrag("LeftButton")
    mini:SetScript("OnDragStart", mini.StartMoving)
    mini:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        char.miniPos = { point, relPoint, x, y }
    end)
    if mini.SetBackdrop then
        mini:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                           edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        mini:SetBackdropColor(0, 0, 0, 0.6)
        mini:SetBackdropBorderColor(1, 0.82, 0, 0.5)
    end
    mini.text = mini:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mini.text:SetPoint("TOPLEFT", 10, -8)
    mini.text:SetWidth(260)
    mini.text:SetJustifyH("LEFT")
    -- выключить рыбалку прямо отсюда
    mini.stop = CreateFrame("Button", nil, mini, "UIPanelButtonTemplate")
    mini.stop:SetSize(150, 20)
    mini.stop:SetPoint("BOTTOMLEFT", 8, 8)
    mini.stop:SetText(L["Выключить рыбалку"])
    mini.stop:SetScript("OnClick", function()
        if InCombatLockdown() then
            ns.Print(L["в бою режим рыбалки не переключить."])
            return
        end
        if ns.modeOn then ns.ToggleMode() end
    end)
    -- клавиши нет - задать прямо отсюда
    mini.setKey = CreateFrame("Button", nil, mini, "UIPanelButtonTemplate")
    mini.setKey:SetSize(110, 20)
    mini.setKey:SetPoint("LEFT", mini.stop, "RIGHT", 4, 0)
    mini.setKey:SetText(L["Задать клавишу"])
    mini.setKey:SetScript("OnClick", StartPanelKeyCapture)
    mini.setKey:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Клавиша заброса"], 1, 1, 1)
        GameTooltip:AddLine(L["Нажмите кнопку, потом клавишу: она будет и забрасывать, и подсекать. Вне режима рыбалки клавиша работает как обычно."], 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    mini.setKey:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mini.setKey:Hide()
    -- правый щелчок - вся панель
    mini:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then ns.ShowFullPanel() end
    end)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("FishMate", 1, 1, 1)
        GameTooltip:AddLine(L["Правый щелчок - вся панель. Перетащите, чтобы передвинуть."], 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local pos = char.miniPos
    if pos then
        mini:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    elseif panel then
        mini:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
        -- запомним как самостоятельное место, чтобы не зависеть от панели
        local l, tp = panel:GetLeft(), panel:GetTop()
        if type(l) == "number" and type(tp) == "number" then
            mini:ClearAllPoints()
            mini:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, tp)
        end
    else
        mini:SetPoint("RIGHT", UIParent, "RIGHT", -60, 0)
    end
    mini:Hide()
    return mini
end

local function FirstLines(fs, n)
    local text = fs and fs:GetText() or ""
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if #out < n then table.insert(out, line) end
    end
    return table.concat(out, "\n")
end

local function UpdateMini()
    if not (mini and mini:IsShown()) then return end
    local key = ns.KeyText()
    if key then mini.setKey:Hide() else mini.setKey:Show() end
    local lines = {
        "|cff33ccffFishMate|r  " .. (ns.modeOn and L["|cff33ff33Рыбалка: ВКЛ|r"] or L["Рыбалка: ВЫКЛ"]),
        key and (L["Заброс и подсечка: |cffffd100"] .. key .. "|r") or ("|cffff9900" .. L["клавиша не назначена"] .. "|r"),
        t.bobber:GetText() or "",
        FirstLines(t.session, 1),
        FirstLines(t.session, 4):match("[^\n]*\n[^\n]*\n([^\n]*)") or "",
        FirstLines(t.skill, 1),
        t.lure:GetText() or "",
    }
    local clean = {}
    for _, l in ipairs(lines) do if l ~= "" then table.insert(clean, l) end end
    mini.text:SetText(table.concat(clean, "\n"))
    local h = mini.text.GetStringHeight and mini.text:GetStringHeight() or 0
    if type(h) ~= "number" or h <= 0 then h = #clean * 12 end
    mini:SetHeight(h + 16 + 26)
end

-- Спрятать или вернуть панель. В панели есть защищённые кнопки (приманка, оружие),
-- поэтому игра может не дать её спрятать прямо во время нажатия. Делаем это на
-- следующем кадре, а если игра всё равно откажет - панель просто становится
-- прозрачной и не мешает.
local fadedByMode = false
local function HidePanel()
    ns.MarkAction("panel:hide")
    local ok = pcall(panel.Hide, panel)
    if ok and not panel:IsShown() then return end
    fadedByMode = true
    panel:SetAlpha(0)
end
local function ShowPanel()
    ns.MarkAction("panel:show")
    if fadedByMode then
        fadedByMode = false
        panel:SetAlpha(1)
    end
    if db.showPanel and not panel:IsShown() then panel:Show() end
end

local function ApplyPanelNow()
    if not panel then return end
    if InCombatLockdown() then pendingPanel = true; return end
    pendingPanel = false
    local mode = db.panelWhileFishing or "show"
    if ns.modeOn and mode ~= "show" then
        if panel:IsShown() and not fadedByMode then
            hiddenByMode = true
            HidePanel()
        end
        if hiddenByMode and mode == "mini" then
            BuildMini():Show()
            ns.RefreshUI()
        elseif mini then
            mini:Hide()
        end
    else
        if mini then mini:Hide() end
        if hiddenByMode then
            hiddenByMode = false
            ShowPanel()
        end
    end
    -- панель вернулась - управление с контроллера снова может её листать
    if ns.NavUpdate then pcall(ns.NavUpdate) end
end

local function ApplyPanelForMode()
    -- не в цепочке нажатия: на следующем кадре
    C_Timer.After(0, ApplyPanelNow)
end
ns.ApplyPanelForMode = ApplyPanelForMode

-- показать всю панель (из маленького окна или кнопкой)
function ns.ShowFullPanel()
    if InCombatLockdown() then
        ns.Print(L["в бою панель показать или скрыть нельзя."])
        return
    end
    hiddenByMode = false
    if mini then mini:Hide() end
    if panel then
        if fadedByMode then fadedByMode = false; panel:SetAlpha(1) end
        panel:Show(); db.showPanel = true
    end
end

ns.OnModeChange(function() ApplyPanelForMode() end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if pendingPanel then ApplyPanelForMode() end
    if fadedByMode and hiddenByMode and panel then panel:SetAlpha(0) end
end)
-- прозрачная панель в бою должна быть видна: там кнопка оружия
ns.On("PLAYER_REGEN_DISABLED", function()
    if fadedByMode and panel then panel:SetAlpha(1) end
end)

function ns.RefreshUI()
    if not panel or not (panel:IsShown() or (mini and mini:IsShown())) then return end

    if t.gearNew then
        local seen = db.seenSettings and db.seenSettings.gearWindow
        if seen then t.gearNew:Hide() else t.gearNew:Show() end
    end
    if t.settingsDot then
        if ns.HasUnseenSettings and ns.HasUnseenSettings() then t.settingsDot:Show() else t.settingsDot:Hide() end
    end

    -- кнопка "Назначить клавишу": пока нет ни клавиши, ни кнопки контроллера
    local needKey = not ns.KeyText()
    if t.assignKey and needKey ~= t.assignKey:IsShown() and not InCombatLockdown() then
        if needKey then t.assignKey:Show() else t.assignKey:Hide() end
        ns.LayoutPanel()
    end

    t.modeBtn:SetText(ns.modeOn and L["|cff33ff33Рыбалка: ВКЛ|r"] or L["Рыбалка: ВЫКЛ"])
    -- что нажимать во время рыбалки
    local lines = {}
    local pad = ns.PadActive and ns.PadActive()
    local castKeys = ns.KeyText()
    table.insert(lines, L["Заброс и подсечка: "] .. "|cffffd100" .. (castKeys or L["не назначена (/fm key F)"]) .. "|r")
    if pad and db.padExitKey then
        table.insert(lines, L["Выйти из рыбалки: "] .. "|cffffd100" .. ns.KeyName(db.padExitKey) .. "|r")
    end
    if db.doubleClick and not pad then
        table.insert(lines, L["или мышью: двойной правый клик по миру (не по окнам) - заброс, при всплеске - подсечка"])
    end
    t.key:SetText(ns.modeOn and table.concat(lines, "\n") or "")
    if ns.modeOn then
        t.startHint:SetText("")
    else
        t.startHint:SetText(L["|cffffd100Чтобы начать рыбачить, включите режим рыбалки:|r нажмите \"Рыбалка: ВЫКЛ\" выше."])
    end

    -- поплавок
    t.bobber:SetText(ns.BobberStatusText())

    -- навык
    local effective, rank, maxRank, mod = ns.EffectiveSkill()
    if rank then
        local per, own = ns.CatchesPerPoint(rank)
        local bonus = (mod or 0) + (ns.gearBonus or 0)
        t.skill:SetText((L["Навык: %d/%d%s, ~%.1f улова на очко%s\n%s"])
            :format(rank, maxRank or 0, bonus > 0 and (" (+" .. bonus .. " = " .. effective .. ")") or "",
                    per, own and "" or L[" (оценка)"], ns.SkillETAText() or ""))
    else
        t.skill:SetText(L["Навык рыбной ловли не найден"])
    end

    -- зона
    local z, mapID, zoneName = ns.ZoneStats(true)
    local line = zoneName or "?"
    local base, noMiss = ns.ZoneRequirement(mapID)
    if base then
        local chance = ns.CatchChance(mapID)
        local color = (chance and chance >= 1) and "|cff33ff33" or ((chance and chance >= 0.5) and "|cffffff00" or "|cffff5555")
        line = line .. (L[", без срывов: %d"]):format(noMiss)
        if chance then line = line .. (L[", шанс %s%d%%|r"]):format(color, math.floor(chance * 100)) end
    end
    if z and z.casts > 0 then
        line = line .. (L["\nСрывов %s из %d забросов, мусор %s"])
            :format(Pct(z.escapes, z.casts), z.casts, Pct(z.junk, z.catches))
    else
        line = line .. L["\nЗдесь вы ещё не рыбачили"]
    end
    t.zone:SetText(line)

    -- приманка
    t.autoLure:SetChecked(db.autoLure ~= false)
    if ns.lureLeft then
        t.lure:SetText(L["Приманка: "] .. ns.FormatDuration(ns.lureLeft))
    elseif ns.IsPoleEquipped() and db.autoLure == false then
        t.lure:SetText(L["|cff999999Автоприманка выкл.|r"])
    elseif ns.IsPoleEquipped() then
        t.lure:SetText(ns.LureNotNeeded() and L["|cff33ff33Приманка не нужна: шанс 100%|r"] or L["|cffffcc00Приманки нет|r"])
    else
        t.lure:SetText(L["Удочка не надета"])
    end

    -- сессия
    local s = ns.session
    if s then
        local value = ns.SessionGoldPerHour()
        local net, netHour, cost = ns.SessionNet(s)
        t.session:SetText((L["Сессия %s: забросов %d, улов %d, мусор %d\nСрывов %d, подсекли рано %d, без улова %d\nЦенность: %s, приманки: %s\nЧистыми: %s, в час: %s"])
            :format(ns.FormatDuration(ns.SessionSeconds(s)) .. (s.runningSince and "" or L[" (пауза)"]), s.casts, s.catches, s.junk,
                    s.escapes, s.early or 0, s.missed or 0, ns.Money(value), ns.Money(cost), ns.Money(net), ns.Money(netHour)))
    else
        t.session:SetText(L["Сессия начнётся, когда включится режим рыбалки"])
    end

    local header, _, short = ns.TimeAdvice()
    t.now:SetText(L["Сейчас: "] .. short)
    t.goal:SetText(ns.GoalShort() or L["Цели: нет (кнопка \"Цели\")"])
    t.derby:SetText(ns.DerbyText())
    t.camp:SetText(ns.CampText())

    -- косяки
    local lines = {}
    local ok, missing = pcall(ns.FindFishMissing)
    if ok and missing then table.insert(lines, L["|cffffcc00Включите \"Поиск рыбы\" на миникарте|r"]) end
    local pools = ns.RecentPools(mapID, 3)
    if #pools == 0 then
        table.insert(lines, L["Косяки: наведите курсор на косяк - аддон запомнит место"])
    else
        table.insert(lines, L["Косяки (откуда вы их видели):"])
        for _, p in ipairs(pools) do
            table.insert(lines, (L["  %s (%.1f, %.1f) - %s назад"])
                :format(ns.Truncate(p.name, 22), p.x * 100, p.y * 100, ns.FormatDuration(time() - p.t)))
        end
    end
    t.pools:SetText(table.concat(lines, "\n"))

    -- цены
    if ns.HasAuctionator and ns.HasAuctionator() then
        -- цены из Auctionator: своя кнопка опроса не нужна
        t.pricesBtn:SetText("Auctionator")
        t.pricesBtn:Disable()
    else
        local left = ns.ScanProgress()
        t.pricesBtn:SetText(left and (L["Цены: ещё "] .. left) or L["Цены (аук)"])
        if ns.ahOpen then t.pricesBtn:Enable() else t.pricesBtn:Disable() end
    end
    if panel:IsShown() then ns.LayoutPanel() end
    UpdateMini()
end

function ns.SetPanelShown(shown)
    if not panel then return false end
    if InCombatLockdown() then
        ns.Print(L["в бою панель показать или скрыть нельзя."])
        return false
    end
    if fadedByMode then fadedByMode = false; panel:SetAlpha(1) end
    if shown then panel:Show() else panel:Hide() end
    db.showPanel = shown and true or false
    hiddenByMode = false
    if mini then mini:Hide() end
    return true
end

function ns.TogglePanel()
    if not panel then return end
    if InCombatLockdown() then
        ns.Print(L["в бою панель показать или скрыть нельзя."])
        return
    end
    if fadedByMode then
        -- была прозрачной на время рыбалки - "показать" значит вернуть видимость
        fadedByMode = false
        panel:SetAlpha(1)
        panel:Show()
    elseif panel:IsShown() then panel:Hide() else panel:Show() end
    db.showPanel = panel:IsShown()
    -- открыли сами во время рыбалки - маленькое окно больше не нужно
    hiddenByMode = false
    if mini then mini:Hide() end
end

---------------------------------------------------------------------------
-- Окно статистики
---------------------------------------------------------------------------

local function ItemLabel(id)
    return ns.ItemLink(id)
end

local function SortedItems(items, limit)
    local list = {}
    for id, count in pairs(items) do table.insert(list, { id = id, count = count }) end
    table.sort(list, function(a, b) return a.count > b.count end)
    local res = {}
    for i = 1, math.min(limit, #list) do res[i] = list[i] end
    return res
end

local GREY = { 0.6, 0.6, 0.6 }

local function RenderStats(flow)
    flow:Reset(-40)
    if ns.CatchTimeText then flow:Text(ns.CatchTimeText(), { color = GREY, after = 6 }) end

    local s = ns.session
    if s and s.catches > 0 then
        local value, perHour = ns.SessionGoldPerHour()
        flow:BeginBox()
        flow:Text((L["|cff33ccffТекущая сессия|r (%s): улов %d, %s, в час %s"])
            :format(ns.FormatDuration(ns.SessionSeconds(s)), s.catches, ns.Money(value), ns.Money(perHour)), { indent = 4 })
        flow:EndBox(0.2, 0.6, 1, 0.12)
    end

    local zones = {}
    for _, z in pairs(db.catches) do
        if z.catches > 0 or z.casts > 0 then table.insert(zones, z) end
    end
    table.sort(zones, function(a, b) return a.catches > b.catches end)

    if #zones == 0 then
        flow:Text(L["Пока пусто: порыбачьте, и здесь появится статистика по зонам."], { color = GREY })
        return
    end

    local grand = 0
    for zi = 1, math.min(5, #zones) do
        local z = zones[zi]
        local value = ns.ItemsValue(z.items)
        grand = grand + value
        flow:Header((L["|cffffd100%s|r - забросов %d, улов %d, срывов %s, мусор %s, ценность %s"])
            :format(z.name or "?", z.casts, z.catches, Pct(z.escapes, z.casts), Pct(z.junk, z.catches),
                    ns.Money(value)))
        for _, it in ipairs(SortedItems(z.items, 5)) do
            local price, source = ns.PriceOf(it.id)
            flow:Columns({
                { ItemLabel(it.id), 230 },
                { "x" .. it.count, 40, "RIGHT" },
                { source and (ns.Money(price) .. " |cff999999(" .. source .. ")|r") or "", 120, "RIGHT" },
            }, { indent = 8, after = 2 })
            local advice = ns.CookAdvice(it.id)
            if advice then flow:Text(advice, { indent = 20, color = GREY, after = 3 }) end
        end
    end
    flow:Divider()
    flow:Text(L["Всего в топ-зонах: "] .. ns.Money(grand), { font = "GameFontNormal", after = 4 })
    flow:Text(L["|cff888888Цены \"аукцион\" - после кнопки \"Цены\" у аукциониста, иначе цена торговца.|r"])
end

local function CreateStats()
    statsFrame = CreateWindow("FishMateStatsFrame", 440, 520, L["FishMate - статистика улова"])
    statsFrame:SetPoint("CENTER")
    statsFrame:SetWidth(460)
    local flow = ns.NewFlow(statsFrame, 20, 420)
    statsFrame.flow = flow
    statsFrame.text = { GetText = function() return flow:PlainText() end }
    local b1 = Button(statsFrame, L["Поделиться (эмоция)"], 20, -486, 160, function() ns.ShareZone("emote") end)
    local b2 = Button(statsFrame, L["В гильдию"], 184, -486, 100, function() ns.ShareZone("guild") end)
    local b3 = Button(statsFrame, L["Сказать"], 288, -486, 100, function() ns.ShareZone("say") end)
    statsFrame:SetScript("OnShow", function(self)
        RenderStats(flow)
        local h = math.max(200, -flow.y + 50)
        self:SetHeight(h)
        for b, x in pairs({ [b1] = 20, [b2] = 184, [b3] = 288 }) do
            b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", x, 14)
        end
    end)

    -- ссылки на рыбу и блюда: наведение - подсказка, Shift+клик - в чат
    if statsFrame.SetHyperlinksEnabled then statsFrame:SetHyperlinksEnabled(true) end
    statsFrame:SetScript("OnHyperlinkEnter", function(self, link)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
        GameTooltip:Show()
    end)
    statsFrame:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    statsFrame:SetScript("OnHyperlinkClick", function(_, link, text, button)
        if HandleModifiedItemClick and HandleModifiedItemClick(text) then return end
        if SetItemRef then pcall(SetItemRef, link, text, button) end
    end)
end

function ns.ToggleStats()
    if not statsFrame then CreateStats() end
    if statsFrame:IsShown() then
        statsFrame:Hide()
    else
        statsFrame:Show()
    end
end

---------------------------------------------------------------------------
-- Запуск
---------------------------------------------------------------------------

ns.OnInit(function()
    db, char = ns.db, ns.char
end)

ns.OnLogin(function()
    CreatePanel()
    ns.UpdateLureButton()
    ns.UpdateCampButtons()
    if db.showPanel then panel:Show() end
end)

ns.OnTick(function() ns.RefreshUI() end)

---------------------------------------------------------------------------
-- Команды
---------------------------------------------------------------------------

local function Toggle(field, label)
    db[field] = not db[field]
    ns.Print(label .. ": " .. (db[field] and L["вкл"] or L["выкл"]))
    if ns.modeOn and not InCombatLockdown() then ns.ApplyBindings() end
    ns.RefreshUI()
end

local HELP = {
    L["/fm - панель, /fm config - окно настроек, /fm mode - режим рыбалки вкл/выкл"],
    L["/fm key F - клавиша заброса и подсечки (латиницей: F, SHIFT-F, BUTTON4); /fm key off - убрать"],
    L["/fm dbl - двойной правый клик, /fm sound - громкий всплеск, /fm interact - подсечка клавишей"],
    L["/fm auto - авто-режим при забросе, /fm idle 5 - выключать авто-режим через N мин простоя"],
    L["/fm pole - выбрать удочку (оружие запоминается само)"],
    L["/fm prices - цены улова (у аукциониста), /fm stats - статистика, /fm reset - новая сессия"],
    L["/fm camp add/del/list - объекты лагеря, /fm way - косяки зоны в TomTom"],
    L["/fm chat - улов в чат со ссылками, /fm derby - оповещения о турнире, /fm loot - автосбор"],
    L["/fm lure - автоприманка вкл/выкл (галка есть и на панели)"],
    L["/fm castmode macro/spell - способ заброса, если клавиша не забрасывает"],
    L["/fm meter - шкала заброса (вкл/выкл), /fm meter reset - очистить окно поклёвки"],
    L["/fm emote off/rare/all - сообщать об улове эмоцией игрокам рядом"],
    L["/fm share [say/guild/party/номер канала] - сводка \"что ловится тут\" (по умолчанию эмоцией)"],
    L["/fm here - что тут ловится (есть и клавиша), /fm zones - куда идти качать навык"],
    L["/fm cook - повар, /fm collection - коллекция и достижения, /fm sell - продать серый улов"],
    L["/fm now - что ловится в это время, /fm net - обмен с другими FishMate"],
    L["/fm goal [ссылка] 20, /fm goal catches 100 / gold 2 / time 60 / clear - цели; /fm goals - окно"],
    L["/fm history - история, /fm export - экспорт в текст, /fm guide - гид 1-300, /fm eta - прогноз навыка"],
    L["/fm route - маршрут по косякам зоны (TomTom), /fm route stop - сбросить"],
    L["/fm zen - режим дзен, /fm alarm - тревога у воды (вкл/выкл), /fm zones money - выгодные зоны"],
    L["/fm pad - назначить кнопку контроллера (нажмите её), /fm pad off - убрать"],
    L["/fm nav - управлять панелью FishMate с контроллера (крестовина, A, B)"],
    L["/fm padsetup - мастер настройки контроллера, /fm padcombo - сочетание кнопок, открывающее FishMate"],
    L["/fm padexit - кнопка контроллера \"выйти из рыбалки\" (нажмите её; off - убрать)"],
    L["/fm minimap - кнопка у миникарты, /fm map - метки на карте мира, /fm map restore - вернуть скрытые"],
    L["/fm ach - окно достижений"],
    L["/fm gear - снаряжение для рыбалки"],
    L["/fm achtest - показать окно достижения (record - рекорда, rate - просьбы об оценке)"],
    L["/fm wipe yes - стереть всю статистику, /fm debug - журнал"],
}

SLASH_FISHMATE1 = "/fm"
SLASH_FISHMATE2 = "/fishmate"
SlashCmdList.FISHMATE = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    rest = rest or ""

    if cmd == "" then
        ns.TogglePanel()
    elseif cmd == "mode" then
        ns.ToggleMode()
    elseif cmd == "alarmtest" then
        ns.AlarmTest()
    elseif cmd == "gear" then
        ns.ToggleGear()
    elseif cmd == "achtest" then
        ns.ToastTest(rest:lower())
    elseif cmd == "padtest" then
        ns.PadTest()
    elseif cmd == "padcombo" then
        if rest == "" then
            ns.Print(L["сочетание для FishMate: "] .. (db.padCombo ~= "" and ns.PadComboText() or L["выкл"])
                .. L[". Сменить: /fm padcombo PADLSHOULDER+PADRSHOULDER+PADDDOWN, выключить: /fm padcombo off"])
        elseif rest:lower() == "off" then
            db.padCombo = ""
            ns.Print(L["сочетание выключено."])
        else
            db.padCombo = rest:upper():gsub("%s", "")
            ns.Print(L["сочетание для FishMate: "] .. ns.PadComboText())
        end
    elseif cmd == "padsetup" then
        ns.TogglePadSetup()
    elseif cmd == "nav" then
        ns.NavMenu()
    elseif cmd == "padexit" then
        if rest:lower() == "off" then
            ns.ClearPad("padExitKey")
            ns.Print(L["кнопка убрана."])
        elseif rest ~= "" then
            ns.AssignPad("padExitKey", rest:upper())
        else
            ns.CapturePadButton(nil, "padExitKey")
        end
    elseif cmd == "pad" then
        if InCombatLockdown() then
            ns.Print(L["в бою менять клавишу нельзя."])
            return
        end
        if rest == "" then
            ns.Print(L["кнопка контроллера: "] .. (db.padKey and ns.KeyName(db.padKey) or L["не назначена"])
                .. L[". Назначить: /fm pad и нажмите кнопку на контроллере, или /fm pad PAD1. Убрать: /fm pad off"])
            ns.CapturePadButton()
            return
        end
        if rest:lower() == "off" then
            ns.ClearPad("padKey")
            ns.Print(L["кнопка контроллера убрана."])
        else
            ns.AssignPad("padKey", rest:upper())
        end
        ns.RefreshUI()
    elseif cmd == "key" then
        if InCombatLockdown() then
            ns.Print(L["в бою менять клавишу нельзя."])
            return
        end
        if rest == "" then
            ns.Print(L["клавиша: "] .. (db.key or L["не назначена"]) .. L[". Пример: /fm key F"])
            return
        end
        if rest:lower() == "off" then
            db.key = nil
            ns.Print(L["клавиша убрана."])
        else
            db.key = rest:upper()
            ns.Print(L["клавиша заброса и подсечки: "] .. db.key .. L[" (работает в режиме рыбалки)."])
        end
        ns.ApplyBindings()
        ns.RefreshUI()
    elseif cmd == "dbl" then
        Toggle("doubleClick", L["двойной правый клик"])
    elseif cmd == "sound" then
        Toggle("loudSound", L["громкий всплеск (со следующего включения режима)"])
    elseif cmd == "interact" then
        Toggle("softInteract", L["подсечка клавишей"])
    elseif cmd == "auto" then
        Toggle("autoMode", L["авто-режим"])
    elseif cmd == "derby" then
        Toggle("derbyAlert", L["оповещения о турнире"])
    elseif cmd == "chat" then
        Toggle("chatCatch", L["улов в чат"])
    elseif cmd == "config" or cmd == "settings" or cmd == "options" or cmd == "o" then
        ns.ToggleSettings()
    elseif cmd == "meter" then
        ns.ToggleMeter(rest:lower())
    elseif cmd == "emote" then
        ns.EmoteCommand(rest)
    elseif cmd == "share" then
        ns.ShareZone(rest)
    elseif cmd == "lure" then
        ns.SetAutoLure(db.autoLure == false)
    elseif cmd == "loot" then
        Toggle("autoLoot", L["автосбор добычи (со следующего включения режима)"])
    elseif cmd == "castmode" then
        if InCombatLockdown() then
            ns.Print(L["в бою менять способ заброса нельзя."])
            return
        end
        local mode = rest:lower()
        if mode ~= "macro" and mode ~= "spell" then
            ns.Print(L["способ заброса: "] .. db.castMode .. L[". Варианты: /fm castmode macro (по умолчанию) или /fm castmode spell - если клавиша не забрасывает."])
            return
        end
        db.castMode = mode
        ns.RefreshCastSetup()
        ns.Print(L["способ заброса: "] .. mode .. ".")
    elseif cmd == "debug" then
        Toggle("debug", L["журнал диагностики"])
    elseif cmd == "idle" then
        local n = tonumber(rest)
        if n and n >= 1 then
            db.idleMinutes = n
            ns.Print((L["авто-режим выключится через %d мин простоя."]):format(n))
        else
            ns.Print(L["пример: /fm idle 5"])
        end
    elseif cmd == "gear" or cmd == "pole" then
        ns.EquipFishing(true)
    elseif cmd == "prices" then
        ns.ScanPrices()
    elseif cmd == "stats" then
        ns.ToggleStats()
    elseif cmd == "reset" then
        ns.StartSession()
        ns.Print(L["новая сессия."])
    elseif cmd == "camp" then
        ns.CampCommand(rest)
    elseif cmd == "way" then
        local mapID = ns.CurrentMap()
        local pools = ns.RecentPools(mapID, 5)
        if #pools == 0 then
            ns.Print(L["в этой зоне косяков ещё не записано."])
        elseif not (TomTom and TomTom.AddWaypoint) then
            ns.Print(L["для меток на карте нужен аддон TomTom. Координаты есть на панели."])
        else
            for _, p in ipairs(pools) do ns.AddWaypoint(mapID, p) end
            ns.Print((L["добавлено меток TomTom: %d."]):format(#pools))
        end
    elseif cmd == "goal" or cmd == "goals" then
        ns.GoalCommand(rest)
    elseif cmd == "history" then
        ns.ToggleHistory()
    elseif cmd == "guide" then
        ns.ToggleGuide()
    elseif cmd == "zen" then
        ns.ToggleZen()
    elseif cmd == "alarm" then
        ns.AlarmCommand(rest)
    elseif cmd == "route" then
        ns.RouteCommand(rest)
    elseif cmd == "export" then
        ns.ToggleExport()
    elseif cmd == "eta" then
        ns.Print(ns.SkillETAText() or L["навык на максимуме ступени."])
    elseif cmd == "here" then
        ns.ToggleWhatHere()
    elseif cmd == "zones" or cmd == "where" then
        ns.ToggleZones(rest == "money" and "money" or nil)
    elseif cmd == "cook" then
        ns.ToggleCook()
    elseif cmd == "ach" or cmd == "achievements" then
        ns.ToggleAchievements()
    elseif cmd == "collection" or cmd == "gallery" then
        ns.ToggleCollection()
    elseif cmd == "sell" then
        ns.SellJunk(true)
    elseif cmd == "now" then
        local header, lines = ns.TimeAdvice()
        ns.Print(header)
        for _, l in ipairs(lines) do ns.Print("  " .. l) end
    elseif cmd == "net" then
        ns.Print(ns.NetStatusText())
    elseif cmd == "minimap" then
        db.showMinimap = not db.showMinimap
        ns.UpdateMinimapButton()
        ns.Print(L["кнопка у миникарты: "] .. (db.showMinimap and L["вкл"] or L["выкл"]))
    elseif cmd == "map" then
        if rest == "restore" then
            ns.RestoreMapLabels()
        else
            db.showMapLabels = not db.showMapLabels
            ns.RefreshMapLabels()
            ns.UpdateMapButton()
            ns.Print(L["метки на карте мира: "] .. (db.showMapLabels and L["вкл"] or L["выкл"]))
        end
    elseif cmd == "wipe" then
        if rest == "yes" then
            wipe(db.catches)
            wipe(db.skillUps)
            wipe(db.pools)
            ns.StartSession()
            ns.Print(L["вся статистика стёрта."])
        else
            ns.Print(L["это сотрёт всю статистику улова и косяков. Для подтверждения: /fm wipe yes"])
        end
    else
        for _, line in ipairs(HELP) do ns.Print(line) end
    end
end
