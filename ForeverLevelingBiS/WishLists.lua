local _, ns = ...
local L = ns.L

-- Wish lists: a character has its wish list (WishList.lua), and can make
-- more: lists of its own, and Account lists, which all your characters share
-- and can change. Each has a name and a star color.
--   * The first list is the character's own for good: ns.charDB.wish, as
--     before there were several (its name and color, once changed:
--     ns.charDB.wishName, wishColor). It can't be deleted or shared.
--   * The others: { id, name, color, items = { { id, suffix? }, ... } } in
--     ns.charDB.wishLists, or with account = true in ns.db.wishLists.
--   * One list is open at a time (ns.charDB.wishOpen: nil for the first,
--     else WS.Key), the same on the window's panel and on the tracker: both
--     show it, and a star's click adds to it.
--   * The window's panel's title opens the lists' menu (WS.ShowMenu): pick
--     one, the pencil on a list changes it, New list makes one, both in one
--     box (WS.ShowBox: Name, Color, Account, Delete). The tracker's title
--     opens the same menu without the pencils and New list: it only switches.
--     The mouse wheel over either title steps through the lists (WS.Step).
--   * The stars on the window's rows are the open list's alone (WishList.lua),
--     but for a star's right-click: the menu for its item, every list's star
--     filled while the item is on it, and a click puts it on or takes it off.
-- A color is one of ORDER's keys; nil is the theme's own star.

local WS = {}
ns.WishLists = WS

local MAIN = { main = true } -- (the first list: its entries and looks are in ns.charDB)
local MAX = 8 -- lists a character sees at most, the account's too
local ORDER = { "azure", "green", "violet", "rose", "orange" }
local RGB = {
    azure = { 0.29, 0.66, 1 }, green = { 0.35, 0.84, 0.49 }, violet = { 0.71, 0.54, 1 },
    rose = { 1, 0.44, 0.57 }, orange = { 1, 0.6, 0.24 },
}
local MEDIA = "Interface\\AddOns\\ForeverLevelingBiS\\Media\\"

---------------------------------------------------------------- the lists

