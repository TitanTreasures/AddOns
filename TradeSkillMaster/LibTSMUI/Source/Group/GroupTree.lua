-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMUI = select(2, ...).LibTSMUI
local L = LibTSMUI.Locale.GetTable()
local ComponentRegistry = LibTSMUI:Include("ComponentRegistry")
local TooltipUI = LibTSMUI:Include("TooltipUI")
local String = LibTSMUI:From("LibTSMUtil"):Include("Lua.String")
local Table = LibTSMUI:From("LibTSMUtil"):Include("Lua.Table")
local Group = LibTSMUI:From("LibTSMTypes"):Include("Group")
local Theme = LibTSMUI:From("LibTSMService"):Include("UI.Theme")
local TextureAtlas = LibTSMUI:From("LibTSMService"):Include("UI.TextureAtlas")
local private = {
	updateTemp = {
		groups = {},
		inQuery = {},
		shouldKeep = {},
		hidden = {},
	},
}
local FLAG_WIDTH = 6
local FLAG_HEIGHT = 16
local FLAG_SPACING = 4
local CONTENT_SPACING = 8
local INDENT_WIDTH = 13
local EXPANDER_SLOT_WIDTH = 16
local EXPANDER_TEXTURE_EXPANDED = "iconPack.14x14/Caret/Down"
local EXPANDER_TEXTURE_COLLAPSED = "iconPack.14x14/Caret/Right"

---@class GroupTreeContextTable
---@field collapsed table<string,true?>



-- ============================================================================
-- Element Definition
-- ============================================================================

local GroupTree = ComponentRegistry.Define("GroupTree", "List", "ABSTRACT")
GroupTree.ROW_HEIGHT = 24



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function GroupTree:__init()
	self.__super:__init()

	self._groupPath = {}
	self._allGroupPaths = {}
	self._dataIndexLookup = {}
	self._contextTable = nil ---@type GroupTreeContextTable!
	self._defaultContextTable = nil ---@type GroupTreeContextTable!
	self._hasChildrenLookup = {}
	self._query = nil ---@type DatabaseQuery!
	self._searchStr = ""
	self._moduleOperationFilter = nil
	self._queryUpdatesPaused = false
	self._queuedQueryUpdate = false
end

function GroupTree:Release()
	wipe(self._groupPath)
	wipe(self._allGroupPaths)
	assert(not self._queryUpdatesPaused)
	if self._query then
		self._query:Release()
		self._query = nil
	end
	self._searchStr = ""
	self._moduleOperationFilter = nil
	self._contextTable = nil
	self._defaultContextTable = nil
	wipe(self._dataIndexLookup)
	wipe(self._hasChildrenLookup)
	self.__super:Release()
end



-- ============================================================================
-- Public Class Methods
-- ============================================================================

---Sets the context table which is used to persist collapsed state.
---@param tbl table The context table
---@param defaultTbl GroupTreeContextTable Default values
---@return self
function GroupTree:SetContextTable(tbl, defaultTbl)
	assert(type(defaultTbl.collapsed) == "table")
	tbl.collapsed = tbl.collapsed or CopyTable(defaultTbl.collapsed)
	self._contextTable = tbl
	self._defaultContextTable = defaultTbl
	if self._query then
		self:_HandleQueryUpdate()
	end
	return self
end

---Sets the context table from a settings object.
---@param settings SettingsView The settings object
---@param key string The setting key
---@return self
function GroupTree:SetSettingsContext(settings, key)
	return self:SetContextTable(settings[key], settings:GetDefaultReadOnly(key))
end

---Sets the query used to populate the group tree.
---@param query DatabaseQuery The database query object
---@param operationType? string The operation type to filter groups by
---@return self
function GroupTree:SetQuery(query, operationType)
	assert(query)
	if self._query then
		self._query:Release()
	end
	self._query = query
	self._query:SetUpdateCallback(self:__closure("_HandleQueryUpdate"))
	self._moduleOperationFilter = operationType
	self:_HandleQueryUpdate()
	return self
end

---Sets the search string (used to filter the groups which are displayed in the group tree).
---@param value string|ReactivePublisherSchemaBase The search string which filters the displayed groups or a publisher
---@return self
function GroupTree:SetSearchString(value)
	if type(value) == "string" then
		value = String.Escape(value)
		if value ~= self._searchStr then
			self._searchStr = value
			self:_HandleQueryUpdate()
		end
	else
		self:_MethodPublisher(value, "SetSearchString")
	end
	return self
end

---Expand every group.
---@return self
function GroupTree:ExpandAll()
	for _, groupPath in ipairs(self._allGroupPaths) do
		if groupPath ~= Group.GetRootPath() and self._hasChildrenLookup[groupPath] and self._contextTable.collapsed[groupPath] then
			self:_SetCollapsed(groupPath, false)
		end
	end
	self:_HandleQueryUpdate()
	return self
end

