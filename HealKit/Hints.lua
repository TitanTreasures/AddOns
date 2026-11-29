-- First-time hints, each shown once per account. A callout in the game's tutorial look explains
-- each setup tab the first time you open it; our smaller callouts cover the first heal
-- (Welcome.lua) and Quick Buff (below). A tab's callout closes once you've done the thing, or for
-- good with its X. They follow the game's "tutorials" option, and /kit hints shows them again.
--
-- None of this uses Blizzard's HelpTip, on purpose. Its callouts come out of one frame pool
-- the whole game shares, and "hide when the target hides" goes through a shared FrameWatcher, so a
-- callout shown from an addon leaves the addon's taint where Blizzard's own code reads: opening the
-- spellbook walks every open callout to clear the spellbook button's alert and then shows the action
-- bars' empty slots, and the action buttons read the pool to raise their own tips. In a fight that
-- ends with the action bars vanishing or moving ("blocked for HealKit"). Inheriting HelpTipTemplate
-- doesn't avoid it: its own code hands the frame back to the pool when it hides. So the tab callout
-- below is our own frame, drawn with the game's art only (GlowBoxTemplate and GlowBoxArrowTemplate
-- are pictures, no code) and laid out with HelpTip's own numbers, so it looks the same.
local _, HK = ...
local L = HK.L

