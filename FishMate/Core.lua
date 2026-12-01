-- FishMate: ядро - настройки, события, утилиты и обёртки над API.
-- Все обращения к API, которого может не быть в клиенте Forever, идут через проверки.

local ADDON, ns = ...
local L = ns.L
ns.ADDON = ADDON

---------------------------------------------------------------------------
-- Настройки
---------------------------------------------------------------------------

local DEFAULTS = {
    debug        = false,
    showPanel    = true,
    key          = nil,     -- клавиша "заброс / подсечь" в режиме рыбалки
    doubleClick  = true,    -- заброс двойным правым кликом
    loudSound    = true,    -- громкий всплеск
    loudMusic    = "quiet", -- музыка при громком всплеске: "off" - выкл, "quiet" - 30%, "keep" - как есть
    loudMuteAmbience = true,-- ... глушить фоновые звуки и звуки питомцев
    loudMuteDialog   = true,-- ... глушить голоса
    softInteract = true,    -- подсечка клавишей через "взаимодействие"
    autoMode     = true,    -- включать режим при первом забросе
    idleMinutes  = 5,       -- выключать авто-режим после простоя
    lureWarn     = 30,      -- предупреждать за N секунд до конца приманки
    lureSound    = true,    -- звук напоминания о приманке
    autoLure     = true,    -- клавиша рыбалки сама ставит приманку (выключатель и на панели)
    lureSkip100  = true,    -- не ставить приманку, если шанс улова в зоне и так 100%
    gearOnMode   = true,    -- надевать снаряжение для рыбалки при включении режима
    gearSuggest  = true,    -- подсказывать, если в сумках есть вещь лучше набора
    panelWhileFishing = "mini", -- панель во время рыбалки: "show", "mini" (только статистика), "hide"
    derbyAlert   = true,
    chatCatch    = true,    -- писать улов в свой чат со ссылками
    autoLoot     = true,    -- автосбор добычи на время рыбалки
    castMode     = "macro", -- "macro" (по умолчанию) или "spell" - запасной способ заброса
    newSessionOnStart = true, -- новая сессия при каждом включении режима
    emoteStart   = true,    -- эмоция "[FishMate] Начал рыбачить!"
    emoteEnd     = true,    -- эмоция с итогами рыбалки
    emoteCooldown = 45,     -- пауза между эмоциями об улове, с
    pressLockMs  = 300,     -- защита от двойного нажатия после заброса, мс
    recastRemind = 15,      -- напомнить о перезабросе через N с простоя (0 - выкл)
    closeNpc     = true,    -- закрывать торговца/диалог перед забросом
    hideNames    = true,    -- скрывать таблички и имена на время рыбалки
    hideUI       = false,   -- прятать панели интерфейса на время рыбалки
    zenCamera    = true,    -- режим дзен: камера ближе к воде
    fishTooltip  = true,    -- подсказка FishMate на рыбе
    recipeTooltip = true,   -- подсказка FishMate на свитках рецептов кулинарии
    alarm        = true,    -- тревога у воды
    alarmPlayers = true,    -- ... враждебные игроки рядом
    alarmMobs    = true,    -- ... моб взял вас в цель
    shotRare     = true,    -- скриншот редкого и первого улова
    shotAchievement = true, -- скриншот нового достижения
    achToast     = true,    -- окно достижения с анимацией
    achSound     = true,    -- фанфары при окне достижения
    achShare     = true,
    achGuild     = false,   -- сразу отправлять новое достижение в гильдию    -- кнопки "В гильдию / В группу" на окне достижения
    recordToast  = true,    -- сообщать о новых рекордах
    shotBadge    = true,    -- плашка FishMate на скриншоте редкого улова
    rateAsk      = true,    -- одна просьба об оценке на CurseForge
    padKey       = nil,     -- кнопка контроллера для заброса и подсечки (вместе с клавишей)
    padVibrate   = true,    -- вибрация контроллера при тревоге
    padNav       = true,    -- управлять окнами FishMate с контроллера
    padExitKey   = nil,     -- кнопка контроллера "выйти из рыбалки" (только в режиме рыбалки)
    padCombo     = "PADLSHOULDER+PADRSHOULDER+PAD3", -- LB + RB + X (квадрат): открыть FishMate
    autoSellJunk = true,    -- продавать серый улов у торговца
    bagWarn      = 3,       -- предупреждать, если свободных ячеек осталось N (0 - выкл)
    emoteAchievements = true, -- эмоция о новом достижении
    netGuild     = true,    -- обмен данными с FishMate в гильдии
    netGroup     = true,    -- ... в группе и рейде
    netChannel   = false,   -- ... в общем канале FishMateNet
    showMinimap  = true,
    minimapAngle = 200,
    records      = {},
    achievements = {},
    containerLoot = {},
    showMapLabels = true,   -- метки рыбалки на карте мира
    showMapZones  = true,   -- ... уровни рыбалки по зонам (кнопка на карте, ЛКМ)
    showMapPools  = true,   -- ... косяки (кнопка на карте, ПКМ)
    oneKeyPrep   = true,    -- клавиша по шагам: удочка -> приманка -> заброс
    combatSwap   = true,    -- в бою клавиша надевает оружие, после боя - удочку
    goals        = {},      -- цели на сессию
    history      = {},      -- прошлые сессии
    fishHours    = {},      -- [itemID][час] = сколько поймано
    eventSounds  = true,    -- звуки улова, срыва и выполненной цели
    catchRecap   = true,    -- всплывающие иконки улова
    mapHidden    = {},      -- скрытые метки карты
    spotStats    = {},      -- [mapID][подзона] = свой улов
    spotLearn    = {},      -- [mapID][подзона] = какая таблица базы
    netCatches   = {},      -- [mapID][itemID] = улов других FishMate
    catches      = {},      -- [зона] = статистика
    prices       = {},      -- [itemID] = { p = медь, t = время }
    pools        = {},      -- [mapID] = { косяки }
    skillUps     = {},      -- [диапазон навыка] = { points, catches }
    campNames    = { "Fish Bowl", "Fishing Rack", "Fishing Hut" },
}

