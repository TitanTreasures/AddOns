-- FishMate: косяки на миникарте и "выловленные" косяки.
-- Косяк запоминается, когда вы наводите на него курсор (его название в подсказке).
-- Улов рядом с известным косяком засчитывается ему; после N уловов (настройка,
-- обычно в косяке 3-5 рыб) косяк считается выловленным и пропадает с карты и
-- миникарты. Если навести на него курсор снова - он вернётся. Отметить вручную:
-- ПКМ по значку на карте -> "Косяк выловлен". Другие FishMate узнают об этом.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local D = ns.D
local db

local NEAR_YARDS = 70  -- косяк записан по месту игрока, когда навели курсор (а это бывает издалека)

---------------------------------------------------------------------------
-- Размер карты в ярдах (для расстояний)
---------------------------------------------------------------------------

local sizeCache = {}
function ns.MapSizeYards(mapID)
    if sizeCache[mapID] ~= nil then return sizeCache[mapID] or nil end
    sizeCache[mapID] = false
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok1, _, p0 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(0, 0))
    local ok2, _, p1 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(1, 1))
    if not (ok1 and ok2 and p0 and p1) then return nil end
    local x0, y0 = p0:GetXY()
    local x1, y1 = p1:GetXY()
    local size = { w = math.abs(y0 - y1), h = math.abs(x0 - x1) }
    if size.w <= 0 or size.h <= 0 then return nil end
    sizeCache[mapID] = size
    return size
end

-- Смещение в ярдах от (x1,y1) до (x2,y2): восток, юг
local function OffsetYards(mapID, x1, y1, x2, y2)
    local size = ns.MapSizeYards(mapID)
    if not size then return nil end
    return (x2 - x1) * size.w, (y2 - y1) * size.h
end

function ns.PoolDistance(mapID, p)
    local px, py = ns.PlayerXY(mapID)
    if not px then return nil end
    local dx, dy = OffsetYards(mapID, px, py, p.x, p.y)
    if not dx then return nil end
    return math.sqrt(dx * dx + dy * dy)
end

function ns.FindPool(mapID, x, y, tolerance)
    for _, p in ipairs((db.pools and db.pools[mapID]) or {}) do
        if math.abs(p.x - x) <= tolerance and math.abs(p.y - y) <= tolerance then return p end
    end
end

---------------------------------------------------------------------------
-- Срок жизни: косяк, который давно не видели (курсором, уловом или от других
-- FishMate), считается пропавшим. Через сутки запись удаляется совсем.
---------------------------------------------------------------------------

local function LastSeen(p)
    return math.max(p.t or 0, p.lastCatch or 0)
end

function ns.PoolExpired(p)
    local ttl = db.poolTTL or 0
    return ttl > 0 and (time() - LastSeen(p)) > ttl * 60
end

function ns.PoolActive(p)
    return not p.fished and not ns.PoolExpired(p)
end

-- Сколько минут косяку осталось до исчезновения (nil - без срока)
function ns.PoolMinutesLeft(p)
    local ttl = db.poolTTL or 0
    if ttl <= 0 then return nil end
    return math.max(0, math.ceil((ttl * 60 - (time() - LastSeen(p))) / 60))
end

local function PurgeOld()
    local removed = 0
    for mapID, list in pairs(db.pools or {}) do
        for i = #list, 1, -1 do
            if time() - LastSeen(list[i]) > 24 * 3600 then
                table.remove(list, i)
                removed = removed + 1
            end
        end
        if #list == 0 then db.pools[mapID] = nil end
    end
    if removed > 0 then D("удалено старых косяков:", removed) end
end

---------------------------------------------------------------------------
-- Выловлен
---------------------------------------------------------------------------

function ns.MarkPoolFished(mapID, p, share, by)
    if not p or p.fished then return end
    p.fished = time()
    if not by then ns.Fire("POOL_FISHED", mapID, p) end
    if by then
        -- чужие косяки молча убираем с карты; в чат - только те, что в вашей зоне,
        -- и не чаще раза в минуту: на большом сервере их выловят сотни
        if mapID == ns.CurrentMap() and db.poolNotice ~= false and GetTime() - (ns.lastPoolNotice or -999) > 60 then
            ns.lastPoolNotice = GetTime()
            ns.Print((L["%s: косяк \"%s\" выловлен - убран с карты."]):format(by, p.name))
        end
    else
        ns.Print((L["косяк \"%s\" выловлен - убран с карты. Наведёте на него курсор снова - вернётся."]):format(p.name))
    end
    if share and ns.NetSend then
        ns.NetSend(("F;%d;%d;%d"):format(mapID, math.floor(p.x * 1000), math.floor(p.y * 1000)))
    end
    if ns.route and ns.RouteOrder and ns.RouteOrder(p) then
        -- следующая точка маршрута
        for i, q in ipairs(ns.route.list) do
            if q == p then table.remove(ns.route.list, i); break end
        end
    end
    ns.RefreshPoolPins()
    if ns.RefreshMapLabels then ns.RefreshMapLabels() end
    if ns.RefreshUI then ns.RefreshUI() end
