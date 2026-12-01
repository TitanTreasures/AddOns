-- FishMate: режим рыбалки.
-- Заброс одной клавишей / двойным правым кликом, подсечка той же клавишей,
-- состояние поплавка, громкий всплеск, настройки игры на время рыбалки,
-- смена снаряжения, поведение в бою.
--
-- Заброс идёт через защищённую кнопку Blizzard с макросом "/cast Рыбная ловля":
-- в новых клиентах рыбалка может не срабатывать через тип "spell", а макрос
-- работает. Запасной вариант - привязка клавиши прямо к заклинанию (/fm castmode).

local _, ns = ...
local L = ns.L
local data = ns.data
local D = ns.D
local db, char

ns.modeOn   = false
ns.modeAuto = false
ns.lastCast = 0
ns.bobberState = "idle"

local function Secret(v) return issecretvalue and issecretvalue(v) end

---------------------------------------------------------------------------
-- Защищённые кнопки заброса
---------------------------------------------------------------------------

local bindOwner = CreateFrame("Frame", "FishMateBindingOwner", UIParent)

-- Для клавиши: реагирует на нажатие и отпускание - шаблон Blizzard сам выбирает
-- одно из них по настройке игры "действие при нажатии клавиши".
local castButton = CreateFrame("Button", "FishMateCastButton", UIParent, "SecureActionButtonTemplate")
castButton:SetSize(1, 1)
castButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
castButton:RegisterForClicks("AnyUp", "AnyDown")

-- Для двойного клика: клавиша назначается в момент нажатия мыши,
-- поэтому срабатывать должно отпускание.
local dblButton = CreateFrame("Button", "FishMateDoubleClickButton", UIParent, "SecureActionButtonTemplate")
dblButton:SetSize(1, 1)
dblButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
dblButton:RegisterForClicks("AnyUp")
dblButton:SetAttribute("useOnKeyDown", false)

-- "/cleartarget [nocombat]" снимает любую цель вне боя: иначе клавиша
-- "взаимодействие" сработает на выбранного NPC, а не на поплавок, и цель не мешает на экране.
-- В бою цель не трогаем: там клавиша надевает оружие.
--
-- Одна клавиша делает по шагу за нажатие: надеть удочку -> наложить приманку ->
-- забросить. В бою та же клавиша надевает обычное оружие (смена оружия в бою
-- игрой разрешена), после боя аддон вернёт удочку.
ns.lureAppliedAt = -100

-- Следующий шаг подготовки: "pole", "lure" или nil (можно забрасывать)
function ns.PrepStep()
    if not db or not db.oneKeyPrep then return nil end
    if not ns.IsPoleEquipped() then
        local pole, poles = ns.PreferredPole()
        if pole and ns.ItemCount(pole) > 0 then return "pole", pole end
        if #poles > 1 then return "choose" end
        return nil
    end
    if ns.modeOn and db.autoLure ~= false and not ns.lureLeft and GetTime() - ns.lureAppliedAt > 12 and ns.BestLure
        and not (ns.LureNotNeeded and ns.LureNotNeeded()) then
        local lure = ns.BestLure()
        if lure then return "lure", lure end
    end
    return nil
end

local lastMacroText
local function CastMacroText()
    local lines = {}
    local swap = db and db.combatSwap and char
    if swap then
        for _, slot in ipairs({ 16, 17 }) do
            local id = char.normalGear[slot]
            local name = id and ns.ItemName(id)
            if name then table.insert(lines, ("/equipslot [combat] %d %s"):format(slot, name)) end
        end
    end
    local nc = swap and #lines > 0 and " [nocombat]" or ""
    local step, id = ns.PrepStep()
    ns.castStep, ns.castStepID = step, id
    local name = id and ns.ItemName(id)
    table.insert(lines, "/cleartarget [nocombat]")
    if step == "choose" then
        -- удочек несколько и не выбрана: нажатие откроет окно выбора
    elseif step == "pole" and name then
        table.insert(lines, "/equip" .. nc .. " " .. name)
    elseif step == "lure" and name then
        table.insert(lines, "/use" .. nc .. " " .. name)
        table.insert(lines, "/use" .. nc .. " 16")
    else
        ns.castStep = nil
        table.insert(lines, "/cast" .. nc .. " " .. ns.fishingName)
    end
    return table.concat(lines, "\n")
end

local function SetCastMacro()
    if InCombatLockdown() then return false end
    local text = CastMacroText()
    lastMacroText = text
    -- приманку ставим не макросом "/use приманка" + "/use 16": если игра наложила приманку
    -- сама или не ждёт выбора цели, "/use 16" пытается "использовать" удочку - отсюда
    -- ошибка "Я не могу это использовать". Штатный способ - кнопка "предмет на слот 16".
    local lureName = ns.castStep == "lure" and ns.castStepID and ns.ItemName(ns.castStepID)
    for _, b in ipairs({ castButton, dblButton }) do
        b:SetAttribute("macrotext", text)
        if lureName then
            b:SetAttribute("type", "item")
            b:SetAttribute("item", lureName)
            b:SetAttribute("target-slot", 16)
        else
            b:SetAttribute("type", "macro")
            b:SetAttribute("item", nil)
            b:SetAttribute("target-slot", nil)
        end
    end
    return true
