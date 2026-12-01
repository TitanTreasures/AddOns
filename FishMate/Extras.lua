-- FishMate: цели, прогноз навыка, чистая прибыль, лучший час, история сессий,
-- звуки и сводка улова, вехи навыка, мастерство вида, экспорт статистики.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db, char

---------------------------------------------------------------------------
-- Общие окна
---------------------------------------------------------------------------

function ns.MakeWindow(name, width, height, title)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", name, UIParent, template)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    if UISpecialFrames then table.insert(UISpecialFrames, name) end
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.titleText:SetPoint("TOP", 0, -14)
    f.titleText:SetText(title)
    f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.body:SetPoint("TOPLEFT", 18, -36)
    f.body:SetWidth(width - 36)
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Вёрстка окон: текст сверху вниз, заголовки с линией, колонки, подсветка блока.
-- Строки переиспользуются при каждом обновлении окна.
---------------------------------------------------------------------------

local Flow = {}
Flow.__index = Flow

local Flow_PlainText = function(self)
    local parts = {}
    for i = 1, self.nfs do
        local f = self.fs[i]
        if f:IsShown() then table.insert(parts, f:GetText() or "") end
    end
    return table.concat(parts, "\n")
end

function ns.NewFlow(parent, x, width)
    Flow.PlainText = Flow_PlainText
    return setmetatable({ parent = parent, x = x, width = width, fs = {}, nfs = 0, tex = {}, ntex = 0, y = 0 }, Flow)
end

function Flow:Reset(y)
    for _, f in ipairs(self.fs) do f:Hide() end
    for _, t in ipairs(self.tex) do t:Hide() end
    self.nfs, self.ntex, self.y = 0, 0, y or 0
end

function Flow:_fs(font)
    self.nfs = self.nfs + 1
    local f = self.fs[self.nfs]
    if not f then
        f = self.parent:CreateFontString(nil, "OVERLAY", font)
        self.fs[self.nfs] = f
    end
    if f.SetFontObject and _G[font] then f:SetFontObject(_G[font]) end
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    f:SetTextColor(1, 1, 1)
    f:Show()
    return f
end

function Flow:_tex(layer)
    self.ntex = self.ntex + 1
    local t = self.tex[self.ntex]
    if not t then
        t = self.parent:CreateTexture(nil, layer or "ARTWORK")
        self.tex[self.ntex] = t
    end
    t:Show()
    return t
end

local function Height(f)
    local h = f.GetStringHeight and f:GetStringHeight()
    if not h or h <= 0 then
        local _, n = (f:GetText() or ""):gsub("\n", "")
        h = (n + 1) * 12
    end
    return h
end

-- opts: indent, font, color = {r, g, b}, after (отступ снизу), width, justify
function Flow:Text(text, opts)
    opts = opts or {}
    local f = self:_fs(opts.font or "GameFontHighlightSmall")
    local indent = opts.indent or 0
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x + indent, self.y)
    f:SetWidth(opts.width or (self.width - indent))
    f:SetHeight(0)
    if opts.justify then f:SetJustifyH(opts.justify) end
    if opts.color then f:SetTextColor(opts.color[1], opts.color[2], opts.color[3]) end
    f:SetText(text or "")
    local h = Height(f)
    f:SetHeight(h)
    self.y = self.y - h - (opts.after or 3)
    return f
end

function Flow:Divider()
    local t = self:_tex("ARTWORK")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, self.y)
    t:SetSize(self.width, 1)
    t:SetColorTexture(1, 0.82, 0, 0.35)
    self.y = self.y - 6
end

function Flow:Header(text)
    if self.nfs > 0 then self.y = self.y - 6 end
    self:Text(text, { font = "GameFontNormal", after = 2 })
    self:Divider()
end

function Flow:Gap(n) self.y = self.y - (n or 6) end

