local _, ns = ...

-- The hit cap at level 60 (the weight brackets that reach it). Each such bracket
-- of the model's weights names the caps its spec runs into, first reached first
-- (hitCaps, at most two: Data/ModelWeights.lua, tools/statmodel/wowsims): +1% hit
-- is worth hitPct up to the first, hitPctOver from there to the second, nothing
-- past it. With one cap, hitPctOver (0 unless a profile sets it) counts past it.
--
-- What counts is the player's own hit: gear (Forever pools gear hit, so an
-- item's +1% is melee, ranged and spell hit alike; "with ranged weapons" only
-- ranged), the hit of the item sets worn, talents (their ranks read from the
-- talent tree), racial and other passives, and enchants (scopes). An item's hit
-- is priced against the hit you'd have without the item it replaces: what you
-- wear in its slot comes off first, so a worn hit ring isn't "wasted" on itself.
--
-- The addon adds it up itself rather than ask the game (GetHitModifier...):
-- the game's numbers count buffs too, leave out talents that add hit to some
-- spells only (Shadow Focus), and can't tell what an equipment set would give.

-- Total hit that never misses a raid boss, per kind: the game's own
-- CR_*_HIT_CAP_TOOLTIP (build 70959, read by the dev /bis hitprobe, 2026-11-23).
-- "white" is a dual wielder's white swings; their special attacks are "melee".
-- tools/statmodel/wowsims/compare.py has the same numbers (HIT_CAP_RULES).
ns.HIT_CAPS = { melee = 8, ranged = 8, spell = 17, white = 27 }

-- Hit from aura 54 (melee and ranged) counts for "melee", "ranged" and "white";
-- from aura 55 for "spell". A source's hit: { m = melee and ranged, s = spell,
-- r = ranged only }.
local KIND_PARTS = { melee = { "m" }, white = { "m" }, ranged = { "m", "r" }, spell = { "s" } }

-- Talents that add hit, by talent spell id (the tree's definition spell): the
-- hit at each rank, from the client's talent rank curves (tools/statmodel
-- data/spells.json, 2026-11-23). `spec`: only for that spec (Shadow Focus adds
-- hit to Shadow spells only, which are all a Shadow priest's). Divine Precision
-- (4% a rank, some Holy spells only) is left out: it isn't most of a paladin's
-- spell damage. Furious Precision (warrior, 4/7/10%) is left out too: it's
-- off-hand hit only (wowsims' Fury talents, a spell mod on off-hand swings, not
-- in its hit sheet), so it moves neither the special attacks' cap nor where
-- the model's hitPct/hitPctOver segments meet. Counted as melee hit it put a
-- Fury warrior 2% past the 8% cap before any gear (player report, 1.5.0).
local TALENTS = {
    [20189] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },             -- Precision (paladin)
    [13705] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },             -- Precision (rogue)
    [29438] = { s = { 2, 4, 6 } },                              -- Precision (mage)
    [19290] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },             -- Surefooted (hunter)
    [16819] = { m = { 2, 4 }, s = { 2, 4 } },                   -- Nature's Reach (druid)
    [16179] = { m = { 1, 2, 3, 4, 5 }, s = { 1, 2, 3, 4, 5 } }, -- Tidal Focus (shaman)
    [18174] = { m = { 1, 2, 3, 4, 5 }, s = { 1, 2, 3, 4, 5 } }, -- Suppression (warlock)
    [15260] = { s = { 1, 2, 3, 4, 5 }, spec = "shadow" },       -- Shadow Focus (priest)
}

-- Talents that add defense skill, by talent spell id: the defense at each rank
-- (aura 30, skill 95; Forever's Anticipation is 4 a rank, Classic's 2).
local DEFENSE_TALENTS = {
    [12297] = { 4, 8, 12, 16, 20 }, -- Anticipation (warrior)
    [20096] = { 4, 8, 12, 16, 20 }, -- Anticipation (paladin)
}

-- Passive spells you know that add hit (IsPlayerSpell), from the client's spell
-- effects: the Dwarf racial and the shaman's Nature's Guidance.
local PASSIVES = {
    [1259719] = { m = 1, s = 1 }, -- Artisan's Precision (Dwarf)
    [1281744] = { m = 1, s = 1 }, -- Natural Guidance
    [16180] = { m = 1, s = 1 }, [16196] = { m = 2, s = 2 }, [16198] = { m = 3, s = 3 }, -- Nature's Guidance
}

