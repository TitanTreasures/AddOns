# Project patch notes

The collection uses semantic versions starting with **1.0.0**. Earlier work below is reconstructed from the six existing Git commits, the custom addon guides and original-release comparisons. Those earlier dates were not numbered project releases. Upstream addon fixes are credited to their authors, not presented as custom features.

## 1.3.1 — 2026-12-03

### Fixed

- **Leatrix Plus 1.60.38-local.1:** the installed flight-time feature was disabled (`ShowFlightTimes = Off`). A one-time migration for Cedric Twigory enables its live countdown and taxi-map duration tooltips before the module initializes. It backs up the old choice and preserves bar placement/style, speech/contribution preferences and later manual toggles. Existing route data (including Hyjal), stop markers, Frequent Flier correction and timer logic are unchanged. No upstream release was installed.
- **DruidMinimal 3.2.1:** enables friendly player/NPC health nameplates, removes names-only display and disables combat/environment overrides that could hide them. Applies the migration once, outside combat; saves the previous nameplate settings and preserves later manual edits. Applying the preset now keeps allied bars enabled. Original profile/CVar restore behavior remains in place.

### Removed

- **ManaScope 1.0.0**, at the user's request. Moved its entire folder outside AddOns into `CodexBackups/FlightTimers-ManaScope-removal-2026-12-03/ManaScope`; any SavedVariables are preserved. Removed its active manifest/inventory entries and commands from the installation guide.

### Verification

- **15 Lua files parse as Lua 5.1; 16 TOC references resolve; 19 simulated checks pass** for the activation order, character guard, preserved timer preferences/manual edits, friendly bar/CVar configuration, combat deferral, backups and one-time migration. The publisher flight module is unchanged. The exact Leatrix Plus publisher archive 9820759 and its SHA-256 were verified; only its Lua activation block and TOC differ. Refreshed that package's upstream comparison and patch only.
- **Run `/reload` once**, outside combat if convenient. ManaScope unloads; allied health bars apply after initialization/out of combat; the timer starts on the next flight. A full restart is optional for refreshing TOC version labels. No flight, reload or live rendering was verified: the game-control connection failed with `unknown or expired node_repl continuation` during both initial capture and recovery.
- Relevant sources, record files and Leatrix settings were backed up outside AddOns under `CodexBackups/FlightTimers-ManaScope-removal-2026-12-03`. No on-disk SavedVariables were edited while WoW was running. The collection checker still reports the same four pre-existing problems: unlisted `AtisHyjalGuide_RXP`, removed `ExplorersMap`, and two stale ForeverReminder file hashes. Unrelated sources and audit entries were preserved.

## 1.3.0 — 2026-12-03

### Added

- **ManaScope 1.0.0**, a custom Forever 16001 addon: movable stats HUD beside chat; full/casting MP5, bonus healing and Nature/Arcane spell power; expanded caster overview; native gear/buff/talent sources; learned spell/rank costs and tooltip baseline comparisons; net MP5/Wisdom rank preview and an explicitly manual power/coefficient illustration.
- Automatic per-character history of 50 combat segments, estimated cast-cost mana/second, damage/healing per mana, mana per 1,000 output and spell/rank spending breakdowns. Focus switches automatically for Balance/Restoration or manually for off-spec healing. Native meter output is matched to a new session ID after restrictions lift, without changing Details or resetting its data.
- Marks unknown/recurring costs and interrupted fights; withholds ratios for incomplete or mismatched native segments. Does not use the restricted combat-log event. Preserves existing settings and all other addon sources. See [the guide](ManaScope/README.md) for calculation boundaries and commands.

### Verification

- Four ManaScope Lua files parse as Lua 5.1; four TOC references resolve. **44 offline simulated checks pass**, including full UI initialization with secret stats, preview input/Wisdom stacking guards, cost snapshots/free/failed casts, opening casts, hidden auras, delayed native output, exact session matching, recurring/unknown costs, partial reload/logout handling and bounded history. In-game rendering and combat behavior remain unverified.
- **Fully exit and restart WoW** to discover the new addon. Later existing-Lua edits can use `/reload`. Original release-record files are backed up outside AddOns under `CodexBackups/ManaScope-2026-12-03`; no existing SavedVariables were changed.
- The full release-record check was run. It remains blocked by pre-existing collection drift: unlisted `AtisHyjalGuide_RXP`, removed `ExplorersMap`, and modified `ForeverReminder/Consumables.lua` and `Options.lua` whose upstream-comparison hashes are stale. These conditions were present before this work; unrelated sources, publisher snapshots and purchased-guide tracking were not changed to conceal them.

## 1.2.0 — 2026-12-02

### Changed

