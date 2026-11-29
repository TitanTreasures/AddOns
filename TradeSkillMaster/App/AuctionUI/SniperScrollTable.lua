-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local L = App.Locale.GetTable()
local TextureAtlas = App:From("LibTSMService"):Include("UI.TextureAtlas")
local Theme = App:From("LibTSMService"):Include("UI.Theme")
local UIElements = App:From("LibTSMUI"):Include("UIElements")
local INDENT_WIDTH = 8
local ICON_SPACING = 4
local EXPANDER_TEXTURE_EXPANDED = "iconPack.12x12/Caret/Down"
local EXPANDER_TEXTURE_COLLAPSED = "iconPack.12x12/Caret/Right"
local RECENT_TEXTURE = "iconPack.14x14/Attention"
local REMOVE_TEXTURE = "iconPack.14x14/Close/Default"
local AH_HAS_STACKS = App.IsVanillaClassic() or App.IsBCClassic()
local COL_INFO = {
	icon = {
		titleIcon = RECENT_TEXTURE,
		justifyH = "CENTER",
		disableHiding = true,
		disableReordering = true,
	},
	item = {
		title = L["Item"],
		justifyH = "LEFT",
		font = "display/regular/x-small",
		hasTooltip = true,
		disableHiding = true,
		disableReordering = true,
	},
	ilvl = {
		title = L["ilvl"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	qty = not AH_HAS_STACKS and {
		title = L["Qty"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	} or nil,
	posts = AH_HAS_STACKS and {
		title = L["Posts"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	} or nil,
	stack = AH_HAS_STACKS and {
		title = L["Stack"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	} or nil,
	seller = {
		title = L["Seller"],
		justifyH = "LEFT",
		font = "display/regular/x-small",
	},
	itemBid = {
		title = L["Bid (item)"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	bid = {
		title = AH_HAS_STACKS and L["Bid (total)"] or L["Bid (stack)"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	itemBuyout = {
		title = L["Buyout (item)"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	buyout = {
		title = AH_HAS_STACKS and L["Buyout (total)"] or L["Buyout (stack)"],
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	bidPct = {
		title = BID.." %",
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
	pct = {
		title = "%",
		justifyH = "RIGHT",
		font = "numeric/regular/x-small",
	},
}



-- ============================================================================
-- Element Definition
-- ============================================================================

local SniperScrollTable = UIElements.Define("SniperScrollTable", "AuctionScrollTable")
SniperScrollTable:_AddActionScripts("OnRowRemoved")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function SniperScrollTable:__init()
	self.__super:__init(COL_INFO)
	-- Store data for the timeLeft even though we don't have this column to reuse AuctionScrollTable code
	self._data.timeLeft = {}
	self._highestBrowseId = 0
	self._dataHighestBrowseId = nil ---@type number?
end

function SniperScrollTable:Release()
	self._highestBrowseId = 0
	self._dataHighestBrowseId = nil
	self.__super:Release()
end



-- ============================================================================
-- Protected/Private Class Methods
-- ============================================================================

function SniperScrollTable.__protected:_UpdateData(updatedScan, updatedQuery, updatedRow, changedBaseItemStrings)
	self._highestBrowseId = 0
	if updatedRow and (self._rowByItem[updatedRow:GetBaseItemString()] or updatedRow:GetNumSubRows() == 0) then
		for _, subRow in updatedRow:SubRowIterator() do
			local _, _, browseId = subRow:GetListingInfo()
			self._highestBrowseId = max(self._highestBrowseId, browseId or 0)
		end
		return self.__super:_UpdateData(updatedScan, updatedQuery, updatedRow)
	end
	if self._auctionScan then
		for _, query in self._auctionScan:QueryIterator() do
			for _, row in query:BrowseResultsIterator() do
				for _, subRow in row:SubRowIterator() do
					local _, _, browseId = subRow:GetListingInfo()
					self._highestBrowseId = max(self._highestBrowseId, browseId)
				end
			end
		end
	end
	if self._highestBrowseId ~= self._dataHighestBrowseId then
		self._dataHighestBrowseId = self._highestBrowseId
		return self.__super:_UpdateData(updatedScan, updatedQuery)
	end
	self.__super:_UpdateData(updatedScan, updatedQuery, updatedRow, changedBaseItemStrings)
end

function SniperScrollTable.__protected:_SetDataForRow(index, row)
	if self._highestBrowseId ~= self._dataHighestBrowseId then
		self._dataHighestBrowseId = nil
	end
	self.__super:_SetDataForRow(index, row)
	local isRecent = true
	if row:IsSubRow() then
		local _, _, browseId = row:GetListingInfo()
		isRecent = self._highestBrowseId == browseId
	end
	self._data.icon[index] = TextureAtlas.GetTextureLink(isRecent and RECENT_TEXTURE or REMOVE_TEXTURE)
end

function SniperScrollTable.__protected:_GetSortValue(row, id, isAscending)
	if id == "icon" then
		if not row:IsSubRow() then
			return 0
		end
		---@cast row AuctionSubRow
		local _, _, browseId = row:GetListingInfo()
		return -browseId
	else
		return self.__super:_GetSortValue(row, id, isAscending)
	end
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowAcquired(row)
	self.__super:_HandleRowAcquired(row)
	local expander = row:GetTexture("expander")
	expander:TSMSetSize(EXPANDER_TEXTURE_EXPANDED)
	expander:ClearAllPoints()
	expander:SetPoint("LEFT", row:GetText("icon"), "RIGHT", Theme.GetColSpacing(), 0)
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowDraw(row)
	self.__super.__super:_HandleRowDraw(row)
	local dataIndex = row:GetDataIndex()
	local data = self._rawData[dataIndex]
	local baseItemString = data:GetBaseItemString()
	local numSubRows = data:IsSubRow() and data:GetResultRow():GetNumSubRows() or 0
	local isExpanded = self._expanded[baseItemString]
	local itemWidthReduction = 0
	local itemText = row:GetText("item")
	local expander = row:GetTexture("expander")
	local badge = row:GetText("badge")
	local colSpacing = Theme.GetColSpacing()

	if isExpanded and not self:_IsFirstSubRow(dataIndex) then
		expander:Hide()
		itemText:SetPoint("LEFT", row:GetText("icon"), "RIGHT", colSpacing + expander:GetWidth() + ICON_SPACING + INDENT_WIDTH, 0)
		itemWidthReduction = itemWidthReduction + expander:GetWidth() + ICON_SPACING + INDENT_WIDTH
	else
		if numSubRows > 1 then
			expander:Show()
			expander:TSMSetTexture(isExpanded and EXPANDER_TEXTURE_EXPANDED or EXPANDER_TEXTURE_COLLAPSED)
			itemText:SetPoint("LEFT", expander, "RIGHT", ICON_SPACING, 0)
			itemWidthReduction = itemWidthReduction + expander:GetWidth() + ICON_SPACING
		else
			expander:Hide()
			itemText:SetPoint("LEFT", row:GetText("icon"), "RIGHT", colSpacing, 0)
		end
	end

	self:_DrawRunningIcon(row)

	if not isExpanded and numSubRows > 1 then
		badge:Show()
		badge:SetText(numSubRows > 999 and "(999+)" or "("..numSubRows..")")
		badge:SetPoint("LEFT", itemText, "RIGHT", ICON_SPACING, 0)
		local width = badge:GetUnboundedStringWidth()
		badge:SetWidth(width)
		itemWidthReduction = itemWidthReduction + width + ICON_SPACING
		for _, colSettings in ipairs(self:_GetSettingsValue().cols) do
			local id = colSettings.id
			if id ~= "item" and id ~= "icon" and not colSettings.hidden then
				row:GetText(id):SetPoint("LEFT", badge, "RIGHT", colSpacing, 0)
				break
			end
		end
	else
		badge:Hide()
	end

	if itemWidthReduction > 0 then
		itemText:SetWidth(itemText:GetWidth() - itemWidthReduction)
	end

	row:SetSelected(data == self._selection)
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowClick(row, mouseButton)
	local data = self._rawData[row:GetDataIndex()]
	if row:GetText("icon"):IsMouseOver() then
		self:_SendActionScript("OnRowRemoved", data)
	else
		self.__super:_HandleRowClick(row, mouseButton)
	end
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowDoubleClick(row, mouseButton)
	if row:GetText("icon"):IsMouseOver() then
		return
	end
	self.__super:_HandleRowDoubleClick(row, mouseButton)
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowEnter(row)
	row:GetText("icon"):SetText(TextureAtlas.GetTextureLink(REMOVE_TEXTURE))
end

---@param row ListRow
function SniperScrollTable.__protected:_HandleRowLeave(row)
	local iconText = self._data.icon[row:GetDataIndex()]
	if not iconText then
		return
	end
	row:GetText("icon"):SetText(iconText)
end
