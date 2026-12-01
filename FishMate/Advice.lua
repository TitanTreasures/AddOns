-- FishMate: советы.
-- 1) Что ловится сейчас: время суток и сезон по серверу (данные Classic;
--    в Forever Blizzard могла что-то поменять).
--    Nightfin Snapper: 00-06 лучше всего, 06-12 и 18-24 бывает, 12-18 не клюёт.
--    Sunscale Salmon: 12-18 лучше всего, 06-12 и 18-24 бывает, 00-06 не клюёт.
--    Winter Squid: с 23 сентября по 19 марта; Summer Bass: остальное время года.
--    Обоим лучше днём (12-18), ночью (00-06) не клюют.
-- 2) Куда идти качать навык: зоны, где рыба не срывается, по шансу и расстоянию.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local db
local zonesWin

local NIGHTFIN, SUNSCALE, SQUID, BASS = 13759, 13760, 13755, 13756

local function Name(id, fallback)
    return ns.ItemName(id) or fallback
end

-- Серверное время: часы, минуты, месяц, день
local function ServerTime()
    local h, m
    if GetGameTime then h, m = GetGameTime() end
    local month, day
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, t = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and t then month, day = t.month, t.monthDay end
    end
    if not month then
        local d = date("*t")
        month, day = d.month, d.day
    end
    return h or 12, m or 0, month, day
end

-- Сезон: true, если сейчас время Winter Squid
local function IsSquidSeason(month, day)
    if month >= 10 or month <= 2 then return true end
    if month == 9 then return day >= 23 end
    if month == 3 then return day <= 19 end
    return false
end

local PERIOD_NAMES = { L["ночь (00-06)"], L["утро (06-12)"], L["день (12-18)"], L["вечер (18-24)"] }

function ns.TimeAdvice()
    local h, m, month, day = ServerTime()
    local period = math.floor(h / 6) + 1
    local lines = {}
    local nightfin, sunscale = Name(NIGHTFIN, "Nightfin Snapper"), Name(SUNSCALE, "Sunscale Salmon")
    local short

    if period == 1 then
        table.insert(lines, nightfin .. L[" - лучшее время"])
        table.insert(lines, sunscale .. L[" - не клюёт"])
        short = nightfin .. L[" - лучшее время"]
    elseif period == 3 then
        table.insert(lines, sunscale .. L[" - лучшее время"])
        table.insert(lines, nightfin .. L[" - не клюёт"])
        short = sunscale .. L[" - лучшее время"]
    else
        table.insert(lines, nightfin .. L[" и "] .. sunscale .. L[" - обе клюют"])
        short = L["Nightfin и Sunscale клюют"]
    end

    local squid = IsSquidSeason(month, day)
    local seasonal = squid and Name(SQUID, "Winter Squid") or Name(BASS, "Summer Bass")
    local untilText = squid and L["до 19 марта"] or L["до 22 сентября"]
    local seasonLine = (L["Сезон: %s (%s)"]):format(seasonal, untilText)
    if period == 1 then
        seasonLine = seasonLine .. L[", но ночью не клюёт"]
    elseif period == 3 then
        seasonLine = seasonLine .. L[", сейчас лучшее время"]
    end
    table.insert(lines, seasonLine)

    -- до смены периода
    local minutesLeft = (period * 6 - h) * 60 - m
    local header = (L["Сервер %02d:%02d, %s, смена через %s"]):format(h, m, PERIOD_NAMES[period],
        ns.FormatDuration(minutesLeft * 60))
    return header, lines, short .. L["; сезон: "] .. seasonal
end

---------------------------------------------------------------------------
-- Куда идти качать навык
---------------------------------------------------------------------------

local function ZoneCenter(mapID)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(0.5, 0.5))
    if not ok or not continent or not pos then return nil end
    local x, y = pos:GetXY()
    return continent, x, y
end

local function MapName(mapID)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return (info and info.name) or (L["зона "] .. mapID)
end

-- Столицы фракций: чужие в списке не показываем
local ENEMY_CAPITALS = {
    Alliance = { [1453] = true, [1455] = true, [1457] = true }, -- Штормград, Стальгорн, Дарнас
    Horde    = { [1454] = true, [1456] = true, [1458] = true }, -- Оргриммар, Громовой Утёс, Подгород
}

