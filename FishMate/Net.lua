-- FishMate: обмен данными между игроками с FishMate.
-- Скрытые сообщения аддона (их не видно в чате): гильдия, группа и, по желанию,
-- общий канал FishMateNet. Делимся косяками (где видели), ценами аукциона и
-- счётом турнира. Сообщения:
--   P;mapID;x;y;название    - косяк (x, y от 0 до 1000); знакомые косяки - по-английски,
--                             каждый клиент показывает их на своём языке
--   R;itemID;медь           - цена на аукционе
--   D;число                 - сколько Tastyfish на турнире
--   C;mapID;itemID          - улов в зоне (для окна "что тут ловится")
--   F;mapID;x;y             - косяк выловлен
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

local PREFIX = "FishMate"
local CHANNEL = "FishMateNet"
local SPACING = 1.2

local queue, sending = {}, false
local peers = {}
local rate = {}
ns.derbyBoard = {}

local function Me()
    local name, realm = UnitFullName and UnitFullName("player")
    return name or UnitName("player"), realm
end

local function Short(sender)
    if Ambiguate then return Ambiguate(sender, "none") end
    return (sender:gsub("%-.*$", ""))
end

local function ChannelIndex()
    if not GetChannelName then return nil end
    local id = GetChannelName(CHANNEL)
    if id and id > 0 then return id end
    return nil
end

