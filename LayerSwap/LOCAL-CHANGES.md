# Project changes to LayerSwap

## 1.14.64-local.1 — 2026-12-02

Based on the original LayerSwap 1.14.64, CurseForge file [9892900](https://www.curseforge.com/wow/addons/layer/files/9892900). No upstream upgrade or downgrade was installed.

- Swap requests and guild requests can start while dead, a ghost, in combat or immediately after combat. The panel and mini bar use the same request state as the keybind and slash commands.
- Starting combat or dying no longer cancels a search, queued chat request or whisper burst, or declines an outstanding host invite. New invites are not rejected because of the requester's death/combat state.
- Removed the corresponding disabled-button messages. Hosting still uses its existing optional combat pause; other hosts control their own availability. Flight, group, instance, known-layer, request-rate and zone-limit checks remain.
- Uses the original request/invite protocol and WoW APIs. The game decides whether a group invite or layer transfer succeeds; this patch cannot force either or change server rules. No automatic resurrection or new invite acceptance behavior was added.

The upstream 1.14.44 [release notes](https://www.curseforge.com/wow/addons/layer/files/9737098) explicitly describe the dead/ghost block; 1.14.42 [notes](https://www.curseforge.com/wow/addons/layer/files/9730186) describe the combat/six-second block. Both were present in the installed 1.14.64 source.

Backups and the offline behavior harness are outside AddOns under `CodexBackups/LayerSwap-2026-12-02`. Lua syntax, request/UI/event/invite simulations and collection release records are checked. Actual ghost/combat layer transfers need live confirmation. Run `/reload` to load the Lua changes; a full restart refreshes TOC metadata. Upstream updates can overwrite this patch.
