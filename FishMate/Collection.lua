-- FishMate: коллекция улова, рекорды и достижения.
-- Галерея: все рыбы и находки из базы; пойманные - цветные, остальные серые.
-- Рекорды: лучшая сессия, самая длинная серия без срывов, самая быстрая поклёвка.
-- Достижения открываются сами, по желанию - эмоция в чат.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db
local win

local DERBY_RARE = { [19803] = true, [19805] = true, [19806] = true }
local EXTRA = { 19807, 19803, 19805, 19806, 6358, 6359, 6522, 13422, 7973, 6307, 6366 }

local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- Сколько раз поймано каждое: { [id] = qty }
function ns.CaughtTotals()
    local totals = {}
    for _, z in pairs(db.catches or {}) do
        for id, n in pairs(z.items or {}) do totals[id] = (totals[id] or 0) + n end
    end
    return totals
end

-- Список предметов галереи, без серого мусора
function ns.GalleryList()
    local seen, list = {}, {}
    local function Add(id)
        if id and id ~= 0 and not seen[id] then
            seen[id] = true
            table.insert(list, id)
        end
    end
    for raw in pairs(data.COOK) do Add(raw) end
    for _, id in ipairs(EXTRA) do Add(id) end
    for _, tables in pairs(data.FISHDB or {}) do
        for _, t in ipairs(tables) do
            for _, r in ipairs(t.rows) do
                local q = r[1] ~= 0 and ns.ItemQuality(r[1])
                if r[1] ~= 0 and q ~= 0 then Add(r[1]) end
            end
        end
    end
    for id in pairs(ns.CaughtTotals()) do
        if (ns.ItemQuality(id) or 1) ~= 0 then Add(id) end
    end
    table.sort(list)
    return list
end

---------------------------------------------------------------------------
-- Рекорды
---------------------------------------------------------------------------

local streak = 0
local toldRecord = {}   -- о каком рекорде уже сказали в этой сессии игры

local function Records() return db.records end

-- Новый рекорд: тост и строка в чат, но только если старый был заметным, и раз за сессию игры
local function Beat(key, old, new, minOld, text)
    if not old or old < minOld or toldRecord[key] then return end
    toldRecord[key] = true
    if ns.ShowRecordToast then ns.ShowRecordToast(text) end
end

ns.Listen("CATCH", function(caught, z, s)
    local r = Records()
    r.total = (r.total or 0) + 1
    r.firstAt = r.firstAt or time()
    r.days = r.days or {}
    r.days[date("%Y-%m-%d")] = true
    streak = streak + 1
    if streak > (r.streak or 0) then
        Beat("streak", r.streak, streak, 10, (L["Серия без срывов: %d подряд"]):format(streak))
        r.streak = streak
    end
    if s and s.catches > (r.session or 0) then
        Beat("session", r.session, s.catches, 20, (L["Лучшая сессия: %d уловов"]):format(s.catches))
        r.session = s.catches
    end
    if s and s.items and ns.ItemsValue then
        local v = ns.ItemsValue(s.items)
        if v > (r.bestValue or 0) then
            Beat("value", r.bestValue, v, 10000, L["Самая доходная сессия: "] .. ns.Money(v))
            r.bestValue = v
        end
    end
    for _, c in ipairs(caught) do
        local q = ns.ItemQuality(c.id)
        if q and q >= 3 then
            r.lastRare = c.id
            r.rares = (r.rares or 0) + 1
        end
    end
    local h = GetGameTime and GetGameTime()
    if h then
        if h < 4 then r.night = true end
        if h >= 5 and h < 7 then r.dawn = true end
    end
    ns.CheckAchievements(caught)
end)

ns.Listen("CAST_RESULT", function(result, sec)
    local r = Records()
    if result == "catch" and sec and sec > 0.5 then
        if not r.fastest or sec < r.fastest then
            if r.fastest then Beat("fastest", 1, 1, 0, (L["Самая быстрая поклёвка: %.1f с"]):format(sec)) end
            r.fastest = sec
        end
    elseif result == "escape" or result == "missed" then
        streak = 0
    end
end)

