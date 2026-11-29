local _, HK = ...
local L = HK.L

-- Search: a box at the top of the HealKit window that answers, not only finds. The results come in
-- three groups:
--   Settings      a setting under another name ("vertical" = Groups): where it is and its value now;
--                 click: the window jumps to its tab and the setting glows
--   How to        things that aren't one setting (moving the frames, mouseover keys, the tips' X):
--                 a short answer, and a click shows the spot
--   Not yet       what HealKit doesn't do (yet): said plainly, with where to vote, so a search is
--                 never a dead end.
-- Matching forgives: words in any order, partial words while typing, one typo in longer words,
-- plurals, and question words ("how do I ...") are skipped. Extra words are English; names, tips
-- and choices are in the player's language. Words keep their accents ("améliorations" stays one word).

local TAB_INDEX = { [L["Healing"]] = 1, [L["Frames"]] = 2, [L["Target"]] = 3, [L["Buffs"]] = 4, [L["HealKit"]] = 5 }
local DISCORD = "healkit.gg/discord"

-- the words players use that a setting's name doesn't say
local WORDS = {
  showFrames = "hide show solo party alone never always in a group disappeared gone missing",
  keepBlizzard = "blizzard default party raid frames both two sets compact back",
  frameScale = "size bigger smaller zoom scale",
  width = "size wide wider narrow width",
  height = "size tall taller short height",
  spacing = "gap space distance between padding",
  manaHeight = "mana power bar energy rage height",
  classColors = "color colour class green health bar by health red yellow",
  trimBrightness = "border bronze trim frame edge dark light brightness",
  rangeFade = "range distance far away fade opacity transparent alpha out of range",
  groupDirection = "vertical horizontal columns rows stacked side by side direction layout groups",
  sortBy = "order sort tanks healers first role group order me you myself own frame last bottom top start end",
  growFrom = "grow direction up down left right anchor corner middle center centre centered centred",
  groupsAcross = "groups side by side raid lines wrap columns rows line two rows several rows groups per row per line max cap 4 by 2 grid alterac av 40 raid wide",
  targetFrame = "target focus friendly outside group frame enemy enemies hostile",
  targetEnemies = "enemy enemies hostile mob monster boss target attack harm red neutral",
  petFrames = "pets pet hunter warlock",
  petSide = "pet pets side left right position place owner",
  fontSize = "name font text size bigger smaller",
  namePosition = "name text position top middle bottom",
  nameColor = "name names class color colour white text",
  dispelColor = "dispel debuff color colour whole bar health magic curse disease poison type cure remove",
  healthText = "percent percentage number hp health text missing deficit",
  manaText = "mana text number percent percentage missing total current resource power mp",
  barOpacity = "see through see-through opacity transparent transparency translucent alpha fade bright dim oled",
  oocFade = "out of combat ooc fade fading idle resting dim hide hidden transparent opacity alpha combat only in combat see through",
  oomMessage = "oom out of mana message chat party raid tell group announce warning",
  roleIconSize = "role tank healer icon",
  leaderIconSize = "leader party leader raid leader assistant assist crown icon lead main tank maintank mt main assist ma",
  classIconSize = "class icon icons emblem portrait colorblind color blind classes priest warrior mage",
  iconTooltips = "icon info tooltip tooltips hover buff debuff icon what does info description mouseover",
  iconSize = "buffs icons hot hots renew size dot dots defensive defensives shield wall blessing of protection cooldown fear ward power infusion pi innervate sacrifice oath",
  missingSize = "missing buffs marks reminders fortitude",
  dispelSize = "debuff debuffs dispel icon enemy boss stun crowd control weakened soul forbearance",
  onlyDispellable = "debuff filter hide enemy dispellable only",
  markerSize = "raid marker markers skull star moon cross circle diamond triangle square target icon mark marks ready check size",
  lowManaAt = "mana warning low mana oom out of mana warning red bar alert threshold",
  manaGlowAt = "screen glow oom out of mana warning pulse blue edges alert",
  auraTimers = "timer timers countdown numbers seconds hot hots duration time left cooldown cooldowns",
  aggroGlow = "threat aggro red glow combat tank",
  dispelGlow = "dispel debuff magic curse poison disease glow color colour",
  targetGlow = "target white outline border selected",
  overhealLook = "overheal overhealing wasted heal heals glow bar edge past over amount",
  shieldLook = "shield shields absorb absorbs bubble power word shield pws overshield amount glow bar edge past over full health",
  fiveSecondRule = "mana regen regeneration five second rule fsr",
}

