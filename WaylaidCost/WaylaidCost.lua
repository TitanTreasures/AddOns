local addonName, W = ...
local addon = CreateFrame("Frame")
local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
W.version = metadata and metadata(addonName, "Version") or "1.0.5-dev"
W.author = metadata and metadata(addonName, "Author") or "Shakam"
W.target = metadata and metadata(addonName, "X-Game-Version") or "WoW Forever 1.60.1"
W.icon = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Icon"
W.logo = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Logo"
W.upgradeArrow = "Interface\\AddOns\\" .. addonName .. "\\Assets\\UpgradeArrow"
W.downgradeArrow = "Interface\\AddOns\\" .. addonName .. "\\Assets\\DowngradeArrow"
W.supportQR = "Interface\\AddOns\\" .. addonName .. "\\Assets\\KoFiQR"
W.supportIcon = "Interface\\AddOns\\" .. addonName .. "\\Assets\\KoFiIcon"
W.title = W.Text("WaylaidCost — Crates & Writs")
W.books = {}
local ahOpen = false
local selectTab
local function chat(text) print("|cff79c4ffWaylaidCost:|r " .. W.Text(text)) end
function W.ShowHelp(welcome)
  chat(welcome and "Welcome! Compare Crates and Writs in the auction house's Waylaid tab."
    or "Open the auction house and use /wcrate to open the Waylaid tab.")
  chat("Settings work anywhere: /wcrate config, or right-click the minimap icon. Open Tooltips to choose which details appear.")
  chat("/wcrate setup replays the guided tooltip tutorial. /wcrate help shows these commands.")
  chat("/wcrate guide replays the auction-house guide: scans, receipts and reputation planning.")
  chat("/wcrate status shows client and layout diagnostics for bug reports.")
end
function W.MaybeOfferAuctionGuide()
  if not W.db or not ahOpen or not W.panel or not W.panel:IsShown() then return end
  if W.settings and W.settings:IsShown() then return end
  if W.db.tooltipIntroPending then return end
  if W.panel.auctionGuide and W.panel.auctionGuide.active then W.auctionGuideRequested = nil; return end
  if W.db.auctionTourSeen and not W.auctionGuideRequested then return end
  if InCombatLockdown and InCombatLockdown() then addon:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
  local guide = W.panel.auctionGuide
  if guide and guide:Offer(W.auctionGuideRequested) then W.auctionGuideRequested = nil end
end
function W.StartAuctionGuide()
  if not W.db then return end
  W.setupRequested = nil
  W.auctionGuideRequested = true
  if not ahOpen then
    chat("Open the auction house and the Waylaid tab; the guide will start there."); return
  end
  if InCombatLockdown and InCombatLockdown() then
    addon:RegisterEvent("PLAYER_REGEN_ENABLED"); chat("The auction-house guide will open after combat."); return
  end
  if W.settings then W.settings:Hide() end
  W.Open()
  local guide = W.panel and W.panel.auctionGuide
  if guide and guide.active and guide.step ~= 1 then guide:Stop() end
  W.MaybeOfferAuctionGuide()
end
function W.StartTooltipSetup()
  if not W.db then return end
  W.auctionGuideRequested = nil
  if InCombatLockdown and InCombatLockdown() then
    W.setupRequested = true; addon:RegisterEvent("PLAYER_REGEN_ENABLED")
    chat("The tooltip tutorial will open after combat."); return
  end
  W.ShowSettings("tooltips")
  local guide = W.settings.tooltipGuide
  if guide.active and guide.step == 1 then return end
  guide:Stop(); guide:Offer(true)
end
local function showTooltipSetup()
  if not W.db then return end
  if W.db.welcomeShown and not W.db.tooltipIntroPending and not W.setupRequested then return end
  if InCombatLockdown and InCombatLockdown() then addon:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
  addon:UnregisterEvent("PLAYER_REGEN_ENABLED")
  if not W.db.welcomeShown then
    if not W.db.settingsVisited or not W.db.tooltipsVisited then W.ShowHelp(true) end
    W.db.welcomeShown = true
  end
  if W.setupRequested then W.setupRequested = nil; W.StartTooltipSetup()
  elseif W.db.tooltipIntroPending and not W.db.tooltipTourSeen then
    W.db.tooltipIntroPending = nil; W.ShowSettings("tooltips")
  end
end

