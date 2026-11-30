local ADDON, ns = ...

local floor, format, max = math.floor, string.format, math.max
local DB, realm, player, myData
local spellsReady = false
local pendingScan = false
local UpdateVisibility -- forward

local DEFAULTS = {
    shown = true,
    locked = false,
    onlyReady = false,
    showRealm = false,
    restedOnly = false,
    hideWhenNoneReady = false,
    sortBy = "time",
    bgAlpha = 0.75,  -- background opacity, 0..1
    showBorder = true,
    width = 300,
    height = 0,      -- 0 = automatic (fit to content)
    textScale = 1,   -- font size multiplier of the tracker window
    hidden = {},
}

ns.LIMITS = {
    width     = { min = 200, max = 600 },
    height    = { min = 40,  max = 600 },  -- slider minimum means "auto"
    textScale = { min = 0.7, max = 2 },
}

ns.SORT_MODES = {
    { key = "time", label = "Remaining time" },
    { key = "char", label = "Character" },
    { key = "type", label = "Cooldown" },
}

local function Print(msg)
    print("|cff66ccffProfCD|r: " .. msg)
end

----------------------------------------------------------------------
-- Cooldown queries (guarded against "secret values" of the 12.x API)
----------------------------------------------------------------------
local function IsSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function IsKnown(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) then return true end
    return false
end

-- Returns remaining time and total duration in seconds, or nil if the value
-- is currently unreliable (GCD, combat, protected value).
local function Normalize(start, duration)
    if start == nil or duration == nil then return nil end
    if IsSecret(start) or IsSecret(duration) then return nil end
    if duration > 0 and duration < 60 then return nil end   -- GCD etc.
    if duration > 1209600 then return 0, 0 end              -- bogus values
    local t = GetTime()
    if start > t + 2147483.648 then start = start - 4294967.296 end -- overflow fix from the WA
    if duration == 0 then return 0, 0 end
    return max(0, start + duration - t), duration
end

local function GetSpellCD(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(id)
        if not info then return nil end
        return Normalize(info.startTime, info.duration)
    elseif GetSpellCooldown then
        return Normalize(GetSpellCooldown(id))
    end
end

local function GetItemCD(itemID)
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID) or 0
    if count == 0 then return false end -- item not in bags
    if C_Container and C_Container.GetItemCooldown then
        return Normalize(C_Container.GetItemCooldown(itemID))
    end
end

----------------------------------------------------------------------
-- Scan the current character
----------------------------------------------------------------------
local function Scan()
    if not myData then return end
    if InCombatLockdown() then pendingScan = true return end
    pendingScan = false

    for _, entry in ipairs(DB.tracked) do
      if entry.enabled ~= false then
        local known, reliable, unreliable = false, false, false
        local bestRem, bestDur, bestId = -1, 0, nil

        if entry.item then
            local rem, dur = GetItemCD(entry.item)
            if rem ~= false then
                known = true
                if rem == nil then unreliable = true
                else reliable, bestRem, bestDur = true, rem, dur end
            end
        else
            for _, id in ipairs(entry.ids or {}) do
                if IsKnown(id) then
                    known = true
                    bestId = bestId or id
                    local rem, dur = GetSpellCD(id)
                    if rem == nil then
                        unreliable = true
                    elseif rem > bestRem then
                        reliable, bestRem, bestDur, bestId = true, rem, dur, id
                    end
                end
            end
        end

        if not known then
            -- Only delete once the spellbook is definitely loaded
            if spellsReady and myData.cds[entry.key] and not entry.item then
                myData.cds[entry.key] = nil
            end
        elseif reliable and not unreliable then
            local rec = myData.cds[entry.key] or {}
            rec.expires  = GetServerTime() + floor(bestRem + 0.5)
            rec.duration = bestDur > 0 and bestDur or rec.duration
            if entry.item then
                rec.name = entry.label or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(entry.item)) or rec.name
                rec.icon = (C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.item)) or rec.icon
            else
                rec.name = entry.label or (C_Spell.GetSpellName and C_Spell.GetSpellName(bestId)) or rec.name
                rec.icon = (C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(bestId)) or rec.icon
            end
            rec.name = rec.name or entry.key
            myData.cds[entry.key] = rec
        end
      end
    end
end
ns.Scan = Scan

