local _, ns = ...
local E = ElvUI and ElvUI[1]
if not E or E.mynameRealm ~= "Cedric Twigory" then return end

local profileName = "Druid Minimal - Bags"
local profileJSON = [[{"addon":"Baganator","version":3,"kind":"profile","bag_view_type":"category","bank_view_type":"category","junk_plugin":"scrap","current_skin":"elvui","seen_welcome":1,"icon_equipment_set_border":true}]]
local managedAddons = { "Syndicator", "Baganator", "Scrap", "Scrap_Config", "Scrap_Merchant", "KeepOrSell" }
local policy = {
    setSource = true, scrap = true, profession = true, upcomingReagents = true,
    protectAllProfessionRecipes = true, protectUnscannedProfessions = true,
    reviewNonGrey = true, reviewUnknownMaterials = true, groupReview = true,
    factor = 1.1, minProfit = 0, maxAge = 1, greyVendor = true,
    gear = false, plainGear = true, recipeJunk = false, disenchant = false,
    questie = true, openable = true, keepClick = true, tooltip = true,
    groupQuest = true, groupOpen = true, groupProfession = true, groupAH = true,
    groupDisenchant = false, groupAlt = false, groupUnstacked = true,
    share = false, accountMode = false, destroy = false, hints = false,
    lootCoins = false, rewardCoin = false, bagValue = true, setupHidden = true,
}
local scrapPolicy = { sell = true, safe = true, destroy = false, learn = false, repair = false }
local charPolicy = { equip = false, unusable = false, consumable = false }

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}; for k, x in pairs(v) do out[k] = copy(x) end; return out
end

local function remember(target, keys)
    local out = {}
    for key in pairs(keys) do out[key] = { value = copy(target[key]) } end
    return out
end

local function write(target, values)
    for key, value in pairs(values) do target[key] = value end
end

local function restoreValues(target, saved)
    for key, entry in pairs(saved or {}) do target[key] = copy(entry.value) end
end

local function say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff70d5a4Druid Bags:|r " .. message)
end

local function protectedIntegration()
    return C_AddOns and C_AddOns.GetAddOnMetadata("KeepOrSell", "X-DruidMinimal-Protection") == "2"
end

local function prepare()
    DruidMinimalDB = DruidMinimalDB or {}
    local db = DruidMinimalDB
    if db.inventoryState == "restored" then return end
    KeepOrSellDB, Scrap_Sets, Scrap_CharSets = KeepOrSellDB or {}, Scrap_Sets or {}, Scrap_CharSets or {}
    if not db.inventoryBackup then
        db.inventoryBackup = {
            bagProfile = BAGANATOR_CURRENT_PROFILE or "DEFAULT",
            kos = remember(KeepOrSellDB, policy), scrap = remember(Scrap_Sets, scrapPolicy),
            scrapCharacter = remember(Scrap_CharSets, charPolicy),
            auctionSource = SYNDICATOR_CONFIG and SYNDICATOR_CONFIG.auction_value_source,
        }
    end
    for key in pairs(policy) do
        if not db.inventoryBackup.kos[key] then db.inventoryBackup.kos[key] = { value = copy(KeepOrSellDB[key]) } end
    end
    if (db.inventoryRevision or 0) < 2 then
        write(KeepOrSellDB, policy)
        write(Scrap_Sets, scrapPolicy)
        write(Scrap_CharSets, charPolicy)
    end
    -- An updater replacing the local protection patch must not silently enable sales.
    if not protectedIntegration() then
        if not db.inventorySafetyPaused then db.inventoryWantedSell = Scrap_Sets.sell end
        db.inventorySafetyPaused = true
        Scrap_Sets.sell = false
        if Scrap and Scrap.sets then Scrap.sets.sell = false end
    end
end
prepare()

