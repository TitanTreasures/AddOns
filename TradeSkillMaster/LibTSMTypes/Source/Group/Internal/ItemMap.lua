-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMTypes = select(2, ...).LibTSMTypes
local GroupItemMap = LibTSMTypes:DefineInternalClassType("GroupItemMap")
local ItemString = LibTSMTypes:Include("Item.ItemString")



-- ============================================================================
-- Static Class Functions
-- ============================================================================

---Creates a new group item map.
---@param inGroupFunc fun(itemString: string): boolean Function that checks if an item exists in a group
---@return GroupItemMap
function GroupItemMap.__static.New(inGroupFunc)
	return GroupItemMap(inGroupFunc)
end

---Gets the base item string map.
---@return SmartMap
function GroupItemMap.__static.GetBaseItemMap()
	return ItemString.GetBaseMap()
end

---Sanitizes an item string.
---@param itemString string The item string
---@return string?
function GroupItemMap.__static.SanitizeItemString(itemString)
	return ItemString.Get(itemString)
end



-- ============================================================================
-- Meta Class Methods
-- ============================================================================

function GroupItemMap.__private:__init(inGroupFunc)
	self._inGroupFunc = inGroupFunc
	self._map = {} ---@type table<string,string>
	self._firstVariant = {} ---@type table<string,string>
	self._nextVariant = {} ---@type table<string,string|false>
end



-- ============================================================================
-- Public Class Methods
-- ============================================================================

---Invalidates the map.
function GroupItemMap:Invalidate()
	wipe(self._map)
	wipe(self._firstVariant)
	wipe(self._nextVariant)
end

---Translates an itemString based on what's grouped.
---@param itemString string The item string
---@return string
function GroupItemMap:Translate(itemString)
	local mappedItemString = self._map[itemString]
	if not mappedItemString then
		mappedItemString = self:_MapFunction(itemString)
		self._map[itemString] = mappedItemString
	end
	return mappedItemString
end

---Handles the value changing for a given item string.
---@param itemString string The item string
function GroupItemMap:ValueChanged(itemString)
	self._map[itemString] = nil
	local baseItemString = ItemString.GetBaseFast(itemString)
	if itemString == baseItemString then
		-- This is a base item string, so need to also update all other items whose base item is equal to this item
		local mapItemString = self._firstVariant[itemString]
		while mapItemString do
			self._map[mapItemString] = nil
			mapItemString = self._nextVariant[mapItemString]
		end
	elseif itemString == ItemString.ToLevel(itemString) then
		-- This is a level item string, so need to also update all other items whose level item is equal to this item
		local mapItemString = self._firstVariant[baseItemString]
		while mapItemString do
			if ItemString.ToLevel(mapItemString) == itemString then
				self._map[mapItemString] = nil
			end
			mapItemString = self._nextVariant[mapItemString]
		end
	end
end

---Handles the value changing for the specified items.
---@param changedItems table<string,boolean> The items which changed
function GroupItemMap:ValuesChanged(changedItems)
	for itemString in pairs(self._map) do
		if changedItems[itemString] or changedItems[ItemString.GetBaseFast(itemString)] or changedItems[ItemString.ToLevel(itemString)] then
			self._map[itemString] = nil
		end
	end
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

function GroupItemMap.__private:_MapFunction(itemString)
	local baseItemString = ItemString.GetBaseFast(itemString)
	if itemString ~= baseItemString and self._nextVariant[itemString] == nil then
		self._nextVariant[itemString] = self._firstVariant[baseItemString] or false
		self._firstVariant[baseItemString] = itemString
	end

	-- Check if the specific itemString is in a group
	if self._inGroupFunc(itemString) then
		return itemString
	end

	-- Check if the level itemString is in a group
	local levelItemString = ItemString.ToLevel(itemString)
	if self._inGroupFunc(levelItemString) then
		return levelItemString
	end

	-- Check if the base itemString is in a group
	if self._inGroupFunc(baseItemString) then
		return baseItemString
	end

	-- Return the original itemString
	return itemString
end
