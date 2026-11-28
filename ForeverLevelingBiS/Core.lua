local addonName, ns = ...

ns.name = addonName

local PREFIX = "|cff33ff99ForeverLevelingBiS|r: "

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

function ns.Printf(fmt, ...)
    ns.Print(string.format(fmt, ...))
end

-- Item quality colours, with a fallback in case ITEM_QUALITY_COLORS is missing.
local QUALITY_HEX = { [0] = "ff9d9d9d", "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee", "ffff8000" }

-- "|cffRRGGBB" colour prefix for an item quality.
function ns.QualityHex(quality)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return color and color.hex or ("|c" .. (QUALITY_HEX[quality] or QUALITY_HEX[1]))
end

local requested = {} -- item ids asked from the server this session, so a missing item isn't asked forever

-- Asks the server for an item's data, once per session. The windows redraw on
-- GET_ITEM_INFO_RECEIVED, so asking again on every redraw would loop for an
-- item the server answers without loading.
function ns.RequestItem(id)
    if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
        requested[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
end

-- An item's quality: the game's own once it has the item loaded, else the
-- data's. Forever lowered some quest rewards from rare to uncommon that
-- Wowhead still lists as rare (Tarnished Locket). The window refreshes on
-- GET_ITEM_INFO_RECEIVED, so names recolor once the item loads.
function ns.ItemQuality(id)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if quality then return quality end
    ns.RequestItem(id)
    local item = ns.Items[id]
    return item and item.quality or 1
end

-- The item string of item `id` with random suffix `suffix` (an ns.Suffixes
-- id, which is the bonus list the game puts in the link), else nil.
function ns.SuffixLink(id, suffix)
    return suffix and string.format("item:%d::::::::::::1:%d", id, suffix) or nil
end

-- Item `id`'s link (with random suffix `suffix`, if given).
function ns.ItemLink(id, suffix)
    local itemString = ns.SuffixLink(id, suffix) or string.format("item:%d::::::::::::", id)
    local link = C_Item and C_Item.GetItemInfo and select(2, C_Item.GetItemInfo(suffix and itemString or id))
    if link then return link end
    ns.RequestItem(id)
    return string.format("%s|H%s|h[%s]|h|r", ns.QualityHex(ns.ItemQuality(id)), itemString, ns.ItemName(id, suffix))
end

-- Merge Data/Overrides.lua on top of the generated item table.
local function ApplyOverrides()
    for id, ov in pairs(ns.Overrides or {}) do
        if ov == false then
            ns.Items[id] = nil
        elseif ns.Items[id] then
            for k, v in pairs(ov) do ns.Items[id][k] = v end
        else
            ns.Items[id] = ov
        end
    end
    -- What each item's effect (a proc, an on-use or equip spell) is worth per spec, as
    -- stats (Data/ItemEffects.lua): the item carries it, so copies of it (worn gear,
    -- random suffixes) do too, and the scoring adds it for the spec (Scoring.lua).
    for id, effects in pairs(ns.ItemEffects or {}) do
        if ns.Items[id] then ns.Items[id].effects = effects end
    end
    -- Effects our own stat model prices (Data/ModelEffects.lua: ones that only cut the damage
    -- you take, which wowsims doesn't value, or that it has no code for), added to wowsims'
    -- for the same spec.
    for id, effects in pairs(ns.ModelEffects or {}) do
        local item = ns.Items[id]
        if item then
            item.effects = item.effects or {}
            for cls, specs in pairs(effects) do
                item.effects[cls] = item.effects[cls] or {}
                for spec, stats in pairs(specs) do
                    local into = item.effects[cls][spec]
                    if not into then
                        into = {}
                        item.effects[cls][spec] = into
                    end
                    for stat, value in pairs(stats) do into[stat] = (into[stat] or 0) + value end
                end
            end
        end
    end
    -- The item sets whose bonuses are valued (Data/SetBonuses.lua): ns.SetOf[item id] = the
    -- set (its `name` the data's key).
    ns.SetOf = {}
    for name, set in pairs(ns.SetBonuses or {}) do
        set.name = name
        for _, id in ipairs(set.items) do ns.SetOf[id] = set end
    end
    -- Below level 60, the sets with plain stat bonuses (Data/Sets.lua `stats`, read from the
    -- game's spells): ns.LevelSetOf[item id] = the set.
    ns.LevelSetOf = {}
    for _, set in ipairs(ns.ItemSets or {}) do
        if set.stats then
            for _, id in ipairs(set.items) do ns.LevelSetOf[id] = set end
        end
    end
end

local function DeepCopy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and DeepCopy(v) or v end
    return out
end

-- Each character's saved entry, ns.db.chars["First Last-Realm"]: Forever's
-- characters have a first and last name, and UnitName gives only the first,
-- so alts sharing it shared one entry (and another class's spec was cleared
-- at login). Up to 1.2.0 the key was the first name: a character without its
-- own entry yet starts from a copy of that one, left for its namesakes.
--
-- At login the game may not know the last name yet (GetUnitName gives the
-- first name alone), and after a /reload the realm can stay "" for well over
-- 10 seconds: keyed then, a character landed on its old first-name entry (no
-- spec: the class's first in orange) or on a "Name-" one (its own settings).
-- So the entry is settled once the full name is known: with the realm, that
-- entry; without, the remembered one, else the one saved entry of that name
-- (else waiting for the realm). After NAME_WAIT seconds (a character without
-- a last name, or no realm at all) it is settled as known then; a "Name-"
-- entry moves under the realm once the realm is back. The settled key is
-- kept per character (ForeverLevelingBiSChar.key, in the game's own
-- First-Last folder, so known from the start, realm or not), and until
-- settling ns.charDB is that entry, else the one
-- saved entry that can be this character's, else a stand-in table that
-- becomes the character's entry if it has none yet.
local NAME_WAIT, NAME_POLL = 10, 0.2
local settled

local function CharName()
    local short = UnitName("player") or ""
    return GetUnitName("player", true) or short, short, GetRealmName() or ""
end

-- The saved entries that may be this character's while its name or realm
-- isn't fully known.
local function Candidates(full, short, realm)
    local out = {}
    for key in pairs(ns.db.chars) do
        local name, r = key:match("^([^%-]+)%-(.+)$")
        if name and (realm == "" or r == realm)
            and (name == full or (full == short and name:sub(1, #short + 1) == short .. " ")) then
            out[#out + 1] = key
        end
    end
    return out
end

-- Picks this character's entry (`final`: as known now, done waiting); when it
-- changes after login, everything is judged again with it.
local function ResolveChar(final)
    if settled or not ns.db then return end
    local chars = ns.db.chars
    local full, short, realm = CharName()
    local last = type(ForeverLevelingBiSChar) == "table" and ForeverLevelingBiSChar.key
    last = last and chars[last] and last
    local db, key
    local blank = full .. "-" -- (the key while the realm is "")
    if full ~= short then
        if realm ~= "" then
            key = full .. "-" .. realm
        elseif last and last:sub(1, #blank) == blank then
            key = last
        else
            local found = Candidates(full, short, "")
            if #found == 1 then key = found[1] end
        end
    end
    if not key and final then
        -- (no last name, or the name or realm never came)
        key = last or full .. "-" .. realm
    end
    if key then
        if not chars[key] then
            -- An entry kept while the realm was "" moves under the realm.
            local moved = full ~= short and realm ~= "" and (not last or last == blank) and chars[blank]
            local old = full ~= short and realm ~= "" and chars[short .. "-" .. realm]
            local standIn = ns.charDB and next(ns.charDB) ~= nil and ns.charDB
            for _, c in pairs(chars) do
                if c == standIn then standIn = nil end -- (a saved entry, not a stand-in)
            end
            chars[key] = moved or (old and DeepCopy(old)) or standIn or {}
        end
        db, settled = chars[key], true
        -- Remembered even without a realm, so a realm that never comes costs
        -- the NAME_WAIT seconds once, not at every login.
        ForeverLevelingBiSChar = { key = key }
        if full ~= short and key ~= blank then chars[blank] = nil end
    else
        local found = Candidates(full, short, realm)
        db = (last and chars[last]) or (#found == 1 and chars[found[1]]) or ns.charDB or {}
    end
    if db == ns.charDB then return end
    local before = ns.charDB
    ns.charDB = db
    if before then
        if ns.Tooltip and ns.Tooltip.SyncTalents then pcall(ns.Tooltip.SyncTalents) end
        if ns.QuestWindow and ns.QuestWindow.Refresh then ns.QuestWindow.Refresh() end
        if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(frame.RegisterUnitEvent, frame, "UNIT_NAME_UPDATE", "player")
frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        ForeverLevelingBiSDB = ForeverLevelingBiSDB or {}
        ForeverLevelingBiSDB.chars = ForeverLevelingBiSDB.chars or {}
        ns.db = ForeverLevelingBiSDB
        ApplyOverrides()
    elseif event == "PLAYER_LOGIN" then
        ResolveChar(false)
        if not settled and C_Timer and C_Timer.NewTicker then
            local tries, last = 0, math.ceil(NAME_WAIT / NAME_POLL)
            C_Timer.NewTicker(NAME_POLL, function(ticker)
                tries = tries + 1
                ResolveChar(tries >= last)
                if settled then ticker:Cancel() end
            end, last)
        elseif not settled then
            ResolveChar(true)
        end
        ns.Printf(ns.L["loaded %d items (data %s). Type /bis to open the window."],
            ns.DataInfo.itemCount, ns.DataInfo.generated)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "UNIT_NAME_UPDATE" then
        ResolveChar(false)
    end
end)
