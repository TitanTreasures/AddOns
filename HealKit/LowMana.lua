-- Low mana (Frames, Highlights), two warnings with a level each: Red mana bars below (everyone's in
-- your group) and Blue screen edges below (your own mana only). The game hides mana from addons, in and out of combat, so the addon
-- never reads the number: a step curve (1 below the level, 0 above) is evaluated by the game on the
-- hidden mana percent, and the result goes straight into an alpha. The glow is always there, at alpha
-- 0 until its curve opens it, and it pulses on its own; nothing here ever tests the mana.
local _, HK = ...

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local BLUE = { 0.05, 0.35, 1 }
local EDGE_ALPHA = 0.68 -- the edges' color at the screen border, at the top of the pulse
local NO_MANA = { WARRIOR = true, ROGUE = true }
-- the pulse breathes between full and 45%, at the pace of the game's own low-health warning
local PULSE_LOW, PULSE_TIME = 0.45, 0.5236

local curves = {} -- setting key -> { curve, level }
local glow, pulse, pulseAnim, fadeIn
local demoUntil, glowDemo = 0, false

local function curvesSupported()
  return C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent and Enum and Enum.LuaCurveType
    and Enum.LuaCurveType.Step and true or false
end

local function playerHasMana()
  local _, class = UnitClass("player")
  return not (class and NO_MANA[class])
end

-- the glow: four soft gradients along the screen's edges. glow takes the curve's alpha, fader the
-- slider demo's fade-in, and pulse breathes
local function buildGlow()
  glow = CreateFrame("Frame", nil, UIParent)
  glow:SetAllPoints(UIParent)
  glow:SetFrameStrata("BACKGROUND")
  glow:EnableMouse(false)
  glow:SetAlpha(0)
  local fader = CreateFrame("Frame", nil, glow)
  fader:SetAllPoints(glow)
  fadeIn = fader:CreateAnimationGroup()
  local f = fadeIn:CreateAnimation("Alpha")
  f:SetFromAlpha(0)
  f:SetToAlpha(1)
  f:SetDuration(0.4)
  f:SetSmoothing("OUT")
  pulse = CreateFrame("Frame", nil, fader)
  pulse:SetAllPoints(fader)
  local ag = pulse:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(PULSE_LOW)
  a:SetDuration(PULSE_TIME)
  a:SetSmoothing("IN_OUT")
  pulseAnim = ag
  local on = CreateColor(BLUE[1], BLUE[2], BLUE[3], EDGE_ALPHA)
  local off = CreateColor(BLUE[1], BLUE[2], BLUE[3], 0)
  local function edge(p1, p2, horizontal, size, fromFar)
    local t = pulse:CreateTexture(nil, "BACKGROUND")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horizontal then t:SetHeight(size) else t:SetWidth(size) end
    -- the color at the screen's border, fading toward the middle
    if horizontal then
      t:SetGradient("VERTICAL", fromFar and off or on, fromFar and on or off)
    else
      t:SetGradient("HORIZONTAL", fromFar and off or on, fromFar and on or off)
    end
  end
  edge("TOPLEFT", "BOTTOMLEFT", false, 140)
  edge("TOPRIGHT", "BOTTOMRIGHT", false, 140, true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true, 110)
  edge("TOPLEFT", "TOPRIGHT", true, 90, true)
end

-- the curve for a level setting (nil when Off or when the game has no curves)
local function curveFor(key)
  local at = HK.db and HK.db[key] or 0
  local c = curves[key]
  if c and c.at == at then return c.curve end
  local curve
  if at > 0 and curvesSupported() then
    local ok, made = pcall(C_CurveUtil.CreateCurve)
    if ok and made then
      made:SetType(Enum.LuaCurveType.Step)
      made:AddPoint(0, 1)
      made:AddPoint(at / 100 + 0.005, 0) -- (at the level counts as low: red at 30% with a 30% warning)
      curve = made
    end
  end
  curves[key] = { curve = curve, at = at }
  return curve
end

function HK:RebuildLowMana()
  wipe(curves)
  self:UpdateLowManaGlow()
  if self.RedrawAllCells then self:RedrawAllCells() end
end

-- a frame's red mana bar: the Red mana bars curve's result for that player (0 when Off)
function HK:LowManaAlpha(u)
  local c = curveFor("lowManaAt")
  if not c then return 0 end
  local ok, a = pcall(UnitPowerPercent, u, MANA, false, c)
  if ok then return a end
  return 0
end

