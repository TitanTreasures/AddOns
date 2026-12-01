# Headset fishing

## Current setup — 1 December 2026

**BetterFishing has been replaced by [FishMate 1.12.7](https://www.curseforge.com/wow/addons/fishmate-one-key-fishing/files/9809537).** Its original source is unchanged. FishMate provides the visible skill, lure and pole controls requested for this setup. `/fm` opens its settings; its fishing panel and WoW keybindings provide the actions. Each cast/reel-in still requires player input, standing near suitable water and facing the bobber.

Cedric's saved FishMate settings enable the panel, preparation and automatic lure use, and disable automatic junk selling, emotes and social sharing. These are local settings outside Git, so a friend's fresh installation should review FishMate defaults. DruidMinimal 3.1.2 recognizes FishMate and no longer attempts to configure BetterFishing while FishMate is loaded. It does not automatically transfer the old Mouse 5 binding; choose a FishMate keybinding in WoW's settings. `/druidfish restore` remains available to undo the old binding/options from the saved backup.

The removed BetterFishing directory and the original FishMate archive are backed up outside AddOns under `CodexBackups/FishingSetup-2026-12-01`. The addon replacement happened before the collection's seven-day update rule was requested; the December 1 audit retains the installed version and does not install a further update. Fully restart after replacing an addon. FishMate's panel was observed live; the later legacy guard has syntax/simulated verification.

## Previous BetterFishing setup — historical

The following describes the earlier setup and its undo data, not the current fishing addon.

Installed [Better Fishing 66](https://www.curseforge.com/wow/addons/better-fishing/files/9278893), the official stable release supporting Forever 1.60.1 / interface 16001. The six original addon files are unmodified.

Restart WoW to discover the addon. For Cedric Twigory, DruidMinimal configures these options once:

- **Mouse 5** (side button): cast; click at the splash to reel in; click again to cast the next line. Its previous assignment was empty. Mouse 4 interaction and the existing scroll controls are preserved.
- Equip a fishing pole in your main hand, leave druid form, stand still and face the water. Better Fishing does not equip a pole for you.
- Enhanced fishing audio at 60% on the addon's slider: music, ambience and pet sounds are quieted; effects and background audio are enabled during each fishing cast. Normal audio settings return when the cast ends. The addon adjusts the shared effects channel, so nearby splashes can also be heard.
- Fishing catches are automatically looted. Double right-click casting is disabled so normal right clicks remain available. No extra panel or minimap icon is added.

WoW must receive your mouse clicks; keep it focused while watching your movie on another display or in a suitable overlay. Background sound alone does not send clicks to an unfocused game. The addon uses Blizzard's interact action so the cursor does not need to hover over the bobber; face its direction.

`/bf` opens the addon's options, including its volume slider. On the first login, the already-created settings panel can show its earlier defaults: `/reload` refreshes that panel after the one-time setup. Fishing itself uses the configured values immediately. Later option or binding edits are respected.

`/druidfish restore` restores the previous Mouse 5 assignment and the touched addon options. `/druidfish apply` explicitly reapplies the setup. Stop fishing first; reload afterward to refresh the options panel. `/druidui restore` also undoes this configuration. The installed Better Fishing addon remains available.

Changed files: DruidMinimal.toc, Setup.lua and README.md. Added Fishing.lua and this guide. Installed BetterFishing/{BetterFishing.toc, BetterFishing.lua, Settings.lua, Bindings.xml, CHANGELOG.md, fishingicon.blp}. No existing bag, healing, combat-bar or Blizzard files were modified.

Previous DruidMinimal files and existing saved settings/bindings were backed up outside AddOns in `C:/Users/larsq/AppData/Local/Temp/Codex-Fishing-20261129/before-install`. The original release ZIP and pristine extracted package are in `C:/Users/larsq/AppData/Local/Temp/Codex-Fishing-20261129`. Runtime option/binding backups are saved in `DruidMinimalDB.fishingBackup`; no WTF files were edited directly.

Lua syntax and package references are checked locally. Actual splash volume and bobber interaction need confirmation in game after the restart.
