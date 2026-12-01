-- FishMate: статистика.
-- Забросы, улов, срывы и мусор по зонам; навык и скорость его роста;
-- ценность улова и золото в час; косяки на карте; "Поиск рыбы".

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

ns.session = nil

-- Сессия идёт только пока включён режим рыбалки: при выключении таймер
-- встаёт на паузу, а забросы и улов в сессию не засчитываются.
-- (Статистика по зонам копится всегда.)
function ns.StartSession()
    if ns.session and ns.Fire then ns.Fire("SESSION_SAVE", ns.session) end
    ns.session = {
        start = GetTime(), elapsed = 0, runningSince = ns.modeOn and GetTime() or nil,
        casts = 0, catches = 0, escapes = 0, early = 0, missed = 0, junk = 0, items = {},
        id = time(), date = date("%d.%m %H:%M"), lures = {}, zones = {},
    }
end

-- Сколько секунд сессия шла (без пауз)
function ns.SessionSeconds(s)
    s = s or ns.session
    if not s then return 0 end
    return (s.elapsed or 0) + (s.runningSince and (GetTime() - s.runningSince) or 0)
end

-- Пауза. at - момент остановки (для авто-режима это последний заброс, а не конец простоя)
function ns.PauseSession(at)
    local s = ns.session
    if not s or not s.runningSince then return end
    local stop = math.max(s.runningSince, math.min(at or GetTime(), GetTime()))
    s.elapsed = (s.elapsed or 0) + (stop - s.runningSince)
    s.runningSince = nil
end

function ns.ResumeSession()
    local s = ns.session
    if s and not s.runningSince then s.runningSince = GetTime() end
end

-- Текущая сессия, если она сейчас идёт; иначе nil
function ns.ActiveSession()
    local s = ns.session
    if s and s.runningSince then return s end
    return nil
end

-- readOnly: только прочитать (для панели), не создавая запись
function ns.ZoneStats(readOnly)
    local mapID, name = ns.CurrentMap()
    local key = mapID and tostring(mapID) or name
    local z = db.catches[key]
    if not z then
        if readOnly then return nil, mapID, name end
        z = { name = name, mapID = mapID, casts = 0, catches = 0, escapes = 0, junk = 0, items = {} }
        db.catches[key] = z
    end
    z.name = name
    return z, mapID, name
end

---------------------------------------------------------------------------
-- Навык
---------------------------------------------------------------------------

-- Навык по названию: текущий, максимум, бонус (приманка, шапка и т.п.).
-- slot - "fishing" или "cooking" для нового API профессий.
function ns.GetSkillByName(skillName, slot)
    if GetProfessions and GetProfessionInfo then
        local ok, _, _, _, fishing, cooking = pcall(GetProfessions)
        local index = (slot == "fishing" and fishing) or (slot == "cooking" and cooking)
        if ok and index then
            local _, _, rank, maxRank, _, _, _, modifier = GetProfessionInfo(index)
            if rank then return rank, maxRank, modifier or 0 end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo and skillName then
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank, tempPoints, modifier, maxRank = GetSkillLineInfo(i)
            if not isHeader and name == skillName then
                return rank, maxRank, (modifier or 0) + (tempPoints or 0)
            end
        end
    end
    return nil
end

function ns.GetFishingSkill()
    return ns.GetSkillByName(ns.fishingName, "fishing")
end

-- Итоговый навык: навык + бонус профессии (приманка, еда) + бонус вещей Forever
function ns.EffectiveSkill()
    local rank, maxRank, mod = ns.GetFishingSkill()
    if not rank then return nil end
    return rank + (mod or 0) + (ns.gearBonus or 0), rank, maxRank, mod or 0
end

-- База зоны и навык, при котором рыба не срывается
function ns.ZoneRequirement(mapID)
    local base = mapID and data.ZONE_BASE[mapID]
    if not base then return nil end
    return base, base + 95
end

-- Шанс улова по формуле Classic (0..1) или nil, если зона неизвестна
function ns.CatchChance(mapID)
    local base = ns.ZoneRequirement(mapID)
    local effective = ns.EffectiveSkill()
    if not base or not effective then return nil end
    local chance = (effective - base) * 0.01 + 0.05
    if chance > 1 then chance = 1 elseif chance < 0 then chance = 0 end
    return chance
