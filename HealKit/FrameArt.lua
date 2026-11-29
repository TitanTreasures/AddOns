-- The frames: one secure button per unit. Health and mana: the hidden (secret)
-- values go straight into a StatusBar, which renders them; we never read the number.
local _, HK = ...
-- the Frame files (FrameArt, FrameBars, FrameAuras, FrameCells, Frames: trim, notches, masks, glows: the frame's own art here) share
-- their helpers through HK.F, filled at the end of each file (a single file would pass Lua's
-- 200-locals limit)
HK.F = HK.F or {}
local F = HK.F
local issecret = HK.issecret
local L = HK.L

local TRIM_INSET = 3.5 -- the bars sit right inside the trim (its band: 7 source px, see TRIM)
local TRIM_GAP = 4.5 -- between health and mana: the trim's divider (9 source px)
-- Bronze trim Off (the trim takes space in
-- a 40-player raid): a thin dark border like Blizzard's target frames, and the bars fill the frame
-- up to it. The slider's first step, stored as 0 (40-100% keep their meaning). INSET and GAP follow
-- it, set by Layout (readTrim) right before the frames are placed, so in combat they wait with it.
local EDGE = 1 -- the thin border, and the line between health and mana
local EDGE_COLOR = { 0, 0, 0 }
-- aggro and dispels on the thin border: 2 units, inward over the bars' edge (1 is barely visible)
local ALERT_EDGE = 2
-- the trim's live values, one table so every Frame file reads the current ones (readTrim updates it)
local T = { on = true, inset = TRIM_INSET, gap = TRIM_GAP }
function HK:TrimOn() return ((self.db and self.db.trimBrightness) or 85) > 0 end
local function readTrim()
  T.on = HK:TrimOn()
  T.inset = T.on and TRIM_INSET or EDGE
  T.gap = T.on and TRIM_GAP or EDGE
end
local MAX_BUFFS, MAX_DEBUFFS, MAX_MISSING = 3, 2, 3
-- buffs you cast (Renew, Power Word: Shield, Fortitude) and debuffs you caused (Weakened Soul
-- after your shield). Buffs with no duration, like the camp bonus, are skipped (see fillIcons).
local BUFF_FILTER = "HELPFUL|PLAYER"
local DEBUFF_FILTER = "HARMFUL|PLAYER"

HK.cells, HK.partyCells, HK.raidCells, HK.previewCells, HK.petCells, HK.raidPetCells = {}, {}, {}, {}, {}, {}
HK.preview = 0

-- preview stand-ins: made-up health on the Display tab, your own health elsewhere; clicks cast on you
-- Eight real groups of five (1 tank, 1 healer, 3 DPS, mixed up so "Tanks, then healers" visibly
-- reorders them). Each group acts out a different mix of states so 5, 10, 15, 20 and 40 all show
-- variety. Aggro stays rare, like a real raid: Brightwell holds it, and one
-- raid tank (Ironhide) has it further down. The rest: an overheal, a bubble past full health, a debuff
-- you can dispel (1 Magic, 2 Curse, 3 Disease, 4 Poison: see DISPEL_TYPES; 10 shows three, 15 and up all four), someone out of
-- range, dead with or without a rez coming. bf/db = how many sample buffs/debuffs they wear.
local FAKE = {
  -- hp / inc: health and incoming heal as a share of the bar (stand-ins only; others follow
  -- HURT below)
  -- the 5-player preview: one small story per frame, every feature once
  -- Brightwell: the boss is on him (aggro, boss debuff, heals coming in)
  { "Brightwell", "PALADIN", "TANK", { threat = 3, hp = 0.48, inc = 0.22, hot = 0.12, imp = "boss", leader = true, def = "Spell_Holy_SealOfProtection" } }, -- (the 5-player preview's important debuff)
  -- targeted: plays your current target on the Details tab (no aggro or dispel of his own)
  -- Torvak: you just healed him (your target, your HoT, the overheal)
  { "Torvak", "SHAMAN", "DAMAGER", { overheal = 4, bf = 1, targeted = true } },
  -- farPreview: out of range in the setup preview (the 5-player view needs one, so the
  -- Out-of-range opacity slider shows), but not in screenshot mode, where the shots want him clear
  { "Grimsby", "WARRIOR", "DAMAGER", { shield = true, hp = 0.66, farPreview = true } },
  -- you, when you play a healing class (see fakeIdentity): your name and class color
  -- no debuff on you, so your own frame looks healthy; alone in the Solo preview it wears a debuff
  -- and a dispellable one (soloDb, soloDispel), their glows only while that slider moves (PreviewDemo)
  { "Elowen", "PRIEST", "HEALER", { bf = 1, hp = 1, me = true, soloDb = 1, soloDispel = 1, soloImp = "other", soloOverheal = 4, marker = 8 } }, -- (solo: overhealed a little, so the Overheal choice shows on you too) (you're fine: full health, one buff, the skull: the target marker shows in every preview, Solo too)
  -- a warlock, so the 5-player preview has a pet (her Imp: FAKE_PET)
  { "Mirabel", "WARLOCK", "DAMAGER", { dispel = 1, hp = 0.62 } }, -- (dispel me: Magic; her pet too)

  { "Kestrel", "HUNTER", "DAMAGER", { dead = true, rez = true } },
  { "Vexa", "ROGUE", "DAMAGER", { far = true, bf = 1 } },
  { "Hollowmane", "WARRIOR", "TANK", { shield = true, bf = 2, db = 1, imp = "boss", job = "MAINTANK" } }, -- (a boss debuff on the tank)
  { "Morvith", "WARLOCK", "DAMAGER", { dispel = 2, db = 2, imp = "other" } },
  { "Thistlewood", "DRUID", "HEALER", { dispel = 3, bf = 3 } },

  { "Aldric", "PALADIN", "TANK", { bf = 1 } },
  { "Seraphine", "PRIEST", "HEALER", { shield = true, bf = 2 } },
  { "Fennick", "HUNTER", "DAMAGER", { far = true } },
  { "Quillon", "MAGE", "DAMAGER", { dispel = 4, bf = 1 } },
  { "Zanjira", "SHAMAN", "DAMAGER", { overheal = 1, db = 1 } },

  { "Brannoc", "WARRIOR", "TANK", { dispel = 1, bf = 2 } },
  { "Calloway", "PRIEST", "HEALER", { bf = 1 } },
  { "Nix", "ROGUE", "DAMAGER", { db = 1 } },
  { "Evander", "MAGE", "DAMAGER", { shield = true, bf = 3 } },
  { "Talonfury", "HUNTER", "DAMAGER", { dead = true } },

  { "Ironhide", "WARRIOR", "TANK", { threat = 3 } },
  { "Mossbrook", "DRUID", "HEALER", { dispel = 2, bf = 2 } },
  { "Ravelle", "WARLOCK", "DAMAGER", { far = true, bf = 1 } },
  { "Kazrik", "HUNTER", "DAMAGER", { overheal = 3, db = 2 } },
  { "Sabeline", "MAGE", "DAMAGER", { dispel = 3 } },

  { "Thornak", "WARRIOR", "TANK", { overheal = true, bf = 1 } },
  { "Oruna", "SHAMAN", "HEALER", { far = true, bf = 2 } },
  { "Silka", "ROGUE", "DAMAGER", { dispel = 4, db = 1 } },
  { "Brakka", "SHAMAN", "DAMAGER", { shield = true } },
  { "Ilyria", "MAGE", "DAMAGER", { bf = 3 } },

  { "Barkley", "DRUID", "TANK", { bf = 2 } },
  { "Rosalind", "PALADIN", "HEALER", { dispel = 1 } },
  { "Wrenna", "HUNTER", "DAMAGER", { dead = true, rez = true } },
  { "Vorlash", "WARLOCK", "DAMAGER", { far = true, db = 1 } },
  { "Tamsin", "PRIEST", "DAMAGER", { overheal = 4, bf = 1 } },

  { "Halvard", "WARRIOR", "TANK", { shield = true } },
  { "Celestine", "PALADIN", "HEALER", { dispel = 2, bf = 3 } },
  { "Durgan", "WARRIOR", "DAMAGER", { bf = 1 } },
  { "Pippa", "MAGE", "DAMAGER", { db = 2 } },
  { "Kaelis", "ROGUE", "DAMAGER", { dispel = 3, far = true } },
}

-- their pets, for the preview: every living hunter and warlock stand-in has one (FAKE_PET[i]
-- belongs to FAKE[i]), with a real-looking pet name like the game shows (a demon's given name, a
-- hunter's pet name), short enough for the narrow pet frame. Health and power follow the stand-in rules.
local PET_NAMES = { HUNTER = { "Fang", "Talon", "Ember", "Rex", "Paws" },
  WARLOCK = { "Grik", "Krell", "Vorn", "Gazz" } }
local FAKE_PET = {}
do
  local seen = {}
  for i, f in ipairs(FAKE) do
    local names = PET_NAMES[f[2]]
    if names and not f[4].dead then
      seen[f[2]] = (seen[f[2]] or 0) + 1
      -- (the first pet of each kind is hurt, so the 5-player preview shows a pet's health text)
      FAKE_PET[i] = { names[(seen[f[2]] - 1) % #names + 1], f[2] .. "PET", "NONE",
        seen[f[2]] == 1 and { hp = 0.62 } or {} }
    end
  end
end
-- the target frame's stand-in (Show your target): a stranger, no role
local FAKE_TARGET = { "Corwin", "MAGE", "NONE", {} } -- (not Aldric: that's a raid stand-in)

-- the preview shows all four debuff types, so every dispel color can be seen and compared
local DISPEL_TYPES = { "Magic", "Curse", "Disease", "Poison" }
local DISPEL_ICON = {
  Magic = "Spell_Frost_FrostNova", Disease = "Spell_Shadow_AbominationExplosion",
  Curse = "Spell_Shadow_CurseOfSargeras", Poison = "Spell_Nature_CorrosiveBreath",
}
local function fakeDispelType(n)
  return DISPEL_TYPES[(n - 1) % #DISPEL_TYPES + 1]
end

-- Bars are flat colors with a faint sheen we draw ourselves (Blizzard's bar art has heavy shading
-- baked in), square, inside Blizzard's own bronze trim.
local FLAT = "Interface\\Buttons\\WHITE8X8"
local MANA_COLOR = { 0.16, 0.33, 0.78 }
-- Blizzard's class colors are tuned for text; as full bar fills they glare, so bars use them dimmed
local DIM = 0.72

-- The trim: Blizzard's unit-frame trim, cut out of the player frame's own art
-- (UI-HUD-UnitFrame-Player-PortraitOn: file 8036209, stored 2x) and drawn at Blizzard's size, behind
-- the bars: the corners with their 45-degree cut, a 2 px slice of each edge (stretched), and between
-- health and mana Blizzard's divider (dark, gold, dark) with its joints. The left side is the right
-- side mirrored. Coordinates are the atlas' source pixels (2 per UI unit): file x = 1203 + x,
-- y = 1 + y; measured from /kit atlaszoom. Above the bars, a small dark notch on each bar corner
-- (Media/Notch*) cuts every layer (bar, incoming heal, shield, highlight) at the same 45 degrees,
-- cleaner than masking each layer (and a texture takes at most 3 masks).
local TRIM_FILE, TRIM_FW, TRIM_FH = 8036209, 2048, 1024
local TRIM = {
  cornerTR = { 379, 23, 390, 34 }, cornerBR = { 379, 108, 390, 119 },
  top = { 350, 23, 351, 34 }, bottom = { 350, 108, 351, 119 }, right = { 379, 70, 390, 71 },
  divider = { 350, 57, 351, 65 }, joint = { 379, 57, 390, 65 },
}
local TRIM_C = 6 -- corner and edge pieces: 12 source px
-- the five-second rule's light path over the divider: its bright pixels as white (createCell)
local LIGHT_STRIP = "Interface\\AddOns\\HealKit\\Media\\LightStrip"
local LIGHT_JOINT = "Interface\\AddOns\\HealKit\\Media\\LightJoint"
local NOTCH, NOTCH_SIZE = "Interface\\AddOns\\HealKit\\Media\\Notch", 3 -- a 1.5-unit cut
local CORNER_POINTS = { TL = "TOPLEFT", TR = "TOPRIGHT", BL = "BOTTOMLEFT", BR = "BOTTOMRIGHT" }
local function trimCoords(tex, r, mirror)
  local l, t = (1203 + r[1]) / TRIM_FW, (1 + r[2]) / TRIM_FH
  local rr, bb = (1203 + r[3] + 1) / TRIM_FW, (1 + r[4] + 1) / TRIM_FH
  if mirror then tex:SetTexCoord(rr, l, t, bb) else tex:SetTexCoord(l, rr, t, bb) end
end

-- the trim's brightness (Display tab, "Bronze trim", 40-100%, 85% by default): full gold, repeated on 5
-- to 40 small frames, reads too shiny; 85% still matches the player frame.
-- The game can darken art, not brighten it. Every trim piece is listed so the slider reaches them all.
local allTrim = {}
-- (Off: the small trims that stay, on the buff and debuff icons, keep the default 85%)
local function trimBrightness()
  local k = (HK.db and HK.db.trimBrightness) or 85
  return k > 0 and k or 85
end
local function tintTrim(tex)
  local k = trimBrightness() / 100
  tex:SetVertexColor(k, k, k)
end
-- (only when the brightness changed: Layout runs this on every slider step, and recoloring all
-- ~3,000 trim pieces takes 10 ms each time; pieces made later are tinted as they're made)
local tintedAt
function HK:TintTrim()
  local k = trimBrightness()
  if k == tintedAt then return end
  tintedAt = k
  -- (pcall: a piece the game has since made forbidden is skipped, never an error)
  for _, tex in ipairs(allTrim) do pcall(tintTrim, tex) end
  -- frames in the threat color keep it (repainted gold on every layout pass, they would flash gold
  -- while a slider moves)
  for _, b in ipairs(self.cells) do
    local c = b.trimTinted and b.trimTint
    if c and b.trim then
      for _, tex in pairs(b.trim) do tex:SetVertexColor(c[1], c[2], c[3]) end
    end
  end
end

-- the trim's border around any frame: 4 corners and 4 stretched edges (cells, Quick Buff, Move bar)
local function trimBorder(parent)
  local t = {}
  for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do
    local tex = parent:CreateTexture(nil, "BORDER", nil, 2)
    tex:SetTexture(TRIM_FILE)
    tintTrim(tex)
    allTrim[#allTrim + 1] = tex
    t[k] = tex
  end
  trimCoords(t.TR, TRIM.cornerTR) trimCoords(t.TL, TRIM.cornerTR, true)
  trimCoords(t.BR, TRIM.cornerBR) trimCoords(t.BL, TRIM.cornerBR, true)
  trimCoords(t.T, TRIM.top) trimCoords(t.B, TRIM.bottom)
  trimCoords(t.R, TRIM.right) trimCoords(t.L, TRIM.right, true)
  local C = TRIM_C
  t.TL:SetSize(C, C) t.TL:SetPoint("TOPLEFT")
  t.TR:SetSize(C, C) t.TR:SetPoint("TOPRIGHT")
  t.BL:SetSize(C, C) t.BL:SetPoint("BOTTOMLEFT")
  t.BR:SetSize(C, C) t.BR:SetPoint("BOTTOMRIGHT")
  t.T:SetPoint("TOPLEFT", t.TL, "TOPRIGHT") t.T:SetPoint("BOTTOMRIGHT", t.TR, "BOTTOMLEFT")
  t.B:SetPoint("TOPLEFT", t.BL, "TOPRIGHT") t.B:SetPoint("BOTTOMRIGHT", t.BR, "BOTTOMLEFT")
  t.L:SetPoint("TOPLEFT", t.TL, "BOTTOMLEFT") t.L:SetPoint("BOTTOMRIGHT", t.BL, "TOPRIGHT")
  t.R:SetPoint("TOPLEFT", t.TR, "BOTTOMLEFT") t.R:SetPoint("BOTTOMRIGHT", t.BR, "TOPRIGHT")
  return t
end

-- Bronze trim Off: the thin border instead, EDGE wide on each side, dark (aggro and dispels color
-- it, like they color the trim). White texture times a vertex color, so a tint is the plain color.
-- Starts hidden; a cell's also gets D, the line between health and mana (placed in placeTrim)
local function edgeBorder(parent, layer, sub)
  local t = {}
  for _, k in ipairs({ "T", "B", "L", "R" }) do
    local tex = parent:CreateTexture(nil, layer or "BORDER", nil, sub or 2)
    tex:SetTexture(FLAT)
    tex:SetVertexColor(EDGE_COLOR[1], EDGE_COLOR[2], EDGE_COLOR[3])
    tex:Hide()
    t[k] = tex
  end
  t.T:SetPoint("TOPLEFT") t.T:SetPoint("TOPRIGHT") t.T:SetHeight(EDGE)
  t.B:SetPoint("BOTTOMLEFT") t.B:SetPoint("BOTTOMRIGHT") t.B:SetHeight(EDGE)
  t.L:SetPoint("TOPLEFT") t.L:SetPoint("BOTTOMLEFT") t.L:SetWidth(EDGE)
  t.R:SetPoint("TOPRIGHT") t.R:SetPoint("BOTTOMRIGHT") t.R:SetWidth(EDGE)
  return t
end

-- the 45-degree notches on any region inside a trim (Quick Buff's icon), like the bars' corners;
-- corners: which ones ({ "TL", "BL" }...), all four by default. Returns them (hidden with the trim Off)
function HK:AddNotches(region, frame, corners)
  local list = {}
  for _, w in ipairs(corners or { "TL", "TR", "BL", "BR" }) do
    local pt = CORNER_POINTS[w]
    local n = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    n:SetTexture(NOTCH .. w)
    n:SetSize(NOTCH_SIZE, NOTCH_SIZE)
    n:SetPoint(pt, region, pt)
    list[#list + 1] = n
  end
  return list
end
-- the trim at half size around a small region (the dispel icon), on a child frame scaled 0.5. Only
-- the band itself (outline, gold, dark line: 7 source px; corners 10 px for the cut): the frames'
-- wider pieces take in Blizzard's dark interior, a thick shadow around a small icon. outset: how far
-- out it sits. Returns the frame and its pieces (to tint them by debuff type)
-- Bronze trim Off: no border, the icons sit bare on the bars like the frames' own. Only the
-- dispel icon (edge: true) keeps the thin border, in its debuff type's color: its pieces are in the
-- list too, so the tint by type colors both. Trim and border sit on their own child frames,
-- switched as wholes: the pieces on Blizzard's aura buttons turn forbidden later, the frames don't.
-- (On HK: Frames.lua is at Lua's limit of 200 locals)
HK.minis = { list = {} }
function HK.minis.style(m)
  pcall(m.trim.SetShown, m.trim, T.on)
  if m.edge then pcall(m.edge.SetShown, m.edge, not T.on) end
end
-- the thin border in whole screen pixels: at 1 unit (1.5 px at some scales) each side rounds on
-- its own, 2 px on the bottom and left and 1 on the top and right
function HK.minis.snap(m)
  local px = EDGE
  if PixelUtil and PixelUtil.GetNearestPixelSize then
    px = PixelUtil.GetNearestPixelSize(EDGE, m.edge:GetEffectiveScale(), 1)
  end
  if m.px == px then return end
  m.px = px
  local e, r = m.edgeTex, m.region
  m.edge:ClearAllPoints()
  m.edge:SetPoint("TOPLEFT", r, "TOPLEFT", -px, px)
  m.edge:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", px, -px)
  e.T:SetHeight(px) e.B:SetHeight(px) e.L:SetWidth(px) e.R:SetWidth(px)
end
function HK:StyleMiniTrims()
  -- (the frames' scale may have changed: few of these, the dispel icons only)
  for _, m in ipairs(HK.minis.list) do
    if m.edge then pcall(HK.minis.snap, m) end
  end
  if HK.minis.at == T.on then return end
  HK.minis.at = T.on
  for _, m in ipairs(HK.minis.list) do HK.minis.style(m) end
end
local BAND = {
  cornerTR = { 381, 23, 390, 32 }, cornerBR = { 381, 110, 390, 119 },
  top = { 350, 23, 351, 29 }, bottom = { 350, 113, 351, 119 }, right = { 384, 70, 390, 71 },
}
function HK:AddMiniTrim(region, parent, outset, gold, edge)
  local f = CreateFrame("Frame", nil, parent)
  f:SetScale(0.5)
  local o = (outset or 1.5) * 2 -- (in the half-size frame's units)
  f:SetPoint("TOPLEFT", region, "TOPLEFT", -o, o)
  f:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", o, -o)
  local tf = CreateFrame("Frame", nil, f)
  tf:SetAllPoints()
  local t = {}
  for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do
    local tex = tf:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(TRIM_FILE)
    if gold then -- plain gold, at the Bronze trim brightness (the dispel one is tinted by type instead)
      tintTrim(tex)
      -- (gold == "once": on Blizzard's aura buttons, whose pieces turn forbidden to later code; they
      -- keep the brightness they were made with instead of following the slider live)
      if gold ~= "once" then allTrim[#allTrim + 1] = tex end
    end
    t[k] = tex
  end
  trimCoords(t.TR, BAND.cornerTR) trimCoords(t.TL, BAND.cornerTR, true)
  trimCoords(t.BR, BAND.cornerBR) trimCoords(t.BL, BAND.cornerBR, true)
  trimCoords(t.T, BAND.top) trimCoords(t.B, BAND.bottom)
  trimCoords(t.R, BAND.right) trimCoords(t.L, BAND.right, true)
  local C, E = 5, 3.5 -- corner 10 source px, band 7 px
  t.TL:SetSize(C, C) t.TL:SetPoint("TOPLEFT")
  t.TR:SetSize(C, C) t.TR:SetPoint("TOPRIGHT")
  t.BL:SetSize(C, C) t.BL:SetPoint("BOTTOMLEFT")
  t.BR:SetSize(C, C) t.BR:SetPoint("BOTTOMRIGHT")
  t.T:SetHeight(E) t.T:SetPoint("TOPLEFT", t.TL, "TOPRIGHT") t.T:SetPoint("TOPRIGHT", t.TR, "TOPLEFT")
  t.B:SetHeight(E) t.B:SetPoint("BOTTOMLEFT", t.BL, "BOTTOMRIGHT") t.B:SetPoint("BOTTOMRIGHT", t.BR, "BOTTOMLEFT")
  t.L:SetWidth(E) t.L:SetPoint("TOPLEFT", t.TL, "BOTTOMLEFT") t.L:SetPoint("BOTTOMLEFT", t.BL, "TOPLEFT")
  t.R:SetWidth(E) t.R:SetPoint("TOPRIGHT", t.TR, "BOTTOMRIGHT") t.R:SetPoint("BOTTOMRIGHT", t.BR, "TOPRIGHT")
  -- (full size again, hugging the icon from outside)
  local ef = edge and CreateFrame("Frame", nil, f)
  local et = ef and edgeBorder(ef, "OVERLAY")
  if ef then
    ef:SetScale(2)
    ef:SetPoint("TOPLEFT", region, "TOPLEFT", -EDGE, EDGE)
    ef:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", EDGE, -EDGE)
    for k, tex in pairs(et) do
      tex:Show()
      t["edge" .. k] = tex
    end
  end
  local m = { trim = tf, edge = ef, edgeTex = et, region = region }
  HK.minis.list[#HK.minis.list + 1] = m
  HK.minis.style(m)
  if ef then pcall(HK.minis.snap, m) end -- (buttons the game makes mid-session: snapped right away)
  return f, t
end

-- the trim's band at full size, as textures of `layer` (a cell's content frame: a layer inside the
-- health bar is cropped to the bar) placed over `target` (the cell), drawn over its bronze trim: the
-- trim in the debuff type's color. Band only, so it never covers the bars; starts hidden
-- shine: the same band added as light (ADD) at SHINE strength over the colored one, so the colored
-- metal shines instead of just being tinted
local SHINE = 0.55
function HK:AddTrimOverlay(layer, target, shine)
  local t = {}
  for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do
    local tex = layer:CreateTexture(nil, "OVERLAY", nil, shine and 7 or 6)
    -- grey metal, so the alert color reads clean (gold times blue comes out a dark teal)
    tex:SetDesaturated(true)
    if shine then tex:SetBlendMode("ADD") end
    tex:Hide()
    tex:SetTexture(TRIM_FILE)
    t[k] = tex
  end
  trimCoords(t.TR, BAND.cornerTR) trimCoords(t.TL, BAND.cornerTR, true)
  trimCoords(t.BR, BAND.cornerBR) trimCoords(t.BL, BAND.cornerBR, true)
  trimCoords(t.T, BAND.top) trimCoords(t.B, BAND.bottom)
  trimCoords(t.R, BAND.right) trimCoords(t.L, BAND.right, true)
  local C, E = 5, 3.5
  t.TL:SetSize(C, C) t.TL:SetPoint("TOPLEFT", target, "TOPLEFT")
  t.TR:SetSize(C, C) t.TR:SetPoint("TOPRIGHT", target, "TOPRIGHT")
  t.BL:SetSize(C, C) t.BL:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT")
  t.BR:SetSize(C, C) t.BR:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT")
  t.T:SetHeight(E) t.T:SetPoint("TOPLEFT", t.TL, "TOPRIGHT") t.T:SetPoint("TOPRIGHT", t.TR, "TOPLEFT")
  t.B:SetHeight(E) t.B:SetPoint("BOTTOMLEFT", t.BL, "BOTTOMRIGHT") t.B:SetPoint("BOTTOMRIGHT", t.BR, "BOTTOMLEFT")
  t.L:SetWidth(E) t.L:SetPoint("TOPLEFT", t.TL, "BOTTOMLEFT") t.L:SetPoint("BOTTOMLEFT", t.BL, "TOPLEFT")
  t.R:SetWidth(E) t.R:SetPoint("TOPRIGHT", t.TR, "BOTTOMRIGHT") t.R:SetPoint("BOTTOMRIGHT", t.BR, "TOPRIGHT")
  -- and the divider between health and mana with its joints, laid over the cell's own: they follow
  -- it as the power bar moves, and vanish with it (placeTrim flattens them)
  if target.trim then
    for _, k in ipairs({ "div", "jL", "jR" }) do
      local tex = layer:CreateTexture(nil, "OVERLAY", nil, shine and 7 or 6)
      tex:SetDesaturated(true)
      if shine then tex:SetBlendMode("ADD") end
      tex:Hide()
      tex:SetTexture(TRIM_FILE)
      tex:SetAllPoints(target.trim[k])
      t[k] = tex
    end
    trimCoords(t.div, TRIM.divider) trimCoords(t.jR, TRIM.joint) trimCoords(t.jL, TRIM.joint, true)
  end
  return t
end

-- the same for Bronze trim Off: the thin border (and the line between health and mana) laid over
-- the cell's own, for the alert color to paint; shown, so its owner's showing and the alpha decide
function HK:AddEdgeOverlay(layer, target)
  local t = {}
  for k, edge in pairs(target.edge) do
    local tex = layer:CreateTexture(nil, "OVERLAY", nil, 6)
    tex:SetTexture(FLAT)
    -- the sides at ALERT_EDGE (inward from the frame's edge), the line between the bars too, grown
    -- up into the health bar: at 1 the icons above it sit a unit farther from it than from the
    -- sides
    if k == "T" then tex:SetPoint("TOPLEFT", edge) tex:SetPoint("TOPRIGHT", edge) tex:SetHeight(ALERT_EDGE)
    elseif k == "B" then tex:SetPoint("BOTTOMLEFT", edge) tex:SetPoint("BOTTOMRIGHT", edge) tex:SetHeight(ALERT_EDGE)
    elseif k == "L" then tex:SetPoint("TOPLEFT", edge) tex:SetPoint("BOTTOMLEFT", edge) tex:SetWidth(ALERT_EDGE)
    elseif k == "R" then tex:SetPoint("TOPRIGHT", edge) tex:SetPoint("BOTTOMRIGHT", edge) tex:SetWidth(ALERT_EDGE)
    else tex:SetPoint("BOTTOMLEFT", edge) tex:SetPoint("BOTTOMRIGHT", edge) tex:SetHeight(ALERT_EDGE) end
    t[k] = tex
  end
  -- the sides' pieces level with the line between the bars, above the five-second light (which
  -- rides that line): during an alert the light starts and ends inside the thicker border.
  -- On their own frame, high up, so they cover the light whatever layer the rest sits on; a child
  -- of `layer`, so they show and hide with it (the game shows the dispel button's)
  local caps = CreateFrame("Frame", nil, layer)
  caps:SetAllPoints(target)
  caps:SetFrameLevel(target:GetFrameLevel() + 30)
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local tex = caps:CreateTexture(nil, "OVERLAY", nil, 7)
    tex:SetTexture(FLAT)
    tex:SetPoint("TOP" .. side, target.edge.D, "TOP" .. side)
    tex:SetPoint("BOTTOM" .. side, target.edge.D, "BOTTOM" .. side)
    tex:SetWidth(ALERT_EDGE)
    t["D" .. side] = tex
  end
  return t
end


-- a vertical divider (Quick Buff, between the icon and the text): Blizzard's divider turned upright
-- (its rows become columns, mirrored around the bright center so both sides match), and at each end
-- a joint placed by hand from Blizzard's palette: the line's gold flares at 45 degrees across the
-- edge's 2 dark rows into its gold, lit like Blizzard's joint (arms facing up bright, facing down in
-- shade). tools/make_vdivider.py builds the images. x = its left edge from the frame's
-- left; returns its width and its pieces.
local VDIV = "Interface\\AddOns\\HealKit\\Media\\VDiv"
local VDIV_W, VDIV_J = 5.5, 1.5 -- 11 source px across; the bottom joint 3 px tall (the top one 4)
function HK:AddVerticalDivider(frame, x)
  local function piece(file, top, bottom)
    local tex = frame:CreateTexture(nil, "BORDER", nil, 3)
    tex:SetTexture(VDIV .. file)
    tex:SetTexCoord(0, 11 / 16, top, bottom)
    tintTrim(tex)
    allTrim[#allTrim + 1] = tex
    return tex
  end
  -- the top joint: the top edge's last gold row, its 2 dark rows and one more, the bottom joint's
  -- shape mirrored with a row added; 1 unit down, measured on screen (1.5 puts its merge row
  -- on the edge's first dark row). The bottom joint covers the bottom edge's 2 dark rows and first
  -- gold row (2 to 3.5 units up)
  local top = piece("Top", 0, 1)
  top:SetSize(VDIV_W, 2)
  top:SetPoint("TOPLEFT", x, -1)
  local bottom = piece("Bottom", 0, 3 / 4)
  bottom:SetSize(VDIV_W, VDIV_J)
  bottom:SetPoint("BOTTOMLEFT", x, 2)
  local line = piece("Line", 0, 1)
  line:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
  return VDIV_W, { top, bottom, line } -- (its pieces: hidden with the trim Off)
end

-- a gold-trimmed panel for HealKit's other frames (Quick Buff, the Move bar): the trim and a dark
-- backing inside it; returns the backing, so a frame can tint it (the Move bar on hover)
-- restyle: the panel follows Bronze trim Off like the frames (Quick Buff, the Move bar; the setup
-- window's own panels keep the trim): a function(on, inset) placing the panel's insides, called
-- now and on every Layout (StyleTrimPanels)
local panels = {}
local function stylePanel(p)
  local i = T.on and TRIM_INSET or EDGE
  p.bg:ClearAllPoints()
  p.bg:SetPoint("TOPLEFT", i - 1, -(i - 1))
  p.bg:SetPoint("BOTTOMRIGHT", -(i - 1), i - 1)
  for _, tex in pairs(p.trim) do tex:SetShown(T.on) end
  for _, tex in pairs(p.edge) do tex:SetShown(not T.on) end
  p.restyle(T.on, i)
end
function HK:AddTrim(frame, alpha, restyle)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetColorTexture(0, 0, 0, alpha or 0.75)
  bg:SetPoint("TOPLEFT", TRIM_INSET - 1, -(TRIM_INSET - 1))
  bg:SetPoint("BOTTOMRIGHT", -(TRIM_INSET - 1), TRIM_INSET - 1)
  local trim = trimBorder(frame)
  if restyle then
    local p = { bg = bg, trim = trim, edge = edgeBorder(frame), restyle = restyle }
    panels[#panels + 1] = p
    stylePanel(p)
  end
  return bg
end
-- (out of combat: Quick Buff is a secure button; Layout calls it with the frames)
function HK:StyleTrimPanels()
  for _, p in ipairs(panels) do stylePanel(p) end
end
-- the band things sit flush inside: the trim's, or the thin border's with the trim Off
function HK:TrimInset() return T.inset end

-- a cell's trim: the border, plus Blizzard's divider between health and mana with its joints,
-- built once per frame (createCell); placed for the power bar in placeTrim
local function buildTrim(b, c)
  local t = trimBorder(c)
  for _, k in ipairs({ "div", "jL", "jR" }) do
    local tex = c:CreateTexture(nil, "BORDER", nil, k == "div" and 2 or 3)
    tex:SetTexture(TRIM_FILE)
    tintTrim(tex)
    allTrim[#allTrim + 1] = tex
    t[k] = tex
  end
  trimCoords(t.div, TRIM.divider) trimCoords(t.jR, TRIM.joint) trimCoords(t.jL, TRIM.joint, true)
  local C = TRIM_C
  t.jL:SetSize(C, T.gap) t.jR:SetSize(C, T.gap) t.div:SetHeight(T.gap)
  t.div:SetPoint("BOTTOMLEFT", t.jL, "BOTTOMRIGHT")
  t.div:SetPoint("BOTTOMRIGHT", t.jR, "BOTTOMLEFT")
  b.trim = t
  -- and the thin border for Bronze trim Off, with its line between health and mana (placeTrim)
  local e = edgeBorder(c)
  e.D = c:CreateTexture(nil, "BORDER", nil, 2)
  e.D:SetTexture(FLAT)
  e.D:SetVertexColor(EDGE_COLOR[1], EDGE_COLOR[2], EDGE_COLOR[3])
  e.D:Hide()
  b.edge = e
end

-- the notches over the bars' corners: on their own layer above the bars, the highlight and the
-- glows (the corner icons sit 2 units in, clear of the 1.5-unit cut); built once the bars exist
local function buildNotches(b, level)
  local over = CreateFrame("Frame", nil, b.content)
  over:SetAllPoints()
  over:SetFrameLevel(level)
  b.over = over -- (above the bars: the alert colors of the thin border draw here too)
  -- the preview's dispel border was made earlier in createCell, under the bars: moved up here
  for k, tex in pairs(b.sampleFrameEdge or {}) do
    if k ~= "DLEFT" and k ~= "DRIGHT" then tex:SetParent(over) end -- (the end pieces stay on top)
  end
  -- the five-second light above every alert color (this layer, the dispel buttons at the top's +3
  -- and their pieces), with the trim or without: it stays gold over them
  if b.fsr then b.fsr:SetFrameLevel(level + 8) end
  b.notches, b.healthNotches = {}, {}
  for _, bar in ipairs({ "health", "mana" }) do
    for w, pt in pairs(CORNER_POINTS) do
      local n = over:CreateTexture(nil, "OVERLAY")
      n:SetTexture(NOTCH .. w)
      n:SetSize(NOTCH_SIZE, NOTCH_SIZE)
      n:SetPoint(pt, b[bar], pt)
      -- (health's show whenever the trim does)
      if bar == "mana" then b.notches[#b.notches + 1] = n else b.healthNotches[#b.healthNotches + 1] = n end
    end
  end
end

-- the divider and the mana bar's notches follow the power bar (styleCell)
-- (off, the pieces go flat instead of only hidden: the alert colors laid over them (AddTrimOverlay)
-- follow their size, and each shows or hides on its own)
-- Bronze trim Off: the thin border and its line instead of the trim, no notches. The divider's
-- pieces stay placed (hidden, EDGE tall): the five-second rule's light rides them, a thin line
local function placeTrim(b, manaH)
  local t, e, on = b.trim, b.edge, manaH > 0
  local h = on and T.gap or 0.001
  t.jL:SetPoint("BOTTOMLEFT", 0, T.inset + manaH)
  t.jR:SetPoint("BOTTOMRIGHT", 0, T.inset + manaH)
  t.jL:SetHeight(h) t.jR:SetHeight(h) t.div:SetHeight(h)
  t.div:SetShown(on and T.on) t.jL:SetShown(on and T.on) t.jR:SetShown(on and T.on)
  for _, n in ipairs(b.notches) do n:SetShown(on and T.on) end
  e.D:ClearAllPoints()
  e.D:SetPoint("BOTTOMLEFT", 0, T.inset + manaH)
  e.D:SetPoint("BOTTOMRIGHT", 0, T.inset + manaH)
  e.D:SetHeight(h)
  e.D:SetShown(on and not T.on)
  -- (the rest only when it changes: Layout runs on every slider step)
  if b.trimOff == not T.on then return end
  b.trimOff = not T.on
  for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do
    t[k]:SetShown(T.on)
    if e[k] then e[k]:SetShown(not T.on) end
  end
  for _, n in ipairs(b.healthNotches) do n:SetShown(T.on) end
  -- the five-second light: the art's lights with the trim, the plain line without
  for _, lit in ipairs(b.fsrLights or {}) do lit:SetShown(T.on) end
  if b.fsrFlat then b.fsrFlat:SetShown(not T.on) end
  -- the aggro color's shine is trim only (the thin border takes the plain color, see cellThreat)
  for _, tex in pairs(b.aggroShine or {}) do tex:SetShown(T.on and b.trimTinted) end
  for _, tex in pairs(b.alertEdge or {}) do tex:SetShown(not T.on and b.trimTinted and true or false) end
end


-- (for the later Frame files)
F.issecret = issecret
F.L = L
F.EDGE = EDGE
F.EDGE_COLOR = EDGE_COLOR
F.T = T
F.readTrim = readTrim
F.MAX_BUFFS = MAX_BUFFS
F.MAX_DEBUFFS = MAX_DEBUFFS
F.MAX_MISSING = MAX_MISSING
F.BUFF_FILTER = BUFF_FILTER
F.DEBUFF_FILTER = DEBUFF_FILTER
F.FAKE = FAKE
F.FAKE_PET = FAKE_PET
F.FAKE_TARGET = FAKE_TARGET
F.DISPEL_ICON = DISPEL_ICON
F.fakeDispelType = fakeDispelType
F.FLAT = FLAT
F.MANA_COLOR = MANA_COLOR
F.DIM = DIM
F.LIGHT_STRIP = LIGHT_STRIP
F.LIGHT_JOINT = LIGHT_JOINT
F.tintTrim = tintTrim
F.edgeBorder = edgeBorder
F.SHINE = SHINE
-- Dispel bar: the debuff's color covers the health bar's fill completely, so it reads as the bar's own
-- color (the empty part stays dark so the health still reads). A cover, not the bar's color itself:
-- the game colors only textures it's handed, and it hides them when the debuff ends
F.DISPEL_BAR_ALPHA = 1
-- the colors of a debuff you can remove, per type, on the trim, the glow, the icon and the bar: the
-- game's families, deeper, so they never pass for a class color (Magic's usual light blue is almost the
-- mage's, Poison's green the classic green bar's)
F.DISPEL_COLORS = {
  Magic = { 0.15, 0.3, 1 }, -- royal blue (mage is light cyan, shaman a softer blue)
  Curse = { 0.72, 0.1, 1 }, -- violet (warlock is a pale lavender)
  Disease = { 0.55, 0.33, 0.05 }, -- dark brown (warrior is a light tan, druid orange)
  Poison = { 0.55, 0.85, 0 }, -- acid green (the classic bar and hunters are softer greens)
}
-- that cover: a frame just under the text and icons, over the health fill, holding a
-- flat texture that follows the health bar's fill
function F.addBarTint(parent, b)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetAllPoints(b.health)
  holder:SetFrameLevel(b.top:GetFrameLevel() - 3)
  holder.hkCell = b
  local tint = holder:CreateTexture(nil, "ARTWORK")
  tint:SetTexture("Interface\\Buttons\\WHITE8X8")
  local fill = b.health:GetStatusBarTexture()
  tint:SetPoint("TOPLEFT", fill, "TOPLEFT")
  tint:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  holder:SetAlpha(F.DISPEL_BAR_ALPHA)
  return holder, tint
end
F.buildTrim = buildTrim
F.buildNotches = buildNotches
F.placeTrim = placeTrim
