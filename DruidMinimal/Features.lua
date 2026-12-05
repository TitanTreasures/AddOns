local _, ns = ...
local active, queued, E, HK = false, false

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}; for k, x in pairs(v) do t[k] = copy(x) end; return t
end

local reminderFlags = { "food", "sleepingBag", "campTent", "classBuffs", "awareness", "tracking", "tools", "stones", "reagents" }
local gearRules = { "carrotOn", "carrotOff", "insignia", "insigniaOff", "onyCloak", "onyCloakOff", "swimCloak", "swimCloakOff" }

-- Optional dependency is loaded, but its PLAYER_LOGIN handler has not selected a DB yet.
-- Prepare a character-specific profile without patching the reminder addon's source.
function ns.PrepareReminderProfile(force)
    local engine = ElvUI and ElvUI[1]
    local db = DruidMinimalDB
    if engine and engine.mynameRealm == "Cedric Twigory" and (force or not db or db.state ~= "restored")
        and (force or not db or (db.version or 0) < 3 or not ForeverReminderCharDB or not ForeverReminderCharDB.druidMinimalConfigured) then
        DruidMinimalDB = db or {}
        db = DruidMinimalDB
        if not db.reminderBackup then
            db.reminderBackup = { existed = type(ForeverReminderCharDB) == "table", value = copy(ForeverReminderCharDB) }
        end
        ForeverReminderCharDB = ForeverReminderCharDB or {}
        local character = ForeverReminderCharDB
        character.druidMinimalConfigured = true
        character.ownSettings = true
        character.settings = character.settings or copy(ForeverReminderDB or {})
        local settings = character.settings
        for _, key in ipairs(reminderFlags) do settings[key] = key == "food" or key == "sleepingBag" or key == "campTent" or key == "classBuffs" end
        settings.sound, settings.chat, settings.hideResting = false, false, true
        settings.point, settings.scale = { "TOP", "TOP", 0, -80 }, 1
        settings.warnSeconds = 0
        settings.rules = settings.rules or {}
        for _, key in ipairs(gearRules) do settings.rules[key] = false end
    end
    local character = ForeverReminderCharDB
    if engine and engine.mynameRealm == "Cedric Twigory" and character and character.druidMinimalConfigured
        and character.settings and not character.druidMinimalTopReminder and DruidMinimalDB and DruidMinimalDB.state ~= "restored" then
        DruidMinimalDB.reminderPointBackup = copy(character.settings.point)
        character.settings.point = { "TOP", "TOP", 0, -80 }
        character.druidMinimalTopReminder = true
        if ForeverReminderFrame then
            ForeverReminderFrame:ClearAllPoints()
            ForeverReminderFrame:SetPoint("TOP", UIParent, "TOP", 0, -80)
        end
    end
end
ns.PrepareReminderProfile(false)

local function enabled()
    return active and DruidMinimalDB and DruidMinimalDB.state ~= "restored"
end

local function hideFrame(name)
    local frame = _G[name]
    if not frame or not E.HiddenFrame or (frame.IsForbidden and frame:IsForbidden()) then return end
    local saved = DruidMinimalDB.backup.runtimeFrames
    if not saved[name] then
        local parent = frame:GetParent()
        saved[name] = { parent = parent and parent:GetName() or "UIParent", shown = frame:IsShown() }
    end
    if frame:GetParent() ~= E.HiddenFrame then frame:SetParent(E.HiddenFrame) end
    frame:Hide()
    if not frame.druidMinimalParentHook then
        frame.druidMinimalParentHook = true
        hooksecurefunc(frame, "SetParent", function(self)
            local wanted = name ~= "LeaPlusGlobalMinimapCombinedButtonFrame" or DruidMinimalDB.minimapHidden
            if wanted and enabled() and not InCombatLockdown() and self:GetParent() ~= E.HiddenFrame then
                self:SetParent(E.HiddenFrame)
            end
        end)
    end
end

