External regression tests -- not loaded by WoW

Run from the directory containing the EasyMarksForever folder with Lua 5.4:
  lua5.4 EasyMarksForever/Dev/Verification.lua

Optional environment switches (each 1):
  EMF_START_IN_COMBAT, EMF_INVALID_SETTINGS, EMF_FORCE_INIT_FAILURE,
  EMF_NO_WORLD_API, EMF_WORLD_DISABLED.

For the actual Blizzard Lua-dispatcher variant, obtain SecureTemplates.lua
from the immutable commit recorded in LAUNCH-AUDIT.md, then set:
  EMF_NATIVE_ACTIONS=1
  EMF_FRAME_XML=/absolute/path/to/SecureTemplates.lua
and run the same test. The expected SHA-256 of that file is:
  b6e91f1d54f269a8bd66312b368e6fd7706028d366eee0167161ace9004cae23

EMF_ADDON_ROOT can override the addon directory (default EasyMarksForever).
Engine APIs, frame behavior, modifier lookup and secure input are mocked even
when Blizzard's Lua dispatcher is used. Run the native smoke test separately.
