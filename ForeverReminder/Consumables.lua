-- Bag stock for the Balance/Restoration budget kit. Prices come from the player's
-- Auctionator scans, never from a different realm or a hard-coded price list.
-- Local project addition; GPL-3.0-or-later, like ForeverReminder (see LICENSE).
local ADDON, ns = ...
local L = ns.L
local Stock = {}
ns.Consumables = Stock

Stock.groups = {
    { key = "speed", label = L["Swiftness Potions"], target = 20, stack = true, items = {
        { id = 2459, name = "Swiftness Potion", level = 5 },
    } },
    { key = "mana", label = L["Mana potions"], target = 20, value = true, items = {
        { id = 13443, name = "Superior Mana Potion", level = 41, amount = 1200 },
        { id = 13444, name = "Major Mana Potion", level = 49, amount = 1800 },
    } },
    { key = "healing", label = L["Healing potions"], target = 10, value = true, items = {
        { id = 3928, name = "Superior Healing Potion", level = 35, amount = 800 },
        { id = 13446, name = "Major Healing Potion", level = 45, amount = 1400 },
    } },
    { key = "food", label = L["XP / caster food"], target = 20, items = {
        { id = 250075, name = "Prehistoric Pulled Raptor", level = 45 },
        { id = 249870, name = "Sage's Tea", level = 45 },
    } },
    { key = "water", label = L["Drinking water"], target = 40, value = true, items = {
        { id = 8766, name = "Morning Glory Dew", level = 45, amount = 2934, vendor = true },
        { id = 18300, name = "Hyjal Nectar", level = 55, amount = 4200, vendor = true },
        { id = 8079, name = "Conjured Crystal Water", level = 55, ownedOnly = true },
    } },
    { key = "flask", label = L["Budget flask"], target = 2, items = {
        { id = 13511, name = "Flask of Distilled Wisdom", level = 50 },
        { id = 13510, name = "Flask of the Titans", level = 50 },
        { id = 274276, name = "Flask of Natural Swiftness", level = 55 },
    } },
    { key = "oil", label = L["Weapon oil"], target = 1, items = {
        { id = 20747, name = "Lesser Mana Oil", level = 40 },
        { id = 20748, name = "Brilliant Mana Oil", level = 45 },
        { id = 20749, name = "Brilliant Wizard Oil", level = 45 },
    } },
}

-- Major auction-house entrances; visits to other houses are learned per character.
local AUCTIONS = {
    [1453] = { { 0.612, 0.706 } }, -- Stormwind
    [1455] = { { 0.255, 0.752 } }, -- Ironforge
    [1457] = { { 0.558, 0.538 } }, -- Darnassus
    [1446] = { { 0.523, 0.289 } }, -- Gadgetzan
    [1434] = { { 0.265, 0.764 } }, -- Booty Bay
    [1452] = { { 0.613, 0.369 } }, -- Everlook
}
local settings, character, changed
local auctionOpen, moving, pending, registeredPrices = false, false, false, false
local requested, lastNeeds = {}, {}

function Stock.Init(db, charDB, refresh)
    db.stock = type(db.stock) == "table" and db.stock or {}
    settings, character, changed = db.stock, charDB, refresh
    if settings.enabled == nil then settings.enabled = select(2, UnitClass("player")) == "DRUID" end
    if settings.warnPercent == nil then settings.warnPercent = 25 end
    settings.groups = type(settings.groups) == "table" and settings.groups or {}
    character.auctionLocations = character.auctionLocations or {}
end

local function ItemInfo(item)
    local name, _, _, _, level, _, _, stack = C_Item.GetItemInfo(item.id)
    if not name and not requested[item.id] and C_Item.RequestLoadItemDataByID then
        requested[item.id] = true
        C_Item.RequestLoadItemDataByID(item.id)
    end
    return name or item.name, level or item.level, stack
end

