-- FishMate: шкала заброса и "окно поклёвки".
-- Игра не сообщает о поклёвке. Зато аддон запоминает, через сколько секунд
-- после заброса вы обычно вытаскиваете рыбу, и показывает это окно на шкале.
-- Всплеск задолго до вашего окна - чаще всего клюнуло у соседа.
--
-- Ещё здесь считаются забросы, которые закончились без улова
-- (без учёта перезабросов, срывов и ранних подсечек).
--
-- Важно: только символы ASCII и кириллица - иначе шрифт игры рисует квадраты.

local _, ns = ...
local L = ns.L
local D = ns.D
local db, char

local MIN_SAMPLES = 5   -- столько уловов нужно, чтобы показать окно
local MAX_SAMPLES = 30  -- храним последние N времён улова
local DEFAULT_DURATION = 22

local cast        -- текущий или последний заброс
local castSerial = 0

local function Secret(v) return issecretvalue and issecretvalue(v) end

---------------------------------------------------------------------------
-- Статистика времени до улова
---------------------------------------------------------------------------

local function RecordCatchTime(sec)
    table.insert(db.catchTimes, sec)
    while #db.catchTimes > MAX_SAMPLES do table.remove(db.catchTimes, 1) end
end

-- Окно поклёвки: 20-й и 80-й процентили, среднее. nil, если данных мало.
function ns.CatchWindow()
    local list = db.catchTimes
    local n = #list
    if n < MIN_SAMPLES then return nil, n end
    local sorted, sum = {}, 0
    for i, v in ipairs(list) do sorted[i] = v; sum = sum + v end
    table.sort(sorted)
    local function P(q) return sorted[math.max(1, math.ceil(q * n))] end
    return { low = P(0.2), high = P(0.8), avg = sum / n, n = n }
end

-- Вызывается из Stats.lua: "escape" (сорвалась) или "early" (подсекли рано)
function ns.MarkCast(kind)
    if not cast then return end
    if kind == "escape" then cast.escaped = true end
    if kind == "early" then cast.early = true end
end

local function ChannelTimes()
    local name, _, _, startMS, endMS = UnitChannelInfo("player")
    if not name or Secret(startMS) or Secret(endMS) then return nil end
    startMS, endMS = tonumber(startMS), tonumber(endMS)
    if not startMS or not endMS or endMS <= startMS then return nil end
    return startMS / 1000, endMS / 1000
end

---------------------------------------------------------------------------
-- Шкала
---------------------------------------------------------------------------

local meter, fill, band, avgLine, title, timer, status
local hideAt

local function CreateMeter()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    meter = CreateFrame("Frame", "FishMateMeter", UIParent, template)
    meter:SetSize(270, 52)
    meter:SetFrameStrata("MEDIUM")
    meter:SetClampedToScreen(true)
    meter:SetMovable(true)
    meter:EnableMouse(true)
    meter:RegisterForDrag("LeftButton")
    meter:SetScript("OnDragStart", meter.StartMoving)
    meter:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        char.meterPos = { point, relPoint, x, y }
    end)
    if meter.SetBackdrop then
        meter:SetBackdrop({
            bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 8, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        meter:SetBackdropColor(0, 0, 0, 0.75)
    end

    title = meter:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 10, -7)
    title:SetText(L["Заброс"])

    timer = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timer:SetPoint("TOPRIGHT", -10, -7)

    local bg = meter:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", 10, -21)
    bg:SetSize(250, 10)
    bg:SetColorTexture(0.15, 0.15, 0.15, 1)
    meter.bg = bg

    band = meter:CreateTexture(nil, "ARTWORK", nil, 1)
    band:SetHeight(10)
    band:SetColorTexture(0.2, 0.9, 0.3, 0.35)

    fill = meter:CreateTexture(nil, "ARTWORK", nil, 2)
    fill:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    fill:SetHeight(10)

    avgLine = meter:CreateTexture(nil, "OVERLAY")
    avgLine:SetSize(2, 14)
    avgLine:SetColorTexture(1, 0.82, 0, 1)

    status = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 10, -35)
    status:SetWidth(250)
    status:SetJustifyH("LEFT")

    meter:ClearAllPoints()
    local pos = char.meterPos
    if pos then
        meter:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        meter:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
    end
    meter:Hide()
