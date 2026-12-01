-------------------------------------------------------------------------------
-- Forever Reminder - Einstellungen
-- Copyright (C) 2026 citizen-17. Lizenz: GPL-3.0-or-later (siehe LICENSE).
--
-- Fünf Seiten: Allgemein (mit der Profil-Wahl), Erfahrung, Klasse, Ausrüstung
-- und Berufe. Im eigenen Fenster (/fr) als Reiter, unter Optionen > AddOns als
-- "Forever Reminder" mit Unterseiten (Muster wie Auctionator auf Forever).
-- Jede Seite wird erst beim ersten Öffnen gebaut; ein Haken wirkt sofort an
-- beiden Orten. Bausteine wie bei ForeverDungeonJournal (auf dem Forever-Client
-- erprobt): UICheckButtonTemplate, UIPanelButtonTemplate, InputBoxTemplate,
-- BackdropTemplate; Scrollfläche wie bei MuddyBoots (UIPanelScrollFrameTemplate).
-------------------------------------------------------------------------------
local _, ns = ...
local T = ns.L                  -- Texte (Locale.lua)

local floor, max, min = math.floor, math.max, math.min
local format = string.format

local WIDTH  = 720              -- eigenes Fenster
local TOP    = 76               -- dort beginnt im Fenster der Inhalt (unter Titel und Reitern)
local BOX    = 26               -- Größe einer Checkbox
local NOT_LEARNED = T["  |cff888888(nicht gelernt)|r"]
local frame                     -- eigenes Fenster
local host, colW                -- wohin die Bausteine gerade bauen, mit welcher Breite
local checks, sliders, numbers, radios, statusLines = {}, {}, {}, {}, {}

-------------------------------------------------------------------------------
-- Aktualisieren (beim Öffnen und nach jeder Änderung, an allen Orten)
-------------------------------------------------------------------------------
local function Refresh()
    for _, cb in ipairs(checks) do
        local ok, on = pcall(cb.get)
        cb:SetChecked(ok and on and true or false)
        local enabled = true
        if cb.parentGet then
            local ok2, parentOn = pcall(cb.parentGet)
            enabled = ok2 and parentOn and true or false
        end
        if enabled then cb:Enable() else cb:Disable() end
        local text = cb.baseText
        if cb.entry and not cb.entry.available then text = text .. NOT_LEARNED end
        cb.label:SetText(text)
        if enabled then cb.label:SetTextColor(1, 1, 1) else cb.label:SetTextColor(0.5, 0.5, 0.5) end
        local box = cb.number                               -- Zahlenfeld daneben folgt dem Haken
        if box then
            if box.Enable then if enabled then box:Enable() else box:Disable() end end
            box:SetAlpha(enabled and 1 or 0.5)
            box.unit:SetAlpha(enabled and 1 or 0.5)
        end
    end
    for _, s in ipairs(sliders) do
        s.refreshing = true
        local ok, v = pcall(s.get)
        s:SetValue(ok and tonumber(v) or s.minV)
        s.valueText:SetText(s.fmt(s:GetValue()))
        s.refreshing = nil
    end
    for _, box in ipairs(numbers) do
        if not box:HasFocus() then                          -- nicht beim Tippen überschreiben
            local ok, v = pcall(box.get)
            box:SetText(tostring((ok and tonumber(v)) or ""))
        end
    end
    local core = ns.core                                    -- Profil-Wahl
    if core and core.GetDB() then
        local own, active = core.OwnSettings(), core.OwnSettingsActive()
        for _, rb in ipairs(radios) do rb:SetChecked(rb.own == own) end
        local name = UnitName("player") or "?"
        local text = format(active and T["%s nutzt gerade eigene Einstellungen."]
            or T["%s nutzt gerade die gemeinsamen Einstellungen."], name) .. " "
            .. ((own ~= active) and T["Die Umstellung gilt nach dem Neuladen."] or T["Umschalten lädt das Interface neu."])
        for _, fs in ipairs(statusLines) do fs:SetText(text) end
    end
end
ns.RefreshOptions = Refresh

-- "(nicht gelernt)", Verfolgung, Berufe und Reagenzien vor dem Anzeigen auffrischen
local function RefreshData()
    pcall(ns.core.RefreshKnown)
    pcall(ns.core.RefreshTracking)
    pcall(ns.core.RefreshProfessions)
    pcall(ns.core.RefreshReagents)
end

