-- /kit shot: a guided sequence for the store screenshots. Each step sets up one scene (the
-- stand-in players from the preview, with every effect on, or the setup window on a given tab)
-- and says in chat what to capture. A developer tool for the add-on page's screenshots: off
-- unless /kit dev is on.
local _, HK = ...

-- stand-ins without the setup window: every glow, icon and state on. scale: bigger frames for
-- the close shots, so they read at store-page size (the player's own size comes back after)
local saved
local function setScale(scale)
  if scale then
    saved = saved or {}
    for _, f in ipairs({ _G.HealKitAnchor, _G.HealKitBuffButton }) do
      saved[f] = saved[f] or f:GetScale()
      f:SetScale(saved[f] * scale)
    end
  elseif saved then
    for f, v in pairs(saved) do f:SetScale(v) end
    saved = nil
  end
end

local function showcase(n, scale)
  HK:ShowConfigTab(nil)
  setScale(scale)
  HK:SetPlainPreview(false)
  HK:SetSampleAuras(true)
  HK:SetPreview(n)
end

-- Alt+Z during any shot: the game hides its whole interface (UIParent), and ours with it. While
-- a shot is up, our frames and the setup window move onto the 3D world's layer instead (same
-- size and place), so the capture shows only the scenery and HealKit; Alt+Z again puts them
-- back. Blizzard's menus stay part of the interface, so an open menu (shots 4 and 5: the spell menu and the Keys menu) hides.
local current = 0
local lifted
local welcomeShown -- the first-login shot's card and arrow are up (stop() takes them away)
-- (a new parent can reset a frame's strata: the game tooltip can end up under the window's buttons
-- and stay there. Each frame keeps its own both ways)
local function liftFrame(f, on)
  if not f then return end
  if on and not f.hkParent then
    f.hkParent, f.hkScale, f.hkStrata = f:GetParent(), f:GetScale(), f:GetFrameStrata()
    local eff = f:GetEffectiveScale()
    f:SetParent(WorldFrame)
    f:SetScale(eff / WorldFrame:GetEffectiveScale())
    f:SetFrameStrata(f.hkStrata)
  elseif not on and f.hkParent then
    f:SetParent(f.hkParent)
    f:SetScale(f.hkScale)
    if f.hkStrata then f:SetFrameStrata(f.hkStrata) end
    f.hkParent, f.hkStrata = nil, nil
  end
