-- FishMate: предметы.
-- 1) Контейнеры из улова (сундуки, ящики, моллюски): одна кнопка открывает
--    следующий, аддон запоминает, что из них выпало.
-- 2) Продажа серого улова у торговца и предупреждение о местах в сумках.
-- 3) Окно "Повар": что приготовить из рыбы в сумках, выгода, известные рецепты,
--    кнопки "Открыть кулинарию" и "Костёр".
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db, char

---------------------------------------------------------------------------
-- Сумки
---------------------------------------------------------------------------

local function SlotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) == "table" then
            return info.itemID, info.hasLoot, info.isLocked, info.stackCount or 1, info.quality
        end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, locked, quality, _, lootable, link = GetContainerItemInfo(bag, slot)
        return ns.ItemIDFromLink(link), lootable, locked, count or 1, quality
    end
    return nil
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function UseItem(bag, slot)
    if C_Container and C_Container.UseContainerItem then return C_Container.UseContainerItem(bag, slot) end
    if UseContainerItem then return UseContainerItem(bag, slot) end
end

-- Свободные обычные ячейки (без сумок для трав, руды и т.п.)
function ns.FreeBagSlots()
    if not ((C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots) then return nil end
    local free = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n, family
        if C_Container and C_Container.GetContainerNumFreeSlots then
            n, family = C_Container.GetContainerNumFreeSlots(bag)
        elseif GetContainerNumFreeSlots then
            n, family = GetContainerNumFreeSlots(bag)
        end
        if n and (family == nil or family == 0) then free = free + n end
    end
    return free
end

---------------------------------------------------------------------------
-- Контейнеры
---------------------------------------------------------------------------

local openBtn
local pendingOpen     -- { id = контейнер, t = время нажатия }
local containerDirty = false

-- Все контейнеры в сумках: список { id, bag, slot }
function ns.FindContainers()
    local list = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local id, hasLoot, locked = SlotInfo(bag, slot)
            if id and hasLoot and not locked then
                table.insert(list, { id = id, bag = bag, slot = slot })
            end
        end
    end
    return list
end

-- Обновляет защищённую кнопку. В бою атрибуты менять нельзя - отложим.
function ns.UpdateContainerButton()
    if not openBtn then return end
    if InCombatLockdown() then containerDirty = true; return end
    containerDirty = false
    local list = ns.FindContainers()
    local first = list[1]
    if first then
        openBtn:SetAttribute("type", "macro")
        openBtn:SetAttribute("macrotext", ("/use %d %d"):format(first.bag, first.slot))
        openBtn.containerID = first.id
        openBtn:SetText((L["Открыть (%d)"]):format(#list))
        openBtn:Enable()
    else
        openBtn:SetAttribute("type", nil)
        openBtn:SetAttribute("macrotext", nil)
        openBtn.containerID = nil
        openBtn:SetText(L["Контейнеров нет"])
        openBtn:Disable()
    end
end

-- Кнопку создаёт UI.lua на панели
function ns.CreateContainerButton(parent, x, y, width)
    openBtn = CreateFrame("Button", "FishMateOpenButton", parent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    openBtn:SetSize(width, 22)
    openBtn:SetPoint("TOPLEFT", x, y)
    openBtn:RegisterForClicks("AnyUp")
    openBtn:SetAttribute("useOnKeyDown", false)
    openBtn:SetScript("PostClick", function(self)
        if self.containerID then pendingOpen = { id = self.containerID, t = GetTime() } end
    end)
    openBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.containerID then
            GameTooltip:SetItemByID(self.containerID)
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine(L["Открывает сундуки, ящики и моллюски из сумок по одному."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Что из них выпало - в окне \"Коллекция\"."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    openBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.UpdateContainerButton()
    return openBtn
end

-- Сводка добычи из контейнеров: строки текста
function ns.ContainerLootLines()
    local lines = {}
    for cid, items in pairs(db.containerLoot or {}) do
        local opened = items.opened or 0
        local parts, value = {}, 0
        for id, qty in pairs(items) do
            if type(id) == "number" then
                table.insert(parts, { id = id, qty = qty })
                value = value + ns.PriceOf(id) * qty
            end
        end
        table.sort(parts, function(a, b) return a.qty > b.qty end)
        local shown = {}
        for i = 1, math.min(4, #parts) do
            table.insert(shown, ns.ItemLink(parts[i].id) .. " x" .. parts[i].qty)
        end
        table.insert(lines, (L["%s: открыто %d, в среднем %s\n   %s"]):format(
            ns.ItemLink(cid), opened, ns.Money(opened > 0 and math.floor(value / opened) or 0),
            #shown > 0 and table.concat(shown, ", ") or "-"))
    end
    return lines
end

local function RecordContainerLoot()
    if not pendingOpen or GetTime() - pendingOpen.t > 3 then pendingOpen = nil; return end
    local cid = pendingOpen.id
    pendingOpen = nil
    db.containerLoot = db.containerLoot or {}
    local log = db.containerLoot[cid] or { opened = 0 }
    db.containerLoot[cid] = log
    log.opened = (log.opened or 0) + 1
    for i = 1, GetNumLootItems() do
        local id = ns.ItemIDFromLink(GetLootSlotLink(i))
        local qty = select(3, GetLootSlotInfo(i)) or 1
        if id then log[id] = (log[id] or 0) + math.max(1, qty) end
    end
    D("записана добыча из контейнера", cid)
end

---------------------------------------------------------------------------
-- Продажа серого улова
---------------------------------------------------------------------------

-- Предметы, которые хоть раз приходили с рыбалки
local function CaughtIDs()
    local set = {}
    for _, z in pairs(db.catches or {}) do
        for id in pairs(z.items or {}) do set[id] = true end
    end
    return set
end

function ns.JunkToSell()
    local caught = CaughtIDs()
    local list, total = {}, 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local id, _, locked, count, quality = SlotInfo(bag, slot)
            if id and not locked and caught[id] then
                quality = quality or ns.ItemQuality(id)
                local price = ns.ItemSellPrice(id) or 0
                if quality == 0 and price > 0 then
                    table.insert(list, { bag = bag, slot = slot, id = id, count = count or 1 })
                    total = total + price * (count or 1)
                end
            end
        end
    end
    return list, total
end

local selling = false
function ns.SellJunk(manual)
    if selling then return end
    local list, total = ns.JunkToSell()
    if #list == 0 then
        if manual then ns.Print(L["серого улова в сумках нет."]) end
        return
    end
    selling = true
    local i = 0
    local function Next()
        i = i + 1
        local e = list[i]
        if not e or not (MerchantFrame and MerchantFrame:IsShown()) then
            selling = false
            if i > 1 then ns.Print((L["продан серый улов: %d шт. на %s"]):format(i - 1, ns.Money(total))) end
            return
        end
        UseItem(e.bag, e.slot)
        C_Timer.After(0.15, Next)
    end
    Next()
end

---------------------------------------------------------------------------
-- Места в сумках
---------------------------------------------------------------------------

local bagWarned = false
local function CheckBags()
    local limit = db.bagWarn or 0
    if limit <= 0 or not ns.modeOn then bagWarned = false; return end
    local free = ns.FreeBagSlots()
    if not free then return end
    if free <= limit then
        if not bagWarned then
            bagWarned = true
            ns.Alert(free == 0 and L["Сумки полны - улов пропадёт!"] or (L["Мало места в сумках: "] .. free))
        end
    elseif free > limit + 1 then
        bagWarned = false
    end
end

---------------------------------------------------------------------------
-- Повар
---------------------------------------------------------------------------

-- Название без первой буквы: регистр кириллицы string.lower не меняет
local function Norm(name)
    if type(name) ~= "string" then return nil end
    return name:match("^[%z\1-\127\194-\244][\128-\191]*(.*)$") or name
end

function ns.IsDishKnown(dishID)
    if not char.knownDishes or not next(char.knownDishes) then return nil end
    local name = Norm(ns.ItemName(dishID))
    if not name then return nil end
    return char.knownDishes[name] == true
end

local function CookingName() return ns.SpellName(2550) or L["Кулинария"] end

local function ReadTradeSkill()
    local list = {}
    if GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo then
        local line = GetTradeSkillLine()
        if line ~= CookingName() then return nil end
        for i = 1, GetNumTradeSkills() do
            local name, kind = GetTradeSkillInfo(i)
            if name and kind ~= "header" then table.insert(list, name) end
        end
        return list
    end
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        local profName = ok and type(info) == "table" and info.professionName
        if profName and profName ~= CookingName() then return nil end
        for _, rid in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
            local r = C_TradeSkillUI.GetRecipeInfo(rid)
            if r and r.learned and r.name then table.insert(list, r.name) end
        end
        return list
    end
    return nil
end

local function LearnRecipes()
    local ok, list = pcall(ReadTradeSkill)
    if not ok or not list or #list == 0 then return end
    char.knownDishes = {}
    for _, name in ipairs(list) do char.knownDishes[Norm(name)] = true end
    D("известных рецептов кулинарии:", #list)
    if ns.RefreshCook then ns.RefreshCook() end
end

-- Рыба в сумках, которую можно приготовить
function ns.CookList()
    local counts = {}
    ns.ForEachBagItem(function(id)
        if data.COOK[id] and not counts[id] then counts[id] = ns.ItemCount(id) end
    end)
    local cookRank = ns.GetCookingSkill()
    local list = {}
    for raw, count in pairs(counts) do
        local dish = data.COOK[raw]
        local r = data.RECIPES[dish]
        local rawP = ns.PriceOf(raw)
        local dishP = ns.PriceOf(dish)
        table.insert(list, {
            raw = raw, dish = dish, count = count,
            skill = r and r.skill, known = ns.IsDishKnown(dish),
            canSkill = not (r and r.skill and cookRank and cookRank < r.skill),
            profit = (dishP - rawP) * count, rawP = rawP, dishP = dishP,
        })
    end
    table.sort(list, function(a, b) return a.profit > b.profit end)
    return list
end

local cookWin

local function CreateCookWindow()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    cookWin = CreateFrame("Frame", "FishMateCook", UIParent, template)
    cookWin:SetSize(440, 340)
    cookWin:SetPoint("CENTER", 0, 40)
    cookWin:SetFrameStrata("DIALOG")
    cookWin:SetClampedToScreen(true)
    cookWin:SetMovable(true)
    cookWin:EnableMouse(true)
    cookWin:RegisterForDrag("LeftButton")
    cookWin:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    cookWin:SetScript("OnDragStop", cookWin.StopMovingOrSizing)
    if cookWin.SetBackdrop then
        cookWin:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    local close = CreateFrame("Button", nil, cookWin, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() if not InCombatLockdown() then cookWin:Hide() end end)
    local title = cookWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -14)
    title:SetText(L["Повар: что приготовить из улова"])

    cookWin.skill = cookWin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cookWin.skill:SetPoint("TOPLEFT", 18, -36)
    cookWin.skill:SetWidth(404)
    cookWin.skill:SetJustifyH("LEFT")

    cookWin.empty = cookWin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cookWin.empty:SetPoint("TOPLEFT", 18, -60)
    cookWin.empty:SetWidth(404)
    cookWin.empty:SetJustifyH("LEFT")
    cookWin.rows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, cookWin)
        row:SetSize(404, 28)
        row:SetPoint("TOPLEFT", 18, -56 - (i - 1) * 30)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("TOPLEFT", 0, 0)
        row.text:SetWidth(310)
        row.text:SetHeight(28)
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.btn:SetSize(88, 20)
        row.btn:SetPoint("TOPRIGHT", 0, -2)
        row.btn:SetText(L["Готовить"])
        row.btn:SetScript("OnClick", function(self)
            local e = self:GetParent().entry
            if e then ns.CookDish(e.dish, e.count) end
        end)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.entry.dish)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cookWin.rows[i] = row
    end

    local cookBtn = CreateFrame("Button", "FishMateCookOpenButton", cookWin, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    cookBtn:SetSize(150, 22)
    cookBtn:SetPoint("BOTTOMLEFT", 18, 16)
    cookBtn:RegisterForClicks("AnyUp")
    cookBtn:SetAttribute("useOnKeyDown", false)
    cookBtn:SetAttribute("type", "macro")
    cookBtn:SetAttribute("macrotext", "/cast " .. CookingName())
    cookBtn:SetText(L["Открыть кулинарию"])

    local fireName = ns.SpellName(818)
    local fireBtn = CreateFrame("Button", "FishMateCampfireButton", cookWin, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    fireBtn:SetSize(110, 22)
    fireBtn:SetPoint("LEFT", cookBtn, "RIGHT", 8, 0)
    fireBtn:RegisterForClicks("AnyUp")
    fireBtn:SetAttribute("useOnKeyDown", false)
    fireBtn:SetAttribute("type", "macro")
    fireBtn:SetAttribute("macrotext", "/cast " .. (fireName or L["Базовый костер"]))
    fireBtn:SetText(L["Костёр"])
    fireBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Готовить можно только у огня."], 1, 1, 1)
        GameTooltip:AddLine(L["Костёр требует навык кулинарии и простую древесину (у торговцев)."], 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    fireBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local sellBtn = CreateFrame("Button", nil, cookWin, "UIPanelButtonTemplate")
    sellBtn:SetSize(120, 22)
    sellBtn:SetPoint("LEFT", fireBtn, "RIGHT", 8, 0)
    sellBtn:SetText(L["Цены (аук)"])
    sellBtn:SetScript("OnClick", function() ns.ScanPrices() end)

    cookWin:SetScript("OnShow", function() ns.RefreshCook() end)
    cookWin:Hide()
end

function ns.RefreshCook()
    if not cookWin or not cookWin:IsShown() then return end
    local rank, maxRank = ns.GetCookingSkill()
    local known = char.knownDishes and next(char.knownDishes)
    cookWin.skill:SetText((L["Кулинария: %s. %s"]):format(
        rank and (rank .. "/" .. (maxRank or "?")) or L["не изучена"],
        known and L["Известные рецепты взяты из окна кулинарии."]
              or L["|cffffcc00Откройте окно кулинарии один раз - аддон запомнит рецепты.|r"]))

    local list = ns.CookList()
    cookWin.empty:SetText(#list == 0 and L["В сумках нет рыбы, из которой аддон знает блюда."] or "")
    for i, row in ipairs(cookWin.rows) do
        local e = list[i]
        row.entry = e
        if e then
            local status
            if e.known == true then status = L["|cff33ff33рецепт есть|r"]
            elseif e.known == false then status = L["|cffff5555рецепта нет|r"]
            else status = L["|cff999999рецепт: ?|r"] end
            if not e.canSkill then status = status .. (L[", |cffff5555нужно %d|r"]):format(e.skill) end
            local profit = e.profit >= 0 and ("|cff33ff33+%s|r"):format(ns.Money(e.profit))
                                          or ("|cffff5555-%s|r"):format(ns.Money(-e.profit))
            row.text:SetText((L["%s x%d -> %s\n   %s, выгода: %s"]):format(
                ns.ItemLink(e.raw), e.count, ns.ItemLink(e.dish), status, profit))
            row.btn:SetText((L["Готовить %d"]):format(e.count))
            if e.known == false or not e.canSkill then row.btn:Disable() else row.btn:Enable() end
            row:Show()
        else
            row:Hide()
        end
    end
end

-- Приготовить партию (по клику игрока). Окно кулинарии должно быть открыто.
local function Same(a, b)
    if not a or not b then return false end
    return Norm(a) == Norm(b)
end

function ns.CookDish(dishID, count)
    local dishName = ns.ItemName(dishID)
    if not dishName then return end
    -- старый интерфейс профессий
    if GetTradeSkillLine and GetNumTradeSkills and DoTradeSkill then
        if GetTradeSkillLine() ~= CookingName() or GetNumTradeSkills() == 0 then
            ns.Print(L["сначала откройте кулинарию кнопкой \"Открыть кулинарию\" (и разведите огонь), потом нажмите снова."])
            return
        end
        for i = 1, GetNumTradeSkills() do
            local name, kind, available = GetTradeSkillInfo(i)
            if kind ~= "header" and Same(name, dishName) then
                local n = math.min(count, available or count)
                if n <= 0 then ns.Print(L["не хватает продуктов или рядом нет огня."]); return end
                DoTradeSkill(i, n)
                ns.Print((L["готовлю %s x%d."]):format(ns.ItemLink(dishID), n))
                return
            end
        end
        ns.Print(L["этого рецепта нет в списке кулинарии."])
        return
    end
    -- новый интерфейс
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.CraftRecipe then
        for _, rid in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
            local r = C_TradeSkillUI.GetRecipeInfo(rid)
            if r and r.learned and Same(r.name, dishName) then
                C_TradeSkillUI.CraftRecipe(rid, count)
                ns.Print((L["готовлю %s x%d."]):format(ns.ItemLink(dishID), count))
                return
            end
        end
        ns.Print(L["откройте кулинарию кнопкой \"Открыть кулинарию\" и нажмите снова."])
    end
end

function ns.ToggleCook()
    if InCombatLockdown() then ns.Print(L["в бою окно повара открыть нельзя."]); return end
    if not cookWin then CreateCookWindow() end
    if cookWin:IsShown() then cookWin:Hide() else cookWin:Show() end
end

---------------------------------------------------------------------------
-- События
---------------------------------------------------------------------------

ns.OnInit(function()
    db, char = ns.db, ns.char
    db.containerLoot = db.containerLoot or {}
end)

ns.On("BAG_UPDATE_DELAYED", function()
    ns.UpdateContainerButton()
    CheckBags()
    if ns.RefreshCook then ns.RefreshCook() end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    if containerDirty then ns.UpdateContainerButton() end
end)

ns.On("LOOT_OPENED", function()
    if IsFishingLoot and IsFishingLoot() then return end
    RecordContainerLoot()
end)

ns.On("MERCHANT_SHOW", function()
    if db.autoSellJunk then C_Timer.After(0.3, function() ns.SellJunk(false) end) end
end)

ns.On("TRADE_SKILL_SHOW", function() C_Timer.After(0.5, LearnRecipes) end)
ns.On("TRADE_SKILL_LIST_UPDATE", LearnRecipes)

ns.OnModeChange(function(on) if on then bagWarned = false; CheckBags() end end)
