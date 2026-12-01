# Category bags and vendor review

## Current vendor preferences — 1 December 2026

Cedric now uses **Alt+J while hovering an item** to toggle Scrap's junk mark. This marks an item ID, so all copies and future drops may sell on the next merchant visit. Scrap automatic selling/repair and Baganator junk icons are enabled; the twelve-stack safety limit is disabled. These live preferences are saved outside Git. Existing manual settings are preserved; DruidMinimal's fresh inventory defaults now also enable repair and remove that cap.

KeepOrSell was disabled in the live character inspected on December 1. For characters using it, the local integration now honors explicit Scrap junk marks before the non-grey review restriction. Protected items and explicit keep marks still win. Unmarked non-grey candidates still require individual review. This changes the earlier “all non-grey require review, even manual marks” rule below. The per-stack review safeguards remain unchanged.

## Original inventory setup — 29 November 2026

Installed stable Forever/interface 16001 releases:

| Addon | Version | CurseForge file |
| --- | --- | --- |
| Baganator | 870 | 9826681 |
| Syndicator | 293 | 9738018 |
| Scrap, Scrap_Config, Scrap_Merchant | 12.1.11 | 9811118 |
| KeepOrSell | v0.26.0 | 9850093 |

Baganator uses a new **Druid Minimal - Bags** profile with the ElvUI skin and category view for bags and bank. Saved equipment sets get their own groups. Profession materials, quest items, auction items, vendor review and junk are grouped automatically. The old bag profiles and inventory caches are preserved. ElvUI's bag module is disabled to prevent two bag windows. Existing Auctionator supplies prices; Syndicator's old TSM price source is switched to Auctionator.

## Review, rather than guess

- Ordinary grey junk is sold automatically at merchants, subject to the quest, profession and equipment-set protections. Scrap retains its buyback safety limit of 12 stacks per automatic batch.
- Non-grey items are **not automatically sold**, including items Scrap's own list might normally sell.
- Low auction value, absent quotes and stale quotes can put an item into **Vendor review**, with a reason. Items clearly worth auctioning stay in their auction group.
- The review window opens at merchants when there are suggestions. `/druidbags review` also opens a preview; selling is disabled away from merchants or during combat.
- The default list contains stacks of **five or fewer**, smallest first. **Show stacks larger than 5** includes the larger candidates.
- Every row shows stack quantity, total vendor value, total cached AH value or **Unknown**, and why the item was flagged. An asterisk marks an old AH quote.
- **Sell stack** sells only that row, after checking the vendor, item identity, quantity, gear/profession/keep protection and current price decision again. Changed or protected items are rejected. No bulk approval or automatic uncertain-item sale is performed.
- Close the window or press Escape to dismiss it for the current vendor visit. Nothing is sold by opening or closing it.

The stack size is a display filter, not a reason to call something worthless. Unknown prices are displayed explicitly. Cooked food, potions, spell reagents, tools, quest items and saved equipment sets are kept out by KeepOrSell's usefulness/protection rules. Green-or-better unknown gear is not suggested merely because its stack is small. Alt+right-click an item in the bags to mark it to keep.

## Profession protection

**Open each crafting profession window once after installation**, so its recipes can be cached. Until all crafting profession caches are ready, the review window holds its suggestions and trade goods are kept. Incomplete recipe data cannot replace a valid cache.

Protection includes learned grey recipes, learned recipes whose difficulty is unavailable, upcoming recipes, and the materials those recipes consume. Herbalism herbs, skinning leather and mining materials are protected for the corresponding gathering profession too. Pure gathering skills without recipes do not block the readiness check.

Low-value materials unrelated to your professions may be suggested for manual sale. Meat needed by your Cooking recipes stays protected even when the AH price is poor.

## Prices and settings

Refresh Auctionator at the AH for useful comparisons. Quotes older than one day are treated as uncertain. KeepOrSell's lowest AH premium setting is used (1.1 times vendor price); its fee/deposit logic can also flag a small return. These calculations create review suggestions for non-grey items, not sales.

`/kos` opens KeepOrSell's rules. Sharing prices with other players, destroy buttons and extra loot/reward coin overlays are disabled. Automatic old-gear/consumable selling and Scrap's sale-learning are disabled. Other existing addons, including DeleteCheapestItem and Auctionator, are unchanged; no new item-destruction action is enabled.

## Loading and undo

Restart WoW to discover the installed packages, then `/reload` once after setup has applied to finish replacing ElvUI bags. Open your crafting profession windows and refresh Auctionator prices. B opens the categorized bags.

- `/druidbags review`: suggestions and per-stack sale buttons.
- `/druidbags restore`: restore previous bag/settings choices and disable the added bag addons for this character; reload afterward.
- `/druidbags apply`: enable/reapply this inventory setup; reload if the packages are currently disabled.
- `/druidui restore`: also restores these inventory settings as part of the full UI restore.

Backups: `C:/Users/larsq/AppData/Local/Temp/Codex-Bags-Backup-20261129-125127`. Original release archives and pristine packages: `C:/Users/larsq/AppData/Local/Temp/Codex-Bags-20261129`. Configured DruidMinimal and patched KeepOrSell copies: `C:/Users/larsq/AppData/Local/Temp/Codex-Bags-20261129/configured`. Runtime configuration backup: `DruidMinimalDB.inventoryBackup`. Recipe and auction caches are preserved when settings are restored.

## Local changes and verification

Changed DruidMinimal's TOC, Setup.lua and README.md; added Inventory.lua, VendorReview.lua and this guide. KeepOrSell is GPL-licensed and has targeted local changes in its TOC, Rules/Professions.lua, Rules/Classify.lua, Integrations/Scrap.lua, Integrations/Baganator.lua and Integrations/Tooltip.lua, plus Integrations/DruidMinimal.lua. Baganator, Syndicator and Scrap source packages are unmodified. Blizzard files are unchanged.

The local KeepOrSell metadata marker protects the integration: if an addon updater replaces the patched package, automatic selling is paused until the protection is restored. Keep the archived configured copy if updating addons manually.

All 267 Lua files parse as Lua 5.1; 313 TOC/XML file references resolve, and all installed packages support interface 16001. Validation covers real price/classification/recipe functions with simulated game data, profession and equipment-set exclusions, short-stack ordering, larger-stack display, merchant/combat/price/identity/quantity rechecks, explicit one-stack selling (including the reagent bag), window creation and dismissal, profile preservation, updater protection and undo. Live appearance and merchant behavior still need confirmation in game after loading.

Primary sources: [Baganator](https://www.curseforge.com/wow/addons/baganator), [Syndicator](https://www.curseforge.com/wow/addons/syndicator), [KeepOrSell](https://www.curseforge.com/wow/addons/keeporsell), [Scrap](https://www.curseforge.com/wow/addons/scrap).
