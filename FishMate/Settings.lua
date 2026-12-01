-- FishMate: окно настроек.
-- Как настройки игры: слева поиск и разделы, справа настройки раздела, сгруппированные
-- по смыслу. У каждой настройки подсказка (наведите курсор на строку).
-- Открывается: /fm config, кнопка "Настройки" на панели, Esc - Настройки - Модификации.
-- Элементы сделаны вручную (флажки, переключатели, кнопки +/-), без шаблонов
-- выпадающих списков и ползунков: их набор отличается между версиями клиента.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local db, char
local win
local controls = {}   -- у каждого элемента есть Refresh()

local WIDTH, HEIGHT = 700, 560
local SIDE_W = 170                 -- ширина левой колонки
local CX = SIDE_W + 24             -- начало правой части
local CW = WIDTH - CX - 20         -- её ширина
local ROW = 26
local CTRL_X = 300                 -- где в строке начинаются кнопки +/- и переключатели

---------------------------------------------------------------------------
-- Новые настройки: метка "НОВОЕ", пока вы их не увидели (как в настройках игры).
-- Добавили настройку - впишите её ключ сюда. Метка горит, пока открыто окно,
-- и гаснет при следующем открытии. У раздела и на кнопке "Настройки" панели -
-- значок новых функций, пока в разделе есть что-то новое.
---------------------------------------------------------------------------
local NEW_SETTINGS = {
    lureSound = true, autoLure = true, recipeTooltip = true, lureSkip100 = true, panelWhileFishing = true, gearOnMode = true, gearSuggest = true,
    achToast = true, achSound = true, achShare = true, achGuild = true,
    recordToast = true, shotBadge = true, rateAsk = true,
}
local badges = {}        -- ключ -> { fs, page }
local seenThisTime = {}  -- что показали в это открытие окна

local function Seen()
    db.seenSettings = db.seenSettings or {}
    return db.seenSettings
end

function ns.HasUnseenSettings()
    if not db then return false end
    local seen = Seen()
    for key in pairs(NEW_SETTINGS) do
        if not seen[key] then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Строки: каждая настройка - отдельная рамка шириной во всю правую часть.
-- Так одну и ту же настройку можно показать и в своём разделе, и в поиске.
---------------------------------------------------------------------------

