local _, W = ...
W.tooltipShiftDefaults = {tooltipUnitPrices=true, tooltipPriceSource=true, tooltipStock=true,
  tooltipInventory=true, tooltipFavorValue=true}

function W.TooltipFieldMode(key, settings)
  settings = settings or W.db or {}
  if settings[key] == false then return "hidden" end
  return settings.tooltipVisibility and settings.tooltipVisibility[key] == "shift" and "shift" or "always"
end

function W.BuildAuctionGuide(panel)
  local guide = W.CreateGuideFrame(panel)
  panel.auctionGuide = guide
  guide.next = guide.finish
  local steps = {
    {"Click Waylaid Crates", "Find the lowest gold cost per Merchant's Favor.", panel.viewTabs.waylaid, "click"},
    {"Find prices with Fast Scan", "Quick prices for this tab. You can continue without starting a scan.", panel.fast},
    {"50 base rep from Friendly", "%s costs %s. Use it with one empty crate for 50 base reputation.", panel.repComparison},
    {"Hover the reputation comparison", "Up marks the cheaper method; down marks the dearer one. Hover to compare gold per reputation.", panel.repComparison, "hover"},
    {"Click Craftsman's Writs", "Switch to reputation: Writ prices and planning are separate from Crates.", panel.viewTabs.writs, "click"},
    {"Hover your reputation goal", "Fast Scan adds zone costs. Left-click changes the goal; right-click sets your amount.", panel.progress, "hover"},
    {"Click a name to search", "Expand an order for its goods. /wcrate config opens settings and filters.", panel.scroll},
  }
  function guide:SetStep(step)
    if step == 6 and not W.IsWritView() then step = 5 end
    if step == 5 and not W.db.enableWrits then
      W.db.auctionTourRestore = {enableWrits=false, kind=W.db.orderKind}
      W.db.enableWrits = true; W.Refresh()
    end
    self.step, self.actionDone = step, false
    local entry = steps[step]
    local title, body, target = entry[1], entry[2], entry[3]
    if step == 2 and W.db.auctionatorOnly and not W.scanning then
      title, body, target = "I only scan with Auctionator",
        "Scan with Auctionator to load prices. Hover the warning icon for stock and planning limits.", panel.auctionatorInfo
    elseif step == 6 and W.db.auctionatorOnly then
      body = "View zone costs from saved prices. Left-click changes the goal; right-click sets your amount."
    end
    self:ClearAllPoints(); self:SetPoint("TOPLEFT", panel, "TOPLEFT", 25, -160)
    self:SetCopy("Waylaid", step, #steps, W.Text(title),
      step == 3 and W.Text(body, W.ReceiptIcon(20), W.ReceiptFavorText(W.Receipt.favor)) or W.Text(body))
    self.next:SetText(W.Text(step == #steps and "Finish" or "Next"))
    self.next:SetEnabled(not entry[4]); self.next:Show(); self.skip:Show()
    self:SetTarget(target)
  end
  function guide:Offer(replay)
    if self.active or (W.db.auctionTourSeen and not replay) then return false end
    W.db.auctionTourSeen = true
    self.active = true; self.dim:Show(); self:Show(); self:SetStep(1)
    return true
  end
  function guide:Stop(completed)
    if not self.active then return end
    self.active = false
    if completed then W.db.auctionGuideCompleted = true end
    self:SetTarget(nil); self.dim:Hide(); self.hover:Hide(); self:Hide()
    if W.RestoreAuctionPractice() then W.LoadSnapshot(); W.Refresh() end
  end
  guide.next:SetScript("OnClick", function()
    if not guide.active or (steps[guide.step][4] and not guide.actionDone) then return end
    if guide.step == #steps then guide:Stop(true) else guide:SetStep(guide.step + 1) end
  end)
  for _, target in ipairs({panel.repComparison, panel.progress}) do
    target:HookScript("OnEnter", function(self)
      if guide.active and steps[guide.step][4] == "hover" and guide.target == self then
        if guide.step == 6 and not W.IsWritView() then guide:SetStep(5); return end
        guide.actionDone = true; guide.next:Enable()
      end
    end)
  end
  for _, entry in ipairs({{1,"waylaid"},{5,"writs"}}) do
    local expected, kind = entry[1], entry[2]
    panel.viewTabs[kind]:HookScript("OnClick", function()
      if guide.active and guide.step == expected and W.IsWritView() == (kind == "writs") then guide:SetStep(expected + 1) end
    end)
  end
end

function W.RestoreAuctionPractice()
  local saved = W.db and W.db.auctionTourRestore
  if type(saved) ~= "table" then return false end
  W.db.enableWrits = saved.enableWrits ~= false
  W.db.orderKind = W.db.enableWrits and saved.kind == "writs" and "writs" or "waylaid"
  W.db.auctionTourRestore = nil
  return true
end
function W.TooltipFieldVisible(key, settings)
  local mode = W.TooltipFieldMode(key, settings)
  return mode == "always" or (mode == "shift" and IsShiftKeyDown and IsShiftKeyDown()) or false
end
function W.SetTooltipFieldMode(key, mode)
  if mode ~= "hidden" and mode ~= "always" and mode ~= "shift" then return end
  W.db.tooltipVisibility = W.db.tooltipVisibility or {}
  W.db[key] = mode ~= "hidden"
  W.db.tooltipVisibility[key] = mode == "shift" and "shift" or nil
  W.db.tooltipStyle = "custom"
  if key == "tooltipInventory" then W.CaptureBankInventory() end
end
function W.InitTooltipVisibility()
  W.db.tooltipVisibility = W.db.tooltipVisibility or {}
  if W.db.tooltipVisibilityVersion == 1 then return end
  for key in pairs(W.tooltipShiftDefaults) do
    if W.db[key] and W.db.tooltipVisibility[key] == nil then W.db.tooltipVisibility[key] = "shift" end
  end
  W.db.tooltipVisibilityVersion = 1
end

-- Restore a practice choice even if the client reloaded during the tutorial.
function W.RestoreTooltipPractice()
  local saved = W.db and W.db.tooltipTourRestore
  if type(saved) ~= "table" then return end
  W.db.tooltipDelivery = saved.enabled ~= false
  W.db.tooltipVisibility = W.db.tooltipVisibility or {}
  W.db.tooltipVisibility.tooltipDelivery = saved.visibility == "shift" and "shift" or nil
  if saved.style == "simple" or saved.style == "detailed" or saved.style == "custom" then W.db.tooltipStyle = saved.style end
  W.db.tooltipTourRestore = nil
end
-- Only the native tooltip explicitly owned by our settings gets preview options.
function W.TooltipPreview(tooltip)
  local preview = tooltip and tooltip.__waylaidCostPreview
  if type(preview) == "table" and (preview.rendering
    or (tooltip.GetOwner and tooltip:GetOwner() == preview.owner)) then return preview end
end
function W.TooltipSettings(tooltip)
  local preview = W.TooltipPreview(tooltip)
  local settings = preview and preview.settings or W.db or {}
  if IsShiftKeyDown and IsShiftKeyDown() then return settings end
  local hidden = {}
  for key, mode in pairs(settings.tooltipVisibility or {}) do if mode == "shift" then hidden[key] = false end end
  if not next(hidden) then return settings end
  return setmetatable(hidden, {__index=settings})
end
function W.TooltipGroupMatches(group, key)
  return group == key or (type(group) == "table" and group[key])
end
function W.TooltipGroup(tooltip, key)
  local preview = W.TooltipPreview(tooltip)
  if preview then
    local count = tooltip:NumLines()
    if preview.lineStart then
      for i = preview.lineStart, count do preview.groups[i] = preview.group end
    end
    preview.addonStart = preview.addonStart or count + 1
    preview.addonEnd = count
    preview.lineStart, preview.group = count + 1, key
  end
end
local catalog = {}
local cratesByMaterialID = {}
local writsByMaterialID = {}
local function normalize(name)
  return name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", " ")
    :gsub("’", "'"):gsub("%s+", " "):gsub("%s*:%s*", ": "):match("^%s*(.-)%s*$"):lower()
end
for _, crate in ipairs(WaylaidCostCrates) do
  catalog[normalize(crate.name)] = crate
  for _, bundle in ipairs(crate.bundles) do
    local id = bundle[3]
    local crates = cratesByMaterialID[id] or {}
    crates[crate.name] = crate
    cratesByMaterialID[id] = crates
  end
end
for _, writ in ipairs(WaylaidCostWrits) do
  catalog[normalize(writ.name)] = writ
  local id = writ.requiredItemID
  local writs = writsByMaterialID[id] or {}
  writs[#writs + 1] = writ
  writsByMaterialID[id] = writs
end

-- Recipe indicators and item tooltips share the same output-item ID mappings.
function W.MaterialUsageForItem(itemID, settings)
  settings = settings or W.db or {}
  return cratesByMaterialID[itemID], settings.enableWrits and writsByMaterialID[itemID] or nil
end

function W.AddUsageAttribution(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  if not name then tooltip:AddLine("WaylaidCost", 0.5, 0.55, 0.6); return end
  -- Reserve one native line, then draw small text without changing pooled fonts.
  tooltip:AddLine(" ")
  local line = _G[name .. "TextLeft" .. tooltip:NumLines()]
  if not line then tooltip:AddLine("WaylaidCost", 0.5, 0.55, 0.6); return end
  local label = tooltip.__waylaidCostUsageAttribution
  if not label then
    label = tooltip:CreateFontString(nil, "OVERLAY")
    tooltip.__waylaidCostUsageAttribution = label
    label:SetFontObject("GameFontHighlightSmall")
    label:SetJustifyH("LEFT"); label:SetTextColor(0.5, 0.55, 0.6)
    label:SetText("WaylaidCost")
    tooltip:HookScript("OnHide", function() label:Hide() end)
    if tooltip.HasScript and tooltip:HasScript("OnTooltipCleared") then
      tooltip:HookScript("OnTooltipCleared", function() label:Hide() end)
    else
      hooksecurefunc(tooltip, "ClearLines", function() label:Hide() end)
    end
  end
  label:ClearAllPoints(); label:SetPoint("LEFT", line, "LEFT", 0, 0)
  label:Show()
end

local function addMaterialUsage(tooltip, orders, text)
  if not orders then return end
  local names = {}
  for _, order in pairs(orders) do names[#names + 1] = W.OrderName(order) end
  table.sort(names)
  tooltip:AddLine(W.SafeText(W.L(text, table.concat(names, ", "))), 1, 0.82, 0.45, true)
end

local function itemName(tooltip, data)
  local name, link
  if tooltip.GetItem then name, link = tooltip:GetItem() end
  if not name and data and data.id then
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getInfo then name = getInfo(data.id) end
  end
  if not name and data and data.lines and data.lines[1] then name = data.lines[1].leftText end
  return type(name) == "string" and name or nil, link or (data and data.id)
end
W.tooltipOptions = {
  {"tooltipUnitPrices", "Unit prices"},
  {"tooltipRewards", "Rewards and cost per reward",
    "Applies to crates and writs. Select Crate or Writ in the preview to configure either."},
  {"tooltipDelivery", "Delivery locations"},
  {"tooltipPriceSource", "Price source and age",
    "One source and age summary per tooltip. Mixed shows WaylaidCost age / Auctionator age. Auctionator ages are day buckets."},
  {"tooltipStock", "AH stock and purchase details"},
  {"tooltipCompletion", "Writ completion and reset"},
  {"tooltipFavorCost", "Gold per Merchant's Favor"},
  {"tooltipReceiptCost", "Gold per reputation with receipts"},
  {"tooltipFavorValue", "Value vs best Favor cost",
    "Compares gold per Favor with the cheapest crate in the latest available prices, across all crates. Owned items do not change market costs."},
  {"tooltipInventory", "Inventory and bank counts",
    "Shows your character's inventory, bank and missing goods. Open the bank to refresh its saved counts. Closed-bank values are last seen; prices remain market costs."},
}
function W.SetTooltipStyle(style)
  if style ~= "simple" and style ~= "detailed" and style ~= "custom" then return end
  W.db.tooltipStyle = style
  if style == "custom" then return end
  W.db.tooltipVisibility = {}
  for _, option in ipairs(W.tooltipOptions) do W.db[option[1]] = style == "detailed" or option[1] == "tooltipDelivery" end
  if style == "detailed" then
    for key in pairs(W.tooltipShiftDefaults) do W.db.tooltipVisibility[key] = "shift" end
  end
  W.db.tooltipExplanations = style == "simple" and "never" or "shift"
  W.CaptureBankInventory()
end
function W.UpdateTooltipShiftHint(tooltip, kind)
  local preview = W.TooltipPreview(tooltip)
  local settings = preview and preview.settings or W.db or {}
  local show = kind ~= "material" and settings.tooltipExplanations == "shift"
  for _, option in ipairs(W.tooltipOptions) do
    local key = option[1]
    local relevant = not ((kind == "writ" and (key == "tooltipFavorCost" or key == "tooltipFavorValue" or key == "tooltipReceiptCost"))
      or (kind == "crate" and (key == "tooltipCompletion" or key == "tooltipDelivery"))
      or (kind == "material" and key ~= "tooltipInventory")
      or (kind == "receipt" and key ~= "tooltipReceiptCost" and key ~= "tooltipStock" and key ~= "tooltipPriceSource"))
    if kind == "crateProgress" or kind == "writProgress" then
      relevant = key == "tooltipPriceSource" or key == "tooltipRewards" or (kind == "writProgress" and key == "tooltipDelivery")
    end
    if relevant and W.TooltipFieldMode(key, settings) == "shift" then show = true end
  end
  if preview and preview.exampleKey and W.TooltipFieldMode(preview.exampleKey, W.db) == "shift" then show = true end
  show = show and not (IsShiftKeyDown and IsShiftKeyDown())
  local hint = tooltip.__waylaidCostShiftHint
  if type(hint) ~= "table" and type(hint) ~= "userdata" then
    if not show or not tooltip.CreateFontString then return end
    hint = tooltip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if not hint then return end
    tooltip.__waylaidCostShiftHint = hint
    if tooltip.HookScript then
      tooltip:HookScript("OnHide", function() hint:Hide() end)
      if tooltip.HasScript and tooltip:HasScript("OnTooltipCleared") then
        tooltip:HookScript("OnTooltipCleared", function() hint:Hide() end)
      end
    end
  end
  hint:Hide()
  if not show then return end
  hint:ClearAllPoints()
  local bottom = tooltip.GetBottom and tooltip:GetBottom()
  if bottom and bottom < 22 then hint:SetPoint("BOTTOMLEFT", tooltip, "TOPLEFT", 8, 3)
  else hint:SetPoint("TOPLEFT", tooltip, "BOTTOMLEFT", 8, -3) end
  hint:SetWidth(math.max(100, tooltip:GetWidth() - 16)); hint:SetJustifyH("LEFT")
  hint:SetTextColor(0.55, 0.61, 0.7); hint:SetText(W.Text("Shift + hover: details")); hint:Show()
end
function W.ShowTooltipExplanations(settings)
  settings = settings or W.db
  local mode = settings and settings.tooltipExplanations or "never"
  return mode == "always" or (mode == "shift" and IsShiftKeyDown and IsShiftKeyDown())
end
function W.ShortTooltipAge(seconds)
  local minutes = math.max(0, math.floor(seconds / 60))
  if minutes < 60 then return W.Text("%d min", minutes) end
  if minutes < 1440 then return W.Text("%d h", math.floor(minutes / 60)) end
  return W.Text("%d d", math.floor(minutes / 1440))
end
function W.CollectTooltipPriceAge(ages, quote)
  if not quote or not quote.databaseEstimate then return end
  if type(quote.ageDays) ~= "number" then ages.unknown = true; return end
  ages.min = math.min(ages.min or quote.ageDays, quote.ageDays)
  ages.max = math.max(ages.max or quote.ageDays, quote.ageDays)
end
function W.AddTooltipPriceSource(tooltip, source, estimated, ages, settings)
  settings = settings or W.TooltipSettings(tooltip)
  if settings.tooltipPriceSource == false then
    W.TooltipGroup(tooltip, nil); W.AddEstimatedPriceNote(tooltip, estimated, source, settings); return
  end
  ages = ages or {}
  local scanAge = source.scannedAt and source.scannedAt > 0 and not source.timeUnknown
    and W.ShortTooltipAge(time() - source.scannedAt) or "?"
  local databaseAge = ages.min and W.Text("%d d", ages.min) or "?"
  if ages.min and ages.max ~= ages.min then databaseAge = databaseAge .. "-" .. W.Text("%d d", ages.max) end
  if ages.unknown and ages.min then databaseAge = databaseAge .. "+?" end
  local text
  if source.auctionatorSource == "mixed" then text = W.L("Mixed") .. " · " .. scanAge .. " / " .. databaseAge
  elseif source.auctionatorSource then text = "Auctionator · " .. databaseAge
  elseif source.scannedAt then text = W.L(source.mode == "fast" and "Fast Scan" or "Full Scan") .. " · " .. scanAge
  else text = W.L("No scan") end
  if source.incomplete then text = text .. " · " .. W.L("Incomplete") end
  local quiet = W.QuietAuctionatorEstimates(source, settings)
  if quiet then text = "|T" .. W.warningIcon .. ":12:12|t " .. text end
  local showEstimate = estimated and not quiet
  W.TooltipGroup(tooltip, "tooltipPriceSource")
  tooltip:AddDoubleLine(W.Text(showEstimate and "Estimated prices" or "Prices"), W.SafeText(text),
    showEstimate and 1 or 0.65, showEstimate and 0.55 or 0.74, showEstimate and 0.15 or 0.84, 0.65, 0.74, 0.84)
end

-- Append our own section instead of replacing Blizzard's item description or
-- modifying lines owned by another addon. Never send auction requests here.
function W.AppendItemTooltip(tooltip, data)
  if not W.db or not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) or tooltip.__waylaidCostItem then return end
  local settings = W.TooltipSettings(tooltip)
  if settings.itemTooltips == false and settings.materialTooltips == false then return end
  local name, itemReference = itemName(tooltip, data)
  local id = type(itemReference) == "number" and itemReference
    or (type(itemReference) == "string" and tonumber(itemReference:match("item:(%d+)")))
    or (data and data.id)
  local crate = W.ordersByID[id] or (W.Locale() == "enUS" and name and catalog[normalize(name)])
  if crate and (settings.itemTooltips == false or (crate.kind == "writ" and not settings.enableWrits)) then crate = nil end
  local materialCrates, materialWrits
  if settings.materialTooltips ~= false then
    local materialID = id or (W.Locale() == "enUS" and name and W.itemIDs[name])
    materialCrates, materialWrits = W.MaterialUsageForItem(materialID, settings)
  end
  local receipt = id == W.Receipt.itemID and settings.itemTooltips ~= false
  if not receipt and not crate and not materialCrates and not materialWrits then return end
  if not tooltip.__waylaidCostClearHook then
    tooltip.__waylaidCostClearHook = true
    hooksecurefunc(tooltip, "ClearLines", function()
      tooltip.__waylaidCostItem = nil
      if tooltip.__waylaidCostShiftHint then tooltip.__waylaidCostShiftHint:Hide() end
      local context = tooltip.__waylaidCostPreview
      if context then
        context.owner:ClearHighlights()
        context.groups, context.lineStart, context.addonStart = {}, nil, nil
        if not context.rendering then tooltip.__waylaidCostPreview = nil end
      end
    end)
  end
  tooltip.__waylaidCostItem = true
  if receipt then
    W.TooltipGroup(tooltip, "itemTooltips")
    W.AddReceiptItemTooltip(tooltip); W.TooltipGroup(tooltip, nil); W.UpdateTooltipShiftHint(tooltip, "receipt"); return
  end

  W.TooltipGroup(tooltip, "materialTooltips")
  if materialCrates or materialWrits then W.AddUsageAttribution(tooltip) end
  addMaterialUsage(tooltip, materialCrates, "Usable in Waylaid Crates: %s")
  addMaterialUsage(tooltip, materialWrits, "Usable on Writs: %s")
  if not crate then
    W.AddOwnedItemTooltip(tooltip, id or W.itemIDs[name])
    W.AddBankInventoryNote(tooltip)
    W.TooltipGroup(tooltip, nil); W.UpdateTooltipShiftHint(tooltip, "material"); return
  end

  local writs = crate.kind == "writ"
  local kind = writs and "writs" or "waylaid"
  local saved = W.GetSnapshot(kind)
  local source = W.ResolveAuctionatorPrices(saved, {crate}) or saved
  if not source and not W.auctionatorSource and kind == (W.IsWritView() and "writs" or "waylaid") then
    source = {books = W.books, scannedAt = W.scannedAt, incomplete = W.incomplete,
      targeted = W.targeted, mode = W.scanMode, timeUnknown = W.scanTimeUnknown}
  end
  source = source or {books = {}}
  local options, best = {}, nil
  for _, bundle in ipairs(crate.bundles) do
    local book = source.books[bundle[2]]
    local q = W.Quote(book, bundle[1], source.scannedAt, source.incomplete, source.targeted and book == nil)
    local option = {name = bundle[2], quantity = bundle[1], quote = q}
    options[#options + 1] = option
    if q.cost and (not best or q.cost < best.quote.cost) then best = option end
  end
  W.TooltipGroup(tooltip, "itemTooltips")
  tooltip:AddLine(W.Text(" "))
  local efficiency = settings.tooltipFavorCost ~= false or settings.tooltipReceiptCost ~= false or settings.tooltipFavorValue ~= false
  tooltip:AddLine(W.Text(writs and "WaylaidCost · requested goods only" or efficiency and "WaylaidCost" or "WaylaidCost · materials only"), 1, 0.82, 0.45)
  local estimatedPrices = false
  local quality
  if not writs then
    -- Same-named crates can have different rarities and rewards. Resolve the
    -- hovered item itself, never a matching auction or a name-only lookup.
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getInfo and itemReference then
      local _, _, itemQuality = getInfo(itemReference)
      quality = itemQuality
    end
  end
  if not writs and settings.tooltipRewards ~= false then
    W.TooltipGroup(tooltip, "tooltipRewards")
    local rewards = settings.rewards and settings.rewards[crate.family]
    local favor = quality and rewards and tonumber(rewards[quality])
    tooltip:AddDoubleLine(W.Text("Merchant's Favor (base)"),W.Text(favor and favor > 0 and ("+" .. favor)
      or (quality == nil and "Unknown rarity" or "Unknown / not set")), 0.85, 0.88, 0.94, 1, 0.82, 0.45)
    if settings.cashback then
      local cashback, estimated = W.Cashback(crate, quality)
      if cashback and cashback > 0 then
        tooltip:AddDoubleLine(W.Text("Cashback"), W.Price(cashback), 0.35, 1, 0.3, 0.35, 1, 0.3)
        estimatedPrices = estimatedPrices or estimated
      end
    end
  end
  local surplus, ownEstimate, ages = false, false, {}
  for _, option in ipairs(options) do
    W.TooltipGroup(tooltip, nil)
    local q = option.quote
    local text = option.quantity .. "× " .. W.ItemLabel(option.name)
    if option == best then text = "|cff1eff00" .. text .. "|r" end
    -- Goods totals are primary; unit averages and ownership share one optional
    -- detail row, rather than repeating a Total row for every component.
    tooltip:AddDoubleLine(W.Text(text), W.Price(q.cost), 0.85, 0.88, 0.94, 1, 1, 1)
    local unit
    if settings.tooltipUnitPrices ~= false and q.cost then
      unit = W.Text(W.Price(q.cost / (q.purchased or q.required)) .. " / unit")
    end
    W.AddOwnedItemTooltip(tooltip, W.itemIDs[option.name], option.quantity, unit)
    if q.cost then
      estimatedPrices = estimatedPrices or W.IsPriceEstimate(q, writs)
      W.CollectTooltipPriceAge(ages, q)
      if q.extra and q.extra > 0 then
        surplus = true
        if settings.tooltipStock ~= false then
          W.TooltipGroup(tooltip, "tooltipStock")
          tooltip:AddLine(W.Text("  Whole stacks: %d purchased, %d extra.", q.purchased, q.extra), 0.7, 0.75, 0.82, true)
        end
      end
      ownEstimate = ownEstimate or q.mayIncludeOwn
    elseif settings.tooltipStock ~= false then
      W.TooltipGroup(tooltip, "tooltipStock"); tooltip:AddLine(W.Text(W.Reason(q, writs)), 1, 0.68, 0.47, true)
    end
  end
  W.AddBankInventoryNote(tooltip)
  if not writs and (settings.tooltipFavorCost ~= false or settings.tooltipReceiptCost ~= false
    or settings.tooltipFavorValue ~= false) then
    local priced = W.PricedOrder(crate, quality, source, settings)
    W.CollectTooltipPriceAge(ages, priced and priced.crateQuote)
    estimatedPrices = W.AddFavorCostTooltip(tooltip, crate, quality, priced and priced.ratio) or estimatedPrices
    estimatedPrices = estimatedPrices or (priced and priced.estimated)
    if settings.tooltipReceiptCost ~= false then
      local empty = W.CheapestReceiptCrate(W.ReceiptSource())
      local conversion = W.ReceiptConversion(priced and priced.ratio, empty, priced and priced.estimated, settings)
      W.AddReceiptAlternative(tooltip, conversion)
      estimatedPrices = estimatedPrices or (conversion and conversion.estimated)
    end
  end
  local explanations = W.ShowTooltipExplanations(settings)
  if explanations then
    W.TooltipGroup(tooltip, "tooltipExplanations")
    tooltip:AddLine(W.Text(" "))
    if not writs and settings.tooltipRewards ~= false then tooltip:AddLine(W.Text("Favor uses your configured tier and rarity reward; bonuses are excluded."), 0.65, 0.74, 0.84, true) end
    if best and not writs then tooltip:AddLine(W.Text("Green = cheapest priced filling option. Crate purchase not included."), 0.65, 0.74, 0.84, true) end
    if settings.tooltipUnitPrices ~= false then
      tooltip:AddLine(W.Text(surplus and "Unit averages use purchased quantities; totals include surplus units."
        or "Unit averages are rounded up for display; totals use unrounded prices."), 0.65, 0.74, 0.84, true)
    end
    if not writs and settings.tooltipFavorCost ~= false then
      tooltip:AddLine(W.Text("Cost per Favor includes the crate and filling goods, with the Cashback setting applied."), 0.65, 0.74, 0.84, true)
    end
    if not writs and settings.tooltipReceiptCost ~= false then
      tooltip:AddLine(W.Text("Receipt cost funds 15 Favor, adds the cheapest empty crate and applies cashback for 50 base reputation."), 0.65, 0.74, 0.84, true)
    end
  end
  if ownEstimate and settings.tooltipStock ~= false then W.TooltipGroup(tooltip, "tooltipStock"); tooltip:AddLine(W.Text("Summary stock includes your auctions; purchasable prices are not verified."), 1, 0.68, 0.47, true) end
  -- Demonstrate conditional details without inventing prices or changing the
  -- scan. The native item/link and all other addons' information stay real.
  local preview = W.TooltipPreview(tooltip)
  if preview and preview.exampleKey == "tooltipStock" and settings.tooltipStock ~= false and not surplus and not ownEstimate then
    W.TooltipGroup(tooltip, "tooltipStock")
    tooltip:AddLine(W.Text("Example (preview only)"), 1, 0.82, 0.45)
    tooltip:AddLine(W.Text("  Whole stacks: %d purchased, %d extra.", crate.bundles[1][1] + 5, 5), 0.7, 0.75, 0.82, true)
    tooltip:AddLine(W.Text("Summary stock includes your auctions; purchasable prices are not verified."), 1, 0.68, 0.47, true)
  end
  if writs then
    W.AddWritCompletion(tooltip, crate)
    W.AddWritDetails(tooltip, crate, false, explanations)
  end
  W.TooltipGroup(tooltip, nil)
  W.AddTooltipPriceSource(tooltip, source, estimatedPrices, ages)
  W.TooltipGroup(tooltip, nil)
  W.UpdateTooltipShiftHint(tooltip, writs and "writ" or "crate")
end

function W.InitItemTooltips()
  if W.itemTooltipsInitialized then return end
  W.itemTooltipsInitialized = true
  -- Read Shift during Blizzard's own bag/slot tooltip population; never rebuild
  -- or replace those contexts. Settings explicitly owns its separate link preview.
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      if tooltip == GameTooltip or tooltip == ItemRefTooltip then W.AppendItemTooltip(tooltip, data) end
    end)
  else
    for _, name in ipairs({"GameTooltip", "ItemRefTooltip"}) do
      local tooltip = _G[name]
      if tooltip and tooltip.HookScript and tooltip.HasScript and tooltip:HasScript("OnTooltipSetItem") then
        tooltip:HookScript("OnTooltipSetItem", W.AppendItemTooltip)
      end
    end
  end
end

-- Reuse Blizzard's link tooltip so native fonts and other addons participate.
-- Only explicit settings interactions rebuild it; bag/slot tooltips are untouched.
function W.BuildTooltipPreview(settings, page)
  local preview = CreateFrame("Frame", nil, page)
  settings.preview = preview
  preview:SetSize(340, 460); preview:SetPoint("TOPLEFT", page, "TOPLEFT", 460, -47)
  local function text(phrase, y, font)
    local line = preview:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", 12, y); line:SetWidth(310)
    line:SetJustifyH("LEFT"); line:SetWordWrap(true); line:SetText(W.Text(phrase))
    return line
  end
  text("Preview", -12, "GameFontNormal")
  text("Real item and saved prices. Hover an option to preview without saving.", -66):SetTextColor(0.65, 0.74, 0.84)
  preview.kind, preview.tabs, preview.highlights = "crate", {}, {}
  function preview:ClearHighlights()
    for _, region in ipairs(self.highlights) do region:Hide() end
  end
  function preview:ReleaseTooltip()
    local tip = self.tooltip
    self:ClearHighlights()
    if tip and tip.__waylaidCostPreview and tip.__waylaidCostPreview.owner == self then
      tip.__waylaidCostPreview = nil
    end
    if tip and tip:GetOwner() == self then tip:Hide() end
  end
  function preview:Render()
    if not self:IsShown() or self.rendering then return end
    local tip = ItemRefTooltip
    if not tip or not tip.SetHyperlink then return end
    self.rendering, self.tooltip = true, tip
    self:ClearHighlights()
    local key = self.hoverKey or self.focusKey
    local effective = setmetatable({enableWrits = true, itemTooltips = self.tutorial or W.db.itemTooltips}, {__index = W.db})
    effective.tooltipVisibility = {}
    for field, mode in pairs(W.db.tooltipVisibility or {}) do effective.tooltipVisibility[field] = mode end
    if self.hoverKey == "tooltipStyle" then
      if self.hoverValue ~= "custom" then
        for _, option in ipairs(W.tooltipOptions) do effective[option[1]] = self.hoverValue == "detailed" or option[1] == "tooltipDelivery" end
        effective.tooltipVisibility = {}
        if self.hoverValue == "detailed" then
          for field in pairs(W.tooltipShiftDefaults) do effective.tooltipVisibility[field] = "shift" end
        end
        effective.tooltipExplanations = self.hoverValue == "simple" and "never" or "shift"
      end
    elseif self.hoverKey == "tooltipExplanations" then effective.tooltipExplanations = self.hoverValue
    elseif self.hoverKey then
      effective[self.hoverKey] = self.hoverValue ~= "hidden"
      effective.tooltipVisibility[self.hoverKey] = self.hoverValue == "shift" and "shift" or nil
    end
    if self.hoverKey and self.hoverValue == nil and key ~= "tooltipStyle" and key ~= "tooltipExplanations" then
      effective.tooltipVisibility[key] = nil -- hovering a label locates its field without saving
    end
    if self.hoverKey and self.hoverKey ~= "materialTooltips" then effective.itemTooltips = true end
    local kind = self.kind
    if key == "materialTooltips" then kind = "material"
    elseif key == "tooltipDelivery" or key == "tooltipCompletion" then kind = "writ"
    elseif key == "tooltipFavorCost" or key == "tooltipReceiptCost" or key == "tooltipFavorValue" then kind = "crate"
    elseif key and kind == "material" then kind = "crate" end
    local order = kind == "writ" and W.ordersByID[264033] or W.ordersByID[248689]
    local id = kind == "material" and 4371 or order.itemID
    self.displayKind, self.itemID = kind, id
    local context = {owner = self, settings = effective, groups = {}, rendering = true, exampleKey = key}
    tip.__waylaidCostPreview = context
    tip:SetOwner(self, "ANCHOR_NONE")
    tip:ClearAllPoints(); tip:SetPoint("TOPLEFT", self, "TOPLEFT", 12, -112)
    -- Reset our duplicate guard explicitly: native C tooltip population need
    -- not invoke the Lua ClearLines hook when replacing an item internally.
    tip:ClearLines()
    local ok = pcall(tip.SetHyperlink, tip, "item:" .. id)
    if ok then
      W.AppendItemTooltip(tip, {id = id}) -- Legacy clients may not call a post processor.
      tip:Show()
      -- A native link's width depends on the item, locale and other addons.
      -- Fit the settings around that rendered width, including its close button,
      -- rather than shrinking the native tooltip or assuming a crate's width.
      local width = tip:GetWidth() * tip:GetEffectiveScale() / settings:GetEffectiveScale()
      -- Start wide enough for Writs and retain any extra room for this session
      -- so switching item types/fields does not repeatedly resize the window.
      settings.tooltipWidth = math.max(settings.tooltipWidth or 900, 460 + 12 + width + 24)
      settings:SetWidth(settings.tooltipWidth)
      self:SetWidth(settings:GetWidth() - 460 - 15)
      local highlight = key == "tooltipStyle" and "itemTooltips" or key
      local name, used = tip:GetName(), 0
      for i = context.addonStart or tip:NumLines() + 1, context.addonEnd or 0 do
        if highlight and (highlight == "itemTooltips" or W.TooltipGroupMatches(context.groups[i], highlight)) then
          local left, right = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
          if left then
            used = used + 1
            local region = self.highlights[used]
            if not region then region = tip:CreateTexture(nil, "BACKGROUND"); self.highlights[used] = region end
            region:ClearAllPoints(); region:SetPoint("TOPLEFT", left, "TOPLEFT", -2, 1)
            region:SetPoint("RIGHT", tip, "RIGHT", -8, 0)
            region:SetHeight(math.max(left:GetStringHeight(), right and right:GetStringHeight() or 0) + 2)
            region:SetColorTexture(1, 0.75, 0.12, 0.22); region:Show()
          end
        end
      end
    else self:ReleaseTooltip() end
    context.rendering, self.rendering = false, false
    for _, tab in ipairs(self.tabs) do tab:SetEnabled(tab.kind ~= kind) end
  end
  for i, entry in ipairs({{"crate", "Crate", 85}, {"writ", "Writ", 85}, {"material", "Materials", 110}}) do
    local kind = entry[1]
    local tab = CreateFrame("Button", nil, preview, "UIPanelButtonTemplate")
    tab:SetSize(entry[3], 23); tab:SetPoint("TOPLEFT", preview, "TOPLEFT", 12 + (i - 1) * 89, -35)
    tab:SetText(W.Text(entry[2])); tab.kind = kind
    tab:SetScript("OnClick", function()
      -- Rewards are shared by crates and writs. Keep the field selected while
      -- comparing those previews, including when its saved mode is Shift.
      local focus = kind ~= "material" and preview.focusKey == "tooltipRewards" and "tooltipRewards" or nil
      preview.kind, preview.hoverKey, preview.focusKey = kind, nil, focus; preview:Render()
    end)
    preview.tabs[#preview.tabs + 1] = tab
  end
  local function bind(control, key, value)
    control:HookScript("OnEnter", function()
      preview.hoverKey, preview.hoverValue = key, value; preview:Render()
    end)
    control:HookScript("OnLeave", function()
      preview.hoverKey, preview.hoverValue = nil, nil; preview:Render()
    end)
    control:HookScript("OnClick", function()
      preview.hoverKey, preview.hoverValue = nil, nil
      preview.focusKey = (key == "tooltipStyle" or key == "tooltipExplanations" or W.db[key]) and key or nil
      preview:Render()
    end)
  end
  for _, control in ipairs(settings.checks) do
    if control.key == "itemTooltips" or control.key == "materialTooltips" or control.key:match("^tooltip") then bind(control, control.key) end
  end
  for _, control in ipairs(settings.tooltipStyles) do bind(control, "tooltipStyle", control.mode) end
  for _, control in ipairs(settings.tooltipModes) do bind(control, "tooltipExplanations", control.mode) end
  for _, control in ipairs(settings.tooltipFieldLabels) do bind(control, control.key) end
  for _, control in ipairs(settings.tooltipFieldModes) do bind(control, control.key, control.mode) end
  preview:SetScript("OnShow", function(self)
    self:RegisterEvent("MODIFIER_STATE_CHANGED"); self:RegisterEvent("GET_ITEM_INFO_RECEIVED"); self:Render()
  end)
  preview:SetScript("OnEvent", function(self, event, key)
    if not self.tooltip or self.tooltip:GetOwner() ~= self then return end
    if (event == "MODIFIER_STATE_CHANGED" and key and key:find("SHIFT", 1, true))
      or (event == "GET_ITEM_INFO_RECEIVED" and key == self.itemID) then self:Render() end
  end)
  preview:SetScript("OnHide", function(self)
    self:UnregisterEvent("MODIFIER_STATE_CHANGED"); self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    self.hoverKey, self.focusKey = nil, nil; self:ReleaseTooltip()
  end)
  preview:Hide()
end

-- Shared spotlight visuals for the item-settings and auction-house guides.
function W.CreateGuideFrame(settings)
  local guide = CreateFrame("Frame", nil, settings, "BackdropTemplate")
  guide:SetSize(400, 180); guide:SetFrameStrata("TOOLTIP"); guide:SetFrameLevel(250)
  guide:EnableMouse(true); guide:SetClampedToScreen(true)
  guide:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
  guide:SetBackdropColor(0.035, 0.055, 0.075, 1); guide:SetBackdropBorderColor(0.9, 0.68, 0.24, 1)
  local function text(y, font)
    local label = guide:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", 14, y); label:SetWidth(372); label:SetJustifyH("LEFT"); label:SetWordWrap(true)
    return label
  end
  guide.kicker = text(-12, "GameFontNormalSmall")
  guide.title = text(-34, "GameFontNormalLarge")
  guide.body = text(-64, "GameFontHighlight")
  guide.body:ClearAllPoints(); guide.body:SetPoint("TOPLEFT", guide.title, "BOTTOMLEFT", 0, -10)
  guide.body:SetTextColor(0.8, 0.86, 0.92)
  function guide:SetCopy(section, step, total, action, explanation)
    self.kicker:SetText(W.Text("Tutorial · %s · %d / %d", W.L(section), step, total))
    self.title:SetText(action); self.body:SetText(explanation)
    self:SetHeight(math.max(168, 34 + self.title:GetStringHeight() + 10 + self.body:GetStringHeight() + 54))
  end
  local dim = CreateFrame("Frame", nil, settings)
  guide.dim = dim
  dim:SetAllPoints(settings); dim:SetFrameLevel(settings:GetFrameLevel() + 20); dim:EnableMouse(true)
  local shade = dim:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints(); shade:SetColorTexture(0, 0, 0, 0.65)
  local glow = CreateFrame("Frame", nil, settings)
  guide.glow = glow
  glow:SetFrameStrata("TOOLTIP"); glow:SetFrameLevel(240); glow:EnableMouse(false)
  for _, spread in ipairs({1, 4, 8}) do
    local ring = CreateFrame("Frame", nil, glow, "BackdropTemplate")
    ring:SetPoint("TOPLEFT", -spread, spread); ring:SetPoint("BOTTOMRIGHT", spread, -spread)
    ring:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=spread == 1 and 2 or 3})
    ring:SetBackdropBorderColor(1, 0.77, 0.2, spread == 1 and 1 or spread == 4 and 0.3 or 0.12)
  end
  local pulse = glow:CreateAnimationGroup()
  local alpha = pulse:CreateAnimation("Alpha")
  alpha:SetFromAlpha(0.4); alpha:SetToAlpha(1); alpha:SetDuration(0.8); pulse:SetLooping("BOUNCE")
  guide.pulse = pulse
  local hover = CreateFrame("Button", nil, settings)
  guide.hover = hover
  hover:SetFrameStrata("TOOLTIP"); hover:SetFrameLevel(245)
  local function button(name, x, action)
    local b = CreateFrame("Button", nil, guide, "UIPanelButtonTemplate")
    b:SetSize(145, 24); b:SetPoint("BOTTOMLEFT", x, 12); b:SetText(W.Text(name)); b:SetScript("OnClick", action)
    return b
  end
  guide.skip = button("Skip tutorial", 14, function() guide:Stop() end)
  guide.finish = button("Finish", 241, function() guide:Stop(true) end)
  function guide:SetTarget(target)
    if self.raised and self.raised:GetFrameLevel() == dim:GetFrameLevel() + 2 then self.raised:SetFrameLevel(self.previousLevel) end
    self.raised, self.target = nil, target
    if target then
      if target ~= ItemRefTooltip then
        self.raised, self.previousLevel = target, target:GetFrameLevel()
        target:SetFrameLevel(dim:GetFrameLevel() + 2)
      end
      glow:ClearAllPoints(); glow:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
      glow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
      glow:Show(); pulse:Play()
    else glow:Hide(); pulse:Stop() end
  end
  glow:Hide(); dim:Hide(); hover:Hide(); guide:Hide()
  return guide
end

-- One practice field and real clicks, without permanent preference changes.
function W.BuildTooltipGuide(settings)
  local preview = settings.preview
  local choices = settings.tooltipFields.tooltipDelivery.choices
  local guide = W.CreateGuideFrame(settings)
  settings.tooltipGuide = guide
  local glow, dim, hover = guide.glow, guide.dim, guide.hover
  local steps = {
    {"Click Writ", "We will use Delivery locations as an example. Your saved setting will be restored."},
    {"Click Hidden", "The destination disappears from the preview."},
    {"Click Always", "The destination appears without a key."},
    {"Click Shift", "The destination is shown only while holding Shift."},
    {"Hold Shift and hover the preview", "Move away first, then return to the glowing preview while holding Shift."},
    {"You're ready", "Finish to restore your setting. Use the same choices for any other field."},
  }
  local targets = {preview.tabs[2], choices.hidden, choices.always, choices.shift, ItemRefTooltip}
  function guide:SetStep(step)
    self.step = step
    self:ClearAllPoints(); self:SetPoint("TOPLEFT", settings, "TOPLEFT", 25, step == 1 and -90 or -335)
    local entry = steps[step]
    self:SetCopy("Tooltips", math.min(step,5), 5, W.Text(entry[1]), W.Text(entry[2]))
    self.skip:SetShown(step < 6); self.finish:SetShown(step == 6)
    self:SetTarget(targets[step])
    hover:SetShown(step == 5)
    if step == 5 then hover:SetAllPoints(ItemRefTooltip) end
  end
  function guide:Offer(replay)
    if self.active or (W.db.tooltipTourSeen and not replay) then return end
    W.db.tooltipTourSeen, W.db.tooltipIntroPending = true, nil
    W.db.tooltipTourRestore = {enabled=W.db.tooltipDelivery, style=W.db.tooltipStyle,
      visibility=W.db.tooltipVisibility and W.db.tooltipVisibility.tooltipDelivery}
    W.SetTooltipFieldMode("tooltipDelivery", "always"); settings.SyncTooltipControls()
    self.originalKind = preview.kind
    self.active, preview.tutorial = true, true
    preview.kind, preview.hoverKey, preview.focusKey = "crate", nil, nil
    preview:Render()
    dim:Show(); self:Show(); self:SetStep(1)
  end
  function guide:Stop(completed)
    if not self.active then return end
    self.active = false
    if completed then W.db.tooltipGuideCompleted = true end
    W.RestoreTooltipPractice(); settings.SyncTooltipControls()
    self:SetTarget(nil); hover:Hide(); dim:Hide(); self:Hide()
    preview.tutorial, preview.hoverKey, preview.focusKey = nil, nil, nil
    preview.kind = self.originalKind or "crate"
    if preview.tooltip and preview.tooltip:GetOwner() == preview then preview:Render() end
  end
  for step = 1, 4 do
    local expected = step
    targets[step]:HookScript("OnClick", function()
      if guide.active and guide.step == expected then guide:SetStep(expected + 1) end
    end)
  end
  hover:SetScript("OnEnter", function()
    if guide.active and ItemRefTooltip:GetOwner() ~= preview then guide:Stop(); return end
    if guide.active and guide.step == 5 and IsShiftKeyDown and IsShiftKeyDown()
      and ItemRefTooltip:GetOwner() == preview then
      preview.focusKey = "tooltipDelivery"; preview:Render(); guide:SetStep(6)
    end
  end)
  glow:Hide(); dim:Hide(); hover:Hide(); guide:Hide()
end
