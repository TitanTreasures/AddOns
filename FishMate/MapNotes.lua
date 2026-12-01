-- FishMate: метки рыбалки на карте мира.
-- На карте континента над каждой зоной: с какого навыка ловить и до какого
-- качать ("25-75" оранжевым - будут срывы, "-150" зелёным - без срывов, пока
-- не откроется зона сложнее). На карте зоны: та же подсказка, какие косяки
-- там бывают (по таблицам улова и по вашим находкам) и отметки косяков.
-- ПКМ по метке - "Скрыть"; вернуть: /fm map restore или кнопка в настройках.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

local canvas
local labels, pins = {}, {}
local menu

-- Рыба, которая водится косяками, и признаки обломков кораблей в таблице
local POOL_FISH = { 6358, 6359, 6522, 13422, 21071, 21153 }
local WRECK_WORDS = { "Crate", "Chest" }

---------------------------------------------------------------------------
-- Диапазоны навыка
---------------------------------------------------------------------------

local tiers
local function Tiers()
    if tiers then return tiers end
    local set, list = {}, {}
    for _, base in pairs(data.ZONE_BASE) do
        if not set[base] then set[base] = true; table.insert(list, base) end
    end
    table.sort(list)
    tiers = list
    return list
end

-- Возвращает: начало оранжевого, без срывов, конец зелёного (или nil)
function ns.ZoneSkillRange(mapID)
    local base = data.ZONE_BASE[mapID]
    if not base then return nil end
    local from = math.max(1, base + 45)  -- шанс поймать около 50%
    local noMiss = math.max(1, base + 95)
    local greenTo
    for _, b in ipairs(Tiers()) do
        if b > base then greenTo = b + 95; break end
    end
    if greenTo then greenTo = math.min(greenTo, 300) end
    if greenTo and greenTo <= noMiss then greenTo = nil end
    return from, noMiss, greenTo
end

function ns.ZoneRangeText(mapID)
    local from, noMiss, greenTo = ns.ZoneSkillRange(mapID)
    if not from then return nil end
    local text
    if from >= noMiss then
        text = ("|cff33ff33%d|r"):format(noMiss)
    else
        text = ("|cffff9933%d-%d|r"):format(from, noMiss)
    end
    if greenTo then
        text = text .. ("|cff33ff33-%d|r"):format(greenTo)
    elseif noMiss < 300 then
        text = text .. "|cff33ff33-300|r"
    end
    return text
end

-- Какие косяки могут быть в зоне
function ns.ZonePools(mapID)
    local names, seen = {}, {}
    local function Add(text)
        if text and not seen[text] then seen[text] = true; table.insert(names, text) end
    end
    local tables = data.FISHDB and data.FISHDB[mapID]
    local wreck = false
    if tables then
        local ids = {}
        for _, t in ipairs(tables) do
            for _, r in ipairs(t.rows) do
                if r[1] ~= 0 then ids[r[1]] = true end
                for _, w in ipairs(WRECK_WORDS) do
                    if r[2]:find(w, 1, true) then wreck = true end
                end
            end
        end
        for _, id in ipairs(POOL_FISH) do
            if ids[id] then Add(ns.ItemName(id) or (L["косяк "] .. id)) end
        end
    end
    for _, p in ipairs((db.pools and db.pools[mapID]) or {}) do Add(p.name) end
    if wreck then Add(L["обломки кораблей (сундуки)"]) end
    return names
end

---------------------------------------------------------------------------
-- Меню "Скрыть"
---------------------------------------------------------------------------

