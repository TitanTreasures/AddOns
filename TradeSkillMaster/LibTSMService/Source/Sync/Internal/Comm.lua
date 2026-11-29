-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMService = select(2, ...).LibTSMService
local Comm = LibTSMService:InitInternal("Sync.Comm")
local Constants = LibTSMService:Include("Sync.Constants")
local ChatMessage = LibTSMService:Include("UI.ChatMessage")
local Encoder = LibTSMService:From("LibTSMUtil"):IncludeClassType("Encoder")
local Table = LibTSMService:From("LibTSMUtil"):Include("Lua.Table")
local Log = LibTSMService:From("LibTSMUtil"):Include("Util.Log")
local AddonMessage = LibTSMService:From("LibTSMWoW"):Include("API.AddonMessage")
local CombatLockdown = LibTSMService:From("LibTSMWoW"):Include("Service.CombatLockdown")
local ChatEvent = LibTSMService:From("LibTSMWoW"):Include("Service.ChatEvent")
local ClientInfo = LibTSMService:From("LibTSMWoW"):Include("Util.ClientInfo")
local private = {
	encoder = nil,
	localAccountKey = nil,
	svCopyError = nil,
	ownerAccountKeyFunc = nil,
	svCopyErrorTime = 0,
	disconnectFunc = nil,
	handler = {},
	lastSendTime = {},
	versionStr = Constants.VERSION.."_"..ClientInfo.GetLocale(),
	nextMessageId = 0,
	pendingParts = {},
	pendingNumParts = {},
	pendingNumReceived = {},
	pendingUpdateTime = {},
	freeParts = {},
}
local PREFIX = "TSMSyncData"
local PLAYER_NOT_FOUND_WINDOW = 10
local MAX_CHUNK_LENGTH = 255
local HEADER_LENGTH = 6
local CHUNK_DATA_LENGTH = MAX_CHUNK_LENGTH - HEADER_LENGTH
local MAX_HEADER_VALUE = 255 * 255 - 1
local PENDING_TIMEOUT = 60



-- ============================================================================
-- Module Loading
-- ============================================================================

Comm:OnModuleLoad(function()
	private.encoder = Encoder.Create()
		:SetEncodingType("ADDON")
		:SetSerializationType("FAST")
	private.nextMessageId = random(0, MAX_HEADER_VALUE)
	AddonMessage.RegisterHandler(PREFIX, private.HandleAddonMessage)
end)



-- ============================================================================
-- Module Functions
-- ============================================================================

---Loads the comm code.
---@param localAccountKey string The local account key
---@param svCopyError string The localized error to show if we detect the SV have been copied
---@param ownerAccountKeyFunc fun(character: string): string? A function to look up the owner account key for a character
function Comm.Load(localAccountKey, svCopyError, ownerAccountKeyFunc)
	private.localAccountKey = localAccountKey
	private.svCopyError = svCopyError
	private.ownerAccountKeyFunc = ownerAccountKeyFunc
	if LibTSMService.IsForever() then
		ChatEvent.SetPlayerNotFoundFilter(private.IsRecentTarget)
	end
end

---Sets the function to call to force a character to be disconnected.
---@param func fun(character: string) The function
function Comm.SetDisconnectFunction(func)
	private.disconnectFunc = func
end

---Registers a handler function for a data type.
---@param dataType string The data type (value of `Constants.DATA_TYPES`)
---@param handler fun(sourceAccount: string, sourceCharacter: string, data: any) The handler function
function Comm.RegisterHandler(dataType, handler)
	assert(Table.KeyByValue(Constants.DATA_TYPES, dataType) ~= nil)
	assert(not private.handler[dataType])
	private.handler[dataType] = handler
end

