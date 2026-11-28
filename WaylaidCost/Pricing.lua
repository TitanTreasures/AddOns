local _, W = ...
W = W or {}
WaylaidCostEngine = W

-- Book buyout is the total price of the recorded quantity. Only commodities can
-- be split: ItemKeyInfo.isCommodity determines the purchase model, not rarity.
function W.Quote(book, required, scanned, incomplete, skipped)
  local result = { required = required, available = 0, bidOnly = 0, own = 0, plan = {} }
  if skipped then result.reason = "skipped"; return result end
  if not scanned then result.reason = "unscanned"; return result end
  if book and book.databaseMissing then result.reason = "databaseMissing"; return result end
  if book and book.databasePrice then
    result.estimated, result.databaseEstimate = true, true
    result.cost, result.estimateUnitPrice = book.databasePrice * required, book.databasePrice
    result.ageDays, result.reason = book.ageDays, "database"
    result.listedPrice = required == 1
    return result
  end
  if book and book.estimated then
    -- Browse stock is total stock, NOT stock at the minimum price. Do not
    -- manufacture purchase plans or price levels from these summaries.
    result.estimated = true
    local minimum
    for _, offer in ipairs(book) do
      result.available = result.available + offer.count
      result.mayIncludeOwn = result.mayIncludeOwn or offer.containsOwnerItem
      if offer.minPrice > 0 and (offer.isCommodity or required == 1) then
        minimum = not minimum and offer.minPrice or math.min(minimum, offer.minPrice)
      end
    end
    if result.available < required then
      result.missing = required - result.available
      result.reason = result.available > 0 and "summaryShort" or "absent"
    elseif minimum then
      result.cost, result.estimateUnitPrice = minimum * required, minimum
      result.listedPrice = required == 1 and not incomplete and not result.mayIncludeOwn
    else result.reason = "estimateUnknown" end
    return result
  end
  for _, offer in ipairs(book or {}) do
    if offer.pricingUnknown then result.pricingUnknown = true end
    if offer.isCommodity then result.isCommodity = true
    elseif not offer.pricingUnknown then result.hasWholeAuctions = true end
    if offer.own then result.own = result.own + offer.count
    elseif offer.buyout > 0 then result.available = result.available + offer.count
    else result.bidOnly = result.bidOnly + offer.count end
  end
  if result.pricingUnknown or (result.isCommodity and result.hasWholeAuctions) then
    result.reason = "mode"; return result
  end
  if result.available < required then
    result.missing = required - result.available
    result.reason = incomplete and "incomplete" or (result.available > 0 and "short" or
      (result.bidOnly > 0 and "bid" or (result.own > 0 and "own" or "absent")))
    return result
  end
  if result.isCommodity then
    local prices = {}
    for _, offer in ipairs(book or {}) do
      if not offer.own and offer.buyout > 0 then
        prices[#prices + 1] = { count = offer.count, unitPrice = offer.buyout / offer.count }
      end
    end
    table.sort(prices, function(a, b) return a.unitPrice < b.unitPrice end)
    local left, total = required, 0
    for _, price in ipairs(prices) do
      if left <= 0 then break end
      local take = math.min(left, price.count)
      local cost = take * price.unitPrice
      local previous = result.plan[#result.plan]
      if previous and previous.unitPrice == price.unitPrice then
        previous.count = previous.count + take
        previous.buyout = previous.buyout + cost
      else
        result.plan[#result.plan + 1] = { count = take, buyout = cost, unitPrice = price.unitPrice }
      end
      left, total = left - take, total + cost
    end
    result.cost, result.purchased, result.extra = total, required, 0
    result.priceLevels = #result.plan
    return result
  end
  -- Non-commodity auctions are indivisible. Bounded knapsack minimizes the
  -- total paid, including any unavoidable surplus, without reusing a listing.
  local states = { [0] = { cost = 0, count = 0, stacks = 0 } }
  for _, offer in ipairs(book or {}) do
    if not offer.own and offer.buyout > 0 then
      for quantity = required - 1, 0, -1 do
        local prev = states[quantity]
        if prev then
          local target = math.min(required, quantity + offer.count)
          local cost, count = prev.cost + offer.buyout, prev.count + offer.count
          local old = states[target]
          if not old or cost < old.cost or (cost == old.cost and count < old.count) then
            states[target] = { cost = cost, count = count, stacks = prev.stacks + 1,
              previous = prev, offer = offer }
          end
        end
      end
    end
  end
  local best = states[required]
  result.cost, result.purchased, result.stacks = best.cost, best.count, best.stacks
  result.extra = best.count - required
  while best.offer do
    table.insert(result.plan, 1, best.offer)
    best = best.previous
  end
  return result
end

function W.OrderTotal(orderCost, goodsCost, cashback)
  if orderCost and goodsCost then return orderCost + goodsCost - (cashback or 0) end
end

function W.IsPriceEstimate(quote, writs)
  return quote ~= nil and quote.estimated == true and (not writs or not quote.listedPrice)
end

function W.HasEstimatedPrices(item, includeAlternatives)
  local writs = item.crate.kind == "writ"
  local order = item.crateQuote and item.crateQuote.cost and W.IsPriceEstimate(item.crateQuote, writs) or false
  local goods = item.best and item.best.quote.cost and W.IsPriceEstimate(item.best.quote, writs) or false
  local cashback = item.cashbackReported and item.cashback and item.cashback > 0 or false
  if includeAlternatives ~= false then
    for _, bundle in ipairs(item.bundles or {}) do
      goods = goods or (bundle.quote and bundle.quote.cost and W.IsPriceEstimate(bundle.quote, writs)) or false
    end
  end
  local conversion = item.receiptConversion and item.receiptConversion.estimated or false
  return order or goods or cashback or conversion, order, goods, cashback, conversion
end

function W.Evaluate(crates, books, settings, scanned, incomplete, targeted)
  local results, cache = {}, {}
  local function quote(key, quantity)
    local id = key .. ":" .. quantity
    if not cache[id] then cache[id] = W.Quote(books[key], quantity, scanned, incomplete, targeted and books[key] == nil) end
    return cache[id]
  end
  for _, crate in ipairs(crates) do
    local bundles, best = {}, nil
    for _, bundle in ipairs(crate.bundles) do
      local option = { name = bundle[2], quantity = bundle[1], quote = quote(bundle[2], bundle[1]) }
      bundles[#bundles + 1] = option
      if option.quote.cost and (not best or option.quote.cost < best.quote.cost) then best = option end
    end
    -- Rarity comes from the scan.
    local variants = {}
    for _, offer in ipairs(books[crate.name] or {}) do
      local quality = offer.quality or -1
      variants[quality] = variants[quality] or {estimated = books[crate.name].estimated,
        databasePrice = books[crate.name].databasePrice, databaseMissing = books[crate.name].databaseMissing,
        ageDays = books[crate.name].ageDays}
      table.insert(variants[quality], offer)
    end
    if not next(variants) then variants[-1] = {estimated = books[crate.name] and books[crate.name].estimated} end
    for quality, book in pairs(variants) do
      local crateQuote = W.Quote(book, 1, scanned, incomplete)
      local rewards = settings.rewards and settings.rewards[crate.family] or {}
      local favor = tonumber(rewards[quality])
      if not favor or favor <= 0 then favor = nil end
      local writs = crate.kind == "writ"
      local reputation, faction
      if writs then reputation, faction = W.Reputation(crate); favor = nil end
      local reward = writs and reputation or favor
      local cashback, reported
      if settings.cashback then cashback, reported = W.Cashback(crate, quality) end
      local total = W.OrderTotal(crateQuote.cost, best and best.quote.cost, cashback)
      local estimated = reported or W.IsPriceEstimate(crateQuote, writs) or W.IsPriceEstimate(best and best.quote, writs)
      local item = { crate = crate, quality = quality, bundles = bundles, best = best,
        crateQuote = crateQuote, total = total, favor = favor, cashback = cashback, cashbackReported = reported,
        estimated = estimated, reputation = reputation, faction = faction, rewardValue = reward,
        rewardLabel = writs and "rep" or "Favor",
        ratio = total and reward and total / reward, key = crate.name .. ":" .. quality }
      if settings.showUnavailable ~= false or crateQuote.cost then results[#results + 1] = item end
    end
  end
  table.sort(results, function(a, b)
    if a.ratio and b.ratio and a.ratio ~= b.ratio then return a.ratio < b.ratio end
    if (a.ratio ~= nil) ~= (b.ratio ~= nil) then return a.ratio ~= nil end
    if a.total and b.total and a.total ~= b.total then return a.total < b.total end
    if (a.total ~= nil) ~= (b.total ~= nil) then return a.total ~= nil end
    if (a.crateQuote.cost ~= nil) ~= (b.crateQuote.cost ~= nil) then return a.crateQuote.cost ~= nil end
    return a.key < b.key
  end)
  return results
end

-- Resolve the actual item rarity; a same-named crate is not interchangeable.
function W.PricedOrder(order, quality, source, settings)
  if not quality or not source or not source.books then return end
  settings = setmetatable({showUnavailable = true}, {__index = settings or W.db})
  for _, item in ipairs(W.Evaluate({order}, source.books, settings,
    source.scannedAt, source.incomplete, source.targeted)) do
    if item.quality == quality then return item end
  end
end

-- Reference the cheapest known crate across the latest available prices.
-- This is a market-value comparison; owned inventory never reprices it.
function W.BestFavorCost(source, settings)
  local best
  settings = setmetatable({showUnavailable = true}, {__index = settings or W.db})
  for _, item in ipairs(W.Evaluate(WaylaidCostCrates, source.books, settings,
    source.scannedAt, source.incomplete, source.targeted)) do
    if item.ratio and (not best or item.ratio < best.ratio) then best = item end
  end
  return best and best.ratio, best and best.estimated
end

function W.FavorValueText(current, best)
  if current == nil or best == nil then return W.Text("—") end
  local difference = current - best
  if math.abs(difference) < 0.0000001 * math.max(1, math.abs(current), math.abs(best)) then
    return "|cff1eff00" .. W.Text("Best value") .. "|r"
  end
  local color = difference < 0 and "|cff1eff00" or "|cffff6060"
  -- A zero/negative net baseline has no useful percentage denominator.
  local value = best > 0 and string.format("%+.1f%%", difference / best * 100)
    or ((difference > 0 and "+" or "") .. W.Price(difference))
  return color .. value .. "|r"
end

function W.FavorUnitIcon()
  local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(3402)
  local icon = info and info.iconFileID or "Interface\\Icons\\INV_Misc_QuestionMark"
  return W.SafeText("|T" .. icon .. ":14:14|t ×1")
end

function W.AddFavorCostTooltip(tooltip, order, quality, ratio)
  local settings = W.TooltipSettings(tooltip)
  if settings.tooltipFavorCost ~= false then
    W.TooltipGroup(tooltip, "tooltipFavorCost")
    tooltip:AddDoubleLine(W.Text("Cost / %s", W.FavorUnitIcon()), W.Price(ratio), 0.85, 0.88, 0.94, 1, 1, 1)
  end
  if settings.tooltipFavorValue ~= false then
    local source = W.ReceiptSource()
    local best, estimated = W.BestFavorCost(source, settings)
    W.TooltipGroup(tooltip, "tooltipFavorValue")
    tooltip:AddDoubleLine(W.Text("%s · vs. best", W.FavorUnitIcon()), W.FavorValueText(ratio, best), 0.85, 0.88, 0.94, 1, 1, 1)
    return ratio ~= nil and best ~= nil and estimated
  end
end
