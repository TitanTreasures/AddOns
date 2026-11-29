local _, HK = ...

-- /kit perf [seconds] (developer): measures everything HealKit does for a while (30 s by default)
-- and keeps the report in the saved settings (HealKitDB.perfRuns, the last 5), so the game writes
-- it to disk on the next /reload and tools/perf_report.sh reads it there. Chat gets the headline.
--
-- How: every function on HK is wrapped for the run, counting its calls, its time and the memory it
-- makes (Lua's own counter before and after: a negative step means the game cleaned up meanwhile,
-- counted as 0). "self" leaves out what it called on HK, so each line is that function's own share.
-- Once a second a sample: HealKit's memory as the game's tooltip shows it, all Lua memory,
-- framerate, frames shown, in combat or not, and the game's own addon profiler when there is one.
-- The wrappers add a little time of their own: compare runs with each other, not with zero.

local MAX_RUNS = 5

local function usage()
  local update = C_AddOns and C_AddOns.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
  local get = C_AddOns and C_AddOns.GetAddOnMemoryUsage or GetAddOnMemoryUsage
  if not (update and get) then return 0 end
  update()
  return get("HealKit") or 0
end

-- the game's own profiler (the "(0.4%) HealKit" in the Game Menu tooltip), if this client has it
local function profiler()
  local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  if not (P and P.GetAddOnMetric and M) then return nil end
  local out = {}
  for key, metric in pairs(M) do
    local ok, v = pcall(P.GetAddOnMetric, "HealKit", metric)
    if ok and type(v) == "number" then out[key] = v end
  end
  return next(out) and out or nil
end

-- every loaded addon's memory (KB) and the game profiler's numbers for it, so HealKit can be
-- compared with other addons measured the same way, at the same moment
local function allAddons()
  local A = C_AddOns
  local num = A and A.GetNumAddOns or GetNumAddOns
  local info = A and A.GetAddOnInfo or GetAddOnInfo
  local loaded = A and A.IsAddOnLoaded or IsAddOnLoaded
  local get = A and A.GetAddOnMemoryUsage or GetAddOnMemoryUsage
  local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  local out = {}
  if not (num and info and loaded and get) then return out end
  local update = A and A.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
  if update then update() end
  for i = 1, num() do
    local name = info(i)
    if name and loaded(name) then
      local row = { kb = get(name) or 0 }
      if P and P.GetAddOnMetric and M then
        for _, key in ipairs({ "RecentAverageTime", "SessionAverageTime", "PeakTime", "CountTimeOver1Ms", "CountTimeOver5Ms" }) do
          local ok, v = pcall(P.GetAddOnMetric, name, M[key])
          if ok and type(v) == "number" then row[key] = v end
        end
      end
      out[name] = row
    end
  end
  return out
end

local function shownCells()
  local n = 0
  for _, b in ipairs(HK.cells or {}) do if b:IsVisible() then n = n + 1 end end
  return n
end

local function context()
  local _, cls = UnitClass("player")
  local d = HK.db or {} -- (not set yet when measuring from login)
  return {
    version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HealKit", "Version") or "?",
    class = cls, level = UnitLevel("player"), zone = GetRealZoneText and GetRealZoneText() or "",
    group = IsInRaid() and "raid" or IsInGroup() and "party" or "solo", members = GetNumGroupMembers(),
    configOpen = HealKitConfig and HealKitConfig:IsShown() or false,
    previewOpen = HK.previewFrame and HK.previewFrame:IsShown() or false,
    combat = InCombatLockdown() and true or false,
    quickBuff = d.buffHelper and true or false, buffMarks = (d.missingSize or 0) > 0,
    healthText = d.healthText, frameScale = d.frameScale,
  }
end

