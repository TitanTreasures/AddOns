-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMSystem = select(2, ...).LibTSMSystem
local SniperOperation = LibTSMSystem:Init("SniperOperation")
local Util = LibTSMSystem:Include("Operation.Util")
local CustomString = LibTSMSystem:From("LibTSMTypes"):Include("CustomString")
local Operation = LibTSMSystem:From("LibTSMTypes"):Include("Operation")
local private = {}
local OPERATION_TYPE = "Sniper"

---@class SniperOperationSettings: OperationSettings
---@field belowPrice string



-- ============================================================================
-- Module Loading
-- ============================================================================

SniperOperation:OnModuleLoad(function()
	Util.ConfigureItemPrices(OPERATION_TYPE, function(itemString, operationSettings, key)
		return CustomString.GetValue(operationSettings[key] --[[@as string]], itemString)
	end)
end)



-- ============================================================================
-- Module Functions
-- ============================================================================

---Loads the Sniper operation code.
---@param localizedName string The localized operation type name
function SniperOperation.Load(localizedName)
	local operationType = Operation.NewType(OPERATION_TYPE, localizedName, 1)
		:AddCustomStringSetting("belowPrice", "max(vendorsell, ifgt(DBRegionMarketAvg, 250000g, 0.8, ifgt(DBRegionMarketAvg, 100000g, 0.7, ifgt(DBRegionMarketAvg, 50000g, 0.6, ifgt(DBRegionMarketAvg, 25000g, 0.5, ifgt(DBRegionMarketAvg, 10000g, 0.4, ifgt(DBRegionMarketAvg, 5000g, 0.3, ifgt(DBRegionMarketAvg, 2000g, 0.2, ifgt(DBRegionMarketAvg, 1000g, 0.1, 0.05)))))))) * DBRegionMarketAvg)")
	Operation.RegisterType(operationType)
end

---Returns whether or not an item has a Sniper operation.
---@param itemString any
---@return boolean
function SniperOperation.HasOperation(itemString)
	return private.GetSettingsByItem(itemString) and true or false
end

---Gets the max price for an item.
---@param itemString string The item string
---@return number?
function SniperOperation.GetMaxPrice(itemString)
	return Util.GetItemPrice(OPERATION_TYPE, itemString, "belowPrice")
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

---@return SniperOperationSettings?
---@return string?
function private.GetSettingsByItem(itemString)
	local settings, name = Util.GetFirstOperationByItem(OPERATION_TYPE, itemString)
	return settings --[[@as SniperOperationSettings?]], name
end
