local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
local API = FT.API

--[[ The only door to the player, the spellbook, spell data, money, tooltips
and chat links. Every read goes through API.Public: a secret or failed read
becomes nil, and nil means "unknown" -- never "not learned" or zero copper.
Nothing here buys, casts or selects anything. ]]
local SpellAPI = {}
FT.SpellAPI = SpellAPI

local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function Text(value)
    value = API.Public(value)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function Number(value)
    value = API.Public(value)
    if type(value) == "number" and value == value then return value end
    return nil
end

local function Method(namespaceName, key)
    local space = _G[namespaceName]
    return type(space) == "table" and space[key] or nil
end

function SpellAPI.GetPlayer()
    local player = {}
    local ok, className, classToken = Call(_G.UnitClass, "player")
    if ok then player.className, player.classToken = Text(className), Text(classToken) end
    local raceOk, _, _, raceId = Call(_G.UnitRace, "player")
    if raceOk then player.raceId = Number(raceId) end
    local factionOk, faction = Call(_G.UnitFactionGroup, "player")
    if factionOk then player.faction = Text(faction) end
    local guidOk, guid = Call(_G.UnitGUID, "player")
    if guidOk then player.guid = Text(guid) end
    return player
end

function SpellAPI.GetLevel()
    local ok, level = Call(_G.UnitLevel, "player")
    return ok and Number(level) or nil
end

function SpellAPI.GetMoney()
    local ok, money = Call(_G.GetMoney)
    return ok and Number(money) or nil
end

function SpellAPI.IsKnown(spellId)
    local bank = type(_G.Enum) == "table" and type(_G.Enum.SpellBookSpellBank) == "table"
        and _G.Enum.SpellBookSpellBank.Player or 0
    local ok, known = Call(Method("C_SpellBook", "IsSpellKnown"), spellId, bank)
    if ok and API.Public(known) == true then return true end
    local inBookOk, inBook = Call(Method("C_SpellBook", "IsSpellInSpellBook"), spellId, bank, false)
    return inBookOk and API.Public(inBook) == true
end

function SpellAPI.GetSpellName(spellId)
    local ok, name = Call(Method("C_Spell", "GetSpellName"), spellId)
    return ok and Text(name) or nil
end

function SpellAPI.GetSpellSubtext(spellId)
    local ok, subtext = Call(Method("C_Spell", "GetSpellSubtext"), spellId)
    return ok and Text(subtext) or nil
end

function SpellAPI.GetSpellIcon(spellId)
    local ok, icon = Call(Method("C_Spell", "GetSpellTexture"), spellId)
    return ok and API.Public(icon) or nil
end

function SpellAPI.IsSpellDataCached(spellId)
    local ok, cached = Call(Method("C_Spell", "IsSpellDataCached"), spellId)
    return ok and API.Public(cached) == true
end

-- Returns true when the spell is already cached; otherwise asks the client,
-- which answers with SPELL_DATA_LOAD_RESULT.
function SpellAPI.RequestSpellData(spellId)
    if SpellAPI.IsSpellDataCached(spellId) then return true end
    Call(Method("C_Spell", "RequestLoadSpellData"), spellId)
    return false
end

-- true / false when the client can tell, nil when it cannot.
function SpellAPI.SpellExists(spellId)
    local ok, exists = Call(Method("C_Spell", "DoesSpellExist"), spellId)
    if not ok then return nil end
    exists = API.Public(exists)
    if exists == nil then return nil end
    return exists == true
end

-- fontHeight sizes the coin icons to the text around them (client default 14).
function SpellAPI.FormatMoney(copper, fontHeight)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local ok, text = Call(Method("C_CurrencyInfo", "GetCoinTextureString"), copper, fontHeight or 14)
    return ok and Text(text) or FT.Format.Money(copper)
end

function SpellAPI.GetClassColor(classToken)
    local ok, color = Call(Method("C_ClassColor", "GetClassColor"), classToken)
    if ok and type(color) == "table" and type(color.GetRGB) == "function" then
        local rgbOk, r, g, b = pcall(color.GetRGB, color)
        if rgbOk and Number(r) and Number(g) and Number(b) then return r, g, b end
    end
    return 1, 0.82, 0
end

function SpellAPI.IsShiftKeyDown()
    local ok, down = Call(_G.IsShiftKeyDown)
    return ok and down == true
end

local SOUNDS = { open = "IG_SPELLBOOK_OPEN", close = "IG_SPELLBOOK_CLOSE" }
function SpellAPI.PlaySound(kind)
    local kit = _G.SOUNDKIT
    local id = type(kit) == "table" and kit[SOUNDS[kind] or ""] or nil
    if id then Call(_G.PlaySound, id) end
end

-- lines = { { text, r, g, b, wrap } ... }; a `false` entry adds a blank line.
local function AddLines(tooltip, lines)
    for _, line in ipairs(lines or {}) do
        if line == false then
            tooltip:AddLine(" ")
        else
            tooltip:AddLine(line[1], line[2] or 1, line[3] or 1, line[4] or 1, line[5] == true)
        end
    end
end

function SpellAPI.ShowSpellTooltip(owner, spellId, lines)
    local tooltip = _G.GameTooltip
    if not API.IsUsable(tooltip) or not API.IsUsable(owner) then return false end
    return (pcall(function()
        tooltip:SetOwner(owner, "ANCHOR_RIGHT")
        tooltip:SetSpellByID(spellId)
        AddLines(tooltip, lines)
        tooltip:Show()
    end))
end

function SpellAPI.ShowTextTooltip(owner, title, lines)
    local tooltip = _G.GameTooltip
    if not API.IsUsable(tooltip) or not API.IsUsable(owner) then return false end
    return (pcall(function()
        tooltip:SetOwner(owner, "ANCHOR_LEFT")
        tooltip:SetText(title)
        AddLines(tooltip, lines)
        tooltip:Show()
    end))
end

function SpellAPI.HideTooltip(owner)
    local tooltip = _G.GameTooltip
    if not API.IsUsable(tooltip) then return end
    local ok, owned = pcall(tooltip.IsOwned, tooltip, owner)
    if ok and owned then pcall(tooltip.Hide, tooltip) end
end

-- Puts the spell link in the open chat box, or opens one with it.
function SpellAPI.InsertSpellLink(spellId)
    local ok, link = Call(Method("C_Spell", "GetSpellLink"), spellId)
    link = ok and Text(link) or nil
    if not link then return false end
    local inserted, done = Call(Method("ChatFrameUtil", "InsertLink"), link)
    if inserted and done then return true end
    return (Call(Method("ChatFrameUtil", "OpenChat"), link))
end
