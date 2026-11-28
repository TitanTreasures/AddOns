local _, ns = ...

-- The stat weights editor (the Stat weights panel's Edit Mode button): a
-- wide window over the addon's, for the picked profile's weights in all its
-- level ranges at once, and for the ranges themselves.
--   Edit stat weights                                              x
--   [icon] [ Custom    ]  Warrior Fury · Dual wield      Undo  Redo
--   Levels [20] – [24]  <  >                                  Split
--   [1-9][10-14][15-19][|20-24|][25-29][30-34] ... [55-59][60]
--                    ▲ 23
--   Add stat    All   1-9  10-14  15-19  20-24  ...  55-59   60
--   Strength   [   ]  [2]   [2]    [2]    [2]         [2]   [2.2]
--   ...
--   Revert all                            Not saved   Cancel  Save
-- Ranges: a click on a bar (or a column's head, or the arrows) selects a
-- range; its two edges are handles to drag (mouse wheel over one: a level),
-- or its first and last level are typed in the boxes. The range next to it
-- gives way, and one squeezed to nothing is gone with its weights (back when
-- the handle goes back before it's let go: WP.MoveEdge). Level 1 and the top
-- level stay covered. Split halves the selected range.
-- Weights: a column per range, a row per stat in use (Add stat lists the
-- rest), every number in the same white (none marked as not the defaults':
-- beside Revert all, which goes back to the profile as saved, that was
-- confusing). The All column sets a stat in every range, and shows a number
-- only where all agree. Revert all puts back the profile as it is saved
-- (the ranges, weights, name and icon the editor opened with), as one more
-- step, so Undo brings the changes back.
-- The first line's icon button opens the icon picker (the panel's), and
-- the box beside it holds the profile's name, to change.
-- It works on a copy (the draft), the name and icon too: nothing changes
-- until Save. While it is open the rest of the addon's window is dimmed and
-- takes no clicks: what shows of the window under it, My gear, the wish
-- list, the Stat weights panel. As it opens, a streak of the accent color
-- runs once round its border (Sweep).
-- Undo and Redo (Ctrl+Z, Ctrl+Y or Ctrl+Shift+Z) step through the changes
-- made since it opened: one step per drag, per box typed in, per button.
-- Cancel throws the changes away. Closing it with changes not saved (its x,
-- Escape, the window closing under it) asks: Save, Don't save, Keep
-- editing (a click on the dimmed editor is Keep editing too). In combat nothing is asked: it closes, keeps the draft, and asks
-- when the fight is over.

local UI, W, T, L = ns.UI, ns.Widgets, ns.Theme, ns.L
local WP = ns.WeightProfiles

local E = {}
ns.WeightsEditor = E

local WIDTH = 860 -- (the window's, UI.lua)
local PAD = 14
local ROW = 20
local MAX_ROWS = 18 -- stats in view; more scroll
local TRACK = 22 -- the ranges' bars
local ALL_WIDTH, COL_MAX = 54, 62
local UNDO_STEPS = 50
local FONT = "ForeverLevelingBiSFontHighlightSmall"
local GREY = "|cff999999"
local MEDIA = "Interface\\AddOns\\ForeverLevelingBiS\\Media\\"

local editor, question, watch
-- What is being edited: { id (the profile's), classFile, spec, setup, level
-- (yours as it opened), brackets (the copy worked on), name and icon (as
-- they will be), sel (the selected range), undo and redo = { { brackets,
-- sel, name, icon }... }, token (what the last
-- undo step was for: typing on in the same place adds none), shown = { [stat
-- key] = true } (the rows), first (rows scrolled past), capped (whether a
-- range that reaches the top level has hit caps) }. Kept while the editor is
-- closed with changes not saved, until they are saved or dropped.
local draft
local drag -- a handle being dragged: { side, snap (the ranges as it began), sel, at, gone }
local focused -- the box being typed in

local function Target()
    if draft then return WP.ById(draft.id) end
end

-- Whether the draft differs from its profile (one deleted meanwhile: no).
local function Dirty()
    local p = Target()
    return p ~= nil and not (WP.SameBrackets(draft.brackets, p.brackets) and draft.name == p.name
        and draft.icon == p.icon)
end

-- Lets go of the box being typed in, which takes its number.
local function Settle()
    if focused then focused:ClearFocus() end
end

-- A step for Undo: the draft as it is, before a change. `token`: none when
-- the last step was for the same thing (a handle wheeled on).
local function Remember(state)
    local undo = draft.undo
    undo[#undo + 1] = state
    if #undo > UNDO_STEPS then table.remove(undo, 1) end
    draft.redo = {}
end

local function Push(token)
    if token and draft.token == token then return end
    draft.token = token
    Remember({ brackets = WP.CopyBrackets(draft.brackets), sel = draft.sel, name = draft.name, icon = draft.icon })
end

-- The draft's ranges made `brackets` (range `sel` selected), if they differ: a step.
local function Change(brackets, sel, token)
    if WP.SameBrackets(brackets, draft.brackets) then
        draft.sel = sel or draft.sel
        return
    end
    Push(token)
    draft.brackets, draft.sel = brackets, sel or draft.sel
end

-- One step back ("undo", "redo") or forward again ("redo", "undo"). (A box
-- being typed in is taken first: its number is the step undone.)
local function Step(from, to)
    if not draft or drag then return end
    Settle()
    local state = table.remove(draft[from])
    if not state then return end
    local back = draft[to]
    back[#back + 1] = { brackets = draft.brackets, sel = draft.sel, name = draft.name, icon = draft.icon }
    draft.brackets, draft.sel, draft.name, draft.icon = state.brackets, state.sel, state.name, state.icon
    draft.token = nil
    E.Update()
end

function E.Undo() Step("undo", "redo") end
function E.Redo() Step("redo", "undo") end

-- Whether stat `s` has a weight to set in range `i`: +1% hit over cap only
-- where the weights have hit caps, in the range that reaches the top level.
local function Counts(s, i)
    return not s.capsOnly or (draft.capped and i == #draft.brackets)
end

local function Value(key, stats)
    return WP.Shown(draft.classFile, draft.spec, key, stats)
end

-- The rows: every stat with a weight in a range, once it has one; those the
-- defaults weigh, from the start; and those added (Add stat).
local function Rows()
    for _, b in ipairs(draft.brackets) do
        for _, s in ipairs(ns.WeightStats) do
            if not draft.shown[s.key] and Value(s.key, b.stats) ~= 0 then draft.shown[s.key] = true end
        end
    end
    local rows, hidden = {}, {}
    for _, s in ipairs(ns.WeightStats) do
        if draft.shown[s.key] then rows[#rows + 1] = s else hidden[#hidden + 1] = s end
    end
    return rows, hidden
end

local function Able(b, on)
    b:SetEnabled(on)
    b:SetAlpha(on and 1 or 0.4)
end

-- Dims (`on`) what shows of the window under the editor and its docked
-- panels (UI.Docked; the Stat weights panel has its own cover, which stays
-- while the question is up: WeightsPanel.Cover): a dark cover over each,
-- which takes the clicks. The window's is a level under the editor.
local covers = {}
local function Dim(on)
    for _, c in ipairs(covers) do c:Hide() end
    if not (on and editor) then return end
    local frame = UI.Frame()
    local panels = UI.Docked()
    panels[#panels + 1] = frame
    for _, f in ipairs(panels) do
        if f ~= (ns.WeightsPanel.Parts()) then
            local c = f.editCover
            if not c then
                c = CreateFrame("Frame", nil, f)
                c:SetAllPoints(f)
                c:EnableMouse(true)
                local shade = c:CreateTexture(nil, "BACKGROUND")
                shade:SetAllPoints(c)
                shade:SetColorTexture(0, 0, 0, 0.5)
                f.editCover = c
                covers[#covers + 1] = c
            end
            c:SetFrameLevel(f == frame and editor:GetFrameLevel() - 1 or f:GetFrameLevel() + 30)
            c:Show()
        end
    end
end

-- The opening sweep: a streak of the accent color runs once round the
-- editor's border, clockwise from its top left corner, bright at its head
-- and fading along its tail, slowing as it comes round, and is gone. Each
-- side of the border has a thin line and a wider, fainter one under it (the
-- glow), showing the part of the streak that is on that side.
local SWEEP_TIME, SWEEP_SHARE = 1.3, 0.3 -- seconds a lap; the streak's length, of the border's
local SWEEP_LINE, SWEEP_GLOW = 2, 6

local function SweepShade(tex, orientation, r, g, b, from, to)
    local ok = CreateColor and pcall(tex.SetGradient, tex, orientation, CreateColor(r, g, b, from), CreateColor(r, g, b, to))
    if not ok then tex:SetVertexColor(r, g, b, (from + to) / 2) end -- (no gradients: evenly lit)
end

-- The streak with its head `head` along the border (0: the top left corner,
-- clockwise) and `len` long, on sweep frame `s` of a border w by h, `inset` in.
local function SweepDraw(s, head, len, w, h, inset, r, g, b)
    local tail = head - len
    local sides = { { 0, w }, { w, w + h }, { w + h, 2 * w + h }, { 2 * w + h, 2 * (w + h) } }
    for i, side in ipairs(sides) do
        local a, z = math.max(tail, side[1]), math.min(head, side[2])
        for layer = 1, 2 do
            local tex = s.lines[(layer - 1) * 4 + i]
            if z <= a then
                tex:Hide()
            else
                local thick = layer == 1 and SWEEP_LINE or SWEEP_GLOW
                local dim = layer == 1 and 1 or 0.3
                local from, to = (a - tail) / len * dim, (z - tail) / len * dim
                local at, long = a - side[1], z - a
                tex:ClearAllPoints()
                if i == 1 then -- (the top: left to right)
                    tex:SetPoint("TOPLEFT", s, "TOPLEFT", inset + at, -inset)
                    tex:SetSize(long, thick)
                    SweepShade(tex, "HORIZONTAL", r, g, b, from, to)
                elseif i == 2 then -- (the right side: down)
                    tex:SetPoint("TOPRIGHT", s, "TOPRIGHT", -inset, -(inset + at))
                    tex:SetSize(thick, long)
                    SweepShade(tex, "VERTICAL", r, g, b, to, from)
                elseif i == 3 then -- (the bottom: right to left)
                    tex:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -(inset + at), inset)
                    tex:SetSize(long, thick)
                    SweepShade(tex, "HORIZONTAL", r, g, b, to, from)
                else -- (the left side: up)
                    tex:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", inset, inset + at)
                    tex:SetSize(thick, long)
                    SweepShade(tex, "VERTICAL", r, g, b, from, to)
                end
                tex:Show()
            end
        end
    end
end

local function Sweep()
    local f = editor
    local s = f.sweep
    if not s then
        s = CreateFrame("Frame", nil, f)
        s:SetAllPoints(f)
        s:SetFrameLevel(f:GetFrameLevel() + 25) -- (over its contents, under the question's dimming)
        s.lines = {}
        for i = 1, 8 do
            local tex = s:CreateTexture(nil, "OVERLAY", nil, i > 4 and 1 or 2)
            tex:SetColorTexture(1, 1, 1, 1)
            tex:SetBlendMode("ADD")
            s.lines[i] = tex
        end
        f.sweep = s
    end
    local inset = T.Classic() and 5 or 0 -- (Classic: on the dialog border's line)
    local w, h = f:GetWidth() - 2 * inset, f:GetHeight() - 2 * inset
    local border = 2 * (w + h)
    local len = border * SWEEP_SHARE
    local r, g, b = T.Accent()
    s.elapsed = 0
    s:SetScript("OnUpdate", function(self, dt)
        self.elapsed = self.elapsed + (dt or 0)
        local k = math.min(1, self.elapsed / SWEEP_TIME)
        SweepDraw(self, (1 - (1 - k) ^ 2) * (border + len), len, w, h, inset, r, g, b)
        if k >= 1 then
            self:SetScript("OnUpdate", nil)
            self:Hide()
        end
    end)
    s:Show()
end

---------------------------------------------------------------- closing

local function Forget()
    draft, drag = nil, nil
    if question then question:Hide() end
    if editor then editor:Hide() end
    ns.WeightsPanel.Cover(false)
end

-- Save: the profile takes the draft.
local function Commit()
    Settle()
    local p = Target()
    if p then
        WP.SetBrackets(p, draft.brackets)
        p.icon = draft.icon
        if draft.name ~= p.name then WP.Rename(draft.classFile, draft.spec, draft.setup, p, draft.name) end
    end
    Forget()
    UI.Refresh()
end

-- The question for a draft with changes not saved, over the editor while it
-- shows (dimmed under it), else in the middle of the screen. `alert`: it
-- comes up by itself (after a fight), with the game's sound for that.
local function Question()
    if question then return question end
    local q = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    q:SetFrameStrata("FULLSCREEN_DIALOG")
    q:EnableMouse(true)
    if T.Classic() then
        W.Window(q, true)
    else
        W.Backdrop(q, T.WINDOW[1], T.WINDOW[2], T.WINDOW[3], 1)
        q:SetBackdropBorderColor(T.Accent())
    end
    q.text = q:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    q.text:SetPoint("TOP", q, "TOP", 0, -20)
    q.save = W.FitButton(W.FlatButton(q, L["Save"], 70, 22))
    q.save:SetScript("OnClick", Commit)
    q.drop = W.FitButton(W.FlatButton(q, L["Don't save"], 70, 22))
    q.drop:SetPoint("LEFT", q.save, "RIGHT", 6, 0)
    q.drop:SetScript("OnClick", Forget)
    q.keep = W.FitButton(W.FlatButton(q, L["Keep editing"], 70, 22))
    q.keep:SetPoint("LEFT", q.drop, "RIGHT", 6, 0)
    q.keep:SetScript("OnClick", function()
        q:Hide()
        if not editor:IsVisible() then
            if not UI.Frame():IsShown() then UI.Toggle() end
            editor:Show()
        end
    end)
    q:SetScript("OnHide", function() if editor then editor.dim:Hide() end end)
    q:Hide()
    question = q
    return q
end

local function Ask(alert)
    local p = Target()
    if not p then return Forget() end
    local q = Question()
    q.text:SetText(string.format(L["Save your changes to %s?"], draft.name))
    local buttons = q.save:GetWidth() + q.drop:GetWidth() + q.keep:GetWidth() + 12
    local width = math.max(q.text:GetStringWidth(), buttons) + 48
    q:SetSize(width, 92)
    q.save:ClearAllPoints()
    q.save:SetPoint("BOTTOMLEFT", q, "BOTTOMLEFT", (width - buttons) / 2, 18)
    W.SetActive(q.save, true)
    q:SetScale(UI.Frame():GetEffectiveScale() / UIParent:GetEffectiveScale())
    q:ClearAllPoints()
    if editor:IsVisible() then
        q:SetPoint("CENTER", editor, "CENTER", 0, 30)
        editor.dim:Show()
    else
        q:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end
    q:Show()
    ns.WeightsPanel.Cover(true)
    if alert and PlaySound and SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE then PlaySound(SOUNDKIT.IG_PLAYER_INVITE) end
end

-- The editor's x and Escape: asks when there are changes not saved (in
-- combat it closes, and its OnHide leaves the question for after the fight).
function E.Close()
    if not draft then return editor and editor:Hide() end
    Settle()
    if not Dirty() then return Forget() end
    if InCombatLockdown() then return editor:Hide() end
    Ask()
end

-- The editor's keys, while it shows out of combat: the frame takes the
-- keyboard and passes on every key but its own (a frame can't change what it
-- passes on in combat, so it lets go of the keyboard as a fight starts).
local function Keys(on)
    if not editor or InCombatLockdown() then return end
    if on then editor:SetPropagateKeyboardInput(true) end
    editor:EnableKeyboard(on)
end

local function KeyAction(key)
    local ctrl = IsControlKeyDown and IsControlKeyDown()
    if key == "ESCAPE" then return "close" end
    if ctrl and key == "Z" then return (IsShiftKeyDown and IsShiftKeyDown()) and "redo" or "undo" end
    if ctrl and key == "Y" then return "redo" end
end

local function OnKey(self, key)
    if InCombatLockdown() then return end
    local action = KeyAction(key)
    self:SetPropagateKeyboardInput(action == nil)
    if action == "close" then
        if question and question:IsShown() then question:Hide() else E.Close() end
    elseif action == "undo" then
        E.Undo()
    elseif action == "redo" then
        E.Redo()
    end
end

---------------------------------------------------------------- ranges

local function Select(i)
    if not draft or drag then return end
    Settle()
    draft.sel = math.max(1, math.min(#draft.brackets, i))
    draft.token = nil
    E.Update()
end

-- The boundary under the cursor: the level a range ending there ends at.
local function BoundaryAtCursor()
    local cx = GetCursorPosition and GetCursorPosition()
    local strip = editor.strip
    local left = strip:GetLeft()
    if not (cx and left) then return nil end
    return math.floor((cx / strip:GetEffectiveScale() - left) / strip.width * ns.MAX_LEVEL + 0.5)
end

local function StopDrag()
    if not drag then return end
    local d = drag
    drag = nil
    editor:SetScript("OnUpdate", nil)
    if draft then
        if not WP.SameBrackets(d.snap, draft.brackets) then -- (one step: back to the ranges as the drag began)
            Remember({ brackets = d.snap, sel = d.sel, name = draft.name, icon = draft.icon })
        end
        draft.token = nil
        E.Update()
    end
end

-- Moves the dragged edge to boundary `b`, from the ranges as the drag began.
local function DragTo(b)
    if not (drag and b) or b == drag.at then return end
    drag.at = b
    draft.brackets, draft.sel, drag.gone = WP.MoveEdge(drag.snap, drag.sel, drag.side, b)
    E.Update()
end

local function StartDrag(side)
    if not draft or drag then return end
    Settle()
    drag = { side = side, snap = WP.CopyBrackets(draft.brackets), sel = draft.sel }
    editor:SetScript("OnUpdate", function()
        if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then return StopDrag() end
        DragTo(BoundaryAtCursor())
    end)
end

-- The selected range's edge on `side` moved to boundary `b` (the level
-- boxes, the wheel over a handle).
local function MoveEdge(side, b, token)
    local out, sel = WP.MoveEdge(draft.brackets, draft.sel, side, b)
    Change(out, sel, token)
    E.Update()
end

local function Wheel(side, delta)
    if not draft or drag then return end
    Settle()
    local from, to = WP.RangeLevels(draft.brackets, draft.sel)
    MoveEdge(side, (side == "left" and from - 1 or to) + (delta > 0 and 1 or -1), "wheel:" .. side)
end

local function CommitLevel(box)
    if not draft then return end
    local v = tonumber(box:GetText())
    if v and not box.cancel then
        v = math.max(1, math.min(ns.MAX_LEVEL, math.floor(v)))
        local out, sel = WP.MoveEdge(draft.brackets, draft.sel, box.side, box.side == "left" and v - 1 or v)
        Change(out, sel)
    end
    box.cancel = nil
    E.Update()
end

---------------------------------------------------------------- weights

-- The number typed in a weight box, taken: into its range, or (the All
-- column's) into every range the stat counts in.
local function CommitWeight(box)
    if not draft then return end
    local value = tonumber(box:GetText())
    local s = box.stat
    if s and value and math.abs(value) <= 100000 and not box.cancel then
        local out = WP.CopyBrackets(draft.brackets)
        for i, b in ipairs(out) do
            if (box.all or i == box.col) and Counts(s, i) and WP.Format(value) ~= WP.Format(Value(s.key, b.stats)) then
                WP.Put(b.stats, s.key, value)
            end
        end
        Change(out)
    end
    box.cancel = nil
    E.Update()
end

-- A weight box: as the panel's; Tab goes to the next range's (Shift: the one
-- before), Escape drops what was typed, Ctrl+Z and Ctrl+Y undo and redo.
local function WeightBox(parent)
    local box = W.EditBox(parent, 46, 17)
    box:SetJustifyH("RIGHT")
    box:SetMaxLetters(7)
    box:SetTextInsets(4, 4, 0, 0)
    box:HookScript("OnEditFocusGained", function(self)
        focused = self
        if draft and self.col and self.col ~= draft.sel and not drag then
            draft.sel = self.col
            E.Update()
        end
    end)
    box:HookScript("OnEditFocusLost", function(self)
        if focused == self then focused = nil end
        CommitWeight(self)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self.cancel = true
        self:ClearFocus()
    end)
    box:SetScript("OnTabPressed", function(self)
        local row = self.row and editor.cells[self.row]
        local to = row and self.col and row[self.col + ((IsShiftKeyDown and IsShiftKeyDown()) and -1 or 1)]
        if to and to:IsShown() and to.open then to:SetFocus() end
    end)
    box:SetScript("OnKeyDown", function(_, key)
        local action = KeyAction(key)
        if action == "undo" then E.Undo() elseif action == "redo" then E.Redo() end
    end)
    return box
end

-- The name typed in the name box, taken (cleaned as a profile's; at Save,
-- numbered if another profile has it: WP.Rename). An empty one changes nothing.
local function CommitName(box)
    if not draft then return end
    if not box.cancel and box:GetText():match("%S") then
        local name = WP.CleanName(box:GetText())
        if name ~= draft.name then
            Push()
            draft.name = name
        end
    end
    box.cancel = nil
    E.Update()
end

-- The editor's icon button's picker: the draft's icon.
local function DraftIcon()
    if not draft then return nil end
    return { classFile = draft.classFile, spec = draft.spec, icon = draft.icon,
             set = function(icon)
                 if not draft or icon == draft.icon then return end
                 Push()
                 draft.icon = icon
             end,
             after = function() E.Update() end }
end

---------------------------------------------------------------- the window

local function Create()
    if editor then return editor end
    local frame = UI.Frame()
    local inset = W.Inset()
    local x = PAD + inset
    local f = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    f:SetFrameLevel(frame:GetFrameLevel() + 40) -- (over everything in the window; its lists' popups are a strata above)
    f:SetSize(WIDTH, 500)
    f:SetPoint("TOP", frame, "TOP", 0, -(frame.dock and frame.dock.top or 0))
    f:SetClampedToScreen(true)
    -- (solid: the window under it would show through the opacity setting)
    if T.Classic() then W.Window(f) else W.Backdrop(f, T.WINDOW[1], T.WINDOW[2], T.WINDOW[3], 1) end
    f:EnableMouse(true)
    W.TitleBand(f, L["Edit stat weights"], "ForeverLevelingBiSFontNormal", true)
    f.close = W.CloseButton(f, function() E.Close() end)
    if not T.Classic() then f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6) end
    editor = f

    -- The profile line: its icon button (the picker), its name in a box, and
    -- what it is for; Undo and Redo at its end.
    local lineY = -(W.TITLE_HEIGHT + 20 + inset)
    f.icon = W.FlatButton(f, "", 24, 24)
    f.icon:SetPoint("LEFT", f, "TOPLEFT", x, lineY)
    f.icon.icon = f.icon:CreateTexture(nil, "ARTWORK")
    f.icon.icon:SetPoint("TOPLEFT", 2, -2)
    f.icon.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    f.icon.icon:SetTexCoord(5 / 64, 59 / 64, 5 / 64, 59 / 64)
    f.icon:SetScript("OnClick", function(self)
        if not draft or drag then return end
        local _, _, _, picker = ns.WeightsPanel.Parts()
        if picker and picker:IsShown() and picker.anchor == self then return picker:Hide() end
        Settle()
        ns.WeightsPanel.PickIcon(self, f, DraftIcon)
    end)
    f.name = W.EditBox(f, 170, 22)
    f.name:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.name:SetMaxLetters(60)
    f.name:HookScript("OnEditFocusGained", function(self) focused = self end)
    f.name:HookScript("OnEditFocusLost", function(self)
        if focused == self then focused = nil end
        CommitName(self)
    end)
    f.name:SetScript("OnEscapePressed", function(self)
        self.cancel = true
        self:ClearFocus()
    end)
    f.what = f:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    f.what:SetPoint("LEFT", f.name, "RIGHT", 10, 0)
    f.redo = W.FitButton(W.FlatButton(f, L["Redo"], 50, 22))
    f.redo:SetPoint("RIGHT", f, "TOPRIGHT", -x, lineY)
    f.redo:SetScript("OnClick", E.Redo)
    f.undo = W.FitButton(W.FlatButton(f, L["Undo"], 50, 22))
    f.undo:SetPoint("RIGHT", f.redo, "LEFT", -4, 0)
    f.undo:SetScript("OnClick", E.Undo)

    -- The ranges: a box with the selected range's levels, the arrows and
    -- Split on its first line, then the track with its two handles, then the
    -- mark at your level (the strip's) and what a drag has squeezed out.
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    W.Box(box)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", x, lineY - 20)
    box:SetPoint("RIGHT", f, "RIGHT", -x, 0)
    box:SetHeight(92)
    f.rangeBox = box
    local levels = box:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    levels:SetPoint("LEFT", box, "TOPLEFT", 12, -20)
    levels:SetText(L["Levels"])
    local function LevelBox(side)
        local b = W.EditBox(box, 30, 20)
        b:SetJustifyH("CENTER")
        b:SetNumeric(true)
        b:SetMaxLetters(2)
        b:SetTextInsets(2, 2, 0, 0)
        b.side = side
        b:HookScript("OnEditFocusGained", function(self) focused = self end)
        b:HookScript("OnEditFocusLost", function(self)
            if focused == self then focused = nil end
            CommitLevel(self)
        end)
        b:SetScript("OnEscapePressed", function(self)
            self.cancel = true
            self:ClearFocus()
        end)
        return b
    end
    f.fromBox = LevelBox("left")
    f.fromBox:SetPoint("LEFT", levels, "RIGHT", 8, 0)
    local dash = box:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    dash:SetPoint("LEFT", f.fromBox, "RIGHT", 5, 0)
    dash:SetText("–")
    f.toBox = LevelBox("right")
    f.toBox:SetPoint("LEFT", dash, "RIGHT", 5, 0)
    f.prev = ns.WeightsPanel.Arrow(box, false, function() if draft then Select(draft.sel - 1) end end)
    f.prev:SetPoint("LEFT", f.toBox, "RIGHT", 12, 0)
    f.next = ns.WeightsPanel.Arrow(box, true, function() if draft then Select(draft.sel + 1) end end)
    f.next:SetPoint("LEFT", f.prev, "RIGHT", 4, 0)
    f.split = W.FitButton(W.FlatButton(box, L["Split"], 50, 20))
    f.split:SetPoint("RIGHT", box, "TOPRIGHT", -12, -20)
    f.split:SetScript("OnClick", function()
        if not draft or drag then return end
        Settle()
        Change(WP.Split(draft.brackets, draft.sel))
        E.Update()
    end)

    f.strip = ns.WeightsPanel.Strip(box, TRACK, Select)
    f.strip:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -40)
    f.trackWidth = WIDTH - 2 * x - 32
    f.handles = {}
    for _, side in ipairs({ "left", "right" }) do
        local h = CreateFrame("Button", nil, f.strip, "BackdropTemplate")
        h:SetSize(10, TRACK + 8)
        h:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        h:SetBackdropBorderColor(0.04, 0.05, 0.09, 1)
        h:SetFrameLevel(f.strip:GetFrameLevel() + 5)
        h:SetScript("OnMouseDown", function() StartDrag(side) end)
        h:SetScript("OnMouseUp", StopDrag)
        h:EnableMouseWheel(true)
        h:SetScript("OnMouseWheel", function(_, delta) Wheel(side, delta) end)
        f.handles[side] = h
    end
    T.Track(function()
        local r, g, b = T.Accent()
        for _, h in pairs(f.handles) do h:SetBackdropColor(r, g, b, 1) end
    end)
    f.gone = box:CreateFontString(nil, "OVERLAY", FONT)
    f.gone:SetPoint("TOP", f.strip, "BOTTOM", 0, -8)
    f.gone:SetTextColor(1, 0.42, 0.37)

    -- The weights: Add stat and the All column's head, a head per range, then
    -- the rows (made as they are needed: E.Update).
    f.gridTop = W.TITLE_HEIGHT + 20 + inset + 20 + 92 + 10
    f.add = W.FitButton(W.FlatButton(f, L["Add stat"], 70, 20))
    f.add:SetPoint("TOPLEFT", f, "TOPLEFT", x, -f.gridTop)
    f.add:SetScript("OnClick", function(self)
        if not draft then return end
        Settle()
        local _, hidden = Rows()
        local options = {}
        for _, s in ipairs(hidden) do options[#options + 1] = { text = s.label, value = s.key } end
        W.ShowPopup(self, options, function(key)
            if not draft then return end
            draft.shown[key] = true
            local rows = Rows()
            for i, s in ipairs(rows) do -- (scrolled into view)
                if s.key == key then draft.first = math.min(i - 1, math.max(draft.first, i - MAX_ROWS)) end
            end
            E.Update()
        end)
    end)
    f.allHead = f:CreateFontString(nil, "OVERLAY", W.LabelFont())
    f.allHead:SetText(L["All"])
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(T.BORDER[1], T.BORDER[2], T.BORDER[3], 1)
    f.rule:SetWidth(1)
    f.column = f:CreateTexture(nil, "BORDER") -- (the selected range's column, tinted)
    f.heads, f.labels, f.alls, f.cells = {}, {}, {}, {}
    f.labelWidth = 130
    T.Track(function()
        local labels = {}
        for i, s in ipairs(ns.WeightStats) do labels[i] = s.label end
        f.labelWidth = math.min(170, math.max(110, math.ceil(W.TextWidth(FONT, labels)) + 8))
        if f.built then E.Update() end
    end)
    f.bar = W.ScrollBar(f)
    f.bar:SetObeyStepOnDrag(true)
    f.bar:SetScript("OnValueChanged", function(_, value)
        value = math.floor((value or 0) + 0.5)
        if draft and value ~= draft.first then
            Settle()
            draft.first = value
            E.Update()
        end
    end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        if not draft then return end
        Settle()
        draft.first = draft.first - delta
        E.Update()
    end)

    -- The foot: Revert all; Not saved, Cancel, Save.
    local bottom = 10 + inset
    f.revert = W.FitButton(W.FlatButton(f, L["Revert all"], 60, 22))
    f.revert:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, bottom)
    f.revert:SetScript("OnClick", function()
        if not draft or drag then return end
        Settle()
        local p = Target()
        if not (p and Dirty()) then return end
        Push()
        draft.brackets, draft.name, draft.icon = WP.CopyBrackets(p.brackets), p.name, p.icon
        draft.sel = WP.RangeAt(draft.brackets, draft.level)
        E.Update()
    end)
    f.save = W.FitButton(W.FlatButton(f, L["Save"], 70, 22))
    f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -x, bottom)
    f.save:SetScript("OnClick", Commit)
    f.cancel = W.FitButton(W.FlatButton(f, L["Cancel"], 60, 22))
    f.cancel:SetPoint("RIGHT", f.save, "LEFT", -4, 0)
    f.cancel:SetScript("OnClick", Forget)
    f.dirty = f:CreateFontString(nil, "OVERLAY", FONT)
    f.dirty:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    f.dirty:SetText(L["Not saved"])
    f.dirty:SetTextColor(1, 0.6, 0)

    -- Under the question: the editor dimmed, taking no clicks.
    f.dim = CreateFrame("Frame", nil, f)
    f.dim:SetAllPoints(f)
    f.dim:SetFrameLevel(f:GetFrameLevel() + 30)
    f.dim:EnableMouse(true)
    -- (a click away from the question: on with the editing, as Keep editing)
    f.dim:SetScript("OnMouseDown", function() if question then question:Hide() end end)
    local shade = f.dim:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(f.dim)
    shade:SetColorTexture(0, 0, 0, 0.6)
    f.dim:Hide()

    f:SetScript("OnKeyDown", OnKey)
    f:SetScript("OnShow", function(self)
        if not draft then return self:Hide() end
        Keys(true)
        ns.WeightsPanel.Cover(true)
        Dim(true)
        E.Update()
        Sweep() -- (once it has its height)
        if question and question:IsShown() then Ask() end -- (over the editor now)
    end)
    -- (hidden by its x, or with the window: Escape, /bis. Changes not saved
    -- are kept and asked about, after the fight if there is one.)
    f:SetScript("OnHide", function()
        StopDrag()
        focused = nil
        Dim(false)
        W.HidePopup()
        ns.WeightsPanel.HideIconPicker(f.icon)
        if not draft then return end
        if not Dirty() then
            draft = nil
            ns.WeightsPanel.Cover(false)
        elseif not InCombatLockdown() then
            Ask()
        else -- (the panel as it was meanwhile: its Edit Mode opens the draft again)
            ns.WeightsPanel.Cover(false)
        end
    end)

    watch = CreateFrame("Frame")
    watch:RegisterEvent("PLAYER_REGEN_DISABLED")
    watch:RegisterEvent("PLAYER_REGEN_ENABLED")
    watch:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- (before the fight's lock: every key passed on, the keyboard let go)
            f:SetPropagateKeyboardInput(true)
            f:EnableKeyboard(false)
            return
        end
        if f:IsVisible() then return Keys(true) end
        if not draft or (question and question:IsShown()) then return end
        if Dirty() then Ask(true) else Forget() end
    end)

    f.built = true
    f:Hide()
    return f
end

---------------------------------------------------------------- drawing

local function Head(i)
    local b = editor.heads[i]
    if b then return b end
    b = CreateFrame("Button", nil, editor)
    b:SetHeight(20)
    b.text = b:CreateFontString(nil, "OVERLAY", FONT)
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    W.AddHighlight(b)
    b:SetScript("OnClick", function(self) Select(self.index) end)
    editor.heads[i] = b
    return b
end

local function Label(r)
    local fs = editor.labels[r]
    if not fs then
        fs = editor:CreateFontString(nil, "OVERLAY", FONT)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        editor.labels[r] = fs
    end
    return fs
end

local function Cell(r, c)
    local row = editor.cells[r]
    if not row then
        row = {}
        editor.cells[r] = row
    end
    if not row[c] then row[c] = WeightBox(editor) end
    return row[c]
end

local function AllBox(r)
    if not editor.alls[r] then
        editor.alls[r] = WeightBox(editor)
        editor.alls[r].all = true
    end
    return editor.alls[r]
end

-- A weight box showing `text`, typed in or not (`open`).
local function Fill(box, text, open)
    box.open = open
    if not box:HasFocus() then box:SetText(text) end
    box:EnableMouse(open)
    box:SetAlpha(open and 1 or 0.25)
    box:Show()
end

-- Draws the editor for the draft.
function E.Update()
    if not (editor and editor.built and draft and editor:IsShown()) then return end
    local p = Target()
    if not p then return Forget() end -- (the profile was deleted)
    local f, d = editor, draft
    local inset = W.Inset()
    local x = PAD + inset
    local n = #d.brackets
    d.sel = math.max(1, math.min(n, d.sel))
    local from, to = WP.RangeLevels(d.brackets, d.sel)

    f.icon.icon:SetTexture(WP.IconTexture(d.classFile, d.spec, d.icon))
    if not f.name:HasFocus() then f.name:SetText(d.name) end
    f.what:SetText(ns.WeightsPanel.ClassText(d.classFile) .. " "
        .. ns.SpecLabel(d.spec, d.classFile) .. GREY
        .. (ns.WeightProfiles.SharesSetups(d.classFile, d.spec) and ""
            or ("  ·  " .. ns.WeaponSetupLabel({ classFile = d.classFile, spec = d.spec, level = d.level }, d.setup, true)))
        .. "|r")
    Able(f.undo, #d.undo > 0)
    Able(f.redo, #d.redo > 0)

    -- The ranges.
    if not f.fromBox:HasFocus() then f.fromBox:SetText(from) end
    if not f.toBox:HasFocus() then f.toBox:SetText(to) end
    f.fromBox:EnableMouse(d.sel > 1) -- (level 1 and the top level stay covered)
    f.fromBox:SetAlpha(d.sel > 1 and 1 or 0.5)
    f.toBox:EnableMouse(d.sel < n)
    f.toBox:SetAlpha(d.sel < n and 1 or 0.5)
    f.prev.Able(d.sel > 1)
    f.next.Able(d.sel < n)
    Able(f.split, WP.CanSplit(d.brackets, d.sel))
    f.strip.Set(f.trackWidth, d.brackets, d.sel, d.level)
    for side, h in pairs(f.handles) do
        local shown = (side == "left" and d.sel > 1) or (side == "right" and d.sel < n)
        if shown then
            h:ClearAllPoints()
            h:SetPoint("CENTER", f.strip, "LEFT", (side == "left" and from - 1 or to) / ns.MAX_LEVEL * f.trackWidth, 0)
            h:Show()
        else
            h:Hide()
        end
    end
    local gone = {}
    for i, g in ipairs(drag and drag.gone or {}) do gone[i] = g[1] == g[2] and tostring(g[1]) or (g[1] .. "-" .. g[2]) end
    f.gone:SetText(#gone > 0 and string.format(L["%s gone"], table.concat(gone, ", ")) or "")

    -- The weights: the columns share the width left of the labels and the
    -- All column, COL_MAX wide at most.
    local rows, hidden = Rows()
    local visible = math.min(#rows, MAX_ROWS)
    d.first = math.max(0, math.min(#rows - visible, d.first))
    local barWidth = W.ScrollBarWidth() + 6
    local colsX = x + f.labelWidth + ALL_WIDTH + 10
    local colWidth = math.min(COL_MAX, math.floor((WIDTH - x - barWidth - colsX) / n))
    local boxWidth = colWidth - 4
    local headY = -f.gridTop
    local rowsTop = f.gridTop + 26
    Able(f.add, #hidden > 0)
    f.allHead:ClearAllPoints()
    f.allHead:SetPoint("CENTER", f, "TOPLEFT", x + f.labelWidth + ALL_WIDTH / 2, headY - 10)
    f.rule:ClearAllPoints()
    f.rule:SetPoint("TOPLEFT", f, "TOPLEFT", colsX - 6, headY)
    f.rule:SetHeight(26 + visible * ROW)
    local r, g, b = T.Accent()
    f.column:ClearAllPoints()
    f.column:SetPoint("TOPLEFT", f, "TOPLEFT", colsX + (d.sel - 1) * colWidth - 2, headY + 2)
    f.column:SetSize(colWidth, 30 + visible * ROW)
    f.column:SetColorTexture(r, g, b, 0.09)
    local you = WP.RangeAt(d.brackets, d.level)
    for c = 1, n do
        local a, z = WP.RangeLevels(d.brackets, c)
        local head = Head(c)
        head.index = c
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", f, "TOPLEFT", colsX + (c - 1) * colWidth - 2, headY)
        head:SetWidth(colWidth)
        head.text:SetText(a == z and tostring(a) or (a .. "-" .. z))
        if c == d.sel then
            head.text:SetTextColor(r, g, b)
        elseif c == you then
            head.text:SetTextColor(1, 1, 1)
        else
            head.text:SetTextColor(T.DIM[1], T.DIM[2], T.DIM[3])
        end
        head:Show()
    end
    for c = n + 1, #f.heads do f.heads[c]:Hide() end
    for row = 1, visible do
        local s = rows[d.first + row]
        local y = -(rowsTop + (row - 1) * ROW)
        local label = Label(row)
        label:ClearAllPoints()
        label:SetPoint("LEFT", f, "TOPLEFT", x, y - ROW / 2)
        label:SetWidth(f.labelWidth)
        label:SetText(s.label)
        label:Show()
        local same, first, any = true, nil, false
        for c = 1, n do
            local cell = Cell(row, c)
            local open = Counts(s, c)
            local v = Value(s.key, d.brackets[c].stats)
            cell.stat, cell.row, cell.col = s, row, c
            cell:ClearAllPoints()
            cell:SetPoint("LEFT", f, "TOPLEFT", colsX + (c - 1) * colWidth, y - ROW / 2)
            cell:SetWidth(boxWidth)
            Fill(cell, open and WP.Format(v) or "", open)
            if open then
                local text = WP.Format(v)
                if not any then first, any = text, true elseif text ~= first then same = false end
            end
        end
        for c = n + 1, #f.cells[row] do f.cells[row][c]:Hide() end
        local all = AllBox(row)
        all.stat, all.row = s, row
        all:ClearAllPoints()
        all:SetPoint("LEFT", f, "TOPLEFT", x + f.labelWidth + 4, y - ROW / 2)
        all:SetWidth(ALL_WIDTH - 8)
        Fill(all, any and same and first or "", any)
    end
    for row = visible + 1, #f.labels do
        f.labels[row]:Hide()
        if f.alls[row] then f.alls[row]:Hide() end
        for _, cell in ipairs(f.cells[row] or {}) do cell:Hide() end
    end
    if #rows > visible then
        f.bar:ClearAllPoints()
        f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -x, -rowsTop)
        f.bar:SetHeight(visible * ROW)
        f.bar:SetMinMaxValues(0, #rows - visible)
        f.bar:SetValue(d.first)
        W.SizeThumb(f.bar, visible * ROW * visible / #rows)
        f.bar:Show()
    else
        f.bar:Hide()
    end

    local dirty = Dirty()
    Able(f.revert, dirty)
    if dirty then f.dirty:Show() else f.dirty:Hide() end
    W.SetActive(f.save, dirty)
    f:SetHeight(rowsTop + visible * ROW + 12 + 22 + 10 + inset)
end

---------------------------------------------------------------- opening

-- Opens the editor on the profile picked for the window's class, spec and
-- weapon setup (Default has none: its Edit makes one first). A draft of
-- another profile's with changes not saved is asked about first.
function E.Open()
    local p = ns.GetProfile()
    local setup = ns.WeightSetup(p)
    local prof = WP.Resolve(p.classFile, p.spec, setup)
    if not prof then return end
    Create()
    if draft and draft.id ~= prof.id then
        if Dirty() then return Ask() end
        draft = nil
    end
    if not draft then
        local kinds = ns.HitCapKinds(p.classFile, p.spec, ns.MAX_LEVEL, setup, "default")
        draft = { id = prof.id, classFile = p.classFile, spec = p.spec, setup = WP.SetupKey(p.classFile, p.spec, setup),
                  level = p.level, brackets = WP.CopyBrackets(prof.brackets), name = prof.name, icon = prof.icon,
                  undo = {}, redo = {}, shown = {}, first = 0,
                  capped = kinds ~= nil and not kinds.dropped }
        draft.sel = WP.RangeAt(draft.brackets, p.level)
        for _, b in ipairs(WP.DefaultBrackets(p.classFile, p.spec, p.level, setup)) do
            for _, s in ipairs(ns.WeightStats) do
                if not s.capsOnly and Value(s.key, b.stats) ~= 0 then draft.shown[s.key] = true end
            end
        end
    end
    if question then question:Hide() end
    if editor:IsShown() then
        ns.WeightsPanel.Cover(true)
        E.Update()
    else
        editor:Show()
    end
end

-- The editor, its question, its draft and the covers it dims the rest with (the smoketest's).
function E.Parts()
    return editor, question, draft, covers
end
