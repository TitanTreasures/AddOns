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

local OperationLinkedToggleYesNoLine = UIElements.Define("OperationLinkedToggleYesNoLine", "OperationLinkedSettingLine")
OperationLinkedToggleYesNoLine._STATE_SCHEMA = OperationLinkedToggleYesNoLine._STATE_SCHEMA:Extend("OperationLinkedToggleYesNoLineState")
	:AddDeferredUIElementField("toggle", "ToggleYesNo")
	:Commit()
OperationLinkedToggleYesNoLine:_AddActionScripts("OnValueChanged")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function OperationLinkedToggleYesNoLine:Acquire()
	self.__super:Acquire()
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("ToggleYesNo", "toggle")
			:SetHeight(18)
			:BindElement(self._state, "toggle")
			:SetManager(self._childManager)
			:SetDisabled(self._state:Publisher([[relationshipSet or disabled]]))
			:SetAction("OnValueChanged", "ACTION_VALUE_CHANGED")
		)
	end
end

---Sets the operation setting to display in the toggle.
---@param typeName string The type of the operation
---@param operationName string The name of the operation
---@param settingKey string The setting key
---@return self
function OperationLinkedToggleYesNoLine:SetOperationSetting(typeName, operationName, settingKey)
	self.__super:SetOperationSetting(typeName, operationName, settingKey)
	self._state.toggle:SetSettingInfo(Operation.GetSettings(typeName, operationName), settingKey)
	return self
end

---Configures the text shown by the element.
---@param label string The label
---@param tooltip string The tooltip
---@return self
function OperationLinkedToggleYesNoLine:ConfigureText(label, tooltip)
	self:SetLabel(label)
	self._state.toggle:SetTooltip(tooltip, true)
	return self
end



-- ============================================================================
-- Protected Class Methods
-- ============================================================================

---@param state OperationLinkedToggleYesNoLineState
function OperationLinkedToggleYesNoLine.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_VALUE_CHANGED" then
		local value = ...
		self:_SendActionScript("OnValueChanged", value)
	else
		return self.__super:_ActionHandler(manager, state, action, ...)
	end
end

function OperationLinkedToggleYesNoLine.__protected:_HandleRelationshipChanged()
	self.__super:_HandleRelationshipChanged()
	self._state.toggle:SetValue(Operation.GetSettings(self._typeName, self._operationName)[self._settingKey] --[[@as boolean]])
end
