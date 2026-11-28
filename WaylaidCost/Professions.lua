local _, W = ...
-- Extend native recipe rows after initialization. No scans, crafting actions,
-- per-frame updates or profession-addon dependency are needed.
local events = CreateFrame("Frame")
local professionFrame, scrollBox
local outputItems = {}
local kinds = {"writ", "crate"}

local function hideTooltip(button)
  if button and GameTooltip:GetOwner() == button then GameTooltip:Hide() end
end

local function labelPoints(label)
  local points = {}
  for i = 1, label:GetNumPoints() do points[i] = {label:GetPoint(i)} end
  return points
end

local function samePoints(label, points)
  local current = labelPoints(label)
  if #current ~= #points then return false end
  for i, point in ipairs(points) do
    for j = 1, 5 do if current[i][j] ~= point[j] then return false end end
  end
  return true
end

local function restoreLabel(row, state)
  local label = row.Label
  if not label then return end
  if state.appliedWidth and math.abs(label:GetWidth() - state.appliedWidth) < 0.1 then
    label:SetWidth(state.nativeWidth)
  end
  if state.appliedPoints and samePoints(label, state.appliedPoints) then
    label:ClearAllPoints()
    for _, point in ipairs(state.nativePoints) do label:SetPoint(unpack(point)) end
  end
  state.appliedWidth, state.appliedPoints = nil, nil
end

local function clearRow(row)
  local state = row.__waylaidCostProfession
  if not state then return end
  for _, button in pairs(state.buttons) do button:Hide() end
  restoreLabel(row, state)
end

