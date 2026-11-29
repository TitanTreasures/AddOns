-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMApp = select(2, ...).LibTSMApp
local L = LibTSMApp.Locale.GetTable()
local Crafting = LibTSMApp:Init("Crafting")
local Gathering = LibTSMApp:Include("Crafting.Gathering")
local Restock = LibTSMApp:Include("Crafting.Restock")
local CustomPrice = LibTSMApp:Include("Price.CustomPrice")
local AddonSettings = LibTSMApp:Include("Service.AddonSettings")
local SlashCommands = LibTSMApp:Include("Service.SlashCommands")
local CraftingOperation = LibTSMApp:From("LibTSMSystem"):Include("CraftingOperation")
local Table = LibTSMApp:From("LibTSMUtil"):Include("Lua.Table")
local MatString = LibTSMApp:From("LibTSMTypes"):Include("Crafting.MatString")
local CustomString = LibTSMApp:From("LibTSMTypes"):Include("CustomString")
local Group = LibTSMApp:From("LibTSMTypes"):Include("Group")
local GroupOperation = LibTSMApp:From("LibTSMTypes"):Include("GroupOperation")
local Addon = LibTSMApp:From("LibTSMWoW"):Include("API.Addon")
local Item = LibTSMApp:From("LibTSMWoW"):Include("API.Item")
local CraftingService = LibTSMApp:From("LibTSMService"):Include("Crafting")
local ItemInfo = LibTSMApp:From("LibTSMService"):Include("Item.ItemInfo")
local Profession = LibTSMApp:From("LibTSMService"):Include("Profession")
local ChatMessage = LibTSMApp:From("LibTSMService"):Include("UI.ChatMessage")
local private = {
	settings = nil,
	handledMatStringTemp = {},
}
local BAD_CRAFTING_PRICE_SOURCES = {
	crafting = true,
}



-- ============================================================================
-- Module Loading
-- ============================================================================

AddonSettings.RegisterOnLoad(Crafting, function(db)
	private.settings = db:NewView("CraftingSettings")
		:AddKey("sync", "internalData", "playerProfessions")
		:AddKey("factionrealm", "internalData", "crafts")
		:AddKey("factionrealm", "internalData", "craftingQueue")
		:AddKey("factionrealm", "internalData", "mats")
		:AddKey("factionrealm", "internalData", "isCraftFavorite")
		:AddKey("factionrealm", "userData", "craftingCooldownIgnore")
		:AddKey("global", "coreOptions", "destroyValueSource")
		:AddKey("global", "craftingOptions", "defaultCraftPriceMethod")
		:AddKey("global", "craftingOptions", "defaultMatCostMethod")
		:AddKey("global", "craftingOptions", "mixedQualityThreshold")
		:Commit()
		:RegisterCallback("destroyValueSource", function() CustomString.InvalidateCache("Destroy") end)

	-- Initialize the player professions code
	Profession.LoadPlayerProfessions(private.settings --[[@as PlayerProfessionsSettings]])

	-- Initialize the crafting service
	local function GetCraftPriceMethod(itemString)
		return CraftingOperation.GetCraftPriceMethod(itemString) or private.settings.defaultCraftPriceMethod
	end
	CraftingService.Load(private.settings.crafts, private.settings.mats, private.settings.isCraftFavorite, private.settings.craftingQueue, private.settings.craftingCooldownIgnore, private.settings.mixedQualityThreshold)
	CraftingService.Configure(GetCraftPriceMethod)
	CraftingService.SetDefaultMatPriceMethod(private.settings.defaultMatCostMethod)
	private.settings:RegisterCallback("defaultMatCostMethod", function()
		CraftingService.SetDefaultMatPriceMethod(private.settings.defaultMatCostMethod)
	end)

	-- Register custom string sources
	local function GetDestroyValue(itemString)
		return CraftingService.GetConversionsValue(itemString, private.settings.destroyValueSource)
	end
	CustomString.RegisterSource("Crafting", "Destroy", L["Destroy Value"], GetDestroyValue, CustomString.SOURCE_TYPE.NORMAL)
	CustomString.RegisterSource("Crafting", "Crafting", L["Crafting Cost"], CraftingService.GetLowestCostByItem, CustomString.SOURCE_TYPE.VOLATILE)
	CustomString.RegisterSource("Crafting", "MatPrice", L["Crafting Material Cost"], CraftingService.GetMatCost, CustomString.SOURCE_TYPE.VOLATILE)

	-- Make sure the default craft price method is valid
	local isValid, err = CustomPrice.Validate(private.settings.defaultCraftPriceMethod, BAD_CRAFTING_PRICE_SOURCES)
	if not isValid then
		ChatMessage.PrintfUser(L["Your default craft value method was invalid so it has been returned to the default. Details: %s"], err)
		private.settings.defaultCraftPriceMethod = private.settings:GetDefaultReadOnly("defaultCraftPriceMethod")
	end

	-- Register debug command
	SlashCommands.RegisterDebug("clearcraftdb", private.ClearCraftDB)
	SlashCommands.RegisterDebug("clearcraftqueue", private.ClearCraftQueue)
end)



