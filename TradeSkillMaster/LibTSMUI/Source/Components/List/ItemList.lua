-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMUI = select(2, ...).LibTSMUI
local ComponentRegistry = LibTSMUI:Include("ComponentRegistry")
local TooltipUI = LibTSMUI:Include("TooltipUI")
local DragContext = LibTSMUI:Include("Util.DragContext")
local UIElements = LibTSMUI:Include("UIElements")
local UIUtils = LibTSMUI:Include("Util.UIUtils")
local L = LibTSMUI.Locale.GetTable()
local Hash = LibTSMUI:From("LibTSMUtil"):Include("Util.Hash")
local Table = LibTSMUI:From("LibTSMUtil"):Include("Lua.Table")
local Range = LibTSMUI:From("LibTSMUtil"):IncludeClassType("Range")
local ItemString = LibTSMUI:From("LibTSMTypes"):Include("Item.ItemString")
local DelayTimer = LibTSMUI:From("LibTSMWoW"):IncludeClassType("DelayTimer")
local ItemInfo = LibTSMUI:From("LibTSMService"):Include("Item.ItemInfo")
local Theme = LibTSMUI:From("LibTSMService"):Include("UI.Theme")
local private = {
	dragContextTimer = DelayTimer.New("ITEM_LIST_DRAG_CONTEXT", DragContext.Clear),
	prevSelectedTemp = {},
	uuidsTemp = {},
}
local ICON_SIZE = 12
local ICON_SPACING = 4
local INDENT_WIDTH = 8
local MOVE_FRAME_PADDING = 8
local EXPANDER_TEXTURE_EXPANDED = "iconPack.12x12/Caret/Down"
local EXPANDER_TEXTURE_COLLAPSED = "iconPack.12x12/Caret/Right"
local CHECK_TEXTURE = "iconPack.14x14/Checkmark/Default"



-- ============================================================================
-- Element Definition
-- ============================================================================

local ItemList = ComponentRegistry.Define("ItemList", "List")
ItemList._STATE_SCHEMA = ItemList._STATE_SCHEMA:Extend("ItemListState")
	:AddDeferredUIElementField("moveText", "Text")
	:Commit()
ItemList:_AddActionScripts("OnSelectionChanged")



-- ============================================================================
-- Meta Class Methods
-- ============================================================================

function ItemList:__init()
	self.__super:__init()
	self._moveFrame = nil ---@type BaseFrame!
	self._headings = {}
	self._sectionNumRows = {}
	self._sectionCollapsed = {}
	self._queries = {}
	self._itemStringField = {}
	self._autoReleaseQuery = {}
	self._data = {}
	self._itemString = {}
	self._selectedData = {}
	self._dragItems = {}
end

function ItemList:Acquire()
	self.__super:Acquire()
	self._moveFrame = UIElements.New("BaseFrame", self._id.."_MoveFrame")
		:SetLayout("VERTICAL")
		:SetHeight(20)
		:SetStrata("TOOLTIP")
		:SetRoundedBackgroundColor("container/low")
		:SetBorderColor("accent/main")
		:SetContext(self)
		:AddChild(UIElements.New("Text", "text")
			:SetFont("body/regular/x-small")
			:SetJustifyH("CENTER")
			:BindElement(self._state, "moveText")
		)
	self._moveFrame:SetParent(self._frame)
	self._moveFrame:Hide()
	self._moveFrame:SetScript("OnUpdate", private.MoveFrameOnUpdate)
end

function ItemList:Release()
	self._moveFrame:Release()
	self._moveFrame = nil
	wipe(self._headings)
	wipe(self._sectionNumRows)
	wipe(self._sectionCollapsed)
	wipe(self._data)
	wipe(self._itemString)
	wipe(self._selectedData)
	wipe(self._dragItems)
	self.__super:Release()
	for _, query in ipairs(self._queries) do
		if self._autoReleaseQuery[query] then
			query:Release()
		end
	end
	wipe(self._queries)
	wipe(self._itemStringField)
	wipe(self._autoReleaseQuery)
end



-- ============================================================================
-- Public Class Methods
-- ============================================================================

