# Addon differences from the default releases

Snapshot for collection **1.3.1**, 2026-12-03. ManaScope has been removed; Leatrix Plus now has a local activation fix. Known pre-existing inventory/hash drift is recorded in the 1.3.0 changelog. **Original** means its complete installed folder was compared with the exact publisher archive, normalizing text line endings only. It does not mean its personal SavedVariables are default. **Patched** identifies real source differences. The evidence includes exact file IDs and SHA-256 hashes in [upstream-comparison.json](upstream-comparison.json), and every textual difference in [upstream-changes.patch](upstream-changes.patch).

The publisher baseline covers 55 folders: 49 original and 6 patched after the Leatrix Plus activation fix. Two addons are custom, one is Desktop managed without a verified public baseline, and RestedXP is excluded. No undiscovered custom behavior is inferred for an unverified addon.

## Custom addons

**DruidMinimal 3.2.1** is the configuration addon created for this project. It backs up and applies a separate personal ElvUI profile and related addon settings; it does not replace ElvUI or HealKit. It currently only runs for **Cedric Twigory**. Other players can use the collection without applying that personal preset. Its [full guide](../DruidMinimal/README.md), [inventory guide](../DruidMinimal/Inventory-README.md), and [fishing guide](../DruidMinimal/Fishing-README.md) describe all controls, backups and restoration.

Its additions include readable text/key labels and HoT timers; compact solo-visible HealKit/outsider frames and preserved click healing; Balance/Restoration action rows and explicit Balance layout; form/mount/mouseover macros and scroll controls; separate damage/healing meters; map/sidebar, tracker and duplicate-aura adjustments; Party/loot chat; minimap time/free slots; addon-icon visibility; reminder placement; ready-only profession cooldowns; protected bag groups and individually reviewed vendor stacks. These are configuration changes to otherwise original upstream addons unless a patch is explicitly listed below. DruidMinimal retains the old fishing undo while recognizing FishMate.

Since collection 1.1.0, DruidMinimal also flashes usable, carried standard healing-potion buttons red below 10% health and mana-potion buttons blue below 10% mana. It checks the mana pool in druid forms, respects shared potion cooldowns, supports item macros resolved by WoW and clears its own glows on recovery, unavailability or preset restoration. It does not move actions, change bindings or use items. Glowing Bars remains original source.

Since collection 1.3.1, DruidMinimal enables allied player/NPC health nameplates once outside combat, with a saved copy of the previous nameplate table, and keeps them enabled when the preset is explicitly applied. It removes the previous names-only setting and context/combat hiding without repeatedly overwriting later manual edits. Leatrix Plus's separate local patch enables its existing flight timer once before initialization; see [the guide](../DruidMinimal/README.md).

**TwitchEmoteToast 1.0.0** was created for this project. It displays the first recognized guild/party/instance-party emote for three seconds with sender name, animation, fade and rate/repeat limits. Position and enabled state are per character. `/emotetoast test` is a local preview. It reads the original TwitchEmotes dictionary; it sends no chat. See [its guide](../TwitchEmoteToast/README.md).

## Patched upstream addons

| Addon | Changes compared with its original release |
| --- | --- |
| ForeverReminder 2.6.1-local.1 | New `Consumables.lua`; Core integration and row click; sixth settings tab and target labels; TOC module/version. Combined Balance/Resto bag reserve, low/near-AH alerts, recent Auctionator pricing and user-triggered shopping search. The original XP/rested/self-buff logic is retained. |
| HealKit 1.17.3-local.1 | `BuffHelper.lua` adds per-character Gift preference for Quick Buff, including one target/outsider, suitable rank and reagent checks, with Mark fallback. TOC identifies local/upstream versions. |
| KeepOrSell v0.26.0-local.1 | Profession rules include learned grey/unknown-difficulty recipes and upcoming/intermediate/gathering materials, preserve incomplete caches, and hold unscanned professions. Classification adds review reasons for non-grey/uncertain vendor candidates; Baganator review group/tooltips; DruidMinimal classification/price/readiness bridge; Scrap review/protection hook, including explicit junk marks. TOC loads bridge and advertises protection revision 2. |
| Leatrix Plus 1.60.38-local.1 | Enables Show flight times once for Cedric before module initialization, backs up the old choice and preserves timer preferences/later user edits. Route timing implementation/data unchanged; no upstream update. Both timer and allied health-bar changes load on `/reload`. |
| LayerSwap 1.14.64-local.1 | Removes dead/ghost/combat request restrictions and the six-second wait, pending-request cancellation and state-based invite declines. Request/UI/event/invite paths agree; optional hosting combat pause and existing group/zone/rate limits remain. Both TOCs and session log identify the local version. See [patch details](../LayerSwap/LOCAL-CHANGES.md). |
| StatsTrimmer 0.7.1-local.1 | Custom default combat palette instead of all green; separate equipment colors for Stamina, Intellect, Strength, Agility, Spirit and Armor; exact localized name/value matching while preserving wording; live tooltip refresh after a color change; corrected sample preview; local/upstream TOC versions. |