ns.Listen("ESCAPE", function() streak = 0 end)

ns.Listen("POOL_FISHED", function()
    local r = Records()
    r.pools = (r.pools or 0) + 1
    ns.CheckAchievements()
end)

ns.Listen("SESSION_SAVE", function(s)
    local r = Records()
    local sec = s and ns.SessionSeconds and ns.SessionSeconds(s) or 0
    if sec > (r.longest or 0) then r.longest = sec end
end)

local function CountKeys(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function ZonesFished()
    local n = 0
    for _, z in pairs(db.catches or {}) do if (z.catches or 0) > 0 then n = n + 1 end end
    return n
end

function ns.RecordLines()
    local r = Records()
    local totals = ns.CaughtTotals()
    local species = 0
    for _, id in ipairs(ns.GalleryList()) do if totals[id] then species = species + 1 end end
    local lines = {
        (L["Всего уловов: %d"]):format(r.total or 0),
        (L["Видов в коллекции: %d"]):format(species),
        (L["Лучшая сессия: %d уловов"]):format(r.session or 0),
        (L["Серия без срывов и пропусков: %d (сейчас %d)"]):format(r.streak or 0, streak),
        (L["Самая быстрая поклёвка: %s"]):format(r.fastest and (L["%.1f с"]):format(r.fastest) or "-"),
        L["Самая доходная сессия: "] .. (r.bestValue and ns.Money(r.bestValue) or "-"),
        L["Самая долгая сессия: "] .. (r.longest and ns.FormatDuration(r.longest) or "-"),
        (L["Редких уловов: %d, косяков выловлено: %d"]):format(r.rares or 0, r.pools or 0),
        (L["Зон: %d, дней у воды: %d"]):format(ZonesFished(), CountKeys(r.days)),
    }
    return lines
end

---------------------------------------------------------------------------
-- Достижения
---------------------------------------------------------------------------

local function MaxZoneCatches()
    local best = 0
    for _, z in pairs(db.catches or {}) do if (z.catches or 0) > best then best = z.catches end end
    return best
end

local function Species()
    local totals, n = ns.CaughtTotals(), 0
    for id in pairs(totals) do if (ns.ItemQuality(id) or 1) ~= 0 then n = n + 1 end end
    return n
end

local function AllCookFish()
    local totals = ns.CaughtTotals()
    for raw in pairs(data.COOK) do if not totals[raw] then return false end end
    return true
end
local function BestMastery()
    local best = 0
    for id, n in pairs(ns.CaughtTotals()) do
        if (ns.ItemQuality(id) or 1) ~= 0 then
            local tier = ns.Mastery(n)
            if tier > best then best = tier end
        end
    end
    return best
end
local function Skill() return ns.GetFishingSkill() or 0 end

local I = "Interface\\Icons\\"
local ACHIEVEMENTS = {
    { key = "c1",    icon = I.."Trade_Fishing",       name = L["Первая поклёвка"],   text = L["Первый улов с FishMate"],  test = function(r) return (r.total or 0) >= 1 end },
    { key = "c100",  icon = I.."INV_Misc_Fish_02",    name = L["Сотня"],            text = L["100 уловов"],            test = function(r) return (r.total or 0) >= 100 end },
    { key = "c500",  icon = I.."INV_Misc_Fish_02",    name = L["Рыбак"],            text = L["500 уловов"],            test = function(r) return (r.total or 0) >= 500 end },
    { key = "c1000", icon = I.."INV_Misc_Fish_02",    name = L["Тысяча рыб"],       text = L["1000 уловов"],           test = function(r) return (r.total or 0) >= 1000 end },
    { key = "c5000", icon = I.."INV_Misc_Fish_02",    name = L["Морской волк"],     text = L["5000 уловов"],           test = function(r) return (r.total or 0) >= 5000 end },
    { key = "c10k",  icon = I.."INV_Misc_Fish_02",    name = L["Легенда побережья"], text = L["10 000 уловов"],         test = function(r) return (r.total or 0) >= 10000 end },
    { key = "zone",  icon = I.."INV_Misc_Map_01",     name = L["Свой берег"],       text = L["100 уловов в одной зоне"], test = function() return MaxZoneCatches() >= 100 end },
    { key = "z10",   icon = I.."INV_Misc_Map_01",     name = L["Бродяга"],          text = L["Рыбачил в 10 зонах"],     test = function() return ZonesFished() >= 10 end },
    { key = "z25",   icon = I.."INV_Misc_Map_01",     name = L["Все воды Азерота"], text = L["Рыбачил в 25 зонах"],     test = function() return ZonesFished() >= 25 end },
    { key = "sp10",  icon = I.."INV_Misc_Bag_10",     name = L["Знаток"],           text = L["10 видов улова"],        test = function() return Species() >= 10 end },
    { key = "sp20",  icon = I.."INV_Misc_Bag_10",     name = L["Коллекционер"],     text = L["20 видов улова"],        test = function() return Species() >= 20 end },
    { key = "spall", icon = I.."INV_Misc_Bag_10",     name = L["Полный садок"],     text = L["Поймана каждая рыба, из которой что-то готовят"], test = function() return AllCookFish() end },
    { key = "st25",  icon = I.."Trade_Fishing",       name = L["Твёрдая рука"],     text = L["25 уловов подряд без срывов"], test = function(r) return (r.streak or 0) >= 25 end },
    { key = "st50",  icon = I.."Trade_Fishing",       name = L["Железная хватка"],  text = L["50 уловов подряд без срывов"], test = function(r) return (r.streak or 0) >= 50 end },
    { key = "st100", icon = I.."Trade_Fishing",       name = L["Ни одной мимо"],    text = L["100 уловов подряд без срывов"], test = function(r) return (r.streak or 0) >= 100 end },
    { key = "s100",  icon = I.."INV_Misc_PocketWatch_01", name = L["Марафон"],      text = L["100 уловов за сессию"],  test = function(r) return (r.session or 0) >= 100 end },
    { key = "long",  icon = I.."INV_Misc_PocketWatch_01", name = L["Не оттащишь"],  text = L["Сессия дольше 3 часов"], test = function(r) return (r.longest or 0) >= 3 * 3600 end },
    { key = "days",  icon = I.."INV_Misc_PocketWatch_01", name = L["Завсегдатай"],  text = L["Рыбачил в 10 разных дней"], test = function(r) return CountKeys(r.days) >= 10 end },
    { key = "gold",  icon = I.."INV_Misc_Coin_01",    name = L["Рыбное золото"],    text = L["Улов на 10 золотых за одну сессию"], test = function(r) return (r.bestValue or 0) >= 100000 end },
    { key = "rare1", icon = I.."INV_Misc_Gem_Pearl_04", name = L["Синяя рыбка"],    text = L["Первый редкий улов"],    test = function(r) return (r.rares or 0) >= 1 end },
    { key = "rare10", icon = I.."INV_Misc_Gem_Pearl_04", name = L["Счастливый крючок"], text = L["10 редких уловов"],  test = function(r) return (r.rares or 0) >= 10 end },
    { key = "pool25", icon = I.."INV_Misc_Fish_02",   name = L["Охотник за косяками"], text = L["Выловлено 25 косяков"], test = function(r) return (r.pools or 0) >= 25 end },
    { key = "mgold", icon = I.."INV_Misc_Coin_02",    name = L["Золотая рука"],     text = L["Мастерство \"золото\" на любой рыбе"], test = function() return BestMastery() >= 3 end },
    { key = "mleg",  icon = I.."INV_Misc_Coin_02",    name = L["Живая легенда"],    text = L["Мастерство \"легенда\" на любой рыбе"], test = function() return BestMastery() >= 6 end },
    { key = "night", icon = I.."Spell_Shadow_Twilight", name = L["Ночной клёв"],    text = L["Улов между полуночью и 4 утра по игровому времени"], test = function(r) return r.night end },
    { key = "dawn",  icon = I.."Spell_Holy_SurgeOfLight", name = L["На зорьке"],    text = L["Улов на рассвете, с 5 до 7 по игровому времени"], test = function(r) return r.dawn end },
    { key = "tasty", icon = I.."INV_Misc_Fish_02",    name = L["Турнирный улов"],   text = L["40 Speckled Tastyfish в сумке"], test = function() return ns.ItemCount(data.TASTYFISH) >= 40 end },
    { key = "rare",  icon = I.."INV_Misc_Fish_02",    name = L["Трофей турнира"],   text = L["Редкая рыба турнира"],   test = function(_, caught)
        for _, c in ipairs(caught or {}) do if DERBY_RARE[c.id] then return true end end
        return false
    end },
    { key = "sk150", icon = I.."Trade_Fishing",       name = L["Подмастерье"],      text = L["Навык 150"], test = function() return Skill() >= 150 end },
    { key = "sk225", icon = I.."Trade_Fishing",       name = L["Мастер"],           text = L["Навык 225"], test = function() return Skill() >= 225 end },
    { key = "sk300", icon = I.."Trade_Fishing",       name = L["Мастер-рыболов"],   text = L["Навык 300"], test = function() return Skill() >= 300 end },
    { key = "brag",  icon = I.."INV_Letter_15",       name = L["Есть чем похвастаться"], text = L["Поделиться достижением или рекордом в чате"], test = function(r) return r.shared end },
}
ns.ACHIEVEMENTS = ACHIEVEMENTS

-- очки на щите, как у достижений игры: чем труднее, тем больше
local POINTS = {
    c1 = 5, brag = 5, c100 = 10, sp10 = 10, st25 = 10, rare1 = 10, night = 10, dawn = 10, sk150 = 10, z10 = 10,
    c500 = 15, zone = 15, days = 15, s100 = 15, tasty = 15, sk225 = 15,
    c1000 = 20, sp20 = 20, st50 = 20, long = 20, gold = 20, rare10 = 20, pool25 = 20, mgold = 20, rare = 20,
    c5000 = 25, z25 = 25, st100 = 25, sk300 = 25,
    c10k = 50, spall = 50, mleg = 50,
}
for _, a in ipairs(ACHIEVEMENTS) do a.points = POINTS[a.key] or 10 end

-- разделы и прогресс для окна достижений: текущее значение и цель
local CATEGORY = {
    c1 = "catch", c100 = "catch", c500 = "catch", c1000 = "catch", c5000 = "catch", c10k = "catch",
    st25 = "catch", st50 = "catch", st100 = "catch",
    zone = "places", z10 = "places", z25 = "places", pool25 = "places",
    sp10 = "collection", sp20 = "collection", spall = "collection", mgold = "collection", mleg = "collection",
    rare1 = "collection", rare10 = "collection",
    s100 = "time", long = "time", days = "time", night = "time", dawn = "time",
    gold = "money", tasty = "derby", rare = "derby",
    sk150 = "skill", sk225 = "skill", sk300 = "skill", brag = "other",
}
local CATEGORY_LABEL = {
    catch = L["Улов"], places = L["Места"], collection = L["Коллекция"], time = L["Время у воды"],
    money = L["Доход"], derby = L["Турнир"], skill = L["Навык"], other = L["Прочее"],
}
local function Count(n) return function(r) return r.total or 0, n end end
local PROGRESS = {
    c1 = Count(1), c100 = Count(100), c500 = Count(500), c1000 = Count(1000), c5000 = Count(5000), c10k = Count(10000),
    st25 = function(r) return r.streak or 0, 25 end,
    st50 = function(r) return r.streak or 0, 50 end,
    st100 = function(r) return r.streak or 0, 100 end,
    zone = function() return MaxZoneCatches(), 100 end,
    z10 = function() return ZonesFished(), 10 end,
    z25 = function() return ZonesFished(), 25 end,
    pool25 = function(r) return r.pools or 0, 25 end,
    sp10 = function() return Species(), 10 end,
    sp20 = function() return Species(), 20 end,
    spall = function()
        local totals, have, all = ns.CaughtTotals(), 0, 0
        for raw in pairs(data.COOK) do all = all + 1; if totals[raw] then have = have + 1 end end
        return have, all
    end,
    mgold = function() return BestMastery(), 3 end,
    mleg = function() return BestMastery(), 6 end,
    rare1 = function(r) return r.rares or 0, 1 end,
    rare10 = function(r) return r.rares or 0, 10 end,
    s100 = function(r) return r.session or 0, 100 end,
    long = function(r) return math.floor((r.longest or 0) / 60), 180 end,
    days = function(r) return CountKeys(r.days), 10 end,
    gold = function(r) return math.floor((r.bestValue or 0) / 10000), 10 end,
    tasty = function() return ns.ItemCount(data.TASTYFISH), 40 end,
    sk150 = function() return Skill(), 150 end,
    sk225 = function() return Skill(), 225 end,
    sk300 = function() return Skill(), 300 end,
}

-- строки для окна достижений: { a, done, when, value, target, category }
function ns.AchievementRows()
    local r, rows = Records() or {}, {}
    for _, a in ipairs(ACHIEVEMENTS) do
        local when = db.achievements[a.key]
        local value, target
        local fn = PROGRESS[a.key]
        if fn then
            local ok, v, t = pcall(fn, r)
            if ok then value, target = v, t end
        end
        if not target then value, target = when and 1 or 0, 1 end
        if when then value = target end
        table.insert(rows, { a = a, done = when and true or false, when = when,
            value = math.min(value or 0, target), target = target,
            category = CATEGORY_LABEL[CATEGORY[a.key] or "other"] })
    end
    return rows
end

function ns.AchievementPoints()
    local total = 0
    for _, a in ipairs(ACHIEVEMENTS) do
        if db.achievements[a.key] then total = total + a.points end
    end
    return total
end

local function Unlock(a)
    db.achievements[a.key] = time()
    ns.Fire("ACHIEVEMENT", a)
    ns.Print((L["|cffffd100Достижение: %s|r - %s"]):format(a.name, a.text))
    if ns.ShowAchievementToast and db.achToast ~= false then
        ns.ShowAchievementToast(a)
    elseif PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST) or 8959)
    end
    if db.emoteAchievements and ns.QueueEmote then
        ns.QueueEmote((L["[FishMate] Достижение: %s (%s)"]):format(a.name, a.text))
    end
    if db.achGuild and ns.ShareAchievement then ns.ShareAchievement(a, "GUILD", true) end