local scanQueued = false
local function QueueScan(delay)
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(delay or 0.5, function()
        scanQueued = false
        Scan()
        UpdateVisibility()
    end)
end

----------------------------------------------------------------------
-- Display
----------------------------------------------------------------------
local ROW_H, HEADER_H, WIDTH = 16, 24, 300
local rowH, headerH = ROW_H, HEADER_H  -- scaled with the text scale

-- Own font objects (copies of the default ones) so the text scale only
-- affects this window.
local fonts = {}
local function MakeFont(name, template)
    local f = CreateFont(name)
    f:CopyFontObject(template)
    local path, size, flags = template:GetFont()
    fonts[#fonts + 1] = { obj = f, path = path, size = size or 12, flags = flags or "" }
    return f
end
local fontTitle = MakeFont("ProfessionCooldownTrackerForeverFontTitle", GameFontNormal)
local fontRow   = MakeFont("ProfessionCooldownTrackerForeverFontRow", GameFontHighlightSmall)
local fontEmpty = MakeFont("ProfessionCooldownTrackerForeverFontEmpty", GameFontDisableSmall)

local ui =CreateFrame("Frame", "ProfessionCooldownTrackerForeverFrame", UIParent, "BackdropTemplate")
ui:SetSize(WIDTH, 40)
ui:SetPoint("CENTER")
ui:SetFrameStrata("MEDIUM")
ui:SetClampedToScreen(true)
ui:SetMovable(true)
ui:EnableMouse(true)
ui:RegisterForDrag("LeftButton")
ui:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
ui:SetBackdropColor(0, 0, 0, 0.75)
ui:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
ui:Hide()

local title = ui:CreateFontString(nil, "OVERLAY")
title:SetFontObject(fontTitle)
title:SetPoint("TOPLEFT", 8, -7)
title:SetText("Profession Cooldowns")

local empty = ui:CreateFontString(nil, "OVERLAY")
empty:SetFontObject(fontEmpty)
empty:SetPoint("TOPLEFT", 8, -26)
empty:SetText("No cooldowns recorded yet.")

local function StartMove()
    if not DB.settings.locked then ui:StartMoving() end
end
local function StopMove()
    ui:StopMovingOrSizing()
    local p, _, rp, x, y = ui:GetPoint()
    DB.settings.point = { p, rp, x, y }
end
ui:SetScript("OnDragStart", StartMove)
ui:SetScript("OnDragStop", StopMove)

local rows = {}

-- Position and size of a row (depend on the text scale)
local function LayoutRow(r, i)
    r:SetHeight(rowH)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 8, -headerH - (i - 1) * rowH)
    r:SetPoint("RIGHT", ui, "RIGHT", -8, 0)
    r.icon:SetSize(rowH - 2, rowH - 2)
end

