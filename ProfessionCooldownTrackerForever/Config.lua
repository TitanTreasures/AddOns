local ADDON, ns = ...

local ROW_H = 24
local panel = CreateFrame("Frame")
panel:Hide()

local function Print(msg)
    print("|cff66ccffProfCD|r: " .. msg)
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function ParseIDs(text)
    local ids, seen = {}, {}
    for n in (text or ""):gmatch("%d+") do
        local id = tonumber(n)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    return ids
end

local function SpellExists(id)
    if C_Spell.DoesSpellExist then return C_Spell.DoesSpellExist(id) end
    return C_Spell.GetSpellName(id) ~= nil
end

local function ItemExists(id)
    if C_Item.DoesItemExistByID then return C_Item.DoesItemExistByID(id) end
    return C_Item.GetItemIconByID(id) ~= nil
end

local function SpellName(id) return C_Spell.GetSpellName(id) end
local function ItemName(id) return C_Item.GetItemNameByID(id) end

-- Name and icon of an entry for the list
local function EntryInfo(e)
    if e.item then
        return e.label or ItemName(e.item) or ("Item " .. e.item),
               C_Item.GetItemIconByID(e.item),
               "Item " .. e.item
    end
    local first = e.ids and e.ids[1]
    local name = e.label or (first and SpellName(first)) or ("Spell " .. tostring(first))
    local idText = (#e.ids > 1 and "Spells (shared): " or "Spell ") .. table.concat(e.ids, ", ")
    return name, first and C_Spell.GetSpellTexture(first), idText
end

----------------------------------------------------------------------
-- Header
----------------------------------------------------------------------
local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("Profession Cooldown Tracker Forever")

----------------------------------------------------------------------
-- Display settings (same as the slash commands)
----------------------------------------------------------------------
local displayHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
displayHeader:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)
displayHeader:SetText("Display")

