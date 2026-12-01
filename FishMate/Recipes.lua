-- FishMate: рецепты и подсказки.
-- Дописывает в подсказку сырой рыбы, блюда и рецепта: цены (аукцион и торговец),
-- навык кулинарии, ближайшего продавца рецепта и где ловится рыба.
-- Подсказка появляется везде, где есть ссылка на предмет: в сумке, в чате, в окне статистики.

local _, ns = ...
local TR = ns.L
local data = ns.data
local D = ns.D
local db

local WHITE = { 1, 1, 1 }
local GREY  = { 0.65, 0.65, 0.65 }
local GOLD  = { 1, 0.82, 0 }
local GREEN = { 0.4, 1, 0.4 }

local FACTION_TEXT = { A = TR["Альянс"], H = TR["Орда"], N = TR["нейтральный"] }

---------------------------------------------------------------------------
-- Навык кулинарии и проверка рецепта
---------------------------------------------------------------------------

function ns.GetCookingSkill()
    return ns.GetSkillByName(ns.SpellName(2550) or TR["Кулинария"], "cooking")
end

-- true - рецепт называется как блюдо; false - не совпадает; nil - данных ещё нет
function ns.RecipeVerified(dishID)
    local r = data.RECIPES[dishID]
    if not r then return false end
    local recipeName, dishName = ns.ItemName(r.recipe), ns.ItemName(dishID)
    if not recipeName or not dishName then return nil end
    -- "Рецепт: каменная треска" vs "Каменная треска": регистр первой буквы может отличаться,
    -- а string.lower не работает с кириллицей - сравниваем без первого символа
    local rest = dishName:match("^[%z\1-\127\194-\244][\128-\191]*(.*)$") or dishName
    return recipeName:find(rest, 1, true) ~= nil
end

---------------------------------------------------------------------------
-- Ближайший продавец
---------------------------------------------------------------------------

