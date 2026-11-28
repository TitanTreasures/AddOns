local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

local L = FT.L
local module = { order = 90 }
FT.Options = module

local function Button(panel, text, y, onClick)
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetText(text)
    button:SetWidth(math.max(180, (button:GetFontString() and button:GetFontString():GetStringWidth() or 0) + 40))
    button:SetPoint("TOPLEFT", 16, y)
    button:SetScript("OnClick", onClick)
    return button
end

-- Built unparented and hidden: the Settings panel parents and shows it.
function module:Build()
    if self.panel then return true end
    local panel = CreateFrame("Frame")
    panel:Hide()
    panel.name = L.title
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(L.title .. "  " .. FT.version)
    local description = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", 16, -42)
    description:SetPoint("RIGHT", -16, 0)
    description:SetJustifyH("LEFT")
    description:SetText(L.optionsDescription)

    -- Above the Settings panel (strata HIGH) instead of closing it: closing it
    -- from addon code would commit Blizzard's settings from a tainted path.
    local open = Button(panel, L.openPlanner, -72, function()
        if FT.PlannerModule.enabled then FT.PlannerModule:Show({ strata = "DIALOG" }) end
    end)
    open:SetHeight(26)

    local reminders = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    reminders:SetPoint("TOPLEFT", 12, -112)
    if reminders.Text then reminders.Text:SetText(L.chatReminders) end
    reminders:SetScript("OnClick", function(self) FT.db.settings.chatReminders = self:GetChecked() == true end)
    self.reminders = reminders

    Button(panel, L.resetPosition, -152, function() FT.PlannerModule:ResetPosition() end)
    Button(panel, L.clearIgnored, -182, function()
        FT.PlannerModule:ClearIgnored()
        FT:Print(L.ignoredCleared)
    end)
    Button(panel, L.reset, -212, function()
        FT:ResetSettings()
        FT:Print(L.settingsReset)
    end)
    panel:SetScript("OnShow", function() module:RefreshOptions() end)
    self.panel = panel
    return true
end

function module:Setup()
    if self.category or not self:Build() then return self.category ~= nil end
    self.category = FT.API:RegisterOptions(self.panel)
    self:RefreshOptions()
    return self.category ~= nil
end

function module:RefreshOptions()
    if FT.db and self.reminders then self.reminders:SetChecked(FT.db.settings.chatReminders == true) end
end

function module:Open()
    if not self:Setup() or not FT.API:OpenOptions(self.category, self.panel) then
        return false, L.settingsUnavailable
    end
    return true
end

function module:Enable() return true end
function module:Disable() end