-- the words that point at ONE choice of a setting, so "vertical" says "set it to Columns" (English, by
-- choice value; the choice names themselves match in the player's language)
local CHOICE_WORDS = {
  groupDirection = { columns = "vertical up down tall", rows = "horizontal across wide" },
}

-- How to: answers that aren't one setting. jump = the id of a setting to show
local HOWTO = {
  { name = L["Move your frames"], answer = L["Drag the Move bar above your frames, or open Edit Mode and drag their box."],
    words = "move unlock lock position drag reposition edit mode anchor place where put", jump = "handle" },
  { name = L["Cast with the mouse wheel or a key"], answer = L["Keys menu on the Healing tab: tick Wheel up or Add a key, then put a spell on that row. It casts on the frame under your cursor."],
    words = "mouseover macro macros hover wheel scroll key keys keyboard keybind without clicking button 4 5", jump = "keys" },
  { name = L["Change the spell on a click"], answer = L["Healing tab: click a slot to pick a spell, or drag one in from your spellbook."],
    words = "spell spells change click clicks casting bind binding rank ranks slot", jump = "slots" },
  { name = L["Attack what a player is targeting"], answer = L["Healing tab: click a slot and pick Assist the player, under Actions. A click on a frame then targets what that player is targeting."],
    words = "assist tank target of target targets enemy attack dps focus whose what is targeting", jump = "slots" },
  { name = L["Cast damage spells on enemies"], answer = L["Target tab: show your target, tick Enemies, then put a spell on each click under Clicks on enemies."],
    words = "enemy enemies hostile damage dps attack smite purge silence dispel offensive spell mob target frame harm", jump = "enemies" },
  { name = L["Use a macro on a click"], answer = L["Make it in the game's macro window, then click a slot and pick it. HealKit aims it at the frame you click."],
    words = "macro macros target focus custom", jump = "slots" },
  { name = L["Bring Blizzard's party frames back"], answer = L["Frames tab: tick Also show Blizzard's group frames."],
    words = "blizzard party raid frames back default disappeared hidden missing gone", jump = "keepBlizzard" },
  { name = L["My frames disappeared"], answer = L["Check Show frames on the Frames tab: Never hides them, In a group hides them when you're solo."],
    words = "frames disappeared gone missing hidden invisible vanished where no frames", jump = "showFrames" },
  { name = L["Turn off the spell tooltip when you hover a player"], answer = L["Healing tab: set Spell tooltip to Off."],
    words = "tooltip hover card popup bindings list hide off annoying", jump = "card" },
  { name = L["Move the spell tooltip when you hover a player"], answer = L["Healing tab: Spell tooltip, pick a side of your frames."],
    words = "tooltip hover card popup bindings move side left right above below top bottom position other side", jump = "card" },
  { name = L["Close the tips"], answer = L["Click the X on a tip to close it for good."],
    words = "tip tips hint hints popup tutorial close annoying help bubble" },
  { name = L["Use Quick Buff without the frames"], answer = L["Frames tab: set Show frames to Never. The Quick Buff button stays."],
    words = "only quick buff button without no frames just buffs other frames hide", jump = "showFrames" },
  { name = L["Move the Quick Buff button"], answer = L["Buffs tab: set Where it shows to Anywhere you like, then drag its Move bar."],
    words = "move quick buff button position place drag anywhere detach separate own spot elsewhere", jump = "buffPlace" },
  { name = L["Pick Lightning Shield for Quick Buff"], answer = L["Buffs tab, shamans: Shield, under Buffs to watch. Water Shield or Lightning Shield."],
    words = "shaman lightning water shield pick choose quick buff which" },
  { name = L["Pick an armor for Quick Buff"], answer = L["Buffs tab, mages: Armor, under Buffs to watch. Mage Armor or Ice Armor."],
    words = "mage armor ice frost pick choose quick buff which" },
  { name = L["Set a key for Quick Buff"], answer = L["Buffs tab: Keybind, under Quick Buff. A key, the mouse wheel or a mouse button."],
    words = "quick buff key keybind binding hotkey shortcut mouse wheel scroll button 3 4 5 middle side", jump = "buffKey" },
  { name = L["Open HealKit with a key"], answer = L["Options, Keybindings, AddOns: set a key for Toggle HealKit. /kit works too."],
    words = "open window key keybind binding hotkey shortcut toggle settings config menu" },
  { name = L["Hide your frames for a moment"], answer = L["Set a key for Toggle HealKit Frames in the game's Keybindings, or type /kit toggle. Do it again to show them."],
    words = "hide show toggle frames quickly quick fast keybind key hotkey moment temporarily hidden away" },
  { name = L["Hold two keys at once, like Shift + Alt"], answer = L["Keys menu on the Healing tab: Combos, then tick one. It gets its own column of spells."],
    words = "combo combos combination combinations two modifiers both together shift alt ctrl option cmd command held keys", jump = "keys" },
  { name = L["Hide the minimap button"], answer = L["Type /kit minimap to hide it or bring it back."],
    words = "minimap icon button hide show remove" },
  { name = L["Open HealKit from the AddOns menu"], answer = L["Click the AddOns button by the minimap and pick HealKit. Right-click it to unlock your frames."],
    words = "addons menu compartment minimap open launcher list button" },
  { name = L["Ping a player"], answer = L["Point at their frame and press the game's Ping key, or hold it for the ping wheel."],
    words = "ping pings ping wheel mark alert on my way assist warning signal" },
  { name = L["Move the minimap button"], answer = L["Drag it around the minimap's edge. Type /kit minimap reset to put it back on the right."],
    words = "minimap icon button move drag place spot position reset back lost covered behind" },
}

-- Not yet: what HealKit doesn't do. status: "soon", "board" or "no"
local NOT_YET = {
  { name = L["Your own health bar colors"], status = "board", words = "custom color colour colors gray grey bar bars choose" },
  { name = L["Fade players who are fine"], status = "board", words = "fade full health hide healthy transparent opacity" },
  { name = L["Heals also target the player"], status = "board", words = "target focus auto heal select" },
  { name = L["Frames only when you're the healer"], status = "board", words = "role healer tank druid bear form only spec" },
  { name = L["Color every debuff by its type"], status = "board", words = "debuff color colour type magic curse poison disease all" },
  { name = L["Out-of-range arrow"], status = "board", words = "arrow direction distance range far find" },
  { name = L["Your clicks on other frames"], status = "no", words = "blizzard frames other addon player frame target frame clicks keys elsewhere" },
  { name = L["Target of target frame"], status = "board", words = "target of target tot boss targettarget who is it hitting" },
}
local STATUS = {
  soon = L["Not in HealKit yet: coming soon."],
  board = L["Not in HealKit yet: on the ideas board, vote at %s"]:format(DISCORD),
  no = L["Not planned for now: tell us why you'd want it at %s"]:format(DISCORD),
}

local STOP = {}
for w in ("how do i can to the a an my is it where are you your me make get set with for of in please there way any"):gmatch("%S+") do STOP[w] = true end
local function lower(s) return (s or ""):lower() end

-- every searchable thing: { kind, name, sub, hay, hayWords, target, right, value, key, tab, ... }
local entries, byId = {}, {}
local function index(e, parts)
  e.hay = lower(table.concat(parts, " "))
  e.lname = lower(e.name)
  e.hayWords = {}
  -- (bytes 128-255 too: accented letters, which %w misses, so "améliorations" stays one word)
  for w in e.hay:gmatch("[%w'\128-\255]+") do e.hayWords[#e.hayWords + 1] = w end
  entries[#entries + 1] = e
end

-- a setting (LayoutTab.lua registers every Frames and Details row; Config.lua adds the Healing and
-- Buffs ones). t: { name, tab, section, tip, key, id, choices, target, right, value, words }
local added = {}
function HK.SearchAdd(t)
  if not t or not t.name then return end
  local id = t.id or t.key or t.name
  if added[id] then return end -- (once per setting: a row can have a stand-in control for another mode)
  added[id] = true
  local parts = { t.name, t.tab or "", t.section or "", t.tip or "", WORDS[t.key or ""] or "", t.words or "" }
  for _, c in ipairs(t.choices or {}) do parts[#parts + 1] = c end
  local where = t.tab and (t.section and (t.tab .. " › " .. t.section) or t.tab) or nil
  local e = { kind = "setting", name = t.name, where = where, tab = TAB_INDEX[t.tab], target = t.target,
    right = t.right, value = t.value, key = t.key, choices = t.choices, choiceKeys = t.choiceKeys, onJump = t.onJump }
  byId[id] = e
  index(e, parts)
end

-- the setting a sentence names, for the patch notes' "Show me" links: the longest setting name in
-- the text, standing as whole words; one whose place ("Frames, Text") is in the sentence too wins
-- (written as the setting is, capital included: "can now scale" is not the Scale slider; tab and
-- section names and the HealKit tab's own pages never link)
local NOT_LINKED
function HK.SearchFind(text)
  if not NOT_LINKED then
    NOT_LINKED = {}
    for _, n in ipairs({ "Healing", "Frames", "Target", "Buffs", "HealKit", "Layout", "Size", "Look", "Text", "Icons",
        "Highlights", "Patch notes", "Thanks", "About HealKit", "Buy Ozwald a coffee" }) do NOT_LINKED[L[n]] = true end
  end
  local lt = lower(text)
  local best, bestScore
  for _, e in pairs(byId) do
    if e.kind == "setting" and e.name and #e.name >= 5 and (e.tab or e.target) and not NOT_LINKED[e.name]
        and e.tab ~= TAB_INDEX[L["HealKit"]] then
      local s, f = text:find(e.name, 1, true)
      if s and not text:sub(s - 1, s - 1):match("%w") and not text:sub(f + 1, f + 1):match("%w") then
        local n = e.name
        local place = e.where and lower(e.where:gsub(" › ", ", "))
        local score = #n + ((place and lt:find(place, 1, true)) and 50 or 0)
        if not bestScore or score > bestScore then best, bestScore = e, score end
      end
    end
  end
  return best
end

-- a spot a How to answer can show without being a result itself (the Move bar). tab: localized name
function HK.SearchTarget(id, target, tab, right)
  byId[id] = { target = target, right = right, tab = TAB_INDEX[tab or ""] }
end

local staticDone
local function indexStatic()
  if staticDone then return end
  staticDone = true
  for _, h in ipairs(HOWTO) do
    index({ kind = "howto", name = h.name, sub = h.answer, jump = h.jump }, { h.name, h.answer, h.words })
  end
  for _, n in ipairs(NOT_YET) do
    index({ kind = "notyet", name = n.name, sub = STATUS[n.status] }, { n.name, n.words })
  end
end

-- one typo (a letter changed, added, removed, or two swapped), for words of 5 letters or more
local function close1(a, b)
  local la, lb = #a, #b
  if math.abs(la - lb) > 1 then return false end
  local i, j, edits = 1, 1, 0
  while i <= la and j <= lb do
    if a:sub(i, i) ~= b:sub(j, j) then
      edits = edits + 1
      if edits > 1 then return false end
      if la > lb then i = i + 1
      elseif lb > la then j = j + 1
      elseif a:sub(i + 1, i + 1) == b:sub(j, j) and a:sub(i, i) == b:sub(j + 1, j + 1) then i, j = i + 2, j + 2
      else i, j = i + 1, j + 1 end
    else i, j = i + 1, j + 1 end
  end
  return edits + (la - i + 1) + (lb - j + 1) <= 1
end

-- how well one word of the query fits an entry: 3 in its name, 1 elsewhere, 0 = not at all
-- one typo while still typing: the word so far against the start of a longer word ("vertca" is
-- "vertica"), or against the whole word
local function near(w, hw)
  if #w < 5 then return false end
  if close1(w, hw) then return true end
  for n = #w - 1, #w + 1 do
    if n < #hw and close1(w, hw:sub(1, n)) then return true end
  end
  return false
end

local function fit(e, w)
  if e.lname:find(w, 1, true) then return 3 end
  if e.hay:find(w, 1, true) then return 1 end
  local alt = (#w > 3 and w:sub(-1) == "s") and w:sub(1, -2) or nil -- (plurals: "dispels")
  if alt and e.hay:find(alt, 1, true) then return 1 end
  for _, hw in ipairs(e.hayWords) do if near(w, hw) then return 1 end end
  return 0
end

local function queryWords(query)
  local words = {}
  for w in lower(query):gmatch("[%w'/\128-\255]+") do if not STOP[w] then words[#words + 1] = w end end
  return words
end

-- the choice of a setting that the search names ("percent" -> Health text's Percent), if any
local function matchedChoice(e, words)
  local extra = CHOICE_WORDS[e.key or ""]
  for i, c in ipairs(e.choices or {}) do
    local lc = lower(c)
    local more = extra and e.choiceKeys and extra[e.choiceKeys[i]]
    for _, w in ipairs(words) do
      if #w >= 3 and lc:find(w, 1, true) then return c end
      if more and (" " .. more .. " "):find(" " .. w, 1, true) then return c end
      if more then for mw in more:gmatch("%S+") do if near(w, mw) then return c end end end
    end
  end
end

local function search(query)
  local words = queryWords(query)
  if #words == 0 then return nil end
  local groups = { setting = {}, howto = {}, notyet = {} }
  for i, e in ipairs(entries) do
    local score = 0
    for _, w in ipairs(words) do
      local f = fit(e, w)
      if f == 0 then score = nil break end
      score = score + f
    end
    if score then table.insert(groups[e.kind], { e = e, score = score, order = i }) end
  end
  for _, g in pairs(groups) do
    table.sort(g, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.order < b.order end)
  end
  return groups
end

-- the glow on a setting after a jump: a gold frame that pulses, then goes
local flash
local function lightUp(target, rightEdge)
  if not target or not target.GetLeft then return end
  if not flash then
    flash = CreateFrame("Frame", nil, UIParent)
    flash:SetFrameStrata("FULLSCREEN_DIALOG")
    local e = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
      e[side] = flash:CreateTexture(nil, "OVERLAY")
      e[side]:SetColorTexture(1, 0.82, 0.2, 0.95)
    end
    e.TOP:SetPoint("TOPLEFT") e.TOP:SetPoint("TOPRIGHT") e.TOP:SetHeight(2)
    e.BOTTOM:SetPoint("BOTTOMLEFT") e.BOTTOM:SetPoint("BOTTOMRIGHT") e.BOTTOM:SetHeight(2)
    e.LEFT:SetPoint("TOPLEFT") e.LEFT:SetPoint("BOTTOMLEFT") e.LEFT:SetWidth(2)
    e.RIGHT:SetPoint("TOPRIGHT") e.RIGHT:SetPoint("BOTTOMRIGHT") e.RIGHT:SetWidth(2)
    local fill = flash:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints()
    fill:SetColorTexture(1, 0.82, 0.2, 0.12)
    local ag = flash:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1) a:SetToAlpha(0.25) a:SetDuration(0.35) a:SetSmoothing("IN_OUT")
    ag:SetLooping("BOUNCE")
    flash.anim = ag
  end
  -- a checkbox's label sits past its right edge, so the frame reaches it; a button's own text sits
  -- inside it (the Quick Buff Keybind), so the button's edge stays the edge
  local right = rightEdge or target
  local tx = not rightEdge and target.Text
  if tx and tx:IsShown() and tx:GetRight() and target:GetRight() and tx:GetRight() > target:GetRight() then right = tx end
  -- the height from the control, the width from the leftmost piece to the rightmost, worked out on
  -- screen (anchoring each side to a different piece over-constrains it)
  local tall = (target.GetObjectType and target:GetObjectType() == "FontString") and right or target
  local function edge(r, fn) local v = r[fn](r) return v and v * r:GetEffectiveScale() end
  local l, rr = edge(target, "GetLeft"), edge(right, "GetRight")
  local t, b = edge(tall, "GetTop"), edge(tall, "GetBottom")
  if not (l and rr and t and b) then return end
  local k, P = flash:GetEffectiveScale(), 4
  flash:ClearAllPoints()
  flash:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l / k - P - 2, b / k - P)
  flash:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", rr / k + P, t / k + P)
  flash:SetAlpha(1)
  flash:Show()
  flash.anim:Play()
  flash.token = (flash.token or 0) + 1
  local token = flash.token
  C_Timer.After(2.1, function()
    if flash.token ~= token then return end
    flash.anim:Stop()
    flash:Hide()
  end)
end

local W, PAD = 340, 6
local MAX = { setting = 5, howto = 3, notyet = 2 }
local HEADS = { setting = L["Settings"], howto = L["How to"], notyet = L["Not in HealKit yet"] }

function HK:AttachSearch(cfg, selectTab)
  indexStatic()
  local ok, box = pcall(CreateFrame, "EditBox", "HealKitSearchBox", cfg, "SearchBoxTemplate")
  if not ok or not box then box = CreateFrame("EditBox", "HealKitSearchBox", cfg, "InputBoxTemplate") end
  -- under the title bar on the right, on the name line, like Blizzard's Options window
  box:SetSize(150, 20)
  box:SetPoint("TOPRIGHT", cfg, "TOPRIGHT", -11, -29) -- (the same air above it and on its right: ~5)
  box:SetAutoFocus(false)
  -- above the window's border art (its title bar is drawn on a layer over the window: one level
  -- above the window, the box exists but sits hidden)
  local top = math.max(cfg:GetFrameLevel(), cfg.NineSlice and cfg.NineSlice:GetFrameLevel() or 0,
    cfg.TitleContainer and cfg.TitleContainer:GetFrameLevel() or 0)
  box:SetFrameLevel(top + 20)
  if box.Instructions then box.Instructions:SetText(L["Search settings"]) end

  local list = CreateFrame("Frame", nil, cfg)
  list:SetFrameLevel(top + 40)
  list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 4, -4)
  list:SetWidth(W)
  local bg = list:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.04, 0.03, 0.97)
  HK:AddTrim(list, 0)
  list:EnableMouse(true)
  list:Hide()

  -- rows are made as needed and reused: a group title, a result (name, value on the right, a
  -- second line that can wrap), or a note
  local pool, used = {}, 0
  local function row()
    used = used + 1
    local r = pool[used]
    if not r then
      r = CreateFrame("Button", nil, list)
      r:SetWidth(W - 2 * PAD)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT")
      r.hl:SetAllPoints()
      r.hl:SetColorTexture(1, 0.82, 0.5, 0.12)
      r.value = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      r.value:SetPoint("TOPRIGHT", -8, -6)
      r.value:SetJustifyH("RIGHT")
      r.value:SetWordWrap(false)
      r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      r.name:SetJustifyH("LEFT")
      r.name:SetWordWrap(false)
      r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      r.sub:SetWidth(W - 2 * PAD - 16)
      r.sub:SetJustifyH("LEFT")
      r.sub:SetSpacing(2)
      pool[used] = r
    end
    r:Show()
    return r
  end
  local function place(r, y, h)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", PAD, -y)
    r:SetHeight(h)
    return y + h
  end

  local results = {} -- (the clickable results in order, for Enter)
  local function close() list:Hide() end
  local go
  local function header(text, y)
    local r = row()
    r:EnableMouse(false)
    r.hl:Hide()
    r.value:SetText("")
    r.name:SetFontObject("GameFontNormalSmall")
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", 8, -5)
    r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetText(text)
    r.sub:SetText("")
    r:SetScript("OnClick", nil)
    return place(r, y, 20)
  end
  local qwords = {}
  local function result(e, y)
    local r = row()
    r:EnableMouse(e.kind ~= "notyet")
    r.hl:SetShown(e.kind ~= "notyet")
    r.value:SetText(e.value and e.value() or "")
    r.name:SetFontObject("GameFontHighlight")
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", 8, -5)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
    r.name:SetText(e.name)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    local sub = e.kind == "setting" and (e.where or "") or e.sub or ""
    -- a choice the search names: say it, in gold, so "percent" reads as "set it to Percent"
    local pick = e.kind == "setting" and matchedChoice(e, qwords)
    -- (already on that choice: the value on the right says it, so the line only says it's set)
    if pick and e.value and e.value() == pick then sub = sub .. "  " .. HK.DOT .. "  " .. L["already set"]
    elseif pick then sub = sub .. "  " .. HK.DOT .. "  " .. L["set it to %s"]:format("|cffffd100" .. pick .. "|r") end
    r.sub:SetText(sub)
    r:SetScript("OnClick", function() go(e) end)
    if e.kind ~= "notyet" then results[#results + 1] = e end
    return place(r, y, 26 + math.max(r.sub:GetStringHeight() or 10, 10))
  end
  local function note(text, y)
    local r = row()
    r:EnableMouse(false)
    r.hl:Hide()
    r.value:SetText("")
    r.name:SetText("")
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", 8, -6)
    r.sub:SetText(text)
    r:SetScript("OnClick", nil)
    return place(r, y, 14 + (r.sub:GetStringHeight() or 12))
  end

  local function refresh()
    for _, r in ipairs(pool) do r:Hide() end
    used = 0
    wipe(results)
    local text = (box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then close() return end
    local y = PAD
    qwords = queryWords(text)
    do
      local groups = search(text)
      local any = false
      for _, kind in ipairs({ "setting", "howto", "notyet" }) do
        local g = groups and groups[kind] or {}
        if #g > 0 then
          any = true
          y = header(HEADS[kind], y)
          for i = 1, math.min(#g, MAX[kind]) do y = result(g[i].e, y) end
        end
      end
      -- only question words so far ("how do"): the rest is on its way, so the list waits
      if not groups then close() return end
      if not any then
        y = note(L["Nothing found for \"%s\". If HealKit should do this, tell us at %s"]:format(text, DISCORD), y)
      end
    end
    list:SetHeight(y + PAD)
    list:Show()
  end

  go = function(e)
    if not e or e.kind == "notyet" then return end -- (a not-yet line already says where to go)
    local target = e
    if e.kind == "howto" then
      target = e.jump and byId[e.jump]
      if not target then return end -- (the answer is all there is)
    end
    close()
    box:ClearFocus()
    if target.tab then selectTab(target.tab) end
    if target.onJump then target.onJump() end -- (a section inside the tab, the Frames tab's top tabs)
    C_Timer.After(0.05, function() lightUp(target.target, target.right) end)
  end

  HK.SearchGo = go
  HK.SearchById = function(id) return byId[id] end
  box:HookScript("OnTextChanged", refresh)
  box:HookScript("OnEnterPressed", function() go(results[1]) end)
  box:HookScript("OnEscapePressed", function() box:SetText("") close() box:ClearFocus() end)
  box:HookScript("OnEditFocusGained", refresh)
  cfg:HookScript("OnHide", function() close() box:SetText("") box:ClearFocus() end)
  cfg:HookScript("OnMouseDown", close)
  self.searchBox = box
end