local CHAR_DEFAULTS = {
    normalGear = {},        -- [слот] = itemID обычного снаряжения
    panelPos   = nil,
}

local function CopyTable(t)
    local r = {}
    for k, v in pairs(t) do
        r[k] = (type(v) == "table") and CopyTable(v) or v
    end
    return r
end

local function ApplyDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = (type(v) == "table") and CopyTable(v) or v
        end
    end
end

---------------------------------------------------------------------------
-- Вывод
---------------------------------------------------------------------------

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffFishMate:|r " .. tostring(msg))
end

-- Что FishMate делал только что: если игра заблокирует действие, в сообщении
-- будет видно, что именно (сама игра часто пишет только "UNKNOWN()").
function ns.MarkAction(label)
    ns.lastAction, ns.lastActionAt = label, GetTime()
end

function ns.D(...)
    if not (ns.db and ns.db.debug) then return end
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffFM:|r " .. table.concat(parts, " "))
end

-- В клиенте Forever нет GetCoinTextureString, поэтому своё форматирование
local GOLD_ICON   = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

function ns.Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then table.insert(parts, g .. GOLD_ICON) end
    if s > 0 then table.insert(parts, s .. SILVER_ICON) end
    if c > 0 or #parts == 0 then table.insert(parts, c .. COPPER_ICON) end
    return table.concat(parts, " ")
end

function ns.FormatDuration(sec)
    sec = math.max(0, math.floor(sec or 0))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if d > 0 then return (L["%dд %dч"]):format(d, h) end
    if h > 0 then return (L["%dч %dм"]):format(h, m) end
    if m > 0 then return (L["%dм %dс"]):format(m, s) end
    return (L["%dс"]):format(s)
end

-- Обрезка строки по символам, а не байтам (русская буква - 2 байта в UTF-8)
function ns.Truncate(s, maxChars)
    if not s then return "" end
    local count = 0
    for pos in s:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > maxChars then return s:sub(1, pos - 1) .. "..." end
    end
    return s
end

-- Значок "новое" на углу кнопки: родная звёздочка новых функций из настроек игры,
-- если её нет - зелёный камушек. Не квадрат.
function ns.NewDot(button)
    local tex = button:CreateTexture(nil, "OVERLAY", nil, 7)
    tex:SetSize(16, 16)
    tex:SetPoint("CENTER", button, "TOPRIGHT", -2, -2)
    -- SetTexture отвечает false, если такого файла в клиенте нет
    local ok, found = pcall(tex.SetTexture, tex, "Interface\\OptionsFrame\\UI-OptionsFrame-NewFeatureIcon")
    if not ok or found == false then
        pcall(tex.SetTexture, tex, "Interface\\COMMON\\Indicator-Green")
        tex:SetSize(12, 12)
    end
    tex:Hide()
    return tex