-------------------------------------------------------------------------------
-- Bausteine (bauen in host, Breite colW)
-------------------------------------------------------------------------------
local function HideTooltip() GameTooltip:Hide() end

local function ShowTooltip(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.baseText, 1, 0.82, 0)
    GameTooltip:AddLine(self.tip, 1, 1, 1, true)
    GameTooltip:Show()
end

local function Check_OnClick(self)
    local on = self:GetChecked() and true or false
    local snd = SOUNDKIT and (on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    if snd then PlaySound(snd) end
    pcall(self.set, on)
    Refresh()
end

local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        local ok, icon = pcall(C_Item.GetItemIconByID, id)
        if ok and icon then return icon end
    end
    return (GetItemIcon and GetItemIcon(id)) or 134400
end

local function AddHeader(x, y, text)
    local h = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h:SetPoint("TOPLEFT", x, y)
    h:SetText(text)
    local line = host:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.3)
    line:SetHeight(1)
    line:SetWidth(colW - 10)
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -3)
    return y - 22
end

-- kurze Erklärung in Grau (statt nur im Tooltip)
local function AddHint(x, y, text)
    local fs = host:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", x + 2, y)
    fs:SetWidth(colW - 4)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return y - floor(fs:GetStringHeight() + 0.5) - 8
end

