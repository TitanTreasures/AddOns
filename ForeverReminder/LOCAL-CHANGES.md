# Project consumable reminders

Local fork **2.6.1-local.1**, based on original ForeverReminder 2.6.1. The collection [changelog](../CHANGELOG.md) and [original-release patch](../docs/upstream-changes.patch) record the source changes. The upstream copyright/license remain in force.

The Consumables tab under `/fr` tracks a shared budget reserve for Balance questing and Restoration dungeon healing. It is enabled by default for Druids, optional for other classes. All counts are **carried bags only**; bank/mail do not count. Items requiring a higher level are excluded. Mixed usable potion tiers count together. A single Supplies row lists all current shortages in its tooltip.

| Group | Restock target | Default budget choices |
| --- | --- | --- |
| Swiftness Potions | One full stack from live item data | Swiftness Potion |
| Mana potions | 20 | Superior/Major; cheapest recent price per average mana restored |
| Healing potions | 10 | Superior/Major; cheapest recent price per average health restored |
| XP/caster food | 20 | Prehistoric Pulled Raptor or Sage's Tea; usable XP food already carried also counts |
| Water | 40 | Vendor Morning Glory Dew/Hyjal Nectar, or carried Conjured Crystal Water |
| Budget flask | 2 | Cheapest recent quote among Distilled Wisdom, Titans and Natural Swiftness |
| Weapon oil | 1 | Cheapest recent quote among Lesser Mana Oil, Brilliant Mana Oil and Brilliant Wizard Oil |

Away from an AH, the row appears only at or below **25% of target** (minimum one), while below target. Near an AH it offers top-ups whenever below target. At or above target it stays quiet. Targets, groups and the low threshold are adjustable. The existing combat/death suppression applies; taxi/battleground stock reminders are suppressed. Right-click snoozes the stock row like other reminders. There are no new sound/chat reminders, automatic buys or automatic item uses.

Opening an AH learns its map position for this character. Major Alliance and neutral houses have initial locations; proximity uses world-map distance within 80 yards where the map APIs provide it. While moving on a known map it checks every two seconds. An open AH always counts as nearby. Other houses become recognized after a visit.

Budget decisions use **your Auctionator scan**, up to seven days old. They cannot guarantee the current cheapest listing. Unknown prices are shown as unknown and cannot beat a known quote; without usable quotes, a catalog fallback is shown rather than a false bargain. Left-click at an open AH starts an Auctionator shopping search; review current prices before buying. Vendor water is excluded from that search.

Flask of Distilled Wisdom is the mana choice; Titans is a generic health fallback. Natural Swiftness has a stamina benefit, but its haste applies only in its named Hyjal zones. These are useful low-cost alternatives, not a claim that every flask is equivalent or globally best for healing. No live market price or purchase is invented. Food/oil choices favor a useful shared budget kit rather than forcing raid consumables while leveling.

Research: [Method Restoration consumables](https://www.method.gg/wow-forever/class-guides/restoration-druid/enchants-and-consumables), [Restoration budget discussion](https://mobalytics.gg/wow-forever/classes/restoration-druid-guide-doublezug), and Forever item tooltips for [Distilled Wisdom](https://www.wowhead.com/forever/item=13511/flask-of-distilled-wisdom), [Natural Swiftness](https://www.wowhead.com/forever/item=274276/flask-of-natural-swiftness), [Pulled Raptor](https://www.wowhead.com/forever/item=250075/prehistoric-pulled-raptor), and [Sage's Tea](https://www.wowhead.com/forever/item=249870/sages-tea). Actual item level/stack/name data is preferred from the running game.

**Restart WoW fully** for the new TOC-listed module. Seven Lua files parse and 55 simulated behavior checks pass; in-game rendering and the final reminder flow still need live confirmation.
