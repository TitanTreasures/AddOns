-- FishMate: снаряжение для рыбалки.
-- Окно с ячейками, как у персонажа: для каждой можно выбрать вещь, которую FishMate
-- наденет при включении режима рыбалки (и снимет после), или оставить "не менять".
-- Удочка - тоже ячейка. Аддон сам показывает лучшие вещи по бонусу к рыбной ловле
-- и подсказывает, если в сумках появилось что-то лучше.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db, char

-- Ячейки окна: слот, имя ячейки в игре, запасное название
local SLOTS = {
    { 1, "HeadSlot", "HEADSLOT", "Голова" },
    { 2, "NeckSlot", "NECKSLOT", "Шея" },
    { 3, "ShoulderSlot", "SHOULDERSLOT", "Плечи" },
    { 15, "BackSlot", "BACKSLOT", "Спина" },
    { 5, "ChestSlot", "CHESTSLOT", "Грудь" },
    { 9, "WristSlot", "WRISTSLOT", "Запястья" },
    { 10, "HandsSlot", "HANDSSLOT", "Кисти рук" },
    { 6, "WaistSlot", "WAISTSLOT", "Пояс" },
    { 7, "LegsSlot", "LEGSSLOT", "Ноги" },
    { 8, "FeetSlot", "FEETSLOT", "Ступни" },
    { 11, "Finger0Slot", "FINGER0SLOT", "Палец 1" },
    { 12, "Finger1Slot", "FINGER1SLOT", "Палец 2" },
    { 13, "Trinket0Slot", "TRINKET0SLOT", "Аксессуар 1" },
    { 14, "Trinket1Slot", "TRINKET1SLOT", "Аксессуар 2" },
    { 16, "MainHandSlot", "MAINHANDSLOT", "Удочка" },
}

-- Куда надевается предмет
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
}

local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function SlotName(def)
    return _G[def[3]] or L[def[4]]
end

local function IsPole(id)
    local classID, subClassID = ns.ItemClass(id)
    return classID == data.POLE_CLASS and subClassID == data.POLE_SUBCLASS
end

local function FitsSlot(id, slot)
    if slot == 16 then return IsPole(id) end
    if not GetInstant then return false end
    local _, _, _, loc = GetInstant(id)
    for _, s in ipairs(EQUIP_SLOTS[loc] or {}) do
        if s == slot then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Бонус к рыбной ловле: характеристика предмета или строка "Рыбная ловля +5" в подсказке
---------------------------------------------------------------------------

local bonusCache = {}
local function FishingName()
    local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(7620))
        or (GetSpellInfo and GetSpellInfo(7620))
    return name or L["Рыбная ловля"]
end

function ns.FishingBonus(id)
    if not id then return 0 end
    if bonusCache[id] then return bonusCache[id] end
    local bonus = ns.PoleBonus(id) or 0
    if bonus == 0 and C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, info = pcall(C_TooltipInfo.GetItemByID, id)
        local fishing = FishingName()
        if ok and type(info) == "table" and type(info.lines) == "table" then
            for _, line in ipairs(info.lines) do
                local text = line.leftText
                if type(text) == "string" and not (ns.IsSecret and ns.IsSecret(text)) and text:find(fishing, 1, true) then
                    local n = tonumber(text:match("%+(%d+)"))
                    if n then bonus = n; break end
                end
            end
        end
    end
    -- нулевой бонус не запоминаем: данные предмета могли ещё не прийти с сервера
    if bonus > 0 then bonusCache[id] = bonus end
    return bonus
end

-- Вещи для ячейки: из сумок и надетые, лучшие по бонусу - первыми
function ns.GearCandidates(slot)
    local list, seen = {}, {}
    local function Add(id)
        if id and not seen[id] and FitsSlot(id, slot) then
            seen[id] = true
            table.insert(list, id)
        end
    end
    for _, def in ipairs(SLOTS) do Add(GetInventoryItemID("player", def[1])) end
    ns.ForEachBagItem(Add)
    -- обычное снаряжение, которое сейчас в сумках (снято на время рыбалки)
    for _, id in pairs(char.gearSwapped or {}) do if id ~= 0 then Add(id) end end
    table.sort(list, function(a, b)
        local ba, bb = ns.FishingBonus(a), ns.FishingBonus(b)
        if ba ~= bb then return ba > bb end
        return (ns.ItemName(a) or "") < (ns.ItemName(b) or "")
    end)
    return list
