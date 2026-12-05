# WoW Forever friends addon collection

**Project version: 1.3.1** · WoW Forever 1.60.1 / interface 16001

This repository combines upstream addons, six locally patched addons, and two custom addons. The project version describes the collection; each addon keeps its own version. Start with [patch notes](CHANGELOG.md), [what differs from the original addons](docs/ADDONS.md), and the [update audit](docs/UPDATE-AUDIT-2026-12-01.md).

## Installing and updating

1. Close WoW. Back up your current `Interface/AddOns` and `WTF` folders outside this repository.
2. Copy the desired addon directories into your own `_forever_/Interface/AddOns`. The addon folder must contain its TOC directly; avoid an extra `AddOns/AddOns` layer. Install dependencies too.
3. Keep your own `WTF` folder. This repository does not supply another player's account settings, bindings, auction scans or purchased guides.
4. Start WoW and select addons for your character. Fully restart after adding an addon or TOC-listed file. A `/reload` is sufficient for ordinary edits to already loaded Lua files.

**DruidMinimal is a personal preset, currently restricted to Cedric Twigory.** Copying it does not apply Cedric's UI to your character. The other addons can be used independently. Adapting the preset requires reviewing the character guards, mount/NPC macros, English spell names, bindings and font paths described in its [guide](DruidMinimal/README.md). Never copy another player's account folder to make it work.

The two custom addons are **DruidMinimal** (reversible UI/configuration helper) and **TwitchEmoteToast** (guild/party emote popups). The locally patched addons are **ForeverReminder**, **HealKit**, **KeepOrSell**, **LayerSwap**, **Leatrix Plus** and **StatsTrimmer**. Generic addon updaters can overwrite those patches; use the [maintenance procedure](docs/MAINTENANCE.md).

RestedXP is optional and **excluded from Git**, including its downloaded archive. Install it separately from your own authorized download. Existing local files are preserved. Removing files from the current tree does not remove copies from earlier Git commits; the old history also contains account settings removed on November 29. History cleanup is a separate operation and has not been performed.

## Useful controls

| Feature | Control |
| --- | --- |
| Flight-path countdown | Leatrix Plus, Show flight times; enabled once for Cedric after `/reload`. Existing timing data includes Hyjal. |
| Allied health bars | DruidMinimal enables friendly player/NPC health nameplates once after `/reload`, outside combat. |
| Emergency potion button flashes | DruidMinimal flashes carried, usable healing potions below 10% health and mana potions below 10% mana; place them on a visible action bar |
| Consumable reserve settings | `/fr` → Consumables; enabled by default for Druids, covers Balance and Restoration |
| Shopping list | Hover the Supplies reminder; left-click with AH open to search through Auctionator |
| Fishing pole, lures and skill panel | `/fm` (FishMate); choose its keybindings in WoW's settings |
| Mark an item to sell at the next merchant | Bind Scrap's toggle key; Cedric currently uses **Alt+J** while hovering the item |
| Emote popup preview/settings | `/emotetoast test`, `/emotetoast unlock`, `/emotetoast off` |
| Personal UI commands | `/druidui`, `/druidbags`; see the DruidMinimal guides before applying |

Live vendor preferences and Alt+J are account/character settings, not files that Git transfers. The preset's fresh inventory setup enables auto repair and junk sales. Ordinary non-grey suggestions still require review; explicit Scrap junk marks may sell unless KeepOrSell protects the item. Existing settings are preserved.

## Release records and licenses

Every future behavior change must update `VERSION`, `CHANGELOG.md` and the relevant addon description/inventory in the same change. The repository's `AGENTS.md`, maintenance guide and release-record check define the procedure. No periodic updater or automatic purchasing is installed.

The root MIT license covers this project's original work only. Third-party addons and libraries retain their own licenses and notices, including GPL and All Rights Reserved packages. Presence here does not grant new redistribution rights. DruidMinimal's existing `Media/Arial.ttf` was copied from Windows for personal use; it is not covered by this project's MIT license. Review upstream distribution permissions and that font before distributing a bundle beyond your own installation. RestedXP and personal data must stay outside new commits and release archives.