local function GetRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ui)
    r:RegisterForClicks("RightButtonUp")
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", StartMove)
    r:SetScript("OnDragStop", StopMove)

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    LayoutRow(r, i)

    r.time = r:CreateFontString(nil, "OVERLAY")
    r.time:SetFontObject(fontRow)
    r.time:SetPoint("RIGHT")
    r.time:SetJustifyH("RIGHT")

    r.text = r:CreateFontString(nil, "OVERLAY")
    r.text:SetFontObject(fontRow)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.text:SetPoint("RIGHT", r.time, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)

    r:SetScript("OnClick", function(self)
        if self.id and IsControlKeyDown() then
            DB.settings.hidden[self.id] = true
            Print("Hidden: " .. self.label .. "  (/pctf unhide to restore)")
            ns.Refresh()
        end
    end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.label or "")
        if self.expires then
            GameTooltip:AddLine("Ready at: " .. date("%a %b %d, %H:%M", self.expires), 1, 1, 1)
        end
        GameTooltip:AddLine("Ctrl + right-click: hide", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = r
    return r
end

local function FormatTime(sec)
    if sec <= 0 then return "|cff40ff40Ready|r" end
    local d = floor(sec / 86400)
    local h = floor(sec % 86400 / 3600)
    local m = floor(sec % 3600 / 60)
    local s = floor(sec % 60)
    if d > 0 then return format("%dd %02dh %02dm", d, h, m) end
    if h > 0 then return format("%dh %02dm", h, m) end
    return format("%dm %02ds", m, s)
end

local function ColoredName(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    return name
end

-- Keys of all enabled tracked cooldowns
local function ActiveKeys()
    local active = {}
    for _, e in ipairs(DB.tracked) do
        if e.enabled ~= false then active[e.key] = true end
    end
    return active
end

-- True if at least one enabled, non-hidden cooldown of any character is ready
local function AnyReady()
    local now = GetServerTime()
    local active = ActiveKeys()
    for rName, chars in pairs(DB.realms) do
        for cKey, data in pairs(chars) do
            for key, rec in pairs(data.cds or {}) do
                if active[key] and not DB.settings.hidden[rName .. "|" .. cKey .. "|" .. key]
                   and (rec.expires or 0) - now <= 0 then
                    return true
                end
            end
        end
    end
    return false
end

function ns.Refresh()
    if not DB then return end
    UpdateVisibility()
    if not ui:IsShown() then return end
    local now = GetServerTime()
    local list, realmCount = {}, 0
    local active = ActiveKeys()

    for rName, chars in pairs(DB.realms) do
        if rName ~= "" then realmCount = realmCount + 1 end
        for cKey, data in pairs(chars) do
            local cName = data.name or cKey
            for key, rec in pairs(data.cds or {}) do
                local id = rName .. "|" .. cKey .. "|" .. key
                local remaining = (rec.expires or 0) - now
                if active[key] and not DB.settings.hidden[id] and (not DB.settings.onlyReady or remaining <= 0) then
                    list[#list + 1] = { id = id, realm = rName, char = cName, class = data.class,
                                        rec = rec, remaining = remaining }
                end
            end
        end
    end

    local sortBy = DB.settings.sortBy
    table.sort(list, function(a, b)
        if sortBy == "char" then
            if a.char ~= b.char then return a.char < b.char end
            if a.realm ~= b.realm then return a.realm < b.realm end
        elseif sortBy == "type" then
            local an, bn = a.rec.name or "", b.rec.name or ""
            if an ~= bn then return an < bn end
        end
        if a.remaining ~= b.remaining then return a.remaining < b.remaining end
        return a.id < b.id
    end)

    -- With a fixed height, only as many rows as fit are shown.
    local fixedHeight = DB.settings.height or 0
    local maxRows = #list
    if fixedHeight > 0 then
        maxRows = math.min(#list, max(0, floor((fixedHeight - headerH - 6) / rowH)))
    end

    local showRealm = DB.settings.showRealm or realmCount > 1
    for i = 1, maxRows do
        local e = list[i]
        local r = GetRow(i)
        local who = ColoredName(e.char, e.class)
        if showRealm and e.realm ~= "" then who = who .. " |cff888888(" .. e.realm .. ")|r" end
        r.id, r.expires = e.id, e.rec.expires
        r.label = e.char .. ": " .. (e.rec.name or "?")
        r.icon:SetTexture(e.rec.icon or 134400)
        r.text:SetText(who .. ": " .. (e.rec.name or "?"))
        r.time:SetText(FormatTime(e.remaining))
        r:Show()
    end
    for i = maxRows + 1, #rows do rows[i]:Hide() end

    empty:SetShown(#list == 0)
    if fixedHeight > 0 then
        ui:SetHeight(fixedHeight)
    else
        ui:SetHeight(headerH + 6 + max(1, #list) * rowH)
    end
end

-- Applies width, text scale, background opacity and border
-- (height is handled in Refresh)
local function ApplyLayout()
    if not DB then return end
    local s = DB.settings
    local scale = s.textScale or 1
    for _, f in ipairs(fonts) do
        f.obj:SetFont(f.path, f.size * scale, f.flags)
    end
    rowH = floor(ROW_H * scale + 0.5)
    headerH = floor(7 + (HEADER_H - 7) * scale + 0.5)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", 8, -headerH - 2)
    for i, r in ipairs(rows) do LayoutRow(r, i) end
    ui:SetWidth(s.width or WIDTH)
    ui:SetBackdropColor(0, 0, 0, s.bgAlpha or 0.75)
    ui:SetBackdropBorderColor(0.4, 0.4, 0.4, s.showBorder ~= false and 1 or 0)
end

local ticker
ui:SetScript("OnShow", function()
    ns.Refresh()
    ticker = ticker or C_Timer.NewTicker(1, ns.Refresh)
end)
ui:SetScript("OnHide", function()
    if ticker then ticker:Cancel() ticker = nil end
end)

-- The window is visible when it is switched on and
--  * if "rested areas only" is enabled, the player is in a rested area (inn, city)
--  * if "hide when nothing is ready" is enabled, at least one cooldown is ready.
-- Returns the reason when the window is switched on but hidden.
local function HiddenReason()
    local s = DB.settings
    if s.restedOnly and not IsResting() then return "not in a rested area" end
    if s.hideWhenNoneReady and not AnyReady() then return "no cooldown is ready" end
end

function UpdateVisibility()
    if not DB then return end
    ui:SetShown(DB.settings.shown and not HiddenReason())
end

-- Cooldowns can become ready while the window is hidden, so check regularly.
C_Timer.NewTicker(5, function()
    if DB and DB.settings.hideWhenNoneReady then UpdateVisibility() end
end)

----------------------------------------------------------------------
-- Initialization & events
----------------------------------------------------------------------

-- Renames the prefix of hidden-entry ids ("Realm|Char|"). Collected first because
-- adding keys to a table while iterating over it is not allowed.
local function MoveHidden(oldPrefix, newPrefix)
    local hidden, ids = DB.settings.hidden, {}
    for id in pairs(hidden) do
        if id:sub(1, #oldPrefix) == oldPrefix then ids[#ids + 1] = id end
    end
    for _, id in ipairs(ids) do
        hidden[id] = nil
        hidden[newPrefix .. id:sub(#oldPrefix + 1)] = true
    end
end

-- Finds the named realm a character key belongs to, or nil if that is not clear:
-- the realm that already contains this GUID, else the only realm with characters
-- of the same server ("Player-<serverID>-..."). Old name keys contain no server,
-- so they are only assigned if there is exactly one realm.
local function FindRealm(cKey)
    local server = cKey:match("^Player%-%d+%-")
    local found, ambiguous
    for rName, chars in pairs(DB.realms) do
        if rName ~= "" then
            if server and chars[cKey] then return rName end
            local match = not server
            if server then
                for other in pairs(chars) do
                    if other:sub(1, #server) == server then match = true break end
                end
            end
            if match then
                if found then ambiguous = true end
                found = rName
            end
        end
    end
    if not ambiguous then return found end
end

-- GetRealmName() sometimes returns "" on WoW Forever. Moves characters stored
-- under "" to their real realm. Unclear ones are kept until the realm is known.
local function MergeUnnamedRealm()
    local unnamed = DB.realms[""]
    if not unnamed then return end
    for cKey, data in pairs(unnamed) do
        local rName = FindRealm(cKey)
        if rName then
            local target = DB.realms[rName][cKey]
            if target then
                target.name = target.name or data.name
                target.class = target.class or data.class
                target.cds = target.cds or {}
                for key, rec in pairs(data.cds or {}) do
                    local cur = target.cds[key]
                    -- The later expiry is the more recent record
                    if not cur or (rec.expires or 0) > (cur.expires or 0) then
                        target.cds[key] = rec
                    end
                end
            else
                DB.realms[rName][cKey] = data
            end
            unnamed[cKey] = nil
            MoveHidden("|" .. cKey .. "|", rName .. "|" .. cKey .. "|")
        end
    end
    if not next(unnamed) then DB.realms[""] = nil end
end

local function InitDB()
    ProfessionCooldownTrackerForeverDB = ProfessionCooldownTrackerForeverDB or {}
    DB = ProfessionCooldownTrackerForeverDB
    DB.realms = DB.realms or {}
    if not DB.tracked then DB.tracked = CopyTable(ns.DEFAULT_TRACKED) end
    -- Migrate German default labels from v1.0/1.1
    local oldLabels = { Transmutation = "Transmute", Salzstreuer = "Salt Shaker" }
    for _, e in ipairs(DB.tracked) do
        if e.label and oldLabels[e.label] then e.label = oldLabels[e.label] end
    end
    for _, chars in pairs(DB.realms) do
        for _, data in pairs(chars) do
            for _, rec in pairs(data.cds or {}) do
                if rec.name and oldLabels[rec.name] then rec.name = oldLabels[rec.name] end
            end
        end
    end
    ns.db = DB
    DB.settings = DB.settings or {}
    for k, v in pairs(DEFAULTS) do
        if DB.settings[k] == nil then
            DB.settings[k] = type(v) == "table" and {} or v
        end
    end

    realm = GetRealmName() or ""
    if realm == "" then
        local guid = UnitGUID("player")
        realm = guid and FindRealm(guid) or ""
    end
    -- Characters are keyed by GUID: on WoW Forever several characters can share
    -- the same (first) name, which used to make them overwrite each other.
    -- On WoW Forever UnitName returns first name and surname as two values.
    local firstName, surname = UnitName("player")
    local charName = firstName
    if type(surname) == "string" and surname ~= "" and surname ~= realm then
        charName = firstName .. " " .. surname
    end
    player = UnitGUID("player") or charName
    ns.charName = charName
    -- Only this character's own entry is created/updated, never the whole table.
    local chars = DB.realms[realm] or {}
    DB.realms[realm] = chars
    if not chars[player] and chars[firstName] and not chars[firstName].name then
        -- Migrate the old entry (pre-1.24, keyed by first name only) to this
        -- character's GUID. Cooldowns that belong to another character with the
        -- same first name are corrected by the rescan (unknown spells are removed).
        chars[player] = chars[firstName]
        chars[firstName] = nil
        MoveHidden(realm .. "|" .. firstName .. "|", realm .. "|" .. player .. "|")
    end
    chars[player] = chars[player] or { cds = {} }
    myData = chars[player]
    myData.cds = myData.cds or {}
    myData.name = charName
    myData.class = select(2, UnitClass("player"))
    -- After the own entry exists, so its GUID helps to identify the realm.
    MergeUnnamedRealm()

    local p = DB.settings.point
    if p then
        ui:ClearAllPoints()
        ui:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    ApplyLayout()
    UpdateVisibility()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("SPELLS_CHANGED")
ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_UPDATE_RESTING")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        InitDB()
        QueueScan(3)
    elseif event == "PLAYER_UPDATE_RESTING" or event == "PLAYER_ENTERING_WORLD" then
        UpdateVisibility()
    elseif event == "SPELLS_CHANGED" then
        spellsReady = true
        QueueScan(1)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingScan then QueueScan(1) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        QueueScan(1.5)
    else
        QueueScan(0.5)
    end
end)

----------------------------------------------------------------------
-- Actions (shared by slash commands and the options menu)
----------------------------------------------------------------------
function ns.SetWindowShown(shown)
    DB.settings.shown = shown
    UpdateVisibility()
    local reason = shown and HiddenReason()
    if reason then
        Print("Window is hidden for now: " .. reason .. ".")
    end
end

function ns.SetHideWhenNoneReady(hide)
    DB.settings.hideWhenNoneReady = hide
    UpdateVisibility()
    Print(hide and "Window is only shown when a cooldown is ready." or "Window is shown even when no cooldown is ready.")
end

function ns.SetRestedOnly(restedOnly)
    DB.settings.restedOnly = restedOnly
    UpdateVisibility()
    Print(restedOnly and "Window is only shown in rested areas." or "Window is shown everywhere.")
end

function ns.SetLocked(locked)
    DB.settings.locked = locked
    Print("Window " .. (locked and "locked." or "unlocked."))
end

function ns.SetOnlyReady(onlyReady)
    DB.settings.onlyReady = onlyReady
    Print(onlyReady and "Showing ready cooldowns only." or "Showing all cooldowns.")
    ns.Refresh()
end

function ns.SetShowRealm(showRealm)
    DB.settings.showRealm = showRealm
    Print("Realm names " .. (showRealm and "on." or "off (except with multiple realms)."))
    ns.Refresh()
end

function ns.SetSortBy(sortBy)
    for _, m in ipairs(ns.SORT_MODES) do
        if m.key == sortBy then
            DB.settings.sortBy = sortBy
            Print("Sorting by " .. m.label:lower() .. ".")
            ns.Refresh()
            return true
        end
    end
    return false
end

function ns.SetShowBorder(show)
    DB.settings.showBorder = show
    ApplyLayout()
    Print("Window border " .. (show and "shown." or "hidden."))
end

-- Silent setters (used by the sliders, which fire continuously while dragging)
function ns.SetBgAlpha(alpha)
    DB.settings.bgAlpha = math.min(1, max(0, alpha))
    ApplyLayout()
end

function ns.SetWidth(width)
    local l = ns.LIMITS.width
    DB.settings.width = math.min(l.max, max(l.min, floor(width + 0.5)))
    ApplyLayout()
end

-- 0 (or anything at/below the minimum) = automatic height
function ns.SetHeight(height)
    local l = ns.LIMITS.height
    height = floor(height + 0.5)
    DB.settings.height = height <= l.min and 0 or math.min(l.max, height)
    ns.Refresh()
end

function ns.SetTextScale(scale)
    local l = ns.LIMITS.textScale
    scale = floor(scale * 20 + 0.5) / 20  -- steps of 5%
    DB.settings.textScale = math.min(l.max, max(l.min, scale))
    ApplyLayout()
    ns.Refresh()
end

function ns.UnhideAll()
    wipe(DB.settings.hidden)
    Print("All hidden entries are visible again.")
    ns.Refresh()
end

function ns.Rescan()
    Scan()
    Print("Cooldowns rescanned.")
    ns.Refresh()
end

function ns.ResetCharacter()
    wipe(myData.cds)
    Scan()
    Print("Data for this character has been reset.")
    ns.Refresh()
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_PCDTFOREVER1 = "/pctf"
SlashCmdList.PCDTFOREVER = function(msg)
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    local s = DB.settings

    if cmd == "config" or cmd == "options" then
        ns.OpenConfig()
    elseif cmd == "" then
        ns.SetWindowShown(not s.shown)
    elseif cmd == "rested" then
        ns.SetRestedOnly(not s.restedOnly)
    elseif cmd == "whenready" then
        ns.SetHideWhenNoneReady(not s.hideWhenNoneReady)
    elseif cmd == "lock" then
        ns.SetLocked(not s.locked)
    elseif cmd == "ready" then
        ns.SetOnlyReady(not s.onlyReady)
    elseif cmd == "realm" then
        ns.SetShowRealm(not s.showRealm)
    elseif cmd == "border" then
        ns.SetShowBorder(s.showBorder == false)
    elseif cmd == "sort" then
        if not ns.SetSortBy(arg:lower()) then
            Print("Usage: /pctf sort time | char | type")
        end
    elseif cmd == "scale" then
        local pct = tonumber(arg)
        if pct then
            ns.SetTextScale(pct / 100)
            Print(format("Text scale set to %d%%.", floor(DB.settings.textScale * 100 + 0.5)))
        else
            Print("Usage: /pctf scale 70-200  (percent)")
        end
    elseif cmd == "unhide" then
        ns.UnhideAll()
    elseif cmd == "scan" then
        ns.Rescan()
    elseif cmd == "reset" then
        ns.ResetCharacter()
    elseif cmd == "del" and arg ~= "" then
        -- Names can contain spaces ("Jens Bubble"), so the optional realm is only
        -- split off when the argument ends with the name of a known realm.
        local name, r = arg, realm
        for rName in pairs(DB.realms) do
            local suffix = " " .. rName:lower()
            if #arg > #suffix and arg:lower():sub(-#suffix) == suffix
               and #rName > (r == realm and 0 or #r) then
                name, r = strtrim(arg:sub(1, #arg - #suffix)), rName
            end
        end
        local matches = {}
        for cKey, data in pairs(DB.realms[r] or {}) do
            if (data.name or cKey):lower() == name:lower() and data ~= myData then
                matches[#matches + 1] = cKey
            end
        end
        if #matches == 0 then
            Print("Character " .. name .. " (" .. r .. ") not found (the logged-in character can only be reset with /pctf reset).")
        else
            for _, cKey in ipairs(matches) do DB.realms[r][cKey] = nil end
            Print(format("Character %s (%s) removed%s.", name, r,
                #matches > 1 and format(" (%d characters with this name)", #matches) or ""))
        end
    else
        Print("Commands (/pctf):")
        print("  /pctf            toggle window")
        print("  /pctf config     configure tracked cooldowns")
        print("  /pctf lock       lock/unlock window")
        print("  /pctf ready      show ready cooldowns only")
        print("  /pctf realm      show realm names")
        print("  /pctf border     show/hide window border")
        print("  /pctf rested     show window in rested areas only")
        print("  /pctf whenready  show window only when a cooldown is ready")
        print("  /pctf sort time|char|type   sort order")
        print("  /pctf scale 70-200   text size in percent")
        print("  /pctf unhide     show hidden entries")
        print("  /pctf scan       rescan cooldowns now")
        print("  /pctf reset      delete data for this character")
        print("  /pctf del Name [Realm]   remove a character")
    end
    ns.Refresh()
end