---Collapse every group.
---@return self
function GroupTree:CollapseAll()
	for _, groupPath in ipairs(self._allGroupPaths) do
		if groupPath ~= Group.GetRootPath() and self._hasChildrenLookup[groupPath] and not self._contextTable.collapsed[groupPath] then
			self:_SetCollapsed(groupPath, true)
		end
	end
	self:_HandleQueryUpdate()
	return self
end

---Toggle the expand/collapse all state of the group tree.
---@return self
function GroupTree:ToggleExpandAll()
	if next(self._contextTable.collapsed) then
		-- at least one group is collapsed, so expand everything
		self:ExpandAll()
	else
		-- nothing is collapsed, so collapse everything
		self:CollapseAll()
	end
	return self
end

---Pauses or unpauses query updates.
---@param paused boolean Whether or not query updates are paused
---@return self
function GroupTree:SetQueryUpdatesPaused(paused)
	assert(type(paused) == "boolean" and paused ~= self._queryUpdatesPaused)
	self._queryUpdatesPaused = paused
	if not paused and self._queuedQueryUpdate then
		self._queuedQueryUpdate = false
		self:_HandleQueryUpdate()
	end
	return self
end



-- ============================================================================
-- Protected/Private Class Methods
-- ============================================================================

---@param row ListRow
function GroupTree.__protected:_HandleRowAcquired(row)
	-- Flag
	local flag = row:AddTexture("flag")
	flag:SetDrawLayer("ARTWORK", 1)
	flag:SetWidth(FLAG_WIDTH)
	flag:SetHeight(FLAG_HEIGHT)

	-- Expander
	local expander = row:AddTexture("expander")
	expander:SetDrawLayer("ARTWORK", 1)
	expander:TSMSetSize(EXPANDER_TEXTURE_COLLAPSED)

	-- Text
	local text = row:AddText("text")
	text:SetHeight(self.ROW_HEIGHT)
	text:TSMSetFont("body/regular/small")
	text:SetJustifyH("LEFT")

	-- Layout the elements
	flag:SetPoint("LEFT", FLAG_SPACING, 0)
	text:SetPoint("RIGHT", -Theme.GetColSpacing(), 0)
end

---@param row ListRow
function GroupTree.__protected:_HandleRowDraw(row)
	local groupPath = self._groupPath[row:GetDataIndex()]
	self:_DrawSelectedState(row)
	self:_DrawRowExpander(row)

	local text = row:GetText("text")
	if groupPath == Group.GetRootPath() then
		text:TSMSetTextColor("on/surface")
		text:SetText(L["Base Group"])
	else
		text:TSMSetTextColor(Theme.GetGroupColorKey(Group.GetLevel(groupPath)))
		text:SetText(Group.GetName(groupPath))
	end
end

---@param row ListRow
function GroupTree.__protected:_DrawSelectedState(row)
	local groupPath = self._groupPath[row:GetDataIndex()]
	row:SetSelected(self:_IsSelected(groupPath))
	self:_DrawRowFlag(row)
end

---@param row ListRow
function GroupTree.__protected:_DrawRowFlag(row)
	local groupPath = self._groupPath[row:GetDataIndex()]
	local color = nil
	if not self:_IsSelected(groupPath) and not row:IsHovering() then
		color = "container/low"
	elseif groupPath == Group.GetRootPath() then
		color = "on/surface"
	else
		color = Theme.GetGroupColorKey(Group.GetLevel(groupPath))
	end
	row:GetTexture("flag"):TSMSetColorTexture(color)
end

---@param row ListRow
function GroupTree.__private:_DrawRowExpander(row)
	local groupPath = self._groupPath[row:GetDataIndex()]
	local isRoot = groupPath == Group.GetRootPath()
	local searchIsActive = self._searchStr ~= ""
	local indentWidth = (isRoot or searchIsActive) and 0 or (Group.GetLevel(groupPath) - 1) * INDENT_WIDTH
	local flag = row:GetTexture("flag")
	local expander = row:GetTexture("expander")
	expander:TSMSetShown(not searchIsActive and not isRoot and self._hasChildrenLookup[groupPath] or false)
	expander:TSMSetTexture(self._contextTable.collapsed[groupPath] and EXPANDER_TEXTURE_COLLAPSED or EXPANDER_TEXTURE_EXPANDED)
	expander:SetPoint("LEFT", flag, "RIGHT", CONTENT_SPACING + indentWidth + (EXPANDER_SLOT_WIDTH - TextureAtlas.GetWidth(EXPANDER_TEXTURE_COLLAPSED)) / 2, 0)
	row:GetText("text"):SetPoint("LEFT", flag, "RIGHT", CONTENT_SPACING + indentWidth + (isRoot and 0 or EXPANDER_SLOT_WIDTH), 0)
end

