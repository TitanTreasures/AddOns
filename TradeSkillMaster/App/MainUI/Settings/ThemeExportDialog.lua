-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local L = App.Locale.GetTable()
local UIElements = App:From("LibTSMUI"):Include("UIElements")



-- ============================================================================
-- Element Definition
-- ============================================================================

local ThemeExportDialog = UIElements.Define("ThemeExportDialog", "DialogFrame")
ThemeExportDialog._STATE_SCHEMA = ThemeExportDialog._STATE_SCHEMA:Extend("ThemeExportDialogState")
	:AddDeferredUIElementField("input", "MultiLineInput")
	:AddStringField("value", "")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function ThemeExportDialog:Acquire()
	self.__super:Acquire()
	self:SetSize(540, 250)
	self:AddAnchor("CENTER")
	self:SetTitle(L["Export Custom Theme"])
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("Text", "desc")
			:SetHeight(20)
			:SetMargin(0, 0, 0, 12)
			:SetFont("body/regular/x-small")
			:SetText(L["You can use the export string below to share this custom theme with others."])
		)
		self:AddChild(UIElements.New("Text", "heading")
			:SetMargin(0, 0, 0, 8)
			:SetHeight(20)
			:SetFont("body/medium/small")
			:SetText(L["Export String"])
		)
		self:AddChild(UIElements.New("MultiLineInput", "input")
			:BindElement(self._state, "input")
			:SetManager(self._childManager)
			:SetValue(self._state:Publisher("value"))
			:SetAction("OnValueChanged", "ACTION_ENTER_PRESSED")
		)
	end
end

---Sets the export string to display.
---@param value string The export string
---@return self
function ThemeExportDialog:SetValue(value)
	self._state.value = value
	return self
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

---@param manager UIManager<ThemeExportDialogState>
---@param state ThemeExportDialogState
function ThemeExportDialog.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_ENTER_PRESSED" then
		state.input
			:SetValue(self._state.value)
			:Draw()
	else
		return self.__super:_ActionHandler(manager, state, action, ...)
	end
end
