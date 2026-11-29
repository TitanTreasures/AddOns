	-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMApp = select(2, ...).LibTSMApp
local UIElements = LibTSMApp:From("LibTSMUI"):Include("UIElements")
local GlobalStrings = LibTSMApp:From("LibTSMWoW"):Include("Util.GlobalStrings")



-- ============================================================================
-- Element Definition
-- ============================================================================

local InfoPopupDialog = UIElements.Define("InfoPopupDialog", "PopupDialog")
InfoPopupDialog._STATE_SCHEMA = InfoPopupDialog._STATE_SCHEMA:Extend("InfoPopupDialogState")
	:AddDeferredUIElementField("confirmButton", "ActionButton")
	:AddStringField("buttonText", GlobalStrings.Get("OKAY"))
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function InfoPopupDialog:Acquire()
	self.__super:Acquire()
	for _ in self._state:WithAutoStorePaused() do
		self._state.buttonsFrame
			:AddChild(UIElements.New("Spacer", "spacer"))
			:AddChild(UIElements.New("SmallPrimaryActionButton", "confirmBtn")
				:SetWidth(150)
				:BindElement(self._state, "confirmButton")
				:SetText(self._state:Publisher("buttonText"))
				:SetAction("OnClick", "ACTION_CLOSE")
			)
			:AddChild(UIElements.New("Spacer", "spacer"))
	end
end
