-- FishMate: окно достижения (как в игре со времён Короля-лича), рекорды,
-- плашка на скриншоте редкого улова и одна-единственная просьба об оценке.
-- Всё отключается в настройках, вкладка "Достижения".
local _, ns = ...
local L = ns.L
local db

---------------------------------------------------------------------------
-- Окно достижения и рекорда - та же механика, что в HarvestMate.
-- Появляется снизу по центру, вспыхивает, по нему пробегает блик, через
-- несколько секунд гаснет. Под окном - кнопки "В гильдию" и "В группу".
-- Щелчок по окну открывает коллекцию. Несколько окон - по очереди.
---------------------------------------------------------------------------

local HOLD = 6       -- секунд на экране
local FADE_IN, FADE_OUT = 0.25, 1.2
-- Фанфары окна достижений, затем запасные звуки. Канал Master - слышно,
-- даже если звуковые эффекты приглушены.
local SOUND_FILE = 569143  -- sound/interface/achievmentsound1.ogg
local SOUND_KITS = { 12891, 8960 }

local function PlayFanfare()
    if PlaySoundFile then
        local ok, played = pcall(PlaySoundFile, SOUND_FILE, "Master")
        if ok and played then return end
    end
    if PlaySound then
        for _, kit in ipairs(SOUND_KITS) do
            local ok, played = pcall(PlaySound, kit, "Master")
            if ok and played then return end
        end
    end
end

local WIDTH = 340
local TEXT_LEFT = 70
local TEXT_WIDTH = WIDTH - TEXT_LEFT - 66
local TEXT_CENTER = TEXT_LEFT + TEXT_WIDTH / 2

local toast
local queue = {}
local showing

-- Канал группы: подземелье поиска, рейд или обычная группа.
local function GroupChannel()
    local instance = LE_PARTY_CATEGORY_INSTANCE
    if instance and IsInGroup and IsInGroup(instance) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    return (IsInGroup and IsInGroup()) and "PARTY" or nil
end

-- where: "GUILD" или "PARTY". quiet - автоматическая отправка, без отчёта игроку
-- и без засчитывания "Есть чем похвастаться". Возвращает true, если сообщение ушло.
function ns.ShareText(text, where, quiet)
    local channel
    if where == "GUILD" then
        channel = (IsInGuild and IsInGuild()) and "GUILD" or nil
    else
        channel = GroupChannel()
    end
    if not channel then
        if not quiet then ns.Print(L["некому рассказать: вы не в гильдии или не в группе."]) end
        return false
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if send then pcall(send, text, channel) end
    if not quiet and db.records then
        db.records.shared = true
        if ns.CheckAchievements then ns.CheckAchievements() end
    end
    return true
end

local function Next()
    showing = nil
    if toast then toast:Hide() end
    local info = table.remove(queue, 1)
    if info then ns.PlayToast(info, true) end
end

local function Animation(group, kind, order)
    local animation = group:CreateAnimation(kind)
    animation:SetOrder(order)
    return animation
end

