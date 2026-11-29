-- The HealKit tab (the gold cross): five pages under Blizzard's top tabs, drawn with the game's own art.
-- About: Ozwald as an NPC, laid out like the game's quest and gossip windows: the quest parchment,
-- his picture in the quest giver's portrait frame, your own counts (Ledger.lua) shown like quest
-- rewards, and his options with the gossip icons, each opening one of the other tabs.
-- Patch notes: every release, one at a time (AboutData.lua, written by tools/make_about.py).
-- Coffee: his wares laid out like the game's merchant window, the code for a phone camera and the link.
-- Help: Record a problem and the Discord link.
-- Thanks: HealKit's numbers, a note from Ozwald, and the supporters who chose to be listed.
-- After a feature release (a new x.y), the tab and the "What's new" line wear the quest "!" until
-- the notes are read. A new install starts with them read.
local _, HK = ...
local L = HK.L

local TIP, DISCORD = "healkit.gg/tip", "healkit.gg/discord"
local ICON = {
  chat = "Interface\\GossipFrame\\GossipGossipIcon",
  quest = "Interface\\GossipFrame\\AvailableQuestIcon",
  vendor = "Interface\\GossipFrame\\VendorGossipIcon",
  book = "Interface\\GossipFrame\\TrainerGossipIcon",
  scroll = "Interface\\GossipFrame\\PetitionGossipIcon",
}
local COFFEE = "Interface\\Icons\\INV_Drink_15"
local OZWALD = "Interface\\AddOns\\HealKit\\Media\\OzwaldPortrait"
local PORTRAIT = "Interface\\QuestFrame\\QuestPortrait"
local INK = { 0.20, 0.12, 0.03 }        -- quest text on parchment
local INK_SOFT = { 0.20, 0.12, 0.03 }   -- (the same ink: lighter brown read as grey on the parchment)
local CODE_USED = 231 / 256             -- the part of TipCode.tga the code fills
local TABS_Y = -92                      -- the line the top tabs stand on
local PAD = 22                          -- text inset on the parchment

local function data() return HK.ABOUT or { version = "", feature = "", updates = 0, notes = {}, names = {} } end

-- dates in the player's language: the game's date() only knows English month names. "%s %d" is
-- "November 16" in English and "16 novembre" in French (its translation puts the day first)
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local SHORT = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local function longDate(t)
  return (L["%s %d"]):format(L[MONTHS[tonumber(date("%m", t))]], tonumber(date("%d", t)))
end
-- "Nov 15" from AboutData.lua, as "Nov 15" or "15 nov."
local function shortDate(s)
  local mon, d = (s or ""):match("^(%a+) (%d+)$")
  if not (mon and SHORT[mon]) then return s or "" end
  return (L["%s %d"]):format(L[mon], tonumber(d))
end

-- a name as it's compared: lower case, the surname separator as a space, single spaces
local function nameKey(s)
  return ((s or ""):lower():gsub("[%-%s]+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- whether a name on the Thanks page is this character's. Characters here have a first name and a
-- surname (UnitName returns them apart), and first names repeat: a full name must match in full. A
-- single-word name matches only a character with no surname.
local function isMe(listed)
  local first, surname = UnitName("player")
  first = first or ""
  -- (a first name can also come back joined to its surname, "First-Surname")
  local a, b = first:match("^([^%-]+)%-(.+)$")
  if a then first, surname = a, b end
  local key = nameKey(listed)
  if surname and surname ~= "" then return key == nameKey(first .. " " .. surname) end
  return key == nameKey(first)
end

-- this character's line on the Thanks page, if a tipper listed it
local function exalted()
  for _, r in ipairs(data().names) do if isMe(r[1]) then return r end end
end
HK.AboutExalted = exalted

local function isNew()
  local d = HK.db
  return d and data().feature ~= "" and d.aboutSeen ~= data().feature or false
end

-- the "!" on the side tab goes once the tab is opened; Ozwald's line keeps its own until the notes are read
local function tabNew()
  return isNew() and HK.db.aboutTabSeen ~= data().feature
end

local function markSeen()
  if HK.db then HK.db.aboutSeen = data().feature end
end

-- a new install has nothing to catch up on: its notes start as read
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
  C_Timer.After(1, function()
    local d = HK.db
    if d and d.aboutSeen == nil and not (d.hints and d.hints.welcome) then markSeen() end
    if HK.RefreshAboutBadge then HK.RefreshAboutBadge() end
    -- a listed tipper gets Ozwald's letter once on that character, after the login dust settles
    -- (not in a fight: it waits for the next login)
    local c = HK.cdb
    if c and not c.letterRead and exalted() then
      C_Timer.After(4, function()
        if not UnitAffectingCombat("player") and HK.ShowLetter then c.letterRead = true HK.ShowLetter() end
      end)
    end
  end)
end)

-- ---------------------------------------------------------------------------------------------
-- art helpers: atlas pieces by name, so they follow the game's own files

local function atlas(name)
  return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) or nil
end

local function setAtlasOr(tex, name, fallback)
  if atlas(name) then tex:SetAtlas(name) elseif fallback then tex:SetTexture(fallback) end
end

-- the game's thin scroll bar, shown only when the content is taller than the view
local function scroller(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local body = CreateFrame("Frame", nil, sf)
  body:SetSize(1, 1)
  sf:SetScrollChild(body)
  local ok, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
  if ok and bar and ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 0)
    ScrollUtil.InitScrollFrameWithScrollBar(sf, bar)
  else
    bar = nil
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
      local max = math.max(0, body:GetHeight() - self:GetHeight())
      self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 30)))
    end)
  end
  local function fit()
    local need = body:GetHeight() > sf:GetHeight() + 1
    if bar then bar:SetShown(need) end
    if not need then sf:SetVerticalScroll(0) end
  end
  return sf, body, fit
end

-- the game's own interface sounds, played where its gossip and vendor windows play them
local function sound(key)
  if SOUNDKIT and SOUNDKIT[key] then PlaySound(SOUNDKIT[key]) end
end

local function ink(fs, soft)
  local c = soft and INK_SOFT or INK
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetShadowColor(0, 0, 0, 0)
  return fs
end

local function copyBox(parent, value, width, onParchment)
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  eb:SetSize(width, 20)
  eb:SetAutoFocus(false)
  eb:SetText(value)
  eb:SetCursorPosition(0)
  local hint = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("LEFT", eb, "RIGHT", 8, 0)
  hint:SetText(IsMacClient() and L["Press Cmd+C to copy"] or L["Press Ctrl+C to copy"])
  if onParchment then ink(hint, true) end
  hint:Hide()
  eb.hint = hint
  -- (selected again on the next frame: a selection made while a click is still being handled shows,
  -- but doesn't take for copying)
  eb:SetScript("OnEditFocusGained", function(self)
    self:HighlightText()
    hint:Show()
    C_Timer.After(0, function() if self:HasFocus() then self:HighlightText() end end)
  end)
  eb:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) self:SetCursorPosition(0) hint:Hide() end)
  -- (read only: typing puts the link back, still selected)
  eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(value) self:HighlightText() end end)
  eb:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  eb:SetScript("OnEscapePressed", eb.ClearFocus)
  eb:SetScript("OnEnterPressed", eb.ClearFocus)
  return eb
end

local function button(parent, text, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function questText(parent, soft)
  local fs = ink(parent:CreateFontString(nil, "ARTWORK", "QuestFont"), soft)
  fs:SetJustifyH("LEFT")
  fs:SetSpacing(3)
  return fs
end

-- one gossip line: the icon on the left, dark quest text, the game's quest-title highlight
local function gossipOption(parent, icon, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(20)
  b.Icon = b:CreateTexture(nil, "ARTWORK")
  b.Icon:SetSize(16, 16)
  b.Icon:SetPoint("LEFT", 2, 0)
  b.Icon:SetTexture(icon)
  b.Text = b:CreateFontString(nil, "ARTWORK", "QuestFontLeft")
  b.Text:SetPoint("LEFT", b.Icon, "RIGHT", 6, 0)
  b.Text:SetPoint("RIGHT", -4, 0)
  b.Text:SetJustifyH("LEFT")
  ink(b.Text)
  b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  b:SetScript("OnClick", onClick)
  return b
end

-- ---------------------------------------------------------------------------------------------
-- About
-- a parchment page filling a top tab; withName puts Ozwald's name on it like a quest's title.
-- Returns the area inside the margins
local function parchmentPage(parent, withName)
  local g = CreateFrame("Frame", nil, parent)
  g:SetAllPoints()
  local bg = g:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  setAtlasOr(bg, "questbg-parchment", "Interface\\QuestFrame\\QuestBG")
  local inner = CreateFrame("Frame", nil, g)
  inner:SetPoint("TOPLEFT", PAD, withName and -50 or -18)
  inner:SetPoint("BOTTOMRIGHT", -PAD, 16)
  if withName then
    local name = g:CreateFontString(nil, "ARTWORK", "QuestTitleFont")
    name:SetPoint("TOPLEFT", PAD, -18)
    name:SetText("Ozwald Tinker")
    local guild = ink(g:CreateFontString(nil, "ARTWORK", "QuestFont"), true)
    guild:SetPoint("LEFT", name, "RIGHT", 8, 0)
    guild:SetText("<HealKit>")
  end
  return inner
end

-- the workshop behind a whole page: Gnomeregan's machine hall from the game's character creation,
-- cropped to fill the page without stretching, darkened so the text stays readable
local function workshopBackdrop(g)
  local bg = g:CreateTexture(nil, "BACKGROUND")
  bg:SetPoint("TOPLEFT", 4, -4)
  bg:SetPoint("BOTTOMRIGHT", -4, 4)
  local zone = atlas("charactercreate-startingzone-gnome")
  if zone then
    bg:SetTexture(zone.file)
    local l, r, t, b = zone.leftTexCoord, zone.rightTexCoord, zone.topTexCoord, zone.bottomTexCoord
    local imgAspect = (zone.width and zone.height and zone.height > 0) and zone.width / zone.height or 16 / 9
    g:HookScript("OnSizeChanged", function(_, w, h)
      w, h = w - 8, h - 8
      if w <= 0 or h <= 0 then return end
      local pageAspect = w / h
      if pageAspect < imgAspect then
        -- the page is narrower than the picture: full height, the middle of its width
        local keep = pageAspect / imgAspect
        local mid = (l + r) / 2
        bg:SetTexCoord(mid - (r - l) * keep / 2, mid + (r - l) * keep / 2, t, b)
      else
        -- the page is wider: full width, the upper part of the picture (the machines)
        local keep = imgAspect / pageAspect
        bg:SetTexCoord(l, r, t, t + (b - t) * keep)
      end
    end)
  else
    bg:SetColorTexture(0.1, 0.08, 0.06)
  end
  local shade = g:CreateTexture(nil, "BACKGROUND", nil, 1)
  shade:SetAllPoints(bg)
  shade:SetColorTexture(0, 0, 0, 1)
  shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.82), CreateColor(0, 0, 0, 0.55))
