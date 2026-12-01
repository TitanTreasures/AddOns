-- FishMate: приманки.
-- Таймер приманки на удочке, предупреждение перед концом,
-- защищённая кнопка "наложить лучшую приманку из сумки".

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db

ns.lureLeft = nil

-- Лучшая приманка, которую навык уже позволяет наложить
function ns.BestLure()
    local bestID, bestBonus
    local rank = ns.GetFishingSkill and ns.GetFishingSkill()
    for id, bonus in pairs(data.LURES) do
        local need = data.LURE_MIN_SKILL and data.LURE_MIN_SKILL[id] or 1
        local usable = not rank or rank >= need
        if usable and ns.ItemCount(id) > 0 and (not bestBonus or bonus > bestBonus) then
            bestID, bestBonus = id, bonus
        end
    end
    return bestID, bestBonus
end

---------------------------------------------------------------------------
-- Приманка не нужна: шанс улова в зоне уже 100% без неё (настройка lureSkip100).
-- По формуле Classic выше "база зоны + 95" приманка ничего не добавляет.
-- Данные зон - Classic и на зону целиком, поэтому есть страховка: рыба сорвалась
-- без приманки - до конца игры в этой зоне приманка ставится снова.
-- В зонах без данных (новые зоны Forever) приманка ставится как раньше.
---------------------------------------------------------------------------
local lureNeededHere = {}  -- [mapID] = true: здесь без приманки рыба сорвалась
local toldSkip = {}        -- [mapID] = true: о пропуске приманки уже сказали
local modNoLure            -- бонус профессии, замеченный без приманки на удочке

-- Навык с бонусами, но без приманки. Пока приманка на удочке, её бонус входит в навык,
-- а какая именно стоит, игра не говорит: берём бонус, замеченный до неё, а если
-- его нет - вычитаем самую сильную приманку (ошибёмся только в сторону "нужна").
local function SkillWithoutLure()
    local effective, rank, _, mod = ns.EffectiveSkill()
    if not effective then return nil end
    if not ns.lureLeft then return effective end
    if modNoLure then return rank + modNoLure + (ns.gearBonus or 0) end
    return effective - 100
end

function ns.LureNotNeeded()
    if not db or not db.lureSkip100 then return false end
    local mapID = ns.CurrentMap()
    if not mapID or lureNeededHere[mapID] then return false end
    local _, noEscape = ns.ZoneRequirement(mapID)
    if not noEscape then return false end
    local skill = SkillWithoutLure()
    return skill ~= nil and skill >= noEscape
end

-- Автоприманка выключена (галка на панели, в настройках или /fm lure):
-- клавиша не ставит приманку, напоминания о приманке молчат.
local function AutoLureOff() return db and db.autoLure == false end

-- Напоминать о приманке незачем: автоприманка выключена или приманка здесь не нужна
local function LureQuiet() return AutoLureOff() or ns.LureNotNeeded() end

function ns.SetAutoLure(on)
    db.autoLure = on and true or false
    ns.Print(L["автоприманка"] .. ": " .. (db.autoLure and L["вкл"] or L["выкл"]))
    if InCombatLockdown() then ns.Print(L["в бою клавишу не обновить - изменение заработает после боя."]) end
    ns.RefreshCastMacro() -- в бою отложится до конца боя
    if ns.RefreshUI then ns.RefreshUI() end
    if ns.RefreshSettingsControls then ns.RefreshSettingsControls() end
end

-- Кнопку создаёт UI.lua (ns.lureButton); здесь только её настройка вне боя
function ns.UpdateLureButton()
    local btn = ns.lureButton
    if not btn then return end
    if InCombatLockdown() then
        ns.lureDirty = true
        return
    end
    ns.lureDirty = false

    local id, bonus = ns.BestLure()
    if id then
        local ref = ns.ItemName(id) or ("item:" .. id)
        -- штатный способ "предмет на слот": без "/use 16", который пытается использовать удочку
        btn:SetAttribute("type", "item")
        btn:SetAttribute("item", ref)
        btn:SetAttribute("target-slot", 16)
        btn:SetAttribute("macrotext", nil)
        btn:SetText((L["Приманка +%d (%d)"]):format(bonus, ns.ItemCount(id)))
        D("кнопка приманки:", ref)
    else
        btn:SetAttribute("type", nil)
        btn:SetAttribute("item", nil)
        btn:SetAttribute("macrotext", nil)
        btn:SetText(L["Нет приманок"])
    end
end

ns.OnInit(function() db = ns.db end)
ns.OnLogin(function() ns.UpdateLureButton() end)

ns.On("BAG_UPDATE_DELAYED", function() ns.UpdateLureButton() end)
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if ns.lureButton and not InCombatLockdown() then ns.UpdateLureButton() end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if ns.lureDirty then ns.UpdateLureButton() end
end)

