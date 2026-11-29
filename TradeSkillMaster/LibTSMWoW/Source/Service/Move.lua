-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMWoW = select(2, ...).LibTSMWoW
local Move = LibTSMWoW:Init("Service.Move")
local CombatLockdown = LibTSMWoW:Include("Service.CombatLockdown")
local private = {
	combatLockdownPublisher = nil, ---@diagnostic disable-line: tsm-private
	isOffScreen = {},
	restorePoint = {},
	restoreScale = {},
	ignoreSetPoint = {},
	pointHooked = {},
	pendingRestore = {},
	pendingOffScreen = {},
}
local OFF_SCREEN_SCALE = 0.001
local DEFAULT_POINTS = {
	["ProfessionsFrame"] = {
		anchor = "TOPLEFT",
		parent = "UIParent",
		relAnchor = "TOPLEFT",
		x = 15,
		y = -116,
	},
	["TradeSkillFrame"] = {
		anchor = "TOPLEFT",
		parent = "UIParent",
		relAnchor = "TOPLEFT",
		x = 0,
		y = -104,
	},
	["CraftFrame"] = {
		anchor = "TOPLEFT",
		parent = "UIParent",
		relAnchor = "TOPLEFT",
		x = 0,
		y = -104,
	},
	["AuctionHouseFrame"] = {
		anchor = "TOPLEFT",
		parent = "UIParent",
		relAnchor = "TOPLEFT",
		x = 36,
		y = -116,
	},
	["MerchantFrame"] = {
		anchor = "TOPLEFT",
		parent = "UIParent",
		relAnchor = "TOPLEFT",
		x = 16,
		y = -116,
	},
}
local SCALED_DOWN_FRAMES = {
	["AuctionHouseFrame"] = true,
}
local COMBAT_LOCKED_FRAMES = {
	["ProfessionsFrame"] = true,
}



-- ============================================================================
-- Module Loading
-- ============================================================================

Move:OnModuleLoad(function()
	private.combatLockdownPublisher = CombatLockdown.GetPublisher()
		:CallFunction(private.HandleCombatLockdownChange)
		:Stored()
end)



-- ============================================================================
-- Module Functions
-- ============================================================================

---Returns whether or not the default UI frame is currently locked from being moved.
---@param defaultFrame Frame
---@return boolean
function Move.IsDefaultUILocked(defaultFrame)
	return LibTSMWoW.IsForever() and COMBAT_LOCKED_FRAMES[defaultFrame:GetName()] and CombatLockdown.IsActive() or false
end

---Moves the default UI off the screen.
---@param defaultFrame Frame
function Move.SetDefaultUIOffScreen(defaultFrame)
	if Move.IsDefaultUILocked(defaultFrame) then
		return
	end
	private.pendingRestore[defaultFrame] = nil
	private.pendingOffScreen[defaultFrame] = nil
	if not private.isOffScreen[defaultFrame] then
		private.isOffScreen[defaultFrame] = true
		private.SaveRestorePoint(defaultFrame)
		if SCALED_DOWN_FRAMES[defaultFrame:GetName()] then
			private.restoreScale[defaultFrame] = defaultFrame:GetScale()
		end
	end
	if not private.pointHooked[defaultFrame] then
		hooksecurefunc(defaultFrame, "SetPoint", private.SetPointHook)
		private.pointHooked[defaultFrame] = true
	end
	private.MoveOffScreen(defaultFrame)
end

---Restores the default UI to the point the default UI last gave it, deferring until the default UI is no longer locked
---if needed.
---@param defaultFrame Frame
function Move.RestoreDefaultUI(defaultFrame)
	if Move.IsDefaultUILocked(defaultFrame) then
		private.pendingRestore[defaultFrame] = true
		return
	end
	private.pendingRestore[defaultFrame] = nil
	private.pendingOffScreen[defaultFrame] = nil
	if not private.isOffScreen[defaultFrame] then
		return
	end
	private.isOffScreen[defaultFrame] = nil
	if private.restoreScale[defaultFrame] then
		defaultFrame:SetScale(private.restoreScale[defaultFrame])
		private.restoreScale[defaultFrame] = nil
	end
	local restorePoint = private.restorePoint[defaultFrame]
	if restorePoint.point then
		local scale = defaultFrame:GetScale()
		defaultFrame:ClearAllPoints()
		defaultFrame:SetPoint(restorePoint.point, restorePoint.relativeTo, restorePoint.relativePoint, restorePoint.x / scale, restorePoint.y / scale)
	end
end



-- ============================================================================
-- Private Helper Functions
-- ============================================================================

function private.HandleCombatLockdownChange(inCombat)
	if inCombat then
		return
	end
	for defaultFrame in pairs(private.pendingRestore) do
		Move.RestoreDefaultUI(defaultFrame)
	end
	for defaultFrame in pairs(private.pendingOffScreen) do
		private.pendingOffScreen[defaultFrame] = nil
		private.MoveOffScreen(defaultFrame)
	end
end

function private.SaveRestorePoint(frame)
	local restorePoint = private.restorePoint[frame]
	if not restorePoint then
		restorePoint = {}
		private.restorePoint[frame] = restorePoint
	end
	local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
	local scale = frame:GetScale()
	local defaultPoint = DEFAULT_POINTS[frame:GetName()]
	if not point and defaultPoint then
		point, relativeTo, relativePoint, x, y = defaultPoint.anchor, defaultPoint.parent, defaultPoint.relAnchor, defaultPoint.x, defaultPoint.y
		scale = 1
	end
	restorePoint.point = point
	restorePoint.relativeTo = relativeTo
	restorePoint.relativePoint = relativePoint
	restorePoint.x = point and x * scale
	restorePoint.y = point and y * scale
end

function private.MoveOffScreen(frame)
	private.ignoreSetPoint[frame] = true
	if private.restoreScale[frame] then
		frame:SetScale(OFF_SCREEN_SCALE)
	end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100000, 100000)
	private.ignoreSetPoint[frame] = nil
end

function private.SetPointHook(frame)
	if private.ignoreSetPoint[frame] or not private.isOffScreen[frame] then
		return
	end
	private.SaveRestorePoint(frame)
	if Move.IsDefaultUILocked(frame) then
		private.pendingOffScreen[frame] = true
		return
	end
	private.MoveOffScreen(frame)
end