local function questieTracker()
    if QuestieLoader and QuestieLoader.ImportModule then return QuestieLoader:ImportModule("QuestieTracker") end
end

local function icons(hide)
    local lib = LibStub("LibDBIcon-1.0", true)
    if not (lib and lib.GetButtonList) then return end
    local saved = DruidMinimalDB.backup.minimapIcons or {}
    for _, name in ipairs(lib:GetButtonList()) do
        local button = lib:GetMinimapButton(name)
        if button then
            if hide then
                if not saved[name] then saved[name] = { hide = button.db and button.db.hide, shown = button:IsShown() } end
                if button.db then button.db.hide = true end
                lib:Hide(name)
                if not button.druidMinimalIconHook then
                    button.druidMinimalIconHook = true
                    hooksecurefunc(button, "Show", function(self)
                        if enabled() and DruidMinimalDB.minimapHidden then self:Hide() end
                    end)
                end
            elseif saved[name] then
                if button.db then button.db.hide = saved[name].hide end
                if saved[name].shown and not saved[name].hide then lib:Show(name) else lib:Hide(name) end
            end
        end
    end
end

function ns.ConfigureGiftBuff(force)
    if not enabled() or InCombatLockdown() then return end
    local db = DruidMinimalDB
    if force or db.giftBuffRevision ~= 2 then
        db.giftBuffBackup = db.giftBuffBackup or {}
        db.giftBuffPreferenceBackup = db.giftBuffPreferenceBackup or { value = HK.cdb.preferGiftOfTheWild }
        for key, binding in pairs(HK.cdb.binds) do
            if binding.kind == "spell" and binding.name == "Mark of the Wild" then
                db.giftBuffBackup[key] = db.giftBuffBackup[key] or {
                    binding = copy(binding),
                    touched = HK.cdb.touched[key],
                }
                HK.cdb.binds[key] = { kind = "spell", name = "Gift of the Wild" }
                HK.cdb.touched[key] = true
            end
        end
        HK.cdb.preferGiftOfTheWild = true
        HK:ApplyBindings()
        HK:RefreshBuffs()
        db.giftBuffConfigured = true
        db.giftBuffRevision = 2
    end
end

function ns.ApplyRuntime()
    if not enabled() or InCombatLockdown() then return end
    local db = DruidMinimalDB
    if not db.friendlyNameplatesConfigured then
        if not db.friendlyNameplatesBackup then db.friendlyNameplatesBackup = copy(E.db.nameplates) end
        ns.ConfigureFriendlyNameplates(E)
        for _, name in ipairs({ "nameplateShowFriends", "nameplateShowOnlyNameForFriendlyPlayerUnits", "nameplateShowFriendlyNPCs" }) do
            C_CVar.SetCVar(name, ns.cvars[name])
        end
        local plates = E:GetModule("NamePlates")
        plates:SetCVars()
        plates:ConfigureAll()
        db.friendlyNameplatesConfigured = true
    end
    if not db.healthValuesConfigured then
        for _, name in ipairs({ "player", "target", "focus", "targettarget", "boss" }) do
            local unit = E.db.unitframe.units[name]
            if unit then
                local small = name == "focus" or name == "targettarget"
                unit.health.text_format = small and "[health:current:shortvalue]" or "[health:current:shortvalue] | [perhp]%"
            end
        end
        for _, layout in pairs(HK.db.layouts) do layout.healthText = "both" end
        HK.db.healthText = "both"
        HK:Layout()
        E:GetModule("UnitFrames"):Update_AllFrames()
        db.healthValuesConfigured = true
    end

    if not db.autoRepairConfigured then
        db.autoRepairBackup = { value = E.db.general.autoRepair }
        E.db.general.autoRepair = "PLAYER"
        db.autoRepairConfigured = true
    end
    ns.ConfigureGiftBuff(false)
    hideFrame("ObjectiveTrackerFrame")
    hideFrame("QuestWatchFrame")
    hideFrame("BuffIconCooldownViewer")
    hideFrame("BuffBarCooldownViewer")
    local auras = E:GetModule("Auras", true)
    if auras and auras.BuffFrame then hideFrame("BuffFrame") end
    if Questie and Questie.db then
        local backup = DruidMinimalDB.backup
        if not backup.questieCaptured then
            backup.questieCaptured, backup.questieTracker = true, Questie.db.profile.trackerEnabled
        end
        Questie.db.profile.trackerEnabled = false
        local tracker = questieTracker()
        if tracker then
            tracker:Hide()
            if not tracker.druidMinimalHook then
                tracker.druidMinimalHook = true
                hooksecurefunc(tracker, "Show", function(self) if enabled() and not InCombatLockdown() then self:Hide() end end)
            end
        end
    end
    if DruidMinimalDB.minimapHidden then
        icons(true)
        hideFrame("LeaPlusGlobalMinimapCombinedButtonFrame")
        if HK.db.minimap then HK.db.minimap.hide = true end
        if HK.UpdateMinimapButton then HK:UpdateMinimapButton() end
    end
    ns.HealKitFonts()
