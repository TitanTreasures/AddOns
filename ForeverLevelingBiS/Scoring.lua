local _, ns = ...
local L = ns.L

-- Character slots and the inventoryTypes that can go in them. Main hand and
-- off hand are filled per weapon setup (see ns.WeaponSetups), not from `inv`.
-- `equip` lists the character's inventory slot ids (GetInventoryItemID).
ns.SlotGroups = {
    { key = "head",     label = L["Head"],      inv = { [1] = true }, equip = { 1 } },
    { key = "neck",     label = L["Neck"],      inv = { [2] = true }, equip = { 2 } },
    { key = "shoulder", label = L["Shoulder"],  inv = { [3] = true }, equip = { 3 } },
    { key = "back",     label = L["Back"],      inv = { [16] = true }, equip = { 15 } },
    { key = "chest",    label = L["Chest"],     inv = { [5] = true, [20] = true }, equip = { 5 } },
    { key = "wrist",    label = L["Wrist"],     inv = { [9] = true }, equip = { 9 } },
    { key = "hands",    label = L["Hands"],     inv = { [10] = true }, equip = { 10 } },
    { key = "waist",    label = L["Waist"],     inv = { [6] = true }, equip = { 6 } },
    { key = "legs",     label = L["Legs"],      inv = { [7] = true }, equip = { 7 } },
    { key = "feet",     label = L["Feet"],      inv = { [8] = true }, equip = { 8 } },
    { key = "finger",   label = L["Finger"],    inv = { [11] = true }, slots = 2, equip = { 11, 12 } },
    { key = "trinket",  label = L["Trinket"],   inv = { [12] = true }, slots = 2, equip = { 13, 14 } },
    { key = "mainhand", label = L["Main Hand"], weapon = true, equip = { 16 } },
    { key = "offhand",  label = L["Off Hand"],  weapon = true, equip = { 17 } },
    { key = "ranged",   label = L["Ranged"],    inv = { [15] = true, [25] = true, [26] = true, [28] = true }, equip = { 18 } },
}

ns.SourceTypes = { "quest", "drop", "crafted", "boe", "vendor", "pvp" }
ns.SourceLabels = { quest = L["Quest"], drop = L["Dungeon"], crafted = L["Crafted"], boe = L["BoE"],
    vendor = L["Vendor"], pvp = L["PvP"] }

