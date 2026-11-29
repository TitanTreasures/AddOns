-------------------------------------------------------------------------------
-- Forever Reminder - Regeln
-- Copyright (C) 2026 citizen-17. Lizenz: GPL-3.0-or-later (siehe LICENSE).
--
-- Hier kannst du eigene Ausrüstungs-Erinnerungen ergänzen, ohne Core.lua
-- anzufassen. Jede Regel vergleicht deine Ausrüstung mit einer Bedingung.
--
--   key     eindeutiger Name (für /fr regel <key>)
--   label   Beschreibung für /fr regeln
--   action  "equip"   = erinnern, wenn die Bedingung gilt, eins der Items in
--                       den Taschen liegt, aber keins angelegt ist
--                       (Reihenfolge in items = Priorität)
--           "unequip" = erinnern, wenn die Bedingung gilt und eins der Items
--                       angelegt ist
--   items   Item-IDs
--   slots   Ausrüstungsplätze (13/14 = Schmuck, 15 = Rücken, 11/12 = Ringe)
--   delay   Sekunden, die die Bedingung schon gelten muss (gegen Flackern)
--   delayOpt Name einer Einstellung, die die Verzögerung liefert (im Fenster einstellbar)
--   delayOptBG dasselbe, aber im Schlachtfeld (s.bg)
--   keep    true = gilt außerhalb seiner Bedingung als normales Item: wird nicht bevorzugt
--           ersetzt und darf wieder angelegt werden (z. B. das PvP-Insigne)
--   default false = Regel ist anfangs aus (mit /fr regel <key> einschalten)
--   follows Schlüssel einer anderen Regel: an/aus wie diese (z. B. gehört das
--           Zurücktauschen zum Anlegen: im Fenster ein Haken für beides)
--   text    Anzeigetext, %s = Itemname (ein Prozentzeichen als %%)
--   tip     Erklärung im Einstellungsfenster (Maus über den Haken)
--   swim    true = braucht s.swimming. Schwimmen hat kein Ereignis: nur solange
--           du dich bewegst und das Item hast, wird alle 0,5 s nachgesehen
--   when    function(s) ... end mit:
--             s.mounted, s.taxi, s.dead, s.resting, s.instance, s.level,
--             s.bg (Schlachtfeld oder Arena: Instanztyp "pvp"/"arena"),
--             s.swimming (true/false, nil = unbekannt),
--             s.undead (Scholo/Strat, optional Pestländer),
--             s.zone.<Zonen-Key aus ns.ZONES>, s.opt (Einstellungen)
-------------------------------------------------------------------------------
local _, ns = ...
-- Texte (Locale.lua). Rückfall, falls WoW noch die alte TOC ohne Locale.lua
-- im Speicher hat (neue Dateien liest es erst nach einem Neustart): deutsche Texte.
ns.L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local L = ns.L

local TRINKETS = { 13, 14 }
local BACK     = { 15 }

-- Umhang der einsiedlerischen Glückseligkeit (Kresh, Höhlen des Wehklagens, ab Stufe 17):
-- Anlegen: Schwimmtempo +33 %, aber Bewegungstempo -25 %
local SWIM_CLOAK = 273084

-- Großes Insigne der Horde / der Allianz (PvP-Schmuck für alle Klassen, bricht Kontrolleffekte):
-- das verkaufen Forevers PvP-Rüstmeister (Build 1.60.1). Die alten, klassenabhängigen Insignien
-- führt dort kein Händler mehr, deshalb stehen sie nicht in der Liste. Man besitzt nur das eigene.
local INSIGNIA = {
    274444,                                                                 -- Horde
    274445,                                                                 -- Allianz
}

