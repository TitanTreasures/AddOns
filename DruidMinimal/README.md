# Druid Minimal 3

## Allied health bars and flight timer — collection 1.3.1 (3 December 2026)

DruidMinimal **3.2.1** enables friendly player and NPC nameplates with health bars. It removes the previous names-only setting and disables combat/environment visibility overrides. The existing character's settings migrate once outside combat; the previous nameplate table is copied to `DruidMinimalDB.friendlyNameplatesBackup`. Later manual choices survive ordinary runtime refreshes. Applying the full preset explicitly enables the bars; the existing original-profile and CVar restoration remains available through `/druidui restore`.

The installed **Leatrix Plus 1.60.38-local.1** now enables **Show flight times** once for Cedric Twigory, before its flight module initializes. The previous choice is saved in `LeaPlusDB.LocalFlightTimerBackup`; position, style, speech/contribution preferences and later manual toggles are preserved. The native countdown and flight-map tooltip estimates use the publisher's existing route data, including Hyjal. Routes with no recorded/variable duration still cannot supply a reliable countdown; no flight time was invented. Timer settings remain available in `/ltp` under Show flight times.

**Run `/reload` once.** The timer begins on the next flight; allied bars apply after initialization and outside combat. ManaScope has been removed separately at the user's request, with its folder backed up outside AddOns and SavedVariables preserved. No new addon or full restart is required; a full restart refreshes TOC version labels.

Changed source files: `Layout.lua`, `Features.lua`, `DruidMinimal.toc`, `Leatrix_Plus/Leatrix_Plus.lua` and `Leatrix_Plus/Leatrix_Plus.toc`. Documentation, manifest and exact-publisher comparison records were refreshed. Originals are under `CodexBackups/FlightTimers-ManaScope-removal-2026-12-03`. No existing saved-variable file was edited on disk. Fifteen Lua files and sixteen TOC references pass validation; nineteen simulated configuration/migration checks pass. Live rendering and an actual flight remain unverified because the computer-use connection failed.

## Potion flashes — collection 1.1.0 (1 December 2026)

DruidMinimal **3.2.0** flashes your visible healing-potion buttons **red below 10% health**, and mana-potion buttons **blue below 10% mana**. Put the potions on a visible ElvUI action bar. Standard healing/mana potion tiers and item macros resolved by WoW are supported. Mana is checked from your mana pool even in a form that displays rage or energy; a potion still needs to be usable in your current state.

The potion must be carried, usable and off cooldown. Flashes clear at 10% or above, while on shared potion cooldown, if you run out, when a button is changed/hidden, on death/taxi, and when `/druidui restore` stops the preset. The helper adds only its own glow; your spells, items, bindings and existing spell flashes are preserved. It never uses the potion for you. This remains part of Cedric Twigory's personal preset.

Run **`/reload`** to load this change. Source: `Features.lua`; the original Glowing Bars package is unchanged. 54 simulated checks passed; live rendering and low-resource behavior still require confirmation in game.

## Collection release 1.0.0 (1 December 2026)

DruidMinimal is now 3.1.2. It recognizes the replacement FishMate fishing panel without trying to configure BetterFishing. Fresh inventory setup defaults to Scrap automatic repair and unrestricted junk-sale batches; existing settings are preserved. The local KeepOrSell integration honors explicit Scrap junk marks while retaining protected-item checks. See the current notes in the fishing/inventory guides; older sections describe the original setup.

The collection has [versioned patch notes](../CHANGELOG.md), an [addon customization inventory](../docs/ADDONS.md), and a [seven-day update policy](../docs/MAINTENANCE.md). This preset remains restricted to Cedric Twigory; copying it does not apply the UI to friends' characters. The installed Arial font is a personal Windows copy and is not relicensed by the project. RestedXP and account settings stay outside new Git commits.

## Restoration bars, repair and Gift update (30 November 2026)

The next `/reload` enables ElvUI auto repair with your own gold and enables two ten-button action rows for both Restoration and Balance. The main row uses `1-5, Q/E/R/F/G`; the second row uses those keys with Alt. This migration changes visibility and bindings only: it does not clear, fill or move any spell, item or macro slot. Later manual edits to keys and bar settings are no longer reset when switching specs. To fill the new row, drag spells onto it while in Restoration. Shift-drag an existing locked action to move it. `/druidui restobar` reapplies the two-row controls if needed; `/druidui balance` still explicitly rebuilds the Balance spell layout and should not be used to enable the Resto bar.

The Gift migration runs again for the existing Mark click (currently Ctrl-middle), preserving other HealKit clicks. `/druidui gift` can explicitly reapply it. Quick Buff also prefers Gift for a single group member or a friendly target outside the group when Gift is learned, enabled in Buffs to watch, usable, and has a suitable rank. Quick Buff falls back to Mark when Gift cannot be offered; the explicit Gift click remains Gift and uses its normal reagent. This preference is stored per character in `HealKitCharDB.preferGiftOfTheWild`. The previous click-only migration did not affect Quick Buff's choice for strangers.