end

-- silent - без звука, только надпись и строка в чате
function ns.Alert(text, silent)
    ns.Print(text)
    if RaidNotice_AddMessage and RaidWarningFrame then
        local color = (ChatTypeInfo and ChatTypeInfo["RAID_WARNING"]) or { r = 1, g = 0.5, b = 0 }
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, color)
    end
    if PlaySound and not silent then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
    end
end

---------------------------------------------------------------------------
-- Обёртки над API (старые и новые варианты функций)
---------------------------------------------------------------------------

local GetItemInfoFn        = (C_Item and C_Item.GetItemInfo) or GetItemInfo
ns.GetItemInfo = GetItemInfoFn
local GetItemInfoInstantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemCountFn       = (C_Item and C_Item.GetItemCount) or GetItemCount

function ns.ItemName(id)
    if not id then return nil end
    return (GetItemInfoFn(id))
end

-- Кликабельная ссылка на предмет; если данных ещё нет - название в скобках
function ns.ItemLink(id)
    if not id then return "[?]" end
    local name, link = GetItemInfoFn(id)
    if link then return link end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    -- игра ещё не загрузила предмет: короткая заглушка, при следующем показе будет ссылка
    return "[" .. (name or "...") .. "]"
end

function ns.ItemQuality(id)
    if not id then return nil end
    return (select(3, GetItemInfoFn(id)))
end

function ns.ItemSellPrice(id)
    if not id then return nil end
    return (select(11, GetItemInfoFn(id)))
end

function ns.ItemClass(id)
    if not id or not GetItemInfoInstantFn then return nil end
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstantFn(id)
    return classID, subClassID
end

function ns.ItemCount(id)
    if not id or not GetItemCountFn then return 0 end
    return GetItemCountFn(id) or 0
end

function ns.ItemIDFromLink(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

function ns.SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if type(info) == "table" then return info.name end
        if type(info) == "string" then return info end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
    return nil
end

-- Название профессии "Рыбная ловля" из нового API профессий
function ns.ProfessionFishingName()
    if not (GetProfessions and GetProfessionInfo) then return nil end
    local ok, _, _, _, fishing = pcall(GetProfessions)
    if not ok or not fishing then return nil end
    local ok2, name = pcall(GetProfessionInfo, fishing)
    if ok2 and type(name) == "string" and name ~= "" then return name end
    return nil
end

function ns.GetCVar(name)
    local fn = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not fn then return nil end
    local ok, v = pcall(fn, name)
    if ok then return v end
    return nil
end

function ns.SetCVar(name, value)
    local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not fn then return false end
    local ok = pcall(fn, name, value)
    return ok
end

-- Сумки
local function BagSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag)
    end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) end
    return 0
end

local function BagItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        return C_Container.GetContainerItemID(bag, slot)
    end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
    return nil
end

function ns.ForEachBagItem(fn)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (BagSlots(bag) or 0) do
            local id = BagItemID(bag, slot)
            if id then fn(id, bag, slot) end
        end
    end
end

-- Баффы игрока: fn(название, время окончания по GetTime()).
-- В бою и в "закрытых" ситуациях игра прячет ауры от аддонов (secret values):
-- тогда отдаём последний удачно прочитанный список и пробуем снова позже.
local buffCache = {}
local aurasBlockedUntil = 0

local function Secret(v) return issecretvalue and issecretvalue(v) end