-- the preview's stand-ins have a plain mana share, so their red bar is a plain comparison
function HK:LowManaFakeAlpha(share)
  local at = (self.db and self.db.lowManaAt or 0) / 100
  return (at > 0 and share <= at) and 1 or 0
end

-- moving a slider: your stand-in low on mana for 3 seconds; the Blue screen edges slider shows the glow too, at full
function HK:LowManaDemoOn() return GetTime() < demoUntil end
function HK:LowManaGlowDemo() return glowDemo and GetTime() < demoUntil end
function HK:LowManaDemo(withGlow)
  local untilT = GetTime() + 3
  -- (the glow fades in once when the demo starts, not on every slider step)
  -- (the glow shows only while Blue screen edges is on: moved to Off, nothing flashes)
  withGlow = withGlow and (self.db and self.db.manaGlowAt or 0) > 0
  local starting = withGlow and not (glowDemo and GetTime() < demoUntil)
  demoUntil = untilT
  glowDemo = withGlow and true or false
  if starting and fadeIn then fadeIn:Play() end
  self:RebuildLowMana()
  C_Timer.After(3.05, function()
    if demoUntil == untilT then
      self:UpdateLowManaGlow()
      if self.RedrawAllCells then self:RedrawAllCells() end
    end
  end)
end

function HK:UpdateLowManaGlow()
  if not glow then return end
  local c = curveFor("manaGlowAt")
  local demo = glowDemo and self:LowManaDemoOn()
  -- (the slider's demo holds the glow at full, so you see what you're setting; the pulse runs only
  -- while the glow can show for real)
  local live = playerHasMana() and c ~= nil and not demo
  if live and not pulseAnim:IsPlaying() then pulseAnim:Play() elseif not live and pulseAnim:IsPlaying() then pulseAnim:Stop() end
  if not live then pulse:SetAlpha(1) end
  if not playerHasMana() then
    glow:SetAlpha(0)
  elseif demo then
    glow:SetAlpha(1)
  elseif not c or UnitIsDeadOrGhost("player") then
    glow:SetAlpha(0)
  else
    local ok, a = pcall(UnitPowerPercent, "player", MANA, false, c)
    if not ok or not pcall(glow.SetAlpha, glow, a) then glow:SetAlpha(0) end
  end
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then
    buildGlow()
    watch:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    watch:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    watch:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    watch:RegisterEvent("PLAYER_ENTERING_WORLD")
    watch:RegisterEvent("PLAYER_DEAD")
    watch:RegisterEvent("PLAYER_ALIVE")
    watch:RegisterEvent("PLAYER_UNGHOST")
    HK:RebuildLowMana()
    -- (a Reset or any settings change lays the frames out again: the glow follows it)
    hooksecurefunc(HK, "Layout", function() HK:UpdateLowManaGlow() end)
    return
  end
  HK:UpdateLowManaGlow()
end)

-- Tell your group when you're out of mana (Frames, Highlights, off to start). The game hides your mana
-- from addons, but its "Not enough mana" error is readable: when a spell fails for lack of mana, one
-- line goes to your group's chat, then nothing for 30 seconds. Never solo or in a battleground.
local OOM_QUIET = 30
local lastOom = 0
local function groupChannel()
  local _, kind = IsInInstance()
  if kind == "pvp" then return nil end
  local instance = LE_PARTY_CATEGORY_INSTANCE
  if instance and IsInGroup(instance) then return "INSTANCE_CHAT" end
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
  return nil
end
local function isOutOfMana(kind, text)
  if HK.issecret(kind) or HK.issecret(text) then return false end
  if LE_GAME_ERR_OUT_OF_MANA and kind == LE_GAME_ERR_OUT_OF_MANA then return true end
  return ERR_OUT_OF_MANA ~= nil and text == ERR_OUT_OF_MANA
end
local oom = CreateFrame("Frame")
oom:RegisterEvent("UI_ERROR_MESSAGE")
oom:SetScript("OnEvent", function(_, _, kind, text)
  if not (HK.db and HK.db.oomMessage) or not isOutOfMana(kind, text) then return end
  local now = GetTime()
  if now - lastOom < OOM_QUIET then return end
  local channel = groupChannel()
  if not channel then return end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  -- (in the Debug report, so a blocked send right after it shows which channel the game refused)
  if HK.DebugLog then HK:DebugLog("oom", "out-of-mana message to %s%s", channel, InCombatLockdown() and ", in combat" or "") end
  if pcall(send, HK.L["Out of mana!"], channel) then lastOom = now end
end)