end

local function XFor(sec, duration)
    return math.max(0, math.min(1, sec / duration)) * 250
end

local function DrawWindow(win, duration)
    if win then
        local x1, x2 = XFor(win.low, duration), XFor(win.high, duration)
        band:ClearAllPoints()
        band:SetPoint("TOPLEFT", meter.bg, "TOPLEFT", x1, 0)
        band:SetWidth(math.max(2, x2 - x1))
        band:Show()
        avgLine:ClearAllPoints()
        avgLine:SetPoint("CENTER", meter.bg, "LEFT", XFor(win.avg, duration), 0)
        avgLine:Show()
    else
        band:Hide()
        avgLine:Hide()
    end
end

local function UpdateMeter()
    if not meter or not meter:IsShown() then return end
    local now = GetTime()
    if hideAt and now >= hideAt then
        meter:Hide()
        hideAt = nil
        return
    end
    if not cast then return end

    local duration = cast.duration or DEFAULT_DURATION
    local win, samples = ns.CatchWindow()
    DrawWindow(win, duration)

    -- заброс уже закончился: показываем итог
    if cast.result then
        fill:SetWidth(math.max(1, XFor(cast.resultTime or 0, duration)))
        if cast.result == "catch" then
            fill:SetColorTexture(0.2, 0.9, 0.3, 1)
            title:SetText(L["Улов"])
            status:SetText((L["Вытащили за %.1f с"]):format(cast.resultTime or 0))
        elseif cast.result == "missed" then
            fill:SetColorTexture(0.9, 0.3, 0.2, 1)
            title:SetText(L["Без улова"])
            status:SetText(L["Заброс закончился без улова - поклёвку пропустили или её не было"])
        elseif cast.result == "escape" then
            fill:SetColorTexture(1, 0.6, 0.1, 1)
            title:SetText(L["Сорвалась"])
            status:SetText(L["Рыба сорвалась - не хватило навыка"])
        elseif cast.result == "early" then
            fill:SetColorTexture(1, 0.6, 0.1, 1)
            title:SetText(L["Рано"])
            status:SetText(L["Подсекли без поклёвки - возможно, клевало у соседа"])
        else
            fill:SetColorTexture(0.5, 0.5, 0.5, 1)
            title:SetText(L["Заброс прерван"])
            status:SetText("")
        end
        return
    end

    local elapsed = now - cast.start
    timer:SetText((L["%.1f / %d с"]):format(elapsed, math.floor(duration + 0.5)))
    fill:SetWidth(math.max(1, XFor(elapsed, duration)))
    title:SetText(ns.modeOn and L["Заброс"] or L["Заброс (режим выкл.)"])

    if not win then
        fill:SetColorTexture(0.4, 0.7, 1, 1)
        status:SetText((L["Окно поклёвки: собираю статистику (%d из %d уловов)"]):format(samples or 0, MIN_SAMPLES))
    elseif elapsed < win.low then
        fill:SetColorTexture(0.4, 0.7, 1, 1)
        status:SetText((L["|cff99ccffРано для вас (окно %.0f-%.0f с): такой всплеск чаще у соседа|r"])
            :format(win.low, win.high))
    elseif elapsed <= win.high then
        fill:SetColorTexture(0.2, 0.9, 0.3, 1)
        status:SetText(L["|cff33ff33Ваше окно поклёвки - слушайте всплеск!|r"])
    else
        fill:SetColorTexture(1, 0.8, 0.1, 1)
        status:SetText(L["|cffffcc00Позже обычного - ещё может клюнуть|r"])
    end
end