-- Permanent enchants that add hit (and defense, `d`), by enchant id (an item
-- link's second field), from the client's SpellItemEnchantment and their
-- spells' effects (defense: aura 30, skill 95). An enchant's hit is yours
-- whatever the item: you'd put it on what replaces it.
local ENCHANTS = {
    [2523] = { r = 3 },        -- Biznicks 247x128 Accurascope
    [8057] = { r = 3 },        -- Poultry Precision Scope
    [2586] = { m = 1 },        -- Ranged Attack Power +24/Stamina +10/Hit +1%
    [2588] = { s = 1 },        -- Healing and Spell Damage +18/Spell Hit +1%
    [7098] = { m = 2 },        -- Hit +2%
    [7614] = { m = 1, s = 1 }, [7617] = { m = 1, s = 1 }, [7625] = { m = 1, s = 1 },
    [7627] = { m = 1, s = 1 }, [7630] = { m = 1, s = 1 }, [7631] = { m = 1, s = 1, d = 7 },
    [7866] = { m = 3, s = 3 }, -- Lunatic
    -- (defense only; Lesser Deflection, 925, is named +5 but its spell gives 2)
    [923] = { d = 7 }, [924] = { d = 3 }, [925] = { d = 2 }, [2503] = { d = 3 }, [2583] = { d = 7 },
    [2584] = { d = 7 }, [7616] = { d = 7 }, [7618] = { d = 7 }, [7624] = { d = 7 }, [7629] = { d = 7 },
    [7633] = { d = 7 }, [7885] = { d = 7 }, [8214] = { d = 9 }, [8719] = { d = 4 },
}

-- A source's hit of `kind`.
local function Part(src, kind)
    local n = 0
    for _, part in ipairs(KIND_PARTS[kind]) do n = n + (src[part] or 0) end
    return n
end

-- An item's own hit of `kind` (its data's, or the game's for an item the data
-- lacks: Equipped.lua reads its rating as hitPct).
local function ItemHit(item, kind)
    local stats = item and item.stats
    if not stats then return 0 end
    return (stats.hitPct or 0) + (kind == "ranged" and stats.rhitPct or 0)
end
ns.ItemHit = ItemHit

-- The hit of the enchant on item link `link`, of `kind`.
local function EnchantHit(link, kind)
    local id = link and tonumber(link:match("item:%-?%d+:(%d+)") or "")
    local e = id and ENCHANTS[id]
    return e and Part(e, kind) or 0
end

---------------------------------------------------------------- talents

-- { [talent spell id] = rank } of the hit talents you've taken, in the active
-- talent set; read once, again after a talent change.
local ranks

local function ReadRanks()
    local out = {}
    local CT, T = C_ClassTalents, C_Traits
    if not (CT and CT.GetActiveConfigID and T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo
            and T.GetEntryInfo and T.GetDefinitionInfo) then
        return out
    end
    local config = CT.GetActiveConfigID()
    local info = config and T.GetConfigInfo(config)
    for _, tree in ipairs(info and info.treeIDs or {}) do
        for _, node in ipairs(T.GetTreeNodes(tree) or {}) do
            local n = T.GetNodeInfo(config, node)
            local rank = n and (n.currentRank or n.ranksPurchased) or 0
            if type(rank) == "number" and rank > 0 then
                local entry = n.activeEntry and n.activeEntry.entryID or (n.entryIDs and n.entryIDs[1])
                local e = entry and T.GetEntryInfo(config, entry)
                local def = e and e.definitionID and T.GetDefinitionInfo(e.definitionID)
                local spell = def and def.spellID
                if spell and (TALENTS[spell] or DEFENSE_TALENTS[spell]) then out[spell] = rank end
            end
        end
    end
    return out
end

local function Ranks()
    if not ranks then
        local ok, out = pcall(ReadRanks)
        ranks = ok and out or {}
    end
    return ranks
end

