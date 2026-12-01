-------------------------------------------------------------------------------
-- Forever Reminder - Kern
-- Copyright (C) 2026 citizen-17. Lizenz: GPL-3.0-or-later (siehe LICENSE).
--
-- Effizienz: kein OnUpdate, kein Polling. Geprüft wird nur bei relevanten
-- Events, gebündelt (0,1 s) und nur außerhalb des Kampfes. Im Kampf sind
-- Buffs auf dem Midnight-Client ohnehin "secret" und Schmuck lässt sich
-- nicht wechseln. Buff-Einstufungen werden pro SpellID zwischengespeichert,
-- Ablaufwarnungen laufen über einen einzigen C_Timer.
-------------------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L                                          -- Texte: Deutsch im Code, sonst Englisch (Locale.lua)
local RULES, ZONES = ns.RULES, ns.ZONES

local PREFIX         = "|cff33ff99Forever Reminder|r: "
local ROW_H          = 30
local NUM_BAGS       = NUM_BAG_SLOTS or 4
-- Forever hat (wie Retail, siehe Syndicator) zusätzlich die Reagenzientasche (Tasche 5):
-- zum Zählen und Suchen mit durchsehen, zum Ablegen von Ausrüstung aber nicht benutzen
local SCAN_BAGS      = math.max(NUM_BAGS, (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 0)
local HUGE           = math.huge
local WELL_FED_SPELL = 19705      -- "Satt" (Basis-Zauber, liefert den lokalisierten Namen)
local QUESTION_ICON  = 134400

-- API ------------------------------------------------------------------------
-- WoW-Funktionen (GetTime, format, floor, wipe ...) werden direkt global benutzt:
-- Lua 5.1 erlaubt nur 200 lokale Variablen pro Datei. Lokal bleiben nur
-- Wrapper mit Fallback.
local GetItemInfo        = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetSpellName       = (C_Spell and C_Spell.GetSpellName) or function(id) return (GetSpellInfo(id)) end
local canaccessvalue     = canaccessvalue or function() return true end

-- Zustand -------------------------------------------------------------------
local db, charDB
local holder, foodBtn
local rows, classRows = {}, {}

-- Klassen-Buffs
local playerClass
local classEntries = {}                                 -- Einträge der eigenen Klasse
local watchNames, auraExp, auraDur, auraOwn = {}, {}, {}, {}   -- beobachtete Buffnamen -> Ablauf / Dauer / selbst gewirkt
local weaponCastNames = {}                              -- Zaubername -> Eintrag (Schamanen-Waffenbuffs)
local bookByName = {}                                   -- Zaubername -> SpellID des gelernten Rangs (Zauberbuch)
local knownDirty = true                                 -- Zauberbuch neu einlesen (SPELLS_CHANGED)

-- Berufe: Sammel-Verfolgung
local trackingEntries = ns.TRACKING or {}
local trackBySpell, trackIndex = {}, {}                 -- SpellID -> Eintrag / Index in der Verfolgungsliste
local trackAny, trackOK, trackDirty = false, false, true

-- Berufe: Werkzeug
local toolEntries = ns.TOOLS or {}
local toolSet, toolCount = {}, {}                       -- alle Werkzeug-Items / Anzahl in den Taschen
local profRank, profDirty = {}, true                    -- Skill-Linie -> Rang (gelernte Berufe)

-- Erfahrung: Schlafsack & Lagerzelt
local XP_EXTRAS = ns.XP_EXTRAS or {}
local xpItemSet, xpItemCount = {}, {}                   -- Schlafsack/Zelt in den Taschen
local NOT_FOOD = {}                                     -- XP-Buffs, die nie als XP-Food zählen
for _, x in pairs(XP_EXTRAS) do
    if x.item then xpItemSet[x.item] = true end
    if x.buff then NOT_FOOD[x.buff] = true end
    if x.aura then NOT_FOOD[x.aura] = true end
end
if ns.AWARENESS then                                    -- Magische Aufmerksamkeit (Rufquest): Gegenstand zählen
    for _, id in ipairs(ns.AWARENESS.items) do xpItemSet[id] = true end
end
local IsSpellUsable = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
local SLOT_TEXT = { [0] = L["Haupthand"], [1] = L["Nebenhand"] }

local special, watchedSlots, equipCache = {}, {}, {}   -- Regel-Items / Regel-Plätze / letzter Stand
local zone, zoneInfo = {}, {}
local S = { zone = zone }

local bagCount, xpFoodCount, xpFoodCache = {}, {}, {}
local stoneSet, stoneCount = {}, {}                     -- Waffensteine: IDs / Anzahl in den Taschen
local reagentSet, reagentCount = {}, {}                 -- Klassen-Reagenzien: IDs / Anzahl in den Taschen
local lastResting                                       -- Ruhegebiet beim letzten Durchlauf (Mittelklick-Pause)
local bagsDirty, aurasDirty = true, true

local food = { has = false, expires = 0, duration = 0, eating = false, readable = false }
local auraClass = {}                                    -- spellID -> Einstufung (Cache)
local textRetries = 0

local snoozed, condSince = {}, {}
local swimWatch = false                                -- Schwimm-Regel an und Item vorhanden
local list, pool, active, nowActive = {}, {}, {}, {}
local lastSound, testUntil = 0, 0
local waitItemInfo = false

-- Forevers Ess-/Trinkzauber "Nutritious Food" / "Nutritious Drink" (Build 1.60.1).
-- Wer sie isst, bekommt "Satt" mit +5 % Erfahrung durch getötete Gegner.
local NUTRITIOUS = {}
local function AddRange(a, b) for i = a, b do NUTRITIOUS[i] = true end end
AddRange(1248377, 1248384); AddRange(1248386, 1248401); NUTRITIOUS[1248687] = true
AddRange(1249500, 1249516); NUTRITIOUS[1249522] = true
NUTRITIOUS[1294006] = true; NUTRITIOUS[1319311] = true
NUTRITIOUS[1249906] = true; AddRange(1249914, 1249925)

local nutritiousNames, eatingNames = {}, {}
-- In Forever gibt Buff-Food ("Nutritious Food") immer "Satt" mit +5 % Kill-XP (30 Min.)
local wellFedNames = { ["Satt"] = true, ["Well Fed"] = true }

-- Schlüsselwörter für "Erfahrung" im Buff-Text (alle Client-Sprachen)
local XP_WORDS = { "experience", "erfahrung", "expérience", "experiencia", "esperienza",
                   "experiência", "опыт", "Опыт", "经验", "經驗", "경험치" }

local DEFAULTS = {
    point = { "TOP", "TOP", 0, -170 },
    scale = 1,
    sound = true,
    chat = false,
    food = true,
    sleepingBag = true,
    campTent = true,
    awareness = true,                       -- Magische Aufmerksamkeit in Dungeons und Raids (Rufquest)
    classBuffs = true,
    tracking = true,
    tools = true,
    hideResting = true,
    lowPower = true,                        -- Schlachtruf ohne Wut als grauer Hinweis
    stones = true,                          -- Waffenstein vom Schmied
    reagents = true,                        -- Klassen-Reagenzien
    reagentMin = {},                        -- eigene Schwelle je Reagenz (sonst min aus Rules.lua)
    reagentEconomy = false,                 -- Legacy-Talent von Hand gesetzt (sonst automatisch erkannt)
    plaguelands = true,
    trinketSlot = 14,
    carrotDelay = 15,                       -- Sekunden ab-/aufgesessen, bevor die Karotte erinnert
    swimDelay = 1,                          -- Sekunden im Wasser, bevor der Schwimm-Umhang erinnert
    carrotBG = true,                        -- Karotte auch im Schlachtfeld anlegen
    carrotDelayBG = 3,                      -- Karotten-Wartezeit im Schlachtfeld (dort wird nach dem Absteigen gekämpft)
    maxLevel = 60,
    warnSeconds = 60,
    snoozeMinutes = 10,
    rules = {},
    xpOverride = {},
}

local EQUIP_LOC = {
    [2] = "INVTYPE_NECK", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER",
    [13] = "INVTYPE_TRINKET", [14] = "INVTYPE_TRINKET", [15] = "INVTYPE_CLOAK",
}

-------------------------------------------------------------------------------
-- Hilfsfunktionen
-------------------------------------------------------------------------------
local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

local function YN(v) return v and L["ja"] or L["nein"] end

local function OnOff(label, v)
    Print(format("%s: %s", label, v and L["|cff00ff00an|r"] or L["|cffff4040aus|r"]))
end

local function ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not name then
        waitItemInfo = true
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return (ns.NAMES and ns.NAMES[id]) or ("Item " .. id)
    end
    local q = C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then
        return format("|cff%02x%02x%02x%s|r", floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5), name)
    end
    return name
end

local function ItemIcon(id)
    return (C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or QUESTION_ICON
end

local function FoodIcon()
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(WELL_FED_SPELL)) or QUESTION_ICON
end

local function FormatDur(sec)
    if not sec or sec <= 0 then return L["dauerhaft"] end
    sec = floor(sec + 0.5)
    return format("%d:%02d", floor(sec / 60), sec % 60)
end

-------------------------------------------------------------------------------
-- Planung: gebündelte Auswertung + ein einziger Wecker
-------------------------------------------------------------------------------
local Evaluate
local updatePending = false

local function RequestUpdate()
    if updatePending then return end
    updatePending = true
    C_Timer.After(0.1, function() Evaluate() end)
end

local wakeTimer, wakeAt
local function ScheduleAt(t)
    if wakeTimer and wakeAt <= t then return end   -- früherer Wecker läuft schon
    if wakeTimer then wakeTimer:Cancel() end
    wakeAt = t
    wakeTimer = C_Timer.NewTimer(math.max(0.05, t - GetTime()), function()
        wakeTimer, wakeAt = nil, nil
        RequestUpdate()
    end)
end

local function Snooze(key)
    local t = GetTime() + db.snoozeMinutes * 60
    snoozed[key] = t
    Print(format(L["Erinnerung für %d Min. ausgeblendet."], db.snoozeMinutes))
    ScheduleAt(t + 0.1)
    RequestUpdate()
end

