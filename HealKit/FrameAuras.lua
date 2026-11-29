-- HealKit frames, part 3 of 5: aura icons: your buffs and debuffs, enemy debuffs, dispel look.
-- Shared helpers come from the earlier Frame files through HK.F (see FrameArt.lua).
local _, HK = ...
local F = HK.F
local issecret = F.issecret
local T = F.T
local MAX_BUFFS = F.MAX_BUFFS
local MAX_DEBUFFS = F.MAX_DEBUFFS
local BUFF_FILTER = F.BUFF_FILTER
local DEBUFF_FILTER = F.DEBUFF_FILTER
local FLAT = F.FLAT
local SHINE = F.SHINE
local makeHalo = F.makeHalo

-- the small icons' corners: cut at 45 degrees like the bars', the countdown swirl in the same shape
-- The mask stretches to the icon, so there's one file per size (IconCut4..24), each with
-- the same 1.5-unit corner the small trim covers (one file cut by a share of the size would cut
-- deeper than the trim at big sizes). Four corner masks
-- would do it with one file, but a texture takes three masks at most.
local ICON_CUT = "Interface\\AddOns\\HealKit\\Media\\IconCut"
function HK.IconCutFile(size)
  local s = math.floor((size or 12) + 0.5)
  return ICON_CUT .. math.max(4, math.min(24, s))
end
-- (Bronze trim Off: square icons, like the bars without their notches; Layout recuts them all)
function HK.minis.cutFile(size)
  return T.on and HK.IconCutFile(size) or FLAT
end
local function cutIcon(tex, cooldown, size)
  if not tex or tex.hkCut then return end
  tex.hkCut = true
  local file = HK.minis.cutFile(size or (tex:GetWidth() > 0 and tex:GetWidth()) or 12)
  local m = tex:GetParent():CreateMaskTexture()
  m:SetTexture(file, "CLAMPTOWHITE", "CLAMPTOWHITE")
  m:SetAllPoints(tex)
  tex:AddMaskTexture(m)
  tex.hkCutMask, tex.hkCutCD = m, cooldown
  if cooldown and cooldown.SetSwipeTexture then cooldown:SetSwipeTexture(file) end
end
-- an icon's size changed: its cut follows (pcall: on the game's aura buttons a later change can be refused)
function HK.RecutIcon(tex, size)
  local m = tex and tex.hkCutMask
  if not m then return end
  local file = HK.minis.cutFile(size)
  pcall(m.SetTexture, m, file, "CLAMPTOWHITE", "CLAMPTOWHITE")
  local cd = tex.hkCutCD
  if cd and cd.SetSwipeTexture then pcall(cd.SetSwipeTexture, cd, file) end
end

-- the icons' countdown: one font of HealKit's own that every icon's Cooldown uses, sized from the
-- icon size and shown or hidden through its color. Blizzard's aura buttons can't be touched after
-- they're made (forbidden), but a font object can change at any time and they follow it
-- one pair for the buff icons (Your buffs size), one for the debuff icons bottom left (Debuffs size)
local function setFonts(prefix, size, path, on)
  local s = math.max(size or 12, 8)
  local f = _G[prefix .. "TimerFont"] or CreateFont(prefix .. "TimerFont")
  f:SetFont(path, math.max(7, math.floor(s * 0.6 + 0.5)), "OUTLINE")
  -- (font 7 at least: fonts 5 and 6 can't be read)
  f:SetTextColor(1, 1, 1, on and 1 or 0)
  -- stacks and charges (Prayer of Mending, Water Shield, stacking debuffs): always shown, top left,
  -- in a green from the heals' own (the gold of the Holy icons would swallow a gold number), a
  -- little larger than the countdown so it reads at a glance
  local c = _G[prefix .. "CountFont"] or CreateFont(prefix .. "CountFont")
  c:SetFont(path, math.max(8, math.floor(s * 0.65 + 0.5)), "OUTLINE")
  c:SetTextColor(0.45, 1, 0.5, 1)
  return f
end
function HK:UpdateTimerFont()
  local path = (GameFontNormal and GameFontNormal:GetFont()) or STANDARD_TEXT_FONT
  local on = self.db and self.db.auraTimers
  setFonts("HealKitDebuff", self.db and self.db.dispelSize, path, on)
  return setFonts("HealKit", self.db and self.db.iconSize, path, on)
end
-- the icon's stacks or charges: the game fills the text itself, in combat too (the count is hidden
-- from addons there). Set at creation, the only time the game's aura buttons allow it; a client
-- without it simply shows no count
-- (debuff: the bottom-left icons, sized by the Debuffs slider)
function HK:UseCountText(btn, debuff)
  local holder = btn.CountHolder
  local fs = holder and holder.Count
  if not fs or not btn.SetApplicationCount then return end
  if not _G.HealKitCountFont then self:UpdateTimerFont() end
  pcall(fs.SetFontObject, fs, debuff and "HealKitDebuffCountFont" or "HealKitCountFont")
  -- (both numbers in a holder above everything on the icon, the small trim made after this
  -- included: drawn under it, the digits slip behind its border)
  pcall(holder.SetFrameLevel, holder, btn:GetFrameLevel() + 10)
  local cd = btn.Cooldown
  local secs = cd and cd.GetCountdownFontString and cd:GetCountdownFontString()
  if secs then pcall(secs.SetParent, secs, holder) end
  local util = C_AuraContainerUtil
  local opts
  if util and util.ProcessCustomAuraButtonApplicationCountOptions then
    local ok, o = pcall(util.ProcessCustomAuraButtonApplicationCountOptions, {})
    if ok then opts = o end
  end
  if not (opts and pcall(btn.SetApplicationCount, btn, fs, opts)) then pcall(btn.SetApplicationCount, btn, fs) end
