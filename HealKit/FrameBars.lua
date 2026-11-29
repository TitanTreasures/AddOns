-- HealKit frames, part 2 of 5: bars: health, heal prediction, shields, overheal, HoTs.
-- Shared helpers come from the earlier Frame files through HK.F (see FrameArt.lua).
local _, HK = ...
local F = HK.F
local issecret = F.issecret
local FLAT = F.FLAT

-- a touch lighter at the top, shading toward the bottom for depth
local function addSheen(frame)
  local t = frame:CreateTexture(nil, "OVERLAY")
  t:SetAllPoints()
  t:SetColorTexture(1, 1, 1, 1)
  t:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.28), CreateColor(1, 1, 1, 0.06))
  return t
end

-- the role icon, top left, with the icons Forever's own party frames use:
-- the Encounter Journal's flat role icons: the 16 px art up to
-- 16, its busier 64 px version above, where the small one would blur
local ROLE_ATLAS = { TANK = "icons_16x16_tank", HEALER = "icons_16x16_heal", DAMAGER = "icons_16x16_damage" }
HK.ROLE_ATLAS_BIG = { TANK = "icons_64x64_tank", HEALER = "icons_64x64_heal", DAMAGER = "icons_64x64_damage" } -- (HK: 200 locals)
-- fallback: the classic role sheet, coordinates in its 64 px file
local ROLE_COORDS = { TANK = "0:19:22:41", HEALER = "20:39:1:20", DAMAGER = "20:39:22:41" }


-- the round class icons sheet (coordinates in its 256 px file): the class icon's fallback
local CLASS_COORDS = CLASS_ICON_TCOORDS or {
  WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}


local SUMMON_ATLAS = {}
if Enum.SummonStatus then
  SUMMON_ATLAS[Enum.SummonStatus.Pending] = "RaidFrame-Icon-SummonPending"
  SUMMON_ATLAS[Enum.SummonStatus.Accepted] = "RaidFrame-Icon-SummonAccepted"
  SUMMON_ATLAS[Enum.SummonStatus.Declined] = "RaidFrame-Icon-SummonDeclined"
end

-- what goes in the middle of a frame: a summon's state, or a rez on the way (like Blizzard's raid
-- frames); a hidden yes/no for the rez fades the icon in through SetAlphaFromBoolean
-- Blizzard's raid icons by atlas name when this client has it, else the same art as a file
local CENTER_FILES = {
  ["RaidFrame-Icon-Rez"] = "Interface\\RaidFrame\\Raid-Icon-Rez",
  ["RaidFrame-Icon-SummonPending"] = "Interface\\RaidFrame\\Raid-Icon-SummonPending",
  ["RaidFrame-Icon-SummonAccepted"] = "Interface\\RaidFrame\\Raid-Icon-SummonAccepted",
  ["RaidFrame-Icon-SummonDeclined"] = "Interface\\RaidFrame\\Raid-Icon-SummonDeclined",
}
local function setCenterAtlas(icon, atlas)
  if icon.hkAtlas == atlas then return end
  icon.hkAtlas = atlas
  local has = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  if has then icon:SetAtlas(atlas) else icon:SetTexture(CENTER_FILES[atlas] or atlas) end
end
-- the ready check's spot, shared with the raid marker: Blizzard's raid frames' size (15 on
-- their 72 x 36 frame, grown with the frame), in front of the name on its line, not over it; the name
-- is always centered, so its half-width says where it starts. No name shown: the middle
-- (its size: the Target markers slider, which the ready check follows too; at Off, which hides only
-- the markers, the ready check keeps Blizzard's size for the frame)
function HK:PlaceMark(b, icon)
  local rs = self.db.markerSize or 0
  if rs <= 0 then
    local k = math.min(b:GetHeight() / 36, b:GetWidth() / 72)
    rs = math.floor(15 * (k > 0 and k or 1) + 0.5)
  end
  icon:SetSize(rs, rs)
  local fs = b.nameFS
  icon:ClearAllPoints()
  if fs and fs:IsShown() then
    local half = fs:GetWidth()
    -- a hidden name (a monster's or NPC's in a dungeon) hides its line's width too: the mark goes at
    -- the line's start, where a name of unknown length begins at the latest
    if issecret(half) then
      icon:SetPoint("RIGHT", fs, "LEFT", rs - 2, 0)
      return
    end
    half = half / 2
    -- right after login the name has no width yet (not laid out): measured again a moment later,
    -- until the name is laid out
    if half <= 0 and not icon.hkPlaceAgain then
      icon.hkPlaceAgain = true
      C_Timer.After(0.1, function()
        icon.hkPlaceAgain = nil
        if icon:IsShown() then HK:PlaceMark(b, icon) end
      end)
    end
    local w = fs:GetStringWidth()
    if issecret(w) or not w then w = 2 * half end
    local x = math.max(-math.min(w, 2 * half) / 2 - 2, -half + rs - 2)
    icon:SetPoint("RIGHT", fs, "CENTER", x, 0)
  else
    icon:SetPoint("CENTER")
  end
end

-- the raid marker someone wears (star to skull), in the ready check's spot; a ready check takes its
-- place while it shows. show: a preview stand-in's table (its marker = 1 to 8)
function HK:UpdateMarker(b, u, show)
  local m = b.marker
  if not m then return end
  local idx
  if (self.db.markerSize or 0) > 0 and not (b.center and b.center.hkReady) then
    -- a preview stand-in wears only its own sample (on the Details tab, never on the plain Frames
    -- tab preview): the real marker is read from your unit, which every stand-in borrows
    if b.fake then idx = show and show.marker or nil
    elseif GetRaidTargetIndex then idx = GetRaidTargetIndex(u) end
  end
  -- the marker comes back as a secret value (even solo): never compared or counted
  -- with; "if idx" only asks whether there is one, and the sheet cell takes it as it is, the way
  -- Blizzard's own target frame draws it (SetRaidTargetIconTexture: the game's sheet, 4 x 4)
  if not idx then m:Hide() return end
  if m.SetSpriteSheetCell then
    m:SetSpriteSheetCell(idx, 4, 4)
  elseif not issecret(idx) then
    local col, row = (idx - 1) % 4, math.floor((idx - 1) / 4)
    m:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
  else
    m:Hide() return
  end
  self:PlaceMark(b, m)
  m:Show()
