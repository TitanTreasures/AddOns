-------------------------------------------------------------------------------
-- Forever Reminder - Klassen-Buffs
-- Copyright (C) 2026 citizen-17. Lizenz: GPL-3.0-or-later (siehe LICENSE).
--
-- Erinnert, wenn ein eigener Klassen-Buff fehlt oder bald ausläuft. Es werden
-- nur Zauber berücksichtigt, die du kennst (Talente inklusive). Erkennung über
-- den Buff-Namen: jeder Rang zählt, auch wenn ihn ein anderer Spieler gibt.
--
--   key         eindeutiger Name (für /fr regel <key>)
--   label       Beschreibung für /fr regeln
--   spells      Zauber-IDs (Rang 1 genügt). Mehrere = "einer davon reicht"
--               (Aspekte, Auren, Rüstungen). Linksklick zaubert den zuletzt
--               benutzten, sonst den ersten bekannten aus der Liste.
--   accept      weitere Buffs, die ebenfalls zählen (Gruppen-Versionen)
--   noRemember  [ID] = true: nicht als "zuletzt benutzt" merken (Reise-Aspekte)
--   usable      nur farbig/klickbar, wenn gerade zauberbar (z. B. genug Wut). Fehlt
--               der Buff bei zu wenig Wut, erscheint ein grauer Hinweis ohne Sound
--               (Einstellung "Auch ohne Wut anzeigen", /fr wut)
--   lowText     Text für diesen grauen Hinweis
--   warn        Vorwarnung in Sekunden (sonst: Einstellung, nur bei Buffs > 5 Min.)
--   weapon      "main" | "both": temporäre Waffenverzauberung statt Buff prüfen
--   requires    Zauber-ID, die bekannt sein muss
--   own         nur selbst gewirkte Buffs zählen (Paladin-Auren stapeln nicht)
--   cancel      Zauber-ID einer Gestalt, die der Klick vorher beendet
--   missingText / warnText   eigener Anzeigetext
--   default     false = anfangs aus (mit /fr regel <key> einschalten)
-------------------------------------------------------------------------------
local _, ns = ...
local L = ns.L                                  -- Texte (Locale.lua)

ns.CLASS_BUFFS = {
    WARRIOR = {
        { key = "battleShout", label = L["Schlachtruf"], spells = { 6673 }, usable = true, warn = 30,
          lowText = L["%s fehlt (zu wenig Wut)"] },
    },
    DRUID = {
        { key = "motw", label = L["Mal der Wildnis"], spells = { 1126 }, accept = { 21849 } },
        { key = "omen", label = L["Omen der Klarsicht (Talent)"], spells = { 16864 } },
        { key = "thorns", label = L["Dornen"], spells = { 467 }, default = false },
    },
    MAGE = {
        { key = "arcaneInt", label = L["Arkane Intelligenz"], spells = { 1459 }, accept = { 23028 } },
        { key = "mageArmor", label = L["Magie-, Eis- oder Frostrüstung"], spells = { 6117, 7302, 168 },
          missingText = L["Keine Rüstung aktiv!"] },
    },
    PRIEST = {
        -- cancel = Schattengestalt: Heilig-Zauber gehen darin nicht
        { key = "fortitude", label = L["Machtwort: Seelenstärke"], spells = { 1243 }, accept = { 21562 }, cancel = 15473 },
        { key = "innerFire", label = L["Inneres Feuer"], spells = { 588 }, cancel = 15473 },
        { key = "divineSpirit", label = L["Göttlicher Willen (Talent)"], spells = { 14752 }, accept = { 27681 }, cancel = 15473 },
        { key = "shadowform", label = L["Schattengestalt (Talent)"], spells = { 15473 } },
        { key = "shadowProt", label = L["Schattenschutz"], spells = { 976 }, accept = { 27683 }, default = false },
    },
    PALADIN = {
        { key = "palaAura", label = L["Eigene Aura"], spells = { 465, 7294, 19746, 19876, 19888, 19891, 20218 },
          own = true, missingText = L["Keine Aura aktiv!"] },
        { key = "blessing", label = L["Segen auf dir selbst"],
          spells = { 19740, 19742, 20217, 19977, 1038, 20911 },
          accept = { 25782, 25894, 25898, 25890, 25895, 25899 },     -- große Segen zählen auch
          missingText = L["Kein Segen aktiv!"] },
        { key = "righteousFury", label = L["Zorn der Gerechtigkeit (Tank)"], spells = { 25780 }, default = false },
    },
    HUNTER = {
        { key = "aspect", label = L["Aspekt"], spells = { 13165, 13163, 20043, 13161, 5118, 13159 },
          noRemember = { [5118] = true, [13159] = true },             -- Gepard / Rudel
          missingText = L["Kein Aspekt aktiv!"] },
        { key = "trueshot", label = L["Aura des Volltreffers (Talent)"], spells = { 19506 } },
    },
    WARLOCK = {
        { key = "demonArmor", label = L["Dämonenrüstung / Dämonenhaut"], spells = { 706, 687 } },
    },
    SHAMAN = {
        { key = "lightningShield", label = L["Blitzschlagschild"], spells = { 324 } },
        { key = "imbue", label = L["Waffenverzauberung (Windzorn, Flammenzunge, Frostbrand, Felsbeißer)"],
          weapon = "main", spells = { 8232, 8024, 8033, 8017 },
          missingText = L["Waffenverzauberung fehlt!"], warnText = L["Waffenverzauberung läuft gleich ab"] },
    },
    ROGUE = {
        { key = "poisons", label = L["Gift auf den Waffen (ab Level 20)"], weapon = "both", requires = 2842,
          missingText = L["Gift fehlt: %s"], warnText = L["Gift läuft gleich ab"] },
    },
}
