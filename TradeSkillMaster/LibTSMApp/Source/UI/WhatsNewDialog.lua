-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMApp = select(2, ...).LibTSMApp
local L = LibTSMApp.Locale.GetTable()
local UIElements = LibTSMApp:From("LibTSMUI"):Include("UIElements")
local Theme = LibTSMApp:From("LibTSMService"):Include("UI.Theme")
local Analytics = LibTSMApp:From("LibTSMService"):Include("Util.Analytics")
local private = {
	contentTemp = {},
}

---@class WhatsNewContentLine
---@field label string
---@field content string



-- ============================================================================
-- Element Definition
-- ============================================================================

local WhatsNewDialog = UIElements.Define("WhatsNewDialog", "DialogFrame")
WhatsNewDialog._STATE_SCHEMA = WhatsNewDialog._STATE_SCHEMA:Extend("WhatsNewDialogState")
	:AddStringField("content", "")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function WhatsNewDialog:__init()
	self.__super:__init()
	self._showTime = nil
	self._version = nil
	self._settings = nil ---@type SettingsView!
	self._settingKey = nil ---@type string!
end

function WhatsNewDialog:Acquire()
	self.__super:Acquire()

	-- Strip the patch from the version
	local versionStr = LibTSMApp.GetVersionStr()
	versionStr = strmatch(versionStr, "^v%d+%.%d+") or versionStr

	self:SetSize(650, 500)
	self:SetManager(self._childManager)
	self:SetTitle(format(L["TSM %s - What's New"], versionStr))
	for _ in self._state:WithAutoStorePaused() do
		self:AddChild(UIElements.New("BaseScrollFrame", "body")
			:AddChild(UIElements.New("Text", "content")
				:SetHeight(400)
				:SetFont("body/regular/small")
				:SetText(self._state:Publisher("content"))
			)
		)
		self:AddChild(UIElements.New("Text", "footer")
			:SetHeight(20)
			:SetMargin(0, 0, 12, 0)
			:SetFont("body/regular/x-small")
			:SetFormattedText(L["For more info, visit %s. For help, join us in Discord: %s."], Theme.GetColor("accent/main"):ColorText("blog.tradeskillmaster.com"), Theme.GetColor("accent/main"):ColorText("discord.gg/woweconomy"))
		)
	end
end

function WhatsNewDialog:Release()
	self._showTime = nil
	self._version = nil
	self._settings = nil
	self._settingKey = nil
	self.__super:Release()
end

---Configures the dialog.
---@param version number The version being displayed
---@param contentLines WhatsNewContentLine[] The content lines
---@return self
function WhatsNewDialog:Configure(version, contentLines)
	self._version = version
	self._showTime = LibTSMApp.GetTime()
	assert(not next(private.contentTemp))
	for _, line in ipairs(contentLines) do
		tinsert(private.contentTemp, Theme.GetColor("accent/main"):ColorText(line.label).." "..line.content)
	end
	self._state.content = table.concat(private.contentTemp, "\n\n")
	wipe(private.contentTemp)
	return self
end

---Sets the settings view and key for the version.
---@param settings SettingsView The settings object
---@param key string The settings key
---@return self
function WhatsNewDialog:SetSettings(settings, key)
	self._settings = settings
	self._settingKey = key
	return self
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

---@param manager UIManager<WhatsNewDialogState>
---@param state WhatsNewDialogState
function WhatsNewDialog.__protected:_ActionHandler(manager, state, action, ...)
	if action == "ACTION_CLOSE_DIALOG" then
		assert(self._version)
		self._settings[self._settingKey] = self._version
		assert(self._showTime)
		Analytics.Action("WHATS_NEW_TIME", floor((LibTSMApp.GetTime() - self._showTime) * 1000), self._version)
		self:GetBaseElement():HideDialog()
	else
		return self.__super:_ActionHandler(manager, state, action, ...)
	end
end
