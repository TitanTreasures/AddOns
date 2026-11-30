-- Buff helper: out of combat, finds who is missing a buff you can give, marks them on their
-- frame with a dimmed icon, and sets up one button (and key) that casts the next missing buff on
-- the next person. One cast per click is a Blizzard rule, so "buff everyone" means pressing it a
-- few times; each cast moves it on to the next person.
local _, HK = ...
local issecret = HK.issecret
local L = HK.L

-- the key binding action for the button (Bindings.xml, and the Buffs tab's key button)
HK.BUFF_ACTION = "CLICK HealKitBuffButton:LeftButton"

-- buffs per class, in the order they're offered. Each buff: name (shown in the Buffs tab),
-- self = only ever on you, any = alternatives where the best one you know is cast and having any
-- of them counts (armors, shields), pick = the key in HK.cdb holding the alternative chosen in the
-- Buffs tab (cast instead of the first you know; the others still count), mana = mana users only, tank = group finder tanks (you when solo or tankless),
-- notTank = everyone but tanks (and you while your Righteous Fury is up),
-- offByDefault = starts unticked, racial = only listed if your character has it, group = its
-- group version (one cast buffs everyone in your party or raid in range: on Forever the group
-- versions reach the whole raid, not only the target's raid group; needs a reagent, item ID
-- for the tooltip count). Paladin blessings are chosen per role and class (HK.BLESSINGS below).
-- one = a buff for one player at a time, kept on the player picked in the Buffs tab (the key in
-- HK.cdb that holds the pick; see oneScan); cooldown = offered only once its cooldown is over.
local CLASS_BUFFS = {
  PRIEST = {
    { name = "Power Word: Fortitude", group = { name = "Prayer of Fortitude", reagent = 17029,
      icon = "Interface\\Icons\\Spell_Holy_PrayerOfFortitude" } },
    { name = "Divine Spirit", mana = true, group = { name = "Prayer of Spirit", reagent = 17029 } },
    { name = "Inner Fire", self = true },
    -- racials (Forever): only listed for the race that has them
    { name = "Touch of Weakness", self = true, racial = true },
    { name = "Shadowguard", self = true, racial = true },
    -- (Shadow Protection after the everyday buffs and your own: it's for fights with shadow damage)
    { name = "Shadow Protection", group = { name = "Prayer of Shadow Protection", reagent = 17029 } },
    -- Fear Ward: every priest has it on Forever. 3 min on one player, on a 3 min cooldown, so it's
    -- for the tank before a fight with fears: off to start, on one player like Oath of Light, and
    -- offered only when it's ready (nothing to offer while it's on someone or cooling down)
    { name = "Fear Ward", one = "fearWardOn", cooldown = true, offByDefault = true },
  },
  MAGE = {
    { name = "Arcane Intellect", mana = true, group = { name = "Arcane Brilliance", reagent = 17020,
      icon = "Interface\\Icons\\Spell_Holy_ArcaneIntellect" } },
    -- (pick: the armor chosen in the Buffs tab, HK.cdb.armorPick; pickLabel = that dropdown's label)
    { name = "Armor", self = true, any = { "Mage Armor", "Ice Armor", "Frost Armor" }, pick = "armorPick",
      pickLabel = "Armor" },
  },
  DRUID = {
    { name = "Mark of the Wild", group = { name = "Gift of the Wild", reagent = 17021, reagent2 = 17026,
      icon = "Interface\\Icons\\Spell_Nature_Regeneration" } },
    { name = "Thorns", tank = true },
    { name = "Omen of Clarity", self = true },
  },
  SHAMAN = {
    -- (pick: the shield chosen in the Buffs tab, HK.cdb.shieldPick; else the first you know here)
    { name = "Water Shield", self = true, any = { "Water Shield", "Lightning Shield" }, pick = "shieldPick",
      pickLabel = "Shield" },
    -- your main-hand weapon enchant: the one picked in the Buffs tab, else the first you know here
    { name = "Weapon enchant", self = true, weapon = true,
      choices = { "Flametongue Weapon", "Rockbiter Weapon", "Windfury Weapon", "Frostbrand Weapon" } },
  },
  WARLOCK = {
    { name = "Demon Armor", self = true, any = { "Demon Armor", "Demon Skin" } },
  },
  WARRIOR = {
    { name = "Battle Shout", self = true },
  },
  HUNTER = {
    { name = "Trueshot Aura", self = true },
  },
  -- blessings have their own section; Righteous Fury is for tanking only, so it starts unticked
  PALADIN = {
    { name = "Righteous Fury", self = true, offByDefault = true },
    -- Oath of Light (Forever holy talent, spell 1328548): one ally at a time, 5 min. Kept on one
    -- player: the one picked in the Buffs tab ("Oath of Light on"), then on whoever wears yours
    -- (HK.cdb.oathOn; see oneScan). talent = only listed once you know it
    { name = "Oath of Light", one = "oathOn", talent = true },
    -- (no Salvation, Mass Salvation or Blessing of Light: Forever doesn't have them)
  },
}

-- is this buff ticked in Buffs to watch? (unset = its default: on, unless offByDefault)
function HK:Watching(buff)
  local off = self.cdb.buffsOff[buff.name]
  if off == nil then return not buff.offByDefault end
  return not off
end
HK.CLASS_BUFFS = CLASS_BUFFS

-- Paladin blessings: each paladin gives each player one, chosen per class (plus one for tanks) in
-- the Buffs tab. Defaults follow the classic convention: Might for physical damage (druids, shamans
-- and paladins too, as their healers follow the Healers line), Wisdom for casters and healers,
-- Kings (or Sanctuary) for tanks; only blessings you know are used.
HK.BLESSINGS = {
  "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary",
}
HK.BLESSING_SLOTS = { "PLAYER", "TANK", "HEALER", "WARRIOR", "ROGUE", "HUNTER", "PRIEST", "MAGE", "WARLOCK", "DRUID",
  "SHAMAN", "PALADIN" }
local BLESSING_DEFAULTS = {
  TANK = { "Blessing of Kings", "Blessing of Sanctuary", "Blessing of Might" },
  -- healers of any class want mana
  HEALER = { "Blessing of Wisdom", "Blessing of Kings" },
  WARRIOR = { "Blessing of Might" }, ROGUE = { "Blessing of Might" },
  -- Might is melee attack power only (Forever's tooltip too), so hunters take Wisdom for their mana
  HUNTER = { "Blessing of Wisdom", "Blessing of Might" },
  -- hybrids: their healers are caught by the Healers line (group role), so the ones left on the
  -- class line are mostly melee (feral, enhancement, retribution)
  DRUID = { "Blessing of Might", "Blessing of Wisdom" }, SHAMAN = { "Blessing of Might", "Blessing of Wisdom" },
  PALADIN = { "Blessing of Might", "Blessing of Wisdom" },
}
local CASTER_DEFAULT = { "Blessing of Wisdom", "Blessing of Might" }

-- which slot a player falls under: their group role first (group finder or role check: tanks,
-- then healers of any class), then their class. Talents can't be read without inspecting each
-- player, so a damage-dealing druid or shaman follows the class choice.
-- You are always "PLAYER" (your own line, which by default follows these same rules).
local function blessingSlot(u, ignoreSelf)
  if not ignoreSelf then
    -- (by player id first: UnitIsUnit can answer a secret inside instances, read as "not you")
    if u == "player" then return "PLAYER" end
    local ok, g = pcall(UnitGUID, u)
    if ok and g and not issecret(g) then
      if g == UnitGUID("player") then return "PLAYER" end
    else
      local me = UnitIsUnit(u, "player")
      if not issecret(me) and me then return "PLAYER" end
    end
  end
  local role = UnitGroupRolesAssigned(u)
  if not issecret(role) and (role == "TANK" or role == "HEALER") then return role end
  local _, cls = UnitClass(u)
  if issecret(cls) then return nil end
  return cls
end

-- the blessing chosen for a slot: your pick, else the best default you know; "none" = skip
function HK:BlessingFor(slot)
  local pick = self.cdb.blessings and self.cdb.blessings[slot]
  -- your own line: unset = "like the others" (your role or class line)
  if slot == "PLAYER" and pick == nil then return self:BlessingFor(blessingSlot("player", true)) end
  if pick == "none" then return nil end
  if pick and self:KnownBuff(pick) then return pick end
  for _, name in ipairs(BLESSING_DEFAULTS[slot] or CASTER_DEFAULT) do
    if self:KnownBuff(name) then return name end
  end
end

-- each class's signature buff, for the Buffs tab icon
local CLASS_BUFF_ICON = {
  PRIEST = "Spell_Holy_WordFortitude",
  MAGE = "Spell_Holy_MagicalSentry",
  DRUID = "Spell_Nature_Regeneration",
  PALADIN = "Spell_Holy_FistOfJustice",
  WARRIOR = "Ability_Warrior_BattleShout",
  SHAMAN = "Spell_Nature_LightningShield",
  HUNTER = "Ability_TrueShot",
  WARLOCK = "Spell_Shadow_RagingScream",
  ROGUE = "Ability_Poisons",
}

function HK:ClassBuffIcon()
  local _, cls = UnitClass("player")
  return CLASS_BUFF_ICON[cls or ""] or "Spell_Holy_WordFortitude"
end

local button
local missing = {} -- unit -> icons of the buffs they're missing
local nextCast, count

-- a buff's names: its alternatives, or just its own name (that list made once, not on every call)
local function namesOf(buff)
  if buff.any then return buff.any end
  local list = buff.ownName
  if not list then list = { buff.name } buff.ownName = list end
  return list
end

-- the spell to cast for a watched buff: the best alternative you know, or nil if none yet
function HK:BuffSpell(buff)
  if buff.weapon then
    local pick = self.cdb.weaponEnchant
    if pick and self:KnownBuff(pick) then return self:Spell(pick), self:KnownBuff(pick) end
    for _, name in ipairs(buff.choices) do
      local info = self:KnownBuff(name)
      if info then return self:Spell(name), info end
    end
    return nil
  end
  local pick = buff.pick and self.cdb[buff.pick]
  -- (a Frost Armor pick from before Ice Armor gives way to Ice Armor, its higher version)
  if pick == "Frost Armor" and self:KnownBuff("Ice Armor") then pick = "Ice Armor" end
  if pick and self:KnownBuff(pick) then return self:Spell(pick), self:KnownBuff(pick) end
  for _, name in ipairs(namesOf(buff)) do
    local info = self:KnownBuff(name)
    if info then return self:Spell(name), info end
  end
end

-- Quick Buff asks these twice a second: each game answer is a new table, so they're kept until
-- your spells change (SPELLS_CHANGED wipes them; asking each time makes 12.7 KB of memory a second)
local knownCache, rangeCache = {}, {}
-- spells found only by their id (their name doesn't resolve): name -> id, cast by id (the secure
-- button casts a number with CastSpellByID); everything else stays keyed by the name
local castById = {}
-- what your own cast of a buff gives (its first number: Stamina, attack power...), talents included,
-- learned from a buff you cast with your best rank (on yourself or anyone), by English name. A
-- lower rank with a talent can beat the next rank without it (Forever: Fortitude rank 5 + 30% =
-- 72.8 vs rank 6's 70), so values decide when both are known, ranks only until then.
-- Wiped when your spells or talents change (SPELLS_CHANGED)
local myPoints = {} -- name -> { id = your rank's spell id, v = its value }
local function auraValue(aura)
  local p = aura and aura.points
  local v = type(p) == "table" and p[1]
  if v == nil or issecret(v) or type(v) ~= "number" then return nil end
  return v
end
function HK:KnownBuff(name)
  if not name then return nil end
  local hit = knownCache[name]
  if hit == nil then
    hit = self:FindKnownBuff(name) or false
    knownCache[name] = hit
  end
  return hit or nil
end
function HK:FindKnownBuff(name)
  local info = C_Spell.GetSpellInfo(self:Spell(name))
  -- (a spell granted by something, not trained, may not answer to its name: then by its id)
  local byId = false
  if not info and self.SPELL_IDS[name] then info = C_Spell.GetSpellInfo(self.SPELL_IDS[name]) byId = info ~= nil end
  if not info then return nil end
  local isKnown = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(info.spellID)
  if isKnown == nil and IsSpellKnown then isKnown = IsSpellKnown(info.spellID) end
  -- granted spells (Forever's Water Shield comes from "Gain the Water Shield ability", not a
  -- trainer) can read as not known there: a learned spell in your spellbook counts too (its slot;
  -- future spells you haven't learned have none by default). (IsPlayerSpell is only a wrapper of
  -- IsSpellKnown on this client)
  -- (flyouts left out: the paladin's Blessings flyout lists every blessing, learned or not)
  if isKnown == false and C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
    local ok, slot = pcall(C_SpellBook.FindSpellBookSlotForSpell, info.spellID, false, false, false)
    if ok and slot and not issecret(slot) then isKnown = true end
  end
  -- a passive spell can't be cast, so it's never a buff to watch (Omen of Clarity is
  -- passive on Forever)
  local passive = C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(info.spellID)
  if passive == nil and IsPassiveSpell then passive = IsPassiveSpell(info.spellID) end
  if passive == true then return nil end
  if isKnown == false then return nil end
  if byId and info.name and not issecret(info.name) then castById[info.name] = info.spellID end
  return info
end

-- what each person has, remembered between scans: each answer from the game is a new table (about
-- 8.7 KB of memory a second). unit -> spell -> its end time (0 = no end, false = not on
-- them) and its duration. Forgotten when their buffs change (UNIT_AURA), on group and combat
-- changes, and every 30 seconds anyway
local auraEnds, auraDurations = {}, {}
local campSeen = {} -- unit -> their camp benefits (label -> value), or false (read once, forgotten with the rest)
local function forgetAuras(u)
  if u then
    if auraEnds[u] then wipe(auraEnds[u]) wipe(auraDurations[u]) end
    campSeen[u] = nil
  else
    for unit in pairs(auraEnds) do wipe(auraEnds[unit]) wipe(auraDurations[unit]) end
    wipe(campSeen)
  end
end

-- someone already wearing a stronger version (a higher rank from another priest): the game answers
-- "A more powerful spell is already active" and the cast fails, so they count as buffed until that
-- buff ends, and Quick Buff moves on (else it re-offers them and blocks everyone after)
-- (by player id, not raid slot: a roster change doesn't forget it; 10 minutes at most, or
-- until their buff ends if that's sooner, and cleared when they die)
local bounced = {} -- player id -> spell -> time until which they count as having it
-- Battlegrounds and arenas hide everyone's buffs from addons (even your own: without
-- this, Quick Buff would offer the same buffs again and again). There, each cast
-- that goes out counts its target(s) as buffed for 5 minutes; kept by player, not raid slot (a
-- battleground's raid reshuffles slots all the time). Nothing changes anywhere else.
local castMemory = {} -- player id -> spell -> time until which they count as buffed
local hiddenAuras -- in a battleground or arena (set as you enter the world)
local function memoryKey(u)
  local ok, g = pcall(UnitGUID, u)
  if ok and g and not issecret(g) then return g end
  return u
end
-- How long a buff lasts, for battlegrounds where nothing can be read: the longest seen on anyone
-- outside them (saved, HK.db.buffDurations), else the durations below (classic's, corrected where Forever
-- differs), else 5 minutes.
-- Forever's own durations, read from the game's spell data for build 1.60.1.70862
-- (wago.tools wowf: SpellMisc DurationIndex -> SpellDuration, every player rank; none has a separate
-- PvP duration). Forever doubled most long buffs: blessings last 60 min, not 5. 0 = until cancelled
-- (Forever's own Righteous Fury and Trueshot Aura have no duration). Omen of Clarity is passive
-- there, so Quick Buff never offers it (FindKnownBuff).
local KNOWN_DURATIONS = {
  ["Power Word: Fortitude"] = 3600, ["Prayer of Fortitude"] = 3600, ["Divine Spirit"] = 3600,
  ["Prayer of Spirit"] = 3600, ["Shadow Protection"] = 600, ["Prayer of Shadow Protection"] = 1200,
  ["Inner Fire"] = 600, ["Touch of Weakness"] = 600, ["Shadowguard"] = 600,
  ["Arcane Intellect"] = 3600, ["Arcane Brilliance"] = 3600, ["Mage Armor"] = 1800, ["Ice Armor"] = 1800,
  ["Frost Armor"] = 1800, ["Mark of the Wild"] = 3600, ["Gift of the Wild"] = 3600, ["Thorns"] = 600,
  ["Water Shield"] = 600, ["Lightning Shield"] = 600, ["Demon Armor"] = 1800, ["Demon Skin"] = 1800,
  ["Battle Shout"] = 180, ["Trueshot Aura"] = 0, ["Righteous Fury"] = 0,
  ["Blessing of Might"] = 3600, ["Blessing of Wisdom"] = 3600, ["Blessing of Kings"] = 3600,
  ["Blessing of Sanctuary"] = 3600, ["Oath of Light"] = 300, ["Fear Ward"] = 180,
}
local knownByName -- (the same, by the names in your client's language, built on first use)
local UNTIL_CANCELLED = 6 * 3600 -- (a buff with no end counts this long: a whole evening)
local function durationOf(spell)
  local sec = HK.db.buffDurations and HK.db.buffDurations[spell]
  if sec == nil then
    if not knownByName then
      knownByName = {}
      for name, known in pairs(KNOWN_DURATIONS) do knownByName[HK:Spell(name)] = known end
    end
    sec = knownByName[spell] or 300
  end
  return sec == 0 and UNTIL_CANCELLED or sec
end
-- the moment Quick Buff should offer it again: like outside, when less than the refresh time is
-- left (never before three quarters of a short buff has run)
local function offerAgainAt(ends, dur)
  return ends - math.min(HK.db.buffRefresh * 60, dur * 0.25)
end
-- buffs read outside battlegrounds, by player id: what you and your group wear when you zone in
-- comes with you (else they'd look unbuffed the moment a battleground starts)
local seen = {} -- player id -> spell -> end time

-- someone who dies loses their buffs: forget what we cast on them (called by the frames, which see
-- the death even in a fight, and by the scan)
function HK:ForgetCasts(u)
  if next(bounced) then bounced[memoryKey(u)] = nil end -- (their stronger buff went with them)
  if hiddenAuras and next(castMemory) then
    local key = memoryKey(u)
    if castMemory[key] then
      castMemory[key] = nil
      if HK.DebugLog then HK:DebugLog("buff", "Quick Buff forgot its casts on %s (dead)", tostring(u)) end
    end
  end
end
-- for the test recorder (Debug.lua): how many buffs Quick Buff would offer them now, and whether a
-- battleground cast still counts them as buffed
function HK:QuickBuffMissing(u)
  local m = missing[u]
  return m and #m or 0
end
function HK:QuickBuffRemembers(u)
  local m = hiddenAuras and castMemory[memoryKey(u)]
  if not m then return false end
  for _, t in pairs(m) do if t > GetTime() then return true end end
  return false
end
local function remembered(u, spell)
  if not hiddenAuras then return false end
  local m = castMemory[memoryKey(u)]
  local t = m and m[spell]
  return t ~= nil and t > GetTime()
end
-- A buff's rank can't go on someone more than 10 levels under the level that rank is learned at
-- (the game answers "Target is too low level"). Every rank of each buff, this client's spell IDs; only
-- the ones you know count, so the extra item and creature versions in a list never matter.
HK.BUFF_RANK_IDS = {
  { 1243, 1244, 1245, 2791, 10937, 10938 }, -- Power Word: Fortitude
  { 21562, 21564 }, -- Prayer of Fortitude
  { 14752, 14818, 14819, 27841 }, -- Divine Spirit
  { 27681 }, -- Prayer of Spirit
  { 976, 10957, 10958 }, -- Shadow Protection
  { 27683 }, -- Prayer of Shadow Protection
  { 1459, 1460, 1461, 10156, 10157 }, -- Arcane Intellect
  { 23028 }, -- Arcane Brilliance
  { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, -- Mark of the Wild
  { 21849, 21850 }, -- Gift of the Wild
  { 467, 782, 1075, 8914, 9756, 9910 }, -- Thorns
  { 19740, 19834, 19835, 19836, 19837, 19838, 25291 }, -- Blessing of Might
  { 19742, 19850, 19852, 19853, 19854, 25290 }, -- Blessing of Wisdom
  { 20217 }, -- Blessing of Kings
  { 1038 }, -- Blessing of Salvation
  { 25782, 25916 }, -- Greater Blessing of Might
  { 25894, 25918 }, -- Greater Blessing of Wisdom
  { 25898 }, -- Greater Blessing of Kings
  { 25895 }, -- Greater Blessing of Salvation
}
-- Heals and protections that stay on the player follow the same level rule. Clicks on the frames read
-- these too (HK:ClickRank): every player rank, this client's spell IDs.
HK.CLICK_RANK_IDS = {
  { 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 }, -- Renew
  { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 }, -- Rejuvenation
  { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 }, -- Regrowth
  { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 }, -- Power Word: Shield
  { 408521, 1239242, 1239243 }, -- Riptide
  { 1022, 5599, 10278 }, -- Blessing of Protection
  { 6940, 20729 }, -- Blessing of Sacrifice
  { 1008, 8455, 10169, 10170 }, -- Amplify Magic
  { 604, 8450, 8451, 10173, 10174 }, -- Dampen Magic
}
local rankList, rankKnown = nil, {}
-- the ranks of one list you know, highest level first, with the level each is learned at
local function knownRanks(list)
  local ranks = rankKnown[list]
  if ranks then return ranks end
  ranks = {}
  for _, id in ipairs(list) do
    local known = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)
    if known == nil and IsSpellKnown then known = IsSpellKnown(id) end
    local lvl = known and C_Spell.GetSpellLevelLearned and C_Spell.GetSpellLevelLearned(id)
    if lvl and not issecret(lvl) and lvl > 0 then ranks[#ranks + 1] = { id = id, lvl = lvl } end
  end
  table.sort(ranks, function(a, b) return a.lvl > b.lvl end)
  rankKnown[list] = ranks
  return ranks
end
HK.ForgetRanks = function() wipe(rankKnown) end
-- which rank to cast on this player: the highest one their level can hold, false when none can,
-- or your best rank when the game says nothing about ranks or levels
function HK:RankFor(bestID, unit)
  if not bestID or issecret(bestID) or not unit then return bestID end
  if not rankList then
    rankList = {}
    for _, lists in ipairs({ self.BUFF_RANK_IDS, self.CLICK_RANK_IDS }) do
      for _, list in ipairs(lists) do
        for _, id in ipairs(list) do rankList[id] = list end
      end
    end
  end
  local list = rankList[bestID]
  if not list then return bestID end
  local tl = UnitLevel(unit)
  if issecret(tl) or not tl or tl <= 0 then return bestID end
  local ranks = knownRanks(list)
  if #ranks == 0 then return bestID end
  for _, r in ipairs(ranks) do
    if tl >= r.lvl - 10 then return r.id end
  end
  return false
end

-- a buff on someone, by its name in the player's language, or else by the spell IDs of its ranks: in
-- some languages a higher rank has another name than rank 1 (Portuguese Arcane Intellect), so the
-- name alone misses it
local rankSet = {}
function HK:BuffAura(u, name, filter)
  local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, u, self:Spell(name), filter)
  if ok and aura then return aura end
  local first = self.SPELL_IDS[name]
  if not first then return nil end
  local set = rankSet[first]
  if set == nil then
    set = false
    for _, list in ipairs(self.BUFF_RANK_IDS) do
      for _, id in ipairs(list) do
        if id == first then
          set = {}
          for _, x in ipairs(list) do set[x] = true end
          break
        end
      end
      if set then break end
    end
    rankSet[first] = set
  end
  if not set or not C_UnitAuras.GetAuraDataByIndex then return nil end
  for i = 1, 40 do
    local ok2, a = pcall(C_UnitAuras.GetAuraDataByIndex, u, i, filter)
    if not ok2 or not a then return nil end
    local id = a.spellId
    if not issecret(id) and set[id] then return a end
  end
  return nil
end

-- is the rank on them (an aura's spell id) lower than the best rank of `name` you know? Ranks read
-- from the spell's own subtext ("Rank 3", in any language: the number); no answer = not lower
function HK:WeakerRank(theirID, name, u, theirValue)
  if not theirID or issecret(theirID) or not (C_Spell and C_Spell.GetSpellSubtext) then return false end
  local mine = self:KnownBuff(name)
  local myID = mine and mine.spellID
  if not myID or issecret(myID) then return false end
  -- a player who can't hold your best rank is compared with the best one they can hold
  local fit = u and self:RankFor(myID, u)
  if fit == false then return false end
  if fit then myID = fit end
  if myID == theirID then return false end
  -- both values known: weaker only if it gives less than yours would (talents on both sides)
  local learned = myPoints[name]
  if theirValue and learned and learned.id == myID then return theirValue < learned.v end
  local function rank(id)
    local ok, t = pcall(C_Spell.GetSpellSubtext, id)
    if not ok or not t or issecret(t) then return nil end
    return tonumber(t:match("%d+"))
  end
  local theirs, ours = rank(theirID), rank(myID)
  return theirs ~= nil and ours ~= nil and theirs < ours
end
-- the reverse: a higher rank than any you know (from a higher level player). Your cast can't replace
-- it, so it counts until it ends, whatever "Rebuff with less than" says (a cast on top of it
-- can only fail)
function HK:StrongerRank(theirID, name)
  if not theirID or issecret(theirID) or not (C_Spell and C_Spell.GetSpellSubtext) then return false end
  local mine = self:KnownBuff(name)
  local myID = mine and mine.spellID
  if not myID or issecret(myID) or myID == theirID then return false end
  local function rank(id)
    local ok, s = pcall(C_Spell.GetSpellSubtext, id)
    if not ok or not s or issecret(s) then return nil end
    return tonumber(s:match("%d+"))
  end
  local theirs, ours = rank(theirID), rank(myID)
  return theirs ~= nil and ours ~= nil and theirs > ours
end
-- did you cast this buff? Its caster unit is you (or your pet), the way Blizzard's own aura code
-- asks it. (isFromPlayerOrPlayerPet means cast by ANY player: trusting it makes every player's buff
-- "yours".) No caster unit or a hidden one counts as someone else: theirs is then
-- kept until it ends, never replaced
function HK:CastByYou(aura)
  local fromPlayer = aura.isFromPlayerOrPlayerPet
  if not issecret(fromPlayer) and fromPlayer == false then return false end -- (not a player's at all)
  local src = aura.sourceUnit
  if not src or issecret(src) then return false end
  local ok, same = pcall(UnitIsUnit, src, "player")
  if ok and not issecret(same) and same == true then return true end
  local ok2, owned = pcall(UnitIsOwnerOrControllerOfUnit, "player", src)
  return ok2 and not issecret(owned) and owned == true
end
local function hasBuff(u, name, anyRank)
  local spell = HK:Spell(name)
  if remembered(u, spell) then return true end
  local b = next(bounced) and bounced[memoryKey(u)] -- (the player id only when someone is skipped)
  if b and b[spell] then
    if b[spell] > GetTime() then return true end
    b[spell] = nil
  end
  local ends = auraEnds[u]
  if not ends then
    ends = {} auraEnds[u] = ends auraDurations[u] = {}
  end
  local e, d = ends[spell], auraDurations[u][spell]
  if e == nil then
    local aura = HK:BuffAura(u, name, "HELPFUL")
    if not aura then
      ends[spell] = false
      return false
    end
    -- a lower rank than the best you know counts as missing: your stronger one goes out now (else
    -- someone wearing Fortitude rank 1 is never re-buffed). Ranks only: a
    -- talent-boosted buff of the same rank reads as equal; one stronger than yours makes the cast
    -- bounce, and `bounced` above then skips them until it ends
    local value = auraValue(aura)
    if not anyRank and value and HK:CastByYou(aura) then
      -- yours, with your best rank: that's what your cast gives now
      local mine = HK:KnownBuff(name)
      local myID = mine and mine.spellID
      if myID and not issecret(myID) and aura.spellId == myID then myPoints[name] = { id = myID, v = value } end
    end
    if not anyRank and HK:WeakerRank(aura.spellId, name, u, value) then
      ends[spell] = false
      return false
    end
    e, d = aura.expirationTime, aura.duration
    if issecret(e) then return true end -- (never in a scan: those run out of combat; not kept)
    if issecret(d) then d = nil end
    e = e or 0
    local full = d -- (the buff's real duration, learned below even when it's held)
    -- (-1: stronger than yours, held until it ends, see HK:StrongerRank)
    if not anyRank and HK:StrongerRank(aura.spellId, name) then d = -1 end
    -- someone else's buff (same rank or better, a weaker rank already went above) also counts until
    -- it ends: topping it up near its end would replace it with yours, and theirs may be stronger
    -- with talents (Improved Fortitude: same rank, more Stamina). Only your own get topped up
    if d ~= -1 and not HK:CastByYou(aura) then d = -1 end
    ends[spell], auraDurations[u][spell] = e, d or 0
    if not hiddenAuras then
      -- what they wear (carried into a battleground) and how long it lasts (learned for there)
      local key = memoryKey(u)
      seen[key] = seen[key] or {}
      seen[key][spell] = e > 0 and e or (GetTime() + UNTIL_CANCELLED)
      HK.db.buffDurations = HK.db.buffDurations or {}
      local known = HK.db.buffDurations[spell]
      if full and full > 0 then
        if known ~= 0 and full > (known or 0) then HK.db.buffDurations[spell] = full end
      elseif e == 0 and known == nil then
        HK.db.buffDurations[spell] = 0 -- (no end: lasts until cancelled)
      end
    end
  end
  if e == false then return false end
  if e == 0 then return true end
  if d == -1 then return e > GetTime() end
  -- less than the refresh time left counts as missing, so you top everyone up before a pull; never
  -- before three quarters of a short buff has run (a 5-minute blessing waits for its last 75 s)
  local threshold = HK.db.buffRefresh * 60
  if d and d > 0 then threshold = math.min(threshold, d * 0.25) end
  return e - GetTime() > threshold
end

-- Forever's camp buffs: variants of class buffs, exclusive with them. Each
-- benefit is a hidden buff (Boosted Stamina...) that addons can't list, on yourself or anyone; what
-- shows is one "Camp Benefits" buff whose tooltip has a line per benefit, "First Aid Kit: Stamina
-- increased by 8." Fortitude rank 1 (+4) on someone with the camp's +8 is
-- refused ("A more powerful spell is already active"): the bigger value wins. Lines are matched by
-- the camp object's name in your language (its spell), the first number on the line is the value
local CAMP_BENEFITS = 1229741
local CAMP = {
  ["Power Word: Fortitude"] = { 1230117, "First Aid Kit" }, -- Stamina, up to 56 (Fortitude rank 6: 70)
  ["Arcane Intellect"] = { 1229705, "Incense Candle" }, -- Intellect
  ["Divine Spirit"] = { 1229504, "Faction Banner" }, -- Spirit
  ["Blessing of Wisdom"] = { 1230564, "Mana Well" }, -- mana every 5 s
  ["Blessing of Kings"] = { 1229745, "Fish Bowl" }, -- all stats %
  ["Mark of the Wild"] = { 1230643, "Enchanted Lute" }, -- armor first
}
local labelCache = {} -- (each name looked up once: a lookup is a new table, twice a second otherwise)
local function spellLabel(id, en)
  local hit = labelCache[id]
  if hit then return hit end
  local info = C_Spell.GetSpellInfo(id)
  local n = info and info.name
  if n and not issecret(n) then
    n = n:gsub("\194\160", " "):gsub("\226\128\175", " ") -- (plain like the tooltip lines)
    labelCache[id] = n
    return n
  end
  return en
end
-- their camp benefits: label -> value, and when the buff ends (false: none), read once per unit
-- until auras are forgotten (every 30 s or on a change); out of combat only, like every scan
local function campLines(u)
  local seen = campSeen[u]
  if seen ~= nil then return seen end
  seen = false
  local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, u, spellLabel(CAMP_BENEFITS, "Camp Benefits"), "HELPFUL")
  local inst = ok and a and a.auraInstanceID
  if inst and not issecret(inst) and C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID then
    local ok2, tip = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, u, inst)
    if ok2 and tip and type(tip.lines) == "table" then
      seen = { ends = a.expirationTime }
      for _, line in ipairs(tip.lines) do
        local t = line.leftText
        if type(t) == "string" and not issecret(t) then
          -- (French puts a space before the colon, often a no-break one: "Trousse de secours : ...";
          -- colour codes and no-break spaces are made plain first)
          t = t:gsub("|cn[^:]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", " "):gsub("\226\128\175", " ")
          local label, rest = t:match("^%s*(.-)%s*:%s*(.+)$")
          local num = rest and rest:match("%d+[%.,]?%d*")
          if label and num then seen[label] = tonumber((num:gsub(",", "."))) end
        end
      end
    end
  end
  campSeen[u] = seen
  return seen
end
-- a camp benefit in your buff's place covers them, unless yours gives more (then the game lets
-- yours replace it: the upgrade is offered). Yours is learned like for talents; unknown = offer
-- (if the game refuses after all, the refusal is caught and Quick Buff moves on)
local function campCovers(u, name)
  local c = CAMP[name]
  local lines = c and campLines(u)
  if not lines then return false end
  local theirs = lines[spellLabel(c[1], c[2])]
  if not theirs then return false end
  local ends = lines.ends
  if ends and not issecret(ends) and ends > 0 and ends <= GetTime() then return false end
  local learned, mine = myPoints[name], HK:KnownBuff(name)
  if not (learned and mine and learned.id == mine.spellID) then return false end
  return learned.v <= theirs
end
HK.CampCovers = campCovers -- (for the recorder and tests)

-- a blessing, or another paladin's Greater Blessing of the same kind: the game refuses the normal one
-- on top of it ("A more powerful spell is already active"). Any rank of it counts, for as long as it lasts
local GREATER = { ["Blessing of Might"] = "Greater Blessing of Might", ["Blessing of Wisdom"] = "Greater Blessing of Wisdom",
  ["Blessing of Kings"] = "Greater Blessing of Kings" }
local function hasBlessing(u, blessing)
  if hasBuff(u, blessing) then return true end
  local greater = GREATER[blessing]
  if greater ~= nil and hasBuff(u, greater, true) then return true end
  return campCovers(u, blessing)
end

local function isFalse(v) return not issecret(v) and v == false end
local function isTrue(v) return not issecret(v) and v == true end

-- people a cast just failed on ("out of range"), skipped for a while so the button moves on
local skipUntil = {}

-- skip anyone the cast can't reach: gone, offline, dead, out of sight, out of range
local function canReceive(u)
  if not isTrue(UnitExists(u)) then return false end
  if skipUntil[u] and skipUntil[u] > GetTime() then return false end
  -- beyond sight (about 100 yd) the game can't target them at all and self-casts on you instead
  if u ~= "player" and isFalse(UnitIsVisible(u)) then return false end
  if isFalse(UnitIsConnected(u)) then return false end
  if isTrue(UnitIsDeadOrGhost(u)) then HK:ForgetCasts(u) return false end
  -- someone already fighting: Forever hides their buffs from addons, so they'd all look missing.
  -- On a pull the tank is in combat a moment before you are, and for that half second Quick Buff
  -- would ask for Fortitude on everyone
  if u ~= "player" and isTrue(UnitAffectingCombat(u)) then return false end
  if u ~= "player" then
    local inRange, checked = UnitInRange(u)
    if isTrue(checked) and isFalse(inRange) then return false end
  end
  return true
end

-- the buff's own range (30 yd for most, shorter than the 40 yd UnitInRange checks): someone
-- standing between the two would otherwise be offered and the cast would fail
local function inSpellRange(spell, u)
  if u == "player" or not spell then return true end
  spell = HK:Spell(spell)
  -- on Forever, UnitInRange is secret even out of combat, but the distance itself is readable
  -- (it comes back unchecked inside instances, where we fall back to the other checks)
  if UnitDistanceSquared then
    local d, checked = UnitDistanceSquared(u)
    if not issecret(d) and isTrue(checked) and type(d) == "number" then
      local r = rangeCache[spell]
      if not r then
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
        r = info and not issecret(info.maxRange) and info.maxRange
        if not r or r <= 0 then r = 30 end
        rangeCache[spell] = r
      end
      if d > r * r then return false end
    end
  end
  if C_Spell and C_Spell.IsSpellInRange then
    local ok, r = pcall(C_Spell.IsSpellInRange, spell, u)
    if ok and isFalse(r) then return false end
  elseif IsSpellInRange then
    local ok, r = pcall(IsSpellInRange, spell, u)
    if ok and not issecret(r) and r == 0 then return false end
  end
  return true
end

-- (the same lists every time, refilled: a new one per scan would be garbage)
local PARTY, RAID, SELF = { "player", "party1", "party2", "party3", "party4" }, {}, { "player" }
for i = 1, 40 do RAID[i] = "raid" .. i end
local raidList = {}
local function groupUnits()
  if not isTrue(IsInRaid()) then return PARTY end
  local n = GetNumGroupMembers()
  if issecret(n) then n = 40 end
  wipe(raidList)
  for i = 1, math.min(n, 40) do raidList[i] = RAID[i] end
  return raidList
end

-- the weapon tooltip's enchant line ("Rockbiter 1 (60 min)") as a pattern per time unit, from the
-- game's own (translated) formats; "|4hour:hours;" plural parts match any word. Some languages
-- number the parts ("%1$s (%2$d Min.)"): the numbers come off first, or "%1" reads as a capture
local ENCHANT_TIMES = {}
for _, t in ipairs({ { ITEM_ENCHANT_TIME_LEFT_SEC or "%s (%d sec)", 1 },
    { ITEM_ENCHANT_TIME_LEFT_MIN or "%s (%d min)", 60 },
    { ITEM_ENCHANT_TIME_LEFT_HOURS or "%s (%d hour)", 3600 } }) do
  local p = t[1]:gsub("%%%d+%$", "%%"):gsub("([%(%)%.%-%+%[%]%^%$%?%*])", "%%%1"):gsub("|4[^;]*;", "%%S+")
  p = "^" .. p:gsub("%%s", ".+"):gsub("%%d", "(%%d+)") .. "$"
  ENCHANT_TIMES[#ENCHANT_TIMES + 1] = { p, t[2] }
end

-- seconds left on your main-hand enchant from its tooltip, or nil. Forever's GetWeaponEnchantInfo
-- says false with Rockbiter on, and it's no buff either: only the tooltip shows it.
-- Kept until your gear changes or 10 s pass (each read is a new table); "no enchant" only 2 s, in
-- case the tooltip wasn't loaded yet (just logged in). Putting the enchant on changes your gear:
-- Quick Buff looks again right away instead of on its next tick
local tipLeft, tipAt = nil, 0
local gear = CreateFrame("Frame")
gear:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
gear:SetScript("OnEvent", function()
  tipAt = 0
  HK:Soon("buffs", function() HK:RefreshBuffs() end)
end)
local function enchantFromTooltip()
  if GetTime() - tipAt < (tipLeft and 10 or 2) then return tipLeft end
  tipAt, tipLeft = GetTime(), nil
  local ok, tip = pcall(C_TooltipInfo.GetInventoryItem, "player", 16)
  for _, l in ipairs(ok and tip and tip.lines or {}) do
    local text = l.leftText
    if text and not issecret(text) then
      for _, t in ipairs(ENCHANT_TIMES) do
        local n = tonumber(text:match(t[1]))
        if n then tipLeft = n * t[2] return tipLeft end
      end
    end
  end
  return nil
end

-- your main-hand enchant (your own weapon: readable out of combat). Classic's 5-minute enchants
-- wait for their last 75 s; Forever's 60-minute ones follow the usual refresh time, like armors
local function hasWeaponEnchant()
  -- no weapon in your main hand: nothing to enchant, so nothing missing
  local item = GetInventoryItemID("player", 16)
  if not issecret(item) and not item then return true end
  local has, msLeft = GetWeaponEnchantInfo()
  if issecret(has) or issecret(msLeft) then return true end
  if has then return (msLeft or 0) / 1000 > math.min(HK.db.buffRefresh * 60, 75) end
  local left = enchantFromTooltip()
  return left ~= nil and left > HK.db.buffRefresh * 60
end

-- having any of a buff's alternatives counts (Ice Armor instead of Mage Armor is fine)

local function hasAnyBuff(u, buff)
  if buff.weapon then return hasWeaponEnchant() end
  for _, name in ipairs(namesOf(buff)) do
    if hasBuff(u, name) then return true end
  end
  -- the group version counts too: never Fortitude on top of Prayer of Fortitude
  if buff.group and hasBuff(u, buff.group.name) then return true end
  return campCovers(u, buff.name)
end

-- who a group buff cast on `aim` reaches: the aim, and everyone in your party or raid a cast could
-- reach (the group versions reach the whole raid on Forever, every raid group at once). The same
-- checks as the scan: inside instances range can't always be read, and in a battleground anyone
-- counted here isn't offered the buff again for most of an hour, so someone in doubt is left out
local function groupReach(aim, spell, out)
  for _, u in ipairs(groupUnits()) do
    if u == aim or (canReceive(u) and inSpellRange(spell, u)) then out[#out + 1] = u end
  end
  return out
end
-- how many are in your party or raid (the party's list always has five slots)
local function groupSize()
  local n = 0
  for _, u in ipairs(groupUnits()) do
    if isTrue(UnitExists(u)) then n = n + 1 end
  end
  return n
end

-- the group version, if the option is on, you know it and can cast it now (the game says not
-- usable when the reagent is missing, so no reagent means single buffs)
local function groupSpell(buff)
  local g = buff.group
  -- each group buff has its own tick in Buffs to watch
  if not g or HK.cdb.buffsOff[g.name] then return nil end
  local info = HK:KnownBuff(g.name)
  if not info then return nil end
  local usable = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(HK:Spell(g.name))
  if usable == false then return nil end
  return HK:Spell(g.name), info
end

-- Optional per-character preference: Gift even for a single recipient, including strangers.
-- Keep the usual single-target fallback when Gift is unknown, unusable or too high level.
local function preferredGift(buff, unit)
  local name, info, rank
  if HK.cdb.preferGiftOfTheWild and buff.name == "Mark of the Wild" then
    name, info = groupSpell(buff)
    if name then
      rank = HK:RankFor(info.spellID, unit)
      if rank == false then name, info, rank = nil, nil, nil end
    end
  end
  return name, info, rank
end

local function itemCount(id)
  if not id then return 0 end
  local fn = C_Item and C_Item.GetItemCount or GetItemCount
  return fn and fn(id) or 0
end

-- reagents for your class's group buffs, for the button's tooltip: "Sacred Candle: 12"
function HK:GroupReagentLine()
  local _, cls = UnitClass("player")
  for _, buff in ipairs(HK.CLASS_BUFFS[cls] or {}) do
    local g = buff.group
    if g and g.reagent and HK:KnownBuff(g.name) then
      local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(g.reagent) or L["Reagents"]
      return L["%s: %d"]:format(name, itemCount(g.reagent) + itemCount(g.reagent2))
    end
  end
end

-- is there a group finder tank in your group? (worked out once per scan)
local tankCache
local function groupHasTank()
  if tankCache ~= nil then return tankCache end
  tankCache = false
  if IsInGroup() then
    local raid = IsInRaid()
    for i = 1, GetNumGroupMembers() do
      local u = raid and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
      local role = UnitGroupRolesAssigned(u)
      if not issecret(role) and role == "TANK" then tankCache = true break end
    end
  end
  return tankCache
end

-- (by player id first: UnitIsUnit can answer a secret inside instances, read as "not you")
local function isYou(u)
  if u == "player" then return true end
  local ok, g = pcall(UnitGUID, u)
  if ok and g and not issecret(g) then return g == UnitGUID("player") end
  local ok2, same = pcall(UnitIsUnit, u, "player")
  return ok2 and not issecret(same) and same or false
end

-- some buffs only matter for some people: Arcane Intellect on mana users, Thorns on tanks (and
-- on yourself when you're solo or the group has no tank, so a levelling druid gets it too).
-- The Buffs tab's "Thorns on" changes that last one: only you, or everyone (HK.cdb.thornsOn).
local function wants(buff, u)
  if buff.mana then
    local pType = UnitPowerType(u)
    if not issecret(pType) and pType ~= 0 then return false end
  end
  if buff.tank then
    local pick = HK.cdb and HK.cdb.thornsOn
    if pick == "all" then return true end
    if pick == "me" then return isYou(u) end
    local role = UnitGroupRolesAssigned(u)
    local isTank = not issecret(role) and role == "TANK"
    if not isTank and not (isYou(u) and not groupHasTank()) then return false end
  end
  if buff.notTank then
    local role = UnitGroupRolesAssigned(u)
    if not issecret(role) and role == "TANK" then return false end
    if isYou(u) and hasBuff(u, "Righteous Fury") then return false end
  end
  return true
end

-- the scan's working lists, emptied and refilled each time (new ones twice a second would be garbage)
local need, covered, castSlot = {}, {}, {}
-- which spell each missing-buff mark stands for (icon -> spell ID), so hovering a mark can name it
HK.markSpell = HK.markSpell or {}
local function addMissing(u, icon, spellID)
  if icon and spellID then HK.markSpell[icon] = spellID end
  local list = missing[u]
  if not list then list = {} missing[u] = list end
  list[#list + 1] = icon
end
-- the first cast found becomes the button's (one table, refilled); one on you wins over anyone
-- else's, so a buff you're missing goes out first, in a raid too where your slot can be anywhere
local function onYou(unit)
  return isYou(unit)
end
local function offer(name, unit, icon, group, weapon, rankID)
  local mine = onYou(unit)
  if nextCast and (castSlot.mine or not mine) then return end
  castSlot.name, castSlot.unit, castSlot.icon = name, unit, icon
  castSlot.group, castSlot.weapon, castSlot.mine = group, weapon, mine
  castSlot.rankID = rankID
  nextCast = castSlot
end

-- Buffs for one player at a time (Oath of Light, Fear Ward), so not "who is missing it" like the others.
-- - yours is on someone: nothing to do until it runs low, then offered again ON THAT SAME PLAYER
--   (moved by hand to someone else: Quick Buff never asks you to move it back)
-- - on nobody: offered on the player picked in the Buffs tab: a tank by default (you when solo or
--   the group has no tank), tanks only (nobody then), only you, or one player by name (not in the
--   group: the tank rule)
-- - with a cooldown (Fear Ward): nothing while the spell is cooling down
-- In battlegrounds the game hides buffs, so who wears yours can't be read: only a buff whose
-- cooldown is as long as the buff (Fear Ward) is offered there, on the picked player, once it's
-- ready again (yours has ended by then)
local function onePick(units, key)
  local pick = HK.cdb and HK.cdb[key]
  if pick == "me" then return "player" end
  if pick and pick ~= "tanks" then
    for _, u in ipairs(units) do
      local name = isTrue(UnitExists(u)) and UnitName(u)
      if name and not issecret(name) and name == pick then return u end
    end
  end
  for _, u in ipairs(units) do
    local role = isTrue(UnitExists(u)) and UnitGroupRolesAssigned(u)
    if role and not issecret(role) and role == "TANK" then return u end
  end
  if pick == "tanks" then return nil end -- (Tanks only: nobody to offer it to, solo or without a tank)
  return "player"
end
-- the spell still cooling down (a global cooldown aside)? Unreadable: offered, the game says if not
-- ready (or `unreadable`, when that answer should be taken instead)
local function coolingDown(id, unreadable)
  if not (id and C_Spell and C_Spell.GetSpellCooldown) then return unreadable or false end
  local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
  if not ok or type(cd) ~= "table" then return unreadable or false end
  local start, dur = cd.startTime, cd.duration
  if issecret(start) or issecret(dur) or not start or not dur then return unreadable or false end
  return dur > 2 and start > 0 and start + dur - GetTime() > 0.5
end
local function oneScan(buff, spell, info)
  if hiddenAuras then
    -- (a cooldown that can't be read counts as running: never offered over and over)
    if not buff.cooldown or coolingDown(info.spellID, true) then return end
    local u = onePick(groupUnits(), buff.one)
    if u and canReceive(u) and inSpellRange(spell, u) then
      addMissing(u, info.iconID, info.spellID)
      count = count + 1
      offer(spell, u, info.iconID)
    end
    return
  end
  if buff.cooldown and coolingDown(info.spellID) then return end
  local units = groupUnits()
  local holder, left
  for _, u in ipairs(units) do
    if isTrue(UnitExists(u)) then
      local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, u, spell, "HELPFUL|PLAYER")
      if ok and aura then
        local e = aura.expirationTime
        holder = u
        left = (not issecret(e) and e and e > 0) and (e - GetTime()) or math.huge
        break
      end
    end
  end
  local u = holder
  if holder then
    if left > math.min(HK.db.buffRefresh * 60, durationOf(spell) * 0.25) then return end
  else
    u = onePick(units, buff.one)
    -- (a Fear Ward from another priest already on them: yours would only replace it)
    if u and buff.cooldown and hasBuff(u, buff.name, true) then return end
  end
  if u and canReceive(u) and inSpellRange(spell, u) then
    addMissing(u, info.iconID, info.spellID)
    count = count + 1
    offer(spell, u, info.iconID)
  end
end

-- the preview's tank stand-ins wear your Oath (Frames.lua): a paladin with it not set to Off
function HK:OathOnPreview()
  if select(2, UnitClass("player")) ~= "PALADIN" then return false end
  for _, buff in ipairs(CLASS_BUFFS.PALADIN) do
    if buff.one == "oathOn" then return self:Watching(buff) end
  end
  return false
end

local scanTarget -- (the target's pass, defined below: it runs at the end of every scan)
-- count = casts still needed (a group buff covering four people is one cast)
-- your own value for a buff, read from yourself before anyone else is compared (in a raid you
-- can be raid30: everyone before you would go by ranks); at most every 10 s per buff until known
local triedMine = {}
local function learnMine(name)
  if myPoints[name] or (triedMine[name] or 0) > GetTime() then return end
  triedMine[name] = GetTime() + 10
  local mine = HK:KnownBuff(name)
  local myID = mine and mine.spellID
  if not myID or issecret(myID) then return end
  local aura = HK:BuffAura("player", name, "HELPFUL")
  if not aura or aura.spellId ~= myID or not HK:CastByYou(aura) then return end
  local value = auraValue(aura)
  if value then myPoints[name] = { id = myID, v = value } end
end

local function scan()
  for _, list in pairs(missing) do wipe(list) end
  nextCast, count = nil, 0
  tankCache = nil
  if UnitIsDeadOrGhost("player") then return end -- nothing can be cast until you're back
  local _, cls = UnitClass("player")
  for _, buff in ipairs(CLASS_BUFFS[cls] or {}) do
    if not buff.weapon then for _, n in ipairs(namesOf(buff)) do learnMine(n) end end
  end
  if cls == "PALADIN" then for _, n in ipairs(HK.BLESSINGS or {}) do learnMine(n) end end
  if cls == "PALADIN" then
    for _, u in ipairs(groupUnits()) do
      local slot = canReceive(u) and blessingSlot(u)
      local blessing = slot and HK:BlessingFor(slot)
      local info = blessing and HK:KnownBuff(blessing)
      local rank = info and HK:RankFor(info.spellID, u)
      if rank ~= false and blessing and inSpellRange(blessing, u) and not hasBlessing(u, blessing) then
        count = count + 1
        addMissing(u, info.iconID, info.spellID)
        offer(HK:Spell(blessing), u, info.iconID, nil, nil, rank)
      end
    end
  end
  for _, buff in ipairs(CLASS_BUFFS[cls] or {}) do
    local spell, info
    if HK:Watching(buff) then spell, info = HK:BuffSpell(buff) end
    if spell and buff.one then
      oneScan(buff, spell, info)
    elseif spell then
      wipe(need) wipe(covered)
      for _, u in ipairs(buff.self and SELF or groupUnits()) do
        if canReceive(u) and HK:RankFor(info.spellID, u) ~= false and inSpellRange(spell, u) and wants(buff, u)
          and not hasAnyBuff(u, buff) then
          addMissing(u, info.iconID, info.spellID)
          need[#need + 1] = u
        end
      end
      -- enough people missing it anywhere in the party or raid: one group cast for all of them (it
      -- reaches every raid group), aimed at you when you need it too
      local gName, gInfo = groupSpell(buff)
      local gift, _, giftRank = preferredGift(buff, need[1])
      if gName and #need > 0 and (#need >= HK.db.groupBuffMin or gift) then
        local aim = need[1]
        for _, u in ipairs(need) do
          if isYou(u) then aim = u break end
        end
        count = count + 1
        offer(gName, aim, gInfo.iconID, true, nil, #need == 1 and giftRank or nil)
        for _, u in ipairs(need) do covered[u] = true end
      end
      for _, u in ipairs(need) do
        if not covered[u] then
          count = count + 1
          offer(spell, u, info.iconID, nil, buff.weapon, HK:RankFor(info.spellID, u))
        end
      end
    end
  end
  scanTarget()
end

-- your target outside the group (Buffs tab, Quick Buff: Your group and target): a friendly player, not you, not in
-- your party or raid. Offered after the group's buffs (offer keeps the first one found)
local function targetStranger()
  if not (HK.db and HK.db.quickBuffTarget) then return false end -- (Buffs tab, Quick Buff dropdown)
  if not isTrue(UnitExists("target")) or not isTrue(UnitIsPlayer("target")) then return false end
  if not isTrue(UnitIsFriend("player", "target")) or isYou("target") then return false end
  if isTrue(UnitInParty("target")) then return false end
  local raidIndex = UnitInRaid("target") -- (an index or nil; compared only when readable)
  if issecret(raidIndex) or raidIndex ~= nil then return false end
  return true
end
function scanTarget()
  if not targetStranger() or not canReceive("target") then return end
  local _, cls = UnitClass("player")
  if cls == "PALADIN" then
    local slot = blessingSlot("target")
    local blessing = slot and HK:BlessingFor(slot)
    local info = blessing and HK:KnownBuff(blessing)
    local rank = info and HK:RankFor(info.spellID, "target")
    if rank ~= false and blessing and inSpellRange(blessing, "target") and not hasBlessing("target", blessing) then
      count = count + 1
      addMissing("target", info.iconID, info.spellID)
      offer(HK:Spell(blessing), "target", info.iconID, nil, nil, rank)
    end
  end
  for _, buff in ipairs(CLASS_BUFFS[cls] or {}) do
    local spell, info
    -- (Oath of Light and Fear Ward stay on the one player the Buffs tab picks, never on a stranger you target)
    if not buff.self and not buff.weapon and not buff.one and HK:Watching(buff) then spell, info = HK:BuffSpell(buff) end
    local rank = spell and HK:RankFor(info.spellID, "target")
    if spell and rank ~= false and inSpellRange(spell, "target") and wants(buff, "target") and not hasAnyBuff("target", buff) then
      local gift, giftInfo, giftRank = preferredGift(buff, "target")
      if gift and inSpellRange(gift, "target") then
        spell, info, rank = gift, giftInfo, giftRank
      end
      count = count + 1
      addMissing("target", info.iconID, info.spellID)
      offer(spell, "target", info.iconID, gift and spell == gift or nil, nil, rank)
    end
  end
end

-- "+2 more": how many others still need a buff after this cast
local function moreText(n)
  if n <= 1 then return "" end
  return n == 2 and L["+1 more"] or L["+%d more"]:format(n - 1)
end

-- the lowest bottom and highest top of the visible frames in a list, on screen
local function scanCells(cells, lowest, highest)
  if not cells then return lowest, highest end
  for _, b in ipairs(cells) do
    -- (the target frame isn't part of the group: in its own spot it would pull the button away)
    if b:IsVisible() and not b.isTarget then
      local bottom, top = b:GetBottom(), b:GetTop()
      if bottom then
        bottom = bottom * b:GetEffectiveScale()
        if not lowest or bottom < lowest then lowest = bottom end
      end
      if top then
        top = top * b:GetEffectiveScale()
        if not highest or top > highest then highest = top end
      end
    end
  end
  return lowest, highest
end

-- the button's spot, applied only when it changes (not twice a second while up);
-- forgotten when something else may have moved it (PlaceBuffButton, buttonOff)
local placed = {}
local function anchorAt(point, y)
  if placed.point == point and placed.y == y then return end
  placed.point, placed.y = point, y
  button:ClearAllPoints()
  button:SetPoint(point, HK.anchor, point, 0, y)
end

-- Where it shows (Buffs tab): "frames" (with your frames) or "own" (its own spot
-- and Move bar, like Show your target in its own frame). Screenshot mode keeps it with the frames
function HK:BuffPlace()
  if self.shotActive or not self.db or self.db.buffPlace ~= "own" then return "frames" end
  return "own"
end

-- the spot the button has right now, as a saved spot: picking "Anywhere you like" the first time
-- starts it exactly where it was, so nothing jumps (like the target frame's attachedSpot)
function HK:BuffCurrentSpot()
  local issecret = HK.issecret
  local l, t = button and button:GetLeft(), button and button:GetTop()
  -- (frames growing down: the button sat right under them, and its Move bar would land on your last
  -- frame, hidden behind it. It steps down by the bar's height, so the bar shows in the gap and the
  -- small move says it's on its own now. Frames growing up: it sits above them, room already)
  local growsDown = not (HK.db.growFrom or "TOPLEFT"):find("BOTTOM")
  local step = growsDown and (18 + 2 + 4) * HK:FrameScale() or 0 -- (the bar, its gap, a little air)
  if l and t and not issecret(l) and not issecret(t) then
    local k = button:GetScale()
    return { "TOPLEFT", "BOTTOMLEFT", l * k, t * k - step }
  end
  -- (no spot to read, e.g. picked during a fight before any buff showed: under the lowest frame
  -- showing, on the frames' side; the button's own placement uses the same measures)
  local a = HK.anchor
  local al, at = a and a:GetLeft(), a and a:GetTop()
  if al and at then
    local ui = UIParent:GetEffectiveScale()
    local lowest = scanCells(HK.cells)
    local k = a:GetScale()
    local y = (lowest and (lowest / ui - 4) or (at * k - 60)) - step
    return { "TOPLEFT", "BOTTOMLEFT", al * k, y }
  end
  return { "CENTER", "CENTER", 0, -150 }
end

-- its own anchor, placed from the saved spot at the frames' scale (out of combat only: the button
-- hangs from it, and nothing that holds a cast button moves in a fight)
function HK:PlaceBuffAnchor()
  local a = self.buffAnchor
  if not a or InCombatLockdown() or self.moving == a then return end
  if not self.db.buffPoint then self.db.buffPoint = self:BuffCurrentSpot() end
  local p, k = self.db.buffPoint, self:FrameScale()
  a:SetScale(k)
  a:ClearAllPoints()
  a:SetPoint(p[1], UIParent, p[2], p[3] / k, p[4] / k)
end

-- the Buffs tab changed Where it shows: everything follows now, or once the fight is over
function HK:BuffPlaceChanged()
  wipe(placed)
  self:Safe("buffPlace", function()
    wipe(placed)
    if self:BuffPlace() == "own" then self:PlaceBuffAnchor() end
    self:SyncTargetBars() -- (its Move bar)
    self:RefreshBuffs()
    self:PlaceBuffButton()
    if self.RefreshEditBoxes then self:RefreshEditBoxes() end
  end)
end

-- with your frames: just under the lowest visible heal frame, attached to them so it moves with
-- them. In its own spot: hanging from its own anchor, whatever the frames do
local function place()
  local own = HK:BuffPlace() == "own"
  -- nothing moved since the last placement (HK.frameStamp: Layout, frames appearing or leaving):
  -- the spot is still right
  if placed.point and placed.stamp == HK.frameStamp and placed.own == own then return end
  placed.stamp = nil
  -- the lowest frame showing: your real frames, or the preview's stand-ins (screenshots, preview)
  -- measured on screen, since the frames and the button can have different scales
  local lowest, highest
  if not own then
    lowest, highest = scanCells(HK.cells)
    lowest, highest = scanCells(HK.previewCells, lowest, highest)
  end
  -- the frames' Scale (Layout tab) applies to the button too, and it sits at the frames' own
  -- spacing (Space between frames, overlaps included), so it reads as part of the stack
  if not InCombatLockdown() and HK.FrameScale and not HK.shotActive then
    local scale = HK:FrameScale()
    if button:GetScale() ~= scale then button:SetScale(scale) placed.point = nil end
  end
  local top = HK.anchor:GetTop()
  local bEff = button:GetEffectiveScale()
  -- as wide as one frame (the Width setting), so it lines up with the column above; long names
  -- are cut with "...", the tooltip has them in full
  local width = HK.db.width * HK.anchor:GetEffectiveScale() / bEff
  if placed.width ~= width then button:SetWidth(width) placed.width = width end
  if own and HK.buffAnchor then
    if placed.point ~= "OWN" then
      placed.point, placed.y = "OWN", nil
      button:ClearAllPoints()
      button:SetPoint("TOPLEFT", HK.buffAnchor, "TOPLEFT")
    end
    placed.own, placed.stamp = true, HK.frameStamp
    return
  end
  placed.own = false
  -- on the far side from where the frames grow (Grow from): under frames that grow down, over frames
  -- that grow up, lined up with the anchor's side
  local corner = HK.db.growFrom or "TOPLEFT"
  local side = HK:GrowSide() -- ("" from the middle: centered under or over them)
  local aEff = HK.anchor:GetEffectiveScale()
  local gap = (HK.FrameGap and HK:FrameGap() or 2) * aEff / bEff
  if corner:find("BOTTOM") then
    local bottom = HK.anchor:GetBottom()
    if highest and bottom then
      anchorAt("BOTTOM" .. side, (highest - bottom * aEff) / bEff + gap)
    else
      anchorAt("BOTTOM" .. side, 0)
    end
  elseif lowest and top then
    anchorAt("TOP" .. side, (lowest - top * aEff) / bEff - gap)
  else
    -- no frame showing (solo with your own frame hidden): sit where the frames would start
    anchorAt("TOP" .. side, 0)
  end
  -- remembered only when the frames' spots were known (right after a layout they can still be
  -- unset: worked out again on the next pass then)
  if lowest or highest then placed.stamp = HK.frameStamp end
end

-- right after the frames move (size, spacing, preview): follow them now, not on the next tick
function HK:PlaceBuffButton()
  wipe(placed)
  if button and button:IsShown() and not InCombatLockdown() then place() end
end

-- with your frames right now, even with nothing to buff (the Buffs tab reads this spot just before
-- "Anywhere you like" takes over, so the button starts exactly there)
function HK:BuffAttachNow()
  if not button or InCombatLockdown() or self:BuffPlace() == "own" then return end
  wipe(placed)
  place()
end

-- a frame's missing-buff mark, touched only when it changes: setting every mark of every frame (hidden
-- ones and the preview's 40 too) twice a second is about 1,700 calls a second with their
-- trims
local function setMark(t, icon)
  if not icon then
    if t.hkIcon then t:Hide() t.hkIcon = nil end
  elseif t.hkIcon ~= icon then
    t:SetTexture(icon)
    t:Show()
    t.hkIcon = icon
  end
end

local function hideMarkers()
  for _, b in ipairs(HK.cells) do
    for _, t in ipairs(b.missing) do setMark(t, nil) end
    b.hkMarked = nil
  end
end

-- the button off (no attribute change when it already is)
local shownCast = {} -- what the button shows now (its text and spell are set only when that changes)
local function buttonOff()
  if button:GetAttribute("type") ~= nil then button:SetAttribute("type", nil) end
  if button:IsShown() then button:Hide() end
  shownCast.name, shownCast.sample = nil, nil
  wipe(placed)
end

-- screenshot sequence: a made-up Quick Buff line under the stand-in frames (nothing castable)
function HK:ShowcaseBuff(on)
  if not button or InCombatLockdown() then return end
  self.showcaseBuff = on
  shownCast.name = nil -- (its made-up text replaces the real one: set the real one again after)
  if on then
    button:SetAttribute("type", nil)
    button.icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
    button.spellName = HK:Spell("Power Word: Fortitude")
    button.title:SetText("Grimsby")
    button.who:SetText(moreText(3))
    place()
    button:Show()
  else
    self:RefreshBuffs()
  end
end

local inEncounter -- a boss fight has started (ENCOUNTER_START): see the events below
local buffsDirty = true -- someone's buffs changed since the last check
function HK:RefreshBuffs()
  if not button or InCombatLockdown() or inEncounter then return end
  buffsDirty = false
  if self.showcaseBuff then place() return end
  -- the mid-fight store shots: no button and no marks, as in a real fight (Showcase.lua)
  if self.showcaseNoBuff then
    hideMarkers()
    buttonOff()
    return
  end
  -- both features off: nothing to scan
  if not self.db.buffHelper and (self.db.missingSize or 0) <= 0 then
    hideMarkers()
    buttonOff()
    return
  end
  -- marks on the frames and the button are separate settings; both use the same scan
  self:BuffScan()
  self:BuffMarks()
  self:BuffButton()
end
-- (the three steps as methods, so /kit perf measures each)
function HK:BuffScan() scan() end
-- (a frame with no mark showing and none to show is skipped: going through all ~140 frames' marks,
-- hidden and preview ones too, is most of Quick Buff's time)
-- the Details tab's preview: a sample mark on your stand-in and the second frame, so the Missing
-- buffs size shows on something; your class's first buff, Fortitude's icon if none
local sampleMarks, sampleName
-- your class's first buff: its icon (Fortitude's if none) and name, for the samples below
local function sampleBuff()
  if not sampleMarks then
    local _, cls = UnitClass("player")
    local first = CLASS_BUFFS[cls] and CLASS_BUFFS[cls][1]
    local info = first and HK:KnownBuff(first.name)
    local icon = info and info.iconID
    if not icon and first and HK.SPELL_IDS[first.name] and C_Spell and C_Spell.GetSpellTexture then
      icon = C_Spell.GetSpellTexture(HK.SPELL_IDS[first.name])
    end
    sampleMarks = { icon or 135987 }
    HK.markSpell[icon or 135987] = (info and info.spellID) or (first and HK.SPELL_IDS[first.name]) or 1243
    sampleName = first and HK:Spell(first.name) or HK:Spell("Power Word: Fortitude")
  end
  return sampleMarks, sampleName
end
local function previewMarks(b)
  if HK.plainPreview or HK.shotActive then return nil end -- (the Details tab only; shots show yours)
  local opts = b.fake[4]
  if not (opts and (opts.me or b == HK.previewCells[2])) then return nil end
  return (sampleBuff())
end

-- Show frames on Never: the preview has no frames, so with nothing to buff right now the setup
-- window shows a sample Quick Buff where the button appears (nothing castable), so you see where
-- it sits and what it looks like
local function sampleButton()
  local icons, name = sampleBuff()
  if not (shownCast.sample and button:IsShown()) then
    button:SetAttribute("type", nil)
    button.icon:SetTexture(icons[1])
    button.spellName = name
    button.title:SetText(L["You"])
    local short = (name or ""):gsub(L["^Blessing of "], ""):gsub("^%l", string.upper)
    button.who:SetText(short)
    button.who:SetTextColor(0.7, 0.7, 0.7)
    wipe(shownCast)
    shownCast.sample = true
  end
  place()
  button:Show()
end
-- the missing-buff marks, bottom right: after the group marks there, and one slot further when a
-- big defensive takes the corner
function HK:PlaceMissingMarks(b)
  local F = HK.F
  local ms = math.max(self.db.missingSize or 0, 1)
  for i, t in ipairs(b.missing or {}) do
    t:ClearAllPoints()
    t:SetPoint("BOTTOMRIGHT", -(F.ICON_IN + (b.hkCornerShift or 0) + (i - 1 + (b.hkMarkShift or 0)) * (ms + F.ICON_GAP)), F.ICON_IN)
  end
end
function HK:BuffMarks()
  local on = (self.db.missingSize or 0) > 0
  for _, b in ipairs(self.cells) do
    -- preview stand-ins all point at you: they'd all wear YOUR missing buffs, so they get none
    -- (except the screenshot mode's stand-in for you, which shows yours on purpose, and the
    -- Details tab's sample marks)
    local icons = on and (not b.fake or (b.fake[4] and b.fake[4].realAuras)) and missing[b.unit]
    if on and b.fake and not icons then icons = previewMarks(b) end
    if icons and #icons == 0 then icons = nil end
    if icons and not b:IsVisible() then icons = nil end
    if icons or b.hkMarked then
      for i, t in ipairs(b.missing) do setMark(t, icons and icons[i]) end
      b.hkMarked = icons and true or nil
    end
    -- a big defensive takes the bottom-right corner first: the marks step one slot to the left
    -- (marks show out of combat only, when auras can be read)
    if icons and not b.fake and C_UnitAuras and C_UnitAuras.GetUnitAuras then
      local shift = 0
      local ok, list = pcall(C_UnitAuras.GetUnitAuras, b.unit, "HELPFUL")
      for _, aura in ipairs(ok and type(list) == "table" and list or {}) do
        local id = aura.spellId
        if id and not issecret(id) and (HK.BIG_DEFENSIVES[id] or HK.EXTERNAL_DEFENSIVES[id]) then
          shift = 1
          break
        end
      end
      if shift ~= (b.hkMarkShift or 0) then
        b.hkMarkShift = shift
        HK:PlaceMissingMarks(b)
      end
    end
  end
end
function HK:BuffButton()
  local c = nextCast
  if self.db.buffHelper and c and button:IsShown() and shownCast.name == c.name and shownCast.unit == c.unit
    and shownCast.icon == c.icon and shownCast.group == c.group and shownCast.weapon == c.weapon
    and shownCast.count == count then
    place() -- the same cast as already shown: only follow the frames
    HK:QuickBuffHint(button) -- (its one-time callout waits while the welcome is up)
  elseif self.db.buffHelper and c then
    shownCast.sample = nil
    shownCast.name, shownCast.unit, shownCast.icon = c.name, c.unit, c.icon
    shownCast.group, shownCast.weapon, shownCast.count = c.group, c.weapon, count
    place()
    button:SetAttribute("type", "spell")
    button:SetAttribute("spell", nextCast.rankID or castById[nextCast.name] or nextCast.name)
    button:SetAttribute("unit", nextCast.unit)
    -- the button is as narrow as a frame: it says WHO (the icon says which buff, the tooltip
    -- names it), then how many more are waiting, or the buff's name when nobody else is
    button.icon:SetTexture(nextCast.icon)
    button.spellName = nextCast.name
    if nextCast.group then
      if isTrue(IsInRaid()) then
        pcall(button.title.SetFormattedText, button.title, L["%s's group"], UnitName(nextCast.unit))
      else
        button.title:SetText(L["Your group"])
      end
    elseif nextCast.weapon then
      button.title:SetText(L["Your weapon"])
    elseif nextCast.unit == "player" then
      button.title:SetText(L["You"])
    else
      pcall(button.title.SetText, button.title, UnitName(nextCast.unit))
    end
    -- second line: "+2 more" when others are waiting, else the spell's name in grey ("Might" for a
    -- blessing), so a single-line button never looks half empty
    local more = moreText(count)
    if more ~= "" then
      button.who:SetText(more)
      button.who:SetTextColor(1, 1, 1)
    else
      local short = (nextCast.name or ""):gsub(L["^Blessing of "], ""):gsub("^%l", string.upper)
      button.who:SetText(short)
      button.who:SetTextColor(0.7, 0.7, 0.7)
    end
    button:Show()
    -- the first time it appears: a one-time callout saying what it does
    HK:QuickBuffHint(button)
  elseif self.db.buffHelper and not self.shotActive and (
    -- the Buffs tab sets Quick Buff up: a sample always shows there, wherever it sits
    (self.buffsTabOpen and _G.HealKitConfig and _G.HealKitConfig:IsShown())
    -- Show frames on Never: the Frames and Details tabs' preview has no frames, the sample shows where it sits
    or (self.db.showFrames == "never" and (self.preview or 0) > 0)
    -- in its own spot with its Move bar up: the bar sits on a sample, so you see what you move
    or (self:BuffPlace() == "own" and self.buffHandle and self.buffHandle:IsShown())) then
    sampleButton()
  else
    buttonOff()
  end
end

local KEY_HINT_USES = 5
local function onEnter(self)
  -- it explains itself until you've used it once (a click or your key); with no key set, "Set a
  -- keybind" stays for your first few uses (clicking it often is when a key helps). After that it
  -- only shows what the button can't: your reagents, or the buff's name when it's cut short
  local casts = HK.db.hints and HK.db.hints.quickbuffCasts or 0
  local used, key = casts > 0, GetBindingKey(HK.BUFF_ACTION)
  local keyHint = not key and casts < KEY_HINT_USES
  local reagents = HK:GroupReagentLine()
  if used and not keyHint and not reagents and not self.who:IsTruncated() then return end
  -- level with the button, on the side with more room (ANCHOR_RIGHT puts it above the button,
  -- next to the frames)
  GameTooltip:SetOwner(self, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local s = self:GetEffectiveScale()
  if (self:GetLeft() or 0) * s > UIParent:GetWidth() * UIParent:GetEffectiveScale() - (self:GetRight() or 0) * s then
    GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -6, 0)
  else
    GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 0)
  end
  GameTooltip:AddLine(self.spellName or L["Quick Buff"])
  -- your key right in the sentence when you have one (there's none by default); else where to set it
  if not used then GameTooltip:AddLine(key and L["Click or press %s to cast this buff. It then moves on to whoever needs a buff next."]
      :format("|cffffd100" .. GetBindingText(key) .. "|r")
    or L["Click to cast this buff. It then moves on to whoever needs a buff next."], 1, 1, 1, true) end
  if reagents then GameTooltip:AddLine(reagents, 0.8, 0.8, 0.8) end
  if keyHint then GameTooltip:AddLine(L["Set a keybind in the Buffs tab."], 0.6, 0.6, 0.6, true) end
  GameTooltip:Show()
end

function HK:CreateBuffHelper()
  button = CreateFrame("Button", "HealKitBuffButton", UIParent, "SecureActionButtonTemplate")
  button:SetSize(180, 34)
  button:RegisterForClicks("AnyDown")
  -- act on the press whatever the "cast on key down" setting says (the button only hears presses)
  button:SetAttribute("useOnKeyDown", true)

  -- the spell icon fills the inside of the trim, flush like a bar, and Blizzard's divider stands
  -- between it and the text, like the one between health and mana; all four corners cut, like a bar
  -- meeting the trim and the divider
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local notches = self:AddNotches(button.icon, button)
  local divPieces
  button.divW, divPieces = self:AddVerticalDivider(button, 0)
  -- Bronze trim Off: a thin dark line instead of the divider
  local line = button:CreateTexture(nil, "BORDER", nil, 3)
  line:SetColorTexture(0, 0, 0, 1)
  line:SetWidth(1)
  button.title = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  button.who = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  -- placed for the trim or the thin border (Frames.lua: on now, and on every Layout)
  self:AddTrim(button, nil, function(on, inset) -- the frames' bronze trim (Frames.lua)
    local side = 34 - 2 * inset
    button.icon:ClearAllPoints()
    button.icon:SetPoint("TOPLEFT", inset, -inset)
    button.icon:SetPoint("BOTTOMLEFT", inset, inset)
    button.icon:SetWidth(side)
    for _, n in ipairs(notches) do n:SetShown(on) end
    -- (half a unit left: the divider image has a clear margin on each side of its dark lines, so
    -- flush against the icon it leaves a wider gap than the trim does)
    local divX = on and inset + side - 0.5 or inset + side
    for _, tex in ipairs(divPieces) do tex:SetShown(on) end
    divPieces[1]:SetPoint("TOPLEFT", divX, -1)
    divPieces[2]:SetPoint("BOTTOMLEFT", divX, 2)
    line:SetPoint("TOPLEFT", divX, -1)
    line:SetPoint("BOTTOMLEFT", divX, 1)
    line:SetShown(not on)
    local textLeft = divX + (on and button.divW or 1) + 4
    -- the two lines sit as a pair around the icon's middle: who just above, the buff or "+2 more" below
    button.title:ClearAllPoints()
    button.title:SetPoint("BOTTOMLEFT", button, "LEFT", textLeft, 2)
    button.title:SetPoint("RIGHT", -6, 0)
    button.who:ClearAllPoints()
    button.who:SetPoint("TOPLEFT", button, "LEFT", textLeft, 0)
    button.who:SetPoint("RIGHT", -6, 0)
  end)
  button.title:SetJustifyH("LEFT")
  button.title:SetWordWrap(false)
  button.who:SetJustifyH("LEFT")
  button.who:SetWordWrap(false)
  local hl = button:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", 3, -3)
  hl:SetPoint("BOTTOMRIGHT", -3, 3)
  hl:SetColorTexture(1, 1, 1, 0.08)
  button:SetScript("OnEnter", onEnter)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:Hide()
  -- remember who each click aimed at: if the game answers "out of range", skip them for 20 s
  local lastAim, lastAimAt, lastSpell, lastGroup
  -- the last click's own record (who, which spell, when, and whether that spell went out), kept until
  -- the game answers: "A more powerful spell is already active" comes from the server, after the
  -- cast was sent, and by then lastAim is gone (sent = looks fine). Read only by bounce:
  -- without it, that answer is never caught, and Quick Buff offers the same person again and again
  local tried = {}
  -- a cast that went out, in a battleground: its target (or, for a group buff, the alive members of
  -- their group within the buff's range) is noted when the cast is sent, and counts as buffed for 5
  -- minutes only once the game says the cast succeeded (a cast that fails or is cut short, out of
  -- sight or out of mana, counts for nobody)
  local pending -- { keys, spell, guid, at }
  local countClick -- the last Quick Buff click, for Your healing's count (everywhere, not only where buffs are hidden)
  local function spellName(x)
    if x == nil or issecret(x) then return nil end
    local info = C_Spell.GetSpellInfo(x)
    local n = info and info.name
    return n and not issecret(n) and n or nil
  end
  local function remember(castGUID, spellID)
    pending = nil
    if not (hiddenAuras and lastAim and lastSpell) then return end
    -- (another spell sent right after a Quick Buff click that did nothing, like a heal: not ours)
    local sent, ours = spellName(spellID), spellName(lastSpell)
    if sent and ours and sent ~= ours then return end
    local units, total = { lastAim }, nil
    if lastGroup then
      units, total = groupReach(lastAim, lastSpell, {}), groupSize()
    end
    local keys = {}
    for i, u in ipairs(units) do keys[i] = memoryKey(u) end
    if total and HK.DebugLog then HK:DebugLog("buff", "group buff sent: %d of %d in your party or raid alive and in range", #keys, total) end
    pending = { keys = keys, spell = lastSpell, guid = castGUID, at = GetTime(), total = total }
  end
  local function landed()
    local p = pending
    pending = nil
    if not p or GetTime() - p.at > 15 then return end
    local dur = durationOf(p.spell)
    local untilT = offerAgainAt(GetTime() + dur, dur)
    for _, key in ipairs(p.keys) do
      castMemory[key] = castMemory[key] or {}
      castMemory[key][p.spell] = untilT
    end
    if HK.DebugLog then
      HK:DebugLog("buff", "%s landed: %d player(s), offered again in %d min (lasts %d min)", tostring(p.spell), #p.keys,
        math.floor((untilT - GetTime()) / 60 + 0.5), math.floor(dur / 60 + 0.5))
    end
    if p.total and HK.DebugGroupBuffLanded then HK:DebugGroupBuffLanded(#p.keys, p.total) end
    HK:RefreshBuffs()
  end
  -- (a cast id we can't read matches any: Quick Buff casts one thing at a time)
  local function samecast(guid)
    return pending and (pending.guid == nil or guid == nil or issecret(guid) or issecret(pending.guid) or guid == pending.guid)
  end
  button:HookScript("PreClick", function(self)
    HK:HintOnceDone("quickbuff")
    -- (the tooltip's explanation stops here; /kit hints brings it back)
    HK.db.hints = HK.db.hints or {}
    HK.db.hints.quickbuffCasts = (HK.db.hints.quickbuffCasts or 0) + 1
    -- (the spell's name, even when the button casts it by id: every record here is by name)
    lastAim, lastAimAt, lastSpell = self:GetAttribute("unit"), GetTime(), self.spellName or self:GetAttribute("spell")
    -- (this click's own group flag: lastGroup still holds the previous click's until the end here)
    countClick = { at = GetTime(), spell = lastSpell, aim = lastAim, group = nextCast and nextCast.group or nil }
    -- (the previous click went out and hasn't been answered: an answer in the next 3 s could be
    -- its, so none of them skips anybody)
    tried.quietUntil = (tried.u and tried.sent and GetTime() - tried.at < 3) and tried.at + 3 or nil
    tried.u, tried.spell, tried.at, tried.sent, tried.other = lastAim, lastSpell, lastAimAt, false, false
    -- (the sample button and screenshot mode cast nothing: no record)
    if self:GetAttribute("type") ~= "spell" then tried.u = nil end
    lastGroup = nextCast and nextCast.group or nil
  end)
  -- they already have a stronger one: theirs counts until it ends, 10 minutes at most (then Quick
  -- Buff looks again: a death or a cancelled buff never leaves them skipped for an hour)
  local function rankText(id)
    if not id or issecret(id) then return "?" end
    local ok, t = pcall(C_Spell.GetSpellSubtext, id)
    return tostring(id) .. ((ok and t and not issecret(t) and t ~= "") and (" " .. t) or "")
  end
  local function bounce()
    local u, spell = tried.u, tried.spell
    tried.u = nil
    if not (u and spell) then return end
    local ends = auraEnds[u] and auraEnds[u][spell]
    local untilT = GetTime() + 600
    if type(ends) == "number" and ends > GetTime() then untilT = math.min(untilT, ends) end
    local key = memoryKey(u)
    bounced[key] = bounced[key] or {}
    bounced[key][spell] = untilT
    if HK.DebugLog then
      -- what they wear and what you know, so a report shows why Quick Buff offered it
      local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, u, spell, "HELPFUL")
      local mine = HK:KnownBuff(spell)
      HK:DebugLog("buff", "%s refused on %s (a stronger one is on them): theirs %s, yours %s, skipped %d min", tostring(spell),
        tostring(u), ok and aura and rankText(aura.spellId) or "none by that name", rankText(mine and mine.spellID),
        math.floor((untilT - GetTime()) / 60 + 0.5))
    end
    HK:RefreshBuffs()
  end
  local function skipAim()
    skipUntil[lastAim] = GetTime() + 20
    lastAim = nil
    HK:RefreshBuffs()
  end
  -- the name without its realm, and only its first word: Forever's names can carry more than the
  -- first name, and the cast and the frame don't always give the same form (a mismatch here skips
  -- the player for 20 s right after a good cast)
  local function shortName(name) return name and (name:match("^[^-]+") or name):match("^(%S+)") end
  local watch = CreateFrame("Frame")
  watch:RegisterEvent("UI_ERROR_MESSAGE")
  watch:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
  watch:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  watch:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
  watch:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
  watch:SetScript("OnEvent", function(_, event, a, b, c, d)
    -- (the click's own record: its spell sent, or landed)
    if tried.u and (event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_SUCCEEDED") then
      local id = event == "UNIT_SPELLCAST_SENT" and d or c
      local sent, ours = spellName(id), spellName(tried.spell)
      local same = sent == nil or ours == nil or sent == ours
      if event == "UNIT_SPELLCAST_SENT" then
        -- (a second cast sent before the answer: a refusal then can't be pinned on anyone, so nobody
        -- is skipped and Quick Buff simply asks again)
        if tried.sent then tried.u = nil
        elseif same and GetTime() - tried.at < 3 then tried.sent = true else tried.other = true end
      elseif same then tried.u = nil end -- (it landed: no refusal coming)
    end
    -- (sent and refused, the server's way; or refused within a second of the click before anything
    -- else went out, in case the game ever checks before sending)
    if event == "UI_ERROR_MESSAGE" and not issecret(b) and tried.u
      and not (tried.quietUntil and GetTime() < tried.quietUntil)
      and ((tried.sent and GetTime() - tried.at < 3) or (not tried.other and GetTime() - tried.at < 1))
      and (b == SPELL_FAILED_AURA_BOUNCED or (type(b) == "string" and b:find(SPELL_FAILED_AURA_BOUNCED or "\0", 1, true))) then
      bounce()
      return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
      -- Your healing: a Quick Buff click whose spell landed counts the players it covered (you or
      -- one player, or everyone in your party or raid alive and in range for a group buff)
      local q = countClick
      if q and GetTime() - q.at < 15 and spellName(c) and spellName(c) == spellName(q.spell) then
        countClick = nil
        local n = 1
        if q.group and q.aim then
          n = math.max(#groupReach(q.aim, q.spell, {}), 1)
        end
        if HK.LedgerBuffed then HK:LedgerBuffed(n) end
      end
      if samecast(b) then landed() end
      return
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
      if samecast(b) then
        pending = nil
        if HK.DebugLog then HK:DebugLog("buff", "Quick Buff cast failed or was cut short: nobody counted") end
      end
      return
    end
    if not (lastAim and lastAimAt and GetTime() - lastAimAt < 1) then return end
    if event == "UI_ERROR_MESSAGE" then
      if issecret(b) then return end
      if b == ERR_SPELL_OUT_OF_RANGE or b == ERR_OUT_OF_RANGE then skipAim() end
      return
    end
    -- the cast went out: if the game aimed it at someone else (out of range, so it self-cast on
    -- you instead), skip the intended person for a while. Names are readable out of combat,
    -- which is the only time Quick Buff runs.
    local target, wanted = b, UnitName(lastAim)
    if lastAim == "player" or issecret(target) or issecret(wanted) then remember(c, d) lastAim = nil return end
    if target and target ~= "" and wanted and shortName(target) ~= shortName(wanted) then
      skipAim()
    else
      remember(c, d)
      lastAim = nil
    end
  end)

  local events = CreateFrame("Frame")
  -- no UNIT_AURA: it fires many times a second for targets, nameplates and pets, and the
  -- half-second tick below already catches every buff change
  for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_LOGOUT" }) do
    events:RegisterEvent(e)
  end
  events:SetScript("OnEvent", function(_, e)
    -- a /reload inside a battleground: what Quick Buff knew is saved with the character and comes
    -- back on the other side (the game's clock keeps running through a reload; a restart resets it,
    -- which the saved wall clock catches)
    if e == "PLAYER_LOGOUT" then
      if HK.cdb then
        HK.cdb.bgMemory = (hiddenAuras and next(castMemory)) and { at = GetTime(), wall = time(), casts = castMemory } or nil
      end
      return
    end
    -- a boss pull hides everyone's buffs from addons at once, even people not fighting yet, so
    -- for half a second they all look unbuffed (trash pulls don't): stand down
    -- for the whole encounter
    if e == "ENCOUNTER_START" then inEncounter = true end
    if e == "SPELLS_CHANGED" then wipe(knownCache) wipe(rangeCache) wipe(myPoints) wipe(triedMine) wipe(castById) HK.ForgetRanks() end -- learned, ranked up, talents
    if e == "PLAYER_TARGET_CHANGED" then
      -- someone else in "target" now: only theirs is forgotten (Tab is pressed a lot)
      -- (bounced["target"]: only when their player id couldn't be read, then the skip sits under the
      -- unit name and would follow your next target)
      forgetAuras("target") skipUntil.target = nil bounced.target = nil
      if tried.u == "target" then tried.u = nil end -- (an answer now would be pinned on the new one)
      if HK.db and HK.db.quickBuffTarget and not InCombatLockdown() then HK:RefreshBuffs() end
      return
    end
    if e ~= "SPELLS_CHANGED" then forgetAuras() shownCast.name = nil end -- new people, or buffs hidden and back
    if e == "GROUP_ROSTER_UPDATE" then -- (kept by player: only what has run out goes)
      local now = GetTime()
      for key, spells in pairs(bounced) do
        for spell, t in pairs(spells) do if t <= now then spells[spell] = nil end end
        if not next(spells) then bounced[key] = nil end
      end
    end
    if e == "ENCOUNTER_END" or e == "PLAYER_ENTERING_WORLD" then inEncounter = nil end
    if e == "PLAYER_ENTERING_WORLD" then
      local _, kind = IsInInstance()
      hiddenAuras = kind == "pvp" or kind == "arena"
      wipe(castMemory)
      local saved = HK.cdb and HK.cdb.bgMemory
      if HK.cdb then HK.cdb.bgMemory = nil end
      if hiddenAuras and saved and type(saved.casts) == "table" and saved.at and saved.wall
        and math.abs((GetTime() - saved.at) - (time() - saved.wall)) < 30 then
        local now, n = GetTime(), 0
        for key, spells in pairs(saved.casts) do
          for spell, t in pairs(spells) do
            if type(t) == "number" and t > now then
              castMemory[key] = castMemory[key] or {}
              castMemory[key][spell] = t
              n = n + 1
            end
          end
        end
        if HK.DebugLog then HK:DebugLog("buff", "battleground: %d buff(s) remembered through the reload", n) end
      -- entering a battleground: the buffs you and your group wore outside count until they'd run low
      elseif hiddenAuras then
        local now, n = GetTime(), 0
        for key, spells in pairs(seen) do
          for spell, ends in pairs(spells) do
            if ends > now then
              castMemory[key] = castMemory[key] or {}
              castMemory[key][spell] = offerAgainAt(ends, durationOf(spell))
              n = n + 1
            end
          end
        end
        if HK.DebugLog then HK:DebugLog("buff", "battleground: %d buff(s) worn when zoning in carried over", n) end
      end
    end
    if e == "PLAYER_REGEN_DISABLED" or e == "ENCOUNTER_START" then
      -- combat starting: frames stay clean and the button steps aside (it can't retarget mid-fight)
      hideMarkers()
      if not InCombatLockdown() then
        button:SetAttribute("type", nil)
        button:Hide()
      end
    elseif e == "PLAYER_REGEN_ENABLED" or e == "ENCOUNTER_END" then
      HK:RefreshBuffs()
    else
      HK:Soon("buffs", function() HK:RefreshBuffs() end)
    end
  end)
  -- someone's buffs changed: read theirs again on the next scan (only forgets: the scan itself
  -- stays on the half-second tick, UNIT_AURA fires many times a second). Your own change forgets
  -- everyone's: in a raid you're also "raid5", which may not get its own event
  function HK:BuffAuraChanged(u) -- (called by the group's aura watch, Frames.lua)
    if not u or u:find("pet", 1, true) then return end -- (Quick Buff never buffs pets: their procs rescanned everyone)
    if u == "player" then forgetAuras() elseif auraEnds[u] then forgetAuras(u) end
    buffsDirty = true
  end
  -- range and timers change without events; a light check twice a second, out of combat only,
  -- and everyone's buffs read again every 30 seconds in case an event was missed (not more often: those
  -- re-reads are all of Quick Buff's memory when idle, about 3.7 KB each; end times are
  -- remembered, so a buff running low is still caught on time)
  -- the check itself runs when a buff changed on someone (buffsDirty), else every 2 seconds, for
  -- range and buffs running low (twice a second whatever happened is most of its cost in a
  -- raid's 40 people)
  local ticks = 0
  C_Timer.NewTicker(0.5, function()
    ticks = ticks + 1
    if ticks % 60 == 0 then forgetAuras() buffsDirty = true end
    if buffsDirty or ticks % 4 == 0 then HK:RefreshBuffs() end
  end)
end