end

---------------------------------------------------------------------------
-- Состояние
---------------------------------------------------------------------------

-- Пересобрать макрос заброса (после смены снаряжения, приманки, конца боя)
function ns.RefreshCastMacro()
    if not ns.fishingName then return end
    if InCombatLockdown() then ns.castDirty = true; return end
    if CastMacroText() ~= lastMacroText then SetCastMacro() end
end

function ns.IsFishingChannel()
    local name, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
    if not name or Secret(name) then return false end
    if spellID and not Secret(spellID) and data.FISHING_SPELLS[spellID] then return true end
    return name == ns.fishingName
end

function ns.IsPoleEquipped()
    local id = GetInventoryItemID("player", 16)
    if not id then return false end
    local classID, subClassID = ns.ItemClass(id)
    return classID == data.POLE_CLASS and subClassID == data.POLE_SUBCLASS
end

function ns.FindPole()
    local found
    ns.ForEachBagItem(function(id)
        if found then return end
        local classID, subClassID = ns.ItemClass(id)
        if classID == data.POLE_CLASS and subClassID == data.POLE_SUBCLASS then found = id end
    end)
    return found
end

function ns.HasInteractBinding()
    return _G.BINDING_NAME_INTERACTTARGET ~= nil
end

---------------------------------------------------------------------------
-- Состояние поплавка.
-- Поклёвку игра аддонам не сообщает. Зато "мягкая цель взаимодействия"
-- выбирает только ВАШ поплавок (чужие брать нельзя): по ней видно, захвачен ли
-- он, не мешает ли NPC и не улетел ли поплавок слишком далеко.
---------------------------------------------------------------------------

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or Secret(v) then return nil end
    return v
end

-- Возвращает состояние и имя объекта:
-- idle / landing / bobber / target / blocked / other / missing / unknown
function ns.ComputeBobberState()
    if not ns.IsFishingChannel() then return "idle" end
    local elapsed = GetTime() - (ns.castStartedAt or GetTime())
    if elapsed < 0.4 then return "landing" end

    -- выбранная дружественная цель перехватывает клавишу "взаимодействие"
    if UnitExists("target") and not UnitCanAttack("player", "target") then
        return "target", SafeCall(UnitName, "target")
    end

    local ok, guid = pcall(UnitGUID, "softinteract")
    if not ok or Secret(guid) then return "unknown" end
    if type(guid) == "string" then
        local name = SafeCall(UnitName, "softinteract")
        local entry = guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        if entry == data.BOBBER_ENTRY then
            if name and db.bobberName ~= name then db.bobberName = name end
            return "bobber", name
        end
        if name and db.bobberName and name == db.bobberName then return "bobber", name end
        if not guid:match("^GameObject%-") then return "blocked", name end
        return "other", name
    end
    if elapsed < 1.2 then return "landing" end
    return "missing"
end

local tooFarWarned = false

local function UpdateBobberState()
    local state, name = ns.ComputeBobberState()
    ns.bobberName = name
    if state == ns.bobberState then return end
    D("поплавок:", ns.bobberState, "->", state, name or "")
    ns.bobberState = state
    if state == "missing" and not tooFarWarned and ns.modeOn then
        tooFarWarned = true
        if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175) end
    end
    if not InCombatLockdown() then ns.ApplyBindings() end
    if ns.RefreshUI then ns.RefreshUI() end
end
ns.UpdateBobberState = UpdateBobberState

-- Пока удочка заброшена, проверяем поплавок 5 раз в секунду
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    if not ns.castStartedAt then return end
    acc = acc + elapsed
    if acc < 0.2 then return end
    acc = 0
    local ok, err = pcall(UpdateBobberState)
    if not ok then D("ошибка состояния поплавка:", err) end
end)

---------------------------------------------------------------------------
-- Назначение клавиш (только вне боя)
---------------------------------------------------------------------------

-- Когда клавиша должна подсекать, а не забрасывать заново
local HOOK_STATES = { landing = true, bobber = true, unknown = true, other = true, blocked = true, target = true }

-- Клавиатура и контроллер работают одновременно: одно действие на обе кнопки
local function BoundKeys()
    local list = {}
    if db.key then table.insert(list, db.key) end
    -- кнопка геймпада - только при включённом интерфейсе контроллера
    -- (и не пока контроллером ходят по меню FishMate)
    if db.padKey and db.padKey ~= db.key and not ns.navActive and ns.PadActive and ns.PadActive() then
        table.insert(list, db.padKey)
    end
    return list