-- ============================================================================
-- Module Functions
-- ============================================================================

---Restocks the specified groups.
---@param groups GroupPathValue[] The groups to restock
function Crafting.RestockGroups(groups)
	Restock.RestockGroups(groups)
end

---Sets the callback which is called when the gathering context changes.
---@param callback fun() The callback function
function Crafting.SetGatheringContextChangedCallback(callback)
	Gathering.SetContextChangedCallback(callback)
end

---Creates a gathering query.
---@return DatabaseQuery
function Crafting.CreateGatheringQuery()
	return Gathering.CreateQuery()
end

---Sets the crafter to gather for.
---@param crafter string The name of the crafter
function Crafting.SetGatheringCrafter(crafter)
	Gathering.SetCrafter(crafter)
end

---Sets the professions to gather for.
---@param professions string[] The profession names
function Crafting.SetGatheringProfessions(professions)
	Gathering.SetProfessions(professions)
end

---Updates the gathering data after the sources have changed.
function Crafting.HandleGatheringSourcesChanged()
	Gathering.HandleSourcesChanged()
end

---Gets the available crafters to gather for.
---@return string[]
function Crafting.GetGatheringCrafterList()
	return Gathering.GetCrafterList()
end

---Gets the available professions to gather for.
---@return string[]|table<string,true>
function Crafting.GetGatheringProfessionList()
	return Gathering.GetProfessionList()
end

---Gets the current crafter.
---@return string?
function Crafting.GetGatheringCrafter()
	return Gathering.GetCrafter()
end

---Gets the current set of professions being gathered for.
---@return table<string,true>
function Crafting.GetGatheringProfessions()
	return Gathering.GetProfessions()
end

---Extracts a sources string from a DB row into tables.
---@param sourcesStr string The string value from the DB
---@param info table<string,number> The result table populated with quantities by source
---@param alts table<string,true> The result table populated with alts being used
function Crafting.GatheringSourcesStrToTable(sourcesStr, info, alts)
	return Gathering.SourcesStrToTable(sourcesStr, info, alts)
end

---Creates the groups for the current profession and adds its items and materials which aren't already in a group to them.
---@return string? profName
---@return number numItems
---@return number numMats
function Crafting.CreateProfessionGroups()
	local profName = Profession.GetCurrentProfession()
	if not profName then
		return nil, 0, 0
	end
	local itemsGroupPath = Group.JoinPath(profName, L["Items"])
	local matsGroupPath = Group.JoinPath(profName, L["Materials"])
	for _ in GroupOperation.WithDBRebuildPaused() do
		if not Group.Exists(profName) then
			GroupOperation.CreateGroup(profName)
		end
		if not Group.Exists(itemsGroupPath) then
			GroupOperation.CreateGroup(itemsGroupPath)
		end
		if not Group.Exists(matsGroupPath) then
			GroupOperation.CreateGroup(matsGroupPath)
		end
	end

	local numItems, numMats = 0, 0
	assert(not next(private.handledMatStringTemp))
	local query = Profession.CreateScannerQuery()
		:AutoRelease()
	for _, craftString in query:Iterator("craftString") do
		local itemString = Profession.GetItemStringByCraftString(craftString)
		if itemString and not Group.IsItemInGroup(itemString) and not ItemInfo.IsSoulbound(itemString) then
			Group.SetItemGroup(itemString, itemsGroupPath)
			numItems = numItems + 1
		end
		for _, matString in Profession.MatIterator(craftString) do
			if not private.handledMatStringTemp[matString] then
				private.handledMatStringTemp[matString] = true
				local matType = MatString.GetType(matString)
				if matType == MatString.TYPE.NORMAL or matType == MatString.TYPE.QUALITY then
					for matItemString in MatString.ItemIterator(matString) do
						local classId = ItemInfo.GetClassId(matItemString)
						assert(classId)
						if not Group.IsItemInGroup(matItemString) and not ItemInfo.IsSoulbound(matItemString) and not Item.VariationImpactsQualityByClass(classId) then
							Group.SetItemGroup(matItemString, matsGroupPath)
							numMats = numMats + 1
						end
					end
				end
			end
		end
	end
	Table.WipeAndDeallocate(private.handledMatStringTemp)
	return profName, numItems, numMats
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.ClearCraftDB()
	private.settings.crafts = {}
	Addon.ReloadUI()
end

function private.ClearCraftQueue()
	CraftingService.ClearQueue()
	ChatMessage.PrintUser(L["Crafting queue cleared."])
end