-- No tour: the welcome card (Welcome.lua) covers the first heal, then each tab explains itself with one callout the first time you open it, and the player
-- explores in any order. One callout at a time; the list order only breaks ties.
-- (pergroup: for everyone, including those who saw the others: the layouts per group size are easy
-- to miss behind one button)
-- (target_tab points at the Target tab for everyone, after the first heal; target_inside
-- explains Who it shows the first time the tab opens)
local ORDER = { "slots", "keys", "target_tab", "target_inside", "buffs_inside", "buffkey", "scale", "layout_inside", "pergroup", "display_inside" }
-- hints that wait for others to be seen first: on Frames, Scale, then the preview, then per group size
-- (each teaches something you use right there; whoever saw the preview hint gets per group size
-- right away and skips Scale, see NextHint)
-- (buffkey: Quick Buff's key, once the tick boxes are known; skipped with a key already set)
local AFTER = { layout_inside = { "scale" }, pergroup = { "layout_inside" }, buffkey = { "buffs_inside" }, target_tab = { "slots" } }
local TEXT = {
  slots = "Click a slot to change its spell, or drag one in from your spellbook.",
  keys = "Open Keys to add Mouse 4 and 5, the mouse wheel, or any key you want.",
  quickbuff = "Quick Buff: click it to buff whoever is missing one.",
  buffs_inside = "Quick Buff watches the ticked buffs. Untick any you don't want.",
  buffkey = "Give Quick Buff a key: click here, then press the key you want.",
  buffs_inside_paladin = "Pick a blessing for each line. Quick Buff casts the right one on each player.",
  layout_inside = "Open this menu to preview 5 to 40 players.",
  display_inside = "Open Icons to change the size of buff and debuff icons: the preview shows it right away.",
  scale = "Open Size to make your frames bigger or smaller: Scale changes everything at once.",
  pergroup = "Different frames for dungeons and raids? Tick this to give Solo, Party and each raid size their own look.",
  target_tab = "Your target gets its own frame here, with clicks on enemies.",
  target_inside = "Pick who your target's frame shows. Anyone you target adds enemies, with their own clicks below.",
}
local targets = {} -- key -> { parent, point }
local shown

local function seen(key) return HK.db.hints and HK.db.hints[key] end

local function markSeen(key)
  HK.db.hints = HK.db.hints or {}
  HK.db.hints[key] = true
end

-- ---------------------------------------------------------------------------------------------
-- the tab callout: one frame, made the first time it's needed (one hint shows at a time)

-- which edge of its target a callout points at (Config.lua passes these)
HK.TipPoint = { TopEdgeCenter = "TOP", BottomEdgeCenter = "BOTTOM", RightEdgeCenter = "RIGHT", LeftEdgeCenter = "LEFT" }
-- HelpTip's own numbers for a centered arrow on each edge, already turned for the side: where the
-- callout sits (20 from the target), where its arrow sits on it (5 out), the arrow's turn and glow
local EDGES = {
  TOP    = { anchor = "BOTTOM", x = 0,   y = 20,  ax = 0,  ay = -5, deg = 0,   gx = 0,  gy = -4 },
  BOTTOM = { anchor = "TOP",    x = 0,   y = -20, ax = 0,  ay = 5,  deg = 180, gx = 0,  gy = 4 },
  RIGHT  = { anchor = "LEFT",   x = 20,  y = 0,   ax = -5, ay = 0,  deg = 90,  gx = -4, gy = 0, side = true },
  LEFT   = { anchor = "RIGHT",  x = -20, y = 0,   ax = 5,  ay = 0,  deg = 270, gx = 4,  gy = 0, side = true },
}
local WIDTH, TEXT_WIDTH, PADDING_Y, MIN_SIDE_HEIGHT = 226, 190, 31, 72 -- (190: 196 less the X's room)

local tip
local function hasAtlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil end

-- closes the open callout. acknowledged: closed with its X (seen for good); otherwise it comes
-- back later (its tab or target went away, /kit shot, the window changed layer)
local function closeTip(acknowledged)
  local open = tip and tip.hint
  if not open then return end
  tip.hint = nil
  if tip:IsShown() then tip:Hide() end -- (its OnHide comes back here and finds nothing open)
  shown = nil
  if acknowledged then markSeen(open.key) end
  -- also when it hid because you left its tab: the new tab's callout can show
  C_Timer.After(0.3, function() HK:NextHint() end)
end

local function buildTip()
  local ok, f = pcall(CreateFrame, "Frame", nil, UIParent, "GlowBoxTemplate")
  if not ok or not f then error("GlowBoxTemplate: " .. tostring(f)) end
  f:Hide()
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetWidth(WIDTH)
  f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLeft")
  f.Text:SetJustifyV("TOP")
  local ok2, arrow = pcall(CreateFrame, "Frame", nil, f, "GlowBoxArrowTemplate")
  if ok2 and arrow then
    arrow:SetSize(61, 61)
    if arrow.Arrow then arrow.Arrow:ClearAllPoints() arrow.Arrow:SetPoint("CENTER") end
    if arrow.Glow then arrow.Glow:ClearAllPoints() end
    f.Arrow = arrow
  end
  -- the X: the game's yellow one when it has it
  local x
  if hasAtlas("common-icon-yellowx") then
    x = CreateFrame("Button", nil, f)
    x:SetSize(18, 18)
    x:SetNormalAtlas("common-icon-yellowx")
    x:SetPushedAtlas(hasAtlas("common-icon-yellowx-down") and "common-icon-yellowx-down" or "common-icon-yellowx")
    x:SetPoint("TOPRIGHT", -2, -2)
  else
    x = CreateFrame("Button", nil, f, "UIPanelCloseButtonNoScripts")
    x:SetPoint("TOPRIGHT", 3, 3)
  end
  x:SetScript("OnClick", function()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
    closeTip(true)
  end)
  f.X = x
  -- its tab or the window closed (the callout lives inside it): closed, not seen
  f:SetScript("OnHide", function() closeTip(false) end)
  -- its target went away while the tab stayed: closed too (HelpTip's "hide when the target hides")
  local wait = 0
  f:SetScript("OnUpdate", function(self, elapsed)
    wait = wait + elapsed
    if wait < 0.2 then return end
    wait = 0
    local open = self.hint
    if open and not (open.region and open.region:IsVisible()) then closeTip(false) end
  end)
  return f
end

-- shows the callout on t (a HintTarget), pointing at t.point of its target
local function showTip(key, t, text)
  tip = tip or buildTip()
  if not tip then return false end
  local edge = EDGES[t.point] or EDGES.BOTTOM
  local region = t.region or t.parent
  -- inside the tab, in the window's layer (it moves up one while Edit Mode is open) and
  -- above everything in it, like HelpTip's useParentStrata
  tip:SetParent(t.parent)
  tip:SetFrameStrata(t.parent:GetFrameStrata())
  tip:SetFrameLevel(9000)
  if tip.Arrow then tip.Arrow:SetFrameLevel(9001) end
  tip.X:SetFrameLevel(9010)
  -- text: one line centered, more lines from the left; the height follows it
  tip.Text:SetText(text)
  tip.Text:SetWidth(TEXT_WIDTH)
  tip.Text:SetJustifyH(tip.Text:GetNumLines() == 1 and "CENTER" or "LEFT")
  tip.Text:ClearAllPoints()
  tip.Text:SetPoint("LEFT", 15, 1)
  local h = PADDING_Y + tip.Text:GetHeight()
  if edge.side then h = math.max(h, MIN_SIDE_HEIGHT) end
  tip:SetHeight(h)
  tip:ClearAllPoints()
  tip:SetPoint(edge.anchor, region, t.point, edge.x, edge.y)
  local a = tip.Arrow
  if a and a.Arrow then
    if SetClampedTextureRotation then
      SetClampedTextureRotation(a.Arrow, edge.deg)
      if a.Glow then SetClampedTextureRotation(a.Glow, edge.deg) end
    end
    if a.Glow then
      a.Glow:ClearAllPoints()
      a.Glow:SetPoint("CENTER", a.Arrow, "CENTER", edge.gx, edge.gy)
    end
    a:ClearAllPoints()
    a:SetPoint("CENTER", tip, edge.anchor, edge.ax, edge.ay)
  end
  tip.hint = { key = key, region = region }
  tip:Show()
  return true
end

-- show the first hint not seen yet whose target is on screen (one at a time)
function HK:NextHint()
  if not self.db or InCombatLockdown() or self.shotActive then return end
  -- the game's "tutorials" option (Options > Gameplay): off means no callouts, like the game's own
  if GetCVarBool and GetCVarBool("hideHelptips") then return end
  -- players who already know the Frames tab (they saw its preview hint) skip the Scale one
  if seen("layout_inside") and not seen("scale") then markSeen("scale") end
  if shown then return end
  for _, key in ipairs(ORDER) do
    local ready = true
    for _, before in ipairs(AFTER[key] or {}) do
      if not seen(before) then ready = false end
    end
    if ready and not seen(key) then
      local t = targets[key]
      if t and t.parent and t.parent:IsVisible() then
        -- an X to close it for good; doing the thing still closes it too
        local ok, res = pcall(showTip, key, t, L[TEXT[t.textKey or key]])
        if ok and res then shown = { key = key } end
        -- (never silent: a callout that can't show says why, in chat and in /kit debug)
        if not ok then HK:Print("hint: " .. tostring(res)) if HK.DebugLog then HK:DebugLog("hint", tostring(res)) end end
        if ok and not res then HK:Print("hint: the callout couldn't be made") end
        return
      end
    end
  end
end

-- where a hint points; called by the frames and the setup window as they appear
-- (region: any frame or text in the tab; point: one of HK.TipPoint)
-- textKey: another TEXT entry for this step (the paladin's Buffs tab)
function HK:HintTarget(key, parent, point, region, textKey)
  targets[key] = { parent = parent, point = point, region = region, textKey = textKey }
  self:NextHint()
end

-- put the open hint away without marking it seen (it comes back later), e.g. for /kit shot
function HK:HideHint()
  closeTip(false)
end

-- the player did the thing: close that hint for good and move on
function HK:HintDone(key)
  if not self.db or seen(key) then return end
  markSeen(key)
  if shown and shown.key == key then closeTip(false) end
  C_Timer.After(0.3, function() HK:NextHint() end)
end

-- Our own callout: Blizzard's glow box and arrow art (the game's tutorial look), but sized to
-- its text with even padding, pointing right at a target on its right. Blizzard's HelpTip has a
-- fixed 226 px width and a huge arrow, too big next to a frame.
function HK:NewCallout()
  local ok, box = pcall(CreateFrame, "Frame", nil, UIParent, "GlowBoxTemplate")
  if not ok or not box then return nil end
  -- one layer above the windows: a callout always sits on top of the window it explains (the setup
  -- window is raised in front of Edit Mode's panel while it is open)
  box:SetFrameStrata("FULLSCREEN_DIALOG")
  box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  box.text:SetPoint("CENTER")
  local ok2, arrow = pcall(CreateFrame, "Frame", nil, box, "GlowBoxArrowTemplate")
  if ok2 and arrow then
    -- the template points down; turned a quarter to point right, at the frame
    -- the art has its own large size and a wide soft glow: size the image itself, drop the glow
    arrow:SetSize(16, 16)
    arrow:SetPoint("LEFT", box, "RIGHT", -2, 0)
    if arrow.Glow then arrow.Glow:Hide() end
    if arrow.Arrow then
      arrow.Arrow:ClearAllPoints()
      arrow.Arrow:SetPoint("CENTER")
      arrow.Arrow:SetSize(16, 16)
      if arrow.Arrow.SetRotation then arrow.Arrow:SetRotation(math.rad(90)) end
    end
    box.arrow = arrow
  end
  box:Hide()
  return box
end

local PAD = 16          -- padding all around the text
local MAX_TEXT = 220    -- longer texts wrap
function HK:PlaceCallout(box, target, text)
  box.text:SetWidth(0)
  box.text:SetText(text)
  local full = box.text.GetUnboundedStringWidth and box.text:GetUnboundedStringWidth() or box.text:GetStringWidth()
  local w = math.min(full, MAX_TEXT)
  box.text:SetWidth(w)
  box:SetSize(w + PAD * 2, box.text:GetStringHeight() + PAD * 2)
  box:ClearAllPoints()
  box:SetPoint("RIGHT", target, "LEFT", -20, 0)
  box:Show()
end

-- Quick Buff, the first time its button appears: our own callout on its left, gone at the first
-- click (HintOnceDone) or with the welcome replay
local qbCallout
function HK:QuickBuffHint(button)
  if not self.db or seen("quickbuff") or InCombatLockdown() then return end
  if self.WelcomeBusy and self:WelcomeBusy() then return end
  if not (button and button:IsVisible()) then return end
  qbCallout = qbCallout or self:NewCallout()
  if not qbCallout or qbCallout:IsShown() then return end
  self:PlaceCallout(qbCallout, button, L[TEXT.quickbuff])
end

function HK:HintOnceDone(key)
  if key == "quickbuff" and qbCallout then qbCallout:Hide() end
  if not self.db or seen(key) then return end
  markSeen(key)
end

-- /kit hints: show them all again
function HK:ResetHints()
  self.db.hints = { welcome = self.db.hints and self.db.hints.welcome }
  closeTip(false) -- (not marked seen: the list was just emptied)
  self:NextHint()
end