end
ns.BoundKeys = BoundKeys

-- Как показать кнопку игроку: "F", "F / A" (для кнопок контроллера - название из игры)
local function KeyName(key)
    if key:find("PAD") and GetBindingText then
        local ok, text = pcall(GetBindingText, key)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    return key
end
ns.KeyName = KeyName

function ns.KeyText()
    local parts = {}
    for _, k in ipairs(BoundKeys()) do table.insert(parts, KeyName(k)) end
    if #parts == 0 then return nil end
    return table.concat(parts, " / ")
end

-- кнопка контроллера "выйти из рыбалки"
-- Защищённая кнопка: /stopcasting прерывает заброс, если удочка закинута
-- (обычному коду игра прерывать заклинания не даёт). Потом выключаем рыбалку.
-- Нажатие приходит дважды (вниз и вверх) - выключаем только один раз.
local exitButton = CreateFrame("Button", "FishMateExitButton", UIParent, "SecureActionButtonTemplate")
exitButton:SetSize(1, 1)
exitButton:RegisterForClicks("AnyUp", "AnyDown")
exitButton:SetAttribute("type", "macro")
exitButton:SetAttribute("macrotext", "/stopcasting")
exitButton:HookScript("PostClick", function()
    if ns.modeOn and not InCombatLockdown() then
        ns.SetMode(false)
        if ns.FlushChat then pcall(ns.FlushChat) end
    end
end)

function ns.ApplyBindings()
    if InCombatLockdown() then
        ns.bindingsDirty = true
        return
    end
    ns.bindingsDirty = false
    ns.dblPending = false
    ClearOverrideBindings(bindOwner)

    local keys = BoundKeys()
    if not ns.modeOn then return end
    if db.padExitKey and db.padExitKey ~= db.padKey and ns.PadActive and ns.PadActive() then
        SetOverrideBindingClick(bindOwner, true, db.padExitKey, "FishMateExitButton")
    end
    if #keys == 0 then return end

    local fishing = ns.IsFishingChannel()
    for _, key in ipairs(keys) do
        if ns.lockUntil and GetTime() < ns.lockUntil then
            -- сразу после заброса клавиша ничего не делает: второе нажатие не сорвёт заброс
            SetOverrideBindingClick(bindOwner, true, key, "FishMateGuardButton")
            D("клавиша", key, "= пауза после заброса")
        elseif fishing and db.softInteract and ns.HasInteractBinding() and HOOK_STATES[ns.bobberState] then
            SetOverrideBinding(bindOwner, true, key, "INTERACTTARGET")
            D("клавиша", key, "= подсечь")
        elseif db.castMode == "spell" and SetOverrideBindingSpell then
            SetOverrideBindingSpell(bindOwner, true, key, ns.fishingName)
            D("клавиша", key, "= заброс (заклинание)")
        else
            SetOverrideBindingClick(bindOwner, true, key, "FishMateCastButton")
            D("клавиша", key, fishing and "= перезаброс" or "= заброс")
        end
    end
end

castButton:SetScript("PostClick", function() D("заброс клавишей") end)

-- Кнопка-заглушка: на неё ненадолго вешается клавиша после заброса
local guardButton = CreateFrame("Button", "FishMateGuardButton", UIParent)
guardButton:SetSize(1, 1)
guardButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
guardButton:RegisterForClicks("AnyUp", "AnyDown")

-- Перед забросом: закрыть окно торговца или диалог NPC (иначе мешают)
-- и отправить эмоции из очереди: сейчас идёт нажатие, игра их пропустит
local function BeforeCast()
    if not InCombatLockdown() then
        if ns.castStep == "pole" then
            ns.RememberWeapons()
            char.pole = ns.castStepID
        end
        if ns.castStep == "choose" then ns.EquipFishing(true) end
    end
    if ns.CloseNpcWindows then pcall(ns.CloseNpcWindows) end
    if ns.FlushChat then pcall(ns.FlushChat) end
end
castButton:SetScript("PreClick", BeforeCast)
local function AfterCast()
    if InCombatLockdown() then return end
    if ns.castStep == "lure" then
        ns.lureAppliedAt = GetTime()
        if ns.CountLureUse then ns.CountLureUse() end
    end
    C_Timer.After(0.5, function() ns.RefreshCastMacro() end)
end
castButton:SetScript("PostClick", AfterCast)
dblButton:SetScript("PreClick", BeforeCast)
guardButton:SetScript("OnClick", function() if ns.FlushChat then pcall(ns.FlushChat) end end)

dblButton:SetScript("PostClick", function()
    D("заброс двойным кликом")
    AfterCast()
    if not InCombatLockdown() then ns.ApplyBindings() end
end)

