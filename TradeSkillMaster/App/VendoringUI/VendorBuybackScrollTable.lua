
-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local L = App.Locale.GetTable()
local Money = App:From("LibTSMUtil"):Include("UI.Money")
local ItemInfo = App:From("LibTSMService"):Include("Item.ItemInfo")
local UIElements = App:From("LibTSMUI"):Include("UIElements")
local UIUtils = App:From("LibTSMUI"):Include("Util.UIUtils")
local COL_INFO = {
	qty = {
		title = L["Qty"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
		sortField = "quantity",
	},
	item = {
		title = L["Item"],
		justifyH = "LEFT",
		font = "display/regular/x-small",
		hasTooltip = true,
		disableTooltipLinking = true,
		disableHiding = true,
		sortField = "name",
	},
	cost = {
		title = L["Cost"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
		sortField = "price",
	},
}



-- ============================================================================
-- Element Definition
-- ============================================================================

local VendorBuybackScrollTable = UIElements.Define("VendorBuybackScrollTable", "ScrollTable")
VendorBuybackScrollTable:_AddActionScripts("OnBuyback")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function VendorBuybackScrollTable:__init()
	self.__super:__init(COL_INFO)
	self._customSourceItemStringDataCol = "item_tooltip"
end

---Sets the query used to populate the table.
---@param query DatabaseQuery The query object
---@return self
function VendorBuybackScrollTable:SetQuery(query)
	return self:_SetSortedQuery(query, true)
end



-- ============================================================================
-- Protected/Private Class Methods
-- ============================================================================

function VendorBuybackScrollTable.__protected:_HandleQueryUpdate()
	-- TODO: Optimize this using diffs
	for _, tbl in pairs(self._data) do
		wipe(tbl)
	end
	wipe(self._createGroupsData)
	for _, quantity, itemString, price in self._query:Iterator("quantity", "itemString", "price") do
		tinsert(self._data.qty, quantity)
		tinsert(self._data.item, "|T"..(ItemInfo.GetTexture(itemString) or 0)..":0|t "..(UIUtils.GetDisplayItemName(itemString) or "?"))
		tinsert(self._data.item_tooltip, itemString)
		tinsert(self._data.cost, Money.ToStringForUI(price))
		self._createGroupsData[itemString] = L["Vendoring"].." - "..L["Buyback"]
	end
	self:_SetNumRows(#self._data.item)
	self:Draw()
end

---@param row ListRow
function VendorBuybackScrollTable.__protected:_HandleRowClick(row, mouseButton)
	if mouseButton ~= "RightButton" then
		return
	end
	local dataIndex = row:GetDataIndex()
	self:_SendActionScript("OnBuyback", self._query:GetNthResult(dataIndex, "index"))
end

function VendorBuybackScrollTable.__protected:_HandleRowEnter()
	SetCursor("BUY_CURSOR")
end

function VendorBuybackScrollTable.__protected:_HandleRowLeave()
	SetCursor(nil)
end