-- Zonen: Treffer über Instanz-ID (GetInstanceInfo), Karten-ID
-- (C_Map.GetBestMapForUnit) oder Zonennamen (deutsch + englisch).
-- IDs passend zum Forever-Client (Build 1.60.1).
ns.ZONES = {
    undeadDungeon = {
        instanceIDs = { [289] = true, [329] = true },          -- Scholomance, Stratholme
        names = { ["Scholomance"] = true, ["Stratholme"] = true },
    },
    plaguelands = {
        uiMapIDs = { [1422] = true, [1423] = true },           -- Westliche / Östliche Pestländer
        names = {
            ["Westliche Pestländer"] = true, ["Östliche Pestländer"] = true,
            ["Western Plaguelands"]  = true, ["Eastern Plaguelands"] = true,
        },
    },
    bwl = {
        instanceIDs = { [469] = true },                        -- Pechschwingenhort
        names = { ["Pechschwingenhort"] = true, ["Blackwing Lair"] = true },
    },
}

-- Berufe: Sammel-Verfolgung an der Minikarte. In Forever (wie in Classic) gibt es
-- sie nur für Bergbau und Kräuterkunde. Erinnert wird nur, wenn GAR KEINE
-- Verfolgung aktiv ist - eine andere (Jäger, Schatzsuche ...) wird respektiert.
-- Ein Klick schaltet die zuletzt benutzte Suche wieder ein.
ns.TRACKING = {
    { key = "trackMinerals", label = L["Mineraliensuche (Bergbau)"],   spell = 2580 },
    { key = "trackHerbs",    label = L["Kräutersuche (Kräuterkunde)"], spell = 2383 },
}

-- Berufe: Werkzeug. Forever verlangt wie Classic Spitzhacke / Kürschnermesser
-- (in der Tasche oder in der Hand). Item-Listen aus Forevers Werkzeug-
-- Kategorien 165 (Spitzhacke), 166 (Kürschnermesser) und 161 (Gnomisches
-- Armeemesser, zählt für beide), Build 1.60.1.
--   skill = Berufs-Skill-Linie (186 Bergbau, 393 Kürschnerei), text: %s = Werkzeugname
ns.TOOLS = {
    { key = "toolPick", label = L["Spitzhacke (Bergbau)"], skill = 186,
      items = { 2901, 6206, 259229, 260811 },
      text = L["%s fehlt - ohne kannst du nichts abbauen!"] },
    { key = "toolKnife", label = L["Kürschnermesser (Kürschnerei)"], skill = 393,
      items = { 7005, 12709, 269716, 287069, 260811 },
      text = L["%s fehlt - ohne kannst du nicht kürschnern!"] },
}

-- Erfahrung: Schlafsack & Lagerzelt (IDs von Wowhead Forever, Build 1.60.1)
--   Gemütlicher Schlafsack: Buff "Well-Rested" (+1 % XP je Stapel, max. 3, bleibt
--   beim Tod). Achtung: das Legacy-Talent "Well Rested" (1225478) ist etwas anderes.
--   Lagerzelt: füllt den Ruhebonus bis 5 % eines Levels auf. Danach 1 Std. der Buff
--   "Verbesserter Ruhebonus" (Boosted Rest): so lange gibt kein Lagerzelt Ruhebonus.
--   aura = SpellID, names = dieselbe Aura am Namen erkennen (falls Forever mehrere IDs hat)
ns.XP_EXTRAS = {
    sleepingBag = { item = 211527, buff = 429959, use = 429961 },
    campTent    = { item = 279978, aura = 1229451, names = { "Verbesserter Ruhebonus", "Boosted Rest" }, cap = 0.05 },
}

-- Rufquest "Instabile Magie" (ab Stufe 48): Elementaranlocker (Horde, Irdener Ring) bzw.
-- Arkanweihrauchschwenker (Allianz, Kirin Tor). Benutzen gibt 2 Std. "Magische
-- Aufmerksamkeit" (Benutzen-Zauber = Buff, 1297774); nur damit fallen Partikel instabiler
-- Magie, laut Spieler-Aufzeichnungen bisher in Dungeons. faction = Ruf (bei Ehrfürchtig
-- ist Schluss). IDs aus Forevers Item- und Questdaten (Build 1.60.1).
ns.AWARENESS = {
    buff = 1297774, duration = 7200,
    items = { 281371, 275730 },
    faction = { [281371] = 2787, [275730] = 2740 },
}