---Sends data to a target character and returns the number of bytes sent.
---@param dataType string The data type (value of `Constants.DATA_TYPES`)
---@param targetCharacter string The character to send to
---@param data? any The data to send
---@return number
function Comm.SendData(dataType, targetCharacter, data)
	assert(type(dataType) == "string" and #dataType == 1)
	local packet = private.encoder:Serialize(private.versionStr, dataType, private.localAccountKey, data)
	local numParts = ceil(#packet / CHUNK_DATA_LENGTH)
	assert(numParts <= MAX_HEADER_VALUE)
	private.nextMessageId = (private.nextMessageId + 1) % (MAX_HEADER_VALUE + 1)
	local messageIdStr = private.EncodeHeaderValue(private.nextMessageId)
	local numPartsStr = private.EncodeHeaderValue(numParts)
	-- Give heartbeats and rpc preambles a higher priority
	local priority = (dataType == Constants.DATA_TYPES.HEARTBEAT or dataType == Constants.DATA_TYPES.RPC_PREAMBLE) and "ALERT" or "NORMAL"
	-- Send the message
	for part = 1, numParts do
		local startIndex = (part - 1) * CHUNK_DATA_LENGTH + 1
		local chunk = messageIdStr..private.EncodeHeaderValue(part)..numPartsStr..strsub(packet, startIndex, startIndex + CHUNK_DATA_LENGTH - 1)
		AddonMessage.Send(PREFIX, chunk, "WHISPER", targetCharacter, priority)
	end
	private.lastSendTime[strlower(targetCharacter)] = LibTSMService.GetTime()
	return #packet + numParts * HEADER_LENGTH
end

---Shows the SV copy error in chat.
function Comm.ShowSVCopyError()
	if LibTSMService.GetTime() - private.svCopyErrorTime < 60 then
		return
	end
	private.svCopyErrorTime = LibTSMService.GetTime()
	ChatMessage.PrintfUser(private.svCopyError)
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.IsRecentTarget(character)
	local sendTime = private.lastSendTime[strlower(character)]
	return sendTime and LibTSMService.GetTime() - sendTime <= PLAYER_NOT_FOUND_WINDOW or false
end

function private.EncodeHeaderValue(value)
	return strchar(floor(value / 255) + 1, value % 255 + 1)
end

function private.DecodeHeaderValue(chunk, index)
	local high, low = strbyte(chunk, index, index + 1)
	return (high - 1) * 255 + low - 1
end

function private.HandleAddonMessage(chunk, _, sourceCharacter)
	local packet = private.AddReceivedChunk(chunk, sourceCharacter)
	if packet then
		private.ProcessReceivedPacket(packet, sourceCharacter)
	end
end

function private.AddReceivedChunk(chunk, sourceCharacter)
	if #chunk <= HEADER_LENGTH then
		Log.Err("Invalid chunk")
		return nil
	end
	local part = private.DecodeHeaderValue(chunk, 3)
	local numParts = private.DecodeHeaderValue(chunk, 5)
	if part < 1 or part > numParts then
		Log.Err("Invalid chunk")
		return nil
	end
	local data = strsub(chunk, HEADER_LENGTH + 1)
	if numParts == 1 then
		return data
	end

	local currentTime = LibTSMService.GetTime()
	for key, updateTime in pairs(private.pendingUpdateTime) do
		if currentTime - updateTime > PENDING_TIMEOUT then
			Log.Warn("Dropping incomplete packet")
			private.ClearPending(key)
		end
	end

	local key = sourceCharacter..strsub(chunk, 1, 2)
	if private.pendingParts[key] and private.pendingNumParts[key] ~= numParts then
		private.ClearPending(key)
	end
	if not private.pendingParts[key] then
		private.pendingParts[key] = tremove(private.freeParts) or {}
		private.pendingNumParts[key] = numParts
		private.pendingNumReceived[key] = 0
	end
	private.pendingUpdateTime[key] = currentTime
	local parts = private.pendingParts[key]
	if not parts[part] then
		parts[part] = data
		private.pendingNumReceived[key] = private.pendingNumReceived[key] + 1
	end
	if private.pendingNumReceived[key] < numParts then
		return nil
	end
	local packet = table.concat(parts)
	private.ClearPending(key)
	return packet
end

function private.ClearPending(key)
	local parts = private.pendingParts[key]
	wipe(parts)
	tinsert(private.freeParts, parts)
	private.pendingParts[key] = nil
	private.pendingNumParts[key] = nil
	private.pendingNumReceived[key] = nil
	private.pendingUpdateTime[key] = nil
end

function private.ProcessReceivedPacket(msg, sourceCharacter)
	-- Remove realm name from source player
	sourceCharacter = strsplit("-", sourceCharacter)
	sourceCharacter = strtrim(sourceCharacter)
	local sourceCharacterAccountKey = private.ownerAccountKeyFunc(sourceCharacter)
	if sourceCharacterAccountKey and sourceCharacterAccountKey == private.localAccountKey then
		Log.Err("We own the source character")
		Comm.ShowSVCopyError()
		return
	end

	if CombatLockdown.IsActive() then
		-- In combat, so drop the connection
		private.disconnectFunc(sourceCharacter)
		return
	end

	-- Decode and decompress
	local success, versionStr, dataType, sourceAccount, data = private.encoder:Deserialize(msg)
	if not success then
		Log.Err("Invalid packet")
		return
	end

	-- Validate the packet
	if versionStr ~= private.versionStr or type(dataType) ~= "string" or #dataType ~= 1 or not sourceAccount then
		Log.Info("Invalid message received")
		return
	elseif sourceAccount == private.localAccountKey then
		Log.Err("We are the source account (SV copy)")
		Comm.ShowSVCopyError()
		return
	elseif sourceCharacterAccountKey and sourceCharacterAccountKey ~= sourceAccount then
		-- The source player now belongs to a different account than what we expect
		Log.Err("Unexpected source account")
		Comm.ShowSVCopyError()
		return
	end

	if private.handler[dataType] then
		private.handler[dataType](sourceAccount, sourceCharacter, data)
	else
		Log.Info("Received unhandled message of type: "..strbyte(dataType))
	end
end
