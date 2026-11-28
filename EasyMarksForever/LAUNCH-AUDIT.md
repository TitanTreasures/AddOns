# EasyMarks Forever pre-launch audit

**Build:** 0.1.11-rc1  
**Audit date:** October 29, 2026  
**Result:** Offline checks pass. Release candidate; native launch-client verification remains open.

## Reviewed source

The latest saved package, 0.1.10-beta, matched the local source byte for byte
before editing. All runtime Lua, secure snippets, bindings, TOC, settings,
custom texture and package contents were reviewed.

The available Blizzard UI-source mirror's `forever` branch identifies itself
as **1.60.1 (70532)**, commit `ca8368f2f2380cbe696854f7f2646387c278a61b`.
The reviewed secure action types, modifier lookup, release activation and
wrapper post-handler contract remain present. Interface **16001** is retained
from the previously tested Forever client; no unverified future interface
number has been added.

Primary source references at the pinned commit:

- [SecureTemplates.lua](https://github.com/Gethe/wow-ui-source/blob/ca8368f2f2380cbe696854f7f2646387c278a61b/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.lua)
- [SecureHandlers.lua](https://github.com/Gethe/wow-ui-source/blob/ca8368f2f2380cbe696854f7f2646387c278a61b/Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua)
- [RaidMarkersDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ca8368f2f2380cbe696854f7f2646387c278a61b/Interface/AddOns/Blizzard_APIDocumentationGenerated/RaidMarkersDocumentation.lua)
- [UnitDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ca8368f2f2380cbe696854f7f2646387c278a61b/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)

## Changes made

- Protected setup waits for combat to end, then initializes once.
- Failed/restricted mouse queries, forbidden frames and parent-read errors
  fail safely. Readable unit fields can still be used when another field is secret.
- Unrelated overlays cannot turn stale mouseover into a double-click opening.
- Combat mouse events return before querying third-party frame data.
- Nameplate enumeration and diagnostic status flags handle errors/secrets.
- Non-finite/corrupt settings recover; existing valid settings/bindings remain.
- Solo world-marker failure explains the group requirement. A disabled native
  marker system disables the world-wheel opener without disabling unit marking.
- `/emf` requires a selected target and opens at the cursor. Configuration
  changes close wheels safely outside combat.
- Replaced dated beta instructions with current controls and limitations.

## Validation

| Scenario | Result |
| --- | --- |
| Full simulated functional suite | 161 passed |
| Actual pinned Blizzard Lua action dispatcher + mocked engine | 164 passed |
| Load/reload while combat is active | 165 passed |
| Corrupt/non-finite saved settings | 164 passed |
| Injected startup failure and recovery controls | 7 passed |
| Missing world-marker APIs | 17 passed |
| Disabled world-marker system | 17 passed |
| Blizzard Lua dispatcher + combat startup | 168 passed |
| XML, single binding header, versions, referenced files, texture and ZIP | Checked during packaging |

These are overlapping test scenarios, not a sum of independent test cases.
The source-dispatcher run executes Blizzard's Lua action-selection functions;
C APIs, frames, modifier lookup, secure snippets and input/security context
remain simulated. It does not execute WoW or prove native combat input/taint.

## Known behavior and limits

- Out of combat: double-click models/nameplates/unit frames; restricted mob IDs
  use the current-target fallback, whose portrait follows your selected target.
- In combat: default protected target portrait double-click and the explicit
  secure bindings are supported paths.
- **Plain model/nameplate double-click opening during combat is not implemented.**
  No failed protected world overlay was reintroduced.
- World-marker placement requires grouping and native permissions. The user
  previously confirmed placement works in 0.1.9 after joining a party.
- The 0.1.10 dungeon fallback has local regression coverage; no native dungeon
  confirmation was supplied before this audit.
- The final launch client may differ from the available source/build. This is
  not a claim that the launch client has been run here.

## Five-minute native smoke test

1. Replace the addon folder and log in. Run `/emf status`; confirm version,
   client interface and no startup error. Preserve your existing bindings.
2. Outside combat, double-click a mob's model, nameplate and target frame.
   Mark/clear it, right-click cancel, and verify hover enlargement.
3. In a dungeon, repeat outside combat with restricted identity. Confirm the
   displayed/current target receives the icon, including after a target switch.
4. In combat, test default target-portrait double-click and the mouseover binding
   over models/nameplates. Choose, clear and cancel a marker; check for taint/errors.
5. While grouped with marking permissions, open the world wheel with Ctrl+double
   click outside combat and the binding in combat. Test Star/Square/Skull,
   reticle placement, center clear-all and right-click cancellation.

Repeat key inputs with your usual UI/nameplate addons enabled. If a check
fails, retain the full error and `/emf status` output, with the exact action.

## Saved data and distribution

The only saved variable is `EasyMarksForeverDB` (configuration). Existing
bindings are retained; the addon assigns none automatically. The release ZIP
has a single EasyMarksForever addon folder. Its `Dev/` regression file is not
listed in the TOC and does not run inside the game. No Blizzard source or
external Python/executable dependency is shipped in the addon.
