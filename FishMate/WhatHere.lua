-- FishMate: окно "Что тут ловится".
-- Показывает таблицу улова текущей зоны и места (подзоны) из базы FishDB.lua
-- с шансами, а рядом - сколько поймали вы сами здесь.
-- Подзоны в базе по-английски: русское название аддон связывает с таблицей сам,
-- когда вы поймаете рыбу, которая есть только в одной из таблиц зоны.
-- Для зон без базы окно показывает ваш собственный улов.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db
local win

local MAX_ROWS = 18

local function SubZone()
    local s = GetSubZoneText and GetSubZoneText() or ""
    return s or ""
end

-- Строки таблицы с рассчитанным шансом
function ns.ResolveRows(rows)
    local sum, rest = 0, nil
    for _, r in ipairs(rows) do
        if r[4] ~= "q" then
            if r[3] then sum = sum + r[3] else rest = r end
        end
    end
    local out = {}
    for _, r in ipairs(rows) do
        local chance = r[3]
        if r == rest then chance = math.max(0, 100 - sum) end
        table.insert(out, { id = r[1] ~= 0 and r[1] or nil, en = r[2], chance = chance, quest = r[4] == "q", rest = (r == rest) })
    end
    table.sort(out, function(a, b)
        if a.quest ~= b.quest then return not a.quest end
        return (a.chance or 0) > (b.chance or 0)
    end)
    return out
end

local function TableHas(t, id)
    for _, r in ipairs(t.rows) do
        if r[1] == id then return true end
    end
    return false
end

-- Индекс таблицы зоны для подзоны: (номер, как определили)
function ns.SpotIndex(mapID, sub)
    local tables = data.FISHDB[mapID]
    if not tables then return nil end
    sub = sub or SubZone()
    if sub ~= "" then
        for i, t in ipairs(tables) do
            for _, name in ipairs(t.spots or {}) do
                if name == sub then return i, "name" end
            end
        end
        local learned = db.spotLearn[mapID] and db.spotLearn[mapID][sub]
        if learned then
            local best, bestN = nil, 0
            for i, n in pairs(learned) do
                if n > bestN then best, bestN = i, n end
            end
            if best and tables[best] then return best, "learned" end
        end
    end
    if #tables == 1 then return 1, "only" end
    return 1, "guess"
end

-- Обучение: улов, который есть только в одной таблице зоны, указывает подзону
local function Learn(mapID, sub, caught)
    local tables = data.FISHDB[mapID]
    if not tables or #tables < 2 or sub == "" then return end
    for _, c in ipairs(caught) do
        local hits = {}
        for i, t in ipairs(tables) do
            if TableHas(t, c.id) then table.insert(hits, i) end
        end
        if #hits == 1 then
            db.spotLearn[mapID] = db.spotLearn[mapID] or {}
            local l = db.spotLearn[mapID][sub] or {}
            db.spotLearn[mapID][sub] = l
            l[hits[1]] = (l[hits[1]] or 0) + 1
            D("подзона", sub, "-> таблица", hits[1])
        end
    end
end

local function SpotStats(mapID, sub, create)
    if not mapID then return nil end
    local m = db.spotStats[mapID]
    if not m then
        if not create then return nil end
        m = {}
        db.spotStats[mapID] = m
    end
    local s = m[sub]
    if not s and create then
        s = { catches = 0, items = {} }
        m[sub] = s
    end
    return s
end

ns.Listen("CATCH", function(caught, z)
    local mapID = z and z.mapID
    if not mapID then return end
    local sub = SubZone()
    local s = SpotStats(mapID, sub, true)
    s.catches = s.catches + 1
    for _, c in ipairs(caught) do s.items[c.id] = (s.items[c.id] or 0) + c.qty end
    Learn(mapID, sub, caught)
    if win and win:IsShown() then ns.RefreshWhatHere() end
end)

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------

local function ItemText(id, en)
    if id then
        local name = ns.ItemName(id)
        if name then
            local q = ns.ItemQuality(id)
            local color = (q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex) or "|cffffffff"
            return color .. name .. "|r"
        end
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return "|cffaaaaaa" .. en .. "|r"
end

local function Pct(v)
    if not v then return "-" end
    if v < 0.1 then return "<0.1%" end
    if v < 1 then return ("%.1f%%"):format(v) end
    if v == math.floor(v) then return ("%d%%"):format(v) end
    return ("%.1f%%"):format(v)
end