The repair setting and pre-change Resto bar controls are backed up in `DruidMinimalDB.autoRepairBackup` and `DruidMinimalDB.restoBarBackup`. No saved-variable files are edited on disk while WoW is running. Source and current saved-variable snapshots are under `CodexBackups/RestoRepairGift-2026-11-30`, outside AddOns. Only `/reload` is required. The local HealKit Quick Buff change is in `BuffHelper.lua`; an upstream HealKit update may replace it.

Headset fishing with Mouse 5 is documented in [Fishing-README.md](Fishing-README.md).

Category bags and the small-stack vendor-review window are documented in [Inventory-README.md](Inventory-README.md). The latest inventory policy automatically sells ordinary grey junk and requires individual review for non-grey vendor candidates. Your UI layout and bindings are preserved.

Personal setup for Cedric Twigory: Forever 1.60.1 (interface 16001), ElvUI 16.02, HealKit 1.17.3. Upgrades previous versions automatically outside combat after reload. The version 2 upgrade preserves bars, keyboard bindings and chat settings while applying the requested readability changes. It keeps the original profile and backups. Configuration runs only for this character.

## Click healing

The current buff click is **Ctrl + middle-click: Gift of the Wild** on a HealKit frame (including the friendly target frame). Existing Mark of the Wild click bindings migrate once on reload; other clicks and subsequent manual edits are preserved. HealKit selects the spell rank as usual. The group buff requires its normal reagent. The original click is backed up in `DruidMinimalDB.giftBuffBackup` and restored by `/druidui restore` if it still uses Gift. The older layout table below describes the original setup, not later manual click changes.

HealKit stays visible **even solo, on the right of the character**. Names and health percentages are hidden. Larger 22-pixel HoT/debuff icons use Arial countdowns. A friendly target outside the group gets a clickable frame above the group. The out-of-combat binding tooltip remains enabled. Quick Buff is disabled because the separate reminder addon now handles missing-buff notices.

Your existing 12 clicks are preserved; Alt-middle adds Rebirth if empty.

| Modifier | Left | Right | Middle |
| --- | --- | --- | --- |
| None | Rejuvenation | Regrowth | Swiftmend |
| Shift | Nature's Swiftness | Thorns | Mark of the Wild |
| Ctrl | Remove Curse | Abolish Poison | Nature's Grasp |
| Alt | Wild Growth | Healing Touch | Rebirth |
| Alt+Shift | Innervate | unchanged | unchanged |

HealKit automatically uses Revive on dead players out of combat. Rebirth is the explicit combat resurrection. Talents and training are unchanged. Self-only cooldowns remain on the action bar. The keyboard healing row is hidden and its bindings removed; its saved actions and macros remain available for recovery.

## Keyboard and mouse

### Balance dual spec

After `/reload`, switch to Balance and run `/druidui balance` outside combat with an empty cursor. This fills only the active spec's caster/Moonkin pages and a second row. It backs up the replaced actions and controls in `DruidMinimalDB.balanceBackup`. Restoration's actions and HealKit clicks are preserved; the original bindings and row settings return when switching away from Balance. `/druidui balanceundo`, while in the configured Balance spec, restores the previous bars and removes this setup. Re-running `/druidui balance` refreshes learned spells without replacing the original backup.

| Key | Normal | Alt |
| --- | --- | --- |
| 1 | Wrath | Moonfire |
| 2 | Starfire | Insect Swarm |
| 3 | Faerie Fire | Elune's Light / Read Leyline / War Stomp, if learned |
| 4 | Moonkin Form | Dash |
| 5 | Hurricane | Tranquility |
| Q | Entangling Roots | Rejuvenation |
| E | Hibernate | Regrowth |
| R | Innervate | Rebirth |
| F | Barkskin | Remove Curse |
| G | Nature's Grasp | Abolish Poison / Cure Poison |

Unlearned abilities leave empty slots. Dash is the ordinary spell and requires Cat Form; use the existing Ctrl-2 form key first. The existing owned Moonfire/Swarm mouseover macros and non-interrupting Hurricane macro are reused when present. Healing and utility otherwise use ordinary spell targeting. Key placement is a personal layout based on the user's preferences, not a layout prescribed by Method.

