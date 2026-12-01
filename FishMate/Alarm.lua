-- FishMate: тревога у воды и автоскриншоты.
-- Тревога: пока включён режим рыбалки, следим за табличками врагов рядом:
--   враждебный игрок, который может на вас напасть, или моб, взявший вас в цель.
-- Таблички врагов на время рыбалки остаются включены, но прозрачны (см. Mode.lua).
local _, ns = ...
local L = ns.L
local db

local seen = {}       -- GUID -> время последней тревоги
local REPEAT = 60     -- одного и того же не чаще раза в минуту

local function Safe(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

local function Alert(text)
    if ns.ExitZen then ns.ExitZen() end
    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
    if FlashClientIcon then pcall(FlashClientIcon) end
    if ns.PadVibrate then ns.PadVibrate(1, 0.6) end
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
    end
    ns.Print("|cffff4040" .. text .. "|r")
end

local function Check(unit)
    if not db or not db.alarm or not ns.modeOn then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not Safe(UnitExists, unit) or Safe(UnitIsDeadOrGhost, unit) then return end
    if not Safe(UnitCanAttack, unit, "player") then return end

    local isPlayer = Safe(UnitIsPlayer, unit)
    local text
    if isPlayer then
        if not db.alarmPlayers then return end
        local name = Safe(UnitName, unit)
        text = name and (L["Рядом враг: %s!"]):format(name) or L["Рядом враждебный игрок!"]
    else
        if not db.alarmMobs then return end
        local targetsMe = Safe(UnitIsUnit, unit .. "target", "player")
        if not targetsMe then return end
        local name = Safe(UnitName, unit)
        text = name and (L["%s идёт на вас!"]):format(name) or L["Моб идёт на вас!"]
    end

    local guid = Safe(UnitGUID, unit) or text
    local now = GetTime()
    if seen[guid] and now - seen[guid] < REPEAT then return end
    seen[guid] = now
    Alert(text)
end
ns.AlarmCheck = Check

-- Табличка врага на время рыбалки прозрачна (если включено "Прятать имена и таблички")
local faded = {}
local function FadePlate(unit)
    if not (db and ns.modeOn and db.hideNames and db.alarm) then return end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    if not Safe(UnitCanAttack, "player", unit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
    if pcall(plate.SetAlpha, plate, 0) then faded[plate] = true end
end
local function UnfadeAll()
    for plate in pairs(faded) do pcall(plate.SetAlpha, plate, 1) end
    wipe(faded)
end
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if ok and plate and faded[plate] then pcall(plate.SetAlpha, plate, 1); faded[plate] = nil end
end)
ns.OnModeChange(function(on) if not on then UnfadeAll() end end)
ns.On("PLAYER_REGEN_DISABLED", function() UnfadeAll() end)

ns.On("NAME_PLATE_UNIT_ADDED", function(unit) FadePlate(unit); Check(unit) end)
ns.On("UNIT_TARGET", function(unit)
    if type(unit) == "string" and unit:find("^nameplate") then Check(unit) end
end)

-- на случай, если события табличек не пришли: раз в секунду
ns.OnTick(function()
    if not db or not db.alarm or not ns.modeOn then return end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
            for _, p in ipairs(plates) do
                local unit = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
                if unit then Check(unit) end
            end
        end
    end
end)

-- /fm alarmtest: проверить звук и вибрацию тревоги без врагов рядом
function ns.AlarmTest()
    Alert(L["проверка тревоги"])
    local api = C_GamePad and C_GamePad.SetVibration and true or false
    local pad = ns.PadActive and ns.PadActive() or false
    ns.Print((L["вибрация: API %s, интерфейс контроллера %s, флажок %s."]):format(
        api and L["есть"] or L["нет"], pad and L["вкл"] or L["выкл"], db.padVibrate and L["вкл"] or L["выкл"]))
end

function ns.AlarmCommand(arg)
    if arg == "test" then ns.AlarmTest() return end
    db.alarm = not db.alarm
    ns.Print(L["тревога у воды: "] .. (db.alarm and L["вкл"] or L["выкл"]))
    if ns.ReapplyGameSettings then ns.ReapplyGameSettings() end
end

---------------------------------------------------------------------------
-- Автоскриншоты
---------------------------------------------------------------------------

local lastShot = 0
local function Shot(itemID)
    if not Screenshot then return end
    local now = GetTime()
    if now - lastShot < 3 then return end
    lastShot = now
    -- плашка FishMate с рыбой - на пару секунд, как раз на снимок
    if itemID and ns.ShowShotBadge then ns.ShowShotBadge(itemID) end
    -- секунда, чтобы на экране успели появиться улов и сообщение
    C_Timer.After(1, function() pcall(Screenshot) end)
end
ns.TakeScreenshot = Shot

local function TotalCaught(id)
    local n = 0
    for _, z in pairs(db.catches or {}) do n = n + ((z.items and z.items[id]) or 0) end
    return n
end

ns.Listen("CATCH", function(caught)
    if not db.shotRare then return end
    for _, c in ipairs(caught or {}) do
        local q = ns.ItemQuality(c.id) or 1
        local first = TotalCaught(c.id) <= (c.qty or 1)
        if q >= 3 or (first and q >= 1) then Shot(c.id); return end
    end
end)

ns.Listen("ACHIEVEMENT", function()
    if db.shotAchievement then Shot() end
end)

ns.OnInit(function() db = ns.db end)