-- cols = { { text, width, justify, color }, ... }; возвращает y верха строки
function Flow:Columns(cols, opts)
    opts = opts or {}
    local x, top, h = self.x + (opts.indent or 0), self.y, 0
    for _, c in ipairs(cols) do
        local f = self:_fs(opts.font or "GameFontHighlightSmall")
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", self.parent, "TOPLEFT", x, top)
        f:SetWidth(c[2])
        f:SetHeight(0)
        f:SetJustifyH(c[3] or "LEFT")
        if c[4] then f:SetTextColor(c[4][1], c[4][2], c[4][3]) end
        f:SetText(c[1] or "")
        h = math.max(h, Height(f))
        x = x + c[2] + 6
    end
    self.y = top - math.max(h, opts.minHeight or 0) - (opts.after or 4)
    return top
end

-- Подсветка блока: BeginBox() ... EndBox()
function Flow:BeginBox() self.boxTop = self.y; self.y = self.y - 4 end
function Flow:EndBox(r, g, b, a)
    local t = self:_tex("BACKGROUND")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x - 6, self.boxTop + 2)
    t:SetSize(self.width + 12, self.boxTop - self.y + 2)
    t:SetColorTexture(r or 0.2, g or 0.8, b or 0.2, a or 0.12)
    self.y = self.y - 6
end