---@param row ListRow
function GroupTree.__protected:_HandleRowClick(row, mouseButton)
	local groupPath = self._groupPath[row:GetDataIndex()]
	local hasExpander = self._searchStr == "" and groupPath ~= Group.GetRootPath() and self._hasChildrenLookup[groupPath]
	if hasExpander and (mouseButton == "RightButton" or row:GetTexture("expander"):IsMouseOver()) then
		self:_SetCollapsed(groupPath, not self._contextTable.collapsed[groupPath])
		self:_HandleQueryUpdate() -- TODO: optimize
		return true
	elseif mouseButton == "RightButton" then
		-- Silently handle all other right clicks
		return true
	end
	return false
end

---@param row ListRow
function GroupTree.__protected:_HandleRowEnter(row)
	if self._searchStr ~= "" then
		row:ShowTooltip(Group.FormatPath(self._groupPath[row:GetDataIndex()]))
	end
	self:_DrawRowFlag(row)
end

function GroupTree.__protected:_HandleRowLeave(row)
	-- The data might not exist anymore, so just hide the tooltip to be safe
	TooltipUI.Hide()
	if not row:IsSelected() then
		row:GetTexture("flag"):TSMSetColorTexture("container/low")
	end
end

function GroupTree.__protected:_HandleQueryUpdate()
	if not self._contextTable or not self._query then
		return
	elseif self._queryUpdatesPaused then
		self._queuedQueryUpdate = true
		return
	end
	-- Update our groups list
	wipe(self._hasChildrenLookup)
	wipe(self._allGroupPaths)
	wipe(self._groupPath)
	wipe(self._dataIndexLookup)
	local updateTemp = private.updateTemp
	for _, tbl in pairs(updateTemp) do
		assert(not next(tbl))
	end
	local rootPath = Group.GetRootPath()
	if self._moduleOperationFilter then
		for _, groupPath, hasOperation in self._query:Iterator("groupPath", "has"..self._moduleOperationFilter.."Operation") do
			tinsert(updateTemp.groups, groupPath)
			updateTemp.inQuery[groupPath] = true
			if hasOperation then
				updateTemp.shouldKeep[groupPath] = true
			end
		end
		for i = #updateTemp.groups, 1, -1 do
			local groupPath = updateTemp.groups[i]
			if updateTemp.shouldKeep[groupPath] then
				local parentPath = Group.GetParent(groupPath)
				while parentPath and not updateTemp.inQuery[parentPath] do
					parentPath = Group.GetParent(parentPath)
				end
				if parentPath then
					updateTemp.shouldKeep[parentPath] = true
				end
			end
		end
		for _, groupPath in ipairs(updateTemp.groups) do
			if updateTemp.shouldKeep[groupPath] then
				tinsert(self._allGroupPaths, groupPath)
			end
		end
	else
		self._query:AsTable(self._allGroupPaths, "groupPath")
	end

	-- Remove collapsed state for any groups which no longer exist or no longer have children
	for i, groupPath in ipairs(self._allGroupPaths) do
		local nextGroupPath = self._allGroupPaths[i + 1]
		self._hasChildrenLookup[groupPath] = nextGroupPath and Group.IsChild(nextGroupPath, groupPath) or nil
	end
	local collapsed = self._contextTable.collapsed
	for groupPath in pairs(collapsed) do
		if groupPath == rootPath or not self._hasChildrenLookup[groupPath] then
			collapsed[groupPath] = nil
		end
	end

	for _, groupPath in ipairs(self._allGroupPaths) do
		local isShown = nil
		if self._searchStr == "" then
			local isHidden = private.IsGroupHidden(groupPath, updateTemp.hidden, collapsed)
			updateTemp.hidden[groupPath] = isHidden
			isShown = not isHidden
		else
			isShown = groupPath ~= rootPath and strmatch(strlower(Group.GetName(groupPath)), self._searchStr)
		end
		if isShown then
			tinsert(self._groupPath, groupPath)
			self._dataIndexLookup[groupPath] = #self._groupPath
		end
	end

	for _, tbl in pairs(updateTemp) do
		Table.WipeAndDeallocate(tbl)
	end

	self:_HandleGroupListUpdate()
	self:_SetNumRows(#self._groupPath)
	self:Draw()
end

function GroupTree.__protected:_HandleGroupListUpdate()
end

-- Can be overridden
function GroupTree.__protected:_SetCollapsed(groupPath, collapsed)
	self._contextTable.collapsed[groupPath] = collapsed or nil
end

-- Can be overridden
function GroupTree.__protected:_IsSelected(groupPath)
	return false
end

function GroupTree.__protected:_GetRowForGroupPath(groupPath)
	local index = groupPath and self._dataIndexLookup[groupPath]
	return index and self:_GetRow(index) or nil
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.IsGroupHidden(groupPath, hiddenLookup, collapsed)
	local parentPath = Group.GetParent(groupPath)
	while parentPath and parentPath ~= Group.GetRootPath() do
		local parentHidden = hiddenLookup[parentPath]
		if parentHidden ~= nil then
			return parentHidden or collapsed[parentPath] or false
		elseif collapsed[parentPath] then
			return true
		end
		parentPath = Group.GetParent(parentPath)
	end
	return false
end
