-- HealKit frames, part 5 of 5: layout: anchor, Move bars, target frame, preview stand-ins, groups and raid placement.
-- Shared helpers come from the earlier Frame files through HK.F (see FrameArt.lua).
local _, HK = ...
local F = HK.F
local issecret = F.issecret
local L = F.L
local EDGE = F.EDGE
local T = F.T
local readTrim = F.readTrim
local FAKE = F.FAKE
local FAKE_PET = F.FAKE_PET
local FAKE_TARGET = F.FAKE_TARGET
local edgeBorder = F.edgeBorder
local placeTrim = F.placeTrim
local applyDispelLook = F.applyDispelLook
local ICON_IN = F.ICON_IN
local ICON_GAP = F.ICON_GAP
local createCell = F.createCell
local healthTextSize = F.healthTextSize
local markAurasDirty = F.markAurasDirty
local onUpdate = F.onUpdate
local showSampleDispel = F.showSampleDispel

-- moving the Aggro glow or Dispel glow slider: your stand-in shows that state while you adjust it
-- and 3 seconds after (one at a time), so the glow you're tuning is always there to see. The same
-- for a shield (Shields) and the Out of combat look (FrameOpacity reads previewDemo)
function HK:PreviewDemo(what)
  if what == "lowmana" or what == "lowmanaglow" then
    if self.LowManaDemo then self:LowManaDemo(what == "lowmanaglow") end
    return
  end
  self.previewDemo = what
  local untilT = GetTime() + 3
  self.previewDemoUntil = untilT
  local function apply()
    for _, b in ipairs(self.previewCells) do
      local o = b.fake and b.fake[4]
      -- (Solo preview only: in a group Brightwell already shows aggro)
      if o and o.me then o.threat = (self.previewDemo == "aggro" and self.preview == 1) and 3 or nil end
      -- (the Target slider: you play your own target in the Solo preview; in a group Torvak does)
      if o and o.me then o.targeted = (self.previewDemo == "target" and self.preview == 1) or nil end
      -- (the Shields choice: a shield on your stand-in, at full health, so the look shows in every preview)
      if o and o.me then o.shieldDemo = (self.previewDemo == "shield") or nil end
      showSampleDispel(b)
    end
  end
  apply()
  C_Timer.After(3.05, function()
    if self.previewDemoUntil == untilT then
      self.previewDemo = nil
      apply()
    end
  end)
end

function HK:SetPlainPreview(on)
  self.plainPreview = on
  markAurasDirty()
  for _, b in ipairs(self.previewCells) do showSampleDispel(b) end
end

-- redraw buff and debuff icons on the next tick (after an aura setting changes)
function HK:RefreshAuras()
  markAurasDirty()
  self:RefreshAuraContainers()
end