local function SendRaw(msg, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not fn then return end
    local ok, err = pcall(fn, PREFIX, msg, chatType, target)
    if not ok then D("сообщение аддона не ушло:", err) end
end

-- Список адресатов по настройкам. local - без общего канала (только гильдия и группа)
local function Targets(localOnly)
    local list = {}
    if db.netGuild and IsInGuild and IsInGuild() then table.insert(list, { "GUILD" }) end
    if db.netGroup then
        if IsInRaid and IsInRaid() then table.insert(list, { "RAID" })
        elseif IsInGroup and IsInGroup() then table.insert(list, { "PARTY" }) end
    end
    if db.netChannel and not localOnly then
        local idx = ChannelIndex()
        if idx then table.insert(list, { "CHANNEL", idx }) end
    end
    return list
end

local function Pump()
    local item = table.remove(queue, 1)
    if not item then sending = false; return end
    for _, t in ipairs(Targets(item.localOnly)) do SendRaw(item.msg, t[1], t[2]) end
    C_Timer.After(SPACING, Pump)
end

-- Очередь: не чаще сообщения в 1,2 с, не больше 40 ждущих, без повторов.
function ns.NetSend(msg, localOnly)
    if #Targets(localOnly) == 0 then return false end
    for _, q in ipairs(queue) do if q.msg == msg then return true end end
    if #queue >= 40 then table.remove(queue, 1) end
    table.insert(queue, { msg = msg, localOnly = localOnly })
    if not sending then sending = true; C_Timer.After(0.1, Pump) end
    return true
end
function ns.NetQueueSize() return #queue end

---------------------------------------------------------------------------
-- Отправка
---------------------------------------------------------------------------

local function Clean(s) return (tostring(s or ""):gsub("[;|]", " ")) end

ns.Listen("POOL", function(mapID, x, y, name, key)
    ns.NetSend(("P;%d;%d;%d;%s"):format(mapID, math.floor(x * 1000), math.floor(y * 1000), Clean(ns.PoolWireName(name, key))))
end)

-- Цена предмета - не чаще раза в 30 минут: при скане аукциона их сотни
local priceSent = {}
ns.Listen("PRICE", function(id, copper)
    if priceSent[id] and GetTime() - priceSent[id] < 1800 then return end
    priceSent[id] = GetTime()
    ns.NetSend(("R;%d;%d"):format(id, copper))
end)

-- Улов: каждый предмет в зоне - один раз за игровую сессию. Окну "что тут ловится"
-- важно, что такое здесь ловится, а не каждая пойманная рыба.
local catchSent = {}
ns.Listen("CATCH", function(caught, z)
    if not z or not z.mapID then return end
    for _, c in ipairs(caught) do
        local k = z.mapID .. ":" .. c.id
        if (ns.ItemQuality(c.id) or 1) >= 1 and not catchSent[k] then
            catchSent[k] = true
            ns.NetSend(("C;%d;%d"):format(z.mapID, c.id))
        end
    end
end)

local lastDerbySent, lastDerbyCount = 0, -1
ns.On("BAG_UPDATE_DELAYED", function()
    if not ns.DerbyStatus or not ns.DerbyStatus() then return end
    local n = ns.ItemCount(data.TASTYFISH)
    if n ~= lastDerbyCount and GetTime() - lastDerbySent > 20 then
        lastDerbyCount, lastDerbySent = n, GetTime()
        -- счёт турнира - только гильдии и группе: в общем канале это тысячи сообщений
        ns.NetSend("D;" .. n, true)
    end
end)

---------------------------------------------------------------------------
-- Приём
---------------------------------------------------------------------------

local function OnPool(sender, mapID, x, y, name)
    mapID, x, y = tonumber(mapID), tonumber(x), tonumber(y)
    if not mapID or not x or not y or x < 0 or x > 1000 or y < 0 or y > 1000 or not name or name == "" then return end
    x, y = x / 1000, y / 1000
    local key = ns.PoolKey(name)
    name = ns.PoolLocalName(name, key)
    db.pools[mapID] = db.pools[mapID] or {}
    local list = db.pools[mapID]
    for _, p in ipairs(list) do
        if ns.SamePool(p, name, key, x, y) then
            -- другой рыбак видит косяк сейчас: продлеваем срок (автора своего не меняем)
            p.t = time()
            if p.by then p.by = sender end
            if p.fished then p.fished, p.catches = nil, 0 end
            if ns.RefreshPoolPins then ns.RefreshPoolPins() end
            return
        end
    end
    table.insert(list, 1, { name = ns.Truncate(name, 40), key = key, x = x, y = y, t = time(), seen = 1, by = sender })
    while #list > 30 do table.remove(list) end
    D("косяк от", sender, name)
end

local function OnPrice(sender, id, copper)
    id, copper = tonumber(id), tonumber(copper)
    if not id or not copper or copper <= 0 or copper > 1e9 then return end
    local p = db.prices[id]
    if p and p.t and time() - p.t < 1800 and not p.by then return end -- свои свежие цены не трогаем
    db.prices[id] = { p = math.floor(copper), t = time(), by = sender }
end

local function OnCatch(sender, mapID, id)
    mapID, id = tonumber(mapID), tonumber(id)
    if not mapID or not id then return end
    db.netCatches[mapID] = db.netCatches[mapID] or {}
    local m = db.netCatches[mapID]
    m[id] = (m[id] or 0) + 1
end

local function OnDerby(sender, n)
    n = tonumber(n)
    if not n or n < 0 or n > 200 then return end
    ns.derbyBoard[sender] = { n = n, t = time() }
end

ns.On("CHAT_MSG_ADDON", function(prefix, msg, chatType, sender)
    if prefix ~= PREFIX or type(msg) ~= "string" or type(sender) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local short = Short(sender)
    if short == (Me()) then return end
    -- защита от потока: больше 20 сообщений в минуту от одного игрока не разбираем
    local now = GetTime()
    local r = rate[short]
    if not r or now - r.t > 60 then r = { t = now, n = 0 }; rate[short] = r end
    r.n = r.n + 1
    if r.n > 20 then return end
    peers[short] = time()
    local kind, a, b, c, d = strsplit(";", msg, 5)
    if kind == "P" then OnPool(short, a, b, c, d)
    elseif kind == "R" then OnPrice(short, a, b)
    elseif kind == "C" then OnCatch(short, a, b)
    elseif kind == "D" then OnDerby(short, a)
    elseif kind == "F" then
        local mapID, x, y = tonumber(a), tonumber(b), tonumber(c)
        if mapID and x and y and ns.FindPool then
            local p = ns.FindPool(mapID, x / 1000, y / 1000, 0.02)
            if p then ns.MarkPoolFished(mapID, p, false, short) end
        end
    end
end)

-- Таблица турнира: лучшие по числу Tastyfish за последние 2 часа
function ns.DerbyBoardText(n)
    local list = {}
    for name, e in pairs(ns.derbyBoard) do
        if time() - e.t < 7200 then table.insert(list, { name = name, n = e.n }) end
    end
    if ns.DerbyStatus and ns.DerbyStatus() then
        table.insert(list, { name = (Me()) .. L[" (вы)"], n = ns.ItemCount(data.TASTYFISH) })
    end
    if #list <= 1 then return nil end
    table.sort(list, function(a, b) return a.n > b.n end)
    local parts = {}
    for i = 1, math.min(n or 3, #list) do
        table.insert(parts, ("%d. %s %d"):format(i, list[i].name, list[i].n))
    end
    return table.concat(parts, ", ")
end

function ns.NetPeers()
    local n = 0
    for _, t in pairs(peers) do if time() - t < 3600 then n = n + 1 end end
    return n
end

function ns.NetStatusText()
    local NAMES = { GUILD = L["гильдия"], RAID = L["рейд"], PARTY = L["группа"], CHANNEL = L["канал FishMateNet"] }
    local where = {}
    for _, t in ipairs(Targets()) do table.insert(where, NAMES[t[1]] or t[1]) end
    local state
    if #where > 0 then
        state = table.concat(where, ", ")
    elseif not db.netGuild and not db.netGroup and not db.netChannel then
        state = L["выключен (все флажки сняты)"]
    else
        -- флажки стоят, но делиться не с кем: нет гильдии, группы и канала
        state = L["сейчас не с кем: вы не в гильдии и не в группе. Включите общий канал, чтобы видеть косяки всех рыбаков с FishMate"]
    end
    return (L["Обмен: %s; рыбаков с FishMate за час: %d"]):format(state, ns.NetPeers())
end

---------------------------------------------------------------------------
-- Канал FishMateNet
---------------------------------------------------------------------------

function ns.ApplyNetChannel()
    if db.netChannel then
        if not ChannelIndex() and JoinTemporaryChannel then pcall(JoinTemporaryChannel, CHANNEL) end
        -- скрыть канал из окон чата: сообщения аддона там всё равно не видны
        C_Timer.After(1, function()
            if ChatFrame_RemoveChannel then
                for i = 1, (NUM_CHAT_WINDOWS or 10) do
                    local f = _G["ChatFrame" .. i]
                    if f then pcall(ChatFrame_RemoveChannel, f, CHANNEL) end
                end
            end
        end)
    elseif ChannelIndex() and LeaveChannelByName then
        pcall(LeaveChannelByName, CHANNEL)
    end
end

ns.OnInit(function()
    db = ns.db
    db.netCatches = db.netCatches or {}
end)

ns.OnLogin(function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(PREFIX)
    end
    -- вход в канал разрешён только по нажатию: сделаем это при первом клике или забросе
    if db.netChannel then ns.netJoinPending = true end
end)
