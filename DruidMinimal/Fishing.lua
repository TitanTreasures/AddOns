local _, ns = ...
local E = ElvUI and ElvUI[1]
if not E or E.mynameRealm ~= "Cedric Twigory" then return end

local options = {
    autoLoot = true, enhanceSounds = true, enhanceSoundsScale = 0.6,
    doubleClickEnabled = false, hideNamePlates = false,
}

local function say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff70d5a4Druid Fishing:|r " .. message)
end

local function configure(force)
    if FishMate_TogglePanel then
        if force then say("FishMate is installed. Use its fishing panel for your pole, lures and skill; /fm opens its options.") end
        return
    end
    DruidMinimalDB = DruidMinimalDB or {}
    local db = DruidMinimalDB
    if not force and (db.fishingState == "restored" or db.fishingRevision == 1) then return end
    if InCombatLockdown() or UnitChannelInfo("player") then ns.fishingPending = true; return end
    assert(BetterFishingDB and BetterFishing_Run, "Restart WoW to load Better Fishing.")
    if not db.fishingBackup then
        local saved = { mouse5 = GetBindingAction("BUTTON5"), options = {} }
        for key in pairs(options) do saved.options[key] = { value = BetterFishingDB[key] } end
        db.fishingBackup = saved
    end
    assert(SetBinding("BUTTON5", "BETTERFISHINGKEY"), "Could not bind Mouse 5.")
    assert(GetBindingAction("BUTTON5") == "BETTERFISHINGKEY", "Mouse 5 binding did not apply.")
    SaveBindings(2)
    for key, value in pairs(options) do BetterFishingDB[key] = value end
    db.fishingRevision, db.fishingState, ns.fishingPending = 1, "applied", nil
    say("Mouse 5 casts and reels in. Equip your fishing pole, face the water, then click when you hear the splash. /bf: sound settings; /druidfish restore: undo.")
end

function ns.RestoreFishing(silent)
    local db = DruidMinimalDB
    local saved = db and db.fishingBackup
    if not saved then return end
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(not UnitChannelInfo("player"), "Stop channeling before restoring fishing settings.")
    assert(SetBinding("BUTTON5", saved.mouse5 ~= "" and saved.mouse5 or nil), "Could not restore Mouse 5.")
    SaveBindings(2)
    if BetterFishingDB then
        for key, entry in pairs(saved.options) do BetterFishingDB[key] = entry.value end
    end
    db.fishingState, ns.fishingPending = "restored", nil
    if not silent then say("Previous Mouse 5 and fishing options restored. /reload to refresh the settings panel.") end
end

local function run(fn)
    local ok, err = pcall(fn)
    DruidMinimalDB = DruidMinimalDB or {}
    DruidMinimalDB.fishingError = not ok and tostring(err) or nil
    if not ok then say(tostring(err)) end
end

SLASH_DRUIDFISH1 = "/druidfish"
SlashCmdList.DRUIDFISH = function(message)
    if message == "restore" then run(function() ns.RestoreFishing(false) end)
    elseif message == "apply" then run(function() configure(true) end)
    elseif FishMate_TogglePanel then say("FishMate: use the fishing panel for pole, lures and skill. /fm: options. /druidfish restore: undo the old Better Fishing binding.")
    else say("Mouse 5: cast, click at the splash to reel in, click again to recast. /bf: options; /druidfish apply | restore.") end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or ns.fishingPending then
        C_Timer.After(0, function() run(function() configure(false) end) end)
    end
end)
