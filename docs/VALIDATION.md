# Collection validation

## LayerSwap requests — 1.2.0, 2026-12-02

**83 simulated behavior checks passed** using the installed request wrappers, button-state function, event-message function and complete main event handler. Coverage includes alive/dead/ghost/in-combat/just-out-of-combat requests and guild requests; enabled panel/mini buttons; incoming host invites; preservation of pending searches, queued player chat, deferred guild requests and open invites on combat/death/revival events. Flight, zone limits, group/instance/unknown-layer/request cooldown UI checks and existing same-shard/friend invite handling remain covered. Invites are not automatically accepted by this patch.

All **six LayerSwap Lua files** parse as Lua 5.1 and **eleven TOC references** resolve. Five hosting combat functions are byte-for-byte unchanged from the backup; their existing checkbox, pause and two-second rest pass behavior checks. Compared against the original 1.14.64 archive, file 9892900: `LayerSwap.lua`, both TOCs and new `LOCAL-CHANGES.md` differ. The refreshed collection comparison covers 55 folders: 50 original and five patched. Release records and snapshot hashes pass.

The backup and offline harness are outside AddOns under `CodexBackups/LayerSwap-2026-12-02`. No SavedVariables were changed, no upstream version was installed and no remote push occurred. **`/reload` enables the behavior; a full restart refreshes TOC metadata.** Actual ghost/combat layer transfers remain unverified in-game and subject to WoW and the chosen host.

## Potion flashes — 1.1.0, 2026-12-01

**54 simulated checks passed** for DruidMinimal's action-bar potion alerts. Coverage includes health/mana below, at and above 10%; separate colors and simultaneous shortages; real mana-pool queries in forms; carried/usable/off-cooldown requirements; shared/expired/disabled cooldowns; numeric and boolean cooldown-enabled results; item links, resolved item macros and action slots; replaced/hidden/removed buttons; death/taxi/restored-state suppression; zero mana capacity; native opacity curves for restricted combat values; animation reuse; and removal of only this helper's glows/timer. No item-use or keybinding action is invoked.

The seven affected/custom packages still pass **150 Lua 5.1 syntax checks**, **151 direct TOC reference checks**, and the existing **18 vendor/fishing/settings integration checks**. Release records, manifest versions, upstream patch snapshots and paid-content exclusions pass. No upstream addon source changed for 1.1.0, so the four-fork archive comparison remains unchanged.

Only existing `DruidMinimal/Features.lua` and `DruidMinimal.toc` addon files changed, alongside version/patch-note/inventory documentation and its offline builder. Pre-change source and records are saved outside AddOns under `CodexBackups/PotionAlerts-2026-12-01`, including the behavior harness `verify.cjs`.

**`/reload` enables this feature.** Actual visual rendering and resource/cooldown behavior still need live confirmation. No test damage, potion consumption, UI reload, binding change or remote push was performed during verification.

## Collection 1.0.0 — 2026-12-01

## Consumable reminders

Seven ForeverReminder Lua files parse as Lua 5.1. **55 simulated checks passed** for thresholds at/below/above targets, actual Swiftness stack size, per-group overrides, disabled groups, mixed potion tiers, bag-only counts, food deduplication and required level, fresh/stale/unknown/zero prices, value per restoration, cheapest known flask, proximity with/without map data, learning/deduplicating AH locations, shopping search restrictions, vendor-water exclusion, callback registration, quiet movement polling and row text.

## Tooltip colors

**106 StatsTrimmer regression checks passed.** The original implementation reproduced the missing Spirit color; the modified implementation handles all requested equipment stats and localized armor while preserving saved RGB choices, existing tooltip protections, the original-text modifier and disabled features.

## Vendor, fishing and settings integration

**18 simulated checks passed** for explicit Scrap junk versus non-grey review, protected items, explicit keep marks, grey junk and review verdicts; FishMate login/apply without the removed BetterFishing API; correct consumable group callbacks, targets, master toggle, threshold setting and missing-module restart hint.

**150 Lua files parsed as Lua 5.1**, and **151 direct TOC file references resolved**, across DruidMinimal, ForeverReminder, HealKit, KeepOrSell, StatsTrimmer, FishMate and TwitchEmoteToast. Each package's selected TOC advertises interface 16001. This is not a claim that every optional XML reference or every upstream addon was retested.

## Original-release comparison and updates

Original publisher archives were downloaded for the installed versions and retained outside AddOns under `CodexBackups/ReleaseAudit-2026-12-01`. The comparison covers **55 addon folders**, including bundled companions: 51 match their originals after text line-ending normalization; four have the documented local patches. Archive SHA-256 values, per-file differences and normalized installed hashes are in `upstream-comparison.json`; all textual differences are in `upstream-changes.patch`. Custom addons have no upstream original. AppHelper is Desktop managed and unverified against a public baseline. RestedXP is excluded from distributed comparisons.

**Zero upstream upgrades installed.** The [update audit](UPDATE-AUDIT-2026-12-01.md) records publisher metadata for every installed folder, the seven-day cutoff, holds and inspected feedback. Age-ineligible releases have not been claimed stable. RestedXP 4.11.40 has a relevant open report and was held.

## Release records and Git exclusions

`python tools/check_release_records.py --base HEAD` passes in the repository. It checks version/changelog/manifest consistency, local fork snapshot hashes, required release records for addon changes, and paid-guide/account-data exclusions in Git's index. The workflow invokes the same check for pushes and pull requests. The check is not active on GitHub until these local files are committed and pushed.

`git ls-files RXPGuides 'RXPGuides*.rar'` returns no files. Both the installed RestedXP directory and its existing RAR archive remain on disk and match `.gitignore` rules. Untracking is staged; no commit, tag, remote push or history rewrite was made. Previous commits still contain the excluded paid content and earlier account data.

## Remaining live checks

Fully exit and restart WoW for the new consumable module and refreshed TOCs. Confirm the `/fr` Consumables page, low-stock row/tooltip, shopping search at an AH and merchant sale/repair behavior in game. New rendering, world-map proximity and secure/UI interactions cannot be established by the simulated checks alone. FishMate's panel was observed live earlier; the later legacy guard was checked in simulation. No restart, purchase or test sale was performed as part of this release audit.

## Local verification artifacts

The behavior harnesses and originals are outside AddOns, under `CodexBackups/ForeverReminder-Consumables-2026-12-01`, `CodexBackups/StatsTrimmer-2026-12-01` and `CodexBackups/ReleaseAudit-2026-12-01`. They use locally staged luaparse/Fengari packages and are not prerequisites for a friend's installation. The standard-library release-record checker and offline inventory builder are in `tools/`.
