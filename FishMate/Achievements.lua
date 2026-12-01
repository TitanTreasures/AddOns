-- FishMate: окно достижений - та же раскладка, что в HarvestMate.
-- Сверху счёт и очки, ниже по семь строк на страницу: значок, название,
-- раздел и условие, полоска прогресса, кнопки "В гильдию" / "В группу"
-- у полученных. Внизу - пробное окно, коллекция и листание.
local _, ns = ...
local L = ns.L

local WIDTH, HEIGHT = 600, 452
local LEFT, TOP = 18, -42
local CONTENT_WIDTH = WIDTH - LEFT * 2
local ROWS_PER_PAGE, ROW_HEIGHT = 7, 46

local win
local page = 1

local function PanelButton(parent, width, text, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function Row(index)
    local row = win.rows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, win)
    row:SetSize(CONTENT_WIDTH, ROW_HEIGHT - 4)
    row:SetPoint("TOPLEFT", win, "TOPLEFT", LEFT, TOP - 24 - (index - 1) * ROW_HEIGHT)
    row:EnableMouse(true)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(34, 34)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 42, -1)
    row.name:SetJustifyH("LEFT")

    row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.desc:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    row.desc:SetWidth(CONTENT_WIDTH - 42 - 150)
    row.desc:SetJustifyH("LEFT")
    if row.desc.SetWordWrap then row.desc:SetWordWrap(false) end

    row.progress = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.progress:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -1)
    row.progress:SetJustifyH("RIGHT")

    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetSize(CONTENT_WIDTH - 42 - 150, 5)
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 42, 0)
    row.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    row.bar:SetStatusBarColor(0.28, 0.78, 0.35)
    local back = row.bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.5)

    row.guild = PanelButton(row, 70, L["В гильдию"], function()
        if row.a then ns.ShareAchievement(row.a, "GUILD") end
    end)
    row.guild:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -74, -2)
    row.party = PanelButton(row, 70, L["В группу"], function()
        if row.a then ns.ShareAchievement(row.a, "PARTY") end
    end)
    row.party:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, -2)

    row:SetScript("OnEnter", function(self)
        if not self.a then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.a.name, 1, 0.82, 0)
        GameTooltip:AddLine(self.a.text, 1, 1, 1, true)
        GameTooltip:AddLine((L["Очки: %d"]):format(self.a.points or 0), 0.7, 0.7, 0.7)
        if self.when and date then
            GameTooltip:AddLine((L["Получено: %s"]):format(date("%d.%m.%Y", self.when)), 0.4, 1, 0.4)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.rows[index] = row
    return row
end

function ns.RefreshAchievements()
    if not win or not win:IsShown() then return end
    local rows = ns.AchievementRows()
    local done = 0
    for _, r in ipairs(rows) do if r.done then done = done + 1 end end
    win.count:SetText((L["Получено %d из %d"]):format(done, #rows)
        .. "    |cffffd100" .. (L["Очки: %d"]):format(ns.AchievementPoints()) .. "|r")

    local pages = math.max(1, math.ceil(#rows / ROWS_PER_PAGE))
    page = math.max(1, math.min(page, pages))
    local first = (page - 1) * ROWS_PER_PAGE
    for i = 1, ROWS_PER_PAGE do
        local data = rows[first + i]
        local row = Row(i)
        if data then
            local a = data.a
            row.a, row.when = a, data.when
            row.icon:SetTexture(a.icon or "Interface\\Icons\\Trade_Fishing")
            row.name:SetText(a.name .. "  |cff888888" .. (a.points or 0) .. "|r")
            if data.done then
                row.name:SetTextColor(1, 0.82, 0)
                row.icon:SetDesaturated(false)
            else
                row.name:SetTextColor(0.6, 0.6, 0.6)
                row.icon:SetDesaturated(true)
            end
            row.desc:SetText("|cff9a9a9a" .. data.category .. ":|r " .. a.text)
            if data.done then
                row.progress:SetText("|cff48c75a" .. L["Получено"] .. "|r")
            elseif data.target > 1 then
                row.progress:SetText(data.value .. " / " .. data.target)
            else
                row.progress:SetText("|cff888888" .. L["Ещё нет"] .. "|r")
            end
            row.bar:SetMinMaxValues(0, data.target)
            row.bar:SetValue(data.value)
            row.guild:SetShown(data.done)
            row.party:SetShown(data.done)
            row:Show()
        else
            row.a = nil
            row:Hide()
        end
    end
    win.pager.text:SetText(page .. " / " .. pages)
    win.pager.pages = pages
end

local function Build()
    win = CreateFrame("Frame", "FishMateAchievements", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if win.SetBackdrop then
        win:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateAchievements") end

    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.title:SetPoint("TOPLEFT", win, "TOPLEFT", LEFT, -18)
    win.title:SetText("|cff33ccffFishMate|r: " .. L["Достижения"])
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -4, -4)

    win.count = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.count:SetPoint("TOPLEFT", win, "TOPLEFT", LEFT, TOP)
    win.count:SetJustifyH("LEFT")

    win.rows = {}

    local test = PanelButton(win, 130, L["Пробное окно"], function() ns.ToastTest() end)
    test:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", LEFT, 14)
    local coll = PanelButton(win, 130, L["Коллекция"], function() ns.ToggleCollection() end)
    coll:SetPoint("LEFT", test, "RIGHT", 4, 0)

    win.pager = CreateFrame("Frame", nil, win)
    win.pager:SetSize(140, 22)
    win.pager:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -16, 14)
    win.pager.text = win.pager:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.pager.text:SetPoint("CENTER")
    win.pager.prev = PanelButton(win.pager, 30, "<", function()
        page = page > 1 and page - 1 or (win.pager.pages or 1)
        ns.RefreshAchievements()
    end)
    win.pager.prev:SetPoint("LEFT")
    win.pager.next = PanelButton(win.pager, 30, ">", function()
        page = page < (win.pager.pages or 1) and page + 1 or 1
        ns.RefreshAchievements()
    end)
    win.pager.next:SetPoint("RIGHT")
    -- колесо мыши тоже листает
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta)
        if delta < 0 then win.pager.next:Click() else win.pager.prev:Click() end
    end)

    win:SetScript("OnShow", function() ns.RefreshAchievements() end)
    win:Hide()
end

function ns.OpenAchievements()
    if not ns.db then return end
    if not win then Build() end
    win:Show()
    ns.RefreshAchievements()
end

function ns.ToggleAchievements()
    if win and win:IsShown() then win:Hide() else ns.OpenAchievements() end
end

ns.Listen("ACHIEVEMENT", function() ns.RefreshAchievements() end)
