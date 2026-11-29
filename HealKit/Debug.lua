local _, HK = ...
local L = HK.L
local issecret = HK.issecret

-- HealKit Debug (/kit debug): while you play normally it writes down what matters for a bug
-- report, checks HealKit's behaviour by itself (a checklist that ticks as you play) and takes a
-- screenshot at the key moments. Nothing to answer: the one thing left to you is "Mark a problem"
-- when something looks wrong. Off until you start it; it keeps recording across /reloads until
-- you stop it.
-- What it records on its own:
-- - every "Interface action failed" (ADDON_ACTION_BLOCKED / FORBIDDEN: which addon, which call)
-- - every Lua error and warning, from any addon (read from Blizzard's own error window, which gets
--   them even with error popups off)
-- - fights, group and zone changes, Edit Mode open and close
-- - Blizzard's group frames (shown, visible, hidden by HealKit's tag) whenever they change, and
--   whether any of them ever takes the mouse
-- - what else is drawn over HealKit's frames or Blizzard's spot (frames on top of the screen)
-- - the action bars (and minimap, micro menu): a picture before each fight, compared at the pull,
--   3 s in and at the end; any difference is written down with what the game itself was hiding
-- - Quick Buff in battlegrounds: casts counted, forgotten on a death, offered again after
-- - hover keys: a cast on a frame the cursor isn't on, a key still bound to a frame the cursor left,
--   and a key not bound to the frame the cursor is on
-- Screenshots go to the game's Screenshots folder (the log says which moment each one is).
-- Where it goes: HealKitDebugDB in HealKit's saved variables (WTF/.../SavedVariables/HealKit.lua),
-- written by the game on /reload or logout, and the Copy report box for Discord.
-- It only reads Blizzard's frames (secret-guarded) and hooks scripts; it never changes them.

local MAX_LINES, MAX_SESSIONS, KEEP_HOURS = 4000, 5, 8
local MAX_SHOTS, SHOT_GAP = 40, 12 -- screenshots per session, seconds between two
local db, session, on
local panel, copy, refreshPanel
local badge, updateBadge -- (the recording badge, defined with the windows)
local fightDirty, lastRoster, wasInGroup = false, 0, false

-- ---------------------------------------------------------------------------------------------
-- small helpers
local function str(v)
  if v == nil then return "nil" end
  if issecret(v) then return "secret" end
  if type(v) == "number" and v ~= math.floor(v) then return ("%.2f"):format(v) end
  return tostring(v)
end
-- obj:method(...) that never errors (the lookup too: a forbidden object errors on any access);
-- "error" if it failed, every return value otherwise
local function pack(...) return select("#", ...), { ... } end
local function call(obj, method, ...)
  if not obj then return nil end
  local args, nargs = { ... }, select("#", ...)
  local n, r = pack(pcall(function()
    local fn = obj[method]
    if not fn then return nil end
    return fn(obj, unpack(args, 1, nargs))
  end))
  if not r[1] then return "error" end
  return unpack(r, 2, n)
end
local function isTrue(v) return not issecret(v) and v == true end
local function plainString(v) return type(v) == "string" and not issecret(v) and v or nil end