function Stock.Limits(group)
    local entry = settings and settings.groups[group.key] or {}
    entry = entry or {}
    local target = tonumber(entry.target)
    if not target then
        target = group.target
        if group.stack then target = select(3, ItemInfo(group.items[1])) or target end
    end
    target = math.max(1, math.min(999, math.floor(target)))
    local low = math.max(1, math.floor(target * (settings and settings.warnPercent or 25) / 100))
    return target, low
end

function Stock.GroupEnabled(group)
    local enabled = true
    local entry = settings and settings.groups[group.key]
    if entry then enabled = entry.enabled ~= false end
    return enabled
end

function Stock.SetGroup(group, key, value)
    settings.groups[group.key] = settings.groups[group.key] or {}
    settings.groups[group.key][key] = value
    changed()
end

-- Pure: keep the current reserve quiet outside shopping range; never nag at full stock.
function Stock.ShouldWarn(count, target, low, nearAuction)
    local warn = count < target and (count <= low or nearAuction)
    return warn
end

-- Pure: compare like-for-like flasks by unit price; potion tiers by restoration per copper.
-- Unknown prices cannot beat a known price, and never count as a free item.
function Stock.Pick(candidates, byValue)
    local best, score = nil, math.huge
    for _, item in ipairs(candidates) do
        if not item.ownedOnly and item.price and item.price > 0 then
            local cost = item.price / (byValue and (item.amount or 1) or 1)
            if cost < score then best, score = item, cost end
        end
    end
    if not best then
        for _, item in ipairs(candidates) do
            if not item.ownedOnly then best = item; break end
        end
    end
    return best
end

local function Price(id)
    local price = nil
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemID and api.GetAuctionAgeByItemID then
        local ok, amount = pcall(api.GetAuctionPriceByItemID, ADDON, id)
        local ageOK, age = pcall(api.GetAuctionAgeByItemID, ADDON, id)
        if ok and ageOK and type(amount) == "number" and amount > 0 and type(age) == "number" and age <= 7 then
            price = amount
        end
    end
    return price
end

local function PlayerPosition()
    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    return map, position
end

local function NearPoint(map, position, point)
    local near = false
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local continent, world = C_Map.GetWorldPosFromMapPos(map, position)
        local otherContinent, other = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(point[1], point[2]))
        if world and other and continent == otherContinent then
            local x, y = world:GetXY()
            local ox, oy = other:GetXY()
            near = (x - ox) ^ 2 + (y - oy) ^ 2 <= 80 ^ 2
        end
    end
    return near
end

function Stock.NearAuction()
    local near = auctionOpen
    if not near and character then
        local map, position = PlayerPosition()
        if position then
            for _, point in ipairs(AUCTIONS[map] or {}) do
                if NearPoint(map, position, point) then near = true; break end
            end
            if not near then
                for _, point in ipairs(character.auctionLocations[map] or {}) do
                    if NearPoint(map, position, point) then near = true; break end
                end
            end
        end
    end
    return near
end

function Stock.Needs(level, nearAuction, foodCounts)
    local needs = {}
    if not settings or not settings.enabled then return needs end
    for _, group in ipairs(Stock.groups) do
        if Stock.GroupEnabled(group) then
            local candidates, counts, count = {}, {}, 0
            for _, item in ipairs(group.items) do
                local name, required = ItemInfo(item)
                if level >= required then
                    local owned = C_Item.GetItemCount(item.id, false, false) or 0
                    counts[item.id], count = owned, count + owned
                    candidates[#candidates + 1] = {
                        id = item.id,
                        name = name,
                        price = not item.vendor and Price(item.id) or nil,
                        amount = item.amount,
                        vendor = item.vendor,
                        ownedOnly = item.ownedOnly,
                    }
                end
            end
            -- The existing XP-food detector also recognizes nutritious food already in the bags.
            if group.key == "food" then
                for id, owned in pairs(foodCounts or {}) do
                    local required = select(5, C_Item.GetItemInfo(id))
                    if required and level >= required then count = count + math.max(0, owned - (counts[id] or 0)) end
                end
            end
            local target, low = Stock.Limits(group)
            local pick = Stock.Pick(candidates, group.value)
            if pick and Stock.ShouldWarn(count, target, low, nearAuction) then
                needs[#needs + 1] = {
                    key = group.key,
                    label = group.label,
                    count = count,
                    target = target,
                    buy = target - count,
                    item = pick,
                }
            end
        end
    end
    lastNeeds = needs
    return needs
