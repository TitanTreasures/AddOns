local _, HK = ...
local L = HK.L

-- Edit Mode: while it is open, your frames get the same box Blizzard's frames get (the game's own
-- Edit Mode art, read from the player frame's selection box), with "HealKit" on it, and you drag
-- the box to move them. Nothing here touches Edit Mode itself: HealKit is not one of its systems
-- (not in its list, not saved in its layouts, no Blizzard settings panel), because writing into
-- Edit Mode taints it and Blizzard's own saving can then be blocked. Only hooks and our own frames.
if not EditModeManagerFrame then return end

local HIGHLIGHT, SELECTED = "editmode-actionbar-highlight-nineslice", "editmode-actionbar-selected-nineslice"
local function hasAtlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil end
if not hasAtlas(HIGHLIGHT .. "-corner") then return end -- (no Edit Mode art: the Move bar still works)
local HAS_SELECTED = hasAtlas(SELECTED .. "-corner")

local function corner(tex, atlas, flipX, flipY)
  local i = C_Texture.GetAtlasInfo(atlas)
  if not i then return end
  local l, r, t, b = i.leftTexCoord, i.rightTexCoord, i.topTexCoord, i.bottomTexCoord
  if flipX then l, r = r, l end
  if flipY then t, b = b, t end
  tex:SetTexture(i.file or i.filename)
  tex:SetTexCoord(l, r, t, b)
end

-- one nine-slice in the given art: corners 16 x 16, edges tiled between them, the center filled
local function nineSlice(box, layer, sub)
  local t = {}
  local function tex() return box:CreateTexture(nil, layer, nil, sub) end
  for _, c in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
    t[c] = tex()
    t[c]:SetSize(16, 16)
    t[c]:SetPoint(c)
  end
  t.top, t.bottom, t.left, t.right, t.center = tex(), tex(), tex(), tex(), tex()
  t.top:SetPoint("TOPLEFT", t.TOPLEFT, "TOPRIGHT")
  t.top:SetPoint("BOTTOMRIGHT", t.TOPRIGHT, "BOTTOMLEFT")
  t.bottom:SetPoint("TOPLEFT", t.BOTTOMLEFT, "TOPRIGHT")
  t.bottom:SetPoint("BOTTOMRIGHT", t.BOTTOMRIGHT, "BOTTOMLEFT")
  t.left:SetPoint("TOPLEFT", t.TOPLEFT, "BOTTOMLEFT")
  t.left:SetPoint("BOTTOMRIGHT", t.BOTTOMLEFT, "TOPRIGHT")
  t.right:SetPoint("TOPLEFT", t.TOPRIGHT, "BOTTOMLEFT")
  t.right:SetPoint("BOTTOMRIGHT", t.BOTTOMRIGHT, "TOPRIGHT")
  -- (the fill reaches under the border, 8 in from the edge: Blizzard's player frame box is
  -- 208 x 82 with a 192 x 66 center)
  t.center:SetPoint("TOPLEFT", 8, -8)
  t.center:SetPoint("BOTTOMRIGHT", -8, 8)
  function t:Paint(art)
    -- one corner piece mirrored into four, like Blizzard's own nine-slice (flipped inside the
    -- atlas' own coordinates: SetTexCoord alone would read the whole file)
    corner(self.TOPLEFT, art .. "-corner", false, false)
    corner(self.TOPRIGHT, art .. "-corner", true, false)
    corner(self.BOTTOMLEFT, art .. "-corner", false, true)
    corner(self.BOTTOMRIGHT, art .. "-corner", true, true)
    -- (the "_" and "!" atlases tile by themselves along the edge)
    self.top:SetAtlas("_" .. art .. "-edgetop")
    self.bottom:SetAtlas("_" .. art .. "-edgebottom")
    self.left:SetAtlas("!" .. art .. "-edgeleft")
    self.right:SetAtlas("!" .. art .. "-edgeright")
    self.center:SetAtlas(art .. "-center")
  end
  function t:SetShown(on) for _, x in pairs(self) do if type(x) == "table" and x.SetShown then x:SetShown(on) end end end
  return t
end

local issecret = HK.issecret
local boxes = {}
local editing -- Edit Mode is open

