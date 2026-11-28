local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ The planner window. It is our own ButtonFrameTemplate: no Blizzard frame
is hooked, hidden or re-parented. It draws a Core/Planner.lua result and
reports clicks to Modules/Planner.lua through `handlers`; it reads the game
only through FT.SpellAPI (icons, coin strings). Rows are pooled and laid out
by hand, the same plain ScrollFrame What's Training uses on Forever. ]]
local L = FT.L
local SpellAPI = FT.SpellAPI
local UI = { rows = {}, handlers = {} }
FT.PlannerFrame = UI

local WIDTH, HEIGHT = 460, 600
local HEADER_HEIGHT, SPELL_HEIGHT, SECTION_GAP = 24, 24, 6
local COIN_SIZE = 12
local GRAY, CLOSE = "|cff8c8c8c", "|r"

local COLORS = {
    NOW = { 0.30, 1, 0.40 }, PREVIOUS = { 1, 0.62, 0.15 }, SOON = { 0.45, 0.78, 1 }, LATER = { 0.86, 0.82, 0.68 },
    TALENT = { 0.78, 0.60, 1 }, IGNORED = { 0.85, 0.78, 0.45 }, KNOWN = { 0.58, 0.58, 0.58 },
}

local function Hex(color)
    return string.format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

local function SectionColor(section, level)
    if section.status == "LEVEL" then return section.level <= level + 2 and COLORS.SOON or COLORS.LATER end
    return COLORS[section.status] or COLORS.LATER
end

local function SectionTitle(section)
    if section.status == "LEVEL" then return L.sectionLevel:format(section.level) end
    return L["section" .. section.status] or section.status
end

function UI:Emit(name, ...)
    local handler = self.handlers[name]
    if handler then handler(...) end
end

function UI:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

local function CreateRow(content)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(SPELL_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetAllPoints()
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    row.toggle = row:CreateTexture(nil, "ARTWORK")
    row.toggle:SetSize(14, 14)
    row.toggle:SetPoint("LEFT", 6, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 14, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.cost = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.cost:SetPoint("RIGHT", -8, 0)
    row.cost:SetJustifyH("RIGHT")
    row.level = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.level:SetPoint("RIGHT", -104, 0)
    row.level:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self) UI:Emit("EnterRow", self) end)
    row:SetScript("OnLeave", function(self) SpellAPI.HideTooltip(self) end)
    row:SetScript("OnHide", function(self) SpellAPI.HideTooltip(self) end)
    row:SetScript("OnClick", function(self, button) UI:Emit("ClickRow", self, button) end)
    return row
end

function UI:Row(index)
    local row = self.rows[index]
    if not row then
        row = CreateRow(self.content)
        self.rows[index] = row
    end
    return row
end

local function Place(row, content, y, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
    row:SetHeight(height)
    row:Show()
end

local function ShowHeader(row, section, view)
    local color = SectionColor(section, view.result.level)
    local collapsed = view.collapsed[section.key] and view.query == ""
    row.kind, row.section, row.entry = "header", section, nil
    row.band:SetColorTexture(color[1], color[2], color[3], 0.16)
    row.band:Show()
    row.toggle:SetAtlas(collapsed and "campaign_headericon_closed" or "campaign_headericon_open", false)
    row.toggle:Show()
    row.icon:Hide()
    row.level:Hide()
    row.name:SetFontObject("GameFontNormal")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 26, 0)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -8, 0)
    row.name:SetText(Hex(color) .. SectionTitle(section) .. CLOSE)
    local money = SpellAPI.FormatMoney(section.cost, COIN_SIZE)
    if section.status == "KNOWN" then
        row.cost:SetText(GRAY .. L.headerSpent:format(section.count, money) .. CLOSE)
    elseif section.status == "NOW" and view.money and section.cost > view.money then
        row.cost:SetText(L.headerTotal:format(section.count, "|cffff4040" .. money .. CLOSE))
    else
        row.cost:SetText(L.headerTotal:format(section.count, money))
    end
    return collapsed
end