function W.Refresh()
  -- Item tooltips read the saved books directly. Ranking is only needed while
  -- the AH tab is visible. Settings changes must not rebuild it at idle.
  if not W.db or not W.panel or not W.panel:IsShown() then return end
  W.results = W.Evaluate(W.GetVisibleCatalog(), W.books, W.db, W.scannedAt, W.incomplete, W.targeted)
  W.reputationComparison = W.BuildReputationComparison()
  if not W.IsWritView() then
    for _, item in ipairs(W.results) do
      item.receiptConversion = W.ReceiptConversion(item.ratio, W.reputationComparison.empty, item.estimated or W.incomplete)
    end
  end
  W.Draw()
end
local function attach()
  if W.panel or not AuctionHouseFrame then return end
  local parent = AuctionHouseFrame
  W.BuildUI(parent)
  -- Reuse Auctionator's tab registry when present, so addon tabs don't overlap.
  local lib = LibStub and LibStub:GetLibrary("LibAHTab-1-0", true)
  if lib then
    lib:CreateTab("WaylaidCost", W.panel, "Waylaid", W.title)
    -- Other addons may register their tabs later. Insert those before ours,
    -- preserving the library's registry and selection handling.
    local own = lib:GetButton("WaylaidCost")
    W.ahTab = own
    local point, previous, relativePoint, x, y = own:GetPoint(1)
    hooksecurefunc(lib, "CreateTab", function(self, id)
      if id == "WaylaidCost" then return end
      local added = self:GetButton(id)
      if not added or not previous then return end
      added:ClearAllPoints(); added:SetPoint(point, previous, relativePoint, x, y)
      own:ClearAllPoints(); own:SetPoint("TOPLEFT", added, "TOPRIGHT", x, y)
      previous, relativePoint = added, "TOPRIGHT"
    end)
    selectTab = function() lib:SetSelected("WaylaidCost") end
  elseif parent.SetDisplayMode and parent.Tabs and #parent.Tabs > 0 then
    -- This template inherits parentArray="Tabs". Isolate its automatic
    -- registration from Blizzard's tab list and capture the anchor first.
    local previousTab = parent.Tabs[#parent.Tabs]
    local tabHost = CreateFrame("Frame", nil, parent)
    tabHost:SetSize(1, 1)
    tabHost:SetPoint("CENTER", previousTab, "RIGHT", 6, 0)
    local tab = CreateFrame("Button", "WaylaidCostAHTab", tabHost, "AuctionHouseFrameDisplayModeTabTemplate")
    W.ahTab = tab
    tab:SetText(W.Text("Waylaid")); PanelTemplates_TabResize(tab, 20, nil, 70)
    tab:SetPoint("LEFT", tabHost, "CENTER", 0, 0)
    PanelTemplates_DeselectTab(tab)
    hooksecurefunc(parent, "SetDisplayMode", function()
      W.panel:Hide(); PanelTemplates_DeselectTab(tab)
    end)
    selectTab = function()
      parent:SetDisplayMode({}); parent.displayMode = nil
      for _, native in ipairs(parent.Tabs) do PanelTemplates_DeselectTab(native) end
      PanelTemplates_SelectTab(tab)
      if parent.SetTitle then parent:SetTitle(W.Text(W.title)) end
      W.panel:Show()
    end
    tab:SetScript("OnClick", selectTab)
  else
    -- Keep an entry point inside the AH when the native tab layout is unavailable.
    local tab = CreateFrame("Button", "WaylaidCostAHTab", parent, "UIPanelButtonTemplate")
    W.ahTab = tab
    tab:SetSize(95, 22); tab:SetPoint("TOPRIGHT", -40, -4); tab:SetText(W.Text("Waylaid"))
    selectTab = function() W.panel:SetShown(not W.panel:IsShown()) end
    tab:SetScript("OnClick", selectTab)
  end
end

-- Read-only diagnostics for layout reports. These use the live frame geometry;
-- screen shape alone does not establish which frame or anchor is responsible.
function W.LayoutStatus()
  local lines = {}
  local function frameName(frame)
    if not frame then return "screen" end
    if frame == UIParent then return "UIParent" end
    if frame == AuctionHouseFrame then return "AuctionHouseFrame" end
    if frame == W.panel then return "WaylaidCostFrame" end
    if type(frame) == "string" then return frame end
    return frame and frame.GetName and frame:GetName() or "unnamed parent"
  end
  for _, entry in ipairs({{"UIParent", UIParent}, {"AH", AuctionHouseFrame},
    {"Panel", W.panel}, {"Tab", W.ahTab}}) do
    local name, frame = entry[1], entry[2]
    if frame then
      lines[#lines + 1] = string.format("Layout %s: %.1f x %.1f; scale %.3f; %s", name,
        frame:GetWidth(), frame:GetHeight(), frame:GetEffectiveScale(), frame:IsShown() and "shown" or "hidden")
      for index = 1, frame.GetNumPoints and frame:GetNumPoints() or 0 do
        local point, relative, relativePoint, x, y = frame:GetPoint(index)
        lines[#lines + 1] = string.format("  %s %s -> %s %s (%.1f, %.1f)", name,
          point or "?", frameName(relative), relativePoint or point or "?", x or 0, y or 0)
      end
    else
      lines[#lines + 1] = "Layout " .. name .. ": not loaded"
    end
  end
  return lines
end

function W.Open()
  if not ahOpen then W.ShowHelp(); return end
  attach(); if selectTab then selectTab() end
  if not W.db.settingsVisited and not W.db.settingsHintShown then
    chat("Settings work anywhere: /wcrate config, or right-click the minimap icon. Open Tooltips to choose which details appear.")
    W.db.settingsHintShown = true
  end
end

function W.SearchInBuy(name)
  if not ahOpen then chat("Open the auction house first."); return end
  local ah = AuctionHouseFrame
  local bar = ah and ah.SearchBar
  local categories = ah and ah.CategoriesList
  if type(name) ~= "string" or name == "" then return end
  if W.SearchAuctionator({{name=name, quantity=1}}) then return end
  local localized = W.LocalItemName(name)
  if not localized then
    local id = W.itemIDs[name]
    if id and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    chat("Localized item data is not loaded. Try again after it loads.")
    return
  end
  name = localized
  if not (bar and bar.SetSearchText and bar.StartSearch and categories and categories.SetSelectedCategory
    and ah.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy) then
    chat("Buy search is unavailable on this client. Search manually for: " .. name)
    return
  end
  W.CancelScan("Scan stopped: opened Buy search")
  GameTooltip:Hide()
  if W.panel then W.panel:Hide() end
  categories:SetSelectedCategory(nil)
  ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
  if PanelTemplates_SetTab then PanelTemplates_SetTab(ah, 1) end
  if ah.UpdateTitle then ah:UpdateTitle() end
  if bar.FilterButton and bar.FilterButton.Reset then bar.FilterButton:Reset() end
  bar:SetSearchText(name)
  if bar.SearchBox and bar.SearchBox.ClearFocus then bar.SearchBox:ClearFocus() end
  if C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady and C_AuctionHouse.IsThrottledMessageSystemReady() then
    bar:StartSearch()
  else
    chat("Search prepared in Buy. Click Search when the auction house is ready.")
  end
end

-- Native minimap addon menu: no launcher library or polling required.
function WaylaidCost_CompartmentOnClick(_, button)
  GameTooltip:Hide()
  if button == "RightButton" then W.ToggleSettings() else W.Open() end
end
function WaylaidCost_CompartmentOnEnter(_, button)
  GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine(W.Text("WaylaidCost " .. W.version), 1, 0.82, 0.45)
  GameTooltip:AddLine(W.Text("By " .. W.author .. " · " .. W.target), 0.8, 0.85, 0.9)
  GameTooltip:AddLine(W.Text("Compare crate costs per Merchant Favor."), 1, 1, 1, true)
  GameTooltip:AddLine(W.Text(ahOpen and "Click to open the Waylaid tab." or "Open the auction house first."), 0.7, 0.8, 0.9, true)
  GameTooltip:AddLine(W.Text("Right-click: settings and filters."), 1, 1, 1)
  GameTooltip:Show()
end
function WaylaidCost_CompartmentOnLeave()
  GameTooltip:Hide()
end

function W.Scan(mode)
  if W.scanning then W.CancelScan(); return end
  if not ahOpen then chat("Open the auction house first."); return end
  if not W.panel or not W.panel:IsShown() then W.Open() end
  W.StartTargetedScan(mode)
end

addon:RegisterEvent("PLAYER_LOGIN")
addon:RegisterEvent("PLAYER_ENTERING_WORLD")
addon:RegisterEvent("AUCTION_HOUSE_SHOW")
addon:RegisterEvent("AUCTION_HOUSE_CLOSED")
addon:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
addon:RegisterEvent("UPDATE_FACTION")
addon:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    WaylaidCostDB = type(WaylaidCostDB) == "table" and WaylaidCostDB or {}
    W.db = WaylaidCostDB
    local firstUse = not next(W.db)
    W.RestoreTooltipPractice()
    W.RestoreAuctionPractice()
    if W.db.tooltipTourSeen == nil and (W.db.tooltipGuideCompleted or W.db.tooltipSetupVersion or W.db.tooltipsVisited) then
      W.db.tooltipTourSeen = true
      W.db.settingsVisited, W.db.tooltipsVisited = true, true
    end
    if firstUse then W.db.tooltipIntroPending = true end
    if W.db.tooltipTourSeen then W.db.tooltipIntroPending = nil end
    if W.db.settingsVisited and W.db.tooltipsVisited then W.db.welcomeShown = true end
    if W.db.tooltipFavorValue == nil then W.db.tooltipFavorValue = W.db.tooltipPriceChange end
    W.db.tooltipPriceChange = nil
    -- Retired DEV receipt mode: crates always retain their filling comparison.
    W.db.crateMode, W.db.receiptRepBonus = nil, nil
    local defaults = { details = false, showUnavailable = true, cashback = true,
      showMinimap = true, itemTooltips = true, materialTooltips = true, professionIndicators = true,
      enableWrits = true, orderKind = "waylaid",
      auctionatorPrices = true, auctionatorSearch = true, auctionatorOnly = false }
    for key, value in pairs(defaults) do if W.db[key] == nil then W.db[key] = value end end
    if not W.db.auctionatorPrices then W.db.auctionatorOnly = false end
    if W.db.professionIndicatorPosition == "after" then W.db.professionIndicatorPosition = "right" end
    if W.db.professionIndicatorPosition ~= "before" and W.db.professionIndicatorPosition ~= "right" then
      W.db.professionIndicatorPosition = "before"
    end
    if W.db.tooltipStyle ~= "simple" and W.db.tooltipStyle ~= "detailed" and W.db.tooltipStyle ~= "custom" then
      -- Preserve the behavior of profiles saved before presets existed.
      local legacy = W.db.tooltipExplanations ~= nil
      for _, option in ipairs(W.tooltipOptions) do if W.db[option[1]] ~= nil then legacy = true end end
      W.db.tooltipStyle = legacy and "detailed" or "simple"
    end
    for _, option in ipairs(W.tooltipOptions) do
      if W.db[option[1]] == nil then W.db[option[1]] = W.db.tooltipStyle == "detailed" or option[1] == "tooltipDelivery" end
    end
    W.InitTooltipVisibility()
    if W.db.tooltipExplanations ~= "shift" and W.db.tooltipExplanations ~= "always" and W.db.tooltipExplanations ~= "never" then
      W.db.tooltipExplanations = W.db.tooltipStyle == "simple" and "never" or "shift"
    end
    W.InitRewardDefaults()
    local realm = GetRealmName()
    W.characterKey = realm .. ":" .. UnitName("player")
    W.InitScanCache(realm)
    W.RegisterAuctionatorScanListener()
    W.LoadSnapshot()
    W.BuildMinimap()
    W.RegisterOptions()
    W.InitItemTooltips()
    W.UpdateProfessionIndicators()
    SLASH_WAYLAIDCOST1 = "/wcrate"
    SlashCmdList.WAYLAIDCOST = function(args)
      local command = (args or ""):lower():match("^%s*(.-)%s*$")
      if command == "status" then
        local version, build, _, interface = GetBuildInfo()
        chat("WaylaidCost " .. W.version)
        chat(W.L("Client: %s · Build: %s · Interface: %s · Locale: %s",
          tostring(version), tostring(build), tostring(interface), W.Locale()))
        for _, line in ipairs(W.LayoutStatus()) do chat(line) end
      elseif command == "config" then W.ToggleSettings()
      elseif command == "setup" then W.StartTooltipSetup()
      elseif command == "guide" then W.StartAuctionGuide()
      elseif command == "" then W.Open()
      else W.ShowHelp() end
    end
  elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
    showTooltipSetup()
    if W.auctionGuideRequested and ahOpen and event == "PLAYER_REGEN_ENABLED" then W.StartAuctionGuide()
    else W.MaybeOfferAuctionGuide() end
    if event == "PLAYER_REGEN_ENABLED" then addon:UnregisterEvent("PLAYER_REGEN_ENABLED") end
  elseif event == "AUCTION_HOUSE_SHOW" then
    ahOpen = true
    W.RegisterAuctionatorScanListener()
    C_Timer.After(0, function()
      if ahOpen then
        attach(); W.Refresh()
      end
    end)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ahOpen = false; W.CancelScan("Scan cancelled: auction house closed")
    if W.panel then W.panel:Hide() end
  elseif event == "CURRENCY_DISPLAY_UPDATE" or event == "UPDATE_FACTION" then
    W.UpdateProgress()
  end
end)
