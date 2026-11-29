-- ------------------------------------------------------------------------------ --
--                                TradeSkillMaster                                --
--                          https://tradeskillmaster.com                          --
--    All Rights Reserved - Detailed license information included with addon.     --
-- ------------------------------------------------------------------------------ --

local LibTSMUI = select(2, ...).LibTSMUI
local ComponentRegistry = LibTSMUI:Include("ComponentRegistry")
local Table = LibTSMUI:From("LibTSMUtil"):Include("Lua.Table")
local Theme = LibTSMUI:From("LibTSMService"):Include("UI.Theme")
local private = {
	layoutTemp = {
		expandChildren = {},
		preferredChildren = {},
	},
}
---@alias FrameLayout
---|'"NONE"'
---|'"HORIZONTAL"'
---|'"VERTICAL"'
---|'"FLOW"'
---|'"FILL"'
local VALID_LAYOUTS = {
	NONE = true,
	HORIZONTAL = true,
	VERTICAL = true,
	FLOW = true,
	FILL = true,
}
local LAYOUT_CONTEXT = {
	VERTICAL = {
		primaryDimension = "HEIGHT",
		secondaryDimension = "WIDTH",
		sides = { primary = { "TOP", "BOTTOM" }, secondary = { "LEFT", "RIGHT" } },
	},
	HORIZONTAL = {
		primaryDimension = "WIDTH",
		secondaryDimension = "HEIGHT",
		sides = { primary = { "LEFT", "RIGHT" }, secondary = { "TOP", "BOTTOM" } },
	},
}
local ROUNDED_CORNER_RADIUS = 4



-- ============================================================================
-- Element Definition
-- ============================================================================

local BaseFrame = ComponentRegistry.Define("BaseFrame", "Container")
BaseFrame._STATE_SCHEMA = BaseFrame._STATE_SCHEMA:Extend("BaseFrameState")
	:AddOptionalStringField("backgroundColor", Theme.IsValidColor)
	:AddOptionalStringField("borderColor", Theme.IsValidColor)
	:AddOptionalNumberField("borderSize")
	:AddBooleanField("roundedCorners", false)
	:AddStringField("roundedCornerSet", "ALL")
	:AddNumberField("cornerRadius", ROUNDED_CORNER_RADIUS)
	:AddNumberField("spacing", 0)
	:AddOptionalStringField("strata")
	:Commit()



-- ============================================================================
-- Public Class Methods
-- ============================================================================

function BaseFrame:__init()
	local frame = self:_CreateFrame()
	self._frame = frame
	self.__super:__init(frame)

	self._layout = "NONE"
	self._expandWidth = false
	self._scale = 1

	local backgroundColorPublisher = self._state:Publisher("backgroundColor")
		:Share()
	local borderColorPublisher = self._state:Publisher("borderColor")
		:Share()
	local cornerRadiusPublisher = self._state:Publisher([[roundedCorners and cornerRadius or 0]])
		:Share()
	local roundedCornerSetPublisher = self._state:Publisher("roundedCornerSet")
		:Share()

	self._frame:TSMSetFrameStrata(self._state:Publisher("strata"):IgnoreNil())

	self._borderRectangle = self:_CreateRectangle()
	self._borderRectangle:SetShown(borderColorPublisher:ToBooleanNotEquals(nil):IgnoreDuplicates())
	self._borderRectangle:SubscribeColor(borderColorPublisher:IgnoreNil())
	self._borderRectangle:SetCornerRadius(cornerRadiusPublisher)
	self._borderRectangle:SetRoundedCorners(roundedCornerSetPublisher)

	self._backgroundRectangle = self:_CreateRectangle(1)
	self._backgroundRectangle:SetShown(backgroundColorPublisher:ToBooleanNotEquals(nil):IgnoreDuplicates())
	self._backgroundRectangle:SubscribeColor(backgroundColorPublisher:IgnoreNil())
	self._backgroundRectangle:SetInset(self._state:Publisher([[borderColor and borderSize or 0]]))
	self._backgroundRectangle:SetCornerRadius(cornerRadiusPublisher)
	self._backgroundRectangle:SetRoundedCorners(roundedCornerSetPublisher)

	backgroundColorPublisher:EndShare()
	borderColorPublisher:EndShare()
	cornerRadiusPublisher:EndShare()
	roundedCornerSetPublisher:EndShare()
end

