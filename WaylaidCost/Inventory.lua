local _, W = ...

-- Current-character inventory is live. Missing bank data stays unknown in the
-- cache, but contributes zero to displayed needs with one tooltip-level note.
local wanted, bankOpen, pending = {}, false, nil
for _, catalog in ipairs({WaylaidCostCrates, WaylaidCostWrits}) do
  for _, order in ipairs(catalog) do
    for _, bundle in ipairs(order.bundles) do
      local id = bundle[3] or W.itemIDs[bundle[2]] or order.requiredItemID
      if id then wanted[id] = true end
    end
  end
end

local function count(id, includeBank)
  local modern = C_Item and C_Item.GetItemCount
  local get = modern or GetItemCount
  if not get then return end
  local ok, value
  if modern then ok, value = pcall(get, id, includeBank, false, false, false)
  else ok, value = pcall(get, id, includeBank, false) end
  if ok and type(value) == "number" and value >= 0 and value < math.huge then return math.floor(value) end
end

local function savedBank()
  return W.db and W.db.bankInventory and W.db.bankInventory[W.characterKey]
end

function W.CaptureBankInventory()
  if not bankOpen or not W.db or not W.db.tooltipInventory or not W.characterKey then return end
  local counts = {}
  for id in pairs(wanted) do
    local inventory, total = count(id, false), count(id, true)
    if inventory and total and total >= inventory then counts[id] = total - inventory end
  end
  if not next(counts) then return end
  W.db.bankInventory = W.db.bankInventory or {}
  W.db.bankInventory[W.characterKey] = {counts = counts, at = time()}
end

function W.OwnedItemCounts(id)
  local inventory = id and count(id, false)
  local saved = savedBank()
  local bank = saved and saved.counts and saved.counts[id]
  if bankOpen and inventory ~= nil then
    local total = count(id, true)
    bank = total and total >= inventory and total - inventory or nil
  end
  if type(bank) ~= "number" or bank < 0 or bank >= math.huge then bank = nil end
  return inventory, bank
end

function W.AddOwnedItemTooltip(tooltip, id, required, unit)
  if W.TooltipSettings(tooltip).tooltipInventory == false then
    if unit then
      W.TooltipGroup(tooltip, "tooltipUnitPrices")
      tooltip:AddDoubleLine(" ", unit, 0.65, 0.74, 0.84, 0.65, 0.74, 0.84)
    end
    return
  end
  local inventory, bank = W.OwnedItemCounts(id)
  if bank == nil then tooltip.__waylaidCostBankMissing = true end
  W.TooltipGroup(tooltip, unit and {tooltipInventory=true, tooltipUnitPrices=true} or "tooltipInventory")
  local text = bank ~= nil and W.Text("Inv %s · Bank %s", tostring(inventory or 0), tostring(bank))
    or W.Text("Inv %s", tostring(inventory or 0))
  if required then
    local missing = math.max(0, required - (inventory or 0) - (bank or 0))
    text = text .. W.Text(" · Need %s", tostring(missing))
  end
  if unit then tooltip:AddDoubleLine(text, unit, 0.65, 0.85, 1, 0.65, 0.74, 0.84)
  else tooltip:AddLine(text, 0.65, 0.85, 1, true) end
end

function W.AddBankInventoryNote(tooltip)
  local missing = tooltip.__waylaidCostBankMissing
  tooltip.__waylaidCostBankMissing = nil
  if W.TooltipSettings(tooltip).tooltipInventory == false then return end
  if bankOpen and not missing then return end
  W.TooltipGroup(tooltip, "tooltipInventory")
  local saved = savedBank()
  if missing then
    tooltip:AddLine(W.Text("Bank unknown · counted as 0"), 1, 0.68, 0.47, true)
  elseif saved and saved.at then
    tooltip:AddLine(W.Text("Bank · %s ago", W.ShortTooltipAge(time() - saved.at)), 0.65, 0.74, 0.84, true)
  end
end

local events = CreateFrame("Frame")
for _, event in ipairs({"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED"}) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
  if event == "BANKFRAME_CLOSED" then bankOpen, pending = false, nil; return end
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
    if not W.db or not W.db.tooltipInventory then return end
    local token = {}; pending = token
    C_Timer.After(0.2, function()
      if pending ~= token or not bankOpen then return end
      pending = nil; W.CaptureBankInventory()
    end)
  elseif bankOpen then W.CaptureBankInventory() end
end)