-- Scale (Layout tab, 50-200%): the whole set of frames grows or shrinks together (bars, trim,
-- text, icons, the Move bar), so the trim keeps its proportions; width and height only stretch the
-- frames. The saved spot is in screen units (UIParent's), so the frames stay where you put them.
-- 100% on the slider is 1.1x: with the trim, the frames read best a touch bigger than their raw
-- size
local BASE_SCALE = 1.1
function HK:FrameScale()
  return (self.db.frameScale or 100) / 100 * BASE_SCALE
end
-- the anchor just dragged, placed again from what was saved (so the next re-place can't move it)
function HK:PlaceAnchorFor(a)
  if a == self.targetAnchor then self:PlaceTargetAnchor()
  elseif a == self.buffAnchor then if self.PlaceBuffAnchor then self:PlaceBuffAnchor() end
  else self:PlaceAnchor() end
end
function HK:PlaceAnchor()
  local p, k = self.db.point, self:FrameScale()
  if not InCombatLockdown() then self.anchor:SetScale(k) end
  k = self.anchor:GetScale()
  self.anchor:ClearAllPoints()
  self.anchor:SetPoint(p[1], UIParent, p[2], p[3] / k, p[4] / k)
end

-- Grow from changed: the Move bar stays exactly where it is and the frames grow away from it (under
-- it from a top corner, over it from a bottom corner): the bar is the anchor you placed
function HK:KeepFirstFrame(before)
  if InCombatLockdown() or not before then return end
  local now, p = self.db.growFrom or "TOPLEFT", self.db.point
  local wasBottom, isBottom = before:find("BOTTOM") ~= nil, now:find("BOTTOM") ~= nil
  -- where the bar's left edge sits from the anchor: on it (left), one frame back (right; one less
  -- than a frame: the containers the frames hang from are 1 x 1, so their right edge is already 1 to
  -- the right of their left edge), or half a frame back (from the middle, centered on the anchor)
  local w = self.db.width
  local function barLeft(c)
    if c == "TOP" or c == "BOTTOM" then return -(w - 1) / 2 end
    return c:find("RIGHT") and -(w - 1) or 0
  end
  local k = self:FrameScale() -- (the frames' units, turned into the saved screen units)
  p[3] = p[3] + (barLeft(before) - barLeft(now)) * k
  -- the bar sits 2 above the anchor's top (top corners) or 2 under its bottom (bottom corners, 1 lower
  -- on the 1 x 1 container): moving the anchor by the bar's height + 5 keeps the bar still
  -- (and twice the target frame's room, Show your target: the bar sits past it on both sides)
  local dy = ((self.handle and self.handle:GetHeight() or 18) + 5 + 2 * self:TargetRoom()) * k
  if wasBottom ~= isBottom then p[4] = p[4] + (isBottom and dy or -dy) end
  self:PlaceAnchor()
end

-- a small gold-trimmed tab, one frame wide, shown only while the setup window is open; its inside
-- warms up on hover (Blizzard's trim art can't be brightened)
local function createHandle(anchor)
  local h = CreateFrame("Frame", nil, anchor)
  h:SetSize(HK.db.width, 18)
  h:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
  local glow -- (made below; the trim's restyle places it)
  HK:AddTrim(h, 0.7, function(_, inset)
    if not glow then return end
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", inset, -inset)
    glow:SetPoint("BOTTOMRIGHT", -inset, inset)
  end)
  local fs = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER", 0, 1)
  fs:SetText(L["Move"])
  h.label = fs
  -- on hover: a soft warm light added inside (like Blizzard's button highlight) and the word brightens
  -- (a bronze fill reads muddy against the bronze trim)
  glow = h:CreateTexture(nil, "ARTWORK")
  glow:SetPoint("TOPLEFT", T.inset, -T.inset)
  glow:SetPoint("BOTTOMRIGHT", -T.inset, T.inset)
  glow:SetColorTexture(1, 0.82, 0.5, 0.14)
  glow:SetBlendMode("ADD")
  glow:Hide()
  -- lit while hovered, and all through a drag (the cursor can slip off the bar mid-move)
  function h:SetLit(on)
    glow:SetShown(on)
    if on then fs:SetTextColor(1, 0.95, 0.8) else fs:SetTextColor(1, 0.82, 0) end
  end
  h:SetScript("OnEnter", function() h:SetLit(true) end)
  h:SetScript("OnLeave", function() if not HK.moving then h:SetLit(false) end end)
  h:EnableMouse(true)
  h:RegisterForDrag("LeftButton")
  h:SetScript("OnDragStart", function()
    if not InCombatLockdown() then
      anchor:StartMoving()
      HK.moving = anchor -- (the group's anchor, or the target frame's own: Show your target)
    end
  end)
  h:SetScript("OnDragStop", function() HK:StopMoving() end)
  h:Hide()
  return h
end

-- drop the frames where they are. Also called as combat starts (just before the frames lock), so a
-- drag never carries on through a fight
function HK:StopMoving()
  if not self.moving or InCombatLockdown() then return end
  local a = self.moving
  self.moving = nil
  a:StopMovingOrSizing()
  for _, h in ipairs({ self.handle, self.targetHandle, self.buffHandle }) do
    if h and h.SetLit then h:SetLit(h:IsMouseOver()) end
  end
  -- the spot from where the anchor really is: its center against the screen's, in its own units.
  -- (GetPoint after a drag comes back off at the 1.1 scale: placed again from it, the frames
  -- drop about half a frame)
  local k = a:GetScale()
  local ax, ay = a:GetCenter()
  local ux, uy = UIParent:GetCenter()
  if not ax or not ux then return end
  local r = UIParent:GetEffectiveScale() / a:GetEffectiveScale() -- (the screen's units into the anchor's)
  local x, y = ax - ux * r, ay - uy * r
  -- (the target frame's own spot is saved with the frames' look: per group size when that's on)
  -- (Quick Buff's own spot too, Buffs tab: per group size when that's on)
  if a == self.targetAnchor then self.db.targetPoint = { "CENTER", "CENTER", x * k, y * k }
  elseif a == self.buffAnchor then self.db.buffPoint = { "CENTER", "CENTER", x * k, y * k }
  else self.db.point = { "CENTER", "CENTER", x * k, y * k } end
  if self.DebugLog then
    self:DebugLog("moved", "%s dragged by you and dropped (saved spot %d,%d)", a == self.targetAnchor and "Target frame"
      or a == self.buffAnchor and "Quick Buff bar" or "Your frames", math.floor(x * k + 0.5), math.floor(y * k + 0.5))
  end
  self:PlaceAnchorFor(a) -- (pinned there now: the drag's own anchoring is dropped)
end

-- right-click on the minimap button: the Move bar without the setup window, and away again. A fight
-- can only put it away (nothing moves in combat), and never in screenshot mode
function HK:ToggleMoveBar()
  local h = self.handle
  if not h or self.shotActive then return end
  if h:IsShown() then
    self:StopMoving()
    h:Hide()
  elseif not InCombatLockdown() then
    h:Show()
  end
end

-- the small "Target" word over the target frame (placed with it: placeTarget)
local TARGET_LABEL_H = 13 -- (the word's line and a unit of air under it)
local function addTargetLabel(b)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetText(L["Target"])
  b.targetLabel = fs
end

-- Show your target: the room its frame takes on the far side from where the frames grow (0 when
-- off), and the gap to the frames (a few units at least, so it never reads as one of the group)
function HK:TargetGap() return math.max(self:FrameGap(), 4) end
-- "off", "above" (attached to your frames) or "own" (its own spot and Move bar); off in screenshot
-- mode. Show frames (Never, or a group size's box unticked) hides your group frames, not this one:
-- it keeps its own setting
function HK:TargetMode()
  local d = self.db
  if self.shotActive then return "off" end
  return (d.targetFrame == "above" or d.targetFrame == "own") and d.targetFrame or "off"
end
function HK:TargetRoom()
  if self:TargetMode() ~= "above" then return 0 end
  return self:TargetGap() + self.db.height + TARGET_LABEL_H
end

-- In its own frame: its own anchor (the top of the "Target" word), placed like the frames' from a
-- saved spot. The first time, exactly where it sat above (or under) your frames, so nothing jumps
local function attachedSpot()
  local a, d = HK.anchor, HK.db
  local left, top = a:GetLeft(), a:GetTop()
  if not left or not top then return nil end
  local c = d.growFrom or "TOPLEFT"
  local side = HK:GrowSide()
  local x = side == "RIGHT" and left + 1 - d.width or side == "" and left - (d.width - 1) / 2 or left
  -- (one step further out: in its own frame the frames' Move bar sits between your frames and the
  -- target frame; the target's own gap gives the bar the same air above and below)
  local step = HK:TargetGap()
  local y = c:find("BOTTOM") and top - 1 - HK:TargetGap() - step or top + HK:TargetGap() + d.height + TARGET_LABEL_H + step
  local k = a:GetScale()
  return { "TOPLEFT", "BOTTOMLEFT", x * k, y * k }
end
function HK:PlaceTargetAnchor()
  local t = self.targetAnchor
  if not t or InCombatLockdown() or self.moving == t then return end
  if not self.db.targetPoint then self.db.targetPoint = attachedSpot() end
  local p, k = self.db.targetPoint, self:FrameScale()
  if not p then return end
  t:SetScale(k)
  t:ClearAllPoints()
  t:SetPoint(p[1], UIParent, p[2], p[3] / k, p[4] / k)
end

-- the target frame's Move bar and its "Target" word show only with the frames' Move bar (settings
-- window, welcome): in play the frame has no caption, like other healing frames
function HK:SyncTargetBars()
  local bars = self.handle and self.handle:IsShown() or false
  -- Quick Buff in its own spot (Buffs tab): its Move bar comes and goes with the frames' one,
  -- like the target frame's. With no buff to cast, a sample button shows under it (RefreshBuffs)
  if self.buffHandle then
    local want = (bars and self.db.buffHelper and self.BuffPlace and self:BuffPlace() == "own") and true or false
    self.buffHandle:SetWidth(self.db.width)
    if self.buffHandle:IsShown() ~= want then
      if not want and self.moving == self.buffAnchor then self:StopMoving() end
      self.buffHandle:SetShown(want)
      if self.RefreshBuffs then self:Soon("buffs", function() HK:RefreshBuffs() end) end
    end
  end
  if self.targetHandle then
    self.targetHandle:SetWidth(self.db.width)
    self.targetHandle:SetShown(bars and self:TargetMode() == "own")
  end
  -- the word above the frame: only above your frames (in its own frame, its bar says "Target")
  if self.targetCell then self.targetCell.targetLabel:SetShown(bars and self:TargetMode() ~= "own") end
  -- with the bars up and no frame in the target's spot (no stranger targeted, and no preview on the
  -- Healing and Buffs tabs), a dim empty frame there, so the bar or the word sits on something and
  -- you see where the frame will come
  local t = self.targetCell
  if not t then return end
  local ph = self.targetPlaceholder
  if not ph then
    ph = CreateFrame("Frame", nil, UIParent)
    ph:SetAllPoints(t)
    ph:SetFrameStrata(t:GetFrameStrata())
    local fill = ph:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0, 0, 0, 0.35)
    local e = edgeBorder(ph, "BORDER", 1)
    for _, tex in pairs(e) do tex:SetVertexColor(0.45, 0.4, 0.3) tex:SetAlpha(0.6) tex:Show() end
    -- what the empty box is, in quiet grey (a blank box reads as unfinished; a made-up
    -- player there could pass for a real one)
    local word = ph:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    word:SetPoint("LEFT", 4, 0)
    word:SetPoint("RIGHT", -4, 0)
    word:SetWordWrap(false)
    word:SetText(L["Your target"])
    ph:Hide()
    self.targetPlaceholder = ph
    -- (the real frame comes and goes with your target: the placeholder follows)
    self.targetFrame:HookScript("OnShow", function() HK:SyncTargetBars() end)
    self.targetFrame:HookScript("OnHide", function() HK:SyncTargetBars() end)
  end
  local filled = t:IsVisible() or (self.previewTarget and self.previewTarget:IsVisible())
  ph:SetShown(bars and self:TargetMode() ~= "off" and not filled)
end

-- the target frame's state driver: shown for a friendly target outside your group, in combat too.
-- Out of combat, targeting yourself (or your pet) hides it, or you'd show twice; the fight brings
-- the plain rule back (`fighting`: combat starting, the last unlocked moment), so in a fight your
-- own frame can show twice (the conditionals can't tell "you" apart)
-- hide and show the frames in one press (keybind, /kit toggle). Its own flag, per character
-- and saved, so a hidden UI stays hidden after a /reload or relog; Show frames is never touched (it's
-- saved per group size layout). Hidden = the live frames behave as with Show frames on Never;
-- Blizzard's group frames stay hidden, Quick Buff works as with Never, the setup window's preview
-- still shows (it's how you set the frames up). In combat the press waits for the fight to end.
function HK:FramesHidden() return self.cdb and self.cdb.framesHidden or false end
function HK:ShowMode() return self:FramesHidden() and "never" or self.db.showFrames end
function HK:ToggleFramesHidden()
  if not (self.cdb and self.anchor) then return end
  local now = self:FramesHidden()
  local cur = self.pendingHidden
  if cur == nil then cur = now end
  local want = not cur
  if InCombatLockdown() then
    if want == now then
      self.pendingHidden = nil -- (pressed twice in the same fight: nothing left to do)
      self:Print(L["your frames stay as they are."])
    else
      self.pendingHidden = want
      self:Print(want and L["your frames will hide after this fight."] or L["your frames will show after this fight."])
    end
    self:Safe("framesHidden", function() self:ApplyFramesHidden(self.pendingHidden) end)
    return
  end
  self:ApplyFramesHidden(want)
end
function HK:ApplyFramesHidden(want)
  self.pendingHidden = nil
  if want == nil or want == self:FramesHidden() then return end
  self.cdb.framesHidden = want or nil
  self:Layout()
  self:TargetDriver()
  if self.RefreshEditBoxes then self:RefreshEditBoxes() end
  if self.RefreshBuffs then self:RefreshBuffs() end
  self:Print(want and L["frames hidden. Do it again to show them."] or L["frames shown."])
end

function HK:TargetDriver(fighting)
  local f = self.targetFrame
  if not f or InCombatLockdown() or self.preview > 0 then return end
  local rule = "hide"
  if self:TargetMode() ~= "off" and not self:FramesHidden() then
    -- Who it shows (Target tab). [harm] is the game's own UnitCanAttack test, run by the state driver
    -- in combat too. Clicks on an enemy
    -- cast the Target tab's Clicks on enemies (Bindings.lua: harmbutton).
    -- Anyone you target: the game's own rule, you and your group included (anyone you can
    -- help or attack: never a vendor no click works on). Else friends outside your group only
    local everyone = self.db.targetEveryone
    -- (nodead on enemies: [harm] stays true on a dead monster, so the frame stays up; a dead friend
    -- keeps it, to rez them)
    rule = everyone and "[@target,help] show; [@target,harm,nodead] show; hide" or "[@target,help,noparty,noraid] show; hide"
    if not fighting and not everyone then
      local me = UnitIsUnit("target", "player")
      local pet = UnitIsUnit("target", "pet")
      if (not issecret(me) and me) or (not issecret(pet) and pet) then rule = "hide" end
    end
  end
  -- (Fade out of combat on Hidden: like the group's frames, only in a fight)
  if rule ~= "hide" and (self.db.oocFade or 0) >= 100 then rule = "[nocombat] hide; " .. rule end
  if rule ~= self.targetRule then
    RegisterStateDriver(f, "visibility", rule)
    self.targetRule = rule
  end
end

function HK:CreateFrames()
  local a = CreateFrame("Frame", "HealKitAnchor", UIParent)
  a:SetSize(1, 1)
  a:SetMovable(true)
  a:SetClampedToScreen(true)
  self.anchor = a
  self:PlaceAnchor()
  self.handle = createHandle(a)
  -- Show your target in its own frame: its own anchor and Move bar (placed in Layout)
  local ta = CreateFrame("Frame", "HealKitTargetAnchor", UIParent)
  ta:SetSize(1, 1)
  ta:SetMovable(true)
  ta:SetClampedToScreen(true)
  self.targetAnchor = ta
  self.targetHandle = createHandle(ta)
  -- its bar says what it moves: "Target" (the word above the frame is then not needed)
  self.targetHandle.label:SetText(L["Target"])
  -- Quick Buff in its own spot (Buffs tab): its own anchor and Move bar, like the target's.
  -- The button hangs from this anchor's top left; placed from db.buffPoint (PlaceBuffAnchor)
  local ba = CreateFrame("Frame", "HealKitBuffAnchor", UIParent)
  ba:SetSize(1, 1)
  ba:SetMovable(true)
  ba:SetClampedToScreen(true)
  self.buffAnchor = ba
  self.buffHandle = createHandle(ba)
  self.buffHandle.label:SetText(L["Quick Buff"])
  -- (drawn over your frames: right under them, the bar would sit behind your last frame;
  -- it only shows while you set things up)
  self.buffHandle:SetFrameStrata("HIGH")
  -- (with the frames' bar, wherever that is shown or hidden from)
  hooksecurefunc(self.handle, "Show", function() HK:SyncTargetBars() end)
  hooksecurefunc(self.handle, "Hide", function() HK:SyncTargetBars() end)

  self.party = CreateFrame("Frame", "HealKitParty", a)
  self.party:SetPoint("TOPLEFT")
  self.party:SetSize(1, 1)
  for i, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
    local b = createCell(self.party, "HealKitParty" .. i, u)
    b.ownerIndex = i -- its pet's frame is HK.petCells[i]
    RegisterUnitWatch(b)
    HK:EnableHover(b) -- hover keys and the wheel cast on this frame while the cursor is on it
    self.partyCells[i] = b
  end

  -- pets in a party (yours too, solo): a narrower frame next to their owner (placePets). Each
  -- shows only while that pet exists, like the players' frames, so a pet summoned mid-fight
  -- appears on its own in its slot.
  self.pets = CreateFrame("Frame", "HealKitPets", a)
  self.pets:SetPoint("TOPLEFT")
  self.pets:SetSize(1, 1)
  for i, u in ipairs({ "pet", "partypet1", "partypet2", "partypet3", "partypet4" }) do
    local b = createCell(self.pets, "HealKitPet" .. i, u)
    b.isPet = true
    RegisterUnitWatch(b)
    HK:EnableHover(b)
    self.petCells[i] = b
  end

  self.raid = CreateFrame("Frame", "HealKitRaid", a)
  self.raid:SetPoint("TOPLEFT")
  self.raid:SetSize(1, 1)
  for i = 1, 40 do
    local b = createCell(self.raid, "HealKitRaid" .. i, "raid" .. i)
    RegisterUnitWatch(b)
    HK:EnableHover(b) -- hover keys and the wheel cast on this frame while the cursor is on it
    self.raidCells[i] = b
  end

  self.raidPets = CreateFrame("Frame", "HealKitRaidPets", a)
  self.raidPets:SetPoint("TOPLEFT")
  self.raidPets:SetSize(1, 1)
  for i = 1, 40 do
    local b = createCell(self.raidPets, "HealKitRaidPet" .. i, "raidpet" .. i)
    b.isPet = true
    RegisterUnitWatch(b)
    HK:EnableHover(b)
    self.raidPetCells[i] = b
  end

  -- Show your target (Frames tab, off by default): one more frame for
  -- a friendly player or NPC outside your group, so your clicks heal and buff them too. Its holder's
  -- state driver shows it (TargetDriver); the frame itself stays shown inside it
  self.targetFrame = CreateFrame("Frame", "HealKitTarget", a)
  self.targetFrame:SetPoint("TOPLEFT")
  self.targetFrame:SetSize(1, 1)
  self.targetFrame:Hide()
  local t = createCell(self.targetFrame, "HealKitTargetCell", "target")
  t.isTarget = true
  addTargetLabel(t)
  t.targetLabel:Hide() -- (only with the Move bars: SyncTargetBars)
  HK:EnableHover(t)
  self.targetCell = t

  self.previewFrame = CreateFrame("Frame", "HealKitPreview", a)
  self.previewFrame:SetPoint("TOPLEFT")
  self.previewFrame:SetSize(1, 1)
  -- (its 40 stand-ins and their pets are built the first time the preview shows: EnsurePreview)

  for _, b in ipairs(self.cells) do self:WatchCell(b) end
  a:SetScript("OnUpdate", onUpdate)
end

-- the preview's stand-ins, built the first time the preview shows (settings window, screenshots):
-- most sessions never open it, and they are a third of HealKit's frames and memory.
-- Called from Layout, which only runs out of combat
local built = 0 -- stand-ins built so far (in order, so the preview's groups stay the same)
local function buildStandIn(i)
  local b = createCell(HK.previewFrame, "HealKitPreview" .. i, "player", FAKE[(i - 1) % #FAKE + 1])
  b:Hide()
  HK.previewCells[i] = b
  -- its pet, if it plays a pet class (b.petCell, placed with it in Layout)
  if FAKE_PET[i] then
    local p = createCell(HK.previewFrame, "HealKitPreviewPet" .. i, "player", FAKE_PET[i])
    p.isPet = true
    p:Hide()
    b.petCell = p
  end
  showSampleDispel(b)
  -- its clicks: built after login, it misses ApplyBindings (every stand-in is you, so a click heals
  -- you: the video shot depends on it; out of combat, like both callers)
  HK:ApplyToCell(b)
  if b.petCell then HK:ApplyToCell(b.petCell) end
  built = i
end
function HK:EnsurePreview()
  if self.previewBuilt then return true end
  if InCombatLockdown() then return false end
  for i = built + 1, 40 do buildStandIn(i) end -- (whatever the pre-build hasn't done yet)
  if not self.previewTarget then
    local t = createCell(self.previewFrame, "HealKitPreviewTarget", "player", FAKE_TARGET)
    t.isTarget = true
    addTargetLabel(t)
    t:Hide()
    self:ApplyToCell(t)
    self.previewTarget = t
  end
  self.previewBuilt = true
  self:RefreshAuraContainers(true) -- (their icons sized like everyone's)
  return true
end
-- the settings window opened: build the stand-ins 5 per frame in the background (on the Healing
-- tab, which has no preview), so the first Layout or Display click finds them ready
function HK:PrebuildPreview()
  if self.previewBuilt or self.prebuilding then return end
  self.prebuilding = true
  local ticker
  ticker = C_Timer.NewTicker(0, function()
    if self.previewBuilt or InCombatLockdown() then
      ticker:Cancel()
      self.prebuilding = nil
      return
    end
    for i = built + 1, math.min(built + 5, 40) do buildStandIn(i) end
    if built >= 40 then
      ticker:Cancel()
      self.prebuilding = nil
      self:EnsurePreview()
    end
  end)
end

-- everything the Layout and Display tabs control: size, bar heights, icon sizes, name size
-- the names' font at a given size, for every alphabet: Blizzard's small font is a "family" that
-- switches to a Cyrillic, Korean or Chinese font when a name needs it. SetFont with its file keeps
-- only the Latin one, so Cyrillic names don't show. One
-- family per size, built from Blizzard's own members; if the game can't, a plain SetFont.
local ALPHABETS = { "roman", "korean", "simplifiedchinese", "traditionalchinese", "russian" }
local CYRILLIC_FONT = "Fonts\\FRIZQT___CYR.TTF"
local cyrillicOK
local function cyrillicFont() -- does this client ship it? (SetFont says no for a missing file)
  if cyrillicOK == nil then
    local probe = UIParent:CreateFontString(nil, "OVERLAY")
    local ok, res = pcall(probe.SetFont, probe, CYRILLIC_FONT, 12, "")
    cyrillicOK = ok and res ~= false
  end
  return cyrillicOK
end
local nameFonts = {}
local function nameFont(size)
  if nameFonts[size] ~= nil then return nameFonts[size] end
  local family = false
  if CreateFontFamily and GameFontHighlightSmall.GetFontObjectForAlphabet then
    local members = {}
    for _, alphabet in ipairs(ALPHABETS) do
      local ok, obj = pcall(GameFontHighlightSmall.GetFontObjectForAlphabet, GameFontHighlightSmall, alphabet)
      local file, _, flags = (ok and obj or GameFontHighlightSmall):GetFont()
      -- Cyrillic: Blizzard's own serif font in its Cyrillic cut (an English client's small font has
      -- no Cyrillic member, so names fall back to a thin system font)
      if alphabet == "russian" and cyrillicFont() then file = CYRILLIC_FONT end
      if file then members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = flags or "" } end
    end
    local ok, f = pcall(CreateFontFamily, "HealKitName" .. size, members)
    if ok and f then
      local r, g, bl = GameFontHighlightSmall:GetTextColor()
      pcall(f.SetTextColor, f, r, g, bl)
      -- and its shadow, so the names read the same on bright bars
      local sx, sy = GameFontHighlightSmall:GetShadowOffset()
      local sr, sg, sb, sa = GameFontHighlightSmall:GetShadowColor()
      pcall(f.SetShadowOffset, f, sx or 1, sy or -1)
      pcall(f.SetShadowColor, f, sr or 0, sg or 0, sb or 0, sa or 1)
      -- each alphabet is its own font inside the family and draws with its own shadow: give every
      -- one the same shadow, or Cyrillic, Korean and Chinese names show without it
      if f.GetFontObjectForAlphabet then
        for _, alphabet in ipairs(ALPHABETS) do
          local okM, m = pcall(f.GetFontObjectForAlphabet, f, alphabet)
          if okM and m and m ~= f then
            pcall(m.SetShadowOffset, m, sx or 1, sy or -1)
            pcall(m.SetShadowColor, m, sr or 0, sg or 0, sb or 0, sa or 1)
          end
        end
      end
      family = f
    end
  end
  nameFonts[size] = family
  return family
end

local function styleCell(b)
  local d = HK.db
  local manaH = d.manaHeight
  -- a pet at half height (under its owner) has no room for the trim, a power bar and the divider:
  -- health only there
  if b.isPet and b:GetHeight() < 32 then manaH = 0 end
  -- (INSET and GAP: the trim's band, or the thin border with Bronze trim Off, see readTrim)
  b.fillTex:ClearAllPoints()
  b.fillTex:SetPoint("TOPLEFT", T.inset - 1, -(T.inset - 1))
  b.fillTex:SetPoint("BOTTOMRIGHT", -(T.inset - 1), T.inset - 1)
  b.mana:ClearAllPoints()
  b.mana:SetPoint("BOTTOMLEFT", T.inset, T.inset)
  b.mana:SetPoint("BOTTOMRIGHT", -T.inset, T.inset)
  b.health:ClearAllPoints()
  b.health:SetPoint("TOPLEFT", T.inset, -T.inset)
  b.health:SetPoint("BOTTOMRIGHT", -T.inset, T.inset + (manaH > 0 and manaH + T.gap or 0))
  b.mana:SetHeight(math.max(manaH, 1))
  b.mana:SetShown(manaH > 0)
  -- where the five-second rule lights up: exactly over the trim's divider, so its copy of the art
  -- lines up pixel for pixel
  b.divider:ClearAllPoints()
  b.divider:SetPoint("BOTTOMLEFT", 0, T.inset + manaH)
  b.divider:SetPoint("BOTTOMRIGHT", 0, T.inset + manaH)
  b.divider:SetHeight(T.gap)
  b.divider:SetShown(manaH > 0)
  placeTrim(b, manaH)
  -- the frame's own size (set just before): pet frames are narrower than the Layout tab's width
  local w, h = b:GetWidth(), b:GetHeight()
  b.inc:SetWidth(w - 2 * T.inset)
  HK:PlaceOverhealLooks(b, w - 2 * T.inset, T.inset)
  b.hot:SetWidth(w - 2 * T.inset)
  b.cost:SetWidth(w - 2 * T.inset)
  b.shield:SetWidth(w - 2 * T.inset)
  local s = math.max(d.iconSize, 1)
  for i, icon in ipairs(b.buffs) do
    icon:SetSize(s, s)
    HK.RecutIcon(icon.tex, s) -- (the corner cut for this size)
    icon:ClearAllPoints()
    icon:SetPoint("TOPRIGHT", -(ICON_IN + (i - 1) * (s + ICON_GAP)), -ICON_IN)
  end
  for _, icon in ipairs(b.debuffs) do
    icon:SetSize(s, s)
    HK.RecutIcon(icon.tex, s)
  end
  HK:PlaceOwnDebuffs(b)
  if b.defSample then
    b.defSample:SetSize(s, s)
    HK.RecutIcon(b.defSample.tex, s)
    b.defSample:ClearAllPoints()
    b.defSample:SetPoint("BOTTOMRIGHT", -(ICON_IN + (b.hkCornerShift or 0)), ICON_IN)
  end
  HK:SetHalo(b.aggroGlow, HK:HaloStrength("aggro", d.aggroGlow))
  local cs = math.min(h - 2 * T.inset - 4, 28)
  b.center:SetSize(cs, cs)
  b.hkCenterSize = cs
  if b.dispelButtons then
    -- (the game can lock one of its aura buttons to addons, e.g. in a battleground: skip it, like
    -- sizeSlots does, and never let one error stop the rest)
    for _, btn in ipairs(b.dispelButtons) do
      if not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext() then pcall(applyDispelLook, btn) end
    end
  end
  showSampleDispel(b)
  if b.sampleDispel then
    local ds = HK:DispelSize()
    b.sampleDispel:SetSize(ds, ds)
    HK.RecutIcon(b.sampleDispel.icon, ds)
    b.sampleDispel:ClearAllPoints()
    b.sampleDispel:SetPoint("BOTTOMLEFT", ICON_IN, ICON_IN)
  end
  local ms = math.max(d.missingSize or 0, 1) -- (the marks have their own size, Details tab)
  for i, t in ipairs(b.missing) do
    t:SetSize(ms, ms)
    HK.RecutIcon(t, ms)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMRIGHT", -(ICON_IN + (b.hkCornerShift or 0) + (i - 1 + (b.hkMarkShift or 0)) * (ms + ICON_GAP)), ICON_IN)
  end
  -- name text Off hides the name
  b.nameFS:SetShown(d.fontSize > 0)
  local font, _, flags = GameFontHighlightSmall:GetFont()
  -- pet frames are half as wide: a slightly smaller name fits a couple more letters
  local nameSize = b.isPet and math.floor(d.fontSize * 0.85 + 0.5) or d.fontSize
  local family = nameFont(math.max(nameSize, 1))
  if family then b.nameFS:SetFontObject(family) else b.nameFS:SetFont(font, math.max(nameSize, 1), flags) end
  -- (a new font brings its own white: the name keeps the color its look gave it)
  if b.hkNameR then b.nameFS:SetTextColor(b.hkNameR, b.hkNameG, b.hkNameB) end
  -- the shadow on the text itself, so every alphabet gets it (set on the family, it only reaches the
  -- Latin font)
  local sx, sy = GameFontHighlightSmall:GetShadowOffset()
  local sr, sg, sb, sa = GameFontHighlightSmall:GetShadowColor()
  b.nameFS:SetShadowOffset(sx or 1, sy or -1)
  b.nameFS:SetShadowColor(sr or 0, sg or 0, sb or 0, sa or 1)
  local hs = healthTextSize(b)
  b.pctText:SetFont(font, hs, flags)
  b.pctSize = hs
  -- a step softer than the name: who first, then how much
  b.pctText:SetTextColor(0.86, 0.86, 0.86)

  -- the name and the health text are one block (name, then the number under it) placed at the top,
  -- the middle or the bottom of the frame: Text position on the Display tab
  local pos = d.namePosition
  local hasName, hasHealth = d.fontSize > 0, d.healthText ~= "off"
  local box = b.pctBox -- a full-width strip the health text is centered in
  local LINE_GAP = 2 -- between the two lines (touching reads cramped at big sizes)
  b.nameFS:ClearAllPoints()
  box:ClearAllPoints()
  b.pctText:ClearAllPoints()
  b.pctText:SetPoint("CENTER", box, "CENTER")
  box:SetHeight(hs + 2)
  -- not enough room for both (short frames, a thick power bar): the number goes to the bar's right edge
  local barH = h - (d.manaHeight > 0 and d.manaHeight + 1 or 0)
  -- a pet under its owner (half height): no power bar there (manaH), but the trim takes its band at
  -- the top and bottom; measured without them two lines "fit" and the name sticks out above the bar.
  -- Pets only, so other frames keep their look
  if b.isPet then barH = h - (manaH > 0 and manaH + 1 or 0) - 2 * T.inset end
  local squeezed = false
  -- (a pet too short for two lines is squeezed with the health text off too: Dead / Offline then
  -- sits at the right edge instead of cramped under the name)
  if hasName and (hasHealth or b.isPet) and barH < nameSize + hs + 6 + LINE_GAP then
    b.pctText:ClearAllPoints()
    b.pctText:SetPoint("RIGHT", b.health, "RIGHT", -4, 0)
    hasHealth = false
    squeezed = true
  end
  if hasName and hasHealth then
    if pos == "bottom" then
      box:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", 3, 1)
      box:SetPoint("BOTTOMRIGHT", b.health, "BOTTOMRIGHT", -3, 1)
      b.nameFS:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, LINE_GAP)
      b.nameFS:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 0, LINE_GAP)
    else
      if pos == "top" then
        -- (clear of the role and class icons in the top-left corner, the same on both sides so the
        -- name stays centered)
        local row = ((d.roleIconSize or 0) > 0 and d.roleIconSize + 2 or 0) + ((d.classIconSize or 0) > 0 and d.classIconSize + 2 or 0)
        b.nameFS:SetPoint("TOPLEFT", 3 + row, -2)
        b.nameFS:SetPoint("TOPRIGHT", -3 - row, -2)
      else -- middle: the pair centered, so the name sits a little above the middle
        local up = (hs + 2 + LINE_GAP) / 2
        b.nameFS:SetPoint("LEFT", 3, up)
        b.nameFS:SetPoint("RIGHT", -3, up)
      end
      box:SetPoint("TOPLEFT", b.nameFS, "BOTTOMLEFT", 0, -LINE_GAP)
      box:SetPoint("TOPRIGHT", b.nameFS, "BOTTOMRIGHT", 0, -LINE_GAP)
    end
  else
    -- one line only: it takes the spot itself
    local y = pos == "top" and "TOP" or pos == "bottom" and "BOTTOM" or ""
    local dy = y == "TOP" and -2 or y == "BOTTOM" and 2 or 0
    -- a centered name with Dead / Offline under it: the pair is centered instead (the word alone hangs
    -- low and runs into the bar's bottom edge); applied here too when the word already shows,
    -- or every layout pass drops the name back to the middle for a tick (it jumps on a slider)
    -- (squeezed: the word sits at the right edge, not under the name, so no lift: it would push a
    -- dead pet's name into the top trim)
    b.nameMid = hasName and y == "" and not squeezed or nil
    if b.nameMid then
      -- the game can hand back the word and its height as hidden values: measuring them errors
      -- and stops the whole layout pass. A hidden word counts as shown, height then 10
      local word = b.status:GetText()
      local shown = issecret(word) or (word and word ~= "")
      local h = b.status:GetStringHeight()
      if issecret(h) or not h then h = 10 end
      dy = shown and (h + 2) / 2 or 0
      b.nameLifted = dy
    else
      b.nameLifted = nil
    end
    b.nameFS:SetPoint(y .. "LEFT", 3, dy)
    -- (the number at the bar's right edge: the name stays left of it, centered in what's left, so
    -- "1240 (62%)" never runs into a pet's name. Room for the longest text of that style)
    local room = 0
    b.wordRoom = nil
    if squeezed and b.isPet then -- (pets only: on other compact frames the name keeps almost no room)
      local chars = ({ percent = 4, missing = 5, health = 5, both = 10 })[d.healthText] or 5
      room = math.ceil(chars * hs * 0.6) + 4
      -- health text off: only Dead / Offline ever shows there, so the name stays centered and makes
      -- room only while the word shows (the cell's health update moves it)
      if d.healthText == "off" then
        b.wordRoom = { room, y, dy }
        local word = b.status:GetText()
        if not word or word == "" then room = 0 end
      end
    end
    b.wordRoomShown = room
    b.nameFS:SetPoint(y .. "RIGHT", -3 - room, dy)
    if not hasName then
      box:SetPoint(y .. "LEFT", b.health, y .. "LEFT", 3, dy)
      box:SetPoint(y .. "RIGHT", b.health, y .. "RIGHT", -3, dy)
    end
  end
  -- Dead / Offline reads as the name's second line, where the health text goes (that is hidden
  -- then), so it follows Text position instead of sitting on the bottom edge
  b.status:ClearAllPoints()
  if squeezed then
    b.status:SetPoint("RIGHT", b.health, "RIGHT", -4, 0)
  elseif hasName and hasHealth then
    b.status:SetPoint("CENTER", box, "CENTER")
  elseif hasName and pos == "bottom" then
    b.status:SetPoint("BOTTOM", b.nameFS, "TOP", 0, LINE_GAP)
  elseif hasName then
    b.status:SetPoint("TOP", b.nameFS, "BOTTOM", 0, -LINE_GAP)
  else
    b.status:SetPoint("CENTER", b.health, "CENTER")
  end
end

-- Groups side by side (Frames, Layout): how many groups sit next to each other across the screen,
-- the next ones starting a new line under them. Columns: all side by side unless set (one long
-- line, as always); Rows: one per line unless set (stacked, as always). A new line, or two row
-- groups next to each other, gets a little more air so each group reads as its own block.
-- blockGroups: the groups in the block being placed (raid, preview, a party's one)
local GROUP_GAP = 8
local blockGroups = 1
function HK:GroupsAcross()
  local v = self.db.groupsAcross
  if type(v) == "number" and v >= 1 then return v end
  if v == nil and self.db.groupDirection == "rows" then return 1 end
  return 0 -- (all side by side)
end
local function perLine()
  local v = HK:GroupsAcross()
  return v >= 1 and math.min(v, math.max(1, blockGroups)) or math.max(1, blockGroups)
end
-- frame `index` of group `group` (both from 0): how far right and down from the anchor it sits,
-- laid out growing down and right (HK:GrowCorner mirrors it)
local function slotXY(group, index)
  local d, gap = HK.db, HK:FrameGap()
  local per = perLine()
  local line, slot = math.floor(group / per), group % per
  if d.groupDirection == "rows" then
    return slot * (5 * (d.width + gap) + GROUP_GAP) + index * (d.width + gap), line * (d.height + gap)
  end
  return slot * (d.width + gap), line * (5 * (d.height + gap) + GROUP_GAP) + index * (d.height + gap)
end

-- a frame's spot from its group and its place in that group: groups are columns (people stacked
-- down) or rows (people side by side), per the Layout tab
local function place(b, parent, group, index)
  local d = HK.db
  b:SetSize(d.width, d.height)
  styleCell(b)
  b:ClearAllPoints()
  local x, y = slotXY(group, index)
  local c, sx, sy = HK:GrowCorner()
  b:SetPoint(c, parent, c, sx * x, sy * -y)
end

-- Grow direction from the middle: the block is laid out growing right, then its containers step
-- back by half its width, so it stays centered on the Move bar whatever its size. `groups` groups
-- with people in them; `members`: how many in a lone group (a party in a row is as wide as its people)
local function blockWidth(groups, members)
  local d, gap = HK.db, HK:FrameGap()
  if d.groupDirection == "rows" then
    if groups <= 1 then return math.max(1, members or 5) * (d.width + gap) - gap end
    local across = math.min(groups, perLine())
    return (across - 1) * (5 * (d.width + gap) + GROUP_GAP) + math.max(1, members or 5) * (d.width + gap) - gap
  end
  return math.max(1, math.min(groups, perLine())) * (d.width + gap) - gap
end
local function centerOn(width, ...)
  local x = HK:GrowsFromMiddle() and -math.floor(width / 2 + 0.5) or 0
  for i = 1, select("#", ...) do
    local f = select(i, ...)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", HK.anchor, "TOPLEFT", x, 0)
  end
end

-- The rim art has a soft transparent edge: its bronze line sits about 2 px inside the frame, so
-- frames placed edge to edge still show a dark seam between two rims. Space is counted from rim
-- to rim in even 1 px steps: 0 overlaps neighbors by 4 px so their rims merge into one shared line,
-- 4 is frames edge to edge, 6 (the default) leaves room for the aggro glow.
-- the space between two frames, from trim to trim (Blizzard's trim reaches the frame's very edge);
-- from 0
-- With the trim Off, 0 means one shared thin border between neighbors: each frame has its own 1-unit
-- border, so the frames overlap by it (at 0 two borders side by side read as a double line)
function HK:FrameGap()
  return math.max(0, self.db.spacing) - (self:TrimOn() and 0 or EDGE)
end

-- is this unit you (a hidden answer: no). (On HK, not a local: this file is at Lua's 200-locals limit)
function HK:UnitIsYou(u)
  if u == "player" then return true end
  local ok, same = pcall(UnitIsUnit, u, "player")
  return ok and not issecret(same) and same == true
end

-- sort by role: tanks, then healers, then damage, each group on its own
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local function roleRank(unit)
  local role = UnitGroupRolesAssigned(unit)
  if issecret(role) then return 3 end
  return ROLE_ORDER[role or ""] or 3
end

-- the order to lay a group's frames out in: as they come, by role, your own frame first or last
-- in your group (everyone else as they come; a party already starts with you), or your own frame
-- first and the others by role.
-- meOf(v): is this one you
local function ordered(list, rankOf, meOf, existsOf)
  local sort = HK.db.sortBy
  if sort ~= "role" and sort ~= "mefirst" and sort ~= "melast" and sort ~= "meroles" then return list end
  local copy = {}
  for i, v in ipairs(list) do
    local r
    if sort == "role" then r = rankOf(v)
    elseif sort == "meroles" then r = meOf(v) and 0 or rankOf(v)
    else r = meOf(v) and (sort == "mefirst" and 0 or 2) or 1 end
    -- (the party's five slots are fixed: an empty one after you, or "You last" in a party of three would
    -- leave two empty slots above your frame, and move it four frames away when solo)
    if sort ~= "role" and existsOf and not existsOf(v) then r = 4 end
    copy[i] = { v = v, i = i, r = r }
  end
  table.sort(copy, function(a, b) if a.r ~= b.r then return a.r < b.r end return a.i < b.i end)
  for i, e in ipairs(copy) do copy[i] = e.v end
  return copy
end

-- pet frames: on their owner's row, in a narrower column beside the owner's group (the side Pet
-- side picks: HK:PetsBefore), or under their owner at half height (stacked groups, where the next player is on the
-- right). Slots are fixed: frames can't move in combat, and an empty slot just stays empty.
local PET_CLASSES = { HUNTER = true, WARLOCK = true }
local function petSize()
  local d = HK.db
  if d.groupDirection == "rows" then return d.width, math.max(math.floor(d.height / 2), 24) end
  return math.max(math.floor(d.width / 2), 40), d.height
end
-- the corner the frames grow from (Layout tab, Grow from): every layout below is worked out from the
-- top left, then mirrored, so frames on the right or the bottom of the screen grow inward
-- (from the middle, TOP or BOTTOM: laid out growing right, then centered: blockWidth)
function HK:GrowCorner()
  local c = self.db.growFrom or "TOPLEFT"
  if c == "TOP" or c == "BOTTOM" then c = c .. "LEFT" end
  return c, c:find("RIGHT") and -1 or 1, c:find("BOTTOM") and -1 or 1
end
function HK:GrowsFromMiddle()
  local c = self.db.growFrom
  return c == "TOP" or c == "BOTTOM"
end
-- the side the Move bar, the target frame and Quick Buff line up on: "LEFT", "RIGHT", or "" in the
-- middle (anchor points like "TOP" .. side then name the middle of an edge)
function HK:GrowSide()
  if self:GrowsFromMiddle() then return "" end
  return (self.db.growFrom or "TOPLEFT"):find("RIGHT") and "RIGHT" or "LEFT"
end

local function placeAt(b, parent, x, y, w, h)
  b:SetSize(w, h)
  styleCell(b)
  b:ClearAllPoints()
  local c, sx, sy = HK:GrowCorner()
  b:SetPoint(c, parent, c, sx * x, sy * y)
end
-- Pet side (Frames, Arrangement) is the side on screen; the layout below is worked out growing
-- right and then mirrored, so on frames growing left the screen's left is the layout's right.
-- true: the pet goes before its owner in the layout
function HK:PetsBefore()
  local d = self.db
  if d.groupDirection == "rows" then return false end
  local _, sx = self:GrowCorner()
  return (sx == 1) == (d.petSide == "left")
end
-- a player at (x, y): their pet's spot, beside them (columns) or under them (rows)
local function petSpot(x, y)
  local d, gap = HK.db, HK:FrameGap()
  if d.groupDirection == "rows" then return x, y - (d.height + gap) end
  if HK:PetsBefore() then return x - (petSize() + gap), y end
  return x + d.width + gap, y
end

local function placePets(order)
  local d, gap = HK.db, HK:FrameGap()
  local pw, ph = petSize()
  for index, owner in ipairs(order) do
    local x, y = 0, -(index - 1) * (d.height + gap)
    if d.groupDirection == "rows" then x, y = (index - 1) * (d.width + gap), 0 end
    local px, py = petSpot(x, y)
    placeAt(HK.petCells[owner.ownerIndex], HK.pets, px, py, pw, ph)
  end
end

-- raid pets: a Pets column after the last group (a Pets row under the groups when stacked), five per
-- column like a group, with a slot for every hunter and warlock in group order. The slots are set
-- from the roster out of combat, so a pet summoned mid-fight has its place and the groups never move.
-- slot k (1-based) of the pets block that starts after n groups: beside the first line of groups
-- (Columns), or under the last line (Rows)
local function petSlot(n, k)
  local d, gap = HK.db, HK:FrameGap()
  local pw, ph = petSize()
  local block, line = math.floor((k - 1) / 5), (k - 1) % 5
  if d.groupDirection == "rows" then
    local lines = math.ceil(n / perLine())
    return line * (d.width + gap), -(lines * (d.height + gap) + block * (ph + gap))
  end
  n = math.min(n, perLine())
  return n * (d.width + gap) + block * (pw + gap), -line * (d.height + gap)
end

local function layoutRaid()
  -- one column (or row) per raid group that has people in it, in group order
  local members, isPetClass, unknown = {}, {}, {}
  for i = 1, 40 do
    local name, _, group, _, _, cls = GetRaidRosterInfo(i)
    if issecret(name) or name then
      if not issecret(group) and group then
        members[group] = members[group] or {}
        table.insert(members[group], i)
      else
        table.insert(unknown, i) -- (the game didn't say their group)
      end
      -- (a hidden class could be a pet class: keep a slot)
      isPetClass[i] = issecret(cls) or PET_CLASSES[cls or ""] or false
    end
  end
  -- the groups in group order; with You first or You, then tanks and healers your own group comes
  -- first (a battleground can put you in any group), with You last it comes last
  local order, mine = {}, nil
  local sort = HK.db.sortBy
  if sort == "mefirst" or sort == "meroles" or sort == "melast" then
    for g = 1, 8 do
      for _, i in ipairs(members[g] or {}) do
        if HK:UnitIsYou("raid" .. i) then mine = g end
      end
    end
  end
  if mine and sort ~= "melast" then order[1] = mine end
  for g = 1, 8 do if g ~= mine then order[#order + 1] = g end end
  if mine and sort == "melast" then order[#order + 1] = mine end
  local placed, n, owners, others = {}, 0, {}, {}
  -- (how many groups this raid shows, for Groups side by side: the game's groups with people, then blocks of 5)
  blockGroups = math.ceil(#unknown / 5)
  for g = 1, 8 do if members[g] then blockGroups = blockGroups + 1 end end
  blockGroups = math.max(1, blockGroups)
  for _, g in ipairs(order) do
    if members[g] then
      for index, i in ipairs(ordered(members[g], function(r) return roleRank("raid" .. r) end, function(r) return HK:UnitIsYou("raid" .. r) end)) do
        place(HK.raidCells[i], HK.raid, n, index - 1)
        placed[i] = true
        table.insert(isPetClass[i] and owners or others, i)
      end
      n = n + 1
    end
  end
  -- players whose group the game didn't give: blocks of 5 after the groups, never one long column
  -- (a 10-player raid would show 1x10)
  for k, i in ipairs(unknown) do
    place(HK.raidCells[i], HK.raid, n + math.floor((k - 1) / 5), (k - 1) % 5)
    placed[i] = true
    table.insert(isPetClass[i] and owners or others, i)
  end
  n = n + math.ceil(#unknown / 5)
  -- (the width's last column: with Rows, the fullest group sitting in it, groups of three being three
  -- frames wide; the groups in the order they were placed)
  local sizes = {}
  for _, g in ipairs(order) do if members[g] then sizes[#sizes + 1] = #members[g] end end
  for k = 1, math.ceil(#unknown / 5) do sizes[#sizes + 1] = math.min(5, #unknown - (k - 1) * 5) end
  local per = perLine()
  local lastSlot = math.min(#sizes, per) - 1
  local most = 1
  for i, size in ipairs(sizes) do if (i - 1) % per == lastSlot then most = math.max(most, size) end end
  centerOn(blockWidth(n, most), HK.raid, HK.raidPets)
  for i, b in ipairs(HK.raidCells) do
    if not placed[i] then place(b, HK.raid, 0, i - 1) end
  end
  -- hunters and warlocks first; anyone else after them (a pet there is rare, but it gets a spot)
  local pw, ph = petSize()
  local k = 0
  for _, list in ipairs({ owners, others }) do
    for _, i in ipairs(list) do
      k = k + 1
      local x, y = petSlot(n, k)
      placeAt(HK.raidPetCells[i], HK.raidPets, x, y, pw, ph)
    end
  end
end

-- the target frame (or its stand-in): one frame's size, beside the anchor on the far side from
-- where the frames grow (above frames that grow down, under frames that grow up), its word above it
local function placeTarget(b, parent)
  local d = HK.db
  b:SetSize(d.width, d.height)
  styleCell(b)
  local c = d.growFrom or "TOPLEFT"
  local side = HK:GrowSide()
  local gap = HK:TargetGap()
  -- (above or under your frames: from the 1 x 1 spot on the anchor, never the frames' own holder,
  -- which steps back by half the block when they grow from the middle)
  parent = HK.targetFrame or parent
  b:ClearAllPoints()
  if HK:TargetMode() == "own" then
    -- In its own frame: under its word, from its own anchor (the stand-in too, so the preview
    -- shows it where it really goes)
    side = "LEFT"
    b:SetPoint("TOPLEFT", HK.targetAnchor, "TOPLEFT") -- (right under its bar, like the group's)
  elseif c:find("BOTTOM") then
    b:SetPoint("TOP" .. side, parent, "BOTTOM" .. side, 0, -(gap + TARGET_LABEL_H))
  else
    b:SetPoint("BOTTOM" .. side, parent, "TOP" .. side, 0, gap)
  end
  b.targetLabel:ClearAllPoints()
  b.targetLabel:SetPoint("BOTTOM" .. side, b, "TOP" .. side, side == "LEFT" and 2 or side == "RIGHT" and -2 or 0, 1)
end

HK.frameStamp = 0 -- bumped whenever frames may have moved (Layout, frames appearing or leaving)
function HK:Layout()
  self.frameStamp = self.frameStamp + 1
  self:UpdateTimerFont() -- (the icons' countdown: size and on/off, fine in combat)
  self:TintTrim() -- (art color only: fine in combat too)
  self:Safe("layout", function()
    -- Bronze trim on or Off: the frames, Quick Buff and the Move bar change look together, out of
    -- combat only (the bars move: in combat it waits with the rest of the layout)
    readTrim()
    self:StyleTrimPanels()
    if self.anchor:GetScale() ~= self:FrameScale() and not self.shotActive then self:PlaceAnchor() end
    self:StyleMiniTrims() -- (the small trims on the icons; after the scale: their border is in screen pixels)
    self.handle:SetWidth(self.db.width) -- with the frames: in combat both wait for the fight to end
    -- the Move bar sits on the anchor's side: above frames that grow down, under frames that grow up
    -- (past the target frame's spot when Show your target is on: the bar stays outermost)
    local corner = self.db.growFrom or "TOPLEFT"
    local side = self:GrowSide()
    local room = self:TargetRoom()
    local targetOn = self:TargetMode() ~= "off"
    if self:TargetMode() == "own" then self:PlaceTargetAnchor() end
    if self.BuffPlace and self:BuffPlace() == "own" then self:PlaceBuffAnchor() end
    self.handle:ClearAllPoints()
    if corner:find("BOTTOM") then
      self.handle:SetPoint("TOP" .. side, self.anchor, "BOTTOM" .. side, 0, -2 - room)
    else
      self.handle:SetPoint("BOTTOM" .. side, self.anchor, "TOP" .. side, 0, 2 + room)
    end
    if self.preview > 0 and self:EnsurePreview() then
      UnregisterStateDriver(self.party, "visibility")
      UnregisterStateDriver(self.raid, "visibility")
      UnregisterStateDriver(self.pets, "visibility")
      UnregisterStateDriver(self.raidPets, "visibility")
      UnregisterStateDriver(self.targetFrame, "visibility")
      self.targetRule = nil
      self.party:Hide()
      self.raid:Hide()
      self.pets:Hide()
      self.raidPets:Hide()
      self.targetFrame:Hide()
      self.previewFrame:Show()
      -- Show your target: its stand-in in the target's spot (never in screenshot mode: TargetMode)
      if self.previewTarget then
        if targetOn then placeTarget(self.previewTarget, self.previewFrame) end
        self.previewTarget:SetShown(targetOn)
        self.previewTarget.targetLabel:SetShown(self:TargetMode() ~= "own") -- (its bar says it)
      end
      -- groups of five, ordered like real groups ("Tanks, then healers" reorders them too)
      local function fakeRank(b) return ROLE_ORDER[b.fake[3]] or 3 end
      local function fakeMe(b) return b.fake[4] and b.fake[4].me or false end
      blockGroups = math.max(1, math.ceil(self.preview / 5))
      for g = 0, 7 do
        local group = {}
        for i = g * 5 + 1, g * 5 + 5 do group[#group + 1] = self.previewCells[i] end
        for index, b in ipairs(ordered(group, fakeRank, fakeMe)) do
          place(b, self.previewFrame, g, index - 1)
        end
      end
      centerOn(blockWidth(math.ceil(self.preview / 5), math.min(self.preview, 5)), self.previewFrame)
      -- pets follow the setting for the size shown (5 = a party: beside their owner; more = a raid:
      -- the Pets column after the groups shown); screenshot mode always shows them, party and raid,
      -- so the store shots show the feature
      local d = self.db
      local pw, ph = petSize()
      local pets = self.preview > 1 and (self.shotActive or (d.showFrames ~= "never"
        and (d.petFrames == "both" or (d.petFrames == "party" and self.preview <= 5))))
      local k, groups = 0, math.ceil(self.preview / 5)
      for g = 0, 7 do
        local group = {}
        for i = g * 5 + 1, g * 5 + 5 do group[#group + 1] = self.previewCells[i] end
        for index, b in ipairs(ordered(group, fakeRank, fakeMe)) do
          if b.petCell then
            local x, y
            if self.preview <= 5 then
              local ox, oy = 0, -(index - 1) * (d.height + self:FrameGap())
              if d.groupDirection == "rows" then ox, oy = (index - 1) * (d.width + self:FrameGap()), 0 end
              x, y = petSpot(ox, oy)
            else
              k = k + 1
              x, y = petSlot(groups, k)
            end
            placeAt(b.petCell, self.previewFrame, x, y, pw, ph)
          end
        end
      end
      -- the preview follows Show frames: Never shows nothing, In a group shows nothing in Solo
      -- (screenshot mode always shows its stand-ins)
      local mode = self.db.showFrames
      local hideAll = not self.shotActive and (mode == "never" or (mode == "group" and self.preview == 1))
      if hideAll then
        for _, b in ipairs(self.previewCells) do b:Hide() end
      elseif self.preview == 1 then
        -- Solo: only your own stand-in, where your solo frame sits
        for _, b in ipairs(self.previewCells) do
          local me = b.fake[4] and b.fake[4].me
          if me then place(b, self.previewFrame, 0, 0) end
          b:SetShown(me and true or false)
        end
      else
        for i, b in ipairs(self.previewCells) do b:SetShown(i <= self.preview) end
      end
      for _, b in ipairs(self.previewCells) do
        if b.petCell then b.petCell:SetShown(pets and b:IsShown() and not hideAll) end
      end
    else
      self.previewFrame:Hide()
      -- Show frames: Always (your own frame too when solo), In a group, or Never (Quick Buff only);
      -- Never while hidden with the hide/show key (HK:ShowMode)
      local mode = self:ShowMode()
      -- whether each group size shows frames. With a different look per group size, each look's own
      -- Show frames: the rule below then covers all three, so the game shows or hides the frames
      -- itself when a group forms or breaks up mid-fight (the look switches once the fight ends)
      local on = mode ~= "never"
      local soloOn, partyOn, raid10On, raid20On, raid40On = on and mode ~= "group", on, on, on, on
      local d = self.db
      -- (the hide key still hides everything; otherwise each look decides for its own group size,
      -- even when the look in use shows nothing)
      if not self:FramesHidden() and d.perGroup and type(d.layouts) == "table" then
        on = true
        local function shows(name)
          local v = d.activeLayout == name and d.showFrames or (d.layouts[name] and d.layouts[name].showFrames)
          return v ~= "never" and (name ~= "solo" or v ~= "group")
        end
        soloOn, partyOn = shows("solo"), shows("party")
        raid10On, raid20On, raid40On = shows("raid10"), shows("raid20"), shows("raid40")
      end
      local function sv(b) return b and "show" or "hide" end
      -- (by who exists, not [group]: on this client [group] keeps the answer it had when the fight
      -- started, so a group forming mid-fight showed nothing until the end; unit existence updates)
      -- (Fade out of combat on Hidden: out of a fight first, the game's own [nocombat], so the frames
      -- come back the moment you're in one, mid-fight too)
      local ooc = (d.oocFade or 0) >= 100 and "[nocombat] hide; " or ""
      local partyRule = ooc .. "[@raid1,exists] hide; [@party1,exists] " .. sv(partyOn) .. "; " .. sv(soloOn)
      RegisterStateDriver(self.party, "visibility", partyRule)
      -- (each raid size its own: raid21 exists only in a raid of 21 or more, raid11 in one of 11 or more)
      local raidRule = ooc .. "[@raid21,exists] " .. sv(raid40On) .. "; [@raid11,exists] " .. sv(raid20On)
        .. "; [@raid1,exists] " .. sv(raid10On) .. "; hide"
      RegisterStateDriver(self.raid, "visibility", raidRule)
      -- pets: with their group's frames, unless turned off
      local pets = on and d.petFrames or "off" -- "party", "both" or "off"
      RegisterStateDriver(self.pets, "visibility", pets == "off" and "hide" or partyRule)
      RegisterStateDriver(self.raidPets, "visibility", pets == "both" and raidRule or "hide")
      local order = ordered(self.partyCells, function(cell) return roleRank(cell.unit) end, function(cell) return cell.unit == "player" end,
        function(cell) return cell.unit == "player" or HK:UnitIsYou(cell.unit) or UnitExists(cell.unit) end)
      local here = 0
      blockGroups = 1
      for index, b in ipairs(order) do
        place(b, self.party, 0, index - 1)
        local u = b.unit
        local ok, there = pcall(UnitExists, u)
        if u == "player" or not ok or issecret(there) or there then here = here + 1 end
      end
      placePets(order)
      -- (from the middle: a party of three is centered as three, solo as one)
      centerOn(blockWidth(1, here), self.party, self.pets)
      layoutRaid()
      placeTarget(self.targetCell, self.targetFrame)
      self:TargetDriver()
    end
    self:SyncTargetBars()
    -- the Quick Buff button sits under the lowest frame: move it in the same frame as the frames
    if self.PlaceBuffButton then self:PlaceBuffButton() end
    if self.BuffMarks then self:BuffMarks() end -- (the marks follow the preview and their size at once)
    if self.UpdateFsrPreview then self:UpdateFsrPreview() end
    -- the aura corners follow the icon size too (including Off); last, so an aura problem can
    -- never stop the frames themselves from being placed
    self:RefreshAuras()
    self:MeasureOverRoom()
  end)
end

-- in combat the frames can't change, so Layout queues the change for when combat ends
function HK:SetPreview(n)
  self.preview = math.max(0, math.min(40, n or 0))
  -- (Quick Buff's sample, Show frames on Never, comes and goes with the window: BuffHelper.lua)
  if self.RefreshBuffs then self:Soon("buffs", function() self:RefreshBuffs() end) end
  -- Solo: your stand-in wears a debuff too, so the icon sizes show on it
  for _, b in ipairs(self.previewCells) do
    local o = b.fake and b.fake[4]
    if o and o.me then
      o.db, o.imp = self.preview == 1 and o.soloDb or nil, self.preview == 1 and o.soloImp or nil
      o.overheal = self.preview == 1 and o.soloOverheal or nil
    end
    showSampleDispel(b)
  end
  -- a layout per group size: the preview size picked in the settings is the layout edited; closing
  -- the window goes back to the one for your group (GroupLayouts.lua)
  if self.db and self.db.perGroup and not self.shotActive then
    if self.preview > 0 then
      local name = self:LayoutForSize(self.preview)
      self:Safe("groupLayout", function() self:UseLayout(name) end)
    else
      self:ApplyGroupLayout()
    end
  end
  if self.PreviewCasts and not self.shotActive then self:PreviewCasts(self.preview > 0) end
  self:Layout()
end
