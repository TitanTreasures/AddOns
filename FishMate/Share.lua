-- FishMate: делимся уловом с игроками рядом.
-- Канал эмоций аддон может писать сам, без нажатия (в отличие от "Сказать",
-- "Крик" и номерных каналов - туда игра пускает только по клику или клавише).
-- Эмоцию видят все игроки поблизости, даже без аддона: "Ваня вытащил [рыба]".
--
-- Режимы автосообщений (/fm emote): off - выкл, rare - только новинки зоны и
-- редкая добыча, all - каждый улов. Между сообщениями есть пауза, чтобы не спамить.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

local MAX_LEN = 250
local lastEmote = 0

local function Send(text, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not fn then return false end
    -- игра уже отказала в этом канале - не повторяем ошибку на каждом улове
    if ns.chatBlocked and ns.chatBlocked[chatType] then return false end
    ns.MarkAction("chat:" .. tostring(chatType))
    local ok, err = pcall(fn, text, chatType, nil, target)
    if not ok then D("не удалось отправить:", err) end
    return ok
end

ns.SendChat = Send

-- Эмоции, которые появляются не от нажатия игрока (улов, достижение, авто-выключение),
-- игра блокирует. Такие сообщения ждут в очереди и уходят при следующем нажатии:
-- заброс, клик по миру, кнопка FishMate.
local pending = {}
function ns.QueueEmote(text)
    if not text or text == "" then return end
    for _, t in ipairs(pending) do if t == text then return end end
    table.insert(pending, text)
    while #pending > 3 do table.remove(pending, 1) end
end

-- Вызывать только из обработчика нажатия
function ns.FlushChat()
    if ns.netJoinPending and ns.ApplyNetChannel then
        ns.netJoinPending = false
        pcall(ns.ApplyNetChannel)
    end
    if #pending == 0 then return end
    local list = pending
    pending = {}
    for _, text in ipairs(list) do Send(text, "EMOTE") end
end

function ns.PendingChat() return #pending end

local function Verb()
    -- UnitSex: 2 - мужской, 3 - женский
    return (UnitSex and UnitSex("player") == 3) and L["вытащила"] or L["вытащил"]
end

-- Автоматическая эмоция после улова
function ns.EmoteCatch(caught, zoneName)
    local mode = db.emoteMode
    if mode ~= "rare" and mode ~= "all" then return end
    if InCombatLockdown() then return end

    -- выбираем, о чём сказать: новинка зоны или редкая вещь важнее обычной рыбы
    local pick
    for _, c in ipairs(caught) do
        local quality = ns.ItemQuality(c.id) or 1
        local special = c.isNew or quality >= 2
        if special and not (pick and pick.special) then
            pick = { c = c, special = true }
        elseif not pick and quality >= 1 then
            pick = { c = c, special = false }
        end
    end
    if not pick then return end
    if mode == "rare" and not pick.special then return end

    local now = GetTime()
    local cooldown = pick.special and 15 or (db.emoteCooldown or 45)
    if now - lastEmote < cooldown then return end

    local c = pick.c
    local text = Verb() .. " " .. (c.link or ns.ItemLink(c.id)) .. (c.qty > 1 and (" x" .. c.qty) or "")
    if c.isNew then text = text .. L[" - первый такой улов здесь!"] end
    local rank = ns.GetFishingSkill()
    if rank then text = text .. L[" (навык "] .. rank .. ")" end
    if #text > MAX_LEN then return end

    ns.QueueEmote(text)
    lastEmote = now
end

-- Сводка "что ловится тут" одним сообщением.
-- channel: emote (по умолчанию), say, party, raid, guild или номер канала.
local CHANNELS = {
    emote = "EMOTE", e = "EMOTE", say = "SAY", s = "SAY", party = "PARTY", p = "PARTY",
    raid = "RAID", guild = "GUILD", g = "GUILD",
}

function ns.ShareZone(channel)
    local z = ns.ZoneStats(true)
    if not z or z.catches == 0 then
        ns.Print(L["в этой зоне вы ещё ничего не поймали."])
        return
    end

    -- самая частая добыча без серого мусора
    local list = {}
    for id, count in pairs(z.items) do
        if (ns.ItemQuality(id) or 1) >= 1 then table.insert(list, { id = id, count = count }) end
    end
    table.sort(list, function(a, b) return a.count > b.count end)

    local text = (L["Ловлю тут (%s): "]):format(z.name or "?")
    local parts = 0
    for i = 1, math.min(4, #list) do
        local piece = ("%s %d%%"):format(ns.ItemLink(list[i].id), math.floor(list[i].count / z.catches * 100 + 0.5))
        local candidate = text .. (parts > 0 and ", " or "") .. piece
        if #candidate > MAX_LEN - 45 then break end
        text, parts = candidate, parts + 1
    end
    local rank = ns.GetFishingSkill()
    text = text .. (L[" - %d уловов%s"]):format(z.catches, rank and (L[", навык "] .. rank) or "")
    if #text <= MAX_LEN - 11 then text = text .. " [FishMate]" end

    local key = (channel or ""):lower()
    local chatType, target = CHANNELS[key ~= "" and key or "emote"], nil
    if not chatType and tonumber(key) then chatType, target = "CHANNEL", tonumber(key) end
    if not chatType then
        ns.Print(L["канал не понят. Пример: /fm share, /fm share say, /fm share guild, /fm share 1"])
        return
    end
    if chatType == "PARTY" and not IsInGroup() then ns.Print(L["вы не в группе."]); return end
    if chatType == "RAID" and not IsInRaid() then ns.Print(L["вы не в рейде."]); return end
    if chatType == "GUILD" and not IsInGuild() then ns.Print(L["вы не в гильдии."]); return end
    Send(text, chatType, target)
end

---------------------------------------------------------------------------
-- Начало и итоги рыбалки
---------------------------------------------------------------------------

-- Деньги текстом: в сообщения чата нельзя вставлять значки монет
function ns.MoneyPlain(copper)
    copper = math.floor((copper or 0) + 0.5)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then table.insert(parts, g .. L["з"]) end
    if s > 0 then table.insert(parts, s .. L["с"]) end
    if c > 0 or #parts == 0 then table.insert(parts, c .. L["м"]) end
    return table.concat(parts, " ")
end

local function Female() return UnitSex and UnitSex("player") == 3 end

local lastStartEmote = -1000

function ns.OnFishingStart()
    if not db.emoteStart then return end
    -- не чаще раза в 10 минут: авто-режим может включаться и выключаться часто
    if GetTime() - lastStartEmote < 600 then return end
    lastStartEmote = GetTime()
    ns.QueueEmote("[FishMate] " .. (Female() and L["Начала"] or L["Начал"]) .. L[" рыбачить!"])
end

-- Самая ценная добыча сессии (без серого мусора)
local function BestCatch(items)
    local bestID, bestPrice
    for id in pairs(items) do
        if (ns.ItemQuality(id) or 1) >= 1 then
            local price = ns.PriceOf(id)
            if not bestPrice or price > bestPrice then bestID, bestPrice = id, price end
        end
    end
    return bestID
end

-- Текст итогов: обязательная часть + необязательные куски, пока влезают в 255 символов
function ns.SummaryText(s)
    if not s then return nil end
    local minutes = math.max(1, math.floor(ns.SessionSeconds(s) / 60 + 0.5))
    local text = (L["[FishMate] %s рыбалку: %d мин, улов %d из %d забросов"])
        :format(Female() and L["Закончила"] or L["Закончил"], minutes, s.catches, s.casts)

    local extras = {}
    if (s.missed or 0) > 0 then table.insert(extras, (L["без улова %d"]):format(s.missed)) end
    if (s.escapes or 0) > 0 then table.insert(extras, (L["сорвалось %d"]):format(s.escapes)) end
    local value = ns.ItemsValue(s.items)
    if value > 0 then table.insert(extras, L["на "] .. ns.MoneyPlain(value)) end
    local best = BestCatch(s.items)
    if best then table.insert(extras, L["лучший улов "] .. ns.ItemLink(best)) end

    for _, piece in ipairs(extras) do
        local candidate = text .. ", " .. piece
        if #candidate <= MAX_LEN then text = candidate end
    end
    return text
end

function ns.OnFishingEnd(s)
    if not db.emoteEnd or not s or (s.catches or 0) == 0 then return end
    local text = ns.SummaryText(s)
    if text then ns.QueueEmote(text) end
end

function ns.EmoteCommand(arg)
    arg = (arg or ""):lower()
    if arg == "off" or arg == "rare" or arg == "all" then
        db.emoteMode = arg
    elseif arg == "" then
        -- по кругу: off -> rare -> all -> off
        db.emoteMode = (db.emoteMode == "off" and "rare") or (db.emoteMode == "rare" and "all") or "off"
    else
        ns.Print(L["режимы: /fm emote off / rare / all"])
        return
    end
    local names = { off = L["выкл"], rare = L["только новинки зоны и редкая добыча"], all = L["каждый улов (не чаще раза в 45 с)"] }
    ns.Print(L["эмоции об улове: "] .. names[db.emoteMode])
end

ns.OnInit(function()
    db = ns.db
    if db.emoteMode == nil then db.emoteMode = "off" end
end)