local toggles = {}
local function AddToggle(label, key, setter, col, row)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", displayHeader, "BOTTOMLEFT", col * 280, -6 - row * 24)
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    text:SetText(label)
    cb:SetScript("OnClick", function(self) setter(self:GetChecked() and true or false) end)
    cb.key = key
    toggles[#toggles + 1] = cb
end

AddToggle("Show window", "shown", function(v) ns.SetWindowShown(v) end, 0, 0)
AddToggle("Lock window position", "locked", function(v) ns.SetLocked(v) end, 1, 0)
AddToggle("Show ready cooldowns only", "onlyReady", function(v) ns.SetOnlyReady(v) end, 0, 1)
AddToggle("Always show realm names", "showRealm", function(v) ns.SetShowRealm(v) end, 1, 1)
AddToggle("Show in rested areas only", "restedOnly", function(v) ns.SetRestedOnly(v) end, 0, 2)
AddToggle("Show only when a cooldown is ready", "hideWhenNoneReady", function(v) ns.SetHideWhenNoneReady(v) end, 1, 2)
AddToggle("Show window border", "showBorder", function(v) ns.SetShowBorder(v) end, 0, 3)

local sortLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sortLabel:SetPoint("TOPLEFT", displayHeader, "BOTTOMLEFT", 284, -84)
sortLabel:SetText("Sort by:")

local sortRadios = {}
local prevSort
for _, m in ipairs(ns.SORT_MODES) do
    local rb = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    if prevSort then
        rb:SetPoint("LEFT", prevSort, "RIGHT", 14, 0)
    else
        rb:SetPoint("LEFT", sortLabel, "RIGHT", 10, 0)
    end
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("LEFT", rb, "RIGHT", 4, 0)
    text:SetText(m.label)
    rb.key = m.key
    rb:SetScript("OnClick", function(self)
        ns.SetSortBy(self.key)
        for _, other in ipairs(sortRadios) do other:SetChecked(other == self) end
    end)
    sortRadios[#sortRadios + 1] = rb
    prevSort = text
end

----------------------------------------------------------------------
-- Sliders (opacity, width, height)
----------------------------------------------------------------------
local sliders = {}
local syncing = false

-- read(settings) -> slider value, write(value) applies it,
-- fmt(value) -> text shown in the label
local function AddSlider(label, col, row, minV, maxV, step, read, write, fmt)
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", displayHeader, "BOTTOMLEFT", 4 + col * 190, -108 - row * 46)

    local s = CreateFrame("Slider", nil, panel, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(170, 16)
    s:SetPoint("TOPLEFT", text, "BOTTOMLEFT", -4, -6)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(self:GetValue() + delta * step)
    end)
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        text:SetText(label .. ": " .. fmt(v))
        if not syncing and ns.db then write(v) end
    end)
    s.read, s.text, s.label, s.fmt = read, text, label, fmt
    sliders[#sliders + 1] = s
    return s
end

local HL = ns.LIMITS.height
local TL = ns.LIMITS.textScale
AddSlider("Background opacity", 0, 0, 0, 100, 5,
    function(st) return math.floor((st.bgAlpha or 0.75) * 100 + 0.5) end,
    function(v) ns.SetBgAlpha(v / 100) end,
    function(v) return v .. "%" end)
AddSlider("Width", 1, 0, ns.LIMITS.width.min, ns.LIMITS.width.max, 10,
    function(st) return st.width or 300 end,
    function(v) ns.SetWidth(v) end,
    function(v) return tostring(v) end)
AddSlider("Height", 2, 0, HL.min, HL.max, 10,
    function(st) return (st.height or 0) > 0 and st.height or HL.min end,
    function(v) ns.SetHeight(v) end,
    function(v) return v <= HL.min and "Auto" or tostring(v) end)
AddSlider("Text scale", 0, 1, math.floor(TL.min * 100 + 0.5), math.floor(TL.max * 100 + 0.5), 5,
    function(st) return math.floor((st.textScale or 1) * 100 + 0.5) end,
    function(v) ns.SetTextScale(v / 100) end,
    function(v) return v .. "%" end)

local function SyncToggles()
    for _, cb in ipairs(toggles) do
        cb:SetChecked(ns.db.settings[cb.key] and true or false)
    end
    for _, rb in ipairs(sortRadios) do
        rb:SetChecked(ns.db.settings.sortBy == rb.key)
    end
    syncing = true
    for _, s in ipairs(sliders) do
        local v = s.read(ns.db.settings)
        s:SetValue(v)
        s.text:SetText(s.label .. ": " .. s.fmt(v))
    end
    syncing = false
end

StaticPopupDialogs["PCDTFOREVER_RESET_CHAR"] = {
    text = "Delete the saved cooldowns of %s and rescan?",
    button1 = YES,
    button2 = NO,
    OnAccept = function() ns.ResetCharacter() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function AddButton(label, width, anchor, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    if anchor then
        b:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
    else
        b:SetPoint("TOPLEFT", displayHeader, "BOTTOMLEFT", 0, -200)
    end
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local unhideBtn = AddButton("Show hidden rows", 150, nil, function() ns.UnhideAll() end)
local scanBtn = AddButton("Rescan now", 120, unhideBtn, function() ns.Rescan() end)
AddButton("Reset this character", 170, scanBtn, function()
    StaticPopup_Show("PCDTFOREVER_RESET_CHAR", ns.charName or UnitName("player"))
end)

----------------------------------------------------------------------
-- List (scroll area)
----------------------------------------------------------------------
local listHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
listHeader:SetPoint("TOPLEFT", unhideBtn, "BOTTOMLEFT", 0, -16)
listHeader:SetText("Tracked cooldowns")

local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
desc:SetPoint("TOPLEFT", listHeader, "BOTTOMLEFT", 0, -6)
desc:SetPoint("RIGHT", -16, 0)
desc:SetJustifyH("LEFT")
desc:SetText("Tracked cooldowns apply to all characters. Uncheck = temporarily disable, X = delete.")

local listBg = CreateFrame("Frame", nil, panel, "BackdropTemplate")
listBg:SetPoint("TOP", desc, "BOTTOM", 0, -8)
listBg:SetPoint("LEFT", 16, 0)
listBg:SetPoint("BOTTOMRIGHT", -16, 140)
listBg:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
listBg:SetBackdropColor(0, 0, 0, 0.4)
listBg:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

local scroll = CreateFrame("ScrollFrame", nil, listBg, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 6, -6)
scroll:SetPoint("BOTTOMRIGHT", -28, 6)

local content = CreateFrame("Frame", nil, scroll)
content:SetSize(1, 1)
scroll:SetScrollChild(content)
scroll:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)

local rows = {}
local RenderList -- forward

local function FindIndex(entry)
    for i, e in ipairs(ns.db.tracked) do
        if e == entry then return i end
    end
end

local function GetRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, content)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("RIGHT", content, "RIGHT", 0, 0)

    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.check:SetSize(22, 22)
    r.check:SetPoint("LEFT", 0, 0)
    r.check:SetScript("OnClick", function(self)
        r.entry.enabled = self:GetChecked() and true or false
        ns.Scan()
        ns.Refresh()
    end)

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", r.check, "RIGHT", 4, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.del:SetSize(24, 20)
    r.del:SetPoint("RIGHT", -2, 0)
    r.del:SetText("X")
    r.del:SetScript("OnClick", function()
        local idx = FindIndex(r.entry)
        if idx then
            local name = EntryInfo(r.entry)
            table.remove(ns.db.tracked, idx)
            Print("Removed: " .. name)
            RenderList()
            ns.Refresh()
        end
    end)

    r.ids = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    r.ids:SetPoint("RIGHT", r.del, "LEFT", -8, 0)
    r.ids:SetJustifyH("RIGHT")
    r.ids:SetWidth(220)
    r.ids:SetWordWrap(false)

    r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.ids, "LEFT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)

    rows[i] = r
    return r
end

function RenderList()
    if not ns.db then return end
    local list = ns.db.tracked
    for i, e in ipairs(list) do
        local r = GetRow(i)
        local name, icon, idText = EntryInfo(e)
        r.entry = e
        r.check:SetChecked(e.enabled ~= false)
        r.icon:SetTexture(icon or 134400)
        r.icon:SetDesaturated(e.enabled == false)
        r.name:SetText(name)
        r.name:SetTextColor(e.enabled == false and 0.5 or 1, e.enabled == false and 0.5 or 1, e.enabled == false and 0.5 or 1)
        r.ids:SetText(idText)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #list * ROW_H))
end

----------------------------------------------------------------------
-- New entry
----------------------------------------------------------------------
local addHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
addHeader:SetPoint("TOPLEFT", listBg, "BOTTOMLEFT", 0, -14)
addHeader:SetText("Add a new cooldown")

local idLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
idLabel:SetPoint("TOPLEFT", addHeader, "BOTTOMLEFT", 0, -12)
idLabel:SetText("ID(s):")

local idBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
idBox:SetSize(220, 20)
idBox:SetPoint("LEFT", idLabel, "LEFT", 90, 0)
idBox:SetAutoFocus(false)

local itemCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
itemCheck:SetSize(22, 22)
itemCheck:SetPoint("LEFT", idBox, "RIGHT", 12, 0)
local itemCheckText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
itemCheckText:SetPoint("LEFT", itemCheck, "RIGHT", 2, 0)
itemCheckText:SetText("Item ID (instead of spell ID)")

local nameLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
nameLabel:SetPoint("TOPLEFT", idLabel, "BOTTOMLEFT", 0, -16)
nameLabel:SetText("Display name:")

local nameBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
nameBox:SetSize(220, 20)
nameBox:SetPoint("LEFT", nameLabel, "LEFT", 90, 0)
nameBox:SetAutoFocus(false)

local nameHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
nameHint:SetPoint("LEFT", nameBox, "RIGHT", 12, 0)
nameHint:SetText("optional, defaults to spell/item name")

local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
hint:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -12)
hint:SetPoint("RIGHT", -16, 0)
hint:SetJustifyH("LEFT")
hint:SetText("Multiple spell IDs (separated by commas or spaces) form a shared cooldown, e.g. all transmutes.")

local previewIcon = panel:CreateTexture(nil, "ARTWORK")
previewIcon:SetSize(20, 20)
previewIcon:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -10)
previewIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
previewIcon:Hide()

