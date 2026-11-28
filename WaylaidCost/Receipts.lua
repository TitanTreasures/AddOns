local _, W = ...

-- Item/spell/quest evidence and unverified limits are recorded in DATA_SOURCES.md.
W.Receipt = {itemID = 262902, favor = 15, reputation = 50, questID = 93862, cashback = 100}

function W.ReceiptCashback(settings)
  settings = settings or W.db
  if not settings or not settings.cashback then return 0 end
  local observed = settings.receiptCashback
  return type(observed) == "number" and observed >= 0 and observed < math.huge and observed or W.Receipt.cashback
end

function W.ReceiptFavorBalance()
  local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(3402)
  local amount = info and info.quantity
  if type(amount) == "number" and amount >= 0 and amount < math.huge then return math.floor(amount) end
end

function W.ReceiptFavorText(amount, iconFirst)
  local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(3402)
  if info and info.iconFileID then
    local icon = "|T" .. info.iconFileID .. ":14:14|t"
    return W.SafeText(iconFirst and icon .. " " .. amount or amount .. " " .. icon)
  end
  return W.Text("%d Favor", amount)
end

function W.ReceiptMethodLabel()
  return W.Text("Crate + Receipts (crate turn-ins for %s)", W.ReceiptFavorText(W.Receipt.favor))
end

local function itemIcon(itemID, fallback, size)
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    or (GetItemIcon and GetItemIcon(itemID)) or fallback
  size = size or 15
  return "|T" .. icon .. ":" .. size .. ":" .. size .. "|t"
end

function W.ReceiptIcon(size)
  return itemIcon(W.Receipt.itemID, "Interface\\Icons\\INV_Misc_Note_04", size)
end

function W.WritIcon(order, size)
  return itemIcon(order and order.itemID or 264033, "Interface\\Icons\\INV_Scroll_03", size)
end

function W.ReceiptShortLabel()
  local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
  return W.SafeText((getInfo and getInfo(W.Receipt.itemID)) or W.L("Forged Delivery Receipt"))
end

function W.ReceiptSource()
  local saved = W.GetSnapshot("waylaid")
  local source = W.ResolveAuctionatorPrices(saved, WaylaidCostCrates) or saved
  if not source and not W.IsWritView() then
    source = {books = W.books, scannedAt = W.scannedAt, incomplete = W.incomplete,
      targeted = W.targeted, mode = W.scanMode, timeUnknown = W.scanTimeUnknown,
      auctionatorSource = W.auctionatorSource}
  end
  return source or {books = {}}
end

function W.CheapestReceiptCrate(source)
  local best
  for _, crate in ipairs(WaylaidCostCrates) do
    local book = source.books[crate.name]
    local quote = W.Quote(book, 1, source.scannedAt, source.incomplete, source.targeted and not book)
    if quote.cost and (not best or quote.cost < best.quote.cost) then best = {crate = crate, quote = quote} end
  end
  return best
end

-- Unit-rate conversion, intentionally independent of the current Favor balance.
-- Use the unrounded displayed filling cost/Favor for every source. This is an
-- estimate of repeated conversion, not a claim about a purchasable stock route.
function W.ReceiptConversion(favorUnitCost, empty, estimated, settings)
  if type(favorUnitCost) ~= "number" or favorUnitCost ~= favorUnitCost
    or favorUnitCost <= -math.huge or favorUnitCost >= math.huge
    or not empty or not empty.quote or empty.quote.cost == nil then return end
  local funding = favorUnitCost * W.Receipt.favor
  local cashback = W.ReceiptCashback(settings)
  local cost = funding + empty.quote.cost - cashback
  return {favorUnitCost = favorUnitCost, fundingCost = funding, emptyCost = empty.quote.cost,
    cost = cost, ratio = cost / W.Receipt.reputation, reputation = W.Receipt.reputation,
    favor = W.Receipt.favor, cashback = cashback,
    estimated = estimated or W.IsPriceEstimate(empty.quote) or false, empty = empty}
end

function W.ReceiptEfficiency(source)
  if not source.scannedAt then return end
  local empty = W.CheapestReceiptCrate(source)
  if not empty then return end
  local best
  for _, item in ipairs(W.Evaluate(WaylaidCostCrates, source.books, W.db,
    source.scannedAt, source.incomplete, source.targeted)) do
    local candidate = W.ReceiptConversion(item.ratio, empty, item.estimated or source.incomplete)
    if candidate and (not best or candidate.ratio < best.ratio
      or (candidate.ratio == best.ratio and item.key < best.fillItem.key)) then
      candidate.fillItem = item
      best = candidate
    end
  end
  return best, empty
end

function W.AddRowReceiptTooltip(tooltip, item, total, estimated)
  if W.TooltipSettings(tooltip).tooltipReceiptCost == false then return end
  local conversion = item.receiptConversion
  if not conversion or total == nil or not item.favor then return end
  conversion = W.ReceiptConversion(total / item.favor, conversion.empty, estimated or conversion.estimated)
  if not conversion then return end
  tooltip:AddDoubleLine(W.Text("Gold / Rep"), W.Price(conversion.ratio), 1, 0.82, 0.45, 1, 1, 1)