function BaseFrame:Release()
	self._layout = "NONE"
	self._expandWidth = false
	self._scale = 1
	self._borderRectangle:Hide()
	self._backgroundRectangle:Hide()
	local frame = self._frame
	frame:RegisterForDrag()
	frame:EnableMouse(false)
	frame:SetMovable(false)
	frame:EnableMouseWheel(false)
	frame:SetHitRectInsets(0, 0, 0, 0)
	self.__super:Release()
end

---Sets the background of the frame.
---@param color? ThemeColorKey The background color
---@return self
function BaseFrame:SetBackgroundColor(color)
	self._state.backgroundColor = color
	self._state.roundedCorners = false
	return self
end

---Sets the background color for the frame with rounded corners.
---@param value? ThemeColorKey|ReactivePublisherSchemaBase The background color or a publisher
---@return self
function BaseFrame:SetRoundedBackgroundColor(value)
	if value == nil or type(value) == "string" then
		self._state.backgroundColor = value
		self._state.roundedCorners = true
	else
		self:_MethodPublisher(value, "SetRoundedBackgroundColor")
	end
	return self
end

---Sets which corners are rounded when using a rounded background.
---@param corners RectangleCornerSet The corners to round
---@param radius? number The corner radius (defaults to the standard radius)
---@return self
function BaseFrame:SetRoundedCorners(corners, radius)
	self._state.roundedCornerSet = corners
	self._state.cornerRadius = radius or ROUNDED_CORNER_RADIUS
	return self
end

---Sets the border color of the frame.
---@param value? ThemeColorKey|ReactivePublisherSchemaBase The border color or a publisher
---@param borderSize? number The border size (defaults to 1)
---@return self
function BaseFrame:SetBorderColor(value, borderSize)
	self._state.borderSize = borderSize or 1
	if value == nil or type(value) == "string" then
		self._state.borderColor = value
	else
		self:_MethodPublisher(value, "SetBorderColor")
	end
	return self
end

---Sets the width of the frame
---@param value? number|"EXPAND"|ReactivePublisherSchemaBase The width of the frame, "EXPAND" to set the width to expand to be as large as possible, nil to have an undefined width, or a publisher
---@return self
function BaseFrame:SetWidth(value)
	if value == "EXPAND" then
		self._expandWidth = true
	else
		---@cast value number|ReactivePublisherSchemaBase|nil
		self.__super:SetWidth(value)
	end
	return self
end

---Sets the width and height of the element.
---@param width? number|"EXPAND" The width of the frame, "EXPAND" to set the width to expand to be
---as large as possible, or nil to have an undefined width
---@param height? number The height of the frame, or nil to have an undefined height
---@return self
function BaseFrame:SetSize(width, height)
	self:SetWidth(width)
	self:SetHeight(height)
	return self
end

---Sets the parent frame.
---@param parent Frame The WoW frame to parent to
---@return self
function BaseFrame:SetParent(parent)
	self._frame:SetParent(parent)
	return self
end

---Sets the level of the frame.
---@param level number The frame level
---@return self
function BaseFrame:SetFrameLevel(level)
	self._frame:SetFrameLevel(level)
	return self
end

---Sets the strata of the frame.
---@param value string|ReactivePublisherSchemaBase The frame strata or a publisher
---@return self
function BaseFrame:SetStrata(value)
	if type(value) == "string" then
		self._state.strata = value
	else
		self:_MethodPublisher(value, "SetStrata")
	end
	return self
end

---Sets the scale of the frame.
---@param scale number The frame scale
---@return self
function BaseFrame:SetScale(scale)
	self._scale = scale
	return self
end

---Sets the layout of the frame.
---@param layout FrameLayout The frame layout
---@return self
function BaseFrame:SetLayout(layout)
	assert(VALID_LAYOUTS[layout], format("Invalid layout (%s)", tostring(layout)))
	self._layout = layout
	return self
end

---Sets the spacing between the visible children of a horizontal or vertical layout.
---@param spacing number The spacing
---@return self
function BaseFrame:SetSpacing(spacing)
	self._state.spacing = spacing
	return self
end

---Sets whether mouse interaction is enabled.
---@param enabled boolean Whether mouse interaction is enabled
---@return self
function BaseFrame:SetMouseEnabled(enabled)
	self._frame:EnableMouse(enabled)
	return self
end

---Sets whether mouse wheel interaction is enabled.
---@param enabled boolean Whether mouse wheel interaction is enabled
---@return self
function BaseFrame:SetMouseWheelEnabled(enabled)
	self._frame:EnableMouseWheel(enabled)
	return self