- **LayerSwap 1.14.64-local.1:** removed the addon's dead/ghost and combat request blocks, including its six-second wait after combat. Swap and guild requests, the panel, mini bar, keybinds and slash commands share the revised behavior.
- Death or combat no longer cancels a search, queued chat request or whisper burst, declines an open host invite, or rejects a new host invite because of the requester's state. No new automatic invite acceptance was added.
- Preserved the optional hosting combat pause, host choice, group/instance/flight checks, known-layer requirement, request cooldowns, same-layer invite handling and zone limits. WoW still controls whether an invite or transfer succeeds.
- Kept upstream 1.14.64; no upgrade or downgrade. Added local/upstream version metadata, a [patch guide](LayerSwap/LOCAL-CHANGES.md), original-archive comparison and manifest entry. Generic upstream updates can overwrite this patch.

### Verification

- All six LayerSwap Lua files parse as Lua 5.1; eleven TOC references resolve. **83 simulated checks pass** for dead/ghost/combat requests and UI, pending searches/chat/invites across state events, incoming invites, retained hosting settings and remaining limits. Five hosting functions match the original exactly. Release records and original-archive snapshot hashes pass.
- Original addon backed up outside AddOns under `CodexBackups/LayerSwap-2026-12-02`; SavedVariables are preserved. **Run `/reload` to enable the behavior.** A full restart refreshes TOC version metadata. Actual ghost/combat transfers need live confirmation; no game reload, invite, death or transfer was triggered during verification.

## 1.1.0 — 2026-12-01

### Added

- **DruidMinimal 3.2.0:** healing potion action-bar buttons flash red below **10% health**; mana potion buttons flash blue below **10% mana**. Only visible buttons for carried, currently usable standard potions flash. Both alerts can appear together while ready; shared potion cooldowns suppress them. The mana check uses the mana pool even when a druid form displays rage or energy.
- Clears flashes at 10% or higher, on cooldown, when an item/button becomes unavailable, on death/taxi, or when the preset is restored. Supports normal ElvUI item buttons and item macros resolved by the game. Existing action placement, keybindings and other addons' glows are preserved. No automatic item use.
- Implemented in custom DruidMinimal rather than patching the generated Glowing Bars addon. Uses native opacity curves when combat resource values are restricted.

### Verification

- 54 simulated potion-alert checks pass, including the exact threshold, cooldown/availability, form mana pool, macros, button replacement/visibility, native curve path and cleanup. The affected package syntax/reference and existing integration checks pass.
- **`/reload` enables these potion flashes.** In-game appearance and low-resource behavior still need live confirmation. No test potion was consumed.

## 1.0.0 — 2026-12-01

### Added

- Project version, friend installation guide, per-addon customization inventory, complete recorded Git timeline, original-release patch comparison and update decisions.
- Maintenance rules and a GitHub check requiring a version, patch notes and inventory updates alongside addon changes.
- **ForeverReminder 2.6.1-local.1:** combined Balance/Restoration consumable reserve. Tracks a full stack of Swiftness Potions, mana and healing potions, XP/caster food, drinking water, useful budget flasks and weapon oil. Reminds only at low stock or below target near an auction house; individual groups, thresholds and targets are adjustable. Uses recent Auctionator quotes for budget choices and a clickable shopping search. Counts bags, not bank/mail. No automatic buying or consuming.

### Changed

- Replaced **BetterFishing 66** with the original **FishMate 1.12.7** release for a visible skill/lure/pole fishing panel. Disabled FishMate's social messages and automatic junk selling in Cedric's saved setup. The original BetterFishing files remain in backups outside AddOns; saved settings are preserved.
- **DruidMinimal 3.1.2:** recognizes FishMate and stops trying to configure the removed BetterFishing addon. Retains the old fishing restore command. Fresh inventory setup now enables Scrap repair and disables its twelve-stack batch limit; existing settings remain intact.
- **StatsTrimmer 0.7.1-local.1:** added missing equipment colors for Strength, Agility, Spirit and Armor, alongside the earlier Stamina/Intellect and combat-stat palette. Preserves localized tooltip wording and existing saved color choices.
- **KeepOrSell v0.26.0-local.1:** explicit Scrap junk marks can bypass the non-grey review requirement, while protected items and explicit keep marks remain protected. Unmarked non-grey candidates still require review.
- Cedric's live settings: enabled Scrap automatic selling/repair, enabled Baganator junk icons and bound **Alt+J** to Scrap's item toggle. These are saved settings, not upstream source changes.
- Marked the existing local HealKit Gift preference as **1.17.3-local.1**; upstream version is recorded in its TOC.

### Sharing and updates

