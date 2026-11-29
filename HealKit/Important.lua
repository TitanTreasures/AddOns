-- Important debuffs you can't dispel: boss debuffs, stuns and fears, big damage over
-- time, bottom left, right after the dispel icon: one row of enemy debuffs (not centered: that covers
-- the name on raid-size frames). HealKit hides Blizzard's group frames, which show
-- these, so this row takes their place.
--
-- What shows is what Blizzard's own party and raid frames would pick, in their order: the
-- container runs the game's AuraUtil.ProcessAura on each aura (boss and role debuffs first, then
-- priority ones like Forbearance, then the ones Blizzard shows at all, which leaves out noise like
-- Exhaustion), minus what HealKit already shows elsewhere: debuffs you can dispel ("RAID", bottom
-- left) and your own ("PLAYER", top left), so nothing shows twice. The game draws the icons itself,
-- so it keeps working in combat when aura data is locked; spell ID lists can't (they don't match
-- debuffs on friendly units), so there's no list to maintain either.
local _, HK = ...

-- three slots, in this order: the top boss debuff (gold trim), a stun, fear or other crowd control
-- (the game's CROWD_CONTROL tag), then the top two remaining debuffs Blizzard would show.
-- Split on isBossAura, always true or false (isBossOrRoleAura also reads three retail-only role
-- fields; empty on this client, they would reject every debuff from the other slots). Crowd control is kept out of the last slot so the same debuff never shows twice.
local BASE = "HARMFUL|!RAID|!PLAYER"
local GROUPS = {
  { key = "boss", filter = BASE, candidates = { isBossAura = true }, processed = true },
  { key = "cc", filter = BASE .. "|CROWD_CONTROL", candidates = { isBossAura = false } },
  -- (the last slot: 5 minutes at most, so holiday and lockout debuffs like Tricked or Treated, an
  -- hour long and from no enemy, stay out; fights' debuffs are shorter)
  { key = "other", filter = BASE .. "|!CROWD_CONTROL", candidates = { isBossAura = false, maxDuration = 300 }, processed = true, max = 2 },
}
-- (with the dispel icon and your own debuffs after it, a row of seven at most, over the bar's left part)
local MAX_PER_GROUP = 1
local MAX_OWN = 2
-- boss debuffs: first, in a strong gold trim, the others in grey metal, all at the slider's size
-- (not larger, so the size setting stays true; a brighter bronze doesn't stand out next to the
-- usual bronze)
local TRIM = { boss = { 1, 0.75, 0.05 }, other = { 0.72, 0.72, 0.75 }, mine = { 0.75, 0.14, 0.1 } }
local GAP = 2.5 -- (as the corner icons: two small trims just touching)

local function sizeOf()
  return HK:DispelSize() -- (one row, one size: the enemy debuffs slider)
end

-- the small trim in a group's color (set once: the pieces of Blizzard's aura buttons turn forbidden later)
local function coloredTrim(region, parent, group)
  local trim, pieces = HK:AddMiniTrim(region, parent)
  local c = TRIM[group] or TRIM.other
  for _, tex in pairs(pieces) do
    tex:SetDesaturated(true)
    tex:SetVertexColor(c[1], c[2], c[3])
  end
  return trim
end

local function initFor(group)
  return function(btn)
    -- (made before the shared setup, which then keeps it instead of adding its bronze one)
    if not btn.hkTrim then btn.hkTrim = coloredTrim(btn.Icon, btn, group) end
    local s = sizeOf()
    if HK.InitAuraButton then HK.InitAuraButton(btn, s) end
    btn:SetSize(s, s)
    if HK.RecutIcon then HK.RecutIcon(btn.Icon, s) end
  end
end

-- where the row goes: right after the dispel icon when that one shows (the dispel container sizes
-- itself to its icon, so an empty one takes no room), else in the corner itself
local function place(c, b)
  c:ClearAllPoints()
  if b.dispelBox and (HK.db.dispelSize or 0) > 0 then
    c:SetPoint("BOTTOMLEFT", b.dispelBox, "BOTTOMRIGHT", 0, 0) -- (the gap is in the dispel slot, Frames.lua sizeSlots)
  else
    c:SetPoint("BOTTOMLEFT", b.top, "BOTTOMLEFT", 3, 3)
  end
end

-- one container per frame
function HK:CreateImportantBox(b, top)
  local FlowDir = AnchorUtil and AnchorUtil.FlowDirection
  local changed = AuraUtil and AuraUtil.AuraUpdateChangedType
  local policies = CustomAuraContainerAuraProcessingPolicy
  if not (FlowDir and changed and changed.Debuff and policies and policies.ProcessAura) then return nil end
  local sort = AuraContainerSortMethod and AuraContainerSortMethod.UnitFrameDebuff
  local ok, c = pcall(CreateFrame, "AuraContainer", nil, top, "CustomAuraContainerTemplate")
  if not ok or not c then return nil end
  -- (its level before its groups: the icons are built at once, one above the row, and stay there)
  pcall(c.SetFrameLevel, c, top:GetFrameLevel() + 4)
  local configured = pcall(function()
    c:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 3, 3) -- (placed for real below, once it has its groups)
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    c:SetFlowLayoutGrowthDirection(FlowDir.Right, FlowDir.Up)
    c:EnableMouse(false) -- (clicks go to the heal frame underneath)
    if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
    c:SetAuraProcessingPolicy(policies.ProcessAura, { displayOnlyDispellableDebuffs = false })
    for i, g in ipairs(GROUPS) do
      local s = sizeOf()
      local candidates = { isBossAura = g.candidates.isBossAura, maxDuration = g.candidates.maxDuration }
      if g.processed then candidates.processedAuraType = changed.Debuff end
      c:AddAuraGroup(g.key, g.filter, {
        maxFrameCount = g.max or MAX_PER_GROUP,
        templateNames = { "HealKitAuraIconTemplate" },
        initializeFrame = initFor(g.key),
        candidateFilters = candidates,
        sortMethod = sort,
        layout = { elementSpacing = 0, groupSpacing = 0, elementWidth = s + GAP, elementHeight = s, layoutIndex = i },
      })
      -- (the option alone isn't honored: a group capped at 4 still reports 10)
      if c.SetAuraGroupMaxFrameCount then c:SetAuraGroupMaxFrameCount(g.key, g.max or MAX_PER_GROUP) end
    end
  end)
  if not configured then c:Hide() return nil end
  -- after the groups: a container with groups may only be anchored to frames like it, which the
  -- dispel box is from then on (Blizzard's note in its container code); the corner if that fails
  if not pcall(place, c, b) then c:ClearAllPoints() c:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 3, 3) end
  c:SetUnit("none")
  c:Hide()
  return c
end

-- the size slider moved (out of combat): icons and layout follow
function HK:SizeImportant(b)
  local c = b.importantBox
  if not c then return end
  if not pcall(place, c, b) then c:ClearAllPoints() c:SetPoint("BOTTOMLEFT", b.top, "BOTTOMLEFT", 3, 3) end -- (the dispel icon turned off or on)
  for i, g in ipairs(GROUPS) do
    local group = g.key
    local s = sizeOf()
    local ok, count = pcall(c.GetAuraGroupFrameCount, c, group)
    for n = 1, ok and count or 0 do
      local got, btn = pcall(c.GetAuraGroupFrame, c, group, n)
      if got and btn and (not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext()) then
        btn:SetSize(s, s)
        if HK.RecutIcon then HK.RecutIcon(btn.Icon, s) end
      end
    end
    pcall(c.SetAuraGroupLayout, c, group, { elementSpacing = 0, groupSpacing = 0, elementWidth = s + GAP, elementHeight = s, layoutIndex = i })
  end
  -- your own debuffs, right after (HK:PlaceOwnBox)
  local own = b.ownBox
  if own then
    HK:PlaceOwnBox(b)
    local s = sizeOf()
    local ok, count = pcall(own.GetAuraGroupFrameCount, own, "mine")
    for n = 1, ok and count or 0 do
      local got, btn = pcall(own.GetAuraGroupFrame, own, "mine", n)
      if got and btn and (not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext()) then
        btn:SetSize(s, s)
        if HK.RecutIcon then HK.RecutIcon(btn.Icon, s) end
      end
    end
    pcall(own.SetAuraGroupLayout, own, "mine", { elementSpacing = GAP, elementWidth = s, elementHeight = s })
  end
end

-- your own debuffs: after the enemy row when it shows, else right after the dispel icon (the dispel
-- container sizes itself to its icon, so an empty one takes no room), else in the corner
function HK:OwnAfterEnemy(b)
  return b.importantBox and HK.db.dispelSize > 0 and not HK.db.onlyDispellable and true or false
end
function HK:PlaceOwnBox(b)
  local own = b.ownBox
  if not own then return end
  -- (out of combat only: a cleared anchor the game then refuses would leave the row nowhere)
  if InCombatLockdown() then
    HK:Safe("ownBox" .. tostring(b), function() HK:PlaceOwnBox(b) end) -- (one job per frame)
    return
  end
  local after = HK:OwnAfterEnemy(b)
  local to = after and b.importantBox or b.dispelBox
  pcall(own.ClearAllPoints, own)
  local placed = to and pcall(own.SetPoint, own, "BOTTOMLEFT", to, "BOTTOMRIGHT", 0, 0)
  if not placed then placed = pcall(own.SetPoint, own, "BOTTOMLEFT", b.top, "BOTTOMLEFT", 3, 3) end
  if placed then b.hkOwnAfterEnemy = after end
end

-- debuffs you caused, like Weakened Soul or Forbearance, in a dark red trim, in a row of their own
-- chained after the enemy debuffs: their own container, so "Show only the ones you can dispel" (enemy
-- debuffs) and an enemy row with nothing in it never hide them. Group frames only: the target frame
-- keeps them top right with your buffs, where your damage over time on an enemy shows
function HK:CreateOwnDebuffBox(b, top)
  local FlowDir = AnchorUtil and AnchorUtil.FlowDirection
  local imp = b.importantBox
  if not (FlowDir and imp) then return nil end
  local ok, c = pcall(CreateFrame, "AuraContainer", nil, top, "CustomAuraContainerTemplate")
  if not ok or not c then return nil end
  pcall(c.SetFrameLevel, c, top:GetFrameLevel() + 4)
  local configured = pcall(function()
    c:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 3, 3) -- (placed for real below, once it has its group)
    c:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    c:SetFlowLayoutGrowthDirection(FlowDir.Right, FlowDir.Up)
    c:EnableMouse(false) -- (clicks go to the heal frame underneath)
    if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
    local s = sizeOf()
    c:AddAuraGroup("mine", "HARMFUL|PLAYER", {
      maxFrameCount = MAX_OWN,
      templateNames = { "HealKitAuraIconTemplate" },
      initializeFrame = initFor("mine"),
      candidateFilters = { maxDuration = 300 },
      layout = { elementSpacing = GAP, elementWidth = s, elementHeight = s },
    })
    if c.SetAuraGroupMaxFrameCount then c:SetAuraGroupMaxFrameCount("mine", MAX_OWN) end
  end)
  if not configured then c:Hide() return nil end
  -- (after its group: anchored to the enemy row, a container like it)
  if not pcall(c.SetPoint, c, "BOTTOMLEFT", imp, "BOTTOMRIGHT", 0, 0) then
    c:ClearAllPoints()
    c:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 3, 3)
  end
  c:SetUnit("none")
  c:Hide()
  return c