end

local function updateCenter(b, u, show)
  local icon = b.center
  -- a ready check first, like Blizzard's raid frames: waiting, then ready or not ready; after it ends
  -- the answers stay a few seconds and anyone who didn't answer counts as not ready (HK.readyState,
  -- set by the ready-check events at the end of the group events)
  if not show and HK.readyState and GetReadyCheckStatus then
    local st = GetReadyCheckStatus(u)
    if issecret(st) then st = nil end
    -- each frame keeps its player's last answer: once the check ends the game answers nothing,
    -- so the icons stay like Blizzard's
    if HK.readyState == "active" then
      if b.hkReadyToken ~= HK.readyToken then b.hkReadyToken, b.hkReadyStatus = HK.readyToken, nil end
      if st then b.hkReadyStatus = st end
    elseif not st and b.hkReadyToken == HK.readyToken - 1 then
      st = b.hkReadyStatus -- (the check that just ended: the finish event moved the token on by one)
    end
    -- an answer heard straight from its event wins (the last one can come in the same moment the
    -- check ends, before this frame redraws)
    local guid = HK.readyAnswers and UnitGUID(u)
    if guid and not issecret(guid) and HK.readyAnswers[guid] then st = HK.readyAnswers[guid] end
    if st then
      if st == "waiting" and HK.readyState == "finished" then st = "notready" end
      -- the raid cut of Blizzard's marks (the plain UI-LFG ones, Blizzard's own constants, carry a heavy
      -- dark halo); Blizzard's constants if this client lacks them
      local raid = st == "ready" and "UI-LFG-ReadyMark-Raid" or st == "notready" and "UI-LFG-DeclineMark-Raid"
        or st == "waiting" and "UI-LFG-PendingMark-Raid"
      local tex = raid and C_Texture.GetAtlasInfo(raid) and raid
        or st == "ready" and (READY_CHECK_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Ready")
        or st == "notready" and (READY_CHECK_NOT_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-NotReady")
        or st == "waiting" and (READY_CHECK_WAITING_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Waiting")
      if tex then
        setCenterAtlas(icon, tex)
        -- Blizzard's raid frames' size, in front of the name (at the rez and summon size, up to 28, its
        -- dark halo would cover the name): the name is what you read in a ready check (who isn't ready)
        HK:PlaceMark(b, icon)
        icon.hkReady = true
        icon:SetAlpha(1)
        icon:Show()
        return
      end
    end
  end
  -- (back to the rez and summon size after a ready check, see styleCell)
  if icon.hkReady then
    icon.hkReady = nil
    if b.hkCenterSize then icon:SetSize(b.hkCenterSize, b.hkCenterSize) end
    icon:ClearAllPoints()
    icon:SetPoint("CENTER")
  end
  local summon = not (show) and C_IncomingSummon and C_IncomingSummon.HasIncomingSummon
    and C_IncomingSummon.HasIncomingSummon(u)
  if not issecret(summon) and summon then
    local status = C_IncomingSummon.IncomingSummonStatus(u)
    local atlas = not issecret(status) and SUMMON_ATLAS[status]
    if atlas then
      setCenterAtlas(icon, atlas)
      icon:SetAlpha(1)
      icon:Show()
      return
    end
  end
  local rez
  if show then rez = show.rez else rez = UnitHasIncomingResurrection and UnitHasIncomingResurrection(u) end
  -- Forever never reports a rez on the way (UnitHasIncomingResurrection stays false during the cast):
  -- your own rez casts are watched instead (HK.myRezUnit, set at the end of this file)
  if not show and HK.myRezUnit and (issecret(rez) or not rez) then
    local same = UnitIsUnit(u, HK.myRezUnit)
    if not issecret(same) and same then rez = true end
  end
  setCenterAtlas(icon, "RaidFrame-Icon-Rez")
  if issecret(rez) then
    icon:Show()
    if icon.SetAlphaFromBoolean then icon:SetAlphaFromBoolean(rez, 1, 0) end
  else
    icon:SetAlpha(1)
    icon:SetShown(rez and true or false)
  end
end

local function setBar(bar, max, cur)
  bar:SetMinMaxValues(0, max)
  bar:SetValue(cur)
end

-- incoming heals and shields: the game fills a heal-prediction calculator with hidden values
-- and we hand the results straight to bars
-- two calculators: one capped at missing health (what the bars draw, plus the "goes past full
-- health" flags), one uncapped (is anything incoming at all, even on someone at full health)
local healCalc, rawCalc
local function newCalc(healMode)
  local calc = CreateUnitHealPredictionCalculator and CreateUnitHealPredictionCalculator() or false
  if calc and Enum.UnitIncomingHealClampMode then
    pcall(calc.SetIncomingHealClampMode, calc, healMode)
    -- shields capped at missing health: "clamped" then means the shield spills past full health
    pcall(calc.SetDamageAbsorbClampMode, calc, Enum.UnitDamageAbsorbClampMode.MissingHealth)
  end
  return calc
end

-- How hard a heal overheals. One heal-prediction calculator per step, each told to call the heal
-- "clamped" only past its own overflow ratio. The game applies the ratio to the hidden values and
-- hands back a yes/no we never read, only pass to SetAlphaFromBoolean. The ratio is a share of
-- MAXIMUM health (clamped when health + incoming > maxHealth * ratio), so the steps mean "wasted
-- more than 10% / 25% / 50% of their health". A share of the heal itself would need math on
-- hidden values, which Forever forbids.
local OVERHEAL_STEPS = { 1.10, 1.25, 1.50 }
local stepCalcs
local stepFlags = {}
local function overhealSteps(u)
  if stepCalcs == nil then
    stepCalcs = {}
    for i, ratio in ipairs(OVERHEAL_STEPS) do
      local calc = newCalc(Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth)
      if not (calc and pcall(calc.SetIncomingHealOverflowPercent, calc, ratio)) then stepCalcs = false break end
      stepCalcs[i] = calc
    end
  end
  for i = 1, #OVERHEAL_STEPS do
    local clamped = false
    if stepCalcs then
      local calc = stepCalcs[i]
      calc:ResetPredictedValues()
      UnitGetDetailedHealPrediction(u, "player", calc)
      clamped = select(4, calc:GetIncomingHeals())
    end
    stepFlags[i] = clamped
  end
  return stepFlags
end

local function prediction(u)
  if healCalc == nil then
    healCalc = newCalc(Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth)
    rawCalc = newCalc(Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MaximumHealth)
  end
  if healCalc and rawCalc then
    healCalc:ResetPredictedValues()
    UnitGetDetailedHealPrediction(u, "player", healCalc)
    local incoming, _, _, overheal = healCalc:GetIncomingHeals()
    local shield = healCalc:GetTotalDamageAbsorbs()
    local _, overflow = healCalc:GetDamageAbsorbs()
    rawCalc:ResetPredictedValues()
    UnitGetDetailedHealPrediction(u, "player", rawCalc)
    local rawIncoming, rawMine = rawCalc:GetIncomingHeals()
    return incoming, shield, overflow, overheal, rawIncoming, rawMine
  end
  -- older API: plain numbers, nil when nothing is incoming
  local inc = UnitGetIncomingHeals(u)
  local abs = UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(u)
  if not issecret(inc) and inc == nil then inc = 0 end
  if not issecret(abs) and abs == nil then abs = 0 end
  return inc, abs, false, false, 0, inc
end

-- An edge warning needs two things: there is something (any shield, any incoming heal) AND it goes
-- past full health. The game's "clamped" yes/no alone is also true at full health with nothing
-- coming. "There is something" uses a 0..1 switch bar (any amount fills it, zero leaves it
-- empty); "goes past" fades the switch's parent in or out. Hidden yes/no values go through
-- SetAlphaFromBoolean.
local GLOW_ALPHA = 0.4
-- the glow image's rectangle sits GLOW_EDGE px in from its border; slices keep corners intact
local GLOW_EDGE, GLOW_SLICE = 12, 18
-- a soft halo just outside a cell (Media/Glow), nine-sliced so it keeps its thickness: the aggro glow
-- and, in the debuff type's color, the dispel glow (one look for both alerts). Starts hidden.
-- the glow sliders (Aggro, Dispel, Target): 0 Off, 5 Border (the color on the trim or border only),
-- 10-100 the halo too, at that strength. "On" stays > 0 everywhere
function HK:HaloAlpha(v) return (v or 0) >= 10 and v / 100 or 0 end
-- how much light each kind of halo adds, so the same slider value looks as strong on all three:
-- white reads far brighter than red, the game's dispel colors (a dark Magic blue...) far weaker.
-- Tuned by eye in game: raise a number for a stronger halo
HK.GLOW_GAIN = { target = 0.9, aggro = 1.3, dispel = 1.6 }
function HK:HaloStrength(kind, v) return self:HaloAlpha(v) * (self.GLOW_GAIN[kind] or 1) end
-- a halo's strength: past full alpha (a gain above 1) the rest goes on its twin, a second copy
-- stacked on it (see makeHalo). `when`: a hidden yes/no (combat), the strength only if yes
function HK:SetHalo(t, e, when)
  local a1, a2 = math.min(e, 1), math.max(e - 1, 0)
  -- (both copies in turn, no list: this runs on every threat update and layout pass)
  for i = 1, t.hkTwin and 2 or 1 do
    local tex, a = i == 1 and t or t.hkTwin, i == 1 and a1 or a2
    if when ~= nil then
      if tex.SetAlphaFromBoolean then tex:SetAlphaFromBoolean(when, a, 0) end
    else
      tex:SetAlpha(a)
    end
  end
end
local function makeHalo(b, owner)
  local t
  -- two copies of the same glow, added on top of each other (a strength up to 2, HK:SetHalo); the
  -- second follows the first's showing and color (hooks), its own alpha set by SetHalo
  for i = 1, 2 do
    local tex = (owner or b):CreateTexture(nil, "BACKGROUND") -- (owner: whose showing it follows)
    tex:SetTexture("Interface\\AddOns\\HealKit\\Media\\Glow")
    if tex.SetTextureSliceMargins then
      tex:SetTextureSliceMargins(GLOW_SLICE, GLOW_SLICE, GLOW_SLICE, GLOW_SLICE)
      if tex.SetTextureSliceMode and Enum.UITextureSliceMode then
        tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
      end
    end
    tex:SetPoint("TOPLEFT", b, "TOPLEFT", -GLOW_EDGE, GLOW_EDGE)
    tex:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", GLOW_EDGE, -GLOW_EDGE)
    tex:SetBlendMode("ADD")
    tex:Hide()
    if i == 1 then t = tex else t.hkTwin = tex end
  end
  local twin = t.hkTwin
  twin:SetAlpha(0)
  hooksecurefunc(t, "Show", function() twin:Show() end)
  hooksecurefunc(t, "Hide", function() twin:Hide() end)
  hooksecurefunc(t, "SetShown", function(_, on) twin:SetShown(on) end)
  hooksecurefunc(t, "SetVertexColor", function(_, r, g, bl, a) twin:SetVertexColor(r, g, bl, a) end)
  return t
end
local function setGlow(tex, overflow, alpha)
  alpha = alpha or GLOW_ALPHA
  if issecret(overflow) then
    if tex.SetAlphaFromBoolean then tex:SetAlphaFromBoolean(overflow, alpha, 0) end
  else
    tex:SetAlpha(overflow and alpha or 0)
  end
end

-- the overheal steps' look: all in Forever's bronze family, never red (red reads as "dying").
-- reach = how far the painted fade comes in from the right edge, alpha = its strength there,
-- light = the edge light this step adds. They stack, so each step is longer, warmer and brighter,
-- and the full edge light only shows at the top step.
local OVERHEAL_LOOK = {
  { color = { 0.80, 0.55, 0.32 }, reach = 10, alpha = 0.45, light = 0.07 }, -- any: bronze
  { color = { 0.94, 0.76, 0.48 }, reach = 20, alpha = 0.5, light = 0.11 },  -- 10%: gold
  { color = { 0.90, 0.58, 0.28 }, reach = 32, alpha = 0.6, light = 0.27 },  -- 25%: deep bronze
  { color = { 0.80, 0.45, 0.22 }, reach = 46, alpha = 0.75, light = 0.45 },  -- 50%: copper
}

-- the stand-ins look mid-fight: a mix of hurt and healthy, picked from the name so each keeps
-- the same health between redraws. Dead stand-ins are empty; overhealed ones stay full.
local HURT = { 1, 0.86, 0.61, 1, 0.93, 0.47, 0.74, 1, 0.55, 0.9 }
local POWER = { 0.92, 0.7, 0.45, 1, 0.58, 0.81, 0.33, 0.66 }
-- warriors fill rage, rogues spend energy, everyone else uses mana
local FAKE_POWER = { WARRIOR = "RAGE", ROGUE = "ENERGY", HUNTERPET = "FOCUS" }

local function nameHash(name)
  local h = 0
  for i = 1, #name do h = h + name:byte(i) end
  return h
end
local fakeHealth
-- (shared with Showcase.lua: the raid video starts a clicked stand-in's heal from what it shows)
function HK:FakeHealth(show, name) return fakeHealth(show, name) end
fakeHealth = function(show, name)
  if show.dead then return 0, 0 end
  if show.overheal then return nil end
  if show.hp then return show.hp, show.inc or 0 end
  return HURT[nameHash(name) % #HURT + 1], 0
end

local actOut

-- the group's healer stand-in is the player, if they play a class that heals
local HEALS = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true }
local function fakeIdentity(fake)
  local opts = fake[4]
  if opts and opts.me then
    local _, cls = UnitClass("player")
    -- the Solo preview is you, whatever your class
    if HEALS[cls] or HK.preview == 1 then return UnitName("player"), cls end
  end
  return fake[1], fake[2]
end

-- the HoT segment's look: the heal's green, starting a step paler than the incoming heal (so you
-- see where the heal ends) and fading out to the right, healing that trickles in
local HOT_FILL = { 0.45, 1, 0.45, 0.4 }
local HOT_PALE = { 0.62, 1, 0.66, 0.5 } -- (on a green health bar: HK:TintPrediction)
function HK:StyleHoT(b)
  local tex, c = b.hot:GetStatusBarTexture(), b.hkPredGreen and HOT_PALE or HOT_FILL
  b.hot:SetStatusBarColor(c[1], c[2], c[3], c[4])
  if tex.SetGradient and CreateColor then
    tex:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], c[4]), CreateColor(c[1], c[2], c[3], 0.05))
  end
end

-- the HoT segment: the healing your HoTs still have to give (HoTs.lua); max is the bar's maximum
local function setHoTs(b, max, amount)
  setBar(b.hot, max, amount or 0)
end

-- Overheal looks (Details tab). The game hides health and heals in combat, so the amount
-- wasted is never worked out here: the same uncapped heal is drawn again where only its overflow
-- can show, and the game's own drawing does the rest.
-- - Past the edge: a box outside the frame's right side (fixed: anchored to the frame, never to the
--   moving health) holds a copy of the heal bar that starts where health ends, shifted by the trim,
--   so what shows outside is exactly the heal past full health. Its width is the free room to the
--   right (HK:MeasureOverRoom); a frame with a neighbor right there shows Over the bar instead.
-- - Over the bar: a copy filling from the right edge, cut to the health that's there with a MASK
--   anchored to the health fill. What shows is the heal past full health, drawn back from where
--   health ends. A mask, not a clipping frame: a clipping frame whose edge follows hidden values
--   stops drawing in restricted content (e.g. with a dispellable debuff up).
-- Shields (Details tab, Shields) use the same two places. The game fills missing health with heals
-- first, then the shield, so each shield copy starts where the heal's copy ends and holds the whole
-- shield: only the part past full health shows, right after the heal's. The heal's copy is then
-- there for its length even when Overheal shows the glow (drawn invisible, see ShowOverhealLook).
function HK:BuildOverhealLooks(b, c, health, barsTop)
  local fill = health:GetStatusBarTexture()
  local edge = CreateFrame("Frame", nil, c)
  edge:SetClipsChildren(true)
  edge:Hide()
  -- the same look as Over the bar (light green + the heal's stripes), a little shorter than the bar
  -- and clear of the trim, so it reads as heal spilling out rather than a piece of the frame
  local eb = CreateFrame("StatusBar", nil, edge)
  eb:SetStatusBarTexture(FLAT)
  eb:SetStatusBarColor(0.35, 1, 0.35, 0.4)
  eb:SetMinMaxValues(0, 1)
  eb:SetValue(0)
  local es = eb:CreateTexture(nil, "ARTWORK", nil, 2)
  es:SetAllPoints(eb:GetStatusBarTexture())
  es:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  es:SetHorizTile(true)
  es:SetVertTile(true)
  es:SetVertexColor(0.35, 1, 0.35, 0.9)
  b.overEdge, b.overEdgeBar = edge, eb

  local wrap = CreateFrame("StatusBar", nil, health)
  wrap:SetFrameLevel(barsTop)
  wrap:SetReverseFill(true)
  wrap:SetPoint("TOPRIGHT", health, "TOPRIGHT")
  wrap:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT")
  wrap:SetStatusBarTexture(FLAT)
  wrap:SetStatusBarColor(0.35, 1, 0.35, 0.4)
  wrap:SetMinMaxValues(0, 1)
  wrap:SetValue(0)
  -- (clamped to black past its rect, nearest pixel: the default wrap bleeds past the edge and smooth
  -- filtering draws a dark rim)
  local mask = health:CreateMaskTexture()
  mask:SetPoint("TOPLEFT", health, "TOPLEFT")
  mask:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  mask:SetTexture(FLAT, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
  local wf = wrap:GetStatusBarTexture()
  wf:AddMaskTexture(mask)
  -- stripes like a shield's, in the heal's green: they read on a green health bar too
  local stripes = wrap:CreateTexture(nil, "ARTWORK", nil, 2)
  stripes:SetAllPoints(wf)
  stripes:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  stripes:SetHorizTile(true)
  stripes:SetVertTile(true)
  stripes:SetVertexColor(0.35, 1, 0.35, 0.9)
  stripes:AddMaskTexture(mask)
  wrap:Hide()
  b.overWrap = wrap

  -- the shield past the edge: Blizzard's shield look (the same as the shield in missing health),
  -- so it reads as the same shield running on outside the frame. In the edge box, not inside the
  -- heal's copy (that one is invisible when Overheal shows the glow)
  local efill = eb:GetStatusBarTexture()
  local se = CreateFrame("StatusBar", nil, edge)
  se:SetPoint("TOPLEFT", efill, "TOPRIGHT")
  se:SetPoint("BOTTOMLEFT", efill, "BOTTOMRIGHT")
  se:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Fill")
  se:SetStatusBarColor(1, 1, 1, 1)
  se:SetMinMaxValues(0, 1)
  se:SetValue(0)
  local ses = se:CreateTexture(nil, "ARTWORK", nil, 2)
  ses:SetAllPoints(se:GetStatusBarTexture())
  ses:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  ses:SetHorizTile(true)
  ses:SetVertTile(true)
  se:Hide()
  b.shieldEdgeBar = se

  -- the shield over the bar: filling back from where the heal's copy starts, cut by the same mask.
  -- See-through white with the shield's stripes, so the health's color still shows under it
  local sw = CreateFrame("StatusBar", nil, health)
  sw:SetFrameLevel(barsTop)
  sw:SetReverseFill(true)
  sw:SetPoint("TOPRIGHT", wf, "TOPLEFT")
  sw:SetPoint("BOTTOMRIGHT", wf, "BOTTOMLEFT")
  sw:SetStatusBarTexture(FLAT)
  sw:SetStatusBarColor(1, 1, 1, 0.3)
  sw:SetMinMaxValues(0, 1)
  sw:SetValue(0)
  local swf = sw:GetStatusBarTexture()
  swf:AddMaskTexture(mask)
  local sws = sw:CreateTexture(nil, "ARTWORK", nil, 2)
  sws:SetAllPoints(swf)
  sws:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  sws:SetHorizTile(true)
  sws:SetVertTile(true)
  sws:AddMaskTexture(mask)
  sw:Hide()
  b.shieldWrap = sw
end

-- sizes and spots that follow the frame (styleCell): barW = the health bar's width, inset = the trim
function HK:PlaceOverhealLooks(b, barW, inset)
  if not b.overEdge then return end
  local health, fill = b.health, b.health:GetStatusBarTexture()
  local edge, eb = b.overEdge, b.overEdgeBar
  edge:ClearAllPoints()
  -- (1 unit clear of the trim, 2 in from the bar's top and bottom)
  edge:SetPoint("TOPLEFT", health, "TOPRIGHT", inset + 1, -2)
  edge:SetPoint("BOTTOMLEFT", health, "BOTTOMRIGHT", inset + 1, 2)
  edge:SetWidth(math.max(0.01, b.overRoom or 0))
  eb:ClearAllPoints()
  eb:SetPoint("TOPLEFT", fill, "TOPRIGHT", inset + 1, 0)
  eb:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", inset + 1, 0)
  eb:SetWidth(barW)
  b.overWrap:SetWidth(barW)
  b.shieldEdgeBar:SetWidth(barW)
  b.shieldWrap:SetWidth(barW)
end

-- which looks this frame shows now, for the heal and for the shield ("glow", "edge" or "wrap"),
-- showing only their pieces; force picks one for both (the plain preview: none of them). Past the
-- edge needs a few units of free room; without it (a neighbor right there: inner raid columns,
-- rows) that frame shows Over the bar instead, so someone who picked a bar always sees a bar.
-- A shield bar needs the heal's copy in the same place for its start: that copy then shows only if
-- Overheal picked it (alpha), and is only placed otherwise
function HK:ShowOverhealLook(b, force)
  if not b.overEdge then return "glow", "glow" end
  local heal = force or self.db.overhealLook or "glow"
  local shield = force or self.db.shieldLook or "glow"
  local room = (b.overRoom or 0) >= 4
  if heal == "edge" and not room then heal = "wrap" end
  if shield == "edge" and not room then shield = "wrap" end
  local key = heal .. "+" .. shield
  if b.overLookShown ~= key then
    b.overLookShown = key
    b.overEdge:SetShown(heal == "edge" or shield == "edge")
    b.overEdgeBar:SetAlpha(heal == "edge" and 1 or 0)
    b.shieldEdgeBar:SetShown(shield == "edge")
    b.overWrap:SetShown(heal == "wrap" or shield == "wrap")
    b.overWrap:SetAlpha(heal == "wrap" and 1 or 0)
    b.shieldWrap:SetShown(shield == "wrap")
  end
  return heal, shield
end

-- Past the edge picked where it can't show (Details, Highlights): one line under Overheal or Shields
-- (key: overhealLook or shieldLook) saying why, from the settings of the group size being edited, and
-- the id of the setting that fixes it (for its Show me link); nil when it works. The heal or shield
-- shows on each frame's right on screen, whichever way the frames grow, and Pet side is the side on
-- screen, so the same advice holds both ways. Without a layout per group size, the same settings
-- make the raid's frames too
local NOTES = {
  overhealLook = { rows = "Rows put the next player's frame where the heal would show. Set Groups to Columns.",
    raid = "In a raid, groups side by side leave no room, so heals show Over the bar.",
    pets = "Your pets sit where the heal would show. Set Pet side to On the left.",
    party = "Works in a party. In a raid with groups side by side, heals show Over the bar." },
  shieldLook = { rows = "Rows put the next player's frame where the shield would show. Set Groups to Columns.",
    raid = "In a raid, groups side by side leave no room, so shields show Over the bar.",
    pets = "Your pets sit where the shield would show. Set Pet side to On the left.",
    party = "Works in a party. In a raid with groups side by side, shields show Over the bar." },
}
function HK:OverhealNote(key)
  local d, L = self.db, self.L
  local text = NOTES[key or "overhealLook"]
  if d[key or "overhealLook"] ~= "edge" then return nil end
  local layout = self:PerGroupShown() and self:EditingLayout() or nil
  local rows = d.groupDirection == "rows"
  if rows and layout ~= "solo" then return L[text.rows], "groupDirection" end
  -- (no room when groups sit side by side; one group per line leaves it)
  if layout and HK.RAID_LAYOUTS[layout] and not (self:GroupsAcross() == 1 and not rows) then return L[text.raid] end
  if not rows and d.petFrames ~= "off" and d.petSide ~= "left" then return L[text.pets], "petSide" end
  if not layout then return L[text.party] end
  return nil
end

-- the free room right of each shown frame, for Past the edge: up to 40% of the bar, never into the
-- next frame. All or nothing per layout: if any frame of it has no room (side by side,
-- Rows), every frame of that layout shows Over the bar, so one group never
-- mixes two looks. The real frames and the preview are two layouts; the target frame decides alone.
-- Out of combat, after every layout; then the heals are drawn again
function HK:MeasureOverRoom()
  if InCombatLockdown() then return end
  local function gather(lists)
    local cells = {}
    for _, list in ipairs(lists) do
      for _, b in ipairs(list or {}) do
        local p = b.GetParent and b:GetParent()
        if b.overEdge and p and p:IsShown() and (b:IsShown() or (b.unit and not b.fake and UnitExists(b.unit))) then
          cells[#cells + 1] = b
        end
      end
    end
    return cells
  end
  -- pet frames always show Over the bar (narrow, and beside their owner): they need no room of their
  -- own, but the frames around them still can't spill over them
  local function gatherPets(lists, owners)
    local pets = gather(lists)
    for _, b in ipairs(owners) do
      if b.petCell and b.petCell.overEdge and b.petCell:IsShown() then pets[#pets + 1] = b.petCell end
    end
    for _, b in ipairs(pets) do
      b.overRoom = 0
      b.overEdge:SetWidth(0.01)
      b.overLookShown = nil
    end
    return pets
  end
  -- each cell's room against the others (and the extra ones, e.g. the group for the target)
  local function measure(cells, others)
    for _, b in ipairs(cells) do
      local r, t, bt = b:GetRight(), b:GetTop(), b:GetBottom()
      local room = 0
      if r and t and bt then
        room = math.floor((b.health:GetWidth() or 0) * 0.4)
        for _, list in ipairs({ cells, others or {} }) do
          for _, o in ipairs(list) do
            local l, ot, ob = o:GetLeft(), o:GetTop(), o:GetBottom()
            if o ~= b and l and ot and ob and l >= r - 0.5 and ot > bt + 0.5 and ob < t - 0.5 then
              room = math.min(room, l - r - 1)
            end
          end
        end
      end
      b.overRoom = math.max(0, room - 1) -- (the 1-unit gap from the trim comes out of it)
    end
    local fits = true
    for _, b in ipairs(cells) do if b.overRoom < 4 then fits = false end end
    for _, b in ipairs(cells) do
      if not fits then b.overRoom = 0 end
      b.overEdge:SetWidth(math.max(0.01, b.overRoom))
      b.overLookShown = nil
    end
    return fits
  end
  local real = gather({ self.partyCells, self.raidCells })
  local realPets = gatherPets({ self.petCells, self.raidPetCells }, {})
  local preview = gather({ self.previewCells })
  local previewPets = gatherPets({}, preview)
  local target = self.targetCell and gather({ { self.targetCell } }) or {}
  measure(real, realPets)
  measure(preview, previewPets)
  local around = {}
  for _, list in ipairs({ real, realPets }) do for _, b in ipairs(list) do around[#around + 1] = b end end
  measure(target, around)
  for _, list in ipairs({ real, realPets, preview, previewPets, target }) do
    for _, b in ipairs(list) do
      if b.unit then pcall(self.CellParts.health, b, b.unit) end
    end
  end
end

local function setPrediction(b, u)
  if b.fake then
    -- stand-ins never show your real heals (they all borrow your unit): only what they act out.
    -- The plain preview (every tab but Display) shows no heals, shields or glows at all.
    b.inc:SetValue(0)
    setHoTs(b, 1, 0)
    b.shield:SetValue(0)
    b.glowSwitch:SetValue(0)
    b.glowGate:SetAlpha(0)
    for _, l in ipairs(b.overhealLevels) do l.gate:SetAlpha(0) end
    -- (the look pieces empty too: each stand-in fills only what it acts out)
    if b.overEdge then
      for _, bar in ipairs({ b.overEdgeBar, b.overWrap, b.shieldEdgeBar, b.shieldWrap }) do bar:SetValue(0) end
    end
    HK:ShowOverhealLook(b, HK.plainPreview and "glow" or nil)
    if not HK.plainPreview then actOut(b) end
    return
  end
  local max = UnitHealthMax(u)
  local incoming, shield, overflow, overheal, rawIncoming, rawMine = prediction(u)
  setBar(b.inc, max, incoming)
  setHoTs(b, max, HK.HoTRemaining and HK:HoTRemaining(u))
  setBar(b.shield, max, shield)
  -- Overheal and Shields on Past the edge / Over the bar: the game draws the same uncapped heal and
  -- the whole shield again where only their part past full health shows (HK:BuildOverhealLooks).
  -- The heal's copy goes in for either one: the shield's copy starts where it ends. Shown, it holds the
  -- whole heal; only placing the shield (Overheal elsewhere), the heal capped at missing health, so
  -- the shield starts right at full health with no gap where the hidden overheal would be
  local heal, shieldLook = HK:ShowOverhealLook(b)
  if heal == "edge" then setBar(b.overEdgeBar, max, rawIncoming)
  elseif shieldLook == "edge" then setBar(b.overEdgeBar, max, incoming) end
  if heal == "wrap" then setBar(b.overWrap, max, rawIncoming)
  elseif shieldLook == "wrap" then setBar(b.overWrap, max, incoming) end
  if shieldLook == "edge" then setBar(b.shieldEdgeBar, max, shield)
  elseif shieldLook == "wrap" then setBar(b.shieldWrap, max, shield) end
  -- Shields on Edge glow: Blizzard's light at the right edge when the shield spills past full
  -- health; with a bar showing the spill itself, the light stays off
  if shieldLook == "glow" then
    b.glowSwitch:SetValue(shield)
    setGlow(b.glowGate, overflow)
  else
    b.glowSwitch:SetValue(0)
    b.glowGate:SetAlpha(0)
  end
  -- overheal: the heal segment stays green; the steps at the right edge say how much is wasted.
  -- Step 1 is the main calculator's own "clamped" (any overheal), the rest come from overhealSteps.
  -- In combat these flags are hidden values: only ever handed to setGlow, never tested.
  -- On Past the edge / Over the bar the glow steps stay off
  local steps = heal == "glow" and overhealSteps(u)
  for i, l in ipairs(b.overhealLevels) do
    if steps then
      l.switch:SetValue(rawIncoming)
      l.light:SetValue(rawIncoming)
      if i == 1 then setGlow(l.gate, overheal, 1) else setGlow(l.gate, steps[i - 1], 1) end
    else
      l.gate:SetAlpha(0)
    end
  end
end

-- preview players acting out heals, shields and overheal
actOut = function(b)
  local show = b.fake[4]
  local heal, shieldLook = HK:ShowOverhealLook(b)
  -- a shield worth 14% of their health (your own stand-in too, for a moment after Shields changes)
  local shielded = show and (show.shield or show.shieldDemo)
  if shielded and shieldLook == "glow" then
    b.glowSwitch:SetValue(1)
    setGlow(b.glowGate, true)
  end
  local hp, inc = nil, 0
  if show then hp, inc = fakeHealth(show, b.fake[1]) end
  if hp then
    setBar(b.health, 1, hp)
    setBar(b.inc, 1, inc)
    setHoTs(b, 1, show.hot) -- a HoT acted out
    -- a shield on someone hurt shows as Blizzard's striped segment after the heals
    setBar(b.shield, 1, shielded and math.min(0.14, 1 - hp - inc - (show.hot or 0)) or 0)
  end
  -- Shields on Past the edge / Over the bar: the whole shield after the heal's copy; only what
  -- doesn't fit in their missing health shows (the full-health stand-ins)
  if shielded and shieldLook ~= "glow" and b.overEdge then
    local edge = shieldLook == "edge"
    setBar(edge and b.overEdgeBar or b.overWrap, 1, inc or 0)
    setBar(edge and b.shieldEdgeBar or b.shieldWrap, 1, 0.14)
  end
  -- (your stand-in shows only the shield while it's acted out: its overheal would fill Past the edge)
  if show and show.overheal and not show.shieldDemo then
    -- overheal = 1 to 4: how hard this preview player is being overhealed
    local level = show.overheal == true and 1 or show.overheal
    -- Past the edge / Over the bar: that much heal past full health (a share of the bar)
    if heal ~= "glow" then
      local over = ({ 0.06, 0.15, 0.3, 0.55 })[level] or 0.06
      setBar(heal == "edge" and b.overEdgeBar or b.overWrap, 1, (1 - (hp or 1)) + over)
      return
    end
    for i, l in ipairs(b.overhealLevels) do
      l.switch:SetValue(1)
      l.light:SetValue(1)
      setGlow(l.gate, level >= i, 1)
    end
  end
end


-- (for the later Frame files)
F.addSheen = addSheen
-- the role icon on a texture of its own, top-left corner: the 16 px role art up to 16, the 64 px art above
function F.setRoleTexture(tex, role, size)
  if issecret(role) or not ROLE_ATLAS[role or ""] then return false end
  local atlas = size > 16 and HK.ROLE_ATLAS_BIG[role] or ROLE_ATLAS[role]
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
    tex:SetAtlas(atlas)
  else
    local l, r, t, b = ROLE_COORDS[role]:match("(%d+):(%d+):(%d+):(%d+)")
    tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    tex:SetTexCoord(l / 64, r / 64, t / 64, b / 64)
  end
  return true
end
-- the class icon, next to the role: the game's square class art, its own edge cropped off like a spell
-- icon's, so it takes HealKit's bronze mini trim like the other small icons
function F.setClassTexture(tex, cls)
  if issecret(cls) or not cls or not CLASS_COORDS[cls] then return false end
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("classicon-" .. cls:lower())
  if info and (info.file or info.filename) then
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local w, h = (r - l) * 0.02, (b - t) * 0.02
    tex:SetTexture(info.file or info.filename)
    tex:SetTexCoord(l + w, r - w, t + h, b - h)
  else
    local c = CLASS_COORDS[cls]
    tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    tex:SetTexCoord(c[1], c[2], c[3], c[4])
  end
  return true
end
F.updateCenter = updateCenter
F.setBar = setBar
F.makeHalo = makeHalo
F.OVERHEAL_LOOK = OVERHEAL_LOOK
F.POWER = POWER
F.FAKE_POWER = FAKE_POWER
F.nameHash = nameHash
F.fakeHealth = fakeHealth
F.fakeIdentity = fakeIdentity
F.setPrediction = setPrediction
