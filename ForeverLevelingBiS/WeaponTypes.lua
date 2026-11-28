local _, ns = ...
local L = ns.L

-- The weapon types each hand of a weapon setup takes, and the ranged slot:
-- the Weapons box's ticks (UI.lua), under its setups. Saved per character,
-- per class and spec:
--   ForeverLevelingBiSChar.weaponTypes = { ["CLASS:spec"] = {
--       [setup] = { [range] = { main = { [subclass] = true... }, off = {...} } },
--       ranged = { [subclass] = true... } } }
-- A hand with nothing saved takes the spec's default; one saved equal to the
-- default isn't kept. Specs whose abilities need a weapon type have level
-- ranges (SPEC_RANGES): Assassination 1-17, 18-39 and 40-60 (Ambush a
-- main-hand dagger, Mutilate one in each hand), Subtlety 1-17 and 18-60. The
-- ticks are saved per range, so a choice made at 12 doesn't undo Ambush's
-- dagger at 18; the box shows the range of the profile's level. The rest have
-- one range. The ranged slot is the same in every setup and range: saved once.
-- Types the character can't wield yet keep their tick (greyed in the box) and
-- count once it does (Scoring's Wields). A hand always keeps one type.
-- The off hand of the one-hander-and-shield setups ("shield", "held") offers
-- kinds instead, by inventory type: Shield (14, for the classes that carry
-- one) and Held (23, a held off-hand item); Protection's "shield" setup ticks
-- Shield only by default, every other both (Enhancement may hold a caster's
-- off-hand item with Flametongue: user, 11-26).
-- The defaults match HAND_TYPES in tools/statmodel/specs/rogue.py, which sims
-- those specs with daggers.
local WT = {}
ns.WeaponTypes = WT

local ONE_HAND = { 15, 7, 4, 13, 0 } -- dagger, sword, mace, fist weapon, axe
local TWO_HAND = { 8, 5, 1, 6, 10 } -- two-handed sword, mace and axe, polearm, staff
local RANGED = { 2, 3, 18, 16 } -- bow, gun, crossbow, thrown
local RANGED_TYPE = { [2] = true, [3] = true, [18] = true, [16] = true }
local DAGGER = { [15] = true }
local OFF_KINDS = { 14, 23 } -- shield, held in off hand (inventory types)
local SHIELD_ONLY = { [14] = true }
-- The "shield" setup's off hand by default, where it isn't both kinds.
local OFF_DEFAULT = { WARRIOR = { protection = SHIELD_ONLY }, PALADIN = { protection = SHIELD_ONLY } }
-- Where a spec's one-handers need a type, by level range: `from` the levels
-- a new range starts at, then each range's { hand = types }.
local SPEC_RANGES = {
    ROGUE = {
        assassination = { from = { 18, 40 }, [2] = { main = DAGGER }, [3] = { main = DAGGER, off = DAGGER } },
        subtlety      = { from = { 18 }, [2] = { main = DAGGER } },
    },
}
-- Ranged types a class takes unless ticked otherwise: hunters no Thrown
-- (bows, guns and crossbows use their ammo). Other classes every type.
local RANGED_DEFAULT = { HUNTER = { [2] = true, [3] = true, [18] = true } }

-- The type list for a hand that takes inventory types `slots`.
local function KindList(slots)
    if not slots then return nil end
    if slots[17] then return TWO_HAND end
    if slots[13] or slots[22] then return ONE_HAND end
    if slots[14] or slots[23] then return OFF_KINDS end
end

local proficient = {}
local function Proficient(classId)
    local set = proficient[classId]
    if not set then
        set = {}
        for _, sc in ipairs(ns.WeaponProficiencies[classId] or {}) do set[sc] = true end
        proficient[classId] = set
    end
    return set
end

-- The types hand `hand` ("main", "off" or "ranged") of setup `setup` offers
-- p's class, in the box's order (the off hand of a shield setup: its kinds,
-- Shield and Held); nil where there's no choice (a single type, a wand, a
-- held item for a class with no shield).
function WT.Types(p, setup, hand)
    local list
    if hand == "ranged" then
        list = RANGED
    else
        local set = ns.WeaponSetups[setup]
        list = set and KindList(set[hand])
    end
    if not list then return nil end
    local can, out = Proficient(p.classId), {}
    if list == OFF_KINDS then can = { [14] = ns.ShieldUser(p.classId), [23] = true } end
    for _, sc in ipairs(list) do
        if can[sc] then out[#out + 1] = sc end
    end
    return #out > 1 and out or nil
end

-- The level range p's level is in for its spec: its index, first and last
-- level, and whether the spec has more than one.
function WT.Range(p)
    local spec = SPEC_RANGES[p.classFile] and SPEC_RANGES[p.classFile][p.spec]
    local from = spec and spec.from or {}
    local i, lo = 1, 1
    for j, level in ipairs(from) do
        if p.level >= level then i, lo = j + 1, level end
    end
    return i, lo, from[i] and from[i] - 1 or ns.MAX_LEVEL, #from > 0
end

-- The spec's default types for the hand (nil: every type).
local function Default(p, setup, hand)
    if hand == "ranged" then return RANGED_DEFAULT[p.classFile] end
    local set = ns.WeaponSetups[setup]
    local list = KindList(set and set[hand])
    if list == OFF_KINDS then
        local by = setup == "shield" and OFF_DEFAULT[p.classFile]
        return by and by[p.spec]
    end
    if list ~= ONE_HAND then return nil end
    local spec = SPEC_RANGES[p.classFile] and SPEC_RANGES[p.classFile][p.spec]
    local range = spec and spec[(WT.Range(p))]
    return range and range[hand]
end

local function Store(p, create)
    local db = ns.charDB
    if not db then return nil end
    if not db.weaponTypes then
        if not create then return nil end
        db.weaponTypes = {}
    end
    local key = p.classFile .. ":" .. tostring(p.spec)
    local s = db.weaponTypes[key]
    if not s and create then
        s = {}
        db.weaponTypes[key] = s
    end
    return s
end

local function Saved(p, setup, hand)
    local s = Store(p)
    if not s then return nil end
    if hand == "ranged" then return s.ranged end
    local ranges = s[setup]
    local r = ranges and ranges[(WT.Range(p))]
    return r and r[hand]
end

-- The hand's ticked types as a set, from the saved ticks or the default
-- (never none), and whether they're saved; nil for a hand with no choice.
function WT.Ticked(p, setup, hand)
    local types = WT.Types(p, setup, hand)
    if not types then return nil end
    local saved = Saved(p, setup, hand)
    local base = saved or Default(p, setup, hand)
    local out = {}
    for _, sc in ipairs(types) do
        if not base or base[sc] then out[sc] = true end
    end
    if not next(out) then
        for _, sc in ipairs(types) do out[sc] = true end
    end
    return out, saved ~= nil
end

local function SameSet(a, b, types)
    for _, sc in ipairs(types) do
        if (a[sc] == true) ~= (b[sc] == true) then return false end
    end
    return true
end

-- Every write goes through Put, Reset or ns.SetWeaponSetupPref: they start
-- ns.HandTypes's memo over.
local generation = 0

-- Saves `ticked` for the hand (nil, or the default's: nothing saved).
local function Put(p, setup, hand, ticked)
    local types = WT.Types(p, setup, hand)
    if not types then return end
    local base = {}
    local default = Default(p, setup, hand)
    for _, sc in ipairs(types) do
        if not default or default[sc] then base[sc] = true end
    end
    if ticked and SameSet(ticked, base, types) then ticked = nil end
    local copy
    if ticked then
        copy = {}
        for _, sc in ipairs(types) do copy[sc] = ticked[sc] or nil end
    end
    local s = Store(p, copy ~= nil)
    generation = generation + 1
    if not s then return end
    if hand == "ranged" then
        s.ranged = copy
    else
        local range = (WT.Range(p))
        s[setup] = s[setup] or {}
        local r = s[setup][range] or {}
        r[hand] = copy
        s[setup][range] = next(r) and r or nil
        if not next(s[setup]) then s[setup] = nil end
    end
    if not next(s) then
        ns.charDB.weaponTypes[p.classFile .. ":" .. tostring(p.spec)] = nil
        if not next(ns.charDB.weaponTypes) then ns.charDB.weaponTypes = nil end
    end
end

-- Ticks or unticks type `sc` in the hand. The last ticked type stays: false then.
function WT.Toggle(p, setup, hand, sc)
    local ticked = WT.Ticked(p, setup, hand)
    if not ticked then return false end
    if ticked[sc] then
        local n = 0
        for _ in pairs(ticked) do n = n + 1 end
        if n <= 1 then return false end
        ticked[sc] = nil
    else
        ticked[sc] = true
    end
    Put(p, setup, hand, ticked)
    return true
end

-- The box's Default: the setup's hands (in the range of p's level) and the
-- ranged slot back to the spec's defaults.
function WT.Reset(p, setup)
    for _, hand in ipairs({ "main", "off", "ranged" }) do Put(p, setup, hand, nil) end
end

-- Whether the box shows the spec's defaults for the setup.
function WT.IsDefault(p, setup)
    for _, hand in ipairs({ "main", "off", "ranged" }) do
        if WT.Types(p, setup, hand) and Saved(p, setup, hand) then return false end
    end
    return true
end

-- What setup `setup`'s hand `hand` (or "ranged") takes for profile `p`: a set
-- of weapon subclasses, nil for any. A setup the box shows (one the spec
-- plays: ns.WeaponSetupOptions) has its own ticks; one it doesn't (the
-- tooltip judging a weapon the spec's setups don't hold, in another the class
-- can) takes the chosen setup's ticks for that kind of weapon. Memoized per
-- profile table until the ticks or the chosen setup change.
local function Allowed(p, setup, hand)
    local own = hand == "ranged"
    if not own then
        for _, key in ipairs(ns.WeaponSetupOptions(p)) do
            if key == setup then own = true end
        end
    end
    if own then
        local types = WT.Types(p, setup, hand)
        local ticked = types and WT.Ticked(p, setup, hand)
        if not ticked then return nil end
        for _, sc in ipairs(types) do
            if not ticked[sc] then return ticked end
        end
        return nil
    end
    local list = KindList(ns.WeaponSetups[setup] and ns.WeaponSetups[setup][hand])
    if not list then return nil end
    local chosen = ns.GetWeaponSetupPref(p)
    local union, any = {}, false
    for _, h in ipairs({ "main", "off" }) do
        if KindList(ns.WeaponSetups[chosen][h]) == list then
            local t = ns.HandTypes(p, chosen, h)
            if not t then return nil end
            for sc in pairs(t) do union[sc] = true end
            any = true
        end
    end
    return any and union or nil
end

local memo = setmetatable({}, { __mode = "k" })
function ns.HandTypes(p, setup, hand)
    local m = memo[p]
    if not m or m.generation ~= generation then
        m = { generation = generation }
        memo[p] = m
    end
    local key = table.concat({ setup or "", hand, p.classFile, tostring(p.spec), p.level, tostring(p.setup) }, ":")
    local v = m[key]
    if v == nil then
        v = Allowed(p, setup, hand) or false
        m[key] = v
    end
    return v or nil
end

-- Whether `item` is a ranged weapon of a type the ranged slot doesn't take
-- (its tick off: a hunter's Thrown by default). Wands aren't ticked: never.
function ns.RangedTypeOff(item, p)
    if item.class ~= 2 or not ns.RANGED_INV[item.slot] or not RANGED_TYPE[item.subclass] then return false end
    local types = ns.HandTypes(p, "ranged", "ranged")
    return types ~= nil and not types[item.subclass]
end

-- Whether `item` is a weapon (or shield, or held item) of a type p's chosen
-- setup takes in no hand that holds it, or a ranged one the ranged slot doesn't take: the Weapons
-- box left it out. (A weapon the setup doesn't hold at all, a two-hander for
-- a rogue, isn't: that's no type's doing.)
function WT.Off(item, p)
    if item.class ~= 2 and item.slot ~= 14 and item.slot ~= 23 then return false end
    if ns.RANGED_INV[item.slot] then return ns.RangedTypeOff(item, p) end
    local chosen = ns.GetWeaponSetupPref(p)
    local set, holds = ns.WeaponSetups[chosen], false
    for _, hand in ipairs({ "main", "off" }) do
        if set[hand] and set[hand][item.slot] then
            holds = true
            if ns.SetupFits(p, chosen, hand, item) then return false end
        end
    end
    return holds
end

local function SetText(t)
    if not t then return "*" end
    local keys = {}
    for sc in pairs(t) do keys[#keys + 1] = sc end
    table.sort(keys)
    return table.concat(keys, ",")
end

-- What the rankings of setup `setup` depend on in the ticks (Scoring's
-- PoolKey, BagMarks' Signature).
function WT.Key(p, setup)
    return SetText(ns.HandTypes(p, setup, "main")) .. "/" .. SetText(ns.HandTypes(p, setup, "off")) .. "/"
        .. SetText(ns.HandTypes(p, "ranged", "ranged"))
end

---------------------------------------------------------------- the box

-- Whether the hand offers the off-hand kinds (Shield, Held), not weapon types.
local function Kinds(setup, hand)
    local set = hand ~= "ranged" and ns.WeaponSetups[setup]
    return set and KindList(set[hand]) == OFF_KINDS or false
end

-- A type's name in the box: a weapon type's ("Dagger"), or an off-hand kind's.
local function TypeLabel(setup, hand, sc)
    if Kinds(setup, hand) then return sc == 14 and L["Shield"] or L["Held"] end
    return ns.WeaponTypeLabel(sc)
end

local function HandTitle(setup, hand)
    if hand == "ranged" then return L["Ranged"] end
    if hand == "off" then return L["Off Hand"] end
    return setup == "twohand" and L["Two-Hand"] or L["Main Hand"]
end

-- The Weapons box's list for profile `p`: its setups (the chosen one
-- selected; Dual Wield greyed with its level before then), then a group per
-- hand of the chosen setup and one for the ranged slot, their types as ticks
-- (greyed with the level they open at), and the Default button at its foot
-- (W.ShowPopup draws them in the theme's look). Values: a setup key,
-- "type:<hand>:<subclass>", "default". `label(key)` gives a setup's text,
-- `short(key)` the box's.
function WT.BoxOptions(p, label, short)
    local pref = ns.GetWeaponSetupPref(p)
    local out, have = {}, {}
    for _, key in ipairs(ns.WeaponSetupOptions(p)) do
        have[key] = true
        out[#out + 1] = { text = label(key), short = short(key), value = key, selected = key == pref }
    end
    local dw = ns.DualWieldLevel(p.classId)
    for _, key in ipairs(ns.SpecSetups(p.classFile, p.spec)) do
        if key == "dualwield" and not have[key] and dw and p.level < dw then
            out[#out + 1] = { text = label(key), value = key, disabled = true, tag = tostring(dw) }
        end
    end
    local _, lo, hi, ranges = WT.Range(p)
    local any = false
    for _, hand in ipairs({ "main", "off", "ranged" }) do
        local types = WT.Types(p, pref, hand)
        if types then
            any = true
            local note = hand ~= "ranged" and ranges and string.format(L["Levels %d-%d"], lo, hi) or nil
            out[#out + 1] = { header = HandTitle(pref, hand), note = note }
            local ticked = WT.Ticked(p, pref, hand)
            local kinds = Kinds(pref, hand)
            for _, sc in ipairs(types) do
                local from = not kinds and ns.WieldsFrom(p, sc) or nil
                out[#out + 1] = { check = true, checked = ticked[sc] == true, text = TypeLabel(pref, hand, sc),
                                  value = "type:" .. hand .. ":" .. sc, keep = true, dim = from ~= nil,
                                  tag = from and tostring(from) or nil }
            end
        end
    end
    if any then
        out[#out + 1] = { button = true, text = L["Default"], value = "default", keep = true,
                          disabled = WT.IsDefault(p, pref) }
    end
    return out
end

-- Acts on a pick from the box's list: ticks a type, resets to Default (true
-- then: the window ranks again, the list stays open), or picks setup
-- `value`: WT.ChooseSetup (false).
function WT.BoxPick(p, value)
    local hand, sc = tostring(value):match("^type:(%a+):(%d+)$")
    if hand then
        WT.Toggle(p, ns.GetWeaponSetupPref(p), hand, tonumber(sc))
        return true
    end
    if value == "default" then
        WT.Reset(p, ns.GetWeaponSetupPref(p))
        return true
    end
    return false
end

-- Switches p's weapon setup to `key`, then done(). Where the two setups keep
-- their own stat weight profiles (Enhancement, Survival (melee), warriors:
-- WeightProfiles.lua) and a profile of your own ranks in the one you leave,
-- it asks first, by `anchor`: Cancel, Copy profile (a copy of it, with all its
-- level ranges, made the new setup's pick) or Switch.
function WT.ChooseSetup(p, key, anchor, done)
    local cur = ns.GetWeaponSetupPref(p)
    local WP = ns.WeightProfiles
    local function Switch()
        ns.SetWeaponSetupPref(p, key)
        done()
    end
    if key == cur or WP.Key(p.classFile, p.spec, cur) == WP.Key(p.classFile, p.spec, key) then return Switch() end
    local prof = WP.Resolve(p.classFile, p.spec, cur)
    if not prof then return Switch() end
    local other = WP.Resolve(p.classFile, p.spec, key)
    local accent = ns.Theme.AccentHex()
    local text = string.format(L["Your stat weights %s are for %s. %s uses %s."], accent .. prof.name .. "|r",
        ns.SetupName(p.classFile, p.spec, cur), ns.SetupName(p.classFile, p.spec, key),
        accent .. (other and other.name or L["Default"]) .. "|r")
    ns.Widgets.Ask(anchor, text, L["Cancel"], L["Copy profile"], L["Switch"], nil, function()
        local copy = WP.Create(p.classFile, p.spec, key, prof.name, WP.CopyBrackets(prof.brackets), prof.icon)
        WP.Pick(p.classFile, p.spec, key, copy.id)
        Switch()
    end, Switch)
end

-- A setup change starts the memo over too (a setup the box doesn't show
-- takes the chosen one's ticks).
local SetPref = ns.SetWeaponSetupPref
function ns.SetWeaponSetupPref(...)
    generation = generation + 1
    return SetPref(...)
end