end

local lastRank, catchesSinceUp = nil, 0

local function CheckSkillUp()
    local rank = ns.GetFishingSkill()
    if not rank then return end
    if lastRank and rank > lastRank and catchesSinceUp > 0 then
        local bucket = tostring(math.floor(lastRank / 25) * 25)
        local b = db.skillUps[bucket] or { points = 0, catches = 0 }
        b.points = b.points + (rank - lastRank)
        b.catches = b.catches + catchesSinceUp
        db.skillUps[bucket] = b
        D("навык", lastRank, "->", rank, "за уловов:", catchesSinceUp)
        catchesSinceUp = 0
    end
    if lastRank and rank > lastRank then ns.Fire("SKILL_UP", rank, lastRank) end
    lastRank = rank
end

-- Сколько уловов нужно на одно очко навыка: по вашей статистике
-- (если набралось хотя бы 2 очка в этом диапазоне) или по оценке из классики.
function ns.CatchesPerPoint(rank)
    local b = db.skillUps[tostring(math.floor(rank / 25) * 25)]
    if b and b.points >= 2 then return b.catches / b.points, true end
    if rank < 75 then return 1, false end
    return math.max(1, (rank - 75) / 25 + 1), false
end

---------------------------------------------------------------------------
-- Ценность улова
---------------------------------------------------------------------------

-- Есть ли Auctionator с его открытым API
function ns.HasAuctionator()
    return type(Auctionator) == "table" and type(Auctionator.API) == "table"
        and type(Auctionator.API.v1) == "table" and type(Auctionator.API.v1.GetAuctionPriceByItemID) == "function"
end

-- Цена на аукционе: сначала Auctionator (если стоит), иначе цены, собранные FishMate
function ns.AuctionPrice(id)
    if not id then return nil end
    if ns.HasAuctionator() then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "FishMate", id)
        if ok and type(price) == "number" and price > 0 then return price, "Auctionator" end
    end
    local p = db.prices and db.prices[id]
    if p and p.p then return p.p, "FishMate" end
    return nil
end

function ns.PriceOf(id)
    local ah = ns.AuctionPrice(id)
    if ah then return ah, L["аукцион"] end
    local sell = ns.ItemSellPrice(id)
    if sell and sell > 0 then return sell, L["торговец"] end
    return 0, nil
end

function ns.ItemsValue(items)
    local total = 0
    for id, qty in pairs(items) do
        total = total + (ns.PriceOf(id)) * qty
    end
    return total
end

function ns.SessionGoldPerHour()
    local s = ns.session
    if not s then return 0, 0 end
    local value = ns.ItemsValue(s.items)
    local elapsed = math.max(60, ns.SessionSeconds(s))
    return value, value / elapsed * 3600
end

-- Совет "готовить или продавать": вернёт текст или nil
-- Что выгоднее всего сделать с рыбой: продать сырой или приготовить, и кому - на аукционе
-- или торговцу. Возвращает (текст, цена за шт.) или nil, если сравнить не с чем.
function ns.BestSale(rawID)
    local cooked = data.COOK[rawID]
    local opts = {}
    local function Opt(price, text) if price and price > 0 then table.insert(opts, { p = price, t = text }) end end
    Opt(ns.AuctionPrice(rawID), L["продать сырой на аукционе"])
    Opt(ns.ItemSellPrice(rawID), L["продать сырой торговцу"])
    if cooked then
        Opt(ns.AuctionPrice(cooked), L["приготовить и продать на аукционе"])
        Opt(ns.ItemSellPrice(cooked), L["приготовить и продать торговцу"])
    end
    if #opts < 2 then return nil end
    table.sort(opts, function(a, b) return a.p > b.p end)
    if opts[1].p == opts[2].p then return nil end
    return (L["Выгоднее всего: %s - %s за шт."]):format(opts[1].t, ns.Money(opts[1].p)), opts[1].p
end

function ns.CookAdvice(rawID)
    local cooked = data.COOK[rawID]
    if not cooked then return nil end
    local best = ns.BestSale(rawID)
    if best then return best end
    local cookedName = ns.ItemName(cooked) or "..."
    return (L["готовится в \"%s\" - обновите цены на аукционе"]):format(cookedName)