local function showUsage(button)
  if not button.orders or not W.db.professionIndicators then return end
  local names = {}
  for _, order in pairs(button.orders) do names[#names + 1] = W.OrderName(order) end
  table.sort(names)
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  W.AddUsageAttribution(GameTooltip)
  if #names == 1 then
    GameTooltip:AddLine(W.Text("Usable in: %s", names[1]), 1, 0.82, 0.45, true)
  else
    GameTooltip:AddLine(W.Text("Usable in:"), 1, 0.82, 0.45)
    for _, name in ipairs(names) do GameTooltip:AddLine(W.SafeText(name), 0.85, 0.88, 0.94, true) end
  end
  GameTooltip:Show()
end

local function indicator(row, state, kind)
  local button = state.buttons[kind]
  if button then return button end
  button = CreateFrame("Button", nil, row)
  button:SetSize(16, 16); button:SetFrameLevel(row:GetFrameLevel() + 5)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints(button); button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button:SetScript("OnEnter", showUsage)
  button:SetScript("OnLeave", hideTooltip)
  button:SetScript("OnHide", function(self) hideTooltip(self); self.orders = nil end)
  button:SetScript("OnClick", function(self, mouseButton)
    hideTooltip(self); row:Click(mouseButton)
  end)
  state.buttons[kind] = button
  return button
end

local function outputItem(recipeInfo)
  local highest = Professions and Professions.GetHighestLearnedRecipe
  recipeInfo = highest and highest(recipeInfo) or recipeInfo
  local recipeID = recipeInfo and recipeInfo.recipeID
  if not recipeID then return end
  if outputItems[recipeID] then return outputItems[recipeID] end
  local api = C_TradeSkillUI and C_TradeSkillUI.GetRecipeOutputItemData
  if not api then return end
  local ok, output = pcall(api, recipeID)
  local link = ok and type(output) == "table" and output.hyperlink
  local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  -- Missing output data is retried on the next native refresh; never cached as
  -- a negative result or guessed from localized recipe/reagent names.
  if itemID then outputItems[recipeID] = itemID end
  return itemID
end

local function updateRow(row, node, initialized)
  local state = row.__waylaidCostProfession
  if state and row.Label then
    local current = row.Label:GetWidth()
    if initialized or not state.appliedWidth or math.abs(current - state.appliedWidth) > 0.1 then state.nativeWidth = current end
    restoreLabel(row, state)
  end
  if not W.db or not W.db.professionIndicators or (professionFrame and not professionFrame:IsShown()) then clearRow(row); return end
  node = node or (row.GetElementData and row:GetElementData())
  local data = node and (node.GetData and node:GetData() or node.data or node)
  local recipeInfo = data and data.recipeInfo
  if not recipeInfo or not row.Label then clearRow(row); return end
  local itemID = outputItem(recipeInfo)
  local crates, writs = W.MaterialUsageForItem(itemID)
  if not crates and not writs then clearRow(row); return end
  if not state then
    state = {buttons = {}, nativeWidth = row.Label:GetWidth()}
    row.__waylaidCostProfession = state
  end
  if state.itemID ~= itemID then
    for _, button in pairs(state.buttons) do hideTooltip(button) end
    state.itemID = itemID
  end
  local buttons = {}
  for _, kind in ipairs(kinds) do
    local orders
    if kind == "crate" then orders = crates else orders = writs end
    if orders and next(orders) then
      local button = indicator(row, state, kind)
      button.orders = orders
      local first
      for _, order in pairs(orders) do if not first or order.itemID < first.itemID then first = order end end
      local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(first.itemID)
        or (GetItemIcon and GetItemIcon(first.itemID))
        or (kind == "crate" and "Interface\\Icons\\INV_Crate_03" or "Interface\\Icons\\INV_Scroll_03")
      button.icon:SetTexture(icon)
      buttons[#buttons + 1] = button
    elseif state.buttons[kind] then state.buttons[kind]:Hide() end
  end
  local left = row.Label.GetLeft and row.Label:GetLeft()
  local rowLeft = row.GetLeft and row:GetLeft()
  local inset = left and rowLeft and left - rowLeft or 24
  local countWidth = row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
  local lockWidth = row.LockedIcon and row.LockedIcon:IsShown() and row.LockedIcon:GetWidth() or 0
  local width = 19 * #buttons
  local available = row:GetWidth() - inset - countWidth - lockWidth - 4 - width
  local textWidth = row.Label:GetStringWidth()
  -- Preserve any narrower right boundary established by the native UI or
  -- another addon, without truncating short recipe names just to add a badge.
  if state.nativeWidth < textWidth then available = math.min(available, state.nativeWidth - width) end
  local target = math.max(1, math.min(state.nativeWidth, textWidth, available))
  local before = W.db.professionIndicatorPosition ~= "right"
  if before then
    state.nativePoints = labelPoints(row.Label)
    row.Label:ClearAllPoints()
    for _, point in ipairs(state.nativePoints) do
      row.Label:SetPoint(point[1], point[2], point[3], (point[4] or 0) + width, point[5] or 0)
    end
    state.appliedPoints = labelPoints(row.Label)
  end
  row.Label:SetWidth(target); state.appliedWidth = target
  local anchor = lockWidth > 0 and row.LockedIcon or row
  for i, button in ipairs(buttons) do
    button:ClearAllPoints()
    if before then button:SetPoint("LEFT", row.Label, "LEFT", -width + (i - 1) * 19, 0)
    else button:SetPoint("RIGHT", anchor, anchor == row and "RIGHT" or "LEFT", -4 - (#buttons - i) * 19, 0) end
    button:Show()
  end
end

local function attach()
  if scrollBox then return true end
  local frame = ProfessionsFrame
  local list = frame and frame.CraftingPage and frame.CraftingPage.RecipeList
  local scroll = list and list.ScrollBox
  if not scroll or not scroll.ForEachFrame or not ScrollUtil
    or not ScrollUtil.AddInitializedFrameCallback or not ScrollUtil.AddReleasedFrameCallback then return end
  professionFrame, scrollBox = frame, scroll
  ScrollUtil.AddInitializedFrameCallback(scroll, function(_, row, node) updateRow(row, node, true) end, events)
  ScrollUtil.AddReleasedFrameCallback(scroll, function(_, row) clearRow(row) end, events)
  frame:HookScript("OnShow", function() outputItems = {}; W.UpdateProfessionIndicators() end)
  frame:HookScript("OnHide", function()
    outputItems = {}
    scroll:ForEachFrame(clearRow)
    events:UnregisterEvent("TRADE_SKILL_LIST_UPDATE")
    events:UnregisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
  end)
  return true
end

function W.UpdateProfessionIndicators()
  if not W.db then return end
  if W.db.professionIndicators and not scrollBox then attach() end
  if not scrollBox then
    if W.db.professionIndicators then events:RegisterEvent("ADDON_LOADED")
    else events:UnregisterEvent("ADDON_LOADED") end
    return
  end
  events:UnregisterEvent("ADDON_LOADED")
  if W.db.professionIndicators and professionFrame:IsShown() then
    events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
    events:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
    scrollBox:ForEachFrame(function(row) updateRow(row) end)
  else
    outputItems = {}
    scrollBox:ForEachFrame(clearRow)
    events:UnregisterEvent("TRADE_SKILL_LIST_UPDATE")
    events:UnregisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
  end
end

events:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name == "Blizzard_Professions" or name == "Blizzard_ProfessionsTemplates" then W.UpdateProfessionIndicators() end
  else
    outputItems = {}; W.UpdateProfessionIndicators()
  end
end)