-- Hit that doesn't come from gear, of `kind`, for profile `p`: your talents and
-- passives when p is your own class (the active talent set's, whichever of
-- your specs p is), else none.
local function NonGearHit(p, kind)
    if not (UnitClass and select(2, UnitClass("player")) == p.classFile) then return 0 end
    local n = 0
    for spell, rank in pairs(Ranks()) do
        local t = TALENTS[spell] -- nil for a defense talent (DEFENSE_TALENTS)
        if t and (not t.spec or t.spec == p.spec) then
            for _, part in ipairs(KIND_PARTS[kind]) do
                local values = t[part]
                if values then n = n + (values[math.min(rank, #values)] or 0) end
            end
        end
    end
    local Known = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
    if Known then
        for spell, src in pairs(PASSIVES) do
            if Known(spell) then n = n + Part(src, kind) end
        end
    end
    return n
end

---------------------------------------------------------------- contexts

-- The worn sets' hit bonus (Data/SetBonuses.lua: its plain "+1% hit" for p's
-- spec at the pieces in `gear`). Level 60 only, as the set values.
local function SetHit(p, gear, key)
    if not ns.SetOf then return 0 end
    local counts, seen = {}, {}
    for _, list in pairs(gear) do
        for _, w in ipairs(list) do
            local set = ns.SetOf[w.id]
            if set and not seen[w.id] then
                seen[w.id] = true
                counts[set] = (counts[set] or 0) + 1
            end
        end
    end
    local n = 0
    for set, count in pairs(counts) do
        local byClass = set.values[p.classFile]
        local byCount = byClass and byClass[p.spec]
        local at, value = 0, nil
        for k, v in pairs(byCount or {}) do
            if k <= count and k > at then at, value = k, v end
        end
        n = n + (value and value[key or "hitPct"] or 0)
    end
    return n
end

-- The entries of gear table `gear` (ns.GetEquipped's shape) an item put in slot
-- group `key` would replace by default: what's there; of a pair (rings,
-- trinkets) the one with less hit; for a two-hander (`twoHand`) both hands.
local function Replaced(gear, key, kind, twoHand)
    local list = gear[key] or {}
    if twoHand and key == "mainhand" then
        local out = {}
        for _, w in ipairs(list) do out[#out + 1] = w end
        for _, w in ipairs(gear.offhand or {}) do out[#out + 1] = w end
        return out
    end
    local pick
    for _, w in ipairs(list) do
        local h = ItemHit(w.item, kind)
        if not pick or h < ItemHit(pick.item, kind) then
            pick = w
        end
    end
    return { pick }
end

-- The hit context of profile `p` against gear table `gear` (worn, an equipment
-- set's, the best you own; nil: none, as for a class planned in the window),
-- or nil when its weights don't price hit against caps at its level (below
-- 60, or the spec's weights have no caps). { kinds, caps, below, over, total
-- = { [kind] = hit }, base = { [groupKey] = { [kind] = hit without what's
-- there } }, sig = text that tells contexts apart (the rankings' cache key) }.
function ns.HitContext(p, gear, setup)
    setup = setup or ns.WeightSetup(p)
    local kinds = ns.HitCapKinds(p.classFile, p.spec, p.level, setup, p.weights)
    if not kinds then return nil end
    local ctx = { kinds = kinds, caps = {}, total = {}, base = {},
                  below = ns.HitPctWeight(p.classFile, p.spec, p.level, setup, p.weights),
                  over = ns.HitPctOverWeight(p.classFile, p.spec, p.level, setup, p.weights) }
    if kinds.dropped then ctx.over = 0 end -- (a dual wielder's spec without dual wield: one cap, nothing past it)
    gear = gear or {}
    local setHit = SetHit(p, gear)
    for i, kind in ipairs(kinds) do
        ctx.caps[i] = ns.HIT_CAPS[kind]
        local n = NonGearHit(p, kind) + setHit
        for _, list in pairs(gear) do
            for _, w in ipairs(list) do n = n + ItemHit(w.item, kind) end
        end
        for _, list in pairs(gear) do
            for _, w in ipairs(list) do n = n + EnchantHit(w.link, kind) end
        end
        ctx.total[kind] = n
    end
    local sig = { table.concat(kinds, ","), ctx.below, ctx.over }
    for _, kind in ipairs(kinds) do sig[#sig + 1] = ctx.total[kind] end
    for _, g in ipairs(ns.SlotGroups) do
        for _, twoHand in ipairs(g.key == "mainhand" and { false, true } or { false }) do
            local key = twoHand and "twohand" or g.key
            local b = {}
            for _, kind in ipairs(kinds) do
                b[kind] = ctx.total[kind]
                for _, w in ipairs(Replaced(gear, g.key, kind, twoHand)) do
                    b[kind] = b[kind] - ItemHit(w.item, kind)
                end
                sig[#sig + 1] = b[kind]
            end
            ctx.base[key] = b
        end
    end
    ctx.sig = table.concat(sig, ":")
    return ctx
end

-- The hit context's base (hit without what's in the slot) for an item in slot
-- group `key`: "twohand" for a two-hander in the main hand.
function ns.HitBaseKey(item, key)
    return (key == "mainhand" and item and item.slot == 17) and "twohand" or key
end

-- `base` (per kind) with the hit of gear entries `replaced` taken off: the
-- hit you'd have without them.
function ns.HitBaseWithout(ctx, replaced)
    local b = {}
    for _, kind in ipairs(ctx.kinds) do
        b[kind] = ctx.total[kind]
        for _, w in ipairs(replaced) do b[kind] = b[kind] - ItemHit(w.item, kind) end
    end
    return b
end

-- What item `item`'s hit is worth on top of hit `base` ({ [kind] = hit }):
-- +1% at `below` up to the first cap, at `over` from there to the second (with
-- one cap: past it), nothing past the second. Gear hit is pooled, so each kind
-- gets the item's hit (and a ranged kind its ranged-only hit too).
function ns.HitScore(ctx, item, base)
    local k1, k2 = ctx.kinds[1], ctx.kinds[2]
    local h1 = ItemHit(item, k1)
    if h1 <= 0 then return 0 end
    local seg1 = math.max(0, math.min(h1, ctx.caps[1] - base[k1]))
    local seg2
    if k2 then
        local h2 = ItemHit(item, k2)
        seg2 = math.max(0, math.min(h2, ctx.caps[2] - base[k2]) - seg1)
    else
        seg2 = h1 - seg1
    end
    return seg1 * ctx.below + seg2 * ctx.over
end

-- The player's own hit per kind with gear table `gear` on, and each kind's cap,
-- for the window and the public API: { { kind, hit, cap }, ... } in the order
-- the caps are reached; nil when caps don't count for `p`.
function ns.HitStanding(p, gear)
    local ctx = ns.HitContext(p, gear)
    if not ctx then return nil end
    local out = {}
    for i, kind in ipairs(ctx.kinds) do out[i] = { kind = kind, hit = ctx.total[kind], cap = ctx.caps[i] } end
    return out
end

---------------------------------------------------------------- defense

-- Defense that never lets a raid boss land a critical strike: the game's own
-- DEFAULT_STATDEFENSE_TOOLTIP ("At 440 Defense, cannot be Critically Hit by
-- Raid Bosses (-5.60% Critical Strike chance)", build 70959, the dev /bis
-- hitprobe, 2026-11-23). Shown, not priced: without raid gear the Best in
-- slot lists come nowhere near it, and defense past it still adds avoidance.
ns.DEFENSE_CAP = 440

-- The specs that tank (their Defense line).
local TANKS = { WARRIOR = { protection = true }, PALADIN = { protection = true }, DRUID = { bear = true } }

-- Profile p's defense with gear table `gear` on, against the cap: { defense,
-- cap }, for a tank spec where caps count (ns.HitCapKinds: a weight bracket
-- that reaches 60), else nil. Base defense is 5 a level (the game's own,
-- UnitDefenseSkill, for your own class at your level); then gear, the sets
-- worn, Anticipation, enchants.
function ns.DefenseStanding(p, gear)
    if not (TANKS[p.classFile] and TANKS[p.classFile][p.spec]) then return nil end
    if not ns.HitCapKinds(p.classFile, p.spec, p.level, ns.WeightSetup(p), p.weights) then return nil end
    local mine = UnitClass and select(2, UnitClass("player")) == p.classFile
    local base = 5 * p.level
    if mine and UnitDefenseSkill and UnitLevel and UnitLevel("player") == p.level then
        local ok, b = pcall(UnitDefenseSkill, "player")
        if ok and type(b) == "number" and b > 0 then base = b end
    end
    local n = base + SetHit(p, gear or {}, "defrtng")
    for _, list in pairs(gear or {}) do
        for _, w in ipairs(list) do
            n = n + (w.item and w.item.stats and w.item.stats.defrtng or 0)
            local id = w.link and tonumber(w.link:match("item:%-?%d+:(%d+)") or "")
            local e = id and ENCHANTS[id]
            n = n + (e and e.d or 0)
        end
    end
    if mine then
        for spell, rank in pairs(Ranks()) do
            local values = DEFENSE_TALENTS[spell]
            if values then n = n + (values[math.min(rank, #values)] or 0) end
        end
    end
    return { defense = n, cap = ns.DEFENSE_CAP }
end

-- Talent changes: read the ranks again, and rank again where hit counts.
local events = CreateFrame("Frame")
for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_COMBAT_CONFIG_CHANGED",
                     "ACTIVE_TALENT_GROUP_CHANGED", "SPELLS_CHANGED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function()
    local before = ranks
    ranks = nil
    local after = Ranks()
    local same = before ~= nil
    for k, v in pairs(after) do same = same and before[k] == v end
    for k in pairs(before or {}) do same = same and after[k] ~= nil end
    if not same and before ~= nil and ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end)
