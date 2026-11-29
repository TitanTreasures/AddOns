# Druid Minimal 3

Headset fishing with Mouse 5 is documented in [Fishing-README.md](Fishing-README.md).

Category bags and the small-stack vendor-review window are documented in [Inventory-README.md](Inventory-README.md). The latest inventory policy automatically sells ordinary grey junk and requires individual review for non-grey vendor candidates. Your UI layout and bindings are preserved.

Personal setup for Cedric Twigory: Forever 1.60.1 (interface 16001), ElvUI 16.02, HealKit 1.17.3. Upgrades previous versions automatically outside combat after reload. The version 2 upgrade preserves bars, keyboard bindings and chat settings while applying the requested readability changes. It keeps the original profile and backups. Configuration runs only for this character.

## Click healing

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