local function CreateWindow()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    win = CreateFrame("Frame", "FishMateHere", UIParent, template)
    win:SetSize(470, 470)
    win:SetPoint("CENTER", -200, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateHere") end
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOP", 0, -14)
    win.title:SetWidth(400)

    win.info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.info:SetPoint("TOPLEFT", 18, -34)
    win.info:SetWidth(434)
    win.info:SetJustifyH("LEFT")
    win.info:SetJustifyV("TOP")
    win.info:SetHeight(42)

    local function Head(text, x, width, justify)
        local fs = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, -80)
        fs:SetWidth(width)
        fs:SetJustifyH(justify)
        fs:SetText(text)
    end
    Head(L["Улов"], 22, 250, "LEFT")
    Head(L["Шанс (база)"], 270, 80, "RIGHT")
    Head(L["У вас здесь"], 356, 90, "RIGHT")

    win.rows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, win)
        row:SetSize(430, 15)
        row:SetPoint("TOPLEFT", 20, -94 - (i - 1) * 15)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 2, 0)
        row.name:SetWidth(250)
        row.name:SetJustifyH("LEFT")
        row.chance = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.chance:SetPoint("LEFT", 250, 0)
        row.chance:SetWidth(80)
        row.chance:SetJustifyH("RIGHT")
        row.mine = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.mine:SetPoint("LEFT", 336, 0)
        row.mine:SetWidth(90)
        row.mine:SetJustifyH("RIGHT")
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        row:SetScript("OnEnter", function(self)
            if not self.itemID and not self.en then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.itemID then
                GameTooltip:SetItemByID(self.itemID)
            else
                GameTooltip:AddLine(self.en, 1, 1, 1)
                GameTooltip:AddLine(L["Название из базы (английское): ID предмета неизвестен."], 0.7, 0.7, 0.7, true)
            end
            if self.note then GameTooltip:AddLine(self.note, 1, 0.82, 0, true) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self)
            if self.itemID and IsAltKeyDown and IsAltKeyDown() and ns.AddGoal then
                ns.AddGoal("item", self.itemID, 20)
            elseif self.itemID and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                ChatEdit_InsertLink(ns.ItemLink(self.itemID))
            end
        end)
        win.rows[i] = row
    end

    win.other = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.other:SetPoint("TOPLEFT", 18, -94 - MAX_ROWS * 15 - 8)
    win.other:SetWidth(434)
    win.other:SetJustifyH("LEFT")
    win.other:SetJustifyV("TOP")
    win.other:SetHeight(64)

    win.source = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.source:SetPoint("BOTTOMLEFT", 18, 14)
    win.source:SetWidth(434)
    win.source:SetJustifyH("LEFT")

    win:SetScript("OnShow", function() ns.RefreshWhatHere() end)
    win:Hide()
end

local function SetRow(i, item)
    local row = win.rows[i]
    if not item then row:Hide(); return end
    row.itemID, row.en, row.note = item.id, item.en, item.note
    row.name:SetText(item.text)
    row.chance:SetText(item.chanceText or "")
    row.mine:SetText(item.mineText or "")
    row:Show()
end

local function TableLabel(t)
    if not t.spots then return L["открытая вода зоны"] end
    return table.concat(t.spots, ", ")
end