end

---Allows dragging of the frame.
---@param button MouseButton The button to support dragging with
---@return self
function BaseFrame:RegisterForDrag(button)
	self:SetMouseEnabled(true)
	self._frame:RegisterForDrag(button)
	return self
end

---Gets whether the mouse is currently over the frame.
---@param includeMargin? boolean Whether or not to include the margin of the frame
---@return boolean
function BaseFrame:IsMouseOver(includeMargin)
	if includeMargin then
		return self._frame:IsMouseOver(self:_GetMargin("TOP"), -self:_GetMargin("BOTTOM"), -self:_GetMargin("LEFT"), self:_GetMargin("RIGHT"))
	else
		return self._frame:IsMouseOver()
	end
end

---Sets the hit rectangle insets.
---@param left number The left hit rectangle inset
---@param right number The right hit rectangle inset
---@param top number The top hit rectangle inset
---@param bottom number The bottom hit rectangle inset
---@return self
function BaseFrame:SetHitRectInsets(left, right, top, bottom)
	self._frame:SetHitRectInsets(left, right, top, bottom)
	return self
end

---Makes the element movable and starts moving it.
---@return self
function BaseFrame:StartMoving()
	self._frame:SetMovable(true)
	self._frame:StartMoving()
	return self
end

---Stops moving the element, and makes it unmovable.
---@return self
function BaseFrame:StopMovingOrSizing()
	self._frame:StopMovingOrSizing()
	self._frame:SetMovable(false)
	return self
end