end

function ns.ToggleIcons()
    DruidMinimalDB.minimapHidden = not DruidMinimalDB.minimapHidden
    if DruidMinimalDB.minimapHidden then ns.ApplyRuntime()
    else
        icons(false)
        local settings = DruidMinimalDB.backup.healKit.minimap
        if HK.db.minimap then HK.db.minimap.hide = settings and settings.hide or false end
        if HK.UpdateMinimapButton then HK:UpdateMinimapButton() end
        local frame = LeaPlusGlobalMinimapCombinedButtonFrame
        local saved = DruidMinimalDB.backup.runtimeFrames.LeaPlusGlobalMinimapCombinedButtonFrame
        if frame and saved then
            frame:SetParent(_G[saved.parent] or UIParent)
            frame:SetShown(saved.shown)
        end
    end
end

local function freeBagSlots(panel)
    local free = 0
    for bag = 0, NUM_BAG_SLOTS do
        local slots, family = C_Container.GetContainerNumFreeSlots(bag)
        if slots and (not family or family == 0) then free = free + slots end
    end
    panel.text:SetFormattedText("Free: %d", free)
end

local function configureMinimapData()
    local DT = E:GetModule("DataTexts")
    DT:RegisterDatatext("Druid Free Bags", nil, { "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE" }, freeBagSlots, nil, function() ToggleAllBags() end, nil, nil, "Free bag slots")
    local db = DruidMinimalDB
    if not db.minimapDataConfigured then
        local panel = E.db.datatexts.panels.MinimapPanel
        db.backup.minimapData = copy(panel)
        panel.enable = true
        panel.numPoints = 2
        panel[1] = "Time"
        panel[2] = "Druid Free Bags"
        db.minimapDataConfigured = true
    end
    DT:LoadDataTexts()
end

function ns.StartRuntime(engine, kit)
    E, HK, active = engine, kit, true
    local backup = DruidMinimalDB.backup
    backup.runtimeFrames, backup.minimapIcons = backup.runtimeFrames or {}, backup.minimapIcons or {}
    configureMinimapData()
    local professions = ProfessionCooldownTrackerForeverDB
    if professions and professions.settings and not professions.settings.druidMinimalReadyConfigured then
        local settings = professions.settings
        DruidMinimalDB.professionReadyBackup = {
            onlyReady = settings.onlyReady,
            hideWhenNoneReady = settings.hideWhenNoneReady,
        }
        settings.onlyReady = true
        settings.hideWhenNoneReady = true
        settings.druidMinimalReadyConfigured = true
    end
    if DruidMinimalDB.minimapHidden == nil then DruidMinimalDB.minimapHidden = true end
    if not HK.druidMinimalFontHook then
        HK.druidMinimalFontHook = true
        hooksecurefunc(HK, "UpdateTimerFont", function() if enabled() then ns.HealKitFonts() end end)
    end
    ns.ApplyRuntime()
    ns.StartPotionAlerts()
