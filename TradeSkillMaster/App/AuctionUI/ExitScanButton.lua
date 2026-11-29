-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local App = select(2, ...).App
local L = App.Locale.GetTable()
local TextureAtlas = App:From("LibTSMService"):Include("UI.TextureAtlas")
local UIElements = App:From("LibTSMUI"):Include("UIElements")



-- ============================================================================
-- Element Definition
-- ============================================================================

local ExitScanButton = UIElements.Define("ExitScanButton", "SmallTertiaryActionButton")



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function ExitScanButton:Acquire()
	self.__super:Acquire()
	self:SetWidth(108)
	self:SetText(TextureAtlas.GetTextureLink(TextureAtlas.GetColoredKey(TextureAtlas.GetFlippedHorizontallyKey("iconPack.14x14/Chevron/Right"), "accent/main"))..L["Exit Scan"])
end
