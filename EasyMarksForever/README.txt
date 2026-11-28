EasyMarks Forever 0.1.11-rc1
By Hammerdance | Pre-launch audit: October 29, 2026
Target interface: 16001 (Forever 1.60.1). See LAUNCH-AUDIT.md.

INSTALL / UPDATE
Replace the EasyMarksForever folder in your Forever client's Interface/AddOns
folder. The layout must be Interface/AddOns/EasyMarksForever/EasyMarksForever.toc.
Keep Bindings.xml and Textures beside the Lua file. Reload outside combat.
Existing settings and keybindings are preserved. If loaded during combat,
setup waits until combat ends; /emf status explains the waiting state.

RAID TARGET MARKERS
Outside combat, double-left-click a mob model, nameplate or supported unit
frame. Click an icon to apply its marker, the center portrait to clear, or
right-click an icon/the wheel to cancel. Icons smoothly enlarge on hover.
When a readable mob ID is available, the wheel validates the original unit.
When that ID is restricted, model/nameplate/default target-frame input uses
the current-target wheel. Select the mob first if needed. Its center portrait
shows your selected target. The marker goes on CURRENT TARGET when you choose
an icon, including if you change targets while this wheel is open.
Slow clicks, cursor drags and unrelated UI are excluded. Target changes between
restricted clicks reset the pair. Normal marker permissions still apply.

COMBAT INPUT
Double-click the default protected target portrait/frame, or assign a binding
under Options > Keybindings > EasyMarks Forever:
- Toggle raid marker wheel (works in combat)
- Target mouseover and open wheel (works in combat)
- Toggle world marker wheel (works in combat)

For the mouseover binding, hover a model or nameplate, press the binding, then
select an icon. It uses the native target action before opening the wheel.
The combat wheel marks CURRENT TARGET at selection. No keys are assigned or
overwritten automatically. Use a spare keyboard key for the first test.
Plain model/nameplate DOUBLE-CLICK opening in combat is NOT implemented.
Ctrl+double-click world opening is also outside combat only. The bindings are
the combat opening paths. The earlier failed protected world overlay is absent.

WORLD / GROUND MARKERS
Outside combat, hold Ctrl and double-left-click the world, including empty
ground. You may keep Ctrl held while choosing an icon. Select a marker, then
click the ground with the native placement reticle. Cancel the reticle normally
if you change your mind. The earlier double-click's 3D location is not stored.
The center X clears ALL ground markers. Right-click the wheel to cancel.
World markers require a party/raid and appropriate permissions. If solo
placement fails, chat now explains that requirement. During combat, use the
world-wheel binding. If the client disables this system, the world feature
is unavailable while the unit-marker wheel remains available.

COMMANDS
/emf              Toggle current-target wheel at the cursor, outside combat
/emf world        Toggle ground-marker wheel outside combat
/emf hide         Close all wheels outside combat
/emf on           Enable outside combat
/emf off          Disable outside combat
/emf scale 1.2    Wheel scale: 0.6-1.8
/emf speed 0.35   Double-click interval: 0.15-0.8 seconds
/emf reset        Reset settings outside combat; preserves assigned bindings
/emf help         Show controls and commands
/emf status       Show version, client, bindings, marker-system/group state
/emf inputcheck   Optional hidden input-capability probes, outside combat
/easymarksforever is an alias for /emf.

LAUNCH CHECK
In the actual client, verify model/nameplate opening outside combat, dungeon
fallback, target-portrait combat opening, mouseover combat binding and world
placement while grouped. Then check your usual nameplate/UI addons too.
See LAUNCH-AUDIT.md for evidence, limitations and the short test sequence.
The available client source was audited; native launch-client behavior has
not been executed in this workspace. This package is a release candidate.

TECHNICAL / LICENSE
Original MIT implementation. See LICENSE.txt. Bindings.xml is automatically
loaded from the addon root and is intentionally omitted from the TOC list.
Dev/ contains external-runtime regression tests, not loaded by WoW.
No direct addon calls to SetRaidTarget, PlaceRaidMarker or ClearRaidMarker;
marking runs through native secure action buttons. The addon stores only
configuration in EasyMarksForeverDB and assigns no bindings automatically.