end

function ns.StopRuntime(engine, kit)
    E, HK = engine, kit
    active = false
    ns.StopPotionAlerts()
    local db = DruidMinimalDB
    db.friendlyNameplatesConfigured = nil
    db.healthValuesConfigured = nil
    for key, saved in pairs(db.giftBuffBackup or {}) do
        local binding = HK.cdb.binds[key]
        if binding and binding.kind == "spell" and binding.name == "Gift of the Wild" then
            HK.cdb.binds[key] = copy(saved.binding)
            HK.cdb.touched[key] = saved.touched
        end
    end
    db.giftBuffConfigured = nil
    db.giftBuffRevision = nil
    db.giftBuffBackup = nil
    if db.giftBuffPreferenceBackup then
        HK.cdb.preferGiftOfTheWild = db.giftBuffPreferenceBackup.value
        db.giftBuffPreferenceBackup = nil
    end
    if db.autoRepairConfigured and db.autoRepairBackup then
        E.db.general.autoRepair = db.autoRepairBackup.value
        db.autoRepairConfigured = nil
    end
    if db.minimapDataConfigured and db.backup.minimapData then
        E.db.datatexts.panels.MinimapPanel = copy(db.backup.minimapData)
        db.minimapDataConfigured = nil
        E:GetModule("DataTexts"):LoadDataTexts()
    end
    icons(false)
    for name, saved in pairs(db.backup.runtimeFrames or {}) do
        local frame = _G[name]
        if frame then frame:SetParent(_G[saved.parent] or UIParent); frame:SetShown(saved.shown) end
    end
    if db.backup.questieCaptured and Questie and Questie.db then
        Questie.db.profile.trackerEnabled = db.backup.questieTracker
        local tracker = questieTracker()
        if tracker and db.backup.questieTracker then tracker:Show() end
    end
    local old = db.reminderBackup
    if old then
        if old.existed then ForeverReminderCharDB = copy(old.value)
        else
            ForeverReminderCharDB = ForeverReminderCharDB or {}
            ForeverReminderCharDB.ownSettings = true
            local s = ForeverReminderCharDB.settings or {}
            ForeverReminderCharDB.settings = s
            for _, key in ipairs(reminderFlags) do s[key] = false end
            s.rules = s.rules or {}
            for _, key in ipairs(gearRules) do s.rules[key] = false end
        end
        if ForeverReminderFrame then ForeverReminderFrame:Hide() end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
    if queued or not enabled() then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        local ok, err = pcall(ns.ApplyRuntime)
        if not ok then DruidMinimalDB.runtimeError = tostring(err) end
    end)
end)