-- Двойной правый клик по миру: заброс, а если удочка заброшена - подсечка
local lastRight = 0
WorldFrame:HookScript("OnMouseDown", function(_, button)
    if ns.FlushChat then pcall(ns.FlushChat) end
    if button ~= "RightButton" or not ns.modeOn or not db or not db.doubleClick then return end
    if InCombatLockdown() then return end
    local now = GetTime()
    if now - lastRight < 0.4 and now - lastRight > 0.04 then
        lastRight = 0
        if ns.IsFishingChannel() and ns.bobberState ~= "missing" then
            SetOverrideBinding(bindOwner, true, "BUTTON2", "INTERACTTARGET")
            D("подсечка двойным кликом")
        else
            SetOverrideBindingClick(bindOwner, true, "BUTTON2", "FishMateDoubleClickButton")
        end
        ns.dblPending = true
        -- вернём правую кнопку мыши после отпускания (или через 0.8 с, если отпускание не пришло)
        C_Timer.After(0.8, function()
            if ns.dblPending and not InCombatLockdown() then ns.ApplyBindings() end
        end)
    else
        lastRight = now
    end
end)

ns.On("GLOBAL_MOUSE_UP", function(button)
    if button == "RightButton" and ns.dblPending and not InCombatLockdown() then
        C_Timer.After(0.05, function()
            if ns.dblPending and not InCombatLockdown() then ns.ApplyBindings() end
        end)
    end
end)

---------------------------------------------------------------------------
-- Настройки игры на время рыбалки.
-- Запоминаем старое значение и то, что поставили сами. Возвращаем только если
-- значение не поменяли за это время вы или другой аддон.
---------------------------------------------------------------------------

local function Same(a, b)
    if a == nil or b == nil then return false end
    if tostring(a) == tostring(b) then return true end
    local x, y = tonumber(a), tonumber(b)
    return x ~= nil and y ~= nil and math.abs(x - y) < 0.000001
end

local function Own(name, value)
    local current = ns.GetCVar(name)
    if current == nil or current == "" or Same(current, value) then return end
    char.savedCVars = char.savedCVars or {}
    local prev = char.savedCVars[name]
    ns.SetCVar(name, tostring(value))
    local applied = ns.GetCVar(name)
    if Same(applied, value) then
        local old = (type(prev) == "table" and prev.old) or current
        char.savedCVars[name] = { old = old, applied = applied }
    end
end

local function Raise(name, minimum)
    local v = tonumber(ns.GetCVar(name))
    if v and v < minimum then Own(name, minimum) end
end

-- Музыка на нулевой громкости игрой останавливается и сама не продолжается,
-- пока не сменится зона. Вернули громкость - перезапускаем: выключить и
-- включить музыку, как флажком в настройках звука.
function ns.RestartMusic()
    if ns.GetCVar("Sound_EnableMusic") ~= "1" then return end
    local v = tonumber(ns.GetCVar("Sound_MusicVolume"))
    if not v or v <= 0 then return end
    ns.MarkAction("music:restart")
    ns.SetCVar("Sound_EnableMusic", "0")
    C_Timer.After(0.2, function()
        ns.MarkAction("music:restart")
        if ns.GetCVar("Sound_EnableMusic") == "0" then ns.SetCVar("Sound_EnableMusic", "1") end
    end)
    D("музыка перезапущена")
end

function ns.RestoreCVars()
    if not char or not char.savedCVars then return end
    if InCombatLockdown() then
        ns.restorePending = true
        return
    end
    ns.restorePending = false
    local musicBack = false
    for name, entry in pairs(char.savedCVars) do
        if type(entry) == "table" then
            if Same(ns.GetCVar(name), entry.applied) then
                ns.SetCVar(name, entry.old)
                if name == "Sound_MusicVolume" and (tonumber(entry.applied) or 1) <= 0 then musicBack = true end
            end
        else
            ns.SetCVar(name, entry) -- запись старого формата (версия 1.0-1.1)
        end
    end
    char.savedCVars = nil
    D("настройки игры возвращены")
    if musicBack then ns.RestartMusic() end
end