end

local function comparisonSource(kind)
  if kind == (W.IsWritView() and "writs" or "waylaid") then
    return {books = W.books, scannedAt = W.scannedAt, mode = W.scanMode,
      incomplete = W.incomplete, targeted = W.targeted, timeUnknown = W.scanTimeUnknown,
      auctionatorSource = W.auctionatorSource}
  end
  local saved = W.GetSnapshot(kind)
  W.comparisonPriceSources = W.comparisonPriceSources or {}
  local api = W.AuctionatorAPI()
  local observations = W.scanCache and W.scanCache.auctionatorObservations
  local cached = W.comparisonPriceSources[kind]
  if cached and cached.saved == saved and cached.market == W.scanCache
    and cached.enabled == W.db.auctionatorPrices and cached.api == api
    and cached.observations == observations then return cached.source end
  local source = W.ResolveAuctionatorPrices(saved, kind == "writs" and WaylaidCostWrits or WaylaidCostCrates)
    or saved or {books = {}}
  W.comparisonPriceSources[kind] = {saved = saved, market = W.scanCache,
    enabled = W.db.auctionatorPrices, api = api, observations = observations, source = source}
  return source
end

function W.BuildReputationComparison()
  local crates = comparisonSource("waylaid")
  local rate, empty = W.ReceiptEfficiency(crates)
  local comparison = {crates = crates, receipt = rate, empty = empty}
  if W.db.enableWrits then
    comparison.writs = comparisonSource("writs")
    local source = comparison.writs
    if source.scannedAt then
      comparison.writRows = W.Evaluate(WaylaidCostWrits, source.books, W.db, source.scannedAt, source.incomplete, source.targeted)
    end
  end
  return comparison
end

function W.ComparisonWrit(comparison)
  local best
  for _, item in ipairs(comparison.writRows or {}) do
    local order, matches, known = item.crate, W.writZone == nil, false
    for _, place in ipairs(order.turnIns or {}) do
      if place.zone then known = true; if place.zone == W.writZone then matches = true end end
    end
    if W.writZone == "" and not known then matches = true end
    if matches and item.ratio and not W.WritIsDoneToday(order)
      and (not best or item.ratio < best.ratio or (item.ratio == best.ratio and item.key < best.key)) then best = item end
  end
  return best
end

function W.ComparisonReceiptAvailable()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local id = faction == "Alliance" and 2586 or faction == "Horde" and 2587
  if not id then return end
  local reaction
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local data = C_Reputation.GetFactionDataByID(id)
    reaction = data and data.reaction
  elseif GetFactionInfoByID then reaction = select(3, GetFactionInfoByID(id)) end
  if type(reaction) == "number" then return reaction >= 5 end
end

local function comparisonEstimated(comparison, receipt, writ)
  local source = comparison.writs or {}
  return (receipt and receipt.estimated)
    or (writ and (writ.estimated or source.mode == "fast" or source.auctionatorSource or source.incomplete))
end

local function quietComparison(comparison, receipt, writ)
  return (not receipt or W.QuietAuctionatorEstimates(comparison.crates))
    and (not writ or W.QuietAuctionatorEstimates(comparison.writs))
end

local function comparisonDirection(label, better)
  local arrow = better and W.upgradeArrow or W.downgradeArrow
  local color = better and "|cff1eff00" or "|cffff7d6b"
  return color .. label .. "|r  |T" .. arrow .. ":16:16|t"
end

function W.ReputationComparisonText(comparison)
  if not comparison then return end
  local receipt, writ = comparison.receipt, W.ComparisonWrit(comparison)
  local available = W.ComparisonReceiptAvailable()
  local crates = W.ReceiptIcon(16) .. " " .. W.ReceiptShortLabel()
  local writs = W.WritIcon(writ and writ.crate, 16) .. " " .. W.L("Craftsman's Writs")
  local title = available == false and W.Text("Rep · %s", W.L("Requires Friendly")) or W.Text("Rep · %s+", W.L("Friendly"))
  local result
  if not W.db.enableWrits then result = crates
  elseif not receipt and not writ then result = W.L(W.db.auctionatorOnly and "Auctionator prices missing" or "Scan both tabs to compare")
  elseif not receipt then result = W.L("Crate prices missing")
  elseif not writ then result = W.L("Writ prices missing or none due")
  elseif receipt.ratio == writ.ratio then result = crates .. "  =  " .. writs
  else
    if available then
      local receiptBetter = receipt.ratio < writ.ratio
      crates, writs = comparisonDirection(crates, receiptBetter), comparisonDirection(writs, not receiptBetter)
    end
    result = crates .. "   ·   " .. writs
  end
  if comparisonEstimated(comparison, receipt, writ) and not quietComparison(comparison, receipt, writ) then
    title = title .. " · " .. W.L("Estimate")
  end
  return W.Text("%s: %s", title, " " .. result)
