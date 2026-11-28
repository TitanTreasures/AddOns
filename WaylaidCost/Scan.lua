local _, W = ...
-- One user-started, sequential search session. No purchases, replication or
-- background refresh. All callbacks are tied to their session and operation.
local active, internalRequest, hooked
local searchTimes = {}
local function trimSearchTimes()
  while searchTimes[1] and GetTime() - searchTimes[1] >= 60.1 do table.remove(searchTimes, 1) end
end
local function normalize(name)
  return name:gsub("\194\160", " "):gsub("’", "'"):gsub("%s+", " "):gsub("%s*:%s*", ": "):match("^%s*(.-)%s*$"):lower()
end
local function keyID(key)
  return table.concat({key.itemID or 0, key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0}, ":")
end
local function status(s, text)
  if active ~= s then return end
  W.message = text
  s.statusText = text
  W.scanProgress = {mode=s.scanMode, kind=s.kind, session=s.progressSession,
    phase=s.fastWanted and "items" or s.progressPhase or "loading",
    completed=s.fastCompleted or s.completed, total=s.fastTotal or s.total, results=s.progressResults or 0}
  W.Draw()
end
local function finish(s, errorText)
  if active ~= s then return end
  active = nil; W.scanning = false; W.runningMode = nil
  W.scanError = errorText ~= nil
  if errorText then
    W.scanProgress = nil
    W.message = errorText .. (W.scannedAt and " · Previous snapshot kept." or " · No new snapshot saved.")
  else
    W.books, W.scannedAt, W.targeted = s.books, time(), true
    W.scanMode = s.scanMode
    W.auctionatorSource = nil
    W.incomplete, W.scanTimeUnknown = false, false
    W.message = string.format("%d orders · %d goods · %d requests · %.1f s", s.crateCount, #s.materials, s.requests, GetTime() - s.started)
    W.scanCache.snapshots[s.kind] = {schema = 2, locale = W.Locale(), books = W.books,
      scannedAt = W.scannedAt, targeted = true, mode = W.scanMode, kind = s.kind}
    local complete = {mode=s.scanMode, kind=s.kind, phase="complete", completed=1, total=1}
    W.scanProgress = complete
    C_Timer.After(3, function()
      if W.scanProgress == complete then W.scanProgress = nil; W.Draw() end
    end)
  end
  W.Refresh()
end
function W.CancelScan(reason)
  if active then finish(active, reason or "Scan stopped") end
end
local function operation(s, text)
  s.operation = {}; s.waiting = false; s.pending = nil
  s.deadline = GetTime() + 45
  local op = s.operation
  status(s, text)
  local function watchdog()
    if active ~= s or s.operation ~= op then return end
    local remaining = s.deadline - GetTime()
    if remaining > 0 then C_Timer.After(remaining, watchdog)
    else finish(s, "Incomplete auction response or timeout: " .. (s.statusText or text)) end
  end
  C_Timer.After(45, watchdog)
  return op
end
local function request(s, fn, search)
  local op = s.operation
  local pending = {}; s.pending = pending
  local polling = false
  local function send()
    if active ~= s or s.operation ~= op or s.pending ~= pending then return end
    local api = C_AuctionHouse
    trimSearchTimes()
    local delay = search and #searchTimes >= 100 and math.max(0.01, searchTimes[1] + 60.1 - GetTime()) or 0
    if delay > 0 or not api.IsThrottledMessageSystemReady() then
      if delay > 0 then
        s.deadline = math.max(s.deadline, GetTime() + delay + 45)
        status(s, "Full Scan · search limit reached, resuming in " .. math.ceil(delay) .. " s")
      end
      if not polling then
        polling = true
        C_Timer.After(delay > 0 and delay or 0.1, function() polling = false; send() end)
      end
      return
    end
    s.pending = nil; s.waiting = true; s.deadline = GetTime() + 45
    s.requests = s.requests + 1
    if search then searchTimes[#searchTimes + 1] = GetTime() end
    internalRequest = true
    local ok = pcall(fn)
    internalRequest = false
    if not ok and active == s then finish(s, "The auction house rejected the search") end
  end
  pending.send = send
  send()
end
local function browse(s, text, wanted, done, classFilters, description, onBrowseFailure)
  s.progressPhase, s.progressResults = "browse", 0
  local op = operation(s, description or text)
  s.mode, s.browseEntries, s.browseSeen = "browse", {}, {}
  s.onBrowseFailure = onBrowseFailure
  s.browseWantedIDs = (s.scanMode == "fast" or W.Locale() ~= "enUS") and wanted or nil
  s.browseDone = function()
    local metadataDeadline = GetTime() + 2
    -- Item key metadata can arrive after the browse results. Missing metadata
    -- is never interpreted as an absent item or an unknown commodity mode.
    local function resolve()
      if active ~= s or s.operation ~= op then return end
      local matches = {}
      for _, entry in ipairs(s.browseEntries) do
        local id = entry.itemKey.itemID
        local name = wanted[id]
        local info = C_AuctionHouse.GetItemKeyInfo(entry.itemKey)
        local writItem = s.writItems and s.writItems[id]
        if writItem then
          -- A multi-unit quote needs the summary price's sale type.
          if writItem.multiUnit and type(entry.totalQuantity) == "number" and entry.totalQuantity > 0
            and type(entry.minPrice) == "number" and entry.minPrice > 0
            and (not info or type(info.isCommodity) ~= "boolean") and GetTime() < metadataDeadline then
            C_Timer.After(0.2, resolve); return
          end
          info = {quality = info and info.quality or writItem.quality,
            iconFileID = info and info.iconFileID or writItem.icon,
            isCommodity = info and info.isCommodity}
        elseif not info or (not name and not info.itemName) or type(info.isCommodity) ~= "boolean" or not info.quality then
          C_Timer.After(0.2, resolve); return
        end
        name = name or wanted[normalize(info.itemName)]
        if name then matches[#matches + 1] = {key = entry.itemKey, info = info, name = name, summary = entry} end
      end
      s.mode = nil
      done(matches)
    end
    resolve()
  end
  request(s, function()
    C_AuctionHouse.SendBrowseQuery({searchString = text, sorts = {}, filters = {}, itemClassFilters = classFilters or {}})
  end)
end
local function searchKeys(s, matches, done)
  local index = 0
  local function nextKey()
    if active ~= s then return end
    index = index + 1
    local match = matches[index]
    if not match then done(); return end
    local current = s.phase == "Orders" and index or s.completed + 1
    s.progressPhase = s.phase == "Orders" and "orders" or "materials"
    operation(s, s.phase .. " " .. current .. "/" .. s.total .. " · " .. match.name)
    s.mode, s.match = "search", match
    s.searchDone = function()
      if s.phase == "Orders" then s.completed = index end
      nextKey()
    end
    request(s, function() C_AuctionHouse.SendSearchQuery(match.key, {}, true) end, true)
  end
  nextKey()
end
local function searchResponse(s)
  local api, match = C_AuctionHouse, s.match
  if not api.HasSearchResults(match.key) then return end
  local commodity, id = match.info.isCommodity, match.key.itemID
  local full = commodity and api.HasFullCommoditySearchResults(id) or (not commodity and api.HasFullItemSearchResults(match.key))
  s.waiting = false
  if not full then
    request(s, function()
      if commodity then api.RequestMoreCommoditySearchResults(id) else api.RequestMoreItemSearchResults(match.key) end
    end)
    return
  end
  local count = commodity and api.GetNumCommoditySearchResults(id) or api.GetNumItemSearchResults(match.key)
  local book = s.books[match.name]
  for i = 1, count do
    local result
    if commodity then result = api.GetCommoditySearchResultInfo(id, i) else result = api.GetItemSearchResultInfo(match.key, i) end
    if not result or not result.quantity or result.quantity <= 0 or (commodity and not result.unitPrice) then
      finish(s, "Price or quantity not loaded: " .. match.name); return
    end
    -- numOwnerItems allows an aggregated commodity price level to contain
    -- both the player's units and other sellers' units.
    local ownCount = commodity and math.min(result.quantity, result.numOwnerItems or 0) or 0
    local own = result.containsOwnerItem or result.containsAccountItem or false
    local function add(quantity, isOwn)
      if quantity <= 0 then return end
      book[#book + 1] = {count = quantity, buyout = commodity and result.unitPrice * quantity or (result.buyoutAmount or 0),
        quality = match.info.quality, itemID = id, icon = match.info.iconFileID, own = isOwn, isCommodity = commodity}
    end
    if commodity and ownCount > 0 and not result.containsAccountItem then
      add(ownCount, true); add(result.quantity - ownCount, false)
    else add(result.quantity, own) end
  end
  s.mode = nil; s.searchDone()
end
local events = CreateFrame("Frame")
for _, event in ipairs({"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
  "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY"}) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, payload)
  local s = active
  if s and event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" and s.pending then s.pending.send(); return end
  if not s or not s.waiting then return end
  if event == "AUCTION_HOUSE_BROWSE_FAILURE" and s.mode == "browse" and s.onBrowseFailure then
    s.onBrowseFailure(); return
  end
  if event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" or (s.mode == "browse" and event == "AUCTION_HOUSE_BROWSE_FAILURE") then
    finish(s, "Search rejected by the auction house; try again later"); return
  end
  if s.mode == "browse" and (event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED") then
    local results = event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and payload or C_AuctionHouse.GetBrowseResults()
    for _, entry in ipairs(results or {}) do
      -- Broad ID-based scans keep only catalog rows as pages arrive.
      if not s.browseWantedIDs or s.browseWantedIDs[entry.itemKey.itemID] then
        local id = keyID(entry.itemKey)
        if not s.browseSeen[id] then s.browseSeen[id] = true; s.browseEntries[#s.browseEntries + 1] = entry end
      end
      -- The catalogue gives a fixed total even when the server page count is
      -- unknown. Count each requested item once, across all category queries.
      local itemID = entry.itemKey.itemID
      if s.fastWanted and s.fastWanted[itemID] and not s.fastSeen[itemID] then
        s.fastSeen[itemID] = true; s.fastCompleted = s.fastCompleted + 1
      end
    end
    s.waiting = false
    s.progressResults = #s.browseEntries
    status(s, s.statusText)
    if C_AuctionHouse.HasFullBrowseResults() then s.browseDone()
    else request(s, function() C_AuctionHouse.RequestMoreBrowseResults() end) end
  elseif s.mode == "search" then
    local commodity = s.match.info.isCommodity
    if commodity and (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED") and payload == s.match.key.itemID then
      searchResponse(s)
    elseif not commodity and (event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED") and type(payload) == "table" and keyID(payload) == keyID(s.match.key) then
      searchResponse(s)
    end
  end
end)
local function addEstimates(s, matches, priced)
  for _, match in ipairs(matches) do
    local summary = match.summary
    if type(summary.minPrice) ~= "number" or type(summary.totalQuantity) ~= "number" then
      finish(s, "Incomplete auction summary: " .. match.name); return false
    end
    if summary.totalQuantity > 0 and (not priced or priced[match.key.itemID]) then
      local book = s.books[match.name]
      book[#book + 1] = {count = summary.totalQuantity, minPrice = summary.minPrice,
        quality = match.info.quality, itemID = match.key.itemID, icon = match.info.iconFileID,
        containsOwnerItem = summary.containsOwnerItem, isCommodity = match.info.isCommodity}
    end
  end
  return true
end
local function fullMaterials(s)
  if #s.materials == 0 then finish(s); return end
  local names = {}
  for _, name in ipairs(s.materials) do
    names[normalize(name)] = name
    if W.itemIDs[name] then names[W.itemIDs[name]] = name end
  end
  browse(s, "", names, function(matches)
    local keysByName = {}
    for _, match in ipairs(matches) do
      local keys = keysByName[match.name] or {}
      keysByName[match.name] = keys
      keys[#keys + 1] = match
    end
    local function nextMaterial()
      if active ~= s then return end
      local name = s.materials[s.completed + 1]
      if not name then finish(s); return end
      local function verify(keys)
        searchKeys(s, keys, function() s.completed = s.completed + 1; nextMaterial() end)
      end
      if keysByName[name] then
        verify(keysByName[name])
      else
        -- Category absence is not global absence: check other categories too.
        local wanted = {[normalize(name)] = name}
        if W.itemIDs[name] then wanted[W.itemIDs[name]] = name end
        browse(s, s.localizedNames[name] or name, wanted, verify)
        status(s, "Materials " .. (s.completed + 1) .. "/" .. s.total .. " · " .. name)
      end
    end
    nextMaterial()
  end, {{classID = Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods or 7}})
  status(s, "Full Scan · locating Trade Goods")
end
local function fastScan(s, catalog)
  local wanted, orderQuality, multiUnit = {}, {}, {}
  for _, order in ipairs(catalog) do
    if order.itemID then
      wanted[order.itemID] = order.name
      orderQuality[order.itemID] = order.quality
    end
    s.books[order.name] = {estimated = true}
    for _, bundle in ipairs(order.bundles) do
      local name = bundle[2]
      local id = bundle[3] or order.requiredItemID
      if id and bundle[1] > 1 then multiUnit[id] = true end
      if id and not s.books[name] then
        wanted[id] = name
        s.books[name] = {estimated = true}
        s.materials[#s.materials + 1] = name
      end
    end
  end
  s.fastWanted, s.fastSeen, s.fastCompleted, s.fastTotal = {}, {}, 0, 0
  for id in pairs(wanted) do s.fastWanted[id] = true; s.fastTotal = s.fastTotal + 1 end
  local description = "Fast Scan · Auction summaries"
  local function complete()
    for _, order in ipairs(catalog) do
      if #s.books[order.name] > 0 then s.crateCount = s.crateCount + 1 end
    end
    finish(s)
  end
  if s.kind ~= "writs" then
    browse(s, "", wanted, function(matches)
      if addEstimates(s, matches) then complete() end
    end, nil, description)
    return
  end

  local getItemInfo = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local getInventoryType = C_Item and C_Item.GetItemInventoryTypeByID
  local itemClasses = Enum and Enum.ItemClass
  local projectileClass = itemClasses and itemClasses.Projectile or 6
  local armorClass = itemClasses and itemClasses.Armor or 4
  local filters, armorFilters, seen = {}, {}, {}
  local armorItems, otherItems = {}, {}
  s.writItems = {}
  for id, name in pairs(wanted) do
    local icon, classID, subClassID
    if getItemInfo then icon, classID, subClassID = select(5, getItemInfo(id)) end
    -- Crafted Solid Shot belongs to Ammo (the Projectile class).
    if id == 8069 then classID, subClassID = projectileClass, nil end
    s.writItems[id] = {quality = orderQuality[id], icon = icon, multiUnit = multiUnit[id]}
    local items = classID == armorClass and armorItems or otherItems
    items[id] = name
    if type(classID) == "number" and classID >= 0 then
      if classID == projectileClass or type(subClassID) ~= "number" or subClassID < 0 then subClassID = nil end
      local inventoryType
      if classID == armorClass then
        inventoryType = getInventoryType and getInventoryType(id)
        if inventoryType == 0 then inventoryType = nil end
      end
      local key = classID .. ":" .. (subClassID or "*") .. ":" .. (inventoryType or "*")
      if not seen[key] then
        local group = classID == armorClass and armorFilters or filters
        group[#group + 1] = {classID = classID, subClassID = subClassID, inventoryType = inventoryType}
        seen[key] = true
      end
    end
  end
  local missing = wanted
  local function browseMissing()
    if not next(missing) then complete(); return end
    browse(s, "", missing, function(matches)
      if addEstimates(s, matches) then complete() end
    end, nil, description)
  end
  local function recordPrices(matches)
    local priced = {}
    for _, match in ipairs(matches) do
      if type(match.summary.minPrice) == "number" and match.summary.minPrice > 0
        and type(match.summary.totalQuantity) == "number" and match.summary.totalQuantity > 0
        and (not multiUnit[match.key.itemID] or type(match.info.isCommodity) == "boolean") then
        priced[match.key.itemID] = true
      end
    end
    if not addEstimates(s, matches, priced) then return false end
    for id in pairs(priced) do missing[id] = nil end
    return true
  end
  local function browseArmor()
    if #armorFilters == 0 then browseMissing(); return end
    browse(s, "", armorItems, function(matches)
      if recordPrices(matches) then browseMissing() end
    end, armorFilters, description, browseMissing)
  end
  if #filters == 0 then browseArmor(); return end
  -- Armor gets a separate browse using the client's subclass and slot filters.
  -- An unfiltered browse still checks IDs missed by either category request.
  browse(s, "", otherItems, function(matches)
    if recordPrices(matches) then browseArmor() end
  end, filters, description, browseArmor)
end
function W.StartTargetedScan(mode)
  if active then return end
  local kind = W.IsWritView() and "writs" or "waylaid"
  mode = (kind == "writs" or mode == "fast") and "fast" or "full"
  local api = C_AuctionHouse
  local required = {"SendBrowseQuery", "GetBrowseResults", "HasFullBrowseResults", "RequestMoreBrowseResults",
    "GetItemKeyInfo", "IsThrottledMessageSystemReady"}
  if mode == "full" then
    for _, name in ipairs({"SendSearchQuery", "HasSearchResults", "HasFullCommoditySearchResults", "HasFullItemSearchResults",
      "RequestMoreCommoditySearchResults", "RequestMoreItemSearchResults", "GetNumCommoditySearchResults",
      "GetNumItemSearchResults", "GetCommoditySearchResultInfo", "GetItemSearchResultInfo"}) do
      required[#required + 1] = name
    end
  end
  for _, name in ipairs(required) do
    if not api or not api[name] then
      W.scanProgress = nil; W.scanError = true; W.message = "Targeted scans unavailable on this client: " .. name; W.Draw(); return
    end
  end
  local localizedNames = {}
  if not hooked then
    hooked = true
    -- Search buffers are shared with Blizzard and other addons. Yield ownership
    -- if another search is started, rather than assigning its prices to ours.
    for _, name in ipairs({"SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "RequestMoreBrowseResults", "RequestMoreCommoditySearchResults",
      "RequestMoreItemSearchResults", "RefreshCommoditySearchResults", "RefreshItemSearchResults", "SearchForItemKeys", "SearchForFavorites"}) do
      if api[name] then hooksecurefunc(api, name, function()
        if not internalRequest and (name == "SendSearchQuery" or name == "SendSellSearchQuery") then
          trimSearchTimes(); searchTimes[#searchTimes + 1] = GetTime()
        end
        if active and not internalRequest then W.CancelScan("Scan interrupted by another auction house search") end
      end) end
    end
  end
  local catalog = W.GetCatalog()
  local s = {books = {}, materials = {}, completed = 0, total = 0, phase = "Orders", crateCount = 0,
    scanMode = mode, requests = 0, started = GetTime(), kind = kind, localizedNames = localizedNames,
    progressSession = {}}
  active = s; W.scanning = true; W.runningMode = mode; W.scanError = false
  if mode == "fast" then fastScan(s, catalog); return end

  local names = {}
  for _, crate in ipairs(catalog) do
    names[normalize(crate.name)] = crate.name
    if crate.itemID then names[crate.itemID] = crate.name end
    s.books[crate.name] = {}
  end
  local function startBrowse()
  -- Use catalog IDs on localized clients.
  browse(s, W.Locale() == "enUS" and "Waylaid Crate" or "", names, function(matches)
    s.total = #matches
    local function cratesReady()
      local seen = {}
      for _, crate in ipairs(catalog) do
        local q = W.Quote(s.books[crate.name], 1, true)
        if q.cost then
          s.crateCount = s.crateCount + 1
          for _, bundle in ipairs(crate.bundles) do
            local name = bundle[2]
            if not seen[name] then seen[name] = true; s.materials[#s.materials + 1] = name; s.books[name] = {} end
          end
        end
      end
      table.sort(s.materials)
      s.phase, s.completed, s.total = "Materials", 0, #s.materials
      fullMaterials(s)
    end
    searchKeys(s, matches, cratesReady)
  end)
  status(s, "Full Scan · Waylaid Crates")
  end
  if W.Locale() == "enUS" then startBrowse(); return end
  -- A cold client needs item data before name-search fallback can be safe.
  -- Keep the user's scan active while it loads instead of requiring a second click.
  local op = operation(s, "Loading localized item data…")
  local requested, lastMissing = {}, nil
  local function prepare()
    if active ~= s or s.operation ~= op then return end
    local missing, seen = 0, {}
    for _, order in ipairs(catalog) do
      local names = {order.name}
      for _, bundle in ipairs(order.bundles) do names[#names + 1] = bundle[2] end
      for _, name in ipairs(names) do
        if not seen[name] then
          seen[name] = true
          localizedNames[name] = W.LocalItemName(name)
          if not localizedNames[name] then
            local id = W.itemIDs[name]
            if not id then finish(s, "Missing catalog item ID: " .. name); return end
            missing = missing + 1
            if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
              requested[id] = true; C_Item.RequestLoadItemDataByID(id)
            end
          end
        end
      end
    end
    if missing == 0 then startBrowse(); return end
    if lastMissing ~= missing then
      lastMissing = missing
      status(s, string.format("Loading localized item data: %d remaining", missing))
    end
    C_Timer.After(0.2, prepare)
  end
  prepare()
end
