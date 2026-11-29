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

local ThemeImportDialog = UIElements.Define("ThemeImportDialog", "DialogFrame")
ThemeImportDialog._STATE_SCHEMA = ThemeImportDialog._STATE_SCHEMA:Extend("ThemeImportDialogState")
	:AddStringField("value", "")
	:Commit()
ThemeImportDialog:_AddActionScripts("OnImport")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function ThemeImportDialog:Acquire()
	self.__super:Acquire()
	self:SetSize(540, 250)
	self:AddAnchor("CENTER")
	self:SetTitle(L["Import Theme"])
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("Text", "desc")
			:SetHeight(40)
			:SetMargin(0, 0, 0, 12)
			:SetFont("body/regular/x-small")
			:SetText(L["You can import custom themes by pasting an import string into the box below."])
		)
		self:AddChild(UIElements.New("Text", "text")
			:SetHeight(20)
			:SetMargin(0, 0, 0, 8)
			:SetFont("body/medium/small")
			:SetText(L["Import String"])
		)
		self:AddChild(UIElements.New("MultiLineInput", "input")
			:SetMargin(0, 0, 0, 12)
			:SetFocused(true)
			:SetPasteMode()
			:MirrorValueState(self._state, "value")
			:SetManager(self._childManager)
			:SetAction("OnValueChanged", "ACTION_IMPORT_VALUE")
		)
	end
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

---@param manager UIManager<ThemeImportDialogState>
---@param state ThemeImportDialogState
function ThemeImportDialog.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_IMPORT_VALUE" then
		local value = strtrim(state.value)
		self:_SendActionScript("OnImport", value)
		self:GetBaseElement():HideDialog()
	else
		return self.__super:_ActionHandler(manager, state, action, ...)
	end
end