local function Label(parent, x, y, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local function Btn(parent, x, y, w, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- подсказка: заголовок белым, пояснение жёлтым, с переносом
-- Подсказка строки встаёт в одно место - сразу за текстом и кнопками строки,
-- куда бы ни навели курсор: на флажок, на текст или на кнопку.
local function TipX(row)
    local x = 0
    if row.tipLabel then
        local w = row.tipLabel.GetStringWidth and row.tipLabel:GetStringWidth() or 0
        if type(w) ~= "number" then w = 0 end
        local left = row.tipLabelX or 0
        x = left + math.min(w, CW - left - 40) + 16
    end
    return math.max(x, row.tipMin or 0)
end

local function ShowTip(owner, title, tip)
    if not tip or tip == "" then return end
    local row = owner.isSettingRow and owner or owner.settingRow
    if row and GameTooltip.ClearAllPoints then
        GameTooltip:SetOwner(row, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("LEFT", row, "LEFT", TipX(row), 0)
    else
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    end
    GameTooltip:SetText(title or "", 1, 1, 1)
    GameTooltip:AddLine(tip, 1, 0.82, 0, true)
    GameTooltip:Show()
end

local function AttachTip(frame, title, tip)
    if not tip then return end
    local parent = frame.GetParent and frame:GetParent()
    if parent and parent.isSettingRow then frame.settingRow = parent end
    frame:HookScript("OnEnter", function(self) ShowTip(self, title, tip) end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function NewBadge(row, label, key, forSearch)
    if forSearch or not key or not NEW_SETTINGS[key] then return end
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetText(L["НОВОЕ"])
    fs:SetTextColor(0.25, 1, 0.45)
    local w = label.GetStringWidth and label:GetStringWidth() or 0
    if type(w) ~= "number" or w <= 0 then w = 150 end
    fs:SetPoint("LEFT", label, "LEFT", math.min(w, CTRL_X - 60) + 6, 0)
    badges[key] = { fs = fs, page = row.page }
    if Seen()[key] then fs:Hide() end
end

local function NewRow(parent, height)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(CW, height or ROW)
    row:EnableMouse(true)
    row.isSettingRow = true
    return row
end

-- Флажок
local function BuildCheck(row, item, forSearch)
    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", -4, 1)
    cb.settingKey = item.key
    local label = Label(row, 20, -3, item.label)
    label:SetWidth(CW - 30)
    if label.SetWordWrap then label:SetWordWrap(false) end
    NewBadge(row, label, item.key, forSearch)
    row.tipLabel, row.tipLabelX = label, 20
    -- щелчок по тексту - как по флажку
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and (not self.IsMouseOver or self:IsMouseOver()) then cb:Click() end
    end)
    row:HookScript("OnEnter", function() if cb.LockHighlight then cb:LockHighlight() end end)
    row:HookScript("OnLeave", function() if cb.UnlockHighlight then cb:UnlockHighlight() end end)
    cb:SetScript("OnClick", function(self)
        db[item.key] = self:GetChecked() and true or false
        -- onChange может вернуть false: изменение не применилось (например, в бою)
        if item.onChange and item.onChange(db[item.key]) == false then
            db[item.key] = not db[item.key]
            self:SetChecked(db[item.key])
        end
    end)
    AttachTip(cb, item.label, item.tip)
    cb.Refresh = function() cb:SetChecked(db[item.key] and true or false) end
    table.insert(controls, cb)
end

-- Число с кнопками "-" и "+"
local function BuildStepper(row, item, forSearch)
    local label = Label(row, 0, -4, item.label)
    label:SetWidth(CTRL_X - 8)
    if label.SetWordWrap then label:SetWordWrap(false) end
    NewBadge(row, label, item.key, forSearch)
    row.tipLabel, row.tipMin = label, CTRL_X + 128
    local value = Label(row, CTRL_X + 24, -4, "", "GameFontHighlight")
    value:SetWidth(70)
    value:SetJustifyH("CENTER")
    local function Show() value:SetText((db[item.key] or item.min) .. " " .. item.unit) end
    local function Set(v)
        v = math.max(item.min, math.min(item.max, v))
        db[item.key] = v
        Show()
        if item.onChange then item.onChange(v) end
    end
    local minus = Btn(row, CTRL_X, 0, 22, "-", function() Set((db[item.key] or item.min) - item.step) end)
    local plus = Btn(row, CTRL_X + 96, 0, 22, "+", function() Set((db[item.key] or item.min) + item.step) end)
    AttachTip(minus, item.label, item.tip)
    AttachTip(plus, item.label, item.tip)
    table.insert(controls, { Refresh = Show })
end

-- Переключатель по кругу между вариантами { {value, "подпись"}, ... }
-- canChange() может запретить смену (false); onChange(value) вызывается после сохранения
local function BuildCycle(row, item, forSearch)
    local label = Label(row, 0, -4, item.label)
    label:SetWidth(CTRL_X - 8)
    if label.SetWordWrap then label:SetWordWrap(false) end
    NewBadge(row, label, item.key, forSearch)
    row.tipLabel, row.tipMin = label, CTRL_X + (item.width or 160) + 10
    local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(item.width or 160, 20)
    b:SetPoint("TOPLEFT", CTRL_X, 0)
    local function Index()
        for i, o in ipairs(item.options) do if o[1] == db[item.key] then return i end end
        return 1
    end
    b.Refresh = function() b:SetText(item.options[Index()][2]) end
    b:SetScript("OnClick", function()
        local nextOption = item.options[Index() % #item.options + 1]
        if item.canChange and item.canChange() == false then return end
        db[item.key] = nextOption[1]
        b.Refresh()
        if item.onChange then item.onChange(nextOption[1]) end
    end)
    AttachTip(b, item.label, item.tip)
    table.insert(controls, b)
end

-- Подтверждение опасных действий: второй клик в течение 4 секунд
local function ConfirmButton(parent, x, y, w, text, action)
    local b
    b = Btn(parent, x, y, w, text, function()
        if b.armed then
            b.armed = false
            b:SetText(text)
            action()
        else
            b.armed = true
            b:SetText(L["Точно? Ещё раз"])
            C_Timer.After(4, function()
                if b.armed then b.armed = false; b:SetText(text) end
            end)
        end
    end)
    return b
end

-- Ряд кнопок: { {текст, ширина, функция, confirm = true}, ... }
local function BuildButtons(row, item)
    local x = 0
    for _, def in ipairs(item.buttons) do
        local b = def.confirm and ConfirmButton(row, x, 0, def[2], def[1], def[3]) or Btn(row, x, 0, def[2], def[1], def[3])
        AttachTip(b, def[1], def.tip or item.tip)
        x = x + def[2] + 6
    end
    row.tipMin = x + 4
end

---------------------------------------------------------------------------
-- Клавиша заброса
---------------------------------------------------------------------------

local function RefreshAll()
    for _, c in ipairs(controls) do c.Refresh() end
end
ns.RefreshSettingsControls = RefreshAll

local function SetKey(key)
    if InCombatLockdown() then
        ns.Print(L["в бою менять клавишу нельзя."])
        return
    end
    db.key = key
    ns.ApplyBindings()
    if ns.RefreshUI then ns.RefreshUI() end
    RefreshAll()
end

---------------------------------------------------------------------------
-- Особые строки
---------------------------------------------------------------------------

local function BuildKeyRow(row, item)
    local label = Label(row, 0, -4, "")
    row.tipMin = CTRL_X + 154
    local function Refresh()
        label:SetText(L["Клавиша заброса: |cffffd100"] .. (db.key or L["не назначена"]) .. "|r")
    end
    table.insert(controls, { Refresh = Refresh })
    local b = Btn(row, CTRL_X, 0, 110, L["Назначить"], function(button)
        ns.StartCastKeyCapture(button, function(combo)
            SetKey(combo)
            ns.Print(L["клавиша заброса и подсечки: "] .. combo)
        end)
    end)
    local x = Btn(row, CTRL_X + 114, 0, 30, "X", function() SetKey(nil) end)
    AttachTip(b, item.label, item.tip)
    AttachTip(x, L["Убрать"], item.tip)
end

-- кнопки контроллера: рыбалка и выход (только в режиме рыбалки)
local function BuildPadRow(row, item)
    local label = Label(row, 0, -4, "")
    row.tipMin = CTRL_X + 120
    local function Refresh()
        local key = db[item.field]
        label:SetText(item.title .. "|cffffd100" .. (key and ns.KeyName(key) or L["не назначена"]) .. "|r")
    end
    table.insert(controls, { Refresh = Refresh })
    local btn
    btn = Btn(row, CTRL_X, 0, 110, L["Назначить"], function()
        btn:SetText(L["Нажмите..."])
        if not ns.CapturePadButton(function() btn:SetText(L["Назначить"]); RefreshAll() end, item.field) then
            btn:SetText(L["Назначить"])
        end
    end)
    AttachTip(btn, item.label, item.tip)
end

local function BuildPadNote(row)
    local note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 0, -2)
    note:SetWidth(CW - 10)
    note:SetJustifyH("LEFT")
    table.insert(controls, { Refresh = function()
        if ns.PadComboText then
            note:SetText((L["FishMate открывается сочетанием %s. Там \"Рыбалка: ВЫКЛ\" - начать рыбалку."]):format(ns.PadComboText()))
        end
    end })
end

local campBuilt = false
local function BuildCamp(row, item)
    Label(row, 0, -2, L["Объекты и баффы лагеря (через запятую):"])
    local camp = CreateFrame("EditBox", (not campBuilt) and "FishMateSettingsCamp" or nil, row, "InputBoxTemplate")
    campBuilt = true
    camp:SetSize(CW - 20, 20)
    camp:SetPoint("TOPLEFT", 6, -18)
    camp:SetAutoFocus(false)
    local function SaveCamp(self)
        local list = {}
        for name in (self:GetText() or ""):gmatch("[^,]+") do
            name = strtrim(name)
            if name ~= "" then table.insert(list, name) end
        end
        db.campNames = list
        self:ClearFocus()
        if ns.UpdateCampButtons then ns.UpdateCampButtons() end
    end
    camp:SetScript("OnEnterPressed", SaveCamp)
    camp:SetScript("OnEditFocusLost", SaveCamp)
    camp:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    AttachTip(camp, item.label, item.tip)
    table.insert(controls, { Refresh = function() camp:SetText(table.concat(db.campNames or {}, ", ")) end })
end

local function BuildNetStatus(row)
    local text = Label(row, 0, -2, "", "GameFontDisableSmall")
    text:SetWidth(CW - 10)
    table.insert(controls, { Refresh = function() text:SetText(ns.NetStatusText()) end })
end

---------------------------------------------------------------------------
-- Что где лежит. Порядок разделов - от главного к редкому.
---------------------------------------------------------------------------

local function ReapplyGame() ns.ReapplyGameSettings() end
local function Rebind() if not InCombatLockdown() then ns.ApplyBindings() end end
local function NoCombatCast()
    if InCombatLockdown() then ns.Print(L["в бою менять способ заброса нельзя."]); return false end
end

local CATEGORIES -- заполняется при открытии окна: нужны переводы и функции аддона

local function Categories()
    if CATEGORIES then return CATEGORIES end
    CATEGORIES = {
        { name = L["Заброс и клавиши"], sections = {
            { name = L["Клавиша"], items = {
                { t = "key", label = L["Клавиша заброса"],
                  tip = L["Одна клавиша и забрасывает, и подсекает. Работает только в режиме рыбалки, вне его клавиша делает то же, что обычно. X - убрать."] },
                { t = "check", key = "doubleClick", label = L["Двойной правый клик: заброс и подсечка"], onChange = Rebind,
                  tip = L["В режиме рыбалки дважды быстро щёлкните правой кнопкой мыши по миру (по воде, не по окнам): удочка закинется. Когда поплавок дёрнется - снова двойной правый клик, чтобы подсечь."] },
                { t = "check", key = "softInteract", label = L["Подсекать той же клавишей"],
                  onChange = function() ns.ReapplyGameSettings(); Rebind() end,
                  tip = L["Пока удочка заброшена, клавиша срабатывает как \"взаимодействие\" и цепляет ваш поплавок. Над поплавком появляется значок."] },
                { t = "cycle", key = "castMode", label = L["Способ заброса"], width = 160,
                  options = { { "macro", L["Макрос"] }, { "spell", L["Заклинание"] } },
                  onChange = function() ns.RefreshCastSetup() end, canChange = NoCombatCast,
                  tip = L["|cffffd100Макрос|r (обычно лучше): перед забросом клавиша снимает цель и закрывает окна торговца и диалогов, а с настройкой \"Одна клавиша\" ниже сама наденет удочку и поставит приманку.\n\n|cffffd100Заклинание|r: клавиша просто применяет \"Рыбную ловлю\", без подготовки. Выберите, если с макросом заброс не срабатывает или мешает другой аддон."] },
            } },
            { name = L["Перед забросом"], items = {
                { t = "check", key = "oneKeyPrep", label = L["Одна клавиша: удочка, приманка, заброс"], onChange = function() ns.RefreshCastMacro() end,
                  tip = L["Каждое нажатие делает один шаг: надевает удочку, накладывает лучшую приманку (если её нет), потом забрасывает."] },
                { t = "check", key = "closeNpc", label = L["Закрывать торговца и диалог при забросе"],
                  tip = L["Открытое окно торговца или разговора с NPC мешает забросу. Аддон закроет его сам."] },
                { t = "buttons", label = L["Снаряжение для рыбалки"], buttons = { { L["Снаряжение для рыбалки"], 200, function() ns.ToggleGear() end } },
                  tip = L["Удочка, шляпа, сапоги и прочее: что надевать на время рыбалки. Аддон подскажет лучшие вещи."] },
            } },
            { name = L["Защита от ошибок"], items = {
                { t = "step", key = "pressLockMs", label = L["Защита от двойного нажатия"], min = 0, max = 1000, step = 50, unit = L["мс"],
                  tip = L["Сколько после заброса клавиша ничего не делает: случайное второе нажатие не сорвёт заброс. 0 - выключено."] },
                { t = "step", key = "recastRemind", label = L["Напомнить о забросе через"], min = 0, max = 60, step = 5, unit = L["сек"],
                  tip = L["Если вы в режиме рыбалки, а удочка не заброшена дольше этого времени - тихое напоминание. 0 - выключено."] },
            } },
        } },
        { name = L["Режим рыбалки"], sections = {
            { name = L["Включение и выключение"], items = {
                { t = "check", key = "autoMode", label = L["Включать режим при первом забросе"],
                  tip = L["Забросили удочку сами (не клавишей FishMate) - режим рыбалки включится."] },
                { t = "step", key = "idleMinutes", label = L["Выключать авто-режим через"], min = 1, max = 30, step = 1, unit = L["мин"],
                  tip = L["Режим, включённый сам по себе, выключится, если столько минут не было заброса."] },
                { t = "check", key = "newSessionOnStart", label = L["Новая сессия при включении режима"],
                  tip = L["Счётчики улова и времени на панели начнутся с нуля при каждом включении режима."] },
            } },
            { name = L["Снаряжение"], items = {
                { t = "check", key = "gearOnMode", label = L["Надевать снаряжение для рыбалки"],
                  tip = L["При включении режима рыбалки - вещи из окна \"Снаряжение для рыбалки\", после - обычные. Удочка надевается в любом случае."] },
                { t = "check", key = "gearSuggest", label = L["Подсказывать вещи лучше"],
                  tip = L["Если в сумках появилась вещь с бонусом к рыбной ловле больше, чем в наборе, - одна строка в чате."] },
                { t = "check", key = "combatSwap", label = L["При нападении надевать оружие"], onChange = function() ns.RefreshCastMacro() end,
                  tip = L["При нападении аддон сразу надевает оружие, которое было до удочки (на всякий случай то же делает клавиша рыбалки). После боя удочка вернётся сама."] },
                { t = "buttons", label = L["Снаряжение для рыбалки"], buttons = { { L["Снаряжение для рыбалки"], 200, function() ns.ToggleGear() end } },
                  tip = L["Удочка, шляпа, сапоги и прочее: что надевать на время рыбалки. Аддон подскажет лучшие вещи."] },
            } },
            { name = L["Приманка"], items = {
                { t = "check", key = "autoLure", label = L["Ставить приманку автоматически"],
                  onChange = function() ns.SetAutoLure(db.autoLure) end,
                  tip = L["Клавиша рыбалки сама ставит приманку перед забросом. Выключите, чтобы рыбачить без приманок и не тратить их: клавиша будет только надевать удочку и забрасывать, напоминания о приманке замолчат. Кнопка \"Приманка\" на панели работает всегда. Такая же галка есть на панели, в строке приманки."] },
                { t = "check", key = "lureSkip100", label = L["Не ставить приманку при шансе 100%"],
                  onChange = function() ns.RefreshCastMacro(); if ns.RefreshUI then ns.RefreshUI() end end,
                  tip = L["Если навыка с удочкой и вещами хватает, чтобы рыба в этой зоне не срывалась, приманка ничего не добавляет: клавиша её пропускает, напоминания о приманке молчат. Сорвётся рыба - аддон снова начнёт ставить приманку в этой зоне. Где данных о зоне нет, приманка ставится как раньше. Кнопка \"Приманка\" на панели работает всегда."] },
                { t = "step", key = "lureWarn", label = L["Напомнить о приманке за"], min = 10, max = 120, step = 10, unit = L["сек"],
                  tip = L["Надпись на экране незадолго до конца приманки и когда она закончилась."] },
                { t = "check", key = "lureSound", label = L["Звук напоминания о приманке"],
                  tip = L["Без звука останутся надпись на экране и строка в чате."] },
            } },
            { name = L["Добыча и сумки"], items = {
                { t = "check", key = "autoLoot", label = L["Автосбор добычи во время рыбалки"], onChange = ReapplyGame,
                  tip = L["Улов сразу попадает в сумки, без окна добычи. После рыбалки настройка игры вернётся."] },
                { t = "check", key = "autoSellJunk", label = L["Продавать серый улов у торговца"],
                  tip = L["Только серые предметы, которые вы когда-либо выловили."] },
                { t = "step", key = "bagWarn", label = L["Предупредить, если в сумках"], min = 0, max = 10, step = 1, unit = L["яч"],
                  tip = L["Предупреждение, когда свободных ячеек осталось столько или меньше. 0 - выключено."] },
            } },
        } },
        { name = L["Звук"], sections = {
            { name = L["Громкий всплеск"], items = {
                { t = "check", key = "loudSound", label = L["Громкий всплеск"], onChange = ReapplyGame,
                  tip = L["Звуковые эффекты на 100%, чтобы всплеск было хорошо слышно. Что делать с музыкой, фоном и голосами - ниже. После рыбалки всё вернётся."] },
                { t = "cycle", key = "loudMusic", label = L["Музыка во время рыбалки"], width = 160,
                  options = { { "quiet", L["Тише"] }, { "off", L["Выключить"] }, { "keep", L["Как есть"] } },
                  onChange = ReapplyGame,
                  tip = L["Тише - 30% от вашей громкости. Всплеск громкий в любом случае."] },
                { t = "check", key = "loudMuteAmbience", label = L["Глушить фоновые звуки"], onChange = ReapplyGame,
                  tip = L["Ветер, вода, птицы и звуки питомцев - на время рыбалки."] },
                { t = "check", key = "loudMuteDialog", label = L["Глушить голоса"], onChange = ReapplyGame,
                  tip = L["Реплики NPC - на время рыбалки."] },
            } },
            { name = L["Сигналы"], items = {
                { t = "check", key = "eventSounds", label = L["Звуки улова, срыва и целей"],
                  tip = L["Короткие звуки: улов, рыба сорвалась, новая рыба в коллекции, цель выполнена."] },
            } },
        } },
        { name = L["Экран"], sections = {
            { name = L["Окна FishMate"], items = {
                { t = "check", key = "showPanel", label = L["Панель FishMate"], onChange = function(v) return ns.SetPanelShown(v) end,
                  tip = L["Главная панель: режим рыбалки, навык, приманка, сессия. В бою спрятать нельзя."] },
                { t = "cycle", key = "panelWhileFishing", label = L["Панель во время рыбалки"], width = 160,
                  options = { { "show", L["Не прятать"] }, { "mini", L["Только статистика"] }, { "hide", L["Скрывать"] } },
                  onChange = function() if ns.ApplyPanelForMode then ns.ApplyPanelForMode() end end,
                  tip = L["Что делать с панелью, пока включён режим рыбалки. |cffffd100Только статистика|r - маленькое окно: поплавок, улов, ценность, навык и приманка (правый щелчок - вся панель). После рыбалки панель вернётся."] },
                { t = "check", key = "showMeter", label = L["Шкала заброса и окно поклёвки"], onChange = function() ns.ApplyMeterSetting() end,
                  tip = L["Полоска времени заброса и окошко, где видно поплавок. Окно можно двигать."] },
                { t = "check", key = "catchRecap", label = L["Иконки улова на экране"],
                  tip = L["Пойманная рыба на пару секунд появляется значком в центре экрана."] },
            } },
            { name = L["На время рыбалки"], items = {
                { t = "check", key = "hideNames", label = L["Прятать имена и таблички"], onChange = ReapplyGame,
                  tip = L["На время рыбалки, чтобы не мешали видеть поплавок. После рыбалки вернутся."] },
                { t = "check", key = "hideUI", label = L["Прятать панели интерфейса"], onChange = function() ns.ApplyHideUISetting() end,
                  tip = L["Панели команд, задания и баффы становятся прозрачными. В бою сразу возвращаются."] },
            } },
            { name = L["Режим дзен"], items = {
                { t = "check", key = "zenCamera", label = L["Приближать камеру к воде"],
                  tip = L["При выходе из режима дзен камера вернётся, как была."] },
                { t = "buttons", label = L["Включить дзен"], buttons = { { L["Включить дзен"], 160, function() ns.ToggleZen() end } },
                  tip = L["На экране остаются только вода и панель FishMate. Выйти - ESC."] },
            } },
            { name = L["Подсказки"], items = {
                { t = "check", key = "fishTooltip", label = L["FishMate на подсказке рыбы"],
                  tip = L["Рыба и блюда из неё: где ловится, с какого навыка без срывов, сколько поймано и цена аукциона. Рецепты - отдельной галкой ниже."] },
                { t = "check", key = "recipeTooltip", label = L["FishMate на подсказке рецептов"],
                  tip = L["Свитки рецептов кулинарии: цены, где купить рецепт (ближайшие продавцы первыми), сырьё и где ловится рыба для него."] },
            } },
        } },
        { name = L["Карта и косяки"], sections = {
            { name = L["Карта"], items = {
                { t = "check", key = "showMinimap", label = L["Кнопка у миникарты"], onChange = function() ns.UpdateMinimapButton() end,
                  tip = L["Щелчок - панель FishMate, Shift - рыбалка вкл/выкл, Ctrl - что тут ловится, правый щелчок - настройки."] },
                { t = "check", key = "showMapLabels", label = L["Метки рыбалки на карте мира"],
                  onChange = function() ns.RefreshMapLabels(); ns.UpdateMapButton() end,
                  tip = L["Навык для каждой зоны и косяки. ПКМ по метке - скрыть."] },
                { t = "buttons", label = L["Вернуть скрытые метки карты"],
                  buttons = { { L["Вернуть скрытые метки карты"], 220, function() ns.RestoreMapLabels() end } },
                  tip = L["Показать снова метки, которые вы скрыли правым щелчком."] },
            } },
            { name = L["Косяки"], items = {
                { t = "check", key = "minimapPools", label = L["Косяки на миникарте"], onChange = function() ns.RefreshPoolPins() end,
                  tip = L["Значки косяков, которые вы видели (наведя курсор) или которые прислали другие FishMate."] },
                { t = "step", key = "poolSize", label = L["Косяк выловлен после"], min = 0, max = 8, step = 1, unit = L["рыб"],
                  tip = L["После стольких уловов из косяка он считается выловленным и пропадает с карты. 0 - не убирать."] },
                { t = "step", key = "poolTTL", label = L["Убрать косяк через"], min = 0, max = 180, step = 10, unit = L["мин"],
                  onChange = function() ns.RefreshPoolPins() end,
                  tip = L["Старые косяки, скорее всего, уже исчезли. 0 - не убирать по времени."] },
            } },
        } },
        { name = L["Тревога у воды"], sections = {
            { name = L["Тревога"], items = {
                { t = "check", key = "alarm", label = L["Тревога во время рыбалки"], onChange = ReapplyGame,
                  tip = L["Звук, мигание значка игры и надпись по центру экрана. Работает по табличкам врагов: на время рыбалки они остаются, но прозрачные."] },
                { t = "check", key = "alarmPlayers", label = L["Враждебный игрок рядом"],
                  tip = L["Только тот, кто может на вас напасть."] },
                { t = "check", key = "alarmMobs", label = L["Моб взял вас в цель"],
                  tip = L["Враждебное существо рядом выбрало целью вас."] },
            } },
        } },
        { name = L["Чат и эмоции"], sections = {
            { name = L["Чат"], items = {
                { t = "check", key = "chatCatch", label = L["Улов в свой чат со ссылками"],
                  tip = L["Строка в чате о каждом улове, видите только вы. По ссылке - подсказка предмета."] },
                { t = "check", key = "derbyAlert", label = L["Оповещения о турнире"],
                  tip = L["Турнир в Тернистой долине по воскресеньям: напоминание за 10 минут и сигнал о начале."] },
            } },
            { name = L["Эмоции (видят игроки рядом)"], items = {
                { t = "check", key = "emoteStart", label = L["\"[FishMate] Начал рыбачить!\""],
                  tip = L["При включении режима рыбалки. Не чаще раза в 10 минут."] },
                { t = "check", key = "emoteEnd", label = L["Итоги рыбалки при выключении режима"],
                  tip = L["Время, улов, забросы, сколько без улова и сорвалось, ценность и лучший улов ссылкой."] },
                { t = "cycle", key = "emoteMode", label = L["Об улове"], width = 160,
                  options = { { "off", L["Выкл"] }, { "rare", L["Редкое"] }, { "all", L["Каждый"] } },
                  tip = L["Эмоция с уловом: никогда, только о редком (синее и лучше) или о каждом."] },
                { t = "check", key = "emoteAchievements", label = L["Эмоция о новом достижении"],
                  tip = L["Игроки рядом увидят название и условие достижения."] },
                { t = "step", key = "emoteCooldown", label = L["Пауза между эмоциями"], min = 15, max = 300, step = 15, unit = L["сек"],
                  tip = L["Чтобы не засорять чат: эмоции чаще этого откладываются."] },
                { t = "buttons", label = L["Сводка эмоцией"], buttons = {
                    { L["Сводка эмоцией"], 160, function() ns.ShareZone("emote") end },
                    { L["Сводка в гильдию"], 160, function() ns.ShareZone("guild") end } },
                  tip = L["Что вы поймали в этой зоне - одним сообщением."] },
            } },
        } },
        { name = L["Достижения"], sections = {
            { name = L["Достижения и рекорды"], items = {
                { t = "check", key = "achToast", label = L["Окно нового достижения"],
                  tip = L["Окно с анимацией и звуком внизу экрана, как у достижений игры. Без него - только строка в чате."] },
                { t = "check", key = "achSound", label = L["Звук достижения"],
                  tip = L["Фанфары из окна достижений игры, когда появляется плашка."] },
                { t = "check", key = "achShare", label = L["Кнопки \"В гильдию\" и \"В группу\""],
                  tip = L["Кнопки под окном достижения и рекорда."] },
                { t = "check", key = "achGuild", label = L["Сразу сообщать гильдии"],
                  tip = L["Каждое новое достижение само уходит в чат гильдии."] },
                { t = "check", key = "recordToast", label = L["Сообщать о новых рекордах"],
                  tip = L["Самый дорогой улов, самая долгая сессия и прочее - не чаще раза за рекорд в игровой сессии."] },
                { t = "check", key = "rateAsk", label = L["Один раз попросить об оценке"],
                  tip = L["После сотни уловов или навыка 300 FishMate один раз предложит поставить ему \"нравится\" на CurseForge. Больше никогда."] },
            } },
        } },
        { name = L["Скриншоты"], sections = {
            { name = L["Когда снимать"], items = {
                { t = "check", key = "shotRare", label = L["Скриншот редкого и нового улова"],
                  tip = L["Синие и лучше предметы и каждая новая рыба в коллекции. Выключите - скриншотов улова не будет совсем. Скриншоты лежат в папке игры Screenshots."] },
                { t = "check", key = "shotAchievement", label = L["Скриншот нового достижения"],
                  tip = L["Снимок экрана в момент, когда появляется окно достижения."] },
            } },
            { name = L["Оформление"], items = {
                { t = "check", key = "shotBadge", label = L["Плашка FishMate на скриншоте"],
                  tip = L["На пару секунд показывает в углу название рыбы и зону - получается подпись к снимку."] },
            } },
        } },
        { name = L["Обмен"], sections = {
            { name = L["Обмен с другими FishMate"], items = {
                { t = "check", key = "netGuild", label = L["В гильдии"],
                  tip = L["Скрытые сообщения аддона: косяки, цены аукциона, счёт турнира, улов по зонам. В чате их не видно."] },
                { t = "check", key = "netGroup", label = L["В группе и рейде"],
                  tip = L["То же, с участниками вашей группы или рейда."] },
                { t = "check", key = "netChannel", label = L["Общий канал FishMateNet"], onChange = function() ns.ApplyNetChannel() end,
                  tip = L["Аддон войдёт в канал FishMateNet и скроет его из окон чата."] },
                { t = "custom", build = BuildNetStatus, height = 40, label = L["Состояние обмена"] },
            } },
        } },
        { name = L["Контроллер"], sections = {
            { name = L["Кнопки"], items = {
                { t = "custom", build = BuildPadRow, field = "padKey", title = L["Рыбачить: "], label = L["Кнопка контроллера: рыбачить"],
                  tip = L["Заброс и подсечка. Работает только в режиме рыбалки, после - кнопка снова ваша."] },
                { t = "custom", build = BuildPadRow, field = "padExitKey", title = L["Выйти из рыбалки: "], label = L["Кнопка контроллера: выйти"],
                  tip = L["Выключает режим рыбалки. Работает только в режиме рыбалки, после - кнопка снова ваша."] },
                { t = "buttons", label = L["Подобрать (A и B)"], buttons = {
                    { L["Подобрать (A и B)"], 160, function() ns.PadAutoSetup(); RefreshAll() end,
                      tip = L["Рыбачить - A, выйти - B."] },
                    { L["Убрать"], 100, function()
                        if InCombatLockdown() then return end
                        ns.ClearPad("padKey"); ns.ClearPad("padExitKey")
                        RefreshAll()
                    end, tip = L["Снять обе кнопки контроллера."] } } },
                { t = "custom", build = BuildPadNote, height = 30, label = "" },
            } },
            { name = L["Прочее"], items = {
                { t = "check", key = "padVibrate", label = L["Вибрация при тревоге"],
                  tip = L["Контроллер вибрирует, когда срабатывает тревога у воды."] },
                { t = "check", key = "padNav", label = L["Управлять окнами FishMate"], onChange = function() ns.NavUpdate() end,
                  tip = L["Крестовина - выбор, A - нажать, X - правый клик, B - закрыть, плечи - другое окно."] },
            } },
        } },
        { name = L["Лагерь"], sections = {
            { name = L["Лагерь"], items = {
                { t = "custom", build = BuildCamp, height = 44, label = L["Объекты и баффы лагеря"],
                  tip = L["Костёр, стул и прочее: кнопки на панели ставят их одним нажатием. Названия - как в игре, через запятую."] },
            } },
        } },
        { name = L["Окна и данные"], sections = {
            { name = L["Окна"], items = {
                { t = "buttons", label = L["Что тут ловится"], buttons = {
                    { L["Что тут ловится"], 150, function() ns.ToggleWhatHere() end },
                    { L["Где ловить"], 150, function() ns.ToggleZones() end },
                    { L["Повар"], 150, function() ns.ToggleCook() end } },
                  tip = L["Окна FishMate. Их же открывают кнопки панели."] },
                { t = "buttons", label = L["Коллекция"], buttons = {
                    { L["Коллекция"], 150, function() ns.ToggleCollection() end },
                    { L["Цели"], 150, function() ns.ToggleGoals() end },
                    { L["История"], 150, function() ns.ToggleHistory() end } },
                  tip = L["Окна FishMate. Их же открывают кнопки панели."] },
                { t = "buttons", label = L["Гид"], buttons = {
                    { L["Гид"], 150, function() ns.ToggleGuide() end },
                    { L["Достижения"], 150, function() ns.ToggleAchievements() end } },
                  tip = L["Окна FishMate. Их же открывают кнопки панели."] },
            } },
            { name = L["Статистика"], items = {
                { t = "buttons", label = L["Новая сессия"], buttons = {
                    { L["Новая сессия"], 150, function()
                        ns.StartSession()
                        ns.Print(L["новая сессия."])
                        if ns.RefreshUI then ns.RefreshUI() end
                    end, tip = L["Счётчики сессии на панели - с нуля. Общая статистика остаётся."] },
                    { L["Сбросить окно поклёвки"], 150, function() ns.ToggleMeter("reset") end, confirm = true,
                      tip = L["Вернуть окно поклёвки на место и к обычному размеру. Нажмите дважды."] },
                    { L["Стереть статистику"], 150, function() SlashCmdList.FISHMATE("wipe yes") end, confirm = true,
                      tip = L["Весь улов, рекорды и история - навсегда. Нажмите дважды."] } } },
                { t = "check", key = "debug", label = L["Журнал диагностики в чате"],
                  tip = L["Подробные сообщения о работе аддона. Нужны, только если что-то сломалось и вы присылаете отчёт."] },
            } },
        } },
    }
    -- путь для поиска
    for _, cat in ipairs(CATEGORIES) do
        for _, sec in ipairs(cat.sections) do
            for _, item in ipairs(sec.items) do
                item.category, item.section = cat, sec
            end
        end
    end
    return CATEGORIES
end

-- Построить строку настройки в рамке parent (раздел или поиск)
local BUILDERS = {
    check = BuildCheck, step = BuildStepper, cycle = BuildCycle, buttons = BuildButtons, key = BuildKeyRow,
}
local function BuildItem(parent, item, forSearch)
    local row = NewRow(parent, item.height)
    row.page = parent
    local build = item.build or BUILDERS[item.t]
    build(row, item, forSearch)
    -- наведение на строку (не на кнопку) - та же подсказка
    if item.tip and item.t ~= "buttons" then
        row:HookScript("OnEnter", function(self) ShowTip(self, item.label, item.tip) end)
        row:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return row
end

---------------------------------------------------------------------------
-- Поиск: без учёта регистра, в том числе для кириллицы и букв с ударениями
---------------------------------------------------------------------------

local function Lower(s)
    s = (s or ""):lower()
    -- А-П -> а-п, Р-Я -> р-я, Ё -> ё
    s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end)
    s = s:gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end)
    s = s:gsub("\208\129", "\209\145")
    -- Латиница с диакритикой (немецкий, французский, испанский): заглавные -> строчные
    s = s:gsub("\195([\128-\158])", function(c)
        if c:byte() == 151 then return "\195" .. c end
        return "\195" .. string.char(c:byte() + 32)
    end)
    return s
end
ns.SettingsLower = Lower

local function Plain(s)
    return (s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

local function Matches(item, query)
    for _, text in ipairs({ item.label, item.tip, item.section and item.section.name, item.category and item.category.name }) do
        if text and Lower(Plain(text)):find(query, 1, true) then return true end
    end
    if item.buttons then
        for _, def in ipairs(item.buttons) do
            if Lower(def[1]):find(query, 1, true) then return true end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------

local function CreateSettings()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    win = CreateFrame("Frame", "FishMateSettings", UIParent, template)
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
        -- фон плотнее: за настройками не должно быть видно мир
        local shade = win:CreateTexture(nil, "BACKGROUND", nil, 1)
        shade:SetPoint("TOPLEFT", 6, -6)
        shade:SetPoint("BOTTOMRIGHT", -6, 6)
        shade:SetColorTexture(0, 0, 0, 0.6)
    else
        local bg = win:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.9)
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateSettings") end -- закрытие по Esc

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", win, "TOPLEFT", 18, -16)
    title:SetText(L["FishMate - настройки"])
    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.3)
    line:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -40)
    line:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -40)
    line:SetHeight(1)
    -- разделитель между колонками
    local vline = win:CreateTexture(nil, "ARTWORK")
    vline:SetColorTexture(1, 0.82, 0, 0.2)
    vline:SetPoint("TOPLEFT", win, "TOPLEFT", SIDE_W + 12, -48)
    vline:SetSize(1, HEIGHT - 64)

    -- поиск
    local search = CreateFrame("EditBox", "FishMateSettingsSearch", win, "InputBoxTemplate")
    search:SetSize(SIDE_W - 16, 20)
    search:SetPoint("TOPLEFT", win, "TOPLEFT", 22, -52)
    search:SetAutoFocus(false)
    local hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText(L["Поиск"])
    win.search = search

    -- правая часть
    local cats = Categories()
    local pages, sideButtons = {}, {}
    local resultsPage = CreateFrame("Frame", nil, win)
    resultsPage:SetPoint("TOPLEFT", win, "TOPLEFT", CX, -48)
    resultsPage:SetSize(CW, HEIGHT - 64)
    resultsPage:Hide()
    resultsPage.title = Label(resultsPage, 0, 0, "", "GameFontNormalLarge")
    resultsPage.more = Label(resultsPage, 0, 0, "", "GameFontDisableSmall")
    resultsPage.rows, resultsPage.paths = {}, {}

    local function BuildPage(cat)
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", win, "TOPLEFT", CX, -48)
        page:SetSize(CW, HEIGHT - 64)
        page:Hide()
        Label(page, 0, 0, cat.name, "GameFontNormalLarge")
        local y = -30
        for _, sec in ipairs(cat.sections) do
            Label(page, 0, y, sec.name, "GameFontNormal")
            local underline = page:CreateTexture(nil, "ARTWORK")
            underline:SetColorTexture(1, 0.82, 0, 0.25)
            underline:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y - 16)
            underline:SetSize(CW - 10, 1)
            y = y - 24
            for _, item in ipairs(sec.items) do
                local row = BuildItem(page, item)
                row:SetPoint("TOPLEFT", page, "TOPLEFT", 4, y)
                y = y - (item.height or ROW)
            end
            y = y - 8
        end
        return page
    end

    -- значок нового у раздела, где есть непросмотренное
    local function RefreshTabDots()
        local seen = Seen()
        for i, pg in ipairs(pages) do
            local any = false
            for key, b in pairs(badges) do
                if b.page == pg and not seen[key] and not seenThisTime[key] then any = true end
            end
            local tab = sideButtons[i]
            if not tab.newDot then
                tab.newDot = ns.NewDot(tab)
                tab.newDot:ClearAllPoints()
                tab.newDot:SetPoint("RIGHT", tab, "RIGHT", -4, 0)
            end
            if any then tab.newDot:Show() else tab.newDot:Hide() end
        end
    end
    local function MarkPageSeen(pg)
        for key, b in pairs(badges) do
            if b.page == pg then seenThisTime[key] = true end
        end
    end

    local current = 1
    local function SelectCategory(n)
        current = n
        resultsPage:Hide()
        for i, pg in ipairs(pages) do
            if i == n then pg:Show() else pg:Hide() end
            if i == n then sideButtons[i]:LockHighlight() else sideButtons[i]:UnlockHighlight() end
        end
        RefreshAll()
        MarkPageSeen(pages[n])
        RefreshTabDots()
    end

    local function ShowSearch(text)
        local query = Lower(strtrim and strtrim(text or "") or (text or ""))
        if query == "" then SelectCategory(current); return end
        for i, pg in ipairs(pages) do pg:Hide(); sideButtons[i]:UnlockHighlight() end
        for _, r in pairs(resultsPage.rows) do r:Hide() end
        for _, p in pairs(resultsPage.paths) do p:Hide() end
        local found, shown = 0, 0
        local y = -30
        local bottom = -(HEIGHT - 100)
        for _, cat in ipairs(cats) do
            for _, sec in ipairs(cat.sections) do
                for _, item in ipairs(sec.items) do
                    if item.label ~= "" and Matches(item, query) then
                        found = found + 1
                        local h = (item.height or ROW) + 14
                        if y - h >= bottom then
                            shown = shown + 1
                            local path = resultsPage.paths[item]
                            if not path then
                                path = Label(resultsPage, 0, 0, cat.name .. " > " .. sec.name, "GameFontDisableSmall")
                                resultsPage.paths[item] = path
                            end
                            path:ClearAllPoints()
                            path:SetPoint("TOPLEFT", resultsPage, "TOPLEFT", 4, y)
                            path:Show()
                            local row = resultsPage.rows[item]
                            if not row then
                                row = BuildItem(resultsPage, item, true)
                                resultsPage.rows[item] = row
                            end
                            row:ClearAllPoints()
                            row:SetPoint("TOPLEFT", resultsPage, "TOPLEFT", 4, y - 13)
                            row:Show()
                            y = y - h - 4
                        end
                    end
                end
            end
        end
        resultsPage.title:SetText(found > 0 and (L["Найдено: %d"]):format(found) or L["Ничего не найдено"])
        resultsPage.more:ClearAllPoints()
        resultsPage.more:SetPoint("TOPLEFT", resultsPage, "TOPLEFT", 4, y - 4)
        resultsPage.more:SetText(found > shown and (L["...и ещё %d - уточните запрос"]):format(found - shown) or "")
        resultsPage:Show()
        RefreshAll()
    end

    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        if text == "" then hint:Show() else hint:Hide() end
        ShowSearch(text)
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- разделы слева
    for i, cat in ipairs(cats) do
        pages[i] = BuildPage(cat)
        local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        b:SetSize(SIDE_W - 10, 22)
        b:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -80 - (i - 1) * 25)
        b:SetText(cat.name)
        b:SetScript("OnClick", function()
            if search:GetText() ~= "" then search:SetText("") end
            SelectCategory(i)
        end)
        sideButtons[i] = b
    end
    win.sideButtons = sideButtons
    win.pages = pages
    win.SelectCategory = SelectCategory
    win.ShowSearch = ShowSearch
    win.RefreshTabDots = RefreshTabDots
    win.MarkCurrentSeen = function() MarkPageSeen(pages[current]); RefreshTabDots() end
    pages[1]:Show()
    sideButtons[1]:LockHighlight()

    win:SetScript("OnShow", function()
        RefreshAll()
        -- увиденное в прошлый раз больше не новое
        local seen = Seen()
        for key in pairs(seenThisTime) do seen[key] = true end
        for key, b in pairs(badges) do
            if seen[key] then b.fs:Hide() else b.fs:Show() end
        end
        seenThisTime = {}
        win.MarkCurrentSeen()
    end)
    win:HookScript("OnHide", function()
        local seen = Seen()
        for key in pairs(seenThisTime) do seen[key] = true end
        if ns.RefreshUI then ns.RefreshUI() end
    end)
    win:Hide()