function ns.ConfigureInventory(force)
    local db = DruidMinimalDB
    if db.inventoryState == "restored" and not force then return end
    if InCombatLockdown() then ns.inventoryPending = true; return end
    assert(E.Initialized, "ElvUI is not ready yet.")
    assert(Baganator and Baganator.API and Baganator.API.ImportString and Scrap, "Restart WoW to load the installed bag addons.")
    assert(protectedIntegration(), "Automatic selling is paused: the profession-protection patch is missing. Restore the patched KeepOrSell files before enabling selling.")
    assert(DruidMinimalInventoryAPI, "Restart WoW to load the vendor-review integration.")
    local b = db.inventoryBackup
    if b.elvBags == nil then
        b.elvBags, b.elvProfile = E.private.bags.enable, E.data:GetCurrentProfile()
        b.vendorGrays = E.db.bags.vendorGrays.enable
    end
    if force or (db.inventoryRevision or 0) < 2 then
        write(KeepOrSellDB, policy)
        write(Scrap_Sets, scrapPolicy)
        write(Scrap_CharSets, charPolicy)
        if not db.inventoryBagProfile or BAGANATOR_CURRENT_PROFILE ~= db.inventoryBagProfile then
            Baganator.API.ImportString(profileJSON, profileName)
            db.inventoryBagProfile = BAGANATOR_CURRENT_PROFILE
        end
        E.private.bags.enable = false
        E.db.bags.vendorGrays.enable = false
        if SYNDICATOR_CONFIG then SYNDICATOR_CONFIG.auction_value_source = "auctionator-latest" end
        if Scrap.OnSettings then Scrap:OnSettings() end
        db.inventoryState, db.inventoryRevision = "applied", 2
        say("Category bags configured. Grey junk sells automatically; other vendor candidates need review. /druidbags review. Open each crafting profession once, then refresh Auctionator prices.")
    end
    if ns.StartVendorReview then ns.StartVendorReview() end
    if db.inventorySafetyPaused then
        Scrap_Sets.sell = db.inventoryWantedSell and true or false
        if Scrap.sets then Scrap.sets.sell = Scrap_Sets.sell end
        db.inventorySafetyPaused, db.inventoryWantedSell = nil, nil
    end
    ns.inventoryPending = nil
end

function ns.RestoreInventory(silent)
    local db = DruidMinimalDB
    local b = db and db.inventoryBackup
    if not b then return end
    assert(not InCombatLockdown(), "Wait until combat ends.")
    if ns.StopVendorReview then ns.StopVendorReview() end
    restoreValues(KeepOrSellDB, b.kos)
    restoreValues(Scrap_Sets, b.scrap)
    restoreValues(Scrap_CharSets, b.scrapCharacter)
    if Scrap and Scrap.sets then
        Scrap.sets = copy(Scrap.sets) -- stop live selling while preserving restored saved preferences
        Scrap.sets.sell = false
    end
    if b.elvBags ~= nil then
        E.private.bags.enable = b.elvBags
        local profile = E.data.profiles[b.elvProfile]
        if profile and profile.bags and profile.bags.vendorGrays then profile.bags.vendorGrays.enable = b.vendorGrays end
    end
    if SYNDICATOR_CONFIG then SYNDICATOR_CONFIG.auction_value_source = b.auctionSource end
    BAGANATOR_CURRENT_PROFILE = b.bagProfile
    db.inventoryState, ns.inventoryPending = "restored", nil
    for _, name in ipairs(managedAddons) do C_AddOns.DisableAddOn(name, E.myguid) end
    if not silent then say("Previous bags restored; added bag addons disabled for this character. /reload to finish.") end
end

local function run(fn)
    local ok, err = pcall(fn)
    DruidMinimalDB.inventoryError = not ok and tostring(err) or nil
    if not ok then
        if Scrap and Scrap.sets then Scrap.sets.sell = false end
        say(tostring(err))
    end
end

SLASH_DRUIDBAGS1 = "/druidbags"
SlashCmdList.DRUIDBAGS = function(message)
    if message == "review" then run(ns.OpenVendorReview)
    elseif message == "restore" then run(function() ns.RestoreInventory(false) end)
    elseif message == "apply" then
        for _, name in ipairs(managedAddons) do C_AddOns.EnableAddOn(name, E.myguid) end
        DruidMinimalDB.inventoryState, DruidMinimalDB.inventoryRevision = nil, nil
        run(function() ns.ConfigureInventory(true) end)
    else
        say("/druidbags review | apply | restore. /kos: rules; Alt+right-click an item to keep it. Review defaults to stacks of 5 or fewer.")
    end
end

local events = CreateFrame("Frame")
local function initialize()
    if not E.Initialized then C_Timer.After(1, initialize); return end
    run(function() ns.ConfigureInventory(false) end)
end
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then C_Timer.After(2.5, initialize)
    elseif ns.inventoryPending then run(function() ns.ConfigureInventory(false) end) end
end)
