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
        settings.point, settings.scale = { "BOTTOM", "BOTTOM", 0, 285 }, 1
        settings.warnSeconds = 0
        settings.rules = settings.rules or {}
        for _, key in ipairs(gearRules) do settings.rules[key] = false end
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

function ns.ApplyRuntime()
    if not enabled() or InCombatLockdown() then return end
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

function ns.StartRuntime(engine, kit)
    E, HK, active = engine, kit, true
    local backup = DruidMinimalDB.backup
    backup.runtimeFrames, backup.minimapIcons = backup.runtimeFrames or {}, backup.minimapIcons or {}
    if DruidMinimalDB.minimapHidden == nil then DruidMinimalDB.minimapHidden = true end
    if not HK.druidMinimalFontHook then
        HK.druidMinimalFontHook = true
        hooksecurefunc(HK, "UpdateTimerFont", function() if enabled() then ns.HealKitFonts() end end)
    end
    ns.ApplyRuntime()
end

function ns.StopRuntime(engine, kit)
    E, HK = engine, kit
    active = false
    local db = DruidMinimalDB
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