local function ApplyGameSettings()
    -- "Перемещение щелчком" (правой кнопкой по миру) мешает двойному правому клику:
    -- персонаж идёт к месту клика и сбивает заброс. На время рыбалки выключаем, потом вернём.
    if db.doubleClick and GetCVar and GetCVar("autoInteract") == "1" then
        Own("autoInteract", 0)
        if not ns.clickMoveNoted then
            ns.clickMoveNoted = true
            ns.Print(L["перемещение щелчком на время рыбалки выключено - иначе двойной правый клик ведёт персонажа к воде. После рыбалки включится обратно."])
        end
    end
    if db.loudSound then
        Own("Sound_EnableAllSound", 1)
        Own("Sound_EnableSFX", 1)
        Raise("Sound_SFXVolume", 1)
        -- музыка: выключить, сделать тише (30% от вашей громкости) или оставить как есть
        local music = db.loudMusic or "quiet"
        if music == "off" then
            Own("Sound_MusicVolume", 0)
        elseif music == "quiet" then
            local v = tonumber(ns.GetCVar("Sound_MusicVolume"))
            if v and v > 0 then Own("Sound_MusicVolume", math.floor(v * 30 + 0.5) / 100) end
        end
        if db.loudMuteAmbience ~= false then
            Own("Sound_AmbienceVolume", 0)
            Own("Sound_EnablePetSounds", 0)
        end
        if db.loudMuteDialog ~= false then Own("Sound_DialogVolume", 0) end
        Own("Sound_EnableSoundWhenGameIsInBG", 1)
    end
    if db.softInteract then
        Own("SoftTargetInteract", 3)
        Raise("SoftTargetInteractArc", 2)
        Raise("SoftTargetInteractRange", 30)
        Own("SoftTargetIconGameObject", 1) -- значок над вашим поплавком
        Own("SoftTargetIconInteract", 1)
    end
    if db.autoLoot then Own("autoLootDefault", 1) end
    if db.hideNames then
        for _, name in ipairs({ "nameplateShowEnemies", "nameplateShowFriends", "nameplateShowFriendlyNPCs",
                                "UnitNameNPC", "UnitNameNonCombatCreatureName", "UnitNameFriendlySpecialNPCName",
                                "UnitNameInteractiveNPC", "UnitNameHostleNPC", "UnitNameFriendlyPlayerName",
                                "UnitNameEnemyPlayerName" }) do
            Own(name, 0)
        end
        -- тревоге у воды нужны таблички врагов: оставляем их, а прозрачными делаем только
        -- таблички врагов (Alarm.lua). Общую прозрачность табличек не трогаем: на них же
        -- рисуется значок "мягкой цели" над поплавком - без него взаимодействие пропадало.
        if db.alarm then Own("nameplateShowEnemies", 1) end
    end
    -- в свёрнутом окне игра режет кадры, всплеск может "проглатываться"
    local bk = ns.GetCVar("useMaxFPSBk")
    local limit = tonumber(ns.GetCVar("maxFPSBk"))
    if (bk == nil or bk == "" or tonumber(bk) == 1) and limit and limit > 0 and limit < 60 then
        Own("maxFPSBk", 60)
    end
end

-- Окно настроек: включили/выключили звук, взаимодействие или автосбор во время рыбалки
function ns.ReapplyGameSettings()
    if not ns.modeOn then return end
    ns.RestoreCVars()
    ApplyGameSettings()
end

---------------------------------------------------------------------------
-- Снаряжение
---------------------------------------------------------------------------

-- В новых клиентах функция живёт в C_Item, старое имя может отсутствовать
local function EquipNow(id, slot)
    local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if not fn then D("нет функции надевания предметов"); return false end
    if GetInventoryItemID("player", slot) == id then return true end
    if ns.ItemCount(id) <= 0 then return false end
    local ok, err = pcall(fn, id, slot)
    D("надеваю", ns.ItemName(id) or id, "в слот", slot, ok and "" or tostring(err))
    return ok
end
ns.EquipNow = EquipNow

-- Надеть сразу (пока идёт нажатие игрока), потом проверить и при нужде повторить
local function EquipQueue(list)
    for _, e in ipairs(list) do
        if not (InCombatLockdown() and e.slot ~= 16 and e.slot ~= 17) then EquipNow(e.id, e.slot) end
    end
    for _, delay in ipairs({ 0.5, 1.0 }) do
        C_Timer.After(delay, function()
            for _, e in ipairs(list) do
                if GetInventoryItemID("player", e.slot) ~= e.id then EquipNow(e.id, e.slot) end
            end
        end)
    end
    C_Timer.After(1.6, function()
        for _, e in ipairs(list) do
            if GetInventoryItemID("player", e.slot) ~= e.id and ns.ItemCount(e.id) > 0 then
                ns.Print((L["не получилось надеть %s. Нажмите кнопку \"Оружие\" на панели - она надевает через игровую команду."]):format(
                    ns.ItemLink(e.id)))
                return
            end
        end
    end)
end

ns.EquipQueue = EquipQueue

-- Макрос для защищённой кнопки "Оружие": игровая команда /equipslot срабатывает всегда
function ns.WeaponMacro()
    local lines = {}
    for _, slot in ipairs({ 16, 17 }) do
        local id = char and char.normalGear[slot]
        local name = id and ns.ItemName(id)
        if name then table.insert(lines, ("/equipslot %d %s"):format(slot, name)) end
    end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

function ns.UpdateWeaponButton()
    local b = ns.weaponButton
    if not b then return end
    if InCombatLockdown() then ns.weaponDirty = true; return end
    ns.weaponDirty = false
    local text = ns.WeaponMacro()
    b:SetAttribute("type", text and "macro" or nil)
    b:SetAttribute("macrotext", text)