local function WorldPos(mapID, x, y)
    if not (mapID and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if not ok or not continent or not pos then return nil end
    local wx, wy = pos:GetXY()
    return continent, wx, wy
end

local function MapName(mapID)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return (info and info.name) or "?"
end

function ns.PlayerFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return nil
end

-- Продавцы вашей фракции (и нейтральные), ближайший первым.
-- Если вашей фракции нет совсем - вернёт всех, второй результат = false.
function ns.SortedVendors(keys)
    local myF = ns.PlayerFaction()
    local mapID = ns.CurrentMap()
    local px, py = ns.PlayerXY(mapID)
    local pc, pwx, pwy
    if mapID and px then pc, pwx, pwy = WorldPos(mapID, px, py) end

    local function Collect(filter)
        local list = {}
        for _, key in ipairs(keys) do
            local v = data.VENDORS[key]
            if v and (not filter or not myF or v.f == "N" or v.f == myF) then
                local dist, otherContinent
                if pc then
                    local vc, vx, vy = WorldPos(v.map, (v.x or 50) / 100, (v.y or 50) / 100)
                    if vc == pc then
                        dist = math.sqrt((vx - pwx) ^ 2 + (vy - pwy) ^ 2)
                    elseif vc then
                        otherContinent = true
                    end
                end
                if not dist and v.map == mapID then dist = 0 end
                table.insert(list, { v = v, dist = dist, otherContinent = otherContinent })
            end
        end
        table.sort(list, function(a, b)
            if a.dist and b.dist then return a.dist < b.dist end
            return a.dist ~= nil and b.dist == nil
        end)
        return list
    end

    local list = Collect(true)
    if #list > 0 then return list, true end
    return Collect(false), false
end

function ns.VendorText(entry, showFaction)
    local v = entry.v
    local pos = v.x and (" (%.1f, %.1f)"):format(v.x, v.y) or ""
    local text = ("%s - %s%s"):format(v.name, MapName(v.map), pos)
    if v.where then text = text .. ", " .. v.where end
    if showFaction then text = text .. " [" .. (FACTION_TEXT[v.f] or "?") .. "]" end
    if entry.dist then
        if entry.dist < 1 then
            text = text .. TR[", в этой зоне"]
        elseif entry.dist < 1000 then
            text = text .. (TR[", ~%d ярдов"]):format(math.floor(entry.dist))
        else
            text = text .. (TR[", ~%.1f тыс. ярдов"]):format(entry.dist / 1000)
        end
    elseif entry.otherContinent then
        text = text .. TR[", на другом континенте"]
    end
    return text
end

---------------------------------------------------------------------------
-- Строки подсказки
---------------------------------------------------------------------------

local function PriceLine(id)
    local ah = ns.AuctionPrice(id)
    local sell = ns.ItemSellPrice(id)
    return (TR["аукцион %s, торговец %s"])
        :format(ah and ns.Money(ah) or "-", (sell and sell > 0) and ns.Money(sell) or "-")
end

local function AddRecipeInfo(L, dishID)
    local r = data.RECIPES[dishID]
    if not r then return end

    local cook = ns.GetCookingSkill()
    local skillText = (TR["кулинария %d"]):format(r.skill)
    if cook then
        local color = (cook >= r.skill) and "|cff33ff33" or "|cffff6666"
        skillText = skillText .. (TR[" %s(у вас %d)|r"]):format(color, cook)
    end

    local verified = ns.RecipeVerified(dishID)
    local recipeRef = (verified ~= false) and ns.ItemLink(r.recipe) or TR["рецепт"]
    L(TR["Рецепт: "] .. recipeRef .. ", " .. skillText ..
        (r.price and (TR[", у продавца "] .. ns.Money(r.price)) or ""), GOLD)

    local ah = ns.AuctionPrice(r.recipe)
    if ah then L(TR["Рецепт на аукционе: "] .. ns.Money(ah)) end

    local vendors, ownFaction = ns.SortedVendors(r.vendors)
    if #vendors == 0 then return end
    if ownFaction then
        L(TR["Ближайший продавец: "] .. ns.VendorText(vendors[1]))
        if #vendors > 1 then
            L((TR["Ещё продавцов: %d (подробнее - в подсказке рецепта)"]):format(#vendors - 1), GREY)
        end
    else
        L(TR["Ваша фракция рецепт не продаёт. Продавцы: "] .. ns.VendorText(vendors[1], true), GREY)
    end
end

local function AddFishHint(L, rawID)
    local hint = data.FISH_HINTS[rawID]
    if hint then L(TR["Ловится: "] .. hint .. TR[" (ориентир)"], GREY) end
    local top = ns.TopZonesFor(rawID, 2)
    if #top > 0 then L(TR["Вы ловили: "] .. table.concat(top, ", "), GREY) end
end

local function AddAdvice(L, rawID, dishID)
    local rawP = ns.AuctionPrice(rawID)
    local dishP = ns.AuctionPrice(dishID)
    if rawP and dishP then
        if dishP > rawP then
            L(TR["Выгоднее приготовить: +"] .. ns.Money(dishP - rawP) .. TR[" за шт."], GREEN)
        else
            L(TR["Выгоднее продать сырой: блюдо дешевле на "] .. ns.Money(rawP - dishP), GREEN)
        end
    elseif ns.ahOpen then
        L(TR["Нажмите \"Цены\" на панели FishMate, чтобы сравнить цены"], GREY)
    end
end

-- Возвращает список строк { текст, цвет } или nil, если предмет не про рыбу
-- Ваш улов: сколько поймано, мастерство, лучший час
local function CatchLines(id, lines)
    local total = ns.CaughtTotals and ns.CaughtTotals()[id]
    if not total or total == 0 then return end
    table.insert(lines, { (TR["Поймано вами: %d"]):format(total), GREEN })
    if ns.MasteryText and (ns.ItemQuality(id) or 1) ~= 0 then table.insert(lines, { ns.MasteryText(total), GOLD }) end
    local hour = ns.BestHourText and ns.BestHourText(id)
    if hour then table.insert(lines, { hour, GREY }) end
end

function ns.BuildItemInfo(id)
    local lines = ns.BuildRecipeInfo(id) or {}
    CatchLines(id, lines)
    if #lines == 0 then return nil end
    return lines
end

function ns.BuildRecipeInfo(id)
    local lines = {}
    local function L(text, color) table.insert(lines, { text, color or WHITE }) end

    local dish = data.COOK[id]
    local raw = data.DISH_TO_RAW[id]
    local recipeDish = data.RECIPE_TO_DISH[id]

    if dish then
        -- сырая рыба
        L(TR["Цена: "] .. PriceLine(id))
        L(TR["Готовится: "] .. ns.ItemLink(dish) .. " - " .. PriceLine(dish))
        AddAdvice(L, id, dish)
        AddRecipeInfo(L, dish)
        AddFishHint(L, id)
    elseif raw then
        -- блюдо
        L(TR["Цена: "] .. PriceLine(id))
        L(TR["Из: "] .. ns.ItemLink(raw) .. " - " .. PriceLine(raw))
        AddAdvice(L, raw, id)
        AddRecipeInfo(L, id)
        AddFishHint(L, raw)
    elseif recipeDish then
        -- предмет-рецепт
        local r = data.RECIPES[recipeDish]
        L((TR["Учит готовить: %s (кулинария %d)"]):format(ns.ItemLink(recipeDish), r.skill), GOLD)
        if r.price then L(TR["У продавца: "] .. ns.Money(r.price)) end
        local ah = ns.AuctionPrice(id)
        if ah then L(TR["На аукционе: "] .. ns.Money(ah)) end
        local vendors, ownFaction = ns.SortedVendors(r.vendors)
        L(ownFaction and TR["Где купить (ближайшие первыми):"] or TR["Ваша фракция не продаёт. Продавцы:"], GOLD)
        for i = 1, math.min(5, #vendors) do
            L("  " .. ns.VendorText(vendors[i], not ownFaction))
        end
        if #vendors > 5 then L((TR["  ... и ещё %d"]):format(#vendors - 5), GREY) end
        local rawID = data.DISH_TO_RAW[recipeDish]
        if rawID then
            L(TR["Сырьё: "] .. ns.ItemLink(rawID) .. " - " .. PriceLine(rawID))
            AddFishHint(L, rawID)
        end
    else
        return nil
    end
    return lines
end

---------------------------------------------------------------------------
-- Короткая сводка для общей подсказки FishMate (Tooltip.lua): рыба или блюдо.
-- advice - одна строка "что выгоднее", остальное - подробности по Shift.
---------------------------------------------------------------------------
function ns.CookSummary(id)
    local dish = data.COOK[id]
    local raw = data.DISH_TO_RAW[id]
    if not dish and not raw then return nil end
    local rawID, dishID = dish and id or raw, dish or id
    local out = { details = {} }
    local function D(text, color) table.insert(out.details, { text, color or WHITE }) end

    local best = ns.BestSale and ns.BestSale(rawID)
    if best then out.advice = { best, GREEN } end
    if dish then D(TR["Готовится: "] .. ns.ItemLink(dish) .. " - " .. PriceLine(dish))
    else D(TR["Из: "] .. ns.ItemLink(raw) .. " - " .. PriceLine(raw)) end
    local tmp = {}
    AddRecipeInfo(function(text, color) table.insert(tmp, { text, color or WHITE }) end, dishID)
    for _, l in ipairs(tmp) do table.insert(out.details, l) end
    out.hint = data.FISH_HINTS[rawID]
    return out
end

---------------------------------------------------------------------------
-- Встраивание в подсказки предметов
---------------------------------------------------------------------------

local function Decorate(tt, id)
    if not db or db.recipeTooltip == false or not id or tt.fishmateID == id then return false end
    -- рыба и блюда - в общей короткой подсказке FishMate (Tooltip.lua)
    if not data.RECIPE_TO_DISH[id] then return false end
    local ok, lines = pcall(ns.BuildItemInfo, id)
    if not ok then
        D("ошибка подсказки:", lines)
        return false
    end
    if not lines then return false end
    tt.fishmateID = id
    tt:AddLine(" ")
    tt:AddLine("FishMate", 0.2, 0.8, 1)
    for _, l in ipairs(lines) do
        local c = l[2]
        tt:AddLine(l[1], c[1], c[2], c[3], true)
    end
    return true
end

local function Cleared(tt) tt.fishmateID = nil end

local hooked = {}
local function HookTooltip(tt)
    if not tt or hooked[tt] then return end
    hooked[tt] = true
    pcall(tt.HookScript, tt, "OnTooltipCleared", Cleared)
    if not ns.useTooltipProcessor then
        pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            if Decorate(self, ns.ItemIDFromLink(link)) then self:Show() end
        end)
    end
end

ns.useTooltipProcessor = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
    and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item and true or false

if ns.useTooltipProcessor then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, tooltipData)
        if hooked[tt] then Decorate(tt, tooltipData and tooltipData.id) end
    end)
end

ns.OnInit(function() db = ns.db end)
ns.OnLogin(function()
    HookTooltip(GameTooltip)
    HookTooltip(ItemRefTooltip)
end)