end

function Stock.Fill(entry, needs, nearAuction)
    local first = needs[1]
    entry.kind, entry.key, entry.snooze = "stock", "consumable_stock", "consumable_stock"
    entry.icon = C_Item.GetItemIconByID(first.item.id) or 134400
    entry.r, entry.g, entry.b = 1, 0.7, 0.25
    entry.text = string.format(L["Supplies: %s %d/%d"], first.label, first.count, first.target)
        .. (#needs > 1 and string.format(L[" (+%d more)"], #needs - 1) or "")
    local lines = { nearAuction and L["Auction house nearby: top up to your targets."] or L["Running low: restock these supplies."] }
    for _, need in ipairs(needs) do
        local item = need.item
        local price = item.vendor and L["vendor / mage"] or (item.price and GetMoneyString(item.price) or L["price unknown; scan the AH"])
        lines[#lines + 1] = string.format("%s: %d/%d; +%d %s (%s)", need.label, need.count, need.target, need.buy, item.name, price)
    end
    lines[#lines + 1] = L["Prices: your last scan, up to 7 days old; verify before buying."]
    lines[#lines + 1] = L["Flasks: cheapest seen among mana, health and Natural Swiftness; haste is zone-specific."]
    lines[#lines + 1] = L["Left-click at the auction house: search this shopping list."]
    entry.hint = table.concat(lines, "\n")
end

function Stock.Search()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if auctionOpen and api and api.MultiSearch then
        local terms = {}
        for _, need in ipairs(lastNeeds) do
            if not need.item.vendor then terms[#terms + 1] = need.item.name end
        end
        if #terms > 0 then api.MultiSearch(ADDON, terms) end
    end
end

local function RegisterPrices()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not registeredPrices and api and api.RegisterForDBUpdate then
        api.RegisterForDBUpdate(ADDON, function() if changed then changed() end end)
        registeredPrices = true
    end
end

-- Check proximity only while moving on a map with a known auction house.
local function MovementCheck()
    pending = false
    if not moving or not settings or not settings.enabled then return end
    local map = C_Map.GetBestMapForUnit("player")
    if AUCTIONS[map] or character.auctionLocations[map] then
        changed()
        pending = true
        C_Timer.After(2, MovementCheck)
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, id)
    if not changed then return end
    if event == "AUCTION_HOUSE_SHOW" then
        auctionOpen = true
        local map, position = PlayerPosition()
        if map and position then
            local x, y = position:GetXY()
            local locations = character.auctionLocations[map] or {}
            local known = false
            for _, point in ipairs(locations) do
                if NearPoint(map, position, point) then known = true; break end
            end
            if not known and #locations < 20 then locations[#locations + 1] = { x, y } end
            character.auctionLocations[map] = locations
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        auctionOpen = false
    elseif event == "PLAYER_STARTED_MOVING" then
        moving = true
        if not pending then MovementCheck() end
    elseif event == "PLAYER_STOPPED_MOVING" then
        moving = false
    elseif event == "ZONE_CHANGED_NEW_AREA" and moving and not pending then
        MovementCheck()
    elseif event == "GET_ITEM_INFO_RECEIVED" and not requested[id] then
        return
    end
    RegisterPrices()
    changed()
end)
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "ZONE_CHANGED_NEW_AREA", "GET_ITEM_INFO_RECEIVED", "ADDON_LOADED", "PLAYER_ENTERING_WORLD" }) do
    events:RegisterEvent(event)
end