end

---------------------------------------------------------------------------
-- Косяки
---------------------------------------------------------------------------

-- Названия косяков на всех языках -> ключ ("oily", "wreck"...)
local poolIndex
local function PoolIndex()
    if poolIndex then return poolIndex end
    poolIndex = {}
    for key, names in pairs(data.POOL_NAMES or {}) do
        for _, n in pairs(names) do
            local low = n:lower()
            if not poolIndex[low] then poolIndex[low] = key end
        end
    end
    return poolIndex
end

-- Закрытые значения игры (например, текст подсказок миникарты) сравнивать нельзя
local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end
ns.IsSecret = Secret

function ns.PoolKey(name)
    if Secret(name) or type(name) ~= "string" or name == "" then return nil end
    return PoolIndex()[name:lower()]
end

-- Название на языке вашего клиента (если знаем), иначе как пришло
function ns.PoolLocalName(name, key)
    key = key or ns.PoolKey(name)
    local names = key and data.POOL_NAMES[key]
    if not names then return name end
    local loc = GetLocale and GetLocale() or "enUS"
    return names[loc] or names.enUS or name
end

-- Для сети: английское название, если косяк знакомый
function ns.PoolWireName(name, key)
    key = key or ns.PoolKey(name)
    local names = key and data.POOL_NAMES[key]
    return names and names.enUS or name
end

-- Тот же косяк: рядом и то же название (или тот же косяк на другом языке)
function ns.SamePool(p, name, key, x, y)
    if math.abs(p.x - x) >= 0.02 or math.abs(p.y - y) >= 0.02 then return false end
    if p.name == name then return true end
    return key ~= nil and (p.key or ns.PoolKey(p.name)) == key
end

-- Перевести уже сохранённые косяки на язык клиента и склеить двойники
-- (один и тот же косяк, пришедший на двух языках)
function ns.LocalizeSavedPools()
    for _, list in pairs(db.pools or {}) do
        for _, p in ipairs(list) do
            p.key = p.key or ns.PoolKey(p.name)
            if p.key then p.name = ns.PoolLocalName(p.name, p.key) end
        end
        for i = #list, 1, -1 do
            local p = list[i]
            for j = 1, i - 1 do
                local q = list[j]
                if q.key == p.key and q.name == p.name and math.abs(q.x - p.x) < 0.02 and math.abs(q.y - p.y) < 0.02 then
                    q.t = math.max(q.t or 0, p.t or 0)
                    table.remove(list, i)
                    break
                end
            end
        end
    end
end

function ns.RecordPool(name)
    local mapID = ns.CurrentMap()
    if not mapID then return end
    local x, y = ns.PlayerXY(mapID)
    if not x then return end
    db.pools[mapID] = db.pools[mapID] or {}
    local list = db.pools[mapID]
    local key = ns.PoolKey(name)
    for _, p in ipairs(list) do
        if ns.SamePool(p, name, key, x, y) then
            p.name, p.key = name, key -- своё название надёжнее присланного
            p.t = time()
            p.seen = (p.seen or 1) + 1
            if p.fished then
                -- снова виден под курсором: значит, косяк на месте (или появился заново)
                p.fished, p.catches = nil, 0
                if ns.RefreshPoolPins then ns.RefreshPoolPins() end
            end
            return
        end
    end
    table.insert(list, 1, { name = name, key = key, x = x, y = y, t = time(), seen = 1 })
    while #list > 30 do table.remove(list) end
    ns.Fire("POOL", mapID, x, y, name, key)
    if ns.RefreshPoolPins then ns.RefreshPoolPins() end
    D("косяк записан:", name, ("%.1f, %.1f"):format(x * 100, y * 100))
end