function ns.RefreshWhatHere()
    if not win or not win:IsShown() then return end
    local mapID, zoneName = ns.CurrentMap()
    local sub = SubZone()
    win.title:SetText((L["Что тут ловится: %s%s"]):format(zoneName or "?", sub ~= "" and (" - " .. sub) or ""))

    -- навык и шанс без срывов
    local infoLines = {}
    local base, noMiss = ns.ZoneRequirement(mapID)
    local chance = ns.CatchChance(mapID)
    if base then
        table.insert(infoLines, (L["Без срывов с навыка %d, у вас шанс %d%%."]):format(noMiss, math.floor((chance or 0) * 100)))
    end

    local tables = data.FISHDB[mapID]
    local mine = SpotStats(mapID, sub, false)
    local mineCatches = mine and mine.catches or 0
    local items = {}
    local listed = {}

    local idx, how
    if tables then
        idx, how = ns.SpotIndex(mapID, sub)
        local t = tables[idx]
        local howText = ({
            name = L["по названию места"], learned = L["по вашему улову здесь"],
            only = L["в зоне одна таблица"], guess = L["|cffffcc00место не определено, показана открытая вода - поймайте пару рыб|r"],
        })[how] or ""
        table.insert(infoLines, (L["Таблица: %s (%s)."]):format(TableLabel(t), howText))
        if t.partial then table.insert(infoLines, L["|cffffcc00В базе для этого места не все строки.|r"]) end
        for _, r in ipairs(ns.ResolveRows(t.rows)) do
            local n = r.id and mine and mine.items[r.id]
            if r.id then listed[r.id] = true end
            table.insert(items, {
                id = r.id, en = r.en, text = ItemText(r.id, r.en) .. (r.quest and L[" |cffffcc00(задание)|r"] or ""),
                chanceText = r.quest and ("|cffffcc00" .. Pct(r.chance) .. "|r") or Pct(r.chance),
                mineText = (n and mineCatches > 0) and ("%d (%s)"):format(n, Pct(n / mineCatches * 100)) or "",
                note = r.quest and L["Ловится только при взятом задании."] or (r.rest and L["Шанс - всё, что осталось от других строк таблицы."] or nil),
            })
        end
    else
        table.insert(infoLines, L["|cffffcc00Этой зоны пока нет в базе - показан ваш улов здесь.|r"])
    end

    -- что вы ловили здесь, а в базе этого нет
    if mine then
        local extra = {}
        for id, n in pairs(mine.items) do
            if not listed[id] then table.insert(extra, { id = id, n = n }) end
        end
        table.sort(extra, function(a, b) return a.n > b.n end)
        for _, e in ipairs(extra) do
            table.insert(items, {
                id = e.id, en = "?", text = ItemText(e.id, L["предмет "] .. e.id) .. (tables and L[" |cff33ff33(нет в базе)|r"] or ""),
                chanceText = "-", mineText = ("%d (%s)"):format(e.n, Pct(e.n / mineCatches * 100)),
            })
        end
    end
    -- что ловили здесь другие рыбаки с FishMate
    local net = db.netCatches and db.netCatches[mapID]
    if net then
        for id, n in pairs(net) do
            if not listed[id] and not (mine and mine.items[id]) then
                table.insert(items, {
                    id = id, en = "?", text = ItemText(id, L["предмет "] .. id) .. L[" |cff66ccff(от других)|r"],
                    chanceText = "-", mineText = "|cff66ccff" .. n .. L[" у других|r"],
                    note = L["Это поймали в зоне другие игроки с FishMate."],
                })
            end
        end
    end
    table.insert(infoLines, mineCatches > 0 and (L["Ваш улов в этом месте: %d."]):format(mineCatches) or L["Здесь вы ещё ничего не поймали."])
    win.info:SetText(table.concat(infoLines, "\n"))

    for i = 1, MAX_ROWS do SetRow(i, items[i]) end
    if #items == 0 then
        SetRow(1, { text = L["|cff999999Нет данных. Порыбачьте здесь - аддон запомнит улов.|r"] })
    end

    -- другие места этой зоны
    local other = {}
    if tables and #tables > 1 then
        for i, t in ipairs(tables) do
            if i ~= idx then
                local top = {}
                for _, r in ipairs(ns.ResolveRows(t.rows)) do
                    if not r.quest and r.chance and r.chance >= 5 then
                        table.insert(top, ItemText(r.id, r.en) .. " " .. Pct(r.chance))
                    end
                    if #top >= 3 then break end
                end
                table.insert(other, ("|cffffd100%s:|r %s"):format(ns.Truncate(TableLabel(t), 40), table.concat(top, ", ")))
            end
        end
    end
    win.other:SetText(#other > 0 and (L["Другие места зоны:\n"] .. table.concat(other, "\n")) or "")
    win.source:SetText(L["База: wowforever.ninja (таблицы оригинальной игры). Shift+клик - в чат, Alt+клик - цель."])
end

function ns.ToggleWhatHere()
    if not win then CreateWindow() end
    if win:IsShown() then win:Hide() else win:Show() end
end

function FishMate_WhatHere() ns.ToggleWhatHere() end
BINDING_NAME_FISHMATE_HERE = L["Что тут ловится"]

ns.OnInit(function()
    db = ns.db
    db.spotStats = db.spotStats or {}
    db.spotLearn = db.spotLearn or {}
end)

ns.On("ZONE_CHANGED", function() if win and win:IsShown() then ns.RefreshWhatHere() end end)
ns.On("ZONE_CHANGED_INDOORS", function() if win and win:IsShown() then ns.RefreshWhatHere() end end)
ns.On("ZONE_CHANGED_NEW_AREA", function() if win and win:IsShown() then ns.RefreshWhatHere() end end)