-- Waffensteine (Schmiedekunst): temporärer Waffen-Buff für 30 Min. Erinnert wird nur,
-- wenn auf der Hand gar kein temporärer Buff liegt (Gift, Öl, Schamanen-Waffe zählen
-- mit) und ein passender Stein in der Tasche ist. Reihenfolge = Vorrang.
-- IDs aus Forevers Itemdaten (Build 1.60.1); 287978/287980 sind Forever-Varianten.
--   sharp  Wetzsteine        blunt  Gewichtssteine
--   undead Geweihter Wetzstein: geht in Scholo/Strat (s.undead) allen anderen vor
--   kinds  Waffen-Unterklasse (GetItemInfoInstant) -> Steinart. Faustwaffen (13)
--          als "scharf" ist vermutet, nicht belegt.
ns.WEAPON_STONES = {
    sharp  = { 18262, 287980, 12404, 7964, 2871, 2863, 2862, 287978 },
    blunt  = { 12643, 7965, 3241, 3240, 3239 },
    undead = { 23122 },
    kinds  = {
        [0] = "sharp", [1] = "sharp", [6] = "sharp", [7] = "sharp", [8] = "sharp",   -- Äxte, Stangen, Schwerter
        [13] = "sharp", [15] = "sharp",                                              -- Faustwaffen, Dolche
        [4] = "blunt", [5] = "blunt", [10] = "blunt",                                -- Streitkolben, Stäbe
    },
}

-- Klassen-Reagenzien (Händlerware). Erinnert, wenn ein gelernter Zauber sein Reagenz
-- bald nicht mehr hat (weniger als min in den Taschen). Mittelklick auf die Erinnerung:
-- weg, bis du wieder in einer Stadt bist. IDs aus Forevers Daten (Build 1.60.1).
--   needs  { Zauber-ID, Reagenz-Item, exakt }: der erste gelernte Zauber zählt. Ränge
--          zählen über den Namen; exakt = nur genau dieser Rang (Rang-abhängiges Reagenz)
--   min    erinnern unter dieser Anzahl      default false = anfangs aus
-- Legacy-Talent "Reagent Economy": Klassenzauber brauchen keine Händler-Reagenzien.
ns.REAGENT_ECONOMY = 1225503
ns.REAGENTS = {
    ROGUE = {
        { key = "reagFlash", label = L["Blitzstrahlpulver (Verschwinden)"], min = 5, needs = { { 1857, 5140 } } },
    },
    PRIEST = {
        -- Gebet der Seelenstärke Rang 2, Gebet der Willenskraft, Gebet des Schattenschutzes: Hochheilige
        -- Kerze; Seelenstärke Rang 1: Heilige Kerze
        { key = "reagCandle", label = L["Kerzen (Gebete der Seelenstärke, Willenskraft, Schattenschutz)"], min = 5,
          needs = { { 21564, 17029, true }, { 27681, 17029 }, { 27683, 17029 }, { 21562, 17028, true } } },
        { key = "reagFeather", label = L["Leichte Feder (Schweben)"], min = 5, default = false, needs = { { 1706, 17056 } } },
    },
    MAGE = {
        { key = "reagPowder", label = L["Arkanes Pulver (Arkane Brillanz)"], min = 10, needs = { { 23028, 17020 } } },
        { key = "reagTeleport", label = L["Rune der Teleportation (Teleportieren)"], min = 3,
          needs = { { 3561, 17031 }, { 3562, 17031 }, { 3563, 17031 }, { 3565, 17031 }, { 3566, 17031 }, { 3567, 17031 } } },
        { key = "reagPortal", label = L["Rune der Portale (Portale)"], min = 3,
          needs = { { 10059, 17032 }, { 11416, 17032 }, { 11417, 17032 }, { 11418, 17032 }, { 11419, 17032 }, { 11420, 17032 } } },
        { key = "reagFeatherMage", label = L["Leichte Feder (Langsamer Fall)"], min = 5, default = false, needs = { { 130, 17056 } } },
    },
    PALADIN = {
        { key = "reagKings", label = L["Symbol der Könige (Große Segen)"], min = 20,                 -- jeder große Segen
          needs = { { 25898, 21177 }, { 25916, 21177 }, { 25918, 21177 }, { 25895, 21177 }, { 25890, 21177 }, { 25899, 21177 } } },
        { key = "reagDivinity", label = L["Symbol der Göttlichkeit (Göttliches Eingreifen)"], min = 1, needs = { { 19752, 17033 } } },
    },
    SHAMAN = {
        { key = "reagAnkh", label = L["Ankh (Reinkarnation)"], min = 1, needs = { { 20608, 17030 } } },
    },
    DRUID = {
        { key = "reagGotw", label = L["Reagenzien für Gabe der Wildnis"], min = 5,                -- Rang 2 / Rang 1
          needs = { { 21850, 17026, true }, { 21849, 17021, true } } },
        { key = "reagRebirth", label = L["Samen für Wiedergeburt"], min = 1,                       -- Rang 5 ... Rang 1
          needs = { { 20748, 17038, true }, { 20747, 17037, true }, { 20742, 17036, true }, { 20739, 17035, true },
                    { 20484, 17034, true } } },
    },
}