end
function HK:UseTimerFont(cd, debuff)
  if not cd then return end
  if not _G.HealKitTimerFont then self:UpdateTimerFont() end
  cd:SetHideCountdownNumbers(false)
  if cd.SetCountdownFont then cd:SetCountdownFont(debuff and "HealKitDebuffTimerFont" or "HealKitTimerFont") end
  -- a minute or more as "2m", never "1:31" (four characters on a 12 px icon): below the
  -- threshold the game writes m:ss, and under a minute none is used. Blizzard marks the call as
  -- untainted-only, so it may be refused for an addon: then m:ss stays, nothing breaks
  if cd.SetCountdownAbbrevThreshold then pcall(cd.SetCountdownAbbrevThreshold, cd, 1) end
  -- the seconds sit in the bottom right corner, the stacks in the top left one (UseCountText): an
  -- icon can show both, and the game alone knows which have stacks, so each number keeps its own
  -- corner. Set here, at creation, the only time Blizzard's aura buttons allow it
  local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
  if fs then
    fs:ClearAllPoints()
    -- (+3 right: the font keeps a little room after each digit, so a lone digit looked pulled
    -- toward the middle)
    fs:SetPoint("BOTTOMRIGHT", cd, "BOTTOMRIGHT", 3, 0)
    fs:SetJustifyH("RIGHT")
    fs:SetJustifyV("BOTTOM")
  end
end

-- the preview's sample icons: which spell each one stands for, so hovering it shows that spell
HK.SAMPLE_SPELLS = { Spell_Holy_Renew = 139, Spell_Holy_PowerInfusion = 10060, Spell_Nature_NullifyDisease = 552,
  Spell_Holy_SealOfSacrifice = 6940, Spell_Holy_AshesToAshes = 6788, Spell_Shadow_ShadowWordPain = 589,
  Spell_Holy_SealOfProtection = 1022, OATH = 1328548 }
local function sampleEnter(f)
  if not f.hkSpell then return end
  GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
  GameTooltip:SetSpellByID(f.hkSpell)
  GameTooltip:Show()
end
local function sampleLeave(f)
  if GameTooltip:IsOwned(f) then GameTooltip:Hide() end
end
-- your own debuffs (Weakened Soul) wear a dark red trim: in your top-right row, they still read as debuffs
HK.OWN_DEBUFF_TRIM = { 0.75, 0.14, 0.1 }
local function tintTrim(pieces, c)
  for _, tex in pairs(pieces) do
    tex:SetDesaturated(true)
    tex:SetVertexColor(c[1], c[2], c[3])
  end