end

---------------------------------------------------------------------------
-- Набор: char.fishingGear[слот] = itemID. Удочка хранится как раньше - char.pole.
---------------------------------------------------------------------------

local function Set() char.fishingGear = char.fishingGear or {}; return char.fishingGear end

function ns.GearChoice(slot)
    if slot == 16 then return char.pole end
    return Set()[slot]
end

function ns.SetGearChoice(slot, id)
    if slot == 16 then
        char.pole = id
        if ns.RefreshCastMacro then ns.RefreshCastMacro() end
    else
        Set()[slot] = id
    end
    if ns.RefreshGearWindow then ns.RefreshGearWindow() end
end

-- Лучшее для каждой ячейки: только вещи с бонусом; кольца и аксессуары - разные
function ns.PickBestGear()
    local used, changed = {}, 0
    for _, def in ipairs(SLOTS) do
        local slot = def[1]
        local best
        for _, id in ipairs(ns.GearCandidates(slot)) do
            -- сколько экземпляров есть (кольца и аксессуары - не одну вещь в обе ячейки)
            local worn = 0
            for _, d in ipairs(SLOTS) do if GetInventoryItemID("player", d[1]) == id then worn = worn + 1 end end
            local copies = math.max(1, ns.ItemCount(id), worn)
            if ns.FishingBonus(id) > 0 and (used[id] or 0) < copies then
                best = id
                break
            end
        end
        if best then
            used[best] = (used[best] or 0) + 1
            if ns.GearChoice(slot) ~= best then changed = changed + 1 end
            ns.SetGearChoice(slot, best)
        end
    end
    return changed
end

-- Сумма бонусов набора
function ns.GearSetBonus()
    local total = 0
    for _, def in ipairs(SLOTS) do
        local id = ns.GearChoice(def[1])
        if id then total = total + ns.FishingBonus(id) end
    end
    return total
end