end

function ns.CheckAchievements(caught)
    local r = Records()
    for _, a in ipairs(ACHIEVEMENTS) do
        if not db.achievements[a.key] then
            local ok, done = pcall(a.test, r, caught)
            if ok and done then Unlock(a) end
        end
    end
end

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------

local COLS, SIZE, GAP = 10, 30, 4

local function CreateWindow()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    win = CreateFrame("Frame", "FishMateCollection", UIParent, template)
    win:SetSize(400, 450)
    win:SetPoint("CENTER", 220, 20)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "FishMateCollection") end
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -14)
    title:SetText(L["Коллекция рыболова"])

    win.count = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.count:SetPoint("TOPLEFT", 18, -34)

    win.icons = {}
    for i = 1, 60 do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(SIZE, SIZE)
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        b:SetPoint("TOPLEFT", 20 + col * (SIZE + GAP), -52 - row * (SIZE + GAP))
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.num:SetPoint("BOTTOMRIGHT", -1, 1)
        b:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(self.qty > 0 and (L["Поймано: %d"]):format(self.qty) or L["Ещё не поймано"], 0.4, 1, 0.4)
            GameTooltip:AddLine(ns.MasteryText(self.qty), 1, 0.82, 0)
            local hour = ns.BestHourText(self.itemID)
            if hour then GameTooltip:AddLine(hour, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine(L["Alt+клик - цель на сессию: 20 штук"], 0.5, 0.5, 0.5)
            local zones = ns.TopZonesFor and ns.TopZonesFor(self.itemID, 3)
            if zones and #zones > 0 then
                GameTooltip:AddLine(L["Где ловили: "] .. table.concat(zones, ", "), 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            if not self.itemID then return end
            if IsAltKeyDown and IsAltKeyDown() and ns.AddGoal then
                ns.AddGoal("item", self.itemID, 20)
            elseif IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                ChatEdit_InsertLink(ns.ItemLink(self.itemID))
            end
        end)
        b.border = b:CreateTexture(nil, "OVERLAY")
        b.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.border:SetBlendMode("ADD")
        b.border:SetSize(SIZE * 1.8, SIZE * 1.8)
        b.border:SetPoint("CENTER")
        b.border:Hide()
        win.icons[i] = b
    end

    win.records = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.records:SetPoint("TOPLEFT", 18, -260)
    win.records:SetWidth(364)
    win.records:SetJustifyH("LEFT")
    win.records:SetJustifyV("TOP")

    win.ach = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.ach:SetPoint("BOTTOMLEFT", 18, 20)
    win.ach:SetJustifyH("LEFT")
    local all = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    all:SetSize(140, 22)
    all:SetPoint("BOTTOMRIGHT", -16, 14)
    all:SetText(L["Все достижения"])
    all:SetScript("OnClick", function() if ns.OpenAchievements then ns.OpenAchievements() end end)
    win.achButton = all

    win:SetScript("OnShow", function() ns.RefreshCollection() end)
    win:Hide()
end

function ns.RefreshCollection()
    if not win or not win:IsShown() then return end
    local list = ns.GalleryList()
    local totals = ns.CaughtTotals()
    local have = 0
    for i, b in ipairs(win.icons) do
        local id = list[i]
        if id then
            local icon = GetInstant and select(5, GetInstant(id))
            b.tex:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local qty = totals[id] or 0
            b.tex:SetDesaturated(qty == 0)
            b.tex:SetAlpha(qty == 0 and 0.45 or 1)
            b.num:SetText(qty > 0 and (qty > 999 and "999+" or tostring(qty)) or "")
            local tier, _, _, color = ns.Mastery(qty)
            if tier > 0 and color then
                b.border:SetVertexColor(color[1], color[2], color[3])
                b.border:Show()
            else
                b.border:Hide()
            end
            b.itemID, b.qty = id, qty
            if qty > 0 then have = have + 1 end
            b:Show()
        else
            b.itemID = nil
            b:Hide()
        end
    end
    win.count:SetText((L["Собрано %d из %d. Рамка - мастерство. Shift+клик - в чат."]):format(have, math.min(#list, #win.icons)))
    win.records:SetText(L["|cffffd100Рекорды|r\n"] .. table.concat(ns.RecordLines(), "\n"))

    local done = 0
    for _, a in ipairs(ACHIEVEMENTS) do if db.achievements[a.key] then done = done + 1 end end
    local text = (L["Достижения: %d из %d, очки: %d"]):format(done, #ACHIEVEMENTS, ns.AchievementPoints())
    win.ach:SetText(text)
end

function ns.ToggleCollection()
    if not win then CreateWindow() end
    if win:IsShown() then win:Hide() else win:Show() end
end

ns.OnInit(function()
    db = ns.db
    db.records = db.records or {}
    db.achievements = db.achievements or {}
end)

-- Новые достижения версии 1.10, уже выполненные раньше, отмечаем тихо, без окна на каждое
ns.OnLogin(function()
    if db.achSilentDone then return end
    db.achSilentDone = true
    local r = Records()
    for _, a in ipairs(ACHIEVEMENTS) do
        if not db.achievements[a.key] then
            local ok, done = pcall(a.test, r, nil)
            if ok and done then db.achievements[a.key] = time() end
        end
    end
end)

-- навык и турнирная рыба проверяются не только при улове
local acc = 0
ns.OnTick(function()
    acc = acc + 1
    if acc >= 15 then acc = 0; ns.CheckAchievements() end
end)