function ns.RecentPools(mapID, n)
    local list = mapID and db.pools[mapID]
    if not list then return {} end
    local copy = {}
    for _, p in ipairs(list) do if ns.PoolActive(p) then table.insert(copy, p) end end
    table.sort(copy, function(a, b) return a.t > b.t end)
    local res = {}
    for i = 1, math.min(n or 3, #copy) do res[i] = copy[i] end
    return res
end

function ns.AddWaypoint(mapID, p)
    if TomTom and TomTom.AddWaypoint then
        TomTom:AddWaypoint(mapID, p.x, p.y, { title = p.name })
        return true
    end
    return false
end

-- Включено ли отслеживание "Поиск рыбы" (если такое заклинание есть)
function ns.FindFishMissing()
    local id = data.FIND_FISH_SPELL
    if not (IsPlayerSpell and IsPlayerSpell(id)) then return false end
    local name = ns.SpellName(id)
    if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return false end
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local a, _, c = C_Minimap.GetTrackingInfo(i)
        local trackName, active
        if type(a) == "table" then
            trackName, active = a.name, a.active
        else
            trackName, active = a, c
        end
        if trackName == name then return not active end
    end
    return false
end

-- Названия объектов под курсором: ищем косяки
local function OnTooltipShow(tt)
    if not db then return end
    -- только объекты в мире: у их подсказки владелец UIParent или WorldFrame.
    -- Подсказки кнопок и меток (в том числе наших значков косяков на карте) пропускаем,
    -- иначе наведение на метку записывало бы новый косяк по месту игрока.
    local owner = tt.GetOwner and tt:GetOwner()
    if owner and owner ~= UIParent and owner ~= WorldFrame then return end
    if tt.GetUnit and tt:GetUnit() then return end
    if tt.GetItem and tt:GetItem() then return end
    local fs = _G[(tt:GetName() or "") .. "TextLeft1"]
    local text = fs and fs:GetText()
    -- подсказки миникарты (руда, травы) отдают закрытый текст - это точно не косяк
    if not text or Secret(text) or type(text) ~= "string" then return end
    if ns.PoolKey(text) then ns.RecordPool(text); return end
    for _, list in ipairs({ data.POOL_WORDS, ns.poolWords or {} }) do
        for _, word in ipairs(list) do
            if text:find(word, 1, true) then
                ns.RecordPool(text)
                return
            end
        end
    end
end

if GameTooltip then
    GameTooltip:HookScript("OnShow", function(tt)
        local ok, err = pcall(OnTooltipShow, tt)
        if not ok then D("ошибка подсказки:", err) end
    end)
end

---------------------------------------------------------------------------
-- События
---------------------------------------------------------------------------

local escapeMessages, earlyMessages = {}, {}

ns.OnInit(function() db = ns.db end)

ns.OnLogin(function()
    pcall(ns.LocalizeSavedPools)
    for name in pairs(data.ESCAPE_NAMES) do
        if type(_G[name]) == "string" then escapeMessages[_G[name]] = true end
    end
    for name in pairs(data.EARLY_NAMES) do
        if type(_G[name]) == "string" then earlyMessages[_G[name]] = true end
    end
    lastRank = ns.GetFishingSkill()
end)

-- Добыча с рыбалки: игра говорит IsFishingLoot(), но в некоторых клиентах и с аддонами
-- быстрой добычи это ненадёжно - тогда считаем рыбалкой добычу сразу после заброса.
local fishingCastAt, fishingStopAt = 0, 0
function ns.IsFishingLootNow()
    if IsFishingLoot then
        local ok, yes = pcall(IsFishingLoot)
        if ok and yes then return true end
    end
    local now = GetTime()
    return (fishingStopAt > 0 and now - fishingStopAt < 3) or (now - fishingCastAt < 30 and ns.IsFishingChannel())
end
ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if unit == "player" and GetTime() - fishingCastAt < 35 then fishingStopAt = GetTime() end
end)

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit ~= "player" or not ns.IsFishingChannel() then return end
    fishingCastAt, fishingStopAt = GetTime(), 0
    local z = ns.ZoneStats()
    z.casts = z.casts + 1
    local s = ns.ActiveSession()
    if s then s.casts = s.casts + 1 end
end)

local lastLoot = 0

