-- HealKit frames, part 4 of 5: cells: building each frame, what it shows, the update loop and events.
-- Shared helpers come from the earlier Frame files through HK.F (see FrameArt.lua).
local _, HK = ...
local F = HK.F
local issecret = F.issecret
local L = F.L
local EDGE = F.EDGE
local EDGE_COLOR = F.EDGE_COLOR
local T = F.T
local MAX_BUFFS = F.MAX_BUFFS
local MAX_DEBUFFS = F.MAX_DEBUFFS
local MAX_MISSING = F.MAX_MISSING
local BUFF_FILTER = F.BUFF_FILTER
local DEBUFF_FILTER = F.DEBUFF_FILTER
local DISPEL_ICON = F.DISPEL_ICON
local fakeDispelType = F.fakeDispelType
local FLAT = F.FLAT
local MANA_COLOR = F.MANA_COLOR
local LOW_MANA_COLOR = { 0.78, 0.2, 0.1 } -- the mana bar below the Low mana level
local DIM = F.DIM
local LIGHT_STRIP = F.LIGHT_STRIP
local LIGHT_JOINT = F.LIGHT_JOINT
local tintTrim = F.tintTrim
local SHINE = F.SHINE
local buildTrim = F.buildTrim
local buildNotches = F.buildNotches
local addSheen = F.addSheen
local updateCenter = F.updateCenter
local setBar = F.setBar
local makeHalo = F.makeHalo
local OVERHEAL_LOOK = F.OVERHEAL_LOOK
local POWER = F.POWER
local FAKE_POWER = F.FAKE_POWER
local nameHash = F.nameHash
local fakeHealth = F.fakeHealth
local fakeIdentity = F.fakeIdentity
local setPrediction = F.setPrediction
local cutIcon = F.cutIcon
local createIcon = F.createIcon
local fillIcons = F.fillIcons
local SAMPLE_BUFFS_HOT = F.SAMPLE_BUFFS_HOT
local SAMPLE_BUFFS = F.SAMPLE_BUFFS
local SAMPLE_DEBUFFS = F.SAMPLE_DEBUFFS
local fillSamples = F.fillSamples
local buffCandidates = F.buffCandidates
local resetCandidates = F.resetCandidates
local sizeSlots = F.sizeSlots

