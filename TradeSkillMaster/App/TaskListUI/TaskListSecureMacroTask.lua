-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local UIElements = App:From("LibTSMUI"):Include("UIElements")



-- ============================================================================
-- Element Definition
-- ============================================================================

local TaskListSecureMacroTask = UIElements.Define("TaskListSecureMacroTask", "TaskListTask")
TaskListSecureMacroTask._STATE_SCHEMA = TaskListSecureMacroTask._STATE_SCHEMA:Extend("TaskListSecureMacroTaskState")
	:AddDeferredUIElementField("button", "SecureMacroActionButton")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

---Configures the task element.
---@param task Task The task
---@param contextTable table<string,boolean> The context table to store the collapsed state
---@return self
function TaskListSecureMacroTask:Configure(task, contextTable)
	self.__super:Configure(task, contextTable)
	self._state.button:SetMacroText(task:GetSecureMacroText())
	return self
end



-- ============================================================================
-- Protected Class Methods
-- ============================================================================

---@return ActionButton
function TaskListSecureMacroTask.__protected:_CreateTaskButton()
	return UIElements.New("SecureMacroActionButton", "button")
		:BindElement(self._state, "button")
end