local preview = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
preview:SetPoint("LEFT", previewIcon, "RIGHT", 6, 0)
preview:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
preview:SetJustifyH("LEFT")
preview:SetWordWrap(false)

local status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")

local function SetStatus(text, r, g, b)
    status:SetText(text or "")
    status:SetTextColor(r or 1, g or 1, b or 1)
end

-- Validates the input; returns a valid description or nil + error
local loading = {}
local UpdatePreview -- forward

local function Validate()
    local ids = ParseIDs(idBox:GetText())
    if #ids == 0 then return nil, nil end
    local isItem = itemCheck:GetChecked()

    if isItem then
        if #ids > 1 then return nil, "Please enter only one ID for items." end
        local id = ids[1]
        if not ItemExists(id) then return nil, "Unknown item ID: " .. id end
        local name = ItemName(id)
        if not name and not loading["i" .. id] and Item and Item.CreateFromItemID then
            loading["i" .. id] = true
            Item:CreateFromItemID(id):ContinueOnItemLoad(function() UpdatePreview() end)
        end
        return { item = id, name = name or ("Item " .. id), icon = C_Item.GetItemIconByID(id) }
    end

    local names = {}
    for _, id in ipairs(ids) do
        if not SpellExists(id) then return nil, "Unknown spell ID: " .. id end
        local n = SpellName(id)
        if not n and not loading["s" .. id] and Spell and Spell.CreateFromSpellID then
            loading["s" .. id] = true
            Spell:CreateFromSpellID(id):ContinueOnSpellLoad(function() UpdatePreview() end)
        end
        names[#names + 1] = n or ("Spell " .. id)
    end
    return { ids = ids, name = names[1], allNames = names, icon = C_Spell.GetSpellTexture(ids[1]) }
end

function UpdatePreview()
    local info, err = Validate()
    if err then
        previewIcon:Hide()
        preview:SetText("|cffff5555" .. err .. "|r")
    elseif not info then
        previewIcon:Hide()
        preview:SetText("")
    else
        previewIcon:SetTexture(info.icon or 134400)
        previewIcon:Show()
        if info.allNames and #info.allNames > 1 then
            preview:SetText(table.concat(info.allNames, ", ") .. " |cff888888(shared cooldown)|r")
        else
            preview:SetText(info.name)
        end
    end
end

idBox:SetScript("OnTextChanged", function(_, userInput) if userInput then UpdatePreview() end end)
idBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
itemCheck:SetScript("OnClick", UpdatePreview)

local function AddEntry()
    local info, err = Validate()
    if err then SetStatus(err, 1, 0.3, 0.3) return end
    if not info then SetStatus("Please enter an ID.", 1, 0.3, 0.3) return end

    local key
    if info.item then
        key = "i" .. info.item
    elseif #info.ids == 1 then
        key = "s" .. info.ids[1]
    else
        key = "g" .. table.concat(info.ids, "-")
    end

    -- Prevent duplicates (same key or ID already tracked)
    for _, e in ipairs(ns.db.tracked) do
        local dup = (e.key == key)
        if not dup and info.item and e.item == info.item then dup = true end
        if not dup and info.ids and e.ids then
            for _, a in ipairs(e.ids) do
                for _, b in ipairs(info.ids) do
                    if a == b then dup = true end
                end
            end
        end
        if dup then
            SetStatus("This ID is already tracked: " .. (EntryInfo(e)), 1, 0.3, 0.3)
            return
        end
    end

    local label = strtrim(nameBox:GetText() or "")
    local entry = { key = key, enabled = true, label = label ~= "" and label or nil }
    if info.item then entry.item = info.item else entry.ids = info.ids end
    table.insert(ns.db.tracked, entry)

    idBox:SetText("")
    nameBox:SetText("")
    idBox:ClearFocus()
    nameBox:ClearFocus()
    UpdatePreview()
    SetStatus("Added: " .. (entry.label or info.name), 0.4, 1, 0.4)
    RenderList()
    ns.Scan()
    ns.Refresh()
    C_Timer.After(0.1, function() scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end)
end

idBox:SetScript("OnEnterPressed", AddEntry)
nameBox:SetScript("OnEnterPressed", AddEntry)

local addBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
addBtn:SetSize(110, 22)
addBtn:SetPoint("LEFT", itemCheckText, "RIGHT", 16, 0)
status:SetPoint("LEFT", addHeader, "RIGHT", 12, 0)
addBtn:SetText("Add")
addBtn:SetScript("OnClick", AddEntry)

----------------------------------------------------------------------
-- Reset to defaults
----------------------------------------------------------------------
StaticPopupDialogs["PCDTFOREVER_RESET_TRACKED"] = {
    text = "Reset the list of tracked cooldowns to the defaults?\n\n(Saved cooldown timers of your characters are kept.)",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        ns.db.tracked = CopyTable(ns.DEFAULT_TRACKED)
        RenderList()
        ns.Scan()
        ns.Refresh()
        SetStatus("Default list restored.", 0.4, 1, 0.4)
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local resetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
resetBtn:SetSize(140, 22)
resetBtn:SetPoint("BOTTOMRIGHT", listBg, "TOPRIGHT", 0, 4)
resetBtn:SetText("Reset to defaults")
resetBtn:SetScript("OnClick", function() StaticPopup_Show("PCDTFOREVER_RESET_TRACKED") end)

----------------------------------------------------------------------
-- Registration in the options menu
----------------------------------------------------------------------
panel:SetScript("OnShow", function()
    SetStatus("")
    SyncToggles()
    RenderList()
    UpdatePreview()
end)

local category
if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "Profession Cooldown Tracker Forever")
    Settings.RegisterAddOnCategory(category)
end

function ns.OpenConfig()
    if category and Settings.OpenToCategory then
        local ok = pcall(Settings.OpenToCategory, category:GetID())
        if ok then return end
    end
    Print("Please open via Esc > Options > AddOns > Profession Cooldown Tracker Forever.")
end