end
-- level: set before its cooldown and trim are made, so they stay above it (a frame's level never
-- follows its parent's later)
local function createIcon(parent, trimColor, level)
  local f = CreateFrame("Frame", nil, parent)
  if level then f:SetFrameLevel(level) end
  f:SetScript("OnEnter", sampleEnter)
  f:SetScript("OnLeave", sampleLeave)
  f:EnableMouse(false) -- (HK:IconMouse turns hovering on for the preview's samples)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetAllPoints()
  f.tex:SetTexCoord(0.1, 0.9, 0.1, 0.9)
  f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  f.cd:SetAllPoints()
  f.cd:SetReverse(true)
  f.cd:SetDrawEdge(false)
  f.hkDebuff = trimColor ~= nil -- (the debuff row's stand-ins: their numbers follow the Debuffs size)
  HK:UseTimerFont(f.cd, f.hkDebuff)
  cutIcon(f.tex, f.cd)
  -- every small icon in a small bronze trim (or a color of its own)
  local _, pieces = HK:AddMiniTrim(f.tex, f, nil, not trimColor)
  if trimColor and pieces then tintTrim(pieces, trimColor) end
  -- (the seconds above the trim, as on the game's own icons: UseCountText)
  local holder = CreateFrame("Frame", nil, f)
  holder:SetAllPoints()
  holder:SetFrameLevel(f:GetFrameLevel() + 10)
  local secs = f.cd.GetCountdownFontString and f.cd:GetCountdownFontString()
  if secs then secs:SetParent(holder) end
  -- a stack count where the game's icons write theirs, in the same font (/kit stacks, preview only)
  f.count = holder:CreateFontString(nil, "OVERLAY")
  if not _G.HealKitCountFont then HK:UpdateTimerFont() end
  f.count:SetFontObject(f.hkDebuff and "HealKitDebuffCountFont" or "HealKitCountFont")
  f.count:SetJustifyH("LEFT")
  f.count:SetPoint("TOPLEFT", -1, 1)
  f:Hide()
  return f
end

local function setIcon(icon, u, aura)
  pcall(icon.tex.SetTexture, icon.tex, aura.icon)
  local shown = false
  if C_UnitAuras.GetAuraDuration and icon.cd.SetCooldownFromDurationObject then
    local ok, dur = pcall(C_UnitAuras.GetAuraDuration, u, aura.auraInstanceID)
    if ok and dur then shown = pcall(icon.cd.SetCooldownFromDurationObject, icon.cd, dur) end
  end
  if not shown then
    local d, e = aura.duration, aura.expirationTime
    if not issecret(d) and not issecret(e) and d and e and d > 0 then
      icon.cd:SetCooldown(e - d, d)
    else
      icon.cd:Clear()
    end
  end
  icon:Show()
end

-- permanent effects (camp bonus, auras with no timer) aren't worth a slot, and neither are long
-- ones like Fortitude (over a minute): the buff corner shows short buffs only. A hidden duration
-- can't be checked, so those are kept.
local SHORT = 60
-- your own debuffs: 5 minutes at most, like the enemy row (Important.lua), so hour-long lockouts
-- you put on yourself (a Camp Tent's Boosted Rest) stay off the frame; Weakened Soul and
-- Forbearance are far shorter
HK.OWN_DEBUFF_MAX = 300 -- (on HK, not a local: this file is at Lua's 200-locals limit)

-- buffs kept out of the buff corner, by name. Empty: shields keep their icon and timer, since on
-- someone at full health the bar has no room for their striped segment.
local SHIELD_KEYS = {}
local SHIELDS -- their names in the player's language, built on first use
local function shieldNames()
  if not SHIELDS then
    SHIELDS = {}
    for _, key in ipairs(SHIELD_KEYS) do SHIELDS[HK:Spell(key)] = true end
  end
  return SHIELDS
end

local function skip(aura, shortOnly)
  local name = aura.name
  if not issecret(name) and shieldNames()[name] then return true end
  local d = aura.duration
  if issecret(d) or not d then return false end
  return d == 0 or (shortOnly and d > SHORT) or (not shortOnly and d > HK.OWN_DEBUFF_MAX)
end

local function fillIcons(icons, u, filter, shortOnly)
  local ok, list = pcall(C_UnitAuras.GetUnitAuras, u, filter, 40)
  local n = 0
  if ok and type(list) == "table" then
    for _, aura in ipairs(list) do
      if n == #icons then break end
      if not skip(aura, shortOnly) then
        n = n + 1
        setIcon(icons[n], u, aura)
      end
    end
  end
  for i = n + 1, #icons do icons[i]:Hide() end
end

-- stand-in icons on the preview frames while the Display tab is open, to judge icon size
-- sample buffs, short ones only like the real corner shows (never Fortitude-style): Renew, Power
-- Infusion, Abolish Disease, each with a running timer (seconds), like a real HoT
-- Renew only on the stand-ins that show its healing on the bar (fake "hot"), so the preview tells a
-- true story; the others wear short buffs that aren't HoTs
local SAMPLE_BUFFS_HOT = { "Spell_Holy_Renew", "Spell_Holy_PowerInfusion", "Spell_Nature_NullifyDisease" }
local SAMPLE_BUFFS = { "Spell_Holy_PowerInfusion", "Spell_Nature_NullifyDisease", "Spell_Holy_SealOfSacrifice" }
local SAMPLE_TIMES = { Spell_Holy_Renew = 15, Spell_Holy_PowerInfusion = 15, Spell_Nature_NullifyDisease = 20,
  Spell_Holy_SealOfSacrifice = 30, OATH = 300 }
-- a paladin's tank stand-ins wear your Oath of Light first ("OATH": its icon comes from the game),
-- so the preview shows where it goes
HK.OATH_SAMPLES = { "OATH", "Spell_Holy_PowerInfusion", "Spell_Nature_NullifyDisease", "Spell_Holy_SealOfSacrifice" }
local sampleT0
local SAMPLE_DEBUFFS = { "Spell_Holy_AshesToAshes", "Spell_Shadow_ShadowWordPain" }

-- the first `count` sample icons (each preview player wears a different number)
local function fillSamples(icons, names, count)
  sampleT0 = sampleT0 or GetTime()
  for i, icon in ipairs(icons) do
    if i <= (count or #names) and names[i] then
      icon.hkSpell = HK.SAMPLE_SPELLS[names[i]]
      HK:IconMouse(icon)
      if names[i] == "OATH" then
        icon.tex:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(1328548) or 135964)
      else
        icon.tex:SetTexture("Interface\\Icons\\" .. names[i])
      end
      -- (the Oath: its sweep only, like the real one; the others keep their seconds)
      if icon.cd and icon.cd.SetHideCountdownNumbers then icon.cd:SetHideCountdownNumbers(names[i] == "OATH") end
      local d = SAMPLE_TIMES[names[i]]
      local live = HK.sampleLive -- the raid video (Showcase.lua): timers that run down for real
      if d and live then
        -- long buffs barely move; Renew runs down from where it was cast and goes when it ends
        local now = GetTime()
        if icon.liveEpoch ~= live.epoch then
          icon.liveEpoch = live.epoch
          icon.liveD = names[i] == "Spell_Holy_Renew" and d or 1800
          icon.liveStart = now - math.random() * icon.liveD * (icon.liveD == d and 0.5 or 1)
        end
        icon.cd:SetCooldown(icon.liveStart, icon.liveD)
      elseif d then
        -- a timer that keeps going round, each icon at a different point (start stays steady
        -- between updates, so the swirl moves smoothly)
        local now = GetTime()
        icon.cd:SetCooldown(now - ((now - sampleT0 + i * 4) % d), d)
      else
        icon.cd:Clear()
      end
      if icon.count then icon.count:SetText(HK.fakeStacks and (icon.hkDebuff and "3" or "26") or "") end
      local live = HK.sampleLive
      icon:SetShown(not (live and icon.liveStart and icon.liveEpoch == live.epoch
        and GetTime() > icon.liveStart + icon.liveD))
    else
      icon:Hide()
    end
  end
end

-- The buff and debuff corners are Blizzard's AuraContainer: the game draws the unit's auras itself,
-- so it keeps working in combat when aura data is locked. Filters work by
-- spell ID and full duration. Our own hand-drawn icons (fillIcons) remain only for the Display tab's
-- sample auras and as a fallback if the container can't be built.
local FlowDir = AnchorUtil and AnchorUtil.FlowDirection

-- hovering an icon shows what it is (the game's own aura tooltip): Icon info in Frames, Icons (Always,
-- Out of combat, Off). The icon notices the mouse but never takes a click, so a click on it still casts
-- on the frame underneath
HK.auraButtons = setmetatable({}, { __mode = "k" })
function HK:IconMouse(btn)
  self.auraButtons[btn] = true
  local mode = self.db and self.db.iconTooltips or "always"
  -- (once per setting. The game's aura icons are set up the moment they're made, fights included, so
  -- a click on a new one still reaches the frame; HealKit's own drawn icons wait for the fight to end:
  -- a mouse change on them, inside a click frame, can be blocked in combat)
  if btn.hkMouseMode == mode then return end
  if InCombatLockdown() and not btn.SetHideTooltipInCombat then return end
  btn.hkMouseMode = mode
  if mode == "off" then
    pcall(btn.EnableMouse, btn, false)
    return
  end
  pcall(btn.SetMouseClickEnabled, btn, false)
  pcall(btn.SetMouseMotionEnabled, btn, true)
  pcall(btn.SetPropagateMouseMotion, btn, true) -- (the frame underneath stays hovered: hover keys keep working)
  pcall(btn.SetHideTooltipInCombat, btn, mode == "ooc")
  pcall(btn.SetTooltipAnchorPoint, btn, "ANCHOR_RIGHT")
end
function HK:SyncIconMouse()
  if InCombatLockdown() then
    self:Safe("iconMouse", function() HK:SyncIconMouse() end)
    return
  end
  for btn in pairs(self.auraButtons) do
    if not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext() then self:IconMouse(btn) end
  end
end

-- (size: the debuff rows' size, for their icons; a number only, as the game may pass other values here)
local function initAuraButton(btn, size)
  btn:SetIcon(btn.Icon)
  btn:SetDurationCooldown(btn.Cooldown)
  local debuff = type(size) == "number"
  HK:UseTimerFont(btn.Cooldown, debuff)
  HK:UseCountText(btn, debuff)
  local s = debuff and size or math.max(HK.db.iconSize, 1)
  cutIcon(btn.Icon, btn.Cooldown, s)
  if not btn.hkTrim then btn.hkTrim = HK:AddMiniTrim(btn.Icon, btn, nil, "once") end
  btn:SetSize(s, s)
  HK:IconMouse(btn)
end
HK.InitAuraButton = initAuraButton -- (Important.lua's icons look the same)
HK.CutIcon = cutIcon

-- every rank of Power Word: Shield you know, so the combat buff corner can leave shields out too
local function shieldSpellIDs()
  local ids = {}
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines) then return ids end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line then
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local info = SB.GetSpellBookItemInfo(idx, bank)
        if info and info.spellID and shieldNames()[info.name] then ids[info.spellID] = true end
      end
    end
  end
  return ids
end

-- the buff corner answers "is my HoT still running?": short buffs only, never Fortitude-style ones.
-- Built once (the spellbook scan is the slow part) and again when you learn spells.
-- the long single-target buffs you give that matter in a fight, shown in your row whatever their length
-- and before your HoTs: Fear Ward, Power Infusion, Innervate, Blessing of Sacrifice, Oath of Light,
-- Light's Vigil (this client's spell IDs, every rank; Light's Vigil by the buff it leaves, ranks 1-3)
HK.KEPT_BUFFS = { [6346] = true, [459699] = true, [10060] = true, [29166] = true, [456195] = true,
  [6940] = true, [20729] = true, [1328548] = true, [1310909] = true, [1311593] = true, [1311597] = true }
-- big defensives, bottom right (this client's spell IDs, every rank and variant): the ones a player
-- uses on themselves, and the ones others put on them. A list, not the game's defensive categories:
-- for a group member in another zone those let every buff through
HK.BIG_DEFENSIVES = {
  [871] = true, [15062] = true, [29061] = true, [1277424] = true, -- Shield Wall
  [12975] = true, [12976] = true, -- Last Stand
  [642] = true, [659] = true, [1020] = true, [13874] = true, -- Divine Shield
  [498] = true, [5573] = true, [13007] = true, [27778] = true, [27779] = true, [458312] = true,
  [458371] = true, [1213300] = true, -- Divine Protection
  [4086] = true, [5277] = true, [15087] = true, -- Evasion
  [20655] = true, [22812] = true, [428713] = true, [1289128] = true, -- Barkskin
  [11958] = true, [27619] = true, -- Ice Block
  [19263] = true, -- Deterrence
  [462873] = true, -- Cloak of Shadows
  [433255] = true, -- Shamanistic Rage
}
HK.EXTERNAL_DEFENSIVES = {
  [1022] = true, [5599] = true, [10278] = true, [442948] = true, -- Blessing of Protection
  [402004] = true, [402839] = true, -- Pain Suppression
}
-- eating and drinking (every Food, Drink and Refreshment of this client): a buff you put on yourself,
-- not a heal, so it stays out of your row
HK.FOOD_DRINK = {
  [430] = true, [431] = true, [432] = true, [433] = true, [434] = true, [435] = true, [1127] = true,
  [1129] = true, [1131] = true, [1133] = true, [1135] = true, [1137] = true, [2639] = true, [5004] = true,
  [5005] = true, [5006] = true, [5007] = true, [6410] = true, [7737] = true, [10250] = true, [10256] = true,
  [10257] = true, [18229] = true, [18230] = true, [18231] = true, [18232] = true, [18233] = true,
  [18234] = true, [22731] = true, [22734] = true, [24005] = true, [24355] = true, [24707] = true,
  [24800] = true, [24869] = true, [25660] = true, [25695] = true, [25696] = true, [25700] = true,
  [25702] = true, [25886] = true, [25888] = true, [26260] = true, [26261] = true, [26401] = true,
  [26402] = true, [26472] = true, [26473] = true, [26474] = true, [26475] = true, [28616] = true,
  [29007] = true, [29008] = true, [29073] = true, [167152] = true, [446713] = true, [446714] = true,
  [468767] = true, [470362] = true, [470369] = true, [1225769] = true, [1225771] = true, [1225772] = true,
  [1225774] = true, [1226808] = true, [1330734] = true
}
local candidatesCache
local function buffCandidates()
  if not candidatesCache then
    local skipIDs = shieldSpellIDs()
    for id in pairs(HK.KEPT_BUFFS) do skipIDs[id] = true end -- (they have their own group, first)
    for id in pairs(HK.FOOD_DRINK) do skipIDs[id] = true end
    -- (big defensives have their own corner, bottom right: one you cast, like Barkskin or Blessing of
    -- Protection, would show twice)
    for id in pairs(HK.BIG_DEFENSIVES) do skipIDs[id] = true end
    for id in pairs(HK.EXTERNAL_DEFENSIVES) do skipIDs[id] = true end
    candidatesCache = { excludeSpellIDs = skipIDs, maxDuration = SHORT }
  end
  return candidatesCache
end
-- (a new shield rank resets it, from the cells' file)
local function resetCandidates() candidatesCache = nil end

-- debuffs you can dispel: bigger than the other icons, with a border colored by debuff type
-- "RAID" on debuffs = the ones YOU can dispel, the filter Blizzard's own raid frames use on Forever.
-- (RAID_PLAYER_DISPELLABLE means "someone in your raid can", which may show nothing in a party.)
local DISPEL_FILTER = "HARMFUL|RAID"
-- (the dispel glow is a halo around the frame, see makeHalo)

-- the dispel corner's icon and glow follow two separate settings (either can be Off)
local function applyDispelLook(btn)
  local d = HK.db
  local iconAlpha = d.dispelSize > 0 and 1 or 0
  btn.Icon:SetAlpha(iconAlpha)
  btn.DispelBorder:SetAlpha(0) -- (the bronze trim replaces it, see initDispelButton)
  if btn.hkTrim then btn.hkTrim:SetAlpha(iconAlpha) end
  btn.Cooldown:SetAlpha(iconAlpha)
  -- (the halo's strength: Dispel glow; the trim's color with it, both off at 0)
  -- (shown, hidden AND dimmed by frames of its own, one per copy: the game resets the halo's alpha
  -- when it colors it, so an alpha set on the halo itself doesn't hold)
  local halo = HK:HaloStrength("dispel", d.dispelGlow)
  if btn.hkHaloHolder then
    btn.hkHaloHolder:SetShown(halo > 0)
    btn.hkHaloHolder:SetAlpha(math.min(halo, 1))
    btn.hkTwinHolder:SetAlpha(math.max(halo - 1, 0))
  end
  -- (the trim's color, or with Bronze trim Off the thin border's: whichever the frame wears)
  -- (on frames of their own, shown or hidden as wholes: the game sets the pieces' alpha itself when
  -- it colors them by type, so an alpha of 0 holds only until the next debuff)
  local glow = d.dispelGlow > 0
  if btn.hkTrimHolder then btn.hkTrimHolder:SetShown(glow and T.on) end
  if btn.hkEdgeHolder then btn.hkEdgeHolder:SetShown(glow and not T.on) end
  for _, tex in pairs(btn.hkFrameShine or {}) do tex:SetAlpha(SHINE) end
end

-- a texture the game colors by the debuff's type, in HealKit's colors per type (F.DISPEL_COLORS: the
-- same on the trim, the glow, the icon and the bar); the game's usual colors if this client doesn't
-- take a color map
local dispelColorMap
local function addTypeTexture(btn, tex)
  local style = Enum.CustomAuraButtonDispelTypeTextureStyle
  if not dispelColorMap then
    dispelColorMap = {}
    for kind, c in pairs(F.DISPEL_COLORS) do dispelColorMap[kind] = CreateColor(c[1], c[2], c[3]) end
  end
  if not pcall(btn.AddDispelTypeTexture, btn, tex, { style = style and style.PreserveAsset, customDispelColorMap = dispelColorMap }) then
    pcall(btn.AddDispelTypeTexture, btn, tex, { style = style and style.PreserveAsset })
  end
end

local function initDispelButton(btn, b)
  HK:UseTimerFont(btn.Cooldown, true)
  btn:SetIcon(btn.Icon)
  btn:SetDurationCooldown(btn.Cooldown)
  HK:UseCountText(btn, true)
  cutIcon(btn.Icon, btn.Cooldown, HK:DispelSize())
  local style = Enum.CustomAuraButtonDispelTypeTextureStyle
  -- a small trim, tinted by debuff type, instead of the type-colored border
  if not btn.hkTrim then
    local pieces
    btn.hkTrim, pieces = HK:AddMiniTrim(btn.Icon, btn, nil, nil, true)
    -- tinted by debuff type by the game itself (blue Magic, purple Curse...), like the glow
    for _, tex in pairs(pieces) do
      tex:SetDesaturated(true) -- grey metal under the type color (see AddTrimOverlay)
      addTypeTexture(btn, tex)
    end
  end
  pcall(btn.AddDispelTypeTexture, btn, btn.DispelBorder, { style = style and style.Border })
  if btn.DispelGlow then btn.DispelGlow:SetAlpha(0) end -- (the halo below replaces the template's glow)
  if b then
    b.dispelButtons[#b.dispelButtons + 1] = btn
    -- the dispel glow, a halo around the frame like the aggro glow, and the trim in its color: both
    -- belong to this button, so they show only while it shows a debuff you can remove, and the game
    -- tints them by type (its buttons can't be hooked: "secret aspects")
    if not btn.hkHalo then
      btn.hkHaloHolder = CreateFrame("Frame", nil, btn)
      btn.hkHaloHolder:SetAllPoints(b)
      btn.hkTwinHolder = CreateFrame("Frame", nil, btn.hkHaloHolder)
      btn.hkTwinHolder:SetAllPoints(b)
      btn.hkHalo = makeHalo(b, btn.hkHaloHolder)
      btn.hkHalo.hkTwin:SetParent(btn.hkTwinHolder) -- (its own strength, see applyDispelLook)
      btn.hkHalo:SetAlpha(1) btn.hkHalo.hkTwin:SetAlpha(1) -- (the holders dim them)
      btn.hkHalo:Show()
      -- (both copies, so the game colors both)
      addTypeTexture(btn, btn.hkHalo)
      addTypeTexture(btn, btn.hkHalo.hkTwin)
      btn.hkTrimHolder = CreateFrame("Frame", nil, btn)
      btn.hkEdgeHolder = CreateFrame("Frame", nil, btn)
      btn.hkTrimHolder:SetAllPoints(b) btn.hkEdgeHolder:SetAllPoints(b)
      btn.hkFrameTrim = HK:AddTrimOverlay(btn.hkTrimHolder, b)
      btn.hkFrameShine = HK:AddTrimOverlay(btn.hkTrimHolder, b, true)
      btn.hkFrameEdge = HK:AddEdgeOverlay(btn.hkEdgeHolder, b) -- (Bronze trim Off: the thin border's color)
      -- their own levels, not the icon's (it sits above every icon): the glow on the frame's base like
      -- the aggro glow, so it stays under the neighbors; the trim's color with the frame's other alert
      -- colors, just above the name, under the icons and the five-second light
      btn.hkHaloHolder:SetFrameLevel(b:GetFrameLevel())
      btn.hkTwinHolder:SetFrameLevel(b:GetFrameLevel())
      btn.hkTrimHolder:SetFrameLevel(b.top:GetFrameLevel() + 1)
      btn.hkEdgeHolder:SetFrameLevel(b.top:GetFrameLevel() + 1)
      for _, set in ipairs({ btn.hkFrameTrim, btn.hkFrameShine, btn.hkFrameEdge }) do
        for _, tex in pairs(set) do
          tex:Show()
          addTypeTexture(btn, tex)
        end
      end
    end
  end
  pcall(applyDispelLook, btn) -- (never an error inside the game's own aura code)
  local s = HK:DispelSize()
  btn:SetSize(s, s)
  HK:IconMouse(btn)
end

-- how far the corner icons sit in from the bar's edges, and the gap between two of them: each icon's
-- small trim reaches 1.5 outside it, so a gap of 3 puts two trims side by side without touching,
-- and 3 from the edge keeps them clear of the frame's own trim and notches
local ICON_IN, ICON_GAP = 3, 2.5 -- (2.5: trims just touching)

-- byImportance: Blizzard's own order (boss debuffs first, then priority ones), which needs the game's
-- classification turned on for that container (AuraUtil.ProcessAura sets the type it sorts by)
-- level: where the row sits. Set before its groups exist: the game builds the icon buttons (and their
-- cooldowns) right away, each one level above its parent at that moment, and a frame's level never
-- follows its parent's later; a row raised afterwards would leave its icons below the name
local function makeContainer(parent, point, x, filter, max, hDir, candidates, template, init, byImportance, level)
  if not FlowDir then return nil end
  local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
  if not ok or not c then return nil end
  if level then
    pcall(c.SetFrameStrata, c, parent:GetFrameStrata())
    pcall(c.SetFrameLevel, c, level)
  end
  local configured = pcall(function()
    c:SetPoint(point, parent, point, x, point:find("BOTTOM") and ICON_IN or -ICON_IN)
    c:SetFlowLayoutAnchorPoint(point)
    c:SetFlowLayoutGrowthDirection(hDir, point:find("BOTTOM") and FlowDir.Up or FlowDir.Down)
    c:EnableMouse(false)
    if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
    local sort
    if byImportance and CustomAuraContainerAuraProcessingPolicy and AuraContainerSortMethod then
      c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.ProcessAura, { displayOnlyDispellableDebuffs = false })
      sort = AuraContainerSortMethod.UnitFrameDebuff
    end
    -- (the buff corner: your long single-target buffs first (HK.KEPT_BUFFS), on whoever wears them,
    -- whatever their length; their own group, the engine draws them in combat too)
    if candidates and candidates == buffCandidates() then
      -- (their sweep only, no number: a 10-minute buff writes "10m", wider than a small icon)
      c:AddAuraGroup("kept", filter, {
        maxFrameCount = 2,
        templateNames = { template or "HealKitAuraIconTemplate" },
        initializeFrame = function(btn)
          (init or initAuraButton)(btn)
          if btn.Cooldown then btn.Cooldown:SetHideCountdownNumbers(true) end
        end,
        candidateFilters = { includeSpellIDs = HK.KEPT_BUFFS },
        layout = { elementSpacing = ICON_GAP },
      })
    end
    c:AddAuraGroup("main", filter, {
      maxFrameCount = max,
      sortMethod = sort,
      templateNames = { template or "HealKitAuraIconTemplate" },
      initializeFrame = init or function(btn) initAuraButton(btn) end, -- (the game's own arguments never reach size)
      candidateFilters = candidates,
      layout = { elementSpacing = ICON_GAP },
    })
  end)
  if not configured then c:Hide() return nil end
  c:SetUnit("none")
  c:Hide()
  return c
end

function HK:CreateAuraContainers(b, top)
  -- everything you put on them in one row, top right: your long buffs and heals over time. Debuffs
  -- you caused, like Weakened Soul, have their own row bottom left on group frames (Important.lua);
  -- the target frame keeps them here, after your heals: on an enemy that's your damage over time
  b.buffBox = makeContainer(top, "TOPRIGHT", -ICON_IN, BUFF_FILTER, MAX_BUFFS, FlowDir and FlowDir.Left, buffCandidates(),
    nil, nil, nil, top:GetFrameLevel() + 3)
  if b.buffBox and b.isTarget then
    pcall(b.buffBox.AddAuraGroup, b.buffBox, "mine", DEBUFF_FILTER, {
      maxFrameCount = MAX_DEBUFFS,
      templateNames = { "HealKitAuraIconTemplate" },
      initializeFrame = function(btn)
        -- (made before the shared setup, which then keeps it instead of adding its bronze one)
        if not btn.hkTrim then
          local trim, pieces = HK:AddMiniTrim(btn.Icon, btn)
          if pieces then tintTrim(pieces, HK.OWN_DEBUFF_TRIM) end
          btn.hkTrim = trim
        end
        initAuraButton(btn)
      end,
      candidateFilters = { maxDuration = HK.OWN_DEBUFF_MAX },
      layout = { elementSpacing = ICON_GAP },
    })
  end
  -- big defensives on them, theirs (Shield Wall) and from others (Blessing of Protection), bottom right:
  -- by spell ID (HK.BIG_DEFENSIVES, HK.EXTERNAL_DEFENSIVES), which the game allows on group members'
  -- buffs in combat too
  b.defBox = makeContainer(top, "BOTTOMRIGHT", -ICON_IN, "HELPFUL", 1, FlowDir and FlowDir.Left,
    { includeSpellIDs = HK.BIG_DEFENSIVES }, nil, nil, nil, top:GetFrameLevel() + 3)
  if b.defBox then
    pcall(b.defBox.AddAuraGroup, b.defBox, "ext", "HELPFUL", {
      maxFrameCount = 1,
      templateNames = { "HealKitAuraIconTemplate" },
      initializeFrame = function(btn) initAuraButton(btn) end,
      candidateFilters = { includeSpellIDs = HK.EXTERNAL_DEFENSIVES },
      layout = { elementSpacing = ICON_GAP },
    })
  end
  b.dispelButtons = {}
  -- (on the cell's content frame, not inside the health bar, which crops its children: the dispel
  -- button carries the halo and the trim's color, both outside the bar)
  -- up to 3 debuffs you can dispel, most important first (the boss one), like Blizzard's raid frames:
  -- one icon would let a root hide behind a chill.
  -- (a number here, not a constant: this file is at Lua's 200 locals)
  b.dispelBox = makeContainer(b.content, "BOTTOMLEFT", 3, DISPEL_FILTER, 3, FlowDir and FlowDir.Right, nil,
    "HealKitDispelIconTemplate", function(btn) initDispelButton(btn, b) end, true, top:GetFrameLevel() + 4)
  -- as far in as the other corner icons: it has the same small trim
  if b.dispelBox then
    b.dispelBox:ClearAllPoints()
    b.dispelBox:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", ICON_IN, ICON_IN)
  end
  -- Dispel bar: a row of its own showing the same top debuff you can remove, inside the health bar,
  -- its one button invisible but for the bar's fill in the debuff's color. The health bar clips its
  -- children and the game draws it and all inside it as one block, so a color carried by the dispel
  -- icon (outside, for its glow) would cover the name; in here it sits under the name and icons.
  -- (the color must belong to a button of the game's: it colors only textures of its own buttons)
  b.barBox = makeContainer(top, "BOTTOMLEFT", ICON_IN, DISPEL_FILTER, 1, FlowDir and FlowDir.Right, nil,
    "HealKitAuraIconTemplate", function(btn)
      pcall(btn.EnableMouse, btn, false)
      btn.Icon:SetAlpha(0)
      if btn.Cooldown then btn.Cooldown:SetAlpha(0) end
      local _, tint = F.addBarTint(btn, b)
      addTypeTexture(btn, tint)
    end, true, top:GetFrameLevel() - 3)
  -- the ones that exist, kept as a list so the update loop doesn't build one each pass. Raised
  -- well above the bars and their glows, so the overheal steps never paint over Renew.
  b.auraBoxes = {}
  -- enemy debuffs you can't dispel, bottom left after the dispel icon (Important.lua)
  b.importantBox = HK.CreateImportantBox and HK:CreateImportantBox(b, top) or nil
  -- and your own debuffs after them (group frames only: the target frame keeps them top right)
  b.ownBox = not b.isTarget and HK.CreateOwnDebuffBox and HK:CreateOwnDebuffBox(b, top) or nil
  for _, box in ipairs({ b.buffBox, b.defBox, b.dispelBox, b.barBox, b.importantBox, b.ownBox }) do
    if box then
      b.auraBoxes[#b.auraBoxes + 1] = box
      -- the game's aura display may come with its own strata: keep it in ours, above the glows
      pcall(box.SetFrameStrata, box, top:GetFrameStrata())
      -- (the enemy row a level higher: when big sizes make the left icons overlap, the debuff you may
      -- have to act on stays on top of your own)
      local up = (box == b.dispelBox or box == b.importantBox or box == b.ownBox) and 4 or 3
      if box == b.barBox then up = -3 end -- (under the name: just the bar's color)
      pcall(box.SetFrameLevel, box, top:GetFrameLevel() + up)
    end
  end
end

-- settings or spells changed: new buff filters, new icon size (out of combat only). Skipped when
-- nothing it depends on changed, since Layout calls it on every slider step and roster change.
local function sizeSlots(b, candidates)
  local s = math.max(HK.db.iconSize, 1)
  for _, box in ipairs(b.auraBoxes or {}) do
    if box == b.importantBox then break end -- (it and your own debuffs, last in the list: HK:SizeImportant)
    local size = box == b.dispelBox and HK:DispelSize() or s
    if box == b.buffBox then pcall(box.SetAuraGroupCandidateFilters, box, "main", candidates) end
    local ok, count = pcall(box.GetAuraGroupFrameCount, box, "main")
    for i = 1, ok and count or 0 do
      local got, btn = pcall(box.GetAuraGroupFrame, box, "main", i)
      if got and btn and (not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext()) then
        btn:SetSize(size, size)
        HK.RecutIcon(btn.Icon, size)
      end
    end
    -- (the dispel icon's slot carries the gap to the enemy debuffs after it: an empty dispel box
    -- takes no room, and the gap with it, so those sit in the corner like every icon)
    local w = box == b.dispelBox and size + ICON_GAP or size
    pcall(box.SetAuraGroupLayout, box, "main", { elementSpacing = ICON_GAP, elementWidth = w, elementHeight = size })
    -- (the second group of a two-group corner: your debuffs after your HoTs, externals after big defensives)
    -- (the other groups of a corner: your long buffs and debuffs around your HoTs, externals after
    -- big defensives)
    local others = box == b.buffBox and { "kept", "mine" } or box == b.defBox and { "ext" } or {}
    for _, group in ipairs(others) do
      local ok2, count2 = pcall(box.GetAuraGroupFrameCount, box, group)
      for i = 1, ok2 and count2 or 0 do
        local got, btn = pcall(box.GetAuraGroupFrame, box, group, i)
        if got and btn and (not btn.CanBeAccessedInContext or btn:CanBeAccessedInContext()) then
          btn:SetSize(size, size)
          HK.RecutIcon(btn.Icon, size)
        end
      end
      pcall(box.SetAuraGroupLayout, box, group, { elementSpacing = ICON_GAP, elementWidth = size, elementHeight = size })
    end
  end
  HK:SizeImportant(b) -- (its own groups: boss, crowd control, the rest)
end

-- your own debuffs drawn by HealKit (the preview's samples, or a client without aura containers): in
-- the debuff row bottom left, after the dispel icon and the enemy debuff, at that row's size
function HK:PlaceOwnDebuffs(b)
  local on = self.db.dispelSize > 0 -- ("Show only the ones you can dispel" is about enemy debuffs)
  local s = self:DispelSize()
  local after
  if b.importantSample and b.importantSample:IsShown() then after = b.importantSample
  elseif b.sampleDispel and b.sampleDispel:IsShown() then after = b.sampleDispel end
  for i, icon in ipairs(b.debuffs or {}) do
    if not on then icon:Hide() end
    icon:SetSize(s, s)
    HK.RecutIcon(icon.tex, s)
    icon:ClearAllPoints()
    local prev = i > 1 and b.debuffs[i - 1] or after
    if prev then icon:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", 2.5, 0)
    else icon:SetPoint("BOTTOMLEFT", 3, 3) end
  end
end
-- the bottom-right corner's other icons, after the group marks there changed: the big defensive (real and
-- the preview's sample) starts to their left
function HK:PlaceCornerShift(b)
  local shift = b.hkCornerShift or 0
  if b.defBox then
    pcall(b.defBox.ClearAllPoints, b.defBox)
    pcall(b.defBox.SetPoint, b.defBox, "BOTTOMRIGHT", b.top, "BOTTOMRIGHT", -(ICON_IN + shift), ICON_IN)
  end
  if b.defSample then
    b.defSample:ClearAllPoints()
    b.defSample:SetPoint("BOTTOMRIGHT", -(ICON_IN + shift), ICON_IN)
  end
  if self.PlaceMissingMarks then self:PlaceMissingMarks(b) end
end

-- a frame's aura slots, built now if it has none yet (sized like everyone's)
function HK:EnsureSlots(b)
  if b.hkSlots or b.hkSlotsTried or not b.top then return end
  b.hkSlotsTried = true -- (once: a client without them would retry on every aura change)
  self:CreateAuraContainers(b, b.top)
  b.hkSlots = b.buffBox ~= nil
  if b.hkSlots and HK.db then sizeSlots(b, buffCandidates()) end
end


-- (for the later Frame files)
F.cutIcon = cutIcon
F.createIcon = createIcon
F.fillIcons = fillIcons
F.SAMPLE_BUFFS_HOT = SAMPLE_BUFFS_HOT
F.SAMPLE_BUFFS = SAMPLE_BUFFS
F.SAMPLE_DEBUFFS = SAMPLE_DEBUFFS
F.fillSamples = fillSamples
F.buffCandidates = buffCandidates
F.resetCandidates = resetCandidates
F.applyDispelLook = applyDispelLook
F.ICON_IN = ICON_IN
F.ICON_GAP = ICON_GAP
F.sizeSlots = sizeSlots