-- Zahlenfeld rechts in der Zeile (InputBoxTemplate wie bei ForeverDungeonJournal). n: get, set, tip
local function AddNumber(cb, x, y, text, n)
    local box = CreateFrame("EditBox", nil, host, "InputBoxTemplate")
    box:SetSize(32, 20)
    box:SetPoint("TOPLEFT", x + colW - 44, y - 3)
    box:SetAutoFocus(false)
    if box.SetNumeric then box:SetNumeric(true) end
    if box.SetMaxLetters then box:SetMaxLetters(3) end
    if box.SetJustifyH then box:SetJustifyH("CENTER") end
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local v = tonumber(self:GetText() or "")
        if v then pcall(n.set, v) end
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function() Refresh() end)     -- leer gelassen: gespeicherten Wert zeigen
    box:SetScript("OnEnter", ShowTooltip)
    box:SetScript("OnLeave", HideTooltip)
    local unit = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    unit:SetPoint("RIGHT", box, "LEFT", -8, 0)
    unit:SetText(n.unit or T["unter"])
    box.get, box.tip, box.baseText, box.unit = n.get, n.tip, text, unit
    cb.number = box
    numbers[#numbers + 1] = box
end

-- opts: indent, parentGet (Haken nur aktiv, wenn der übergeordnete an ist), entry (Eintrag mit
--       .available für "nicht gelernt"), number (Zahlenfeld rechts daneben: get, set, tip)
local function AddCheck(x, y, text, tip, get, set, opts)
    opts = opts or {}
    local indent = opts.indent or 0
    local labelW = colW - indent - BOX - 12 - (opts.number and 78 or 0)
    local cb = CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate")
    cb:SetSize(BOX, BOX)
    cb:SetPoint("TOPLEFT", x + indent, y)
    cb:SetHitRectInsets(0, -labelW, 0, 0)               -- auch der Text ist klickbar
    local label = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", cb, "TOPRIGHT", 2, -6)
    label:SetWidth(labelW)
    label:SetJustifyH("LEFT")
    -- Höhe mit dem längsten möglichen Text messen (inkl. "nicht gelernt")
    label:SetText((opts.entry and not opts.entry.available) and (text .. NOT_LEARNED) or text)
    cb.label, cb.baseText, cb.tip, cb.get, cb.set = label, text, tip, get, set
    cb.parentGet, cb.entry = opts.parentGet, opts.entry
    cb:SetScript("OnClick", Check_OnClick)
    cb:SetScript("OnEnter", ShowTooltip)
    cb:SetScript("OnLeave", HideTooltip)
    checks[#checks + 1] = cb
    if opts.number then AddNumber(cb, x, y, text, opts.number) end
    return y - max(BOX, floor(label:GetStringHeight() + 0.5) + 10)
end

-- Haken mit kurzem Text, mehrere nebeneinander; gibt Haken und Breite zurück
local function AddInlineCheck(x, y, c)
    local cb = CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate")
    cb:SetSize(BOX, BOX)
    cb:SetPoint("TOPLEFT", x, y)
    local label = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    label:SetText(c.text)
    local w = floor(label:GetStringWidth() + 0.5)
    cb:SetHitRectInsets(0, -(w + 4), 0, 0)
    cb.label, cb.baseText, cb.tip, cb.get, cb.set, cb.parentGet = label, c.text, c.tip, c.get, c.set, c.parentGet
    cb:SetScript("OnClick", Check_OnClick)
    cb:SetScript("OnEnter", ShowTooltip)
    cb:SetScript("OnLeave", HideTooltip)
    checks[#checks + 1] = cb
    return cb, BOX + 2 + w
end

local function AddSlider(x, y, text, tip, minV, maxV, step, fmt, get, set)
    local label = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", x + 4, y - 2)
    label:SetText(text)
    local s = CreateFrame("Slider", nil, host, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(200, 16)
    s:SetPoint("TOPLEFT", x + 8, y - 22)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local value = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("LEFT", s, "RIGHT", 10, 0)
    s.valueText, s.minV, s.step, s.fmt, s.get, s.set = value, minV, step, fmt, get, set
    s.baseText, s.tip = text, tip
    s:SetScript("OnValueChanged", function(self, v)
        v = min(maxV, max(minV, floor(v / self.step + 0.5) * self.step))
        self.valueText:SetText(self.fmt(v))
        if self.refreshing then return end
        pcall(self.set, v)
    end)
    s:SetScript("OnEnter", ShowTooltip)
    s:SetScript("OnLeave", HideTooltip)
    sliders[#sliders + 1] = s
    return y - 48
end

local function AddButton(text, width, onClick)
    local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Profil: zwei Auswahlknöpfe "Alle Charaktere" / "Nur <Name>" in einem eigenen Kasten
local function AddRadio(parent, x, y, text, own)
    local ok, rb = pcall(CreateFrame, "CheckButton", nil, parent, "UIRadioButtonTemplate")
    if not ok or not rb then rb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate") end
    rb:SetSize(20, 20)
    rb:SetPoint("TOPLEFT", x, y)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", rb, "RIGHT", 6, 0)
    label:SetText(text)
    rb:SetHitRectInsets(0, -(floor(label:GetStringWidth() + 0.5) + 10), 0, 0)
    rb.own = own
    rb:SetScript("OnClick", function(self)
        if ns.core.OwnSettings() ~= self.own then ns.core.SetOwnSettings(self.own) end
        Refresh()                                           -- Auswahl bleibt erhalten, auch beim zweiten Klick
    end)
    radios[#radios + 1] = rb
end

local function AddProfileBox(x, y)
    local box = CreateFrame("Frame", nil, host, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x, y)
    box:SetSize(colW, 100)
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box:SetBackdropColor(0.08, 0.16, 0.3, 0.6)
    box:SetBackdropBorderColor(0.35, 0.55, 0.9, 0.9)
    local head = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOPLEFT", 12, -10)
    head:SetText(T["Einstellungen gelten für"])
    AddRadio(box, 12, -30, T["Alle Charaktere (gemeinsame Einstellungen)"], false)
    AddRadio(box, 12, -52, format(T["Nur %s (eigene Einstellungen)"], UnitName("player") or "?"), true)
    local status = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 14, -78)
    status:SetWidth(colW - 28)
    status:SetJustifyH("LEFT")
    statusLines[#statusLines + 1] = status
    return y - 100 - 14
end

-- ein Gegenstand: Symbol + Name (Maus darüber: Tooltip), darunter seine Haken nebeneinander
local function AddGearGroup(x, y, g)
    local icon = host:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", x, y)
    icon:SetTexture(ItemIcon(g.item))
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local title = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(g.title)
    if g.sub then
        local sub = host:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
        sub:SetText(g.sub)
    end
    local hover = CreateFrame("Frame", nil, host)
    hover:SetPoint("TOPLEFT", icon, "TOPLEFT")
    hover:SetSize(30 + floor(title:GetStringWidth() + 0.5), 22)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(g.item)
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", HideTooltip)
    y = y - 28
    local left = x + 30
    local cx = left
    for _, c in ipairs(g.checks) do
        local cb, w = AddInlineCheck(cx, y, c)
        if cx > left and cx + w > x + colW then             -- passt nicht mehr: nächste Zeile
            cx, y = left, y - 26
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", cx, y)
        end
        cx = cx + w + 18
    end
    y = y - 28
    if g.slider then y = g.slider(left, y) end
    return y - 6
end

-------------------------------------------------------------------------------
-- Seiten (jede baut ab x, y und gibt die Unterkante zurück)
-------------------------------------------------------------------------------
local function BuildMain(x, y)
    local core, db = ns.core, ns.core.GetDB()
    y = AddProfileBox(x, y)
    y = AddHeader(x, y, T["Allgemein"])
    y = AddCheck(x, y, T["Sound bei neuen Erinnerungen"], nil,
        function() return db.sound end, function(v) db.sound = v end)
    y = AddCheck(x, y, T["Auch im Chat melden"], nil,
        function() return db.chat end, function(v) db.chat = v end)
    y = AddCheck(x, y, T["In Städten und Gasthäusern ausblenden"], T["Gilt für XP-Food, Klassen-Buffs und Waffensteine."],
        function() return db.hideResting end, function(v) db.hideResting = v; core.Changed() end)
    y = AddHeader(x, y - 8, T["Anzeige"])
    y = AddSlider(x, y, T["Größe"], T["Größe der Erinnerungsanzeige."], 0.5, 2, 0.05,
        function(v) return format("%d %%", floor(v * 100 + 0.5)) end,
        function() return db.scale end, function(v) core.SetScale(v) end)
    y = AddSlider(x, y, T["Vorwarnung vor Ablauf"], T["Sekunden vor Ablauf eines Buffs (0 = aus)."], 0, 300, 10,
        function(v) return (v < 1) and T["aus"] or format("%d s", floor(v + 0.5)) end,
        function() return db.warnSeconds end, function(v) db.warnSeconds = floor(v + 0.5); core.Changed() end)
    y = AddSlider(x, y, T["Rechtsklick-Pause"], T["So lange blendet ein Rechtsklick eine Erinnerung aus."], 1, 60, 1,
        function(v) return format(T["%d Min."], floor(v + 0.5)) end,
        function() return db.snoozeMinutes end, function(v) db.snoozeMinutes = floor(v + 0.5) end)
    y = AddHint(x, y, T["Mittelklick: in Schlachtfeld, Dungeon und Raid ausblenden, bis du die Instanz verlässt (ein Geisterlauf zählt nicht); Reagenzien bis zur nächsten Stadt."])
    local test = AddButton("Test (15 s)", 120, function() core.Test() end)
    test:SetPoint("TOPLEFT", x, y - 4)
    local reset = AddButton(T["Position zurücksetzen"], 170, function() core.ResetPosition() end)
    reset:SetPoint("LEFT", test, "RIGHT", 10, 0)
    return AddHint(x, y - 36, T["Anzeige verschieben: Shift + Ziehen"])
end

local function BuildXP(x, y)
    local core, db = ns.core, ns.core.GetDB()
    y = AddHeader(x, y, T["Erfahrung (XP)"])
    y = AddHint(x, y, format(T["Ab Level %d automatisch aus."], db.maxLevel))
    y = AddCheck(x, y, T["XP-Food"],
        T["Erinnert, wenn der Buff von Nutritious Food/Drink (+5 % Kill-XP) fehlt oder gleich abläuft. Klick: essen."],
        function() return db.food end, function(v) db.food = v; core.Changed() end)
    y = AddCheck(x, y, T["Gemütlicher Schlafsack"],
        T["Erinnert, wenn sein Buff (+1 % XP je Stapel, bis 3) fehlt oder gleich abläuft. Klick: benutzen."],
        function() return db.sleepingBag end, function(v) db.sleepingBag = v; core.Changed() end)
    y = AddCheck(x, y, T["Lagerzelt"],
        T["Erinnert, wenn Verbesserter Ruhebonus abgelaufen ist und dein Ruhebonus unter 5 % eines Levels liegt. Nicht in Instanzen. Klick: aufstellen."],
        function() return db.campTent end, function(v) db.campTent = v; core.Changed() end)
    return y
end

local function BuildClass(x, y)
    local core, db = ns.core, ns.core.GetDB()
    y = AddHeader(x, y, format(T["Klassen-Buffs (%s)"], core.PlayerClassName() or "?"))
    y = AddHint(x, y, T["Nur Zauber, die du kennst; ein Klick zaubert den Buff. Im Schlachtfeld ruhen sie, weil das Spiel dort deine Buffs verbirgt. Gifte und Waffenzauber laufen weiter."])
    local classOn = function() return db.classBuffs end
    y = AddCheck(x, y, T["Klassen-Buffs überwachen"], nil, classOn, function(v) db.classBuffs = v; core.Changed() end)
    for _, c in ipairs(core.classEntries) do
        local key = c.key
        y = AddCheck(x, y, c.label or key, nil,
            function() return core.RuleOn(c) end, function(v) core.SetRule(key, v) end,
            { indent = 20, parentGet = classOn, entry = c })
        if c.usable then                                    -- Schlachtruf: Hinweis auch ohne Wut
            y = AddCheck(x, y, T["Auch ohne Wut anzeigen (grau)"],
                T["Fehlt der Buff und die Wut reicht nicht, erscheint er grau und still als Gedächtnisstütze für den nächsten Kampf. Mit genug Wut wird er farbig und klickbar. Nicht in Städten, beritten oder auf Flugrouten."],
                function() return db.lowPower end, function(v) db.lowPower = v; core.Changed() end,
                { indent = 40, parentGet = function() return db.classBuffs and core.RuleOn(c) end })
        end
    end
    if #core.reagentEntries > 0 then                        -- nur Klassen mit Händler-Reagenzien
        y = AddHeader(x, y - 8, T["Klassen-Reagenzien"])
        y = AddHint(x, y, T["Die Zahl rechts: darunter wird erinnert. Mittelklick blendet die Erinnerung bis zur nächsten Stadt aus."])
        local reagOn = function() return db.reagents end
        y = AddCheck(x, y, T["Reagenzien überwachen"],
            T["Erinnert, wenn ein Reagenz für einen gelernten Zauber knapp wird. Mit dem Legacy-Talent Reagent Economy kommt nichts."],
            reagOn, function(v) db.reagents = v; core.Changed() end)
        local minTip = T["Erinnert, wenn weniger als diese Anzahl in der Tasche ist (0 = nie)."]
        for _, r in ipairs(core.reagentEntries) do
            local key = r.key
            y = AddCheck(x, y, r.label or key, nil,
                function() return core.RuleOn(r) end, function(v) core.SetRule(key, v) end,
                { indent = 20, parentGet = reagOn, entry = r,
                  number = { get = function() return core.ReagentMin(r) end,
                             set = function(v) core.SetReagentMin(key, v) end, tip = minTip } })
        end
        y = AddCheck(x, y, T["Legacy-Talent Reagent Economy gelernt"],
            T["Damit brauchen Klassenzauber keine Reagenzien. Das Addon erkennt das Talent meist selbst (siehe /fr debug); sonst hier anhaken."],
            function() return db.reagentEconomy end, function(v) db.reagentEconomy = v; core.Changed() end,
            { indent = 20, parentGet = reagOn })
    end
    return y
end

-- Ausrüstung: eine Gruppe pro Gegenstand. Regeln aus Rules.lua, die hier nicht
-- vorkommen (eigene), stehen darunter unter "Weitere Regeln".
local function BuildGear(x, y)
    local core, db = ns.core, ns.core.GetDB()
    local byKey, used = {}, {}
    for _, r in ipairs(core.rules) do byKey[r.key] = r end
    local function Rule(key, text, parentKey)
        local r = byKey[key]
        if not r then return nil end
        used[key] = true
        return { text = text, tip = r.tip,
                 get = function() return core.RuleOn(r) end, set = function(v) core.SetRule(key, v) end,
                 parentGet = parentKey and byKey[parentKey] and function() return core.RuleOn(byKey[parentKey]) end }
    end
    local function Option(key, text, tip, parentGet)
        return { text = text, tip = tip, parentGet = parentGet,
                 get = function() return db[key] end, set = function(v) db[key] = v; core.Changed() end }
    end
    -- Ein Haken pro Gegenstand: "tragen" erinnert ans Anlegen und danach ans Zurücktauschen
    -- (die Rückwärts-Regel folgt per "follows"). Nur wer Insigne oder Onyxiaschuppenumhang
    -- oft dauerhaft trägt, braucht das Zurücktauschen als eigenen Haken.
    local delayFmt = function(v) return (v < 1) and T["sofort"] or format("%d s", floor(v + 0.5)) end
    local groups = {
        { item = 11122, title = T["Karotte am Stiel"],
          checks = { Rule("carrotOn", T["beim Reiten tragen"]),
                     Option("carrotBG", T["auch im Schlachtfeld"],
                            T["Sonst erinnert das Addon im Schlachtfeld nur ans Zurücktauschen."],
                            byKey.carrotOn and function() return core.RuleOn(byKey.carrotOn) end) },
          slider = function(sx, sy)
              sy = AddSlider(sx, sy, T["Wartezeit"],
                  T["So lange musst du auf- oder abgesessen sein, bevor erinnert wird. Kurzes Absteigen (Erz, Kräuter, Looten) löst so nichts aus."], 0, 60, 1,
                  delayFmt, function() return db.carrotDelay end, function(v) db.carrotDelay = floor(v + 0.5); core.Changed() end)
              return AddSlider(sx, sy, T["Wartezeit im Schlachtfeld"],
                  T["Dort wird nach dem Absteigen meist sofort gekämpft: kurz halten, damit die Karotte nicht im Kampf hängen bleibt."], 0, 30, 1,
                  delayFmt, function() return db.carrotDelayBG end, function(v) db.carrotDelayBG = floor(v + 0.5); core.Changed() end)
          end },
        { item = (UnitFactionGroup("player") == "Alliance") and 274445 or 274444,
          title = (UnitFactionGroup("player") == "Alliance") and T["Großes Insigne der Allianz"] or T["Großes Insigne der Horde"],
          sub = T["(PvP-Schmuckstück)"],
          checks = { Rule("insignia", T["im Schlachtfeld tragen"]), Rule("insigniaOff", T["beim Verlassen zurücktauschen"]) } },
        { item = 12846, title = T["Anstecknadel der Argentumdämmerung"], sub = T["(oder Siegel/Rune der Dämmerung)"],
          checks = { Rule("argentOn", T["in Scholomance und Stratholme tragen"]),
                     Option("plaguelands", T["auch in den Pestländern"], T["Sonst nur in Scholomance und Stratholme."],
                            byKey.argentOn and function() return core.RuleOn(byKey.argentOn) end) } },
        { item = 15138, title = T["Onyxiaschuppenumhang"],
          checks = { Rule("onyCloak", T["im Pechschwingenhort tragen"]), Rule("onyCloakOff", T["beim Verlassen zurücktauschen"]) } },
        { item = 273084, title = T["Schwimm-Umhang"], sub = format("(%s)", T["Umhang der einsiedlerischen Glückseligkeit"]),
          checks = { Rule("swimCloak", T["im Wasser tragen"]) },
          slider = function(sx, sy)
              return AddSlider(sx, sy, T["Wartezeit"],
                  T["So lange musst du schwimmen, bevor erinnert wird. Bei 0 sofort, auch wenn du nur kurz durch tiefes Wasser schwimmst."], 0, 10, 1,
                  delayFmt, function() return db.swimDelay end, function(v) db.swimDelay = floor(v + 0.5); core.Changed() end)
          end },
        { item = 12404, title = T["Waffenstein vom Schmied"],
          checks = { Option("stones", T["auf leere Waffen auftragen"],
              T["Erinnert, wenn eine Waffe keinen Buff hat und ein passender Stein in der Tasche ist: Wetzstein für Äxte, Schwerter, Dolche, Stangen- und Faustwaffen, Gewichtsstein für Streitkolben und Stäbe. Gegen Untote zuerst der Geweihte Wetzstein. Klick: auftragen."]) } },
        { item = (UnitFactionGroup("player") == "Alliance") and 275730 or 281371,
          title = (UnitFactionGroup("player") == "Alliance") and T["Arkanweihrauchschwenker"] or T["Elementaranlocker"],
          sub = T["(Rufquest Instabile Magie)"],
          checks = { Option("awareness", T["in Dungeons und Raids benutzen"],
              T["Erinnert in Dungeons und Raids, wenn Magische Aufmerksamkeit fehlt oder gleich abläuft. Nur mit diesem Buff fallen Partikel instabiler Magie. Ab Ehrfürchtig aus. Klick: benutzen."]) } },
    }
    y = AddHeader(x, y, T["Ausrüstung"])
    y = AddHint(x, y, T["Ein Klick auf die Erinnerung legt den Gegenstand an oder tauscht ihn zurück."])
    for _, g in ipairs(groups) do
        local list = {}
        for i = 1, 3 do if g.checks[i] then list[#list + 1] = g.checks[i] end end
        if #list > 0 then
            g.checks = list
            y = AddGearGroup(x, y, g)
        end
    end
    local first = true
    for _, r in ipairs(core.rules) do                       -- eigene Regeln aus Rules.lua
        if not used[r.key] and not r.follows then           -- Zurücktauschen hängt am Haken fürs Anlegen
            if first then y, first = AddHeader(x, y - 8, T["Weitere Regeln"]), false end
            local key = r.key
            y = AddCheck(x, y, r.label or key, r.tip,
                function() return core.RuleOn(r) end, function(v) core.SetRule(key, v) end)
        end
    end
    return y
end

local function BuildProf(x, y)
    local core, db = ns.core, ns.core.GetDB()
    y = AddHeader(x, y, T["Berufe (Sammeln)"])
    local trackOn = function() return db.tracking end
    y = AddCheck(x, y, T["Sammel-Verfolgung überwachen"],
        T["Erinnert, wenn an der Minikarte gar keine Verfolgung aktiv ist; andere, etwa vom Jäger, zählen mit. Klick: zuletzt benutzte Suche einschalten. Nicht in Instanzen."],
        trackOn, function(v) db.tracking = v; core.Changed() end)
    for _, t in ipairs(core.trackingEntries) do
        local key = t.key
        y = AddCheck(x, y, t.label or key, nil,
            function() return core.RuleOn(t) end, function(v) core.SetRule(key, v) end,
            { indent = 20, parentGet = trackOn, entry = t })
    end
    local toolsOn = function() return db.tools end
    y = AddCheck(x, y - 6, T["Werkzeug überwachen"],
        T["Erinnert, wenn dir für einen gelernten Sammelberuf das Werkzeug fehlt. Sonderwerkzeuge wie das Gnomische Armeemesser zählen mit."],
        toolsOn, function(v) db.tools = v; core.Changed() end)
    for _, t in ipairs(core.toolEntries) do
        local key = t.key
        y = AddCheck(x, y, t.label or key, nil,
            function() return core.RuleOn(t) end, function(v) core.SetRule(key, v) end,
            { indent = 20, parentGet = toolsOn, entry = t })
    end
    return y
end

local function BuildStock(x, y)
    local core, db = ns.core, ns.core.GetDB()
    local stock = core.stock
    y = AddHeader(x, y, T["Consumables"])
    if not stock or not db.stock then return AddHint(x, y, T["Restart WoW to load the consumable module."]) end
    local enabled = function() return db.stock.enabled end
    y = AddCheck(x, y, T["Track my Balance / Restoration supplies"], nil,
        enabled, function(v) db.stock.enabled = v; core.Changed() end)
    y = AddHint(x, y, T["Only warns at low stock, or near an auction house when below target. Bags only; bank and mail do not count."])
    y = AddHint(x, y, T["Right-hand numbers are restock targets. Swiftness defaults to one full stack. Hover the reminder for the shopping list."])
    y = AddSlider(x, y, T["Low-stock threshold"], nil, 5, 75, 5,
        function(v) return format("%d %%", v) end,
        function() return db.stock.warnPercent end, function(v) db.stock.warnPercent = floor(v + 0.5); core.Changed() end)
    for _, group in ipairs(stock.groups) do
        local entry = group
        y = AddCheck(x, y, entry.label, nil,
            function() return stock.GroupEnabled(entry) end,
            function(v) stock.SetGroup(entry, "enabled", v) end,
            { parentGet = enabled, number = {
                get = function() return stock.Limits(entry) end,
                set = function(v) stock.SetGroup(entry, "target", max(1, min(999, floor(v)))) end,
                tip = T["How many to carry after restocking."],
                unit = T["target"],
            } })
    end
    y = AddHint(x, y - 8, T["Budget picks use your Auctionator prices (up to 7 days old). No price means unpriced, never free. Water can be bought from vendors or conjured by a mage."])
    return y
end

local PAGES = {
    { key = "main",  title = T["Allgemein"],  build = BuildMain },
    { key = "xp",    title = T["Erfahrung"],  build = BuildXP },
    { key = "class", title = T["Klasse"],     build = BuildClass },
    { key = "gear",  title = T["Ausrüstung"], build = BuildGear },
    { key = "prof",  title = T["Berufe"],     build = BuildProf },
    { key = "stock", title = T["Consumables"], build = BuildStock },
}

-------------------------------------------------------------------------------
-- Eigenes Fenster (/fr) mit Reitern
-------------------------------------------------------------------------------
local function ShowTab(key)
    for _, p in ipairs(PAGES) do
        local c = p.winHost
        if p.key == key then
            if not c then                                   -- Seite erst beim ersten Anklicken bauen
                c = CreateFrame("Frame", nil, frame)
                c:SetPoint("TOPLEFT", 0, -TOP)
                c:SetWidth(WIDTH)
                host, colW = c, WIDTH - 40
                c:SetHeight(-p.build(20, 0) + 8)
                p.winHost = c
            end
            c:Show()
            frame:SetHeight(TOP + c:GetHeight() + 14)
            p.tab:LockHighlight()
        else
            if c then c:Hide() end
            p.tab:UnlockHighlight()
        end
    end
    Refresh()
end

local function Build()
    frame = CreateFrame("Frame", "ForeverReminderOptions", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetPoint("CENTER")
    frame:SetWidth(WIDTH)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.04, 0.04, 0.06, 0.94)
    frame:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)
    frame:Hide()
    tinsert(UISpecialFrames, "ForeverReminderOptions")    -- Escape schließt

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("Forever Reminder")
    host = frame
    local close = AddButton("X", 26, function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)

    local tx = 20                                           -- Reiter
    for _, p in ipairs(PAGES) do
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetText(p.title)
        local fs = b:GetFontString()
        local w = max(96, floor((fs and fs:GetStringWidth() or 60) + 32))
        b:SetSize(w, 24)
        b:SetPoint("TOPLEFT", tx, -42)
        local key = p.key
        b:SetScript("OnClick", function() ShowTab(key) end)
        p.tab = b
        tx = tx + w + 6
    end
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 16, -TOP + 6)
    line:SetPoint("TOPRIGHT", -16, -TOP + 6)

    frame:SetScript("OnShow", Refresh)
    ShowTab("main")
end

function ns.ShowOptions()
    if not ns.core or not ns.core.GetDB() then return end
    RefreshData()
    if not frame then Build() end
    frame:Show()
    Refresh()
end

function ns.ToggleOptions()
    if frame and frame:IsShown() then frame:Hide() else ns.ShowOptions() end
end

-------------------------------------------------------------------------------
-- Optionen > AddOns: "Forever Reminder" (Allgemein) mit Unterseiten
-------------------------------------------------------------------------------
local function BuildSettingsContent(page, build)
    local content
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    if ok and scroll then
        scroll.scrollBarHideable = true                 -- Leiste nur, wenn es etwas zu scrollen gibt
        scroll:SetPoint("TOPLEFT", 0, -page.top)
        scroll:SetPoint("BOTTOMRIGHT", -28, 8)          -- rechts Platz für die Scrollleiste
        content = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(content)
    else
        content = CreateFrame("Frame", nil, page)       -- Vorlage fehlt: ohne Scrollen
        content:SetPoint("TOPLEFT", 0, -page.top)
    end
    local w = page:GetWidth() or 0                      -- an die Seitenbreite anpassen
    host, colW = content, (w > 400) and max(300, min(640, floor(w - 52))) or 600
    content:SetSize(colW + 32, -build(16, -4) + 8)
end

local function MakeSettingsPage(title, desc, build)
    local page = CreateFrame("Frame")
    page.name = title
    page:Hide()                                         -- sonst feuert OnShow beim ersten Anzeigen nicht
    local t = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText(title)
    page.top = 46
    if desc then
        local d = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
        d:SetText(desc)
        page.top = 62
    end
    page:SetScript("OnShow", function(self)
        if not ns.core or not ns.core.GetDB() then return end
        RefreshData()
        if not self.built then
            self.built = true
            BuildSettingsContent(self, build)           -- erst beim ersten Öffnen
        end
        Refresh()
    end)
    return page
end

local function RegisterSettingsPages()
    local hasSub = Settings and Settings.RegisterCanvasLayoutSubcategory
    local mainBuild = PAGES[1].build
    if not hasSub then                                  -- ohne Unterseiten: alles auf einer Seite
        mainBuild = function(x, y)
            for _, p in ipairs(PAGES) do y = p.build(x, y) - 14 end
            return y
        end
    end
    local main = MakeSettingsPage("Forever Reminder", T["Alles auch als eigenes Fenster: /fr"], mainBuild)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(main, "Forever Reminder")
        Settings.RegisterAddOnCategory(category)
        if hasSub then
            for i = 2, #PAGES do
                local p = PAGES[i]
                local sub = MakeSettingsPage(p.title, nil, p.build)
                local subcategory = Settings.RegisterCanvasLayoutSubcategory(category, sub, p.title)
                Settings.RegisterAddOnCategory(subcategory)
            end
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(main)
    end
end
pcall(RegisterSettingsPages)