local function where()
  local parts = {}
  if InCombatLockdown() then parts[#parts + 1] = "combat" end
  local inInst, kind = IsInInstance()
  if isTrue(inInst) and plainString(kind) then parts[#parts + 1] = kind end
  if isTrue(IsInRaid()) then parts[#parts + 1] = "raid " .. str(GetNumGroupMembers())
  elseif isTrue(IsInGroup()) then parts[#parts + 1] = "party " .. str(GetNumGroupMembers())
  else parts[#parts + 1] = "solo" end
  if EditModeManagerFrame and isTrue(call(EditModeManagerFrame, "IsShown")) then parts[#parts + 1] = "edit mode" end
  if _G.HealKitConfig and _G.HealKitConfig:IsShown() then parts[#parts + 1] = "setup window" end
  return table.concat(parts, ", ")
end
local function instanceKind()
  local _, kind = IsInInstance()
  return plainString(kind)
end

-- ERROR lines by message: the same error again adds to the count on its line instead of a new one,
-- so a burst of hundreds keeps what happened before it in the report. Only while that line is
-- recent (it stays in the report's last lines); an older one gets a fresh line.
local errorLines, errorsOf = {}, nil -- [msg] = { at (index in session.lines), first, text, count }; errorsOf: their lines table
local function log(tag, text)
  if not (on and session) then return end
  local lines = session.lines
  lines[#lines + 1] = date("%H:%M:%S") .. " " .. tag .. ": " .. text
  if #lines > MAX_LINES then
    table.remove(lines, 1)
    if errorsOf == lines then
      for _, e in pairs(errorLines) do e.at = e.at - 1 end
    end
  end
  if refreshPanel then refreshPanel() end
end
function HK:DebugLog(tag, fmt, ...)
  if not on then return end
  log(tag, select("#", ...) > 0 and fmt:format(...) or fmt)
end

-- ---------------------------------------------------------------------------------------------
-- screenshots: the game's own, into its Screenshots folder; the recorder's windows step aside
local shotsTaken, lastShot = 0, -100
local function takeShot(label, force)
  if not (on and session) or db.shots == false then return end
  local now = GetTime()
  if shotsTaken >= MAX_SHOTS or (not force and now - lastShot < SHOT_GAP) or now - lastShot < 1 then return end
  lastShot, shotsTaken = now, shotsTaken + 1
  session.counts.shots = session.counts.shots + 1
  local n = session.counts.shots
  local hidden = {}
  for _, f in pairs({ p = panel, c = copy, b = badge }) do -- (pairs: any of them may not exist yet)
    if f:IsShown() then f.forShot = true f:Hide() hidden[#hidden + 1] = f end
  end
  C_Timer.After(0, function()
    -- the game names the file after the moment it's taken (WoWScrnShot_MMDDYY_HHMMSS); the name
    -- goes in the log and the report so a player knows which files to attach
    local ext = ({ jpeg = "jpg", jpg = "jpg", png = "png", tga = "tga" })[(GetCVar("screenshotFormat") or "jpeg"):lower()] or "jpg"
    local file = ("WoWScrnShot_%s.%s"):format(date("%m%d%y_%H%M%S"), ext)
    session.shotFiles = session.shotFiles or {}
    table.insert(session.shotFiles, ("#%d %s (%s)"):format(n, file, label))
    log("SHOT", ("#%d %s, file %s"):format(n, label, file))
    Screenshot()
    C_Timer.After(0.6, function() for _, f in ipairs(hidden) do f:Show() f.forShot = nil end end)
  end)
end

-- ---------------------------------------------------------------------------------------------
-- Blizzard's group frames
local GROUP_FRAMES = { "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer" }
local function frameState(name)
  local f = _G[name]
  if not f then return "not built" end
  local tags = call(f, "GetRolesetNames")
  tags = type(tags) == "table" and table.concat(tags, "+") or str(tags)
  return ("shown %s, visible %s, hidden by tag %s, tags %s, alpha %s"):format(str(call(f, "IsShown")),
    str(call(f, "IsVisible")), str(call(f, "IsRolesetFiltered")), tags, str(call(f, "GetAlpha")))
end
local function visibleFrame(f) return f and isTrue(call(f, "IsVisible")) or false end
local function tagged(name)
  local f = _G[name]
  return f and isTrue(call(f, "IsRolesetFiltered")) or false
end
-- every piece of Blizzard's group frames that could draw something: the containers and each member
local function blizzardDrawn()
  local list = {}
  local function check(name, f)
    if visibleFrame(f) then list[#list + 1] = name end
  end
  for _, n in ipairs(GROUP_FRAMES) do check(n, _G[n]) end
  for i = 1, 5 do check("CompactPartyFrameMember" .. i, _G["CompactPartyFrameMember" .. i]) end
  local pf = _G.PartyFrame
  for i = 1, 4 do check("PartyFrame.MemberFrame" .. i, pf and pf["MemberFrame" .. i]) end
  for i = 1, 8 do check("CompactRaidGroup" .. i, _G["CompactRaidGroup" .. i]) end
  return list
end
-- HealKit wants Blizzard's frames hidden (Edit Mode aside): Show frames isn't Never and "Also
-- show Blizzard's group frames" is off
local function hideSetting()
  return HK.db and HK.db.showFrames ~= "never" and not HK.db.keepBlizzard
end
local function editing() return EditModeManagerFrame and isTrue(call(EditModeManagerFrame, "IsShown")) end

-- what else is drawn over HealKit's frames or over the spot where Blizzard's sit: every visible
-- frame on UIParent whose rectangle crosses those areas (screen-sized ones aside)
local function screenRect(f)
  local l, b, w, h = call(f, "GetRect")
  local s = call(f, "GetEffectiveScale")
  -- (each value on its own: a frame with no position gives nils, and ipairs stops at the first one)
  local function bad(v) return type(v) ~= "number" or issecret(v) end
  if bad(l) or bad(b) or bad(w) or bad(h) or bad(s) then return nil end
  return { l * s, b * s, (l + w) * s, (b + h) * s }
end
local function union(a, b)
  if not a then return b end
  if not b then return a end
  return { math.min(a[1], b[1]), math.min(a[2], b[2]), math.max(a[3], b[3]), math.max(a[4], b[4]) }
end
local function healKitArea()
  local area
  local function walk(f, depth)
    if depth > 3 or not visibleFrame(f) then return end
    if call(f, "GetAttribute", "unit") then area = union(area, screenRect(f)) return end
    for _, ch in ipairs({ call(f, "GetChildren") }) do walk(ch, depth + 1) end
  end
  if HK.anchor then walk(HK.anchor, 0) end
  return area
end
local function overlaps(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
local function scanNear(why)
  if not (on and session) then return end
  local areas = {}
  local hk = healKitArea()
  if hk then areas[#areas + 1] = { "HealKit's frames", hk } end
  for _, n in ipairs({ "PartyFrame", "CompactRaidFrameContainer" }) do
    local r = _G[n] and screenRect(_G[n])
    if r and r[3] > r[1] then areas[#areas + 1] = { "Blizzard's " .. n .. " spot", r } end
  end
  if #areas == 0 then return end
  local ui = screenRect(UIParent) or { 0, 0, 1e9, 1e9 }
  local maxW, maxH = (ui[3] - ui[1]) * 0.8, (ui[4] - ui[2]) * 0.8
  local found = {}
  for _, f in ipairs({ UIParent:GetChildren() }) do
    if visibleFrame(f) then
      local name = plainString(call(f, "GetDebugName")) or "?"
      if not name:find("^HealKit") then
        local r = screenRect(f)
        if r and r[3] - r[1] < maxW and r[4] - r[2] < maxH then
          for _, a in ipairs(areas) do
            if overlaps(r, a[2]) then
              found[#found + 1] = ("%s (over %s, alpha %s)"):format(name, a[1], str(call(f, "GetEffectiveAlpha")))
              break
            end
          end
        end
      end
    end
    if #found >= 15 then break end
  end
  log("near", why .. ": " .. (#found > 0 and table.concat(found, "; ") or "nothing else drawn there"))
end

-- ---------------------------------------------------------------------------------------------
-- the checklist: every step checks itself while you play
local STEPS = {
  { id = "hidden", short = L["Blizzard's frames hidden"], text = L["Blizzard's party and raid frames are hidden"] },
  { id = "keep", short = L["\"Also show\" option works"], text = L["\"Also show Blizzard's group frames\" brings them back and unticking hides them (try it once)"] },
  { id = "edit", short = L["Edit Mode shows and hides them"], text = L["Edit Mode: opening it brings Blizzard's frames back, closing hides them"] },
  { id = "party", short = L["Hidden in a party"], text = L["In a party, none of Blizzard's party frames is drawn"] },
  { id = "mouse", short = L["They never catch your mouse"], text = L["Blizzard's hidden frames never catch your mouse"] },
  { id = "fights", short = L["Three clean fights (action bars)"], text = L["Three fights with no blocked action and no action bar change"] },
  { id = "bg", short = L["Hidden in a battleground"], text = L["Battleground: none of Blizzard's raid frames is drawn"] },
  { id = "bgdeath", short = L["Quick Buff after a death (battleground)"], text = L["Battleground: a teammate who died and came back is offered their buffs again"] },
  { id = "bgrange", short = L["Group buff range (battleground)"], text = L["Battleground: a group buff counts only the players it reached"] },
  { id = "hover", short = L["Hover keys follow the cursor"], text = L["Hover keys cast only on the frame under the cursor"] },
}
local flags = {} -- steps in progress (not saved: a half-done step starts again after a reload)
local function setResult(id, r, why)
  if not session then return end
  local cur = session.results[id]
  if cur and cur.r == r then return end
  session.results[id] = { r = r, t = date("%H:%M") }
  log("CHECK", ("%s: %s%s"):format(id, r == "pass" and "PASS" or "FAIL", why and why ~= "" and (" (" .. why .. ")") or ""))
  if r == "fail" then takeShot("check failed: " .. id, true) end
end

local function evaluate()
  if not (on and session) or not HK.db then return end
  local ed = editing()
  if hideSetting() and not ed then
    local drawn = blizzardDrawn()
    local ok = #drawn == 0
    setResult("hidden", ok and "pass" or "fail", not ok and ("drawn: " .. table.concat(drawn, ", ")) or nil)
    if flags.keepShown and ok then setResult("keep", "pass") end
    if isTrue(IsInGroup()) and not isTrue(IsInRaid()) then
      local raidStyle = _G.CompactPartyFrame and isTrue(call(_G.CompactPartyFrame, "IsShown"))
      setResult("party", ok and "pass" or "fail", (raidStyle and "raid-style" or "standard") .. " party frames"
        .. (ok and "" or (", drawn: " .. table.concat(drawn, ", "))))
    end
    if instanceKind() == "pvp" and isTrue(IsInRaid()) then
      setResult("bg", ok and "pass" or "fail", not ok and ("drawn: " .. table.concat(drawn, ", ")) or nil)
    end
  elseif HK.db.keepBlizzard and HK.db.showFrames ~= "never" and not ed then
    -- "Also show" ticked: Blizzard's should be untagged
    if _G.PartyFrame and not tagged("PartyFrame") then
      if not flags.keepShown then log("check", "keep: Blizzard's frames back with \"Also show\" on") end
      flags.keepShown = true
    else
      setResult("keep", "fail", "still hidden with \"Also show\" on")
    end
  end
end

local lastFrames = {}
local function snapFrames(why)
  for _, n in ipairs(GROUP_FRAMES) do
    local s = frameState(n)
    if s ~= lastFrames[n] then
      lastFrames[n] = s
      log("frames", ("%s: %s (%s)"):format(n, s, why))
    end
  end
  evaluate()
end

-- ---------------------------------------------------------------------------------------------
-- action bars: a picture out of combat, compared during and after each fight
local BARS = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
  "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "MinimapCluster", "MicroMenuContainer" }
local function barState(f)
  local x, y = call(f, "GetCenter")
  local pos = "?"
  if type(x) == "number" and type(y) == "number" and not issecret(x) and not issecret(y) then
    pos = math.floor(x + 0.5) .. "," .. math.floor(y + 0.5)
  end
  return ("visible %s, hidden by tag %s, alpha %s, scale %s, at %s"):format(str(call(f, "IsVisible")),
    str(call(f, "IsRolesetFiltered")), str(call(f, "GetEffectiveAlpha")), str(call(f, "GetEffectiveScale")), pos)
end
local baseline = {}
local function takeBaseline()
  if InCombatLockdown() or editing() then return end
  for _, n in ipairs(BARS) do
    local f = _G[n]
    if f then baseline[n] = barState(f) end
  end
end
local function gameHides()
  if not (C_Roleset and C_Roleset.GetActiveBlockedRolesets) then return "?" end
  local ok, list = pcall(C_Roleset.GetActiveBlockedRolesets)
  if not ok or type(list) ~= "table" then return "?" end
  return #list > 0 and table.concat(list, "+") or "nothing"
end
local function checkBars(when)
  if not (on and session) then return end
  local changed = {}
  for _, n in ipairs(BARS) do
    local f = _G[n]
    if f and baseline[n] then
      local s = barState(f)
      if s ~= baseline[n] then changed[#changed + 1] = ("%s: %s -> %s"):format(n, baseline[n], s) end
    end
  end
  if #changed == 0 then return end
  session.counts.bars = session.counts.bars + 1
  fightDirty = true
  log("BARS", ("changed %s [%s], the game's mode hides: %s"):format(when, where(), gameHides()))
  for _, c in ipairs(changed) do log("BARS", "  " .. c) end
  takeShot("action bars changed " .. when, true)
end

-- ---------------------------------------------------------------------------------------------
-- watched several times a second while recording: the mouse over Blizzard's hidden frames, and
-- battleground teammates coming back to life
-- (the raid frames and their container, not CompactRaidFrameManager: the raid manager tab on the left
-- edge is never hidden and answers the mouse by design)
local BLIZZARD_NAMES = { "^PartyFrame", "^CompactPartyFrame", "^CompactRaidFrame%d", "^CompactRaidFrameContainer", "^CompactRaidGroup" }
local mouseCaught, groupTicks = false, 0
local function watchMouse()
  if not hideSetting() or editing() then return end
  for _, f in ipairs(GetMouseFoci and GetMouseFoci() or {}) do
    local n = plainString(call(f, "GetDebugName"))
    if n then
      for _, p in ipairs(BLIZZARD_NAMES) do
        if n:find(p) then
          if not mouseCaught then log("MOUSE", "Blizzard's " .. n .. " took the mouse while hidden [" .. where() .. "]") end
          mouseCaught = true
          setResult("mouse", "fail", n .. " took the mouse")
          return
        end
      end
    end
  end
  if mouseCaught or not isTrue(IsInGroup()) then return end
  for _, n in ipairs(GROUP_FRAMES) do
    local f = _G[n]
    if f and isTrue(call(f, "IsMouseOver")) then
      setResult("mouse", "pass", "the mouse went over Blizzard's " .. n .. " spot and nothing of theirs answered")
      return
    end
  end
  groupTicks = groupTicks + 1
  if groupTicks == 480 then setResult("mouse", "pass", "2 minutes in a group, never caught") end
end

local dead, back = {}, {} -- player id -> true; player id -> time they came back
local function unitOf(guid)
  local prefix, n = "party", 4
  if isTrue(IsInRaid()) then prefix, n = "raid", 40 end
  for i = 1, n do
    local u = prefix .. i
    local ok, g = pcall(UnitGUID, u)
    if ok and g and not issecret(g) and g == guid then return u end
  end
end
local function watchRevives()
  for g in pairs(dead) do
    local u = unitOf(g)
    if not u then dead[g] = nil
    elseif not isTrue(UnitIsDeadOrGhost(u)) then
      dead[g], back[g] = nil, GetTime()
      log("buff", u .. " came back to life")
    end
  end
  for g, since in pairs(back) do
    local u = unitOf(g)
    if not u then back[g] = nil
    elseif not InCombatLockdown() and HK.QuickBuffMissing and HK:QuickBuffMissing(u) > 0 then
      back[g] = nil
      log("buff", ("Quick Buff offers %s their buffs again"):format(u))
      setResult("bgdeath", "pass")
    elseif GetTime() - since > 90 then
      back[g] = nil
      if HK.QuickBuffRemembers and HK:QuickBuffRemembers(u) then
        setResult("bgdeath", "fail", "still counted as buffed after dying")
      else
        log("buff", ("couldn't check %s: out of range, in combat or buffed by someone else"):format(u))
      end
    end
  end
end
function HK:DebugGroupBuffLanded(counted, total)
  if not on then return end
  if counted < total then
    setResult("bgrange", "pass", ("%d of %d counted, the rest were out of range or dead"):format(counted, total))
  else
    log("buff", ("group buff reached all %d: nothing left out to check this time"):format(total))
  end
end

-- ---------------------------------------------------------------------------------------------
-- hover keys (Keys menu on the Healing tab: a key or the wheel that casts on the frame under the
-- cursor). Entering a frame binds them to it; leaving it, or the frame hiding, gives them back
-- (Bindings.lua). Two checks while recording:
-- - every hover cast: was the cursor really on that frame? If not, one HOVER line with the key,
--   the frame, what the cursor is on, and when that frame last saw the cursor come and go
-- - four times a second: is a hover key still bound to a frame the cursor isn't on? One STUCK line
--   when it starts (after half a second, so a normal move between frames never counts) and one
--   when it ends, with how long it lasted. And the other way round: the cursor on a frame, but a
--   hover key not bound to it (the key then does its normal job): one MISSING line, with what the
--   key does instead
local MOUSE_BUTTONS = { LeftButton = true, RightButton = true, MiddleButton = true, Button4 = true, Button5 = true }
local HOVER_CLEAN = 20 -- hover casts in a row, all on the frame under the cursor, for the checklist's pass
local stuckKeys, hoverKeys, missingKeys = {}, {}, {}
local function ago(t) return t and ("%.1f s ago"):format(GetTime() - t) or "not while recording" end
local function cellName(f) return plainString(call(f, "GetName")) or "?" end
local function whoOn(f)
  local u = f and f.unit
  local name = u and UnitName(u)
  return ("(%s, %s)"):format(str(u), plainString(name) or str(name))
end
local function cursorOn()
  local foci = GetMouseFoci and GetMouseFoci()
  local f = foci and foci[1]
  if f then
    -- (a frame with no name: what it is and where it hangs, so it can be told apart)
    local name = str(call(f, "GetDebugName"))
    if call(f, "GetName") then return name end
    local p = call(f, "GetParent")
    local w, h = call(f, "GetSize")
    return ("%s (a %s, parent %s, %s, %sx%s)"):format(name, str(call(f, "GetObjectType")), p and str(call(p, "GetDebugName")) or "none",
      str(call(f, "GetFrameStrata")), str(w), str(h))
  end
  if IsMouselooking and isTrue(IsMouselooking()) then return "nothing (turning the camera)" end
  return "nothing (the game world)"
end
-- the key a frame's virtual hover button stands for, nil for a real mouse click
local function hoverKeyOf(b, button)
  if MOUSE_BUTTONS[button] then return nil end
  for i = 1, tonumber(b:GetAttribute("hk-hovers")) or 0 do
    if b:GetAttribute("hk-button" .. i) == button then return b:GetAttribute("hk-key" .. i) end
  end
end
local function moved(t, m) if not t then return "" end return m and " (mouse moved)" or " (mouse still)" end
local function cellTrace(b)
  return ("frame shown %s, visible %s, cursor inside it %s; the cursor came in %s%s, left %s%s%s, frame hid %s; last enter bound %s keys, enemy %s"):format(
    str(call(b, "IsShown")), str(call(b, "IsVisible")), str(call(b, "IsMouseOver")),
    ago(b.hkDbgEnter), moved(b.hkDbgEnter, b.hkDbgEnterMoved), ago(b.hkDbgLeave), moved(b.hkDbgLeave, b.hkDbgLeaveMoved),
    b.hkDbgLeftTo and (" onto " .. b.hkDbgLeftTo) or "",
    ago(b.hkDbgHide), str(b:GetAttribute("hk-bound")), str(b:GetAttribute("hk-harm")))
    .. ("; now: can attack %s, can help %s"):format(str(b.unit and select(2, pcall(UnitCanAttack, "player", b.unit))),
      str(b.unit and select(2, pcall(UnitCanAssist, "player", b.unit))))
end
local function hoverClean()
  local r = session and session.results.hover
  if r and r.r == "fail" then return end
  session.counts.hoverRun = (session.counts.hoverRun or 0) + 1
  if session.counts.hoverRun >= HOVER_CLEAN then setResult("hover", "pass", HOVER_CLEAN .. " hover casts, all on the frame under the cursor") end
end

-- the hover catch-up in a fight (Bindings.lua): the game's mouseover going on or off a unit, and
-- which HealKit frame (if any) it then found under the cursor. Read only
local function watchHoverHeader()
  local h = HK.hoverHeader
  if not h or h.hkDbgHooked then return end
  h.hkDbgHooked = true
  h:HookScript("OnAttributeChanged", function(_, name, value)
    if not on then return end
    if name == "state-hkmo" then
      log("HOVERWATCH", ("mouseover %s, the cursor is on %s [%s]"):format(str(value), cursorOn(), where()))
    elseif name == "hk-recheck" then
      log("HOVERWATCH", value == "off" and "keys taken off the frame the cursor left"
        or value == "none" and "no HealKit frame under the cursor, none holding keys"
        or value == "kept" and "keys kept on the frame that had them"
        or ("keys put on frame %s"):format(str(value)))
    end
  end)
end

-- each real frame, once (FrameCells.lua): hooks that only read, and do nothing unless recording
function HK:DebugWatchCell(b)
  watchHoverHeader()
  if b.hkDbgHooked then return end
  b.hkDbgHooked = true
  -- (motion: the mouse itself moved. Without it, the game skips HealKit's secure enter or leave,
  -- the likely way a key stays or goes missing)
  b:HookScript("OnEnter", function(self, motion) if on then self.hkDbgEnter, self.hkDbgEnterMoved = GetTime(), motion and true or false end end)
  -- (and what the cursor went onto: one frame later, once the game has moved its mouse focus. A
  -- HealKit frame next door means the edge between two frames; anything else covered this one)
  b:HookScript("OnLeave", function(self, motion)
    if not on then return end
    self.hkDbgLeave, self.hkDbgLeaveMoved = GetTime(), motion and true or false
    C_Timer.After(0, function() self.hkDbgLeftTo = cursorOn() end)
  end)
  b:HookScript("OnHide", function(self) if on then self.hkDbgHide = GetTime() end end)
  b:HookScript("PreClick", function(self, button)
    if not (on and session) then return end
    local key = hoverKeyOf(self, button)
    if not key then return end
    session.counts.hover = (session.counts.hover or 0) + 1
    if isTrue(call(self, "IsMouseOver")) then hoverClean() return end
    session.counts.hoverOff = (session.counts.hoverOff or 0) + 1
    session.counts.hoverRun = 0
    log("HOVER", ("%s cast on %s %s, but the cursor is on %s; %s [%s]"):format(str(key), cellName(self), whoOn(self),
      cursorOn(), cellTrace(self), where()))
    setResult("hover", "fail", str(key) .. " cast on a frame the cursor wasn't on")
  end)
end

local function watchHoverKeys()
  if not session then return end
  -- the hover keys in use: every group frame gets the same list, the target frame its own side's
  wipe(hoverKeys)
  for _, b in ipairs({ HK.partyCells and HK.partyCells[1] or false, HK.targetCell or false }) do
    if b then
      for i = 1, tonumber(b:GetAttribute("hk-hovers")) or 0 do
        local k = b:GetAttribute("hk-key" .. i)
        if k then hoverKeys[k] = true end
      end
    end
  end
  local now = GetTime()
  for key in pairs(hoverKeys) do
    local action = plainString(GetBindingAction(key, true))
    local name = action and action:match("^CLICK (HealKit[^:]+):")
    local f = name and _G[name]
    if f and not f.hkDbgHooked then f = nil end -- (a group frame only: Quick Buff's key is a HealKit click too)
    local bad = f and not (isTrue(call(f, "IsVisible")) and isTrue(call(f, "IsMouseOver")))
    local s = stuckKeys[key]
    if bad then
      if not s or s.frame ~= name then
        stuckKeys[key] = { frame = name, since = now }
      elseif not s.logged and now - s.since >= 0.5 then
        s.logged = true
        session.counts.stuck = (session.counts.stuck or 0) + 1
        session.counts.hoverRun = 0
        log("STUCK", ("%s still casts on %s %s, but the cursor is on %s; %s [%s]"):format(key, name, whoOn(f),
          cursorOn(), cellTrace(f), where()))
        setResult("hover", "fail", key .. " stayed on a frame the cursor had left")
        takeShot("hover key stuck", true)
      end
    elseif s then
      if s.logged then
        log("STUCK", ("%s back to normal after %.1f s; the cursor is on %s [%s]"):format(key, now - s.since, cursorOn(), where()))
      end
      stuckKeys[key] = nil
    end
  end
  for key in pairs(stuckKeys) do
    if not hoverKeys[key] then stuckKeys[key] = nil end -- (a key taken out of the Keys menu)
  end
  -- the frame the cursor is on (the cursor's own frame or one of its parents), and each hover key
  -- for its side bound to it
  local foci = GetMouseFoci and GetMouseFoci()
  local cell = foci and foci[1]
  for _ = 1, 4 do
    if not cell or cell.hkDbgHooked then break end
    cell = call(cell, "GetParent")
    if cell == "error" then cell = nil end
  end
  local seen = {}
  if cell and cell.hkDbgHooked and isTrue(call(cell, "IsVisible")) then
    local cname = cellName(cell)
    local enemy = cell.unit and UnitCanAttack("player", cell.unit)
    for i = 1, tonumber(cell:GetAttribute("hk-hovers")) or 0 do
      local key, side = cell:GetAttribute("hk-key" .. i), cell:GetAttribute("hk-side" .. i)
      local forSide = (side ~= "help" and side ~= "harm") or (not issecret(enemy) and (side == "harm") == (enemy == true))
      if key and forSide then
        local action = plainString(GetBindingAction(key, true)) or "?"
        if not action:find("^CLICK " .. cname .. ":") then
          seen[key] = true
          local m = missingKeys[key]
          if not m or m.frame ~= cname then
            missingKeys[key] = { frame = cname, since = now }
          elseif not m.logged and now - m.since >= 0.5 then
            m.logged = true
            session.counts.missing = (session.counts.missing or 0) + 1
            session.counts.hoverRun = 0
            log("MISSING", ("the cursor is on %s %s, but %s does %s; %s [%s]"):format(cname, whoOn(cell), key,
              action == "" and "nothing" or action, cellTrace(cell), where()))
            setResult("hover", "fail", key .. " wasn't bound to the frame under the cursor")
            takeShot("hover key missing", true)
          end
        end
      end
    end
  end
  for key, m in pairs(missingKeys) do
    if not seen[key] then
      if m.logged then log("MISSING", ("%s back to normal after %.1f s [%s]"):format(key, now - m.since, where())) end
      missingKeys[key] = nil
    end
  end
end

-- ---------------------------------------------------------------------------------------------
-- lag (the game's "this addon is slowing your game" popup).
-- 1. The game's own addon profiler, the numbers that popup reads: a line whenever HealKit had a frame
--    over 50 ms (checked once a second), and a summary at the start, after each fight and at the stop.
-- 2. HealKit's own calls, timed while recording: any call of 16 ms or more (one frame at 60 fps) is
--    logged by name, so a hitch says which function to fix. Inner calls are marked; the innermost
--    slow one is the culprit. Helpers named in lowercase (issecret...) are hot and never timed.
local SLOW_MS, MAX_SLOW = 16, 300
local PM = Enum and Enum.AddOnProfilerMetric
local function metric(m)
  if not (m and C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric) then return nil end
  local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, "HealKit", m)
  return ok and type(v) == "number" and not issecret(v) and v or nil
end
local function perfLine()
  local avg = metric(PM and PM.SessionAverageTime)
  if not avg then return "the game's profiler doesn't answer" end
  return ("average %.3f ms a frame, worst frame %.0f ms, frames over 5 / 50 / 100 ms: %d / %d / %d"):format(avg,
    metric(PM.PeakTime) or 0, metric(PM.CountTimeOver5Ms) or 0, metric(PM.CountTimeOver50Ms) or 0, metric(PM.CountTimeOver100Ms) or 0)
end
local lastOver50
local function checkSpikes()
  local n = metric(PM and PM.CountTimeOver50Ms)
  if not n then return end
  if lastOver50 and n > lastOver50 then
    session.counts.lag = (session.counts.lag or 0) + (n - lastOver50)
    log("LAG", ("%d HealKit frame(s) over 50 ms just now [%s]; %s"):format(n - lastOver50, where(), perfLine()))
  end
  lastOver50 = n
end
local timed, depth -- name -> { fn, wrapper } while recording; how deep in HealKit calls we are
local function timeCalls(start)
  if start then
    if timed or HK.perfRun then return end -- (/kit perf times everything itself)
    timed, depth = {}, 0
    local clock = debugprofilestop
    for name, fn in pairs(HK) do
      if type(fn) == "function" and name:find("^%u") and not name:find("^Debug") and name ~= "Print" and name ~= "StartPerf" then
        local function finish(t0, ...)
          depth = depth - 1
          local ms = clock() - t0
          if ms >= SLOW_MS and session and (session.counts.slow or 0) < MAX_SLOW then
            session.counts.slow = (session.counts.slow or 0) + 1
            log("SLOW", ("HK:%s took %.0f ms%s [%s]"):format(name, ms, depth > 0 and " (inside another HealKit call)" or "", where()))
          end
          return ...
        end
        local function wrapper(...)
          depth = depth + 1
          return finish(clock(), fn(...))
        end
        timed[name] = { fn = fn, wrapper = wrapper }
        HK[name] = wrapper
      end
    end
  elseif timed then
    -- (only what is still ours: something hooked on top since keeps working as it is)
    for name, t in pairs(timed) do if HK[name] == t.wrapper then HK[name] = t.fn end end
    timed, depth = nil, 0
  end
end

local ticker, ticks = nil, 0
-- Quick Buff's bar: where it's set to show, the spot saved for it (its own spot, Buffs tab), and
-- where it really is, in screen units from the bottom left. Once a second while recording: a move
-- of more than 2 units logs one line, whatever moved it (a group change, a look switching, a drag,
-- another addon)
local lastBuffSpot
local function buffSpotText()
  local b = _G.HealKitBuffButton
  if not b then return "not built yet" end
  local place = HK.BuffPlace and HK:BuffPlace() or "?"
  local p = HK.db and HK.db.buffPoint
  local saved = p and ("%s %s %d,%d"):format(str(p[1]), str(p[2]), math.floor((tonumber(p[3]) or 0) + 0.5), math.floor((tonumber(p[4]) or 0) + 0.5)) or "none"
  local l, t = call(b, "GetLeft"), call(b, "GetTop")
  local at = "nowhere"
  if type(l) == "number" and type(t) == "number" then
    local es = call(b, "GetEffectiveScale")
    local r = (type(es) == "number" and es or 1) / UIParent:GetEffectiveScale()
    at = ("%d,%d"):format(math.floor(l * r + 0.5), math.floor(t * r + 0.5))
  end
  local _, rel = call(b, "GetPoint", 1)
  local from = rel and (plainString(call(rel, "GetName")) or "a frame with no name") or "nothing"
  return ("%s; saved spot %s; now at %s (shown %s, hangs from %s)"):format(place == "own" and "its own spot" or "with your frames",
    saved, at, str(call(b, "IsShown")), from)
end
local function buffSpotXY()
  local b = _G.HealKitBuffButton
  local l, t = b and call(b, "GetLeft"), b and call(b, "GetTop")
  if type(l) ~= "number" or type(t) ~= "number" then return nil end
  local es = call(b, "GetEffectiveScale")
    local r = (type(es) == "number" and es or 1) / UIParent:GetEffectiveScale()
  return l * r, t * r
end
local function watchBuffSpot()
  local x, y = buffSpotXY()
  if not x then return end
  local last = lastBuffSpot
  lastBuffSpot = { x, y }
  if last and (math.abs(x - last[1]) > 2 or math.abs(y - last[2]) > 2) then
    log("QUICKBUFF", ("moved from %d,%d: %s [%s]"):format(math.floor(last[1] + 0.5), math.floor(last[2] + 0.5), buffSpotText(), where()))
  end
end

local function tick()
  ticks = ticks + 1
  watchMouse()
  watchHoverKeys()
  if ticks % 4 == 0 and instanceKind() == "pvp" then watchRevives() end
  if ticks % 4 == 0 then
    watchBuffSpot()
    checkSpikes()
    depth = 0 -- (a call that errored never finished: start the count clean)
  end
end

-- ---------------------------------------------------------------------------------------------
-- events (registered only while recording)
local ev = CreateFrame("Frame")
local EVENTS = { "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "MACRO_ACTION_BLOCKED", "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
  "UI_ERROR_MESSAGE", "UNIT_SPELLCAST_SENT" }
-- the last spell you started casting, for the game's red error line that may follow it
local lastSent
-- the level of the player on the HealKit frame under the cursor, if there is one
local function hoveredLevel()
  local foci = GetMouseFoci and GetMouseFoci()
  local f = foci and foci[1]
  for _ = 1, 4 do
    if not f then return nil end
    if f.hkAttr and f.unit then return HK:UnitLevelOrNil(f.unit) end
    f = call(f, "GetParent")
    if f == "error" then return nil end
  end
  return nil
end
ev:SetScript("OnEvent", function(_, e, a, b, c, d)
  if e == "UNIT_SPELLCAST_SENT" then
    if a == "player" and not issecret(d) then lastSent = { id = d, at = GetTime() } end
    return
  elseif e == "UI_ERROR_MESSAGE" then
    local msg = plainString(b)
    if not msg then return end
    local spell = ""
    -- (the name only: the cast event can report a spell's first rank whatever rank was cast)
    if lastSent and GetTime() - lastSent.at < 1 then
      local info = C_Spell.GetSpellInfo(lastSent.id)
      spell = " after " .. (info and str(info.name) or "?")
    end
    local lvl = hoveredLevel()
    log("game", ('"%s"%s%s, you level %s [%s]'):format(msg, spell, lvl and (", on a level " .. lvl .. " player") or "",
      str(UnitLevel("player")), where()))
    return
  elseif e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN" or e == "MACRO_ACTION_BLOCKED" then
    -- (the recorder's own screenshot, if this client ever restricts it, isn't HealKit's bug)
    if plainString(b) and b:find("Screenshot") then log("note", "the game refused a recorder screenshot") return end
    -- (a /run typed in chat: the game names it "ForceTaint_Strong"; not an addon's bug)
    if plainString(a) and a:find("ForceTaint") then
      log("note", ("a /run you typed was %s: %s"):format(e == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked", str(b)))
      return
    end
    session.counts.blocked = session.counts.blocked + 1
    fightDirty = true
    log("BLOCKED", ("%s %s: %s [%s]"):format(e == "ADDON_ACTION_FORBIDDEN" and "forbidden for" or "blocked for",
      str(a), str(b), where()))
    takeShot("blocked action", true)
  elseif e == "PLAYER_REGEN_DISABLED" then
    fightDirty = false
    session.counts.fights = session.counts.fights + 1
    local n = session.counts.fights
    log("combat", ("fight #%d starts [%s]"):format(n, where()))
    C_Timer.After(0.5, function() checkBars("at the pull") snapFrames("at the pull") end)
    if n <= 3 then C_Timer.After(1, function() scanNear("pull #" .. n) takeShot("pull #" .. n) end) end
    C_Timer.After(3, function() if InCombatLockdown() then checkBars("3 s into the fight") end end)
  elseif e == "PLAYER_REGEN_ENABLED" then
    checkBars("at the end of the fight")
    if fightDirty then
      setResult("fights", "fail", "see the BLOCKED / BARS lines")
    else
      session.counts.clean = session.counts.clean + 1
      local r = session.results.fights
      if session.counts.clean >= 3 and not (r and r.r == "fail") then setResult("fights", "pass") end
    end
    log("combat", ("fight ends (%d clean so far)"):format(session.counts.clean))
    log("perf", perfLine())
    C_Timer.After(0.5, function() snapFrames("after the fight") end)
    C_Timer.After(1, takeBaseline)
  elseif e == "GROUP_ROSTER_UPDATE" then
    local inGroup = isTrue(IsInGroup())
    if inGroup and not wasInGroup then
      groupTicks = 0
      C_Timer.After(2, function() snapFrames("joined a group") scanNear("joined a group") takeShot("joined a group", true) end)
    end
    wasInGroup = inGroup
    if GetTime() - lastRoster < 1 then return end -- (raids fire this a lot)
    lastRoster = GetTime()
    log("group", where())
    C_Timer.After(0.5, function() snapFrames("group change") end)
    C_Timer.After(1, function() if on then log("quickbuff", buffSpotText() .. " (after the group change)") end end)
  elseif e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
    log("world", (GetRealZoneText and str(GetRealZoneText()) or "") .. " [" .. where() .. "]")
    C_Timer.After(2, function() takeBaseline() snapFrames("entering the zone") end)
    local kind = instanceKind()
    if e == "PLAYER_ENTERING_WORLD" and kind and kind ~= "none" then
      C_Timer.After(6, function() scanNear("entered a " .. kind) takeShot("entered a " .. kind, true) end)
    end
  end
end)

-- Lua errors and warnings from any addon: Blizzard's error window receives every one, popups on
-- or off (a hook only reads them)
local errorsHooked
local function hookErrors()
  local f = _G.ScriptErrorsFrame
  if errorsHooked or not (f and f.DisplayMessageInternal) then return end
  errorsHooked = true
  hooksecurefunc(f, "DisplayMessageInternal", function(_, msg, kind, stack)
    if not (on and session) then return end
    msg = plainString(msg) or str(msg)
    local trace = plainString(stack)
    if msg:find("ForceTaint") then log("note", "a /run you typed errored: " .. msg:sub(1, 200)) return end
    local at = trace and trace:match("^%s*([^\n]+)")
    if kind == 1 then
      log("warning", msg:sub(1, 300))
    else
      session.counts.errors = session.counts.errors + 1
      local lines = session.lines
      if errorsOf ~= lines then wipe(errorLines) errorsOf = lines end -- (a new recording)
      local e = errorLines[msg]
      if e and #lines - e.at < 50 and lines[e.at] == e.text then
        -- (the same error again: its line counts it, with the time of the latest)
        e.count = e.count + 1
        e.text = e.first .. (" (x%d, last at %s)"):format(e.count, date("%H:%M:%S"))
        lines[e.at] = e.text
        if refreshPanel then refreshPanel() end
        return
      end
      log("ERROR", msg:sub(1, 400) .. (at and (" @ " .. at:sub(1, 200)) or " (the game gave no location)") .. " [" .. where() .. "]")
      errorLines[msg] = { at = #lines, first = lines[#lines], text = lines[#lines], count = 1 }
      takeShot("Lua error")
    end
  end)
end

-- ---------------------------------------------------------------------------------------------
-- start, stop, mark
local function header()
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HealKit", "Version") or "?"
  local gv, build = GetBuildInfo()
  log("start", ("HealKit %s, game %s (%s), %s"):format(str(version), str(gv), str(build), GetLocale()))
end

local function newCounts() return { blocked = 0, errors = 0, marks = 0, bars = 0, fights = 0, clean = 0, shots = 0,
  hover = 0, hoverOff = 0, hoverRun = 0, stuck = 0, missing = 0 } end

function HK:DebugStart(atLogin)
  if not db then return end
  db.on, on = true, true
  local last = db.sessions[#db.sessions]
  if last and not last.stopped and time() - (last.started or 0) < KEEP_HOURS * 3600 then
    session = last
    for k, v in pairs(newCounts()) do session.counts[k] = session.counts[k] or v end
    log("start", "--- recording again after a reload ---")
  else
    session = { started = time(), lines = {}, results = {}, counts = newCounts() }
    db.sessions[#db.sessions + 1] = session
    while #db.sessions > MAX_SESSIONS do table.remove(db.sessions, 1) end
    header()
  end
  for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
  hookErrors()
  wipe(lastFrames)
  wipe(stuckKeys)
  wipe(missingKeys)
  lastBuffSpot = nil
  wasInGroup = isTrue(IsInGroup())
  -- (after a reload the game and HealKit are still settling: look a moment later, not before
  -- HealKit has hidden Blizzard's frames, which would read as a failed check)
  C_Timer.After(atLogin and 3 or 0, function()
    if not on then return end
    takeBaseline()
    snapFrames("recording starts")
  end)
  if not ticker then ticker = C_Timer.NewTicker(0.25, tick) end
  lastOver50 = nil
  checkSpikes()
  log("perf", perfLine() .. " (since the game started)")
  timeCalls(true)
  if refreshPanel then refreshPanel() end
  updateBadge()
  if atLogin then
    self:Print(L["Debug is still recording. When you're done: /kit debug, Copy report, then Stop recording."])
  end
end

-- whether HealKit Debug is recording (the Help page shows it)
function HK:DebugRecording() return on and true or false end

function HK:DebugStop()
  if not on then return end
  log("perf", perfLine())
  timeCalls(false)
  log("stop", "recording stopped")
  if session then session.stopped = true end
  db.on, on = nil, false
  ev:UnregisterAllEvents()
  if ticker then ticker:Cancel() ticker = nil end
  if refreshPanel then refreshPanel() end
  updateBadge()
end

function HK:DebugMark(note)
  if not db then return end
  if not on then self:DebugStart() end
  session.counts.marks = session.counts.marks + 1
  local n = session.counts.marks
  log("MARK", ("#%d %s [%s]"):format(n, (note and note ~= "") and note or "(no note)", where()))
  takeShot("mark #" .. n, true)
  for _, name in ipairs(GROUP_FRAMES) do
    log("MARK", "  " .. name .. ": " .. frameState(name))
    if _G[name] and isTrue(call(_G[name], "IsMouseOver")) then log("MARK", "  the mouse is over Blizzard's " .. name .. " spot") end
  end
  for _, f in ipairs(GetMouseFoci and GetMouseFoci() or {}) do
    log("MARK", ("  under the mouse: %s, visible %s"):format(str(call(f, "GetDebugName")), str(call(f, "IsVisible"))))
  end
  scanNear("mark #" .. n)
  for _, name in ipairs(BARS) do
    if _G[name] then log("MARK", "  " .. name .. ": " .. barState(_G[name])) end
  end
  log("MARK", "  the game's mode hides: " .. gameHides())
  self:Print(L["Debug: screenshot #%d saved with your frames' state. Keep playing!"]:format(n))
end

-- ---------------------------------------------------------------------------------------------
-- the report (what the Copy report box shows)
local function addonsOn()
  local list = {}
  if C_AddOns and C_AddOns.GetNumAddOns then
    for i = 1, C_AddOns.GetNumAddOns() do
      local name = C_AddOns.GetAddOnInfo(i)
      if name and name ~= "HealKit" and not name:find("^Blizzard_") and C_AddOns.IsAddOnLoaded(name) then
        list[#list + 1] = name
      end
    end
  end
  return #list > 0 and table.concat(list, ", ") or "none"
end

local function reportText(maxLines)
  local out = {}
  local function add(s) out[#out + 1] = s end
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HealKit", "Version") or "?"
  local gv, build = GetBuildInfo()
  add(("HealKit Debug report: HealKit %s, game %s (%s), %s, %s"):format(str(version), str(gv), str(build), GetLocale(),
    date("%Y-%m-%d %H:%M")))
  local d = HK.db or {}
  add(("Settings: Show frames %s, also show Blizzard's group frames %s, a layout per group size %s, Quick Buff %s"):format(
    str(d.showFrames), d.keepBlizzard and "on" or "off", d.perGroup and "on" or "off", d.buffHelper and "on" or "off"))
  add("Raid-style party frames in use: " .. (_G.CompactPartyFrame and str(call(_G.CompactPartyFrame, "IsShown")) or "no (never built)"))
  add("Quick Buff: " .. buffSpotText())
  -- the game's Self Cast (Options > Combat): Auto / Auto and Key Press / Key Press / None
  local scKey = GetModifiedClick and GetModifiedClick("SELFCAST")
  local scAuto = GetCVar and GetCVar("autoSelfCast") == "1"
  local hasKey = scKey and scKey ~= "NONE"
  add(("Game's Self Cast: %s%s"):format(scAuto and (hasKey and "Auto and Key Press" or "Auto") or (hasKey and "Key Press" or "None"),
    hasKey and (" (key " .. str(scKey) .. ")") or ""))
  -- the player and the game settings that change how frames sit
  local _, cls = UnitClass("player")
  local sw, sh = GetPhysicalScreenSize()
  add(("Character: %s level %s. Screen %sx%s, UI scale %s (Use UI Scale %s), HealKit's scale %s%%"):format(str(cls),
    str(UnitLevel("player")), str(sw), str(sh), str(UIParent:GetEffectiveScale()), str(GetCVar("useUiScale")),
    str(d.frameScale)))
  -- every HealKit setting (the simple ones; per group size layouts list theirs too)
  local function flat(t)
    local keys = {}
    for k, v in pairs(t) do
      if type(v) ~= "table" and type(k) == "string" and not k:find("^hint") then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. str(t[k]) end
    return table.concat(parts, " ")
  end
  add("HealKit settings: " .. flat(d))
  if d.perGroup and type(d.layouts) == "table" then
    for name, l in pairs(d.layouts) do
      if type(l) == "table" then add(("  %s layout%s: %s"):format(name, d.activeLayout == name and " (in use)" or "", flat(l))) end
    end
  end
  local cd = HK.cdb or {}
  local binds = 0
  for _ in pairs(type(cd.binds) == "table" and cd.binds or {}) do binds = binds + 1 end
  add(("This character: %d clicks set, suggestions %s"):format(binds, cd.noSuggestions and "off" or "on"))
  add("Other addons on: " .. addonsOn())
  add("Now: " .. where())
  if session then
    local c = session.counts
    add(("Since %s: %d fights (%d clean), %d blocked actions, %d Lua errors, %d action bar changes, %d marks, %d screenshots"):format(
      date("%H:%M", session.started), c.fights, c.clean, c.blocked, c.errors, c.bars, c.marks, c.shots))
    add(("Hover keys: %d casts, %d on a frame the cursor wasn't on, %d times a key stayed on a frame the cursor had left, %d times a key wasn't on the frame under the cursor"):format(
      c.hover or 0, c.hoverOff or 0, c.stuck or 0, c.missing or 0))
    add("Checklist:")
    for _, s in ipairs(STEPS) do
      local r = session.results[s.id]
      add(("  %s  %s"):format(r and (r.r == "pass" and "OK  " or "FAIL") or "--  ", s.text))
    end
    if session.shotFiles and #session.shotFiles > 0 then
      add("Screenshots to attach, from " .. HK:ScreenshotFolder() .. ":")
      for _, f in ipairs(session.shotFiles) do add("  " .. f) end
    end
    local lines = session.lines
    local from = math.max(1, #lines - (maxLines or 300) + 1)
    add(("Log (last %d of %d lines):"):format(#lines - from + 1, #lines))
    for i = from, #lines do add(lines[i]) end
  else
    add("Not recording yet: type /kit debug and press Start recording.")
  end
  return table.concat(out, "\n")
end

-- ---------------------------------------------------------------------------------------------
-- the windows
-- the same Blizzard window as HealKit's setup window: copper frame, the HealKit portrait, the title
local function window(name, w, h, titleText)
  local f = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
  f:SetSize(w, h)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  -- (a plain Hide: Blizzard's own close path goes through its panel manager, refused in combat)
  f.onCloseCallback = function() f:Hide() return false end
  if f.SetTitle then f:SetTitle(titleText) end
  if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\AddOns\\HealKit\\Media\\LogoPortrait") end
  if f.SetPortraitTextureSizeAndOffset then f:SetPortraitTextureSizeAndOffset(62, -6, 9) end
  if f.Inset then
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", 4, -60)
    f.Inset:SetPoint("BOTTOMRIGHT", -6, 4)
  end
  tinsert(UISpecialFrames, name)
  return f
end

-- where the game keeps its screenshots (the usual install spot; the folder names are the same everywhere)
function HK:ScreenshotFolder()
  if IsMacClient and IsMacClient() then return "Applications > World of Warcraft > _forever_ > Screenshots" end
  return "World of Warcraft > _forever_ > Screenshots  (" .. L["usually"] .. " C:\\Program Files (x86)\\World of Warcraft\\_forever_\\Screenshots)"
end

local function showCopy()
  if not copy then
    copy = window("HealKitDebugReport", 620, 460, L["HealKit Debug report"])
    copy:SetPoint("CENTER")
    local hint = copy:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 70, -28)
    hint:SetPoint("TOPRIGHT", -14, -28)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["1. Press Ctrl+C (Cmd+C on a Mac), then start a new post in the Bugs forum on our Discord (healkit.gg/discord) and paste it."] .. "\n"
      .. L["2. Drag the screenshots listed at the end into the post. They don't upload by themselves. They're in:"] .. "\n|cffffffff" .. HK:ScreenshotFolder() .. "|r")
    local sf = CreateFrame("ScrollFrame", nil, copy, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -72)
    sf:SetPoint("BOTTOMRIGHT", -32, 12)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(0)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetSize(570, 380)
    eb:SetScript("OnEscapePressed", function() copy:Hide() end)
    -- (read only: typing puts the report back, still selected)
    eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(copy.text or "") self:HighlightText() end end)
    sf:SetScrollChild(eb)
    copy.edit = eb
  end
  copy.text = reportText(300)
  copy.edit:SetText(copy.text)
  copy:Show()
  copy.edit:SetFocus()
  copy.edit:HighlightText()
end
function HK:DebugReport() showCopy() end

local function button(parent, text, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- a dark inset plate (Blizzard's own), or a plain dark box where the template is missing
local function plate(parent)
  local ok, f = pcall(CreateFrame, "Frame", nil, parent, "InsetFrameTemplate3")
  if ok and f then return f end
  f = CreateFrame("Frame", nil, parent)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.45)
  return f
end

local function buildPanel()
  panel = window("HealKitDebug", 380, 420, L["HealKit Debug"])
  panel:SetPoint("RIGHT", -60, 0)

  -- under the title: recording or not, with the game's red recording dot
  local dot = panel:CreateTexture(nil, "OVERLAY")
  dot:SetTexture("Interface\\COMMON\\Indicator-Red")
  dot:SetSize(14, 14)
  dot:SetPoint("TOPLEFT", 68, -31)
  local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  status:SetPoint("TOPLEFT", 70, -31)
  status:SetPoint("RIGHT", -14, 0)
  status:SetJustifyH("LEFT")
  status:SetWordWrap(false)
  local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", 70, -46)
  sub:SetPoint("RIGHT", -14, 0)
  sub:SetJustifyH("LEFT")
  sub:SetWordWrap(false)

  -- the two big buttons: record, and a screenshot of this moment (with what the game says about it)
  local startB = button(panel, "", 170, function() if on then HK:DebugStop() else HK:DebugStart() end end)
  startB:SetHeight(30)
  startB:SetPoint("TOPLEFT", 14, -72)
  local shotB = button(panel, L["Take a screenshot"], 170, function() HK:DebugMark(L["screenshot"]) end)
  shotB:SetHeight(30)
  shotB:SetPoint("TOPRIGHT", -16, -72)
  shotB:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Take a screenshot"], 1, 1, 1)
    GameTooltip:AddLine(L["Saves a screenshot and what the game says about your frames right now. Use it whenever something looks wrong."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  shotB:SetScript("OnLeave", GameTooltip_Hide)

  -- three counters, each on its own dark plate
  local counters = {}
  local LABELS = { L["fights"], L["screenshots"], L["problems"] }
  for i, label in ipairs(LABELS) do
    local c = plate(panel)
    c:SetSize(108, 46)
    c:SetPoint("TOPLEFT", 14 + (i - 1) * 118, -114)
    c.value = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    c.value:SetPoint("TOP", 0, -7)
    c.label = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    c.label:SetPoint("TOP", c.value, "BOTTOM", 0, -2)
    c.label:SetText(label)
    counters[i] = c
  end

  local shots = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  shots:SetSize(24, 24)
  shots:SetPoint("TOPLEFT", 12, -168)
  shots:SetScript("OnClick", function(self) db.shots = self:GetChecked() and true or false end)
  shots:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Automatic screenshots"], 1, 1, 1)
    GameTooltip:AddLine(L["Also takes one when you join a group, on your first pulls and whenever something fails."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  shots:SetScript("OnLeave", GameTooltip_Hide)
  local shotsText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  shotsText:SetPoint("LEFT", shots, "RIGHT", 2, 1)
  shotsText:SetText(L["Automatic screenshots"])
  -- (they stay on the player's computer: say where, so they can be dragged into the post)
  local where = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  where:SetPoint("TOPLEFT", shots, "BOTTOMLEFT", 4, -2)
  where:SetPoint("RIGHT", -16, 0)
  where:SetJustifyH("LEFT")
  where:SetText(L["Screenshots aren't in the copied report. Drag them into your post from:"] .. " " .. HK:ScreenshotFolder())

  -- what it noticed last, in a dark inset
  local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head:SetPoint("TOPLEFT", 16, -222)
  head:SetText(L["Latest"])
  local logBox = plate(panel)
  logBox:SetPoint("TOPLEFT", 14, -240)
  logBox:SetPoint("BOTTOMRIGHT", -16, 46)
  local logText = logBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  logText:SetPoint("TOPLEFT", 8, -8)
  logText:SetPoint("BOTTOMRIGHT", -8, 8)
  logText:SetJustifyH("LEFT")
  logText:SetJustifyV("TOP")
  logText:SetTextColor(1, 1, 1)

  local copyB = button(panel, L["Copy report"], 170, showCopy)
  copyB:SetPoint("BOTTOMLEFT", 14, 14)
  local clearB = button(panel, L["Clear"], 90, function()
    if session then
      wipe(session.lines) wipe(session.results)
      for k in pairs(session.counts) do session.counts[k] = 0 end
      session.shotFiles = nil
    end
    wipe(flags)
    mouseCaught, groupTicks, shotsTaken = false, 0, 0
    if on then header() snapFrames("cleared") end
    refreshPanel()
  end)
  clearB:SetPoint("BOTTOMRIGHT", -16, 14)

  local pending
  refreshPanel = function()
    if not panel:IsShown() or pending then return end
    pending = true
    C_Timer.After(0.2, function()
      pending = nil
      startB:SetText(on and L["Stop recording"] or L["Start recording"])
      shots:SetChecked(db.shots ~= false)
      local c = session and session.counts
      dot:SetShown(on)
      status:ClearAllPoints()
      status:SetPoint("TOPLEFT", on and 86 or 70, -31)
      status:SetPoint("RIGHT", -14, 0)
      if on then
        status:SetText(L["Recording"])
        sub:SetText(L["Play normally. Screenshot anything odd."])
      else
        status:SetText(L["Not recording"])
        sub:SetText(L["Start, then play until the problem happens."])
      end
      local bad = c and (c.blocked + c.errors + c.bars) or 0
      counters[1].value:SetText(c and c.fights or 0)
      counters[2].value:SetText(c and c.shots or 0)
      counters[3].value:SetText(bad)
      counters[3].value:SetTextColor(bad > 0 and 1 or 1, bad > 0 and 0.3 or 1, bad > 0 and 0.25 or 1)
      local lines, shown = session and session.lines or {}, {}
      for i = math.max(1, #lines - 6), #lines do shown[#shown + 1] = lines[i] end
      logText:SetText(#shown > 0 and table.concat(shown, "\n") or L["Nothing yet."])
    end)
  end
  panel:SetScript("OnShow", function() db.panelOpen = true refreshPanel() updateBadge() end)
  panel:SetScript("OnHide", function()
    -- (not when a screenshot hides it for a moment)
    if not panel.forShot then db.panelOpen = nil end
    updateBadge()
  end)
end

-- while recording with the window closed (and after every reload), a small badge at the top of the
-- screen says so: a player who closed the window, or reloaded, must not think they're done (the
-- report still has to be copied, and recording stopped). Click it to open the window.
function updateBadge()
  if not badge then
    if not on then return end
    badge = CreateFrame("Button", "HealKitDebugBadge", UIParent, "UIPanelButtonTemplate")
    badge:SetSize(210, 24)
    -- above the chat box by default (the top of the screen holds battleground scores and flags);
    -- dragged anywhere, it keeps that spot
    badge:SetFrameStrata("HIGH")
    badge:SetMovable(true)
    badge:SetClampedToScreen(true)
    badge:RegisterForDrag("LeftButton")
    -- (the mouse release that ends a drag also counts as a click: that one doesn't open the window)
    -- (the red button's pressed look is drawn by its own mouse-down script and undone by its
    -- mouse-up one, which a drag swallows: the drag's end runs it, so the badge looks released)
    badge:SetScript("OnDragStart", function(self)
      self.dragged = true
      self:StartMoving()
    end)
    badge:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      self:SetButtonState("NORMAL")
      local up = self:GetScript("OnMouseUp")
      if up then up(self, "LeftButton") end
      -- (released off the badge, no click follows: forget the drag a moment later)
      C_Timer.After(0.1, function() self.dragged = nil end)
      local point, _, _, x, y = self:GetPoint(1)
      if db then db.badgePos = { point, x, y } end
    end)
    badge:SetText(L["HealKit Debug: recording"])
    -- the red dot as its own piece, cropped to the dot (its art sits a little high in the file) and
    -- centered on the button's height; the text moves over to make room
    local dot = badge:CreateTexture(nil, "OVERLAY")
    dot:SetTexture("Interface\\COMMON\\Indicator-Red")
    dot:SetTexCoord(4 / 32, 29 / 32, 2 / 32, 27 / 32)
    dot:SetSize(10, 10)
    dot:SetPoint("LEFT", 12, 0)
    local fs = badge:GetFontString()
    if fs then
      fs:ClearAllPoints()
      fs:SetPoint("CENTER", 7, 0)
    end
    badge:SetScript("OnClick", function(self)
      if self.dragged then self.dragged = nil return end
      HK:DebugCommand()
    end)
    badge:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(L["HealKit Debug is recording"], 1, 1, 1)
      GameTooltip:AddLine(L["Click to open it. When you're done, press Copy report to send it to us, then Stop recording."], nil, nil, nil, true)
      GameTooltip:AddLine(L["Drag to move it."], 0.75, 0.75, 0.75)
      GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", GameTooltip_Hide)
  end
  local show = on and not (panel and (panel:IsShown() or panel.forShot)) or false
  if show then
    -- placed on the screen itself each time it shows (the chat box may not be placed yet at login):
    -- the spot it was dragged to, else just above the chat box, else the left edge
    badge:ClearAllPoints()
    local pos = db and db.badgePos
    local left, top = ChatFrame1 and ChatFrame1:GetLeft(), ChatFrame1 and ChatFrame1:GetTop()
    if pos then
      badge:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
    elseif left and top and ChatFrame1:IsVisible() then
      local k = ChatFrame1:GetEffectiveScale() / UIParent:GetEffectiveScale()
      badge:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * k, top * k + 34)
    else
      badge:SetPoint("LEFT", UIParent, "LEFT", 20, 120)
    end
  end
  badge:SetShown(show)
end

function HK:DebugCommand(arg)
  if arg == "on" or arg == "start" then self:DebugStart() return end
  if arg == "off" or arg == "stop" then self:DebugStop() return end
  if not panel then buildPanel() panel:Show() refreshPanel() return end
  panel:SetShown(not panel:IsShown())
end

BINDING_NAME_HEALKIT_MARK = L["HealKit Debug: take a screenshot"]

-- ---------------------------------------------------------------------------------------------
-- setup: saved variables are ready at login; hooks are set once and only act while recording
local init = CreateFrame("Frame")
init:RegisterEvent("PLAYER_LOGIN")
init:SetScript("OnEvent", function()
  HealKitDebugDB = HealKitDebugDB or {}
  db = HealKitDebugDB
  db.sessions = db.sessions or {}
  hookErrors()
  if not errorsHooked and EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_ScriptErrorsFrame", hookErrors)
  end
  hooksecurefunc(HK, "HideBlizzardFrames", function()
    if on then C_Timer.After(0.3, function() snapFrames("HealKit applied its setting") end) end
  end)
  -- a teammate's death in a battleground (the frames call this on every dead update)
  if HK.ForgetCasts then
    hooksecurefunc(HK, "ForgetCasts", function(_, u)
      if not on or instanceKind() ~= "pvp" then return end
      local ok, g = pcall(UnitGUID, u)
      if ok and g and not issecret(g) and not dead[g] then
        dead[g], back[g] = true, nil
        log("buff", tostring(u) .. " died")
      end
    end)
  end
  if EditModeManagerFrame then
    EditModeManagerFrame:HookScript("OnShow", function()
      if not on then return end
      log("edit mode", "opened")
      C_Timer.After(0.3, function()
        snapFrames("Edit Mode opened")
        if hideSetting() then
          if not tagged("PartyFrame") then flags.editShown = true
          else setResult("edit", "fail", "Blizzard's frames stayed hidden in Edit Mode") end
        end
      end)
    end)
    EditModeManagerFrame:HookScript("OnHide", function()
      if not on then return end
      log("edit mode", "closed")
      C_Timer.After(0.5, function()
        snapFrames("Edit Mode closed")
        takeBaseline()
        if hideSetting() then
          if not tagged("PartyFrame") then setResult("edit", "fail", "Blizzard's frames still shown after Edit Mode")
          elseif flags.editShown then setResult("edit", "pass") end
        end
      end)
      C_Timer.After(1, function() scanNear("Edit Mode closed") takeShot("Edit Mode closed") end)
    end)
  end
  if db.on then HK:DebugStart(true) end
  -- the window comes back after a reload if it was open
  if db.panelOpen then HK:DebugCommand() end
end)
