-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMUI = select(2, ...).LibTSMUI
local ComponentRegistry = LibTSMUI:Include("ComponentRegistry")
local UIElements = LibTSMUI:Include("UIElements")
local TITLE_SIDE_WIDTH = 20

---@event DialogFrameAction
---| "ACTION_CLOSE_DIALOG"



-- ============================================================================
-- Element Definition
-- ============================================================================

local DialogFrame = ComponentRegistry.Define("DialogFrame", "BaseFrame")
DialogFrame._STATE_SCHEMA = DialogFrame._STATE_SCHEMA:Extend("DialogFrameState")
	:AddDeferredUIElementField("titleElement", "Text")
	:AddStringField("titleText", "")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function DialogFrame:__init()
	self.__super:__init()
	self._titleWidth = 0
	self._childManager = self:_CreateUIManager(self:__closure("_ActionHandler"))
end

function DialogFrame:Acquire()
	self.__super:Acquire()
	self:SetLayout("VERTICAL")
	self:SetPadding(12)
	self:SetRoundedBackgroundColor("container/low")
	self:SetBorderColor("outline/variant")
	self:SetMouseEnabled(true)
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("BaseFrame", "titleRow")
			:SetLayout("HORIZONTAL")
			:SetHeight(24)
			:SetMargin(0, 0, -4, 8)
			:SetManager(self._childManager)
			:SetShown(self._state:Publisher("titleText"):ToBooleanNotEquals(""))
			:AddChild(UIElements.New("Spacer", "spacer")
				:SetWidth(TITLE_SIDE_WIDTH)
			)
			:AddChild(UIElements.New("Text", "title")
				:SetFont("body/bold/p")
				:SetJustifyH("CENTER")
				:SetText(self._state:Publisher("titleText"))
				:BindElement(self._state, "titleElement")
			)
			:AddChild(UIElements.New("BaseButton", "closeBtn")
				:SetMargin(0, -4, 0, 0)
				:SetBackgroundAndSize("iconPack.24x24/Close/Default")
				:SetAction("OnClick", "ACTION_CLOSE_DIALOG")
			)
		)
	end
	self._state:Publisher("titleText")
		:CallFunction(self:__closure("_HandleTitleChanged"))
end

function DialogFrame:Release()
	self._titleWidth = 0
	self.__super:Release()
end

---Sets the title, which shows the title row with a close button when not empty and keeps the dialog at least as wide as the title.
---@param value string|ReactivePublisherSchemaBase The title or a publisher
---@return self
function DialogFrame:SetTitle(value)
	if type(value) == "string" then
		self._state.titleText = value
	else
		self:_MethodPublisher(value, "SetTitle")
	end
	return self
end



-- ============================================================================
-- Protected/Private Class Methods
-- ============================================================================

function DialogFrame:_GetMinimumDimension(dimension)
	local result, canExpand = self.__super:_GetMinimumDimension(dimension)
	if dimension == "WIDTH" then
		result = max(result, self:_GetTitleWidth())
	end
	return result, canExpand
end

function DialogFrame:_SetDimension(dimension, value)
	if dimension == "WIDTH" then
		self._titleWidth = self:_GetTitleWidth()
		value = max(value, self._titleWidth)
	end
	self.__super:_SetDimension(dimension, value)
end

---@param manager UIManager<DialogFrameState>
---@param state DialogFrameState
---@param action DialogFrameAction
---@param ... params<DialogFrameAction>
function DialogFrame.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_CLOSE_DIALOG" then
		self:GetBaseElement():HideDialog()
	else
		error("Unknown action: "..tostring(action))
	end
end

function DialogFrame.__private:_GetTitleWidth()
	if self._state.titleText == "" then
		return 0
	end
	return ceil(self._state.titleElement:GetStringWidth()) + TITLE_SIDE_WIDTH * 2 + self:_GetPadding("LEFT") + self:_GetPadding("RIGHT")
end

function DialogFrame.__private:_HandleTitleChanged()
	if not self:IsVisible() then
		return
	end
	local titleWidth = self:_GetTitleWidth()
	if titleWidth ~= self._titleWidth and max(titleWidth, self._titleWidth) > (self._state.width or 0) then
		self:Draw()
	end
end