Method's [Balance rotation guide](https://www.method.gg/wow-forever/class-guides/balance-druid/rotation-and-playstyle) prioritizes maintaining both DoTs, Starfire with Eclipse, and Wrath otherwise. For 2-3 targets maintain both DoTs and cast on the priority target; for 4-5 maintain both DoTs and Hurricane; for 6+ use Hurricane. Conserve mana by limiting Starfire to Omen of Clarity procs. The [leveling guide](https://www.method.gg/wow-forever/wow-forever-druid-leveling-guide-and-talents) also describes DoTs and Eclipse-based casting for Balance. These recommendations were checked on 29 November 2026. The [interface guide](https://www.method.gg/wow-forever/class-guides/balance-druid/interface-addons-and-macros) recommends visible DoT timers and provides mouseover and Hurricane macros; existing nameplate settings are retained.

The following table describes the original layout used before applying the Balance command.

Version 3.0.1 explicitly migrates an older forms-only `DM Travel` macro on the next reload, even if its saved body differs from the setup's ownership record. It backs up the previous macro and Z/Shift+Z assignments in `DruidMinimalDB.travelBackup`, verifies the replacement and saves these bindings for this character. This update does not reapply the layout or rebuild other keybindings. Combat is detected by the secure macro condition; Shift forces the instant outdoor form without waiting for combat. Mounting requires standing still.

| Key | Action |
| --- | --- |
| 1 / 2 / 3 | Wrath / Starfire / Moonfire |
| 4 / 5 | Insect Swarm if learned, otherwise Faerie Fire / Hurricane |
| Q / E / R / F | Roots / Hibernate / Tranquility / Barkskin |
| Z | Aquatic swimming; Cat indoors; Travel outdoors in combat; your previous Striped Nightsaber outdoors out of combat |
| Shift+Z | Travel outdoors without mounting; Aquatic in water; Cat indoors |
| Scroll up | Interact with target |
| Scroll down | Target Auctioneer Jaxon, with banker fallback if no auctioneer is found |
| Shift+scroll down | Target Olivia Burnside, with Newton/John Burnside fallback |
| Ctrl+scroll | Camera zoom |
| Ctrl+1 / 2 / 3 / 4 / 5 | Bear / Cat / Travel / Aquatic / Moonkin when learned |

A/D strafe. Middle-click autorun is preserved. Hover below the main bar for travel, Prowl, Dash, Moonkin, Nature's Grasp, trinkets and Hearthstone. Original cat/bear/stealth/vehicle paging remains intact. Moonkin uses the caster damage layout. Targeting uses normal game targeting and interaction range. Shift+Z works while moving; mounting requires standing still.

## Map and chat

A docked **Party** tab is created on the next reload for party and party-leader messages only. Other tabs keep their existing messages. An existing Party tab is reused, with the previous chat configuration captured in `DruidMinimalDB.partyChatBackup`. The tab is configured once, so later manual filter edits are preserved. `/druidui restore` closes the tab if this setup created it.

Forever Reminder starts at the top center, 80 pixels below the screen edge. Existing setups migrate once; later manual moves are preserved. Profession Cooldown Tracker uses its existing ready-only and hide-when-none-ready settings, configured once on the next reload. Recharging rows disappear and the window hides until an enabled tracked cooldown becomes ready (including other recorded characters). Its existing visibility check runs every five seconds while hidden. This preference uses the tracker's account-wide settings and preserves its recorded cooldowns, position and other filters. The previous two flags are saved in `DruidMinimalDB.professionReadyBackup`; the previous reminder position is saved in `DruidMinimalDB.reminderPointBackup`. Later changes in the addon menus are respected.

The two displays under the minimap are Time and `Free: N` for available ordinary bag slots. The clock keeps ElvUI's existing local/server and 12/24-hour preferences. Specialty bag slots are excluded from the free count, matching ElvUI's normal-bag counting. Clicking the free count toggles bags. The change applies on the next reload, preserves later panel edits, and backs up the previous minimap panel for `/druidui restore`. Other characters' Bags datatext settings are unchanged.

The world map opens minimized with its quest sidebar collapsed. L and the sidebar toggle still open the quest log. The installed Leatrix Maps simple frame handles the border; ElvUI's overlapping map skin/coordinate module is disabled for this private profile after the next reload. No Blizzard files or Leatrix source are changed.

ElvUI's existing loot pane moves above the 566-pixel main chat and displays loot, money, currency, XP, reputation and skill gains. Its former chat channels stay in the main chat. Chat histories are not reset. Chat filters, positions and channels are backed up for restoration.

## Readability and clutter

Arial is registered from the locally installed Windows Arial font copied into `Media/Arial.ttf`, for personal use in this installation. ElvUI and standard game text use Arial, with a 14-pixel base; action-bar key labels use 16 pixels and an outline. Existing larger text stays larger. Details rows and titles use Arial 14. HealKit aura timers use Arial 13. Some addons can have their own independent fonts; this does not replace icon fonts or patch unrelated addons.