local appliedKey -- (the slots' key last applied)
-- frames waiting for their slots: built 1 per frame (a frame's corners cost about 40 ms)
local slotQueue, queued = {}, {}
local slotDriver = CreateFrame("Frame")
slotDriver:Hide()
slotDriver:SetScript("OnUpdate", function(self)
  -- not in a fight (like RefreshAuraContainers): the queue waits for PLAYER_REGEN_ENABLED
  if InCombatLockdown() then self:Hide() return end
  for _ = 1, 1 do
    local b = table.remove(slotQueue, 1)
    if not b then self:Hide() return end
    queued[b] = nil
    HK:EnsureSlots(b)
    if HK.MarkAuras then HK.MarkAuras(b) end
  end
end)
slotDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
slotDriver:SetScript("OnEvent", function(self) if #slotQueue > 0 then self:Show() end end)
function HK:QueueSlots(b)
  if b.hkSlots or b.hkSlotsTried or queued[b] then return end
  queued[b] = true
  slotQueue[#slotQueue + 1] = b
  slotDriver:Show()
end

function HK:RefreshAuraContainers(force)
  if InCombatLockdown() then
    self:Safe("auras", function() self:RefreshAuraContainers(true) end)
    return
  end
  local key = self.db.iconSize .. ":" .. self.db.dispelSize .. ":" .. tostring(T.on)
  if not force and key == appliedKey then return end
  appliedKey = key
  local candidates = buffCandidates()
  for _, b in ipairs(self.cells) do sizeSlots(b, candidates) end
end

-- the dispel icon has its own size slider (and its own Off), separate from buffs and debuffs
function HK:DispelSize()
  return math.max(self.db.dispelSize, 1)
end

local function useContainers(b, on)
  -- the dispel corner also carries the dispel glow, so it runs while either one is on
  local iconsOn, dispelOn = HK.db.iconSize > 0, HK.db.dispelSize > 0 or HK.db.dispelGlow > 0
  -- an enemy on the target frame: your own buffs and debuffs only (your damage over time
  -- on it); the dispel corner and its glow, and the other players' debuffs, are for your group
  local enemy = on and b.isTarget and not b.fake and HK:IsEnemy(b.unit)
  -- your own debuffs (Weakened Soul) have a row of their own after the enemy debuffs: shown with the
  -- Debuffs size on, whatever "Show only the ones you can dispel" (enemy debuffs) says
  local ownOn = HK.db.dispelSize > 0
  for _, box in ipairs(b.auraBoxes) do
    if box then
      local wanted = iconsOn
      if box == b.dispelBox then wanted = dispelOn and not enemy
      elseif box == b.importantBox then
        wanted = HK.db.dispelSize > 0 and not HK.db.onlyDispellable and not enemy
      elseif box == b.ownBox then
        wanted = ownOn
        -- (the enemy row off: your own debuffs move up to the dispel icon, the hidden row's last
        -- icons out of the way)
        if HK.PlaceOwnBox and b.hkOwnAfterEnemy ~= HK:OwnAfterEnemy(b) then HK:PlaceOwnBox(b) end
      elseif box == b.defBox then wanted = iconsOn and not enemy
      elseif box == b.barBox then wanted = HK.db.dispelColor == "bar" and not enemy end
      -- (pcall: a target switching between friend and enemy mid-fight shows or hides the dispel
      -- and enemy rows in combat; the game's aura containers may refuse that)
      if on and wanted then
        if box:GetUnit() ~= b.unit then pcall(box.SetUnit, box, b.unit) end
        pcall(box.Show, box)
      else
        pcall(box.Hide, box)
      end
    end
  end
end

function HK:UpdateAuras(b)
  if b.defSample then b.defSample:Hide() end
  if b.fake and self.plainPreview then
    useContainers(b, false)
    self:ImportantSample(b, nil)
    for _, icon in ipairs(b.buffs) do icon:Hide() end
    for _, icon in ipairs(b.debuffs) do icon:Hide() end
    return
  end
  -- the screenshot mode's stand-in for you wears your real HoTs (Showcase.lua sets realAuras)
  local real = b.fake and b.fake[4] and b.fake[4].realAuras
  local wantNative = real or not (b.fake and self.sampleAuras)
  if wantNative and not b.hkSlots and not b.fake then self:QueueSlots(b) end
  if wantNative and b.fake and not b.hkSlots and not InCombatLockdown() then self:EnsureSlots(b) end
  local native = b.buffBox and wantNative
  useContainers(b, native)
  if not (b.fake and self.sampleAuras and not real) then self:ImportantSample(b, nil) end
  if native then
    for _, icon in ipairs(b.buffs) do icon:Hide() end
    for _, icon in ipairs(b.debuffs) do icon:Hide() end
    return
  end
  -- (before the Off return below: "Your buffs" Off doesn't touch the enemy row)
  if b.fake and self.sampleAuras and not real then self:ImportantSample(b, (b.fake[4] or {}).imp) end
  if self.db.iconSize == 0 then
    for _, icon in ipairs(b.buffs) do icon:Hide() end
    for _, icon in ipairs(b.debuffs) do icon:Hide() end
    return
  end
  if b.fake and self.sampleAuras and not real then
    local show = b.fake[4] or {}
    local oath = b.fake[3] == "TANK" and HK.OathOnPreview and HK:OathOnPreview()
    fillSamples(b.buffs, oath and HK.OATH_SAMPLES or show.hot and SAMPLE_BUFFS_HOT or SAMPLE_BUFFS,
      (show.bf or 0) + (oath and 1 or 0))
    fillSamples(b.debuffs, SAMPLE_DEBUFFS, show.db or 0)
    HK:PlaceOwnDebuffs(b)
    if show.def then
      b.defSample.tex:SetTexture("Interface\\Icons\\" .. show.def)
      b.defSample.hkSpell = HK.SAMPLE_SPELLS[show.def]
      HK:IconMouse(b.defSample)
      b.defSample.cd:Clear()
      b.defSample:Show()
    else
      b.defSample:Hide()
    end
    return
  end
  fillIcons(b.buffs, b.unit, BUFF_FILTER, true)
  fillIcons(b.debuffs, b.unit, DEBUFF_FILTER, false)
  HK:PlaceOwnDebuffs(b)
end

local function onEnter(self)
  self.hl:Show()
  -- the game's player tooltip (name, level, class): Always, Out of combat or Off (Healing tab,
  -- Player tooltip)
  local mode = HK.db and HK.db.unitTooltip or "always"
  if mode == "always" or (mode == "ooc" and not InCombatLockdown()) then
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    GameTooltip:SetUnit(self.unit)
    GameTooltip:Show()
  end
  HK:ShowBindingCard(self)
end

local function onLeave(self)
  self.hl:Hide()
  -- (only ours: with the tooltip off, another one may be up)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  HK:HideBindingCard()
end

local function createCell(parent, name, unit, fake)
  local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
  b.unit, b.fake = unit, fake
  b:SetAttribute("unit", unit)
  b:RegisterForClicks("AnyDown")
  -- act on the press whatever the "cast on key down" setting says (the frame only hears presses)
  b:SetAttribute("useOnKeyDown", true)
  if not fake and HK.WatchHoTPress then HK:WatchHoTPress(b) end
  if not fake and HK.LedgerWatch then HK:LedgerWatch(b) end
  -- the game's ping (the Ping key, or holding it for the ping wheel) on a frame pings that player,
  -- as on Blizzard's own group frames: the ping system looks for frames with this attribute and asks
  -- the mixin whose frame it is (its unit)
  if not fake and PingableType_UnitFrameMixin and Mixin then
    Mixin(b, PingableType_UnitFrameMixin)
    b:SetAttribute("ping-receiver", true)
  end
  b:SetScript("OnEnter", onEnter)
  b:SetScript("OnLeave", onLeave)
  -- (after the two scripts above: SetScript would drop its hooks)
  if not fake and HK.DebugWatchCell then HK:DebugWatchCell(b) end

  -- everything visual lives on a plain child frame, so range fading never touches the secure button
  local c = CreateFrame("Frame", nil, b)
  c:SetAllPoints()
  -- Blizzard's bronze trim around each frame (see TRIM), a dark backing under the bars
  local fillTex = c:CreateTexture(nil, "BACKGROUND")
  fillTex:SetColorTexture(0, 0, 0, 0.7)
  fillTex:SetPoint("TOPLEFT", T.inset - 1, -(T.inset - 1))
  fillTex:SetPoint("BOTTOMRIGHT", -(T.inset - 1), T.inset - 1)
  b.fillTex = fillTex -- (placed again in styleCell: it fills the frame with the trim Off)
  buildTrim(b, c)
  -- where the five-second rule lights up: the divider's gold line (placed in styleCell)
  local divider = c:CreateTexture(nil, "BORDER")
  divider:SetColorTexture(0, 0, 0, 0)
  b.divider = divider
  b.content = c

  -- sizes and positions that follow the Layout settings are set in styleCell()
  local health = CreateFrame("StatusBar", nil, c)
  health:SetStatusBarTexture(FLAT)
  local hbg = health:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(0.08, 0.08, 0.08, 0.9)
  b.health = health

  local mana = CreateFrame("StatusBar", nil, c)
  mana:SetPoint("BOTTOMLEFT", T.inset, T.inset)
  mana:SetPoint("BOTTOMRIGHT", -T.inset, T.inset)
  mana:SetStatusBarTexture(FLAT)
  local mbg = mana:CreateTexture(nil, "BACKGROUND")
  mbg:SetAllPoints()
  mbg:SetColorTexture(0.08, 0.08, 0.08, 0.9)
  local manaSheen = CreateFrame("Frame", nil, mana)
  manaSheen:SetAllPoints()
  addSheen(manaSheen)
  b.mana = mana

  -- mana cost prediction (your own frame): while you cast, the part of your mana the spell will
  -- spend shows lighter at the end of the bar, like Blizzard's player frame. A reverse-fill bar
  -- pinned to the fill's right edge, so the cost needs no math on your (possibly hidden) mana.
  local cost = CreateFrame("StatusBar", nil, mana)
  cost:SetStatusBarTexture(FLAT)
  cost:SetReverseFill(true)
  cost:SetStatusBarColor(0.42, 0.58, 0.95, 0.75) -- a lighter mana blue at 75% (60% blended into the mana)
  cost:SetPoint("TOPRIGHT", mana:GetStatusBarTexture(), "TOPRIGHT")
  cost:SetPoint("BOTTOMRIGHT", mana:GetStatusBarTexture(), "BOTTOMRIGHT")
  mana:SetClipsChildren(true)
  cost:Hide()
  b.cost = cost

  -- low mana (Frames, Highlights): a red copy of the bar over it, its alpha from the game's curve
  -- on the hidden mana percent (LowMana.lua), so it shows only below the Low mana level
  local low = CreateFrame("StatusBar", nil, mana)
  low:SetAllPoints(mana)
  low:SetStatusBarTexture(FLAT)
  low:SetStatusBarColor(LOW_MANA_COLOR[1], LOW_MANA_COLOR[2], LOW_MANA_COLOR[3])
  low:SetFrameLevel(mana:GetFrameLevel() + 1)
  low:SetAlpha(0)
  cost:SetFrameLevel(low:GetFrameLevel() + 1)
  b.manaLow = low

  -- mana text (Details, Text): a number on the power bar, over the bar's neighbors so a thin bar
  -- still shows it whole (outside the health bar, which clips what it holds)
  local manaTextFrame = CreateFrame("Frame", nil, c)
  manaTextFrame:SetAllPoints(mana)
  manaTextFrame:SetFrameLevel(mana:GetFrameLevel() + 6)
  local manaText = manaTextFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  -- (half a unit up: numbers have no descenders, so the font's own centre sits them a touch low)
  manaText:SetPoint("CENTER", mana, "CENTER", 0, 0.5)
  manaText:SetTextColor(0.95, 0.95, 0.95)
  manaText:Hide()
  b.manaText = manaText

  -- the five-second rule (your own frame): after you spend mana, the divider between the bars
  -- lights up from left to right over 5 seconds; when it's lit to the end, spirit regen is back.
  -- The light follows the divider's brightest pixels, read from Blizzard's art (Media/LightStrip,
  -- LightJoint; tools/make_light.py): its two light rows, ending square one pixel short of the
  -- art's light at each end; added (ADD) in warm gold. It sits behind a
  -- window opening from the left (a clipping frame); callers size the sweep like the mana bar
  -- (SetWidth = mana width x progress), the window spans the whole divider
  local fsr = CreateFrame("Frame", nil, c)
  fsr:SetClipsChildren(true)
  fsr:SetPoint("TOPLEFT", b.trim.jL, "TOPLEFT")
  fsr:SetPoint("BOTTOMLEFT", b.trim.jL, "BOTTOMLEFT")
  b.fsrLights = {}
  -- each piece twice in plain gold under the added light: the light sits above the alert colors,
  -- and added light alone mixed with them (gold on aggro's red read pink); the plain copies cover
  -- what's under, so it stays gold over any color
  for _, k in ipairs({ "jL", "div", "jR" }) do
    for pass = 1, 3 do
      local lit = fsr:CreateTexture(nil, "ARTWORK", nil, pass)
      b.fsrLights[#b.fsrLights + 1] = lit
      if k == "div" then
        lit:SetTexture(LIGHT_STRIP)
        lit:SetTexCoord(0, 1, 0, 9 / 16)
      else
        lit:SetTexture(LIGHT_JOINT)
        if k == "jL" then lit:SetTexCoord(12 / 16, 0, 0, 9 / 16) else lit:SetTexCoord(0, 12 / 16, 0, 9 / 16) end
      end
      lit:SetAllPoints(b.trim[k])
      if pass < 3 then
        lit:SetVertexColor(0.85, 0.66, 0.3) -- (the base: a deeper gold, the light on top brightens it)
      else
        lit:SetVertexColor(1, 0.85, 0.45)
        lit:SetBlendMode("ADD")
      end
    end
  end
  -- Bronze trim Off: the art's end pieces start a few units in (their padding), so the light is a
  -- plain gold line over the thin divider instead, just inside the side borders (placeTrim)
  local flat = fsr:CreateTexture(nil, "ARTWORK")
  flat:SetTexture(FLAT)
  flat:SetPoint("TOPLEFT", b.edge.D, "TOPLEFT", EDGE, 0) -- (inside the side borders, not over them)
  flat:SetPoint("BOTTOMRIGHT", b.edge.D, "BOTTOMRIGHT", -EDGE, 0)
  flat:SetVertexColor(1, 0.85, 0.45)
  -- (painted, not added: solid gold over the alert colors too)
  flat:Hide()
  b.fsrFlat = flat
  local setWidth = fsr.SetWidth
  function fsr:SetWidth(w)
    local k = math.min(1, w / math.max(1, b.mana:GetWidth()))
    setWidth(self, math.max(0.01, k * b:GetWidth()))
  end
  fsr:Hide()
  b.fsr = fsr

  -- predicted healing: starts where the health fill ends, clipped at the bar's edge
  local inc = CreateFrame("StatusBar", nil, health)
  local fill = health:GetStatusBarTexture()
  inc:SetPoint("TOPLEFT", fill, "TOPRIGHT")
  inc:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
  inc:SetStatusBarTexture(FLAT)
  inc:SetStatusBarColor(0.35, 1, 0.35, 0.6)
  health:SetClipsChildren(true)
  b.inc = inc

  -- shield (Power Word: Shield...): the part that fills missing health comes right after the
  -- predicted heals, so you see what the bubble adds to their life; anything past the bar's edge
  -- is clipped. On someone at full health the glow at the right edge shows the shield instead.
  local shield = CreateFrame("StatusBar", nil, health)
  local incFill = inc:GetStatusBarTexture()
  shield:SetPoint("TOPLEFT", incFill, "TOPRIGHT")
  shield:SetPoint("BOTTOMLEFT", incFill, "BOTTOMRIGHT")
  -- Blizzard's own shield look: pale fill with tiled diagonal stripes on top
  shield:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Fill")
  shield:SetStatusBarColor(1, 1, 1, 1)
  local stripes = shield:CreateTexture(nil, "ARTWORK", nil, 1)
  stripes:SetAllPoints(shield:GetStatusBarTexture())
  stripes:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  stripes:SetHorizTile(true)
  stripes:SetVertTile(true)
  b.shield = shield

  -- your HoTs' healing still to come (HoTs.lua): last, after the shield, so its fade trails off
  -- into the empty bar (between the heal and the shield, the faded end would run into the shield's
  -- bright stripes with a hard edge). A shield that fills the bar pushes it out of sight.
  local hot = CreateFrame("StatusBar", nil, health)
  local shieldFill = shield:GetStatusBarTexture()
  hot:SetPoint("TOPLEFT", shieldFill, "TOPRIGHT")
  hot:SetPoint("BOTTOMLEFT", shieldFill, "BOTTOMRIGHT")
  hot:SetStatusBarTexture(FLAT)
  hot:SetMinMaxValues(0, 1)
  hot:SetValue(0)
  b.hot = hot
  HK:StyleHoT(b)

  -- Layers. The health bar clips its children (SetClipsChildren), and the game then draws the bar
  -- and everything inside it as one group at the bar's own level: a frame OUTSIDE it (even at a
  -- higher level number) draws over everything inside, icons included. So every glow that must sit
  -- under the icons lives inside the health bar, and frame levels only order things within it:
  --   barsTop      shield glow, overheal fades
  --   barsTop + 1  overheal edge lights (a shared level let the fades hide them)
  --   barsTop + 2  "top": name, status, icons; aura corners above that
  local barsTop = shield:GetFrameLevel() + 1

  -- Blizzard's overshield glow at the right edge, shown when the shield spills past full health
  -- (setGlow decides); same texture, offset and width as their raid frames, softer. Its bright
  -- line sits ~7 px into the image, so starting 7 px inside the edge puts the line on the edge.
  local glowGate = CreateFrame("Frame", nil, health)
  glowGate:SetAllPoints(health)
  glowGate:SetFrameLevel(barsTop)
  glowGate:SetAlpha(0)
  local glowSwitch = CreateFrame("StatusBar", nil, glowGate)
  glowSwitch:SetPoint("TOPLEFT", health, "TOPRIGHT", -7, 0)
  glowSwitch:SetPoint("BOTTOMLEFT", health, "BOTTOMRIGHT", -7, 0)
  glowSwitch:SetWidth(16)
  glowSwitch:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Overshield")
  glowSwitch:GetStatusBarTexture():SetBlendMode("ADD")
  glowSwitch:SetMinMaxValues(0, 1)
  glowSwitch:SetValue(0)
  b.glowGate, b.glowSwitch = glowGate, glowSwitch

  -- aggro: a soft glow just outside the frame, like the glow on Blizzard's portraits. Our own
  -- image (Media/Glow): brightest at the frame's edge, fading out over a few
  -- pixels. Nine-sliced, so the glow keeps its thickness on any frame size. Tinted with the
  -- game's threat color (orange gaining threat, red with aggro).
  -- on the frame's visual layer, not the clickable button: the game locks the button's own pieces in
  -- combat, so the halo's strength would only catch up after the fight
  local aggroGlow = makeHalo(b, c)
  HK:SetHalo(aggroGlow, HK:HaloStrength("aggro", HK.db.aggroGlow))
  b.aggroGlow = aggroGlow

  -- overheal steps (see overhealSteps and OVERHEAL_LOOK). Each step: a gate whose alpha is the
  -- step's hidden yes/no, holding a painted fade and the shield's edge light in the step color.
  -- - painted, not only added light: added light can't brighten a pale bar (white priest)
  -- - the fade is its own texture spanning an invisible status bar's fill: a status bar repaints
  --   its own fill in its bar color (erasing a gradient), and its fill is empty unless a heal is
  --   on the way (the "clamped" flag alone is also true at 0 incoming)
  -- - layers, all inside the health bar (see LAYERS above): fade, then light, then the icons
  b.overhealLevels = {}
  for i, step in ipairs(OVERHEAL_LOOK) do
    local color = step.color
    local gate = CreateFrame("Frame", nil, health)
    gate:SetAllPoints(health)
    gate:SetFrameLevel(barsTop)
    gate:SetAlpha(0)
    local sw = CreateFrame("StatusBar", nil, gate)
    sw:SetFrameLevel(barsTop)
    sw:SetPoint("TOPLEFT", health, "TOPRIGHT", -step.reach, 0)
    sw:SetPoint("BOTTOMLEFT", health, "BOTTOMRIGHT", -step.reach, 0)
    sw:SetWidth(step.reach)
    sw:SetStatusBarTexture(FLAT)
    sw:SetStatusBarColor(1, 1, 1, 0)
    sw:SetMinMaxValues(0, 1)
    sw:SetValue(0)
    local paint = gate:CreateTexture(nil, "OVERLAY")
    paint:SetPoint("TOPLEFT", sw:GetStatusBarTexture(), "TOPLEFT")
    paint:SetPoint("BOTTOMRIGHT", sw:GetStatusBarTexture(), "BOTTOMRIGHT")
    paint:SetColorTexture(1, 1, 1, 1)
    paint:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], 0),
      CreateColor(color[1], color[2], color[3], step.alpha))
    -- the same light as the shield's, in the same spot, tinted (the shield's stays white)
    local light = CreateFrame("StatusBar", nil, gate)
    light:SetFrameLevel(barsTop + 1)
    light:SetAllPoints(glowSwitch)
    light:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Overshield")
    light:GetStatusBarTexture():SetBlendMode("ADD")
    light:GetStatusBarTexture():SetDesaturated(true)
    light:SetStatusBarColor(color[1], color[2], color[3], step.light)
    light:SetMinMaxValues(0, 1)
    light:SetValue(0)
    b.overhealLevels[i] = { gate = gate, switch = sw, light = light, paint = paint }
  end
  HK:BuildOverhealLooks(b, c, health, barsTop)

  local sheenFrame = CreateFrame("Frame", nil, health)
  sheenFrame:SetAllPoints()
  sheenFrame:SetFrameLevel(barsTop)

  addSheen(sheenFrame)

  -- text, icons and hover highlight sit above both bars
  local top = CreateFrame("Frame", nil, health)
  top:SetAllPoints()
  top:SetFrameLevel(barsTop + 2)

  b.buffs, b.debuffs = {}, {}
  for i = 1, MAX_BUFFS do
    b.buffs[i] = createIcon(top, nil, top:GetFrameLevel() + 3)
  end
  for i = 1, MAX_DEBUFFS do
    b.debuffs[i] = createIcon(top, HK.OWN_DEBUFF_TRIM, top:GetFrameLevel() + 3)
  end
  -- (the preview's stand-ins on the level of the real icons they stand for: the game's buff and
  -- defensive rows sit 3 above the name, so the raid marker draws under both alike)
  b.defSample = createIcon(top, nil, top:GetFrameLevel() + 3) -- (the preview's big defensive, bottom right)
  -- the game's aura slots: real frames; preview stand-ins only once one needs them (UpdateAuras):
  -- they show HealKit's own sample icons, and building the slots costs ~18 ms and ~2 MB of garbage per
  -- frame
  -- every frame builds them when it first shows (QueueSlots: 2 per frame, so a raid forming is
  -- spread out): all ~90 real frames at once at login cost 1.6 s and ~180 MB of garbage
  b.top = top
  b.auraBoxes, b.dispelButtons = {}, {}

  -- preview only: a look-alike of the dispel icon (the real one is drawn by the game and can't
  -- show fake auras), with a border in Blizzard's debuff-type color
  if fake and fake[4] and (fake[4].dispel or fake[4].soloDispel) then
    local dispelType = fakeDispelType(fake[4].dispel or fake[4].soloDispel)
    local d = CreateFrame("Frame", nil, top)
    d:SetFrameLevel(top:GetFrameLevel() + 4) -- (above the sample debuffs, like the real row; before its trim is made)
    -- (Forever has no DebuffTypeColor table: Blizzard's standard type colors, so the preview's glow
    -- isn't brown for everything)
    local STD = { Magic = { r = 0.2, g = 0.6, b = 1 }, Curse = { r = 0.6, g = 0, b = 1 },
      Disease = { r = 0.6, g = 0.4, b = 0 }, Poison = { r = 0, g = 0.6, b = 0 } }
    local own = F.DISPEL_COLORS[dispelType]
    local color = own and { r = own[1], g = own[2], b = own[3] } or (DebuffTypeColor and DebuffTypeColor[dispelType]) or STD[dispelType]
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetAllPoints()
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    d.icon:SetTexture("Interface\\Icons\\" .. DISPEL_ICON[dispelType])
    cutIcon(d.icon)
    local _, pieces = HK:AddMiniTrim(d.icon, d, nil, nil, true) -- the small trim, tinted by type like the real one
    for _, tex in pairs(pieces) do
      tex:SetDesaturated(true)
      tex:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
    end
    b.sampleDispel = d
    -- its trim color on the level of the real one (just above the name, under the icons); its glow on
    -- the frame's base, like the real one
    local sh = CreateFrame("Frame", nil, b.content or b)
    sh:SetAllPoints(b)
    sh:SetFrameLevel(top:GetFrameLevel() + 1)
    -- and its glow, in the same color
    -- the dispel halo, in the type's color; on the frame's visual layer like the real one, so
    -- Opacity and Fade out of combat take it too
    local g = makeHalo(b, b.content)
    g:SetVertexColor(color and color.r or 0.6, color and color.g or 0.4, color and color.b or 0.2)
    b.sampleGlow = g
    -- the frame's trim in the type's color, like the real one (with the dispel glow on)
    b.sampleFrameTrim = HK:AddTrimOverlay(sh, b)
    b.sampleFrameShine = HK:AddTrimOverlay(sh, b, true)
    b.sampleFrameEdge = HK:AddEdgeOverlay(sh, b) -- (or the thin border's, Bronze trim Off)
    for _, set in ipairs({ b.sampleFrameTrim, b.sampleFrameShine, b.sampleFrameEdge }) do
      for _, tex in pairs(set) do
        tex:SetVertexColor(color and color.r or 0.6, color and color.g or 0.4, color and color.b or 0.2)
      end
    end
    for _, tex in pairs(b.sampleFrameShine) do tex:SetAlpha(SHINE) end
    -- and the health bar's fill in that color (Dispel bar)
    local tint
    b.sampleBarTint, tint = F.addBarTint(top, b)
    tint:SetVertexColor(color and color.r or 0.6, color and color.g or 0.4, color and color.b or 0.2)
  end

  -- out of combat: dimmed icons of the buffs you can give that this person is missing (BuffHelper),
  -- in a row from the bottom-right corner, on their own layer above the name and health text, icon
  -- and trim together like the aura icons (so a long health text never runs between the icon and its trim)
  local marks = CreateFrame("Frame", nil, top)
  marks:SetAllPoints()
  marks:SetFrameLevel(top:GetFrameLevel() + 3)
  b.missing = {}
  for i = 1, MAX_MISSING do
    local t = marks:CreateTexture(nil, "OVERLAY")
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t:SetDesaturated(true)
    -- dimmed by darkening, not fading: solid, so a long health text never shows through
    t:SetVertexColor(0.72, 0.72, 0.72)
    cutIcon(t)
    t:Hide()
    local trim = HK:AddMiniTrim(t, marks, nil, true)
    trim:Hide()
    -- hovering a mark names the buff they're missing (Icon info); clicks go to the frame underneath
    local hover = CreateFrame("Frame", nil, marks)
    hover:SetAllPoints(t)
    hover:Hide()
    hover:SetScript("OnEnter", function(self)
      local spell = t.hkIcon and HK.markSpell and HK.markSpell[t.hkIcon]
      if not spell then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetSpellByID(spell)
      GameTooltip:AddLine(L["Missing on this player. You can give it."], 1, 0.82, 0, true)
      GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    HK:IconMouse(hover)
    hooksecurefunc(t, "Show", function() trim:Show() hover:Show() end)
    hooksecurefunc(t, "Hide", function() trim:Hide() hover:Hide() end)
    hooksecurefunc(t, "SetShown", function(_, on) trim:SetShown(on) hover:SetShown(on) end)
    b.missing[i] = t
  end

  local nameFS = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameFS:SetPoint("LEFT", 3, 0)
  nameFS:SetPoint("RIGHT", -3, 0)
  nameFS:SetWordWrap(false)
  b.nameFS = nameFS

  -- center status: rez on the way, or summon pending / accepted / declined (Blizzard's raid icons)
  -- centered, above everything (the name included), and never dimmed with a dead or far-away frame
  local centerFrame = CreateFrame("Frame", nil, top)
  centerFrame:SetAllPoints(top)
  centerFrame:SetFrameLevel(top:GetFrameLevel() + 5)
  local center = centerFrame:CreateTexture(nil, "OVERLAY", nil, 7)
  center:SetPoint("CENTER")
  if center.SetIgnoreParentAlpha then center:SetIgnoreParentAlpha(true) end
  center:Hide()
  b.center = center
  -- the raid marker's layer: inside the health bar with the name and icons (a frame outside it draws
  -- over everything inside, icons included: see Layers above), just above the name, under the aura
  -- icons and missing buffs (if they touch, the icon you act on stays on top)
  b.crownFrame = CreateFrame("Frame", nil, top)
  b.crownFrame:SetAllPoints(b)
  b.crownFrame:SetFrameLevel(top:GetFrameLevel() + 1)
  -- the raid marker, in the ready check's spot (HK:UpdateMarker); the game's own sheet of marks. The
  -- ready check stays on the center layer, above everything, while it runs
  local marker = b.crownFrame:CreateTexture(nil, "OVERLAY", nil, 7)
  marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  marker:Hide()
  b.marker = marker
  -- (on the frame itself, under every icon: if they ever touch, the icon you act on stays on top)
  b.crown = top:CreateTexture(nil, "OVERLAY", nil, 5)
  b.crown:Hide()
  -- who they are: the role and class icons, top-left inside the frame
  b.roleTex = top:CreateTexture(nil, "OVERLAY", nil, 6)
  b.roleTex:Hide()
  -- (a small icon like the HoTs: cut corners, bronze mini trim; above the raid marker, under the aura icons)
  b.classTex = createIcon(top, nil, top:GetFrameLevel() + 2)
  b.job = top:CreateTexture(nil, "OVERLAY", nil, 5)
  b.job:Hide()
  b.idRow = { b.roleTex, b.classTex }
  b.groupMarks = { b.crown, b.job }

  local status = top:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  status:SetPoint("BOTTOM", 0, 1) -- placed with the name in the styling
  b.status = status
  -- optional (Display tab): health as a percentage, in the space the name leaves
  local pctBox = CreateFrame("Frame", nil, top) -- the free space it is centered in (see the styling)
  b.pctBox = pctBox
  local pctText = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pctText:SetTextColor(0.95, 0.95, 0.95) -- a touch softer than the name's pure white
  pctText:Hide()
  b.pctText = pctText

  local hl = top:CreateTexture(nil, "OVERLAY")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.12)
  hl:Hide()
  b.hl = hl
  buildNotches(b, top:GetFrameLevel() + 1)

  HK.cells[#HK.cells + 1] = b
  return b
end

-- health %: Blizzard's UnitHealthPercent scaled 0-100 by its own curve. The value can be secret in
-- combat, so it goes straight into the text (never compared or rounded by us); stand-ins in the
-- Display preview show their own made-up health instead
local healthTextSize
local hasPercent = UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100
-- the health text's size follows the name's (2 smaller, 8 at least; 10 with the name off), so the
-- two always look balanced
local function nameTextSize(b)
  local n = HK.db.fontSize
  return b.isPet and math.floor(n * 0.85 + 0.5) or n
end
healthTextSize = function(b)
  local n = nameTextSize(b)
  return n > 0 and math.max(n - 2, 8) or 10
end

-- missing health ("-354"), the other choice for the health text (Display tab).
-- Hidden in combat like all health, so
-- it goes straight into the text: from a heal-prediction calculator of its own, else
-- UnitHealthMissing (marked "allowed when untainted": may refuse addons, hence second).
local missingCalc
local function missingHealth(u)
  if missingCalc == nil then
    missingCalc = CreateUnitHealPredictionCalculator and CreateUnitHealPredictionCalculator() or false
  end
  if missingCalc and missingCalc.GetMissingHealth then
    local ok = pcall(missingCalc.ResetPredictedValues, missingCalc)
    ok = ok and pcall(UnitGetDetailedHealPrediction, u, "player", missingCalc)
    local okM, lost = pcall(missingCalc.GetMissingHealth, missingCalc)
    if ok and okM and lost ~= nil then return lost end
  end
  if UnitHealthMissing then
    local ok, lost = pcall(UnitHealthMissing, u, false)
    if ok then return lost end
  end
end
-- shown on every frame, full health too (hidden there, the frames look empty). Hiding
-- at full would work through a curve (0 -> 1, 0.995 -> 1, 1 -> 0) fed to SetAlpha.
local function setPercent(b, u, text, show)
  if HK.db.healthText == "off" or not hasPercent or text then b.pctText:Hide() return end
  local size = healthTextSize(b)
  if b.pctSize ~= size then -- changed in combat: the size now, the placement after the fight
    local font, _, flags = GameFontHighlightSmall:GetFont()
    b.pctText:SetFont(font, size, flags)
    b.pctSize = size
  end
  local ok
  local mode = HK.db.healthText
  local missing = mode == "missing"
  if show then
    local hp = fakeHealth(show, b.fake[1]) or 1
    -- (stand-ins: a made-up 4,000 health, their pets 2,000 like real pets with less)
    local max = b.isPet and 2000 or 4000
    if mode == "health" then
      ok = pcall(b.pctText.SetFormattedText, b.pctText, "%d", math.floor(hp * max + 0.5))
    elseif mode == "both" then
      ok = pcall(b.pctText.SetFormattedText, b.pctText, "%d (%d%%)", math.floor(hp * max + 0.5), math.floor(hp * 100 + 0.5))
    elseif missing then
      -- nothing shown at full health
      local lost = math.floor((1 - hp) * max + 0.5)
      ok = lost > 0 and pcall(b.pctText.SetFormattedText, b.pctText, "-%d", lost)
    else
      ok = pcall(b.pctText.SetFormattedText, b.pctText, "%d%%", math.floor(hp * 100 + 0.5))
    end
    b.pctText:SetAlpha(1)
  elseif missing then
    local lost = missingHealth(u)
    -- the game's own string helpers work on the hidden number: "" at zero, else "-354", so nothing
    -- shows at full health (a curve turned into an opacity doesn't hide the "-0")
    local SU = C_StringUtil
    if lost ~= nil and SU and SU.TruncateWhenZero and SU.WrapString then
      -- (each call on its own line: "a and pcall(...)" keeps only pcall's first result, the flag,
      -- and the text would come out empty)
      local okT, txt = pcall(SU.TruncateWhenZero, lost)
      local okW, out
      if okT then okW, out = pcall(SU.WrapString, txt, "-") end
      if okW then ok = pcall(b.pctText.SetText, b.pctText, out) end
    end
    if not ok and lost ~= nil then -- older clients: plain numbers
      ok = pcall(b.pctText.SetFormattedText, b.pctText, "-%.0f", lost)
    end
    b.pctText:SetAlpha(1)
  elseif mode == "health" or mode == "both" then
    -- current health: hidden in
    -- combat, so it goes straight into the text like the percent, never compared or rounded here
    local okH, hpNow = pcall(UnitHealth, u)
    if mode == "both" then
      local okP, p = pcall(UnitHealthPercent, u, false, CurveConstants.ScaleTo100)
      ok = okH and okP and (pcall(b.pctText.SetFormattedText, b.pctText, "%.0f (%.0f%%)", hpNow, p)
        or pcall(b.pctText.SetFormattedText, b.pctText, "%s (%s%%)", hpNow, p))
    else
      ok = okH and (pcall(b.pctText.SetFormattedText, b.pctText, "%.0f", hpNow)
        or pcall(b.pctText.SetFormattedText, b.pctText, "%s", hpNow))
    end
    b.pctText:SetAlpha(1)
  else
    local okP, p = pcall(UnitHealthPercent, u, true, CurveConstants.ScaleTo100)
    ok = okP and (pcall(b.pctText.SetFormattedText, b.pctText, "%.0f%%", p)
      or pcall(b.pctText.SetFormattedText, b.pctText, "%s%%", p))
    b.pctText:SetAlpha(1)
  end
  b.pctText:SetShown(ok and true or false)
end

-- the health bar's color: a pet's is its owner's mixed toward white; only health: a paler power bar
-- reads as another kind of power. (Out here, not a function made inside UpdateCell, which would make
-- a new one on every update of every frame)
-- the incoming heal and the HoT segment are green: on a green health bar (Green, By health near full,
-- a greenish class color) they'd vanish, so there they turn a lighter, more solid green
local INC_GREEN, INC_PALE = { 0.35, 1, 0.35, 0.6 }, { 0.55, 1, 0.6, 0.8 }
function HK:TintPrediction(b, onGreen)
  onGreen = onGreen and true or false
  if b.hkPredGreen == onGreen or not b.inc then return end
  b.hkPredGreen = onGreen
  local c = onGreen and INC_PALE or INC_GREEN
  b.inc:SetStatusBarColor(c[1], c[2], c[3], c[4])
  if b.hot and self.StyleHoT then self:StyleHoT(b) end
end
local function paint(b, pale, r, g, bl)
  b.health:SetStatusBarColor((r + (1 - r) * pale) * DIM, (g + (1 - g) * pale) * DIM, (bl + (1 - bl) * pale) * DIM)
  HK:TintPrediction(b, g > 0.5 and g > r * 1.2 and g > bl * 1.2)
end

-- Health color "By health": green at full, yellow at half, red when low. Health is secret
-- in combat, so the game turns it into a color itself (a color curve evaluated on UnitHealthPercent)
-- and the color goes straight to the bar: no math on it here, so the dimming and a pet's paleness
-- are built into the curve's points instead (one curve for players, one for pets)
-- (Blizzard's own breakpoints and its pure yellow and red, HealthBar_OnValueChanged; full health in
-- HealKit's green, so it looks like the Green choice at full; on HK: Frames.lua is at Lua's 200 locals)
HK.HEALTH_STOPS = { { 0, 1, 0, 0 }, { 0.5, 1, 1, 0 }, { 1, 0.1, 0.85, 0.2 } }
function HK:HealthCurve(pale)
  self.healthCurves = self.healthCurves or {}
  local key = pale > 0 and "pet" or "player"
  if self.healthCurves[key] == nil then
    local curve = false
    if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor then
      curve = C_CurveUtil.CreateColorCurve()
      for _, s in ipairs(HK.HEALTH_STOPS) do
        local function c(v) return (v + (1 - v) * pale) * DIM end
        curve:AddPoint(s[1], CreateColor(c(s[2]), c(s[3]), c(s[4]), 1))
      end
    end
    self.healthCurves[key] = curve
  end
  return self.healthCurves[key] or nil
end
-- paint a frame's health bar by its health; false if the game can't (then the caller uses green)
function HK:PaintByHealth(b, u, pale)
  -- the preview: its made-up health, the same the bar shows (the plain preview of the other tabs
  -- borrows your real health instead, so it goes the real way below)
  if b.fake and not HK.plainPreview then
    local p = fakeHealth(b.fake[4] or {}, b.fake[1]) or 1
    local lo, hi = HK.HEALTH_STOPS[1], HK.HEALTH_STOPS[3]
    for i = 1, #HK.HEALTH_STOPS - 1 do
      if p >= HK.HEALTH_STOPS[i][1] and p <= HK.HEALTH_STOPS[i + 1][1] then lo, hi = HK.HEALTH_STOPS[i], HK.HEALTH_STOPS[i + 1] end
    end
    local t = hi[1] > lo[1] and (p - lo[1]) / (hi[1] - lo[1]) or 0
    paint(b, pale, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t, lo[4] + (hi[4] - lo[4]) * t)
    return true
  end
  local curve = self:HealthCurve(pale)
  if not (curve and UnitHealthPercent) then return false end
  -- (false: the health the bar shows, not counting heals on the way: a frame at 30% with a big heal
  -- coming would read yellow over a short bar)
  local ok, color = pcall(UnitHealthPercent, u, false, curve)
  if not ok or type(color) ~= "table" or not color.GetRGB then return false end
  HK:TintPrediction(b, true) -- (the game picks the color from hidden health: the lighter green shows on all three)
  return pcall(b.health.SetStatusBarColor, b.health, color:GetRGB())
end

-- A frame's update, in parts, so each game event redraws only what it changed.
-- UpdateCell runs them all: a frame appearing, the group changing, the settings window, a safety pass.

-- its look: class color (offline gray), name and role
local function cellLook(b, u)
  local fakeName, fakeClass
  if b.fake then fakeName, fakeClass = fakeIdentity(b.fake) end
  local cls = fakeClass or select(2, UnitClass(u))
  -- a pet takes its OWNER's class (pet -> player, partypet2 -> party2, raidpet7 -> raid7; a pet's
  -- own class is the creature's, an Imp counts as a mage), drawn paler so it never reads as a player
  -- (colorCls: the stand-ins' power below still reads cls, "HUNTERPET" fills focus)
  local colorCls, pale = cls, 0
  if b.isPet then
    if b.fake then
      colorCls = cls and cls:gsub("PET$", "")
    else
      local owner = u == "pet" and "player" or u:gsub("pet", "")
      colorCls = select(2, UnitClass(owner))
    end
    pale = 0.35
  end
  local col = HK.db.classColors == true and not issecret(colorCls) and colorCls and RAID_CLASS_COLORS[colorCls]
  -- offline: a dark gray bar (dead = an empty dark bar, far away = faded), name and "Offline" readable
  local connected = UnitIsConnected(u)
  local offline = not b.fake and not issecret(connected) and connected == false
  -- your target can be a friendly NPC (Show your target): the classic green, not the class the game
  -- gives NPCs
  local isPlayer = b.isTarget and not b.fake and UnitIsPlayer(u)
  local npc = b.isTarget and not b.fake and not issecret(isPlayer) and not isPlayer
  -- an enemy on the target frame (Enemies too): the game's own reaction colors, like its
  -- target frame: red for hostile, yellow for neutral, gray once another player has tagged it
  local enemy = not b.fake and HK:IsEnemy(u)
  b.byHealth = HK.db.classColors == "health" and not npc and not offline and not enemy
  -- the name grays out too, like Blizzard's offline frame (the cell itself is never faded: see below).
  -- Name color Class color: a player's name in their class color (pets, NPCs and enemies stay white)
  local nameCol = HK.db.nameColor == "class" and not offline and not b.isPet and not npc and not enemy
    and not issecret(cls) and cls and RAID_CLASS_COLORS[cls]
  local gray = offline and 0.55 or 1
  b.hkNameR, b.hkNameG, b.hkNameB = nameCol and nameCol.r or gray, nameCol and nameCol.g or gray, nameCol and nameCol.b or gray
  b.nameFS:SetTextColor(b.hkNameR, b.hkNameG, b.hkNameB)
  if enemy then
    local okR, reaction = pcall(UnitReaction, u, "player")
    local okT, tapped = pcall(UnitIsTapDenied, u)
    if okT and not issecret(tapped) and tapped then
      paint(b, 0, 0.5, 0.5, 0.5)
    elseif okR and not issecret(reaction) and reaction == 4 then
      paint(b, 0, 0.9, 0.75, 0.1)
    else
      paint(b, 0, 0.8, 0.15, 0.1)
    end
  elseif offline then
    b.health:SetStatusBarColor(0.22, 0.22, 0.22) -- dark like Blizzard's offline frame; 0.4 reads as a dim priest
  elseif npc or not HK.db.classColors then
    paint(b, pale, 0.1, 0.85, 0.2) -- classic green, dimmed like the rest (paler for pets)
  elseif HK.db.classColors == "health" then
    -- (repainted on every health change, see cellHealth)
    if not HK:PaintByHealth(b, u, pale) then paint(b, pale, 0.1, 0.85, 0.2) end
  elseif col then
    paint(b, pale, col.r, col.g, col.b)
  else
    b.health:SetStatusBarColor(0.4, 0.4, 0.4)
  end

  local name = fakeName or UnitName(u)
  local fakeRole = b.fake and b.fake[3]
  if fakeRole and HK.preview == 1 then fakeRole = "NONE" end -- Solo: you, and nobody has a role solo
  -- who they are (role, class) top-left inside the frame, their place in the group (crown, main tank)
  -- on the trim just above it: players only
  local isPlayerUnit = b.fake or (not b.isPet and UnitIsPlayer(u))
  isPlayerUnit = isPlayerUnit and not issecret(isPlayerUnit)
  local lead, job
  if (HK.db.leaderIconSize or 0) > 0 and isPlayerUnit then
    if b.fake then
      local opts = b.fake[4] or {}
      lead = opts.leader and HK.preview ~= 1 and "leader"
      job = opts.job and HK.preview > 5 and opts.job -- (raids only, like the real ones)
    else
      local okL, isLead = pcall(UnitIsGroupLeader, u)
      local okA, isAssist = pcall(UnitIsGroupAssistant, u)
      if okL and not issecret(isLead) and isLead then lead = "leader"
      elseif okA and IsInRaid() and not issecret(isAssist) and isAssist then lead = "assist" end
      if IsInRaid() and GetPartyAssignment then
        local okT, isMT = pcall(GetPartyAssignment, "MAINTANK", u)
        local okM, isMA = pcall(GetPartyAssignment, "MAINASSIST", u)
        if okT and not issecret(isMT) and isMT then job = "MAINTANK"
        elseif okM and not issecret(isMA) and isMA then job = "MAINASSIST" end
      end
    end
  end
  if b.crown then
    local size = HK.db.leaderIconSize or 0
    if lead and b.crownKind ~= lead then
      if lead == "leader" then b.crown:SetAtlas("UI-HUD-UnitFrame-Player-Group-LeaderIcon")
      else b.crown:SetTexture("Interface\\GroupFrame\\UI-Group-AssistantIcon"); b.crown:SetTexCoord(0, 1, 0, 1) end
    end
    if job and b.jobKind ~= job then
      b.job:SetAtlas(job == "MAINTANK" and "RaidFrame-Icon-MainTank" or "RaidFrame-Icon-MainAssist")
    end
    b.crownKind, b.jobKind = lead, job
    b.crown:SetSize(size, size)
    b.job:SetSize(size, size)
    b.crown:SetShown(lead and true or false)
    b.job:SetShown(job and true or false)
  end
  -- in a fight, who they are (role, class, crown, main tank) steps back to half strength, so health
  -- and debuffs stand out; the target marker and the name stay as they are
  local okC, fighting = pcall(UnitAffectingCombat, "player")
  local idAlpha = (not b.fake and okC and not issecret(fighting) and fighting) and 0.5 or 1
  for _, tex in ipairs(b.idRow or {}) do tex:SetAlpha(idAlpha) end
  for _, tex in ipairs(b.groupMarks or {}) do tex:SetAlpha(idAlpha) end
  if b.roleTex then
    local rs, cs = HK.db.roleIconSize or 0, HK.db.classIconSize or 0
    local role = fakeRole or UnitGroupRolesAssigned(u)
    if issecret(role) then role = nil end
    -- (a hidden class counts as none: it can't go into the key or be compared)
    local iconCls = not issecret(cls) and cls or nil
    -- (rebuilt only when something in it changed: this runs on every update of the frame)
    local key = tostring(isPlayerUnit) .. tostring(role) .. tostring(iconCls) .. tostring(lead) .. tostring(job) .. rs .. ":" .. cs .. ":" .. (HK.db.leaderIconSize or 0)
    if key ~= b.idKey then
      b.idKey = key
      local hasRole = rs > 0 and isPlayerUnit and F.setRoleTexture(b.roleTex, role, rs)
      local hasClass = cs > 0 and isPlayerUnit and F.setClassTexture(b.classTex.tex, iconCls)
      b.roleTex:SetSize(math.max(rs, 1), math.max(rs, 1))
      b.classTex:SetSize(math.max(cs, 1), math.max(cs, 1))
      if b.classTex.hkCutSize ~= cs and HK.RecutIcon then HK.RecutIcon(b.classTex.tex, math.max(cs, 1)) b.classTex.hkCutSize = cs end
      b.roleTex:SetShown(hasRole and true or false)
      b.classTex:SetShown(hasClass and true or false)
      -- role and class in the top-left corner, tops on one line (on almost every frame, so they line
      -- up down the raid)
      local x = 3
      for _, tex in ipairs(b.idRow) do
        if tex:IsShown() then
          tex:ClearAllPoints()
          tex:SetPoint("TOPLEFT", b.top, "TOPLEFT", x, -3)
          x = x + tex:GetWidth() + 2
        end
      end
      -- the crown (or assistant badge) and main tank or assist in the bottom-right corner; on that frame
      -- a big defensive and missing-buff marks start to their left
      local rx = 3
      for _, tex in ipairs(b.groupMarks) do
        if tex:IsShown() then
          tex:ClearAllPoints()
          tex:SetPoint("BOTTOMRIGHT", b.top, "BOTTOMRIGHT", -rx, 3)
          rx = rx + tex:GetWidth() + 2
        end
      end
      local shift = rx - 3
      if shift ~= (b.hkCornerShift or 0) then
        b.hkCornerShift = shift
        HK:PlaceCornerShift(b)
      end
    end
  end
  -- the name line holds the name only (a hidden name is always re-sent: it can't be compared)
  if issecret(name) or name ~= b.shownName then
    pcall(b.nameFS.SetText, b.nameFS, name)
    if issecret(name) then b.shownName = nil else b.shownName = name end
    -- the marker and the ready check sit in front of the name: a new name is a new width
    if b.marker and b.marker:IsShown() then HK:PlaceMark(b, b.marker) end
    if b.center and b.center.hkReady then HK:PlaceMark(b, b.center) end
  end

end

-- mana text (Details, Text): "percent" 62%, "mana" 1234, "missing" -354 (nothing at full mana),
-- "both" 1234 / 2000. Mana is hidden from addons, so the numbers go straight into the text, never
-- compared or worked out here: missing mana comes from a straight-line curve the game evaluates on
-- the hidden percent (0 -> max, full -> 0), and a step curve hides it at full. Max mana is readable.
local manaCurves = { missing = {}, full = nil }
local function missingCurve(max)
  local c = manaCurves.missing[max]
  if c == nil then
    c = false
    if C_CurveUtil and C_CurveUtil.CreateCurve and Enum.LuaCurveType then
      local ok, made = pcall(C_CurveUtil.CreateCurve)
      if ok and made then
        made:SetType(Enum.LuaCurveType.Linear)
        made:AddPoint(0, max)
        made:AddPoint(1, 0)
        c = made
      end
    end
    manaCurves.missing[max] = c
  end
  return c or nil
end
local function notFullCurve()
  if manaCurves.full == nil then
    manaCurves.full = false
    if C_CurveUtil and C_CurveUtil.CreateCurve and Enum.LuaCurveType then
      local ok, made = pcall(C_CurveUtil.CreateCurve)
      if ok and made then
        made:SetType(Enum.LuaCurveType.Step)
        made:AddPoint(0, 1)
        made:AddPoint(1, 0)
        manaCurves.full = made
      end
    end
  end
  return manaCurves.full or nil
end
local function setManaText(b, u, isMana, fakeShare)
  local t = b.manaText
  if not t then return end
  local mode = HK.db.manaText or "off"
  -- (a pet frame too short for a power bar has none: b.mana hidden)
  if mode == "off" or not isMana or not b.mana:IsShown() then t:Hide() return end
  local size = math.max(8, math.min(12, (HK.db.manaHeight or 7) + 1))
  if b.manaTextSize ~= size then
    local font = GameFontHighlightSmall:GetFont()
    t:SetFont(font, size, "OUTLINE")
    b.manaTextSize = size
  end
  local ok
  local MANA = Enum.PowerType and Enum.PowerType.Mana or 0
  if fakeShare then
    -- the stand-ins: a made-up 3,000 mana, their share of it
    local max = b.isPet and 1500 or 3000
    local now = math.floor(fakeShare * max + 0.5)
    if mode == "percent" then ok = pcall(t.SetFormattedText, t, "%d%%", math.floor(fakeShare * 100 + 0.5))
    elseif mode == "mana" then ok = pcall(t.SetFormattedText, t, "%d", now)
    elseif mode == "missing" then ok = max - now > 0 and pcall(t.SetFormattedText, t, "-%d", max - now)
    else ok = pcall(t.SetFormattedText, t, "%d / %d", now, max) end
    t:SetAlpha(1)
  elseif mode == "percent" then
    if not (UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100) then t:Hide() return end
    local okP, p = pcall(UnitPowerPercent, u, MANA, false, CurveConstants.ScaleTo100)
    ok = okP and (pcall(t.SetFormattedText, t, "%.0f%%", p) or pcall(t.SetFormattedText, t, "%s%%", p))
    t:SetAlpha(1)
  elseif mode == "mana" or mode == "both" then
    local okN, now = pcall(UnitPower, u, MANA)
    if mode == "both" then
      local okM, max = pcall(UnitPowerMax, u, MANA)
      ok = okN and okM and (pcall(t.SetFormattedText, t, "%.0f / %.0f", now, max) or pcall(t.SetFormattedText, t, "%s / %s", now, max))
    else
      ok = okN and (pcall(t.SetFormattedText, t, "%.0f", now) or pcall(t.SetFormattedText, t, "%s", now))
    end
    t:SetAlpha(1)
  else
    local okM, max = pcall(UnitPowerMax, u, MANA)
    local curve = okM and not issecret(max) and max and max > 0 and missingCurve(max)
    if curve then
      local okL, lost = pcall(UnitPowerPercent, u, MANA, false, curve)
      ok = okL and pcall(t.SetFormattedText, t, "-%.0f", lost)
      -- (nothing at full mana: the step curve gives 0 there, 1 below, straight into the alpha)
      local hide = notFullCurve()
      local okA, a = false, nil
      if hide then okA, a = pcall(UnitPowerPercent, u, MANA, false, hide) end
      if not (okA and pcall(t.SetAlpha, t, a)) then t:SetAlpha(1) end
    end
  end
  t:SetShown(ok and true or false)
end

-- its power bar: amount, type and color (the stand-ins' own power)
local function cellPower(b, u)
  pcall(setBar, b.mana, UnitPowerMax(u), UnitPower(u))
  -- dead or a ghost: an empty power bar (a ghost keeps its mana, which would show as a sliver under
  -- "Dead"; a dead player's mana means nothing to a healer)
  local gone = not b.fake and HK:IsReallyDead(u)
  if gone then setBar(b.mana, 1, 0) end
  local cls = b.fake and select(2, fakeIdentity(b.fake))
  local _, pToken = UnitPowerType(u)
  local fakeShare
  if b.fake and not HK.plainPreview then
    -- stand-ins: their own class's power, at a level of their own
    pToken = FAKE_POWER[cls] or "MANA"
    local opts = b.fake[4] or {}
    local v = opts.dead and 0 or opts.mp or POWER[nameHash(b.fake[1]) % #POWER + 1]
    -- (moving a Low mana slider: your stand-in drops low for a moment)
    if opts.me and pToken == "MANA" and HK.LowManaDemoOn and HK:LowManaDemoOn() then
      -- (at the level of the slider moved: red ends where the warning starts, the glow shows below it)
      local at = HK.LowManaGlowDemo and HK:LowManaGlowDemo() and HK.db.manaGlowAt or HK.db.lowManaAt
      v = (at or 0) > 0 and at / 100 or 0.25
    end
    fakeShare = v
    setBar(b.mana, 1, pToken == "RAGE" and v * 0.5 or v)
    -- /kit shot: your stand-in acts out a cast (Showcase.lua): the heal's mana cost at the end of
    -- the bar, and the five-second line lit as far as it got (shares of the bar)
    if opts.cost and opts.cost > 0 then
      setBar(b.cost, 1, opts.cost)
      b.cost:Show()
    else
      b.cost:Hide()
    end
  elseif b.fake then
    b.cost:Hide() -- the plain preview (Layout tab) has no cast going on
  end
  local fakeFsr = b.fake and b.fake[4] and b.fake[4].fsr
  -- (your own stand-in while the preview loops the line: the loop owns it. Your real casts reach
  -- this stand-in too, since it borrows your unit, and both drawing the line would make it flicker)
  if fakeFsr and b.fake[4].me and HK.fsrPreviewOn then fakeFsr = nil end
  if fakeFsr then
    b.fsr:SetWidth(math.max(1, b.mana:GetWidth() * fakeFsr))
    b.fsr:SetShown(fakeFsr > 0 and b.divider:IsShown())
  end
  local pc = not issecret(pToken) and pToken and PowerBarColor and PowerBarColor[pToken]
  if pc and pToken ~= "MANA" then
    b.mana:SetStatusBarColor(pc.r * DIM, pc.g * DIM, pc.b * DIM)
  else
    b.mana:SetStatusBarColor(MANA_COLOR[1], MANA_COLOR[2], MANA_COLOR[3])
  end
  -- offline: full and gray like the health bar (the mana left at logoff reads as full, empty or
  -- anything between)
  local connected = not b.fake and UnitIsConnected(u)
  local offline = not b.fake and not issecret(connected) and connected == false
  if offline then
    setBar(b.mana, 1, 1)
    b.mana:SetStatusBarColor(0.22, 0.22, 0.22)
  end
  -- low mana: the red copy follows the same amount; only on a mana bar, never dead or offline
  local low = b.manaLow
  if low then
    local isMana = not issecret(pToken) and pToken == "MANA"
    local a = 0
    if isMana and not gone and not offline and HK.LowManaAlpha then
      if b.fake then
        a = fakeShare and HK:LowManaFakeAlpha(fakeShare) or 0
        setBar(low, 1, fakeShare or 0)
      else
        pcall(setBar, low, UnitPowerMax(u), UnitPower(u))
        a = HK:LowManaAlpha(u)
      end
    end
    if not pcall(low.SetAlpha, low, a) then low:SetAlpha(0) end
  end
  local fakeDead = b.fake and b.fake[4] and b.fake[4].dead
  local isManaBar = not issecret(pToken) and pToken == "MANA" and not gone and not offline and not fakeDead
  setManaText(b, u, isManaBar, b.fake and fakeShare or nil)
end

-- your current target's frame in white (Details tab, Target: Border, or a halo too), made like the
-- alert colors: the trim's band over the bronze (or the 2-unit border with Bronze trim Off) and the
-- halo. With aggro too, the white trim stays and aggro shows through its glow; below the
-- dispel button's colors (they sit on that button, higher up). Not on the target frame itself
function HK:DrawTargetGlow(b, u)
  -- white: grey metal times white stays grey metal, so the trim is full white and its added shine
  -- at full strength (the alert colors need only a hint of it); the thin border pure white
  local WHITE_TRIM = 1
  local v = HK.db.targetGlow or 0
  local on = false
  if v > 0 and not b.isTarget then
    if b.fake then
      on = not HK.plainPreview and not HK.shotActive and b.fake[4] and b.fake[4].targeted and true or false
    else
      local ok, same = pcall(UnitIsUnit, u, "target")
      if ok and issecret(same) then on = same elseif ok then on = same and true or false end
    end
  end
  -- (a hidden answer is never compared: it goes into the alpha, see set)
  local lit = issecret(on) or on
  if not lit and not b.targetLit then return end
  b.targetLit = lit or nil
  if not b.targetTrim then
    b.targetTrim = HK:AddTrimOverlay(b.content, b)
    b.targetShine = HK:AddTrimOverlay(b.content, b, true)
    b.targetEdge = HK:AddEdgeOverlay(b.over or b.content, b)
    b.targetHalo = makeHalo(b, b.content)
    for _, set in ipairs({ b.targetTrim, b.targetShine, b.targetEdge }) do
      for _, tex in pairs(set) do tex:SetVertexColor(WHITE_TRIM, WHITE_TRIM, WHITE_TRIM) end
    end
  end
  local trim = not b.trimOff
  -- aggro on your target: the white trim stays and the aggro shows through its red glow. With the
  -- Aggro slider on Border (no glow) the red trim is all the aggro has, so then it keeps the trim
  local aggroGlows = HK:HaloStrength("aggro", HK.db.aggroGlow) > 0
  local aggro = b.trimTinted and true or false
  local show = lit and not (aggro and not aggroGlows)
  local function set(tex, shown, alpha)
    tex:SetShown(shown)
    if not shown then return end
    -- (a hidden yes/no in combat: shown, its alpha from the answer)
    if issecret(on) then
      if tex.SetAlphaFromBoolean then tex:SetAlphaFromBoolean(on, alpha, 0) end
    else
      tex:SetAlpha(alpha)
    end
  end
  for _, tex in pairs(b.targetTrim) do set(tex, show and trim, 1) end
  for _, tex in pairs(b.targetShine) do set(tex, show and trim, 1) end
  -- (not the border's end pieces: they sit high up, over the dispel color's own)
  for k, tex in pairs(b.targetEdge) do set(tex, show and not trim and k ~= "DLEFT" and k ~= "DRIGHT", 1) end
  -- the aggro color's own pieces on the trim step aside under the white (cellThreat shows them again
  -- each update, then calls this); a hidden answer can't be compared, so they stay then
  if aggro then
    for _, tex in pairs(b.aggroShine or {}) do
      tex:SetShown(trim)
      -- (in combat "is it my target" is hidden: the answer itself fades them, so the white never
      -- reads pink; out of combat a plain alpha)
      if show and issecret(on) and tex.SetAlphaFromBoolean then tex:SetAlphaFromBoolean(on, 0, SHINE)
      else tex:SetAlpha(show and 0 or SHINE) end
    end
    for _, tex in pairs(b.alertEdge or {}) do
      tex:SetShown(not trim)
      if show and issecret(on) and tex.SetAlphaFromBoolean then tex:SetAlphaFromBoolean(on, 0, 1)
      else tex:SetAlpha(show and 0 or 1) end
    end
  end
  -- (the halo stays the aggro one's while aggro lasts: two glows mixed read muddy)
  local halo = HK:HaloStrength("target", v)
  b.targetHalo:SetShown(lit and halo > 0 and not aggro)
  if lit and halo > 0 and not aggro then
    local when -- (a hidden answer goes into the alpha, never compared)
    if issecret(on) then when = on end
    HK:SetHalo(b.targetHalo, halo, when)
  end
end

-- aggro: the glow and the trim's threat color
local function cellThreat(b, u)
  -- aggro: a glow around the frame while a monster is attacking this player
  local threat
  if b.fake then
    threat = not HK.plainPreview and b.fake[4] and b.fake[4].threat or nil
  else
    threat = UnitThreatSituation(u)
  end
  local aggro = not issecret(threat) and threat ~= nil and threat >= 2
  local r, g, bl = 1, 0.3, 0
  if aggro and GetThreatStatusColor then r, g, bl = GetThreatStatusColor(threat) end
  if aggro ~= b.aggro then
    b.aggro = aggro
    b.aggroGlow:SetShown(aggro)
  end
  if aggro then
    b.aggroGlow:SetVertexColor(r, g, bl)
    HK:SetHalo(b.aggroGlow, HK:HaloStrength("aggro", HK.db.aggroGlow)) -- (live, like the trim's color: in combat too)
  end
  -- with the aggro glow on, the trim takes the threat color too while aggro lasts, gold again after,
  -- made like the dispel colors: grey metal (the art desaturated) times the color. Aggro glow Off
  -- turns both off
  local tinted = aggro and HK.db.aggroGlow > 0 and b.trim and true or false
  if tinted then
    local c = b.trimTint or {}
    c[1], c[2], c[3] = r, g, bl
    b.trimTint = c
    for _, tex in pairs(b.trim) do
      if not b.trimTinted then tex:SetDesaturated(true) end
      tex:SetVertexColor(r, g, bl)
    end
    -- the thin border (Bronze trim Off) in the plain color, both kept in step so the slider can
    -- switch between them mid-alert
    for _, tex in pairs(b.edge) do tex:SetVertexColor(r, g, bl) end
    -- (2 units, above the bars: the border itself sits under them)
    b.alertEdge = b.alertEdge or HK:AddEdgeOverlay(b.over or b.content, b)
    for _, tex in pairs(b.alertEdge) do
      tex:SetVertexColor(r, g, bl)
      tex:SetShown(b.trimOff and true or false)
    end
    -- and its shine, like the dispel color's (trim only)
    b.aggroShine = b.aggroShine or HK:AddTrimOverlay(b.content, b, true)
    for _, tex in pairs(b.aggroShine) do
      tex:SetVertexColor(r, g, bl)
      tex:SetAlpha(SHINE)
      tex:SetShown(not b.trimOff)
    end
  elseif b.trimTinted then
    for _, tex in pairs(b.trim) do
      tex:SetDesaturated(false)
      tintTrim(tex)
    end
    for _, tex in pairs(b.edge) do tex:SetVertexColor(EDGE_COLOR[1], EDGE_COLOR[2], EDGE_COLOR[3]) end
    for _, tex in pairs(b.alertEdge or {}) do tex:Hide() end
    for _, tex in pairs(b.aggroShine or {}) do tex:Hide() end
  end
  b.trimTinted = tinted
  HK:DrawTargetGlow(b, u)
end

-- health: the bar, incoming heals, shields, HoTs, Dead / Offline, the health text, rez and summon
local function cellHealth(b, u)
  pcall(setBar, b.health, UnitHealthMax(u), UnitHealth(u))
  pcall(setPrediction, b, u)
  local text
  local online = UnitIsConnected(u)
  -- (a frame for no one also reads as not connected: the target frame just after you clear your
  -- target, a raid slot someone just left, both drawn in the moment before the game hides them.
  -- That's no one, not an offline player: calling it Offline would turn the frame's clicks off, and a
  -- fight would then keep them off for whoever shows up there next)
  local exists = UnitExists(u)
  local nobody = not b.fake and not issecret(exists) and not exists
  if not issecret(online) and online == false and not nobody then
    text = "Offline"
    -- a full gray bar: the health left at logoff would fill it to any level, so two offline
    -- frames would read as two different grays
    setBar(b.health, 1, 1)
  else
    local dead = HK:IsReallyDead(u)
    -- (and an empty bar: a ghost has 1 health, which could show as a sliver)
    if dead then
      text = "Dead"; setBar(b.health, 1, 0)
      if HK.ForgetCasts then HK:ForgetCasts(u) end -- (their buffs are gone: Quick Buff offers them again)
    end
  end
  -- preview player lying dead (Display tab only)
  local show = b.fake and not HK.plainPreview and b.fake[4]
  if show and show.dead then
    text = "Dead"
    b.health:SetValue(0)
  end
  -- text stays the English key ("Dead" is compared below); the screen gets the translation (set
  -- only when it changes: health changes many times a second in a fight)
  if b.shownStatus ~= (text or "") then
    b.shownStatus = text or ""
    b.status:SetText(text and L[text] or "")
  end
  -- centered name: lift it by half the word's height while Dead / Offline shows, so the pair is centered
  if b.nameMid then
    -- (the height can come back hidden, like in the layout pass: then 10)
    local h = b.status:GetStringHeight()
    if issecret(h) or not h then h = 10 end
    local lift = text and (h + 2) / 2 or 0
    if b.nameLifted ~= lift then
      b.nameLifted = lift
      b.nameFS:ClearAllPoints()
      b.nameFS:SetPoint("LEFT", 3, lift)
      b.nameFS:SetPoint("RIGHT", -3, lift)
    end
  end
  -- a squeezed pet with the health text off: the name moves left only while Dead / Offline shows
  local r = b.wordRoom
  if r then
    local want = text and r[1] or 0
    if b.wordRoomShown ~= want then
      b.wordRoomShown = want
      b.nameFS:SetPoint(r[2] .. "RIGHT", -3 - want, r[3])
    end
  end
  setPercent(b, u, text, show)
  -- Health color "By health": the bar's color follows its health
  if b.byHealth then HK:PaintByHealth(b, u, b.isPet and 0.35 or 0) end
  -- out of combat, clicking a dead player resurrects them (see HK:SetRezMode)
  if not b.fake and not b.isPet then
    -- (out of sight: another instance, or too far for the game to target them; the range check
    -- looks again 4 times a second, see cellRange)
    b.hkDead, b.hkOffline = text == "Dead", text == "Offline"
    local okV, seen = pcall(UnitIsVisible, u)
    local away = okV and not issecret(seen) and seen == false and not b.isTarget
    HK:SetRezMode(b, b.hkDead, b.hkOffline, away) -- (a pet can't be resurrected)
  end
end

-- the middle icon: a summon on the way, a rez on the way (their own events, not every health tick)
local function cellCenter(b, u)
  local show = b.fake and not HK.plainPreview and b.fake[4]
  updateCenter(b, u, show)
  HK:UpdateMarker(b, u, show) -- (after: a ready check showing hides it)
end

-- how solid the whole frame is before the range fade (0 to 1): Opacity, faded by Fade out of
-- combat while nobody in your group is in a fight (both Frames, Look; 0 is Off). Hidden (100) isn't a
-- fade: the frames' show rules hide them out of combat (Frames.lua), so they don't catch the mouse
-- either. The preview plays a fight, so it shows Opacity, and the faded look only for a moment
-- while that slider moves (Hidden: gone). Starting and ending a fight redraws every frame
-- (groupEvents), so the switch shows at once
function HK:FrameOpacity(fake)
  local d = self.db
  local v = math.max(30, math.min(100, d.barOpacity or 100))
  local fade = d.oocFade or 0
  if fade > 0 then
    local kept = fade >= 100 and 0 or (100 - fade) / 100
    if fake then
      if self.previewDemo == "ooc" then v = v * kept end
    elseif fade < 100 and not self:GroupFighting() then
      v = v * kept
    end
  end
  return math.max(0, math.min(100, v)) / 100
end

-- you, or anyone in your group, in a fight (a tank's pull counts before your first heal flags you).
-- Worked out at most 4 times a second, not once per frame
function HK:GroupFighting()
  if InCombatLockdown() then return true end
  local now = GetTime()
  if self.fightCheckAt and now - self.fightCheckAt < 0.25 then return self.fightCheck end
  self.fightCheckAt = now
  local function fights(u)
    local f = UnitAffectingCombat(u)
    return not issecret(f) and f == true
  end
  local found = fights("player")
  if not found and IsInGroup() then
    local raid = IsInRaid()
    for i = 1, raid and GetNumGroupMembers() or 4 do
      if fights(raid and ("raid" .. i) or ("party" .. i)) then found = true break end
    end
  end
  self.fightCheck = found
  return found
end

-- range: faded when too far (no event for it: checked on its own a few times a second)
local function cellRange(b, u)
  -- back in sight (or just out of it): the clicks follow at once, not at the next full redraw
  if not b.fake and not b.isPet and not b.isTarget and b.hkDead ~= nil and not InCombatLockdown() then
    local okV, seen = pcall(UnitIsVisible, u)
    local away = okV and not issecret(seen) and seen == false
    if away ~= (b.rezMode == HK.AWAY) then HK:SetRezMode(b, b.hkDead, b.hkOffline, away) end
  end
  local connected = UnitIsConnected(u)
  local offline = not b.fake and not issecret(connected) and connected == false
  -- range: you are always in range of yourself; secret answers go through SetAlphaFromBoolean.
  -- How faded "out of range" looks is the Layout tab's slider. Dead people are NOT faded: an empty
  -- dark bar already says dead, and the fade then tells you whether the body is in rez range.
  -- Offline people are not faded: their gray bar and the word say it (faded, "Offline" is
  -- hard to read and looks like out of range).
  -- Opacity (Frames, Look) on the whole frame, faded by Fade out of combat while you aren't in a fight
  -- (HK:FrameOpacity): in range = its value, out of range = the range fade on top of it
  local IN_RANGE = HK:FrameOpacity(b.fake)
  local OUT_OF_RANGE = HK.db.rangeFade / 100 * IN_RANGE
  local c = b.content
  if b.fake and b.fake[4] and (b.fake[4].far or (b.fake[4].farPreview and not HK.shotActive)) then
    c:SetAlpha(OUT_OF_RANGE) -- a preview player standing too far away
  elseif u == "player" or offline then
    c:SetAlpha(IN_RANGE)
  elseif u == "target" or b.isPet then
    -- your target outside the group, and pets (yours and the group's): the game's group range
    -- check doesn't answer for them (they read as out of range, even a warlock's imp
    -- next to you), so: is the spell on your first mouse button in range of them
    -- (an enemy: the spell on your first mouse button's Enemies side, e.g. Smite; a heal can't
    -- answer for an enemy and would leave it always in full)
    local enemy = u == "target" and not b.fake and HK:IsEnemy(u)
    local binds, spell = HK.cdb and (enemy and HK.cdb.harmBinds or HK.cdb.binds) or {}, nil
    for i = 1, 3 do
      local v = binds[tostring(i)]
      -- (a chosen rank is saved by id, "highest rank" by name)
      if v and v.kind == "spell" and (v.id or v.name) then spell = v.id or HK:Spell(v.name) or v.name break end
    end
    local ok, inRange = false, nil
    if spell and C_Spell and C_Spell.IsSpellInRange then ok, inRange = pcall(C_Spell.IsSpellInRange, spell, u) end
    if ok and issecret(inRange) then
      if c.SetAlphaFromBoolean then pcall(c.SetAlphaFromBoolean, c, inRange, IN_RANGE, OUT_OF_RANGE) end
    elseif ok and inRange ~= nil then
      c:SetAlpha(inRange == false and OUT_OF_RANGE or IN_RANGE)
    elseif b.isPet and u ~= "pet" then
      -- no answer: a group's pet too far away for the spell check to answer at all would show in full
      -- next to its faded owner. Out of sight = faded; otherwise it goes with
      -- its owner (a pet stays by its owner): partypet2 -> party2, raidpet5 -> raid5
      local visible = UnitIsVisible(u)
      if not issecret(visible) and not visible then
        c:SetAlpha(OUT_OF_RANGE)
      else
        local owner = u:gsub("pet", "")
        local near, checked = UnitInRange(owner)
        if issecret(near) or issecret(checked) then
          if c.SetAlphaFromBoolean then pcall(c.SetAlphaFromBoolean, c, near, IN_RANGE, OUT_OF_RANGE) end
        else
          c:SetAlpha((checked and not near) and OUT_OF_RANGE or IN_RANGE)
        end
      end
    else
      c:SetAlpha(IN_RANGE) -- (your target, or your own pet, with no answer: shown in full)
    end
  else
    local inRange, checked = UnitInRange(u)
    if issecret(inRange) or issecret(checked) then
      if c.SetAlphaFromBoolean then pcall(c.SetAlphaFromBoolean, c, inRange, IN_RANGE, OUT_OF_RANGE) end
    else
      c:SetAlpha((checked and not inRange) and OUT_OF_RANGE or IN_RANGE)
    end
  end
end

function HK:UpdateCell(b)
  local u = b.unit
  cellHealth(b, u)
  cellCenter(b, u)
  cellLook(b, u)
  cellPower(b, u)
  cellThreat(b, u)
  cellRange(b, u)
end
HK.CellParts = { health = cellHealth, center = cellCenter, look = cellLook, power = cellPower, threat = cellThreat,
  range = cellRange }

-- The frames' updates come from the game's events: each frame listens to its own person (health,
-- power, heals on the way, shields, auras, aggro, connection, name, rez and summon) and redraws only
-- that part, on the very frame the change happens: nothing runs while nothing changes, and health
-- is never late.
-- What has no event runs on small clocks: range (4 times a second), the HoT segment (10 times a
-- second, only while one of your HoTs runs) and a safety pass every 3 seconds. While the settings
-- window or the preview is up, everything is redrawn 10 times a second, so every setting
-- shows at once.
local reported = false
local function run(fn, b)
  local ok, err = pcall(fn, HK, b)
  if not ok and not reported then
    reported = true
    HK:Print(L["frame update error (shown once): "] .. tostring(err))
    if HK.DebugLog then HK:DebugLog("ERROR", "frame update: %s", tostring(err):sub(1, 300)) end
  end
end

local PART_OF = {
  UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health", UNIT_HEAL_PREDICTION = "health",
  UNIT_ABSORB_AMOUNT_CHANGED = "health", UNIT_HEAL_ABSORB_AMOUNT_CHANGED = "health",
  UNIT_FLAGS = "health", INCOMING_RESURRECT_CHANGED = "center", INCOMING_SUMMON_CHANGED = "center",
  UNIT_POWER_FREQUENT = "power", UNIT_MAXPOWER = "power", UNIT_DISPLAYPOWER = "power",
  UNIT_NAME_UPDATE = "look", UNIT_CONNECTION = "all", UNIT_PHASE = "range",
  UNIT_THREAT_SITUATION_UPDATE = "threat", UNIT_THREAT_LIST_UPDATE = "threat",
  UNIT_AURA = "auras",
}
local dirty = {} -- frames with something to redraw this frame; their parts in b.hkParts
local function mark(b, part)
  local parts = b.hkParts
  if not parts then parts = {} b.hkParts = parts end
  parts[part] = true
  dirty[b] = true
end
local function markAll(part)
  for _, b in ipairs(HK.cells) do
    if not b.fake and b:IsVisible() then mark(b, part) end
  end
end

HK.MarkAuras = function(b) if b:IsVisible() then mark(b, "auras") end end

-- your own resurrection casts (the game doesn't say a rez is on the way, see updateCenter): the
-- rez icon shows on its target's frame from the moment you start until the cast ends or fails.
-- Recognized by name, so every rank counts: Resurrection, Redemption, Ancestral Spirit, Rebirth, Revive.
local REZ_SPELLS = { 2006, 7328, 2008, 20484, 1237949 }
local rezNames
local function isRez(spellID)
  if not spellID or issecret(spellID) or not (C_Spell and C_Spell.GetSpellName) then return false end
  if not rezNames then
    rezNames = {}
    for _, id in ipairs(REZ_SPELLS) do
      local n = C_Spell.GetSpellName(id)
      if n then rezNames[n] = true end
    end
  end
  local n = C_Spell.GetSpellName(spellID)
  return n and rezNames[n] or false
end
HK.IsRezSpell = isRez -- (a spell ID or name: a click's spell, Bindings.lua)
-- the group member with this name (the cast only gives the target's name). Forever's cast gives the
-- full name with the surname ("Name Surname") while UnitName gives the first name only
local function unitNamed(name)
  if not name or issecret(name) or name == "" then return nil end
  local raid = IsInRaid()
  for i = 1, raid and 40 or 4 do
    local u = (raid and "raid" or "party") .. i
    local n, realm = UnitName(u)
    if n and not issecret(n) and (n == name or name:sub(1, #n + 1) == n .. " "
      or (realm and realm ~= "" and n .. "-" .. realm == name)) then return u end
  end
end
local myRez = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED" }) do
  pcall(myRez.RegisterUnitEvent, myRez, e, "player")
end
myRez:SetScript("OnEvent", function(_, event, _, target, _, spellID)
  if event == "UNIT_SPELLCAST_SENT" then
    if not isRez(spellID) then return end
    HK.myRezUnit = unitNamed(target)
  elseif HK.myRezUnit then
    HK.myRezUnit = nil
  else
    return
  end
  markAll("center")
end)
-- every frame drawn again on the next frame (another layout: colors, glows, text)
function HK:RedrawAllCells() markAll("all") markAll("auras") end

local function onCellEvent(self, event, unit)
  local part = PART_OF[event]
  if part == "auras" and HK.GroupAuraChanged then HK:GroupAuraChanged(unit) end
  local b = self.cell
  if part and b:IsVisible() then mark(b, part) end
end

-- each real frame's own listener (the secure button itself stays untouched); events this client
-- doesn't have are skipped
function HK:WatchCell(b)
  if b.fake or b.hkWatch then return end
  local f = CreateFrame("Frame")
  f.cell = b
  for event in pairs(PART_OF) do pcall(f.RegisterUnitEvent, f, event, b.unit) end
  f:SetScript("OnEvent", onCellEvent)
  b.hkWatch = f
  -- appearing (someone joins, a pet is summoned): everything, at once
  b:HookScript("OnShow", function(self)
    HK.frameStamp = HK.frameStamp + 1 -- (Quick Buff's spot under the frames may have moved)
    HK:QueueSlots(self) mark(self, "all") mark(self, "auras")
  end)
  b:HookScript("OnHide", function() HK.frameStamp = HK.frameStamp + 1 end)
  if b:IsVisible() then HK:QueueSlots(b) end
end

-- the parts waiting on one frame, drawn now (a method, so /kit perf measures it)
local parts = HK.CellParts
function HK:DrawCell(b)
  local p, u = b.hkParts, b.unit
  if p.all then
    self:UpdateCell(b)
  else
    if p.health then parts.health(b, u) end
    if p.center then parts.center(b, u) end
    if p.power then parts.power(b, u) end
    if p.look then parts.look(b, u) end
    if p.threat then parts.threat(b, u) end
    if p.range then parts.range(b, u) end
  end
  if p.auras then self:UpdateAuras(b) end
  wipe(p)
end

local aurasDirty = true
local function markAurasDirty() aurasDirty = true end -- (for the layout file)
local elapsed, sinceRange, sinceHoTs, sinceSafety, sinceAuras = 0, 0, 0, 0, 0
local hotCells = 0 -- frames showing a HoT segment, still to be emptied when it ends
local function onUpdate(_, e)
  -- what changed: drawn on the same frame
  if next(dirty) then
    for b in pairs(dirty) do
      -- (emptied even after an error: else the frame would try the same failing redraw forever)
      if b:IsVisible() then run(HK.DrawCell, b) end
      if b.hkParts then wipe(b.hkParts) end
    end
    wipe(dirty)
  end
  elapsed = elapsed + e
  if elapsed < 0.1 then return end
  local step = elapsed
  elapsed = 0
  sinceRange, sinceHoTs, sinceSafety, sinceAuras = sinceRange + step, sinceHoTs + step, sinceSafety + step, sinceAuras + step

  -- the settings window or the preview: everything, 10 times a second (settings show at once)
  local open = (HealKitConfig and HealKitConfig:IsShown()) or (HK.previewFrame and HK.previewFrame:IsShown())
  if open then
    local doAuras = aurasDirty or sinceAuras > 2
    if doAuras then aurasDirty, sinceAuras = false, 0 end
    for _, b in ipairs(HK.cells) do
      if b:IsVisible() then
        run(HK.UpdateCell, b)
        if doAuras then run(HK.UpdateAuras, b) end
      end
    end
    HK.wasOpen = true
    return
  end
  if HK.wasOpen then HK.wasOpen = nil markAll("all") markAll("auras") end -- (just closed)

  if aurasDirty then aurasDirty = false markAll("auras") end
  -- range: no event for it
  if sinceRange >= 0.25 then
    sinceRange = 0
    markAll("range")
  end
  -- the HoT segment empties as your HoTs tick: only while one runs
  if sinceHoTs >= 0.1 and (hotCells > 0 or (HK.HoTsRunning and HK:HoTsRunning())) then
    sinceHoTs = 0
    hotCells = 0
    for _, b in ipairs(HK.cells) do
      if not b.fake and b:IsVisible() and (b.hkHot or (HK.HoTRemaining and HK:HoTRemaining(b.unit) > 0)) then
        b.hkHot = HK:HoTRemaining(b.unit) > 0 or nil
        if b.hkHot then hotCells = hotCells + 1 end
        mark(b, "health")
      end
    end
  end
  -- a safety pass in case an event was missed
  if sinceSafety >= 3 then
    sinceSafety, sinceAuras = 0, 0
    markAll("all")
    markAll("auras")
  end
end

-- the group, combat or the world changed: everything again
local groupEvents = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
  "PLAYER_REGEN_DISABLED", "PLAYER_ROLES_ASSIGNED", "UNIT_PET", "PARTY_LEADER_CHANGED" }) do
  pcall(groupEvents.RegisterEvent, groupEvents, e)
end
groupEvents:SetScript("OnEvent", function()
  markAll("all")
  markAll("auras")
end)

-- ready checks: the icon in the middle of each frame (updateCenter). On HK, not locals: this file is
-- at Lua's 200-locals limit. The answers stay as long as on Blizzard's raid frames after the check
-- ends: their own constant, 10 s if this client lacks it
HK.readyEvents = CreateFrame("Frame")
-- (RAID_TARGET_UPDATE too: a raid marker set or cleared redraws the same spot)
for _, e in ipairs({ "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "RAID_TARGET_UPDATE" }) do
  pcall(HK.readyEvents.RegisterEvent, HK.readyEvents, e)
end
HK.readyEvents:SetScript("OnEvent", function(_, event, unit, isReady)
  if event == "READY_CHECK" then
    HK.readyState = "active"
    HK.readyToken = (HK.readyToken or 0) + 1
    HK.readyAnswers = {}
  elseif event == "READY_CHECK_CONFIRM" and unit and HK.readyAnswers then
    local guid = UnitGUID(unit)
    if guid and not issecret(guid) then HK.readyAnswers[guid] = isReady and "ready" or "notready" end
  elseif event == "READY_CHECK_FINISHED" then
    HK.readyState = "finished"
    HK.readyToken = (HK.readyToken or 0) + 1
    local token = HK.readyToken
    C_Timer.After(tonumber(CUF_READY_CHECK_DECAY_TIME) or 10, function()
      if HK.readyToken ~= token then return end -- (a new check started meanwhile)
      HK.readyState, HK.readyAnswers = nil, nil
      markAll("center")
    end)
  end
  markAll("center")
end)

-- Show your target: a new target is a new person on the same frame (no OnShow when it stays up),
-- so it's drawn again, its icons read again; out of combat the state driver follows too (TargetDriver)
local targetEvents = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
  targetEvents:RegisterEvent(e)
end
targetEvents:SetScript("OnEvent", function(_, event)
  local b = HK.targetCell
  if not b or not HK.db then return end
  -- (the target highlight on the group's frames, Details tab: drawn with the threat part)
  if event == "PLAYER_TARGET_CHANGED" then markAll("threat") end
  if event == "PLAYER_TARGET_CHANGED" and b:IsVisible() then
    for _, box in ipairs(b.auraBoxes or {}) do
      if box:IsShown() then pcall(box.SetUnit, box, "none") pcall(box.SetUnit, box, "target") end
    end
    mark(b, "all")
    mark(b, "auras")
  end
  -- (combat starting: still unlocked here, the normal rule goes back on for the fight)
  HK:TargetDriver(event == "PLAYER_REGEN_DISABLED")
end)

local auraEvents = CreateFrame("Frame")
-- mana cost prediction: the spell you start casting shows its cost on your own power bar
local costEvents = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED" }) do
  costEvents:RegisterUnitEvent(e, "player")
end
local predictedCost
costEvents:SetScript("OnEvent", function(_, event)
  local castingID = select(9, UnitCastingInfo("player"))
  if event == "UNIT_SPELLCAST_START" and castingID then
    predictedCost = nil
    local powerType = UnitPowerType("player")
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(castingID)
    for _, info in ipairs(costs or {}) do
      if info.type == powerType then predictedCost = info.cost break end
    end
  elseif not castingID then
    -- the cast ended; an instant spell finishing during a cast keeps the running cast's cost
    predictedCost = nil
  end
  for _, b in ipairs(HK.cells) do
    if b.cost and not b.fake then
      local me = b.unit == "player"
      if not me then
        local ok, same = pcall(UnitIsUnit, b.unit, "player")
        me = ok and not issecret(same) and same or false
      end
      if me and predictedCost and (issecret(predictedCost) or predictedCost > 0) then
        pcall(b.cost.SetMinMaxValues, b.cost, 0, UnitPowerMax("player"))
        pcall(b.cost.SetValue, b.cost, predictedCost)
        b.cost:Show()
      else
        b.cost:Hide()
      end
    end
  end
end)

-- five-second rule: a successful cast that costs mana starts a 5 second sweep on your power bar
local FSR = 5
local fsrEnds = 0
local fsrDriver = CreateFrame("Frame")
-- your own frames that show (party, raid or target frame), found 4 times a second while the light
-- runs; every other frame's light goes off.
-- (one table, not three locals: this file is at Lua's 200-locals limit)
local fsrState = { mine = {}, since = 0 }
function fsrState.find()
  local mine = fsrState.mine
  wipe(mine)
  for _, b in ipairs(HK.cells) do
    if b.fsr and not b.fake then
      local me = false
      if b:IsVisible() then
        me = b.unit == "player"
        if not me then
          local ok, same = pcall(UnitIsUnit, b.unit, "player")
          me = ok and not issecret(same) and same or false
        end
      end
      if me then mine[#mine + 1] = b else b.fsr:Hide() end
    end
  end
end
function fsrState.stop()
  fsrDriver:SetScript("OnUpdate", nil)
  for _, b in ipairs(fsrState.mine) do b.fsr:Hide() end
  wipe(fsrState.mine)
end
local function fsrTick(_, elapsed)
  local left = fsrEnds - GetTime()
  -- (turned off mid-sweep: off at once)
  if left <= 0 or not (HK.db and HK.db.fiveSecondRule) then fsrState.stop() return end
  fsrState.since = fsrState.since + (elapsed or 0)
  if fsrState.since >= 0.25 then fsrState.since = 0 fsrState.find() end
  -- only while your bar shows mana (a druid in cat or bear form shows energy or rage instead)
  local pType = UnitPowerType("player")
  local onMana = not issecret(pType) and pType == (Enum and Enum.PowerType and Enum.PowerType.Mana or 0)
  for _, b in ipairs(fsrState.mine) do
    if onMana and b.mana:IsShown() then
      -- fills up from left to right: when it reaches the end, regen is back
      b.fsr:SetWidth(math.max(1, b.mana:GetWidth() * (1 - left / FSR)))
      b.fsr:Show()
    else
      b.fsr:Hide()
    end
  end
end
local fsrEvents = CreateFrame("Frame")
fsrEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
fsrEvents:SetScript("OnEvent", function(_, _, _, _, spellID)
  if not HK.db or not HK.db.fiveSecondRule then return end
  if not spellID or not (C_Spell and C_Spell.GetSpellPowerCost) then return end
  local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
  local spent = false
  for _, info in ipairs(C_Spell.GetSpellPowerCost(spellID) or {}) do
    if info.type == MANA and (issecret(info.cost) or (info.cost or 0) > 0) then spent = true break end
  end
  if not spent then return end
  fsrEnds = GetTime() + FSR
  fsrState.find()
  fsrState.since = 0
  fsrDriver:SetScript("OnUpdate", fsrTick)
end)

-- the setup preview shows the five-second rule on your own stand-in, looping (5 s filling, 1 s off)
local fsrPreview = CreateFrame("Frame")
function HK:UpdateFsrPreview()
  -- (not in screenshot mode: its scenes draw their own line, and the video only after a real cast)
  local on = self.db and self.db.fiveSecondRule and self.previewFrame and self.previewFrame:IsShown() and not self.shotActive
  for _, b in ipairs(self.previewCells or {}) do
    if b.fsr then b.fsr:Hide() end
  end
  self.fsrPreviewOn = on or nil
  if not on then fsrPreview:SetScript("OnUpdate", nil) return end
  fsrPreview:SetScript("OnUpdate", function()
    local t = GetTime() % 6
    for _, b in ipairs(HK.previewCells or {}) do
      local me = b.fake and b.fake[4] and b.fake[4].me
      if me and b:IsVisible() and b.divider:IsShown() and t < 5 then
        b.fsr:SetWidth(math.max(1, b.mana:GetWidth() * t / 5))
        b.fsr:Show()
      elseif b.fsr then
        b.fsr:Hide()
      end
    end
  end)
end

auraEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
auraEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
auraEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
auraEvents:RegisterEvent("SPELLS_CHANGED")
auraEvents:SetScript("OnEvent", function(_, event)
  aurasDirty = true
  if event == "SPELLS_CHANGED" and HK.db then
    resetCandidates() -- new shield ranks to leave out
    HK:Soon("auraContainers", function() HK:RefreshAuraContainers(true) end)
  end
end)

-- buffs changed on someone in your group (or their pet): heard by that frame's own listener, so
-- auras on nameplates and targets never reach HealKit (they fire many times a second)
function HK:GroupAuraChanged(unit)
  if self.BuffAuraChanged then self:BuffAuraChanged(unit) end
end

function HK:SetSampleAuras(on)
  self.sampleAuras = on
  aurasDirty = true
end

-- only the Display tab shows auras, glows and states on the preview; on the Layout tab it shows
-- plain frames: bars, names, roles and range (Healing and Buffs have no preview)
-- the preview's dispel stand-in: its icon, halo and trim color, shown together on the Display tab
local function showSampleDispel(b)
  local d, plain = HK.db, HK.plainPreview
  -- your stand-in: only in the Solo preview (the one frame there): the icon always (the size
  -- slider shows on it), its glow and colored trim while the Dispel glow slider moves (PreviewDemo).
  -- In a group preview another stand-in already wears one, so yours stays clean
  local glowPlain = plain
  if b.fake and b.fake[4] and b.fake[4].soloDispel then
    local solo = HK.preview == 1
    local demo = solo and HK.previewDemo == "dispel"
    glowPlain = plain or not demo
    plain = plain or not solo
  end
  if b.sampleDispel then b.sampleDispel:SetShown(not plain and d.dispelSize > 0) end
  if b.sampleGlow then
    b.sampleGlow:SetShown(not glowPlain and d.dispelGlow > 0)
    HK:SetHalo(b.sampleGlow, HK:HaloStrength("dispel", d.dispelGlow))
  end
  local glow = not glowPlain and d.dispelGlow > 0
  for _, tex in pairs(b.sampleFrameTrim or {}) do tex:SetShown(glow and T.on) end
  for _, tex in pairs(b.sampleFrameShine or {}) do tex:SetShown(glow and T.on) end
  for _, tex in pairs(b.sampleFrameEdge or {}) do tex:SetShown(glow and not T.on) end
  if b.sampleBarTint then b.sampleBarTint:SetShown(not glowPlain and d.dispelColor == "bar") end
end


-- (for the later Frame files)
F.createCell = createCell
F.healthTextSize = healthTextSize
F.markAurasDirty = markAurasDirty
F.onUpdate = onUpdate
F.showSampleDispel = showSampleDispel