An upstream package replacement can erase these patches. Preserve the differences and verify them against each new original release rather than copying old files blindly.

## Every installed folder

| Folder | Installed version | Source state | How this project uses it |
| --- | --- | --- | --- |
| Auctionator | 357 | Original | Original source; supplies cached realm prices and shopping searches to bags, vendor review and consumable reminders. |
| Baganator | 870 | Original | Original source; personal category bag/bank profile, ElvUI skin, equipment-set groups and junk icons are settings. |
| CraftersJournal | 0.73.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-Brawlers | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-Core | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-GUI | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-Lairs-Midnight | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-Midnight | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-Raids-Midnight | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-StatusBarTimers | 12.1.26 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DBM-VPVEM | a8e9f0e | Original | Original voice pack bundled with DBM 12.1.26. The separate deprecated project is not used as an update source. |
| DeleteCheapestItem | v1.13.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details | #Details.20261124.15450.172 | Original | Original source. DruidMinimal configures stacked Damage Done/Healing Done windows and readability through settings. |
| Details_Compare2 | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_DataStorage | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_EncounterDetails | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_RaidCheck | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_Streamer | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_TinyThreat | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Details_Vanguard | (bundled) | Original | Original upstream behavior; no project source or special configuration changes identified. |
| DruidMinimal | 3.2.1 | Custom | Custom reversible ElvUI/HealKit setup with bars, macros, accessibility, bags/vendor review, map/chat/minimap/reminder integration, usable potion alerts and allied player/NPC health nameplates. Restricted to Cedric Twigory. |
| EasyMarksForever | 0.1.11-rc1 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| ElvUI | v16.02 | Original | Original source. DruidMinimal creates a separate personal profile and applies layout, fonts, bars, map/chat/minimap and player-funded repair through settings. |
| ElvUI_Libraries | v16.02 | Original | Original ElvUI shared libraries; no project behavior patch. |
| ElvUI_Options | v16.02 | Original | Original ElvUI settings companion; no project behavior patch. |
| ExplorersMap | 1.3.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| FishMate | 1.12.7 | Original | Original source. Replaces BetterFishing with pole/lure/skill panel. Cedric disabled social announcements and auto junk selling in saved settings. |
| ForeverDungeonJournal | 2.1.8 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| ForeverLevelingBiS | v1.7.2 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| ForeverQuestTint | 0.7.6 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| ForeverReminder | 2.6.1-local.1 | Patched | Local low-stock/near-AH budget consumable kit and settings. Existing tent/rested/food/class reminders remain; the personal quiet profile/position are settings. |
| ForeverTrainer | 1.1.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| GlowingBars | 4.5.1 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| HealKit | 1.17.3-local.1 | Patched | Local Gift preference in Quick Buff; frame appearance, mouse bindings and outsider target frame are configured by DruidMinimal. |
| KeepOrSell | v0.26.0-local.1 | Patched | Local profession/recipe safeguards, non-grey review classification, bag groups/tooltips and DruidMinimal bridge; explicit Scrap junk marks bypass review unless protected. |
| LayerSwap | 1.14.64-local.1 | Patched | Local patch allows dead/ghost/combat requests and keeps pending requests/invites across those state changes; removes the six-second requester wait. Optional hosting pause and other game/group/zone/rate limits remain. |
| Leatrix_Maps | 1.60.38 | Original | Original source. Personal preset keeps its simple map frame and disables overlapping ElvUI map styling. |
| Leatrix_Plus | 1.60.38-local.1 | Patched | One-time flight-timer activation for Cedric; existing countdown, tooltip estimates and flight data preserved. |
| Leatrix_Sounds | 1.60.38 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| LFGForever | 2.10.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| Lueur | 2.0.0 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| MoveAny | 1.14.33 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| ProfessionCooldownTrackerForever | 1.31 | Original | Original source. DruidMinimal selects ready-only and hide-when-none-ready through settings; recorded cooldowns are preserved. |
| Questie | 12.16.0 | Original | Original source. Personal preset hides its objective tracker; map/quest data and tracked quests are preserved. |
| QuestieDB | 1.1.7 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| QuestieTrace | 1.15.0 | Original | Original files bundled with Questie 12.16.0 (TOC 1.15.0). The separate CurseForge project has an older release; do not downgrade the bundled companion. |
| RXPGuides | v4.11.36 | Excluded from Git | Optional paid-guide platform; ignored/untracked, installed locally only. Guide selection/progress are settings; no project source patch is claimed. |
| Scrap | 12.1.11 | Original | Original source; automatic junk sales/repair and Alt+J are saved settings. Manual marks apply to the item ID, including future copies. |
| Scrap_Config | 12.1.11 | Original | Original Scrap configuration companion; inherits the Scrap package update decision. |
| Scrap_Merchant | 12.1.11 | Original | Original Scrap merchant companion; inherits the Scrap package update decision. |
| SpellActivationOverlay | 3.1.1 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| StatsTrimmer | 0.7.1-local.1 | Patched | Local default combat palette, equipment attribute/armor recognition, separate item colors, live tooltip refresh and preview correction. |
| Syndicator | 293 | Original | Original source; inventory cache/search companion to Baganator. Personal preset selects Auctionator pricing. |
| TradeSkillMaster | v4.15.10 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| TradeSkillMaster_AppHelper | v4.15 | Desktop managed; unverified baseline | Desktop App managed; generated AppData.lua changes as market data refreshes. Public archive/source comparison and current release age are unverified; preserve it. |
| TwitchEmotes | v2 | Original | Original source and image pack. Supplies emotes to ordinary chat and the custom toast; two upstream texture references are documented in the toast guide. |
| TwitchEmoteToast | 1.0.0 | Custom | Custom three-second guild/party emote image popup; animation, rate limits, positioning and local preview; reads TwitchEmotes data. |
| WaylaidCost | 1.0.5 | Original | Original upstream behavior; no project source or special configuration changes identified. |
| WorldPVP | F7 | Original | Original upstream behavior; no project source or special configuration changes identified. |