-- Список зон: { mapID, name, base, noMiss, chance, dist, otherContinent }
function ns.SuggestZones(minChance)
    local effective = ns.EffectiveSkill()
    if not effective then return {} end
    local mapID = ns.CurrentMap()
    local pc, px, py
    if mapID then
        local x, y = ns.PlayerXY(mapID)
        if x and C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local ok, c, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
            if ok and c and pos then pc = c; px, py = pos:GetXY() end
        end
    end

    local list = {}
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local enemy = (faction == "Alliance" and ENEMY_CAPITALS.Horde) or (faction == "Horde" and ENEMY_CAPITALS.Alliance) or {}
    for zoneID, base in pairs(data.ZONE_BASE) do
      if not enemy[zoneID] then
        local chance = math.max(0, math.min(1, (effective - base) * 0.01 + 0.05))
        if chance >= (minChance or 0.75) then
            local entry = { mapID = zoneID, name = MapName(zoneID), base = base, noMiss = base + 95, chance = chance }
            local c, x, y = ZoneCenter(zoneID)
            if pc and c == pc then
                entry.dist = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
            elseif pc and c then
                entry.otherContinent = true
            end
            table.insert(list, entry)
        end
      end
    end
    -- выше сложность зоны (лучше рыба), потом шанс, потом ближе
    table.sort(list, function(a, b)
        local aFull, bFull = a.chance >= 1, b.chance >= 1
        if aFull ~= bFull then return aFull end
        if a.base ~= b.base then return a.base > b.base end
        local ad, bd = a.dist or math.huge, b.dist or math.huge
        return ad < bd
    end)
    return list
end

local function DistText(e)
    if e.dist then
        if e.dist < 1000 then return (L["%d ярдов"]):format(math.floor(e.dist)) end
        return (L["%.1f тыс. ярдов"]):format(e.dist / 1000)
    end
    if e.otherContinent then return L["другой континент"] end
    return ""
end

local GREEN, YELLOW, GREY = { 0.2, 1, 0.2 }, { 1, 0.9, 0.2 }, { 0.65, 0.65, 0.65 }

-- Сколько секунд уходит на один заброс: ваше среднее время поклёвки + подсечка и сбор
function ns.CastCycleSeconds()
    local win = ns.CatchWindow and ns.CatchWindow()
    return (win and win.avg or 10) + 3.5
end

-- Ожидаемая выручка с одного улова по таблице зоны: (медь, доля улова с известной ценой)
local function ZoneValue(mapID)
    local tables = data.FISHDB and data.FISHDB[mapID]
    if not tables then return nil end
    local t = tables[1]
    for _, tt in ipairs(tables) do if not tt.spots then t = tt; break end end
    local value, known = 0, 0
    for _, r in ipairs(ns.ResolveRows(t.rows)) do
        if not r.quest and r.chance and r.chance > 0 then
            local price = r.id and ns.PriceOf(r.id) or 0
            if price > 0 then
                value = value + price * r.chance / 100
                known = known + r.chance
            end
        end
    end
    return value, math.min(100, known)
end

-- Зоны по золоту в час для вашего навыка. Срывы учтены: сорвалась - время потеряно.
function ns.ProfitZones()
    local list = {}
    local cycle = ns.CastCycleSeconds()
    for _, e in ipairs(ns.SuggestZones(0.5)) do
        local value, known = ZoneValue(e.mapID)
        if value and value > 0 then
            e.perCatch = value
            e.known = known
            e.perHour = value * e.chance * 3600 / cycle
            table.insert(list, e)
        end
    end
    table.sort(list, function(a, b) return a.perHour > b.perHour end)
    return list, cycle
end

local zonesMode = "skill"

local function CreateZonesWindow()
    zonesWin = ns.MakeWindow("FishMateZones", 530, 420, L["Куда идти качать навык"])
    zonesWin.body:Hide()
    zonesWin.flow = ns.NewFlow(zonesWin, 20, 470)
    zonesWin.buttons = {}
    local function Tab(text, x, mode)
        local b = CreateFrame("Button", nil, zonesWin, "UIPanelButtonTemplate")
        b:SetSize(130, 20)
        b:SetPoint("TOPLEFT", zonesWin, "TOPLEFT", x, -32)
        b:SetText(text)
        b:SetScript("OnClick", function() zonesMode = mode; ns.RefreshZones() end)
        return b
    end
    zonesWin.tabSkill = Tab(L["Для навыка"], 20, "skill")
    zonesWin.tabMoney = Tab(L["Для заработка"], 154, "money")
    zonesWin:SetScript("OnShow", function() ns.RefreshZones() end)
end

local function MarkButton(i)
    local b = zonesWin.buttons[i]
    if not b then
        b = CreateFrame("Button", nil, zonesWin, "UIPanelButtonTemplate")
        b:SetSize(64, 18)
        b:SetText(L["Метка"])
        b:SetFrameLevel((zonesWin:GetFrameLevel() or 1) + 3)
        zonesWin.buttons[i] = b
    end
    return b
end

