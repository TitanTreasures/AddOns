# Forever Leveling BiS API

Forever Leveling BiS gives other addons read access to its stat weights and item
scores through the global table `ForeverLevelingBiS_API`. Bag addons, leveling
guides and gear tools can show the same numbers as its tooltips, for the spec
and weights the player picked in the addon.

Current version: **4**

## Getting started

Add the addon as an optional dependency, so it loads before yours when it is
installed:

```
## OptionalDeps: ForeverLevelingBiS
```

Check that the API is there and new enough before you call it:

```lua
local FLB = ForeverLevelingBiS_API
if FLB and (FLB.version or 1) >= 4 then
    local gain, loading = FLB.GetGain(itemLink)
    if gain and gain >= FLB.UPGRADE_GAIN then
        -- an upgrade for the player's main spec
    end
end
```

Every function is safe to call at any time. Before `PLAYER_LOGIN`, or for an
unknown class or spec, it returns `nil`. Every table it returns is a new copy,
so you can keep or change it.

## Functions

### IsUpgrade(link) *(v1)*

Returns `true` when the item gets the addon's green bag arrow: an upgrade for
the player's main spec. It returns `false` while the player has **Bag upgrades**
turned off in Settings, and while the item is still loading. It answers for the
main spec only; for the off specs, use `GetGain` with a line (see
[Spec lines](#spec-lines)).

### UPGRADE_GAIN *(v4)*

A number, not a function: the least gain the addon shows as an upgrade, with
the green bag arrow and the green tooltip box. Today it is `0.05`. Compare
`GetGain`'s answers with it to match the arrows.

### OnChanged(func) *(v1)*

Calls `func()` whenever the answers may have changed: gear, level, spec, weapon
setup, stat weights or item data loading. Use it to refresh what you show.
Since v4 it also fires when any spec line changes (one added, removed or edited
in Settings, a talent set linked, a talent swap), and on bag changes while an
off spec line is compared with what the player carries.

### GetSpec() *(v2)*

Returns `spec, setup, classFile`: the main spec the player picked in the addon,
and its weapon setup. Forever has no API for the talent spec, so this is the
spec the addon scores for.

- `spec`: a spec key from `GetSpecs`, like `"fury"`
- `setup`: a weapon setup key (see [Weapon setups](#weapon-setups)), like `"dualwield"`
- `classFile`: like `"WARRIOR"`

### GetSpecs(classFile) *(v2)*

Returns the class's spec keys in talent-tab order:

| Class | Specs |
|---|---|
| WARRIOR | arms, fury, protection |
| PALADIN | holy, protection, retribution |
| HUNTER | beastmastery, marksmanship, survival (ranged), survivalmelee |
| ROGUE | assassination, combat, subtlety |
| PRIEST | discipline, holy, shadow |
| SHAMAN | elemental, enhancement, restoration |
| MAGE | arcane, fire, frost |
| WARLOCK | affliction, demonology, destruction |
| DRUID | balance, feral (cat), bear, restoration |

### GetWeights(classFile, spec, level, setup) *(v2)*

Returns `weights, info`.

`weights` is a table of stat key to weight, the same weights the addon scores
with. Example: `{ str = 2.00, agi = 1.37, sta = 1.17, ... }`. Keys the spec
doesn't value are missing, which means 0.

Every argument is optional. The defaults are the player's class, main spec,
level and weapon setup. For another class or spec, the default setup is that
spec's default.

If the player picked a weight profile of their own in the addon for that spec,
those are the weights you get. Otherwise you get the addon's own weights.

`info` describes the weights:

| Field | Meaning |
|---|---|
| `source` | `"model"` (the addon's leveling model), `"placeholder"` (rough starting weights for a spec the model doesn't cover yet; none today), or the name of the player's profile |
| `profile` | `true` when the weights are a player's profile |
| `fromLevel`, `toLevel` | the level range these weights cover; they change at other levels |
| `hitCaps` | only where hit counts against caps (level 60): `{ { kind = "melee", cap = 8 }, { kind = "spell", cap = 17 } }`, the caps in the order the spec reaches them. `hitPct` is the weight of +1% hit up to the first, `hitPctOver` from the first to the second (with one cap: past it), 0 past the second |

### GetStatKeys() *(v2)*

Returns every weight key with its label in the game's language:
`{ { key = "str", label = "Strength" }, ... }`.

### ScoreItem(link, offHand, line) *(v2; `line` v4)*

Returns the item's score for the player's main spec, the same score its
tooltip uses. With `line`, the score for that spec line instead (see
[Spec lines](#spec-lines)). The score counts the item's stats (random suffix included),
weapon DPS and speed, and racial weapon bonuses. With `offHand` true, a weapon
is scored as an off-hand weapon.

`link` is an item link, or an item ID (with an ID you get the item's base
stats, without a random suffix).

It returns `nil` for an item that isn't gear. The second result is `true` when
the score is missing because the item hasn't loaded yet. Ask again on
`GET_ITEM_INFO_RECEIVED`, or when `OnChanged` fires.

### GetHit() *(v3)*

Returns the player's own hit against each cap their main spec runs into, or
`nil` where hit doesn't count against caps (below level 60, healers):
`{ { kind = "melee", hit = 6, cap = 8 }, { kind = "spell", hit = 6, cap = 17 } }`.

`hit` is total hit in %: worn gear (Forever's gear hit counts for melee, ranged
and spells alike), the hit of item sets worn, talents, racials and enchants,
not buffs. Kinds: `melee` (special attacks), `white` (a dual wielder's white
swings), `ranged`, `spell`. Caps are against a raid boss: melee and ranged 8%,
spells 17%, dual-wield white swings 27%.

`ScoreItem` and `GetGain` already price hit this way: an item's hit counts on
top of the hit the player has without the item it replaces.

### GetDefense() *(v3)*

Returns the player's defense skill against the raid-boss crit cap, for a tank
main spec (Protection warrior or paladin, bear druid) where caps count (as
`GetHit`), else `nil`: `{ defense = 352, cap = 440 }`.

`defense` is base defense (5 per level), worn gear, the bonuses of item sets
worn, Anticipation and enchants, not buffs. At 440 a raid boss can't land a
critical strike. Scores don't price defense against this cap.

### GetGain(link, line, opts) *(v2; `line` and `opts` v4)*

Returns what the item gains the player's main spec over the gear it's compared
with, the same as the green or red number on its tooltip. By default, the main
spec is compared with what the player wears; the player can pick one of their
equipment sets instead. With `line`, the gain for that spec line instead (see
[Spec lines](#spec-lines)).

- `0` for an item in that gear
- `nil` when the player can't wear it now, it isn't gear, or it is lighter
  armor while the player has **Armor type: Class type** set
- the second result is `true` when that can't be told yet (the item, or the
  worn gear, is still loading)

`opts` is an optional table:

| Field | Meaning |
|---|---|
| `carried` | `true` when the link is an item in the player's bags or bank, as for a bag addon's buttons. A copy that's in the gear compared with (an off spec's best bag items, an equipment set) then counts as that copy, and gains `0`. Without it, the link is judged as a new copy, as for a quest reward, a loot roll or an auction |
| `later` | `true` for the gain of gear the player can wear only at a higher level (the addon's blue bag arrow), over what they're compared with now. It is `nil` for gear they can wear now, so ask without `later` first |

The **Bag upgrades** switch doesn't affect it. The addon's own bag arrows ask
with `carried`.

## Spec lines

Item tooltips score every spec line the player set up in Settings: the main
spec, then up to three off specs. Each line is a spec with its own weapon
setup, stat weights (a profile of the player's, or the defaults) and gear it is
compared with. A player can have two lines of one spec, with other setups or
weights.

### GetSpecLines() *(v4)*

Returns the player's spec lines, numbered as `ScoreItem` and `GetGain` take
them: line 1 is the main spec, then the off specs. An off spec that Settings
greys out (the same as an earlier line) has no number.

```lua
{
    { spec = "fury", setup = "dualwield", weights = "model", compare = "worn", talents = 1, label = "..." },
    { spec = "protection", setup = "shield", weights = "My tank", compare = "bags", label = "..." },
}
```

| Field | Meaning |
|---|---|
| `spec`, `setup` | the line's spec and weapon setup, as `GetSpec` gives them |
| `weights` | the name of the player's weight profile, or the addon's `source` (as `info.source` in `GetWeights`) |
| `compare` | what the line is compared with: `"worn"`, `"bags"` (the best of what the player wears and carries, an off spec's default) or `"set"` (one of their equipment sets) |
| `talents` | the talent set linked to the line, `1` (Primary) or `2` (Secondary); `nil` for none |
| `label` | the line's label as tooltips show it, with icon and class color: display text that can change from version to version |

Line numbers aren't fixed. They change when the player edits their lines in
Settings, and when a talent swap makes the line linked to the active set the
main spec (the old main spec takes its place). Call `GetSpecLines` again when
`OnChanged` fires. A line number that doesn't exist (any value but `nil`, `1`
or an existing line's number) returns `nil` from `ScoreItem` and `GetGain`.

Tooltips leave out lines that have nothing to say about an item (all of them
for an item the main spec can't wear). `GetGain` answers for any line you ask
for: `nil` when that line can't use the item.

## Weapon setups

How the player fills their hands. The addon ranks weapons for one setup at a
time, the one the player picked.

| Key | Hands |
|---|---|
| `twohand` | a two-handed weapon |
| `dualwield` | a one-handed weapon in each hand |
| `shield` | a one-handed weapon and a shield, or a held off-hand item (Protection takes a shield only unless the player ticks Held in the Weapons box; Enhancement both) |
| `held` | a one-handed weapon and an off-hand item (a shield counts too) |
| `onehand` | a lone one-handed weapon, when none of the spec's setups takes one (Retribution, or Arms before Dual Wield) |

Each spec's setups, its default first. Setups the character can't use yet at
its level, like Dual Wield before it's learned or a two-hander before the
class can wield one, are left out of `GetSpec`'s answer.

| Class | Setups |
|---|---|
| WARRIOR | arms: twohand, dualwield · fury: dualwield, twohand · protection: shield |
| PALADIN | holy: held, twohand · protection: shield · retribution: twohand |
| HUNTER | every spec: twohand, dualwield |
| ROGUE | every spec: dualwield |
| SHAMAN | elemental, restoration: held, twohand · enhancement: twohand, shield |
| PRIEST, MAGE, WARLOCK, DRUID | every spec: twohand, held |

Only Enhancement has different weights per setup: Windfury Weapon with a
two-hander, Flametongue Weapon with a one-hander and a shield or off-hand item. For every other spec, and for a
setup the spec doesn't have, `GetWeights` returns the spec's default weights.

## Stat keys

Most weights are per point of the stat.

| Key | Stat |
|---|---|
| `str`, `agi`, `sta`, `int`, `spi` | primary stats |
| `atkpwr`, `rgdatkpwr`, `feratkpwr` | attack power, ranged attack power, feral attack power |
| `splpwr`, `spldmg`, `splheal` | spell power, spell damage, healing power |
| `arcsplpwr`, `firsplpwr`, `frosplpwr`, `holsplpwr`, `natsplpwr`, `shasplpwr` | spell power of one school |
| `splpen`, `defrtng` | spell penetration, defense |
| `block`, `armor`, `armorbonus` | block value, base armor, bonus armor |
| `manargn`, `healthrgn` | mana and health per 5 seconds |
| `dps`, `ohDps`, `rangedDps` | per point of weapon DPS: main hand, off hand, ranged |
| `speed`, `ohSpeed`, `rangedSpeed` | per 0.1 s that the weapon is slower than the reference speed |
| `speedRef`, `ohSpeedRef`, `rangedSpeedRef` | the reference speeds, in seconds; when missing: two-handers 3.3, ranged 2.8, others 2.4 |
| `critPct`, `hitPct`, `expPct`, `dodgePct`, `parryPct`, `blockPct` | per 1%: Forever gear has percentage stats, not ratings. `expPct` is expertise (1% less dodged and parried); until 1.3.1 it was `exprtng`, per point of rating |
| `hitPctOver` | per 1% of hit past the first hit cap (see `info.hitCaps` in GetWeights); missing means 0 |

A weapon's DPS and speed score together never goes below 0. Unless you need
the raw weights, use `ScoreItem` and `GetGain`: they apply these rules, random
suffixes and racial bonuses for you.

## Terms

You may call this API from any addon, free of charge. Credit is welcome.
Copying the addon's data or code, the weights included, still needs written
permission (see LICENSE).

## Versions

- **4**: GetSpecLines, UPGRADE_GAIN; ScoreItem and GetGain take a spec line, GetGain the `carried` and `later` options; OnChanged fires when spec lines change
- **3**: GetHit, GetDefense; GetWeights also gives `hitPctOver` and `info.hitCaps`, and ScoreItem and GetGain price hit against the caps at level 60
- **2**: GetSpec, GetSpecs, GetWeights, GetStatKeys, ScoreItem, GetGain
- **1**: IsUpgrade, OnChanged

Functions are never removed or changed in ways that break callers. New ones
raise the version.

New values can appear without a new version: spec keys, weapon setups, stat
keys and `source` values. Ignore the ones you don't know, or treat them as
your own default.