local function ShowSpell(row, section, entry, view)
    row.kind, row.section, row.entry = "spell", section, entry
    row.band:Hide()
    row.toggle:Hide()
    row.icon:SetTexture(SpellAPI.GetSpellIcon(entry.id) or entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.icon:SetDesaturated(section.status == "KNOWN" or section.status == "IGNORED")
    row.icon:Show()
    row.name:SetFontObject(section.status == "KNOWN" and "GameFontDisable" or "GameFontHighlight")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    local showLevel = section.status ~= "LEVEL"
    row.level:SetShown(showLevel)
    row.level:SetText(showLevel and L.levelShort:format(entry.level) or "")
    row.name:SetPoint("RIGHT", showLevel and row.level or row.cost, "LEFT", -8, 0)
    local name = entry.name or L.unnamed:format(entry.id)
    row.name:SetText(entry.rank and (name .. "  " .. GRAY .. entry.rank .. CLOSE) or name)
    local money = SpellAPI.FormatMoney(entry.cost, COIN_SIZE)
    local short = view.money and (section.status == "NOW" or section.status == "PREVIOUS") and entry.cost > view.money
    row.cost:SetText(short and ("|cffff4040" .. money .. CLOSE) or money)
end

function UI:Create(classToken)
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "ForeverTrainerFrame", UIParent, "ButtonFrameTemplate")
    self.frame = frame
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        UI:Emit("Moved", point, relativePoint, x, y)
    end)
    frame:SetTitle(L.title)
    if classToken then pcall(frame.SetPortraitToClassIcon, frame, classToken) end
    FT.API.RegisterEscapeClose("ForeverTrainerFrame")

    frame.identity = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.identity:SetPoint("TOPLEFT", 64, -30)
    frame.identity:SetPoint("TOPRIGHT", -12, -30)
    frame.identity:SetJustifyH("LEFT")
    frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.summary:SetPoint("TOPLEFT", 64, -46)
    frame.summary:SetPoint("TOPRIGHT", -12, -46)
    frame.summary:SetJustifyH("LEFT")

    local inset = frame.Inset
    local search = CreateFrame("EditBox", "$parentSearchBox", frame, "SearchBoxTemplate")
    search:SetSize(200, 20)
    search:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -6)
    if search.Instructions then search.Instructions:SetText(L.search) end
    search:HookScript("OnTextChanged", function(box) UI:Emit("Search", box:GetText() or "") end)
    frame.searchBox = search
    frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.status:SetPoint("LEFT", search, "RIGHT", 12, 0)
    frame.status:SetPoint("RIGHT", inset, "RIGHT", -12, 0)
    frame.status:SetJustifyH("RIGHT")

    local scroll = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -32)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 38, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:HookScript("OnSizeChanged", function(_, width) if width and width > 0 then content:SetWidth(width) end end)
    if scroll.SetPanExtent then scroll:SetPanExtent(SPELL_HEIGHT * 3) end
    self.scroll, self.content = scroll, content
    frame.empty = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.empty:SetPoint("TOP", 0, -24)
    frame.empty:SetWidth(WIDTH - 80)

    frame.footer = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.footer:SetPoint("BOTTOMLEFT", 12, 8)
    frame.footer:SetPoint("BOTTOMRIGHT", -12, 8)
    frame.footer:SetJustifyH("LEFT")
    frame.footer:SetText(L.footer)

    frame:SetScript("OnShow", function()
        SpellAPI.PlaySound("open")
        UI:Emit("Shown")
    end)
    frame:SetScript("OnHide", function(self)
        SpellAPI.PlaySound("close")
        self:StopMovingOrSizing()
        search:ClearFocus()
        UI:Emit("Hidden")
    end)
    return frame
end

function UI:SetPosition(position)
    local frame = self.frame
    if not frame then return end
    frame:ClearAllPoints()
    if position then
        frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else
        frame:SetPoint("CENTER")
    end
end