local function Button(parent, text, w, point, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint(point, x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function PlayKit(...)
    if not PlaySound then return end
    for _, id in ipairs({ ... }) do
        if id and pcall(PlaySound, id) then return end
    end
end

---------------------------------------------------------------------------
-- Цены приманок и чистая прибыль
---------------------------------------------------------------------------

-- Цена приманки: аукцион, иначе цена торговца (в 4 раза дороже цены продажи)
function ns.LurePrice(id)
    local ah = ns.AuctionPrice(id)
    if ah then return ah, false end
    local sell = ns.ItemSellPrice(id) or 0
    return sell * 4, true
end

function ns.SessionLureCost(s)
    s = s or ns.session
    local total = 0
    for id, n in pairs((s and s.lures) or {}) do total = total + ns.LurePrice(id) * n end
    return total
end

-- Расход приманок: таймер на удочке вырос, а в сумке стало на одну меньше
local lastLure, lastCounts = nil, {}
local function LureCounts()
    local t = {}
    for id in pairs(data.LURES) do t[id] = ns.ItemCount(id) end
    return t
end
ns.OnTick(function()
    local left = ns.lureLeft
    local counts = LureCounts()
    if left and (not lastLure or left > lastLure + 5) then
        for id, n in pairs(counts) do
            if lastCounts[id] and n < lastCounts[id] then
                local s = ns.session
                if s then
                    s.lures = s.lures or {}
                    s.lures[id] = (s.lures[id] or 0) + (lastCounts[id] - n)
                end
                D("использована приманка", id)
            end
        end
    end
    lastLure, lastCounts = left, counts
end)

function ns.SessionNet(s)
    s = s or ns.session
    if not s then return 0, 0, 0 end
    local value = ns.ItemsValue(s.items)
    local cost = ns.SessionLureCost(s)
    local net = value - cost
    local perHour = net / math.max(60, ns.SessionSeconds(s)) * 3600
    return net, perHour, cost
end

---------------------------------------------------------------------------
-- Прогноз навыка
---------------------------------------------------------------------------

-- Возвращает: цель, сколько уловов, секунд (или nil)
function ns.SkillETA()
    local rank, maxRank = ns.GetFishingSkill()
    if not rank or not maxRank or rank >= maxRank then return nil end
    local catches = 0
    for r = rank, maxRank - 1 do catches = catches + ns.CatchesPerPoint(r) end
    local s = ns.session
    local pace = 18 -- секунд на улов, пока своих данных мало
    if s and s.catches >= 5 then pace = ns.SessionSeconds(s) / s.catches end
    return maxRank, math.ceil(catches), catches * pace
end

function ns.SkillETAText()
    local target, catches, sec = ns.SkillETA()
    if not target then
        local rank, maxRank = ns.GetFishingSkill()
        if rank and maxRank and rank >= maxRank and maxRank < 300 then
            return L["|cffffcc00Навык упёрся в "] .. maxRank .. L[" - нужна следующая ступень (/fm guide)|r"]
        end
        return nil
    end
    return (L["До %d: ~%d уловов, ~%s"]):format(target, catches, ns.FormatDuration(sec))
end

---------------------------------------------------------------------------
-- Цели на сессию
---------------------------------------------------------------------------

local GOAL_NAMES = { catches = L["уловов"], value = L["выручки"], time = L["времени"] }

local function GoalProgress(g)
    local s = ns.session
    if not s then return 0 end
    if g.kind == "item" then return (s.items and s.items[g.id]) or 0 end
    if g.kind == "catches" then return s.catches or 0 end
    if g.kind == "value" then return (ns.SessionNet(s)) end
    if g.kind == "time" then return ns.SessionSeconds(s) end
    return 0
end

local function GoalLabel(g)
    if g.kind == "item" then return ns.ItemLink(g.id) end
    return GOAL_NAMES[g.kind] or g.kind
end

local function Fmt(g, v)
    if g.kind == "value" then return ns.Money(math.floor(v)) end
    if g.kind == "time" then return ns.FormatDuration(v) end
    return tostring(math.floor(v))
end

local function Bar(p)
    local n = math.floor(math.min(1, p) * 10)
    return "|cff33ff33" .. string.rep("#", n) .. "|r|cff555555" .. string.rep("-", 10 - n) .. "|r"
end

function ns.GoalLines()
    local lines = {}
    for _, g in ipairs(db.goals) do
        local v = GoalProgress(g)
        local done = v >= g.target
        table.insert(lines, ("%s %s %s/%s%s"):format(Bar(v / g.target), GoalLabel(g), Fmt(g, v), Fmt(g, g.target),
            done and L[" |cff33ff33готово|r"] or ""))
    end
    return lines
end

-- Короткая строка для панели: первая невыполненная цель
function ns.GoalShort()
    for _, g in ipairs(db.goals) do
        local v = GoalProgress(g)
        if v < g.target then
            return (L["Цель: %s %s/%s"]):format(GoalLabel(g), Fmt(g, v), Fmt(g, g.target))
        end
    end
    if #db.goals > 0 then return L["|cff33ff33Все цели выполнены!|r"] end
    return nil
end

function ns.AddGoal(kind, a, b)
    local g
    if kind == "item" then g = { kind = "item", id = a, target = b or 20 }
    elseif kind == "value" then g = { kind = "value", target = math.floor(a * 10000) }
    elseif kind == "time" then g = { kind = "time", target = math.floor(a * 60) }
    else g = { kind = "catches", target = a } end
    if not g.target or g.target <= 0 then return end
    table.insert(db.goals, g)
    while #db.goals > 6 do table.remove(db.goals, 1) end
    ns.Print((L["цель добавлена: %s %s"]):format(GoalLabel(g), Fmt(g, g.target)))
    if ns.RefreshGoals then ns.RefreshGoals() end
end

local function CheckGoals()
    local s = ns.session
    if not s then return end
    for _, g in ipairs(db.goals) do
        if g.doneFor ~= s.id and GoalProgress(g) >= g.target then
            g.doneFor = s.id
            ns.Alert(L["Цель выполнена: "] .. GoalLabel(g) .. " " .. Fmt(g, g.target))
            if db.eventSounds then PlayKit(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE, 878) end
        end
    end
end

-- /fm goal ...
function ns.GoalCommand(rest)
    rest = rest or ""
    local id = ns.ItemIDFromLink(rest)
    local n = tonumber(rest:match("(%d+)%s*$"))
    if rest == "" then ns.ToggleGoals(); return end
    if rest == "clear" then wipe(db.goals); ns.Print(L["цели очищены."]); if ns.RefreshGoals then ns.RefreshGoals() end; return end
    if id then ns.AddGoal("item", id, (n and n ~= id) and n or 20); return end
    local kind, num = rest:match("^(%a+)%s+([%d%.]+)")
    num = tonumber(num)
    if kind == "catches" and num then ns.AddGoal("catches", num)
    elseif kind == "gold" and num then ns.AddGoal("value", num)
    elseif kind == "time" and num then ns.AddGoal("time", num)
    elseif tonumber(rest:match("^(%d+)")) then
        ns.AddGoal("item", tonumber(rest:match("^(%d+)")), tonumber(rest:match("^%d+%s+(%d+)")) or 20)
    else
        ns.Print(L["цели: /fm goal [ссылка на рыбу] 20, /fm goal catches 100, /fm goal gold 2, /fm goal time 60, /fm goal clear"])
    end
end

local goalsWin
function ns.RefreshGoals()
    if not goalsWin or not goalsWin:IsShown() then return end
    local lines = ns.GoalLines()
    goalsWin.body:SetText(#lines > 0 and table.concat(lines, "\n")
        or L["Целей нет.\n\nДобавить: Alt+клик по рыбе в коллекции или в окне \"Что тут ловится\",\nили /fm goal [Shift+клик по рыбе] 20, /fm goal catches 100,\n/fm goal gold 2 (чистыми), /fm goal time 60 (минут)."])
end

function ns.ToggleGoals()
    if not goalsWin then
        goalsWin = ns.MakeWindow("FishMateGoals", 380, 210, L["Цели на сессию"])
        Button(goalsWin, L["Очистить"], 100, "BOTTOMLEFT", 18, 14, function() ns.GoalCommand("clear") end)
        Button(goalsWin, L["100 уловов"], 100, "BOTTOMLEFT", 122, 14, function() ns.AddGoal("catches", 100) end)
        Button(goalsWin, L["1 золотой"], 100, "BOTTOMLEFT", 226, 14, function() ns.AddGoal("value", 1) end)
        goalsWin:SetScript("OnShow", ns.RefreshGoals)
    end
    if goalsWin:IsShown() then goalsWin:Hide() else goalsWin:Show() end
end

---------------------------------------------------------------------------
-- Лучший час для рыбы
---------------------------------------------------------------------------

function ns.BestHourText(id)
    local hours = db.fishHours[id]
    if not hours then return nil end
    local best, bestN, total = nil, 0, 0
    for h, n in pairs(hours) do
        total = total + n
        if n > bestN then best, bestN = h, n end
    end
    if not best or total < 5 then return nil end
    return (L["Чаще всего у вас: %02d-%02d ч по серверу (%d из %d)"]):format(best, (best + 1) % 24, bestN, total)
end

---------------------------------------------------------------------------
-- Мастерство вида
---------------------------------------------------------------------------

local TIERS = { 10, 50, 100, 250, 500, 1000 }
local TIER_NAMES = { L["бронза"], L["серебро"], L["золото"], L["платина"], L["алмаз"], L["легенда"] }
local TIER_COLORS = { { 0.8, 0.5, 0.2 }, { 0.75, 0.75, 0.8 }, { 1, 0.82, 0 }, { 0.6, 0.9, 1 }, { 0.7, 0.4, 1 }, { 1, 0.5, 0 } }

function ns.Mastery(count)
    local tier = 0
    for i, n in ipairs(TIERS) do if count >= n then tier = i end end
    return tier, TIERS[tier + 1], TIER_NAMES[tier], TIER_COLORS[tier]
end

function ns.MasteryText(count)
    local tier, nextAt, name = ns.Mastery(count)
    if tier == 0 then return (L["Мастерство: %d/%d до бронзы"]):format(count, TIERS[1]) end
    if nextAt then return (L["Мастерство: %s, %d/%d до следующей ступени"]):format(name, count, nextAt) end
    return L["Мастерство: легенда!"]
end

---------------------------------------------------------------------------
-- Сводка улова и звуки
---------------------------------------------------------------------------

local recap
local function ShowRecap(caught)
    if not db.catchRecap then return end
    if not recap then
        recap = CreateFrame("Frame", "FishMateRecap", UIParent)
        recap:SetSize(200, 40)
        recap:SetPoint("CENTER", 0, -140)
        recap:SetFrameStrata("HIGH")
        recap.icons = {}
        for i = 1, 4 do
            local t = recap:CreateTexture(nil, "ARTWORK")
            t:SetSize(32, 32)
            t:SetPoint("LEFT", (i - 1) * 50, 0)
            local fs = recap:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            fs:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 2, -2)
            recap.icons[i] = { tex = t, num = fs }
        end
    end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    for i, slot in ipairs(recap.icons) do
        local c = caught[i]
        if c then
            slot.tex:SetTexture(GetInstant and select(5, GetInstant(c.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            slot.num:SetText(c.qty > 1 and c.qty or "")
            slot.tex:Show(); slot.num:Show()
        else
            slot.tex:Hide(); slot.num:Hide()
        end
    end
    recap:SetWidth(math.max(1, #caught) * 50)
    recap:Show()
    recap.hideAt = GetTime() + 3
    C_Timer.After(3.1, function()
        if recap.hideAt and GetTime() >= recap.hideAt then recap:Hide() end
    end)
end

ns.Listen("CATCH", function(caught, z, s)
    -- лучший час
    local h = GetGameTime and GetGameTime() or tonumber(date("%H"))
    local totals = ns.CaughtTotals and ns.CaughtTotals() or {}
    for _, c in ipairs(caught) do
        db.fishHours[c.id] = db.fishHours[c.id] or {}
        db.fishHours[c.id][h] = (db.fishHours[c.id][h] or 0) + c.qty
        -- мастерство: перешли порог?
        local now = totals[c.id] or 0
        local before = now - c.qty
        local t1, t2 = ns.Mastery(before), ns.Mastery(now)
        if t2 > t1 and (ns.ItemQuality(c.id) or 1) ~= 0 then
            local _, _, name = ns.Mastery(now)
            ns.Print((L["|cffffd100Мастерство %s: %s!|r (%d поймано)"]):format(ns.ItemLink(c.id), name, now))
        end
    end
    if s and z and z.name then
        s.zones = s.zones or {}
        s.zones[z.name] = (s.zones[z.name] or 0) + 1
    end
    if db.eventSounds then PlayKit(SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND, 120) end
    ShowRecap(caught)
    CheckGoals()
    if ns.RefreshGoals then ns.RefreshGoals() end
end)

ns.Listen("ESCAPE", function()
    if db.eventSounds then PlayKit(SOUNDKIT and SOUNDKIT.IG_QUEST_FAILED, 847) end
end)

---------------------------------------------------------------------------
-- Вехи навыка (данные Classic; в Forever могут отличаться)
---------------------------------------------------------------------------

local MILESTONES = {
    { 20,  L["Можно сделать Fish Bowl для лагеря (задание \"Camping 101: Fishing\")."], true },
    { 50,  L["Учитесь у тренера рыбной ловли: Подмастерье, потолок навыка 150 (нужен 10 уровень)."] },
    { 125, L["Можно купить книгу Expert Fishing - The Bass and You у Old Man Heming в Пиратской Бухте: Эксперт, потолок 225."] },
    { 140, L["Можно сделать Fishing Rack для лагеря."], true },
    { 225, L["Задание \"Nat Pagle, Angler Extreme\" у Ната Пэгла в Пылевых топях: Мастер, потолок 300."] },
    { 300, L["Можно сделать Fishing Hut для лагеря. Навык на максимуме!"], true },
}

-- onlyLast: при входе в игру показать только самую свежую непоказанную веху
local function CheckMilestones(onlyLast)
    local rank = ns.GetFishingSkill()
    if not rank then return end
    char.milestones = char.milestones or {}
    local fresh = {}
    for _, m in ipairs(MILESTONES) do
        if rank >= m[1] and not char.milestones[m[1]] then
            char.milestones[m[1]] = true
            table.insert(fresh, m)
        end
    end
    if onlyLast and #fresh > 1 then fresh = { fresh[#fresh] } end
    for _, m in ipairs(fresh) do
        ns.Print((L["|cffffd100Навык %d:|r %s"]):format(m[1], m[2]))
    end
    if #fresh > 0 and not onlyLast and db.eventSounds then PlayKit(SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST, 8959) end
end
ns.MILESTONES = MILESTONES

ns.Listen("SKILL_UP", function() CheckMilestones(false); CheckGoals() end)

---------------------------------------------------------------------------
-- История сессий
---------------------------------------------------------------------------

local function Snapshot(s)
    if not s or not s.id or (s.catches or 0) == 0 then return end
    local net, _, cost = ns.SessionNet(s)
    local zone, zn = nil, 0
    for name, n in pairs(s.zones or {}) do if n > zn then zone, zn = name, n end end
    local best, bestP
    for id in pairs(s.items or {}) do
        local p = ns.PriceOf(id)
        if (ns.ItemQuality(id) or 1) >= 1 and (not bestP or p > bestP) then best, bestP = id, p end
    end
    local e = {
        id = s.id, date = s.date or date("%d.%m %H:%M"), sec = math.floor(ns.SessionSeconds(s)),
        casts = s.casts, catches = s.catches, escapes = s.escapes, missed = s.missed or 0,
        value = math.floor(ns.ItemsValue(s.items)), cost = math.floor(cost), zone = zone, best = best,
    }
    for i, old in ipairs(db.history) do
        if old.id == e.id then db.history[i] = e; return end
    end
    table.insert(db.history, 1, e)
    while #db.history > 50 do table.remove(db.history) end
end
ns.SaveSessionHistory = function() Snapshot(ns.session) end

ns.Listen("SESSION_SAVE", Snapshot)
ns.OnModeChange(function(on) if not on then Snapshot(ns.session) end end)
ns.On("PLAYER_LOGOUT", function() Snapshot(ns.session) end)

function ns.HistoryLines(n)
    local lines = {}
    for i = 1, math.min(n or 15, #db.history) do
        local e = db.history[i]
        table.insert(lines, (L["%s  %s  %s: улов %d/%d, %s%s"]):format(
            e.date, ns.FormatDuration(e.sec), ns.Truncate(e.zone or "?", 18), e.catches, e.casts or 0,
            ns.Money(e.value - (e.cost or 0)), e.best and (" " .. ns.ItemLink(e.best)) or ""))
    end
    return lines
end

local histWin
function ns.HistoryPlainText()
    return histWin and histWin.flow and histWin.flow:PlainText() or ""
end

local function RenderHistory()
    local flow = histWin.flow
    flow:Reset(-40)
    Snapshot(ns.session)
    local total, catches, sec = 0, 0, 0
    for _, e in ipairs(db.history) do
        total = total + e.value - (e.cost or 0); catches = catches + e.catches; sec = sec + e.sec
    end
    flow:Header(L["Итого"])
    flow:Columns({
        { (L["Сессий: %d"]):format(#db.history), 130 },
        { ns.FormatDuration(sec), 100 },
        { (L["Улов: %d"]):format(catches), 110 },
        { ns.Money(total), 150 },
    }, { after = 4 })
    flow:Header(L["Последние сессии"])
    if #db.history == 0 then
        flow:Text(L["Пока пусто: сессия попадает сюда, когда выключается режим рыбалки."], { color = { 0.6, 0.6, 0.6 } })
        return
    end
    local cols = { 72, 58, 140, 60, 92, 150 }
    flow:Columns({ { L["Дата"], cols[1] }, { L["Время"], cols[2] }, { L["Зона"], cols[3] },
        { L["Улов"], cols[4], "RIGHT" }, { L["Чистыми"], cols[5], "RIGHT" }, { L["Лучший улов"], cols[6] } },
        { font = "GameFontNormalSmall", after = 4 })
    for i = 1, math.min(15, #db.history) do
        local e = db.history[i]
        flow:Columns({
            { e.date, cols[1], "LEFT", { 0.7, 0.7, 0.7 } },
            { ns.FormatDuration(e.sec), cols[2] },
            { ns.Truncate(e.zone or "?", 22), cols[3], "LEFT", { 1, 0.82, 0 } },
            { ("%d/%d"):format(e.catches, e.casts or 0), cols[4], "RIGHT" },
            { ns.Money(e.value - (e.cost or 0)), cols[5], "RIGHT" },
            { e.best and ns.ItemLink(e.best) or "", cols[6] },
        }, { after = 2 })
    end
end

function ns.ToggleHistory()
    if not histWin then
        histWin = ns.MakeWindow("FishMateHistory", 640, 300, L["История рыбалки"])
        histWin.body:Hide()
        histWin.flow = ns.NewFlow(histWin, 20, 600)
        histWin:SetScript("OnShow", function()
            RenderHistory()
            histWin:SetHeight(math.max(180, -histWin.flow.y + 50))
        end)
        Button(histWin, L["Экспорт"], 100, "BOTTOMLEFT", 18, 14, function() ns.ToggleExport() end)
    end
    if histWin:IsShown() then histWin:Hide() else histWin:Show() end
end

---------------------------------------------------------------------------
-- Экспорт в текст (скопировать в Discord)
---------------------------------------------------------------------------

local function Plain(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
    return s
end

function ns.ExportText()
    local out = { L["FishMate - статистика рыбалки "] .. date("%d.%m.%Y") }
    local rank, maxRank = ns.GetFishingSkill()
    if rank then table.insert(out, (L["Навык: %d/%d"]):format(rank, maxRank or 0)) end
    if ns.RecordLines then
        for _, l in ipairs(ns.RecordLines()) do table.insert(out, l) end
    end
    table.insert(out, "")
    table.insert(out, L["Больше всего поймано:"])
    local list = {}
    for id, n in pairs(ns.CaughtTotals()) do table.insert(list, { id = id, n = n }) end
    table.sort(list, function(a, b) return a.n > b.n end)
    for i = 1, math.min(10, #list) do
        table.insert(out, ("  %s - %d"):format(ns.ItemName(list[i].id) or (L["предмет "] .. list[i].id), list[i].n))
    end
    table.insert(out, "")
    table.insert(out, L["Зоны:"])
    local zones = {}
    for _, z in pairs(db.catches) do table.insert(zones, z) end
    table.sort(zones, function(a, b) return (a.catches or 0) > (b.catches or 0) end)
    for i = 1, math.min(8, #zones) do
        local z = zones[i]
        table.insert(out, (L["  %s: улов %d из %d забросов"]):format(z.name or "?", z.catches or 0, z.casts or 0))
    end
    table.insert(out, "")
    table.insert(out, L["Последние сессии:"])
    for _, l in ipairs(ns.HistoryLines(10)) do table.insert(out, "  " .. l) end
    return Plain(table.concat(out, "\n"))
end

local exportWin
function ns.ToggleExport()
    if not exportWin then
        exportWin = ns.MakeWindow("FishMateExport", 460, 360, L["Экспорт: Ctrl+A, Ctrl+C"])
        local scroll = CreateFrame("ScrollFrame", "FishMateExportScroll", exportWin, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 18, -36)
        scroll:SetPoint("BOTTOMRIGHT", -36, 16)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
        edit:SetWidth(390)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function() exportWin:Hide() end)
        scroll:SetScrollChild(edit)
        exportWin.edit = edit
        exportWin:SetScript("OnShow", function()
            edit:SetText(ns.ExportText())
            edit:HighlightText()
            edit:SetFocus()
        end)
    end
    if exportWin:IsShown() then exportWin:Hide() else exportWin:Show() end
end

---------------------------------------------------------------------------

ns.OnInit(function()
    db, char = ns.db, ns.char
    db.goals = db.goals or {}
    db.history = db.history or {}
    db.fishHours = db.fishHours or {}
end)

ns.OnLogin(function() CheckMilestones(true) end)

local acc = 0
ns.OnTick(function()
    acc = acc + 1
    if acc >= 5 then
        acc = 0
        CheckGoals()
        if ns.RefreshGoals then ns.RefreshGoals() end
    end
end)