-- Every list this character sees: its first, its others, the account's.
function WS.All()
    local out = { MAIN }
    if not (ns.db and ns.charDB) then return out end
    for _, list in ipairs(ns.charDB.wishLists or {}) do out[#out + 1] = list end
    for _, list in ipairs(ns.db.wishLists or {}) do out[#out + 1] = list end
    return out
end

-- What ns.charDB.wishOpen holds for `list` (nil: the first).
function WS.Key(list)
    if list.main then return nil end
    return (list.account and "a" or "c") .. list.id
end

-- The open list (the first, when the one that was open is gone: deleted on
-- another character, or no longer the account's).
function WS.Open()
    local key = ns.charDB and ns.charDB.wishOpen
    if key then
        for _, list in ipairs(WS.All()) do
            if WS.Key(list) == key then return list end
        end
        ns.charDB.wishOpen = nil
    end
    return MAIN
end

-- Opens `list`; returns whether another was open.
function WS.SetOpen(list)
    if not ns.charDB or WS.Open() == list then return false end
    ns.charDB.wishOpen = WS.Key(list)
    return true
end

-- `list`'s entries ({ { id, suffix? }, ... }, in the order starred).
function WS.Items(list)
    if list.main then
        local db = ns.charDB
        if not db then return {} end
        db.wish = db.wish or {}
        return db.wish
    end
    list.items = list.items or {}
    return list.items
end

function WS.Name(list)
    local name
    if list.main then name = ns.charDB and ns.charDB.wishName else name = list.name end
    return name or L["Wish list"]
end

function WS.ColorKey(list)
    if list.main then return ns.charDB and ns.charDB.wishColor end
    return list.color
end

-- `list`'s star color, { r, g, b }; nil: the theme's own star.
function WS.Color(list)
    return RGB[WS.ColorKey(list) or ""]
end

-- The saved table `list` is in.
local function Home(list)
    local db = list.account and ns.db or ns.charDB
    db.wishLists = db.wishLists or {}
    return db.wishLists
end

local function TakeOut(list)
    local home = Home(list)
    for i = #home, 1, -1 do
        if home[i] == list then table.remove(home, i) end
    end
end

-- A new list, this character's or (`account`) every character's.
function WS.New(name, color, account)
    ns.db.wishSeq = (ns.db.wishSeq or 0) + 1
    local list = { id = ns.db.wishSeq, name = name, color = color, account = account and true or nil, items = {} }
    local home = Home(list)
    home[#home + 1] = list
    return list
end

-- `list` (not the first) renamed, in another color, shared or no longer:
-- it moves between the character's lists and the account's, open as it was.
function WS.Edit(list, name, color, account)
    list.name, list.color = name, color
    account = account and true or nil
    if account == list.account then return end
    local open = WS.Open() == list
    TakeOut(list)
    list.account = account
    local home = Home(list)
    home[#home + 1] = list
    if open then ns.charDB.wishOpen = WS.Key(list) end
end

function WS.Delete(list)
    if list.main then return end
    if WS.Open() == list then ns.charDB.wishOpen = nil end
    TakeOut(list)
end

-- The first color no list has yet (for a new one).
local function NextColor()
    local used = {}
    for _, list in ipairs(WS.All()) do used[WS.ColorKey(list) or ""] = true end
    for _, key in ipairs(ORDER) do
        if not used[key] then return key end
    end
    return ORDER[1]
end

-- The mouse wheel over a title: the next list (`delta` 1) or the one before
-- (-1), round and round.
function WS.Step(delta)
    local all, open, at = WS.All(), WS.Open(), 1
    if #all < 2 then return end
    for i, list in ipairs(all) do
        if list == open then at = i end
    end
    WS.SetOpen(all[(at - 1 + delta) % #all + 1])
    ns.WishList.Switched()
end

---------------------------------------------------------------- the menu

local ROW_H, HEAD_H = 22, 22
local menu, box, watcher

local function HideAll()
    if menu then menu:Hide() end
    if box then box:Hide() end
end

-- A click anywhere else closes the menu and the box, and still does what it
-- does there (a fold sign folds at once): the mouse going down is watched,
-- not caught. (An unseen button over the screen took that first click, so
-- folding with the menu open took two.) A click on the menu, the box (and
-- Delete's question in it), or the menu's own title is left to them.
local function Inside()
    local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    for _, f in ipairs(foci) do
        while f do
            if f == menu or f == box or (menu and menu:IsShown() and f == menu.anchor) then return true end
            f = f.GetParent and f:GetParent()
        end
    end
    return false
end

local function Watch()
    if not watcher then
        watcher = CreateFrame("Frame")
        watcher:SetScript("OnEvent", function()
            if not Inside() then HideAll() end
        end)
    end
    pcall(watcher.RegisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
end

local function Unwatch()
    local m, b = menu and menu:IsShown(), box and box:IsShown()
    if watcher and not (m or b) then watcher:UnregisterAllEvents() end
end

-- The window `f` lies in (as the selectors' lists: W.ShowPopup).
local function TopWindow(f)
    while f:GetParent() and f:GetParent() ~= UIParent do f = f:GetParent() end
    return f
end

local Fill -- (below)

-- The pencil shows on every row of the panel's menu (shown only under the
-- mouse, the user couldn't find how to delete a list), lit under the mouse.
local PENCIL, PENCIL_OVER = 0.75, 1
local function Hover(b)
    local o = menu.opts
    if o.edit then b.edit:Show() else b.edit:Hide() end
    local k = b:IsMouseOver() and PENCIL_OVER or PENCIL
    if not b.edit:IsMouseOver() then b.edit.tex:SetVertexColor(k, k, k) end
end

local function Row(i)
    local b = menu.rows[i]
    if b then return b end
    local W = ns.Widgets
    b = CreateFrame("Button", nil, menu)
    b:SetHeight(ROW_H)
    b:RegisterForClicks("LeftButtonUp")
    W.AddHighlight(b)
    W.AddSelection(b)
    b.star = b:CreateTexture(nil, "OVERLAY")
    b.star:SetSize(14, 14)
    b.star:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.text = b:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontHighlightSmall")
    b.text:SetPoint("LEFT", b.star, "RIGHT", 7, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.edit = CreateFrame("Button", nil, b)
    b.edit:SetSize(18, 18)
    b.edit:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.edit.tex = b.edit:CreateTexture(nil, "OVERLAY")
    b.edit.tex:SetSize(13, 13)
    b.edit.tex:SetPoint("CENTER")
    b.edit.tex:SetTexture(MEDIA .. "Pencil")
    b.edit.tex:SetVertexColor(PENCIL, PENCIL, PENCIL)
    b.edit:SetScript("OnEnter", function(self) self.tex:SetVertexColor(ns.Theme.Accent()) end)
    b.edit:SetScript("OnLeave", function(self)
        self.tex:SetVertexColor(PENCIL, PENCIL, PENCIL)
        Hover(b)
    end)
    b.edit:SetScript("OnClick", function()
        local anchor, list = menu.anchor, b.list
        menu:Hide()
        WS.ShowBox(anchor, list)
    end)
    b.count = b:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontDisableSmall")
    b.count:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b:SetScript("OnEnter", Hover)
    b:SetScript("OnLeave", Hover)
    b:SetScript("OnClick", function(self)
        local o, WL = menu.opts, ns.WishList
        if o.item then -- (a star's menu: its item on this list, or off it; the menu stays)
            WL.Set(self.list, o.item.id, o.item.suffix, not WL.On(self.list, o.item.id, o.item.suffix))
            return Fill()
        end
        menu:Hide()
        if WS.SetOpen(self.list) then WL.Switched() end
    end)
    menu.rows[i] = b
    return b
end

local function Menu()
    if menu then return menu end
    local W, T = ns.Widgets, ns.Theme
    menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    if T.Classic() then
        W.Window(menu, true)
    else
        W.Backdrop(menu, 0.05, 0.05, 0.05, 0.97)
    end
    menu.inset = T.Classic() and 14 or 4
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu.rows = {}
    -- (the account's lists under their own title)
    menu.rule = W.Rule(menu, 1, 1, 1, 0.1)
    menu.head = menu:CreateFontString(nil, "OVERLAY", W.LabelFont())
    menu.head:SetText(L["Account"])
    menu.newRule = W.Rule(menu, 1, 1, 1, 0.1)
    local new = CreateFrame("Button", nil, menu)
    new:SetHeight(ROW_H)
    new:RegisterForClicks("LeftButtonUp")
    W.AddHighlight(new)
    new.text = new:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontHighlightSmall")
    new.text:SetPoint("LEFT", new, "LEFT", 8, 0)
    new:SetScript("OnClick", function()
        local anchor = menu.anchor
        menu:Hide()
        WS.ShowBox(anchor, nil)
    end)
    menu.new = new
    menu:SetScript("OnHide", function(self)
        self:Hide() -- (hidden with its window: not back with it)
        Unwatch()
    end)
    return menu
end

Fill = function()
    local m, WL = menu, ns.WishList
    local o, inset = m.opts, m.inset
    local lists, open = WS.All(), WS.Open()
    local y, width, account = inset, 150, false
    m.rule:Hide()
    m.head:Hide()
    for i, list in ipairs(lists) do
        if list.account and not account then
            account = true
            m.rule:ClearAllPoints()
            m.rule:SetPoint("TOPLEFT", m, "TOPLEFT", inset, -y - 3)
            m.rule:SetPoint("RIGHT", m, "RIGHT", -inset, 0)
            m.rule:Show()
            m.head:ClearAllPoints()
            m.head:SetPoint("LEFT", m, "TOPLEFT", inset + 8, -y - 4 - (HEAD_H - 4) / 2)
            m.head:Show()
            y = y + HEAD_H
        end
        local b = Row(i)
        b.list = list
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", m, "TOPLEFT", inset, -y)
        b:SetPoint("RIGHT", m, "RIGHT", -inset, 0)
        -- (a star's menu: filled on the lists its item is on)
        local on = not o.item or WL.On(list, o.item.id, o.item.suffix)
        WL.PaintStar(b.star, WS.Color(list), not on)
        b.text:SetText(WS.Name(list))
        b.count:SetText(o.item and "" or #WS.Items(list))
        b.count:ClearAllPoints()
        b.count:SetPoint("RIGHT", b, "RIGHT", o.edit and -26 or -8, 0)
        if not o.item and list == open then b.selected:Show() else b.selected:Hide() end
        b:Show()
        Hover(b)
        width = math.max(width, 8 + 14 + 7 + (b.text:GetStringWidth() or 0) + 14 + (b.count:GetStringWidth() or 0)
            + (o.edit and 26 or 8) + 2 * inset)
        y = y + ROW_H
    end
    for i = #lists + 1, #m.rows do m.rows[i]:Hide() end
    if o.edit and #lists < MAX then
        m.newRule:ClearAllPoints()
        m.newRule:SetPoint("TOPLEFT", m, "TOPLEFT", inset, -y - 3)
        m.newRule:SetPoint("RIGHT", m, "RIGHT", -inset, 0)
        m.newRule:Show()
        y = y + 6
        m.new:ClearAllPoints()
        m.new:SetPoint("TOPLEFT", m, "TOPLEFT", inset, -y)
        m.new:SetPoint("RIGHT", m, "RIGHT", -inset, 0)
        m.new.text:SetText(ns.Theme.AccentHex() .. "+|r  " .. L["New list"])
        m.new:Show()
        width = math.max(width, 8 + (m.new.text:GetStringWidth() or 0) + 8 + 2 * inset)
        y = y + ROW_H
    else
        m.newRule:Hide()
        m.new:Hide()
    end
    m:SetSize(math.ceil(math.max(width, m.anchor:GetWidth() or 0)), y + inset)
end

-- The lists' menu under `anchor` (over it, low on the screen). opts.edit: a
-- pencil on each list and New list (the window's panel; without, it only
-- switches: the tracker). opts.item ({ id, suffix }): a star's right-click
-- menu, the lists its item is on.
function WS.ShowMenu(anchor, opts)
    if not ns.charDB then return end
    local m = Menu()
    if box then box:Hide() end
    if m:IsShown() and m.anchor == anchor then -- (its own title, or star, again: closes it)
        m:Hide()
        return
    end
    local top = TopWindow(anchor)
    if m:GetParent() ~= top then m:SetParent(top) end
    m:SetScale(anchor:GetEffectiveScale() / top:GetEffectiveScale())
    m:SetFrameStrata("DIALOG") -- (again: a new parent's would be taken)
    m:SetFrameLevel(100)
    m.anchor, m.opts = anchor, opts or {}
    Fill()
    m:ClearAllPoints()
    local low = anchor:GetBottom()
    if low and low < m:GetHeight() + 8 then
        m:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
    else
        m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
    Watch()
    m:Show()
end

function WS.MenuShown()
    return menu ~= nil and menu:IsShown()
end

-- Closes the menu and the box (as a click anywhere else does).
WS.Hide = HideAll

---------------------------------------------------------------- the box

-- One box makes a list and changes one: its name, its star color (the first
-- choice: the theme's own star), whether it is the account's, and Delete,
-- which asks first unless the list is empty. The first list has its name and
-- color only. Done or Enter keeps it; Escape or a click elsewhere doesn't.
local BOX_W = 236

local function Trim(text)
    return ((text or ""):gsub("^ +", ""):gsub(" +$", ""))
end

local function PaintSwatches()
    local accent = { ns.Theme.Accent() }
    for _, s in ipairs(box.swatches) do
        local c = RGB[s.key or ""]
        ns.WishList.PaintStar(s.tex, c)
        if s.key == box.color then
            c = c or accent
            s:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        else
            s:SetBackdropBorderColor(1, 1, 1, 0.12)
        end
    end
end

local function Commit()
    local b = box
    local list, name, made = b.list, Trim(b.name:GetText()), false
    if not list then
        list = WS.New(name ~= "" and name or L["New list"], b.color, b.account.on)
        WS.SetOpen(list)
        made = true
    elseif list.main then
        ns.charDB.wishName = name ~= "" and name ~= L["Wish list"] and name or nil
        ns.charDB.wishColor = b.color
    else
        WS.Edit(list, name ~= "" and name or list.name, b.color, b.account.on)
    end
    b:Hide()
    ns.WishList.Switched(not made) -- (a new list opens with the switch's flourish)
end

local function Box()
    if box then return box end
    local W = ns.Widgets
    box = W.OwnBox(BOX_W)
    local x = box.pad
    local nameLabel = box:CreateFontString(nil, "OVERLAY", W.LabelFont())
    nameLabel:SetText(L["Name"])
    local colorLabel = box:CreateFontString(nil, "OVERLAY", W.LabelFont())
    colorLabel:SetText(L["Color"])
    local col = math.ceil(math.max(nameLabel:GetStringWidth() or 0, colorLabel:GetStringWidth() or 0)) + 10
    nameLabel:SetPoint("LEFT", box, "TOPLEFT", x, -x - 11)
    colorLabel:SetPoint("LEFT", box, "TOPLEFT", x, -x - 30 - 11)

    box.name = W.EditBox(box, BOX_W - col, 22)
    box.name:SetMaxLetters(24)
    box.name:SetPoint("TOPLEFT", box, "TOPLEFT", x + col, -x)
    box.name:SetScript("OnEnterPressed", Commit)
    box.name:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        box:Hide()
    end)

    box.swatches = {}
    for i = 1, #ORDER + 1 do
        local s = CreateFrame("Button", nil, box, "BackdropTemplate")
        s:SetSize(22, 22)
        s:SetPoint("TOPLEFT", box, "TOPLEFT", x + col + (i - 1) * 26, -x - 30)
        s:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        s.tex = s:CreateTexture(nil, "ARTWORK")
        s.tex:SetSize(14, 14)
        s.tex:SetPoint("CENTER")
        s.key = ORDER[i - 1] -- (the first: the theme's own star)
        s:RegisterForClicks("LeftButtonUp")
        s:SetScript("OnClick", function(self)
            box.color = self.key
            PaintSwatches()
        end)
        box.swatches[i] = s
    end

    box.account = W.ToggleRow(box, BOX_W + 8, function(self) self.Update(not self.on) end)
    box.account.label:SetText(L["Account"])
    box.account:SetPoint("TOPLEFT", box, "TOPLEFT", x - 4, -x - 60)

    box.done = W.FitButton(W.FlatButton(box, L["Done"], 56, 20))
    box.done:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -x, x)
    box.done:SetScript("OnClick", Commit)
    W.SetActive(box.done, true)
    box.delete = W.FitButton(W.FlatButton(box, L["Delete"], 56, 20))
    box.delete:SetPoint("RIGHT", box.done, "LEFT", -6, 0)
    box.delete:SetScript("OnClick", function(self)
        local list = box.list
        local function Go()
            local open = WS.Open() == list
            WS.Delete(list)
            box:Hide()
            ns.WishList.Switched(not open)
        end
        if #WS.Items(list) == 0 then return Go() end
        W.Confirm(self, string.format(L["Delete %s?"], WS.Name(list)), L["Delete"], L["Cancel"], Go)
    end)
    box:HookScript("OnHide", function(self)
        self:Hide() -- (hidden with its panel: not back with it)
        self.name:ClearFocus()
        W.HideConfirm()
        Unwatch()
    end)
    return box
end

-- The box for `list` (nil: a new one) by `anchor`, the panel's title.
function WS.ShowBox(anchor, list)
    if not ns.charDB then return end
    local b = Box()
    if menu then menu:Hide() end
    local main = list and list.main
    b.list = list
    if list then b.color = WS.ColorKey(list) else b.color = NextColor() end
    b.name:SetText(list and WS.Name(list) or "")
    b.account.Update(list and list.account or false)
    if main then b.account:Hide() else b.account:Show() end
    if list and not main then b.delete:Show() else b.delete:Hide() end
    PaintSwatches()
    local height = 22 + 8 + 22 + (main and 0 or 8 + 20) + 12 + 20
    local low = anchor:GetBottom()
    ns.Widgets.ShowOwnBox(b, anchor, height, { left = true, above = low ~= nil and low < height + 2 * b.pad + 30 })
    b:SetFrameLevel(100)
    Watch()
    if not list then b.name:SetFocus() end
end

function WS.BoxShown()
    return box ~= nil and box:IsShown()
end
