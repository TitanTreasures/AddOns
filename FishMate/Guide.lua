-- FishMate: гид по прокачке 1-300 и маршрут по косякам.
-- Ступени, снаряжение и приманки - по данным Classic (WoW Forever может отличаться).
-- Маршрут строится по известным косякам зоны (свои и присланные другими FishMate):
-- от ближайшего к вам, каждый следующий - ближайший из оставшихся.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

---------------------------------------------------------------------------
-- Гид
---------------------------------------------------------------------------

-- Ступени: потолок навыка, что нужно, где, как, дорога и метка на карте
-- (координаты примерные, по данным Classic)
local STEPS = {
    { cap = 75, name = L["Ученик (до 75)"], level = 5,
      where = L["Тренер рыбной ловли в любой столице (обычно у воды или рядом с кулинарией)."],
      how = L["Поговорите с тренером и выучите рыбную ловлю. Удочку продают торговцы рыболовными товарами рядом."] },
    { cap = 150, name = L["Подмастерье (до 150)"], skill = 50, level = 10,
      where = L["Тот же тренер рыбной ловли в любой столице."],
      how = L["Тренер обучит следующей ступени - это стоит немного денег."] },
    { cap = 225, name = L["Эксперт (до 225)"], skill = 125,
      where = L["Old Man Heming, Пиратская Бухта (самый юг Тернистой долины), у причалов."],
      how = L["Это не тренер: купите у него книгу Expert Fishing - The Bass and You и прочитайте её (ПКМ по книге в сумке)."],
      routeA = L["Из Штормграда на юг через Сумеречный лес в Тернистую долину и до самого её юга."],
      routeH = L["Дирижабль из Оргриммара или Подгорода до Грома'гола, оттуда на юг до самого конца Тернистой долины."],
      routeAny = L["Ещё вариант: корабль из Кабестана (Степи) прямо в Пиратскую Бухту."],
      mark = { 1434, 0.278, 0.770, "Old Man Heming" } },
    { cap = 300, name = L["Мастер (до 300)"], skill = 225,
      where = L["Нат Пэгл, на островке у восточного берега Пылевых топей, к югу от Терамора."],
      how = L["Возьмите задание \"Nat Pagle, Angler Extreme\" и поймайте 4 рыбы: Feralas Ahi, Misty Reed Mahi Mahi, Sar'theris Striker и Savage Coast Blue Sailfin."],
      routeA = L["Корабль из Гавани Менетил в Терамор, оттуда по берегу на юг."],
      routeH = L["Из Брекенволла (север Пылевых топей) вдоль берега на юго-восток."],
      mark = { 1445, 0.590, 0.604, "Nat Pagle" } },
}

local GEAR = {
    L["Удочки: Fishing Pole (тренер, торговцы) - Strong Fishing Pole +5 (торговцы рыболовными товарами) - Blump Family Fishing Pole +3 (задание в Тёмных берегах) - Darkwood Fishing Pole +15 (очень редкий улов) - Big Iron Fishing Pole +20 (редкая добыча в Пустошах) - Arcanite Fishing Pole +35 (приз турнира)."],
    L["Приманки: Shiny Bauble +25, Nightcrawlers +50, Bright Baubles +75 (у торговцев), Aquadynamic Fish Attractor +100 (инженерия). Приманка действует 10 минут."],
    L["Одежда: Lucky Fishing Hat +5 и Nat Pagle's Extreme Anglin' Boots +5 - награды за редкую рыбу турнира в Тернистой долине."],
}

local guideWin

-- Следующая ступень, которую надо выучить: (номер, навык, потолок).
-- Ступень выучена, если потолок навыка уже не меньше её потолка.
function ns.GuideCurrentStep()
    local rank, maxRank = ns.GetFishingSkill()
    if not rank then return 1, nil, nil end
    for i, st in ipairs(STEPS) do
        if (maxRank or 0) < st.cap then return i, rank, maxRank end
    end
    return #STEPS + 1, rank, maxRank
end

local GREEN, RED, GREY, GOLD = { 0.2, 1, 0.2 }, { 1, 0.35, 0.35 }, { 0.6, 0.6, 0.6 }, { 1, 0.82, 0 }

local function Faction()
    return UnitFactionGroup and UnitFactionGroup("player") or nil
end