end

-- Все удочки в сумках и в руках: список itemID без повторов
function ns.FindPoles()
    local list, seen = {}, {}
    local function Add(id)
        if id and not seen[id] then
            local classID, subClassID = ns.ItemClass(id)
            if classID == data.POLE_CLASS and subClassID == data.POLE_SUBCLASS then
                seen[id] = true
                table.insert(list, id)
            end
        end
    end
    Add(GetInventoryItemID("player", 16))
    ns.ForEachBagItem(Add)
    return list
end

-- Бонус удочки к рыбной ловле (для выбора)
function ns.PoleBonus(id)
    if not (C_Item and C_Item.GetItemStats) then return 0 end
    local link = ns.ItemLink(id)
    if not link or not link:find("item:") then return 0 end
    local ok, stats = pcall(C_Item.GetItemStats, link)
    return (ok and type(stats) == "table" and tonumber(stats.ITEM_MOD_FISHING_SHORT)) or 0
end

-- Запомнить оружие, которое сейчас в руках (если это не удочка)
function ns.RememberWeapons()
    if ns.IsPoleEquipped() then return end
    local main = GetInventoryItemID("player", 16)
    if not main then return end
    char.normalGear[16] = main
    char.normalGear[17] = GetInventoryItemID("player", 17)
    D("запомнено оружие:", ns.ItemName(main) or main)
    ns.UpdateWeaponButton()
end

-- Надеть конкретную удочку
function ns.EquipPole(id)
    if not id then return end
    if InCombatLockdown() then ns.Print(L["в бою удочку не надеть."]); return end
    if GetInventoryItemID("player", 16) == id then return end
    ns.RememberWeapons()
    char.pole = id
    EquipQueue({ { slot = 16, id = id } })
end

-- Удочка, которую клавиша наденет без вопросов: выбранная раньше или единственная.
-- Возвращает itemID, или nil и список, если надо выбрать
function ns.PreferredPole()
    local poles = ns.FindPoles()
    if #poles == 0 then return nil, poles end
    for _, id in ipairs(poles) do
        if id == char.pole then return id, poles end
    end
    if #poles == 1 then return poles[1], poles end
    return nil, poles
end