local function ReadAura(i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not a then return nil end
        return true, a.name, a.expirationTime
    elseif UnitBuff then
        local n, _, _, _, _, exp = UnitBuff("player", i)
        if not n then return nil end
        return true, n, exp
    end
    return nil
end

local function ReadBuffs()
    if InCombatLockdown() or GetTime() < aurasBlockedUntil then return false end
    local list = {}
    for i = 1, 40 do
        local ok, found, name, expiration = pcall(ReadAura, i)
        if not ok or Secret(name) or Secret(expiration) then
            -- игра запретила чтение: подождём и не будем засорять чат ошибками
            aurasBlockedUntil = GetTime() + 10
            return false
        end
        if not found then break end
        table.insert(list, { name, expiration })
    end
    buffCache = list
    return true
end

function ns.ForEachBuff(fn)
    ReadBuffs()
    for _, b in ipairs(buffCache) do fn(b[1], b[2]) end
end

-- Карта
function ns.CurrentMap()
    local mapID
    if C_Map and C_Map.GetBestMapForUnit then
        mapID = C_Map.GetBestMapForUnit("player")
    end
    local name
    if mapID and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        name = info and info.name
    end
    name = name or (GetZoneText and GetZoneText()) or "?"
    return mapID, name
end

function ns.PlayerXY(mapID)
    if not mapID or not (C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    return x, y
end

---------------------------------------------------------------------------
-- События: неизвестное событие не ломает аддон, ошибки уходят в чат
---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local listeners = {}
ns.missingEvents = {}

function ns.On(event, fn)
    if not listeners[event] then
        listeners[event] = {}
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
            table.insert(ns.missingEvents, event)
        end
    end
    table.insert(listeners[event], fn)
end

local lastError
local function ReportError(where, err)
    local text = where .. ": " .. tostring(err)
    if text == lastError then return end -- не спамим одной и той же ошибкой
    lastError = text
    ns.Print(L["|cffff0000ошибка в "] .. text .. "|r")
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = listeners[event]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then ReportError(event, err) end
    end
end)

local initCallbacks, loginCallbacks, tickCallbacks, modeCallbacks = {}, {}, {}, {}
function ns.OnModeChange(fn) table.insert(modeCallbacks, fn) end
function ns.FireModeChange(on)
    for _, fn in ipairs(modeCallbacks) do
        local ok, err = pcall(fn, on)
        if not ok then ns.Print(L["|cffff0000ошибка при смене режима: "] .. tostring(err) .. "|r") end
    end
end
-- Внутренние события аддона: CATCH, CAST_RESULT, ESCAPE, SKILL_UP
local busListeners = {}
function ns.Listen(name, fn)
    busListeners[name] = busListeners[name] or {}
    table.insert(busListeners[name], fn)
end
function ns.Fire(name, ...)
    for _, fn in ipairs(busListeners[name] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then ReportError(name, err) end
    end
end
function ns.OnInit(fn)  table.insert(initCallbacks, fn) end
function ns.OnLogin(fn) table.insert(loginCallbacks, fn) end
function ns.OnTick(fn)  table.insert(tickCallbacks, fn) end

local function RunAll(list, where)
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn)
        if not ok then ReportError(where, err) end
    end
end

-- Раз в секунду
local acc = 0
eventFrame:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 1 then return end
    acc = 0
    if ns.ready then RunAll(tickCallbacks, L["таймере"]) end
end)

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    ns.freshInstall = FishMateDB == nil -- первая установка: новые настройки не подсвечиваем
    FishMateDB = FishMateDB or {}
    -- 1.11.4: "только статистика" стала обычной - один раз переводим и тех,
    -- у кого сохранилось прежнее "не прятать"
    if not FishMateDB.panelModeV2 then
        FishMateDB.panelModeV2 = true
        if FishMateDB.panelWhileFishing == "show" then FishMateDB.panelWhileFishing = "mini" end
    end
    ApplyDefaults(FishMateDB, DEFAULTS)
    FishMateCharDB = FishMateCharDB or {}
    ApplyDefaults(FishMateCharDB, CHAR_DEFAULTS)
    ns.db, ns.char = FishMateDB, FishMateCharDB
    RunAll(initCallbacks, L["инициализации"])
end)

ns.On("PLAYER_LOGIN", function()
    ns.fishingName = ns.SpellName(7620) or ns.ProfessionFishingName() or L["Рыбная ловля"]
    RunAll(loginCallbacks, L["входе в игру"])
    ns.ready = true
    ns.Print(L["загружен. /fm - панель, /fm help - команды."])
    if #ns.missingEvents > 0 then
        ns.D("клиент не знает события: " .. table.concat(ns.missingEvents, ", "))
    end
end)

---------------------------------------------------------------------------
-- Клавиши (Bindings.xml)
---------------------------------------------------------------------------

BINDING_HEADER_FISHMATE      = "FishMate"
BINDING_NAME_FISHMATE_TOGGLE = L["Режим рыбалки вкл/выкл"]
BINDING_NAME_FISHMATE_PANEL  = L["Показать/скрыть панель"]
_G["BINDING_NAME_CLICK FishMateCastButton:LeftButton"] = L["Забросить удочку"]

function FishMate_ToggleMode()
    if ns.ToggleMode then ns.ToggleMode() end
end

function FishMate_TogglePanel()
    if ns.TogglePanel then ns.TogglePanel() end
end