function HK:StartPerf(seconds)
  if self.perfRun then self:Print("already measuring...") return end
  seconds = math.max(5, math.min(tonumber(seconds) or 30, 600))

  -- the wrappers
  local stats, originals = {}, {}
  local stackMs, stackKb, depth = {}, {}, 0
  local clock, count = debugprofilestop, collectgarbage
  local function wrap(name, fn)
    local s = { calls = 0, ms = 0, selfMs = 0, kb = 0, selfKb = 0, maxMs = 0 }
    stats[name] = s
    local function finish(t0, k0, ...)
      local ms, kb = clock() - t0, count("count") - k0
      if kb < 0 then kb = 0 end
      local childMs, childKb = stackMs[depth] or 0, stackKb[depth] or 0
      depth = depth - 1
      if depth > 0 then
        stackMs[depth] = stackMs[depth] + ms
        stackKb[depth] = stackKb[depth] + kb
      end
      s.calls, s.ms, s.kb = s.calls + 1, s.ms + ms, s.kb + kb
      s.selfMs, s.selfKb = s.selfMs + ms - childMs, s.selfKb + math.max(0, kb - childKb)
      if ms > s.maxMs then s.maxMs = ms end
      return ...
    end
    return function(...)
      depth = depth + 1
      stackMs[depth], stackKb[depth] = 0, 0
      return finish(clock(), count("count"), fn(...))
    end
  end
  for name, fn in pairs(self) do
    if type(fn) == "function" and name ~= "StartPerf" and name ~= "Print" then
      originals[name] = fn
      self[name] = wrap(name, fn)
    end
  end

  -- the samples, once a second
  local run = { started = date("%Y-%m-%d %H:%M:%S"), seconds = seconds, context = context(), samples = {} }
  self.perfRun = run
  local startMem, startLua, t0 = usage(), collectgarbage("count"), GetTime()
  run.addonsStart = allAddons()
  local ownKb = 0 -- what the samples themselves take (HealKit's memory, but not HealKit's doing)
  local function sample()
    depth = 0 -- (a function that errored never finished: start the count clean)
    local k = collectgarbage("count")
    run.samples[#run.samples + 1] = {
      t = math.floor((GetTime() - t0) * 10 + 0.5) / 10, kb = usage(), lua = collectgarbage("count"),
      fps = math.floor(GetFramerate() + 0.5), cells = shownCells(), combat = InCombatLockdown() and true or nil,
    }
    ownKb = ownKb + math.max(0, collectgarbage("count") - k)
  end
  sample()
  local ticker = C_Timer.NewTicker(1, sample)
  self:Print(("measuring everything for %d seconds%s... /reload afterwards and the report is on disk.")
    :format(seconds, InCombatLockdown() and " (in combat)" or ""))

  C_Timer.After(seconds, function()
    ticker:Cancel()
    sample()
    for name, fn in pairs(originals) do self[name] = fn end
    self.perfRun = nil

    -- HealKit's memory growth, summed over the samples' climbs (a clean-up's drop is not growth)
    local grown, prev = 0, startMem
    for _, sm in ipairs(run.samples) do
      if sm.kb > prev then grown = grown + sm.kb - prev end
      prev = sm.kb
    end
    local list, totalSelfMs, totalSelfKb = {}, 0, 0
    for name, s in pairs(stats) do
      if s.calls > 0 then
        s.name = name
        list[#list + 1] = s
        totalSelfMs, totalSelfKb = totalSelfMs + s.selfMs, totalSelfKb + s.selfKb
      end
    end
    table.sort(list, function(a, b) return a.selfMs > b.selfMs end)
    run.functions = list
    run.summary = {
      msPerSec = totalSelfMs / seconds, kbPerSec = totalSelfKb / seconds,
      grownKbPerSec = math.max(0, grown - ownKb) / seconds, measuringKbPerSec = ownKb / seconds,
      startKb = startMem, endKb = usage(),
      luaStartKb = startLua, luaEndKb = collectgarbage("count"),
    }
    run.profiler = profiler()
    run.addonsEnd = allAddons()
    -- HealKit's real size: everything thrown away freed first (a short freeze, all addons' garbage;
    -- the tooltip's number otherwise depends on when the game last cleaned up)
    local cleaned = pcall(collectgarbage, "collect")
    run.summary.liveKb = cleaned and usage() or nil
    run.context.combatAtEnd = InCombatLockdown() and true or false

    local db = HealKitDB
    db.perfRuns = db.perfRuns or {}
    table.insert(db.perfRuns, run)
    while #db.perfRuns > MAX_RUNS do table.remove(db.perfRuns, 1) end

    local sm = run.summary
    self:Print(("%.2f ms per second (%.2f%% of one core), %.1f KB of memory made per second; HealKit %.2f -> %.2f MB%s")
      :format(sm.msPerSec, sm.msPerSec / 10, sm.kbPerSec, sm.startKb / 1024, sm.endKb / 1024,
        sm.liveKb and (", %.2f MB once cleaned up"):format(sm.liveKb / 1024) or ""))
    for i = 1, math.min(3, #list) do
      local s = list[i]
      self:Print(("  %s: %.2f ms/s, %.1f KB/s, %d calls"):format(s.name, s.selfMs / seconds, s.selfKb / seconds, s.calls))
    end
    self:Print("full report saved: /reload to write it to disk.")
  end)
end

-- /kit findspell <text> (developer): every spell in the game whose name contains the text, with
-- its rank and description, from the client itself (new beta spells aren't on the web yet). Scans
-- spell IDs in chunks (no freeze), prints the matches and keeps them in HealKitDB.devFound, which
-- reaches disk on the next /reload
local MAX_SPELL_ID, CHUNK = 1600000, 20000
function HK:FindSpell(text)
  text = (text or ""):lower()
  if text == "" then self:Print("/kit findspell <part of a spell name>") return end
  if self.findRun then self:Print("already searching...") return end
  local nameOf = C_Spell and C_Spell.GetSpellName or function(id) return (GetSpellInfo(id)) end
  local found, id = {}, 0
  self.findRun = true
  self:Print(("searching every spell for \"%s\"..."):format(text))
  local ticker
  ticker = C_Timer.NewTicker(0, function()
    local last = math.min(id + CHUNK, MAX_SPELL_ID)
    for i = id + 1, last do
      local ok, name = pcall(nameOf, i)
      if ok and type(name) == "string" and name:lower():find(text, 1, true) then
        local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(i) or nil
        local desc = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(i) or nil
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(i)
        found[#found + 1] = { id = i, name = name, rank = sub, desc = desc,
          icon = info and info.iconID, castTime = info and info.castTime, maxRange = info and info.maxRange,
          known = IsPlayerSpell and IsPlayerSpell(i) or nil }
      end
    end
    id = last
    if id >= MAX_SPELL_ID then
      ticker:Cancel()
      self.findRun = nil
      HealKitDB.devFound = { query = text, at = date("%Y-%m-%d %H:%M:%S"), spells = found }
      self:Print(("%d spells match \"%s\" (saved: /reload to write them to disk)"):format(#found, text))
      for i = 1, math.min(15, #found) do
        local s = found[i]
        self:Print(("  %d %s%s"):format(s.id, s.name, s.rank and s.rank ~= "" and (" (" .. s.rank .. ")") or ""))
      end
    end
  end)
end

-- /kit perf login (developer): the next /reload or login is measured from the very start (frames
-- being built included), for 30 seconds; a one-time flag, cleared as it starts
local loginWatch = CreateFrame("Frame")
loginWatch:RegisterEvent("ADDON_LOADED")
loginWatch:SetScript("OnEvent", function(self, _, name)
  if name ~= "HealKit" then return end
  self:UnregisterEvent("ADDON_LOADED")
  local db = HealKitDB
  if db and db.dev and db.perfAtLogin then
    db.perfAtLogin = nil
    HK:StartPerf(30)
  end
end)