-- Записать улов: items = { { id, qty, link }, ... }
local function RecordCatch(items)
    if #items == 0 then return end
    lastLoot = GetTime()
    -- если сессия на паузе, улов идёт только в статистику зоны
    local s = ns.ActiveSession() or { catches = 0, junk = 0, items = {} }
    local z = ns.ZoneStats()
    z.catches = z.catches + 1
    s.catches = s.catches + 1
    catchesSinceUp = catchesSinceUp + 1
    local junk = false
    local caught = {}
    for _, it in ipairs(items) do
        local id, qty = it.id, math.max(1, it.qty or 1)
        local isNew = (z.items[id] == nil) and (z.catches > 1)
        z.items[id] = (z.items[id] or 0) + qty
        s.items[id] = (s.items[id] or 0) + qty
        if ns.ItemQuality(id) == 0 then junk = true end
        table.insert(caught, { id = id, qty = qty, link = it.link, isNew = isNew })
    end
    if junk then
        z.junk = z.junk + 1
        s.junk = s.junk + 1
    end
    if db.chatCatch then ns.AnnounceCatch(caught, z.name) end
    if ns.EmoteCatch then ns.EmoteCatch(caught, z.name) end
    ns.Fire("CATCH", caught, z, ns.ActiveSession())
end

-- LOOT_READY приходит раньше окна; аддоны быстрой добычи забирают всё ещё до LOOT_OPENED,
-- поэтому слушаем оба события, а одно окно добычи считаем одним уловом
local function OnFishLoot()
    if not ns.IsFishingLootNow() then return end
    if GetTime() - lastLoot < 1 then return end
    if not GetNumLootItems then return end
    local items = {}
    for i = 1, GetNumLootItems() do
        local link = GetLootSlotLink(i)
        local id = ns.ItemIDFromLink(link)
        if id then
            local qty = select(3, GetLootSlotInfo(i)) or 1
            table.insert(items, { id = id, qty = qty, link = link })
        end
    end
    -- пусто: добычу уже забрал аддон быстрой добычи - улов посчитаем по сообщению в чате
    RecordCatch(items)
end
ns.On("LOOT_READY", OnFishLoot)
ns.On("LOOT_OPENED", OnFishLoot)

-- Запасной путь: "Ваша добыча: [рыба]" в чате сразу после заброса, если окно добычи
-- прочитать не удалось (Leatrix Plus "Faster Autoloot" и подобные забирают всё мгновенно)
local lootPatterns
local function LootPatterns()
    if lootPatterns then return lootPatterns end
    lootPatterns = {}
    for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
        local fmt = _G[name]
        if type(fmt) == "string" then
            local pat = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            pat = pat:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
            table.insert(lootPatterns, "^" .. pat .. "$")
        end
    end
    return lootPatterns
end

local pendingChat
ns.On("CHAT_MSG_LOOT", function(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    if fishingStopAt == 0 or GetTime() - fishingStopAt > 4 then return end
    if lastLoot >= fishingStopAt then return end -- этот заброс уже посчитан по окну добычи
    for _, pat in ipairs(LootPatterns()) do
        local link, qty = msg:match(pat)
        if link then
            local id = ns.ItemIDFromLink(link)
            if id then
                if not pendingChat then
                    pendingChat = {}
                    -- несколько строк добычи от одного улова собираем вместе
                    C_Timer.After(0.4, function()
                        local items = pendingChat
                        pendingChat = nil
                        if items and lastLoot < fishingStopAt then RecordCatch(items) end
                    end)
                end
                table.insert(pendingChat, { id = id, qty = tonumber(qty) or 1, link = link })
            end
            return
        end
    end
end)

-- Автосбор сами, если игра его не сделала. В интерфейсе контроллера плечевые кнопки часто
-- работают как Shift, а зажатый Shift в WoW переворачивает автосбор - добыча оставалась в окне.
-- Срабатывает после подсчёта улова (обработчик выше уже прочитал добычу).
local function FishAutoLoot(auto)
    if auto == true or not ns.modeOn or not db.autoLoot then return end
    if not (LootSlot and GetNumLootItems) or not ns.IsFishingLootNow() then return end
    for i = GetNumLootItems(), 1, -1 do pcall(LootSlot, i) end
end
ns.On("LOOT_READY", FishAutoLoot)
ns.On("LOOT_OPENED", FishAutoLoot)

-- Строка в свой чат: [FishMate] Поймал [рыба] x1, навык 152, Зона -> [блюдо]
-- Ссылка на предмет готова, если игра уже знает его (иначе вышло бы "[предмет 4593]")
local function Cached(id)
    local ok, _, link = pcall(ns.GetItemInfo, id)
    return ok and link ~= nil
end

function ns.AnnounceCatch(caught, zoneName, tries)
    -- блюдо или рыба ещё не загружены игрой: просим загрузить и пробуем снова чуть позже
    tries = tries or 0
    local missing = false
    for _, c in ipairs(caught) do
        local d = data.COOK[c.id]
        if not c.link and not Cached(c.id) then missing = true end
        if d and not Cached(d) then
            missing = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, d) end
        end
    end
    if missing and tries < 4 then
        C_Timer.After(0.3, function() ns.AnnounceCatch(caught, zoneName, tries + 1) end)
        return
    end
    local parts, dish = {}, nil
    for _, c in ipairs(caught) do
        local text = (c.link or ns.ItemLink(c.id)) .. (c.qty > 1 and (" x" .. c.qty) or "")
        if c.isNew then text = text .. L[" |cff33ff33(новинка зоны)|r"] end
        table.insert(parts, text)
        dish = dish or data.COOK[c.id]
    end
    local line = L["|cff33ccff[FishMate]|r Поймал "] .. table.concat(parts, ", ")
    local rank = ns.GetFishingSkill()
    if rank then line = line .. L[", навык "] .. rank end
    line = line .. ", " .. (zoneName or "?")
    -- так и не загрузилось - лучше без блюда, чем "[предмет 4593]"
    if dish and Cached(dish) then line = line .. " -> " .. ns.ItemLink(dish) end
    DEFAULT_CHAT_FRAME:AddMessage(line)
