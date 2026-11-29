-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local Operation = App:From("LibTSMTypes"):Include("Operation")
local UIElements = App:From("LibTSMUI"):Include("UIElements")



-- ============================================================================
-- Element Definition
-- ============================================================================

local OperationLinkedSelectionDropdownLine = UIElements.Define("OperationLinkedSelectionDropdownLine", "OperationLinkedSettingLine")
OperationLinkedSelectionDropdownLine._STATE_SCHEMA = OperationLinkedSelectionDropdownLine._STATE_SCHEMA:Extend("OperationLinkedSelectionDropdownLineState")
	:AddDeferredUIElementField("dropdown", "SelectionDropdown")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function OperationLinkedSelectionDropdownLine:Acquire()
	self.__super:Acquire()
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("SelectionDropdown", "dropdown")
			:SetHeight(24)
			:BindElement(self._state, "dropdown")
			:SetDisabled(self._state:Publisher([[relationshipSet or disabled]]))
		)
	end
end

---Sets the operation setting to display in the dropdown.
---@param typeName string The type of the operation
---@param operationName string The name of the operation
---@param settingKey string The setting key
---@return self
function OperationLinkedSelectionDropdownLine:SetOperationSetting(typeName, operationName, settingKey)
	self.__super:SetOperationSetting(typeName, operationName, settingKey)
	local operationSettings = Operation.GetSettings(typeName, operationName)
	self._state.dropdown:SetSettingInfo(operationSettings, settingKey)
	return self
end

---Set the items to show in the dropdown dialog list.
---@param items string[] A list of items to be shown in the dropdown list
---@param itemKeys (string|number)[] A list of keys which go with the item at the corresponding index in the items list
---@return self
function OperationLinkedSelectionDropdownLine:SetItems(items, itemKeys)
	self._state.dropdown:SetItems(items, itemKeys)
	return self
end

---Configures the text shown by the element.
---@param label string The label
---@param hintText string The dropdown hint text
---@param tooltip string The tooltip
---@return self
function OperationLinkedSelectionDropdownLine:ConfigureText(label, hintText, tooltip)
	self:SetLabel(label)
	self._state.dropdown:SetHintText(hintText)
	self._state.dropdown:SetTooltip(tooltip, true)
	return self
end



-- ============================================================================
-- Protected Class Methods
-- ============================================================================

function OperationLinkedSelectionDropdownLine.__protected:_HandleRelationshipChanged()
	self.__super:_HandleRelationshipChanged()
	local selection = Operation.GetSettings(self._typeName, self._operationName)[self._settingKey] --[[@as string|number]]
	self._state.dropdown:SetSelectedItemByKey(selection, true)
end
