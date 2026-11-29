-- Local configuration bridge. No actions are performed by this API.
local _, ns = ...
DruidMinimalInventoryAPI = {
  Classify = function(id, link, location, fresh)
    if fresh then ns.ClearCache() end
    return ns.Classify(id, link, location)
  end,
  Prices = ns.GetPrices,
  Invalidate = ns.ClearCache,
  ProfessionCacheReady = ns.ProfessionCacheReady,
}