local acc = 0
local updater = CreateFrame("Frame")
updater:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.05 then return end
    acc = 0
    local ok, err = pcall(UpdateMeter)
    if not ok then D("ошибка шкалы:", err) end
end)

local function ShowMeter()
    if not db.showMeter then return end
    if not meter then CreateMeter() end
    hideAt = nil
    meter:Show()
end

local function FinishCast(c, result)
    if c.result then return end
    c.result = result
    c.resultTime = (c.stopped or GetTime()) - c.start
    if c == cast and meter and meter:IsShown() then hideAt = GetTime() + 4 end
    ns.Fire("CAST_RESULT", result, c.resultTime)
end

---------------------------------------------------------------------------
-- События
---------------------------------------------------------------------------

ns.OnInit(function()
    db, char = ns.db, ns.char
    db.catchTimes = db.catchTimes or {}
    if db.showMeter == nil then db.showMeter = true end
end)

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit ~= "player" or not ns.IsFishingChannel() then return end
    local s, e = ChannelTimes()
    castSerial = castSerial + 1
    cast = { id = castSerial, start = s or GetTime() }
    if s and e then cast.duration = e - s; cast.ends = e end
    ShowMeter()
end)

local function OnMeterLoot(trusted)
    if not cast or cast.looted then return end
    if trusted ~= true and not (ns.IsFishingLootNow and ns.IsFishingLootNow()) then return end
    local t = GetTime() - cast.start
    if t > 60 then return end
    cast.looted = true
    if t > 0.5 then RecordCatchTime(t) end
    cast.stopped = cast.stopped or GetTime()
    FinishCast(cast, "catch")
end
ns.On("LOOT_READY", function() OnMeterLoot() end)
ns.On("LOOT_OPENED", function() OnMeterLoot() end)
ns.Listen("CATCH", function() OnMeterLoot(true) end) -- улов, посчитанный по сообщению в чате

ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if unit ~= "player" or not cast or cast.stopped then return end
    local c = cast
    c.stopped = GetTime()
    -- добыча может прийти чуть позже конца заброса (а по сообщению в чате - ещё позже) - подождём
    C_Timer.After(1.2, function()
        if c.looted or c.result then return end
        if c.escaped then FinishCast(c, "escape"); return end
        if c.early then FinishCast(c, "early"); return end
        -- сразу начался новый заброс - это перезаброс, а не пропуск
        if cast ~= c and cast and cast.start - c.stopped < 1 then
            FinishCast(c, "recast")
            return
        end
        FinishCast(c, "missed")
        local s = ns.ActiveSession()
        if s then s.missed = (s.missed or 0) + 1 end
        local z = ns.ZoneStats()
        z.missed = (z.missed or 0) + 1
        D("заброс без улова")
    end)
end)

ns.On("PLAYER_REGEN_DISABLED", function()
    if meter and meter:IsShown() then hideAt = GetTime() end
end)

function ns.ToggleMeter(arg)
    if arg == "reset" then
        wipe(db.catchTimes)
        ns.Print(L["статистика окна поклёвки очищена."])
        return
    end
    db.showMeter = not db.showMeter
    if not db.showMeter and meter then meter:Hide() end
    ns.Print(L["шкала заброса: "] .. (db.showMeter and L["вкл"] or L["выкл"]))
end

function ns.CatchTimeText()
    local win, n = ns.CatchWindow()
    if not win then return (L["Окно поклёвки: нужно ещё %d улов(а)"]):format(MIN_SAMPLES - (n or 0)) end
    return (L["Окно поклёвки: %.0f-%.0f с, в среднем %.1f с (по %d уловам)"]):format(win.low, win.high, win.avg, win.n)
end

-- Текущие заголовок и строка состояния шкалы (для журнала и проверок)
function ns.MeterText()
    return title and title:GetText(), status and status:GetText()
end

-- Окно настроек выключило шкалу
function ns.ApplyMeterSetting()
    if not db.showMeter and meter then meter:Hide() end
end