-- Окно выбора удочки
local picker
local function ShowPolePicker(poles)
    if InCombatLockdown() then return end
    if not picker then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        picker = CreateFrame("Frame", "FishMatePolePicker", UIParent, template)
        picker:SetFrameStrata("DIALOG")
        picker:SetPoint("CENTER", 0, 120)
        picker:EnableMouse(true)
        picker:SetClampedToScreen(true)
        if picker.SetBackdrop then
            picker:SetBackdrop({
                bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 32, edgeSize = 24,
                insets = { left = 6, right = 6, top = 6, bottom = 6 },
            })
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "FishMatePolePicker") end
        local close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        local title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -14)
        title:SetText(L["Какую удочку надеть?"])
        picker.buttons = {}
    end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    table.sort(poles, function(a, b) return ns.PoleBonus(a) > ns.PoleBonus(b) end)
    for i, id in ipairs(poles) do
        local b = picker.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
            b:SetSize(260, 26)
            b:SetPoint("TOP", 0, -36 - (i - 1) * 30)
            b.icon = b:CreateTexture(nil, "OVERLAY")
            b.icon:SetSize(20, 20)
            b.icon:SetPoint("LEFT", 4, 0)
            b:SetScript("OnClick", function(self)
                picker:Hide()
                ns.EquipPole(self.itemID)
                ns.Print(L["удочка выбрана: "] .. ns.ItemLink(self.itemID) .. L[". Сменить - Shift+клик по \"Удочка\"."])
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.itemID)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            picker.buttons[i] = b
        end
        b.itemID = id
        local bonus = ns.PoleBonus(id)
        b:SetText((ns.ItemName(id) or (L["предмет "] .. id)) .. (bonus > 0 and (" (+" .. bonus .. ")") or "")
            .. (id == char.pole and " *" or ""))
        b.icon:SetTexture(GetInstant and select(5, GetInstant(id)) or nil)
        b:Show()
    end
    for i = #poles + 1, #picker.buttons do picker.buttons[i]:Hide() end
    picker:SetSize(290, 50 + #poles * 30)
    picker:Show()
end
ns.ShowPolePicker = ShowPolePicker

-- Кнопка "Удочка" и включение режима: одна удочка - надеть, несколько - спросить.
-- choose = true - всегда показать выбор
function ns.EquipFishing(choose)
    if InCombatLockdown() then return end
    local pole, poles = ns.PreferredPole()
    if #poles == 0 then
        ns.Print(L["удочка в сумках не найдена."])
        return
    end
    if choose or not pole then
        if #poles == 1 then
            ns.EquipPole(poles[1])
        else
            ShowPolePicker(poles)
        end
        return
    end
    if ns.IsPoleEquipped() and GetInventoryItemID("player", 16) == pole then return end
    ns.EquipPole(pole)
end

-- Вернуть оружие, которое было в руках до удочки
function ns.EquipNormal(silent)
    local list = {}
    for _, slot in ipairs({ 16, 17 }) do
        local id = char.normalGear[slot]
        if id then table.insert(list, { slot = slot, id = id }) end
    end
    if #list == 0 then
        if not silent then ns.Print(L["оружие ещё не запомнено: оно запомнится, когда аддон наденет удочку."]) end
        return
    end
    EquipQueue(list)
end

-- Бонус к рыбной ловле от вещей Forever (отдельная характеристика у предметов)
function ns.UpdateGearBonus()
    local total = 0
    if C_Item and C_Item.GetItemStats and GetInventoryItemLink then
        for slot = 1, 18 do
            local link = GetInventoryItemLink("player", slot)
            if link then
                local ok, stats = pcall(C_Item.GetItemStats, link)
                if ok and type(stats) == "table" then
                    total = total + (tonumber(stats.ITEM_MOD_FISHING_SHORT) or 0)
                end
            end
        end
    end
    ns.gearBonus = total
    return total
end

---------------------------------------------------------------------------
-- Режим рыбалки
---------------------------------------------------------------------------

-- opts.auto - включён автоматически при забросе; opts.keepGear - не менять снаряжение
function ns.SetMode(on, opts)
    opts = opts or {}
    if on == ns.modeOn then return end
    if on and InCombatLockdown() then
        ns.Print(L["в бою включить режим рыбалки нельзя."])
        return
    end
    ns.modeOn = on

    if on then
        ns.modeAuto = opts.auto and true or false
        ns.lastCast = GetTime()
        ApplyGameSettings()
        if not opts.auto and not ns.IsPoleEquipped() then ns.EquipFishing() end
        if db.newSessionOnStart or not ns.session then ns.StartSession() else ns.ResumeSession() end
        if ns.OnFishingStart then pcall(ns.OnFishingStart) end
        local hint = ns.KeyText() and (L["клавиша "] .. ns.KeyText()) or L["клавиша не назначена (/fm key F)"]
        ns.Print(L["режим рыбалки включён: "] .. hint ..
            (db.doubleClick and L[", двойной правый клик - заброс и подсечка."] or "."))
        if db.padExitKey and ns.PadActive and ns.PadActive() then
            ns.Print(L["выйти из рыбалки: "] .. ns.KeyName(db.padExitKey))
        end
        if ns.KeyText() and db.softInteract and not ns.HasInteractBinding() then
            ns.Print(L["в этом клиенте нет клавиши \"взаимодействие\" - подсекайте кликом по поплавку."])
        end
    else
        ns.PauseSession(opts.pauseAt)
        if ns.OnFishingEnd then pcall(ns.OnFishingEnd, ns.session) end
        ns.RestoreCVars()
        if not opts.keepGear and ns.IsPoleEquipped() then ns.EquipNormal(true) end
        ns.modeAuto = false
        ns.Print(L["режим рыбалки выключен."])
    end

    ns.ApplyBindings()
    ns.FireModeChange(on)
    if ns.RefreshUI then ns.RefreshUI() end
end

-- Вызывается только по нажатию (клавиша, кнопка, команда) - можно писать в чат
function ns.ToggleMode()
    -- с контроллера рыбалка начинается только с назначенными кнопками: иначе ни забросить, ни выйти
    if not ns.modeOn and ns.navActive and ns.PadKeysReady and not ns.PadKeysReady() then
        ns.TogglePadSetup(true)
        return
    end
    ns.SetMode(not ns.modeOn)
    if ns.FlushChat then pcall(ns.FlushChat) end
end

function ns.RefreshCastSetup()
    if SetCastMacro() then ns.castDirty = false else ns.castDirty = true end
    ns.ApplyBindings()
end

---------------------------------------------------------------------------
-- События
---------------------------------------------------------------------------

ns.OnInit(function()
    db, char = ns.db, ns.char
end)

ns.OnLogin(function()
    -- если игра закрылась посреди рыбалки - вернём настройки
    ns.RestoreCVars()
    if not SetCastMacro() then ns.castDirty = true end
    ns.UpdateGearBonus()
end)

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit ~= "player" or not ns.IsFishingChannel() then return end
    ns.lastCast = GetTime()
    ns.castStartedAt = GetTime()
    ns.bobberState = "landing"
    tooFarWarned = false
    local lock = (db.pressLockMs or 0) / 1000
    if lock > 0 then
        ns.lockUntil = GetTime() + lock
        C_Timer.After(lock + 0.03, function()
            if not InCombatLockdown() then ns.ApplyBindings() end
        end)
    end
    if not ns.modeOn and db.autoMode and not InCombatLockdown() then
        ns.SetMode(true, { auto = true })
    else
        ns.ApplyBindings()
    end
end)

ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if unit ~= "player" then return end
    if ns.castStartedAt then ns.lastChannelEnd = GetTime() end
    ns.castStartedAt = nil
    ns.bobberState = "idle"
    if not ns.modeOn then return end
    C_Timer.After(0.2, function()
        if ns.modeOn and not InCombatLockdown() then ns.ApplyBindings() end
        if ns.RefreshUI then ns.RefreshUI() end
    end)