end

function ns.ToggleSettings()
    if not win then CreateSettings() end
    if win:IsShown() then win:Hide() else win:Show() end
end

-- открыть сразу на нужном разделе (по номеру) или с поиском
function ns.OpenSettings(category, query)
    if not win then CreateSettings() end
    win:Show()
    if query then
        win.search:SetText(query)
    elseif category then
        win.search:SetText("")
        win.SelectCategory(category)
    end
end

---------------------------------------------------------------------------
-- Пункт в стандартном меню "Модификации" (если клиент его поддерживает)
---------------------------------------------------------------------------

local function RegisterBlizzardCategory()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    local text = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 16, -16)
    text:SetText(L["Настройки FishMate открываются в отдельном окне."])
    local b = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    b:SetSize(200, 24)
    b:SetPoint("TOPLEFT", 16, -44)
    b:SetText(L["Открыть настройки FishMate"])
    b:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then
            pcall(HideUIPanel, SettingsPanel)
        end
        if not win then CreateSettings() end
        win:Show()
    end)
    local category = Settings.RegisterCanvasLayoutCategory(canvas, "FishMate")
    Settings.RegisterAddOnCategory(category)
end

ns.OnInit(function()
    db, char = ns.db, ns.char
    -- при первой установке всё одинаково новое - ничего не подсвечиваем
    if ns.freshInstall then
        for key in pairs(NEW_SETTINGS) do Seen()[key] = true end
    end
end)
ns.OnLogin(function()
    local ok, err = pcall(RegisterBlizzardCategory)
    if not ok then ns.D("меню настроек Blizzard недоступно:", err) end
end)
