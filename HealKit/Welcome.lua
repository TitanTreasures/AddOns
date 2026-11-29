-- The first-login card: a small window next to your frames saying what your three plain clicks
-- cast (your class's suggested setup), with one "Set up HealKit" button (the X closes it). Shown
-- once per account; the setup window's first-time hints come when you open it. /kit hints brings
-- it back.
local _, HK = ...
local L = HK.L

local card
-- "Click to heal yourself": our own small callout next to your frame, made from Blizzard's
-- glow box and arrow templates (the same art as the game's tutorial callouts), sized to its text.
-- Blizzard's HelpTip itself has a fixed 226 px width, too big for three words.
local tip
local arrowShown = false

local function hideArrow()
  if tip then tip:Hide() end
  arrowShown = false
end

-- clicking your own frame (healing yourself) finishes the welcome; the Quick Buff hint waits
-- for exactly that
local function healedSelf()
  hideArrow()
  HK.db.hints = HK.db.hints or {}
  HK.db.hints.healclick = true
end

-- "Left-click to heal yourself": the first mouse button that holds a spell (level 1 setups may
-- only have one)
local CLICK_TEXT = { "Left-click to heal yourself", "Right-click to heal yourself", "Middle-click to heal yourself" }
local function healClickText()
  local binds = HK.cdb and HK.cdb.binds or {}
  for i = 1, 3 do
    local v = binds[tostring(i)]
    if v and v.kind == "spell" and HK:IsActive("", HK.BUTTON_BY_N[i]) then return CLICK_TEXT[i] end
  end
  return "Click to heal yourself"
end

local function showArrow()
  local cell = HK.partyCells and HK.partyCells[1]
  if not (cell and cell:IsVisible()) then return end
  tip = tip or HK:NewCallout()
  if not tip then return end
  HK:PlaceCallout(tip, cell, L[healClickText()])
  arrowShown = true
  if not cell.healkitArrowHook then
    cell.healkitArrowHook = true
    cell:HookScript("PostClick", healedSelf)
  end
end

local CLICKS = { { "1", "Left click" }, { "2", "Right click" }, { "3", "Middle click" } }

local function close()
  HK.db.hints = HK.db.hints or {}
  HK.db.hints.welcome = true
  if card then card:Hide() end
  hideArrow()
  -- the move bar stays only if the setup window is open too
  if HK.handle and not (HealKitConfig and HealKitConfig:IsShown()) then HK.handle:Hide() end
end

local function build()
  card = CreateFrame("Frame", "HealKitWelcome", UIParent, "ButtonFrameTemplate")
  card.onCloseCallback = function() card:Hide() return false end -- plain Hide, works in combat (see Config.lua)
  card:SetSize(340, 316)
  card:SetFrameStrata("DIALOG")
  -- top-level like Blizzard's windows: in front of other windows as a whole when opened or clicked
  card:SetToplevel(true)
  card:HookScript("OnShow", function(self) self:Raise() end)
  card:SetTitle(L["Welcome to HealKit"])
  -- title centered on the whole window, like the setup window
  if card.TitleContainer then
    card.TitleContainer:ClearAllPoints()
    card.TitleContainer:SetPoint("TOPLEFT", 24, -1)
    card.TitleContainer:SetPoint("TOPRIGHT", -24, -1)
  end
  if card.SetPortraitToAsset then card:SetPortraitToAsset("Interface\\AddOns\\HealKit\\Media\\LogoPortrait") end
  if card.SetPortraitTextureSizeAndOffset then card:SetPortraitTextureSizeAndOffset(62, -6, 9) end
  if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(card) end
  if card.Inset then
    card.Inset:ClearAllPoints()
    card.Inset:SetPoint("TOPLEFT", 4, -60)
    card.Inset:SetPoint("BOTTOMRIGHT", -6, 44)
  end
  -- Esc closes it, like Blizzard's windows; any close counts as seen (but not Alt+Z, which hides
  -- the whole interface and leaves the card shown)
  tinsert(UISpecialFrames, "HealKitWelcome")
  card:SetScript("OnHide", function(self) if not self:IsShown() then close() end end)

  card.head = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  card.head:SetPoint("TOPLEFT", 70, -30)
  card.sub = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  card.sub:SetPoint("TOPLEFT", card.head, "BOTTOMLEFT", 0, -3)

  card.rows = {}
  for i = 1, #CLICKS do
    local row = {}
    row.icon = card:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("TOPLEFT", 22, -78 - (i - 1) * 34)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.click = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.click:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
    row.spell = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.spell:SetPoint("LEFT", row.icon, "RIGHT", 120, 0)
    row.spell:SetPoint("RIGHT", card, "RIGHT", -18, 0)
    row.spell:SetJustifyH("LEFT")
    row.spell:SetWordWrap(false)
    row.rank = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.rank:SetPoint("TOPLEFT", row.spell, "BOTTOMLEFT", 0, -1)
    row.rank:Hide()
    card.rows[i] = row
  end
  card.more = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  card.more:SetPoint("TOPLEFT", 22, -78 - #CLICKS * 34 - 4)
  card.more:SetWidth(300)
  card.more:SetJustifyH("LEFT")
  -- the bar above the frames is shown with the card, so they can be moved right away
  card.move = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  card.move:SetPoint("TOPLEFT", card.more, "BOTTOMLEFT", 0, -10)
  card.move:SetWidth(300)
  card.move:SetJustifyH("LEFT")
  card.move:SetText(L["Drag the \"Move\" bar above your frames to place them."])
  -- a thank-you and where to report: shown once, on this first card
  card.thanks = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  card.thanks:SetPoint("TOPLEFT", card.move, "BOTTOMLEFT", 0, -10)
  card.thanks:SetWidth(300)
  card.thanks:SetJustifyH("LEFT")
  card.thanks:SetTextColor(0.75, 0.75, 0.75)
  card.thanks:SetText(L["Thanks for trying HealKit! Features, patch notes and our Discord are all at |cffffd100healkit.gg|r."])

  -- one button; the X (or Esc) closes the card
  local open = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
  open:SetSize(170, 22)
  open:SetPoint("BOTTOM", card, "BOTTOM", 0, 14)
  open:SetText(L["Set up HealKit"])
  open:SetScript("OnClick", function()
    close()
    HK:ShowConfigTab(1)
  end)
end

-- fill in this character's clicks and place the card next to the frames
local function fill()
  local binds = HK.cdb.binds or {}
  local any, shown = false, 0
  -- the same spell on two clicks (a level 8 shaman: Healing Wave's highest rank and Rank 1) says
  -- which rank each one is, small and grey under the name, like the setup window's slots
  local count = {}
  for i, c in ipairs(CLICKS) do
    local v = binds[c[1]]
    local name = v ~= nil and HK:IsActive("", HK.BUTTON_BY_N[tonumber(c[1])]) and HK:Describe(v)
    if name then count[name] = (count[name] or 0) + 1 end
  end
  for i, c in ipairs(CLICKS) do
    local row, v = card.rows[i], binds[c[1]]
    local name, _, icon = HK:Describe(v)
    -- (the rank it casts right now, "Rank 2": a highest-rank click names its current rank)
    local rank
    if name and (count[name] or 0) > 1 and v and v.kind == "spell" then
      local id = HK:SpellID(v)
      rank = id and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)
      if rank == "" then rank = nil end
    end
    local on = v ~= nil and HK:IsActive("", HK.BUTTON_BY_N[tonumber(c[1])])
    row.icon:SetShown(on); row.click:SetShown(on); row.spell:SetShown(on)
    row.rank:SetShown(on and rank ~= nil)
    if on then
      any = true
      -- the clicks you have, one under the other with no gaps (a level 1 setup may have just one)
      row.icon:ClearAllPoints()
      row.icon:SetPoint("TOPLEFT", 22, -78 - shown * 34)
      shown = shown + 1
      row.icon:SetTexture(icon or 134400)
      row.click:SetText(L[c[2]])
      row.spell:SetText(name or "")
      -- one line centered on the icon, or the name a little higher with its rank under it
      row.spell:ClearAllPoints()
      row.spell:SetPoint("LEFT", row.icon, "RIGHT", 120, rank and 6 or 0)
      row.spell:SetPoint("RIGHT", card, "RIGHT", -18, rank and 6 or 0)
      row.rank:SetText(rank or "")
    end
  end
  -- modifiers hold more (the suggested setups use Shift, Ctrl and Alt)
  local more = false
  for key in pairs(binds) do if HK:SplitSlot(key) ~= "" then more = true break end end
  -- "Your Priest has other spells set up too, on modifier keys." (class in the player's language; no key names,
  -- which differ by keyboard: Alt is Option on a Mac)
  local _, cls = UnitClass("player")
  local names = UnitSex("player") == 3 and LOCALIZED_CLASS_NAMES_FEMALE or LOCALIZED_CLASS_NAMES_MALE
  local className = names and names[cls or ""] or cls or ""
  card.more:SetText(more and L["Your %s has other spells set up too, on modifier keys."]:format(className) or "")
  -- the card is as tall as what it says: rows, then the notes, then the button
  card.more:ClearAllPoints()
  card.more:SetPoint("TOPLEFT", 22, -78 - shown * 34 - (shown > 0 and 4 or -6))
  local moreH = more and (card.more:GetStringHeight() + 10) or 0
  card.move:ClearAllPoints()
  card.move:SetPoint("TOPLEFT", card.more, "BOTTOMLEFT", 0, more and -10 or 0)
  local h = 78 + shown * 34 + 4 + moreH + card.move:GetStringHeight() + 10 + card.thanks:GetStringHeight() + 16 + 50
  card:SetHeight(math.max(math.floor(h + 0.5), 200))
  -- greet the character by name in the title
  local first = UnitName("player")
  if first and not HK.issecret(first) then
    card:SetTitle(L["Welcome to HealKit, %s!"]:format(first))
  end
  if any then
    card.head:SetText(L["Heal by clicking a frame."])
    card.sub:SetText(L["Each mouse button casts its own spell:"])
  else
    card.head:SetText(L["Put your spells on your mouse buttons."])
    card.sub:SetText(L["Open the setup to choose them."])
  end
  card:ClearAllPoints()
  local cell = HK.partyCells and HK.partyCells[1]
  if cell and cell:IsVisible() then
    card:SetPoint("TOPLEFT", cell, "TOPRIGHT", 24, 30)
  else
    card:SetPoint("CENTER", 0, 80)
  end
end

-- other hints wait until you've healed yourself once (the arrow is gone); the card can stay open
function HK:WelcomeBusy()
  if arrowShown then return true end
  return not (self.db.hints and self.db.hints.healclick)
end

-- the screenshot mode's first-login scene (Showcase.lua): the card and the arrow, shown and taken
-- away again; also their frames, so Alt+Z keeps them in the picture
function HK:ShowcaseWelcome(on)
  if on then
    self:ShowWelcome(true)
  else
    if card then card:Hide() end
    hideArrow()
  end
end
function HK:WelcomeFrames() return card, tip end

function HK:ShowWelcome(force)
  if not force and self.db.hints and self.db.hints.welcome then return end
  -- a fight right at the first login: show it once the fight is over
  if InCombatLockdown() then self:Safe("welcome", function() self:ShowWelcome(force) end) return end
  if not card then build() end
  fill()
  card:Show()
  if HK.handle then HK.handle:Show() end
  if card.rows[1].icon:IsShown() then showArrow() end
end