local function Render(flow)
    local cur, rank, maxRank = ns.GuideCurrentStep()
    flow:Reset(-40)

    local learned = cur > 1 and STEPS[cur - 1] and STEPS[cur - 1].name or L["рыбная ловля не изучена"]
    if rank then
        flow:Text((L["Ваш навык: %d/%d (%s)"]):format(rank, maxRank or 0, learned), { font = "GameFontHighlight", after = 2 })
        local eta = ns.SkillETAText and ns.SkillETAText()
        if eta then flow:Text(eta, { color = GREY }) end
    end

    local st = STEPS[cur]
    flow:Header(L["|cffffd100Что делать дальше|r"])
    if not st then
        flow:Text(L["|cff33ff33Все ступени пройдены!|r"])
    else
        flow:BeginBox()
        flow:Text((L["Следующая ступень: %s"]):format(st.name), { font = "GameFontNormal", indent = 4, after = 4 })
        if st.skill then
            local ok = rank and rank >= st.skill
            flow:Text((ok and "+ " or "- ") .. (ok and (L["навык %d - есть"]):format(st.skill)
                or (L["нужен навык %d, осталось %d"]):format(st.skill, st.skill - (rank or 0))),
                { indent = 12, color = ok and GREEN or RED, after = 1 })
        end
        local level = UnitLevel and UnitLevel("player")
        if st.level then
            local ok = level and level >= st.level
            flow:Text((ok and "+ " or "- ") .. (ok and (L["уровень %d - есть"]):format(st.level)
                or (L["нужен уровень %d"]):format(st.level)), { indent = 12, color = ok and GREEN or RED, after = 1 })
        end
        flow:Gap(3)
        flow:Text("|cffffd100" .. L["Где: "] .. "|r" .. st.where, { indent = 4 })
        flow:Text("|cffffd100" .. L["Как: "] .. "|r" .. st.how, { indent = 4 })
        local faction = Faction()
        local route = (faction == "Horde" and st.routeH) or (faction == "Alliance" and st.routeA) or nil
        if route or st.routeAny then
            local text = route or ""
            if st.routeAny then text = text .. (text ~= "" and " " or "") .. st.routeAny end
            flow:Text("|cffffd100" .. L["Дорога: "] .. "|r" .. text, { indent = 4 })
        end
        if rank and st.skill and rank < st.skill then
            flow:Text((L["Пока качайте навык до %d: подойдёт любая зона из окна \"Где ловить\"."]):format(st.skill),
                { indent = 4, color = GREY })
        end
        flow:EndBox()
    end

    flow:Header(L["Все ступени:"])
    for i, s2 in ipairs(STEPS) do
        local done, now = i < cur, i == cur
        flow:Columns({
            { (done and "+" or (now and ">" or "")), 12, "CENTER", done and GREY or GREEN },
            { s2.name, 200, "LEFT", done and GREY or (now and GREEN or GOLD) },
            { done and L["изучено"] or "", 120, "LEFT", GREY },
        }, { after = 2 })
    end

    flow:Header(L["Снаряжение и приманки"])
    for _, g in ipairs(GEAR) do flow:Text(g, { after = 5 }) end
    if ns.MILESTONES then
        local parts = {}
        for _, m in ipairs(ns.MILESTONES) do
            if m[3] then table.insert(parts, m[1]) end
        end
        flow:Text(L["Лагерь рыбака (WoW Forever): навык "] .. table.concat(parts, ", ") .. " - Fish Bowl, Fishing Rack, Fishing Hut.", { after = 6 })
    end
    flow:Text(L["|cff999999Данные Classic: в WoW Forever детали могут отличаться.|r"])
    return st
end

