local _, ns = ...

-- What's new: the first login after an update to a release with notes (NOTES
-- below) shows a small window of its headline changes, each with an icon. A
-- click on one opens the window on it; Open (with the addon's emblem) opens
-- the window. /bis news shows it again. In the theme's look (Widgets.lua).
--   Forever Leveling BiS                          x
--   [EMBLEM] What's new in 1.3.0         (accent glow)
--   |+------------------------------------------+
--   ||[icon] Wish list                          | (a card per note,
--   ||       Star the items you're after ...    |  lit from the left)
--   ||       [Try it now]                       |
--   |+------------------------------------------+
--   ...
--                  [emblem Open]
-- ForeverLevelingBiSDB.notesSeen: the version of the notes last shown, for
-- all characters, so each set shows once. A release without notes of its own
-- (a fix or data update) leaves NOTES as they are, and shows nothing.

local W, T, L = ns.Widgets, ns.Theme, ns.L

local N = {}
ns.WhatsNew = N

-- The release's headline changes, three or four (the /release command writes
-- them): icon (a texture, or a function of the player returning one; nil:
-- a note; badge: a round badge, drawn whole, without the icon's border),
-- open (what a click on it opens), and title and text in each language, a
-- short name and one or two short sentences (English when the client's
-- language is missing). try (optional): a button under the text, "Try it
-- now", while try.shown() (to try what the note is about), running try.run.
-- paint (optional, in place of icon): draws the icon on its texture itself.
N.NOTES = {
    version = "1.7.0",
    items = {
        {
            icon = "Interface\\Icons\\INV_Weapon_ShortBlade_05",
            title = {
                enUS = "Weapon Types",
                zhCN = "武器类型",
                zhTW = "武器類型",
                deDE = "Waffentypen",
                koKR = "무기 유형",
                esES = "Tipos de arma",
                esMX = "Tipos de arma",
                ruRU = "Типы оружия",
                frFR = "Types d'armes",
                ptBR = "Tipos de arma",
            },
            text = {
                enUS = "Pick the weapon types each hand takes in the Weapons box, like a dagger in both.",
                zhCN = "在武器框中选择每只手的武器类型，比如双手都用匕首。",
                zhTW = "在武器框中選擇每隻手的武器類型，例如雙手都用匕首。",
                deDE = "Wählt im Feld „Waffen“ die Waffentypen jeder Hand, etwa einen Dolch in beiden.",
                koKR = "무기 상자에서 손마다 무기 유형을 고르세요. 예를 들어 양손 모두 단검으로.",
                esES = "Elige los tipos de arma de cada mano en el cuadro Armas, como una daga en las dos.",
                esMX = "Elige los tipos de arma de cada mano en el cuadro Armas, como una daga en las dos.",
                ruRU = "Выбирайте типы оружия для каждой руки в поле «Оружие», например кинжалы в обеих.",
                frFR = "Choisissez les types d'armes de chaque main dans la case Armes, comme une dague dans "
                    .. "les deux.",
                ptBR = "Escolha os tipos de arma de cada mão na caixa Armas, como uma adaga nas duas.",
            },
        },
        {
            icon = "Interface\\Icons\\INV_Misc_Coin_01",
            title = {
                enUS = "Auction House Search",
                zhCN = "拍卖行搜索",
                zhTW = "拍賣場搜尋",
                deDE = "Auktionshaussuche",
                koKR = "경매장 검색",
                esES = "Búsqueda en subasta",
                esMX = "Búsqueda en subasta",
                ruRU = "Поиск на аукционе",
                frFR = "Recherche à l'hôtel des ventes",
                ptBR = "Busca na Casa de Leilões",
            },
            text = {
                enUS = "At the Auction House, right-click a BoE item to find it, or search your wish list.",
                zhCN = "在拍卖行右键点击装绑物品即可搜索，也可以搜索整个愿望清单。",
                zhTW = "在拍賣場右鍵點擊裝綁物品即可搜尋，也能搜尋整個願望清單。",
                deDE = "Sucht im Auktionshaus per Rechtsklick nach einem BoE-Gegenstand oder nach Eurer ganzen "
                    .. "Wunschliste.",
                koKR = "경매장에서 착귀 아이템을 오른쪽 클릭해 찾거나 위시리스트 전체를 검색하세요.",
                esES = "En la casa de subastas, haz clic derecho en un objeto BoE para buscarlo, o busca tu "
                    .. "lista de deseos.",
                esMX = "En la casa de subastas, haz clic derecho en un objeto BoE para buscarlo, o busca tu "
                    .. "lista de deseos.",
                ruRU = "На аукционе щелкните правой кнопкой по предмету BoE, чтобы найти его, или ищите весь "
                    .. "список желаний.",
                frFR = "À l'hôtel des ventes, faites un clic droit sur un objet LqÉ pour le chercher, ou "
                    .. "cherchez votre liste de souhaits.",
                ptBR = "Na Casa de Leilões, clique com o botão direito num item BoE para buscá-lo, ou busque "
                    .. "sua lista de desejos.",
            },
        },
        {
            icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue",
            open = function() ns.Settings.ShowSwitch("later", "bagLater") end,
            try = {
                shown = function() return not (ns.db.tooltipLater and ns.db.bagLater) end,
                run = function() ns.Settings.ShowSwitch("later", "bagLater") end,
            },
            title = {
                enUS = "Higher-Level Gear",
                zhCN = "高等级装备",
                zhTW = "高等級裝備",
                deDE = "Ausrüstung höherer Stufe",
                koKR = "상위 레벨 장비",
                esES = "Equipo de nivel superior",
                esMX = "Equipo de nivel superior",
                ruRU = "Снаряжение выше уровня",
                frFR = "Équipement de niveau supérieur",
                ptBR = "Equipamento de nível maior",
            },
            text = {
                enUS = "Gear above your level shows its gain, and a blue bag arrow. Turn it on in Settings.",
                zhCN = "高于你等级的装备也会显示提升值，背包中以蓝色箭头标出。在设置中开启。",
                zhTW = "高於你等級的裝備也會顯示提升值，背包中以藍色箭頭標示。在設定中開啟。",
                deDE = "Ausrüstung über Eurer Stufe zeigt ihren Zugewinn und einen blauen Pfeil in den Taschen. "
                    .. "Aktiviert es in den Optionen.",
                koKR = "내 레벨보다 높은 장비도 상승치와 가방 속 파란 화살표를 표시합니다. 설정에서 켜세요.",
                esES = "El equipo de nivel superior al tuyo muestra su ganancia y una flecha azul en tus bolsas. "
                    .. "Actívalo en la Configuración.",
                esMX = "El equipo de nivel superior al tuyo muestra su ganancia y una flecha azul en tus bolsas. "
                    .. "Actívalo en la Configuración.",
                ruRU = "Снаряжение выше вашего уровня показывает прирост и синюю стрелку в сумках. Включите это "
                    .. "в параметрах.",
                frFR = "L'équipement au-dessus de votre niveau affiche son gain et une flèche bleue dans vos sacs. "
                    .. "Activez-le dans les Paramètres.",
                ptBR = "Equipamentos acima do seu nível mostram o ganho e uma seta azul nas bolsas. Ative nas "
                    .. "Configurações.",
            },
        },
        {
            icon = "Interface\\Icons\\INV_Misc_Book_09",
            open = function() ns.WeightsPanel.Show() end,
            title = {
                enUS = "Shared Weight Profiles",
                zhCN = "共用权重配置",
                zhTW = "共用權重設定檔",
                deDE = "Geteilte Profile",
                koKR = "공유 가중치 프로필",
                esES = "Perfiles compartidos",
                esMX = "Perfiles compartidos",
                ruRU = "Общие профили весов",
                frFR = "Profils partagés",
                ptBR = "Perfis compartilhados",
            },
            text = {
                enUS = "Hunters, casters and healers keep their stat weight profile across weapon setups.",
                zhCN = "猎人、施法者和治疗者切换武器时会保留自己的属性权重配置。",
                zhTW = "獵人、施法者和治療者切換武器時會保留自己的屬性權重設定檔。",
                deDE = "Jäger, Zauberwirker und Heiler behalten ihr Profil der Wertgewichtung bei jedem "
                    .. "Waffenwechsel.",
                koKR = "사냥꾼, 주문시전자, 치유사는 무기 구성을 바꿔도 능력치 가중치 프로필이 유지됩니다.",
                esES = "Cazadores, lanzadores y sanadores conservan su perfil de pesos de atributos al cambiar "
                    .. "de armas.",
                esMX = "Cazadores, lanzadores y sanadores conservan su perfil de pesos de atributos al cambiar "
                    .. "de armas.",
                ruRU = "Охотники, заклинатели и лекари сохраняют профиль весов характеристик при смене оружия.",
                frFR = "Les chasseurs, lanceurs de sorts et soigneurs gardent leur profil de poids en changeant "
                    .. "d'armes.",
                ptBR = "Caçadores, conjuradores e curadores mantêm o perfil de pesos de atributos ao trocar de "
                    .. "armas.",
            },
        },
    },
}

local EMBLEM = "Interface\\AddOns\\ForeverLevelingBiS\\Media\\Icon"
local EMBLEM_SIZE = 18 -- on Open
local HERO_SIZE = 36 -- the emblem left of the heading
local NOTE_ICON = "Interface\\Icons\\INV_Misc_Note_01"
local WIDTH = 460
local PAD = 18
local ICON = 40
local GAP = 14 -- between an icon and its text
local CARD_PAD = 12 -- inside a note's card, around its icon and text
local STRIPE = 3 -- the accent stripe down a card's left edge (Modern)
local CARD_GAP = 10 -- between cards
local HEAD_TOP = 14 -- above the heading, under the title band
local HEAD_GAP = 12 -- between the heading and the glow's foot
local RULE_GAP = 14 -- between the glow's foot and the first card
local OPEN_GAP = 16 -- above Open
local TITLE_GAP = 5 -- between a note's name and its text
local LINE_SPACING = 2 -- between the lines of a note's text
local TRY_GAP = 8 -- above a note's Try it now
local DELAY = 4 -- seconds after login, once the game's own windows have come up

local frame

-- A note's text in the client's language, else English.
local function Text(t)
    return t[ns.locale] or t.enUS or ""
end

local function Icon(item)
    local icon = item.icon
    if type(icon) == "function" then
        local ok, path = pcall(icon, ns.GetPlayer())
        icon = ok and path or nil
    end
    return icon or NOTE_ICON
end

-- Opens the window, unless it's open already (UI.Toggle would close it).
function N.OpenWindow()
    if not (ns.UI.Frame() and ns.UI.Frame():IsShown()) then ns.UI.Toggle() end
end

-- Where the title band ends, down from the frame's top: a skin's frame has
-- its title bar for one (W.TitleBand).
local function BandBottom()
    local fr = T.Classic() and T.Skin() and T.Skin().frame
    if fr then return fr.bar * fr.scale end
    return 1 + W.Inset() + W.TITLE_HEIGHT
end

-- The accent on `tex`, fading from alpha a1 to a2 (left to right, or bottom
-- to top); flat at a1 where gradients are missing.
local function Fade(tex, orient, a1, a2)
    local r, g, b = T.Accent()
    local ok = CreateColor and pcall(tex.SetGradient, tex, orient, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
    if not ok then tex:SetColorTexture(r, g, b, a1) end
end

-- `fs` in font object `object`'s font, `plus` points bigger (so it follows
-- the text size and font settings).
local function Bigger(fs, object, plus)
    local path, size, flags = object:GetFont()
    if path and size then fs:SetFont(path, math.floor(size + 0.5) + plus, flags or "") end
end

-- Sizes the cards to their wrapped text and the frame to its cards, again on
-- a change of text size, font or accent: the heading (the version in the
-- accent) by the emblem over a glow rising from under it, then the
-- cards, then Open.
local function Layout()
    local inset = W.Inset()
    local left = PAD + inset
    local inner = WIDTH - 2 * PAD -- a card's width
    local textWidth = inner - 2 * CARD_PAD - ICON - GAP
    frame:SetScale(T.Get("scale"))
    frame:SetSize(WIDTH + 2 * inset, 100)

    local y = BandBottom() + HEAD_TOP
    frame.hero:ClearAllPoints()
    frame.hero:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -y)
    Bigger(frame.heading, ForeverLevelingBiSFontNormalLarge, 4)
    frame.heading:SetText(string.format(L["What's new in %s"], T.AccentHex() .. N.NOTES.version .. "|r"))
    y = y + math.max(HERO_SIZE, frame.heading:GetStringHeight() or 20) + HEAD_GAP
    frame.glow:ClearAllPoints()
    frame.glow:SetPoint("TOPLEFT", frame, "TOPLEFT", 1 + inset, -BandBottom())
    frame.glow:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -1 - inset, -y)
    Fade(frame.glow, "VERTICAL", 0.16, 0)
    y = y + 1 + RULE_GAP

    for _, row in ipairs(frame.rows) do
        Bigger(row.title, ForeverLevelingBiSFontNormal, 1)
        Bigger(row.text, ForeverLevelingBiSFontHighlightSmall, 1) -- (as the bubbles')
        row.title:SetWidth(textWidth)
        row.text:SetWidth(textWidth)
        local h = (row.title:GetStringHeight() or 12) + TITLE_GAP + (row.text:GetStringHeight() or 12)
        if row.try then
            local shown = row.item.try.shown()
            row.try:SetShown(shown)
            if shown then
                W.SetActive(row.try, true)
                h = h + TRY_GAP + row.try:GetHeight()
            end
        end
        h = math.max(ICON, h) + 2 * CARD_PAD
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -y)
        row:SetSize(inner, h)
        row.wash:SetWidth(inner * 0.6)
        Fade(row.wash, "HORIZONTAL", 0.14, 0)
        if row.stripe then row.stripe:SetColorTexture(T.Accent()) end
        y = y + h + CARD_GAP
    end

    local open = frame.open
    open:SetWidth(math.max(140, (open.label:GetStringWidth() or 0) + EMBLEM_SIZE + 6 + 40))
    W.SetActive(open, true) -- (lit: what the window is for)
    if not T.Classic() then open.label:SetTextColor(T.Accent()) end -- (Classic: the button's gold)
    frame:SetHeight(y - CARD_GAP + OPEN_GAP + open:GetHeight() + PAD + inset)
end

-- One of the notes: a card (a box as the Settings panel's, lit from the left
-- in the accent, with an accent stripe in the Modern theme) with its icon,
-- its name (in gold) and its text under it; a click opens what it's about,
-- in place of this window.
local function Row(item)
    local row = CreateFrame("Button", nil, frame, "BackdropTemplate")
    W.Box(row)
    local edge = T.Classic() and 4 or 1 -- (inside the box's border)
    row.wash = row:CreateTexture(nil, "BORDER")
    row.wash:SetPoint("TOPLEFT", row, "TOPLEFT", edge, -edge)
    row.wash:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", edge, edge)
    row.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    if not T.Classic() then
        row.stripe = row:CreateTexture(nil, "ARTWORK")
        row.stripe:SetPoint("TOPLEFT", row, "TOPLEFT", edge, -edge)
        row.stripe:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", edge, edge)
        row.stripe:SetWidth(STRIPE)
    end
    W.AddHighlight(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", CARD_PAD, -CARD_PAD)
    if item.badge then
        -- (whole: its own round rim; as big as the others with their border
        -- (Classic, W.IconBorder: 39/31) or crop (Modern), on their middle)
        local size = math.floor(ICON * (T.Classic() and 39 / 31 or 1.12) + 0.5)
        row.icon:SetSize(size, size)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("CENTER", row, "TOPLEFT", CARD_PAD + ICON / 2, -(CARD_PAD + ICON / 2))
        row.icon:SetTexCoord(0, 1, 0, 1)
    elseif T.Classic() then
        W.IconBorder(row.icon)
    else
        row.icon:SetTexCoord(5 / 64, 59 / 64, 5 / 64, 59 / 64)
    end
    row.title = row:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", CARD_PAD + ICON + GAP, -CARD_PAD) -- (past the icon's place)
    row.title:SetJustifyH("LEFT")
    row.title:SetText(Text(item.title))
    row.text = row:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontHighlightSmall")
    row.text:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -TITLE_GAP)
    row.text:SetJustifyH("LEFT")
    row.text:SetSpacing(LINE_SPACING)
    row.text:SetTextColor(0.85, 0.85, 0.85)
    row.text:SetText(Text(item.text))
    row.item = item
    row:SetScript("OnClick", function()
        frame:Hide()
        if item.open then item.open() else N.OpenWindow() end
    end)
    if item.try then -- (under the text, lit as Open: what the note asks)
        row.try = W.FitButton(W.FlatButton(row, "", 90, 22))
        row.try:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -TRY_GAP)
        row.try:SetText(L["Try it now"])
        row.try:SetScript("OnClick", function()
            frame:Hide()
            item.try.run()
        end)
    end
    return row
end

local function Create()
    if not ns.UI.Frame() then T.Apply() end -- (the fonts, before any text is measured: UI.lua's Create)
    frame = CreateFrame("Frame", "ForeverLevelingBiSWhatsNew", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH + 2 * W.Inset(), 100)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    W.Window(frame)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    -- (again a frame after it shows, in case text measured while hidden came out short)
    frame:SetScript("OnShow", function() if C_Timer and C_Timer.After then C_Timer.After(0, Layout) end end)
    table.insert(UISpecialFrames, "ForeverLevelingBiSWhatsNew") -- close with Escape

    local _, band = W.TitleBand(frame, "Forever Leveling BiS", "ForeverLevelingBiSFontNormal")
    local close = W.CloseButton(frame)
    if not T.Classic() then close:SetPoint("RIGHT", band, "RIGHT", -(W.TITLE_HEIGHT - 20) / 2, 0) end
    frame.close = close

    -- The heading: the emblem, big, and "What's new in 1.3.0" by it, over a
    -- glow in the accent rising from under them.
    frame.glow = frame:CreateTexture(nil, "BORDER", nil, 1)
    frame.glow:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.hero = frame:CreateTexture(nil, "ARTWORK")
    frame.hero:SetSize(HERO_SIZE, HERO_SIZE)
    frame.hero:SetTexture(EMBLEM)
    frame.heading = frame:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormalLarge")
    frame.heading:SetPoint("LEFT", frame.hero, "RIGHT", 10, 0)
    frame.heading:SetTextColor(1, 1, 1)

    frame.rows = {}
    for i, item in ipairs(N.NOTES.items) do
        frame.rows[i] = Row(item) -- (placed by Layout)
    end

    -- Open: the window, the addon's emblem left of its label (both its own,
    -- so they center together).
    local open = W.FlatButton(frame, "", 140, 26)
    open:SetPoint("BOTTOM", frame, "BOTTOM", 0, PAD + W.Inset())
    open.label = open:CreateFontString(nil, "OVERLAY", "ForeverLevelingBiSFontNormal")
    open.label:SetPoint("CENTER", open, "CENTER", (EMBLEM_SIZE + 6) / 2, 0)
    open.label:SetText(L["Open"])
    open.emblem = open:CreateTexture(nil, "OVERLAY")
    open.emblem:SetSize(EMBLEM_SIZE, EMBLEM_SIZE)
    open.emblem:SetPoint("RIGHT", open.label, "LEFT", -6, 0)
    open.emblem:SetTexture(EMBLEM)
    open:SetScript("OnClick", function()
        frame:Hide()
        N.OpenWindow()
    end)
    frame.open = open

    frame:Hide()
    T.Track(Layout)
end

-- Shows the notes (/bis news).
function N.Show()
    if not N.NOTES then return end
    if not frame then Create() end
    for _, row in ipairs(frame.rows) do -- (your spec may have changed)
        if row.item.paint then row.item.paint(row.icon) else row.icon:SetTexture(Icon(row.item)) end
    end
    Layout()
    frame:Show()
    ns.db.notesSeen = N.NOTES.version -- (seen once it's up)
end

function N.Frame()
    return frame
end

-- At login, the notes not shown yet, a few seconds on, out of combat.
local events = CreateFrame("Frame")
local function ShowDue()
    if not N.NOTES or ns.db.notesSeen == N.NOTES.version then return end
    if InCombatLockdown() then return events:RegisterEvent("PLAYER_REGEN_ENABLED") end
    N.Show()
end
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
    if C_Timer and C_Timer.After then C_Timer.After(event == "PLAYER_LOGIN" and DELAY or 1, ShowDue) else ShowDue() end
end)