## Current settings and removed experiments

Cedric has Scrap automatic selling/repair enabled, the twelve-stack safety cap disabled, Baganator junk icons enabled, and Alt+J assigned to Scrap toggle. Explicit marks are item-wide, so all copies can sell. With KeepOrSell enabled, protected items still win and unmarked non-grey candidates need individual review. KeepOrSell was disabled in the live character inspected on December 1; the source patch covers characters that enable it. Saved settings are not automatically transferred through Git.

The earlier vendor policy required review even for explicit non-grey Scrap marks and retained the twelve-stack cap. December 1 changed those requested behaviors; older documentation is preserved as history, with current notes at the top.

**BetterFishing 66** was an unmodified upstream addon configured through DruidMinimal, then replaced by FishMate on December 1. **GrindPilot** was an experimental custom addon removed at the user's request on November 30. Neither is in the current collection. Old local settings/backups were preserved outside AddOns.

**TradeSkillMaster_AppHelper** stores Desktop App generated data. Its public baseline/latest release could not be verified; no claim that its source is original or modified by this project is made. **RestedXP** remains installed locally but is ignored/untracked, with no paid content included in these comparison artifacts.


## Removed custom addon

**ManaScope 1.0.0** was removed at the user's request on 2026-12-03. Its entire folder is outside AddOns under `CodexBackups/FlightTimers-ManaScope-removal-2026-12-03/ManaScope`; any SavedVariables are preserved. `/reload` unloads an already running copy.