- Ignored and removed RestedXP's addon directory and RAR archive from the Git index, preserving installed files. Old commits still contain them; no history rewrite or remote push was performed.
- Audited all installed addon folders. **No upstream update was installed:** newer candidates are too young, already installed, unavailable through a verified compatible release source, or held for a relevant bug report. RestedXP 4.11.40 passes the age gate but has an open Forever route error (#451). See the dated audit for exact versions and evidence.

### Verification

- 150 Lua files parse as Lua 5.1 and 151 TOC references resolve across the affected/custom packages. ForeverReminder passes 55 stock checks; StatsTrimmer passes 106 regression checks; vendor/fishing/settings integration passes 18 simulated checks. Release records, versions, snapshot hashes and paid-content exclusions pass their checks.
- **Fully exit and restart WoW** to load the new consumable module and refreshed addon metadata. New consumable UI and revised merchant behavior still need live confirmation; simulation does not establish in-game rendering.

## 2026-11-30 — UI refinements and upstream refreshes

- **DruidMinimal:** added the second ten-button Restoration row, matching Balance's main `1–5/Q/E/R/F/G` and Alt row. Preserved manually arranged actions and later key/bar edits across spec changes. Enabled ElvUI repair with the player's own gold.
- **HealKit local patch:** Quick Buff can prefer Gift of the Wild for a single friendly target or group member, with rank/reagent checks and Mark fallback; per-character preference. DruidMinimal migrates the old Mark click to Gift and preserves other clicks/backups.
- Git commit `43db520` also refreshed **DeleteCheapestItem** to v1.13.0 and **LayerSwap** to 1.14.64, and added **LFGForever 2.10.0** and **ProfessionCooldownTrackerForever 1.31**. These match their original release archives; their upstream feature changes are not project patches.
- Installed original **Twitch Emotes v2** release 9402592 and added custom **TwitchEmoteToast 1.0.0**: three-second guild/party/instance-party image popups, animation support, four-second rate limit, repeat suppression, per-character position and local preview controls. No outgoing chat.
- Experimental **GrindPilot** was removed at the user's request. It is not part of this collection or a supported feature.

## 2026-11-29 — Custom preset, inventory and tooltip colors

- Added custom **DruidMinimal**: separate backed-up ElvUI profile; readable Arial text/key labels; solo-visible HealKit frames and friendly outsider target; compact healing frames and larger HoT/debuff timers; two Details damage/healing windows; reduced tracker/aura/minimap clutter; reversible changes.
- Configured Balance bars and mouseover DoT/non-interrupting Hurricane macros; corrected Wrath/Starfire and Moonfire/Insect Swarm positions. Added mount/forms travel macro on Z, instant travel on Shift+Z, Ctrl form keys, interact/auctioneer/banker scroll controls and preserved camera/autorun controls.
- Added Party chat tab, minimap time/free-bag counts, map/quest-sidebar changes, repositioned loot chat and ForeverReminder, ready-only profession cooldown display, and optional hidden addon icons. These change settings through addon APIs; the affected upstream sources are unchanged.
- Installed original **ForeverReminder 2.6.1** for XP food, sleeping bag, tent/rested and learned-buff reminders. Created a quiet per-character profile and preserved existing settings.
- Added Baganator category bags/bank and equipment-set groups with Syndicator/Auctionator pricing; installed Scrap and locally patched KeepOrSell. Added DruidMinimal's merchant review window with per-stack buttons, small-stack filter, current item/price rechecks and quest/profession/equipment-set protections. Included all learned recipes and unscanned-profession protection; see the inventory guide.
- Installed original **BetterFishing 66** with a backed-up Mouse 5 binding, enhanced fishing sounds and auto loot. Replaced on December 1.
- **StatsTrimmer local patch:** custom default combat-stat colors, equipment Stamina/Intellect colors, live tooltip color refresh and revised preview. Remaining item attributes and armor were completed on December 1.
- Upstream packages added/refreshed during this period include **Baganator, Syndicator, Scrap, HealKit, KeepOrSell, Auctionator, ForeverLevelingBiS and TradeSkillMaster**. Their exact committed versions and folder additions are in [Git history](docs/GIT-HISTORY.md).
- Git history briefly included `WTF` account settings in commit `63a7bde`; removed from the current tree in `7f21de4`. They remain in older commits.

## 2026-11-28 — Initial imported collection

- Initial commit `7536557` imported the existing addon collection; `a349911` updated Auctionator from 355 to 356. The imported source is a historical project snapshot, not evidence that it was written by this project.
- The [addon inventory](docs/ADDONS.md) covers every currently installed folder. Original archive comparisons establish the current local differences, including changes already present when Git began. No earlier undocumented source history is asserted.
