-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMWoW = select(2, ...).LibTSMWoW
local AddonMessage = LibTSMWoW:Init("API.AddonMessage")
local Event = LibTSMWoW:Include("Service.Event")
local private = {
	handlers = {},
}



-- ============================================================================
-- Module Functions
-- ============================================================================

---Registers a handler for addon messages with a prefix.
---@param prefix string The prefix
---@param handler fun(text: string, chatType: string, sender: string) The handler function
function AddonMessage.RegisterHandler(prefix, handler)
	assert(not private.handlers[prefix])
	if not next(private.handlers) then
		Event.Register("CHAT_MSG_ADDON", private.HandleChatMsgAddon)
	end
	private.handlers[prefix] = handler
	C_ChatInfo.RegisterAddonMessagePrefix(prefix)
end

---Queues an addon message to be sent via ChatThrottleLib.
---@param prefix string The prefix
---@param text string The message (at most 255 bytes)
---@param chatType string The chat type
---@param target string The target
---@param priority "BULK"|"NORMAL"|"ALERT" The priority
function AddonMessage.Send(prefix, text, chatType, target, priority)
	ChatThrottleLib:SendAddonMessage(priority, prefix, text, chatType, target, prefix)
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.HandleChatMsgAddon(_, prefix, text, chatType, sender)
	local handler = private.handlers[prefix]
	if not handler then
		return
	end
	handler(text, chatType, sender)
end