local function Build()
    toast = CreateFrame("Button", "FishMateAchievementToast", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    toast:SetSize(WIDTH, 88)
    toast:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190)
    toast:SetFrameStrata("DIALOG")
    toast:Hide()

    local background = toast:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Alert-Background")
    background:SetTexCoord(0, 0.605, 0, 0.703)
    background:SetAllPoints()

    toast.glow = toast:CreateTexture(nil, "OVERLAY")
    toast.glow:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Alert-Glow")
    toast.glow:SetTexCoord(0, 0.78125, 0, 0.66796875)
    toast.glow:SetBlendMode("ADD")
    toast.glow:SetSize(400, 171)
    toast.glow:SetPoint("CENTER")
    toast.glow:SetAlpha(0)
    toast.glow:Hide()

    toast.shine = toast:CreateTexture(nil, "OVERLAY")
    toast.shine:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Alert-Glow")
    toast.shine:SetTexCoord(0.78125, 0.912109375, 0, 0.28125)
    toast.shine:SetBlendMode("ADD")
    toast.shine:SetSize(67, 72)
    toast.shine:SetPoint("BOTTOMLEFT", toast, "BOTTOMLEFT", 0, 8)
    toast.shine:SetAlpha(0)
    toast.shine:Hide()

    -- раскладка как у окна достижений игры: значок слева в рамке, текст в "окошке"
    toast.icon = toast:CreateTexture(nil, "ARTWORK")
    toast.icon:SetSize(48, 48)
    toast.icon:SetPoint("CENTER", toast, "TOPLEFT", 36, -44)
    toast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local ring = toast:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\AchievementFrame\\UI-Achievement-IconFrame")
    ring:SetTexCoord(0, 0.5625, 0, 0.5625)
    ring:SetSize(72, 72)
    ring:SetPoint("CENTER", toast.icon, "CENTER", -1, -1)

    -- две строки по центру: "Достижение FishMate" и название; описание - в подсказке
    local function TextLine(font, y)
        local text = toast:CreateFontString(nil, "OVERLAY", font)
        text:SetWidth(TEXT_WIDTH)
        text:SetJustifyH("CENTER")
        if text.SetWordWrap then text:SetWordWrap(false) end
        text:SetPoint("CENTER", toast, "TOPLEFT", TEXT_CENTER, y)
        return text
    end
    toast.header = TextLine("GameFontNormalSmall", -40)
    toast.name = TextLine("GameFontHighlight", -56)

    toast.shield = toast:CreateTexture(nil, "ARTWORK")
    toast.shield:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Shields")
    toast.shield:SetTexCoord(0, 0.5, 0, 0.45)
    toast.shield:SetSize(52, 48)
    toast.shield:SetPoint("CENTER", toast, "TOPRIGHT", -36, -44)

    toast.points = toast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toast.points:SetPoint("CENTER", toast.shield, "CENTER", 0, 2)

    -- кнопки под окном
    local function ShareButton(text, where, anchor, x)
        local button = CreateFrame("Button", nil, toast, "UIPanelButtonTemplate")
        button:SetSize(110, 20)
        button:SetPoint(anchor, toast, "BOTTOM", x, 12)
        button:SetText(text)
        button:SetScript("OnClick", function()
            if showing and showing.share then showing.share(where) end
        end)
        return button
    end
    toast.guildBtn = ShareButton(L["В гильдию"], "GUILD", "TOPRIGHT", -3)
    toast.groupBtn = ShareButton(L["В группу"], "PARTY", "TOPLEFT", 3)

    toast:SetScript("OnClick", function()
        local record = showing and showing.record
        Next()
        if record then
            if ns.ToggleCollection then ns.ToggleCollection() end
        elseif ns.OpenAchievements then
            ns.OpenAchievements()
        end
    end)

    -- анимация; если клиент её не умеет, окно просто исчезнет по таймеру
    toast.life, toast.flash, toast.sweep = false, false, false
    local group = toast.CreateAnimationGroup and toast:CreateAnimationGroup()
    if group and group.CreateAnimation then
        local appear = Animation(group, "Alpha", 1)
        appear:SetFromAlpha(0)
        appear:SetToAlpha(1)
        appear:SetDuration(FADE_IN)
        local vanish = Animation(group, "Alpha", 2)
        vanish:SetFromAlpha(1)
        vanish:SetToAlpha(0)
        vanish:SetStartDelay(HOLD)
        vanish:SetDuration(FADE_OUT)
        group:SetScript("OnFinished", Next)
        toast.life = group

        -- вспышка и блик - один раз; по окончании текстуру прячем целиком,
        -- иначе блик со сброшенным смещением вернулся бы в начало
        local function Settle(animation, texture)
            if animation.SetLooping then animation:SetLooping("NONE") end
            if animation.SetToFinalAlpha then animation:SetToFinalAlpha(true) end
            local function Done()
                texture:SetAlpha(0)
                texture:Hide()
            end
            animation:SetScript("OnFinished", Done)
            animation:SetScript("OnStop", Done)
        end

        local flash = toast.glow:CreateAnimationGroup()
        local flashIn = Animation(flash, "Alpha", 1)
        flashIn:SetFromAlpha(0)
        flashIn:SetToAlpha(1)
        flashIn:SetDuration(0.2)
        local flashOut = Animation(flash, "Alpha", 2)
        flashOut:SetFromAlpha(1)
        flashOut:SetToAlpha(0)
        flashOut:SetDuration(0.5)
        Settle(flash, toast.glow)
        toast.flash = flash

        local sweep = toast.shine:CreateAnimationGroup()
        local sweepIn = Animation(sweep, "Alpha", 1)
        sweepIn:SetFromAlpha(0)
        sweepIn:SetToAlpha(1)
        sweepIn:SetDuration(0.2)
        local sweepMove = Animation(sweep, "Translation", 2)
        sweepMove:SetOffset(WIDTH - 70, 0)
        sweepMove:SetDuration(0.85)
        local sweepOut = Animation(sweep, "Alpha", 2)
        sweepOut:SetFromAlpha(1)
        sweepOut:SetToAlpha(0)
        sweepOut:SetStartDelay(0.35)
        sweepOut:SetDuration(0.5)
        Settle(sweep, toast.shine)
        toast.sweep = sweep
    end

    -- при наведении: описание в подсказке, и окно не гаснет
    toast:SetScript("OnEnter", function(self)
        if toast.life then
            toast.life:Stop()
            self:SetAlpha(1)
        end
        if showing and GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(showing.name, 1, 0.82, 0)
            if showing.text and showing.text ~= "" then
                GameTooltip:AddLine(showing.text, 1, 1, 1, true)
            end
            GameTooltip:AddLine(showing.record and L["Щелчок - открыть коллекцию и рекорды."] or L["Щелчок - открыть все достижения."], 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end
    end)
    toast:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
        if showing and toast.life then toast.life:Play() end
    end)
