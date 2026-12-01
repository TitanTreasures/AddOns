-- FishMate: цены на аукционе.
-- По кнопке "Цены" у аукциониста аддон по очереди запрашивает минимальную цену
-- на всё, что вы ловили, и на блюда из этой рыбы. Покупок здесь нет.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db
local AH = C_AuctionHouse

local PRICE_SORT = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
local SORTS = { { sortOrder = PRICE_SORT, reverseSort = false } }

ns.ahOpen = false

local scan = { queue = {}, current = nil, token = 0, done = 0, manual = false }

local function Ready()
    return not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady()
end

local function SavePrice(id, copper)
    db.prices[id] = { p = math.floor(copper), t = time() }
    if ns.Fire then ns.Fire("PRICE", id, math.floor(copper)) end
    D("цена", ns.ItemName(id) or id, ns.Money(copper))
end

local Next

local function Finish()
    scan.current = nil
    scan.done = scan.done + 1
    if not scan.manual then C_Timer.After(0.2, function() Next() end) end
    if ns.RefreshUI then ns.RefreshUI() end
end

Next = function(fromClick)
    if not ns.ahOpen then
        scan.current = nil
        return
    end
    if scan.current then return end
    if scan.manual and not fromClick then return end

    local id = scan.queue[1]
    if not id then
        if scan.done > 0 then ns.Print((L["цены обновлены (предметов: %d)."]):format(scan.done)) end
        scan.done = 0
        if ns.RefreshUI then ns.RefreshUI() end
        return
    end

    if not Ready() then
        if not scan.manual then C_Timer.After(0.3, function() Next() end) end
        return
    end

    table.remove(scan.queue, 1)
    scan.current = id
    scan.token = scan.token + 1
    local token = scan.token
    AH.SendSearchQuery(AH.MakeItemKey(id), SORTS, false)
    D("запрос цены:", ns.ItemName(id) or id)

    -- нет ответа за 3 секунды - значит, лотов нет; идём дальше
    C_Timer.After(3, function()
        if scan.token == token and scan.current == id then
            D("нет лотов:", ns.ItemName(id) or id)
            Finish()
        end
    end)
end

function ns.ScanPrices()
    -- с Auctionator цены уже есть: свой опрос аукциона не нужен
    if ns.HasAuctionator and ns.HasAuctionator() then
        ns.Print(L["цены берутся из Auctionator - обновляйте их сканированием в Auctionator."])
        return
    end
    if not AH then
        ns.Print(L["в этом клиенте нет API аукциона."])
        return
    end
    if not ns.ahOpen then
        ns.Print(L["откройте аукцион у аукциониста."])
        return
    end

    -- ручной режим: каждый клик - следующий предмет
    if scan.manual and (#scan.queue > 0 or scan.current) then
        Next(true)
        return
    end

    wipe(scan.queue)
    local seen = {}
    local function Add(id)
        if id and not seen[id] then
            seen[id] = true
            table.insert(scan.queue, id)
        end
    end
    for _, z in pairs(db.catches) do
        for id in pairs(z.items) do
            if ns.ItemQuality(id) ~= 0 then -- серый мусор продаётся торговцу
                Add(id)
                local dish = data.COOK[id]
                Add(dish)
                if dish and data.RECIPES and data.RECIPES[dish] then Add(data.RECIPES[dish].recipe) end
            end
        end
    end
    -- приманки, которые есть в сумках: для расчёта чистой прибыли
    for id in pairs(data.LURES) do
        if ns.ItemCount(id) > 0 then Add(id) end
    end
    if #scan.queue == 0 then
        ns.Print(L["пока нечего оценивать: сначала что-нибудь поймайте."])
        return
    end
    scan.done = 0
    ns.Print((L["запрашиваю цены (предметов: %d), это займёт около %d с."])
        :format(#scan.queue, math.ceil(#scan.queue * 0.6)))
    Next(true)
end

function ns.ScanProgress()
    if scan.current or #scan.queue > 0 then
        return #scan.queue + (scan.current and 1 or 0)
    end
    return nil
end

ns.OnInit(function() db = ns.db end)

ns.On("AUCTION_HOUSE_SHOW", function()
    ns.ahOpen = true
    if ns.RefreshUI then ns.RefreshUI() end
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    ns.ahOpen = false
    scan.current = nil
    wipe(scan.queue)
    if ns.RefreshUI then ns.RefreshUI() end
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
    if not scan.current or itemID ~= scan.current then return end
    local r = AH.GetCommoditySearchResultInfo(itemID, 1)
    if r and r.unitPrice then SavePrice(itemID, r.unitPrice) end
    Finish()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
    if not scan.current or not itemKey or itemKey.itemID ~= scan.current then return end
    local best
    for i = 1, (AH.GetNumItemSearchResults(itemKey) or 0) do
        local r = AH.GetItemSearchResultInfo(itemKey, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 then
            local unit = r.buyoutAmount / math.max(1, r.quantity or 1)
            if not best or unit < best then best = unit end
        end
    end
    if best then SavePrice(scan.current, best) end
    Finish()
end)

-- Если игра потребует клик на каждый запрос - переходим в ручной режим
local function OnBlocked(addon, func)
    if addon ~= ns.ADDON then return end
    if tostring(func):find("SendSearchQuery", 1, true) then
        scan.manual = true
        if scan.current then table.insert(scan.queue, 1, scan.current) end
        scan.current = nil
        ns.Print(L["игра требует клик на каждый запрос цены: нажимайте \"Цены\" для каждого следующего предмета."])
    else
        -- что FishMate делал в этот момент
        local what = ns.lastAction and ns.lastActionAt and (GetTime() - ns.lastActionAt) < 0.5 and ns.lastAction
        local chatType = what and what:match("^chat:(.+)$")
        if chatType then
            -- игра не пускает аддон в этот чат: больше не пытаемся до перезагрузки интерфейса
            ns.chatBlocked = ns.chatBlocked or {}
            if not ns.chatBlocked[chatType] then
                ns.chatBlocked[chatType] = true
                ns.Print((L["|cffff9900игра не дала аддону написать в чат (%s). Такие сообщения FishMate отключены до перезагрузки интерфейса. Напишите автору, если видите это.|r"]):format(chatType))
            end
            return
        end
        ns.Print(L["|cffff0000игра заблокировала действие аддона ("] .. tostring(func) .. L["). Если повторяется - включите /fm debug и пришлите скриншот.|r"])
        if what then ns.Print("|cffaaaaaaFishMate: " .. what .. "|r") end
    end
end
ns.On("ADDON_ACTION_BLOCKED", OnBlocked)
ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked)