-- the screen rectangle of everything visible under a container (our frames, the pets, the target)
local function bounds(root, skip)
  local rect = {}
  local function walk(f, depth)
    if depth > 4 or f == skip or not f:IsVisible() then return end
    if f:GetAttribute("unit") then
      -- the frame and what hangs off it (its trim and bars reach past the button itself)
      local function add(x, d)
        if not x:IsVisible() then return end
        local l, r, top, b = x:GetLeft(), x:GetRight(), x:GetTop(), x:GetBottom()
        -- (bars sized by health have secret positions on Forever: those can't be compared, skip them)
        if l and not (issecret(l) or issecret(r) or issecret(top) or issecret(b)) then
          local s = x:GetEffectiveScale()
          l, r, top, b = l * s, r * s, top * s, b * s
          rect.l = math.min(rect.l or l, l) rect.r = math.max(rect.r or r, r)
          rect.t = math.max(rect.t or top, top) rect.b = math.min(rect.b or b, b)
        end
        if d < 2 then for _, ch in ipairs({ x:GetChildren() }) do add(ch, d + 1) end end
      end
      add(f, 0)
      return
    end
    for _, ch in ipairs({ f:GetChildren() }) do walk(ch, depth + 1) end
  end
  walk(root, 0)
  return rect
end

local function makeBox(anchor, label)
  local box = CreateFrame("Frame", nil, UIParent)
  box:SetFrameStrata("HIGH")
  box:SetClampedToScreen(false)
  box.art = nineSlice(box, "BORDER", 0)
  box.art:Paint(HIGHLIGHT)
  -- hovered: the same art again on top, like Blizzard's MouseOverHighlight
  box.hover = nineSlice(box, "BORDER", 1)
  box.hover:Paint(HIGHLIGHT)
  box.hover:SetShown(false)
  -- hovered, like Blizzard's: "Click To Edit" across the box, and the frame's name in a small
  -- tooltip that follows the cursor. A click opens HealKit's setup (our settings, not Edit Mode's)
  -- (Blizzard's label font, read from the player frame's selection box)
  local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  fs:SetPoint("CENTER")
  fs:SetWordWrap(false)
  -- (Blizzard's own string, so every client reads the words its Edit Mode uses)
  fs:SetText(_G.HUD_EDIT_MODE_INSTRUCTIONS_CLICK_TO_EDIT or L["Click To Edit"])
  fs:Hide()
  box:EnableMouse(true)
  box:RegisterForDrag("LeftButton")
  local function lit(on)
    box.hover:SetShown(on)
    fs:SetShown(on)
    -- a narrow frame: the words shrink to fit inside the box instead of spilling out
    if on and fs.SetTextScale then
      fs:SetTextScale(1)
      local w, room = fs:GetUnboundedStringWidth(), box:GetWidth() - 16
      if w > room and room > 0 then fs:SetTextScale(room / w) end
    end
    if on then
      GameTooltip:SetOwner(box, "ANCHOR_CURSOR_RIGHT", 12, 4)
      GameTooltip:SetText(type(label) == "function" and label() or label, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
      GameTooltip:Show()
    elseif GameTooltip:IsOwned(box) then
      GameTooltip:Hide()
    end
  end
  box:SetScript("OnEnter", function() lit(true) end)
  box:SetScript("OnLeave", function() if HK.moving ~= anchor then lit(false) end end)
  box:SetScript("OnMouseUp", function(_, button)
    if button ~= "LeftButton" or box.dragged then box.dragged = nil return end
    if not (_G.HealKitConfig and _G.HealKitConfig:IsShown()) then HK:ToggleConfig() end

  end)
  box:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    box.dragged = true
    if HAS_SELECTED then box.art:Paint(SELECTED) box.hover:Paint(SELECTED) end
    anchor:StartMoving()
    HK.moving = anchor
  end)
  box:SetScript("OnDragStop", function()
    HK:StopMoving()
    box.art:Paint(HIGHLIGHT) box.hover:Paint(HIGHLIGHT)
    lit(box:IsMouseOver())
  end)
  box.anchor = anchor
  box:Hide()
  return box
end

-- place a box over what it moves, pinned to that anchor (so it rides along during a drag); with
-- nothing to show yet (solo frames off, no target), a frame-sized box where the frames start
local function placeBox(box, rect)
  local a, ui = box.anchor, UIParent:GetEffectiveScale()
  local ax, ay = a:GetLeft(), a:GetTop()
  if not ax then box:Hide() return end
  local as = a:GetEffectiveScale()
  ax, ay = ax * as, ay * as
  if not rect.l then
    local k = HK:FrameScale() * ui
    rect = { l = ax, t = ay, r = ax + HK.db.width * k, b = ay - HK.db.height * k }
  end
  local pad = 8 * ui -- (a few pixels past the frame on every side, like Blizzard's boxes)
  box:ClearAllPoints()
  -- (the box lives at UIParent's scale: offsets and size in its units)
  box:SetPoint("TOPLEFT", a, "TOPLEFT", (rect.l - pad - ax) / ui, (rect.t + pad - ay) / ui)
  box:SetSize((rect.r - rect.l + 2 * pad) / ui, (rect.t - rect.b + 2 * pad) / ui)
  box:Show()
end

-- Quick Buff's box (its own spot): the button itself when it shows, else a button-sized box where it
-- will come (it shows only when someone needs a buff)
local function buffRect()
  local b = _G.HealKitBuffButton
  if b and b:IsVisible() then
    local l, r, t, btm = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
    if l then
      local s = b:GetEffectiveScale()
      return { l = l * s, r = r * s, t = t * s, b = btm * s }
    end
  end
  local a = HK.buffAnchor
  local ax, ay = a:GetLeft(), a:GetTop()
  if not ax then return {} end
  local s = a:GetEffectiveScale()
  return { l = ax * s, t = ay * s, r = (ax + HK.db.width) * s, b = (ay - 34) * s }
end

function HK:RefreshEditBoxes()
  if not boxes.frames then
    if not self.anchor then return end
    -- (with a look per group size, the box names the one you'd move: each keeps its own spot)
    boxes.frames = makeBox(self.anchor, function()
      local d = HK.db
      if not (d.perGroup and HK.LayoutText) then return "HealKit" end
      return "HealKit " .. HK.DOT .. " " .. HK:LayoutText("tab", d.activeLayout or "solo")
    end)
    boxes.target = makeBox(self.targetAnchor, L["Target"])
  end
  if not boxes.buff and self.buffAnchor then boxes.buff = makeBox(self.buffAnchor, L["Quick Buff"]) end
  -- (Edit Mode really on screen, not only our flag: a box left up outside it would sit over other
  -- windows and move the frames on a click)
  local show = editing and EditModeManagerFrame:IsShown() and not InCombatLockdown() and not self.shotActive
  if not show then
    for _, b in pairs(boxes) do b:Hide() end
    return
  end
  -- Quick Buff in its own spot: its own box, whatever Show frames says (it works without the frames)
  if boxes.buff then
    if self.db.buffHelper and self.BuffPlace and self:BuffPlace() == "own" then placeBox(boxes.buff, buffRect())
    else boxes.buff:Hide() end
  end
  if self:ShowMode() == "never" then -- (and while hidden with the hide/show key)
    boxes.frames:Hide()
    boxes.target:Hide()
    return
  end
  -- (the target frame hangs under the frames' anchor: attached above them it is part of their
  -- box; in its own spot it gets its own box)
  local own = self:TargetMode() == "own"
  placeBox(boxes.frames, bounds(self.anchor, own and self.targetFrame or nil))
  if own then placeBox(boxes.target, bounds(self.targetFrame)) else boxes.target:Hide() end
end

-- the setup window one layer up while Edit Mode is open: both sit in DIALOG, and Edit Mode's panel
-- brings itself forward whenever it's touched, so ours would show its slots over that panel with its
-- background behind it. FULLSCREEN is above the panel and under our callouts
local function windowLayer()
  local c = _G.HealKitConfig
  local want = editing and "FULLSCREEN" or "DIALOG"
  if c and c:GetFrameStrata() ~= want then
    c:SetFrameStrata(want)
    HK:HideHint() -- (an open hint comes back a moment later in the window's new layer, not marked seen)
  end
end
local hooked -- (ToggleConfig is defined in Config.lua, which loads after this file: hooked on first use)
local function hookWindow()
  if hooked or not HK.ToggleConfig then return end
  hooked = true
  hooksecurefunc(HK, "ToggleConfig", windowLayer)
end

-- (an error here must never stay silent: the boxes would just not show)
local function refresh()
  local ok, err = pcall(HK.RefreshEditBoxes, HK)
  if not ok then HK:Print("Edit Mode: " .. tostring(err)) end
end
EditModeManagerFrame:HookScript("OnShow", function()
  editing = true
  hookWindow()
  windowLayer()
  refresh()
end)
EditModeManagerFrame:HookScript("OnHide", function()
  editing = nil
  refresh() -- (boxes away first: nothing after this can leave them up)
  HK:StopMoving()
  windowLayer()
end)

-- the group changes while Edit Mode is open (someone joins, a frame grows): the box follows after a
-- moment; a fight takes the boxes away (nothing moves in combat) and they come back after it
local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
  if not editing then return end
  if event == "PLAYER_REGEN_DISABLED" then
    for _, b in pairs(boxes) do b:Hide() end
  else
    C_Timer.After(0.2, refresh)
  end
end)