Active buffs stay in one display at the top right. Duplicate Blizzard tracked-buff viewers are hidden. Debuffs appear immediately above the player frame, with 36-pixel icons; duplicate player-frame aura rows remain disabled. Blizzard and Questie objective trackers are hidden without clearing tracked-quest data. L and the quest log still work.

Friendly player health bars are hidden, with names-only presentation available if friendly nameplates are toggled on. Friendly NPC plates are disabled. Hostile plates, target frames and clickable group frames remain available. Details has separate Damage Done and Healing Done windows stacked at the bottom right.

Minimap addon icons are hidden using their existing LibDBIcon settings, plus HealKit's own setting. `/druidui icons` temporarily restores the original icon choices and toggles hiding back on. `/ls` still opens LayerSwap, which remains installed at the current 1.14.63 release. An alternative, Layer Anarchy, advertises more host networks but also nameplate probing and is a newer implementation; no layer addon replacement is made.

## Out-of-combat reminders

Installed the unmodified Forever Reminder 2.6.1 release (Forever/interface 16001). It has a separate character profile near the lower center for XP food, the Cozy Sleeping Bag, Camp Tent and learned self-buffs. It suppresses these notices in combat, cities and inns. Sound/chat notices, gear swapping suggestions, tool/tracking notices and reagent notices are disabled. Gear changes are not automated.

`/fr` opens its settings; `/fr test` previews the reminder display. Shift-drag moves it, and right-click snoozes a notice. The tent check accounts for Boosted Rest, rested XP and item readiness; food detection checks for the XP bonus rather than accepting any Well Fed buff. The author handles unreadable aura data by suppressing uncertain notices. Other accounts/characters can configure their own profile. Changes made later through `/fr` are respected.

## Apply and restore

- `/reload` loads/applies version 3; reload again to save. Log out and back in if world-name/combat fonts have not changed; those font changes require a relog in ElvUI.
- `/druidui keys` prints the controls.
- `/druidui frames` restores visible HealKit frames and their positions outside combat.
- `/druidui icons` toggles minimap addon icons.
- `/druidui apply` explicitly reapplies the setup.
- `/druidui restore` restores the original profile, actions, controls, HealKit appearance, font preferences, tracker/icon visibility, Details windows, map options and chat configuration. Reload afterward. A newly installed reminder profile is disabled on restore; an existing reminder profile is restored. Added DM macros remain to protect later player edits.

If `/druidui` is unrecognized after reload, restart the client once so it discovers the installed addon.

Runtime backups/checks: per-character `SavedVariables/DruidMinimal.lua` as DruidMinimalDB. Original settings backup: `C:/Users/larsq/AppData/Local/Temp/Codex-DruidUI-20261129-001950`. Previous configuration addon backup: `C:/Users/larsq/AppData/Local/Temp/Codex-DruidMinimal-v2-20261129-112913`.

Version 3 backup (previous addon and current saved settings): `C:/Users/larsq/AppData/Local/Temp/Codex-DruidMinimal-v3-20261129-120420`.

Changed files: `DruidMinimal.toc`, `Layout.lua`, `Setup.lua`, `README.md`. Added `Media.lua`, `Features.lua` and `Media/Arial.ttf` inside DruidMinimal. Installed ForeverReminder's original `ForeverReminder.toc`, `Core.lua`, `Options.lua`, `Rules.lua`, `ClassBuffs.lua`, `Locale.lua` and `LICENSE`. ElvUI, HealKit, LayerSwap and Blizzard source files are unchanged. Saved settings are applied by the configuration addon on the next reload.

Forever Reminder archive: official CurseForge file 9820809, `ForeverReminder-2.6.1.zip`; SHA-256 `2CB6C57658FEDDAD4098E14F2D82E77B1D3581927FDFFAB084AFECD8CE1133BC`. Pristine package retained in `C:/Users/larsq/AppData/Local/Temp/Codex-ForeverReminder-2.6.1`.

Sources: installed addon code; [Forever quest-log source](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_WorldMap/QuestLogOwnerMixin.lua); [Method resto guide](https://www.method.gg/wow-forever/class-guides/restoration-druid/interface-addons-and-macros); [Method balance guide](https://www.method.gg/wow-forever/class-guides/balance-druid/interface-addons-and-macros).

New addon sources: [Forever Reminder](https://www.curseforge.com/wow/addons/forever-reminder), [LayerSwap](https://www.curseforge.com/wow/addons/layer), [Layer Anarchy](https://www.curseforge.com/wow/addons/layer-anarchy). Local Lua 5.1 syntax checks and simulated fresh/v1/v2 upgrade, binding preservation, tracker/icon hiding, two-meter, reminder-profile and restoration checks passed. Visual rendering and live reminder conditions still require verification in game after reload.