-- Таймер
local warned, wasActive = false, false
ns.OnTick(function()
    local ok, hasEnchant, expirationMs = pcall(GetWeaponEnchantInfo)
    if not ok or (issecretvalue and (issecretvalue(hasEnchant) or issecretvalue(expirationMs))) then
        return -- игра сейчас прячет данные (например, в бою) - оставим прежний таймер
    end
    if hasEnchant and ns.IsPoleEquipped() then
        ns.lureLeft = (expirationMs or 0) / 1000
        if ns.lureLeft > (db.lureWarn or 30) then
            warned = false
        elseif not warned and ns.modeOn and not LureQuiet() then
            warned = true
            ns.Alert((L["Приманка заканчивается: %d с"]):format(math.floor(ns.lureLeft)), db.lureSound == false)
        end
        wasActive = true
    else
        ns.lureLeft = nil
        if wasActive and ns.modeOn and ns.IsPoleEquipped() and not LureQuiet() then
            ns.Alert(L["Приманка закончилась!"], db.lureSound == false)
        end
        wasActive, warned = false, false
        -- удочка в руках, приманки нет: запоминаем бонус профессии без неё
        if ns.IsPoleEquipped() then
            local _, _, _, mod = ns.EffectiveSkill()
            modNoLure = mod
        end
        -- один раз на зону говорим, почему клавиша не ставит приманку
        if ns.modeOn and db.oneKeyPrep and not AutoLureOff() and ns.IsPoleEquipped() and ns.LureNotNeeded() and ns.BestLure() then
            local mapID = ns.CurrentMap()
            if mapID and not toldSkip[mapID] then
                toldSkip[mapID] = true
                ns.Print(L["здесь шанс улова 100% и без приманки - приманку не трачу. Отключить: настройки, \"Приманка\"."])
            end
        end
    end
end)

-- Вещи сменились при действующей приманке: замеченный бонус мог устареть
ns.On("PLAYER_EQUIPMENT_CHANGED", function()
    if ns.lureLeft then modNoLure = nil end
end)

-- Страховка: приманку пропустили, а рыба сорвалась - данные зоны не подошли
ns.Listen("ESCAPE", function()
    if ns.lureLeft or not ns.LureNotNeeded() then return end
    local mapID = ns.CurrentMap()
    if not mapID then return end
    lureNeededHere[mapID] = true
    if db.oneKeyPrep and not AutoLureOff() then ns.Print(L["рыба сорвалась без приманки - в этой зоне снова ставлю приманку."]) end
    if ns.RefreshCastMacro then ns.RefreshCastMacro() end
    if ns.modeOn then ns.LureNotice() end
end)

---------------------------------------------------------------------------
-- Сообщения о приманках: неподходящая по навыку и "приманок нет".
-- Каждое - не чаще раза за сессию игры (и снова, только если что-то поменялось).
---------------------------------------------------------------------------
local toldLocked = {}   -- ID приманки -> навык, при котором уже сказали
local toldNone = false
local toldReady = {}

function ns.LureNotice()
    if not db or not db.oneKeyPrep then return end
    if LureQuiet() then return end -- приманка здесь не нужна: и напоминать не о чем
    local rank = ns.GetFishingSkill and ns.GetFishingSkill()
    if not rank then return end
    local have, usable = false, false
    for id in pairs(data.LURES) do
        if ns.ItemCount(id) > 0 then
            have = true
            local need = data.LURE_MIN_SKILL[id] or 1
            if rank >= need then
                usable = true
                -- приманка стала доступна по навыку: сказать один раз
                if toldLocked[id] and not toldReady[id] then
                    toldReady[id] = true
                    ns.Print((L["теперь можно ставить приманку %s - навык %d."]):format(ns.ItemName(id) or ("#" .. id), need))
                end
            elseif not toldLocked[id] then
                toldLocked[id] = rank
                ns.Print((L["приманка %s требует навык рыбной ловли %d (у вас %d) - пока не ставлю её."])
                    :format(ns.ItemName(id) or ("#" .. id), need, rank))
            end
        end
    end
    -- "нет подходящих" / "нет вообще" - один раз на каждое состояние; появилась годная - сброс
    local state = nil
    if not usable then state = have and "locked" or "empty" end
    if not state then toldNone = false
    elseif toldNone ~= state then
        toldNone = state
        local starter = ns.ItemName(6529) or "Shiny Bauble"
        ns.Print((have and L["подходящих по навыку приманок нет - рыбачу без приманки. %s (+25) подходит с любого навыка, продаётся у торговцев рыболовными товарами."]
            or L["приманок нет - рыбачу без приманки. %s (+25) продаётся у торговцев рыболовными товарами."]):format(starter))
    end
end

ns.OnModeChange(function(on) if on then ns.LureNotice() end end)
ns.Listen("SKILL_UP", function()
    ns.UpdateLureButton()
    if ns.RefreshCastMacro then ns.RefreshCastMacro() end
    if ns.modeOn then ns.LureNotice() end
end)