end
-- the first-login card and arrow (UIParent's): shown again once your frame is above the hidden
-- interface (the arrow needs it visible), then lifted too
local function liftWelcome(on)
  if on and welcomeShown then HK:ShowcaseWelcome(true) end
  local card, tip = HK:WelcomeFrames()
  liftFrame(card, on)
  liftFrame(tip, on)
end
local function lift(on)
  if (on and lifted) or (not on and not lifted) then return end
  -- (the setup window only exists once opened)
  -- (the game's tooltip too: the macro tooltip shot hovers a slot with the interface hidden)
  for _, name in ipairs({ "HealKitAnchor", "HealKitBuffButton", "HealKitConfig", "GameTooltip" }) do liftFrame(_G[name], on) end
  liftWelcome(on)
  lifted = on or nil
end
UIParent:HookScript("OnHide", function()
  if current >= 1 and not InCombatLockdown() then lift(true) end
end)
UIParent:HookScript("OnShow", function() if not InCombatLockdown() then lift(false) end end)
-- (if the interface came back during combat, the regen handler at the end of this file finishes)

-- the Healing tab for the store shot: how a raid priest usually sets up clicks: the efficient downranked heal on the easiest click, max-rank Renew and
-- Shield, emergencies on Shift, the big tank heal on Ctrl, dispels on the side button (Mouse 4).
-- Shown as Windows players see it (Alt, no Cmd column). Shown only, never saved; a priest's
-- window, so only on a priest.
local SHOWCASE_PRIEST = {
  ["1"] = { "Heal", 3 }, ["2"] = "Renew", ["3"] = "Power Word: Shield", ["4"] = "Dispel Magic",
  ["shift-1"] = "Flash Heal", ["shift-2"] = { "Greater Heal", 1 }, ["shift-3"] = "Prayer of Mending",
  ["shift-4"] = "Abolish Disease",
  ["ctrl-1"] = "Greater Heal", ["ctrl-3"] = "Resurrection",
}

-- the spell menu for the store shot: a level 60 priest's healing spells by spellbook tab, with
-- their Classic rank counts (your own book is used everywhere else). Picking one does nothing.
local SHOWCASE_BOOK = {
  { "Discipline", { { "Power Word: Shield", 10 }, { "Power Word: Fortitude", 6 },
    { "Prayer of Fortitude", 2 }, { "Inner Fire", 6 }, { "Divine Spirit", 4 }, { "Dispel Magic", 2 } } },
  { "Holy", { { "Lesser Heal", 3 }, { "Heal", 4 }, { "Flash Heal", 7 }, { "Greater Heal", 5 },
    { "Renew", 10 }, { "Prayer of Healing", 5 }, { "Prayer of Mending", 1 }, { "Cure Disease", 1 },
    { "Abolish Disease", 1 }, { "Resurrection", 5 } } },
  { "Shadow Magic", { { "Shadow Protection", 3 }, { "Prayer of Shadow Protection", 1 } } },
}
function HK:ShowcaseBook()
  local groups = {}
  for _, g in ipairs(SHOWCASE_BOOK) do
    local spells = {}
    for _, sp in ipairs(g[2]) do
      local ranks = {}
      for n = 1, sp[2] do ranks[n] = { sub = self.L["Rank %d"]:format(n) } end
      spells[#spells + 1] = { name = self:Spell(sp[1]), ranks = ranks }
    end
    groups[#groups + 1] = { name = g[1], spells = spells }
  end
  return groups
end

local function fakeSetup(on)
  local _, cls = UnitClass("player")
  if on and cls == "PRIEST" then
    local binds = { ["alt-1"] = { kind = "target" }, ["alt-2"] = { kind = "menu" } } -- not your own binds
    -- a macro on Ctrl / Mouse 4 for the macro tooltip shot (Macros.lua: HK.SHOWCASE_MACROS); low in
    -- the grid, so its tooltip falls over the empty space under it (on Right it would cover the
    -- Alt column and the window's buttons)
    binds["ctrl-4"] = { kind = "macro", name = "Emergency" }
    for k, spell in pairs(SHOWCASE_PRIEST) do
      local name, rank = spell, nil
      if type(spell) == "table" then name, rank = spell[1], spell[2] end
      binds[k] = { kind = "spell", name = name, showcase = true,
        sub = rank and HK.L["Rank %d"]:format(rank) or nil }
    end
    HK.showcaseBinds = binds
    -- closing the window ends the make-believe: reopening it shows your own setup
    local cfg = _G.HealKitConfig
    if cfg and not cfg.hkShowcaseHook then
      cfg.hkShowcaseHook = true
      cfg:HookScript("OnHide", function(self)
        if not self:IsShown() then -- closed, not hidden by Alt+Z
          HK.showcaseBinds = nil
          if HK.ArrangeGrid then HK.ArrangeGrid() end -- your own rows and labels again
        end
      end)
    end
  else
    HK.showcaseBinds = nil
  end
  if HK.ArrangeGrid then HK.ArrangeGrid() end
  if HK.RefreshConfig then HK.RefreshConfig() end
end

-- the Layout and Display shots: the preview sits just left of the window, with a 40 px gap, and the
-- two together are centered on the screen (a 20-player preview pushes the window further right than
-- a 10-player one). The preview grows right and down from its anchor's top-left corner, so it is
-- placed in two steps: roughly first, then (once laid out) measured and shifted. Fixed screen
-- coordinates, not tied to the window: the anchor holds the secure frames, so it must not follow a
-- window dragged in combat.
local previewMoved
local GAP = 45 -- (40 is cramped with the Pets column, 64 too wide)
-- the window's width on screen, its side tabs included (they stick out on the right)
local function windowWidth(cfg)
  local left, right = cfg:GetLeft(), cfg:GetRight()
  -- not placed yet: its size, plus about a side tab's width
  if not (left and right) then return (cfg:GetWidth() + 46) * cfg:GetEffectiveScale() end
  local tab = cfg.sideTabs and cfg.sideTabs[1]
  if tab and tab:GetRight() then right = math.max(right, tab:GetRight()) end
  return (right - left) * cfg:GetEffectiveScale()
end
local function fitPreview()
  local cfg = _G.HealKitConfig
  if not (previewMoved and cfg and cfg:GetLeft()) or InCombatLockdown() then return end
  -- the preview's box on screen, its pets included (pets stick out beside the frames)
  local left, right, top, bottom
  local function measure(b)
    if b and b:IsVisible() and b:GetRight() then
      local s = b:GetEffectiveScale()
      local l, r, t, bt = b:GetLeft() * s, b:GetRight() * s, b:GetTop() * s, b:GetBottom() * s
      if not left or l < left then left = l end
      if not right or r > right then right = r end
      if not top or t > top then top = t end
      if not bottom or bt < bottom then bottom = bt end
    end
  end
  for _, b in ipairs(HK.previewCells or {}) do measure(b) measure(b.petCell) end
  if not right then return end
  -- center preview + gap + window on the screen
  local c = cfg:GetEffectiveScale()
  local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale()
  local winLeft = screenW / 2 - ((right - left) + GAP + windowWidth(cfg)) / 2 + (right - left) + GAP
  local winTop, winBottom = cfg:GetTop(), cfg:GetBottom()
  if not (winTop and winBottom) then return end
  cfg:ClearAllPoints()
  cfg:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", winLeft / c, winTop)
  -- and the preview's middle level with the window's middle
  local a = HK.anchor:GetEffectiveScale()
  local shift = (winLeft - GAP - right) / a
  local lift = ((winTop + winBottom) / 2 * c - (top + bottom) / 2) / a
  local p, rel, rp, x, y = HK.anchor:GetPoint(1)
  HK.anchor:SetPoint(p, rel, rp, x + shift, y + lift)
end
-- the raid video: the stand-ins as big as the screen allows (70% of its width, 75% of its height)
-- and centered, so the recording has more pixels per frame and the text stays sharp in the GIF
-- (at normal size the raid block is ~620 px wide in the recording)
local function previewBox()
  local left, right, top, bottom
  for _, b in ipairs(HK.previewCells or {}) do
    for _, f in ipairs({ b, b.petCell }) do
      if f and f:IsVisible() and f:GetRight() then
        local s = f:GetEffectiveScale()
        local l, r, t, bt = f:GetLeft() * s, f:GetRight() * s, f:GetTop() * s, f:GetBottom() * s
        if not left or l < left then left = l end
        if not right or r > right then right = r end
        if not top or t > top then top = t end
        if not bottom or bt < bottom then bottom = bt end
      end
    end
  end
  return left, right, top, bottom
end
local function fillScreen()
  local left, right, top, bottom = previewBox()
  if not right or not HK.anchor then return end
  local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale()
  local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale()
  setScale(math.min(0.70 * screenW / (right - left), 0.75 * screenH / (top - bottom)))
  C_Timer.After(0.05, function()
    left, right, top, bottom = previewBox()
    if not right then return end
    local a = HK.anchor:GetEffectiveScale()
    local p, rel, rp, x, y = HK.anchor:GetPoint(1)
    HK.anchor:SetPoint(p, rel, rp, x + (screenW / 2 - (left + right) / 2) / a, y + (screenH / 2 - (top + bottom) / 2) / a)
  end)
end

local function placePreview(on)
  local cfg = _G.HealKitConfig
  if on and cfg and HK.anchor and cfg:GetLeft() then
    local c, a = cfg:GetEffectiveScale(), HK.anchor:GetEffectiveScale()
    HK.anchor:ClearAllPoints()
    HK.anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cfg:GetLeft() * c - 400) / a, (cfg:GetTop() * c - 70) / a)
    previewMoved = true
    C_Timer.After(0.05, fitPreview) -- once the preview has its size
  elseif previewMoved then
    HK:PlaceAnchor() -- back to your saved spot
    previewMoved = nil
  end
end

-- the last shot, the video: the five stand-ins at 1.5x, with you (the healer stand-in) hurt. Your
-- clicks cast your real spell on yourself (the stand-ins borrow your unit), and your stand-in's
-- bar acts it out: the green incoming heal while you cast, the bar filling when it lands. Each
-- run of the shot starts hurt again.
local video = { active = false }
local function videoMe()
  for _, b in ipairs(HK.previewCells or {}) do
    local opts = b.fake and b.fake[4]
    if opts and opts.me then return opts, b end
  end
end
-- redraw your stand-in right away (the frames' own refresh runs every 0.1 s, which shows as lag)
local function redraw()
  if video.cell then HK:UpdateCell(video.cell) end
  if video.targetCell and video.targetCell ~= video.cell then HK:UpdateCell(video.targetCell) end
end
-- your stand-in's mana in the scenes: a heal's cost (direct heals) and other spells' (Renew,
-- buffs), as shares of the bar; the same in the stills and the video
local COST_HEAL, COST_OTHER = 0.14, 0.06
-- shots 1 to 3: you're mid-cast on Brightwell (his green incoming heal): the heal's cost shows at
-- the end of your power bar, and the five-second line is part-lit from the spell before it
local staged
local function stageCast(on)
  local me = videoMe()
  if on and me and not staged then
    staged = { me = me, mp = me.mp, cost = me.cost, fsr = me.fsr }
    me.mp, me.cost, me.fsr = 0.72, COST_HEAL, 0.4
  elseif not on and staged then
    staged.me.mp, staged.me.cost, staged.me.fsr = staged.mp, staged.cost, staged.fsr
    staged = nil
  end
end
local function videoStart()
  local me, cell = videoMe()
  if not me then return end
  video.cell = cell
  video.me, video.saved = me, video.saved or { hp = me.hp, inc = me.inc, mp = me.mp, cost = me.cost, fsr = me.fsr }
  me.hp, me.inc, me.realAuras = 0.32, 0, true -- your real HoTs and missing-buff marks on it
  me.mp, me.cost, me.fsr = 0.86, 0, nil -- mana nearly full, nothing spent yet
  -- you're the group's only healer, so nobody else has a heal coming: the stand-ins' incoming heals
  -- have already landed (more health, no green segment)
  video.others = video.others or {}
  for _, b in ipairs(HK.previewCells or {}) do
    local opts = b.fake and b.fake[4]
    if opts and opts ~= me and (opts.inc or 0) > 0 and not video.others[opts] then
      video.others[opts] = { hp = opts.hp, inc = opts.inc }
      opts.hp, opts.inc = math.min(1, (opts.hp or 1) + opts.inc), 0
    end
  end
  -- the frame you click acts out the heal (its green incoming heal, its bar filling); your own
  -- frame keeps the mana side. Every stand-in is really you, so the real cast lands on you.
  video.target, video.targetCell = nil, nil
  for _, b in ipairs(HK.previewCells or {}) do
    if not b.hkVideoHook then
      b.hkVideoHook = true
      b:HookScript("PreClick", function(self)
        if video.active and self.fake and self.fake[4] then video.target, video.targetCell = self.fake[4], self end
      end)
    end
  end
  video.active = true
  HK:RefreshAuras()
  HK:RefreshBuffs()
end
-- the raid video (shot 11) as a live fight instead of a still with looping timers: tanks
-- take the boss's hits (big slaps, sometimes a crit: a slow drain looks like a DoT on everyone),
-- stray hits land on one person at a time, raid-wide hits land on a few people every few seconds, the other healers
-- heal whoever is lowest (their green incoming heals, then the bar jumping), debuffs come and go,
-- and buff timers run down for real (Frames.lua, HK.sampleLive). The frame you clicked last is
-- left to you. Everything goes back when the shot ends.
local sim
local function simStop()
  if not sim then return end
  sim.ticker:Cancel()
  for opts, v in pairs(sim.saved) do opts.hp, opts.inc, opts.overheal, opts.db = v.hp, v.inc, v.overheal, v.db end
  sim = nil
  HK.sampleLive = nil
  HK:RefreshAuras()
end
local function simStart()
  simStop()
  sim = { saved = {}, list = {}, t = 0, nextPulse = 2.5, nextHeal = 0.6, nextDebuff = 1.5, heals = {}, debuffs = {} }
  for _, b in ipairs(HK.previewCells or {}) do
    local o = b.fake and b.fake[4]
    if o and b:IsVisible() and not o.dead and not o.me then
      sim.list[#sim.list + 1] = { opts = o, tank = b.fake[3] == "TANK" }
      sim.saved[o] = { hp = o.hp, inc = o.inc, overheal = o.overheal, db = o.db }
      local hp = HK:FakeHealth(o, b.fake[1])
      o.overheal = nil
      o.hp, o.inc = math.min(1, (hp or 0.97) + (o.inc or 0)), 0
      if (o.db or 0) > 0 then sim.debuffs[o] = 3 + math.random() * 8 end -- theirs wear off too
    end
  end
  if #sim.list == 0 then sim = nil return end
  HK.sampleLive = { epoch = GetTime() }
  local function pick(filter)
    local pool = {}
    for _, e in ipairs(sim.list) do if filter(e) then pool[#pool + 1] = e end end
    return pool[math.random(#pool)] , pool
  end
  sim.ticker = C_Timer.NewTicker(0.1, function()
    local t = sim.t + 0.1
    sim.t = t
    local yours = video.target
    local aurasChanged = false
    for _, e in ipairs(sim.list) do
      local o = e.opts
      -- the boss swings at the tanks: a hit every 1.4-2.4 s, sometimes a crit, never a slow drain
      if e.tank then
        e.nextSwing = e.nextSwing or t + math.random() * 2
        if t >= e.nextSwing then
          e.nextSwing = t + 1.4 + math.random()
          o.hp = o.hp - (math.random() < 0.2 and 0.16 + math.random() * 0.08 or 0.06 + math.random() * 0.08)
        end
      end
      if sim.heals[o] and (o == yours) then sim.heals[o], o.inc = nil, 0 end -- yours now
      if sim.heals[o] and t >= sim.heals[o] then -- another healer's heal lands
        o.hp, o.inc, sim.heals[o] = o.hp + (o.inc or 0) + math.random() * 0.05, 0, nil
      end
      if sim.debuffs[o] and t >= sim.debuffs[o] then
        o.db, sim.debuffs[o], aurasChanged = 0, nil, true
      end
      o.hp = math.max(0.2, math.min(1, o.hp))
    end
    if t >= sim.nextPulse then -- a raid-wide hit on a few people
      sim.nextPulse = t + 3.5 + math.random() * 2.5
      local _, pool = pick(function(e) return not e.tank end)
      for _ = 1, math.min(#pool, math.random(3, 6)) do
        local e = table.remove(pool, math.random(#pool))
        e.opts.hp = math.max(0.2, e.opts.hp - (0.06 + math.random() * 0.08))
      end
    end
    if t >= (sim.nextHit or 1) then -- a stray hit on one person (fire, a cleave, an add)
      sim.nextHit = t + 1.2 + math.random() * 1.2
      local e = pick(function(e) return not e.tank end)
      if e then e.opts.hp = e.opts.hp - (0.04 + math.random() * 0.08) end
    end
    if t >= sim.nextHeal then -- another healer starts a heal on whoever is lowest (tanks first)
      sim.nextHeal = t + 0.45 + math.random() * 0.5
      local best
      for _, e in ipairs(sim.list) do
        local o = e.opts
        if o ~= yours and not sim.heals[o] and o.hp < 0.9 then
          local need = (1 - o.hp) + (e.tank and 0.2 or 0)
          if not best or need > best.need then best = { o = o, need = need } end
        end
      end
      if best then
        best.o.inc = math.min(0.25 + math.random() * 0.2, 1 - best.o.hp)
        sim.heals[best.o] = t + 1.2 + math.random() * 0.8
      end
    end
    if t >= sim.nextDebuff then -- a debuff on someone, for a while
      sim.nextDebuff = t + 2.5 + math.random() * 3
      local e = pick(function(e) return not sim.debuffs[e.opts] end)
      if e then
        e.opts.db = math.random(1, 2)
        sim.debuffs[e.opts] = t + 5 + math.random() * 6
        aurasChanged = true
      end
    end
    -- your mana comes back once the five-second rule is over, like the real thing (no running dry
    -- halfway through a take)
    local me = video.me
    if me and not me.fsr and (me.mp or 1) < 0.95 then me.mp = math.min(0.95, me.mp + 0.004) end
    if aurasChanged then HK:RefreshAuras() end
  end)
end

local function videoStop()
  if video.me then video.me.realAuras = nil end
  local s = video.saved
  if video.me and s then video.me.hp, video.me.inc, video.me.mp, video.me.cost, video.me.fsr = s.hp, s.inc, s.mp, s.cost, s.fsr end
  -- (a clicked stand-in's health comes back with the scene's own reset: their hp lives in FAKE)
  for opts, v in pairs(video.touched or {}) do opts.hp, opts.inc, opts.hot, opts.shield = v.hp, v.inc, v.hot, v.shield end
  video.touched = nil
  simStop() -- after the clicked ones (their saved state is the fight's), before the landed heals
  for opts, v in pairs(video.others or {}) do opts.hp, opts.inc = v.hp, v.inc end
  video.others = nil
  video.active, video.me, video.saved, video.casting, video.cell = false, nil, nil, nil, nil
  video.live = nil -- (the settings preview's live casts end too)
  video.target, video.targetCell = nil, nil
  if video.ticker then video.ticker:Cancel() video.ticker = nil end
  if video.fsrTicker then video.fsrTicker:Cancel() video.fsrTicker = nil end
end
-- a spell that spent mana: the bar drops by its cost and the five-second line sweeps across
-- (left to right over 5 s, like the real one), then goes out
local function spendMana(me, cost)
  me.mp, me.cost = math.max(0.05, (me.mp or 0.8) - cost), 0
  if video.fsrTicker then video.fsrTicker:Cancel() end
  local start = GetTime()
  me.fsr = 0
  video.fsrTicker = C_Timer.NewTicker(0.03, function(self)
    local k = (GetTime() - start) / 5
    if k >= 1 then
      me.fsr = nil
      if video.cell then video.cell.fsr:Hide() end
      self:Cancel() video.fsrTicker = nil
    else
      me.fsr = k
    end
    redraw()
  end)
end
local function costsMana(spellID)
  if not spellID or (HK.issecret and HK.issecret(spellID)) or not (C_Spell and C_Spell.GetSpellPowerCost) then return false end
  local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
  local ok, costs = pcall(C_Spell.GetSpellPowerCost, spellID)
  for _, info in ipairs(ok and costs or {}) do
    if info.type == MANA and not (HK.issecret and HK.issecret(info.cost)) and (info.cost or 0) > 0 then return true end
  end
  return false
end
local videoEvents = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_STOP",
  "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
  videoEvents:RegisterUnitEvent(e, "player")
end
-- only heals move the bar (buffs like Fortitude or Inner Fire don't): direct heals land at the
-- end of the cast in one jump, Renew fills as it ticks
local DIRECT = { "Lesser Heal", "Heal", "Flash Heal", "Greater Heal", "Prayer of Healing",
  "Desperate Prayer", "Penance" }
local function healKind(spellID)
  if (HK.issecret and HK.issecret(spellID)) or not spellID then return nil end -- secret test first
  local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
  local name = ok and info and info.name
  if not name then return nil end
  if name == HK:Spell("Renew") then return "hot" end
  if name == HK:Spell("Power Word: Shield") then return "shield" end
  for _, en in ipairs(DIRECT) do if name == HK:Spell(en) then return "direct" end end
end
local function fill(me, amount, seconds, easeOut, hot)
  local from, to, t = me.hp, math.min(1, me.hp + amount), 0
  if video.ticker then video.ticker:Cancel() end
  video.ticker = C_Timer.NewTicker(0.03, function(self)
    t = t + 0.03
    local k = math.min(1, t / seconds)
    me.hp = from + (to - from) * (easeOut and (1 - (1 - k) * (1 - k)) or k)
    if hot then me.hot = (to - me.hp > 0.005) and (to - me.hp) or nil end -- the healing still to come
    redraw()
    if k >= 1 then self:Cancel() video.ticker = nil end
  end)
end
-- a HoT heals in ticks, not in a smooth fill: the whole HoT shows as its segment at once, then each
-- tick moves one share of it into the bar (Renew ticks every 3 s; 1.2 s here so a take shows them
-- all)
local function tickFill(t, amount, ticks, every)
  t.hot = math.min(amount, 1 - t.hp)
  local per, left = t.hot / ticks, ticks
  if video.ticker then video.ticker:Cancel() end
  redraw()
  video.ticker = C_Timer.NewTicker(every, function(self)
    left = left - 1
    t.hp = math.min(1, t.hp + per)
    t.hot = left > 0 and (t.hot - per) or nil
    redraw()
    if left <= 0 then self:Cancel() video.ticker = nil end
  end, ticks)
end

videoEvents:SetScript("OnEvent", function(_, event, _, a2, a3, a4)
  local me = video.active and video.me
  if not me then return end
  -- SENT (unit, target, castGUID, spellID) comes first, the moment you click; the others are
  -- (unit, castGUID, spellID)
  local spellID = event == "UNIT_SPELLCAST_SENT" and a4 or a3
  local kind = healKind(spellID)
  -- who the heal shows on: the frame you clicked, else you
  local t = video.target or me
  if t ~= me then
    video.touched = video.touched or {}
    if not video.touched[t] then video.touched[t] = { hp = t.hp, inc = t.inc, hot = t.hot, shield = t.shield } end
    if not t.hp then
      local cell = video.targetCell
      local hp = cell and cell.fake and HK.FakeHealth and HK:FakeHealth(t, cell.fake[1])
      t.hp = hp or 1
    end
  end
  if event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_START" then
    if kind == "direct" then
      video.casting = true
      t.inc = math.min(0.45, 1 - t.hp) -- your heal on the way
      me.cost = COST_HEAL -- and what it will cost, at the end of your power bar
      redraw()
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if kind == "direct" then
      -- the cast is over and the heal lands, all at once, like the real bar; the mana goes
      video.casting = nil
      if video.ticker then video.ticker:Cancel() video.ticker = nil end
      t.hp, t.inc = math.min(1, t.hp + 0.45), 0
      spendMana(me, COST_HEAL)
      redraw()
    elseif kind == "shield" then
      spendMana(me, COST_OTHER)
      t.shield = true -- the striped shield on their bar
      redraw()
    elseif kind == "hot" then
      spendMana(me, COST_OTHER)
      tickFill(t, 0.4, 5, 1.2) -- Renew: 5 ticks, the bar stepping up and its HoT segment shrinking
    elseif costsMana(spellID) then
      spendMana(me, COST_OTHER) -- a buff (Fortitude...): mana and the five-second rule, no health
      redraw()
    end
  elseif video.casting and event ~= "UNIT_SPELLCAST_STOP" then
    video.casting = nil
    t.inc, me.cost = 0, 0 -- cancelled or failed: nothing lands, nothing spent
    redraw()
  end
end)

-- the settings preview (Frames and Details tabs, not the screenshots) plays your real casts on the
-- stand-ins like the video does: click a stand-in to see your heal coming, landing and its cost,
-- without closing the window (to try a look). Nothing else in
-- the scene changes; closing the preview puts every stand-in back.
function HK:PreviewCasts(on)
  if on then
    if video.active then return end
    local me, cell = videoMe()
    if not me then return end
    video.live, video.active, video.me, video.cell = true, true, me, cell
    video.saved = { hp = me.hp, inc = me.inc, mp = me.mp, cost = me.cost, fsr = me.fsr }
    video.target, video.targetCell = nil, nil
    for _, b in ipairs(HK.previewCells or {}) do
      if not b.hkVideoHook then
        b.hkVideoHook = true
        b:HookScript("PreClick", function(self)
          if video.active and self.fake and self.fake[4] then video.target, video.targetCell = self.fake[4], self end
        end)
      end
    end
  elseif video.live then
    video.live = nil
    videoStop()
    if HK.RedrawAllCells then HK:RedrawAllCells() end
  end
end

-- shots 1 to 3: the frames at one fixed spot just right of the screen's center,
-- the same for every world shot, whatever spot yours live in. Offsets are divided by the frames'
-- own scale (1.5 on the five-player shots) so the top-left corner lands on the same pixel.
-- the window shots don't need your character: the camera goes to first person (zoomed all the way
-- in, the game stops drawing you), and back to your own zoom for the frames shots and at the end
local savedZoom
local function firstPerson(on)
  if on and not savedZoom then
    savedZoom = GetCameraZoom and GetCameraZoom() or 0
    pcall(CameraZoomIn, 50)
  elseif not on and savedZoom then
    pcall(CameraZoomOut, savedZoom)
    savedZoom = nil
  end
end

-- x: how far right of the screen's center the frames start (your character stands in the center),
-- in interface units; one value per scene so each framing can be tuned on its own
local WORLD_X = { hero = 320, raid = 320, quickbuff = 320, video = 200, welcome = 320 }
-- y: how far above the screen's center their top edge sits (lower = level with a character seen
-- from further away)
local WORLD_Y = { hero = 150, raid = 150, quickbuff = 150, video = 150, welcome = 150 }
local function placeWorld(scene)
  firstPerson(false)
  if not HK.anchor then return end
  local k = HK.anchor:GetScale()
  HK.anchor:ClearAllPoints()
  HK.anchor:SetPoint("TOPLEFT", UIParent, "CENTER", (WORLD_X[scene] or 200) / k, (WORLD_Y[scene] or 150) / k)
  previewMoved = true -- stop() puts them back
end

-- shots 4 to 9: the setup window centered on the screen (or, with the preview, the two together),
-- the same every session, so captures line up. Your own spot comes back when the sequence ends.
local savedWindowPoint
local function placeWindow(on)
  local cfg = _G.HealKitConfig
  if not cfg then return end
  if on then
    if not savedWindowPoint then savedWindowPoint = { cfg:GetPoint(1) } end
    -- centered on the screen, side tabs included (the Layout and Display shots then make room
    -- for the preview, see fitPreview)
    cfg:ClearAllPoints()
    cfg:SetPoint("TOPLEFT", UIParent, "CENTER", -120 / cfg:GetScale(), 300 / cfg:GetScale())
    local c = cfg:GetEffectiveScale()
    local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale()
    local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale()
    local width = windowWidth(cfg) -- measured while it still has a spot
    cfg:ClearAllPoints()
    cfg:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (screenW - width) / 2 / c,
      (screenH + cfg:GetHeight() * c) / 2 / c)
  elseif savedWindowPoint and savedWindowPoint[1] then
    cfg:ClearAllPoints()
    cfg:SetPoint(unpack(savedWindowPoint))
    savedWindowPoint = nil
  end
end

local savedChoice -- the Layout/Display preview size you had before shots 7-8 changed it
local savedPercent -- the Display shot turns Health % on for the picture; your setting comes back
local savedFsr -- the Details shot turns the five-second rule on for the picture; yours comes back
local savedColors -- the "by health" raid shot colors the bars by health for the picture; yours comes back
local function stop()
  if lifted then lift(false) end -- back under the interface before anything is rescaled
  -- the frames and Quick Buff come back (window shots hide them); the Move bar at the very end.
  -- No Move bar between shots: the first login shows it and the Elwynn shots come after
  if HK.handle then HK.handle:Hide() end
  if _G.HealKitAnchor then _G.HealKitAnchor:SetAlpha(1) end
  if _G.HealKitBuffButton then _G.HealKitBuffButton:SetAlpha(1) end
  if savedPercent then HK.db.healthText = savedPercent savedPercent = nil end
  if savedFsr ~= nil then HK.db.fiveSecondRule = savedFsr savedFsr = nil end
  if savedColors ~= nil then HK.db.classColors = savedColors savedColors = nil end
  stageCast(false)
  if savedChoice then HK.previewChoice = savedChoice.v savedChoice = nil end
  videoStop()
  fakeSetup(false)
  placePreview(false)
  HK.showcaseBuffs = nil
  if HK.showcasePerGroup then
    HK.showcasePerGroup = nil
    if HK.SyncSettingsPages then HK:SyncSettingsPages() end
  end
  if HK.ShowcasePaladin and HK.showcasePaladin then HK.ShowcasePaladin(false) end
  if welcomeShown then HK:ShowcaseWelcome(false) welcomeShown = nil end
  setScale(nil)
  HK.showcaseNoBuff = nil
  HK:ShowcaseBuff(false)
  HK:SetSampleAuras(false)
  HK:SetPlainPreview(true)
  HK:SetPreview(0)
end

-- every store shot and the video: Health % off for the picture (numbers on every frame only add
-- clutter); stop() puts your setting back.
local function percentOff()
  savedPercent = HK.db.healthText
  HK.db.healthText = "off"
  HK:Layout()
end

-- shots 1-2 are mid-fight: no Quick Buff and no missing-buff marks (stop() brings them back)
local function noBuff()
  HK.showcaseNoBuff = true
  HK:RefreshBuffs()
end

local function window(tab, size)
  stop()
  if size then
    savedChoice = { v = HK.previewChoice }
    HK.previewChoice = size
  end
  local _, cls = UnitClass("player")
  if tab == 4 and cls == "PRIEST" then HK.showcaseBuffs = true end -- a level 60 priest's Buffs tab (the 4th tab)
  HK:ShowConfigTab(tab)
  placeWindow(true)
  firstPerson(true)
  -- the window shots are about the window: no Move bar, no Quick Buff, and your own frames hidden
  -- (the Layout and Display shots keep the preview's stand-ins, which live on the same anchor)
  if HK.handle then HK.handle:Hide() end
  if _G.HealKitBuffButton then _G.HealKitBuffButton:SetAlpha(0) end
  if not size and _G.HealKitAnchor then _G.HealKitAnchor:SetAlpha(0) end
  -- closing the window (not Alt+Z) ends the Buffs make-believe too, like the Healing tab's
  local cfg = _G.HealKitConfig
  if cfg and not cfg.hkShotHideHook then
    cfg.hkShotHideHook = true
    cfg:HookScript("OnHide", function(self)
      if self:IsShown() then return end
      HK.showcaseBuffs = nil
      if HK.showcasePaladin then HK.ShowcasePaladin(false) end
    end)
  end
  if tab == 1 then fakeSetup(true) end
  if size then placePreview(true) end
end

-- where each shot is taken, so the light and backdrop match from one session to the next: the
-- frames shots outdoors in Elwynn Forest; the window shots (4-9), the first login (10) and the videos (11-12) in Tinker Town
local SHOTS -- (the list below)
-- where a shot is taken (set below, with the order)
local function shotPlace(n)
  return SHOTS[n] and SHOTS[n].place or "Tinker Town"
end

SHOTS = {
  { "Hero: five players mid-fight (aggro, overheal, a shield, dispels, out of range), you mid-cast (mana cost, five-second line). Press Alt+Z to hide the rest of the interface, capture, then Alt+Z again.",
    -- (no Quick Buff and no missing-buff marks: they only show out of combat, and this is mid-fight)
    function() stop(); showcase(5, 1.5); placeWorld("hero"); stageCast(true); percentOff(); noBuff() end },
  { "Raid: 20 players. Alt+Z, capture the whole block, Alt+Z again.",
    function() stop(); showcase(20); placeWorld("raid"); stageCast(true); percentOff(); noBuff() end },
  { "Quick Buff: five players with the Quick Buff line under them. Alt+Z, capture the frames and the button, Alt+Z again.",
    function() stop(); showcase(5, 1.5); placeWorld("quickbuff"); HK:ShowcaseBuff(true); stageCast(true); percentOff() end },
  -- (no plain Healing tab shot: the picker shot shows the same grid)
  { "Spell picker: |cff6ee26eright-click a slot|r (or click an empty one) to open the menu, then capture the window with the menu open.",
    function() window(1) end },
  { "Keys menu: |cff6ee26eclick Keys|r (above the grid) to open its menu, then capture the window with the menu open.",
    function() window(1) end },
  -- 6 and 7: the window shows the Solo / Party / Raid bar, as with a layout per group
  -- size: Frames on Party, Details on Raid, so the two shots show both; display only
  -- (showcasePerGroup), your settings and layouts are untouched
  { "Frames tab, Layout section, party layout, 5-player preview: Solo / Party / Raid on top, on Party. Alt+Z, capture the window and the preview, Alt+Z again.",
    function()
      window(2, 5)
      if HK.ShowFramesSection then HK.ShowFramesSection(1) end
      HK.showcasePerGroup = "party"
      percentOff() -- the Frames shot is about size and arrangement: no Health %
      if HK.SyncSettingsPages then HK:SyncSettingsPages() end
      if HK.RefreshConfig then HK.RefreshConfig() end
    end },
  { "Frames tab, Icons section, raid layout, 20-player preview, Five-second rule on (its line drawn halfway on your frame). Alt+Z, capture the window and the preview, Alt+Z again.",
    function()
      window(2, 20) -- (its stop() would put your settings back, so they're changed after)
      if HK.ShowFramesSection then HK.ShowFramesSection(5) end
      HK.showcasePerGroup = "raid20"
      percentOff() -- no Health % in any store shot, it only adds clutter; the
      -- dropdown still shows the option, at Off
      savedFsr = HK.db.fiveSecondRule and true or false
      HK.db.fiveSecondRule = true
      -- the line drawn still, about halfway, on your stand-in (no timing the capture)
      local me = videoMe()
      if me and not staged then staged = { me = me, mp = me.mp, cost = me.cost, fsr = me.fsr } me.fsr = 0.55 end
      if HK.SyncSettingsPages then HK:SyncSettingsPages() end
      if HK.RefreshConfig then HK.RefreshConfig() end
    end },
  { "Buffs tab: a level 60 priest's buffs and the Quick Buff key. Alt+Z, capture the window, Alt+Z again.",
    function() window(4) end },
  { "Buffs tab as a level 60 paladin: a blessing per class and per role. Alt+Z, capture the window, Alt+Z again.",
    function()
      window(4)
      HK.showcaseBuffs = true -- nothing on the page is saved
      if HK.ShowcasePaladin then HK.ShowcasePaladin(true) end
    end },
  -- 10, the first login, right before the video (both third person in Tinker Town): your own frame as a new player sees it, the welcome card beside it
  -- (your clicks) and the "Left-click to heal yourself" arrow; no stand-ins, no Quick Buff. Your
  -- real frame, so Show frames must be Always for Solo
  { "First login: your frame, the welcome card and the heal arrow. Third person, gnome in the middle (|cff6ee26ezoom out 3 to 4 notches|r). Alt+Z, capture, Alt+Z again. Don't click your frame (it ends the arrow).",
    function()
      stop(); HK:ShowConfigTab(nil); percentOff() -- (the window from shot 9 closes)
      welcomeShown = true
      -- a moment later: closing the window puts your own frame spot and the Move bar back (and,
      -- with a layout per group size, switches layouts), so the scene is set up after that
      C_Timer.After(0.2, function()
        if not welcomeShown then return end
        placeWorld("welcome")
        if _G.HealKitBuffButton then _G.HealKitBuffButton:SetAlpha(0) end
        local cell = HK.partyCells and HK.partyCells[1]
        if not (cell and cell:IsVisible()) and UIParent:IsShown() then
          HK:Print("your frame isn't showing: set Show frames to Always (Frames tab, Solo).")
        end
        if lifted then liftWelcome(true) else HK:ShowcaseWelcome(true) end
        if HK.handle then HK.handle:Show() end
      end)
    end },
  { "Video: your frame starts hurt and shows your missing buffs. Alt+Z, |cff6ee26erecord, buff yourself|r (marks go, mana drops, five-second line), then |cff6ee26eclick a heal on your frame|r: its cost shows on your mana while you cast, the bar fills when it lands. Start over: Back, then Next.",
    function() stop(); showcase(5, 1.5); placeWorld("video"); videoStart(); percentOff() end },
  -- 12, not a store image: the same story in a 20-player raid (the party view reads like Blizzard's own
  -- party frames, the raid view shows these are full raid frames)
  { "Raid video: 20 players. Alt+Z, |cff6ee26erecord, then click heals on a few hurt frames|r: each one shows the heal coming and fills up. No Quick Buff in this one. Start over: Back, then Next.",
    function() stop(); showcase(20); placeWorld("raid"); videoStart(); percentOff(); noBuff()
      C_Timer.After(0.05, fillScreen) C_Timer.After(0.1, simStart) end },
  -- 13: the borderless look, the 20-player raid filling the screen, first
  -- person in Elwynn like the "raid up close" store image; Bronze trim Off for the picture only
  { "Borderless raid: 20 players up close, Bronze trim Off. Elwynn Forest, |cff6ee26efirst person|r. Alt+Z, capture the block, Alt+Z again.",
    function()
      stop()
      HK.db.trimBrightness, HK.db.spacing = 0, 3 -- (on top of the defaults: borderless, a small gap; at 1 the glows run into neighbors)
      showcase(20); placeWorld("raid"); firstPerson(true); stageCast(true); percentOff(); noBuff()
      C_Timer.After(0.05, fillScreen)
    end },
  -- 14: a macro's tooltip in plain words, on the staged Healing grid
  { "Macro tooltip: |cff6ee26ehover the Ctrl / Mouse 4 slot|r (Emergency) and capture the window with its tooltip showing (no Alt+Z: the tooltip needs the interface).",
    function() window(1) end },
  -- 15: the 20-player raid with Health color By health, like shot 2
  { "Raid by health: 20 players, bars colored by health (green to red). Elwynn Forest. Alt+Z, capture the whole block, Alt+Z again.",
    function()
      stop()
      savedColors = HK.db.classColors
      HK.db.classColors = "health"
      showcase(20); placeWorld("raid"); stageCast(true); percentOff(); noBuff()
    end },
}

-- the order you take them in: every Tinker Town shot, then every Elwynn Forest one, so each place
-- is one run. The numbers above are the shots' ids; the comments use them.
do
  local ELWYNN, TINKER = "Elwynn Forest", "Tinker Town"
  local order = { -- (Tinker Town first: the order the shots are usually taken in)
    { 4, TINKER }, { 5, TINKER }, { 14, TINKER }, -- the Healing tab: spell picker, Keys menu, macro tooltip
    { 6, TINKER }, { 7, TINKER }, { 8, TINKER }, { 9, TINKER }, -- Frames, Details, Buffs, paladin
    { 10, TINKER }, { 11, TINKER }, { 12, TINKER }, -- first login, then the two videos
    { 1, ELWYNN }, { 2, ELWYNN }, { 3, ELWYNN }, { 15, ELWYNN }, { 13, ELWYNN }, -- hero, raid, Quick Buff, raid by health, borderless
  }
  local byPlace = {}
  for i, o in ipairs(order) do
    byPlace[i] = SHOTS[o[1]]
    byPlace[i].place = o[2]
  end
  SHOTS = byPlace
end

-- a small panel while the sequence runs: which shot, what to capture, Back / Next / Stop, so
-- nothing needs typing. It stays up through Alt+Z (no parent) and sits top left, outside every crop;
-- what you do with your hands (right-click, hover, record) is in green.
local panel
-- G goes to the next shot while the sequence runs (it works with the interface hidden, Alt+Z);
-- G gets its usual job back when the sequence ends
local nextKey = CreateFrame("Button", "HealKitShotNextKey", UIParent)
nextKey:SetScript("OnClick", function() HK:Shot() end)
local function bindNextKey(on)
  if InCombatLockdown() then return end
  ClearOverrideBindings(nextKey)
  if on then SetOverrideBindingClick(nextKey, true, "G", "HealKitShotNextKey") end
end

local function updatePanel()
  if current < 1 then
    if panel then panel:Hide() end
    bindNextKey(false)
    return
  end
  bindNextKey(true)
  if not panel then
    -- (no parent: it stays up through Alt+Z, so the step is still there to read; top left, outside
    -- every crop box, so it never reaches a store image. UIParent's scale by hand)
    panel = CreateFrame("Frame", "HealKitShotPanel")
    panel:SetScale(UIParent:GetEffectiveScale())
    panel:SetSize(320, 118)
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -140)
    panel:SetFrameStrata("DIALOG")
    HK:AddTrim(panel, 0.85)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 12, -10)
    panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.text:SetPoint("TOPLEFT", 12, -28)
    panel.text:SetPoint("RIGHT", -12, 0)
    panel.text:SetJustifyH("LEFT")
    panel.text:SetSpacing(2)
    local function button(label, x, width, onClick)
      local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
      b:SetSize(width, 22)
      b:SetPoint("BOTTOMLEFT", x, 10)
      b:SetText(label)
      b:SetScript("OnClick", onClick)
      return b
    end
    panel.back = button("< Back", 12, 80, function() HK:Shot(tostring(current > 1 and current - 1 or #SHOTS)) end)
    panel.next = button("Next >", 98, 80, function() HK:Shot() end)
    button("Stop", 228, 80, function() HK:Shot("off") end)
  end
  panel.title:SetText(("Screenshot %d of %d: %s"):format(current, #SHOTS, shotPlace(current)))
  panel.text:SetText(SHOTS[current][1] .. "  |cff9d9d9d(G: next)|r")
  panel.next:SetText("Next >")
  panel:Show()
end

-- names and nameplates off while the sequence runs (a mob's red name or a passer-by's plate would
-- end up in the world shots); your settings come back when it ends. Kept in the saved settings, so
-- a /reload mid-sequence still gets them back (see the login check below).
local NAME_CVARS = { "nameplateShowEnemies", "nameplateShowFriends", "UnitNameNPC",
  "UnitNameEnemyPlayerName", "UnitNameFriendlyPlayerName", "UnitNameEnemyGuardianName",
  "UnitNameFriendlyGuardianName", "UnitNameOwn",
  -- pets, totems and minions have their own name settings; settings a
  -- client doesn't have are skipped
  "UnitNameFriendlyPetName", "UnitNameEnemyPetName", "UnitNameFriendlyTotemName", "UnitNameEnemyTotemName",
  "UnitNameFriendlyMinionName", "UnitNameEnemyMinionName", "UnitNameNonCombatCreatureName" }
local function getCVar(k) local ok, v = pcall(C_CVar.GetCVar, k) return ok and v or nil end
local function setCVar(k, v) pcall(C_CVar.SetCVar, k, v) end
local function hideNames(on)
  if InCombatLockdown() or not HK.db then return end
  if on and not HK.db.shotNames then
    local saved = {}
    for _, k in ipairs(NAME_CVARS) do
      local v = getCVar(k)
      if v ~= nil then saved[k] = v setCVar(k, "0") end
    end
    HK.db.shotNames = saved
  elseif not on and HK.db.shotNames then
    for k, v in pairs(HK.db.shotNames) do setCVar(k, v) end
    HK.db.shotNames = nil
  end
end
-- every shot uses HealKit's default look (sizes, trim, glows, text: the Frames and Details
-- settings, not where your frames sit), so the store images match whatever you play with; yours
-- are kept in the settings while the sequence runs and come back when it ends
local function defaultLook(on)
  if not HK.db then return end
  if on then
    if not HK.db.shotLook then
      local saved = {}
      for _, k in ipairs(HK.LAYOUT_KEYS) do
        if k ~= "point" then saved[k] = HK.db[k] end
      end
      HK.db.shotLook = saved
    end
    for _, k in ipairs(HK.LAYOUT_KEYS) do
      local v = HK.LAYOUT_DEFAULTS[k]
      if v == nil then v = HK.SETTING_DEFAULTS[k] end
      if k ~= "point" and v ~= nil then HK.db[k] = v end
      if k == "groupsAcross" then HK.db[k] = nil end -- (no default of its own: unset is the default)
    end
  elseif HK.db.shotLook then
    for k, v in pairs(HK.db.shotLook) do HK.db[k] = v end
    HK.db.shotLook = nil
  end
end
local namesLogin = CreateFrame("Frame")
namesLogin:RegisterEvent("PLAYER_ENTERING_WORLD")
namesLogin:SetScript("OnEvent", function(self)
  if current < 1 then hideNames(false) defaultLook(false) end -- left over from a sequence a /reload cut short
  self:UnregisterAllEvents()
end)

function HK:Shot(arg)
  if InCombatLockdown() then self:Print("screenshots after the fight.") return end
  if arg == "off" then
    current = 0
    HK.shotActive = nil
    stop() -- (the shot's own saves first: they hold defaults, yours come back next)
    defaultLook(false)
    HK:Layout()
    firstPerson(false)
    HK:ShowConfigTab(nil)
    placeWindow(false)
    if HK.handle and _G.HealKitConfig and _G.HealKitConfig:IsShown() then HK.handle:Show() end
    hideNames(false)
    updatePanel()
    self:Print("screenshot sequence off.")
    return
  end
  local n = tonumber(arg) or current + 1
  -- Next (or G) on the last shot goes round to the first; only Stop ends the sequence
  if not arg and n > #SHOTS then n = 1 end
  if n > #SHOTS then
    current = 0
    HK.shotActive = nil
    stop() -- (the shot's own saves first: they hold defaults, yours come back next)
    defaultLook(false)
    HK:Layout()
    firstPerson(false)
    HK:ShowConfigTab(nil)
    placeWindow(false)
    if HK.handle and _G.HealKitConfig and _G.HealKitConfig:IsShown() then HK.handle:Show() end
    hideNames(false)
    updatePanel()
    self:Print("screenshot sequence done.")
    return
  end
  current = math.max(1, n)
  HK.shotActive = true -- no hint bubbles over the shots
  HK:HideHint()
  hideNames(true)
  defaultLook(true) -- (each shot from the defaults: shot 13 changes two of them)
  local shot = SHOTS[current]
  shot[2]()
  -- the interface is hidden (Alt+Z): this shot's frames and window go above it too
  if not UIParent:IsShown() then lift(true) end
  updatePanel()
  self:Print(("shot %d of %d (%s): %s"):format(current, #SHOTS, shotPlace(current), shot[1]))
end

-- after a fight during a shot: frames still lifted off a now-visible interface go back under it,
-- and the shot that combat paused (the preview stops in combat) is set up again
local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", function()
  if lifted and UIParent:IsShown() then lift(false) end
  if current >= 1 and SHOTS[current] then
    SHOTS[current][2]()
    updatePanel()
  end
end)
