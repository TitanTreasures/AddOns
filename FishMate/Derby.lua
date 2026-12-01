-- FishMate: рыболовный турнир в Тернистой долине.
-- Каждое воскресенье 14:00-16:00 по серверному времени, цель - 40 Speckled Tastyfish.

local _, ns = ...
local L = ns.L
local data = ns.data
local db

local START, FINISH = 14 * 60, 16 * 60

-- День недели (1 = воскресенье), часы и минуты по серверу
local function RealmTime()
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, t = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and t and t.weekday then return t.weekday, t.hour, t.minute end
    end
    local d = date("*t")
    return d.wday, d.hour, d.min
end

-- Возвращает: идёт ли турнир, минут до конца (если идёт) или до начала
function ns.DerbyStatus()
    local weekday, hour, minute = RealmTime()
    local now = hour * 60 + minute
    if weekday == 1 and now >= START and now < FINISH then
        return true, FINISH - now
    end
    local daysUntil = (8 - weekday) % 7
    local minutes = daysUntil * 1440 + START - now
    if minutes <= 0 then minutes = minutes + 7 * 1440 end
    return false, minutes
end

function ns.DerbyText()
    local active, minutes = ns.DerbyStatus()
    if active then
        local text = (L["|cff33ff33Турнир идёт!|r Осталось %s, Tastyfish: %d/%d"])
            :format(ns.FormatDuration(minutes * 60), ns.ItemCount(data.TASTYFISH), data.TASTYFISH_GOAL)
        local board = ns.DerbyBoardText and ns.DerbyBoardText(3)
        if board then text = text .. "\n" .. board end
        return text
    end
    return L["До турнира в Тернистой долине: "] .. ns.FormatDuration(minutes * 60)
end

ns.OnInit(function() db = ns.db end)

local alerted = {}
ns.OnTick(function()
    if not db.derbyAlert then return end
    local active, minutes = ns.DerbyStatus()
    local today = date("%Y-%m-%d")
    if active and alerted.start ~= today then
        alerted.start = today
        ns.Alert(L["Рыболовный турнир в Тернистой долине начался!"])
    elseif not active and minutes <= 10 and alerted.soon ~= today then
        alerted.soon = today
        ns.Alert((L["Турнир в Тернистой долине начнётся через %d мин."]):format(minutes))
    end
end)

-- Поймали 40-ю рыбу - напомним сдать
local goalReached = false
ns.On("BAG_UPDATE_DELAYED", function()
    local active = ns.DerbyStatus()
    if not active then goalReached = false; return end
    local count = ns.ItemCount(data.TASTYFISH)
    if count >= data.TASTYFISH_GOAL and not goalReached then
        goalReached = true
        ns.Alert(L["40 Speckled Tastyfish собраны - бегом сдавать!"])
    end
end)
