local _, ns = ...

-- A skin's music (skin.sound, Theme.lua): its zone's music, the game's own,
-- turned on and off by a music note on the window's title bar, carved into it
-- as the title is (off at each login and /reload: not saved). On, it plays,
-- with the window open or not, in place of the zone's (PlayMusic; the zone's
-- comes back when it stops), its tracks one after another in a shuffled
-- order, as long as the game's own Music setting is on.

local T = ns.Theme
local L = ns.L
local S = {}
ns.Sound = S

local NOTE = "Interface\\AddOns\\ForeverLevelingBiS\\Media\\MusicNote" -- (white: tools\noteart.py)
local SIZE = 18

local track, musicTimer -- (the track playing: its index in art.music; the timer to the next)
local order = {} -- (the tracks still to play this round)
local button
local on = false -- (the note: this session only)

local function Art()
    local skin = T.Classic() and T.Skin()
    return skin and skin.sound
end

local function On()
    return on
end

local function SetOn(value)
    on = value and true or false
end

-- Whether the game plays music (its Sound settings).
local function Enabled()
    if not GetCVarBool then return true end
    return GetCVarBool("Sound_EnableAllSound") and GetCVarBool("Sound_EnableMusic")
end

local function Shuffle(n, last)
    local t = {}
    for i = 1, n do t[i] = i end
    for i = n, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
    if t[1] == last and n > 1 then t[1], t[n] = t[n], t[1] end -- (never one twice in a row)
    return t
end

local function NextTrack()
    local tracks = Art().music
    if #order == 0 then order = Shuffle(#tracks, track) end
    track = table.remove(order, 1)
    local t = tracks[track]
    -- (the one playing stopped first: PlayMusic can leave it playing under
    -- the new one, as after a /reload)
    if ns.db.playingMusic then StopMusic() end
    PlayMusic(t.file)
    ns.db.playingMusic = true
    -- (PlayMusic loops it: the next one just before it would start again)
    musicTimer = C_Timer.NewTimer(math.max(1, t.length - 0.25), NextTrack)
end

local function StopTrack()
    if musicTimer then musicTimer:Cancel() end
    musicTimer, track, order = nil, nil, {}
    StopMusic()
    ns.db.playingMusic = nil
end

-- Plays or stops it as the note and the game's setting say.
local function Sync()
    local art = Art()
    local play = art and art.music and PlayMusic and On() and Enabled()
    if play and not track then NextTrack() elseif not play and track then StopTrack() end
end

-- The note's look: lit in the title's colors with its warm light behind
-- while on; dim and unlit while off.
local function Paint()
    local look = T.Skin().title
    local c, e, l, on = look.color, look.edge, look.lip, On()
    local dim = on and 1 or 0.5
    button.fill:SetVertexColor(c[1] * (on and 1 or 0.55), c[2] * (on and 1 or 0.55), c[3] * (on and 1 or 0.55),
        on and 1 or 0.8)
    button.edge:SetVertexColor(e[1], e[2], e[3], e[4] * dim)
    button.lip:SetVertexColor(l[1], l[2], l[3], l[4] * dim)
    button.light:SetShown(on)
end

-- The music note on the window `f`'s title bar, left of its close button
-- (UI.lua), if the skin has music: carved into the bar as the title is
-- (skin.title: its color, the cut's dark edge above, a light lip below, its
-- warm light behind while on), lighter on hover, a pixel lower while pressed.
function S.Button(f, close)
    local art = Art()
    local look = T.Skin() and T.Skin().title
    if not (art and art.music and look) then return end
    local b = CreateFrame("Button", nil, f)
    b:SetSize(SIZE + 4, SIZE + 4)
    b:SetPoint("RIGHT", close, "LEFT", -4, 0)
    b:SetFrameLevel(close:GetFrameLevel())
    local function Layer(layer, sub, dy, blend)
        local t = b:CreateTexture(nil, layer, nil, sub)
        t:SetTexture(NOTE)
        t:SetSize(SIZE, SIZE)
        t:SetPoint("CENTER", b, "CENTER", 0, dy)
        if blend then t:SetBlendMode(blend) end
        return t
    end
    b.lip = Layer("ARTWORK", 1, -1)
    b.edge = Layer("ARTWORK", 2, 1)
    b.fill = Layer("ARTWORK", 3, 0)
    local hl = Layer("HIGHLIGHT", 0, 0, "ADD")
    hl:SetAlpha(0.3)
    local g = look.glow
    b.light = b:CreateTexture(nil, "BACKGROUND")
    b.light:SetTexture(g.file)
    b.light:SetBlendMode("ADD")
    b.light:SetVertexColor(g.color[1], g.color[2], g.color[3], g.alpha * 1.5)
    b.light:SetPoint("CENTER", b, "CENTER", 0, -1)
    local fr = T.Skin().frame
    b.light:SetSize(SIZE + 28, fr and fr.bar * fr.scale or 30) -- (as tall as the bar)
    b:SetScript("OnMouseDown", function()
        for _, t in ipairs({ b.lip, b.edge, b.fill, hl }) do t:AdjustPointsOffset(0, -1) end
    end)
    b:SetScript("OnMouseUp", function()
        for _, t in ipairs({ b.lip, b.edge, b.fill, hl }) do t:AdjustPointsOffset(0, 1) end
    end)
    -- (on, but the game's music off: why nothing plays)
    local function Hint()
        if On() and not Enabled() then
            ns.Widgets.ShowBubble(b, L["Off in the game's Sound settings."], { width = 160 })
        else
            ns.Widgets.HideBubble()
        end
    end
    b:SetScript("OnClick", function()
        SetOn(not On())
        Paint()
        Sync()
        Hint()
    end)
    b:SetScript("OnEnter", Hint)
    b:SetScript("OnLeave", function() ns.Widgets.HideBubble() end)
    button = b
    f.musicButton = b -- (the smoketest's)
    Paint()
    return b
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
pcall(events.RegisterEvent, events, "CVAR_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event == "CVAR_UPDATE" then
        Sync()
    elseif event == "PLAYER_LOGIN" and ns.db then
        -- (after a /reload the game still plays what it played: stopped, the
        -- note being off again)
        if ns.db.playingMusic and not track then
            if StopMusic then StopMusic() end
            ns.db.playingMusic = nil
        end
        if ns.db.display then -- (saved by builds before this one)
            ns.db.display.music = nil
            if not next(ns.db.display) then ns.db.display = nil end
        end
    end
end)