end

function W.AddReputationComparisonTooltip(tooltip, comparison)
  if not comparison then return end
  local receipt, writ = comparison.receipt, W.ComparisonWrit(comparison)
  tooltip:AddLine(W.Text("Gold per reputation comparison"), 1, 0.82, 0.45)
  tooltip:AddLine(W.Text("Shows which is cheaper per reputation: Forged Delivery Receipts or Craftsman's Writs. Coin Pouch gold is excluded."), 0.75, 0.82, 0.9, true)
  tooltip:AddLine(" ")
  tooltip:AddLine(W.ReceiptIcon() .. " " .. W.ReceiptShortLabel(), 1, 0.82, 0.45)
  tooltip:AddLine(W.Text("Friendly: %s + 1 empty crate = 50 base rep.", W.ReceiptFavorText(W.Receipt.favor)), 0.75, 0.82, 0.9, true)
  tooltip:AddDoubleLine(W.Text("Total cost (%d rep)", W.Receipt.reputation), W.Price(receipt and receipt.cost), 0.85, 0.88, 0.94, 1, 1, 1)
  tooltip:AddDoubleLine(W.Text("Gold / Rep"), W.Price(receipt and receipt.ratio), 0.85, 0.88, 0.94, 1, 0.82, 0.45)
  if W.db.enableWrits then
    tooltip:AddLine(" ")
    tooltip:AddLine(W.WritIcon(writ and writ.crate) .. " " .. W.Text("Craftsman's Writs"), 1, 0.82, 0.45)
    if writ then tooltip:AddLine(W.SafeText(W.OrderName(writ.crate)), 0.75, 0.82, 0.9, true) end
    tooltip:AddDoubleLine(writ and W.Text("Total cost (%d rep)", writ.rewardValue) or W.Text("Total cost"),
      W.Price(writ and writ.total), 0.85, 0.88, 0.94, 1, 1, 1)
    tooltip:AddDoubleLine(W.Text("Gold / Rep"), W.Price(writ and writ.ratio), 0.85, 0.88, 0.94, 1, 0.82, 0.45)
  end
  if (receipt and (receipt.cashback > 0 or (receipt.fillItem.cashback and receipt.fillItem.cashback > 0)))
    or (writ and writ.cashback and writ.cashback > 0) then
    tooltip:AddLine(W.Text("Known gold deducted."), 0.65, 0.74, 0.84)
  end
  if comparisonEstimated(comparison, receipt, writ) and not quietComparison(comparison, receipt, writ) then
    W.AddEstimatedPriceNote(tooltip, true, {auctionatorSource=false})
  end
end

function W.AddReceiptAlternative(tooltip, conversion)
  if W.TooltipSettings(tooltip).tooltipReceiptCost == false then return end
  W.TooltipGroup(tooltip, "tooltipReceiptCost")
  tooltip:AddDoubleLine(W.Text("Receipt cost / rep"), W.Price(conversion and conversion.ratio), 0.85, 0.88, 0.94, 1, 0.82, 0.45)
end

function W.AddReceiptItemTooltip(tooltip)
  local settings = W.TooltipSettings(tooltip)
  local source = W.ReceiptSource()
  local conversion, best = W.ReceiptEfficiency(source)
  best = best or W.CheapestReceiptCrate(source)
  tooltip:AddLine(W.Text(" "))
  tooltip:AddLine(W.Text("Receipts for reputation"), 1, 0.82, 0.45)
  W.AddReceiptAlternative(tooltip, conversion)
  local balance = W.ReceiptFavorBalance()
  if balance ~= nil and settings.tooltipStock ~= false then
    tooltip:AddDoubleLine(W.Text("Buyable with current Favor"), tostring(math.floor(balance / W.Receipt.favor)), 0.85, 0.88, 0.94, 1, 1, 1)
  end
  if best then
    tooltip:AddLine(W.Text("Cheapest scanned empty crate"), 0.85, 0.88, 0.94)
    tooltip:AddDoubleLine(W.SafeText(W.OrderName(best.crate)), W.Price(best.quote.cost), 0.85, 0.88, 0.94, 1, 1, 1)
  else tooltip:AddLine(W.Text("Run a crate scan to get prices."), 0.85, 0.88, 0.94, true) end
  tooltip:AddLine(W.Text("Requires Friendly"), 1, 0.68, 0.47)
  local ages = {}
  W.CollectTooltipPriceAge(ages, best and best.quote)
  if conversion and conversion.fillItem then
    W.CollectTooltipPriceAge(ages, conversion.fillItem.crateQuote)
    W.CollectTooltipPriceAge(ages, conversion.fillItem.best and conversion.fillItem.best.quote)
  end
  W.AddTooltipPriceSource(tooltip, source, (conversion and conversion.estimated) or (best and W.IsPriceEstimate(best.quote)), ages)
end