end

-- Где вы больше всего ловили этот предмет: "Зона x12, Зона x5"
function ns.TopZonesFor(id, n)
    local list = {}
    for _, z in pairs(db.catches) do
        local count = z.items and z.items[id]
        if count then table.insert(list, { name = z.name or "?", count = count }) end
    end
    table.sort(list, function(a, b) return a.count > b.count end)
    local parts = {}
    for i = 1, math.min(n or 2, #list) do
        table.insert(parts, ("%s x%d"):format(list[i].name, list[i].count))
    end
    return parts
end

ns.On("SKILL_LINES_CHANGED", function() CheckSkillUp() end)
ns.On("CHAT_MSG_SKILL", function() CheckSkillUp() end)

-- Классификация игрового сообщения: сначала по коду (не зависит от языка клиента),
-- потом по тексту. Возвращает "escape" (сорвалась), "early" (подсекли рано) или nil.
local function ClassifyMessage(code, msg)
    if GetGameMessageInfo and type(code) == "number" and not (issecretvalue and issecretvalue(code)) then
        local ok, name = pcall(GetGameMessageInfo, code)
        if ok and type(name) == "string" and not (issecretvalue and issecretvalue(name)) then
            if data.ESCAPE_NAMES[name] then return "escape", name end
            if data.EARLY_NAMES[name] then return "early", name end
        end
    end
    if type(msg) == "string" then
        if escapeMessages[msg] then return "escape" end
        if earlyMessages[msg] then return "early" end
    end
    return nil
end

local function OnGameMessage(a, b)
    -- новые клиенты: (код, текст); старые: (текст)
    local code, msg = a, b
    if type(a) == "string" and b == nil then code, msg = nil, a end
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end

    local kind, name = ClassifyMessage(code, msg)
    if kind == "escape" then
        local z = ns.ZoneStats()
        z.escapes = (z.escapes or 0) + 1
        local s = ns.ActiveSession()
        if s then s.escapes = s.escapes + 1 end
        if ns.MarkCast then ns.MarkCast("escape") end
        ns.Fire("ESCAPE")
        D("рыба сорвалась")
    elseif kind == "early" then
        local z = ns.ZoneStats()
        z.early = (z.early or 0) + 1
        local s = ns.ActiveSession()
        if s then s.early = (s.early or 0) + 1 end
        if ns.MarkCast then ns.MarkCast("early") end
        D("подсекли рано - возможно, клюнуло у соседа")
    elseif ns.modeOn then
        -- помогает найти, как Forever называет нужное сообщение
        local codeName = (GetGameMessageInfo and type(code) == "number") and select(2, pcall(GetGameMessageInfo, code))
        D("сообщение игры:", msg, codeName and ("[" .. tostring(codeName) .. "]") or "")
    end
end

ns.On("UI_ERROR_MESSAGE", OnGameMessage)
ns.On("UI_INFO_MESSAGE", OnGameMessage)