-- Подсказка при наведении на зону: что ловится в открытой воде и с каким шансом
local function ItemName(id, en)
    if not id then return en end
    local name = ns.ItemName(id)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return en
    end
    local quality = ns.ItemQuality(id)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c and c.hex then return c.hex .. name .. "|r" end
    return name
end

local function ChanceText(c)
    if not c then return "?" end
    if c < 0.1 then return "<0.1%" end
    if c < 1 then return ("%.1f%%"):format(c) end
    return ("%d%%"):format(math.floor(c + 0.5))
end

function ns.ZoneLootLines(mapID)
    local tables = data.FISHDB and data.FISHDB[mapID]
    if not tables then return nil end
    local t, spots = nil, 0
    for _, tt in ipairs(tables) do
        if tt.spots then spots = spots + 1 elseif not t then t = tt end
    end
    t = t or tables[1]
    local lines = {}
    for _, r in ipairs(ns.ResolveRows(t.rows)) do
        if not r.quest then
            local price = r.id and ns.PriceOf(r.id) or 0
            table.insert(lines, { ItemName(r.id, r.en), ChanceText(r.chance), price })
        end
    end
    return lines, spots > 0, t.partial
end

local function ShowZoneTip(owner, e)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(e.name, 1, 0.82, 0)
    local lines, hasSpots, partial = ns.ZoneLootLines(e.mapID)
    if not lines then
        GameTooltip:AddLine(L["Этой зоны пока нет в базе."], 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(L["Что ловится в открытой воде:"], 0.7, 0.7, 0.7)
        local MAX = 14
        for i, l in ipairs(lines) do
            if i > MAX then
                GameTooltip:AddLine((L["и ещё %d"]):format(#lines - MAX), 0.6, 0.6, 0.6)
                break
            end
            local right = l[2]
            if l[3] and l[3] > 0 then right = ns.Money(l[3]) .. "  " .. right end
            GameTooltip:AddDoubleLine(l[1], right, 1, 1, 1, 1, 1, 1)
        end
        if partial then GameTooltip:AddLine(L["|cffffcc00В базе для этого места не все строки.|r"], 1, 1, 1, true) end
        if hasSpots then
            GameTooltip:AddLine(L["В некоторых местах зоны улов другой - на месте смотрите \"Что тут ловится\"."], 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:Show()
end

local function PlaceHit(n, e, top, bottom, width)
    zonesWin.hits = zonesWin.hits or {}
    local h = zonesWin.hits[n]
    if not h then
        h = CreateFrame("Frame", nil, zonesWin)
        h:EnableMouse(true)
        h:SetFrameLevel((zonesWin:GetFrameLevel() or 1) + 1)
        h.bg = h:CreateTexture(nil, "BACKGROUND")
        h.bg:SetAllPoints()
        h.bg:SetColorTexture(1, 1, 1, 0.08)
        h.bg:Hide()
        h:SetScript("OnLeave", function(self) self.bg:Hide(); GameTooltip:Hide() end)
        zonesWin.hits[n] = h
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", zonesWin, "TOPLEFT", 16, top + 1)
    h:SetSize(width, math.max(14, top - bottom))
    h:SetScript("OnEnter", function(self) self.bg:Show(); ShowZoneTip(self, e) end)
    h:Show()
    return n + 1
end

local function PlaceMark(n, e, top, x)
    if not (TomTom and TomTom.AddWaypoint) then return n end
    n = n + 1
    local b = MarkButton(n)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", zonesWin, "TOPLEFT", x, top + 2)
    b:SetScript("OnClick", function()
        TomTom:AddWaypoint(e.mapID, 0.5, 0.5, { title = "FishMate: " .. e.name })
    end)
    b:Show()
    return n
end

local function RenderSkill(flow, effective)
    flow:Text(effective
        and (L["Ваш навык с бонусами: %d. Рост навыка не зависит от зоны, а срывы его тормозят - лучше всего зоны с шансом 100%%. Данные зон - Classic."]):format(effective)
        or L["Навык рыбной ловли не найден."], { color = GREY, after = 2 })
    flow:Text(L["Наведите на зону - покажу, что там ловится и с каким шансом."], { color = GREY, after = 6 })
    local list = ns.SuggestZones()
    local cols = { 170, 50, 80, 90 }
    local function Row(e, color)
        return {
            { e.name, cols[1], "LEFT", color },
            { math.floor(e.chance * 100) .. "%", cols[2], "RIGHT", color },
            { tostring(e.noMiss), cols[3], "CENTER" },
            { DistText(e), cols[4], "LEFT", GREY },
        }
    end
    local n, shownFull, shownAlmost, hits = 0, 0, 0, 1
    for pass = 1, 2 do
        local title = pass == 1 and L["Без срывов"] or L["Почти без срывов"]
        local first = true
        for _, e in ipairs(list) do
            local full = e.chance >= 1
            if (pass == 1) == full and ((pass == 1 and shownFull < 8) or (pass == 2 and shownAlmost < 4)) then
                if first then
                    flow:Header(title)
                    flow:Columns({ { L["Зона"], cols[1] }, { L["Шанс"], cols[2], "RIGHT" },
                        { L["Без срывов с"], cols[3], "CENTER" }, { L["Расстояние"], cols[4] } },
                        { font = "GameFontNormalSmall", after = 4 })
                    first = false
                end
                local top = flow:Columns(Row(e, full and GREEN or YELLOW), { minHeight = 18 })
                hits = PlaceHit(hits, e, top, flow.y + 2, 400)
                n = PlaceMark(n, e, top, 20 + 170 + 50 + 80 + 90 + 24)
                if full then shownFull = shownFull + 1 else shownAlmost = shownAlmost + 1 end
            end
        end
    end
    if #list == 0 then flow:Text(L["Навык рыбной ловли не найден."]) end
end

local function RenderMoney(flow, effective)
    if not effective then flow:Text(L["Навык рыбной ловли не найден."]); return end
    local list, cycle = ns.ProfitZones()
    flow:Text((L["Оценка по таблицам улова и ценам (аукцион, иначе торговец), один заброс - около %d с. Срывы учтены. Обновите цены кнопкой \"Цены\" у аукциониста - оценка станет точнее."])
        :format(math.floor(cycle + 0.5)), { color = GREY, after = 2 })
    flow:Text(L["Наведите на зону - покажу, что там ловится и с каким шансом."], { color = GREY, after = 6 })
    if #list == 0 then
        flow:Text(L["Пока не из чего считать: цены неизвестны. Откройте аукцион и нажмите \"Цены\"."])
        return
    end
    flow:Header(L["Выгоднее всего"])
    local cols = { 150, 44, 74, 84, 56 }
    flow:Columns({ { L["Зона"], cols[1] }, { L["Шанс"], cols[2], "RIGHT" }, { L["За улов"], cols[3], "RIGHT" },
        { L["В час"], cols[4], "RIGHT" }, { L["Цены"], cols[5], "RIGHT" } }, { font = "GameFontNormalSmall", after = 4 })
    local n, hits = 0, 1
    for i = 1, math.min(10, #list) do
        local e = list[i]
        local color = e.chance >= 1 and GREEN or YELLOW
        local top = flow:Columns({
            { e.name, cols[1], "LEFT", color },
            { math.floor(e.chance * 100) .. "%", cols[2], "RIGHT", color },
            { ns.Money(math.floor(e.perCatch)), cols[3], "RIGHT" },
            { ns.Money(math.floor(e.perHour)), cols[4], "RIGHT" },
            { math.floor(e.known) .. "%", cols[5], "RIGHT", e.known < 60 and YELLOW or GREY },
        }, { minHeight = 18 })
        hits = PlaceHit(hits, e, top, flow.y + 2, 430)
        n = PlaceMark(n, e, top, 20 + 150 + 44 + 74 + 84 + 56 + 26)
    end
    flow:Gap(4)
    flow:Text(L["\"Цены\" - какая доля улова уже оценена. Чем меньше, тем грубее оценка."], { color = GREY })
end

function ns.RefreshZones()
    if not zonesWin then return end
    local flow = zonesWin.flow
    flow:Reset(-62)
    for _, b in ipairs(zonesWin.buttons) do b:Hide() end
    for _, h in ipairs(zonesWin.hits or {}) do h:Hide() end
    local money = zonesMode == "money"
    if zonesWin.titleText then
        zonesWin.titleText:SetText(money and L["Где ловить ради денег"] or L["Куда идти качать навык"])
    end
    if money then zonesWin.tabMoney:LockHighlight(); zonesWin.tabSkill:UnlockHighlight()
    else zonesWin.tabSkill:LockHighlight(); zonesWin.tabMoney:UnlockHighlight() end
    local effective = ns.EffectiveSkill()
    if money then RenderMoney(flow, effective) else RenderSkill(flow, effective) end
    zonesWin:SetHeight(math.max(200, -flow.y + 24))
end

function ns.ToggleZones(mode)
    if not zonesWin then CreateZonesWindow() end
    if mode then
        zonesMode = mode
        if zonesWin:IsShown() then ns.RefreshZones() else zonesWin:Show() end
        return
    end
    if zonesWin:IsShown() then zonesWin:Hide() else zonesWin:Show() end
end

ns.OnInit(function() db = ns.db end)
