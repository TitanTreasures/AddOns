-- Spells by ID, so every language works. The addon keeps English names as its own keys (saved
-- settings, suggestion tables), and asks the game for the player's-language name from the ID
-- whenever it talks to the game: casting, the spellbook, auras, the menus. IDs from the
-- game's spell database; any rank works, the name is the same for every rank.
local _, HK = ...

HK.SPELL_IDS = {
  -- priest, druid, mage
  ["Flash Heal"] = 2061,
  ["Inner Focus"] = 14751, -- (the store shot's macro, Showcase.lua)
  ["Heal"] = 2054,
  ["Lesser Heal"] = 2050,
  ["Greater Heal"] = 2060,
  ["Renew"] = 139,
  ["Power Word: Shield"] = 17,
  ["Holy Nova"] = 15237, -- (talent: hurts enemies and heals the group; kept in the spell list)
  ["Penance"] = 402261,
  ["Prayer of Mending"] = 401859,
  ["Dispel Magic"] = 527,
  ["Abolish Disease"] = 552,
  ["Cure Disease"] = 528,
  ["Resurrection"] = 2006,
  ["Divine Grace"] = 1277370,
  ["Contingency Plan"] = 1277462,
  ["Desperate Prayer"] = 13908,
  ["Power Word: Fortitude"] = 1243,
  ["Prayer of Fortitude"] = 21562,
  ["Shadow Protection"] = 976,
  ["Prayer of Shadow Protection"] = 27683,
  ["Divine Spirit"] = 14752,
  ["Prayer of Spirit"] = 27681,
  ["Inner Fire"] = 588,
  ["Fear Ward"] = 6346, -- (Quick Buff, one player at a time)
  ["Touch of Weakness"] = 2652,
  ["Shadowguard"] = 18137,
  ["Divine Aegis"] = 431622,
  ["Regrowth"] = 8936,
  ["Healing Touch"] = 5185,
  ["Rejuvenation"] = 774,
  ["Swiftmend"] = 18562,
  ["Wild Growth"] = 408120,
  ["Remove Curse"] = 2782,
  ["Abolish Poison"] = 2893,
  ["Cure Poison"] = 8946,
  ["Revive"] = 1237949,
  ["Mark of the Wild"] = 1126,
  ["Gift of the Wild"] = 21849,
  ["Thorns"] = 467,
  ["Omen of Clarity"] = 16864,
  ["Arcane Intellect"] = 1459,
  ["Arcane Brilliance"] = 23028,
  ["Mage Armor"] = 6117,
  ["Ice Armor"] = 7302,
  ["Frost Armor"] = 168,
  -- paladin, shaman, warlock, warrior, hunter. Cure Poison / Cure Disease above
  -- share their names with the shaman versions. Blessing of Sanctuary may not exist in Forever
  -- (Classic ID): if the game doesn't know it, the English name is used.
  ["Flash of Light"] = 19750,
  ["Holy Light"] = 635,
  ["Cleanse"] = 4987,
  ["Purify"] = 1152,
  ["Holy Shock"] = 20473,
  ["Light's Vigil"] = 1310911,
  ["Blessing of Protection"] = 1022,
  ["Blessing of Freedom"] = 1044,
  ["Redemption"] = 7328,
  ["Righteous Fury"] = 25780,
  ["Oath of Light"] = 1328548, -- (Forever, holy talent: one ally, 5 min, one per paladin)
  ["Blessing of Might"] = 19740,
  ["Blessing of Wisdom"] = 19742,
  ["Blessing of Kings"] = 20217,
  ["Blessing of Sanctuary"] = 20911,
  ["Greater Blessing of Might"] = 25782, -- (another paladin's covers yours: Quick Buff skips them)
  ["Greater Blessing of Wisdom"] = 25894,
  ["Greater Blessing of Kings"] = 25898,
  ["Lesser Healing Wave"] = 8004,
  ["Healing Wave"] = 331,
  ["Chain Heal"] = 1064,
  ["Riptide"] = 408521,
  ["Ancestral Spirit"] = 2008,
  ["Water Shield"] = 408510,
  ["Lightning Shield"] = 324,
  ["Demon Armor"] = 706,
  ["Demon Skin"] = 687,
  ["Battle Shout"] = 6673,
  ["Trueshot Aura"] = 19506,
  -- shaman weapon enchants
  ["Rockbiter Weapon"] = 8017,
  ["Flametongue Weapon"] = 8024,
  ["Frostbrand Weapon"] = 8033,
  ["Windfury Weapon"] = 8232,
}

local cache = {}
-- the name of a spell in the player's language; unknown keys (or a name that is already
-- localized) come back unchanged
function HK:Spell(en)
  if not en then return nil end
  local hit = cache[en]
  if hit then return hit end
  local id = self.SPELL_IDS[en]
  local info = id and C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
  local name = info and info.name or en
  cache[en] = name
  return name
end