function ns.ToggleGuide()
    if not guideWin then
        guideWin = ns.MakeWindow("FishMateGuide", 540, 500, L["Гид рыболова 1-300"])
        guideWin.body:Hide()
        guideWin.flow = ns.NewFlow(guideWin, 20, 500)
        local zones = CreateFrame("Button", nil, guideWin, "UIPanelButtonTemplate")
        zones:SetSize(140, 22)
        zones:SetPoint("BOTTOMLEFT", 18, 14)
        zones:SetText(L["Где ловить"])
        zones:SetScript("OnClick", function() ns.ToggleZones() end)
        local mark = CreateFrame("Button", nil, guideWin, "UIPanelButtonTemplate")
        mark:SetSize(220, 22)
        mark:SetPoint("LEFT", zones, "RIGHT", 8, 0)
        guideWin.mark = mark
        mark:SetScript("OnClick", function(self)
            local m = self.target
            if not m then return end
            if TomTom and TomTom.AddWaypoint then
                TomTom:AddWaypoint(m[1], m[2], m[3], { title = "FishMate: " .. m[4] })
                ns.Print((L["метка поставлена: %s (примерно)"]):format(m[4]))
            else
                if C_Map and C_Map.SetUserWaypoint and UiMapPoint then
                    pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(m[1], m[2], m[3]))
                    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
                    end
                end
                ns.Print((L["%s: %.1f, %.1f (примерно) - метка на карте мира"]):format(m[4], m[2] * 100, m[3] * 100))
                if OpenWorldMap then pcall(OpenWorldMap, m[1]) end
            end
        end)
        guideWin:SetScript("OnShow", function()
            local st = Render(guideWin.flow)
            guideWin:SetHeight(math.max(300, -guideWin.flow.y + 50))
            if st and st.mark then
                guideWin.mark.target = st.mark
                guideWin.mark:SetText((L["Метка: %s"]):format(st.mark[4]))
                guideWin.mark:Show()
            else
                guideWin.mark:Hide()
            end
        end)
    end
    if guideWin:IsShown() then guideWin:Hide() else guideWin:Show() end
end

-- для тестов: текст гида одной строкой
function ns.GuidePlainText()
    if not guideWin then ns.ToggleGuide(); ns.ToggleGuide() end
    return guideWin.flow:PlainText()
end

---------------------------------------------------------------------------
-- Маршрут по косякам
---------------------------------------------------------------------------

ns.route = nil          -- { mapID, list = { косяки по порядку } }
local routeUIDs = {}

local function ClearTomTom()
    if TomTom and TomTom.RemoveWaypoint then
        for _, uid in ipairs(routeUIDs) do pcall(TomTom.RemoveWaypoint, TomTom, uid) end
    end
    wipe(routeUIDs)
end

-- Ближайший сосед от игрока; возвращает список косяков
function ns.BuildRoute(mapID, maxPoints)
    local pools = (db.pools and db.pools[mapID]) or {}
    local px, py = ns.PlayerXY(mapID)
    px, py = px or 0.5, py or 0.5
    local left = {}
    for _, p in ipairs(pools) do if ns.PoolActive(p) then table.insert(left, p) end end
    local list = {}
    while #left > 0 and #list < (maxPoints or 12) do
        local bi, bd
        for i, p in ipairs(left) do
            local d = (p.x - px) ^ 2 + (p.y - py) ^ 2
            if not bd or d < bd then bi, bd = i, d end
        end
        local p = table.remove(left, bi)
        table.insert(list, p)
        px, py = p.x, p.y
    end
    return list
end

function ns.RouteOrder(p)
    if not ns.route then return nil end
    for i, q in ipairs(ns.route.list) do if q == p then return i end end
    return nil
end

function ns.StartRoute()
    local mapID, zoneName = ns.CurrentMap()
    if not mapID then return end
    ClearTomTom()
    local list = ns.BuildRoute(mapID)
    if #list == 0 then
        ns.route = nil
        ns.Print(L["в этой зоне ещё нет известных косяков: наведите курсор на косяк - аддон запомнит его (и получит от других FishMate)."])
        return
    end
    ns.route = { mapID = mapID, list = list }
    if TomTom and TomTom.AddWaypoint then
        for i, p in ipairs(list) do
            local ok, uid = pcall(TomTom.AddWaypoint, TomTom, mapID, p.x, p.y,
                { title = ("FishMate %d: %s"):format(i, p.name), persistent = false })
            if ok and uid then table.insert(routeUIDs, uid) end
        end
        ns.Print((L["маршрут по %d косякам в TomTom, начните с точки 1."]):format(#list))
    else
        ns.Print((L["маршрут по %d косякам (номера на карте мира):"]):format(#list))
        for i, p in ipairs(list) do
            ns.Print(("  %d. %s (%.1f, %.1f)"):format(i, p.name, p.x * 100, p.y * 100))
        end
    end
    if ns.RefreshMapLabels then ns.RefreshMapLabels() end
end

function ns.StopRoute()
    ClearTomTom()
    ns.route = nil
    if ns.RefreshMapLabels then ns.RefreshMapLabels() end
    ns.Print(L["маршрут сброшен."])
end

function ns.RouteCommand(rest)
    if rest == "stop" or rest == "off" then ns.StopRoute() else ns.StartRoute() end
end

ns.OnInit(function() db = ns.db end)