-- Eigene Einstellungen für diesen Charakter an/aus. Gilt nach dem Neuladen (db steckt
-- überall fest); beim Ausschalten wird die Charakter-Kopie verworfen.
local function SetOwnSettings(on)
    charDB.ownSettings = on and true or nil
    if not on then charDB.settings = nil end
    StaticPopupDialogs.FOREVERREMINDER_RELOAD = StaticPopupDialogs.FOREVERREMINDER_RELOAD or {
        text = L["Forever Reminder: Die Umstellung gilt nach dem Neuladen des Interfaces. Jetzt neu laden?"],
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function() ReloadUI() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("FOREVERREMINDER_RELOAD")
end

-- Ausgeblendet? Rechtsklick-Pause noch nicht abgelaufen oder per Mittelklick in dieser
-- Instanz weg (Schlachtfeld, Dungeon, Raid; wann das endet, regelt Evaluate).
local function Snoozed(key, now)
    local h = charDB.instSnooze
    if h.keys[key] and S.instMap ~= nil and S.instMap == h.map then return true end
    local t = snoozed[key]
    if not t then return false end
    if t > now then return true end
    snoozed[key] = nil
    return false
end

-- Mittelklick: Reagenzien weg, bis du wieder ein Ruhegebiet (Stadt, Gasthaus) betrittst.
-- In Schlachtfeld, Dungeon und Raid ist sonst jede Erinnerung weg, bis du die Instanz
-- verlässt; im Dungeon/Raid zählt ein kurzer Ausflug (Geisterlauf) nicht. Übersteht /reload.
local function MiddleSnooze(e)
    local h = charDB.instSnooze
    if e.city then
        charDB.citySnooze[e.city] = true
        Print(L["Ausgeblendet, bis du wieder in einer Stadt bist."])
    elseif S.instMap ~= nil and e.snooze then
        if h.map ~= S.instMap then wipe(h.keys) end
        h.keys[e.snooze], h.map, h.bg, h.out = true, S.instMap, S.bg or nil, nil
        Print(S.bg and L["Ausgeblendet bis zum Ende des Schlachtfelds."] or L["Ausgeblendet, bis du die Instanz verlässt."])
    else
        return
    end
    RequestUpdate()
end

-------------------------------------------------------------------------------
-- Datenbank & Regeln
-------------------------------------------------------------------------------
local function InitDB()
    if type(ForeverReminderDB) ~= "table" then ForeverReminderDB = {} end
    if type(ForeverReminderCharDB) ~= "table" then ForeverReminderCharDB = {} end
    charDB = ForeverReminderCharDB
    local function Copy(src)
        local t = {}
        for k, v in pairs(src) do t[k] = (type(v) == "table") and Copy(v) or v end
        return t
    end
    -- Einstellungen: für alle Charaktere (Account) oder nur diesen. Beim ersten Laden
    -- mit eigenen Einstellungen übernimmt der Charakter die Account-Einstellungen.
    if charDB.ownSettings then
        if type(charDB.settings) ~= "table" then charDB.settings = Copy(ForeverReminderDB) end
        db = charDB.settings
    else
        db = ForeverReminderDB
    end
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = (type(v) == "table") and Copy(v) or v end
    end
    charDB.prev = charDB.prev or {}
    charDB.lastCast = charDB.lastCast or {}
    charDB.citySnooze = charDB.citySnooze or {}         -- per Mittelklick weg bis zur nächsten Stadt
    -- per Mittelklick weg bis zum Ende der Instanz: keys, map = Instanz-ID, bg = Schlachtfeld,
    -- out = seit wann draußen (Weltzeit)
    local h = charDB.instSnooze
    if type(h) ~= "table" or type(h.keys) ~= "table" then charDB.instSnooze = { keys = {} } end
    charDB.bgSnooze = nil                               -- Vorgänger, galt nur im Schlachtfeld
    if ns.Consumables then ns.Consumables.Init(db, charDB, RequestUpdate) end
end

local function InitRules()
    for _, r in ipairs(RULES) do
        r.itemSet = {}
        for _, id in ipairs(r.items) do
            r.itemSet[id] = true
            -- "keep": außerhalb der Regel ein normales Item (nicht bevorzugt ersetzen, wieder anlegen)
            if r.keep then special[id] = special[id] or "keep" else special[id] = true end
        end
        for _, slot in ipairs(r.slots) do watchedSlots[slot] = true end
        r.group = table.concat(r.slots, ",")
        r.equipLoc = EQUIP_LOC[r.slots[1]]
    end
    -- "follows": das Zurücktauschen ist an/aus wie das Anlegen (ein Haken für beides)
    for _, r in ipairs(RULES) do
        if r.follows then
            for _, o in ipairs(RULES) do
                if o.key == r.follows then r.followsRule = o end
            end
        end
    end
    -- Merker für Gegenstände, zu denen es keine Regel mehr gibt, aufräumen
    for item in pairs(charDB.prev) do
        if not special[item] then charDB.prev[item] = nil end
    end
end

local function BuildNames()
    local function Add(set, id, ...)
        local n = GetSpellName(id)
        if n then set[n] = true end
        for i = 1, select("#", ...) do set[(select(i, ...))] = true end
    end
    Add(nutritiousNames, 1248377, "Nutritious Food")
    Add(nutritiousNames, 1249906, "Nutritious Drink")
    for n in pairs(nutritiousNames) do eatingNames[n] = true end
    Add(eatingNames, 433, "Food", "Essen")
    Add(eatingNames, 430, "Drink", "Trinken")
    local wf = GetSpellName(WELL_FED_SPELL)          -- Clientsprache
    if wf then wellFedNames[wf] = true end
    local tent = XP_EXTRAS.campTent                  -- "Verbesserter Ruhebonus" auch am Namen erkennen
    if tent and tent.aura then
        local n = GetSpellName(tent.aura)
        if n then watchNames[n] = true end
        for _, name in ipairs(tent.names or {}) do watchNames[name] = true end
    end
    local aw = ns.AWARENESS                          -- Magische Aufmerksamkeit auch am Namen erkennen
    local awName = aw and GetSpellName(aw.buff)
    if awName then watchNames[awName] = true end
end

-- Klassen-Buffs: Namen lokalisieren, bekannte Zauber ermitteln --------------
local function IsKnown(id)
    if not id then return false end
    local fns = { IsPlayerSpell, C_SpellBook and C_SpellBook.IsSpellKnown, IsSpellKnown }
    for i = 1, 3 do
        local fn = fns[i]
        if fn then
            local ok, known = pcall(fn, id)
            if ok and known == true then return true end
        end
    end
    return false
end

local function InitClass()
    playerClass = select(2, UnitClass("player"))
    local data = ns.CLASS_BUFFS and ns.CLASS_BUFFS[playerClass]
    ns.CLASS_BUFFS = nil            -- nur die eigene Klasse wird gebraucht: Rest freigeben
    if not data then return end
    for _, c in ipairs(data) do
        c.castNames, c.nameToID, c.acceptSet, c.known, c.knownID = {}, {}, {}, {}, {}
        for _, id in ipairs(c.spells or {}) do
            local n = GetSpellName(id)
            if n then
                c.castNames[#c.castNames + 1] = n
                c.nameToID[n] = id
                c.acceptSet[n] = true
                watchNames[n] = true
                if c.weapon then weaponCastNames[n] = c end
            end
        end
        for _, id in ipairs(c.accept or {}) do
            local n = GetSpellName(id)
            if n then
                c.acceptSet[n] = true
                watchNames[n] = true
            end
        end
        if c.cancel then c.cancelName = GetSpellName(c.cancel) end
        classEntries[#classEntries + 1] = c
    end
end

-- Zauberbuch einlesen: Name -> SpellID des gelernten Rangs. Forever ersetzt
-- niedrige Ränge (Zauberbuch zeigt z. B. "Schlachtruf Rang 6"), deshalb wird
-- über den Namen gesucht und nicht über die ID von Rang 1.
local function ScanSpellBook()
    wipe(bookByName)
    local book = C_SpellBook
    if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local spellType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
        local ok, lines = pcall(book.GetNumSpellBookSkillLines)
        if ok and type(lines) == "number" then
            for i = 1, lines do
                local okL, line = pcall(book.GetSpellBookSkillLineInfo, i)
                if okL and type(line) == "table" and line.numSpellBookItems then
                    local offset = line.itemIndexOffset or 0
                    for slot = offset + 1, offset + line.numSpellBookItems do
                        local okI, info = pcall(book.GetSpellBookItemInfo, slot, bank)
                        -- itemType 1 = gelernt (2 wäre ein "zukünftiger" Zauber)
                        if okI and type(info) == "table" and info.itemType == spellType and info.spellID then
                            local n = info.name or GetSpellName(info.spellID)
                            if n then bookByName[n] = info.spellID end
                        end
                    end
                end
            end
            return
        end
    end
    -- ältere Zauberbuch-API (Classic-Form)
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for slot = (offset or 0) + 1, (offset or 0) + (num or 0) do
                local kind, id = GetSpellBookItemInfo(slot, "spell")
                if kind == "SPELL" and id then
                    local n = GetSpellName(id)
                    if n then bookByName[n] = id end
                end
            end
        end
    end
end

-- SpellID des gelernten Rangs oder nil
local function KnownSpellID(name, rank1)
    local id = name and bookByName[name]
    if id then return id end
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID and IsKnown(info.spellID) then return info.spellID end
    end
    if IsKnown(rank1) then return rank1 end
end

local function RefreshKnown()
    ScanSpellBook()
    for _, c in ipairs(classEntries) do
        wipe(c.known)
        wipe(c.knownID)
        for _, n in ipairs(c.castNames) do
            local id = KnownSpellID(n, c.nameToID[n])
            if id then
                c.known[#c.known + 1] = n
                c.knownID[n] = id
            end
        end
        local reqOK = true
        if c.requires then reqOK = KnownSpellID(GetSpellName(c.requires), c.requires) ~= nil end
        c.available = ((not c.spells) or #c.known > 0) and reqOK
    end
    knownDirty = false
end

-- was ein Klick zaubert: zuletzt benutzter Zauber der Gruppe, sonst erster bekannter
local function CastChoice(c)
    local last = charDB.lastCast[c.key]
    if last then
        for _, n in ipairs(c.known) do
            if n == last then return n end
        end
    end
    return c.known[1]
end

local function InitTracking()
    for _, t in ipairs(trackingEntries) do
        t.name = GetSpellName(t.spell)
        t.icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(t.spell)
        trackBySpell[t.spell] = t
    end
end

local function InitTools()
    for _, t in ipairs(toolEntries) do
        t.itemSet = {}
        for _, id in ipairs(t.items) do
            t.itemSet[id] = true
            toolSet[id] = true
        end
    end
end

-- gelernte Berufe: GetProfessions (wie ItemTree_Professions auf Forever),
-- sonst C_SkillInfo (wie GatherLite)
local function ScanProfessions()
    wipe(profRank)
    if GetProfessions and GetProfessionInfo then
        local ok, p1, p2, p3, p4, p5, p6 = pcall(GetProfessions)
        if ok then
            local list = { p1, p2, p3, p4, p5, p6 }
            for i = 1, 6 do
                local index = list[i]
                if index then
                    local okI, _, _, rank, _, _, _, line = pcall(GetProfessionInfo, index)
                    if okI and line and (rank or 0) > 0 then profRank[line] = rank end
                end
            end
        end
    end
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        for _, t in ipairs(toolEntries) do
            if not profRank[t.skill] then
                local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, t.skill)
                if ok and type(info) == "table" and (info.rank or 0) > 0 then profRank[t.skill] = info.rank end
            end
        end
    end
    for _, t in ipairs(toolEntries) do t.available = profRank[t.skill] ~= nil end
    profDirty = false
end

local function RuleOn(r)
    if r.followsRule then r = r.followsRule end             -- Zurücktauschen folgt dem Anlegen
    local v = db.rules[r.key]
    if v == nil then return r.default ~= false end
    return v
end

local function CondTrue(r, s)
    if not RuleOn(r) then return false end
    local ok, res = pcall(r.when, s)
    return ok and res and true or false
end

-------------------------------------------------------------------------------
-- Zone & Spielerzustand
-------------------------------------------------------------------------------
local function UpdateZone()
    local iname, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local ztext = GetRealZoneText and GetRealZoneText()
    zoneInfo.name, zoneInfo.instance, zoneInfo.instanceID, zoneInfo.mapID = ztext, iname, instanceID, mapID
    for key, z in pairs(ZONES) do
        zone[key] = (instanceID and z.instanceIDs and z.instanceIDs[instanceID])
            or (mapID and z.uiMapIDs and z.uiMapIDs[mapID])
            or (z.names and ((ztext and z.names[ztext]) or (iname and z.names[iname])))
            or false
    end
end

local function BuildState()
    S.mounted  = IsMounted() and true or false
    S.taxi     = UnitOnTaxi("player") and true or false
    S.dead     = UnitIsDeadOrGhost("player") and true or false
    S.resting  = IsResting() and true or false
    local swimming                                      -- nil = unbekannt (vom Spiel versteckt)
    if IsSwimming then
        local sw = IsSwimming()
        if canaccessvalue(sw) then swimming = sw and true or false end
    end
    S.swimming = swimming
    local inInstance, instanceType = IsInInstance()
    S.instance = inInstance and true or false
    S.bg       = (instanceType == "pvp" or instanceType == "arena")   -- Schlachtfeld / Arena
    S.dungeon  = (instanceType == "party" or instanceType == "raid")  -- Dungeon / Schlachtzug
    S.instMap  = (S.bg or S.dungeon) and (zoneInfo.instanceID or zoneInfo.instance) or nil   -- für den Mittelklick
    S.level    = UnitLevel("player") or 1
    S.undead   = (zone.undeadDungeon or (db.plaguelands and zone.plaguelands)) and true or false
    S.opt      = db
    return S
end

-------------------------------------------------------------------------------
-- Taschen
-------------------------------------------------------------------------------
local function IsXPFoodItem(id)
    local c = xpFoodCache[id]
    if c ~= nil then return c end
    local getSpell = C_Item.GetItemSpell or GetItemSpell
    if not getSpell then return false end
    local spellName, spellID = getSpell(id)
    if not spellName and not spellID then
        -- kein Zauber - oder Itemdaten noch nicht geladen (dann nachladen und erneut prüfen)
        if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
            waitItemInfo = true
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            return false
        end
        xpFoodCache[id] = false
        return false
    end
    c = (spellID and NUTRITIOUS[spellID]) or (spellName and nutritiousNames[spellName]) or false
    xpFoodCache[id] = c and true or false
    return xpFoodCache[id]
end

local function ScanBags()
    wipe(bagCount); wipe(xpFoodCount); wipe(toolCount); wipe(xpItemCount); wipe(stoneCount); wipe(reagentCount)
    for bag = 0, SCAN_BAGS do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id then
                if special[id] then bagCount[id] = (bagCount[id] or 0) + 1 end
                if toolSet[id] then toolCount[id] = (toolCount[id] or 0) + 1 end
                if xpItemSet[id] then xpItemCount[id] = (xpItemCount[id] or 0) + 1 end
                if IsXPFoodItem(id) then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    xpFoodCount[id] = (xpFoodCount[id] or 0) + ((info and info.stackCount) or 1)
                elseif stoneSet[id] then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    stoneCount[id] = (stoneCount[id] or 0) + ((info and info.stackCount) or 1)
                elseif reagentSet[id] then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    reagentCount[id] = (reagentCount[id] or 0) + ((info and info.stackCount) or 1)
                end
            end
        end
    end
    bagsDirty = false
end

local function FindInBags(id)
    for bag = 0, SCAN_BAGS do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            if C_Container.GetContainerItemID(bag, slot) == id then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if not (info and info.isLocked) then return bag, slot end
            end
        end
    end
end

local function BestXPFood(level)
    local best, bestMin, bestIlvl = nil, -1, -1
    for id in pairs(xpFoodCount) do
        local _, _, _, ilvl, minLvl = GetItemInfo(id)
        minLvl, ilvl = minLvl or 0, ilvl or 0
        if minLvl <= level and (minLvl > bestMin or (minLvl == bestMin and ilvl > bestIlvl)) then
            best, bestMin, bestIlvl = id, minLvl, ilvl
        end
    end
    return best, best and xpFoodCount[best] or 0
end

-------------------------------------------------------------------------------
-- Buffs: XP-Food erkennen
-------------------------------------------------------------------------------
local function AurasReadable()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and secret then return false end
    end
    return true
end

local function TextHasXP(t)
    if type(t) ~= "string" or t == "" or not canaccessvalue(t) then return nil end
    local l = string.lower(t)
    for i = 1, #XP_WORDS do
        if string.find(l, XP_WORDS[i], 1, true) then return true end
    end
    return false
end

-- true/false = Text erwähnt (keine) Erfahrung, nil = Text noch nicht geladen.
-- Geprüft werden Buff-Tooltip UND Zauberbeschreibung.
local function AuraMentionsXP(aura)
    local result
    local tip = C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID
    if tip and aura.auraInstanceID then
        local ok, data = pcall(tip, "player", aura.auraInstanceID, "HELPFUL")
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for i, line in ipairs(data.lines) do
                local t = line.leftText
                if TextHasXP(t) then return true end
                -- "Nein" nur, wenn eine echte Beschreibung da war (nicht nur "Noch 30 Minuten")
                if i > 1 and type(t) == "string" and canaccessvalue(t) and #t >= 25 then result = false end
            end
        end
    end
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, d = pcall(C_Spell.GetSpellDescription, aura.spellId)
        if ok then
            local r = TextHasXP(d)
            if r then return true end
            if r == false then result = false end
        end
    end
    if result == nil and C_Spell and C_Spell.RequestLoadSpellData then
        C_Spell.RequestLoadSpellData(aura.spellId)
    end
    return result
end

-- "xp" | "xpOther" (Schlafsack, Lager ...) | "eatingXP" | "eating" | "other" | "pending"
local function Classify(aura, now)
    local id = aura.spellId
    local forced = db.xpOverride[id]
    if forced ~= nil then return forced and "xp" or "other" end
    if NOT_FOOD[id] then return "xpOther" end        -- z. B. Schlafsack-Buff "Well-Rested"
    local c = auraClass[id]
    if c then return c end
    local name = aura.name
    if NUTRITIOUS[id] or nutritiousNames[name] then
        c = "eatingXP"
    elseif eatingNames[name] then
        c = "eating"
    elseif wellFedNames[name] then
        c = "xp"                                        -- "Satt" = XP-Food (Forever)
    else
        local ok, xp = pcall(AuraMentionsXP, aura)
        if not ok then xp = nil end
        local dur = aura.duration or 0
        if xp == nil then
            return "pending"                            -- Text noch nicht geladen: nicht merken
        elseif xp and dur > 0 and dur < 3600 then
            c = "xp"                                    -- Food-/Drink-Buffs laufen 30 Min.
        elseif xp then
            c = "xpOther"                               -- Schlafsack 2 Std., Lager 1 Std.
        else
            c = "other"
        end
    end
    auraClass[id] = c
    return c
end

local function ScanAuras(now)
    -- Geschützt (im Kampf, im Schlachtfeld auch außerhalb): Stand unbekannt. Dann ruhen
    -- die Buff-Erinnerungen, statt aus einem veralteten Stand "fehlt" zu melden.
    if not AurasReadable() then
        food.readable = false
        return false
    end
    local has, exp, dur, eating, pending, hidden = false, 0, 0, false, false, false
    wipe(auraExp); wipe(auraDur); wipe(auraOwn)
    for i = 1, 255 do
        local a = C_UnitAuras.GetBuffDataByIndex("player", i)
        if not a then break end
        local name = a.name
        -- einzelne Buffs verborgen (Name/ID geschützt): der Stand ist unvollständig
        if (name ~= nil and not canaccessvalue(name)) or (a.spellId ~= nil and not canaccessvalue(a.spellId)) then
            hidden = true
        end
        if name and canaccessvalue(name) and watchNames[name] then
            local e, cur = a.expirationTime or 0, auraExp[name]
            if cur == nil or (cur ~= 0 and (e == 0 or e > cur)) then
                auraExp[name], auraDur[name] = e, a.duration or 0
            end
            local src = a.sourceUnit
            if src and canaccessvalue(src) and src == "player" then auraOwn[name] = true end
        end
        if a.spellId and canaccessvalue(a.spellId) then
            local c = Classify(a, now)
            if c == "xp" then
                has = true
                local e = a.expirationTime or 0
                if e == 0 then
                    exp, dur = HUGE, 0
                elseif exp ~= HUGE and e > exp then
                    exp, dur = e, a.duration or 0
                end
            elseif c == "eatingXP" then
                eating = true
            elseif c == "eating" then
                eating = true
            elseif c == "pending" then
                pending = true
            end
        end
    end
    if hidden then
        food.readable = false
        return false
    end
    food.has, food.expires, food.duration, food.eating, food.readable = has, exp, dur, eating, true
    -- zuletzt benutzten Aspekt / Aura / Rüstung merken (für den Klick)
    for _, c in ipairs(classEntries) do
        if not c.weapon and #c.castNames > 1 then
            for _, n in ipairs(c.castNames) do
                if auraExp[n] ~= nil and (not c.own or auraOwn[n])
                    and not (c.noRemember and c.noRemember[c.nameToID[n]]) then
                    charDB.lastCast[c.key] = n
                    break
                end
            end
        end
    end
    return true, pending
end

-------------------------------------------------------------------------------
-- Ausrüstung
-------------------------------------------------------------------------------
local function EquippedFrom(r)
    for _, slot in ipairs(r.slots) do
        local id = GetInventoryItemID("player", slot)
        if id and r.itemSet[id] then return id, slot end
    end
end

local function CanWear(id, level)
    local minLevel = select(5, GetItemInfo(id))
    return not minLevel or minLevel <= level
end

local function FirstOwned(r, level)
    for _, id in ipairs(r.items) do
        if (bagCount[id] or 0) > 0 and CanWear(id, level) then return id end
    end
end

-- merkt sich, was ein Regel-Item verdrängt hat (für das Zurücktauschen)
local function OnEquipmentChanged(slot)
    if not watchedSlots[slot] then return end
    local new, old = GetInventoryItemID("player", slot), equipCache[slot]
    if new == old then return end
    if new and old and special[new] then
        if special[old] ~= true then                      -- normales oder "keep"-Item: dahin zurück
            charDB.prev[new] = old
        elseif charDB.prev[old] then
            charDB.prev[new] = charDB.prev[old]
        end
    end
    equipCache[slot] = new
end

local function IsWanted(id, s)
    for _, r in ipairs(RULES) do
        if r.action == "equip" and r.itemSet[id] and CondTrue(r, s) then return true end
    end
    return false
end

local function IsUnwanted(id, s)
    for _, r in ipairs(RULES) do
        if r.action == "unequip" and r.itemSet[id] and CondTrue(r, s) then return true end
    end
    return false
end

-- Platz für ein anzulegendes Item: leer > muss eh runter > Regel-Item ohne
-- Bedarf > normales Item (bevorzugter Schmuckplatz) > gebrauchtes Regel-Item
local function PickTargetSlot(r, s)
    local best, bestScore
    for _, slot in ipairs(r.slots) do
        local cur = GetInventoryItemID("player", slot)
        local score
        if not cur then
            score = 100
        elseif IsUnwanted(cur, s) then
            score = 90
        elseif IsWanted(cur, s) then                      -- gerade gebraucht (z. B. Insigne im Schlachtfeld)
            score = 0
        elseif special[cur] == true then                  -- Regel-Item ohne Bedarf
            score = 70
        else
            score = 50 + ((slot == db.trinketSlot) and 5 or 0)
        end
        if not bestScore or score > bestScore then best, bestScore = slot, score end
    end
    return best
end

local function BestFromBags(equipLoc, level)
    if not equipLoc then return end
    local best, bestIlvl
    for bag = 0, SCAN_BAGS do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and special[id] ~= true then
                local _, _, _, loc = GetItemInfoInstant(id)
                if loc == equipLoc then
                    local _, _, _, ilvl, minLvl = GetItemInfo(id)
                    ilvl = ilvl or 0
                    if (minLvl or 0) <= level and (not bestIlvl or ilvl > bestIlvl) then
                        best, bestIlvl = id, ilvl
                    end
                end
            end
        end
    end
    return best
end

-- Ersatz beim Ablegen: gerade gebrauchtes Regel-Item > gemerktes Vorgänger-Item
-- > bestes normales Item gleichen Typs aus den Taschen
local function PickReplacement(rule, cur, s)
    for _, r in ipairs(RULES) do
        if r ~= rule and r.action == "equip" and r.group == rule.group and CondTrue(r, s) and not EquippedFrom(r) then
            local id = FirstOwned(r, s.level)
            if id then return id end
        end
    end
    local p = charDB.prev[cur]
    if p and p ~= cur and FindInBags(p) and not IsUnwanted(p, s) and not (special[p] == true and not IsWanted(p, s)) then
        return p
    end
    return BestFromBags(rule.equipLoc, s.level)
end

local function EquipIntoSlot(id, invSlot)
    local bag, slot = FindInBags(id)
    if not bag then return false, format(L["%s liegt nicht (frei) in den Taschen."], ItemName(id)) end
    ClearCursor()
    C_Container.PickupContainerItem(bag, slot)
    if not CursorHasItem() then return false, L["Gegenstand konnte nicht aufgenommen werden."] end
    if EquipCursorItem then EquipCursorItem(invSlot) else PickupInventoryItem(invSlot) end
    if CursorHasItem() then
        ClearCursor()
        return false, L["Anlegen fehlgeschlagen."]
    end
    return true
end

local function UnequipToBag(invSlot)
    for bag = 0, NUM_BAGS do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (not family or family == 0) then
            ClearCursor()
            PickupInventoryItem(invSlot)
            if not CursorHasItem() then return false, L["Gegenstand konnte nicht aufgenommen werden."] end
            if bag == 0 then
                PutItemInBackpack()
            else
                local toInv = (C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID)(bag)
                PutItemInBag(toInv)
            end
            if CursorHasItem() then
                ClearCursor()
                return false, L["Ablegen fehlgeschlagen."]
            end
            return true
        end
    end
    return false, L["Taschen voll und kein Ersatz gefunden."]
end

local function FixGear(e)
    if InCombatLockdown() then return end
    local s = BuildState()
    local r = e.rule
    local ok, err
    if r.action == "equip" then
        ok, err = EquipIntoSlot(e.item, PickTargetSlot(r, s))
    else
        local repl = PickReplacement(r, e.item, s)
        if repl then
            ok, err = EquipIntoSlot(repl, e.slot)
        else
            ok, err = UnequipToBag(e.slot)
        end
    end
    if not ok and err then Print(err) end
    bagsDirty = true
    RequestUpdate()
end

-------------------------------------------------------------------------------
-- Auswertung
-------------------------------------------------------------------------------
local function FoodState(s, now)
    if not db.food or s.level >= db.maxLevel then return end
    if IsXPUserDisabled and IsXPUserDisabled() then return end
    if s.taxi or (db.hideResting and s.resting) then return end
    if not food.readable or food.eating or Snoozed("food", now) then return end
    if food.has then
        if db.warnSeconds > 0 and food.expires ~= HUGE then
            local warnAt = food.expires - db.warnSeconds
            if now >= warnAt then return "warn" end
            ScheduleAt(warnAt)
        end
        return
    end
    return "missing"
end

local function RuleCheck(r, s, now)
    local key = r.key
    if not CondTrue(r, s) then
        condSince[key] = nil
        return
    end
    local since = condSince[key]
    if not since then
        since = now
        condSince[key] = now
    end
    local opt = (s.bg and r.delayOptBG) or r.delayOpt     -- im Schlachtfeld eigene Wartezeit
    local delay = (opt and tonumber(db[opt])) or r.delay
    if delay and delay > 0 and now - since < delay then
        ScheduleAt(since + delay)
        return
    end
    if Snoozed(key, now) then return end
    local eq, slot = EquippedFrom(r)
    if r.action == "unequip" then
        if eq then return eq, slot end
    elseif not eq then
        local id = FirstOwned(r, s.level)
        if id then return id end
    end
end

-- Lohnt sich das Nachsehen beim Laufen? Nur mit eingeschalteter Schwimm-Regel
-- und dem Item am Körper oder in der Tasche.
local function SwimRelevant(s)
    for _, r in ipairs(RULES) do
        if r.swim and RuleOn(r) and (EquippedFrom(r) or FirstOwned(r, s.level)) then return true end
    end
    return false
end

local function NewEntry(i)
    local e = pool[i]
    if e then wipe(e) else e = {}; pool[i] = e end
    list[i] = e
    return e
end

local function SetColor(e, action)
    if action == "equip" then
        e.r, e.g, e.b = 0.4, 1, 0.4
    else
        e.r, e.g, e.b = 1, 0.4, 0.4
    end
end

local function FillFood(e, state, bestFood, bestCount)
    e.kind, e.snooze, e.key, e.item = "food", "food", "food_" .. state, bestFood
    e.icon = bestFood and ItemIcon(bestFood) or FoodIcon()
    if state == "warn" then
        e.text = L["XP-Food läuft gleich ab!"]
        e.r, e.g, e.b = 1, 0.82, 0
        if food.duration > 0 then e.cdStart, e.cdDur = food.expires - food.duration, food.duration end
    else
        e.text = L["Kein XP-Food-Buff!"]
        e.r, e.g, e.b = 1, 0.5, 0.1
    end
    if bestFood then
        e.text = format("%s  %s (%dx)", e.text, ItemName(bestFood), bestCount)
        e.hint = L["Linksklick: jetzt essen"]
    else
        e.text = e.text .. "  " .. L["Nichts Nahrhaftes dabei"]
        e.hint = L["Kein Nutritious Food/Drink in den Taschen."]
    end
end

-------------------------------------------------------------------------------
-- Klassen-Buffs prüfen
-------------------------------------------------------------------------------
-- Klassen-Modul: als do-Block, spart lokale Variablen (Lua-Grenze 200 pro Datei)
local Class = {}
do
local function IsWeapon(itemID)
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(itemID)
    return classID == 2 and subClassID ~= 20            -- Waffe, aber keine Angel
end

-- true/false (+ Restzeit in s) oder nil = unbekannt. slot: 0 Haupthand, 1 Nebenhand
local function WeaponEnchant(slot)
    if C_Item.GetWeaponEnchantInfo then
        local ok, res = pcall(C_Item.GetWeaponEnchantInfo, slot)
        if ok then
            if type(res) ~= "table" then return false end
            if res.hasEnchant ~= nil then res = { res } end
            for _, en in pairs(res) do
                if type(en) == "table" and en.hasEnchant then
                    return true, (tonumber(en.timeLeft) or 0) / 1000
                end
            end
            return false
        end
    end
    if GetWeaponEnchantInfo then                         -- ältere Client-Form
        local hasMH, mhLeft, _, _, hasOH, ohLeft = GetWeaponEnchantInfo()
        if slot == 0 then return hasMH and true or false, (mhLeft or 0) / 1000 end
        return hasOH and true or false, (ohLeft or 0) / 1000
    end
end

local function BuffCheck(c, now)
    local bestName, bestLeft, bestDur
    for n in pairs(c.acceptSet) do
        local e = auraExp[n]
        if e ~= nil and (not c.own or auraOwn[n]) then
            local left = (e == 0) and HUGE or (e - now)
            if not bestLeft or left > bestLeft then
                bestName, bestLeft, bestDur = n, left, auraDur[n] or 0
            end
        end
    end
    if not bestName then return "missing" end
    local w = c.warn or ((bestDur > 300) and db.warnSeconds or 0)
    if w > 0 and bestLeft ~= HUGE then
        if bestLeft <= w then return "warn", bestLeft, bestName end
        ScheduleAt(now + bestLeft - w)
    end
end

local function WeaponCheck(c, now)
    local missing, warnLeft
    for ws = 0, (c.weapon == "both") and 1 or 0 do
        local itemID = GetInventoryItemID("player", 16 + ws)
        if itemID and IsWeapon(itemID) then
            local has, left = WeaponEnchant(ws)
            if has == false then
                missing = missing and (missing .. " + " .. SLOT_TEXT[ws]) or SLOT_TEXT[ws]
            elseif has and left and left > 0 then
                local w = c.warn or db.warnSeconds
                if w > 0 and left <= w then
                    warnLeft = warnLeft and math.min(warnLeft, left) or left
                    ScheduleAt(now + left + 0.5)
                elseif w > 0 then
                    ScheduleAt(now + left - w)
                end
            end
        end
    end
    if missing then return "missing", nil, missing end
    if warnLeft then return "warn", warnLeft end
end

-- zauberbar?, zu wenig Wut/Mana? (gelernter Rang des Zaubers, den ein Klick wirken würde)
local function SpellUsable(c)
    local castName = CastChoice(c)
    local id = castName and c.knownID[castName]
    if not (id and IsSpellUsable) then return false, false end
    local usable, noPower = IsSpellUsable(id)
    return usable and true or false, noPower and true or false
end

-- s = Spielerzustand (für den grauen Hinweis)
local function ClassCheck(c, now, s)
    if c.weapon then return WeaponCheck(c, now) end      -- Waffen-Buffs: auch bei geschützten Buffs lesbar
    if not food.readable then return end                 -- Buffs geschützt (Schlachtfeld): Stand unbekannt
    local state, left, name = BuffCheck(c, now)
    if state and c.usable then
        local usable, noPower = SpellUsable(c)
        if not usable then
            -- zu wenig Wut: nur ein fehlender Buff, als grauer Hinweis (ohne Vorwarnung),
            -- nie in Städten/Gasthäusern. Beritten, Taxi, tot, Essen sperrt schon Class.Blocked.
            if state == "missing" and noPower and db.lowPower and not (s and s.resting) then return "low" end
            return
        end
    end
    return state, left, name
end

-- Wut ändert sich ständig (Abbau nach dem Kampf): true nur, wenn ein Buff
-- dadurch zauberbar wird oder nicht mehr - spart eine Auswertung pro Wut-Tick
local function UsableChanged()
    local changed = false
    for _, c in ipairs(classEntries) do
        if c.usable and c.available then
            local usable = SpellUsable(c)
            if usable ~= c.wasUsable then c.wasUsable, changed = usable, true end
        end
    end
    return changed
end

local function FillClass(e, c, now, state, left, info)
    local castName = CastChoice(c)
    local id = castName and (c.knownID[castName] or c.nameToID[castName])
    e.kind, e.key, e.snooze, e.spellID = "class", "class_" .. c.key .. "_" .. state, c.key, id
    e.icon = (id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id))
        or (c.weapon and GetInventoryItemTexture("player", 16)) or QUESTION_ICON
    local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[playerClass]
    if col then e.r, e.g, e.b = col.r, col.g, col.b else e.r, e.g, e.b = 0.4, 0.8, 1 end
    if state == "warn" then
        e.text = c.warnText or format(L["%s läuft gleich ab"], info or castName or c.label)
        if left and left > 0 then e.cdStart, e.cdDur = now, left end
    elseif state == "low" then
        -- grauer Hinweis: kein Sound/Chat/Puls, Klick tut nichts (gäbe nur "Nicht genug Wut")
        e.text = format(c.lowText or L["%s fehlt (gerade nicht zauberbar)"], castName or c.label)
        e.dim, e.quiet = true, true
        e.r, e.g, e.b = 0.65, 0.65, 0.65
        e.hint = L["Gerade nicht zauberbar - im nächsten Kampf dran denken."]
        return
    else
        if c.weapon then
            e.text = format(c.missingText or L["Waffenverzauberung fehlt!"], info or "")
        else
            e.text = c.missingText or format(L["%s fehlt!"], castName or c.label)
        end
        if castName and (c.weapon or #c.castNames > 1) then e.text = e.text .. "  (" .. castName .. ")" end
    end
    if castName then
        -- Druide: erst Gestalt verlassen; Priester: Heilig-Buffs gehen nicht in Schattengestalt
        local prefix = (playerClass == "DRUID") and "/cancelform\n"
            or (c.cancelName and ("/cancelaura " .. c.cancelName .. "\n")) or nil
        if prefix then
            e.secMode, e.secValue = "macro", prefix .. "/cast [@player] " .. castName
        else
            e.secMode, e.secValue = "spell", castName
        end
        e.hint = format(L["Linksklick: %s zaubern"], castName)
    else
        e.hint = L["Bitte manuell auftragen."]
    end
end

local function ClassBlocked(s)
    return not db.classBuffs or s.dead or s.taxi or s.mounted or food.eating
        or (db.hideResting and s.resting)
end

-- Export
Class.Check, Class.Fill, Class.Blocked = ClassCheck, FillClass, ClassBlocked
Class.UsableChanged, Class.WeaponEnchant = UsableChanged, WeaponEnchant
end -- Klassen-Modul

-------------------------------------------------------------------------------
-- Waffensteine vom Schmied (Wetzstein / Gewichtsstein)
-------------------------------------------------------------------------------
-- Stein-Modul: als do-Block, spart lokale Variablen (Lua-Grenze 200 pro Datei)
local Stone = {}
do
local STONES = ns.WEAPON_STONES or {}
local KINDS = STONES.kinds or {}
for _, key in ipairs({ "sharp", "blunt", "undead" }) do
    for _, id in ipairs(STONES[key] or {}) do stoneSet[id] = true end
end

-- "sharp" | "blunt" | nil (keine Nahkampfwaffe, z. B. Schild oder Zauberhand)
local function StoneKind(itemID)
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(itemID)
    if classID ~= 2 then return nil end
    return KINDS[subClassID]
end

local function FirstStone(ids, level)
    for _, id in ipairs(ids or {}) do
        if (stoneCount[id] or 0) > 0 and CanWear(id, level) then return id end
    end
end

-- bester passender Stein in den Taschen
local function BestStone(kind, s)
    if kind == "sharp" and s.undead then
        local id = FirstStone(STONES.undead, s.level)       -- Geweihter Wetzstein gegen Untote
        if id then return id end
    end
    return FirstStone(STONES[kind], s.level)
end

-- true, wenn auf der Hand kein temporärer Waffen-Buff liegt (nil = unbekannt)
local function HandEmpty(ws, now)
    local has, left = Class.WeaponEnchant(ws)
    if has and left and left > 0 then ScheduleAt(now + left + 0.5) end   -- Ablauf, falls kein Ereignis kommt
    return has == false
end

local function FillStone(e, ws, stone)
    local name, hand = ItemName(stone), SLOT_TEXT[ws]
    e.kind, e.key, e.snooze, e.item = "stone", "stone_" .. ws, "stones", stone
    e.icon = ItemIcon(stone)
    e.text = format(L["%s auftragen - %s (%dx)"], name, hand, stoneCount[stone] or 0)
    e.r, e.g, e.b = 0.85, 0.85, 1
    e.secMode, e.secValue = "macro", format("/use item:%d\n/use %d", stone, 16 + ws)
    e.hint = format(L["Linksklick: %s auf die %s auftragen"], name, hand)
end

-- Erinnerungen für Haupt- und Nebenhand ab Listenplatz n; gibt das neue n zurück
local function AddStones(s, now, n)
    if not db.stones or not next(stoneCount) or s.dead or s.taxi or s.mounted or food.eating
        or (db.hideResting and s.resting) or Snoozed("stones", now) then
        return n
    end
    for ws = 0, 1 do
        local id = GetInventoryItemID("player", 16 + ws)
        local kind = id and StoneKind(id)
        local stone = kind and BestStone(kind, s)
        if stone and HandEmpty(ws, now) then
            n = n + 1
            FillStone(NewEntry(n), ws, stone)
        end
    end
    return n
end

-- Export
Stone.Kind, Stone.Best, Stone.Fill, Stone.Add = StoneKind, BestStone, FillStone, AddStones
end -- Stein-Modul

-------------------------------------------------------------------------------
-- Klassen-Reagenzien (Händlerware)
-------------------------------------------------------------------------------
-- Reagenzien-Modul: als do-Block, spart lokale Variablen (Lua-Grenze 200 pro Datei)
local Reag = { entries = {} }
do
local entries = Reag.entries
local REAGENT_ECONOMY = ns.REAGENT_ECONOMY

-- nur die eigene Klasse (nach InitClass)
local function Init()
    local data = ns.REAGENTS and ns.REAGENTS[playerClass]
    ns.REAGENTS = nil
    for _, r in ipairs(data or {}) do
        for _, need in ipairs(r.needs) do
            need.name = GetSpellName(need[1])
            reagentSet[need[2]] = true
        end
        entries[#entries + 1] = r
    end
end

-- Reagenz, das ein gelernter Zauber braucht: Item-ID, SpellID (oder nil)
local function Needed(r)
    for _, need in ipairs(r.needs) do
        local id, item, exact = need[1], need[2], need[3]
        local known = need.name and bookByName[need.name]          -- gelernter Rang (Zauberbuch)
        if exact then
            if known == id or IsKnown(id) then return item, id end
        elseif known or IsKnown(id) then
            return item, known or id
        end
    end
end

-- Schwelle: vom Spieler gesetzt, sonst Vorgabe aus Rules.lua
local function MinOf(r)
    return tonumber(db.reagentMin[r.key]) or r.min
end

-- nach jedem Zauberbuch-Einlesen: was braucht die Klasse gerade?
local function Refresh()
    for _, r in ipairs(entries) do
        r.needItem, r.needSpell = Needed(r)
        r.available = r.needItem ~= nil                    -- sonst "(nicht gelernt)" im Fenster
    end
end

-- Legacy-Talent "Reagent Economy": Klassenzauber brauchen keine Händler-Reagenzien
local function Free()
    if db.reagentEconomy then return true end              -- im Fenster gesetzt
    if not REAGENT_ECONOMY then return false end
    if IsKnown(REAGENT_ECONOMY) then return true end
    if C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, REAGENT_ECONOMY)
        if ok and type(a) == "table" then return true end
    end
    return false
end

local function Fill(e, r, item, cnt, spell)
    local name = ItemName(item)
    e.kind, e.key, e.snooze, e.city, e.item = "reagent", "reag_" .. r.key .. ((cnt == 0) and "_0" or ""), r.key, r.key, item
    e.icon = ItemIcon(item)
    e.text = (cnt == 0) and format(L["%s fehlt!"], name) or format(L["%s knapp: noch %d"], name, cnt)
    e.r, e.g, e.b = 0.8, 0.65, 1
    e.hint = format(L["Für %s. Beim Reagenzienhändler kaufen."], (spell and GetSpellName(spell)) or "?")
end

-- Erinnerungen ab Listenplatz n; gibt das neue n zurück. Gilt auch in Städten (dort kauft man sie).
local function Add(s, now, n)
    -- nicht im Schlachtfeld: dort kann man nichts kaufen
    if not db.reagents or #entries == 0 or s.dead or s.taxi or s.bg or Free() then return n end
    for _, r in ipairs(entries) do
        local item = r.needItem
        if item and RuleOn(r) and not charDB.citySnooze[r.key] and not Snoozed(r.key, now) then
            local cnt = reagentCount[item] or 0
            if cnt < MinOf(r) then
                n = n + 1
                Fill(NewEntry(n), r, item, cnt, r.needSpell)
            end
        end
    end
    return n
end

-- Export
Reag.Init, Reag.Refresh, Reag.Free, Reag.Fill, Reag.Add = Init, Refresh, Free, Fill, Add
Reag.Min = MinOf
end -- Reagenzien-Modul

-------------------------------------------------------------------------------
-- Berufe: Sammel-Verfolgung (Minikarte), Vorgehen wie GatherLite auf Forever
-------------------------------------------------------------------------------
-- Verfolgungs-Modul: als do-Block, spart lokale Variablen (Lua-Grenze 200 pro Datei)
local Track = {}
do
local function TrackInfo(index)
    local ok, a, b, c, d, _, f = pcall(C_Minimap.GetTrackingInfo, index)
    if not ok or a == nil then return nil end
    if type(a) == "table" then return a end
    return { name = a, texture = b, active = c, type = d, spellID = f }   -- ältere Client-Form
end

local function TrackSpellID(index, info)
    if info.spellID then return info.spellID end
    if C_Minimap.GetTrackingFilter then
        local ok, filter = pcall(C_Minimap.GetTrackingFilter, index)
        if ok and type(filter) == "table" and filter.spellID then return filter.spellID end
    end
    -- Forever lässt die SpellID teils weg: über Name/Icon zuordnen
    if info.type == "spell" then
        local tex = info.texture or info.textureFileID
        for _, t in ipairs(trackingEntries) do
            if (t.name and info.name == t.name) or (t.icon and tex == t.icon) then return t.spell end
        end
    end
end

local function ScanTracking()
    trackAny, trackOK, trackDirty = false, false, false
    wipe(trackIndex)
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo then
        local ok, num = pcall(C_Minimap.GetNumTrackingTypes)
        if ok and type(num) == "number" then
            trackOK = true
            for index = 1, num do
                local info = TrackInfo(index)
                if info then
                    local id = TrackSpellID(index, info)
                    if id and trackBySpell[id] then trackIndex[id] = index end
                    if info.active and (info.type == "spell" or id) then
                        trackAny = true                                  -- irgendeine Verfolgung läuft
                        if id and trackBySpell[id] then charDB.lastTrack = id end
                    end
                end
            end
        end
    end
    for _, t in ipairs(trackingEntries) do t.available = trackIndex[t.spell] ~= nil end
end

-- welche Suche fehlt (SpellID) oder nil
local function TrackPick(s)
    if not db.tracking or #trackingEntries == 0 then return end
    if s.dead or s.taxi or s.instance or (db.hideResting and s.resting) then return end
    if trackDirty then ScanTracking() end
    if not trackOK or trackAny then return end
    local last = charDB.lastTrack
    if last and trackIndex[last] and RuleOn(trackBySpell[last]) then return last end
    for _, t in ipairs(trackingEntries) do
        if trackIndex[t.spell] and RuleOn(t) then return t.spell end
    end
end

local function FillTrack(e, spell)
    local t = trackBySpell[spell]
    local name = (t and t.name) or GetSpellName(spell) or "?"
    e.kind, e.key, e.snooze, e.spellID, e.trackSpell = "track", "track", "track", spell, spell
    e.icon = (t and t.icon) or QUESTION_ICON
    e.text = format(L["Keine Sammel-Verfolgung aktiv  (%s)"], name)
    e.hint = format(L["Linksklick: %s einschalten"], name)
    e.r, e.g, e.b = 1, 0.69, 0.18
end

local function EnableTracking(spell)
    if InCombatLockdown() then return end
    ScanTracking()
    local index = trackIndex[spell]
    if index and C_Minimap.SetTracking then
        pcall(C_Minimap.SetTracking, index, true)
        charDB.lastTrack = spell
    else
        Print(L["Verfolgung nicht gefunden - bitte über die Minikarte einschalten."])
    end
    trackDirty = true
    RequestUpdate()
end

-- Export
Track.Info, Track.SpellID, Track.Scan = TrackInfo, TrackSpellID, ScanTracking
Track.Pick, Track.Fill, Track.Enable = TrackPick, FillTrack, EnableTracking
end -- Verfolgungs-Modul

-------------------------------------------------------------------------------
-- Berufe: Werkzeug (irgendeine Tasche oder angelegt)
-------------------------------------------------------------------------------
local function HasTool(t)
    for _, id in ipairs(t.items) do
        if (toolCount[id] or 0) > 0 then return true end
    end
    -- Gegenprobe über das Spiel selbst: zählt jede Tasche (auch die Reagenzientasche)
    -- und jeden Ausrüstungsplatz, unabhängig vom eigenen Taschen-Scan
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local equipped = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
    for _, id in ipairs(t.items) do
        if count then
            local ok, n = pcall(count, id)
            if ok and (tonumber(n) or 0) > 0 then return true end
        end
        if equipped then
            local ok, on = pcall(equipped, id)
            if ok and on then return true end
        end
    end
    local mh, oh = GetInventoryItemID("player", 16), GetInventoryItemID("player", 17)
    return (mh and t.itemSet[mh]) or (oh and t.itemSet[oh]) or false
end

local function FillTool(e, t)
    local id = t.items[1]
    e.kind, e.key, e.snooze, e.item = "tool", "tool_" .. t.key, t.key, id
    e.icon = ItemIcon(id)
    e.text = format(t.text, ItemName(id))
    e.hint = L["Beim Handwerkswarenhändler kaufen."]
    e.r, e.g, e.b = 1, 0.4, 0.4
end

-------------------------------------------------------------------------------
-- Erfahrung: Schlafsack-Buff & Lagerzelt
-------------------------------------------------------------------------------
-- XP-Modul (Schlafsack & Lagerzelt): als do-Block, spart lokale Variablen (Lua-Grenze 200 pro Datei)
local XPX = {}
do
-- Aura des Spielers per SpellID (Buff oder Debuff), sonst nil
local function PlayerAura(spellId, harmful)
    if C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellId)
        if ok and type(a) == "table" then return a end
    end
    if harmful and C_UnitAuras.GetDebuffDataByIndex then         -- Rückfallebene für Debuffs
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetDebuffDataByIndex, "player", i)
            if not ok or not a then break end
            if a.spellId == spellId then return a end
        end
    end
end

-- verbleibende Abklingzeit eines Items in Sekunden (0 = bereit)
local function ItemCooldownLeft(id, now)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not fn then return 0 end
    local ok, start, dur = pcall(fn, id)
    if ok and start and dur and start > 0 and dur > 1.5 then
        local left = start + dur - now
        if left > 0 then return left end
    end
    return 0
end

local function XPBlocked(s)
    return s.dead or s.taxi or s.level >= db.maxLevel or (IsXPUserDisabled and IsXPUserDisabled()) or false
end

-- "missing" | "warn" (+ Aura) oder nil
local function SleepingBagState(s, now)
    local x = XP_EXTRAS.sleepingBag
    if not x or not db.sleepingBag or XPBlocked(s) or Snoozed("sleepingBag", now) then return end
    if (xpItemCount[x.item] or 0) == 0 or not AurasReadable() then return end
    if x.use and PlayerAura(x.use) then return end                -- liegt gerade im Schlafsack
    local a = PlayerAura(x.buff)
    if a then
        local exp = a.expirationTime or 0
        if exp <= 0 or db.warnSeconds <= 0 then return end
        if now < exp - db.warnSeconds then
            ScheduleAt(exp - db.warnSeconds)
            return
        end
    end
    local cd = ItemCooldownLeft(x.item, now)
    if cd > 0 then
        ScheduleAt(now + cd + 0.1)
        return
    end
    return a and "warn" or "missing", a
end

-- Sperre nach dem Lagerzelt ("Verbesserter Ruhebonus", ein Buff): Ablaufzeit
-- (0 = ohne Ablauf) oder nil = nicht aktiv. Erst per SpellID, dann am Namen.
local function TentLockout(x)
    local a = PlayerAura(x.aura)
    if a then return a.expirationTime or 0 end
    local n = GetSpellName(x.aura)
    if n and auraExp[n] ~= nil then return auraExp[n] end
    for _, name in ipairs(x.names or {}) do
        if auraExp[name] ~= nil then return auraExp[name] end
    end
end

-- true = Lagerzelt lohnt sich jetzt (keine Sperre, Ruhebonus < 5 %, Zelt bereit)
local function CampTentReady(s, now)
    local x = XP_EXTRAS.campTent
    if not x or not db.campTent or XPBlocked(s) or Snoozed("campTent", now) then return false end
    if s.instance or (db.hideResting and s.resting) then return false end
    if (xpItemCount[x.item] or 0) == 0 or not AurasReadable() then return false end
    local lockUntil = TentLockout(x)
    if lockUntil then
        if lockUntil > now then ScheduleAt(lockUntil + 0.1) end
        return false
    end
    local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
    local maxXP = UnitXPMax("player") or 0
    if maxXP > 0 and rested >= x.cap * maxXP then return false end   -- Zelt brächte nichts
    local cd = ItemCooldownLeft(x.item, now)
    if cd > 0 then
        ScheduleAt(now + cd + 0.1)
        return false
    end
    return true
end

local function FillSleepingBag(e, state, aura)
    local x = XP_EXTRAS.sleepingBag
    local buffName = GetSpellName(x.buff) or L["Schlafsack-Buff"]
    e.kind, e.key, e.snooze, e.item = "xpitem", "bag_" .. state, "sleepingBag", x.item
    e.secMode, e.secValue = "item", "item:" .. x.item
    e.icon = ItemIcon(x.item)
    e.r, e.g, e.b = 0.55, 0.8, 1
    if state == "warn" then
        e.text = format(L["%s läuft gleich ab"], buffName)
        local exp, dur = aura and aura.expirationTime or 0, aura and aura.duration or 0
        if exp > 0 and dur > 0 then e.cdStart, e.cdDur = exp - dur, dur end
    else
        e.text = format(L["%s fehlt  (%s)"], buffName, ItemName(x.item))
    end
    e.hint = L["Linksklick: Schlafsack benutzen (+1 % XP je Stapel, bis 3)"]
end

local function FillCampTent(e)
    local x = XP_EXTRAS.campTent
    e.kind, e.key, e.snooze, e.item = "xpitem", "tent", "campTent", x.item
    e.secMode, e.secValue = "item", "item:" .. x.item
    e.icon = ItemIcon(x.item)
    e.r, e.g, e.b = 0.55, 0.8, 1
    e.text = format(L["%s bereit - Ruhebonus auffüllen"], ItemName(x.item))
    e.hint = format(L["Linksklick: aufstellen (am Lagerfeuer). %s ist abgelaufen."],
        GetSpellName(x.aura) or L["Verbesserter Ruhebonus"])
end

-- Magische Aufmerksamkeit (Rufquest "Instabile Magie"): erinnert nur in Dungeons und Raids,
-- wo die Partikel fallen. Sind die Buffs lesbar, zählt der echte Buff, und die Schätzung
-- wird nachgestellt. Verbirgt das Spiel sie (in Instanzen möglich), zählt die Schätzung
-- aus der letzten Benutzung: charDB.awareUntil in Weltzeit (time()). Offline läuft der
-- Buff nicht ab, die Schätzung schon: sie erinnert höchstens zu früh, nie zu spät.
local AW = ns.AWARENESS

local function AwareItem()
    if not AW then return end
    for _, id in ipairs(AW.items) do
        if (xpItemCount[id] or 0) > 0 then return id end
    end
end

-- Ruf-Stufe (8 = Ehrfürchtig) oder nil
local function Standing(faction)
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, d = pcall(R.GetFactionDataByID, faction)
        if ok and type(d) == "table" then return d.reaction end
    end
    if GetFactionInfoByID then
        local ok, _, _, standing = pcall(GetFactionInfoByID, faction)
        if ok then return standing end
    end
end

-- Ehrfürchtig: die Quest bringt keinen Ruf mehr
local function AwareExalted(id)
    local f = AW and AW.faction[id]
    local st = f and Standing(f)
    return (st ~= nil and canaccessvalue(st) and type(st) == "number" and st >= 8) or false
end

-- Buff: Ablauf, Dauer (Ablauf 0 = ohne Ablauf) oder nil = kein Buff; dazu, ob gelesen
-- oder geschätzt. Stellt die Schätzung nach, wenn die Buffs lesbar sind.
local function AwareBuff(now)
    if AurasReadable() and food.readable then
        local exp, dur
        local a = PlayerAura(AW.buff)
        if a then
            exp, dur = a.expirationTime or 0, a.duration or 0
        else
            local n = GetSpellName(AW.buff)                     -- falls Forever eine andere SpellID nutzt
            if n and auraExp[n] ~= nil then exp, dur = auraExp[n], auraDur[n] or 0 end
        end
        if exp ~= nil and not canaccessvalue(exp) then exp, dur = nil, nil end
        charDB.awareUntil = exp and (time() + ((exp > 0) and (exp - now) or AW.duration)) or nil
        return exp, dur, true
    end
    local left = charDB.awareUntil and (charDB.awareUntil - time())
    if left and left > 0 then return now + left, AW.duration, false end
    return nil, nil, false
end

-- "missing" | "warn" (+ Ablauf, Dauer, Item) oder nil
local function AwareState(s, now)
    if not db.awareness then return end
    local id = AwareItem()
    if not id then return end
    local exp, dur = AwareBuff(now)                               -- auch draußen: hält die Schätzung frisch
    if not s.dungeon or s.dead or Snoozed("awareness", now) or AwareExalted(id) then return end
    if exp then
        if exp <= 0 then return end                               -- ohne Ablauf
        local warnAt = exp - math.max(0, db.warnSeconds)
        if now < warnAt then
            ScheduleAt(warnAt + 0.05)
            return
        end
    end
    local cd = ItemCooldownLeft(id, now)
    if cd > 0 then
        ScheduleAt(now + cd + 0.1)
        return
    end
    return (exp and now < exp) and "warn" or "missing", exp, dur, id
end

local function FillAware(e, state, exp, dur, id)
    local buffName = GetSpellName(AW.buff) or L["Magische Aufmerksamkeit"]
    e.kind, e.key, e.snooze, e.item = "xpitem", "aware_" .. state, "awareness", id
    e.secMode, e.secValue = "item", "item:" .. id
    e.icon = ItemIcon(id)
    e.r, e.g, e.b = 0.75, 0.55, 1
    if state == "warn" then
        e.text = format(L["%s läuft gleich ab"], buffName)
        if exp and dur and exp > 0 and dur > 0 then e.cdStart, e.cdDur = exp - dur, dur end
    else
        e.text = format(L["%s fehlt  (%s)"], buffName, ItemName(id))
    end
    e.hint = L["Linksklick: benutzen. Nur mit diesem Buff fallen Partikel instabiler Magie."]
end

-- Benutzung gesehen (UNIT_SPELLCAST_SUCCEEDED, auch im Kampf): Schätzung neu starten
local function AwareCast(spellID)
    if not AW or spellID ~= AW.buff then return false end
    charDB.awareUntil = time() + AW.duration
    RequestUpdate()
    return true
end

local function AwareDebug(s, now)
    local id = AwareItem()
    if not id then return end
    local exp, _, read = AwareBuff(now)
    local buff
    if read then
        buff = exp and ((exp > 0) and FormatDur(exp - now) or L["ja"]) or L["nein"]
    else
        buff = exp and format(L["geschützt, geschätzt noch %s"], FormatDur(exp - now)) or L["unbekannt (Buffs geschützt)"]
    end
    Print(format(L["Magische Aufmerksamkeit: %s in der Tasche | Buff: %s | Ehrfürchtig: %s | Dungeon/Raid: %s | Erinnerung: %s"],
        ItemName(id), buff, YN(AwareExalted(id)), YN(s.dungeon), db.awareness and L["an"] or L["aus"]))
end

-- Export
XPX.PlayerAura, XPX.CooldownLeft, XPX.BagState = PlayerAura, ItemCooldownLeft, SleepingBagState
XPX.TentReady, XPX.FillBag, XPX.FillTent = CampTentReady, FillSleepingBag, FillCampTent
XPX.TentLockout = TentLockout
XPX.AwareItem, XPX.AwareState, XPX.FillAware, XPX.AwareCast, XPX.AwareDebug = AwareItem, AwareState, FillAware, AwareCast, AwareDebug
end -- XP-Modul (Schlafsack & Lagerzelt, dazu Magische Aufmerksamkeit)

local function BuildTest(bestFood, bestCount, now)
    local e = NewEntry(1)
    FillFood(e, "missing", bestFood, bestCount)
    e.key, e.test, e.text = "test_food", true, e.text .. "  (Test)"
    local n = 1
    if db.sleepingBag and XP_EXTRAS.sleepingBag then
        n = n + 1
        e = NewEntry(n)
        XPX.FillBag(e, "missing")
        e.key, e.test, e.secMode, e.secValue, e.text = "test_bag", true, nil, nil, e.text .. "  (Test)"
    end
    if db.campTent and XP_EXTRAS.campTent then
        n = n + 1
        e = NewEntry(n)
        XPX.FillTent(e)
        e.key, e.test, e.secMode, e.secValue, e.text = "test_tent", true, nil, nil, e.text .. "  (Test)"
    end
    local awID = db.awareness and XPX.AwareItem()                 -- nur mit dem Gegenstand in der Tasche
    if awID then
        n = n + 1
        e = NewEntry(n)
        XPX.FillAware(e, "missing", nil, nil, awID)
        e.key, e.test, e.secMode, e.secValue, e.text = "test_aware", true, nil, nil, e.text .. "  (Test)"
    end
    for _, c in ipairs(classEntries) do
        if c.available and RuleOn(c) then
            n = n + 1
            e = NewEntry(n)
            Class.Fill(e, c, now, "missing", nil, c.weapon and SLOT_TEXT[0] or nil)
            e.key, e.test, e.secMode, e.secValue = "test_class_" .. c.key, true, nil, nil
            e.text = e.text .. "  (Test)"
        end
    end
    if db.stones then
        n = n + 1
        e = NewEntry(n)
        Stone.Fill(e, 0, next(stoneCount) or 12404)          -- sonst Dichter Wetzstein als Beispiel
        e.key, e.test, e.secMode, e.secValue, e.text = "test_stone", true, nil, nil, e.text .. "  (Test)"
    end
    local reag = Reag.entries[1]
    if db.reagents and reag then
        n = n + 1
        e = NewEntry(n)
        Reag.Fill(e, reag, reag.needItem or reag.needs[1][2], 0, reag.needSpell or reag.needs[1][1])
        e.key, e.test, e.text = "test_reag", true, e.text .. "  (Test)"
    end
    if db.tracking and trackingEntries[1] then
        n = n + 1
        e = NewEntry(n)
        Track.Fill(e, trackingEntries[1].spell)
        e.key, e.test, e.text = "test_track", true, e.text .. "  (Test)"
    end
    if db.tools then
        for _, t in ipairs(toolEntries) do
            if RuleOn(t) then
                n = n + 1
                e = NewEntry(n)
                FillTool(e, t)
                e.key, e.test, e.text = "test_" .. t.key, true, e.text .. "  (Test)"
            end
        end
    end
    for _, r in ipairs(RULES) do
        if RuleOn(r) then
            n = n + 1
            local id = r.items[#r.items]
            e = NewEntry(n)
            e.kind, e.key, e.snooze, e.rule, e.item, e.test = "gear", "test_" .. r.key, r.key, r, id, true
            e.icon = ItemIcon(id)
            e.text = format(r.text, ItemName(id)) .. "  (Test)"
            SetColor(e, r.action)
        end
    end
    return n
end

-------------------------------------------------------------------------------
-- Anzeige
-------------------------------------------------------------------------------
local function ApplyPosition()
    local p = db.point
    holder:ClearAllPoints()
    holder:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function SavePosition()
    local x, top = holder:GetCenter(), holder:GetTop()
    if not x or not top then return end
    db.point = { "TOP", "BOTTOMLEFT", x, top }
    ApplyPosition()
end

-- Linksklick-Aktion eines Secure-Buttons setzen (nur außerhalb des Kampfes!)
local function SetSecure(btn, mode, value)
    if btn.secMode == mode and btn.secValue == value then return end
    btn.secMode, btn.secValue = mode, value
    btn:SetAttribute("type1", mode)
    btn:SetAttribute("item1", (mode == "item") and value or nil)
    btn:SetAttribute("spell1", (mode == "spell") and value or nil)
    btn:SetAttribute("unit1", (mode == "spell") and "player" or nil)
    btn:SetAttribute("macrotext1", (mode == "macro") and value or nil)
end

local function Row_OnDragStart()
    if IsShiftKeyDown() and not InCombatLockdown() then holder:StartMoving() end
end

local function Row_OnDragStop()
    holder:StopMovingOrSizing()
    SavePosition()
end

local function Row_OnEnter(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if e.item then
        GameTooltip:SetItemByID(e.item)
    elseif e.spellID then
        GameTooltip:SetSpellByID(e.spellID)
    else
        GameTooltip:SetText("Forever Reminder", 1, 0.82, 0)
    end
    GameTooltip:AddLine(" ")
    if e.hint then GameTooltip:AddLine(e.hint, 0.4, 1, 0.4) end
    if e.city then
        GameTooltip:AddLine(L["Mittelklick: bis zur nächsten Stadt ausblenden"], 0.8, 0.8, 0.8)
    elseif S.instMap ~= nil then
        GameTooltip:AddLine(S.bg and L["Mittelklick: bis zum Ende des Schlachtfelds ausblenden"]
            or L["Mittelklick: ausblenden, bis du die Instanz verlässt"], 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine(format(L["Rechtsklick: %d Min. ignorieren"], db.snoozeMinutes), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Shift+Ziehen: verschieben"], 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function Row_OnLeave()
    GameTooltip:Hide()
end

local function Row_OnClick(self, button)
    local e = self.entry
    if not e or e.test or IsShiftKeyDown() then return end
    if button == "RightButton" then
        Snooze(e.snooze)
    elseif button == "MiddleButton" then
        MiddleSnooze(e)
    elseif e.kind == "gear" then
        FixGear(e)
    elseif e.kind == "track" then
        Track.Enable(e.trackSpell)
    elseif e.kind == "stock" and ns.Consumables then
        ns.Consumables.Search()
    end
end

-- Food- und Klassen-Zeilen sind SecureActionButtons (Essen/Zaubern braucht einen
-- echten Klick); Rechts- und Mittelklick werden nur zusätzlich abgefangen (die Aktion
-- hängt an "type1", also nur am Linksklick).
local function Secure_PostClick(self, button, down)
    if down or IsShiftKeyDown() then return end
    local e = self.entry
    if not e or e.test then return end
    if button == "RightButton" then
        Snooze(e.snooze)
    elseif button == "MiddleButton" then
        MiddleSnooze(e)
    end
end

local function MakePulse(frame)
    local ag = frame:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1); a:SetToAlpha(0.25); a:SetDuration(0.3); a:SetOrder(1)
    local b = ag:CreateAnimation("Alpha")
    b:SetFromAlpha(0.25); b:SetToAlpha(1); b:SetDuration(0.3); b:SetOrder(2)
    ag:SetLooping("REPEAT")
    ag:SetScript("OnPlay", function(self) self.loops = 0 end)
    ag:SetScript("OnLoop", function(self)
        self.loops = (self.loops or 0) + 1
        if self.loops >= 3 then self:Stop() end
    end)
    frame.pulse = ag
end

-- kind: "food" | "class" (Secure-Buttons) | "gear" (normaler Button)
local function CreateRow(kind)
    local b
    if kind == "gear" then
        b = CreateFrame("Button", nil, holder)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        b:SetScript("OnClick", Row_OnClick)
        rows[#rows + 1] = b
    else
        local name = (kind == "food") and "ForeverReminderFoodButton"
            or ("ForeverReminderClassButton" .. (#classRows + 1))
        b = CreateFrame("Button", name, holder, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:HookScript("OnClick", Secure_PostClick)
        if kind == "class" then classRows[#classRows + 1] = b end
    end
    b:SetHeight(ROW_H)
    b:Hide()

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ROW_H - 4, ROW_H - 4)
    b.icon:SetPoint("LEFT", 2, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)
    b.cd:SetDrawEdge(false)

    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.text:SetJustifyH("LEFT")

    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", Row_OnDragStart)
    b:SetScript("OnDragStop", Row_OnDragStop)
    b:SetScript("OnEnter", Row_OnEnter)
    b:SetScript("OnLeave", Row_OnLeave)
    MakePulse(b)
    return b
end

local function SetupRow(row, e)
    row.entry = e
    row.icon:SetTexture(e.icon or QUESTION_ICON)
    row.text:SetText(e.text)
    row.text:SetTextColor(e.r or 1, e.g or 0.82, e.b or 0)
    row.icon:SetDesaturated(e.dim and true or false)            -- grauer Hinweis (zu wenig Wut)
    if e.cdStart and e.cdDur and e.cdDur > 0 then
        row.cd:SetCooldown(e.cdStart, e.cdDur)
    elseif row.cd.Clear then
        row.cd:Clear()
    else
        row.cd:SetCooldown(0, 0)
    end
    row:SetWidth(floor(row.text:GetStringWidth() + ROW_H + 16))
end

local function Render(n)
    for i = 1, #rows do
        rows[i]:Hide()
        rows[i].entry = nil
    end
    for i = 1, #classRows do
        classRows[i]:Hide()
        classRows[i].entry = nil
    end
    foodBtn:Hide()
    foodBtn.entry = nil
    if n == 0 then
        holder:Hide()
        return
    end
    local y, w, g, k = 0, 50, 0, 0
    for i = 1, n do
        local e = list[i]
        local row
        if e.kind == "food" then
            row = foodBtn
        elseif e.kind == "class" or e.kind == "xpitem" or e.kind == "stone" then   -- Secure-Buttons (zaubern / Item benutzen)
            k = k + 1
            row = classRows[k] or CreateRow("class")
            SetSecure(row, e.secMode, e.secValue)
        else
            g = g + 1
            row = rows[g] or CreateRow("gear")
        end
        SetupRow(row, e)
        row:ClearAllPoints()
        row:SetPoint("TOP", holder, "TOP", 0, -y)
        row:Show()
        if e.new then row.pulse:Play() end
        y = y + ROW_H + 2
        w = math.max(w, row:GetWidth())
    end
    holder:SetSize(w, y)
    holder:Show()
end

local function CreateUI()
    holder = CreateFrame("Frame", "ForeverReminderFrame", UIParent)
    holder:SetSize(10, 10)
    holder:SetFrameStrata("MEDIUM")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:SetScale(db.scale)
    ApplyPosition()
    holder:Hide()
    foodBtn = CreateRow("food")
end

-------------------------------------------------------------------------------
-- Hauptauswertung (nur außerhalb des Kampfes)
-------------------------------------------------------------------------------
Evaluate = function()
    updatePending = false
    if not db or not holder or InCombatLockdown() then return end
    local now = GetTime()

    if knownDirty then RefreshKnown(); Reag.Refresh() end
    if profDirty then ScanProfessions() end
    if bagsDirty then ScanBags() end
    if aurasDirty then
        local ok, pending = ScanAuras(now)
        aurasDirty = not ok
        if pending and textRetries < 5 then
            textRetries = textRetries + 1
            aurasDirty = true
            ScheduleAt(now + 1)
        elseif not pending then
            textRetries = 0
        end
    end

    local s = BuildState()
    swimWatch = SwimRelevant(s)
    if s.resting and lastResting == false then wipe(charDB.citySnooze) end   -- Stadt betreten: Mittelklick-Pausen enden
    local hide = charDB.instSnooze                          -- Mittelklick in Instanzen: wann endet es?
    if hide.map ~= nil then
        local away = hide.out and (time() - hide.out) or 0
        if s.instMap == hide.map and away <= 900 then
            hide.out = nil                                  -- (wieder) drin
        elseif s.instMap == nil and not hide.bg and away <= 900 then
            hide.out = hide.out or time()                   -- draußen, etwa beim Geisterlauf: 15 Min. Luft
        else                                                -- Schlachtfeld verlassen, andere Instanz, zu lange draußen
            wipe(hide.keys)
            hide.map, hide.bg, hide.out = nil, nil, nil
        end
    end
    lastResting = s.resting
    local bestFood, bestCount = BestXPFood(s.level)
    local testing = now < testUntil
    local foodID = (not testing) and bestFood or nil
    SetSecure(foodBtn, foodID and "item" or nil, foodID and ("item:" .. foodID) or nil)

    wipe(list)
    local n = 0
    if testing then
        n = BuildTest(bestFood, bestCount, now)
    elseif not s.dead then
        local f = FoodState(s, now)
        if f then
            n = n + 1
            FillFood(NewEntry(n), f, bestFood, bestCount)
        end
        local bag, bagAura = XPX.BagState(s, now)
        if bag then
            n = n + 1
            XPX.FillBag(NewEntry(n), bag, bagAura)
        end
        if XPX.TentReady(s, now) then
            n = n + 1
            XPX.FillTent(NewEntry(n))
        end
        local aware, awExp, awDur, awID = XPX.AwareState(s, now)   -- Magische Aufmerksamkeit (Dungeons, Raids)
        if aware then
            n = n + 1
            XPX.FillAware(NewEntry(n), aware, awExp, awDur, awID)
        end
        if not Class.Blocked(s) then
            for _, c in ipairs(classEntries) do
                if c.available and RuleOn(c) and not Snoozed(c.key, now) then
                    local state, left, info = Class.Check(c, now, s)
                    if state then
                        n = n + 1
                        Class.Fill(NewEntry(n), c, now, state, left, info)
                    end
                end
            end
        end
        n = Stone.Add(s, now, n)
        n = Reag.Add(s, now, n)
        if ns.Consumables and not s.taxi and not s.bg and not Snoozed("consumable_stock", now) then
            local nearAuction = ns.Consumables.NearAuction()
            local needs = ns.Consumables.Needs(s.level, nearAuction, xpFoodCount)
            if #needs > 0 then
                n = n + 1
                ns.Consumables.Fill(NewEntry(n), needs, nearAuction)
            end
        end
        local track = (not Snoozed("track", now)) and Track.Pick(s)
        if track then
            n = n + 1
            Track.Fill(NewEntry(n), track)
        end
        if db.tools and not s.bg then                          -- im Schlachtfeld wird nicht gesammelt
            for _, t in ipairs(toolEntries) do
                if t.available and RuleOn(t) and not Snoozed(t.key, now) and not HasTool(t) then
                    n = n + 1
                    FillTool(NewEntry(n), t)
                end
            end
        end
        for _, r in ipairs(RULES) do
            local item, slot = RuleCheck(r, s, now)
            if item then
                n = n + 1
                local e = NewEntry(n)
                e.kind, e.key, e.snooze, e.rule, e.item, e.slot = "gear", r.key, r.key, r, item, slot
                e.icon = ItemIcon(item)
                e.text = format(r.text, ItemName(item))
                e.hint = (r.action == "equip") and L["Linksklick: jetzt anlegen"]
                    or L["Linksklick: ablegen (passender Ersatz wird angelegt)"]
                SetColor(e, r.action)
            end
        end
    end

    -- neue Erinnerungen: Puls + Sound (gedrosselt) + optional Chat; graue Hinweise bleiben still
    wipe(nowActive)
    local fresh = false
    for i = 1, n do
        local e = list[i]
        nowActive[e.key] = true
        if not active[e.key] and not e.quiet then
            e.new, fresh = true, true
            if db.chat and not e.test then Print(e.text) end
        end
    end
    active, nowActive = nowActive, active
    if fresh and db.sound and now - lastSound > 3 then
        lastSound = now
        PlaySound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end

    Render(n)
end

-------------------------------------------------------------------------------
-- Debug
-------------------------------------------------------------------------------
local CLASS_LABEL = {
    xp = "|cff00ff00XP-Food|r", xpOther = L["XP (kein Essen)"], eatingXP = L["isst nahrhaft"],
    eating = L["isst"], other = "-", pending = L["Text lädt noch"],
}

local function Debug()
    UpdateZone()
    local s = BuildState()
    Print(format(L["Einstellungen: %s"], (db ~= ForeverReminderDB) and L["nur dieser Charakter"] or L["alle Charaktere (Account)"]))
    Print(format(L["Im Kampf: %s | Instanztyp: %s"], YN(InCombatLockdown()), tostring(select(2, IsInInstance()))))
    local hide, hid = charDB.instSnooze, {}
    for k in pairs(hide.keys) do hid[#hid + 1] = k end
    if #hid > 0 then
        Print(format(L["Bis zum Ende der Instanz ausgeblendet (ID %s): %s"], tostring(hide.map), table.concat(hid, ", ")))
    end
    Print(format(L["Level %d (XP-Food bis Level %d) | beritten: %s | Taxi: %s | Ruhegebiet: %s | schwimmt: %s"],
        s.level, db.maxLevel, YN(s.mounted), YN(s.taxi), YN(s.resting),
        (s.swimming == nil) and "?" or YN(s.swimming)))
    Print(format(L["Zone: %s | Instanz: %s (ID %s) | Karte: %s"], tostring(zoneInfo.name),
        tostring(zoneInfo.instance), tostring(zoneInfo.instanceID), tostring(zoneInfo.mapID)))
    local zl = {}
    for k, v in pairs(zone) do zl[#zl + 1] = k .. "=" .. YN(v) end
    table.sort(zl)
    Print(L["Zonen-Treffer: "] .. table.concat(zl, ", "))
    if not AurasReadable() then
        Print(L["Buffs sind gerade geschützt (Kampf oder Schlachtfeld) - Buff-Erinnerungen ruhen so lange."])
    else
        Print(L["Buffs (SpellID  Name  Dauer -> Einstufung):"])
        local now, hidden = GetTime(), 0
        for i = 1, 255 do
            local a = C_UnitAuras.GetBuffDataByIndex("player", i)
            if not a then break end
            if a.spellId and canaccessvalue(a.spellId) and (a.name == nil or canaccessvalue(a.name)) then
                local c = Classify(a, now)
                Print(format("   %d  %s  %s -> %s", a.spellId, tostring(a.name), FormatDur(a.duration), CLASS_LABEL[c] or c))
            else
                hidden = hidden + 1
            end
        end
        if hidden > 0 then
            Print(format(L["%d Buffs verborgen (vom Spiel geschützt) - Buff-Erinnerungen ruhen so lange."], hidden))
        end
    end
    ScanBags()
    local any = false
    for id, cnt in pairs(xpFoodCount) do
        any = true
        Print(format(L["XP-Food in den Taschen: %s x%d"], ItemName(id), cnt))
    end
    if not any then Print(L["Kein XP-Food (Nutritious Food/Drink) in den Taschen."]) end
    for item, prev in pairs(charDB.prev) do
        Print(format(L["Merker: %s -> zurück zu %s"], ItemName(item), ItemName(prev)))
    end
    if #classEntries > 0 then
        local now = GetTime()
        ScanAuras(now)                                    -- setzt food.readable (auch "geschützt")
        RefreshKnown()
        local n = 0
        for _ in pairs(bookByName) do n = n + 1 end
        Print(format(L["Klassen-Buffs (%s): %s | Zauberbuch: %d Zauber gelesen"],
            tostring(playerClass), db.classBuffs and L["an"] or L["aus"], n))
        for _, c in ipairs(classEntries) do
            local state = (not c.available) and L["nicht gelernt"]
                or ((not c.weapon and not food.readable) and L["unbekannt (Buffs geschützt)"])
                or Class.Check(c, now, s) or "ok"
            local known = {}
            for _, name in ipairs(c.known) do known[#known + 1] = format("%s (%d)", name, c.knownID[name]) end
            Print(format(L["   %s: %s | bekannt: %s | Klick: %s"], c.key, tostring(state),
                (#known > 0) and table.concat(known, ", ") or "-", tostring(CastChoice(c))))
        end
    end
    for ws = 0, 1 do                                          -- Waffensteine
        local id = GetInventoryItemID("player", 16 + ws)
        if id then
            local has, left = Class.WeaponEnchant(ws)
            local kind = Stone.Kind(id)
            local best = kind and Stone.Best(kind, s)
            Print(format(L["%s: %s | Steinart: %s | Waffen-Buff: %s | Stein: %s"], SLOT_TEXT[ws], ItemName(id),
                kind or "-", (has == nil) and "?" or (has and format(L["ja (%d s)"], left or 0) or L["nein"]),
                best and format("%s x%d", ItemName(best), stoneCount[best] or 0) or "-"))
        end
    end
    if #Reag.entries > 0 then                                 -- Klassen-Reagenzien
        Reag.Refresh()
        Print(format(L["Reagenzien (%s): %s | Reagent Economy: %s"], tostring(playerClass),
            db.reagents and L["an"] or L["aus"], YN(Reag.Free())))
        for _, r in ipairs(Reag.entries) do
            local item = r.needItem
            Print(format(L["   %s: %s x%d (Minimum %d) | für: %s | bis zur Stadt aus: %s"], r.key,
                item and ItemName(item) or L["nicht gelernt"], item and (reagentCount[item] or 0) or 0, Reag.Min(r),
                tostring(r.needSpell and GetSpellName(r.needSpell) or "-"), YN(charDB.citySnooze[r.key])))
        end
    end
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo then
        Track.Scan()
        Print(format(L["Sammel-Verfolgung: %s | irgendeine aktiv: %s"], db.tracking and L["an"] or L["aus"], YN(trackAny)))
        local ok, num = pcall(C_Minimap.GetNumTrackingTypes)
        for index = 1, (ok and type(num) == "number") and num or 0 do
            local info = Track.Info(index)
            local id = info and Track.SpellID(index, info)
            if info and (info.type == "spell" or id) then
                Print(format(L["   %d: %s | aktiv: %s | SpellID: %s"], index, tostring(info.name), YN(info.active), tostring(id)))
            end
        end
    else
        Print(L["Sammel-Verfolgung: Minikarten-API nicht gefunden."])
    end
    ScanProfessions()
    local profs = {}
    for line, rank in pairs(profRank) do profs[#profs + 1] = format("%d=%d", line, rank) end
    Print(format(L["Werkzeug: %s | gelernte Berufe (Skill-Linie=Rang): %s"], db.tools and L["an"] or L["aus"],
        (#profs > 0) and table.concat(profs, ", ") or L["keine erkannt"]))
    for _, t in ipairs(toolEntries) do
        Print(format(L["   %s: Beruf %s | Werkzeug dabei: %s"], t.key, t.available and L["gelernt"] or L["nicht gelernt"], YN(HasTool(t))))
    end
    local bagX, tentX = XP_EXTRAS.sleepingBag, XP_EXTRAS.campTent
    local now = GetTime()
    if bagX then
        local a = XPX.PlayerAura(bagX.buff)
        Print(format(L["Schlafsack: in Tasche %s | Buff %s: %s | Abklingzeit: %d s"], YN((xpItemCount[bagX.item] or 0) > 0),
            tostring(GetSpellName(bagX.buff)), a and format(L["%d Stapel, %s"], a.applications or 1, FormatDur((a.expirationTime or 0) - now)) or L["nein"],
            floor(XPX.CooldownLeft(bagX.item, now))))
    end
    if tentX then
        local lockUntil = XPX.TentLockout(tentX)
        local rested, maxXP = (GetXPExhaustion and GetXPExhaustion()) or 0, UnitXPMax("player") or 0
        Print(format(L["Lagerzelt: in Tasche %s | %s: %s | Ruhebonus: %.1f %% eines Levels | Abklingzeit: %d s"],
            YN((xpItemCount[tentX.item] or 0) > 0), tostring(GetSpellName(tentX.aura) or L["Verbesserter Ruhebonus"]),
            lockUntil and ((lockUntil > 0) and FormatDur(lockUntil - now) or L["ja"]) or L["nein"],
            maxXP > 0 and rested / maxXP * 100 or 0, floor(XPX.CooldownLeft(tentX.item, now))))
    end
    XPX.AwareDebug(s, now)                                    -- nur mit dem Gegenstand in der Tasche
    RequestUpdate()
end

-------------------------------------------------------------------------------
-- Slash-Befehle
-------------------------------------------------------------------------------
-- auch vom Einstellungsfenster benutzt ---------------------------------------
local function StartTest()
    if InCombatLockdown() then Print(L["Nicht im Kampf."]) return end
    testUntil = GetTime() + 15
    ScheduleAt(testUntil + 0.05)
    RequestUpdate()
end

local function ResetPosition()
    if not holder or InCombatLockdown() then Print(L["Nicht im Kampf."]) return end
    db.point = { DEFAULTS.point[1], DEFAULTS.point[2], DEFAULTS.point[3], DEFAULTS.point[4] }
    ApplyPosition()
    wipe(snoozed)
    wipe(charDB.citySnooze)                                   -- auch die Mittelklick-Pausen
    charDB.instSnooze = { keys = {} }
    Print(L["Position und Pausen zurückgesetzt."])
    RequestUpdate()
end

-- false = gerade nicht möglich (im Kampf: die Anzeige enthält Secure-Buttons)
local function SetScale(num)
    if not holder or InCombatLockdown() then return false end
    local old = holder:GetScale()
    holder:SetScale(num)
    db.scale = num
    db.point[3], db.point[4] = db.point[3] * old / num, db.point[4] * old / num
    ApplyPosition()
    return true
end

local HELP = {
    L["|cffffd100/fr|r - Einstellungsfenster (Häkchen für alles)"],
    L["|cffffd100/fr test|r - alle Erinnerungen 15 s zeigen (zum Verschieben: Shift+Ziehen)"],
    L["|cffffd100/fr reset|r - Position zurücksetzen"],
    L["|cffffd100/fr ton|r / |cffffd100/fr chat|r - Sound / Chatmeldung an/aus"],
    L["|cffffd100/fr food|r - XP-Food-Erinnerung an/aus"],
    L["|cffffd100/fr schlafsack|r / |cffffd100/fr zelt|r - Schlafsack-Buff / Lagerzelt (Verbesserter Ruhebonus) an/aus"],
    L["|cffffd100/fr klasse|r - Klassen-Buff-Erinnerung an/aus (einzelne: /fr regel <key>)"],
    L["|cffffd100/fr beruf|r - Sammel-Verfolgung (Mineralien-/Kräutersuche) an/aus"],
    L["|cffffd100/fr werkzeug|r - Erinnerung an Spitzhacke/Kürschnermesser an/aus"],
    L["|cffffd100/fr ruhe|r - XP-Food/Klassen-Buffs/Waffensteine in Städten/Gasthäusern ausblenden an/aus"],
    L["|cffffd100/fr stein|r - Erinnerung an Wetz-/Gewichtsstein auf der Waffe an/aus"],
    L["|cffffd100/fr reagenz|r - Erinnerung an Klassen-Reagenzien an/aus (Mittelklick: aus bis zur nächsten Stadt)"],
    L["|cffffd100/fr wut|r - Schlachtruf auch ohne Wut als grauen Hinweis zeigen an/aus (Krieger)"],
    L["|cffffd100/fr pest|r - Anstecknadel auch in den Pestländern an/aus"],
    L["|cffffd100/fr regeln|r - Regeln anzeigen, |cffffd100/fr regel <key>|r - Regel an/aus"],
    L["|cffffd100/fr slot 13/14|r - bevorzugter Schmuckplatz zum Tauschen"],
    L["|cffffd100/fr karotte <Sek.>|r - Karotten-Erinnerung erst nach so vielen Sekunden (0 = sofort)"],
    L["|cffffd100/fr warn <Sek.>|r - Vorwarnung vor Ablauf des XP-Buffs (0 = aus)"],
    L["|cffffd100/fr pause <Min.>|r - Dauer für Rechtsklick-Ignorieren"],
    L["|cffffd100/fr maxlevel <n>|r - ab diesem Level keine XP-Food-Erinnerung"],
    L["|cffffd100/fr scale <0.5-2>|r - Größe"],
    L["|cffffd100/fr xp <SpellID> an/aus/auto|r - Buff manuell als XP-Food werten"],
    L["|cffffd100/fr debug|r - Buffs, Zone und XP-Food anzeigen"],
}

local function Slash(msg)
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    local num = tonumber(arg)
    if not db or not holder then
        Print(L["Noch nicht bereit - nach dem Kampf erneut versuchen."])
        return
    end

    if cmd == "" or cmd == "optionen" or cmd == "options" or cmd == "config" then
        if ns.ToggleOptions then ns.ToggleOptions() end
        return
    elseif cmd == "help" or cmd == "hilfe" then
        Print(L["Befehle:"])
        for _, l in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage("   " .. l) end
        return
    elseif cmd == "test" then
        StartTest()
        return
    elseif cmd == "reset" then
        ResetPosition()
        return
    elseif cmd == "ton" or cmd == "sound" then
        db.sound = not db.sound; OnOff(L["Sound"], db.sound)
    elseif cmd == "chat" then
        db.chat = not db.chat; OnOff(L["Chatmeldung"], db.chat)
    elseif cmd == "food" or cmd == "essen" then
        db.food = not db.food; OnOff(L["XP-Food-Erinnerung"], db.food)
    elseif cmd == "schlafsack" or cmd == "bag" then
        db.sleepingBag = not db.sleepingBag; OnOff(L["Schlafsack-Erinnerung"], db.sleepingBag)
    elseif cmd == "zelt" or cmd == "tent" then
        db.campTent = not db.campTent; OnOff(L["Lagerzelt-Erinnerung"], db.campTent)
    elseif cmd == "klasse" or cmd == "class" then
        db.classBuffs = not db.classBuffs; OnOff(L["Klassen-Buff-Erinnerung"], db.classBuffs)
    elseif cmd == "beruf" or cmd == "tracking" then
        db.tracking = not db.tracking; OnOff(L["Sammel-Verfolgung"], db.tracking)
    elseif cmd == "werkzeug" or cmd == "tools" then
        db.tools = not db.tools; OnOff(L["Werkzeug-Erinnerung"], db.tools)
    elseif cmd == "ruhe" or cmd == "rest" then
        db.hideResting = not db.hideResting; OnOff(L["In Ruhegebieten ausblenden"], db.hideResting)
    elseif cmd == "stein" or cmd == "stone" then
        db.stones = not db.stones; OnOff(L["Waffenstein-Erinnerung"], db.stones)
    elseif cmd == "reagenz" or cmd == "reagenzien" or cmd == "reagents" then
        db.reagents = not db.reagents; OnOff(L["Reagenzien-Erinnerung"], db.reagents)
    elseif cmd == "wut" or cmd == "rage" then
        db.lowPower = not db.lowPower; OnOff(L["Schlachtruf auch ohne Wut (grau)"], db.lowPower)
    elseif cmd == "pest" or cmd == "plague" then
        db.plaguelands = not db.plaguelands; OnOff(L["Anstecknadel in den Pestländern"], db.plaguelands)
    elseif cmd == "regeln" or cmd == "rules" then
        for _, r in ipairs(RULES) do
            if not r.follows then                               -- Zurücktauschen hängt am Anlegen
                Print(format("%s%s|r - %s", RuleOn(r) and "|cff00ff00" or "|cffff4040", r.key, r.label or ""))
            end
        end
        for _, c in ipairs(classEntries) do
            Print(format("%s%s|r - %s%s", RuleOn(c) and "|cff00ff00" or "|cffff4040", c.key, c.label or "",
                c.available and "" or L[" |cff888888(nicht gelernt)|r"]))
        end
        for _, t in ipairs(trackingEntries) do
            Print(format("%s%s|r - %s", RuleOn(t) and "|cff00ff00" or "|cffff4040", t.key, t.label or ""))
        end
        for _, t in ipairs(toolEntries) do
            Print(format("%s%s|r - %s", RuleOn(t) and "|cff00ff00" or "|cffff4040", t.key, t.label or ""))
        end
        return
    elseif cmd == "regel" or cmd == "rule" then
        local found
        for _, r in ipairs(RULES) do
            if string.lower(r.key) == string.lower(arg) then found = r end
        end
        for _, c in ipairs(classEntries) do
            if string.lower(c.key) == string.lower(arg) then found = c end
        end
        for _, t in ipairs(trackingEntries) do
            if string.lower(t.key) == string.lower(arg) then found = t end
        end
        for _, t in ipairs(toolEntries) do
            if string.lower(t.key) == string.lower(arg) then found = t end
        end
        if not found then Print(L["Unbekannte Regel. Siehe /fr regeln"]) return end
        found = found.followsRule or found                  -- Zurücktauschen: schaltet das Anlegen mit
        db.rules[found.key] = (not RuleOn(found)) and true or false
        OnOff(found.key, RuleOn(found))
    elseif cmd == "karotte" or cmd == "carrot" then
        if not num or num < 0 then Print(format(L["/fr karotte <Sekunden>  (aktuell %d s)"], db.carrotDelay)) return end
        db.carrotDelay = floor(num); Print(format(L["Karotten-Erinnerung erst nach %d s"], db.carrotDelay))
    elseif cmd == "slot" then
        if num ~= 13 and num ~= 14 then Print(L["/fr slot 13 oder /fr slot 14"]) return end
        db.trinketSlot = num
        Print(format(L["Bevorzugter Schmuckplatz: %d"], num))
    elseif cmd == "warn" then
        if not num or num < 0 then Print(L["/fr warn <Sekunden>"]) return end
        db.warnSeconds = floor(num); Print(format(L["Vorwarnung: %d s"], db.warnSeconds))
    elseif cmd == "pause" or cmd == "snooze" then
        if not num or num < 1 then Print(L["/fr pause <Minuten>"]) return end
        db.snoozeMinutes = floor(num); Print(format(L["Ignorieren per Rechtsklick: %d Min."], db.snoozeMinutes))
    elseif cmd == "maxlevel" then
        if not num or num < 1 then Print(L["/fr maxlevel <Level>"]) return end
        db.maxLevel = floor(num); Print(format(L["XP-Food-Erinnerung bis Level %d"], db.maxLevel))
    elseif cmd == "scale" then
        if not num or num < 0.5 or num > 2 then Print("/fr scale <0.5 - 2>") return end
        if not SetScale(num) then Print(L["Nicht im Kampf."]) return end
    elseif cmd == "xp" then
        local id, mode = arg:match("^(%d+)%s*(%a*)")
        id, mode = tonumber(id), string.lower(mode or "")
        if not id then Print(L["/fr xp <SpellID> an/aus/auto  (SpellID siehe /fr debug)"]) return end
        if mode == "aus" or mode == "off" then
            db.xpOverride[id] = false
        elseif mode == "auto" then
            db.xpOverride[id] = nil
        else
            db.xpOverride[id] = true
        end
        auraClass[id] = nil
        aurasDirty = true
        Print(format("Buff %d: %s", id, db.xpOverride[id] == nil and L["automatisch"] or (db.xpOverride[id] and L["zählt als XP-Food"] or L["zählt nicht"])))
    elseif cmd == "debug" then
        Debug()
        return
    else
        Print(L["Unbekannter Befehl. /fr hilfe zeigt alle Befehle."])
        return
    end
    if ns.RefreshOptions then ns.RefreshOptions() end
    RequestUpdate()
end

SLASH_FOREVERREMINDER1 = "/fr"
SLASH_FOREVERREMINDER2 = "/foreverreminder"
SlashCmdList.FOREVERREMINDER = Slash

-- Schnittstelle für das Einstellungsfenster (Options.lua) --------------------
ns.core = {
    GetDB = function() return db end,
    rules = RULES,
    classEntries = classEntries,
    PlayerClassName = function() return (UnitClass("player")) end,
    RuleOn = RuleOn,
    RefreshKnown = RefreshKnown,
    trackingEntries = trackingEntries,
    RefreshTracking = Track.Scan,
    toolEntries = toolEntries,
    RefreshProfessions = ScanProfessions,
    reagentEntries = Reag.entries,
    RefreshReagents = Reag.Refresh,
    stock = ns.Consumables,
    OwnSettings = function() return charDB.ownSettings and true or false end,
    OwnSettingsActive = function() return db ~= ForeverReminderDB end,      -- so geladen (bis zum Neuladen)
    SetOwnSettings = SetOwnSettings,
    ReagentMin = Reag.Min,
    SetReagentMin = function(key, v)
        db.reagentMin[key] = math.max(0, math.min(999, floor(v)))
        RequestUpdate()
    end,
    SetRule = function(key, on)
        db.rules[key] = on and true or false
        RequestUpdate()
    end,
    Changed = RequestUpdate,
    Test = StartTest,
    ResetPosition = ResetPosition,
    SetScale = SetScale,
}

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local H = {}
local function Generic() RequestUpdate() end

H.PLAYER_ENTERING_WORLD = function()
    for slot in pairs(watchedSlots) do equipCache[slot] = GetInventoryItemID("player", slot) end
    UpdateZone()
    bagsDirty, aurasDirty, knownDirty, trackDirty, profDirty = true, true, true, true, true
    RequestUpdate()
end
H.ZONE_CHANGED_NEW_AREA = function() UpdateZone(); RequestUpdate() end
-- Tod: ob Magische Aufmerksamkeit bleibt, ist unbekannt. Die Schätzung für verborgene
-- Buffs fällt weg; sind die Buffs lesbar, stellt der nächste Durchlauf sie wieder her.
H.PLAYER_DEAD = function() charDB.awareUntil = nil; RequestUpdate() end
H.UNIT_AURA = function()
    aurasDirty = true
    if not InCombatLockdown() then RequestUpdate() end
end
H.PLAYER_EQUIPMENT_CHANGED = function(slot) OnEquipmentChanged(slot); RequestUpdate() end
H.BAG_UPDATE_DELAYED = function() bagsDirty = true; RequestUpdate() end
-- feuert noch VOR der Kampfsperre: jetzt verstecken (enthält einen Secure-Button)
H.PLAYER_REGEN_DISABLED = function() if holder then holder:Hide() end end
H.GET_ITEM_INFO_RECEIVED = function()
    if waitItemInfo then
        waitItemInfo = false
        bagsDirty = true
        RequestUpdate()
    end
end

local uiPending = false
H.PLAYER_REGEN_ENABLED = function()
    if uiPending then
        uiPending = false
        CreateUI()
    end
    RequestUpdate()
end

-- Klassen-Buffs: neue Ränge/Talente, Wut nach dem Kampf, zuletzt benutzte Waffenverzauberung
H.SPELLS_CHANGED = function() knownDirty, trackDirty = true, true; RequestUpdate() end   -- gebündelt in Evaluate
-- Sammel-Verfolgung: umgeschaltet / Beruf gelernt oder verlernt
H.MINIMAP_UPDATE_TRACKING = function() trackDirty = true; RequestUpdate() end
H.SKILL_LINES_CHANGED = function() trackDirty, profDirty = true, true; RequestUpdate() end
H.UNIT_POWER_UPDATE = function(_, powerType)
    if powerType == "RAGE" and not InCombatLockdown() and Class.UsableChanged() then RequestUpdate() end
end
H.UNIT_SPELLCAST_SUCCEEDED = function(_, _, spellID)
    if not spellID or not canaccessvalue(spellID) then return end
    if XPX.AwareCast(spellID) then return end                     -- Magische Aufmerksamkeit (auch im Kampf)
    if InCombatLockdown() or not next(weaponCastNames) then return end
    local n = GetSpellName(spellID)
    local c = n and weaponCastNames[n]
    if c then
        charDB.lastCast[c.key] = n
        RequestUpdate()
    end
end

-- Schwimmen hat kein eigenes Ereignis. Nur solange du dich bewegst und eine
-- Schwimm-Regel zählt (swimWatch), wird alle 0,5 s IsSwimming() gefragt - ein
-- einzelner C-Aufruf ohne Müll; im Stand oder ohne Umhang passiert gar nichts.
do
    local moving, pending, last = false, false, nil
    local function SwimPoll()
        pending = false
        local sw = IsSwimming and IsSwimming()
        if canaccessvalue(sw) then
            sw = sw and true or false
            if sw ~= last then
                last = sw
                if not InCombatLockdown() then RequestUpdate() end
            end
        end
        if moving then
            pending = true
            C_Timer.After(0.5, SwimPoll)
        end
    end
    H.PLAYER_STARTED_MOVING = function()
        moving = swimWatch
        if moving and not pending then
            pending = true
            C_Timer.After(0.5, SwimPoll)
        end
    end
    H.PLAYER_STOPPED_MOVING = function()
        moving = false
        if swimWatch and not pending then SwimPoll() end   -- letzter Stand beim Anhalten
    end
end

local GENERIC_EVENTS = {
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_GAINED",
    "PLAYER_CONTROL_LOST", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_UPDATE_RESTING", "PLAYER_LEVEL_UP",
    "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED", "UNIT_INVENTORY_CHANGED",
    "UPDATE_EXHAUSTION",                                        -- Erholung geändert (Lagerzelt)
}
for _, e in ipairs(GENERIC_EVENTS) do H[e] = Generic end

-- nur gezielt (pro Klasse) für den Spieler registriert
local UNIT_EVENTS = {
    UNIT_AURA = true, UNIT_POWER_UPDATE = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_INVENTORY_CHANGED = true,
}

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...)
    local h = H[event]
    if h then h(...) end
end)

H.PLAYER_LOGIN = function()
    InitDB()
    InitRules()
    BuildNames()
    InitClass()
    InitTracking()
    InitTools()
    RefreshKnown()
    Reag.Init()
    Reag.Refresh()
    -- Secure-Buttons nicht während der Kampfsperre erzeugen (/reload im Kampf)
    if InCombatLockdown() then uiPending = true else CreateUI() end
    local registered = {}
    for event in pairs(H) do
        if event ~= "PLAYER_LOGIN" and not UNIT_EVENTS[event] then
            registered[event] = pcall(ev.RegisterEvent, ev, event)
        end
    end
    ev:RegisterUnitEvent("UNIT_AURA", "player")
    local needWeapon, needPower = false, false
    for _, c in ipairs(classEntries) do
        if c.weapon then needWeapon = true end
        if c.usable then needPower = true end
    end
    if needPower then ev:RegisterUnitEvent("UNIT_POWER_UPDATE", "player") end
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")   -- Waffen-Buffs, Magische Aufmerksamkeit
    if (needWeapon or next(stoneSet)) and not registered.WEAPON_ENCHANT_CHANGED then
        ev:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")   -- Fallback für ältere Clients
    end
end
ev:RegisterEvent("PLAYER_LOGIN")