-- Sources (Settings' Filters, for all characters): whether each source type
-- counts at all (ns.db[type] = false when off: quest, drop, crafted, boe,
-- vendor), and with BoE items green (boeUncommon), blue (boeRare) and purple ones (boeEpic) and the
-- dungeons' own (boeDungeon), which count as BoE only, not as dungeon drops
-- (UsableSources), and vendors' reputation gear (vendorRep). All on by
-- default but PvP (ns.db.pvp = true when on).
ns.SourceOffByDefault = { pvp = true }
function ns.SourceOn(sourceType)
    if ns.SourceOffByDefault[sourceType] then return ns.db[sourceType] == true end
    return ns.db[sourceType] ~= false
end

-- The data files every vendor as "vendor"; PvP gear gets a source type of its
-- own ("pvp"): what costs Honor (and a battleground's marks), needs a
-- battleground faction's standing, or is sold by Alterac Valley's
-- quartermasters (Classic's Frostwolf and Stormpike gear, no standing in the data).
local HONOR = 1792
local PVP_FACTIONS = { [509] = true, [510] = true, [729] = true, [730] = true, [889] = true, [890] = true }
local PVP_VENDORS = { [13216] = true, [13217] = true, [13218] = true, [13219] = true }
-- Reputations only one side can earn, whoever sells their gear (the data
-- doesn't always know the vendor's side: Bryanna Embreeze). 1 Alliance, 2 Horde.
local REP_SIDE = { [2798] = 2, [2799] = 1, [509] = 1, [510] = 2, [729] = 2, [730] = 1, [889] = 2, [890] = 1 }
-- A starting zone's vendors count only for the races born there (by zone:
-- Elwynn Forest, Dun Morogh, Teldrassil, Durotar, Mulgore, Tirisfal Glades,
-- the Skyborne's Zephras Isle), but not the Darkmoon Faire's, who only visit
-- (Lhara in Mulgore, Gelvas Grimegate).
local START_ZONE_RACES = { [12] = { [1] = true }, [1] = { [3] = true, [7] = true }, [141] = { [4] = true },
    [14] = { [2] = true, [8] = true }, [215] = { [6] = true }, [85] = { [5] = true },
    [16593] = { [95] = true, [96] = true } }
local VISITING_VENDORS = { [14846] = true, [14828] = true }
local function BornThere(s, p)
    local races = START_ZONE_RACES[s.zoneId]
    return not races or VISITING_VENDORS[s.npcId] or races[p.raceId] == true
end
local function IsPvP(s)
    if PVP_FACTIONS[s.repFaction] or PVP_VENDORS[s.npcId] then return true end
    for _, c in ipairs(s.costs or {}) do
        if c.currency == HONOR then return true end
    end
    return false
end
for _, item in pairs(ns.Items or {}) do
    for _, s in ipairs(item.sources or {}) do
        if s.type == "vendor" and IsPvP(s) then s.type = "pvp" end
    end
end

-- The reputation a vendor's item needs (s.repStanding: 0 Hated .. 7 Exalted):
-- its standing's name (the game's) and whether you have it (not when the game
-- doesn't know the faction yet); nil when it needs none.
function ns.VendorStanding(s)
    if not (s.repFaction and s.repStanding) then return nil end
    local label = _G["FACTION_STANDING_LABEL" .. (s.repStanding + 1)] or tostring(s.repStanding)
    local data = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(s.repFaction)
    local reaction = data and data.reaction
    if not reaction and GetFactionInfoByID then reaction = select(3, GetFactionInfoByID(s.repFaction)) end
    return label, (reaction or 0) >= s.repStanding + 1
end

-- Whether a quest source is left out by Quest's Dungeon quests switch
-- (ns.db.questDungeon = false when off): a quest the game's quest log files
-- as a Dungeon quest, for those who only play in the open world.
local function DungeonQuestOff(s)
    if ns.db.questDungeon ~= false then return false end
    local q = ns.Quests and ns.Quests[s.id]
    return q ~= nil and q.type == "Dungeon"
end

local function BoEAllowed(s, item)
    local db = ns.db
    if db.boe == false or (s.dungeon and db.boeDungeon == false) then return false end
    local quality = item.quality or 2
    return not ((quality <= 2 and db.boeUncommon == false) or (quality == 3 and db.boeRare == false)
        or (quality >= 4 and db.boeEpic == false))
end

-- How the hands are filled. inventoryType 13 one-hand, 17 two-hand, 21 main
-- hand only, 22 off hand only (weapon), 14 shield, 23 held in off hand.
-- An off-hand weapon's DPS is weighed with ohDps (ns.OffDpsWeight).
-- "held" takes a shield too (for the classes that carry one): a caster's or
-- healer's off hand counts the same either way. "shield" takes a held item
-- too, but Protection's Weapons box ticks only Shield by default
-- (WeaponTypes.lua: the off hand's kinds, Shield and Held), and Enhancement's
-- both: there it reads "1H + off-hand" (ns.SetupName).
ns.WeaponSetups = {
    twohand   = { label = L["Two-hander"],    main = { [17] = true } },
    dualwield = { label = L["Dual wield"],    main = { [13] = true, [21] = true }, off = { [13] = true, [22] = true } },
    shield    = { label = L["1H + shield"],   main = { [13] = true, [21] = true }, off = { [14] = true, [23] = true } },
    held      = { label = L["1H + off-hand"], main = { [13] = true, [21] = true }, off = { [14] = true, [23] = true } },
    onehand   = { label = L["One-hander"],    main = { [13] = true, [21] = true } }, -- when no other setup takes a one-hander
}

-- Setups each spec may use; the first one is the default. Each setup is
-- ranked on its own, with its own best (a caster or healer picks between a
-- one-hander and off hand, and a two-hander, as melee specs do).
local SPEC_SETUPS = {
    WARRIOR = { arms = { "twohand" }, fury = { "dualwield" }, protection = { "shield" } },
    PALADIN = { holy = { "held", "twohand" }, protection = { "shield" }, retribution = { "twohand" } },
    HUNTER  = { beastmastery = { "twohand", "dualwield" }, marksmanship = { "twohand", "dualwield" },
                survival = { "twohand", "dualwield" }, survivalmelee = { "twohand", "dualwield" } },
    ROGUE   = { assassination = { "dualwield" }, combat = { "dualwield" }, subtlety = { "dualwield" } },
    PRIEST  = { discipline = { "twohand", "held" }, holy = { "twohand", "held" }, shadow = { "twohand", "held" } },
    SHAMAN  = { elemental = { "held", "twohand" }, enhancement = { "twohand", "shield" },
                restoration = { "held", "twohand" } },
    MAGE    = { arcane = { "twohand", "held" }, fire = { "twohand", "held" }, frost = { "twohand", "held" } },
    WARLOCK = { affliction = { "twohand", "held" }, demonology = { "twohand", "held" },
                destruction = { "twohand", "held" } },
    DRUID   = { balance = { "twohand", "held" }, feral = { "twohand", "held" }, bear = { "twohand", "held" },
                restoration = { "twohand", "held" } },
}

-- The weapon types each hand and the ranged slot take (the Weapons box's
-- ticks, with the spec's defaults: a Subtlety rogue's main-hand dagger from
-- 18, a hunter's ranged without Thrown) are WeaponTypes.lua's.

-- Dual Wield levels from the client's skill table (warrior 20, hunter 20, rogue 10).
-- Shamans can't dual wield on Forever (no talent or trainer spell for it).
local DUAL_WIELD_LEVEL = { [1] = 20, [3] = 20, [4] = 10 }
-- Weapon masters teach a character's other weapon types from this level (one
-- ns.WeaponTrainLevels lists from its own: Polearms 20). Before it, a character
-- wields the types its race and class start with (ns.StartingWeapons) and the
-- ones it has learned since (p.weaponSkills): no staff for a level 5 hunter.
local TRAIN_LEVEL = 10
local SHIELD_USERS = { [1] = true, [2] = true, [7] = true }
local TWO_HAND_SUBCLASSES = { 1, 5, 6, 8, 10 } -- 2H axe, 2H mace, polearm, 2H sword, staff

local RANGED_INV = { [15] = true, [25] = true, [26] = true }
local RELIC_INV = 28
local RELIC_OWNER = { [7] = 2, [8] = 11, [9] = 7 } -- libram: paladin, idol: druid, totem: shaman
-- Classes whose ranged slot only ever holds a relic.
local RELIC_CLASSES = { [2] = true, [7] = true, [11] = true }
ns.RANGED_INV, ns.TRAIN_LEVEL = RANGED_INV, TRAIN_LEVEL

-- Slot label for the character: the ranged slot reads "Relic" for relic classes.
function ns.GroupLabel(g, p)
    if g.key == "ranged" and p and RELIC_CLASSES[p.classId] then return L["Relic"] end
    return g.label
end
-- Classic rule: plate/mail users wear one tier lower before this level.
-- Unverified on Forever.
local ARMOR_UPGRADE_LEVEL = 40
ns.ARMOR_UPGRADE_LEVEL = ARMOR_UPGRADE_LEVEL
local FACTION_SIDE = { Alliance = 1, Horde = 2 }
-- Dungeons inside one faction's city or land, by zone: their drops count for
-- that faction only (their BoE drops still count for both, from the AH).
-- Hall of Thanes and The Stockade Alliance, Ragefire Chasm Horde.
local DUNGEON_SIDE = { [16919] = 1, [717] = 1, [2437] = 2 }
-- How far above the player's level a quest may be and still count: by default
-- 3 (orange quests); Settings' Filters, for all characters, set 0 to
-- QUEST_ABOVE_MAX (ns.db.questAbove), or any level (ns.db.questAnyLevel: from
-- the quest's required level).
local QUEST_LEVEL_MARGIN = 3
ns.QUEST_ABOVE, ns.QUEST_ABOVE_MAX = QUEST_LEVEL_MARGIN, 10

-- The levels above yours a quest may be, No limit aside.
function ns.QuestAbove()
    return ns.db.questAbove or QUEST_LEVEL_MARGIN
end

local function QuestMargin()
    if ns.db.questAnyLevel then return math.huge end
    return ns.QuestAbove()
end
-- Look-ahead upgrades must beat the item they replace by this share (skips sidegrades).
local MIN_UPGRADE_GAIN = 0.03

local band = bit.band

local function HasBit(mask, index)
    if index > 32 then return false end
    return band(mask % 4294967296, 2 ^ (index - 1)) ~= 0 -- bit.band is 32-bit
end

-- Wowhead race masks: bit id-1 for the Classic races, bit 32 (2^32) for High
-- Order Skyborne (95) and bit 33 for Windshaper Skyborne (96), as its quest
-- pages show. Besides its own bit, a Skyborne race passes a mask that includes
-- every Classic race of the player's faction (faction-wide masks often leave
-- it out).
local SKYBORNE_BIT = { [95] = 4294967296, [96] = 8589934592 }
local FACTION_RACES = { Alliance = 77, Horde = 178 } -- 1+4+8+64 / 2+16+32+128

local function RaceAllowed(mask, raceId, faction)
    if raceId <= 32 then return HasBit(mask, raceId) end
    local own = SKYBORNE_BIT[raceId]
    if own and math.floor(mask / own) % 2 == 1 then return true end
    local classic = FACTION_RACES[faction]
    return classic ~= nil and band(mask % 4294967296, classic) == classic
end

-- Miscellaneous weapons (the Skinning Knife) need no weapon skill: every class
-- wields them.
local MISC_WEAPON = 14

local weaponSets = {}
local function CanUseWeapon(classId, subclass)
    if subclass == MISC_WEAPON then return true end
    local set = weaponSets[classId]
    if not set then
        set = {}
        for _, sc in ipairs(ns.WeaponProficiencies[classId] or {}) do set[sc] = true end
        weaponSets[classId] = set
    end
    return set[subclass] == true and subclass ~= 20 -- 20 = fishing pole
end

-- Whether the character wields weapon type `subclass` at its level: one its
-- class can use, known from the start, learned, or taught by then (TRAIN_LEVEL).
local function Wields(p, subclass)
    if not CanUseWeapon(p.classId, subclass) then return false end
    if subclass == MISC_WEAPON or (p.weaponSkills and p.weaponSkills[subclass]) then return true end
    local start = ns.StartingWeapons and ns.StartingWeapons[p.raceId]
    start = start and start[p.classId]
    if not start then return true end -- (no data for the race and class)
    for _, sc in ipairs(start) do
        if sc == subclass then return true end
    end
    return p.level >= math.max(TRAIN_LEVEL, ns.WeaponTrainLevels and ns.WeaponTrainLevels[subclass] or 0)
end
ns.Wields = Wields

-- The level from which the character wields weapon type `subclass` (the
-- Weapons box's greyed types say it), nil when it does now or its class never does.
function ns.WieldsFrom(p, subclass)
    if not CanUseWeapon(p.classId, subclass) or Wields(p, subclass) then return nil end
    return math.max(TRAIN_LEVEL, ns.WeaponTrainLevels and ns.WeaponTrainLevels[subclass] or 0)
end

-- The level from which the class dual wields, nil for one that never does.
function ns.DualWieldLevel(classId)
    return DUAL_WIELD_LEVEL[classId]
end

local function MaxArmor(classId, level)
    local max = ns.ArmorProficiencies[classId] or 1
    if max >= 3 and level < ARMOR_UPGRADE_LEVEL then max = max - 1 end
    return max
end

-- Class armor only (armor purists): the class's own armor type and nothing
-- lighter, e.g. mail for a warrior before 40 and plate from then on.
local function IsLighterArmorAt(item, classId, level)
    local sc = item.subclass
    return item.class == 4 and item.slot ~= 16 and sc >= 1 and sc < MaxArmor(classId, level)
end

function ns.IsLighterArmor(item, p)
    return IsLighterArmorAt(item, p.classId, p.level)
end

-- Why this character can't equip the item (ignoring its required level):
-- "class", "race", "skill" (a profession rank) or "type" (weapon, armor,
-- shield or relic type); nil when it can. Only the armor type, the weapon
-- types not learned yet (Wields) and off-hand weapons (Dual Wield) depend on
-- the character's level.
function ns.EquipProblem(item, p)
    if item.classMask and not HasBit(item.classMask, p.classId) then return "class" end
    if item.raceMask and not RaceAllowed(item.raceMask, p.raceId, p.faction) then return "race" end
    if item.reqSkill and (p.professions[item.reqSkill] or 0) < (item.reqSkillRank or 0) then return "skill" end
    if item.class == 2 then
        if item.slot == 22 and p.level < (DUAL_WIELD_LEVEL[p.classId] or math.huge) then return "type" end
        return not Wields(p, item.subclass) and "type" or nil
    end
    local sc = item.subclass
    -- cloaks; misc (0) and Wowhead's negative jewelry subclasses (-2 ring, -3 neck, -4 trinket)
    if item.slot == 16 or sc <= 0 then return nil end
    if sc == 6 then return not SHIELD_USERS[p.classId] and "type" or nil end
    if RELIC_OWNER[sc] then return RELIC_OWNER[sc] ~= p.classId and "type" or nil end
    if sc >= 1 and sc <= 4 then return sc > MaxArmor(p.classId, p.level) and "type" or nil end
    return "type"
end

-- Can this character equip the item at all (ignoring its required level)?
local function CanEquip(item, p)
    return ns.EquipProblem(item, p) == nil
end
ns.CanEquip = CanEquip

-- The level from which the character can wear the item, its required level
-- aside: its own level, else the one that lifts what stops it (a weapon type
-- taught by then, Dual Wield, mail and plate); nil when none does.
function ns.WearLevel(item, p)
    local levels = { p.level, TRAIN_LEVEL, ARMOR_UPGRADE_LEVEL, DUAL_WIELD_LEVEL[p.classId] }
    for _, level in pairs(ns.WeaponTrainLevels or {}) do levels[#levels + 1] = level end
    table.sort(levels)
    for _, level in ipairs(levels) do
        if level >= p.level and CanEquip(item, setmetatable({ level = level }, { __index = p })) then return level end
    end
end

-- Whether the quest (a quest source or an ns.Quests entry) is open to the
-- character's faction, class and race.
local function QuestOpen(q, p)
    local side = FACTION_SIDE[p.faction]
    if q.side and q.side ~= 3 and side and q.side ~= side then return false end
    if q.reqClass and q.reqClass > 0 and not HasBit(q.reqClass, p.classId) then return false end
    if q.reqRace and q.reqRace > 0 and not RaceAllowed(q.reqRace, p.raceId, p.faction) then return false end
    return true
end

-- The level from which UsableSources lets a source through. A low-level reward
-- can come from a high-level quest (Forever lowered many reward requirements),
-- so a quest also has to be doable: within QuestMargin of its level, never
-- before its required level. A minLevel (a manual fix for easy quests, e.g. In
-- Nightmares, or ones behind a higher-level prerequisite, e.g. The Fury Runs
-- Deep) is the level it is doable from at the default margin, so it moves
-- with the setting as the quest's level does.
-- A craft counts from the level its skill rank can be trained at (Classic's
-- trainer tiers: Journeyman 10, Expert 20, Artisan 35), so a level 5 isn't
-- shown an Engineering 250 cloak with no required level.
local function CraftLevel(skill)
    if not skill or skill <= 75 then return 0 end
    return skill <= 150 and 10 or skill <= 225 and 20 or 35
end

-- The lowest level of the dungeon (or wing) a drop source is in, 0 when unknown.
local dungeonLevels
local function DungeonLevel(s)
    if not dungeonLevels then
        dungeonLevels = {}
        for _, d in ipairs(ns.Dungeons or {}) do
            local zone = dungeonLevels[d.zoneId] or {}
            dungeonLevels[d.zoneId] = zone
            zone[d.name] = d.minLevel
            if d.minLevel then zone[1] = math.min(zone[1] or d.minLevel, d.minLevel) end
        end
    end
    local zone = dungeonLevels[s.zoneId]
    return zone and (zone[s.zone] or zone[1]) or 0
end

-- The lowest level of an open-world zone (ns.Zones), 0 for a city or when unknown.
local zoneLevels
local function ZoneLevel(zoneId)
    if not zoneLevels then
        zoneLevels = {}
        for _, z in ipairs(ns.Zones or {}) do
            if not (z.dungeon or z.raid) then zoneLevels[z.id] = z.minLevel end
        end
    end
    return zoneLevels[zoneId] or 0
end

local function QuestLevel(s)
    local level = s.minLevel and (s.minLevel + QUEST_LEVEL_MARGIN) or s.level or 0
    return math.max(s.reqLevel or 0, level - QuestMargin())
end

-- A dungeon drop needs no more than its item's required level, but a few have
-- none (the Temple of Atal'Hakkar's Hakkari Shroud, item level 51): those
-- count from their dungeon's lowest level. A vendor's item with none counts
-- from its zone's lowest level (Gorn One Eye's Furbolg Medicine Pouch in
-- Felwood), so a level 15 isn't shown a level 51 trinket.
local function SourceLevel(s, item)
    if s.type == "crafted" then return CraftLevel(s.skill) end
    if s.type == "drop" then return (item and (item.reqLevel or 0) == 0) and DungeonLevel(s) or 0 end
    if s.type == "vendor" or s.type == "pvp" then
        if not item or (item.reqLevel or 0) > 0 then return 0 end
        return ZoneLevel(s.zoneId)
    end
    if s.type ~= "quest" then return 0 end
    return QuestLevel(s)
end

-- The item's sources this character can actually obtain, whatever the
-- Sources filters say (FilterOn adds those). A dungeon's BoE drop counts as
-- BoE only: its BoE source (s.dungeon) stands for its drop source (s.boe). A
-- bind-on-pickup craft (s.bop) counts only for your own professions
-- (ns.HasProfession); others can be bought from a crafter. A vendor (or PvP
-- vendor) counts only on its own side, a starting zone's only for the races
-- born there (BornThere), and whatever standing it asks for: you can still
-- earn that (the row shows it). Always a new list.
local function OpenSources(item, p, maxLevel)
    local out, boe = {}, false
    for _, s in ipairs(item.sources) do
        if s.type == "boe" then boe = true end
    end
    for _, s in ipairs(item.sources) do
        if s.type == "vendor" or s.type == "pvp" then
            local side, theirs = FACTION_SIDE[p.faction], s.side or REP_SIDE[s.repFaction]
            if not (theirs and side and theirs ~= side) and BornThere(s, p) and SourceLevel(s, item) <= maxLevel then
                out[#out + 1] = s
            end
        elseif s.type == "quest" then
            if SourceLevel(s) <= maxLevel and QuestOpen(s, p) then out[#out + 1] = s end
        elseif s.type == "boe" then
            out[#out + 1] = s
        elseif s.type == "crafted" then
            if SourceLevel(s) <= maxLevel and not (s.bop and not ns.HasProfession(p, ns.ProfessionId(s.profession))) then
                out[#out + 1] = s
            end
        elseif s.type == "drop" and DUNGEON_SIDE[s.zoneId] and DUNGEON_SIDE[s.zoneId] ~= FACTION_SIDE[p.faction] then
            -- (the other faction's dungeon)
        elseif s.type == "drop" and SourceLevel(s, item) > maxLevel then
            -- (no required level, and its dungeon is still ahead)
        elseif not (s.type == "drop" and s.boe and boe) then
            out[#out + 1] = s
        end
    end
    return out
end

-- Whether quest source `s` of item `id` is spent for the logged-in character:
-- the quest is done (a quest rewards once: the choices you didn't take are
-- gone) and the item isn't on you, in your bags or in the bank (the one you
-- took still counts).
local function QuestSpent(s, id)
    local log = C_QuestLog
    if not (log and log.IsQuestFlaggedCompleted and log.IsQuestFlaggedCompleted(s.id)) then return false end
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    return not (count and (count(id, true) or 0) > 0)
end

-- Whether the Sources filters let source `s` of `item` through: its type is
-- on, and the BoE filters, Quest's Dungeon quests switch and Vendor's
-- reputation gear switch let it through. With `id` (the item's, for your own
-- character), a completed quest's reward doesn't count (QuestSpent).
local function FilterOn(s, item, id)
    local t = s.type
    if not ns.SourceOn(t) then return false end
    if t == "vendor" then return not (s.repStanding and ns.db.vendorRep == false) end
    if t == "quest" then return not DungeonQuestOff(s) and not (id and QuestSpent(s, id)) end
    if t == "boe" then return BoEAllowed(s, item) end
    return true
end

-- `list` (OpenSources) without what the Sources filters leave out: the list
-- itself when they leave nothing out, so a click on a filter makes no new
-- lists but for the few items it changes. `id`: as FilterOn's.
local function Filtered(list, item, id)
    local out
    for i, s in ipairs(list) do
        if FilterOn(s, item, id) then
            if out then out[#out + 1] = s end
        elseif not out then
            out = {}
            for j = 1, i - 1 do out[j] = list[j] end
        end
    end
    return out or list
end

-- The item's sources this character can obtain, of the types the Sources
-- filters let through (OpenSources, FilterOn).
local function UsableSources(item, p, maxLevel)
    return Filtered(OpenSources(item, p, maxLevel), item)
end

-- The level from which this character can get the item from a source of the
-- given type (any type when nil): the item's own required level, raised for a
-- quest reward to what the quest itself needs (and for a drop with no required
-- level to its dungeon's lowest level). Nil when no such source is open
-- to the character's faction, class or race.
function ns.ObtainLevel(item, p, sourceType)
    local best
    for _, s in ipairs(UsableSources(item, p, math.huge)) do
        if not sourceType or s.type == sourceType then
            local level = math.max(item.reqLevel or 0, SourceLevel(s, item))
            if not best or level < best then best = level end
        end
    end
    return best
end

---------------------------------------------------------------- weapon setups

local function CanSetup(key, p)
    if key == "dualwield" then
        local lvl = DUAL_WIELD_LEVEL[p.classId]
        return lvl ~= nil and p.level >= lvl
    elseif key == "shield" then
        return SHIELD_USERS[p.classId] == true
    elseif key == "twohand" then
        for _, sc in ipairs(TWO_HAND_SUBCLASSES) do
            if Wields(p, sc) then return true end
        end
        return false
    end
    return true
end

-- Whether `item` goes in hand `hand` ("main" or "off") of setup `key` for
-- profile `p`: its inventory type, and the weapon types that hand takes
-- (ns.HandTypes: the Weapons box's ticks, else the spec's defaults); a
-- shield or held item, the off hand's kinds (by inventory type: 14, 23).
-- Miscellaneous weapons (the Skinning Knife) go in any hand.
function ns.SetupFits(p, key, hand, item)
    local set = ns.WeaponSetups[key]
    if not (set[hand] and set[hand][item.slot]) then return false end
    if item.slot == 14 or item.slot == 23 then
        local kinds = ns.HandTypes(p, key, hand)
        return not kinds or kinds[item.slot] == true
    end
    if item.class ~= 2 or item.subclass == MISC_WEAPON then return true end
    local types = ns.HandTypes(p, key, hand)
    return not types or types[item.subclass] == true
end

-- Whether a second copy of `item` can be had and worn beside the first (in
-- the other hand, ring or trinket slot): it isn't unique, and it comes from
-- somewhere besides a quest, which gives one.
function ns.TwoCopies(item)
    if item.unique then return false end
    for _, s in ipairs(item.sources or {}) do
        if s.type ~= "quest" then return true end
    end
    return false
end

-- Place `place` (1 or 2) of slot group bucket `bucket` (ns.Rank): its best,
-- and for the second ring or trinket another copy of the best when one can be
-- had (bucket.second, marked `copy`), else the next best. A hand with an off
-- hand beside it: its row (bucket.pick, PickPair).
function ns.SlotPick(bucket, place)
    if bucket.setPick and bucket.setPick[place] then return bucket.setPick[place] end -- (SetPlan)
    if bucket.paired and place == 1 then return bucket.pick end
    if place == 2 and bucket.second then return bucket.second end
    return bucket.all[place]
end

-- Setups this class/spec/level can use, default first: the window's Weapons
-- box choices. Never empty. When none of them takes a one-hander (a hunter below the Dual Wield level,
-- Retribution), a one-hander held alone comes last, so its default stays: you
-- may be wearing one (a level 5 hunter's axe), and a better one is an upgrade.
-- `any`: then every other setup the class can hold at its level too, for
-- gear none of the spec's takes, judged against what you wear (a shield for
-- an Arms warrior: an upgrade beside a lone one-hander, not for a two-hander).
local ALL_SETUPS = { "twohand", "dualwield", "shield", "held", "onehand" }
-- A setup a spec takes only while it can use none of its own: Fury a
-- two-hander until Dual Wield (20). (Arms holds no dual wield and Fury no
-- two-hander past that: the model sims them in their one setup, hit caps too.)
local UNTIL_SETUPS = { WARRIOR = { fury = "twohand" } }
-- Specs offered no lone one-hander while one of their own setups fits: Arms
-- (a two-hander; its dual wield, which took one-handers, is gone).
local NO_LONE_ONEHAND = { WARRIOR = { arms = true } }
function ns.WeaponSetupOptions(p, any)
    local out, oneHand = {}, false
    local list = SPEC_SETUPS[p.classFile] and SPEC_SETUPS[p.classFile][p.spec] or { "twohand", "held" }
    local before = UNTIL_SETUPS[p.classFile] and UNTIL_SETUPS[p.classFile][p.spec]
    for _, key in ipairs(list) do
        if CanSetup(key, p) then
            out[#out + 1] = key
            if ns.WeaponSetups[key].main[13] then oneHand = true end
        end
    end
    if #out == 0 and before and CanSetup(before, p) then
        out[1] = before
        if ns.WeaponSetups[before].main[13] then oneHand = true end
    end
    local noLone = #out > 0 and NO_LONE_ONEHAND[p.classFile] and NO_LONE_ONEHAND[p.classFile][p.spec]
    if not oneHand and not noLone then out[#out + 1] = "onehand" end
    if any then
        local have = {}
        for _, key in ipairs(out) do have[key] = true end
        for _, key in ipairs(ALL_SETUPS) do
            if not have[key] and CanSetup(key, p) then out[#out + 1] = key end
        end
    end
    return out
end

-- The setups spec `spec` may use, its default first (SPEC_SETUPS), whatever the level.
function ns.SpecSetups(classFile, spec)
    return SPEC_SETUPS[classFile] and SPEC_SETUPS[classFile][spec] or { "twohand", "held" }
end

-- True when one of the spec's setups holds a weapon in the off hand (dual
-- wield): its off-hand DPS and speed weights count. Else they're 0.
function ns.HoldsOffHandWeapon(classFile, spec)
    for _, key in ipairs(ns.SpecSetups(classFile, spec)) do
        local off = ns.WeaponSetups[key].off
        if off and (off[13] or off[22]) then return true end
    end
    return false
end

local function PrefKey(p)
    return p.classFile .. ":" .. p.spec
end

-- The saved choice for this class/spec, a setup key; falls back to the default
-- (also for a choice the class/spec/level doesn't allow, or the old "auto").
-- A profile with its own setup (p.setup: the tooltip's off profiles, the
-- smoketest's audit) uses that.
function ns.GetWeaponSetupPref(p)
    local options = ns.WeaponSetupOptions(p)
    for _, key in ipairs(options) do
        if key == p.setup then return key end
    end
    local pref = ns.charDB and ns.charDB.weapons and ns.charDB.weapons[PrefKey(p)]
    for _, key in ipairs(options) do
        if key == pref then return key end
    end
    return options[1]
end

function ns.SetWeaponSetupPref(p, key)
    ns.charDB.weapons = ns.charDB.weapons or {}
    ns.charDB.weapons[PrefKey(p)] = key
end

-- The weapon imbue a setup's weights assume, for specs whose setups are
-- played with different imbues: { learned at level, spell id, English name },
-- the highest level first. Matches SETUP_IMBUE in
-- tools/statmodel/specs/shaman_enhancement.py.
local SETUP_IMBUES = {
    SHAMAN = { enhancement = {
        twohand = { { 30, 8232, "Windfury Weapon" }, { 1, 8017, "Rockbiter Weapon" } },
        shield  = { { 10, 8024, "Flametongue Weapon" }, { 1, 8017, "Rockbiter Weapon" } },
    } },
}

-- The imbue setup `key` is weighted for at p's level: its name in the game's
-- language and its icon (nil outside the game); nil when the spec has none.
function ns.SetupImbue(p, key)
    local spec = SETUP_IMBUES[p.classFile] and SETUP_IMBUES[p.classFile][p.spec]
    for _, e in ipairs(spec and spec[key] or {}) do
        if p.level >= e[1] then
            local icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(e[2]))
                or (GetSpellTexture and GetSpellTexture(e[2]))
            return ns.SpellName(e[2], e[3]), icon
        end
    end
end

-- A setup's name for class/spec: its label, but Enhancement's one-hander
-- and shield setup, which takes a held off-hand item too, "1H + off-hand".
local SETUP_NAMES = { SHAMAN = { enhancement = { shield = L["1H + off-hand"] } } }
function ns.SetupName(classFile, spec, key)
    local names = SETUP_NAMES[classFile] and SETUP_NAMES[classFile][spec]
    return names and names[key] or ns.WeaponSetups[key].label
end

-- Whether the class carries a shield.
function ns.ShieldUser(classId)
    return SHIELD_USERS[classId] == true
end

-- A setup's label with its imbue: "Two-hander (Windfury Weapon)". `short`
-- shows the imbue as its icon only ("<icon> Two-hander"), for narrow boxes.
function ns.WeaponSetupLabel(p, key, short)
    local label = ns.SetupName(p.classFile, p.spec, key)
    local imbue, icon = ns.SetupImbue(p, key)
    if not imbue then return label end
    if short then return icon and ("|T" .. icon .. ":12:12|t " .. label) or label end
    return string.format(L["%s (%s)"], label, imbue)
end

-- The weapon setup whose weights score items for profile `p`: the chosen one.
-- Only matters for specs with ns.HasSetupWeights.
function ns.WeightSetup(p)
    return ns.GetWeaponSetupPref(p)
end

---------------------------------------------------------------- scoring

-- Score of +1% crit and +1% hit for profile `p`: { critPct = n, hitPct = n }.
-- Item critPct/hitPct and racial weapon crit use these, not the bracket's
-- stat table, so the placeholder level scaling applies. Item wpndmg uses
-- wpndmg (ns.WeaponDamageWeight): no weight of its own. p.weights, when set,
-- is the weight profile to use (an off spec's: WeightProfiles.lua).
-- It also names the class and spec (effectClass, effectSpec), whose value of an
-- item's effect (item.effects, Data/ItemEffects.lua) ScoreParts adds.
function ns.PctWeights(p, setup)
    setup = setup or ns.WeightSetup(p)
    return { critPct = ns.CritPctWeight(p.classFile, p.spec, p.level, setup, p.weights),
             hitPct = ns.HitPctWeight(p.classFile, p.spec, p.level, setup, p.weights),
             wpndmg = ns.WeaponDamageWeight(p.classFile, p.spec, p.level, setup, p.weights),
             effectClass = p.classFile, effectSpec = p.spec }
end

-- The stats item `item`'s effect is worth to the class and spec `pct` names, or nil:
-- { atkpwr = 78, offHand = { atkpwr = 49 } }, offHand for a one-hander whose effect is
-- worth less in the off hand (fewer swings there, and specials strike with the main hand).
local function EffectStats(item, pct)
    local byClass = item.effects and item.effects[pct.effectClass]
    return byClass and byClass[pct.effectSpec]
end

-- Score of effect stats `effect` (its numbers: offHand is a table of its own).
local function EffectScore(effect, weights, pct)
    local score = 0
    for stat, value in pairs(effect) do
        if type(value) == "number" then
            local w = pct[stat]
            if w == nil then w = weights[stat] or 0 end
            score = score + value * w
        end
    end
    return score
end

-- Score of a stats table (an item's, a random suffix's), with racial stat multipliers.
-- With a hit context (pct.hit: Hit.lua, level 60) its hit isn't in it: what hit is
-- worth depends on the slot, which the scorers add (ns.HitScore).
local HIT_KEYS = { hitPct = true, rhitPct = true }
local function StatScore(stats, weights, racial, pct)
    local mult = racial and racial.statMult
    local skipHit = pct.hit ~= nil
    local score = 0
    for stat, value in pairs(stats) do
        if not (skipHit and HIT_KEYS[stat]) then
            local w = pct[stat]
            if w == nil then w = weights[stat] or 0 end
            score = score + value * w * (mult and mult[stat] or 1)
        end
    end
    return score
end

-- `pct` (ns.PctWeights) with hit context `ctx`, a copy (nil: `pct` itself).
local function WithHit(pct, ctx)
    if not ctx then return pct end
    local out = {}
    for k, v in pairs(pct) do out[k] = v end
    out.hit = ctx
    return out
end

-- The weight of a point of weapon DPS on `item`.
local function DpsWeight(item, weights)
    local w
    if RANGED_INV[item.slot] then w = weights.rangedDps else w = weights.dps end
    return w or 0
end

-- The weight of a point of an off-hand weapon's DPS: the spec's ohDps, else
-- half of dps (off-hand hits do half damage).
function ns.OffDpsWeight(weights)
    return weights.ohDps or 0.5 * (weights.dps or 0)
end

-- The dagger weight of each hand's speed weight key: what a dagger there
-- scores on top of its DPS and speed (level 60 wowsims rows: a dagger's
-- normalized strikes count Attack Power at 1.7 s, other one-handers' at 2.4 s).
local DAGGER_KEY = { speed = "dagger", ohSpeed = "ohDagger" }

-- A weapon's damage score: its DPS times `dpsWeight`, plus its speed's
-- (ns.SpeedScore with speed weight `key`) and, for a dagger, the hand's
-- dagger weight. Speed and type can cancel the DPS's value but not take it
-- below nothing.
local function WeaponScore(item, dps, dpsWeight, weights, key)
    local dagger = item.class == 2 and item.subclass == 15 and weights[DAGGER_KEY[key]] or 0
    return math.max(0, dps * dpsWeight + ns.SpeedScore(item, weights, key) + dagger)
end

-- Score parts of an item: stats (with racial stat multipliers), weapon DPS
-- and speed, racial weapon-crit bonus, and weapon DPS and speed in the off
-- hand. `pct` is ns.PctWeights.
local function ScoreParts(item, weights, racial, pct)
    local stats = StatScore(item.stats or {}, weights, racial, pct)
    -- The item's effect, as the stats it is worth to this spec (no racial multiplier:
    -- they aren't the item's own).
    local effect = EffectStats(item, pct)
    local effectScore = effect and EffectScore(effect, weights, pct) or 0
    stats = stats + effectScore
    local dps, offDps = 0, 0
    if item.weapon and item.weapon.dps then
        local ranged = RANGED_INV[item.slot]
        dps = WeaponScore(item, item.weapon.dps, DpsWeight(item, weights), weights, ranged and "rangedSpeed" or "speed")
        if item.class == 2 and not ranged then
            offDps = WeaponScore(item, item.weapon.dps, ns.OffDpsWeight(weights), weights, "ohSpeed")
            -- In the off hand (stats + offDps) the effect counts at its off-hand value.
            if effect and effect.offHand then
                offDps = offDps + EffectScore(effect.offHand, weights, pct) - effectScore
            end
        end
    end
    local bonus = 0
    local wc = racial and racial.weaponCrit
    if wc and item.class == 2 and not RANGED_INV[item.slot] and wc.subclasses[item.subclass] then
        bonus = wc.pct * pct.critPct
    end
    return stats, dps, bonus, offDps
end

function ns.ScoreItem(item, weights, racial, pct)
    local stats, dps, bonus = ScoreParts(item, weights, racial, pct)
    return stats + dps + bonus
end

---------------------------------------------------------------- item sets

-- What `count` pieces of item set `set` (ns.SetOf's, Data/SetBonuses.lua) are worth to profile
-- `p`'s spec, as score: its value at the highest piece count at or below `count` that has one,
-- priced with `weights` and `pct` (ns.PctWeights). At level 60 the values wowsims measures per
-- spec (Data/SetBonuses.lua); below it a set of ns.LevelSetOf's (Data/Sets.lua), its bonuses'
-- plain stats for every spec, procs left out.
local function SetScore(set, count, p, weights, pct)
    local byCount
    if p.level < ns.MAX_LEVEL then
        byCount = set.stats
    else
        local byClass = set.values and set.values[p.classFile]
        byCount = byClass and byClass[p.spec]
    end
    if not byCount then return 0 end
    local at, value = 0, nil
    for k, v in pairs(byCount) do
        if k <= count and k > at then at, value = k, v end
    end
    return value and EffectScore(value, weights, pct) or 0
end

-- The set's name in the game's language (its item set id), else the data's.
function ns.SetName(set)
    local Info = C_Item and C_Item.GetItemSetInfo
    local name = set.id and Info and Info(set.id)
    return name or set.name
end

-- The dev addon's pretend set pieces (its /bis fakeset: ForeverLevelingBiSDevDB.fakeSet =
-- { match = part of a set's name, pieces = n }): the set and n, counted as worn on top of
-- the real gear, so the set lines show without any of it. Never set outside development.
-- `level`: below 60, a set of Data/Sets.lua's (ns.LevelSetOf's).
local function FakeSet(level)
    local db = ForeverLevelingBiSDevDB
    local fake = type(db) == "table" and db.fakeSet
    if type(fake) ~= "table" or type(fake.match) ~= "string" then return nil end
    local match = fake.match:lower()
    if level < ns.MAX_LEVEL then
        for _, set in ipairs(ns.ItemSets or {}) do
            if set.stats and set.name:lower():find(match, 1, true) then return set, tonumber(fake.pieces) or 0 end
        end
        return nil
    end
    for name, set in pairs(ns.SetBonuses or {}) do
        if name:lower():find(match, 1, true) then return set, tonumber(fake.pieces) or 0 end
    end
end

-- How much more (or less, negative) the sets in `gear` (ns.GetEquipped: worn, or the gear
-- compared with) are worth to `p` once `item` (its id `id`) goes on in place of `replaced`
-- (entries of `gear`; none for an empty slot): the bonus it completes, less the one it
-- breaks. Second result: { set, from, to } for the set that changes most, for the tooltip.
-- Below level 60 the sets are ns.LevelSetOf's, their plain stat bonuses (SetScore).
function ns.SetChange(p, gear, id, replaced)
    local setOf = p.level < ns.MAX_LEVEL and ns.LevelSetOf or ns.SetOf
    if not gear or not setOf then return 0 end
    -- Nearly every item: neither it nor what it replaces is in a set, so nothing changes.
    local touches = setOf[id] ~= nil
    for _, w in ipairs(replaced or {}) do touches = touches or setOf[w.id] ~= nil end
    if not touches then return 0 end
    local weights = ns.GetWeights(p.classFile, p.spec, p.level, ns.WeightSetup(p), p.weights)
    if not weights then return 0 end
    local pct = ns.PctWeights(p)
    local before, after, seen = {}, {}, {}
    for _, list in pairs(gear) do
        for _, w in ipairs(list) do
            local set = setOf[w.id]
            if set and not seen[w.id] then
                seen[w.id] = true
                before[set] = (before[set] or 0) + 1
                after[set] = (after[set] or 0) + 1
            end
        end
    end
    local fake, pieces = FakeSet(p.level)
    if fake and pieces > 0 then
        before[fake] = (before[fake] or 0) + pieces
        after[fake] = (after[fake] or 0) + pieces
    end
    for _, w in ipairs(replaced or {}) do
        local set = setOf[w.id]
        if set and after[set] then after[set] = after[set] - 1 end
    end
    local set = setOf[id]
    if set and not seen[id] then after[set] = (after[set] or 0) + 1 end
    local change, most, mostChange = 0, nil, 0
    for s, n in pairs(after) do
        local d = SetScore(s, n, p, weights, pct) - SetScore(s, before[s] or 0, p, weights, pct)
        change = change + d
        if math.abs(d) > math.abs(mostChange) then most, mostChange = { set = s, from = before[s] or 0, to = n }, d end
    end
    return change, most
end

-- The sets profile p's spec values (Data/SetBonuses.lua), per class and spec: { sets = { { set,
-- byCount, fewest }... }, pieces = { [item id] = true } }, false for none. Worked out once: the
-- data doesn't change.
local specSets = {}
local function SpecSets(p)
    local key = p.classFile .. ":" .. p.spec
    if specSets[key] == nil then
        local sets, pieces = {}, {}
        for _, set in pairs(ns.SetBonuses or {}) do
            local byCount = set.values[p.classFile] and set.values[p.classFile][p.spec]
            if byCount then
                local fewest
                for count in pairs(byCount) do fewest = math.min(fewest or count, count) end
                sets[#sets + 1] = { set = set, byCount = byCount, fewest = fewest }
                for _, id in ipairs(set.items) do pieces[id] = true end
            end
        end
        specSets[key] = #sets > 0 and { sets = sets, pieces = pieces } or false
    end
    return specSets[key]
end

-- The Best in slot list's sets, at level 60: a set's pieces take the rows they fit when its
-- bonus is worth more than they score below each row's pick. `found` = { [slot group key] =
-- { [item id] = its best entry } }: the set pieces View met filling the lists. For each set
-- with enough of them and each piece count with a value, the pieces that lose least (one per
-- row, a row's other place not holding the same item); then the set gaining most goes in, the
-- next on the rows left, until none gains. bucket.setPick[place] holds a copy of the piece's
-- entry with `set` = { set, count } (ns.SlotPick returns it); `result` is View's.
local function SetPlan(result, p, weights, pct, spec, found)
    local rows = {} -- [group key] = { { key, place, bucket, pick }... }
    for _, g in ipairs(ns.SlotGroups) do
        local bucket = found[g.key] and result[g.key]
        if bucket then
            local list = {}
            for place = 1, g.slots or 1 do
                list[place] = { key = g.key, place = place, bucket = bucket, pick = ns.SlotPick(bucket, place) }
            end
            rows[g.key] = list
        end
    end
    local function OtherPlaceHolds(row, id)
        for _, r in ipairs(rows[row.key]) do
            if r ~= row and r.pick and r.pick.id == id then return true end
        end
        return false
    end
    -- Each set's options { row, entry, loss }, least loss first; a set with too few pieces is out.
    local sets = {}
    for _, s in ipairs(spec.sets) do
        local options = {}
        for _, id in ipairs(s.set.items) do
            for key, f in pairs(found) do
                local e = f[id]
                if e and rows[key] then
                    for _, row in ipairs(rows[key]) do
                        if not OtherPlaceHolds(row, id) then
                            options[#options + 1] = { row = row, entry = e, loss = (row.pick and row.pick.score or 0) - e.score }
                        end
                    end
                end
            end
        end
        if #options >= s.fewest then
            table.sort(options, function(a, b) return a.loss < b.loss end)
            sets[#sets + 1] = { set = s.set, byCount = s.byCount, options = options }
        end
    end
    if #sets == 0 then return end
    local taken = {}
    -- The best piece count of set `s` on the rows not taken: gain, count, { option... }.
    local function Best(s)
        local bestGain, bestCount, bestPicks = 0, 0, nil
        for count in pairs(s.byCount) do
            local picks, usedRow, usedItem, loss = {}, {}, {}, 0
            for _, o in ipairs(s.options) do
                if #picks == count then break end
                if not taken[o.row] and not usedRow[o.row] and not usedItem[o.entry.id] then
                    usedRow[o.row], usedItem[o.entry.id] = true, true
                    picks[#picks + 1] = o
                    loss = loss + o.loss
                end
            end
            if #picks == count then
                local gain = SetScore(s.set, count, p, weights, pct) - loss
                if gain > bestGain then bestGain, bestCount, bestPicks = gain, count, picks end
            end
        end
        return bestGain, bestCount, bestPicks
    end
    while #sets > 0 do
        local top, topGain, topCount, topPicks = nil, 0, 0, nil
        for i, s in ipairs(sets) do
            local gain, count, picks = Best(s)
            if gain > topGain then top, topGain, topCount, topPicks = i, gain, count, picks end
        end
        if not top then break end
        local s = table.remove(sets, top)
        for _, o in ipairs(topPicks) do
            taken[o.row] = true
            local copy = {}
            for k, v in pairs(o.entry) do copy[k] = v end
            copy.set = { set = s.set, count = topCount }
            o.row.bucket.setPick = o.row.bucket.setPick or {}
            o.row.bucket.setPick[o.row.place] = copy
        end
    end
end

---------------------------------------------------------------- random suffixes

-- Forever's random suffixes ("of the Monkey") are bonus lists, as on Retail:
-- an item's `rand` names the ones it drops with (ns.SuffixTrees, Data/Tables.lua),
-- each a share of the item's stat budget per stat. The budget depends on the
-- item's level, quality and slot type: 0 two-handers, head, chest and legs;
-- 1 shoulders, waist, feet, hands and trinkets; 2 neck, rings, cloaks, wrists,
-- shields and held in off hand; 3 one-handed weapons; 4 ranged weapons and wands.
-- A caster suffix ("of Sorcery", ns.Suffixes' `caster`) also cuts a weapon's
-- DPS, to its weapon.cdps.
local FULL_SLOT = { [1] = true, [5] = true, [7] = true, [20] = true }
local MINOR_SLOT = { [3] = true, [6] = true, [8] = true, [10] = true, [12] = true }
local TWO_HAND_SUB = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local RANGED_SUB = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }

local function SuffixSlotType(item)
    if item.class == 2 then
        return TWO_HAND_SUB[item.subclass] and 0 or RANGED_SUB[item.subclass] and 4 or 3
    end
    return FULL_SLOT[item.slot] and 0 or MINOR_SLOT[item.slot] and 1 or 2
end

-- A suffix's stats are shares of the budget, so every item of a tree with the
-- same budget has the same list, and a suffix the same stats in every tree
-- with that budget: both are kept once and shared. (A list per item was
-- 18 MB for a level 60 warrior: 1,600 items, 342 lists that differ.)
local suffixLists = {} -- [tree] = { [budget] = list }
local suffixStats = {} -- [suffix id] = { [budget] = stats }
local NO_SUFFIXES = { byId = {} }

-- The random suffixes `item` drops with, each with its stats on it:
-- { { id = ns.Suffixes id, stats = { agi = 7, sta = 7 } }, ..., byId = { [id] = stats } };
-- empty for an item without (or without a stat budget at its level).
-- Shared with the other items of its tree and budget: read it, don't change it.
function ns.ItemSuffixes(item)
    local tree = item.rand and ns.SuffixTrees and ns.SuffixTrees[item.rand]
    local budget = tree and ns.StatBudget[item.itemLevel]
    budget = budget and budget[item.quality]
    budget = budget and budget[SuffixSlotType(item) + 1]
    if not budget then return NO_SUFFIXES end
    local byBudget = suffixLists[item.rand]
    if not byBudget then
        byBudget = {}
        suffixLists[item.rand] = byBudget
    end
    local list = byBudget[budget]
    if list then return list end
    list = { byId = {} }
    for _, id in ipairs(tree) do
        local suffix = ns.Suffixes[id]
        if suffix then
            local perBudget = suffixStats[id]
            if not perBudget then
                perBudget = {}
                suffixStats[id] = perBudget
            end
            local stats = perBudget[budget]
            if not stats then
                stats = {}
                for key, share in pairs(suffix.stats) do
                    local value = math.floor(share * budget / 10000 + 0.5)
                    if value ~= 0 then stats[key] = value end
                end
                perBudget[budget] = stats
            end
            list[#list + 1] = { id = id, stats = stats }
            list.byId[id] = stats
        end
    end
    byBudget[budget] = list
    return list
end

-- The DPS of weapon `item` with random suffix `id`, when the suffix cuts it.
local function CasterDps(item, id)
    return item.weapon and item.weapon.cdps and ns.Suffixes[id].caster and item.weapon.cdps
end

-- `item` with random suffix `id` (ns.Suffixes): its stats plus the suffix's,
-- and its DPS with it, or nil when it doesn't drop with that suffix.
function ns.SuffixedItem(item, id)
    for _, s in ipairs(ns.ItemSuffixes(item)) do
        if s.id == id then
            local out, stats = {}, {}
            for k, v in pairs(item) do out[k] = v end
            for k, v in pairs(item.stats or {}) do stats[k] = v end
            for k, v in pairs(s.stats) do stats[k] = (stats[k] or 0) + v end
            out.stats, out.rand, out.suffix = stats, nil, id
            local cdps = CasterDps(item, id)
            if cdps then out.weapon = { speed = item.weapon.speed, dps = cdps } end
            return out
        end
    end
end

-- { [tree] = { suffix, ... } }: the SUFFIX_PICKS suffixes of each
-- ns.SuffixTrees entry that score best (StatScore) with these weights, and as
-- many caster suffixes, which can lose on a weapon by the DPS they cut. A
-- suffix's stats are shares of the same budget on every item of its tree, so
-- these are the same for all of them, and each ranking works them out once;
-- BestSuffix then scores the few on the item itself, as rounding a small
-- budget can put the second or third first (3 Strength against 2 + 2 Stamina).
local SUFFIX_PICKS = 5
local function BestSuffixes(weights, racial, pct)
    local value, best = {}, {}
    for id, suffix in pairs(ns.Suffixes or {}) do value[id] = StatScore(suffix.stats, weights, racial, pct) end
    local function ByValue(a, b) return value[a] > value[b] end
    for tree, list in pairs(ns.SuffixTrees or {}) do
        local sorted = {}
        for _, id in ipairs(list) do
            if value[id] then sorted[#sorted + 1] = id end
        end
        table.sort(sorted, ByValue)
        local picks, plain, caster = {}, 0, 0
        for _, id in ipairs(sorted) do
            if ns.Suffixes[id].caster then
                caster = caster + 1
                if caster <= SUFFIX_PICKS then picks[#picks + 1] = id end
            else
                plain = plain + 1
                if plain <= SUFFIX_PICKS then picks[#picks + 1] = id end
            end
        end
        best[tree] = picks
    end
    return best
end

-- The suffix of `item` (of its tree's picks, BestSuffixes) that scores best on
-- it with its DPS (`dps` and `offDps`, the scores of the item's own), the
-- score of its stats, of its DPS and of its DPS in the off hand; nil, `dps`
-- and `offDps` without one. A suffix is picked as in the main hand: casters,
-- whose suffixes cut DPS, don't wield an off hand.
local function BestSuffix(item, picks, weights, racial, pct, dps, offDps)
    local byId = ns.ItemSuffixes(item).byId
    local best, bestStats, bestDps, bestOff
    for _, id in ipairs(picks or {}) do
        local stats = byId[id]
        if stats then
            local s = StatScore(stats, weights, racial, pct)
            local cdps = CasterDps(item, id)
            -- (a caster suffix cuts the DPS, not the speed)
            local d = cdps and WeaponScore(item, cdps, DpsWeight(item, weights), weights,
                RANGED_INV[item.slot] and "rangedSpeed" or "speed") or dps
            if not best or s + d > bestStats + bestDps then
                best, bestStats, bestDps = id, s, d
                bestOff = cdps and offDps > 0 and WeaponScore(item, cdps, ns.OffDpsWeight(weights), weights, "ohSpeed")
                    or offDps
            end
        end
    end
    return best, bestStats, bestDps or dps, bestOff or offDps
end

-- Item tooltip lines for the percent stats (ns.PctStats) of `item`, scored for
-- profile `p`: { { "includes +1% crit", "+29.9" }, ... }. Stats the profile
-- doesn't value are left out.
function ns.PctScoreLines(item, p)
    local lines = {}
    local weights = item.stats and ns.GetWeights(p.classFile, p.spec, p.level, ns.WeightSetup(p), p.weights)
    if not weights then return lines end
    local pct = ns.PctWeights(p)
    for _, s in ipairs(ns.PctStats) do
        local value = item.stats[s.key]
        local w = pct[s.key]
        if w == nil then w = weights[s.key] or 0 end
        if value and w ~= 0 then
            lines[#lines + 1] = { string.format(L["includes %s"], ns.PctLabel(s, value)),
                                  string.format("%+.1f", value * w) }
        end
    end
    return lines
end

-- Scorer for items worn by profile `p`: function(item, groupKey, replaced) ->
-- score, by the same rules as ns.Rank: off-hand weapons count their DPS with
-- ns.OffDpsWeight, and the racial weapon crit only counts outside the off
-- hand. Nil without weights.
-- Where hit counts against caps (Hit.lua, level 60), an item's hit is priced
-- on top of the hit of gear table `gear` (ns.GetEquipped's shape; by default,
-- for your own class, what you wear) without what it replaces: `replaced`, a
-- gear entry or a list of them (false: nothing, an empty slot), by default the
-- item itself when it's in `gear`, else what `gear` has in its slot (of a pair,
-- the one with less hit; a two-hander, both hands). Second result: the hit
-- context (nil when hit isn't capped). `ctx`: that context, made already for
-- `gear` (ns.Rank's: ns.PlanScorer).
function ns.SlotScorer(p, gear, ctx)
    local setup = ns.WeightSetup(p)
    local weights = ns.GetWeights(p.classFile, p.spec, p.level, setup, p.weights)
    if not weights then return nil end
    local racial = ns.Racials[p.raceId]
    if not ctx and ns.HitCapKinds(p.classFile, p.spec, p.level, setup, p.weights) then
        if gear == nil and UnitClass and select(2, UnitClass("player")) == p.classFile then
            gear = ns.GetEquipped(nil) -- (unscored: only the items)
        end
        ctx = ns.HitContext(p, gear, setup)
    end
    local pct = WithHit(ns.PctWeights(p, setup), ctx)
    local function Base(item, key, replaced)
        if replaced == false then return ctx.total end
        if replaced then return ns.HitBaseWithout(ctx, replaced.item and { replaced } or replaced) end
        for _, w in ipairs(gear and gear[key] or {}) do
            if w.item == item then return ns.HitBaseWithout(ctx, { w }) end
        end
        return ctx.base[ns.HitBaseKey(item, key)] or ctx.total
    end
    return function(item, key, replaced)
        local stats, dps, bonus, offDps = ScoreParts(item, weights, racial, pct)
        local hit = ctx and ns.HitScore(ctx, item, Base(item, key, replaced)) or 0
        if key == "offhand" then return stats + offDps + hit end
        return stats + dps + bonus + hit
    end, ctx
end

local function ByScore(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local al, bl = a.item.itemLevel or 0, b.item.itemLevel or 0
    if al ~= bl then return al > bl end -- stat-less relics: newest first
    return a.id < b.id
end

local function NewBucket()
    return { all = {}, quest = {}, drop = {}, crafted = {}, boe = {}, vendor = {}, pvp = {} }
end

-- (in each of its sources' lists once: an item can have two quests)
local function AddEntry(bucket, entry)
    bucket.all[#bucket.all + 1] = entry
    local sources = entry.sources
    for i, s in ipairs(sources) do
        local first = true
        for j = 1, i - 1 do
            if sources[j].type == s.type then first = false break end
        end
        if first then
            local list = bucket[s.type]
            list[#list + 1] = entry
        end
    end
end

-- A vendor often sells an item again at another level (Raider Gauntlets at 50
-- and 60): its vendor lists keep the best one that you can wear.
local function OneOfEach(list)
    local seen, out = {}, {}
    for _, e in ipairs(list) do
        local name = e.item and e.item.name
        if not (name and seen[name]) then
            out[#out + 1] = e
            if name then seen[name] = true end
        end
    end
    return out
end

local function SortBucket(bucket)
    for _, list in pairs(bucket) do table.sort(list, ByScore) end
    if bucket.vendor then bucket.vendor, bucket.pvp = OneOfEach(bucket.vendor), OneOfEach(bucket.pvp) end
end

-- Adds worn entry `e` to bucket.all, before it is sorted: in place of the
-- data's entry for the same item when it scores higher (a random suffix),
-- else only when the item isn't listed yet.
local function AddOwned(bucket, e)
    for i, x in ipairs(bucket.all) do
        if x.id == e.id then
            if e.score > x.score then bucket.all[i] = e end
            return
        end
    end
    bucket.all[#bucket.all + 1] = e
end

-- Entry for one slot. In the off hand a weapon's DPS counts as c.offDps, and
-- the racial crit bonus only counts in the main hand, since it applies once.
-- With hit context `ctx` (Hit.lua: the worn gear's, ns.Rank)
-- its hit counts on top of the hit you'd have without that gear's slot group
-- `key`: e.hitPart, what it adds to the score. A worn item's (c.hitBase) on
-- top of the hit you'd have without it, of a pair not the other one's.
local function MakeEntry(c, offHand, ctx, key)
    local score = c.stats + (offHand and c.offDps or c.dps + c.bonus)
    local hit = ctx and ns.HitScore(ctx, c.item, c.hitBase or ctx.base[ns.HitBaseKey(c.item, key)]) or 0
    local e = { id = c.id, item = c.item, sources = c.sources, score = score + hit, levels = c.levels,
                owned = c.owned, link = c.link, suffix = c.suffix, hitPart = hit }
    if not offHand and c.bonus > 0 then e.racialBonus, e.racialName = c.bonus, c.racialName end
    return e
end

-- Look-ahead upgrades for one slot and source type (any source when nil):
-- items that become available from it after the player's level, in the order
-- they do, keeping only those that beat everything available before them.
-- `current` is the slot's ranked list for that source now; `slots` is 2 for
-- rings and trinkets, where beating the second best counts. Kept entries are
-- copies with `level` (when it opens up), `gain` (score over the item it
-- would replace), `sourceType` and `opensBy` (the source type it opens up
-- from first: the one its row names).
local function UpgradePath(entries, current, slots, sourceType)
    local list = {}
    for _, e in ipairs(entries) do
        local level, by
        for t, l in pairs(e.levels) do
            if (not sourceType or t == sourceType) and (not level or l < level) then level, by = l, t end
        end
        if level then list[#list + 1] = { entry = e, level = level, by = by } end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return ByScore(a.entry, b.entry)
    end)
    local best = {} -- the `slots` best scores so far, best first
    for i = 1, slots do best[i] = current[i] and current[i].score or 0 end
    local path = {}
    for _, u in ipairs(list) do
        local e = u.entry
        if e.score > best[slots] * (1 + MIN_UPGRADE_GAIN) then
            local copy = {}
            for k, v in pairs(e) do copy[k] = v end
            copy.level, copy.gain, copy.sourceType, copy.opensBy = u.level, e.score - best[slots], sourceType, u.by
            path[#path + 1] = copy
            best[slots] = e.score
            table.sort(best, function(a, b) return a > b end)
        end
    end
    return path
end

-- The hands' rows (bucket.pick, ns.SlotPick). One item fills both only when a
-- second copy can be had (ns.TwoCopies: not a unique one or a quest's): where
-- both hands' best is the same item and it can't, it goes to the hand the
-- pair adds up higher with, and the other hand's row takes its next best. Not
-- when you wear it in both hands. The lists keep every item, that one in both
-- hands; bucket.taken is the item the other hand's row holds.
local function PickPair(main, off)
    local m, o = main.all[1], off.all[1]
    main.paired, off.paired, main.pick, off.pick = true, true, m, o
    if m and o and m.id == o.id and not (m.owned and o.owned) and not ns.TwoCopies(m.item) then
        local m2, o2 = main.all[2], off.all[2]
        if m.score + (o2 and o2.score or 0) >= (m2 and m2.score or 0) + o.score then
            off.pick, off.taken = o2, m.id
        else
            main.pick, main.taken = m2, o.id
        end
    end
end

---------------------------------------------------------------- rankings

-- A ranking is made in two steps. The pool (BuildPool) scores every item
-- the profile can wear, with its best suffix and the sources it can get it
-- from whatever the Sources filters say, and sorts each slot's entries: the
-- work, and nearly all of the tables. A view (View) then makes the slot lists
-- the filters let through from the pool's sorted entries, each entry's
-- `sources` set to what they let through: a click on a filter makes only the
-- lists. The last few pools are kept (POOLS), keyed by everything they depend
-- on (PoolKey), so the window, My gear beside the Character frame and the
-- tooltips share one, and a filter clicked on and off again ranks nothing.
local POOLS = 6 -- (where hit is capped, a ranking takes two: ns.Rank)
local pools = {} -- most recently used first

-- Value `v` as text, appended to `out`: a table by its contents, keys in order.
local function KeyOrder(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta < tb end
    if ta == "number" or ta == "string" then return a < b end
    return tostring(a) < tostring(b)
end
local function KeyText(v, out, depth)
    if type(v) ~= "table" then
        out[#out + 1] = tostring(v)
        return
    end
    if depth > 4 then
        out[#out + 1] = "?"
        return
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, KeyOrder)
    out[#out + 1] = "{"
    for _, k in ipairs(keys) do
        out[#out + 1] = tostring(k)
        out[#out + 1] = "="
        KeyText(v[k], out, depth + 1)
        out[#out + 1] = ";"
    end
    out[#out + 1] = "}"
end

-- What a pool depends on: the profile's fields the scoring reads (not its
-- names, or whether it's simulated: the window's, My gear's and the
-- tooltips' profiles differ there), its weapon setup, weights and
-- percent-stat weights, Class armor only, the weapon types (WeaponTypes.Key),
-- the quest level margin and the
-- professions switched on in Settings. The Sources filters aren't in it:
-- views apply them.
local KEY_FIELDS = { "classFile", "classId", "spec", "level", "raceId", "faction", "professions", "weaponSkills",
                     "weights" }
local function PoolKey(p, chosen, weights, pct, classArmorOnly)
    local out = {}
    for _, k in ipairs(KEY_FIELDS) do
        KeyText(p[k], out, 1)
        out[#out + 1] = "|"
    end
    out[#out + 1] = tostring(chosen) .. "|"
    KeyText(weights, out, 1)
    KeyText(pct, out, 1)
    out[#out + 1] = "|" .. tostring(classArmorOnly) .. "|" .. tostring(QuestMargin()) .. "|"
        .. ns.WeaponTypes.Key(p, chosen) .. "|"
    KeyText(ns.charDB and ns.charDB.professions or false, out, 1)
    return table.concat(out)
end

-- A pool's candidate: item `id` scored, with the suffix that suits the spec
-- best, as MakeEntry takes it; in table `into` when given (BuildPool's one
-- scratch table: its entries copy what they need).
local function NewCandidate(pool, id, item, into)
    local weights, racial, pct = pool.weights, pool.racial, pool.pct
    local stats, dps, bonus, offDps = ScoreParts(item, weights, racial, pct)
    local suffix, extra
    if item.rand then
        suffix, extra, dps, offDps = BestSuffix(item, pool.bestSuffix[item.rand], weights, racial, pct, dps, offDps)
    end
    local c = into or {}
    c.id, c.item, c.stats, c.dps, c.offDps, c.bonus = id, item, stats + (extra or 0), dps, offDps, bonus
    c.racialName, c.suffix = pool.racialName, suffix
    return c
end

-- Whether profile `p` can have `item` now, as far as the pool goes: its
-- sources then (OpenSources), or nil. (What needs no list first: most items
-- are another class's.)
local function NowSources(item, p, classArmorOnly)
    if (item.reqLevel or 0) > p.level or not CanEquip(item, p)
        or (classArmorOnly and ns.IsLighterArmor(item, p)) or ns.RangedTypeOff(item, p) then
        return nil
    end
    local now = OpenSources(item, p, p.level)
    if #now > 0 then return now end
end

-- The pool for profile `p`: per slot group the entries of every item it can
-- wear now with a source it can get it from, best first (`groups`), and the
-- hands' of weapon setup `chosen` (`main`, `off`). Each entry keeps those
-- sources in e.open (OpenSources: View filters them into e.sources). Entries
-- that score nothing are left out (but relics, which carry equip effects
-- rather than stats). Only the entries are kept: an item's scores live on
-- in them.
local function BuildPool(p, chosen, weights, racial, pct, classArmorOnly)
    local crit = racial and racial.weaponCrit
    local pool = { chosen = chosen, weights = weights, racial = racial, pct = pct, classArmorOnly = classArmorOnly,
                   racialName = crit and ns.SpellName(crit.spell, crit.name),
                   bestSuffix = BestSuffixes(weights, racial, pct),
                   groups = {}, main = {}, off = {}, ahead = 0, later = {} }
    local groupOf, keyOf = {}, {} -- inventory type -> its group's list and key (an inventory type goes in one group)
    for _, g in ipairs(ns.SlotGroups) do
        if not g.weapon then
            local list = {}
            pool.groups[g.key] = list
            for inv in pairs(g.inv) do groupOf[inv], keyOf[inv] = list, g.key end
        end
    end
    local ctx = pct.hit
    local hasOff = ns.WeaponSetups[chosen].off ~= nil
    local scratch = {}
    for id, item in pairs(ns.Items) do
        local now = NowSources(item, p, classArmorOnly)
        if now then
            local c = NewCandidate(pool, id, item, scratch)
            local list = groupOf[item.slot]
            if list then
                local e = MakeEntry(c, false, ctx, keyOf[item.slot])
                if e.score > 0 or item.slot == RELIC_INV then
                    e.sources, e.open = now, now
                    list[#list + 1] = e
                end
            end
            if ns.SetupFits(p, chosen, "main", item) then
                local e = MakeEntry(c, false, ctx, "mainhand")
                if e.score > 0 then
                    e.sources, e.open = now, now
                    pool.main[#pool.main + 1] = e
                end
            end
            if hasOff and ns.SetupFits(p, chosen, "off", item) then
                local e = MakeEntry(c, true, ctx, "offhand")
                if e.score > 0 then
                    e.sources, e.open = now, now
                    pool.off[#pool.off + 1] = e
                end
            end
        end
    end
    for _, list in pairs(pool.groups) do table.sort(list, ByScore) end
    table.sort(pool.main, ByScore)
    table.sort(pool.off, ByScore)
    return pool
end

-- Readies `pool` (of profile `p`) for look-ahead upgrades within `ahead`
-- levels: `later`, the items that open up after p's level and by then, each
-- a candidate (NewCandidate) with c.later, the sources it can be had from by
-- then (earliest first), c.now, its sources now (nil when you can't have it
-- now), and c.floor, the level it can be worn from (its required level,
-- weapon training, mail and plate: ns.WearLevel). An item you can have now
-- opens up later only from a source that does (a higher quest's reward).
local function PoolAhead(pool, p, ahead)
    if pool.ahead == ahead then return end
    pool.later, pool.ahead = {}, ahead
    if ahead <= 0 then return end
    local maxLevel = p.level + ahead
    local future = setmetatable({ level = maxLevel }, { __index = p })
    for id, item in pairs(ns.Items) do
        -- (the cheap checks first: this runs for most items)
        if (item.reqLevel or 0) <= maxLevel and CanEquip(item, future) and not ns.RangedTypeOff(item, p) then
            local sources = OpenSources(item, p, maxLevel)
            local now = #sources > 0 and NowSources(item, p, pool.classArmorOnly)
            if #sources > 0 and not (now and #sources == #now) then
                local c = NewCandidate(pool, id, item)
                table.sort(sources, function(a, b) return SourceLevel(a, item) < SourceLevel(b, item) end)
                c.later, c.now = sources, now or nil
                c.floor = math.max(item.reqLevel or 0, ns.WearLevel(item, p) or maxLevel)
                pool.later[#pool.later + 1] = c
            end
        end
    end
end

-- When look-ahead candidate `c` becomes usable from each source type, from
-- its sources `sources` (c.later, filtered): { [sourceType] = level }, nil
-- when none opens up after p's level and by `maxLevel`.
local function LaterLevels(c, sources, p, maxLevel, classArmorOnly)
    local levels
    for _, s in ipairs(sources) do
        local level = math.max(c.floor, SourceLevel(s, c.item))
        if level > p.level and level <= maxLevel and not (levels and levels[s.type] and levels[s.type] <= level)
            and not (classArmorOnly and IsLighterArmorAt(c.item, p.classId, level)) then
            levels = levels or {}
            levels[s.type] = level
        end
    end
    return levels
end

-- A bucket's lists once filled: `all` sorted again when worn gear went in
-- (the rest come sorted from the pool), the vendor lists one of each item.
local function FinishBucket(bucket, resort)
    if resort then table.sort(bucket.all, ByScore) end
    bucket.vendor, bucket.pvp = OneOfEach(bucket.vendor), OneOfEach(bucket.pvp)
end

-- The ranking (ns.Rank) of `pool`'s profile `p` with `opts`, as the Sources
-- filters say now.
local function View(pool, p, opts)
    local chosen, ahead, classArmorOnly = pool.chosen, opts.ahead or 0, pool.classArmorOnly
    local weights, racial, pct = pool.weights, pool.racial, pool.pct
    local ctx = pct.hit
    -- Your own class (not one planned in the window): completed quests'
    -- rewards count no more (FilterOn).
    local mine = UnitClass and select(2, UnitClass("player")) == p.classFile
    for _, list in pairs(pool.groups) do
        for _, e in ipairs(list) do e.sources = Filtered(e.open, e.item, mine and e.id) end
    end
    for _, e in ipairs(pool.main) do e.sources = Filtered(e.open, e.item, mine and e.id) end
    for _, e in ipairs(pool.off) do e.sources = Filtered(e.open, e.item, mine and e.id) end

    local owned, ownedIds = {}, {}
    for key, list in pairs(opts.owned or {}) do
        for _, w in ipairs(list) do
            local item = w.item
            if item and item.slot and (item.reqLevel or 0) <= p.level and CanEquip(item, p)
                and not (classArmorOnly and ns.IsLighterArmor(item, p)) and not ns.RangedTypeOff(item, p) then
                ownedIds[w.id] = true
                local stats, dps, bonus, offDps = ScoreParts(item, weights, racial, pct)
                owned[#owned + 1] = { id = w.id, item = item, sources = item.sources or {}, stats = stats, dps = dps,
                                      offDps = offDps, bonus = bonus, racialName = pool.racialName, key = key,
                                      owned = true, link = w.link, hitBase = ctx and ns.HitBaseWithout(ctx, { w }) }
            end
        end
    end

    local result, worn = {}, {}
    -- Set pieces met below, for the sets the spec values (level 60: SetPlan).
    local spec = p.level >= ns.MAX_LEVEL and SpecSets(p)
    local pieces, found = spec and spec.pieces, spec and {}
    local function Found(key, e)
        local f = found[key]
        if not f then f = {} found[key] = f end
        if not f[e.id] or e.score > f[e.id].score then f[e.id] = e end
    end
    for _, g in ipairs(ns.SlotGroups) do
        if not g.weapon then
            local bucket = NewBucket()
            for _, e in ipairs(pool.groups[g.key]) do
                if #e.sources > 0 then
                    AddEntry(bucket, e)
                    if pieces and pieces[e.id] then Found(g.key, e) end
                end
            end
            result[g.key] = bucket
        end
    end
    for _, c in ipairs(owned) do
        local bucket = result[c.key] -- (hands: below)
        if bucket then
            local e = MakeEntry(c, false, ctx, c.key)
            if e.score > 0 or c.item.slot == RELIC_INV then
                AddOwned(bucket, e)
                worn[c.key] = true
            end
        end
    end
    for key, bucket in pairs(result) do FinishBucket(bucket, worn[key]) end
    -- The second ring or trinket (ns.SlotPick): another copy of the best when
    -- one can be had, not one you'd own already (owned) or its link.
    for _, g in ipairs(ns.SlotGroups) do
        local bucket = g.slots == 2 and result[g.key]
        local top = bucket and bucket.all[1]
        if top and ns.TwoCopies(top.item) then
            local copy = {}
            for k, v in pairs(top) do copy[k] = v end
            copy.owned, copy.link, copy.copy = nil, nil, true
            bucket.second = copy
        end
    end

    -- The hands of the chosen setup (ns.SetupFits). Worn weapons count only
    -- for the hand they are worn in.
    local main, off = NewBucket(), ns.WeaponSetups[chosen].off and NewBucket() or nil
    for _, e in ipairs(pool.main) do
        if #e.sources > 0 then
            AddEntry(main, e)
            if pieces and pieces[e.id] then Found("mainhand", e) end
        end
    end
    for _, e in ipairs(off and pool.off or {}) do
        if #e.sources > 0 then
            AddEntry(off, e)
            if pieces and pieces[e.id] then Found("offhand", e) end
        end
    end
    for _, c in ipairs(owned) do
        if c.key == "mainhand" and ns.SetupFits(p, chosen, "main", c.item) then
            local e = MakeEntry(c, false, ctx, "mainhand")
            if e.score > 0 then AddOwned(main, e) end
        elseif c.key == "offhand" and off and ns.SetupFits(p, chosen, "off", c.item) then
            local e = MakeEntry(c, true, ctx, "offhand")
            if e.score > 0 then AddOwned(off, e) end
        end
    end
    FinishBucket(main, true)
    if off then
        FinishBucket(off, true)
        PickPair(main, off)
    end
    result.mainhand, result.offhand = main, off
    result.weapons = { setup = chosen }
    if found and next(found) then SetPlan(result, p, weights, pct, spec, found) end

    if ahead > 0 then
        PoolAhead(pool, p, ahead)
        local maxLevel = p.level + ahead
        local upcoming = {}
        for _, c in ipairs(pool.later) do
            -- (not what you can have now, as the filters say, or wear)
            if not (c.now and #Filtered(c.now, c.item, mine and c.id) > 0) and not ownedIds[c.id] then
                local src, levels = Filtered(c.later, c.item, mine and c.id), nil
                if src == c.later then
                    if c.laterLevels == nil then c.laterLevels = LaterLevels(c, src, p, maxLevel, classArmorOnly) or false end
                    levels = c.laterLevels or nil
                elseif #src > 0 then
                    levels = LaterLevels(c, src, p, maxLevel, classArmorOnly)
                end
                if levels then
                    c.sources, c.levels = src, levels
                    upcoming[#upcoming + 1] = c
                end
            end
        end
        result.upcoming = {}
        for _, g in ipairs(ns.SlotGroups) do
            local current = result[g.key] and result[g.key].all
            if current then
                local entries = {}
                for _, c in ipairs(upcoming) do
                    local e
                    if g.inv and g.inv[c.item.slot] then
                        e = MakeEntry(c, false, ctx, g.key)
                    elseif g.weapon then
                        -- A hand's weapon type is judged at the level the item opens up.
                        local first
                        for _, l in pairs(c.levels) do first = math.min(first or l, l) end
                        if c.atLevel ~= first then
                            c.at, c.atLevel = setmetatable({ level = first }, { __index = p }), first
                        end
                        if g.key == "mainhand" and ns.SetupFits(c.at, chosen, "main", c.item) then
                            e = MakeEntry(c, false, ctx, "mainhand")
                        elseif g.key == "offhand" and ns.SetupFits(c.at, chosen, "off", c.item) then
                            e = MakeEntry(c, true, ctx, "offhand")
                        end
                    end
                    if e and e.score > 0 then entries[#entries + 1] = e end
                end
                local slots = g.slots or 1
                if slots == 2 then current = { current[1], ns.SlotPick(result[g.key], 2) }
                elseif result[g.key].paired then current = { result[g.key].pick } end
                local paths = { all = UpgradePath(entries, current, slots) }
                for _, t in ipairs(ns.SourceTypes) do
                    paths[t] = UpgradePath(entries, result[g.key][t], slots, t)
                end
                result.upcoming[g.key] = paths
            end
        end
    end
    return result
end

-- Rank every usable item for player `p`.
-- opts.ahead: also list upgrades that become usable within this many levels.
-- opts.classArmorOnly: skip armor lighter than the class's own type.
-- opts.owned: the character's worn gear (ns.GetEquipped). It is theirs already,
-- so each worn item ranks in its slot's `all` list even when the data doesn't
-- offer it (vendor gear, world drops, a quest reward taken before its quest's
-- level), with owned = true and its link, and is never a look-ahead upgrade.
-- Returns { [groupKey] = { all = {...}, quest = {...}, drop = {...}, crafted = {...}, boe = {...} },
--           weapons = { setup = key },
--           upcoming = { [groupKey] = { all = {...}, quest = {...}, ... } } }
-- Each list holds { id, item, score, sources, suffix?, racialBonus?, racialName? } sorted best
-- first, all usable at the player's level. An item with random suffixes is
-- scored with the one that suits the spec best, its `suffix` (ns.Suffixes id).
-- Sources count as the Sources filters say (ns.SourceOn), and for your own class
-- not a quest you have completed (unless you kept its item: QuestSpent); an
-- item with no source left is left out. result.offhand is nil when the chosen
-- setup has no off hand (two-hander). result.upcoming (only with opts.ahead) holds
-- each slot's UpgradePath per source (and across all of them); its entries also
-- have `level`, `gain` and `sourceType`.
-- The hands are filled for the chosen weapon setup (ns.GetWeaponSetupPref),
-- and a spec with weights per setup (ns.HasSetupWeights) ranks with its weights.
-- The entries are shared with the other rankings of the same pool (see
-- above): read them, don't change them; their `sources` follow the filters.
-- The pool for these, kept from before (pools) or built.
local function GetPool(p, chosen, weights, racial, pct, armor)
    if getmetatable(p) ~= nil then -- (a profile that borrows its fields: no key for it)
        return BuildPool(p, chosen, weights, racial, pct, armor)
    end
    local key, pool = PoolKey(p, chosen, weights, pct, armor), nil
    for i, x in ipairs(pools) do
        if x.key == key then
            pool = table.remove(pools, i)
            break
        end
    end
    if not pool then
        pool = BuildPool(p, chosen, weights, racial, pct, armor)
        pool.key = key
    end
    table.insert(pools, 1, pool)
    pools[POOLS + 1] = nil
    return pool
end

-- Where hit is capped (Hit.lua, level 60), each item's hit is priced on top
-- of the hit of what you wear without what it would replace, as the tooltip
-- and the gains price it (ns.SlotScorer): the lists, the tooltip's score and
-- standing and My gear all say the same of an item. Hit items rank high while
-- you're below the cap and drop as you wear more. (1.5.0 priced the lists
-- against a set the Best in slot list planned, so a hit item it didn't pick
-- showed a fraction of what the tooltip said: player reports, 1.5.1.)
-- result.hit: that hit context; result.gear: the gear it's for (opts.owned,
-- none for a class planned in the window). Without caps, the one ranking.
function ns.Rank(p, opts)
    opts = opts or {}
    local chosen = ns.GetWeaponSetupPref(p)
    local weights = ns.GetWeights(p.classFile, p.spec, p.level, chosen, p.weights)
    if not weights then return nil end
    local racial = ns.Racials[p.raceId]
    local pct = ns.PctWeights(p, chosen)
    local armor = opts.classArmorOnly and true or false
    local gear = opts.owned or {}
    -- (the hit context's `sig` keeps pools apart: the hit you wear changes the scores)
    local ctx = ns.HitContext(p, gear, chosen)
    if not ctx then return View(GetPool(p, chosen, weights, racial, pct, armor), p, opts) end
    local result = View(GetPool(p, chosen, weights, racial, WithHit(pct, ctx), armor), p, opts)
    result.gear, result.hit = gear, ctx
    return result
end

-- A scorer (ns.SlotScorer) of ranking `ranked`'s profile `p` as its lists
-- are scored: against the gear it was ranked with; nil where hit isn't
-- capped (then every scorer scores alike). The window compares your gear
-- with the lists by it, and a tooltip's standing.
function ns.PlanScorer(ranked, p)
    local ctx = ranked and ranked.hit
    if not ctx then return nil end
    local s = rawget(ranked, "planScorer")
    if not s then
        s = ns.SlotScorer(p, ranked.gear, ctx)
        rawset(ranked, "planScorer", s)
    end
    return s
end

-- (lines of one item: by score, then suffix)
local function SuffixOrder(a, b)
    if a.id == b.id and a.score == b.score then return (a.suffix or 0) < (b.suffix or 0) end
    return ByScore(a, b)
end

local RESISTANCES = { arcres = true, firres = true, frores = true, natres = true, shares = true }

-- Whether suffix stats `stats` hold a resistance that weights `weights`
-- (and percent weights `pct`) give nothing for.
local function IdleResistance(stats, weights, pct)
    for stat in pairs(stats) do
        if RESISTANCES[stat] and (pct[stat] or weights[stat] or 0) == 0 then return true end
    end
    return false
end

-- Ranked list `list` (one of ns.Rank's for profile `p`, best first) with each
-- item that has random suffixes on a line per suffix, each with its `suffix`
-- and `score`, best first: the window's slot lists show them all, to weigh
-- one against another at the auction house. Suffixes that add nothing for the
-- spec are left out, so are resistance ones whose resistance adds nothing
-- while another suffix does as well, and the one of a worn copy listed beside it (its line is
-- the worn one). Only the first `n` lines are worked out; `offHand`: the off
-- hand's list. Entries stay as ns.Rank made them otherwise.
function ns.SuffixRows(list, p, n, offHand)
    local setup = ns.GetWeaponSetupPref(p)
    local weights = ns.GetWeights(p.classFile, p.spec, p.level, setup, p.weights)
    if not weights then return list end
    local racial, pct = ns.Racials[p.raceId], ns.PctWeights(p, setup)
    local worn = {} -- id -> the suffix a worn copy in the list has
    for _, e in ipairs(list) do
        local base = e.owned and ns.Items[e.id]
        local s = base and base.rand and ns.LinkSuffix(e.link, base)
        if s then worn[e.id] = s end
    end
    local out = {}
    for _, e in ipairs(list) do
        if #out >= n then
            table.sort(out, SuffixOrder)
            if out[n].score >= e.score then break end
        end
        local added = false
        local base = not e.owned and e.item and e.item.rand and e.item
        local lines, idle, best = {}, {}, -math.huge
        for _, s in ipairs(base and ns.ItemSuffixes(base) or {}) do
            if s.id ~= worn[e.id] and (s.id == e.suffix or StatScore(s.stats, weights, racial, pct) > 0) then
                local stats, dps, bonus, offDps = ScoreParts(ns.SuffixedItem(base, s.id), weights, racial, pct)
                local line = {}
                for k, v in pairs(e) do line[k] = v end
                line.suffix, line.score = s.id, stats + (offHand and offDps or dps + bonus)
                lines[#lines + 1] = line
                idle[#lines] = IdleResistance(s.stats, weights, pct)
                if not idle[#lines] then best = math.max(best, line.score) end
            end
        end
        -- (a resistance the spec gives nothing for, as "of Fire Protection":
        -- only its Stamina counts, so it goes when another suffix does as well)
        for i, line in ipairs(lines) do
            if not idle[i] or line.suffix == e.suffix or line.score > best then
                out[#out + 1], added = line, true
            end
        end
        if not added and not (base and worn[e.id] == e.suffix) then out[#out + 1] = e end
    end
    table.sort(out, SuffixOrder)
    return out
end

local INV_LABEL = {
    [1] = L["Head"], [2] = L["Neck"], [3] = L["Shoulder"], [5] = L["Chest"], [6] = L["Waist"], [7] = L["Legs"],
    [8] = L["Feet"], [9] = L["Wrist"], [10] = L["Hands"], [11] = L["Finger"], [12] = L["Trinket"],
    [13] = L["One-Hand"], [14] = L["Shield"], [15] = L["Ranged"], [16] = L["Back"], [17] = L["Two-Hand"],
    [20] = L["Chest"], [21] = L["Main Hand"], [22] = L["Off Hand"], [23] = L["Held In Off-hand"],
    [25] = L["Thrown"], [26] = L["Ranged"], [28] = L["Relic"],
}
local WEAPON_LABEL = {
    [0] = L["Axe"], [1] = L["Axe"], [2] = L["Bow"], [3] = L["Gun"], [4] = L["Mace"], [5] = L["Mace"],
    [6] = L["Polearm"], [7] = L["Sword"], [8] = L["Sword"], [10] = L["Staff"], [13] = L["Fist Weapon"],
    [15] = L["Dagger"], [16] = L["Thrown"], [18] = L["Crossbow"], [19] = L["Wand"],
}
local ARMOR_LABEL = { [1] = L["Cloth"], [2] = L["Leather"], [3] = L["Mail"], [4] = L["Plate"] }

-- A weapon type's name without "Two-Hand" (the Weapons box's Two-Hand group says that).
function ns.WeaponTypeLabel(subclass)
    return WEAPON_LABEL[subclass] or L["Weapon"]
end

-- The slot, or for a weapon its type (two-handers say so): "Chest", "Finger",
-- "Sword", "Two-Hand Sword", "Bow" ...
function ns.ItemSlotLabel(item)
    if item.class == 2 and item.slot ~= 17 then return WEAPON_LABEL[item.subclass] or L["Weapon"] end
    if item.class == 2 then return ns.ItemTypeLabel(item) end
    return INV_LABEL[item.slot] or "?"
end

-- Every label ItemSlotLabel gives, for sizing the column that shows them.
function ns.SlotLabels()
    local out = { L["Weapon"], string.format(L["%s %s"], INV_LABEL[17], L["Weapon"]) }
    for _, label in pairs(INV_LABEL) do out[#out + 1] = label end
    for _, label in pairs(WEAPON_LABEL) do out[#out + 1] = label end
    for _, sub in ipairs({ 1, 5, 6, 8, 10 }) do -- (the two-handed kinds)
        out[#out + 1] = string.format(L["%s %s"], INV_LABEL[17], WEAPON_LABEL[sub])
    end
    return out
end

-- "Two-Hand Sword", "Chest, Mail", "Finger" ...
function ns.ItemTypeLabel(item)
    local inv = INV_LABEL[item.slot] or "?"
    if item.class == 2 then
        local w = WEAPON_LABEL[item.subclass] or L["Weapon"]
        if RANGED_INV[item.slot] or item.slot == 25 then return w end
        return string.format(L["%s %s"], inv, w)
    end
    local armor = ARMOR_LABEL[item.subclass]
    return armor and string.format(L["%s, %s"], inv, armor) or inv
end

-- Marks a dungeon drop that binds on equip.
local BOE_HEX = "|cff33cccc"
-- A vendor's standing you don't have yet.
local UNREACHED_HEX = "|cffff6161"

-- Short human-readable description of a source. `nameColor` (a "|cff..."
-- code) colors a quest's name, e.g. to mark it as hoverable. A quest is
-- marked "Quest: ", or by `questMark` in its place: the quest icon in the
-- window's lists, "" where the list already says quest.
function ns.DescribeSource(s, nameColor, questMark)
    if s.type == "quest" then
        local zone = ns.ZoneName(s.zoneId)
        local name = ns.QuestName(s.id, s.name)
        if nameColor then name = nameColor .. name .. "|r" end
        local text = name .. (s.level and (" [" .. s.level .. "]") or "")
            .. (zone and string.format(L[" (%s)"], zone) or "")
        return questMark and (questMark .. text) or string.format(L["Quest: %s"], text)
    elseif s.type == "drop" then
        return string.format(L["%s, %s"], ns.NpcName(s.npcId, s.npc), ns.PlaceName(s.zoneId, s.zone))
            .. (s.boe and (" " .. BOE_HEX .. L["(BoE)"] .. "|r") or "")
    elseif s.type == "crafted" then
        return string.format("%s%s", L[s.profession], s.skill and (" " .. s.skill) or "")
    elseif s.type == "boe" then
        -- A dungeon's boss or trash, a rare, or a world drop (of one zone, or anywhere).
        local place = s.zone and ns.PlaceName(s.zoneId, s.zone) or ns.ZoneName(s.zoneId)
        local what = (s.npcId or s.dungeon) and ns.NpcName(s.npcId, s.npc) or L["World drop"]
        return place and string.format(L["%s, %s"], what, place) or what
    elseif s.type == "vendor" or s.type == "pvp" then
        -- The reputation it needs first, "Silverwing Sentinels (Honored)", the
        -- standing red while you don't have it (a narrow row cuts the zone).
        local zone = ns.ZoneName(s.zoneId)
        local npc = ns.NpcName(s.npcId, s.npc)
        local text = zone and string.format(L["%s, %s"], npc, zone) or npc
        local standing, reached = ns.VendorStanding(s)
        if standing then
            if not reached then standing = UNREACHED_HEX .. standing .. "|r" end
            -- (the standing alone when neither the game nor the data names the faction)
            local faction = ns.FactionName(s.repFaction)
            if faction ~= string.format(L["faction %d"], s.repFaction) then
                standing = faction .. string.format(L[" (%s)"], standing)
            end
            text = standing .. " · " .. text
        end
        return text
    end
    return s.type
end

-- What a vendor's item costs: "12,000 Honor Points, 10 [mark] Warsong Gulch
-- Mark of Honor", or its price in coins; nil when the data doesn't say. Each
-- with the game's own icon; Honor has none in the currency table, so its
-- side's PvP emblem, as the merchant window shows it.
local HONOR_ICON = "Interface\\TargetingFrame\\UI-PVP-%s:0:0:0:0:64:64:2:38:2:38"
function ns.VendorCost(s)
    local parts = {}
    for _, c in ipairs(s.costs or {}) do
        local n = BreakUpLargeNumbers and BreakUpLargeNumbers(c.n or 1) or tostring(c.n or 1)
        local name, icon
        if c.currency then
            local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(c.currency)
            name, icon = info and info.name, info and info.iconFileID
            if icon == 0 then icon = nil end
            if not icon and c.currency == HONOR then
                local side = (s.side == 1 and "Alliance") or (s.side == 2 and "Horde") or UnitFactionGroup("player")
                if side == "Alliance" or side == "Horde" then icon = string.format(HONOR_ICON, side) end
            end
        elseif c.item then
            name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(c.item)
            icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.item)
            if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(c.item) end
        else
            name = c.name
        end
        parts[#parts + 1] = n .. (icon and (" |T" .. icon .. ":0|t") or "") .. (name and (" " .. name) or "")
    end
    if s.price and s.price > 0 then parts[#parts + 1] = ns.MoneyText(s.price) end
    return parts[1] and table.concat(parts, L[", "]) or nil
end

---------------------------------------------------------------- quest tooltip

local SIDE_LABEL = { [1] = "|cff4a9eff" .. L["Alliance"] .. "|r", [2] = "|cffff5050" .. L["Horde"] .. "|r",
    [3] = "|cffffd100" .. L["Neutral"] .. "|r" }
local GREY, WHITE, GOLD_HEX, GREEN = "|cff888888", "|cffffffff", "|cffffd100", "|cff33ff99"
-- Quests in the quest log; not gold, which is Neutral's (SIDE_LABEL).
ns.ACTIVE_HEX, ns.ACTIVE_RGB = "|cffc080ff", { 0.75, 0.5, 1 }
local START_LABEL = { npc = L["Quest giver"], object = L["Starts at"], item = L["Starts from item"] }

ns.QuestOpen = QuestOpen
ns.FactionSide = FACTION_SIDE -- faction name -> quest side (1 Alliance, 2 Horde)

-- "Alliance" (blue), "Horde" (red) or "Neutral" for a quest (source or
-- ns.Quests entry) side. A quest without one is open to both (QuestOpen), so
-- it is Neutral too.
function ns.QuestSideLabel(side)
    return SIDE_LABEL[side or 3]
end

-- Class names (class-colored in game) for a class quest; nil when every class may take it.
local function ClassNames(mask)
    local names, all = {}, true
    for _, c in ipairs(ns.Classes) do
        if HasBit(mask, c.id) then
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.file]
            names[#names + 1] = (color and color.colorStr) and ("|c" .. color.colorStr .. c.name .. "|r") or c.name
        else
            all = false
        end
    end
    return (not all and #names > 0) and table.concat(names, L[", "]) or nil
end

-- Race names for a race quest; nil when the mask covers every race of the quest's side.
local function RaceNames(mask, side)
    local names, all = {}, true
    for _, r in ipairs(ns.Races or {}) do
        if r.id <= 32 and (not side or side == 3 or FACTION_SIDE[r.faction] == side) then
            if HasBit(mask, r.id) then names[#names + 1] = ns.RaceName(r) else all = false end
        end
    end
    return (not all and #names > 0) and table.concat(names, L[", "]) or nil
end

-- "Westfall 56.2, 47.6"; the zone is left out when it is `sameZone`.
local function StartLocation(start, sameZone)
    local zone = start.zoneId ~= sameZone and ns.ZoneName(start.zoneId)
    local coords = start.x and string.format("%.1f, %.1f", start.x, start.y)
    if zone and coords then return zone .. " " .. coords end
    return zone or coords
end

-- The step's quests the profile can take (all of them without a profile, or
-- when none fit), always keeping `keep` (the quest being shown).
local function StepQuests(ids, p, keep)
    local out = {}
    for _, id in ipairs(ids) do
        if not p or id == keep or QuestOpen(ns.Quests[id] or {}, p) then out[#out + 1] = id end
    end
    return #out > 0 and out or ids
end

-- The logged-in character's progress on a quest: "done", "active" (in the
-- quest log) or nil.
local function QuestState(id)
    local log = C_QuestLog
    if not log then return nil end
    if log.IsQuestFlaggedCompleted and log.IsQuestFlaggedCompleted(id) then return "done" end
    if log.GetLogIndexForQuestID and log.GetLogIndexForQuestID(id) then return "active" end
    return nil
end
ns.QuestState = QuestState

-- A gear quest handed in: rank again (its rewards you didn't take count no
-- more: QuestSpent), a moment later, once the game has it done and the
-- reward in your bags.
do
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, _, id)
        local r = ns.Quests and ns.Quests[id] and ns.Quests[id].rewards
        if not (r and (r.choices or r.items) and ns.UI) then return end
        if C_Timer and C_Timer.After then C_Timer.After(1, ns.UI.Refresh) else ns.UI.Refresh() end
    end)
    pcall(events.RegisterEvent, events, "QUEST_TURNED_IN")
end

-- A chain step's progress: "done" when any of its quests is, else "active" when one is in the log.
local function StepState(ids)
    local state
    for _, id in ipairs(ids) do
        local st = QuestState(id)
        if st == "done" then return st end
        state = state or st
    end
    return state
end

-- Whether every quest of a chain step is optional (a breadcrumb the next step is also given without).
local function StepOptional(ids)
    for _, id in ipairs(ids) do
        if not (ns.Quests[id] or {}).optional then return false end
    end
    return true
end

-- Whether chain `chain` has a step that needs all of its quests (all = true):
-- such a chain lists every quest its end needs, each step required.
local function NeedsAll(chain)
    for _, ids in ipairs(chain) do
        if ids.all then return true end
    end
    return false
end

-- Step `ids`'s quests the profile can still pick up (not done, not in the
-- quest log; for alternatives, none once one is done or in the log), and
-- whether one is in the log.
local function StepLeft(ids, p)
    local left, inLog = {}, false
    for _, id in ipairs(StepQuests(ids, p)) do
        local st = QuestState(id)
        if st and not ids.all then return {}, st == "active" end
        if st == "active" then inLog = true elseif not st then left[#left + 1] = id end
    end
    return left, inLog
end

-- Where to go next for quest source `s`: in a chain, the step after the last
-- one (up to this quest) the character has done or has in the quest log, so
-- skipped optional steps don't count, and steps marked optional (a breadcrumb
-- the next step is also given without) are skipped; in a chain that needs all
-- of a step (NeedsAll), the first step before this quest with a quest still to
-- pick up; outside a chain, the quest itself. Returns {id, name, step, steps,
-- start, pending} (`pending`: the earlier step still in the quest log, to hand
-- in first), or nil and "done" / "active" when this quest itself is done or in the log.
function ns.QuestPinTarget(s, p)
    local q = ns.Quests and ns.Quests[s.id] or {}
    local chain = q.chain and ns.QuestChains and ns.QuestChains[q.chain.id]
    local steps = chain or { { s.id } }
    local current = chain and q.chain.step or 1
    local nextStep, pending = 1, nil
    if chain and NeedsAll(chain) then
        local st = QuestState(s.id)
        if st then return nil, st end
        local pick, left = s.id, nil
        nextStep = current
        for i = 1, current - 1 do
            local l, inLog = StepLeft(steps[i], p)
            if #l > 0 and not StepOptional(steps[i]) then nextStep, left = i, l break end
            if inLog then pending = pending or i end
        end
        if left then
            pick = left[1]
            for _, id in ipairs(left) do
                if (ns.Quests[id] or {}).start then pick = id break end
            end
        end
        local target = ns.Quests[pick] or {}
        return {
            id = pick, name = ns.QuestName(pick, s.name), start = target.start, pending = pending,
            step = nextStep, steps = #chain,
        }
    end
    for i = current, 1, -1 do
        local st = StepState(i == current and { s.id } or steps[i])
        if st and i == current then return nil, st end
        if st then
            nextStep = i + 1
            if st == "active" then pending = i end
            break
        end
    end
    while nextStep < current and StepOptional(steps[nextStep]) do
        nextStep = nextStep + 1
    end
    local pick = nextStep == current and s.id or nil
    if not pick then
        local ids = StepQuests(steps[nextStep], p)
        for _, id in ipairs(ids) do
            if (ns.Quests[id] or {}).start then pick = id break end
        end
        pick = pick or ids[1]
    end
    local target = ns.Quests[pick] or {}
    return {
        id = pick, name = ns.QuestName(pick, s.name), start = target.start, pending = pending,
        step = chain and nextStep, steps = chain and #chain,
    }
end

-- The chain of ns.Quests entry `q` for quest `qid`, as rows for the tooltip
-- and the quest panel: {step, steps, rows = {{step, id, name, level, first,
-- current, state, optional}}}, where `first` marks a step's first quest (the
-- others are alternatives; every quest of a step that needs all of them) and
-- `state` is the character's progress (QuestState).
local function ChainRows(q, qid, p)
    local chain = q.chain and ns.QuestChains and ns.QuestChains[q.chain.id]
    if not chain then return nil end
    local out = { step = q.chain.step, steps = #chain, rows = {} }
    for i, ids in ipairs(chain) do
        for j, id in ipairs(StepQuests(ids, p, qid)) do
            local cq = ns.Quests[id] or {}
            out.rows[#out.rows + 1] = { step = i, id = id, name = ns.QuestName(id), level = cq.level,
                first = j == 1 or ids.all == true, current = id == qid, state = QuestState(id), optional = cq.optional }
        end
    end
    return out
end

-- Everything known about quest source `s` (from Data/Quests.lua), for the quest
-- tooltip and the quest panel; nil when the quest has no details.
-- { id, name, level, reqLevel, side, sideLabel, tags = {text...}, zone, start,
--   startLabel, startName, startWhere, rewards, chain (ChainRows), state (QuestState),
--   target / targetState (ns.QuestPinTarget) }
function ns.QuestInfo(s, p)
    local q = s.type == "quest" and ns.Quests and ns.Quests[s.id]
    if not q then return nil end
    local side = q.side or s.side
    local info = {
        id = s.id, name = ns.QuestName(s.id, s.name), level = q.level or s.level,
        reqLevel = s.reqLevel or q.reqLevel, side = side, sideLabel = ns.QuestSideLabel(side), tags = {},
        rewards = q.rewards, state = QuestState(s.id), chain = ChainRows(q, s.id, p),
    }
    local tags = info.tags
    if q.type then tags[#tags + 1] = "|cffff8040" .. string.format(L["%s quest"], L[q.type]) .. "|r" end
    local reqClass = q.reqClass or s.reqClass
    local classes = reqClass and reqClass > 0 and ClassNames(reqClass)
    if classes then tags[#tags + 1] = string.format(L["Class quest: %s"], classes) end
    local reqRace = q.reqRace or s.reqRace
    local races = reqRace and reqRace > 0 and RaceNames(reqRace, side)
    if races then tags[#tags + 1] = string.format(L["Races: %s"], WHITE .. races .. "|r") end
    if p and not (QuestOpen(q, p) and QuestOpen(s, p)) then
        tags[#tags + 1] = "|cffff5050" .. L["Not available to this character"] .. "|r"
    end

    -- The zone the quest is filed under, else (e.g. class quests) where it starts.
    local start = q.start
    local zoneId = s.zoneId
    if not (zoneId and ns.ZoneNames[zoneId]) then zoneId = start and start.zoneId end
    info.zone = ns.ZoneName(zoneId)
    if start then
        info.start, info.startLabel, info.startWhere = start, START_LABEL[start.kind or "npc"], StartLocation(start, zoneId)
        info.startName = ns.StartName(start)
    end
    info.target, info.targetState = ns.QuestPinTarget(s, p)
    return info
end

-- "Level 12, requires level 8" (the requirement in `grey`); "Quest" without a level.
function ns.QuestLevelText(level, reqLevel, grey)
    return (level and string.format(L["Level %d"], level) or L["Quest"])
        .. (reqLevel and (grey .. string.format(L[", requires level %d"], reqLevel) .. "|r") or "")
end

-- One-line summary of a quest's rewards: "Choose 1 of 3 items, 8 silver".
local function RewardSummary(r)
    if not r then return nil end
    local parts = {}
    if r.choices then parts[#parts + 1] = string.format(L["choose 1 of %d items"], #r.choices) end
    if r.items then parts[#parts + 1] = ns.Plural(#r.items, "%d item", "%d items") end
    for _, spell in ipairs(r.spells or {}) do parts[#parts + 1] = ns.SpellName(spell[1], spell[2]) end
    if r.money then parts[#parts + 1] = ns.MoneyText(r.money) end
    if #parts == 0 then return nil end
    local text = table.concat(parts, L[", "])
    -- Capital first letter, ASCII only: upper() works on bytes, and the game's
    -- turns a Chinese character's first byte into another (0xE4 -> 0xC4).
    return (text:gsub("^[a-z]", string.upper))
end

-- "1 [gold] 20 [silver] 5 [copper]", with the game's coin icons at the text's
-- size. (Built here: this client has no global GetCoinTextureString, and the
-- game's own draws the coins at a fixed 14 px.)
local COIN_ICON = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
local GOLD_COIN, SILVER_COIN, COPPER_COIN = COIN_ICON:format("Gold"), COIN_ICON:format("Silver"), COIN_ICON:format("Copper")
function ns.MoneyText(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. GOLD_COIN end
    if s > 0 then out[#out + 1] = s .. SILVER_COIN end
    if c > 0 or #out == 0 then out[#out + 1] = c .. COPPER_COIN end
    return table.concat(out, " ")
end

-- Lines for the hover tooltip of quest source `s`: a summary of ns.QuestInfo
-- (the quest panel has the full chain and rewards). Each line is a string or
-- {left, right}; colors are inline. Empty when the quest has no details.
function ns.QuestTooltipLines(s, p)
    local lines = {}
    local info = ns.QuestInfo(s, p)
    if not info then return lines end
    local function Add(left, right) lines[#lines + 1] = right and { left, right } or left end

    Add(GOLD_HEX .. info.name .. "|r")
    Add(ns.QuestLevelText(info.level, info.reqLevel, GREY), info.sideLabel)
    for _, tag in ipairs(info.tags) do Add(tag) end
    Add(" ")
    if info.zone then Add(GREY .. L["Zone"] .. "|r", WHITE .. info.zone .. "|r") end
    if info.start then
        Add(GREY .. info.startLabel .. "|r", WHITE .. info.startName .. "|r")
        if info.startWhere then Add(" ", WHITE .. info.startWhere .. "|r") end
    end
    local chain = info.chain
    if chain then
        local progress
        if info.target and info.target.step and info.target.step ~= chain.step then
            progress = GOLD_HEX .. string.format(L["next for you: step %d"], info.target.step) .. "|r"
        end
        Add(GREY .. L["Quest chain"] .. "|r", WHITE .. string.format(L["step %d of %d"], chain.step, chain.steps) .. "|r")
        if progress then Add(" ", progress) end
    end
    local rewards = RewardSummary(info.rewards)
    if rewards then Add(GREY .. L["Rewards"] .. "|r", WHITE .. rewards .. "|r") end

    Add(" ")
    if info.targetState == "done" then
        Add(GREEN .. L["You have completed this quest"] .. "|r")
    elseif info.targetState == "active" then
        Add(ns.ACTIVE_HEX .. L["This quest is in your quest log"] .. "|r")
    end
    Add(GREY .. L["Click: quest details, chain and rewards"] .. "|r")
    local target = info.target
    if target and target.start and target.start.x then
        Add(GREY .. string.format(L["Right-click: pin %s on your map%s"], ns.StartName(target.start),
            target.step and string.format(L[" (step %d)"], target.step) or "") .. "|r")
    end
    return lines
end