end

-- Ближайший невыловленный косяк рядом с игроком
function ns.NearestPool(mapID, maxYards)
    local best, bestD
    for _, p in ipairs((db.pools and db.pools[mapID]) or {}) do
        if ns.PoolActive(p) then
            local d = ns.PoolDistance(mapID, p)
            if d and d <= (maxYards or NEAR_YARDS) and (not bestD or d < bestD) then best, bestD = p, d end
        end
    end
    return best, bestD
end

ns.Listen("CATCH", function(caught, z)
    local mapID = z and z.mapID
    if not mapID then return end
    local p = ns.NearestPool(mapID)
    if not p then return end
    p.catches = (p.catches or 0) + 1
    p.lastCatch = time()
    D("улов у косяка", p.name, p.catches)
    if (db.poolSize or 0) > 0 and p.catches >= db.poolSize then
        ns.MarkPoolFished(mapID, p, true)
    end
end)

---------------------------------------------------------------------------
-- Миникарта
---------------------------------------------------------------------------

-- Диаметр миникарты в ярдах по уровням приближения (как в HereBeDragons)
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local INDOOR  = { [0] = 300, 240, 180, 120, 80, 50 }

local pins = {}
local updater

local function GetPin(i)
    local p = pins[i]
    if p then return p end
    p = CreateFrame("Button", nil, Minimap)
    p:SetSize(14, 14)
    p:SetFrameStrata("MEDIUM")
    p:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    p.tex = p:CreateTexture(nil, "OVERLAY")
    p.tex:SetAllPoints()
    p.tex:SetTexture("Interface\\Icons\\Trade_Fishing")
    p.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.pool.name)
        if self.dist then GameTooltip:AddLine((L["%d ярдов"]):format(math.floor(self.dist)), 1, 1, 1) end
        if (self.pool.catches or 0) > 0 then
            GameTooltip:AddLine((L["Выловлено здесь: %d из ~%d"]):format(self.pool.catches, db.poolSize or 0), 1, 0.82, 0)
        end
        local left = ns.PoolMinutesLeft(self.pool)
        if left then GameTooltip:AddLine((L["Пропадёт с карты через %d мин, если его не увидеть снова"]):format(left), 0.7, 0.7, 0.7, true) end
        if self.pool.by then GameTooltip:AddLine(L["Сообщил: "] .. self.pool.by, 0.6, 0.8, 1) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pins[i] = p
    return p
end

local function HideAll()
    for _, p in ipairs(pins) do p:Hide() end
end

local function UpdateMinimapPins()
    if not Minimap or not db.minimapPools then HideAll(); return end
    local mapID = ns.CurrentMap()
    local list = mapID and db.pools and db.pools[mapID]
    local px, py
    if mapID then px, py = ns.PlayerXY(mapID) end
    if not list or not px then HideAll(); return end

    local zoom = Minimap:GetZoom() or 0
    local indoors = IsIndoors and IsIndoors()
    local radius = ((indoors and INDOOR[zoom] or OUTDOOR[zoom]) or 400) / 2
    local half = (Minimap:GetWidth() or 140) / 2

    local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
    local facing
    if rotate then
        local ok, f = pcall(GetPlayerFacing)
        if not ok or not f or (issecretvalue and issecretvalue(f)) then HideAll(); return end
        facing = f
    end

    local n = 0
    for _, p in ipairs(list) do
        if ns.PoolActive(p) then
            local dx, dy = OffsetYards(mapID, px, py, p.x, p.y)
            if dx then
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist <= radius * 0.95 then
                    -- восток -> вправо, юг -> вниз
                    local ox, oy = dx / radius * half, -dy / radius * half
                    if facing then
                        local c, s = math.cos(facing), math.sin(facing)
                        ox, oy = ox * c + oy * s, -ox * s + oy * c
                    end
                    n = n + 1
                    local pin = GetPin(n)
                    pin.pool, pin.dist = p, dist
                    pin.tex:SetVertexColor(p.by and 0.6 or 1, p.by and 0.8 or 1, 1)
                    pin:ClearAllPoints()
                    pin:SetPoint("CENTER", Minimap, "CENTER", ox, oy)
                    pin:Show()
                end
            end
        end
    end
    for i = n + 1, #pins do pins[i]:Hide() end
end

function ns.RefreshPoolPins()
    pcall(UpdateMinimapPins)
end

ns.OnInit(function()
    db = ns.db
    if db.poolSize == nil then db.poolSize = 4 end
    if db.minimapPools == nil then db.minimapPools = true end
    if db.poolTTL == nil then db.poolTTL = 30 end
end)

ns.OnLogin(function()
    PurgeOld()
    if not Minimap then return end
    updater = CreateFrame("Frame")
    local acc = 0
    updater:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.2 then return end
        acc = 0
        ns.RefreshPoolPins()
    end)
end)
