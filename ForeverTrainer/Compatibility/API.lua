local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
local API = { clientFlavor = "UNKNOWN" }
FT.API = API
API.FLAGS = { "hasSpellBook", "hasSpellData", "hasSpellLoad", "hasCoinText", "hasTimer", "hasChatLink",
    "hasSettings", "hasLegacyOptions", "hasSecretValues" }

local function IsFunction(namespaceTable, key)
    return type(namespaceTable) == "table" and type(namespaceTable[key]) == "function"
end

function API.IsSecret(value)
    if type(_G.issecretvalue) ~= "function" then return false end
    local ok, secret = pcall(_G.issecretvalue, value)
    return ok and secret == true
end
function API.Public(value)
    if API.IsSecret(value) then return nil end
    return value
end

function API:DetectClient()
    local build = type(_G.GetBuildInfo) == "function" and { _G.GetBuildInfo() } or {}
    self.version, self.tocversion = build[1], build[4]
    local major, minor = tostring(self.version or ""):match("^(%d+)%.(%d+)")
    self.clientFlavor = tonumber(major) == 1 and tonumber(minor) >= 60 and "FOREVER" or "OTHER"
    self.hasSpellBook = IsFunction(_G.C_SpellBook, "IsSpellKnown") and IsFunction(_G.C_SpellBook, "IsSpellInSpellBook")
    self.hasSpellData = IsFunction(_G.C_Spell, "GetSpellName") and IsFunction(_G.C_Spell, "GetSpellTexture")
    self.hasSpellLoad = IsFunction(_G.C_Spell, "IsSpellDataCached") and IsFunction(_G.C_Spell, "RequestLoadSpellData")
    self.hasCoinText = IsFunction(_G.C_CurrencyInfo, "GetCoinTextureString")
    self.hasTimer = IsFunction(_G.C_Timer, "After")
    self.hasChatLink = IsFunction(_G.ChatFrameUtil, "InsertLink") and IsFunction(_G.C_Spell, "GetSpellLink")
    local settings = _G.Settings
    self.hasSettings = IsFunction(settings, "RegisterCanvasLayoutCategory") and IsFunction(settings, "RegisterAddOnCategory")
        and IsFunction(settings, "OpenToCategory")
    self.hasLegacyOptions = type(_G.InterfaceOptions_AddCategory) == "function"
        and type(_G.InterfaceOptionsFrame_OpenToCategory) == "function"
    self.hasSecretValues = type(_G.issecretvalue) == "function" or _G.C_Secrets ~= nil
end

function API.GetLocale()
    if type(_G.GetLocale) ~= "function" then return "enUS" end
    local ok, locale = pcall(_G.GetLocale)
    return ok and type(locale) == "string" and locale or "enUS"
end

function API.RegisterEvent(frame, event)
    local ok, err = pcall(frame.RegisterEvent, frame, event)
    return ok, ok and nil or tostring(err)
end
function API.UnregisterEvent(frame, event) pcall(frame.UnregisterEvent, frame, event) end

-- Runs fn after `delay` seconds; without C_Timer it runs at once rather than never.
function API.After(delay, fn)
    if IsFunction(_G.C_Timer, "After") and pcall(_G.C_Timer.After, delay, fn) then return end
    fn()
end

-- Escape closes the named frame, the way Blizzard panels close.
function API.RegisterEscapeClose(frameName)
    local special = _G.UISpecialFrames
    if type(special) ~= "table" then return end
    for _, name in ipairs(special) do
        if name == frameName then return end
    end
    table.insert(special, frameName)
end

function API:RegisterOptions(panel)
    if self.hasSettings then
        local category = _G.Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        _G.Settings.RegisterAddOnCategory(category)
        return category
    elseif self.hasLegacyOptions then
        _G.InterfaceOptions_AddCategory(panel)
        return "legacy"
    end
end
function API:OpenOptions(category, panel)
    if category == "legacy" then _G.InterfaceOptionsFrame_OpenToCategory(panel); return true end
    if category and type(category.GetID) == "function" and self.hasSettings then
        _G.Settings.OpenToCategory(category:GetID())
        return true
    end
    return false
end