-- Ersatznamen, falls der Client die Itemdaten noch nicht geladen hat
ns.NAMES = {
    [11122] = L["Karotte am Stiel"],
    [12846] = L["Anstecknadel der Argentumdämmerung"],
    [13209] = L["Siegel der Dämmerung"],
    [19812] = L["Rune der Dämmerung"],
    [15138] = L["Onyxiaschuppenumhang"],
    [SWIM_CLOAK] = L["Umhang der einsiedlerischen Glückseligkeit"],
    [2901]  = L["Spitzhacke"],
    [7005]  = L["Kürschnermesser"],
    [211527] = L["Gemütlicher Schlafsack"],
    [279978] = L["Lagerzelt"],
}

ns.RULES = {
    {
        -- im Schlachtfeld eigene, kurze Wartezeit: dort wird nach dem Absteigen gekämpft
        key = "carrotOff", label = L["Karotte ablegen, wenn du nicht reitest"], follows = "carrotOn",
        action = "unequip", items = { 11122 }, slots = TRINKETS, delayOpt = "carrotDelay", delayOptBG = "carrotDelayBG",
        text = L["%s ablegen - du reitest nicht"],
        when = function(s) return not s.mounted and not s.taxi end,
    },
    {
        key = "carrotOn", label = L["Karotte anlegen, wenn du reitest"],
        tip = L["Erinnert ans Anlegen, sobald du reitest, und nach dem Absteigen ans Zurücktauschen."],
        action = "equip", items = { 11122 }, slots = TRINKETS, delayOpt = "carrotDelay", delayOptBG = "carrotDelayBG",
        text = L["%s anlegen - du reitest"],
        when = function(s) return s.mounted and not s.taxi and (not s.bg or s.opt.carrotBG) end,
    },
    {
        -- im Schlachtfeld anlegen; die Karotte nimmt dann nie ihren Platz (sie ist dort "gewollt")
        key = "insignia", label = L["Insigne im Schlachtfeld anlegen"],
        tip = L["Erinnert im Schlachtfeld, wenn das Insigne in der Tasche liegt. Die Karotte nimmt dort nie seinen Platz ein."],
        action = "equip", items = INSIGNIA, slots = TRINKETS, keep = true,
        text = L["%s anlegen - Schlachtfeld!"],
        when = function(s) return s.bg end,
    },
    {
        -- standardmäßig aus: viele tragen das Insigne dauerhaft
        key = "insigniaOff", label = L["Insigne außerhalb von Schlachtfeldern ablegen"],
        tip = L["Erinnert 5 s nach dem Schlachtfeld ans Zurücktauschen auf dein voriges Schmuckstück. Aus lassen, wenn du das Insigne immer trägst."],
        action = "unequip", items = INSIGNIA, slots = TRINKETS, keep = true, delay = 5, default = false,
        text = L["%s ablegen - kein Schlachtfeld"],
        when = function(s) return not s.bg and not s.taxi end,
    },
    {
        -- Rune / Siegel der Dämmerung zählen ebenfalls als Auftrag (Geißelsteine)
        key = "argentOn", label = L["Anstecknadel (oder Siegel/Rune der Dämmerung) in Scholo, Strat und Pestländern"],
        tip = L["Erinnert in Scholomance und Stratholme ans Anlegen (für Geißelsteine) und beim Verlassen ans Zurücktauschen. Siegel und Rune der Dämmerung zählen auch."],
        action = "equip", items = { 19812, 13209, 12846 }, slots = TRINKETS,
        text = L["%s anlegen - Geißelsteine!"],
        when = function(s) return s.undead and not s.mounted and not s.taxi end,
    },
    {
        key = "argentOff", label = L["Anstecknadel außerhalb der Geißel-Gebiete ablegen"], follows = "argentOn",
        action = "unequip", items = { 12846 }, slots = TRINKETS, delay = 5,
        text = L["%s ablegen - hier gibt es keine Geißelsteine"],
        when = function(s) return not s.undead and not s.taxi end,
    },
    {
        key = "onyCloak", label = L["Onyxiaschuppenumhang im Pechschwingenhort"],
        tip = L["Erinnert im Pechschwingenhort ans Anlegen (Schutz vor Schattenflamme)."],
        action = "equip", items = { 15138 }, slots = BACK,
        text = L["%s anlegen - Schattenflamme!"],
        when = function(s) return s.zone.bwl end,
    },
    {
        -- standardmäßig aus: viele tragen den Umhang dauerhaft
        key = "onyCloakOff", label = L["Onyxiaschuppenumhang nach dem Pechschwingenhort wieder ablegen"],
        tip = L["Erinnert nach dem Pechschwingenhort ans Zurücktauschen auf deinen vorigen Umhang. Aus lassen, wenn du ihn immer trägst."],
        action = "unequip", items = { 15138 }, slots = BACK, delay = 5, default = false,
        text = L["%s ablegen - kein Pechschwingenhort"],
        when = function(s) return not s.zone.bwl and not s.taxi end,
    },
    {
        -- Wartezeit im Wasser stellt der Spieler ein (swimDelay, Standard 1 s; 0 = sofort)
        key = "swimCloak", label = L["Schwimm-Umhang im Wasser anlegen"],
        tip = L["Umhang der einsiedlerischen Glückseligkeit: +33 % Schwimmtempo, an Land aber 25 % langsamer. Erinnert im Wasser ans Anlegen und nach 3 s an Land ans Zurücktauschen."],
        action = "equip", items = { SWIM_CLOAK }, slots = BACK, delayOpt = "swimDelay", swim = true,
        text = L["%s anlegen - du schwimmst"],
        -- nicht im Schlachtfeld: an Land -25 % Tempo, und im Kampf lässt er sich nicht ablegen
        when = function(s) return s.swimming == true and not s.taxi and not s.bg end,
    },
    {
        -- an Land kostet er 25 % Tempo: schnell erinnern, kurzes Auftauchen/Springen zählt nicht
        key = "swimCloakOff", label = L["Schwimm-Umhang an Land ablegen"], follows = "swimCloak",
        action = "unequip", items = { SWIM_CLOAK }, slots = BACK, delay = 3, swim = true,
        text = L["%s ablegen - an Land 25 %% langsamer!"],
        when = function(s) return s.swimming == false and not s.taxi end,
    },
}