---Sets a single query to use to populate the list (no sections).
---@param query DatabaseQuery The query
---@param itemStringField string The item string field
---@return self
function ItemList:SetSingleQuery(query, itemStringField)
	assert(#self._headings == 0 and #self._queries == 0 and #self._sectionNumRows == 0)
	tinsert(self._queries, query)
	self._itemStringField[query] = itemStringField
	self._autoReleaseQuery[query] = true
	self:_AddQueryUpdatePublisher(query, self:__closure("_HandleQueryUpdate"))
	return self
end

---Adds a section with a specified query to use to populate the section's list of items.
---@param heading string The heading text
---@param query DatabaseQuery The query
---@param itemStringField string The item string field
---@param noAutoRelease? boolean Don't auto-release the query when the ItemList is released
---@return self
function ItemList:AddSectionQuery(heading, query, itemStringField, noAutoRelease)
	assert(#self._headings == #self._queries and #self._headings == #self._sectionNumRows)
	assert(not Table.KeyByValue(self._headings, heading))
	tinsert(self._headings, heading)
	tinsert(self._sectionNumRows, 0)
	tinsert(self._queries, query)
	self._itemStringField[query] = itemStringField
	self._autoReleaseQuery[query] = not noAutoRelease
	self:_AddQueryUpdatePublisher(query, self:__closure("_HandleQueryUpdate"))
	return self
end

---Gets the number of selected items.
---@return number
function ItemList:GetNumSelected()
	return Table.Count(self._selectedData)
end

---Binds a state property to the number of selected items.
---@param state ReactiveState The state to store the value in
---@param key string The state key to store the value at
---@return self
function ItemList:BindNumSelected(state, key)
	self._bindings:Add("NUM_ITEMS", state, key)
	return self
end

---Populates a table with the list of selected items.
---@param resultTbl string[] The table to populate
function ItemList:GetSelectedItems(resultTbl)
	Table.GetKeys(self._selectedData, resultTbl)
end

---Toggle the selection state of all items.
function ItemList:ToggleSelectAll()
	if not next(self._selectedData) then
		for _, itemString in pairs(self._itemString) do
			self._selectedData[itemString] = true
		end
	else
		wipe(self._selectedData)
	end
	for i, uuid in ipairs(self._data) do
		local row = self:_GetRow(i)
		if row then
			self:_DrawItemRowSelectedState(row, self._selectedData[self._itemString[uuid]])
		end
	end
	self:_HandleSelectionChanged()
	self:Draw()
end



-- ============================================================================
-- Protected/Private Class Methods
-- ============================================================================

---@param query DatabaseQuery
function ItemList:_HandleQueryUpdate(query)
	local numResults = query:Count()
	query:SetUpdatesPaused(true)
	local oldUUIDs, dataStartOffset, dataLen, rowStartOffset = nil, nil, nil, nil
	local isCollapsed = false
	if #self._sectionNumRows > 0 then
		-- This list has sections, so offset past the previous sections
		dataStartOffset = 0
		for i, numRows in ipairs(self._sectionNumRows) do
			if self._queries[i] == query then
				dataLen = numRows
				rowStartOffset = i
				isCollapsed = self._sectionCollapsed[i]
				break
			end
			dataStartOffset = dataStartOffset + numRows
		end
		assert(dataLen and rowStartOffset)
		assert(not next(private.uuidsTemp))
		oldUUIDs = private.uuidsTemp
		for i = 1, dataLen do
			tinsert(oldUUIDs, self._data[dataStartOffset + i])
		end
	else
		oldUUIDs = self._data
		dataStartOffset = 0
		dataLen = #self._data
		rowStartOffset = 0
		isCollapsed = false
	end

	local selectionChanged = false
	local sectionIndex = #self._sectionNumRows > 0 and Table.KeyByValue(self._queries, query) or nil
	local itemStringField = self._itemStringField[query]
	-- TODO: Support updating collapsed sections with a UUID diff
	if not isCollapsed and #oldUUIDs > 0 and query:UUIDDiffPrepare(oldUUIDs) then
		for _, action, startIndex, uuids in query:UUIDDiffIterator() do
			startIndex = startIndex + dataStartOffset
			if action == "REMOVE" then
				if sectionIndex then
					self._sectionNumRows[sectionIndex] = self._sectionNumRows[sectionIndex] - #uuids
				end
				if #uuids > 0 then
					Table.RemoveRange(self._data, startIndex, startIndex + #uuids - 1)
				end
				for _, uuid in ipairs(uuids) do
					local itemString = self._itemString[uuid]
					assert(itemString)
					self._itemString[uuid] = nil
					if self._selectedData[itemString] then
						self._selectedData[itemString] = nil
						selectionChanged = true
					end
				end
				local range = Range.AcquireStartLength(rowStartOffset + startIndex, #uuids)
				self:_RemoveRows(range)
				range:Release()
				dataLen = dataLen - #uuids
			elseif action == "INSERT" then
				if sectionIndex then
					self._sectionNumRows[sectionIndex] = self._sectionNumRows[sectionIndex] + #uuids
				end
				Table.InsertFill(self._data, startIndex, #uuids, 0)
				for i, uuid in ipairs(uuids) do
					self._data[startIndex + i - 1] = uuid
					self._itemString[uuid] = query:GetResultByUUID(uuid, itemStringField)
				end
				local range = Range.AcquireStartLength(rowStartOffset + startIndex, #uuids)
				self:_AddRows(range)
				range:Release()
				dataLen = dataLen + #uuids
			else
				error("Invalid action: "..tostring(action))
			end
		end

		for i = 1, dataLen do
			local uuid = self._data[dataStartOffset + i]
			local itemString = query:GetResultByUUID(uuid, itemStringField)
			local prevItemString = self._itemString[uuid]
			if prevItemString ~= itemString then
				self._itemString[uuid] = itemString
				if self._selectedData[prevItemString] then
					-- Just clear the previous selection
					self._selectedData[prevItemString] = nil
					selectionChanged = true
				end
			end
		end
		local firstRowIndex = rowStartOffset + dataStartOffset + 1
		self:_DrawRowsForUpdatedData(firstRowIndex, firstRowIndex + dataLen - 1)
	else
		-- We weren't able to calculate the diff, so just rebuild this section completely
		assert(not next(private.prevSelectedTemp))
		local prevSelectionHash = Hash.Calculate(self._selectedData)
		for itemString in pairs(self._selectedData) do
			private.prevSelectedTemp[itemString] = true
		end

		if dataLen == #self._data then
			wipe(self._data)
			wipe(self._itemString)
			wipe(self._selectedData)
		else
			for i = 1, dataLen do
				local uuid = self._data[dataStartOffset + i]
				local prevItemString = self._itemString[uuid]
				self._itemString[uuid] = nil
				if self._selectedData[prevItemString] then
					-- Just clear the previous selection (may be set again when we add data back)
					self._selectedData[prevItemString] = nil
				end
			end
			if dataLen > 0 then
				Table.RemoveRange(self._data, dataStartOffset + 1, dataStartOffset + dataLen)
			end
		end
		dataLen = numResults
		if dataLen > 0 then
			Table.InsertFill(self._data, dataStartOffset + 1, dataLen, 0)
		end
		local index = 0
		for uuid, itemString in query:Iterator(itemStringField) do
			index = index + 1
			self._data[dataStartOffset + index] = uuid
			self._itemString[uuid] = itemString
			self._selectedData[itemString] = private.prevSelectedTemp[itemString]
		end
		wipe(private.prevSelectedTemp)

		if sectionIndex then
			self._sectionNumRows[sectionIndex] = dataLen
		end

		-- Calculate the number of visible rows
		local numVisibleDataRows = 0
		if #self._sectionNumRows > 0 then
			for i, numRows in ipairs(self._sectionNumRows) do
				numVisibleDataRows = numVisibleDataRows + (self._sectionCollapsed[i] and 0 or numRows)
			end
		else
			numVisibleDataRows = #self._data
		end
		self:_SetNumRows(numVisibleDataRows + #self._headings)
		self:Draw()

		selectionChanged = Hash.Calculate(self._selectedData) ~= prevSelectionHash
	end

	wipe(private.uuidsTemp)

	if selectionChanged then
		self:_HandleSelectionChanged()
	end
	query:SetUpdatesPaused(false)
end

---@param row ListRow
function ItemList.__protected:_HandleRowAcquired(row)
	row:EnableDragging(self:__closure("_HandleRowDragStart"), self:__closure("_HandleRowDragStop"))

	-- Add the icon
	local icon = row:AddTexture("icon")
	icon:SetDrawLayer("ARTWORK", 1)
	icon:SetWidth(ICON_SIZE)
	icon:SetHeight(ICON_SIZE)

	-- Add the text
	local text = row:AddText("text")
	text:TSMSetFont("display/regular/x-small")
	text:SetJustifyH("LEFT")

	-- Add the expander texture and its button
	local expander = row:AddTexture("expander")
	expander:SetDrawLayer("ARTWORK", 1)
	expander:TSMSetSize(EXPANDER_TEXTURE_COLLAPSED)

	-- Add the check texture
	local check = row:AddTexture("check")
	check:SetDrawLayer("ARTWORK", 1)
	check:TSMSetTextureAndSize(CHECK_TEXTURE)

	-- Layout the elements
	local colSpacing = Theme.GetColSpacing()
	expander:SetPoint("LEFT", colSpacing / 2, 0)
	check:SetPoint("LEFT", (expander:GetWidth() + INDENT_WIDTH - check:GetWidth() + colSpacing / 2), 0)
	icon:SetPoint("LEFT", check, "RIGHT", ICON_SPACING, 0)
	text:SetPoint("RIGHT", -colSpacing, 0)
end

---@param row ListRow
function ItemList.__protected:_HandleRowDraw(row)
	local sectionIndex, dataIndex = self:_GetRowDataIndex(row)
	if not dataIndex then
		local headingText = self._headings[sectionIndex]
		assert(headingText)
		self:_DrawHeadingRowLayout(row)
		self:_DrawHeadingRowText(row, headingText)
		self:_DrawHeadingCollapsedState(row, self._sectionCollapsed[sectionIndex])
	else
		local itemString = self._itemString[self._data[dataIndex]]
		self:_DrawItemRowLayout(row)
		self:_DrawItemRowSelectedState(row, self._selectedData[itemString])
		self:_DrawItemRowIconAndText(row, itemString)
	end
end

---@param row ListRow
function ItemList.__private:_DrawHeadingRowLayout(row)
	-- Hide the icon and check
	local icon = row:GetTexture("icon")
	icon:Hide()
	local check = row:GetTexture("check")
	check:Hide()
	-- Show the expander
	local expander = row:GetTexture("expander")
	expander:Show()
	-- Show the text and anchor it to the expander
	local text = row:GetText("text")
	text:SetPoint("LEFT", expander, "RIGHT", ICON_SPACING, 0)
end

---@param row ListRow
function ItemList.__private:_DrawHeadingRowText(row, headingText)
	row:GetText("text"):SetText(headingText)
end

---@param row ListRow
function ItemList.__private:_DrawHeadingCollapsedState(row, isCollapsed)
	local expander = row:GetTexture("expander")
	expander:TSMSetTexture(isCollapsed and EXPANDER_TEXTURE_COLLAPSED or EXPANDER_TEXTURE_EXPANDED)
end

---@param row ListRow
function ItemList.__private:_DrawItemRowLayout(row)
	-- Show the icon
	local icon = row:GetTexture("icon")
	icon:Show()
	-- Hide the expander
	local expander = row:GetTexture("expander")
	expander:Hide()
	-- Show the text and anchor it to the icon
	local text = row:GetText("text")
	text:SetPoint("LEFT", icon, "RIGHT", ICON_SPACING, 0)
end

---@param row ListRow
function ItemList.__private:_DrawItemRowSelectedState(row, isSelected)
	-- Update the check
	local check = row:GetTexture("check")
	if isSelected then
		check:Show()
	else
		check:Hide()
	end
end

---@param row ListRow
function ItemList.__private:_DrawItemRowIconAndText(row, itemString)
	row:GetTexture("icon"):SetTexture(ItemInfo.GetTexture(itemString) or ItemInfo.GetTexture(ItemString.GetUnknown()))
	row:GetText("text"):SetText(private.GetItemText(itemString))
end

---@param row ListRow
function ItemList.__protected:_HandleRowEnter(row)
	-- Right-click and drag to select multiple rows
	if IsMouseButtonDown("RightButton") then
		self:_HandleRowClick(row, "LeftButton")
	end
	local _, dataIndex = self:_GetRowDataIndex(row)
	if not dataIndex then
		return
	end
	local itemString = self._itemString[self._data[dataIndex]]
	if not itemString then
		return
	end
	for _, query in ipairs(self._queries) do
		query:SetUpdatesPaused(true)
	end
	row:ShowTooltip(itemString)
	for _, query in ipairs(self._queries) do
		query:SetUpdatesPaused(false)
	end
end

function ItemList.__protected:_HandleRowLeave()
	-- TODO: Could this be handled by the ListRow code?
	-- The data might not exist anymore, so just hide the tooltip to be safe
	TooltipUI.Hide()
end

---@param row ListRow
function ItemList.__protected:_HandleRowClick(row, mouseButton)
	if mouseButton ~= "LeftButton" then
		-- right-clicks are translated into left clicks via RowOnMouseDown, so this just ignores the extra call
		return
	end
	local sectionIndex, dataIndex = self:_GetRowDataIndex(row)
	if dataIndex then
		local itemString = self._itemString[self._data[dataIndex]]
		if IsShiftKeyDown() or IsControlKeyDown() then
			UIUtils.HandleModifiedItemClick(itemString)
		else
			self._selectedData[itemString] = not self._selectedData[itemString] or nil
			self:_DrawItemRowSelectedState(row, self._selectedData[itemString])
			self:_HandleSelectionChanged()
		end
	else
		self._sectionCollapsed[sectionIndex] = not self._sectionCollapsed[sectionIndex]
		self:_DrawHeadingCollapsedState(row, self._sectionCollapsed[sectionIndex])
		if self._sectionCollapsed[sectionIndex] then
			local numRows = self._sectionNumRows[sectionIndex]
			if numRows == 0 then
				-- The section is empty, so don't need to do anything
				return
			end
			local range = Range.AcquireStartLength(row:GetDataIndex() + 1, numRows)
			self:_RemoveRows(range)
			range:Release()
		else
			local numRows = self._sectionNumRows[sectionIndex]
			if numRows == 0 then
				-- The section is empty, so don't need to do anything
				return
			end
			local range = Range.AcquireStartLength(row:GetDataIndex() + 1, numRows)
			self:_AddRows(range)
			range:Release()
		end
	end
end

function ItemList.__protected:_HandleRowMouseDown(row, mouseButton)
	if mouseButton ~= "RightButton" then
		return
	end
	self:_HandleRowClick(row, "LeftButton")
end

function ItemList.__private:_HandleRowDragStart(row)
	local _, dataIndex = self:_GetRowDataIndex(row)
	if not dataIndex then
		-- Ignore drag starting from section heading
		return
	end
	assert(dataIndex)
	local uuid = self._data[dataIndex]
	local itemString = self._itemString[uuid]
	local text = private.GetItemText(itemString)
	self._moveFrame:Show()
	self._moveFrame:SetHeight(self.ROW_HEIGHT)
	wipe(self._dragItems)
	if self:GetNumSelected() == 0 then
		self._state.moveText:SetText(text)
		tinsert(self._dragItems, itemString)
	else
		self._state.moveText:SetFormattedText(L["Selected Items (%d)"], self:GetNumSelected())
		self:GetSelectedItems(self._dragItems)
	end
	self._state.moveText
		:SetWidth(1000)
		:Draw()
	self._moveFrame:SetWidth(self._state.moveText:GetStringWidth() + MOVE_FRAME_PADDING * 2)
	self._moveFrame:Draw()
	DragContext.Set(self._dragItems)
end

function ItemList.__private:_HandleRowDragStop()
	self._moveFrame:Hide()
	private.dragContextTimer:RunForFrames(1)
end

---@param row ListRow
function ItemList.__private:_GetRowDataIndex(row)
	local visibleDataIndex = row:GetDataIndex()
	if #self._sectionNumRows > 0 then
		local sectionOffset, dataOffset = 0, 0
		for i, numRows in ipairs(self._sectionNumRows) do
			if visibleDataIndex == sectionOffset + 1 then
				-- This is a section heading row
				return i, nil
			end
			if self._sectionCollapsed[i] then
				-- This section is collapsed, so advance the dataOffset to account for it
				dataOffset = dataOffset + numRows
				sectionOffset = sectionOffset + 1
			else
				if visibleDataIndex > sectionOffset + 1 and visibleDataIndex <= sectionOffset + numRows + 1 then
					-- The data is within this section
					return i, dataOffset + visibleDataIndex - i
				end
				-- Not in this section, so advance the section offset past it
				sectionOffset = sectionOffset + numRows + 1
			end
		end
		error("Failed to find data index")
	else
		return nil, visibleDataIndex
	end
end

function ItemList.__private:_HandleSelectionChanged()
	self._bindings:Process("NUM_ITEMS", self:GetNumSelected())
	self:_SendActionScript("OnSelectionChanged")
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.GetItemText(itemString)
	return UIUtils.GetDisplayItemName(itemString) or Theme.GetColor("error/main"):ColorText("?")
end

function private.MoveFrameOnUpdate(frame)
	local uiScale = frame:_GetBaseFrame():GetEffectiveScale()
	local x, y = GetCursorPosition()
	x = x / uiScale
	y = y / uiScale
	frame:_GetBaseFrame():SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end