end

-- ставит текст и уменьшает шрифт, пока строка не поместится по ширине
local function Fit(text, value, size, smallest)
    local file, _, flags = text:GetFont()
    text:SetText(value)
    if not file then return end
    local measure = text.GetUnboundedStringWidth or text.GetStringWidth
    for current = size, smallest, -1 do
        text:SetFont(file, current, flags)
        local width = measure(text)
        if type(width) ~= "number" or width <= TEXT_WIDTH then break end
    end
end

-- item: name, text, icon, record, points, share(where)
function ns.PlayToast(item, fromQueue)
    if showing and not fromQueue then
        queue[#queue + 1] = item
        return
    end
    if not toast then Build() end
    showing = item
    local share = db.achShare ~= false and item.share
    toast.guildBtn:SetShown(share and true or false)
    toast.groupBtn:SetShown(share and true or false)
    Fit(toast.header, item.record and L["Новый рекорд FishMate"] or L["Достижение FishMate"], 10, 8)
    Fit(toast.name, item.name or "", 12, 9)
    toast.icon:SetTexture(item.icon or "Interface\\Icons\\Trade_Fishing")
    if item.points then
        toast.points:SetText(item.points)
        toast.points:Show()
        toast.shield:Show()
    else
        toast.points:Hide()
        toast.shield:Hide()
    end
    toast:SetAlpha(1)
    toast:Show()
    if db.achSound ~= false then PlayFanfare() end
    if toast.life then
        toast.life:Stop()
        toast.life:Play()
        toast.flash:Stop()
        toast.sweep:Stop()
        toast.glow:Show()
        toast.shine:Show()
        toast.flash:Play()
        toast.sweep:Play()
    else
        C_Timer.After(HOLD, function()
            if showing == item then Next() end
        end)
    end
end

function ns.ToastShowing() return showing end

local function AchMessage(a)
    return (L["[FishMate] Достижение \"%s\": %s"]):format(a.name, a.text or "")
end

function ns.ShareAchievement(a, where, quiet)
    return ns.ShareText(AchMessage(a), where, quiet)
end

function ns.ShowAchievementToast(a, test)
    ns.PlayToast({ name = a.name, text = a.text, icon = a.icon, points = a.points,
        share = function(where)
            if test then
                -- проба: сообщение только вам в чат
                ns.Print("|cffaaaaaa" .. (where == "GUILD" and L["В гильдию"] or L["В группу"]) .. ":|r " .. AchMessage(a))
            else
                ns.ShareAchievement(a, where)
            end
        end })
end

function ns.ShowRecordToast(text, test)
    if db.recordToast == false then return end
    if not test then ns.Print(L["|cffffd100Новый рекорд:|r "] .. text) end
    if db.achToast == false then return end
    local msg = (L["[FishMate] Новый рекорд: %s"]):format(text)
    ns.PlayToast({ record = true, name = text, text = "", icon = "Interface\\Icons\\INV_Misc_Coin_02",
        share = function(where)
            if test then
                ns.Print("|cffaaaaaa" .. (where == "GUILD" and L["В гильдию"] or L["В группу"]) .. ":|r " .. msg)
            else
                ns.ShareText(msg, where)
            end
        end })
end

---------------------------------------------------------------------------
-- Плашка на скриншоте редкого улова: секунда - и её уже нет
---------------------------------------------------------------------------

local badge
function ns.ShowShotBadge(itemID)
    if db.shotBadge == false then return end
    if not badge then
        badge = CreateFrame("Frame", "FishMateShotBadge", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        badge:SetSize(240, 36)
        badge:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 120)
        badge:SetFrameStrata("TOOLTIP")
        if badge.SetBackdrop then
            badge:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                                edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            badge:SetBackdropColor(0, 0, 0, 0.7)
            badge:SetBackdropBorderColor(1, 0.82, 0, 0.8)
        end
        badge.icon = badge:CreateTexture(nil, "ARTWORK")
        badge.icon:SetSize(26, 26)
        badge.icon:SetPoint("LEFT", 6, 0)
        badge.title = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge.title:SetPoint("TOPLEFT", badge.icon, "TOPRIGHT", 6, 0)
        badge.title:SetText("|cff33ccffFishMate|r")
        badge.item = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        badge.item:SetPoint("BOTTOMLEFT", badge.icon, "BOTTOMRIGHT", 6, 0)
        badge.item:SetPoint("RIGHT", -8, 0)
        badge.item:SetJustifyH("LEFT")
        badge:Hide()
    end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local icon = itemID and GetInstant and select(5, GetInstant(itemID))
    badge.icon:SetTexture(icon or "Interface\\Icons\\Trade_Fishing")
    local link = itemID and ns.ItemLink(itemID) or ""
    local zone = GetZoneText and GetZoneText() or ""
    badge.item:SetText(link .. (zone ~= "" and ("  |cff999999" .. zone .. "|r") or ""))
    badge:Show()
    C_Timer.After(2.2, function() badge:Hide() end)
end

---------------------------------------------------------------------------
-- Одна просьба об оценке. Только раз за всё время, после 100 уловов или навыка 300.
---------------------------------------------------------------------------

ns.CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/fishmate-one-key-fishing"

local askWin
local function ShowAsk(title, body)
    if not askWin then
        askWin = ns.MakeWindow("FishMateRateAsk", 380, 210, "FishMate")
        askWin.head = askWin:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        askWin.head:SetPoint("TOP", 0, -36)
        askWin.body:ClearAllPoints()
        askWin.body:SetPoint("TOPLEFT", 20, -62)
        askWin.body:SetWidth(340)
        askWin.edit = CreateFrame("EditBox", nil, askWin, "InputBoxTemplate")
        askWin.edit:SetSize(330, 20)
        askWin.edit:SetPoint("BOTTOMLEFT", 26, 46)
        askWin.edit:SetAutoFocus(false)
        askWin.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        askWin.edit:SetScript("OnTextChanged", function(self) self:SetText(ns.CURSEFORGE_URL) end)
        local ok = CreateFrame("Button", nil, askWin, "UIPanelButtonTemplate")
        ok:SetSize(150, 22)
        ok:SetPoint("BOTTOMLEFT", 20, 14)
        ok:SetText(L["Скопировать ссылку"])
        ok:SetScript("OnClick", function()
            askWin.edit:SetText(ns.CURSEFORGE_URL)
            askWin.edit:SetFocus()
            askWin.edit:HighlightText()
            ns.Print(L["ссылка выделена - Ctrl+C, и её можно вставить в браузер."])
        end)
        local no = CreateFrame("Button", nil, askWin, "UIPanelButtonTemplate")
        no:SetSize(150, 22)
        no:SetPoint("BOTTOMRIGHT", -20, 14)
        no:SetText(L["Не сейчас"])
        no:SetScript("OnClick", function() askWin:Hide() end)
    end
    askWin.head:SetText(title)
    askWin.body:SetText(body)
    askWin.edit:SetText(ns.CURSEFORGE_URL)
    askWin:Show()
end

local ShowAskByReason

function ns.MaybeAskRating(reason)
    if not db or db.rateAsked or db.rateAsk == false then return end
    if InCombatLockdown() or ns.modeOn then
        -- не посреди рыбалки и не в бою: спросим, когда закончите
        db.ratePending = reason
        return
    end
    db.rateAsked = true
    db.ratePending = nil
    ShowAskByReason(reason)
end

ShowAskByReason = function(reason)
    if reason == "skill" then
        ShowAsk(L["Триста. Потолок."],
            L["Навык рыбной ловли на максимуме - дальше только трофеи и рекорды. Если FishMate помог дойти сюда, загляните на его страницу на CurseForge и нажмите \"нравится\": так аддон найдут другие рыбаки. А если что-то мешало - напишите там же, поправим.\n\nЭто окно больше не появится."])
    else
        ShowAsk(L["Сотня в садке!"],
            L["Сто рыб - это уже не случайный улов, а привычка. Если FishMate пригодился, загляните на его страницу на CurseForge и нажмите \"нравится\": так аддон найдут другие рыбаки. А если что-то мешало - напишите там же, поправим.\n\nЭто окно больше не появится."])
    end
end

-- Повод - любое новое достижение, когда за плечами уже сотня рыб или навык 300.
-- Так просьбу увидят и те, кто перевалил за сотню до этой версии.
ns.Listen("ACHIEVEMENT", function(a)
    if a.key == "sk300" then ns.MaybeAskRating("skill"); return end
    local r = db and db.records
    if r and (r.total or 0) >= 100 then ns.MaybeAskRating("catches") end
end)
ns.OnModeChange(function(on)
    if not on and db and db.ratePending then
        C_Timer.After(2, function() ns.MaybeAskRating(db.ratePending) end)
    end
end)

-- /fm achtest [record|rate]: посмотреть окна, ничего не засчитывая
function ns.ToastTest(what)
    if what == "record" then
        ns.ShowRecordToast(L["Самая долгая сессия: "] .. "2:15", true)
    elseif what == "rate" or what == "rate300" then
        ShowAskByReason(what == "rate300" and "skill" or "catches")
    else
        local list = ns.ACHIEVEMENTS or {}
        local a = list[math.random(math.max(#list, 1))] or { name = "FishMate", text = "" }
        ns.ShowAchievementToast(a, true)
    end
end

ns.OnInit(function() db = ns.db end)
