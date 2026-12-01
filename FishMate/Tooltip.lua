-- FishMate: подсказка на любой рыбе - в сумке, на аукционе, в чате.
-- Где ловится, с какого навыка без срывов, сколько вы поймали и почём продаётся.
local _, ns = ...
local L = ns.L
local data = ns.data
local db

local index -- ID предмета -> { { mapID, chance }, ... } по убыванию шанса

local function BuildIndex()
    index = {}
    for mapID, tables in pairs(data.FISHDB or {}) do
        local best = {}
        for _, t in ipairs(tables) do
            for _, r in ipairs(ns.ResolveRows(t.rows)) do
                if r.id and not r.quest and r.chance and r.chance > 0 then
                    if not best[r.id] or r.chance > best[r.id] then best[r.id] = r.chance end
                end
            end
        end
        for id, chance in pairs(best) do
            index[id] = index[id] or {}
            table.insert(index[id], { mapID = mapID, chance = chance })
        end
    end
    for _, list in pairs(index) do
        table.sort(list, function(a, b) return a.chance > b.chance end)
    end
end

local function MapName(mapID)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return info and info.name
end

local function CaughtCount(id)
    local n = 0
    for _, z in pairs(db.catches or {}) do
        n = n + ((z.items and z.items[id]) or 0)
    end
    return n
end

local function ChanceText(c)
    if c < 1 then return ("%.1f%%"):format(c) end
    return ("%d%%"):format(math.floor(c + 0.5))
end

-- Строки подсказки: коротко, подробности - с зажатым Shift.
-- Элемент: { левый текст, правый текст или nil, r, g, b }
function ns.FishTooltipLines(id, detailed)
    if not id or not db then return {} end
    if not index then BuildIndex() end
    local where = index[id]
    local caught = CaughtCount(id)
    local cook = ns.CookSummary and ns.CookSummary(id)
    if not where and caught == 0 and not cook then return {} end
    if detailed == nil then detailed = IsShiftKeyDown and IsShiftKeyDown() or false end
    local lines = {}
    local function Add(left, right, r, g, b) table.insert(lines, { left, right, r or 1, g or 1, b or 1 }) end
    local hasMore = false

    Add("|cff33ccffFishMate|r", caught > 0 and ("|cffffffff" .. (L["поймано: %d"]):format(caught) .. "|r") or nil)

    -- где ловится: 2 зоны (по Shift - 4) и навык без срывов
    if where then
        local parts, minSkill = {}, nil
        local limit = detailed and 4 or 2
        for _, w in ipairs(where) do
            local name = MapName(w.mapID)
            if name and #parts < limit then table.insert(parts, name .. " " .. ChanceText(w.chance)) end
            local base = data.ZONE_BASE[w.mapID]
            if base and (not minSkill or base + 95 < minSkill) then minSkill = base + 95 end
        end
        if #where > 2 then hasMore = true end
        if #parts > 0 then Add(L["Ловится: "] .. table.concat(parts, ", "), nil, 0.8, 0.8, 0.8) end
        if minSkill then
            local skill = ns.EffectiveSkill and ns.EffectiveSkill()
            local ok = skill and skill >= minSkill
            Add((L["Без срывов с навыка %d"]):format(math.max(1, minSkill)), nil,
                ok and 0.3 or 1, ok and 1 or 0.6, 0.3)
        end
    elseif cook and cook.hint then
        Add(L["Ловится: "] .. cook.hint, nil, 0.8, 0.8, 0.8)
    end

    -- что выгоднее: одна строка
    if cook and cook.advice then
        local c = cook.advice[2]
        Add(cook.advice[1], nil, c[1], c[2], c[3])
    end

    -- цена аукциона - только если её не показывает сам Auctionator
    if not (ns.HasAuctionator and ns.HasAuctionator()) then
        local ah = ns.AuctionPrice(id)
        if ah then Add(L["Аукцион: "] .. ns.Money(ah), nil, 0.8, 0.8, 0.8) end
    end

    -- подробности
    local more = {}
    if cook then for _, l in ipairs(cook.details) do table.insert(more, l) end end
    if caught > 0 then
        if ns.MasteryText and (ns.ItemQuality(id) or 1) ~= 0 then table.insert(more, { ns.MasteryText(caught), { 1, 0.82, 0 } }) end
        local hour = ns.BestHourText and ns.BestHourText(id)
        if hour then table.insert(more, { hour, { 0.65, 0.65, 0.65 } }) end
        local top = ns.TopZonesFor and ns.TopZonesFor(id, 3)
        if top and #top > 0 then table.insert(more, { L["Вы ловили: "] .. table.concat(top, ", "), { 0.65, 0.65, 0.65 } }) end
    end
    if #more > 0 then hasMore = true end
    if detailed then
        for _, l in ipairs(more) do Add(l[1], nil, l[2][1], l[2][2], l[2][3]) end
    elseif hasMore then
        Add(L["Shift - подробнее"], nil, 0.5, 0.5, 0.5)
    end
    return lines
end

local function Decorate(tooltip, id)
    if not db or not db.fishTooltip or not id then return end
    if issecretvalue and issecretvalue(id) then return end
    -- окно предмета по клику в чате - закреплённое, его читают внимательно: сразу подробно
    -- (Shift на нём не обновляется - игра не перерисовывает это окно)
    local detailed = nil
    if ItemRefTooltip and tooltip == ItemRefTooltip then detailed = true end
    local lines = ns.FishTooltipLines(id, detailed)
    if #lines == 0 then return end
    tooltip.fishMateItem = id
    for _, l in ipairs(lines) do
        if l[2] then
            tooltip:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1)
        else
            tooltip:AddLine(l[1], l[3], l[4], l[5], true)
        end
    end
    tooltip:Show()
end

local function IdFromLink(link)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Подсказка сейчас показывает рыбу, к которой мы дописали строки?
-- Другие подсказки (игроки, значки карты, задания) не трогаем вовсе: в них бывают
-- закрытые значения, и перерисовка из аддона ломает код игры.
local function ShowsOurItem(tt)
    if not (tt and tt:IsShown() and tt.fishMateItem) then return false end
    if tt.GetTooltipData then
        local ok, data = pcall(tt.GetTooltipData, tt)
        if not ok or type(data) ~= "table" then return false end
        if issecretvalue and (issecretvalue(data) or issecretvalue(data.type) or issecretvalue(data.id)) then return false end
        if Enum and Enum.TooltipDataType and data.type ~= Enum.TooltipDataType.Item then return false end
        if data.id ~= tt.fishMateItem then return false end
    end
    return true
end

-- зажали или отпустили Shift - перерисовать подсказку нашей рыбы
ns.On("MODIFIER_STATE_CHANGED", function(key)
    if type(key) == "string" and not key:find("SHIFT") then return end
    if ShowsOurItem(GameTooltip) and GameTooltip.RefreshData then pcall(GameTooltip.RefreshData, GameTooltip) end
end)

ns.OnInit(function()
    db = ns.db
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            tt:HookScript("OnTooltipCleared", function(self) self.fishMateItem = nil end)
            tt:HookScript("OnHide", function(self) self.fishMateItem = nil end)
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, info)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
            local id = info and info.id
            pcall(Decorate, tooltip, id)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    pcall(Decorate, self, IdFromLink(link))
                end)
            end
        end
    end
end)