function BaseFrame:Draw()
	assert(not self._state.borderColor or self._state.backgroundColor)
	local layout = self._layout
	assert(self._state.spacing == 0 or LAYOUT_CONTEXT[layout])
	self.__super.__super:Draw()
	local frame = self._frame

	frame:SetScale(self._scale)

	if layout == "NONE" then
		-- pass
	elseif layout == "FILL" then
		assert(#self._layoutChildren <= 1)
		local child = self._layoutChildren[1] ---@type Element?
		if child and child:IsVisible() then
			local width = self:_GetDimension("WIDTH") - self:_GetPadding("LEFT") - self:_GetPadding("RIGHT")
			local height = self:_GetDimension("HEIGHT") - self:_GetPadding("TOP") - self:_GetPadding("BOTTOM")
			child:_GetBaseFrame():ClearAllPoints()
			child:_SetDimension("WIDTH", width - child:_GetMargin("LEFT") - child:_GetMargin("RIGHT"))
			child:_SetDimension("HEIGHT", height - child:_GetMargin("TOP") - child:_GetMargin("BOTTOM"))
			local xOffset = child:_GetMargin("LEFT") + self:_GetPadding("LEFT")
			local yOffset = ((self:_GetPadding("BOTTOM") + child:_GetMargin("BOTTOM")) - (self:_GetPadding("TOP") + child:_GetMargin("TOP"))) / 2
			child:_GetBaseFrame():SetPoint("LEFT", xOffset, yOffset)
		end
	elseif layout == "FLOW" then
		local width = self:_GetDimension("WIDTH")
		local height = self:_GetDimension("HEIGHT") - self:_GetPadding("TOP") - self:_GetPadding("BOTTOM")
		local rowHeight = 0
		for _, child in self:LayoutChildrenIterator() do
			child:_GetBaseFrame():ClearAllPoints()
			local childPrimary = child:_GetMinimumDimension("WIDTH")
			child:_SetDimension("WIDTH", childPrimary)
			local childSecondary = child:_GetMinimumDimension("HEIGHT")
			rowHeight = childSecondary + child:_GetMargin("BOTTOM") + child:_GetMargin("TOP")
			child:_SetDimension("HEIGHT", childSecondary)
		end
		local xOffset = self:_GetPadding("LEFT")
		-- calculate the Y offset to properly position stuff with the padding of this frame taken into account
		local yOffset = -self:_GetPadding("TOP")
		for _, child in self:LayoutChildrenIterator() do
			local childFrame = child:_GetBaseFrame()
			local childWidth = childFrame:GetWidth() + child:_GetMargin("LEFT") + child:_GetMargin("RIGHT")
			if xOffset + childWidth + self:_GetPadding("RIGHT") > width then
				-- move to the next row
				xOffset = self:_GetPadding("LEFT")
				yOffset = yOffset - rowHeight
			end
			local childYOffset = yOffset + (height - childFrame:GetHeight()) / 2 - child:_GetMargin("TOP")
			childFrame:SetPoint("LEFT", xOffset + child:_GetMargin("LEFT"), childYOffset)
			xOffset = xOffset + childWidth
		end
	else
		local context = LAYOUT_CONTEXT[layout]
		assert(context)
		local primary = self:_GetDimension(context.primaryDimension) - self:_GetPadding(context.sides.primary[1]) - self:_GetPadding(context.sides.primary[2])
		local secondary = self:_GetDimension(context.secondaryDimension) - self:_GetPadding(context.sides.secondary[1]) - self:_GetPadding(context.sides.secondary[2])

		local spacing = self._state.spacing
		local layoutTemp = private.layoutTemp
		for _, tbl in pairs(layoutTemp) do
			assert(not next(tbl))
		end
		local numChildren = 0
		for _, child in self:LayoutChildrenIterator() do
			numChildren = numChildren + 1
			child:_GetBaseFrame():ClearAllPoints()
			local childPrimary, childPrimaryCanExpand = child:_GetMinimumDimension(context.primaryDimension)
			if childPrimaryCanExpand then
				local childPreferredPrimary = child:_GetPreferredDimension(context.primaryDimension)
				if childPreferredPrimary then
					assert(childPreferredPrimary > childPrimary, "Invalid preferred dimension")
					layoutTemp.preferredChildren[child] = childPreferredPrimary
				else
					layoutTemp.expandChildren[child] = childPrimary
				end
			else
				child:_SetDimension(context.primaryDimension, childPrimary)
			end
			primary = primary - childPrimary - child:_GetMargin(context.sides.primary[1]) - child:_GetMargin(context.sides.primary[2])
			local childSecondary, childSecondaryCanExpand = child:_GetMinimumDimension(context.secondaryDimension)
			childSecondary = min(childSecondary, secondary)
			if childSecondaryCanExpand and childSecondary < secondary then
				childSecondary = secondary
			end
			child:_SetDimension(context.secondaryDimension, childSecondary - child:_GetMargin(context.sides.secondary[1]) - child:_GetMargin(context.sides.secondary[2]))
		end
		primary = primary - spacing * max(numChildren - 1, 0)
		for child, preferredPrimary in pairs(layoutTemp.preferredChildren) do
			local childPrimary = min(primary, preferredPrimary)
			child:_SetDimension(context.primaryDimension, childPrimary)
			primary = primary - (childPrimary - child:_GetMinimumDimension(context.primaryDimension))
		end
		local numExpandChildren = Table.Count(layoutTemp.expandChildren)
		for child, childPrimary in pairs(layoutTemp.expandChildren) do
			childPrimary = max(childPrimary, childPrimary + primary / numExpandChildren)
			child:_SetDimension(context.primaryDimension, childPrimary)
		end
		for _, tbl in pairs(layoutTemp) do
			wipe(tbl)
		end
		if layout == "HORIZONTAL" then
			local xOffset = self:_GetPadding("LEFT")
			-- calculate the Y offset to properly position stuff with the padding of this frame taken into account
			local yOffset = (self:_GetPadding("BOTTOM") - self:_GetPadding("TOP")) / 2
			for _, child in self:LayoutChildrenIterator() do
				local childFrame = child:_GetBaseFrame()
				xOffset = xOffset + child:_GetMargin("LEFT")
				local childYOffset = (child:_GetMargin("BOTTOM") - child:_GetMargin("TOP")) / 2
				childFrame:SetPoint("LEFT", xOffset, childYOffset + yOffset)
				xOffset = xOffset + childFrame:GetWidth() + child:_GetMargin("RIGHT") + spacing
			end
		elseif layout == "VERTICAL" then
			local yOffset = -self:_GetPadding("TOP")
			-- calculate the X offset to properly position stuff with the padding of this frame taken into account
			local xOffset = (self:_GetPadding("LEFT") - self:_GetPadding("RIGHT")) / 2
			for _, child in self:LayoutChildrenIterator() do
				local childFrame = child:_GetBaseFrame()
				yOffset = yOffset - child:_GetMargin("TOP")
				local childXOffset = (child:_GetMargin("LEFT") - child:_GetMargin("RIGHT")) / 2
				childFrame:SetPoint("TOP", childXOffset + xOffset, yOffset)
				yOffset = yOffset - childFrame:GetHeight() - child:_GetMargin("BOTTOM") - spacing
			end
		else
			error("Invalid layout: "..tostring(layout))
		end
	end
	for _, child in self:LayoutChildrenIterator() do
		child:Draw()
	end
	for _, child in ipairs(self._noLayoutChildren) do
		child:Draw()
	end
end



-- ============================================================================
-- Private Class Methods
-- ============================================================================

function BaseFrame:_GetMinimumDimension(dimension)
	assert(dimension == "WIDTH" or dimension == "HEIGHT")
	local styleResult = nil
	if dimension == "WIDTH" then
		styleResult = self._state.width
	elseif dimension == "HEIGHT" then
		styleResult = self._state.height
	else
		error("Invalid dimension: "..tostring(dimension))
	end
	local layout = self._layout
	local context = LAYOUT_CONTEXT[layout]
	if styleResult then
		return styleResult, false
	elseif self:_GetNumLayoutChildren() == 0 or layout == "NONE" then
		return 0, true
	elseif layout == "FILL" then
		assert(#self._layoutChildren <= 1)
		local child = self._layoutChildren[1] ---@type Element?
		if child and child:IsVisible() then
			local padding = nil
			if dimension == "WIDTH" then
				padding = self:_GetPadding("LEFT") + self:_GetPadding("RIGHT")
			elseif dimension == "HEIGHT" then
				padding = self:_GetPadding("TOP") + self:_GetPadding("BOTTOM")
			else
				error("Invalid dimension: "..tostring(dimension))
			end
			local childMin, childCanExpand = child:_GetMinimumDimension(dimension)
			return childMin + padding, childCanExpand
		else
			return 0, true
		end
	elseif layout == "FLOW" then
		-- calculate our minimum width which is the largest of the widths of the children
		local minWidth = 0
		for _, child in self:LayoutChildrenIterator() do
			local childMin = child:_GetMinimumDimension("WIDTH")
			childMin = childMin + child:_GetMargin("LEFT") + child:_GetMargin("RIGHT")
			minWidth = max(minWidth, childMin)
		end
		minWidth = minWidth + self:_GetPadding("LEFT") + self:_GetPadding("RIGHT")
		if dimension == "WIDTH" then
			return minWidth, true
		end

		-- calculate the row height (all children should be the exact same height)
		local rowHeight = nil
		for _, child in self:LayoutChildrenIterator() do
			local childMin, childCanExpand = child:_GetMinimumDimension("HEIGHT")
			childMin = childMin + child:_GetMargin("TOP") + child:_GetMargin("BOTTOM")
			rowHeight = rowHeight or childMin
			assert(childMin == rowHeight and not childCanExpand)
		end
		rowHeight = rowHeight or 0

		local parentElement = self:GetParentElement()
		assert(parentElement)
		local parentWidth = parentElement:_GetDimension("WIDTH") - parentElement:_GetPadding("LEFT") - parentElement:_GetPadding("RIGHT")
		if minWidth > parentWidth then
			-- we won't fit, so just pretend we're a single row
			return rowHeight, false
		end

		-- calculate our height based on our parent's width
		local height = rowHeight
		local currentRowWidth = 0
		for _, child in self:LayoutChildrenIterator() do
			local childWidth = child:_GetMinimumDimension("WIDTH") + child:_GetMargin("LEFT") + child:_GetMargin("RIGHT")
			if currentRowWidth + childWidth > parentWidth then
				-- this child will go on the next row
				height = height + rowHeight
				currentRowWidth = childWidth
			else
				-- this child fits on the current row
				currentRowWidth = currentRowWidth + childWidth
			end
		end

		return height, false
	elseif context then
		-- calculate the dimension based on the children
		local sides = (dimension == context.primaryDimension) and context.sides.primary or context.sides.secondary
		local result = 0
		local canExpand = false
		local numChildren = 0
		for _, child in self:LayoutChildrenIterator() do
			numChildren = numChildren + 1
			local childMin, childCanExpand = child:_GetMinimumDimension(dimension)
			childMin = childMin + child:_GetMargin(sides[1]) + child:_GetMargin(sides[2])
			canExpand = canExpand or childCanExpand
			if dimension == context.primaryDimension then
				result = result + childMin
			else
				result = max(result, childMin)
			end
		end
		if dimension == context.primaryDimension then
			result = result + self._state.spacing * max(numChildren - 1, 0)
		end
		result = result + self:_GetPadding(sides[1]) + self:_GetPadding(sides[2])
		return result, self._expandWidth or canExpand
	else
		error(format("Invalid layout (%s)", tostring(layout)))
	end
end