-- Надеть набор (кроме удочки - её надевает режим рыбалки, как раньше).
-- Что было надето в этих ячейках, запоминаем, чтобы вернуть.
function ns.EquipFishingGear(silent)
    if InCombatLockdown() then
        if not silent then ns.Print(L["в бою снаряжение не сменить."]) end
        return
    end
    char.gearSwapped = char.gearSwapped or {}
    local list = {}
    for slot, id in pairs(Set()) do
        local now = GetInventoryItemID("player", slot)
        if id and now ~= id and (ns.ItemCount(id) > 0) then
            if char.gearSwapped[slot] == nil then char.gearSwapped[slot] = now or 0 end
            table.insert(list, { slot = slot, id = id })
        end
    end
    if #list > 0 then
        D("надеваю снаряжение для рыбалки:", #list)
        ns.EquipQueue(list)
    end
    return #list
end

-- Вернуть обычные вещи - только там, где всё ещё надета вещь из набора
function ns.RestoreNormalGear(silent)
    if InCombatLockdown() then
        if not silent then ns.Print(L["в бою снаряжение не сменить."]) end
        return
    end
    local list, empty = {}, {}
    for slot, old in pairs(char.gearSwapped or {}) do
        local now = GetInventoryItemID("player", slot)
        if now and now == Set()[slot] then
            if old ~= 0 then
                table.insert(list, { slot = slot, id = old })
            else
                table.insert(empty, slot)
            end
        end
    end
    char.gearSwapped = {}
    if #list > 0 then ns.EquipQueue(list) end
    -- ячейка была пустой - снимаем вещь в сумку
    for _, slot in ipairs(empty) do
        if PickupInventoryItem and PutItemInBackpack and not (CursorHasItem and CursorHasItem()) then
            pcall(PickupInventoryItem, slot)
            pcall(PutItemInBackpack)
        end
    end
    return #list + #empty
end

ns.OnModeChange(function(on)
    if db.gearOnMode == false then return end
    if on then
        -- режим включился сам при забросе - не дёргаем снаряжение посреди заброса
        if not ns.modeAuto then ns.EquipFishingGear(true) end
    else
        ns.RestoreNormalGear(true)
    end
end)

---------------------------------------------------------------------------
-- Подсказка: в сумках появилось что-то лучше набора
---------------------------------------------------------------------------

local function CheckBetter()
    if not db or db.gearSuggest == false then return end
    char.gearSuggested = char.gearSuggested or {}
    for _, def in ipairs(SLOTS) do
        local slot = def[1]
        local current = ns.GearChoice(slot)
        local currentBonus = current and ns.FishingBonus(current) or 0
        local best = ns.GearCandidates(slot)[1]
        if best and best ~= current and not char.gearSuggested[best] and ns.FishingBonus(best) > currentBonus then
            char.gearSuggested[best] = true
            ns.Print((L["в сумках %s: +%d к рыбной ловле. Добавить в снаряжение для рыбалки - /fm gear."]):format(
                ns.ItemLink(best), ns.FishingBonus(best)))
        end
    end
end
local checkPending = false
ns.On("BAG_UPDATE_DELAYED", function()
    if checkPending then return end
    checkPending = true
    C_Timer.After(2, function() checkPending = false; pcall(CheckBetter) end)
end)

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------

local win, menu

local function ShowItemTip(owner, id, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) end
    if extra then GameTooltip:AddLine(extra, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function BonusText(id)
    local b = id and ns.FishingBonus(id) or 0
    return b > 0 and ("|cff33ff33+" .. b .. "|r") or ""
end

-- Список вещей для ячейки
local function OpenMenu(button)
    local slot = button.slot
    if not menu then
        menu = CreateFrame("Frame", "FishMateGearMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        if menu.SetBackdrop then
            menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                               edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            menu:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
            menu:SetBackdropBorderColor(1, 0.82, 0, 0.6)
        end
        menu.rows = {}
        if UISpecialFrames then table.insert(UISpecialFrames, "FishMateGearMenu") end
    end
    local items = ns.GearCandidates(slot)
    local entries = {}
    if slot ~= 16 then table.insert(entries, { id = false }) end -- "не менять"
    for i, id in ipairs(items) do
        if i > 12 then break end
        table.insert(entries, { id = id, best = (i == 1 and ns.FishingBonus(id) > 0) })
    end
    if #entries == 0 then
        ns.Print(L["подходящих вещей в сумках нет."])
        return
    end
    for i, e in ipairs(entries) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetSize(260, 22)
            row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", 2, 0)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.text:SetPoint("RIGHT", -4, 0)
            row.text:SetJustifyH("LEFT")
            row:SetScript("OnClick", function(self)
                menu:Hide()
                ns.SetGearChoice(self.slot, self.itemID or nil)
            end)
            row:SetScript("OnEnter", function(self)
                if self.itemID then ShowItemTip(self, self.itemID) end
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            menu.rows[i] = row
        end
        row.slot, row.itemID = slot, e.id or nil
        if e.id then
            row.icon:SetTexture(GetInstant and select(5, GetInstant(e.id)) or nil)
            local text = (ns.ItemLink(e.id) or ns.ItemName(e.id) or tostring(e.id)) .. "  " .. BonusText(e.id)
            if e.best then text = text .. "  |cffffd100" .. L["лучшее"] .. "|r" end
            if ns.GearChoice(slot) == e.id then text = text .. "  |cff888888(" .. L["выбрано"] .. ")|r" end
            row.text:SetText(text)
        else
            row.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
            row.text:SetText("|cffaaaaaa" .. L["Не менять"] .. "|r")
        end
        row:Show()
    end
    for i = #entries + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(272, 12 + #entries * 22)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", button, "TOPRIGHT", 4, 0)
    menu:Show()
end

local function Btn(parent, w, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Build()
    win = CreateFrame("Frame", "FishMateGear", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(560, 470)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateGear") end
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText(L["Снаряжение для рыбалки"])
    win.summary = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.summary:SetPoint("TOPLEFT", 18, -40)
    win.summary:SetJustifyH("LEFT")
    win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.hint:SetPoint("TOPLEFT", 18, -58)
    win.hint:SetWidth(520)
    win.hint:SetJustifyH("LEFT")
    win.hint:SetText(L["Щелчок по ячейке - выбрать вещь, правый щелчок - не менять. Зелёным - бонус к рыбной ловле."])

    win.cells = {}
    for i, def in ipairs(SLOTS) do
        local col = (i <= 8) and 0 or 1
        local row = (i <= 8) and (i - 1) or (i - 9)
        local b = CreateFrame("Button", nil, win)
        b:SetSize(255, 40)
        b:SetPoint("TOPLEFT", 18 + col * 266, -80 - row * 42)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.slot = def[1]
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(34, 34)
        b.icon:SetPoint("LEFT", 2, 0)
        local ok, _, tex = pcall(GetInventorySlotInfo, def[2])
        b.emptyTex = ok and tex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.label:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -1)
        b.label:SetText(def[1] == 16 and L["Удочка"] or SlotName(def))
        b.item = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.item:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, 1)
        b.item:SetPoint("RIGHT", -4, 0)
        b.item:SetJustifyH("LEFT")
        if b.item.SetWordWrap then b.item:SetWordWrap(false) end
        b:SetScript("OnClick", function(self, mouse)
            if mouse == "RightButton" then
                if self.slot ~= 16 then ns.SetGearChoice(self.slot, nil) end
                if menu then menu:Hide() end
            else
                if menu and menu:IsShown() and menu.owner == self then menu:Hide(); return end
                OpenMenu(self)
                if menu then menu.owner = self end
            end
        end)
        b:SetScript("OnEnter", function(self)
            local id = ns.GearChoice(self.slot)
            if id then
                ShowItemTip(self, id)
            else
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.label:GetText() or "", 1, 1, 1)
                GameTooltip:AddLine(L["Не менять: во время рыбалки останется то, что надето."], 1, 0.82, 0, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        win.cells[i] = b
    end

    -- низ окна
    local onMode = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    onMode:SetSize(22, 22)
    onMode:SetPoint("BOTTOMLEFT", 16, 46)
    onMode.text = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    onMode.text:SetPoint("LEFT", onMode, "RIGHT", 2, 0)
    onMode.text:SetText(L["Надевать при включении режима рыбалки и снимать после"])
    onMode:SetScript("OnClick", function(self) db.gearOnMode = self:GetChecked() and true or false end)
    win.onMode = onMode

    local best = Btn(win, 160, L["Подобрать лучшее"], function()
        local n = ns.PickBestGear()
        ns.Print(n > 0 and (L["подобрано вещей с бонусом к рыбной ловле: %d."]):format(n)
            or L["лучшее уже выбрано - вещей с бонусом лучше нет."])
    end)
    best:SetPoint("BOTTOMLEFT", 18, 14)
    local wear = Btn(win, 160, L["Надеть сейчас"], function()
        if ns.EquipFishing then ns.EquipFishing() end
        ns.EquipFishingGear()
    end)
    wear:SetPoint("LEFT", best, "RIGHT", 6, 0)
    local back = Btn(win, 160, L["Вернуть обычное"], function()
        ns.RestoreNormalGear()
        if ns.IsPoleEquipped() and ns.EquipNormal then ns.EquipNormal() end
    end)
    back:SetPoint("LEFT", wear, "RIGHT", 6, 0)

    win:SetScript("OnHide", function() if menu then menu:Hide() end end)
    win:SetScript("OnShow", function() ns.RefreshGearWindow() end)
    win:Hide()
end

function ns.RefreshGearWindow()
    if not (win and win:IsShown()) then return end
    for _, b in ipairs(win.cells) do
        local id = ns.GearChoice(b.slot)
        if id then
            b.icon:SetTexture(GetInstant and select(5, GetInstant(id)) or b.emptyTex)
            b.icon:SetDesaturated(ns.ItemCount(id) == 0 and GetInventoryItemID("player", b.slot) ~= id)
            b.item:SetText((ns.ItemLink(id) or ns.ItemName(id) or tostring(id)) .. "  " .. BonusText(id))
        else
            b.icon:SetTexture(b.emptyTex)
            b.icon:SetDesaturated(false)
            b.item:SetText("|cff888888" .. L["не менять"] .. "|r")
        end
    end
    win.summary:SetText((L["Бонус набора к рыбной ловле: |cff33ff33+%d|r"]):format(ns.GearSetBonus()))
    win.onMode:SetChecked(db.gearOnMode ~= false)
end

function ns.ToggleGear()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show() end
    -- окно открыли - метка "НОВОЕ" на кнопке панели больше не нужна
    db.seenSettings = db.seenSettings or {}
    if not db.seenSettings.gearWindow then
        db.seenSettings.gearWindow = true
        if ns.RefreshUI then ns.RefreshUI() end
    end
end

ns.On("PLAYER_EQUIPMENT_CHANGED", function() if ns.RefreshGearWindow then ns.RefreshGearWindow() end end)

ns.OnInit(function()
    db, char = ns.db, ns.char
    -- при первой установке всё новое - не подсвечиваем
    if ns.freshInstall then
        db.seenSettings = db.seenSettings or {}
        db.seenSettings.gearWindow = true
    end
end)