end)

ns.On("PLAYER_SOFT_INTERACT_CHANGED", function()
    if ns.castStartedAt then pcall(UpdateBobberState) end
end)

ns.On("PLAYER_TARGET_CHANGED", function()
    if ns.castStartedAt then pcall(UpdateBobberState) end
end)

ns.On("PLAYER_EQUIPMENT_CHANGED", function()
    ns.UpdateGearBonus()
    ns.RefreshCastMacro()
end)
ns.On("BAG_UPDATE_DELAYED", function()
    ns.RefreshCastMacro()
    ns.UpdateWeaponButton()
end)
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if not InCombatLockdown() then ns.UpdateWeaponButton() end
end)

-- Шаг подготовки поменялся (кончилась приманка и т.п.) - пересобрать макрос
ns.OnTick(function()
    if not ns.modeOn or InCombatLockdown() or ns.IsFishingChannel() then return end
    if ns.PrepStep() ~= ns.castStep then ns.RefreshCastMacro() end
end)

-- Есть ли что надеть в бою вместо удочки
local function CanSwapInCombat()
    return db.combatSwap and char.normalGear[16] and ns.ItemName(char.normalGear[16]) and true or false
end

ns.On("PLAYER_REGEN_DISABLED", function()
    -- это событие приходит до блокировки интерфейса, клавиши ещё можно менять
    -- в бою кнопка заброса - снова макрос (в нём строки "надеть оружие в бою")
    for _, b in ipairs({ castButton, dblButton }) do
        if b:GetAttribute("type") ~= "macro" then b:SetAttribute("type", "macro"); lastMacroText = nil end
    end
    if not ns.modeOn then return end
    ClearOverrideBindings(bindOwner)
    ns.dblPending = false
    if not ns.IsPoleEquipped() then return end
    local swapped = false
    if db.combatSwap and char.normalGear[16] then
        -- нападение: сразу вернуть оружие (смену оружия в бою игра разрешает)
        for _, slot in ipairs({ 16, 17 }) do
            local id = char.normalGear[slot]
            if id and ns.ItemCount(id) > 0 and EquipNow(id, slot) then swapped = true end
        end
    end
    local keyText = ns.KeyText()
    if CanSwapInCombat() and keyText then
        -- запасной путь: клавиша рыбалки в бою надевает оружие (строки [combat] в макросе)
        for _, key in ipairs(BoundKeys()) do
            SetOverrideBindingClick(bindOwner, true, key, "FishMateCastButton")
        end
    end
    if swapped then
        ns.Alert(L["Бой! Оружие в руках."] .. (keyText and (L[" Если нет - нажмите "] .. keyText .. ".") or ""))
    elseif CanSwapInCombat() and keyText then
        ns.Alert(L["Бой! Нажмите "] .. keyText .. L[" - наденется оружие."])
    else
        ns.Alert(L["Бой! Нажмите \"Оружие\" на панели FishMate."])
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    if ns.restorePending and not ns.modeOn then ns.RestoreCVars() end
    if ns.castDirty and SetCastMacro() then ns.castDirty = false end
    if ns.weaponDirty then ns.UpdateWeaponButton() end
    if ns.modeOn or ns.bindingsDirty then ns.ApplyBindings() end
    -- после боя снова удочка
    if ns.modeOn and db.combatSwap and not ns.IsPoleEquipped() then
        C_Timer.After(0.5, function()
            if ns.modeOn and not InCombatLockdown() and not ns.IsPoleEquipped() then
                ns.EquipFishing()
                ns.Print(L["бой окончен - удочка снова в руках."])
            end
        end)
    end
end)

ns.On("PLAYER_LOGOUT", function()
    ns.RestoreCVars()
end)

-- Авто-режим выключается после простоя
ns.OnTick(function()
    if not ns.modeOn or not ns.modeAuto then return end
    if ns.IsFishingChannel() then
        ns.lastCast = GetTime()
        return
    end
    if GetTime() - ns.lastCast > (db.idleMinutes or 5) * 60 and not InCombatLockdown() then
        -- время простоя в сессию не входит: останавливаем на последнем забросе
        ns.SetMode(false, { keepGear = true, pauseAt = ns.lastCast })
    end
end)