end

-- go: { notes, goods, help, thanks } select those tabs; goodsPage and helpPage are their pages
local function buildAbout(content, go)
  -- home: Ozwald, his greeting and his options (each opens its own tab, as a gossip line opens a
  -- vendor's window in the game)
  local home = parchmentPage(content)
  home:SetPoint("BOTTOMRIGHT", -PAD, 16)

  -- Ozwald in the quest giver's portrait frame: the leather backing, his picture, the four
  -- corners, and the stone nameplate under it
  local frame = CreateFrame("Frame", nil, home)
  frame:SetSize(146, 168)
  frame:SetPoint("TOPLEFT")
  local back = frame:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetTexture(PORTRAIT)
  back:SetTexCoord(0.00390625, 0.7734375, 0.00195313, 0.45117188)
  local pic = frame:CreateTexture(nil, "ARTWORK")
  pic:SetPoint("TOPLEFT", 6, -6)
  pic:SetPoint("BOTTOMRIGHT", -6, 6)
  pic:SetTexture(OZWALD)
  pic:SetTexCoord(0.065, 0.935, 0, 1)   -- (the square picture cut to the frame's shape)
  local CORNERS = { { "TOPLEFT", 0.00195313, 0.07421875 }, { "TOPRIGHT", 0.078125, 0.15039063 },
    { "BOTTOMLEFT", 0.15429688, 0.2265625 }, { "BOTTOMRIGHT", 0.23046875, 0.30273438 } }
  for _, c in ipairs(CORNERS) do
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetTexture(PORTRAIT)
    t:SetTexCoord(0.78125, 0.92578125, c[2], c[3])
    t:SetSize(26, 26)
    t:SetPoint(c[1])
  end
  local plate = home:CreateTexture(nil, "ARTWORK")
  plate:SetTexture(PORTRAIT)
  plate:SetTexCoord(0.00390625, 0.78125, 0.45507813, 0.54101563)
  plate:SetSize(150, 33)
  plate:SetPoint("TOP", frame, "BOTTOM", 0, 2)
  local plateName = home:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  plateName:SetPoint("CENTER", plate, "CENTER", 0, 1)
  plateName:SetText("Ozwald Tinker")
  local plateGuild = ink(home:CreateFontString(nil, "ARTWORK", "QuestFont"), true)
  plateGuild:SetPoint("TOP", plate, "BOTTOM", 0, -2)
  plateGuild:SetText("<HealKit>")

  local greet = questText(home)
  greet:SetPoint("TOPLEFT", frame, "TOPRIGHT", 20, -2)
  greet:SetPoint("RIGHT", home, "RIGHT")
  local options = {}

  -- your own work since you installed it, shown like a quest's rewards
  local workTitle = home:CreateFontString(nil, "ARTWORK", "QuestTitleFont")
  workTitle:SetPoint("BOTTOM", home, "BOTTOM", 0, 58)
  local work = {}
  -- (your class's own spells, their icons read from the game: a heal, your buff, your dispel)
  local CLASS_SPELLS = { PRIEST = { 2061, 527 }, DRUID = { 5185, 2782 }, PALADIN = { 635, 4987 }, SHAMAN = { 331, 526 } }
  local _, myClass = UnitClass("player")
  -- (a class with no heal of its own shows only the Quick Buff count, which every class has)
  local healer = CLASS_SPELLS[myClass or ""] ~= nil
  local mine = CLASS_SPELLS[myClass or ""] or CLASS_SPELLS.PRIEST
  local function spellIcon(id, fallback)
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    return tex or ("Interface\\Icons\\" .. fallback)
  end
  local WORK_ICONS = { spellIcon(mine[1], "Spell_Holy_FlashHeal"),
    "Interface\\Icons\\" .. (HK.ClassBuffIcon and HK:ClassBuffIcon() or "Spell_Holy_WordFortitude"),
    spellIcon(mine[2], "Spell_Holy_DispelMagic") }
  for i, icon in ipairs(WORK_ICONS) do
    local f = CreateFrame("Frame", nil, home)
    f:SetSize(166, 42)
    f:SetPoint("BOTTOM", home, "BOTTOM", (i - 2) * 172 + 8, 4)
    local nf = f:CreateTexture(nil, "BACKGROUND")
    nf:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
    nf:SetSize(128, 64)
    nf:SetPoint("LEFT", 30, 0)
    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(38, 38)
    ic:SetPoint("LEFT")
    ic:SetTexture(icon)
    -- (white on the dark name plate, like a quest reward's name)
    f.value = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    -- (the number and its label centered on the plate, which sits a little below the icon's middle)
    f.value:SetPoint("BOTTOMLEFT", ic, "RIGHT", 12, -1)
    f.label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.label:SetTextColor(0.85, 0.85, 0.85)
    f.label:SetPoint("TOPLEFT", ic, "RIGHT", 12, -4)
    work[i] = f
    if not healer and i ~= 2 then f:Hide() end
  end

  -- the goods: laid out like the game's merchant window, on the window's dark background: each ware
  -- in the empty-slot frame with the merchant's label band, its name over up to two lines, and a
  -- no price line (no prices); the game's item tooltip on hover. Then the code
  -- for a phone camera on a parchment card, and the link along the bottom
  workshopBackdrop(go.goodsPage)
  local goods = CreateFrame("Frame", nil, go.goodsPage)
  goods:SetPoint("TOPLEFT", 14, -12)
  goods:SetPoint("BOTTOMRIGHT", -14, 12)
  local intro = goods:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  intro:SetPoint("TOPLEFT")
  intro:SetPoint("TOPRIGHT")
  intro:SetJustifyH("LEFT")
  intro:SetSpacing(3)
  intro:SetText(L["Everything I make is free. If HealKit saved your run, you can buy me something from my merchant window."])

  local goodsBox
  -- (the quality colors, lifted a little: the game's rare blue and epic purple are dark on the black plate)
  local WARES = {
    { L["Coffee"], "INV_Drink_15", { 1, 1, 1 }, L["One more bug fix"], L["Keeps Ozwald awake for one more bug fix."], L["Brewed strong, gnome style."] },
    { L["Mana Potion"], "INV_Potion_76", { 0.12, 1, 0 }, L["An evening of tinkering"], L["Restores Ozwald's mana for an evening of tinkering."], L["Tastes like blueberries and patch notes."] },
    { L["Repair Kit"], "Trade_BlackSmithing", { 0.3, 0.62, 1 }, L["After the wipes"], L["Pays Ozwald's repairs after a night of wipes."], L["Durability: 0 / 100."] },
    { L["Feast"], "INV_Misc_Food_63", { 0.3, 0.62, 1 }, L["Everyone Well Fed"], L["Everyone in the workshop is Well Fed."], L["Feeds all forty, with leftovers."] },
    { L["Flask"], "INV_Potion_97", { 0.76, 0.42, 1 }, L["A whole release"], L["Lasts a whole release, start to finish."], L["Shake well before every release."] },
    -- (the "your price" one is a workshop upgrade, never gold: buying gold breaks the game's rules)
    { L["Workshop Upgrade"], "INV_Misc_Gear_01", { 1, 0.5, 0 }, L["Your own price"], L["Ozwald's workshop grows a new contraption."], L["Some assembly required."] },
  }
  for i, w in ipairs(WARES) do
    -- (the merchant item's own sizes: a 153 x 44 cell, the slot frame 64 wide around a 37 x 38 icon)
    local f = CreateFrame("Button", nil, goods)
    f:SetSize(153, 44)
    f:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 12 + ((i - 1) % 2) * 165, -24 - math.floor((i - 1) / 2) * 56)
    local slot = f:CreateTexture(nil, "BACKGROUND")
    slot:SetTexture("Interface\\Buttons\\UI-EmptySlot")
    slot:SetSize(64, 64)
    slot:SetPoint("TOPLEFT", -13, 13)
    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(37, 38)
    ic:SetPoint("TOPLEFT")
    ic:SetTexture("Interface\\Icons\\" .. w[2])
    local band = f:CreateTexture(nil, "BACKGROUND")
    band:SetTexture("Interface\\MerchantFrame\\UI-Merchant-LabelSlots")
    -- (the band's art leaves room for a price under the name; with no price it's scaled so its
    -- plate is as tall as the icon, top to top)
    band:SetSize(128, 58)
    band:SetPoint("TOPLEFT", ic, "TOPRIGHT", 5, 1)
    -- (a dark backing under the band's see-through plate, so the name reads over the page)
    local backing = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    backing:SetColorTexture(0, 0, 0, 0.7)
    backing:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, -2)
    backing:SetSize(104, 34)
    local name = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    name:SetSize(100, 30)
    name:SetPoint("LEFT", ic, "RIGHT", 9, 0)
    name:SetJustifyH("LEFT")
    name:SetText(w[1])
    name:SetTextColor(w[3][1], w[3][2], w[3][3])
    f:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    f:GetHighlightTexture():SetAllPoints(ic)
    f:SetScript("OnEnter", function(self)
      -- (beside the icon, as the game's merchant shows it, not past the whole cell)
      GameTooltip:SetOwner(self, "ANCHOR_NONE")
      GameTooltip:SetPoint("TOPLEFT", ic, "TOPRIGHT", 4, 0)
      GameTooltip:AddLine(w[1], w[3][1], w[3][2], w[3][3])
      GameTooltip:AddLine((L["Use: %s"]):format(w[5]), 0.12, 1, 0, true)
      GameTooltip:AddLine('"' .. w[6] .. '"', 1, 0.82, 0, true)
      GameTooltip:AddLine((L["On Ozwald's merchant window at %s"]):format(TIP), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    f:SetScript("OnClick", function()
      if not goodsBox then return end
      -- (after the click is done, so the selection takes for copying)
      C_Timer.After(0, function() goodsBox:SetFocus() goodsBox:HighlightText() end)
    end)
  end

  -- on your phone: the code printed on a parchment card (dark ink needs a light page)
  local card = CreateFrame("Frame", nil, goods)
  card:SetSize(196, 218)
  card:SetPoint("TOPRIGHT", intro, "BOTTOMRIGHT", -4, -16)
  local cardBg = card:CreateTexture(nil, "BACKGROUND")
  cardBg:SetAllPoints()
  setAtlasOr(cardBg, "questbg-parchment", "Interface\\QuestFrame\\QuestBG")
  local codeFrame = CreateFrame("Frame", nil, card)
  codeFrame:SetSize(176, 176)
  codeFrame:SetPoint("TOP", 0, -8)
  local address = ink(card:CreateFontString(nil, "ARTWORK", "QuestFont"))
  address:SetPoint("TOP", codeFrame, "BOTTOM", 0, -4)
  address:SetText(TIP)
  local code = codeFrame:CreateTexture(nil, "ARTWORK")
  code:SetAllPoints()
  code:SetTexture("Interface\\AddOns\\HealKit\\Media\\TipCode")
  code:SetTexCoord(0, CODE_USED, 0, CODE_USED)
  local codeText = goods:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  codeText:SetPoint("TOP", card, "BOTTOM", 0, -8)
  codeText:SetText(L["Point your pocket gizmo at it."])
  codeText:SetWidth(230)

  -- the Thanks page: where a tip shows
  local thanksHead = goods:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  thanksHead:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -24 - 3 * 56 - 8)
  thanksHead:SetText(L["Your name on the Thanks page"])
  local thanksText = goods:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  thanksText:SetPoint("TOPLEFT", thanksHead, "BOTTOMLEFT", 0, -6)
  thanksText:SetWidth(320)
  thanksText:SetJustifyH("LEFT")
  thanksText:SetSpacing(2)
  thanksText:SetText(L["Every tip makes you Exalted with HealKit. Choose to be listed when you tip, and your name joins the others."])
  local toThanks = button(goods, L["See the Thanks page"], 160, function() sound("IG_MAINMENU_OPTION_CHECKBOX_ON") go.thanks() end)
  toThanks:SetPoint("TOPLEFT", thanksText, "BOTTOMLEFT", 0, -8)

  -- on this computer: the link, along the bottom
  goodsBox = copyBox(goods, TIP, 150)
  goodsBox:SetPoint("BOTTOMLEFT", 6, 6)
  local pcText = goods:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  pcText:SetPoint("BOTTOMLEFT", goodsBox, "TOPLEFT", -6, 6)
  pcText:SetText(L["Or type it on your clackety contraption:"])

  -- help: the three steps to send a problem (HealKit Debug floats on its own while you play), whether
  -- it's recording, the Discord and what each channel is for, and the settings search
  local help = parchmentPage(go.helpPage, true)
  local big = select(1, QuestFont:GetFont())
  local htext = questText(help)
  htext:SetFont(big, 15, "")
  htext:SetPoint("TOPLEFT")
  htext:SetPoint("TOPRIGHT")
  htext:SetText(L["Something not working? Here's how to send it to me, with everything I need to fix it."])
  local STEPS = {
    L["Open HealKit Debug and press Start recording."],
    L["Play until it happens. Press Take a screenshot when you see it."],
    L["Press Copy report, then start a new post in the Bugs forum on the Discord and paste it."],
    L["Drag your screenshots into the post too. They don't upload by themselves. You'll find them in:"],
  }
  local prev = htext
  for i, text in ipairs(STEPS) do
    local num = help:CreateFontString(nil, "ARTWORK", "QuestTitleFont")
    num:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and 0 or -26, i == 1 and -16 or -10)
    num:SetWidth(20)
    num:SetJustifyH("LEFT")
    num:SetText(i .. ".")
    local line = questText(help)
    line:SetPoint("TOPLEFT", num, "TOPLEFT", 26, -2)
    line:SetPoint("RIGHT", help, "RIGHT")
    line:SetText(text)
    prev = line
  end
  local folder = questText(help, true)
  folder:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -3)
  folder:SetPoint("RIGHT", help, "RIGHT")
  folder:SetText(HK.ScreenshotFolder and HK:ScreenshotFolder() or "")
  local rec = button(help, L["Open HealKit Debug"], 170, function() if HK.DebugCommand then HK:DebugCommand("") end end)
  rec:SetPoint("TOPLEFT", folder, "BOTTOMLEFT", -26, -14)
  local recState = questText(help, true)
  recState:SetPoint("LEFT", rec, "RIGHT", 12, 0)

  local discordHead = help:CreateFontString(nil, "ARTWORK", "QuestTitleFont")
  discordHead:SetPoint("TOPLEFT", rec, "BOTTOMLEFT", 0, -24)
  discordHead:SetText(L["On the Discord"])
  local dbox = copyBox(help, DISCORD, 170, true)
  dbox:SetPoint("LEFT", discordHead, "RIGHT", 16, 0)
  -- (the server as it is: help is a chat channel, Bugs and Ideas are forums with one post per topic)
  -- (whole lines: the channels keep their Discord names in every language, the tab's "Help" doesn't)
  local CHANNELS = {
    L["Help: ask how to set something up"],
    L["Bugs forum: one post per problem"],
    L["Ideas forum: suggest a feature, or vote for one with a +"],
    L["Healer talk: chat with other healers"],
  }
  prev = discordHead
  for i, c in ipairs(CHANNELS) do
    local line = questText(help)
    line:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -10 or -6)
    line:SetText(c)
    prev = line
  end
  local search = questText(help, true)
  search:SetPoint("BOTTOMLEFT")
  search:SetPoint("BOTTOMRIGHT")
  search:SetText(L["Looking for a setting? Type what you want in the search box at the top right of this window."])

  -- whether it's recording, kept current while the page is open
  local since = 0
  help:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < 0.5 then return end
    since = 0
    local on = HK.DebugRecording and HK:DebugRecording()
    recState:SetText(on and L["HealKit Debug is recording."] or L["HealKit Debug isn't recording."])
  end)

  local defs = {
    { key = "news", icon = ICON.chat, run = function() sound("IG_QUEST_LIST_SELECT") go.notes() end },
    { key = "help", icon = ICON.book, text = L["I found a problem."], run = function() sound("IG_QUEST_LIST_SELECT") go.help() end },
    -- (the goods open like a vendor's window)
    { key = "goods", icon = ICON.vendor, text = L["Let me browse your goods."], run = function() sound("IG_CHARACTER_INFO_OPEN") go.goods() end },
    { key = "thanks", icon = ICON.scroll, text = L["Who helps you build it?"], run = function() sound("IG_QUEST_LIST_SELECT") go.thanks() end },
  }
  for i, d in ipairs(defs) do
    local b = gossipOption(home, d.icon, d.run)
    b:SetPoint("TOPLEFT", greet, "BOTTOMLEFT", -2, -16 - (i - 1) * 22)
    b:SetPoint("RIGHT", home, "RIGHT")
    if d.text then b.Text:SetText(d.text) end
    options[d.key] = b
  end

  local function greeting()
    local who = UnitName("player") or ""
    local hello = exalted() and L["Ah, %s! Good to see you back at the workshop, friend."] or L["Well met, %s!"]
    greet:SetText(table.concat({ hello:format(who),
      L["I'm Ozwald, a gnome priest on a US RP-PvE realm. Say hi if you see me around!"],
      L["I have been at 300 in Engineering for 15 years, and I spend my evenings at the workbench on HealKit: drawing up new schematics, tinkering with its design, making it lighter and faster, and reading every message you send."],
      L["What can I do for you?"] }, "\n\n"))
    local l = HK.Ledger and HK.Ledger() or { heals = 0, res = 0, bosses = 0, since = time() }
    local since = longDate(l.since or time())
    workTitle:SetText((healer and L["Your healing with HealKit since %s"] or L["With HealKit since %s"]):format(since))
    local vals = { { l.heals, L["heals cast"] }, { l.buffs or 0, L["buffs given"] }, { l.dispels or 0, L["debuffs removed"] } }
    for i, v in ipairs(vals) do
      work[i].value:SetText(BreakUpLargeNumbers(v[1]))
      work[i].label:SetText(v[2])
    end
  end

  local function refresh()
    greeting()
    local new = isNew()
    local news = options.news
    news.Icon:SetTexture(new and ICON.quest or ICON.chat)
    news.Text:SetText((L["What's new in %s?"]):format(new and data().feature or data().version))
    -- a waiting quest shines: the game's quest highlight pulsing slowly behind it, the text in warm amber
    if not news.shine then
      -- (the game's quest highlight, fading out from the "!" toward the end of the line)
      news.shine = news:CreateTexture(nil, "BACKGROUND")
      news.shine:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
      news.shine:SetBlendMode("ADD")
      news.shine:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
      news.shine:SetPoint("TOPLEFT", -2, 1)
      news.shine:SetPoint("BOTTOMRIGHT", 2, -1)
      news.pulse = news.shine:CreateAnimationGroup()
      news.pulse:SetLooping("BOUNCE")
      local a = news.pulse:CreateAnimation("Alpha")
      a:SetFromAlpha(0.25)
      a:SetToAlpha(0.8)
      a:SetDuration(1.6)
      a:SetSmoothing("IN_OUT")
    end
    news.shine:SetShown(new)
    if new then
      news.pulse:Play()
      news.Text:SetTextColor(0.55, 0.22, 0)
    else
      news.pulse:Stop()
      ink(news.Text)
    end
  end

  -- the counts follow your casts while the page is open
  HK.AboutLedgerChanged = function() if home:IsVisible() then greeting() end end

  return { show = refresh, refresh = refresh }
end

-- ---------------------------------------------------------------------------------------------
-- Patch notes: one release at a time, written like the rest of the window (white text, gold
-- headings). The spellbook's page arrows step to an older or newer release; the menu between them
-- jumps to any release.
local PAGE = "Interface\\Buttons\\UI-SpellbookIcon-%sPage-%s"

local function pageArrow(parent, dir, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(28, 28)
  b:SetNormalTexture(PAGE:format(dir, "Up"))
  b:SetPushedTexture(PAGE:format(dir, "Down"))
  b:SetDisabledTexture(PAGE:format(dir, "Disabled"))
  b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  b:SetScript("OnClick", function() sound("IG_ABILITY_PAGE_TURN") onClick() end)
  return b
end

local function buildNotes(content)
  local idx = 1
  local function title(r) return ("HealKit %s  %s  %s"):format(r.version, HK.DOT, shortDate(r.day)) end
  local layout
  -- (the page arrows sit under the notes, the release menu on top)
  local older = pageArrow(content, "Prev", function() idx = idx + 1 layout() end)
  older:SetPoint("BOTTOMLEFT", 10, 44)
  local newer = pageArrow(content, "Next", function() idx = idx - 1 layout() end)
  newer:SetPoint("BOTTOMRIGHT", -10, 44)
  local pageText = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  pageText:SetPoint("BOTTOM", 0, 53)
  local olderText = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  olderText:SetPoint("LEFT", older, "RIGHT", 2, 0)
  olderText:SetText(L["Older"])
  local newerText = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  newerText:SetPoint("RIGHT", newer, "LEFT", -2, 0)
  newerText:SetText(L["Newer"])
  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, content, "WowStyle1DropdownTemplate")
  if ok and dd and dd.SetupMenu then
    dd:SetWidth(220)
    dd:SetPoint("TOP", 0, -10)
    dd:SetupMenu(function(_, root)
      if root.SetScrollMode then root:SetScrollMode(360) end
      for n, r in ipairs(data().notes) do
        root:CreateRadio(title(r), function() return idx == n end, function() idx = n layout() end)
      end
    end)
  else
    dd = nil
  end

  local sf, body, fit = scroller(content)
  sf:SetPoint("TOPLEFT", 16, -46)
  sf:SetPoint("BOTTOMRIGHT", -26, 80)
  local strings, bullets = {}, {}
  -- "Show me": a line that names a setting links to it, the way a search result does
  local links, LINK_W = {}, 70
  local function link(i)
    local b = links[i]
    if b then return b end
    b = CreateFrame("Button", nil, body)
    b:SetSize(LINK_W, 16)
    b.text = b:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    b.text:SetPoint("RIGHT")
    b.text:SetText(L["Show me"] .. " |TInterface\\ChatFrame\\ChatFrameExpandArrow:10:10|t")
    b:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0) end)
    b:SetScript("OnClick", function(self)
      sound("IG_MAINMENU_OPTION")
      if HK.SearchGo and self.entry then HK.SearchGo(self.entry) end
    end)
    links[i] = b
    return b
  end
  layout = function()
    local all = data().notes
    if #all == 0 then return end
    idx = math.max(1, math.min(idx, #all))
    older:SetEnabled(idx < #all)
    newer:SetEnabled(idx > 1)
    olderText:SetTextColor(idx < #all and 1 or 0.5, idx < #all and 0.82 or 0.5, idx < #all and 0 or 0.5)
    newerText:SetTextColor(idx > 1 and 1 or 0.5, idx > 1 and 0.82 or 0.5, idx > 1 and 0 or 0.5)
    if dd and dd.GenerateMenu then dd:GenerateMenu() end
    pageText:SetText((L["%d of %d"]):format(#all - idx + 1, #all))
    local r = all[idx]
    local w = math.max(sf:GetWidth() - 4, 200)
    body:SetWidth(w)
    for _, fs in ipairs(strings) do fs:Hide() end
    for _, b in ipairs(links) do b:Hide() end
    for _, d in ipairs(bullets) do d:Hide() end
    local y, n, nl, nb = 0, 0, 0, 0
    -- (lines a little apart, a clear gap between items, and a hanging bullet so wrapped lines line
    -- up with the text instead of running under the bullet)
    local function add(font, text, gap, indent, findSetting, bulleted, after)
      local entry = findSetting and HK.SearchFind and HK.SearchFind(text)
      n = n + 1
      local fs = strings[n]
      if not fs then
        fs = body:CreateFontString(nil, "ARTWORK")
        fs:SetJustifyH("LEFT")
        fs:SetSpacing(4)
        strings[n] = fs
      end
      fs:SetFontObject(font)
      fs:SetWidth(w - (indent or 0) - (entry and LINK_W + 8 or 0))
      fs:SetText(HK.DOT == "-" and (text:gsub("\194\183", "-")) or text) -- (a dot in an old patch note too)
      y = y - (gap or 0)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", indent or 0, y)
      fs:Show()
      if bulleted then
        nb = nb + 1
        local d = bullets[nb]
        if not d then
          d = body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
          d:SetText("•")
          bullets[nb] = d
        end
        d:ClearAllPoints()
        d:SetPoint("TOPRIGHT", fs, "TOPLEFT", -6, 0)
        d:Show()
      end
      if entry then
        nl = nl + 1
        local b = link(nl)
        b.entry = entry
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y + 1)
        b:Show()
      end
      y = y - fs:GetStringHeight() - (after or 6)
    end
    add(GameFontNormalHuge or GameFontNormalLarge, "HealKit " .. r.version)
    add(GameFontHighlight, shortDate(r.day), 0, nil, nil, nil, 8)
    for _, l in ipairs(r.lines) do
      if l[1] == "head" then add(GameFontNormal, l[2], 12, nil, nil, nil, 6)
      elseif l[1] == "item" then add(GameFontHighlight, l[2], 0, 16, true, true, 10)
      else add(GameFontHighlight, l[2], 2, nil, nil, nil, 6) end
    end
    body:SetHeight(math.max(-y, 1))
    fit()
    sf:SetVerticalScroll(0)
  end
  local box = copyBox(content, TIP, 130)
  box:SetPoint("BOTTOMRIGHT", -14, 12)
  -- (at the window's edge: the copy hint shows above the box)
  box.hint:ClearAllPoints()
  box.hint:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 0, 4)
  local line = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  line:SetText(L["Patched almost every day by one gnome, fueled by coffee:"])
  line:SetJustifyH("LEFT")
  line:SetPoint("LEFT", content, "BOTTOMLEFT", 16, 22)
  line:SetPoint("RIGHT", box, "LEFT", -12, 0)
  return { show = function()
    if isNew() then
      -- (the marked release, which may be older than the latest plain fix)
      idx = 1
      for n, r in ipairs(data().notes) do if r.version == data().feature then idx = n break end end
      markSeen()
      if HK.RefreshAboutBadge then HK.RefreshAboutBadge() end
    end
    layout()
    C_Timer.After(0, layout)
  end }
end

-- ---------------------------------------------------------------------------------------------
-- Ozwald's letter to a listed tipper: the game's open-mail window, on its default letter paper
local letter
function HK.ShowLetter()
  if not letter then
    local f = CreateFrame("Frame", "HealKitLetter", UIParent, "ButtonFrameTemplate")
    f:SetSize(384, 440)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.onCloseCallback = function() f:Hide() return false end
    if f.SetTitle then f:SetTitle(L["A letter from Ozwald"]) end
    if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\Icons\\INV_Letter_15") end
    tinsert(UISpecialFrames, "HealKitLetter")

    -- the sender and subject lines, as an opened letter shows them
    local from = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    from:SetPoint("TOPLEFT", 70, -32)
    from:SetText(L["From:"] .. " |cffffffffOzwald Tinker|r")
    local subj = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    subj:SetPoint("TOPLEFT", from, "BOTTOMLEFT", 0, -4)
    subj:SetText(L["Subject:"] .. " |cffffffff" .. L["Your name on the wall"] .. "|r")

    local inset = f.Inset or f
    if f.Inset then
      f.Inset:ClearAllPoints()
      f.Inset:SetPoint("TOPLEFT", 4, -66)
      f.Inset:SetPoint("BOTTOMRIGHT", -6, 30)
    end
    local paperL = inset:CreateTexture(nil, "ARTWORK")
    paperL:SetTexture("Interface\\Stationery\\StationeryTest1")
    paperL:SetPoint("TOPLEFT", 3, -3)
    paperL:SetPoint("BOTTOMLEFT", 3, 3)
    local paperR = inset:CreateTexture(nil, "ARTWORK")
    paperR:SetTexture("Interface\\Stationery\\StationeryTest2")
    paperR:SetPoint("TOPRIGHT", -3, -3)
    paperR:SetPoint("BOTTOMRIGHT", -3, 3)
    -- (the paper is 256 + 64 wide: the two pieces keep that split across the inset)
    local function fitPaper()
      local w = inset:GetWidth() - 6
      if w > 0 then paperL:SetWidth(w * 0.8) paperR:SetWidth(w * 0.2) end
    end
    inset:HookScript("OnSizeChanged", fitPaper)
    fitPaper()

    local body = inset:CreateFontString(nil, "OVERLAY", "MailTextFontNormal")
    body:SetPoint("TOPLEFT", 22, -20)
    body:SetPoint("TOPRIGHT", -34, -20)
    body:SetJustifyH("LEFT")
    body:SetSpacing(3)
    f.body = body

    local ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    ok:SetSize(160, 22)
    ok:SetPoint("BOTTOMRIGHT", -8, 5)
    -- (it answers the letter's "come see it": HealKit opens on the Thanks page)
    ok:SetText(L["Show me the wall"])
    ok:SetScript("OnClick", function()
      f:Hide()
      HK:ShowConfigTab(5)
      if HK.AboutSelect then HK.AboutSelect(5) end
    end)
    letter = f
  end
  letter.body:SetText(table.concat({
    (L["Dear %s,"]):format(UnitName("player") or ""),
    L["Thank you for keeping the lamps lit in my workshop. Every coffee means another evening at the workbench, and every evening ends up in a HealKit update."],
    L["Your name hangs on my workshop wall now, on a brass plate I bolted up myself with my favorite wrench. Come see it anytime on the Thanks page."],
    L["May your mana never run dry,"] .. "\n" .. "Ozwald",
  }, "\n\n"))
  sound("IG_SPELLBOOK_OPEN")
  letter:Show()
  -- in front of the HealKit window, which the click on the plaque has just brought forward
  letter:Raise()
end

-- ---------------------------------------------------------------------------------------------
-- Thanks
local function buildThanks(content)
  local g = CreateFrame("Frame", nil, content)
  g:SetAllPoints()
  workshopBackdrop(g)

  -- the top of the page holds the title and the numbers
  local BANNER_H = 96
  local banner = CreateFrame("Frame", nil, g)
  banner:SetPoint("TOPLEFT", 4, -4)
  banner:SetPoint("TOPRIGHT", -4, -4)
  banner:SetHeight(BANNER_H)

  -- light text on the dark workshop
  local function lit(fs)
    fs:SetTextColor(0.96, 0.9, 0.76)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    return fs
  end

  local title = g:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", banner, "TOP", 0, -12)
  title:SetText(L["Friends of the Workshop"])

  -- HealKit's numbers, on the same plates as Your work on About
  local plates = {}
  -- workshop things: the gears of each update, the chests shipped out, the engineer's blueprint
  local ICONS = { "Interface\\Icons\\INV_Gizmo_02", "Interface\\Icons\\INV_Box_02", "Interface\\Icons\\Ability_Siege_Engineer_Pattern_Recognition" }
  for i, icon in ipairs(ICONS) do
    local f = CreateFrame("Frame", nil, g)
    f:SetSize(166, 42)
    f:SetPoint("TOP", title, "BOTTOM", (i - 2) * 172 + 8, -14)
    local nf = f:CreateTexture(nil, "BACKGROUND")
    nf:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
    nf:SetSize(128, 64)
    nf:SetPoint("LEFT", 30, 0)
    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(38, 38)
    ic:SetPoint("LEFT")
    ic:SetTexture(icon)
    f.value = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    -- (the number and its label centered on the plate, which sits a little below the icon's middle)
    f.value:SetPoint("BOTTOMLEFT", ic, "RIGHT", 12, -1)
    f.label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.label:SetTextColor(0.85, 0.85, 0.85)
    f.label:SetPoint("TOPLEFT", ic, "RIGHT", 12, -4)
    plates[i] = f
  end

  -- Ozwald's note, as quest text
  -- (the page's own text size, not the larger quest font)
  local note = questText(g)
  note:SetFontObject("GameFontHighlight")
  note:SetSpacing(3)
  lit(note)
  -- (lined up with the numbers above and the wall's heading below)
  note:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", PAD + 8, -6)
  note:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", -PAD - 8, -6)

  -- the names' corner of the workshop: Mechagon's riveted brass frame over a light shadow, so the
  -- workshop stays visible behind the names
  local wall = CreateFrame("Frame", nil, g)
  wall:SetPoint("TOPLEFT", note, "BOTTOMLEFT", -22, -14)
  wall:SetPoint("BOTTOMRIGHT", -PAD + 8, 44)
  local dim = wall:CreateTexture(nil, "BACKGROUND")
  dim:SetPoint("TOPLEFT", 6, -6)
  dim:SetPoint("BOTTOMRIGHT", -6, 6)
  dim:SetColorTexture(0, 0, 0, 0.35)
  -- (the brass frame drawn at 40%: its pieces are made for a whole window)
  local FRAME_SCALE = 0.4
  local rim = CreateFrame("Frame", nil, wall)
  rim:SetScale(FRAME_SCALE)
  rim:SetPoint("TOPLEFT")
  rim:SetPoint("BOTTOMRIGHT")
  rim:SetFrameLevel(wall:GetFrameLevel() + 5)
  if NineSliceUtil and atlas("UI-Frame-Mechagon-Corner") then
    pcall(NineSliceUtil.ApplyLayout, rim, {
      TopLeftCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      TopRightCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      BottomLeftCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      BottomRightCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      TopEdge = { atlas = "_UI-Frame-Mechagon-TileTop" },
      BottomEdge = { atlas = "_UI-Frame-Mechagon-TileBottom" },
      LeftEdge = { atlas = "!UI-Frame-Mechagon-TileLeft" },
      RightEdge = { atlas = "!UI-Frame-Mechagon-TileRight" },
    })
  end

  local head = wall:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  -- the heading, the name plate and the wrench share one row, centered on the same line
  head:SetPoint("LEFT", wall, "TOPLEFT", 22, -22)
  head:SetText(L["Exalted with HealKit"])

  -- Ozwald's favorite wrench, on its nail at the top right of the wall
  local wrench = CreateFrame("Frame", nil, wall)
  wrench:SetSize(46, 46)
  wrench:SetPoint("RIGHT", wall, "TOPRIGHT", -18, -22)
  wrench:SetFrameLevel(rim:GetFrameLevel() + 1)
  -- a warm golden glow behind it: the one tool on the wall that is special
  local glow = wrench:CreateTexture(nil, "BACKGROUND")
  glow:SetPoint("CENTER")
  glow:SetSize(78, 78)
  glow:SetTexture("Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64")
  glow:SetBlendMode("ADD")
  glow:SetVertexColor(1, 0.75, 0.3, 0.55)
  local wt = wrench:CreateTexture(nil, "ARTWORK")
  wt:SetAllPoints()
  -- (the crosshair version of the wrench: the same art as the cursor, without its pointer tip)
  if atlas("crosshair_engineerskin_128") then
    wt:SetAtlas("crosshair_engineerskin_128")
    -- polished brass instead of plain steel
    wt:SetVertexColor(1, 0.84, 0.5)
  else
    wt:SetTexture("Interface\\Icons\\INV_Misc_Wrench_01")
  end
  wrench:EnableMouse(true)
  wrench:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Ozwald's favorite wrench"], 1, 1, 1)
    GameTooltip:AddLine(L["It has tightened every bolt in HealKit."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  wrench:SetScript("OnLeave", GameTooltip_Hide)

  -- a listed tipper's own name, on a brass plate hung right beside the wrench on the heading's row
  -- (the coffee ask at the foot of the page gives way to it); it opens and closes Ozwald's letter
  local plaque = CreateFrame("Button", nil, wall)
  plaque:SetSize(176, 50)
  plaque:SetPoint("RIGHT", wrench, "LEFT", -2, 0)
  plaque:SetFrameLevel(rim:GetFrameLevel() + 1)
  local pt = plaque:CreateTexture(nil, "ARTWORK")
  pt:SetAllPoints()
  setAtlasOr(pt, "UI-Frame-Mechagon-Ribbon")
  plaque.name = plaque:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  -- just the name: the tooltip says what the plate does
  plaque.name:SetPoint("CENTER", 0, 1)
  plaque:SetHighlightAtlas("UI-Frame-Mechagon-Ribbon", "ADD")
  plaque:GetHighlightTexture():SetAlpha(0.25)
  -- a second click puts the letter away again
  plaque:SetScript("OnClick", function()
    if HealKitLetter and HealKitLetter:IsShown() then sound("IG_SPELLBOOK_CLOSE") HealKitLetter:Hide() else HK.ShowLetter() end
  end)
  -- the same tooltip as every name on the wall, with the letter under it
  plaque:SetScript("OnEnter", function(self)
    local r = self.row or {}
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:SetPoint("BOTTOM", self, "TOP", 0, 2)
    GameTooltip:SetText(r[1] or L["Your name on the wall"], 1, 1, 1)
    if (r[4] or "") ~= "" then GameTooltip:AddLine((L["Exalted with HealKit since %s"]):format(shortDate(r[4]))) end
    if (r[2] or 0) > 0 then GameTooltip:AddLine((r[2] == 1 and L["A monthly tip, %d month so far"] or L["A monthly tip, %d months so far"]):format(r[2]), nil, nil, nil, true) end
    -- (every supporter sees it on their own plate)
    GameTooltip:AddLine(L["(Ozwald's favorite, but don't tell the others)"], 0.6, 0.8, 1, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click to read Ozwald's letter again."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  plaque:SetScript("OnLeave", GameTooltip_Hide)
  plaque:Hide()

  -- the supporters, in columns like a book's credits
  local sf, body, fit = scroller(wall)
  sf:SetPoint("TOPLEFT", 22, -54)
  -- (the tags end where the wrench ends)
  sf:SetPoint("BOTTOMRIGHT", -18, 18)
  local empty = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  empty:SetPoint("TOPLEFT")
  empty:SetText(L["No names yet. Yours could be the first."])
  local names = {}
  local COLS, ROW_H = 3, 25
  -- (pale gold, as if engraved in the brass)
  local function engrave(fs) fs:SetTextColor(1, 0.87, 0.6) fs:SetShadowColor(0, 0, 0, 1) fs:SetShadowOffset(1, -1) end

  local line = lit(questText(g))
  line:SetText(L["Want your name here?"])
  line:SetPoint("BOTTOMLEFT", PAD, 18)
  local toCoffee = button(g, L["Buy Ozwald a coffee"], 170, function() sound("IG_CHARACTER_INFO_OPEN") if HK.AboutSelect then HK.AboutSelect(4) end end)
  toCoffee:SetPoint("LEFT", line, "RIGHT", 12, 0)

  -- the tips that left no name: a few words for them all, then one gear each in a machine that
  -- turns while the page is open
  local gearHead = body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  gearHead:SetJustifyH("LEFT")
  local gearText = body:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  gearText:SetJustifyH("LEFT")
  gearText:SetSpacing(2)
  engrave(gearText)
  gearText:SetText(L["Each gear is a coffee from one of you. You chose not to leave a name, but the workshop runs on you all the same. Thank you!"])
  local machine = CreateFrame("Frame", nil, body)
  local gears, cogs = {}, {}
  -- Tinker Town's great gear from Ironforge: half a gear on black, drawn twice (the second half turned
  -- round) and added onto the wall, so the black disappears and the gold glows. Each half fills a whole
  -- square centered on the gear, the other half of the square past the image's edge (drawn as nothing),
  -- so both turn round the gear's middle. Eight teeth, the first 10 degrees above the right; tips at the
  -- image's edge, gaps 217 of its 256 pixels out.
  -- (world\\khazmodan\\ironforge\\passivedoodads\\gnomearea\\gnomegearfront.blp, by its file number)
  local TINKER = 203163
  local TEETH, TIP, OFFSET = 8, 0.5, -math.rad(10)
  -- (dimmed into the workshop, at full glow under the mouse)
  local GEAR_DIM = 0.55

  local function passerBy(g)
    return (L["A %s %s"]):format(L[g[1]], L[g[2]])
  end
  local function gearTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:SetPoint("BOTTOM", self, "TOP", 0, 2)
    local word = passerBy(self.row)
    GameTooltip:SetText(word:sub(1, 1):upper() .. word:sub(2), 1, 1, 1)
    GameTooltip:AddLine((L["Added a gear on %s"]):format(shortDate(self.row[3])), 1, 1, 1)
    GameTooltip:AddLine(L["\"Thanks for keeping the workshop running!\""], nil, nil, nil, true)
    GameTooltip:Show()
  end

  -- the gears packed in a rectangle, one gear per square of a grid (the last column only as full as
  -- it needs to be), and the chain winding through every square like a maze: each gear touches the one
  -- before it, so neighbours on the grid always turn opposite ways. The maze starts as columns going
  -- down and up in turn, then gets its ends bitten back many times over (each bite keeps it one
  -- unbroken path); the same tips always give the same maze.
  -- (x right, y down from the machine's top left; size = each gear's square)
  local mazes = {}
  local function maze(rows, cols, last, seed)
    local key = rows .. "x" .. cols .. "+" .. last
    if mazes[key] then return mazes[key] end
    -- (the last column holds "last" squares, at the end its turn down or up reaches from)
    local lastDown = (cols - 1) % 2 == 0
    local function exists(r, c)
      if r < 0 or r >= rows or c < 0 or c >= cols then return false end
      if c < cols - 1 then return true end
      if lastDown then return r < last end
      return r >= rows - last
    end
    local path, at = {}, {}
    for c = 0, cols - 1 do
      for k = 0, rows - 1 do
        local r = c % 2 == 0 and k or rows - 1 - k
        if exists(r, c) then path[#path + 1] = r * cols + c end
      end
    end
    local n = #path
    for i, cell in ipairs(path) do at[cell] = i end
    local function rand()
      seed = (seed * 1103515245 + 12345) % 2147483648
      return seed / 2147483648
    end
    local function flip(i, j)
      while i < j do
        path[i], path[j] = path[j], path[i]
        at[path[i]], at[path[j]] = i, j
        i, j = i + 1, j - 1
      end
    end
    local STEPS = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
    if n > 2 then
      for _ = 1, n * 25 do
        local front = rand() < 0.5
        local cell = path[front and 1 or n]
        local step = STEPS[math.floor(rand() * 4) + 1]
        local r, c = math.floor(cell / cols) + step[1], cell % cols + step[2]
        if exists(r, c) then
          local j = at[r * cols + c]
          if front and j > 2 then flip(1, j - 1) elseif not front and j < n - 1 then flip(j + 1, n) end
        end
      end
    end
    mazes[key] = path
    return path
  end

  -- as big as fits (34 at most), as tall as the free room allows and as wide as it then needs (a row
  -- taller than the room left shrinks too); past the smallest size the wall scrolls
  local function shape(count, width, free)
    local size = 34
    local rows
    while true do
      rows = math.min(count, math.max(1, math.floor(free / size)))
      if (math.ceil(count / rows) * size <= width and rows * size <= free) or size <= 14 then break end
      size = size - 2
    end
    if math.ceil(count / rows) * size > width then rows = math.ceil(count / math.max(1, math.floor(width / size))) end
    local cols = math.ceil(count / rows)
    local path = maze(rows, cols, count - rows * (cols - 1), count * 7919)
    local list = {}
    for i, cell in ipairs(path) do
      local r, c = math.floor(cell / cols), cell % cols
      local g = { x = c * size + size / 2, y = r * size + size / 2, phi = 0 }
      local p = list[i - 1]
      -- (the way from the gear before: right, left, down or up)
      if p then g.phi = g.x > p.x and 0 or g.x < p.x and math.pi or g.y > p.y and math.pi / 2 or -math.pi / 2 end
      list[i] = g
    end
    return list, size
  end

  -- each gear turns the other way from the one before it, set so a tooth always meets a gap
  local turn, speed = 0, 0
  local function draw()
    local a = turn
    for i, g in ipairs(gears) do
      if i > 1 then
        a = g.phi + math.pi - math.pi / TEETH - (a - g.phi)
      end
      -- (screen y points up: a turn that looks clockwise is a negative rotation)
      g.cog.top:SetRotation(-a + OFFSET)
      g.cog.bot:SetRotation(-a + OFFSET)
    end
  end
  machine:SetScript("OnUpdate", function(_, elapsed)
    if speed <= 0 then return end
    -- starts slowly and comes up to speed, like a machine
    speed = math.min(0.5, speed + elapsed * 0.5)
    turn = turn + speed * math.min(elapsed, 0.05)
    draw()
  end)

  local function scaleAnim(ag, from, to, dur)
    local s = ag:CreateAnimation("Scale")
    if s.SetScaleFrom then s:SetScaleFrom(from, from) s:SetScaleTo(to, to) else s:SetFromScale(from, from) s:SetToScale(to, to) end
    s:SetDuration(dur)
    return s
  end
  local function cog(i)
    if cogs[i] then return cogs[i] end
    local c = CreateFrame("Frame", nil, machine)
    c:SetFrameLevel(machine:GetFrameLevel() + 6)
    -- the upper half, then the lower one turned round, meeting across the gear's middle
    c.top = c:CreateTexture(nil, "ARTWORK")
    c.top:SetTexture(TINKER, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    c.top:SetTexCoord(0, 1, 0, 2)
    c.top:SetBlendMode("ADD")
    c.top:SetAllPoints()
    c.bot = c:CreateTexture(nil, "ARTWORK")
    c.bot:SetTexture(TINKER, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    c.bot:SetTexCoord(1, 0, 2, 0)
    c.bot:SetBlendMode("ADD")
    c.bot:SetAllPoints()
    c.pop = c:CreateAnimationGroup()
    scaleAnim(c.pop, 0.1, 1, 0.25)
    c:EnableMouse(true)
    -- (a gear brightens under the mouse)
    c:SetScript("OnEnter", function(self)
      self.top:SetAlpha(1)
      self.bot:SetAlpha(1)
      gearTip(self)
    end)
    c:SetScript("OnLeave", function(self)
      self.top:SetAlpha(GEAR_DIM)
      self.bot:SetAlpha(GEAR_DIM)
      GameTooltip:Hide()
    end)
    cogs[i] = c
    return c
  end

  -- the gears snap in one after another along the chain, then the machine starts
  local startId = 0
  local function startUp()
    startId = startId + 1
    local id = startId
    speed, turn = 0, 0
    if #gears == 0 then return end
    draw()
    local step = math.max(0.012, math.min(0.06, 0.9 / #gears))
    local t = 0.15
    for _, g in ipairs(gears) do
      local c = g.cog
      c:SetAlpha(0)
      t = t + step
      C_Timer.After(t, function()
        if id ~= startId then return end
        c:SetAlpha(1)
        c.pop:Play()
      end)
    end
    C_Timer.After(t + 0.3, function() if id == startId then speed = 0.01 end end)
  end

  -- the machine's housing round the gears: Mechagon's dark metal mesh, a thin brass rim like the
  -- wall's, and a hex bolt in each corner
  local HOUSING_PAD = 9
  local housing = CreateFrame("Frame", nil, machine)
  housing:SetFrameLevel(machine:GetFrameLevel())
  local mesh = housing:CreateTexture(nil, "BACKGROUND")
  mesh:SetPoint("TOPLEFT", 3, -3)
  mesh:SetPoint("BOTTOMRIGHT", -3, 3)
  if atlas("UI-Frame-Mechagon-BackgroundTile") then
    -- (the mesh's own file, repeated at half size)
    mesh:SetTexture(3025300, "REPEAT", "REPEAT")
  else
    mesh:SetColorTexture(0.06, 0.06, 0.07, 0.9)
  end
  local rim = CreateFrame("Frame", nil, housing)
  rim:SetScale(0.22)
  rim:SetPoint("TOPLEFT")
  rim:SetPoint("BOTTOMRIGHT")
  if NineSliceUtil and atlas("UI-Frame-Mechagon-Corner") then
    pcall(NineSliceUtil.ApplyLayout, rim, {
      TopLeftCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      TopRightCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      BottomLeftCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      BottomRightCorner = { atlas = "UI-Frame-Mechagon-Corner", mirrorLayout = true },
      TopEdge = { atlas = "_UI-Frame-Mechagon-TileTop" },
      BottomEdge = { atlas = "_UI-Frame-Mechagon-TileBottom" },
      LeftEdge = { atlas = "!UI-Frame-Mechagon-TileLeft" },
      RightEdge = { atlas = "!UI-Frame-Mechagon-TileRight" },
    })
  end
  -- (the bolts sit on the rim, the gears above both)
  local boltLayer = CreateFrame("Frame", nil, housing)
  boltLayer:SetAllPoints()
  boltLayer:SetFrameLevel(housing:GetFrameLevel() + 3)
  local bolts = {}
  for k, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
    local b = boltLayer:CreateTexture(nil, "OVERLAY")
    b:SetSize(9, 9)
    local x, y = corner:find("LEFT") and 6 or -6, corner:find("TOP") and -6 or 6
    b:SetPoint("CENTER", housing, corner, x, y)
    setAtlasOr(b, "warboard-parchment-nail")
    bolts[k] = b
  end

  local function placeGears(top, w, room)
    local list = data().gears or {}
    gearHead:SetShown(#list > 0)
    machine:SetShown(#list > 0)
    for _, c in ipairs(cogs) do c:Hide() end
    if #list == 0 then gears = {} return top end
    gearHead:ClearAllPoints()
    gearHead:SetPoint("TOPLEFT", 0, -top - 14)
    gearHead:SetText((#list == 1 and L["%d friend tipped without a name: a gear for their coffee"] or L["%d friends tipped without a name: a gear for each coffee"]):format(#list))
    gearText:Hide() -- (the heading says it all: the gears get the room)
    local textH = gearHead:GetStringHeight()
    local free = room - (top + 14 + textH + 20) - 4 - HOUSING_PAD * 2
    local size
    gears, size = shape(#list, w - HOUSING_PAD * 2, free)
    gears = gears or {}
    -- (centered across the wall)
    local h, right = 0, 0
    for _, g in ipairs(gears) do
      h = math.max(h, g.y + size * TIP)
      right = math.max(right, g.x + size * TIP)
    end
    local shift = math.max(0, math.floor((w - right) / 2))
    for _, g in ipairs(gears) do g.x, g.y = g.x + shift, g.y + HOUSING_PAD end
    housing:ClearAllPoints()
    housing:SetPoint("TOPLEFT", machine, "TOPLEFT", shift - HOUSING_PAD, 0)
    housing:SetSize(right + HOUSING_PAD * 2, h + HOUSING_PAD * 2)
    mesh:SetTexCoord(0, (right + HOUSING_PAD * 2) / 128, 0, (h + HOUSING_PAD * 2) / 128)
    h = h + HOUSING_PAD * 2
    for i, g in ipairs(gears) do
      local c = cog(i)
      c:SetSize(size, size)
      -- gold, with a steel one here and there
      c.top:SetAlpha(GEAR_DIM)
      c.bot:SetAlpha(GEAR_DIM)
      c.top:SetDesaturated(i % 3 == 2)
      c.bot:SetDesaturated(i % 3 == 2)
      -- (the mouse counts only over the gear's round body, not the corners of its square)
      local inset = math.floor(size * 0.15)
      c:SetHitRectInsets(inset, inset, inset, inset)
      c.row = list[i]
      c:ClearAllPoints()
      c:SetPoint("CENTER", machine, "TOPLEFT", g.x, -g.y)
      c:Show()
      g.cog = c
    end
    machine:ClearAllPoints()
    machine:SetPoint("TOPLEFT", 0, -top - 14 - textH - 20)
    machine:SetSize(w, h)
    return top + 14 + textH + 20 + h
  end

  -- every name gets the same tooltip, the day it went up; a monthly tip adds its months
  local function nameTip(self)
    -- (just above the name itself: the name's cell is a whole column wide)
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT", -4, 2)
    GameTooltip:SetText(self.label:GetText(), 1, 1, 1)
    if (self.since or "") ~= "" then GameTooltip:AddLine((L["Exalted with HealKit since %s"]):format(shortDate(self.since))) end
    if (self.months or 0) > 0 then GameTooltip:AddLine((self.months == 1 and L["A monthly tip, %d month so far"] or L["A monthly tip, %d months so far"]):format(self.months), nil, nil, nil, true) end
    GameTooltip:Show()
  end

  local function layout()
    local d = data()
    local stats = {
      { BreakUpLargeNumbers(d.updates or 0), L["updates"] },
      { (d.downloads or 0) > 0 and BreakUpLargeNumbers(d.downloads) .. "+" or "-", L["downloads"] },
      { (d.discord or 0) > 0 and BreakUpLargeNumbers(d.discord) or "-", L["on the Discord"] },
    }
    for i, st in ipairs(stats) do plates[i].value:SetText(st[1]) plates[i].label:SetText(st[2]) end

    local me = UnitName("player")
    local rows, mine = {}, nil
    for _, r in ipairs(d.names) do
      if not mine and isMe(r[1]) then mine = r else rows[#rows + 1] = r end
    end
    -- (/kit plate, developer only: your own name on the plate, as a listed tipper sees the page)
    if not mine and HK.devPlate then
      local first, surname = UnitName("player")
      -- (a row like the wall's: name, monthly months, seal, the date it went up)
      mine = { (surname and surname ~= "") and (first .. " " .. surname) or first, 0, false, date("%b ") .. tonumber(date("%d")) }
    end
    -- (one line: the wall below gets the room)
    local msg = L["Your ideas, bug reports and coffees keep HealKit going."] .. " " .. L["Thank you, friends!"]
    -- (a listed tipper gets their own line instead: their plate hangs by the wrench)
    if mine then msg = (L["Your name is up, %s! I hung it right next to my favorite wrench. Thank you, friend!"]):format(me) end
    note:SetText(msg)
    plaque:SetShown(mine ~= nil)
    line:SetShown(mine == nil)
    toCoffee:SetShown(mine == nil)
    -- (with the plate on the heading's row, the names start where they always do, and the wall takes
    -- the coffee ask's place)
    sf:SetPoint("TOPLEFT", 22, -46)
    wall:SetPoint("BOTTOMRIGHT", -PAD + 8, mine and 14 or 44)
    if mine then
      plaque.name:SetText(mine[1])
      -- (the plate grows with a long full name, never narrower than its art)
      plaque:SetWidth(math.max(176, math.ceil(plaque.name:GetStringWidth()) + 56))
    end
    plaque.row = mine

    local w = math.max(sf:GetWidth(), 1)
    body:SetWidth(w)
    for _, b in ipairs(names) do b:Hide() end
    empty:SetShown(#rows == 0 and not mine)
    -- three columns; when a full name (up to 25 letters) wouldn't fit, all of them in the smaller font
    -- (the gap is after each tag: the last one's gap is dropped, so the row ends at the edge)
    local colW = math.floor((w + 4) / COLS)
    local widest = 0
    for i, r in ipairs(rows) do
      local b = names[i]
      if not b then
        -- each name on its own small brass tag, the plate's little sibling
        b = CreateFrame("Frame", nil, body)
        b:SetHeight(ROW_H - 4)
        local tag = b:CreateTexture(nil, "BACKGROUND")
        tag:SetAllPoints()
        -- (only the plate's solid middle: its art fades out at both ends)
        local sub = atlas("UI-Frame-Mechagon-Subtitle")
        if sub then
          local l, r = sub.leftTexCoord, sub.rightTexCoord
          tag:SetTexture(sub.file)
          tag:SetTexCoord(l + (r - l) * 0.2, l + (r - l) * 0.8, sub.topTexCoord, sub.bottomTexCoord)
        else
          tag:SetColorTexture(0.35, 0.27, 0.12, 0.8)
        end
        b.label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        b.label:SetPoint("LEFT", 6, 0)
        b.label:SetPoint("RIGHT", -6, 0)
        b.label:SetJustifyH("CENTER")
        b.label:SetWordWrap(false)
        b:EnableMouse(true)
        b:SetScript("OnEnter", nameTip)
        b:SetScript("OnLeave", GameTooltip_Hide)
        names[i] = b
      end
      b.label:SetFontObject("GameFontHighlight")
      b.label:SetText(r[1])
      b.months, b.since = r[2], r[4]
      local sw = b.label.GetUnboundedStringWidth and b.label:GetUnboundedStringWidth() or b.label:GetStringWidth()
      widest = math.max(widest, sw)
    end
    local room = colW - 4 - 12
    local small = widest > room
    local cols = COLS
    for i in ipairs(rows) do
      local b = names[i]
      if small then b.label:SetFontObject("GameFontHighlightSmall") end
      engrave(b.label)
      -- (a name still too long for its tag is drawn a little smaller, never cut)
      if b.label.SetTextScale then
        b.label:SetTextScale(1)
        local sw = b.label.GetUnboundedStringWidth and b.label:GetUnboundedStringWidth() or b.label:GetStringWidth()
        if sw > room then b.label:SetTextScale(math.max(0.75, room / sw)) end
      end
      b:ClearAllPoints()
      b:SetWidth(colW - 4)
      b:SetPoint("TOPLEFT", ((i - 1) % cols) * colW, -math.floor((i - 1) / cols) * ROW_H)
      b:Show()
    end
    local tagsH = math.max(ROW_H, math.ceil(#rows / cols) * ROW_H)
    body:SetHeight(placeGears(tagsH, w, sf:GetHeight()))
    fit()
  end

  -- (again on the next frame: the first time the page opens, its size is only known then; the
  -- machine starts after that)
  return { show = function() layout() C_Timer.After(0, function() layout() startUp() end) end }
end

-- ---------------------------------------------------------------------------------------------
function HK:BuildAboutTab(cfg)
  local page = CreateFrame("Frame", nil, cfg)
  page:SetAllPoints()
  page:Hide()
  HK.aboutPage = page
  local hint = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 70, -46)
  hint:SetJustifyH("LEFT")

  local content = CreateFrame("Frame", nil, page)
  content:SetPoint("TOPLEFT", 12, TABS_Y - 2)
  content:SetPoint("BOTTOMRIGHT", -14, 10)

  local subs, tabs, current = {}, {}, 1
  local about, notes, thanks
  local NAMES = { L["About"], L["Patch notes"], L["Help"], L["Coffee"], L["Thanks"] }
  local HINTS = { L["Talk to Ozwald."], L["What changed in each update."], L["Record a problem, or find us on Discord."],
    L["Buy Ozwald a coffee, or anything else from his merchant window."], L["The players who keep HealKit going."] }
  local function select(i)
    current = i
    for n, s in ipairs(subs) do s:SetShown(n == i) end
    for n, t in ipairs(tabs) do
      if t.hkTopTab then
        if n == i then PanelTemplates_SelectTab(t) else PanelTemplates_DeselectTab(t) end
      elseif n == i then t:LockHighlight() else t:UnlockHighlight() end
    end
    hint:SetText(HINTS[i])
    if cfg.SetTitle and HK.WindowTitle then cfg:SetTitle(HK.WindowTitle(NAMES[i])) end
    if i == 1 then about.show()
    elseif i == 2 then notes.show()
    elseif i == 5 then thanks.show() end
  end

  local x = 20
  for i, label in ipairs(NAMES) do
    local ok, t = pcall(CreateFrame, "Button", nil, page, "PanelTopTabButtonTemplate")
    if ok and t and PanelTemplates_SelectTab and PanelTemplates_TabResize then
      t.hkTopTab = true
      t:SetText(label)
      PanelTemplates_TabResize(t, 0)
    else
      t = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
      t:SetText(label)
      t:SetSize(math.max(56, math.ceil(t:GetFontString():GetStringWidth()) + 20), 22)
    end
    t:SetPoint("BOTTOMLEFT", page, "TOPLEFT", x, TABS_Y)
    x = x + t:GetWidth() + 2
    -- (the side tabs' own click, so every tab in the window sounds the same)
    t:SetScript("OnClick", function() sound("IG_MAINMENU_OPTION_CHECKBOX_ON") select(i) end)
    tabs[i] = t
    local sub = CreateFrame("Frame", nil, content)
    sub:SetAllPoints()
    sub:Hide()
    subs[i] = sub
  end
  about = buildAbout(subs[1], { notes = function() select(2) end, help = function() select(3) end,
    goods = function() select(4) end, thanks = function() select(5) end, helpPage = subs[3], goodsPage = subs[4] })
  notes = buildNotes(subs[2])
  thanks = buildThanks(subs[5])
  HK.AboutSelect = select

  -- (the window's bottom "Bugs or ideas" line steps aside: About has the Discord link itself)
  page:HookScript("OnShow", function() if HK.UpdateTabLink then HK.UpdateTabLink() end end)
  page:HookScript("OnHide", function() if HK.UpdateTabLink then HK.UpdateTabLink() end end)

  -- the quest "!" on the tab after a feature release, until the notes are read
  local badge
  function HK.RefreshAboutBadge()
    local tab = cfg.sideTabs and cfg.sideTabs[#cfg.sideTabs]
    if not tab then return end
    if not badge then
      badge = tab:CreateTexture(nil, "OVERLAY", nil, 7)
      badge:SetTexture(ICON.quest)
      badge:SetSize(18, 18)
      badge:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 6, 6)
    end
    badge:SetShown(tabNew())
    if page:IsShown() and current == 1 then about.refresh() end
  end

  return {
    page = page, icon = "Interface\\AddOns\\HealKit\\Media\\TabHealKit", tooltip = L["HealKit"],
    title = HK.WindowTitle and HK.WindowTitle(L["About"]) or nil,
    onShow = function()
      if isNew() then
        HK.db.aboutTabSeen = data().feature
        if HK.RefreshAboutBadge then C_Timer.After(0, HK.RefreshAboutBadge) end
      end
      -- (with the "!", Ozwald first, as a quest giver: his "What's new" line carries the "!" and opens the notes)
      if isNew() then select(1) else select(current) end
    end,
  }
end
