-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local L = App.Locale.GetTable()
local CraftString = App:From("LibTSMTypes"):Include("Crafting.CraftString")
local Profession = App:From("LibTSMService"):Include("Profession")
local Crafting = App:From("LibTSMService"):Include("Crafting")
local UIElements = App:From("LibTSMUI"):Include("UIElements")



-- ============================================================================
-- Element Definition
-- ============================================================================

local CraftTierDialog = UIElements.Define("CraftTierDialog", "DialogFrame")
CraftTierDialog._STATE_SCHEMA = CraftTierDialog._STATE_SCHEMA:Extend("CraftTierDialogState")
	:AddDeferredUIElementField("innerFrame", "BaseFrame")
	:AddBooleanField("hasCraftString", false)
	:Commit()
CraftTierDialog:_AddActionScripts("OnQualityChanged")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function CraftTierDialog:Acquire()
	self.__super:Acquire()
	self
		:SetSize(268, 132)
		:SetTitle(L["Select Tier"])
		:AddChild(UIElements.New("BaseFrame", "options")
			:SetLayout("HORIZONTAL")
			:SetHeight(80)
			:SetManager(self._childManager)
			:AddChild(UIElements.New("Spacer", "leftSpacer"))
			:AddChild(UIElements.New("BaseFrame", "inner")
				:SetLayout("HORIZONTAL")
				:SetHeight(80)
				:BindElement(self._state, "innerFrame")
			)
			:AddChild(UIElements.New("Spacer", "rightSpacer"))
		)
end

---Sets the craft string which options should be displayed for.
---@param craftString string The craft string
function CraftTierDialog:SetCraftString(craftString)
	assert(not self._state.hasCraftString)
	self._state.hasCraftString = true
	local selectedQuality = CraftString.GetQuality(craftString)
	local foundSelectedQuality = false
	local numOptions = 0
	for quality, qualityCraftString in Profession.QualityIterator(CraftString.GetSpellId(craftString)) do
		local isSelected = quality == selectedQuality
		foundSelectedQuality = foundSelectedQuality or isSelected
		local cost, _, profit, concentration = Crafting.GetCostsByCraftString(qualityCraftString)
		self._state.innerFrame:AddChild(UIElements.New("CraftTierButton", "button_"..quality)
			:SetSize(120, 80)
			:SetMargin(0, 4, 0, 0)
			:SetCraftString(qualityCraftString, concentration or 0)
			:SetPrices(cost, profit)
			:SetSelected(isSelected)
			:SetAction("OnClick", "ACTION_UPDATE_QUALITY")
		)
		numOptions = numOptions + 1
	end
	self:SetWidth(max(numOptions, 2) * 124 + 20)
	return self
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

---@param manager UIManager<CraftTierDialogState>
---@param state CraftTierDialogState
function CraftTierDialog.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_UPDATE_QUALITY" then
		local craftString, concentration = ...
		self:_SendActionScript("OnQualityChanged", craftString, concentration)
		return manager:ProcessAction("ACTION_CLOSE_DIALOG")
	else
		return self.__super:_ActionHandler(manager, state, action, ...)
	end
end