-- Opens beside `anchor` (one of our own frames, e.g. the spellbook tab):
-- top-left corner at its right edge, `rise` pixels above its top. Falls back to
-- the centre when that would leave the screen.
function UI:PlaceNextTo(anchor, rise)
    local frame = self.frame
    if not frame or not anchor then return false end
    local right, top = anchor:GetRight(), anchor:GetTop()
    local scale, uiScale = anchor:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not right or not top or not scale or not uiScale or uiScale == 0 then return false end
    local x, y = right * scale / uiScale + 4, (top * scale / uiScale) + (rise or 0)
    if x + WIDTH > UIParent:GetWidth() or y - HEIGHT < 0 or y > UIParent:GetHeight() then return false end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    return true
end

-- MEDIUM by default; DIALOG when opened from the Settings panel (strata HIGH).
function UI:SetStrata(strata)
    if self.frame then
        self.frame:SetFrameStrata(strata or "MEDIUM")
        self.frame:Raise()
    end
end

function UI:ScrollToTop()
    if self.scroll then self.scroll:SetVerticalScroll(0) end
end

local function SummaryText(summary, money)
    local now = summary.NOW
    local parts = {}
    if now.count > 0 then
        local cost = SpellAPI.FormatMoney(now.cost, COIN_SIZE)
        if money and now.cost > money then cost = "|cffff4040" .. cost .. CLOSE end
        parts[#parts + 1] = Hex(COLORS.NOW) .. L.summaryNow:format(now.count, cost) .. CLOSE
    else
        parts[#parts + 1] = GRAY .. L.summaryNone .. CLOSE
    end
    if summary.next then
        local nextLevel = summary.next
        parts[#parts + 1] = Hex(COLORS.SOON)
            .. L.summaryNext:format(nextLevel.level, nextLevel.count, SpellAPI.FormatMoney(nextLevel.cost, COIN_SIZE)) .. CLOSE
    elseif summary.PREVIOUS.count == 0 and summary.TALENT.count == 0 then
        parts[#parts + 1] = GRAY .. L.summaryDone .. CLOSE
    end
    return table.concat(parts, "     ")
end

--[[ view = { result, collapsed, money, player, query, hasData } ]]
function UI:Render(view)
    local frame = self.frame
    if not frame then return end
    local player, result = view.player or {}, view.result
    local r, g, b = SpellAPI.GetClassColor(player.classToken)
    local identity = L.identity:format(player.className or "?", result.level)
    if view.money then identity = identity .. "  ·  " .. L.money:format(SpellAPI.FormatMoney(view.money, COIN_SIZE)) end
    frame.identity:SetText(identity)
    frame.identity:SetTextColor(r, g, b)
    frame.summary:SetText(SummaryText(result.summary, view.money))
    frame.status:SetText(result.pending > 0 and L.loading:format(result.pending) or "")

    local content, y, index = self.content, 0, 0
    for _, section in ipairs(result.sections) do
        index = index + 1
        local header = self:Row(index)
        Place(header, content, y, HEADER_HEIGHT)
        local collapsed = ShowHeader(header, section, view)
        y = y + HEADER_HEIGHT + 2
        if not collapsed then
            for _, entry in ipairs(section.entries) do
                index = index + 1
                local row = self:Row(index)
                Place(row, content, y, SPELL_HEIGHT)
                ShowSpell(row, section, entry, view)
                y = y + SPELL_HEIGHT
            end
        end
        y = y + SECTION_GAP
    end
    for unused = index + 1, #self.rows do
        local row = self.rows[unused]
        row.kind, row.section, row.entry = nil, nil, nil
        row:Hide()
    end
    if not view.hasData then
        frame.empty:SetText(L.noData)
    elseif #result.sections == 0 then
        frame.empty:SetText(L.noResults)
    else
        frame.empty:SetText("")
    end
    content:SetHeight(math.max(1, y))
    local scroll = self.scroll
    if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    local maxScroll = math.max(0, y - (scroll:GetHeight() or 0))
    if scroll:GetVerticalScroll() > maxScroll then scroll:SetVerticalScroll(maxScroll) end
end
