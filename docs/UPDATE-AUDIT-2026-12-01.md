# Addon update audit — 2026-12-01

Checked at **2026-12-01T13:06:57+00:00**. Seven-day cutoff: **2026-11-24T13:06:57+00:00**. Only stable releases explicitly listing Forever 1.60.1 are candidates. No alpha/beta/RC update, downgrade or unverified fork was installed.

**Result: zero upstream updates installed.** The newest releases of many addons are already installed or are too young to install. Age-eligible RestedXP 4.11.40 is held for an unresolved report on this exact version. TSM AppHelper is held because its Desktop-managed version/age/feedback could not be independently verified. Existing newer installed versions were retained; that is not approval to install them anew under this policy.

## Release metadata checks

Read publisher CurseForge release metadata, filtering `releaseType == 1` and `gameVersions` containing `1.60.1`, and the [official Tukui API](https://api.tukui.org/v1/addon/elvui) for ElvUI. Bundled folders share their owner package. QuestieTrace and DBM-VPVEM were verified from their owner archives rather than replaced with older standalone distributions. Exact publisher file IDs are in the manifest.

| Folder | Installed | Latest compatible publisher release | Published UTC | Decision |
| --- | --- | --- | --- | --- |
| Auctionator | 357 | [357](https://www.curseforge.com/wow/addons/auctionator/files/9879114) | 2026-11-28T22:54:17.33Z | Keep: current original package is the latest compatible release; no upgrade. |
| Baganator | 870 | [870](https://www.curseforge.com/wow/addons/baganator/files/9826681) | 2026-11-26T12:47:30.963Z | Keep: current original package is the latest compatible release; no upgrade. |
| CraftersJournal | 0.73.0 | [v0.74.0-forever](https://www.curseforge.com/wow/addons/crafters-journal/files/9945987) | 2026-12-01T10:55:39.043Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-08T10:55:39.043000+00:00. |
| DBM-Brawlers | (bundled) | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-Core | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-GUI | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-Lairs-Midnight | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-Midnight | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-Raids-Midnight | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-StatusBarTimers | 12.1.26 | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DBM-VPVEM | a8e9f0e | [12.1.26](https://www.curseforge.com/wow/addons/deadly-boss-mods/files/9840002) | 2026-11-27T02:54:35.76Z | Keep: current original package is the latest compatible release; no upgrade. |
| DeleteCheapestItem | v1.13.0 | [DeleteCheapestItem-Reloaded-v1.14.0](https://www.curseforge.com/wow/addons/delete-cheapest-item-reloaded/files/9937995) | 2026-11-30T21:01:03.52Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T21:01:03.520000+00:00. |
| Details | #Details.20261124.15450.172 | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_Compare2 | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_DataStorage | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_EncounterDetails | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_RaidCheck | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_Streamer | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_TinyThreat | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| Details_Vanguard | (bundled) | [Details.20261124.15450.172](https://www.curseforge.com/wow/addons/details/files/9801507) | 2026-11-24T22:56:50.793Z | Keep: current original package is the latest compatible release; no upgrade. |
| DruidMinimal | 3.1.2 | Project maintained | — | Project maintained; no upstream update. |
| EasyMarksForever | 0.1.11-rc1 | [EasyMarksForever-0.1.11](https://www.curseforge.com/wow/addons/easymarksforever/files/9368759) | 2026-10-30T04:01:28.32Z | Keep: current original package is the latest compatible release; no upgrade. |
| ElvUI | v16.02 | [16.02](https://api.tukui.org/v1/addon/elvui) | 2026-11-22 | Keep: official Tukui API latest is installed 16.02, dated 2026-11-22. |
| ElvUI_Libraries | v16.02 | [16.02](https://api.tukui.org/v1/addon/elvui) | 2026-11-22 | Keep: official Tukui API latest is installed 16.02, dated 2026-11-22. |
| ElvUI_Options | v16.02 | [16.02](https://api.tukui.org/v1/addon/elvui) | 2026-11-22 | Keep: official Tukui API latest is installed 16.02, dated 2026-11-22. |
| ExplorersMap | 1.3.0 | [ExplorersMap v1.3.0 - [23th November].zip](https://www.curseforge.com/wow/addons/explorersmap-wow-forever/files/9776118) | 2026-11-23T16:32:03.803Z | Keep: current original package is the latest compatible release; no upgrade. |
| FishMate | 1.12.7 | [FishMate_v1_12_7.zip](https://www.curseforge.com/wow/addons/fishmate-one-key-fishing/files/9809537) | 2026-11-25T13:34:10.563Z | Keep: current original package is the latest compatible release; no upgrade. |
| ForeverDungeonJournal | 2.1.8 | [DungeonJournal2.1.9.zip](https://www.curseforge.com/wow/addons/dungeonjournal/files/9930612) | 2026-11-30T12:57:32.203Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T12:57:32.203000+00:00. |
| ForeverLevelingBiS | v1.7.2 | [v1.9.0-forever](https://www.curseforge.com/wow/addons/forever-leveling-bis/files/9943819) | 2026-12-01T06:19:37.187Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-08T06:19:37.187000+00:00. |
| ForeverQuestTint | 0.7.6 | [ForeverQuestTint-0.7.6.zip](https://www.curseforge.com/wow/addons/forever-quest-tint/files/9643872) | 2026-11-16T07:03:27.587Z | Keep: current original package is the latest compatible release; no upgrade. |
| ForeverReminder | 2.6.1-local.1 | [Forever Reminder](https://www.curseforge.com/wow/addons/forever-reminder/files/9820809) | 2026-11-26T01:06:05.603Z | Keep: current original package is the latest compatible release; no upgrade. |
| ForeverTrainer | 1.1.0 | [ForeverTrainer-v1.1.0](https://www.curseforge.com/wow/addons/ft-forever-trainer/files/9433487) | 2026-11-04T13:02:00.997Z | Keep: current original package is the latest compatible release; no upgrade. |
| GlowingBars | 4.5.1 | [GlowingBars-4.6.0.zip](https://www.curseforge.com/wow/addons/glowing-bars/files/9935754) | 2026-11-30T19:31:09.913Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T19:31:09.913000+00:00. |
| HealKit | 1.17.3-local.1 | [HealKit 1.18.0](https://www.curseforge.com/wow/addons/healkit/files/9941202) | 2026-12-01T01:23:13.113Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-08T01:23:13.113000+00:00. |
| KeepOrSell | v0.26.0-local.1 | [v0.26.0-forever](https://www.curseforge.com/wow/addons/keeporsell/files/9850093) | 2026-11-27T16:34:15.603Z | Keep: current original package is the latest compatible release; no upgrade. |
| LayerSwap | 1.14.64 | [LayerSwap-1.14.67](https://www.curseforge.com/wow/addons/layer/files/9940103) | 2026-11-30T23:16:05.213Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T23:16:05.213000+00:00. |
| Leatrix_Maps | 1.60.38 | [1.60.38-forever](https://www.curseforge.com/wow/addons/leatrix-maps/files/9820757) | 2026-11-26T00:59:24.367Z | Keep: current original package is the latest compatible release; no upgrade. |
| Leatrix_Plus | 1.60.38 | [1.60.38-forever](https://www.curseforge.com/wow/addons/leatrix-plus/files/9820759) | 2026-11-26T00:59:34.99Z | Keep: current original package is the latest compatible release; no upgrade. |
| Leatrix_Sounds | 1.60.38 | [1.60.38-forever](https://www.curseforge.com/wow/addons/leatrix-sounds/files/9820763) | 2026-11-26T00:59:47.84Z | Keep: current original package is the latest compatible release; no upgrade. |
| LFGForever | 2.10.0 | [LFGForever.zip](https://www.curseforge.com/wow/addons/lfg-forever/files/9874904) | 2026-11-28T18:43:26.027Z | Keep: current original package is the latest compatible release; no upgrade. |
| Lueur | 2.0.0 | [Lueur-2.0.0.zip](https://www.curseforge.com/wow/addons/lueur/files/9661950) | 2026-11-17T08:08:44.07Z | Keep: current original package is the latest compatible release; no upgrade. |
| MoveAny | 1.14.33 | [v1.14.35-forever](https://www.curseforge.com/wow/addons/moveany/files/9939699) | 2026-11-30T22:47:51.643Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T22:47:51.643000+00:00. |
| ProfessionCooldownTrackerForever | 1.31 | [ProfessionCooldownTrackerForever-1.31.zip](https://www.curseforge.com/wow/addons/profession-cooldown-tracker-forever/files/9820494) | 2026-11-26T00:31:26.303Z | Keep: current original package is the latest compatible release; no upgrade. |
| Questie | 12.16.0 | [v12.16.0](https://www.curseforge.com/wow/addons/questie/files/9866011) | 2026-11-28T09:50:18.033Z | Keep: current original package is the latest compatible release; no upgrade. |
| QuestieDB | 1.1.7 | [v1.1.7 (Forever)](https://www.curseforge.com/wow/addons/questiedb/files/9865870) | 2026-11-28T09:37:25.273Z | Keep: current original package is the latest compatible release; no upgrade. |
| QuestieTrace | 1.15.0 | [v12.16.0](https://www.curseforge.com/wow/addons/questie/files/9866011) | 2026-11-28T09:50:18.033Z | Keep: current original package is the latest compatible release; no upgrade. |
| RXPGuides | v4.11.36 | [v4.11.40](https://www.curseforge.com/wow/addons/restedxp-guides/files/9777319) | 2026-11-23T17:52:15.237Z | Hold 4.11.40: age passes, but open issue #451 reports repeated Forever 57–59 route errors on this exact version. Local paid content preserved and excluded from Git. |
| Scrap | 12.1.11 | [12.1.11](https://www.curseforge.com/wow/addons/scrap/files/9811118) | 2026-11-25T15:24:41.06Z | Keep: current original package is the latest compatible release; no upgrade. |
| Scrap_Config | 12.1.11 | [12.1.11](https://www.curseforge.com/wow/addons/scrap/files/9811118) | 2026-11-25T15:24:41.06Z | Keep: current original package is the latest compatible release; no upgrade. |
| Scrap_Merchant | 12.1.11 | [12.1.11](https://www.curseforge.com/wow/addons/scrap/files/9811118) | 2026-11-25T15:24:41.06Z | Keep: current original package is the latest compatible release; no upgrade. |
| SpellActivationOverlay | 3.1.1 | [SpellActivationOverlay-3.1.2-forever.zip](https://www.curseforge.com/wow/addons/spellactivationoverlay/files/9930346) | 2026-11-30T12:34:55.023Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-07T12:34:55.023000+00:00. |
| StatsTrimmer | 0.7.1-local.1 | [StatsTrimmer-v0.7.1.zip](https://www.curseforge.com/wow/addons/stats-trimmer/files/9673752) | 2026-11-17T21:59:51.947Z | Keep: current original package is the latest compatible release; no upgrade. |
| Syndicator | 293 | [293](https://www.curseforge.com/wow/addons/syndicator/files/9738018) | 2026-11-21T19:16:35.13Z | Keep: current original package is the latest compatible release; no upgrade. |
| TradeSkillMaster | v4.15.10 | [v4.15.10](https://www.curseforge.com/wow/addons/tradeskill-master/files/9915250) | 2026-11-29T17:17:17.907Z | Keep: current original package is the latest compatible release; no upgrade. |
| TradeSkillMaster_AppHelper | v4.15 | Unverified | — | Hold: managed by TSM Desktop; a verified version/date/feedback source was not available. Preserve generated market data. |
| TwitchEmotes | v2 | [TwitchEmotes - Christmas 2026](https://www.curseforge.com/wow/addons/twitch-emotes-v2/files/9943410) | 2026-12-01T05:20:11.007Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-08T05:20:11.007000+00:00. |
| TwitchEmoteToast | 1.0.0 | Project maintained | — | Project maintained; no upstream update. |
| WaylaidCost | 1.0.5 | [WaylaidCost-1.0.6.zip](https://www.curseforge.com/wow/addons/waylaidcost/files/9916354) | 2026-11-29T18:26:00.057Z | Hold: newest compatible release is under seven full days old. No feedback-based approval or installation. First age-eligible: 2026-12-06T18:26:00.057000+00:00. |
| WorldPVP | F7 | [WorldPVP F7.zip](https://www.curseforge.com/wow/addons/worldpvp-weizpvp-classic/files/9690997) | 2026-11-18T20:46:29.43Z | Keep: current original package is the latest compatible release; no upgrade. |

## Bug reports and comments

**RestedXP 4.11.40:** read the [publisher release notes](https://github.com/RestedXP/RXPGuides/releases/tag/v4.11.40) and recent open/closed [maintainer issues](https://github.com/RestedXP/RXPGuides/issues). [Issue #451](https://github.com/RestedXP/RXPGuides/issues/451), opened November 26 and still open when checked, reports repeated `skipgossip` errors on this exact version in Forever's 57–59 Western/Eastern Plaguelands guide. The report describes a missing arrow-frame element and a proposed guard. The public comments endpoint returned no comments; absence of comments is not evidence of stability. **Decision: hold**, preserve the installed 4.11.36 and purchased guide files. No local hotfix or update was applied.

**Other candidates:** no age-ineligible release advanced to installation or stability approval. Feedback review is deferred until an actual age-eligible upgrade exists; this audit does not claim their comments were reviewed or their latest builds are stable. Already installed latest packages were not reinstalled. EasyMarks' official release archive is labelled 0.1.11 stable while its bundled TOC says 0.1.11-rc1; the installed files match that archive, so this is not a newer stable candidate.

**TradeSkillMaster AppHelper:** [the publisher's guidance](https://support.tradeskillmaster.com/en_US/addon/how-do-i-fix-an-error-about-appdatalua-being-empty) explains that the Desktop App manages this package and its price data; external reinstalls may replace it with an empty file. No independently verified compatible release/date/feedback feed was available in this audit. **Decision: preserve and hold**, not overwrite generated data.

## Local customization checks

Downloaded pristine copies of the installed versions to `CodexBackups/ReleaseAudit-2026-12-01` outside AddOns. Compared all files for 55 installed folders: 51 matched apart from text line endings; four had intentional patches. No original archive was installed over the customized packages. The SHA-256/file evidence and textual differences are committed under `docs/`.

Backed up DruidMinimal, HealKit, KeepOrSell and StatsTrimmer under `CodexBackups/ReleaseAudit-2026-12-01/BeforeRelease`; ForeverReminder has its own pre-change backup under `CodexBackups/ForeverReminder-Consumables-2026-12-01/Original`. No SavedVariables were reset. No Blizzard files were edited.

## Verification

- ForeverReminder: seven Lua files parse as Lua 5.1; 55 simulated stock/price/level/proximity/search checks pass.
- StatsTrimmer: equipment-color regressions checked against the installed code. Release metadata and local versions are recorded separately.
- Remaining release checks and exact counts are recorded in `VALIDATION.md`.
- Restart WoW fully for the new consumable module and refreshed TOCs. Merchant/fishing/consumable rendering requires live confirmation; source checks do not prove live appearance.

## Repeating the audit

Fetch fresh publisher metadata and feedback on the day of a future update. The saved first-eligible date is only an age threshold; it does not schedule an update or waive bug review. Follow [MAINTENANCE.md](MAINTENANCE.md) and add a new dated audit instead of rewriting this historical decision.