-- Item-button cues are kept here so updating Glowing Bars does not erase them.
do
    local potionKinds = {
        [118] = "health", [858] = "health", [929] = "health", [1710] = "health", [3928] = "health", [13446] = "health",
        [2455] = "mana", [3385] = "mana", [3827] = "mana", [6149] = "mana", [13443] = "mana", [13444] = "mana",
    }
    local colors = {
        health = { 1, 0.15, 0.15, 1 },
        mana = { 0.15, 0.5, 1, 1 },
    }
    local overlays = {}
    local glow, buttons, curve
    local elapsed = 0
    local key = "DruidMinimalPotions"
    local ticker = CreateFrame("Frame")

    local function readable(value)
        local result = not issecretvalue or not issecretvalue(value)
        return result
    end

    local function resourceAlpha(kind)
        local alpha = 0
        local current, maximum
        if kind == "health" then current, maximum = UnitHealth("player"), UnitHealthMax("player")
        else current, maximum = UnitPower("player", 0), UnitPowerMax("player", 0) end
        if readable(current) and readable(maximum) then
            if maximum and maximum > 0 and current and current < maximum * 0.1 then alpha = 1 end
        elseif curve then
            -- Native curves can drive opacity without inspecting restricted combat values.
            local ok, value
            if kind == "health" then ok, value = pcall(UnitHealthPercent, "player", true, curve)
            else ok, value = pcall(UnitPowerPercent, "player", 0, false, curve) end
            if ok then alpha = value end
        end
        return alpha
    end

    local function potionOnButton(button)
        local id = nil
        local kind, action = button:GetAction()
        if kind == "action" then kind, action = GetActionInfo(action) end
        if kind == "macro" and GetMacroItem then
            local _, link = GetMacroItem(action)
            action = link
            kind = "item"
        end
        if kind == "item" and readable(action) then
            id = type(action) == "number" and action or tonumber(tostring(action):match("item:(%d+)")) or tonumber(action)
        end
        return id
    end

    local function potionReady(id)
        local ready = false
        if (C_Item.GetItemCount(id, false, false) or 0) > 0 and C_Item.IsUsableItem(id) then
            local ok, start, duration, available = pcall(C_Container.GetItemCooldown, id)
            if ok and readable(start) and readable(duration) and readable(available) then
                ready = (available == 1 or available == true) and type(start) == "number" and type(duration) == "number"
                    and (duration == 0 or start + duration <= GetTime())
            end
        end
        return ready
    end

    local function clearOverlay(entry)
        if entry.kind then glow.ProcGlow_Stop(entry.frame, key) end
        entry.kind = nil
        entry.frame:Hide()
    end

    function ns.RefreshPotionAlerts()
        local shown = {}
        if enabled() and E.mynameRealm == "Cedric Twigory" and not UnitIsDeadOrGhost("player") and not UnitOnTaxi("player") then
            local alpha = { health = resourceAlpha("health"), mana = resourceAlpha("mana") }
            for button in pairs(buttons:GetAllButtons()) do
                local id = potionOnButton(button)
                local kind = potionKinds[id]
                if kind and button:IsVisible() and potionReady(id) then
                    local opacity = alpha[kind]
                    if not readable(opacity) or (type(opacity) == "number" and opacity > 0) then
                        local entry = overlays[button]
                        if not entry then
                            local frame = CreateFrame("Frame", nil, button)
                            frame:SetAllPoints(button)
                            frame:EnableMouse(false)
                            frame:SetAlpha(0)
                            entry = { frame = frame }
                            overlays[button] = entry
                        end
                        if entry.kind ~= kind then
                            clearOverlay(entry)
                            glow.ProcGlow_Start(entry.frame, { key = key, color = colors[kind], startAnim = false, duration = 0.8 })
                            entry.kind = kind
                        end
                        entry.frame:SetAlpha(opacity)
                        entry.frame:Show()
                        shown[button] = true
                    end
                end
            end
        end
        for button, entry in pairs(overlays) do
            if not shown[button] then clearOverlay(entry) end
        end
    end

    function ns.StartPotionAlerts()
        glow = LibStub("LibCustomGlow-1.0", true)
        buttons = LibStub("LibActionButton-1.0-ElvUI", true)
        if not glow or not buttons then return end
        if not curve and C_CurveUtil and Enum and Enum.LuaCurveType then
            curve = C_CurveUtil.CreateCurve()
            curve:SetType(Enum.LuaCurveType.Linear)
            curve:AddPoint(0, 1)
            curve:AddPoint(0.099999, 1)
            curve:AddPoint(0.1, 0)
            curve:AddPoint(1, 0)
        end
        elapsed = 0
        ticker:SetScript("OnUpdate", function(_, seconds)
            elapsed = elapsed + seconds
            if elapsed < 0.2 then return end
            elapsed = 0
            ns.RefreshPotionAlerts()
        end)
        ns.RefreshPotionAlerts()
    end

    function ns.StopPotionAlerts()
        ticker:SetScript("OnUpdate", nil)
        for _, entry in pairs(overlays) do clearOverlay(entry) end
    end
end
