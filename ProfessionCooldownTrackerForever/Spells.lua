local _, ns = ...

-- DEFAULT LIST of tracked cooldowns. It is only applied on first load
-- (or via "Reset to defaults" in the options menu).
-- After that, cooldowns are managed in the menu: /pctf config
--
--   key    = unique internal name
--   label  = display name (optional, defaults to the spell name)
--   ids    = spell IDs. Multiple IDs in one entry are treated as a shared
--            cooldown: ONE row is shown, using the longest remaining time.
--   item   = item ID instead of a spell (e.g. Salt Shaker), uses the item cooldown
--
-- Spells/items the character doesn't know or doesn't own are ignored.

ns.DEFAULT_TRACKED = {
    -- Alchemy: transmutes (Classic: shared cooldown)
    { key = "transmute", label = "Transmute", ids = {
        17187, -- Arcanite
        11479, -- Iron to Gold
        11480, -- Mithril to Truesilver
        17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, -- elemental transmutes
        25146, -- Elemental Fire
    } },

    -- Tailoring
    { key = "mooncloth", ids = { 18560 } },          -- Mooncloth

    -- Leatherworking: Salt Shaker (item cooldown)
    { key = "saltshaker", label = "Salt Shaker", item = 15846 },
}