local function ShowMenu(key, title, pool, mapID)
    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "FishMateMapMenu", UIParent, template)
        menu:SetSize(150, 62)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        if menu.SetBackdrop then
            menu:SetBackdrop({
                bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
            menu:SetBackdropColor(0, 0, 0, 0.9)
        end
        menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        menu.title:SetPoint("TOP", 0, -8)
        menu.title:SetWidth(136)
        local hide = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        hide:SetSize(66, 20)
        hide:SetPoint("BOTTOMLEFT", 8, 8)
        hide:SetText(L["Скрыть"])
        hide:SetScript("OnClick", function()
            db.mapHidden[menu.key] = true
            menu:Hide()
            ns.RefreshMapLabels()
            ns.Print(L["метка скрыта. Вернуть: /fm map restore или в настройках."])
        end)
        local cancel = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        cancel:SetSize(66, 20)
        cancel:SetPoint("BOTTOMRIGHT", -8, 8)
        cancel:SetText(L["Отмена"])
        cancel:SetScript("OnClick", function() menu:Hide() end)
        menu.fished = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        menu.fished:SetSize(136, 20)
        menu.fished:SetPoint("BOTTOM", 0, 30)
        menu.fished:SetText(L["Косяк выловлен"])
        menu.fished:SetScript("OnClick", function()
            if menu.pool then ns.MarkPoolFished(menu.mapID, menu.pool, true) end
            menu:Hide()
        end)
        menu:SetScript("OnUpdate", function(self)
            if not (WorldMapFrame and WorldMapFrame:IsShown()) then self:Hide() end
        end)
    end
    menu.key, menu.pool, menu.mapID = key, pool, mapID
    menu.title:SetText(ns.Truncate(title or "", 24))
    menu.fished:SetShown(pool ~= nil)
    menu:SetHeight(pool and 88 or 62)
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, y / scale - 4)
    menu:Show()
end

---------------------------------------------------------------------------
-- Метки
---------------------------------------------------------------------------

local function ZoneTooltip(self)
    local id = self.zoneID
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local info = C_Map.GetMapInfo(id)
    GameTooltip:AddLine((info and info.name) or "?")
    local from, noMiss, greenTo = ns.ZoneSkillRange(id)
    if from < noMiss then
        GameTooltip:AddLine((L["С навыка %d: ловится, но часть рыбы срывается."]):format(from), 1, 0.6, 0.2, true)
    end
    GameTooltip:AddLine((L["С навыка %d: без срывов."]):format(noMiss), 0.2, 1, 0.2, true)
    if greenTo then
        GameTooltip:AddLine((L["После %d лучше перейти в зону сложнее - там рыба ценнее."]):format(greenTo), 0.2, 1, 0.2, true)
    end
    local effective = ns.EffectiveSkill()
    if effective then
        local chance = math.max(0, math.min(1, (effective - data.ZONE_BASE[id]) * 0.01 + 0.05))
        GameTooltip:AddLine((L["Ваш навык с бонусами %d: шанс %d%%"]):format(effective, math.floor(chance * 100)), 1, 1, 1)
    end
    local pools = ns.ZonePools(id)
    if #pools > 0 then
        GameTooltip:AddLine(L["Косяки: "] .. table.concat(pools, ", "), 0.6, 0.8, 1, true)
    end
    local tables = data.FISHDB and data.FISHDB[id]
    if tables then
        local top = {}
        for _, r in ipairs(ns.ResolveRows(tables[1].rows)) do
            if not r.quest and r.chance and r.chance >= 5 then
                table.insert(top, (r.id and ns.ItemName(r.id) or r.en) .. (" %d%%"):format(math.floor(r.chance + 0.5)))
            end
        end
        if #top > 0 then GameTooltip:AddLine(L["Открытая вода: "] .. table.concat(top, ", "), 0.8, 0.8, 0.8, true) end
    end
    GameTooltip:AddLine(L["ПКМ - скрыть метку"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function GetLabel(i)
    local l = labels[i]
    if l then return l end
    l = CreateFrame("Button", nil, canvas)
    l:SetSize(90, 18)
    l:RegisterForClicks("RightButtonUp")
    l.text = l:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    l.text:SetPoint("CENTER")
    l.text:SetShadowOffset(1, -1)
    l.sub = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l.sub:SetPoint("TOP", l.text, "BOTTOM", 0, -1)
    l:SetScript("OnEnter", ZoneTooltip)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    l:SetScript("OnClick", function(self)
        local info = C_Map.GetMapInfo(self.zoneID)
        ShowMenu(self.key, info and info.name)
    end)
    labels[i] = l
    return l
end

local function GetPin(i)
    local p = pins[i]
    if p then return p end
    p = CreateFrame("Button", nil, canvas)
    p:SetSize(16, 16)
    p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p.tex = p:CreateTexture(nil, "OVERLAY")
    p.tex:SetAllPoints()
    p.tex:SetTexture("Interface\\Icons\\Trade_Fishing")
    p.num = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    p.num:SetPoint("BOTTOM", p, "TOP", 0, 0)
    p:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.pool.name)
        GameTooltip:AddLine((L["%.1f, %.1f - %s назад"]):format(self.pool.x * 100, self.pool.y * 100,
            ns.FormatDuration(time() - (self.pool.t or time()))), 1, 1, 1)
        if self.pool.by then GameTooltip:AddLine(L["Сообщил: "] .. self.pool.by, 0.6, 0.8, 1) end
        if (self.pool.catches or 0) > 0 then
            GameTooltip:AddLine((L["Выловлено здесь: %d"]):format(self.pool.catches), 1, 0.82, 0)
        end
        local left = ns.PoolMinutesLeft and ns.PoolMinutesLeft(self.pool)
        if left then GameTooltip:AddLine((L["Пропадёт с карты через %d мин"]):format(left), 0.7, 0.7, 0.7) end
        GameTooltip:AddLine(L["ЛКМ - метка TomTom, ПКМ - скрыть или \"выловлен\""], 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ShowMenu(self.key, self.pool.name, self.pool, self.mapID)
        elseif not ns.AddWaypoint(self.mapID, self.pool) then
            ns.Print(L["для меток нужен аддон TomTom."])
        end
    end)
    pins[i] = p
    return p
end

local function Place(frame, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", canvas, "TOPLEFT", (canvas:GetWidth() or 0) * x, -(canvas:GetHeight() or 0) * y)
    frame:SetFrameLevel((canvas:GetFrameLevel() or 1) + 2000)
    frame:Show()
end

function ns.RefreshMapLabels()
    if not canvas then return end
    for _, l in ipairs(labels) do l:Hide() end
    for _, p in ipairs(pins) do p:Hide() end
    if not db.showMapLabels or not WorldMapFrame:IsShown() then return end
    local mapID = WorldMapFrame:GetMapID()
    if not mapID then return end

    local n = 0
    local showZones, showPools = db.showMapZones ~= false, db.showMapPools ~= false
    if data.ZONE_BASE[mapID] then
        -- карта зоны: подсказка в верхнем левом углу
        local key = "z:" .. mapID
        if showZones and not db.mapHidden[key] then
            n = n + 1
            local l = GetLabel(n)
            l.zoneID, l.key = mapID, key
            l.text:SetText(L["Рыбалка: "] .. ns.ZoneRangeText(mapID))
            local pools = ns.ZonePools(mapID)
            l.sub:SetText(#pools > 0 and ns.Truncate(L["Косяки: "] .. table.concat(pools, ", "), 70) or "")
            l:SetSize(math.max(140, (l.text:GetStringWidth() or 0) + 10), 18)
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -16)
            l:SetFrameLevel((canvas:GetFrameLevel() or 1) + 2000)
            l:Show()
        end
        -- косяки
        local i = 0
        for _, p in ipairs((db.pools and db.pools[mapID]) or {}) do
            local pkey = ("p:%d:%s:%d:%d"):format(mapID, p.name, math.floor(p.x * 100), math.floor(p.y * 100))
            if showPools and not db.mapHidden[pkey] and ns.PoolActive(p) then
                i = i + 1
                local pin = GetPin(i)
                pin.pool, pin.mapID, pin.key = p, mapID, pkey
                pin.tex:SetVertexColor(p.by and 0.6 or 1, p.by and 0.8 or 1, 1)
                local order = ns.RouteOrder and ns.RouteOrder(p)
                pin.num:SetText(order and tostring(order) or "")
                Place(pin, p.x, p.y)
            end
        end
        return
    end

    -- карта континента: метка над каждой зоной
    if not showZones then return end
    for zoneID in pairs(data.ZONE_BASE) do
        local key = "z:" .. zoneID
        local info = C_Map.GetMapInfo(zoneID)
        if info and info.parentMapID == mapID and not db.mapHidden[key] and C_Map.GetMapRectOnMap then
            local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, zoneID, mapID)
            if ok and minX and maxX > minX then
                n = n + 1
                local l = GetLabel(n)
                l.zoneID, l.key = zoneID, key
                l.text:SetText(ns.ZoneRangeText(zoneID))
                l.sub:SetText("")
                l:SetSize(math.max(60, (l.text:GetStringWidth() or 0) + 8), 18)
                Place(l, (minX + maxX) / 2, (minY + maxY) / 2 + 0.025)
            end
        end
    end
end

function ns.RestoreMapLabels()
    wipe(db.mapHidden)
    ns.RefreshMapLabels()
    ns.Print(L["все скрытые метки на карте возвращены."])
end

---------------------------------------------------------------------------
-- Кнопка в левом верхнем углу карты, рядом с кнопками других аддонов
---------------------------------------------------------------------------
local mapButton

local function Sub(key)
    local f = WorldMapFrame and WorldMapFrame[key]
    return type(f) == "table" and f or nil
end

local function UpdateMapButton()
    if not mapButton then return end
    local on = db.showMapLabels and db.showMapZones ~= false
    mapButton.icon:SetDesaturated(not on)
    mapButton.icon:SetAlpha(on and 1 or 0.5)
end

local function MapButtonTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("FishMate")
    local zones = db.showMapLabels and db.showMapZones ~= false
    local pools = db.showMapLabels and db.showMapPools ~= false
    GameTooltip:AddDoubleLine(L["ЛКМ: уровни рыбалки по зонам"], zones and L["вкл"] or L["выкл"], 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["ПКМ: косяки на карте"], pools and L["вкл"] or L["выкл"], 1, 1, 1, 1, 1, 1)
    GameTooltip:Show()
end

-- Ставим кнопку под нижней из чужих круглых кнопок у левого края карты
local function PlaceMapButton()
    local box = Sub("ScrollContainer") or WorldMapFrame
    local left, top = box:GetLeft(), box:GetTop()
    local y = -4
    if left and top then
        local lowest
        for _, parent in ipairs({ WorldMapFrame, Sub("ScrollContainer"), Sub("BorderFrame") }) do
            if parent and parent.GetChildren then
                for _, f in ipairs({ parent:GetChildren() }) do
                    if f ~= mapButton and f.IsShown and f:IsShown() and f.GetLeft then
                        local fl, ft, fb, w, h = f:GetLeft(), f:GetTop(), f:GetBottom(), f:GetWidth(), f:GetHeight()
                        if fl and ft and fb and w and h and w >= 16 and w <= 48 and h >= 16 and h <= 48
                            and math.abs(fl - left) < 40 and ft <= top + 6 and ft >= top - 400 then
                            if not lowest or fb < lowest then lowest = fb end
                        end
                    end
                end
            end
        end
        if lowest then y = lowest - top - 2 end
    end
    mapButton:ClearAllPoints()
    mapButton:SetPoint("TOPLEFT", box, "TOPLEFT", 4, y)
end

local function CreateMapButton()
    if mapButton or not WorldMapFrame then return end
    local b = CreateFrame("Button", "FishMateWorldMapButton", Sub("ScrollContainer") or WorldMapFrame)
    b:SetSize(32, 32)
    b:SetFrameStrata("HIGH")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
    b.icon:SetSize(20, 20)
    b.icon:SetPoint("CENTER", 0, 0)
    if b.icon.SetMask then pcall(b.icon.SetMask, b.icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b.border:SetSize(54, 54)
    b.border:SetPoint("TOPLEFT", 0, 0)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:SetScript("OnClick", function(self, button)
        if not db.showMapLabels then
            db.showMapLabels = true
            db.showMapZones, db.showMapPools = button ~= "RightButton", button == "RightButton"
        elseif button == "RightButton" then
            db.showMapPools = db.showMapPools == false
        else
            db.showMapZones = db.showMapZones == false
        end
        ns.RefreshMapLabels()
        UpdateMapButton()
        MapButtonTooltip(self)
    end)
    b:SetScript("OnEnter", MapButtonTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mapButton = b
    ns.mapButton = b
    UpdateMapButton()
    PlaceMapButton()
end

function ns.UpdateMapButton() UpdateMapButton() end

local function Setup()
    if canvas or not WorldMapFrame then return end
    canvas = (WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas())
        or (WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child)
    if not canvas then return end
    CreateMapButton()
    WorldMapFrame:HookScript("OnShow", function()
        ns.RefreshMapLabels()
        UpdateMapButton()
        -- другие аддоны ставят свои кнопки при открытии карты - ждём их
        C_Timer.After(0, function() if mapButton then PlaceMapButton() end end)
    end)
    if WorldMapFrame.OnMapChanged then
        hooksecurefunc(WorldMapFrame, "OnMapChanged", function() ns.RefreshMapLabels() end)
    end
    canvas:HookScript("OnSizeChanged", function()
        ns.RefreshMapLabels()
        if mapButton then PlaceMapButton() end
    end)
    D("метки карты подключены")
end

ns.OnInit(function()
    db = ns.db
    db.mapHidden = db.mapHidden or {}
    if db.showMapLabels == nil then db.showMapLabels = true end
end)
ns.OnLogin(Setup)
ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_WorldMap" then Setup() end
end)
ns.Listen("POOL", function()
    if WorldMapFrame and WorldMapFrame:IsShown() then ns.RefreshMapLabels() end
end)