end

-- Preview -----------------------------------------------------------------------------------------

-- the preview's stand-ins can't wear real auras: a look-alike icon, a boss debuff (gold trim) or another
-- (enemy-looking: Shadow Word: Death's icon reads as a priest spell)
local SAMPLE = { boss = "Spell_Fire_Immolation", other = "Spell_Shadow_Possession" }
function HK:ImportantSample(b, which)
  local show = which and SAMPLE[which] and self.db.dispelSize > 0 and not self.db.onlyDispellable
  if not show then
    if b.importantSample then b.importantSample:Hide() end
    return
  end
  local d = b.importantSample
  if not d then
    d = CreateFrame("Frame", nil, b.top)
    d:SetFrameLevel(b.top:GetFrameLevel() + 4) -- (the enemy row above your own icons; before its trims are made)
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetAllPoints()
    d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if HK.CutIcon then HK.CutIcon(d.icon) end -- (notched corners, as on the real icons)
    d.trims = { boss = coloredTrim(d.icon, d, "boss"), other = coloredTrim(d.icon, d, "other") }
    b.importantSample = d
  end
  d.trims.boss:SetShown(which == "boss")
  d.trims.other:SetShown(which ~= "boss")
  local s = sizeOf()
  d:SetSize(s, s)
  if HK.RecutIcon then HK.RecutIcon(d.icon, s) end
  d:ClearAllPoints()
  local dispel = b.sampleDispel
  if dispel and dispel:IsShown() then
    d:SetPoint("BOTTOMLEFT", dispel, "BOTTOMRIGHT", GAP, 0)
  else
    d:SetPoint("BOTTOMLEFT", b.top, "BOTTOMLEFT", 3, 3)
  end
  d.icon:SetTexture("Interface\\Icons\\" .. SAMPLE[which])
  d:Show()
end
