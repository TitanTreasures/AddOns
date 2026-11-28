local _, W = ...
local WHITE, GREEN, GOLD, MUTED = "|cffffffff", "|cff1eff00", "|cffffd173", "|cff9ca9b9"
local function color(text, code) return code .. text .. "|r" end
function W.Money(value)
  if value == nil then return color("—", MUTED) end
  value = math.ceil(value)
  local sign = value < 0 and "-" or ""
  value = math.abs(value)
  local gold, silver, copper = math.floor(value / 10000), math.floor(value / 100) % 100, value % 100
  local function coin(amount, kind)
    return amount .. "|TInterface\\MoneyFrame\\UI-" .. kind .. "Icon:12:12:1:0|t"
  end
  local text = gold > 0 and coin(gold, "Gold") .. " " or ""
  if silver > 0 or gold > 0 then text = text .. coin(silver, "Silver") .. " " end
  if copper > 0 or value == 0 then text = text .. coin(copper, "Copper") end
  return sign .. text:gsub("%s+$", "")
end
function W.Price(value) return W.SafeText(W.Money(value)) end
W.auctionatorDisplayHelp = "Hides WaylaidCost scan buttons and repeated estimate notices for Auctionator prices.\n\nSaved unit minimums do not verify stock, price tiers or the cost of buying the full quantity. Stock-based routes still need a WaylaidCost Full Scan.\n\nTurn this off to show scan buttons and estimate notices again. Mixed and WaylaidCost prices keep their warnings."
W.warningIcon = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"
function W.AddAuctionatorDisplayHelp(tooltip)
  tooltip:AddLine(W.Text("I only scan with Auctionator"), 1, 0.82, 0.45)
  tooltip:AddLine(W.Text(W.auctionatorDisplayHelp), 0.85, 0.88, 0.94, true)
  if not W.AuctionatorAPI() then
    tooltip:AddLine(W.Text("Auctionator is unavailable. Enable it or turn off this display option in General settings."), 1, 0.68, 0.47, true)
  end
end
function W.AddEstimatedPriceNote(tooltip, estimated, source, settings)
  if estimated and not W.QuietAuctionatorEstimates(source, settings) then
    tooltip:AddLine(W.Text("Estimated prices"), 1, 0.55, 0.15)
  end
end
function W.Reason(q, writs)
  if q.reason == "databaseMissing" then return "No Auctionator price saved" end
  if q.databaseEstimate then
    return W.L(W.AuctionatorSourceLabel(true, writs and not W.IsPriceEstimate(q, writs))) .. " · " ..
      (q.ageDays and W.L("Price age: %d days", q.ageDays) or W.L("Price age unknown"))
  end
  if q.estimated and q.cost then
    if not W.IsPriceEstimate(q, writs) then return "Lowest listed price" end
    return string.format("Estimate · %d total listed · stock at this price not verified", q.available)
  end
  if q.reason == "summaryShort" then return string.format("Summary: %d/%d total units · at least %d missing", q.available, q.required, q.missing) end
  if q.reason == "estimateUnknown" then
    return writs and "No price estimate for the required quantity." or "No estimate: run Full Scan to check buyout availability and unit prices"
  end
  if q.cost and q.isCommodity then return string.format("%d available · %d needed", q.available, q.required) end
  if q.cost then return string.format("%d available · %d required · %d purchased · %d surplus", q.available, q.required, q.purchased, q.extra) end
  if q.reason == "unscanned" then return "Unknown price: run a scan" end
  if q.reason == "skipped" then return "Not scanned: no matching order available to buy" end
  if q.reason == "mode" then return "Price pending: auction sale type has not loaded" end
  if q.reason == "incomplete" then return string.format("Incomplete scan: %d/%d known units", q.available, q.required) end
  if q.reason == "short" then return string.format("Insufficient stock: %d/%d · %d missing", q.available, q.required, q.missing) end
  if q.reason == "bid" then return string.format("No buyout · %d units available for bidding only", q.bidOnly) end
  if q.reason == "own" then return "Only your own auctions: cannot purchase" end
  return "Not found in this snapshot · required quantity: " .. q.required
end
function W.CrateStatus(q)
  if q.reason == "absent" then return "Crate not listed at the time of this snapshot" end
  return "Crate: " .. W.Reason(q)
end
local function rarity(q)
  if q == 1 then return WHITE, "Common" end
  if q == 2 then return GREEN, "Uncommon" end
  if q < 0 then return MUTED, "Unknown rarity" end
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and c.hex or WHITE, _G["ITEM_QUALITY" .. q .. "_DESC"] or ("Quality " .. q)
end
local function label(parent, text, x, y, font)
  local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  f:SetPoint("TOPLEFT", x, y); f:SetJustifyH("LEFT"); f:SetText(W.Text(W.L(text)))
  return f
end
local function button(parent, text, width, x, y, callback)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 23); b:SetPoint("TOPRIGHT", x, y); b:SetText(W.Text(W.L(text))); b:SetScript("OnClick", callback)
  return b
end
local function backdrop(frame)
  frame:SetBackdrop({ bgFile = "Interface/Tooltips/UI-Tooltip-Background",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  frame:SetBackdropColor(0.035, 0.045, 0.065, 1)
  frame:SetBackdropBorderColor(0.35, 0.42, 0.51, 1)
end
local function planTooltip(owner, name, q)
  local writs = W.IsWritView()
  local estimated = W.IsPriceEstimate(q, writs)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(W.Text(name), 1, 0.82, 0.45)
  if not q.databaseEstimate and W.TooltipFieldVisible("tooltipStock") then
    GameTooltip:AddLine(W.Text(W.Reason(q, writs)), 0.85, 0.88, 0.94, true)
  end
  if not W.ShowTooltipExplanations() or not W.TooltipFieldVisible("tooltipStock") then
    if q.cost then
      local heading = q.estimated and not estimated and "Lowest listed price"
        or (q.isCommodity and "Cost for the required quantity" or "Total for whole stacks")
      GameTooltip:AddDoubleLine(W.Text(heading), W.Price(q.cost), 0.8, 0.85, 0.9, 1, 1, 1)
      if W.TooltipFieldVisible("tooltipUnitPrices") and not W.TooltipFieldVisible("tooltipStock") then
        GameTooltip:AddDoubleLine(W.Text("Average price per purchased unit"), W.Price(q.cost / (q.purchased or q.required)), 0.8, 0.85, 0.9, 1, 1, 1)
      end
      if W.TooltipFieldVisible("tooltipStock") and q.extra and q.extra > 0 then
        GameTooltip:AddLine(W.Text("  Whole stacks: " .. q.purchased .. " purchased, " .. q.extra .. " extra."), 1, 0.68, 0.47, true)
      end
    end
    if W.TooltipFieldVisible("tooltipStock") and q.mayIncludeOwn then GameTooltip:AddLine(W.Text("Summary stock includes your auctions; purchasable prices are not verified."), 1, 0.68, 0.47, true) end
    return
  end
  if q.estimated then
    if q.estimateUnitPrice and W.TooltipFieldVisible("tooltipUnitPrices") then
      GameTooltip:AddDoubleLine(W.Text("Lowest listed price"),W.Text(W.Money(q.estimateUnitPrice)), 0.8, 0.85, 0.9, 1, 1, 1)
    end
    if q.cost then
      GameTooltip:AddDoubleLine(W.Text("Cost for the required quantity"), W.Price(q.cost), 1, 0.82, 0.45, 1, 1, 1)
    end
    if q.mayIncludeOwn then GameTooltip:AddLine(W.Text("This summary includes your auctions. Their share of the stock and purchasable prices have not been checked."), 1, 0.68, 0.47, true) end
    GameTooltip:Show(); return
  end
  local groups, order = {}, {}
  for _, offer in ipairs(q.plan) do
    local key = offer.count .. ":" .. offer.buyout
    if not groups[key] then groups[key] = { n = 0, offer = offer }; order[#order + 1] = groups[key] end
    groups[key].n = groups[key].n + 1
  end
  for _, group in ipairs(order) do
    local offer = group.offer
    if q.isCommodity then
      local quantity = W.TooltipFieldVisible("tooltipUnitPrices") and (offer.count .. " × " .. W.Money(offer.unitPrice) .. " / unit") or (offer.count .. "×")
      GameTooltip:AddDoubleLine(W.Text(quantity), W.Money(offer.buyout), 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddDoubleLine(W.Text(group.n .. " stack(s) of " .. offer.count),W.Text(W.Money(offer.buyout) .. " / stack"), 1, 1, 1, 1, 1, 1)
      if W.TooltipFieldVisible("tooltipUnitPrices") then GameTooltip:AddLine(W.Text("  " .. W.Money(offer.buyout / offer.count) .. " / unit (rounded)"), 0.65, 0.7, 0.78) end
    end
  end
  if q.cost then GameTooltip:AddDoubleLine(W.Text(q.isCommodity and "Cost for the required quantity" or "Total for whole stacks"),W.Text(W.Money(q.cost)), 1, 0.82, 0.45, 1, 1, 1) end
  if q.cost and W.TooltipFieldVisible("tooltipUnitPrices") then GameTooltip:AddDoubleLine(W.Text("Average price per purchased unit"),W.Text(W.Money(q.cost / (q.purchased or q.required))), 0.8, 0.85, 0.9, 1, 1, 1) end
  if q.cost and q.extra and q.extra > 0 then
    GameTooltip:AddLine(W.Text("This price includes the full auction stack. Surplus items are not needed for this turn-in."), 0.8, 0.85, 0.9, true)
  end
  if q.bidOnly > 0 then GameTooltip:AddLine(W.Text(q.bidOnly .. " bid-only units excluded"), 0.7, 0.7, 0.7) end
  if q.own > 0 then GameTooltip:AddLine(W.Text(q.own .. " units from your own auctions excluded"), 0.7, 0.7, 0.7) end
  GameTooltip:Show()
end

local function showEstimatedPrices(owner)
  local panel = W.panel
  local affected, reasons = {}, {}
  for _, item in ipairs(W.results or {}) do
    local expanded = panel.expanded[item.key]
    if expanded == nil then expanded = W.db.details end
    local estimated, order, goods, cashback, conversion = W.HasEstimatedPrices(item, expanded)
    if estimated then
      local fields = {}
      if order then
        fields[#fields + 1] = W.L(item.crate.kind == "writ" and "Writ" or "Crate")
        reasons[item.crateQuote.databaseEstimate and "auctionator" or "summary"] = true
      end
      if goods then
        fields[#fields + 1] = W.L("Required goods")
        for _, bundle in ipairs(item.bundles) do
          local quote = bundle.quote
          if (expanded or bundle == item.best) and quote.cost and W.IsPriceEstimate(quote, item.crate.kind == "writ") then
            reasons[quote.databaseEstimate and "auctionator" or "summary"] = true
          end
        end
      end
      if cashback then fields[#fields + 1] = W.L("Cashback"); reasons.cashback = true end
      if conversion then fields[#fields + 1] = W.L("Crates + receipts"); reasons.conversion = true end
      local _, quality = rarity(item.quality)
      affected[#affected + 1] = {name = W.SafeText(W.OrderName(item.crate) .. " · " .. W.L(quality)), fields = table.concat(fields, ", ")}
    end
  end
  if #affected == 0 then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(W.Text("Estimated prices"), 1, 0.55, 0.15)
  if reasons.conversion then
    GameTooltip:AddLine(W.Text("Conversion uses the displayed cost per Favor; stock for repeated turn-ins is not verified."), 0.85, 0.88, 0.94, true)
  end
  if reasons.cashback then
    GameTooltip:AddLine(W.Text("Cashback is estimated until a turn-in payment is recorded for that tier and rarity."), 0.85, 0.88, 0.94, true)
  end
  if reasons.auctionator then
    GameTooltip:AddLine(W.Text("Auctionator prices use saved unit minimums. Stock and full-quantity costs are not verified."), 0.85, 0.88, 0.94, true)
  end
  if reasons.summary then
    GameTooltip:AddLine(W.Text("Summary prices use the lowest listed price. Stock at that price has not been verified."), 0.85, 0.88, 0.94, true)
  end
  GameTooltip:AddLine(W.Text("Estimated components also affect totals and cost per reward."), 0.65, 0.74, 0.84, true)
  GameTooltip:AddLine(W.Text(" "))
  GameTooltip:AddLine(W.Text("Affected orders (%d)", #affected), 1, 0.82, 0.45)
  for i = 1, math.min(10, #affected) do
    GameTooltip:AddDoubleLine(affected[i].name, affected[i].fields, 0.85, 0.88, 0.94, 1, 0.82, 0.45)
  end
  if #affected > 10 then GameTooltip:AddLine(W.Text("Additional affected orders (%d)", #affected - 10), 0.65, 0.74, 0.84) end
  GameTooltip:Show()
end

local function searchTooltip(owner, name, best, writ)
  name = W.ItemLabel(name)
  -- Anchor the action hint to the name button, not the moving cursor.
  -- Detailed row prices keep the separate ANCHOR_RIGHT placement.
  GameTooltip:SetOwner(owner, "ANCHOR_TOPLEFT")
  GameTooltip:AddLine(W.Text(W.AuctionatorShoppingAvailable() and "Search with Auctionator" or "Click to search in the Buy tab"), 1, 0.82, 0.45)
  GameTooltip:AddLine(W.Text(name), 0.85, 0.88, 0.94, true)
  if best and W.AuctionatorShoppingAvailable() then
    GameTooltip:AddLine(W.SafeText(best.quantity .. " × " .. W.ItemLabel(best.name)), 0.85, 0.88, 0.94, true)
  end
  if writ then W.AddWritCompletion(GameTooltip, writ) end
  if W.scanning then GameTooltip:AddLine(W.Text("Stops this scan and keeps the previous snapshot."), 1, 0.68, 0.47, true) end
  GameTooltip:Show()
end

-- Independent of the AH: options must be usable before the auction UI loads.
local function buildSettings()
  local settings = CreateFrame("Frame", "WaylaidCostSettings", UIParent, "BackdropTemplate")
  W.settings = settings
  settings.tooltipWidth = 900
  settings:SetSize(445, 528); settings:SetPoint("CENTER")
  settings:SetFrameStrata("DIALOG"); settings:SetClampedToScreen(true)
  settings:EnableMouse(true); backdrop(settings)
  settings:SetMovable(true)
  local drag = CreateFrame("Frame", nil, settings)
  drag:SetPoint("TOPLEFT", 5, -5); drag:SetPoint("TOPRIGHT", -5, -5); drag:SetHeight(29)
  drag:EnableMouse(true); drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() settings:StartMoving() end)
  drag:SetScript("OnDragStop", function() settings:StopMovingOrSizing() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "WaylaidCostSettings") end
  label(settings, "WaylaidCost — " .. W.L("Settings"), 15, -14, "GameFontNormalLarge")
  local options = CreateFrame("Frame", nil, settings)
  options:SetSize(445, 420); options:SetPoint("TOPLEFT", 0, -32)
  local tooltips = CreateFrame("Frame", nil, settings)
  tooltips:SetSize(445, 420); tooltips:SetPoint("TOPLEFT", 0, -32)
  local rewards = CreateFrame("Frame", nil, settings)
  rewards:SetSize(445, 420); rewards:SetPoint("TOPLEFT", 0, -32)
  local about = CreateFrame("Frame", nil, settings)
  about:SetSize(415, 370); about:SetPoint("TOPLEFT", 15, -80)
  local logo = about:CreateTexture(nil, "ARTWORK")
  logo:SetSize(96, 96); logo:SetPoint("TOPLEFT", 0, 0); logo:SetTexture(W.logo)
  label(about, "WaylaidCost", 112, -17, "GameFontNormalLarge")
  local summary = label(about, "AH price comparisons and crate tooltips in your bags.", 112, -42)
  summary:SetWidth(290)
  local subtitle = label(about, "Made for WoW Forever", 112, -77)
  subtitle:SetTextColor(0.65, 0.74, 0.84)
  local introduction = label(about, "I started this vibe-coded project as an experiment for my own use, then shared it with the community.", 5, -115)
  introduction:SetWidth(395)
  label(about, "Feedback & translation help", 5, -166, "GameFontNormal")
  local contact = CreateFrame("Frame", nil, about, "BackdropTemplate")
  contact:SetSize(395, 106); contact:SetPoint("TOPLEFT", 5, -188); backdrop(contact)
  label(contact, "CurseForge comments · copy link", 12, -12)
  local commentsURL = "https://www.curseforge.com/wow/addons/waylaidcost/comments"
  local link = CreateFrame("EditBox", nil, contact, "InputBoxTemplate")
  link:SetSize(363, 24); link:SetPoint("TOPLEFT", 16, -33)
  link:SetFontObject("GameFontHighlightSmall")
  link:SetAutoFocus(false); link:SetText(commentsURL)
  link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  link:SetScript("OnTextChanged", function(self, userInput)
    if userInput then self:SetText(commentsURL); self:HighlightText() end
  end)
  link:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  label(contact, "Discord", 12, -76, "GameFontNormal")
  local handle = label(contact, "shakam", 84, -76, "GameFontNormal")
  handle:SetTextColor(0.55, 0.60, 1)
  local contributors = CreateFrame("Frame", "WaylaidCostContributors", about, "BackdropTemplate")
  contributors:SetSize(395, 242); contributors:SetPoint("CENTER", settings, "CENTER")
  contributors:SetFrameLevel(settings:GetFrameLevel() + 10)
  contributors:EnableMouse(true); backdrop(contributors)
  label(contributors, "Contributors", 14, -14, "GameFontNormalLarge")
  button(contributors, "Close", 85, -12, -8, function() contributors:Hide() end)
  local creditsScroll = CreateFrame("ScrollFrame", "WaylaidCostContributorsScroll", contributors, "UIPanelScrollFrameTemplate")
  creditsScroll:SetSize(340, 180); creditsScroll:SetPoint("TOPLEFT", 14, -47)
  local creditsContent = CreateFrame("Frame", nil, creditsScroll)
  creditsContent:SetSize(340, 1); creditsScroll:SetScrollChild(creditsContent)
  creditsScroll:EnableMouseWheel(true)
  creditsScroll:SetScript("OnMouseWheel", function(self, delta)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 32)))
  end)
  local creditSections = {
    {heading = "Translations", entries = {"Help review translations in the CurseForge comments."}},
    {heading = "Feedback & feature suggestions", entries = {"Stevin05", "gigantic_booth67", "user_qj2xgsvnatcd3a8l"}},
    {heading = "Ko-fi supporters", entries = {"Thanks to everyone who supports WaylaidCost on Ko-fi."}},
  }
  local creditsHeight = 0
  local function creditLine(text, gap, font)
    local line = label(creditsContent, text, 0, -creditsHeight - gap, font)
    line:SetWidth(330); line:SetWordWrap(true)
    creditsHeight = creditsHeight + gap + line:GetStringHeight()
  end
  for _, section in ipairs(creditSections) do
    creditLine(section.heading, creditsHeight == 0 and 0 or 16, "GameFontNormal")
    for _, entry in ipairs(section.entries) do creditLine(entry, 7) end
  end
  creditLine("Thanks to everyone who shares feedback and ideas.", 16)
  creditsContent:SetHeight(creditsHeight + 8)
  contributors:SetScript("OnShow", function() creditsScroll:SetVerticalScroll(0) end)
  contributors:Hide()
  local support = CreateFrame("Frame", "WaylaidCostSupport", about, "BackdropTemplate")
  settings.support = support
  support:SetSize(395, 383); support:SetPoint("CENTER", settings, "CENTER")
  support:SetFrameLevel(settings:GetFrameLevel() + 10)
  support:EnableMouse(true); backdrop(support)
  local supportIcon = support:CreateTexture(nil, "ARTWORK")
  supportIcon:SetSize(32, 103 / 4); supportIcon:SetPoint("TOPLEFT", 14, -10)
  supportIcon:SetTexture(W.supportIcon); supportIcon:SetTexCoord(0, 1, 0, 103 / 128)
  label(support, "Support WaylaidCost", 54, -14, "GameFontNormalLarge"):SetWidth(327)
  local supportNote = label(support, "Scan with your phone or copy the link.", 14, -43)
  supportNote:SetWidth(367); supportNote:SetWordWrap(true); supportNote:SetTextColor(0.65, 0.74, 0.84)
  local qr = support:CreateTexture(nil, "ARTWORK")
  support.qr = qr
  qr:SetSize(205, 205); qr:SetPoint("TOP", support, "TOP", 0, -80)
  qr:SetTexture(W.supportQR); qr:SetTexCoord(0, 205 / 256, 0, 205 / 256)
  local supportURL = "https://ko-fi.com/shakam"
  local supportLink = CreateFrame("EditBox", nil, support, "InputBoxTemplate")
  support.link = supportLink
  supportLink:SetSize(363, 24); supportLink:SetPoint("TOPLEFT", 16, -305)
  supportLink:SetFontObject("GameFontHighlightSmall")
  supportLink:SetAutoFocus(false); supportLink:SetText(supportURL)
  supportLink:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  supportLink:SetScript("OnTextChanged", function(self, userInput)
    if userInput then self:SetText(supportURL); self:HighlightText() end
  end)
  supportLink:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  supportLink:SetScript("OnEscapePressed", function() support:Hide() end)
  button(support, "Close", 85, -12, -348, function() support:Hide() end)
  support:SetScript("OnShow", function() supportLink:SetFocus(); supportLink:HighlightText() end)
  support:SetScript("OnHide", function() supportLink:ClearFocus() end)
  support:Hide()
  about:SetScript("OnHide", function() link:ClearFocus(); contributors:Hide(); support:Hide() end)
  local supportButton = CreateFrame("Button", nil, about)
  settings.supportButton = supportButton
  supportButton:SetSize(28, 28); supportButton:SetPoint("BOTTOMLEFT", settings, "BOTTOMLEFT", 15, 11)
  local supportArtwork = supportButton:CreateTexture(nil, "ARTWORK")
  supportArtwork:SetSize(28, 28 * 103 / 128); supportArtwork:SetPoint("CENTER", supportButton, "CENTER")
  supportArtwork:SetTexture(W.supportIcon); supportArtwork:SetTexCoord(0, 1, 0, 103 / 128)
  supportArtwork:SetAlpha(0.8)
  supportButton:SetScript("OnEnter", function(self)
    supportArtwork:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:AddLine(W.Text("Support on Ko-fi"), 1, 0.82, 0.45)
    GameTooltip:Show()
  end)
  supportButton:SetScript("OnLeave", function() supportArtwork:SetAlpha(0.8); GameTooltip:Hide() end)
  supportButton:SetScript("OnMouseDown", function() supportArtwork:SetAlpha(0.7) end)
  supportButton:SetScript("OnMouseUp", function() supportArtwork:SetAlpha(1) end)
  supportButton:SetScript("OnHide", function() supportArtwork:SetAlpha(0.8) end)
  supportButton:SetScript("OnClick", function()
    GameTooltip:Hide()
    link:ClearFocus(); contributors:Hide(); support:Show()
  end)
  button(about, "Contributors", 165, -15, -314, function()
    link:ClearFocus(); support:Hide(); contributors:Show()
  end)
  local pages = {options, tooltips, rewards, about}
  local tooltipHeight = 362 + 30 * #W.tooltipOptions
  settings.tabs = {}
  local function selectTab(selected)
    if selected ~= 2 and settings.tooltipGuide then settings.tooltipGuide:Stop() end
    settings.selectedTab = selected
    settings:SetWidth((selected == 1 or selected == 2) and settings.tooltipWidth or 445)
    local height = selected == 2 and tooltipHeight or (selected == 1 and 580 or 528)
    settings:SetHeight(height)
    settings.credits:SetPoint("TOPLEFT", 15, 59 - height)
    settings.client:SetPoint("TOPLEFT", 15, 36 - height)
    settings.client:SetShown(selected ~= 4)
    settings.close:SetPoint("TOPRIGHT", -14, 36 - height)
    for _, edit in ipairs(settings.edits) do edit:ClearFocus() end
    GameTooltip:Hide()
    for i, page in ipairs(pages) do
      page:SetShown(i == selected); settings.tabs[i]:SetEnabled(i ~= selected)
    end
    if settings.preview then settings.preview:SetShown(selected == 2); settings.preview:Render() end
    if settings.generalPreview then settings.generalPreview:SetShown(selected == 1); settings.generalPreview:Render() end
    if selected == 2 then
      W.db.tooltipsVisited = true
      if settings.tooltipGuide then settings.tooltipGuide:Offer() end
    end
  end
  -- Reserve more room for the client's full currency name; long translations
  -- wrap inside the button instead of extending into the neighbouring tabs.
  local tabWidths, tabLeft = {82, 82, 151, 82}, 15
  for i, name in ipairs({"General", "Tooltips", "Favor", "About"}) do
    local index = i
    local width = tabWidths[i]
    local tab = button(settings, name, width, tabLeft + width - 445, -39, function() selectTab(index) end)
    tab:ClearAllPoints(); tab:SetPoint("TOPLEFT", settings, "TOPLEFT", tabLeft, -39)
    tab:SetHeight(32)
    local text = tab:GetFontString()
    if text then
      text:SetWidth(width - 12); text:SetHeight(28)
      text:SetWordWrap(true)
    end
    tab:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(W.Text(name), 1, 0.82, 0.45, true)
      GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    settings.tabs[i] = tab
    tabLeft = tabLeft + width + 6
  end
  label(options, "Display", 15, -48, "GameFontNormal")
  settings.checks, settings.edits = {}, {}
  local function help(control, title, text, anchor)
    control:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
      GameTooltip:AddLine(W.Text(title), 1, 0.82, 0.45)
      GameTooltip:AddLine(W.Text(text), 0.85, 0.88, 0.94, true)
      GameTooltip:Show()
    end)
    control:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  local function syncTooltipControls()
    for _, control in ipairs(settings.checks) do
      if control.key:match("^tooltip") then control:SetChecked(W.db[control.key]) end
    end
    for _, radio in ipairs(settings.tooltipStyles) do radio:SetChecked(W.db.tooltipStyle == radio.mode) end
    for _, radio in ipairs(settings.tooltipModes) do radio:SetChecked(W.db.tooltipExplanations == radio.mode) end
    for _, control in ipairs(settings.tooltipFieldModes) do
      control.selected = W.TooltipFieldMode(control.key) == control.mode
      control:Paint()
    end
  end
  settings.SyncTooltipControls = syncTooltipControls
  settings.tooltipStyles, settings.tooltipModes, settings.tooltipFieldModes, settings.tooltipFieldLabels = {}, {}, {}, {}
  settings.tooltipFields = {}
  local function check(key, text, x, y, inverted, parent, description)
    local b = CreateFrame("CheckButton", nil, parent or options, "UICheckButtonTemplate")
    b:SetSize(24, 24); b:SetPoint("TOPLEFT", x, y); b:SetHitRectInsets(0, -360, 0, 0)
    local caption = label(b, text, 25, -6)
    b.caption = caption
    caption:SetWidth((parent or options):GetWidth() - x - 40)
    b.key, b.inverted = key, inverted
    b.description = description
    settings.checks[#settings.checks + 1] = b
    b:SetScript("OnClick", function(self)
      local value = self:GetChecked() and true or false
      if inverted then value = not value end
      W.db[key] = value
      if key == "details" and W.panel then W.panel.expanded = {} end
      if key == "showUnavailable" and W.panel then W.panel.scroll:SetVerticalScroll(0) end
      if key == "showMinimap" then W.SetMinimapVisible(value) end
      if key == "enableWrits" then W.SetOrderKind("waylaid") end
      if key == "professionIndicators" or key == "enableWrits" then W.UpdateProfessionIndicators() end
      if key == "auctionatorOnly" or key == "auctionatorPrices" then
        if key == "auctionatorOnly" and value then W.db.auctionatorPrices = true end
        if key == "auctionatorPrices" and not value then W.db.auctionatorOnly = false end
        for _, check in ipairs(settings.checks) do
          if check.key == "auctionatorOnly" or check.key == "auctionatorPrices" then check:SetChecked(W.db[check.key]) end
        end
        if not W.scanning then W.LoadSnapshot() end
      end
      W.Refresh()
    end)
    if description then help(b, text, description, "ANCHOR_LEFT") end
    return b
  end
  check("details", "Show details for all orders", 12, -70)
  check("showUnavailable", "Hide unpriced orders", 12, -96, true, options,
    "Hide orders without a price for the crate or Writ. Uncheck to show them again. Required goods may still be missing.")
  check("showMinimap", "Show the minimap icon", 12, -122, false, options,
    "Left-click opens Waylaid at the auction house. Right-click opens settings. If hidden, use /wcrate config.")
  check("enableWrits", "Enable Craftsman's Writs", 12, -148, false, options,
    "Enabled by default for new settings. Adds the Craftsman's Writs tab and item tooltips. Prices cover the writ and requested finished goods. Writs rank by cost per base reputation. Each tab is scanned separately.")
  local professionCheck = check("professionIndicators", "Profession recipe indicators", 12, -174, false, options,
    "Marks recipes whose crafted items are used by Waylaid Crates or enabled Writs. Hover the icons to see matching orders.")
  professionCheck.caption:SetWidth(240); professionCheck:SetHitRectInsets(0, -270, 0, 0)
  local newTag = label(professionCheck, "NEW", 31 + math.min(240, professionCheck.caption:GetStringWidth()), -6, "GameFontNormalSmall")
  newTag:SetTextColor(1, 0.82, 0)
  local position = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
  settings.professionIndicatorPosition = position
  position:SetSize(110, 23); position:SetPoint("TOPLEFT", 315, -174)
  local function syncProfessionPosition()
    position:SetText(W.Text(W.db.professionIndicatorPosition == "right" and "Right aligned" or "Before name"))
  end
  position:SetScript("OnClick", function()
    W.db.professionIndicatorPosition = W.db.professionIndicatorPosition == "right" and "before" or "right"
    syncProfessionPosition(); W.UpdateProfessionIndicators()
  end)
  help(position, "Profession recipe indicators", "Click to place the icons before the recipe name or align them to the right of the row.", "ANCHOR_LEFT")
  label(options, "Auctionator (optional)", 15, -218, "GameFontNormal")
  check("auctionatorPrices", "Use Auctionator's saved prices", 12, -238, false, options,
    "You do not need to scan with WaylaidCost to use Auctionator prices.\n\nIf it is unclear which scan is newer, WaylaidCost keeps its own results. Run a new Auctionator scan with both addons enabled to use its updated prices.\n\nBuying the full quantity may cost more than the estimate; WaylaidCost's Full Scan checks quantities at each price. Turn this off to use only WaylaidCost scans.")
  local priceNote = label(options, "Uses saved prices if no WaylaidCost scan exists, or if Auctionator's prices are clearly newer. Quantities at those prices are not checked.", 40, -268)
  priceNote:SetWidth(385); priceNote:SetTextColor(0.65, 0.74, 0.84)
  local auctionatorOnly = check("auctionatorOnly", "I only scan with Auctionator", 12, -314, false, options, W.auctionatorDisplayHelp)
  auctionatorOnly.caption:SetWidth(350)
  local modeWarning = CreateFrame("Frame", nil, options)
  modeWarning:SetSize(18, 18); modeWarning:SetPoint("TOPLEFT", 407, -317); modeWarning:EnableMouse(true)
  local warning = modeWarning:CreateTexture(nil, "ARTWORK")
  warning:SetAllPoints(); warning:SetTexture(W.warningIcon)
  modeWarning:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); W.AddAuctionatorDisplayHelp(GameTooltip); GameTooltip:Show()
  end)
  modeWarning:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local modeNote = label(options, "Hides scan buttons and repeated estimate notices. Stock and price tiers stay unverified.", 40, -344)
  modeNote:SetWidth(385); modeNote:SetTextColor(0.65, 0.74, 0.84)
  check("auctionatorSearch", "Search items with Auctionator", 12, -390, false, options,
    "Opens Auctionator searches when you click item names. Order names search for both the crate or writ and its recommended goods. If Auctionator is unavailable or this option is off, searches open in the Buy tab. This option does not change the prices used by WaylaidCost.")
  local searchNote = label(options, "Click an item name to search Auctionator. Order names also search for the recommended goods. This does not change your price source.", 40, -420)
  searchNote:SetWidth(385); searchNote:SetTextColor(0.65, 0.74, 0.84)
  label(tooltips, "Item tooltips", 15, -48, "GameFontNormalLarge")
  local replay = CreateFrame("Button", nil, tooltips)
  settings.tooltipSetupButton = replay
  replay:SetSize(210, 20); replay:SetPoint("TOPLEFT", 225, -47)
  local replayText = label(replay, "Tutorial · /wcrate setup", 0, -2)
  replayText:SetWidth(210); replayText:SetJustifyH("RIGHT"); replayText:SetTextColor(0.55, 0.74, 0.94)
  replay:SetScript("OnClick", function() GameTooltip:Hide(); W.StartTooltipSetup() end)
  help(replay, "Replay tutorial", "/wcrate setup replays the guided tooltip example without changing your saved preferences.", "ANCHOR_LEFT")
  check("itemTooltips", "Show prices on crate / writ item tooltips", 12, -80, false, tooltips,
    "Adds cached goods prices when hovering a crate or enabled writ in your bags, the auction house, or an item link. Disabling this only hides WaylaidCost's section.")
  check("materialTooltips", "Show order names on material tooltips", 12, -112, false, tooltips,
    "Lists the Waylaid Crates and enabled Writs that use the hovered item.")
  label(tooltips, "Tooltip information", 15, -145, "GameFontNormal")
  for i, choice in ipairs({{"simple", "Simple"}, {"detailed", "Detailed"}, {"custom", "Custom"}}) do
    local mode = choice[1]
    local radio = CreateFrame("CheckButton", nil, tooltips, "UIRadioButtonTemplate")
    radio:SetSize(18, 18); radio:SetPoint("TOPLEFT", 18 + (i - 1) * 140, -168)
    radio:SetHitRectInsets(0, -110, 0, 0)
    label(radio, choice[2], 25, -3)
    radio.mode = mode
    settings.tooltipStyles[#settings.tooltipStyles + 1] = radio
    radio:SetScript("OnClick", function() W.SetTooltipStyle(mode); syncTooltipControls() end)
    help(radio, "Tooltip information", "Secondary details use Shift. Choose Hidden, Always or Shift beside each field.", "ANCHOR_LEFT")
  end
  for i, option in ipairs(W.tooltipOptions) do
    local key = option[1]
    local y = -199 - (i - 1) * 30
    local field = CreateFrame("Button", nil, tooltips)
    field:SetSize(198, 28); field:SetPoint("TOPLEFT", 15, y); field.key = key
    local caption = label(field, option[2], 0, -3)
    caption:SetWidth(198); caption:SetWordWrap(true)
    help(field, option[2], option[3] or "Hover the name to highlight this field. Choose Hidden, Always or Shift to save its display mode.", "ANCHOR_LEFT")
    settings.tooltipFieldLabels[#settings.tooltipFieldLabels + 1] = field
    local track = CreateFrame("Frame", nil, tooltips)
    track:SetSize(210, 24); track:SetPoint("TOPLEFT", 225, y)
    local base = track:CreateTexture(nil, "BACKGROUND")
    base:SetAllPoints(); base:SetColorTexture(0.06, 0.08, 0.10, 0.85)
    settings.tooltipFields[key] = {label=field, choices={}, track=track}
    for j, choice in ipairs({
      {"hidden", "Hidden", "Do not show this information on item tooltips."},
      {"always", "Always", "Show this information whenever you hover the item."},
      {"shift", "Shift", "Hold Shift and hover the item again to show this information."},
    }) do
      local value = choice[1]
      local mode = CreateFrame("Button", nil, track)
      mode:SetSize(68, 22); mode:SetPoint("TOPLEFT", 1 + (j - 1) * 70, -1)
      mode.fill = mode:CreateTexture(nil, "BACKGROUND"); mode.fill:SetAllPoints()
      mode.caption = mode:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      mode.caption:SetPoint("CENTER"); mode.caption:SetSize(64, 22); mode.caption:SetWordWrap(true); mode.caption:SetJustifyH("CENTER")
      mode.caption:SetText(W.Text(choice[2]))
      mode.key, mode.mode = key, value
      function mode:Paint(hovered)
        self.fill:SetColorTexture(self.selected and 0.18 or 0.4, self.selected and 0.27 or 0.5,
          self.selected and 0.33 or 0.6, self.selected and 1 or hovered and 0.14 or 0)
        self.caption:SetTextColor(self.selected and 1 or 0.65, self.selected and 0.94 or 0.71, self.selected and 0.78 or 0.77)
      end
      mode:SetScript("OnClick", function()
        W.SetTooltipFieldMode(key, value); syncTooltipControls(); W.Refresh()
      end)
      help(mode, choice[2], choice[3], "ANCHOR_LEFT")
      mode:HookScript("OnEnter", function(self) self:Paint(true) end)
      mode:HookScript("OnLeave", function(self) self:Paint() end)
      settings.tooltipFieldModes[#settings.tooltipFieldModes + 1] = mode
      settings.tooltipFields[key].choices[value] = mode
    end
  end
  label(tooltips, "Explanations", 15, 146 - tooltipHeight, "GameFontNormal")
  local explanation = "Adds calculation explanations to the selected information. In Shift mode, hold Shift and hover again. Disabled information stays hidden."
  for i, choice in ipairs({{"shift", "Shift"}, {"always", "Always"}, {"never", "Never"}}) do
    local mode = choice[1]
    local radio = CreateFrame("CheckButton", nil, tooltips, "UIRadioButtonTemplate")
    radio:SetSize(18, 18); radio:SetPoint("TOPLEFT", 18 + (i - 1) * 140, 124 - tooltipHeight)
    radio:SetHitRectInsets(0, -110, 0, 0)
    label(radio, choice[2], 25, -3)
    radio.mode = mode
    settings.tooltipModes[#settings.tooltipModes + 1] = radio
    radio:SetScript("OnClick", function()
      W.db.tooltipExplanations = mode
      W.db.tooltipStyle = "custom"
      syncTooltipControls()
    end)
    help(radio, "Tooltip explanations", explanation, "ANCHOR_LEFT")
  end
  label(rewards, "Merchant Favor per filled crate", 15, -48, "GameFontNormalLarge")
  local favorNote = label(rewards, "Base Favor depends on the crafting tier and rarity. You can edit these values.", 15, -80)
  favorNote:SetWidth(405)
  label(rewards, "Common", 213, -126); label(rewards, color("Uncommon", GREEN), 311, -126)
  for i, family in ipairs({"Apprentice", "Journeyman", "Expert", "Artisan"}) do
    label(rewards, family, 15, -135 - i * 34)
    for quality = 1, 2 do
      local q, f = quality, family
      local edit = CreateFrame("EditBox", nil, rewards, "InputBoxTemplate")
      edit:SetSize(70, 22); edit:SetPoint("TOPLEFT", 212 + (q - 1) * 98, -129 - i * 34)
      edit:SetAutoFocus(false); edit:SetNumeric(true); edit:SetMaxLetters(5)
      edit.family, edit.quality = f, q
      edit:SetScript("OnEditFocusLost", function(self)
        local value = tonumber(self:GetText())
        value = value and value > 0 and value or nil
        W.db.rewards[f] = W.db.rewards[f] or {}
        if W.db.rewards[f][q] ~= value then W.db.rewards[f][q] = value; W.Refresh() end
      end)
      edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      edit:SetScript("OnEscapePressed", function() settings:Hide() end)
      settings.edits[#settings.edits + 1] = edit
    end
  end
  local rewardNote = label(rewards, "Apprentice: 5 / 10. Journeyman: 10 / 20.\nExpert: 15 / 30. Artisan: 20 / 40.\nEstimates exclude the Performance Bonus, which can double Favor.\nThese settings apply to WaylaidCost calculations.", 15, -306)
  rewardNote:SetWidth(415)
  local credits = label(settings, "Author: " .. W.author .. "  ·  Version: " .. W.version, 15, -469)
  settings.credits = credits
  credits:SetWidth(310); credits:SetTextColor(0.65, 0.71, 0.79)
  local client = label(settings, W.target, 15, -492)
  settings.client = client
  client:SetWidth(310); client:SetTextColor(0.65, 0.71, 0.79)
  settings.close = button(settings, "Close", 85, -14, -492, function() settings:Hide() end)
  W.BuildTooltipPreview(settings, tooltips)
  W.BuildGeneralPreview(settings, options)
  W.BuildTooltipGuide(settings)
  selectTab(1)
  settings:SetScript("OnShow", function()
    if W.panel and W.panel.auctionGuide then W.panel.auctionGuide:Stop() end
    W.db.settingsVisited = true
    for _, b in ipairs(settings.checks) do
      local value = W.db[b.key] and true or false
      if b.inverted then value = not value end
      b:SetChecked(value)
    end
    for _, edit in ipairs(settings.edits) do edit:SetText(W.Text(tostring((W.db.rewards[edit.family] or {})[edit.quality] or ""))) end
    syncTooltipControls()
    syncProfessionPosition()
    settings.preview:SetShown(settings.selectedTab == 2)
    settings.preview:Render()
    settings.generalPreview:SetShown(settings.selectedTab == 1); settings.generalPreview:Render()
    if settings.selectedTab == 2 then
      W.db.tooltipsVisited = true; settings.tooltipGuide:Offer()
    end
  end)
  settings:Hide()
  settings:SetScript("OnHide", function()
    settings:StopMovingOrSizing()
    settings.tooltipGuide:Stop()
    settings.preview:Hide()
    settings.generalPreview:Hide()
    support:Hide()
    GameTooltip:Hide()
    for _, edit in ipairs(settings.edits) do edit:ClearFocus() end
    if W.MaybeOfferAuctionGuide then W.MaybeOfferAuctionGuide() end
  end)
end

function W.BuildGeneralPreview(settings, page)
  local preview = CreateFrame("Frame", nil, page)
  settings.generalPreview = preview
  preview:SetSize(410, 395); preview:SetPoint("TOPLEFT", 460, -48)
  preview.focusKey = "details"
  preview.context = label(preview, "Auction House · Waylaid", 12, -12, "GameFontNormal")
  preview.context:SetWidth(385)
  local example = label(preview, "Example (preview only)", 12, -34)
  example:SetTextColor(0.6, 0.7, 0.8)
  local scene = CreateFrame("Frame", nil, preview, "BackdropTemplate")
  scene:SetSize(388, 224); scene:SetPoint("TOPLEFT", 12, -63); backdrop(scene)
  local windowTitle = label(scene, W.title, 10, -8, "GameFontNormalSmall")
  windowTitle:SetWidth(278); windowTitle:SetHeight(16); windowTitle:SetWordWrap(false)
  local fastBadge = CreateFrame("Frame", nil, scene, "BackdropTemplate")
  fastBadge:SetSize(78, 18); fastBadge:SetPoint("TOPRIGHT", -8, -5)
  fastBadge:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  fastBadge:SetBackdropColor(0.2, 0.04, 0.035, 1); fastBadge:SetBackdropBorderColor(0.35, 0.42, 0.51, 1)
  local fastText = label(fastBadge, "Fast Scan", 4, -3)
  fastText:SetWidth(70); fastText:SetJustifyH("CENTER"); fastText:SetTextColor(1, 0.82, 0.45)
  local selectedTab = scene:CreateTexture(nil, "BACKGROUND")
  selectedTab:SetSize(178, 22); selectedTab:SetColorTexture(0.12, 0.16, 0.21, 1)
  local tabLine = scene:CreateTexture(nil, "ARTWORK")
  tabLine:SetSize(178, 2); tabLine:SetColorTexture(0.95, 0.77, 0.35, 1)
  local tabs = label(scene, "Waylaid Crates", 12, -33)
  tabs:SetWidth(174); tabs:SetHeight(16); tabs:SetWordWrap(false)
  local writTab = label(scene, "Craftsman's Writs", 198, -33)
  writTab:SetWidth(174); writTab:SetHeight(16); writTab:SetWordWrap(false)
  local columns = CreateFrame("Frame", nil, scene)
  preview.columns = columns
  columns:SetSize(368, 18); columns:SetPoint("TOPLEFT", 10, -58)
  local headerFill = columns:CreateTexture(nil, "BACKGROUND")
  headerFill:SetAllPoints(); headerFill:SetColorTexture(0.12, 0.15, 0.2, 1)
  columns.order = label(columns, "Crate", 3, -3)
  columns.goods = label(columns, "Materials", 140, -3)
  columns.cost = label(columns, "Prices", 278, -3)
  columns.order:SetWidth(128); columns.goods:SetWidth(132); columns.cost:SetWidth(88)
  for _, text in ipairs({columns.order, columns.goods, columns.cost}) do
    text:SetHeight(14); text:SetWordWrap(false)
  end
  columns.cost:SetJustifyH("RIGHT")
  preview.rows = {}
  for i = 1, 5 do
    local row = CreateFrame("Frame", nil, scene)
    row:SetSize(368, 27); row:SetPoint("TOPLEFT", 10, -80 - (i - 1) * 27)
    row.fill = row:CreateTexture(nil, "BACKGROUND"); row.fill:SetAllPoints()
    row.fill:SetColorTexture(0.03, 0.12, 0.05, 0.8)
    row.highlight = row:CreateTexture(nil, "BACKGROUND"); row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(0.75, 0.55, 0.12, 0.2)
    row.marker = row:CreateTexture(nil, "ARTWORK"); row.marker:SetSize(2, 14)
    row.marker:SetPoint("LEFT", 130, 0); row.marker:SetColorTexture(0.9, 0.72, 0.3, 0.8)
    row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 0, 0)
    row.name = label(row, "", 29, -4); row.name:SetWidth(334); row.name:SetHeight(24); row.name:SetWordWrap(true)
    row.goods = label(row, "", 140, -4); row.goods:SetWidth(132); row.goods:SetHeight(24); row.goods:SetWordWrap(true)
    row.cost = label(row, "", 278, -4); row.cost:SetWidth(88); row.cost:SetHeight(14)
    row.cost:SetWordWrap(false); row.cost:SetJustifyH("RIGHT")
    preview.rows[i] = row
  end
  local map = CreateFrame("Frame", nil, scene)
  map:SetSize(365, 130); map:SetPoint("TOPLEFT", 10, -42)
  local mapTexture = map:CreateTexture(nil, "ARTWORK")
  mapTexture:SetTexture("Interface\\Icons\\INV_Misc_Map_01"); mapTexture:SetSize(82, 82); mapTexture:SetPoint("TOPLEFT", 15, -8)
  local pin = map:CreateTexture(nil, "OVERLAY")
  pin:SetTexture(W.icon); pin:SetSize(25, 25); pin:SetPoint("TOPLEFT", 79, -58)
  local mapText = label(map, "/wcrate config", 126, -25, "GameFontNormal")
  mapText:SetWidth(210)
  label(map, "Right-click: settings and filters.", 126, -50):SetWidth(210)
  local heading = label(preview, "", 12, -300, "GameFontNormal")
  heading:SetWidth(385)
  local note = label(preview, "", 12, -325)
  note:SetWidth(385); note:SetWordWrap(true); note:SetTextColor(0.75, 0.82, 0.9)
  local controls = {}
  for _, control in ipairs(settings.checks) do if control:GetParent() == page then controls[control.key] = control end end
  local crate, writ = W.ordersByID[248689], W.ordersByID[264033]
  local function itemIcon(order)
    return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(order.itemID)
      or (GetItemIcon and GetItemIcon(order.itemID))
      or (order.kind == "writ" and "Interface\\Icons\\INV_Scroll_03" or "Interface\\Icons\\INV_Crate_03")
  end
  -- A small recipe list uses the same category/row layout as the profession UI.
  local professions = CreateFrame("Frame", nil, scene, "BackdropTemplate")
  preview.professions = professions
  professions:SetAllPoints(scene)
  professions:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  professions:SetBackdropColor(0.065, 0.05, 0.03, 1); professions:SetBackdropBorderColor(0.4, 0.3, 0.12, 1)
  local professionTitle = label(professions, "Tailoring", 10, -8, "GameFontNormal")
  professionTitle:SetWidth(368); professionTitle:SetHeight(16); professionTitle:SetJustifyH("CENTER"); professionTitle:SetWordWrap(false)
  local search = CreateFrame("Frame", nil, professions, "BackdropTemplate")
  search:SetSize(270, 18); search:SetPoint("TOPLEFT", 10, -31); backdrop(search)
  label(search, "Search", 7, -3):SetTextColor(0.6, 0.58, 0.5)
  local filter = CreateFrame("Frame", nil, professions, "BackdropTemplate")
  filter:SetSize(88, 18); filter:SetPoint("TOPRIGHT", -10, -31); backdrop(filter)
  local filterText = label(filter, "Filter", 4, -3, "GameFontNormalSmall")
  filterText:SetWidth(80); filterText:SetJustifyH("CENTER"); filterText:SetHeight(14); filterText:SetWordWrap(false)
  for index, title in ipairs({"Reagents", "Bags"}) do
    local category = CreateFrame("Frame", nil, professions, "BackdropTemplate")
    category:SetSize(368, 20); category:SetPoint("TOPLEFT", 10, index == 1 and -57 or -134)
    category:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    category:SetBackdropColor(0.14, 0.085, 0.015, 1); category:SetBackdropBorderColor(0.42, 0.28, 0.06, 1)
    local text = label(category, title, 7, -3, "GameFontNormal")
    text:SetWidth(330); text:SetHeight(16); text:SetWordWrap(false)
    local minus = category:CreateTexture(nil, "ARTWORK")
    minus:SetSize(10, 2); minus:SetPoint("RIGHT", -8, 0); minus:SetColorTexture(1, 0.82, 0, 1)
  end
  professions.rows = {}
  for i, recipe in ipairs({
    {"Bolt of Mageweave", 248708}, {"Bolt of Silk Cloth", 248705},
    {"Mageweave Bag", 264104}, {"Runecloth Bag", 264153},
  }) do
    local entry = CreateFrame("Frame", nil, professions)
    entry:SetSize(360, 24); entry:SetPoint("TOPLEFT", 14, (i <= 2 and -81 or -158) - ((i - 1) % 2) * 24)
    entry.recipe, entry.order = recipe[1], W.ordersByID[recipe[2]]
    entry.name = label(entry, "", 12, -5)
    entry.name:SetWidth(316); entry.name:SetHeight(16); entry.name:SetWordWrap(false)
    entry.badge = CreateFrame("Button", nil, entry, "BackdropTemplate")
    entry.badge:SetSize(20, 20)
    entry.badge:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    entry.badge:SetBackdropColor(0.8, 0.6, 0.1, 0.14); entry.badge:SetBackdropBorderColor(0.8, 0.62, 0.2, 0.7)
    entry.badge.icon = entry.badge:CreateTexture(nil, "ARTWORK")
    entry.badge.icon:SetSize(16, 16); entry.badge.icon:SetPoint("CENTER")
    entry.badge.icon:SetTexture(itemIcon(entry.order))
    entry.badge:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      W.AddUsageAttribution(GameTooltip)
      GameTooltip:AddLine(W.Text("Usable in: %s", W.OrderName(entry.order)), 1, 0.82, 0.45, true)
      GameTooltip:Show()
    end)
    local function hideUsage(self)
      if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    entry.badge:SetScript("OnLeave", hideUsage); entry.badge:SetScript("OnHide", hideUsage)
    professions.rows[i] = entry
  end
  local function bundleText(bundle)
    return W.Text("%d × %s", bundle[1], W.ItemLabel(bundle[2]))
  end
  local function row(index, text, order, green, goods)
    local entry = preview.rows[index]
    entry:ClearAllPoints(); entry:SetPoint("TOPLEFT", scene, "TOPLEFT", 10, -80 - (index - 1) * 27)
    entry:Show(); entry.name:SetText(text); entry.name:SetTextColor(green and 0.3 or 0.8, green and 1 or 0.85, green and 0.3 or 0.9)
    entry.icon:SetShown(order ~= nil)
    entry.icon:SetSize(20, 20); entry.icon:ClearAllPoints(); entry.icon:SetPoint("LEFT", 0, 0)
    entry.name:ClearAllPoints(); entry.name:SetPoint("TOPLEFT", order and 29 or 8, -4)
    entry.name:SetWidth(order and 103 or 334)
    entry.fill:SetShown(order ~= nil and green)
    entry.highlight:Hide(); entry.marker:Hide()
    entry.goods:SetText(goods or ""); entry.goods:SetShown(order ~= nil)
    entry.cost:SetText(W.Price(nil)); entry.cost:SetShown(order ~= nil)
    if order then entry.icon:SetTexture(itemIcon(order)) end
    return entry
  end
  function preview:Render()
    if not self:IsShown() then return end
    local key = self.hoverKey or self.focusKey
    local visible = key ~= "auctionatorPrices" and key ~= "auctionatorSearch" and key ~= "auctionatorOnly"
    self.context:SetShown(visible); example:SetShown(visible); scene:SetShown(visible)
    heading:SetShown(visible); note:SetShown(visible)
    if not visible then return end
    local control = controls[key] or controls.professionIndicators
    local enabled = W.db[key]
    if control.inverted then enabled = not enabled end
    if self.hoverKey and key ~= "professionIndicatorPosition" and key ~= "showUnavailable" then enabled = true end
    for _, entry in ipairs(self.rows) do entry:Hide() end
    map:Hide(); professions:Hide(); tabs:Show(); writTab:SetShown(W.db.enableWrits)
    windowTitle:SetText(W.title); fastBadge:Show(); selectedTab:Show(); tabLine:Show(); columns:Show()
    preview.context:SetText(W.Text("Auction House · Waylaid"))
    local writView = key == "enableWrits" and enabled
    selectedTab:ClearAllPoints(); selectedTab:SetPoint("TOPLEFT", writView and 194 or 6, -27)
    tabLine:ClearAllPoints(); tabLine:SetPoint("TOPLEFT", writView and 194 or 6, -48)
    columns.order:SetText(W.Text(writView and "Writ" or "Crate"))
    columns.goods:SetText(W.Text(writView and "Required goods" or "Materials"))
    columns.cost:SetText(W.Text("Prices"))
    tabs:SetText(W.Text("Waylaid Crates")); writTab:SetText(W.Text("Craftsman's Writs"))
    heading:SetText(control.caption:GetText())
    local explanation = control.description
    if key == "showUnavailable" then explanation = control.description end
    note:SetText(W.Text(explanation or "Expanded orders show their filling options beneath the recommended choice. Hover previews the enabled option; clicking saves your choice."))
    if key == "showMinimap" then
      preview.context:SetText(W.Text("Minimap preview")); windowTitle:SetText(W.Text("Minimap preview"))
      tabs:Hide(); writTab:Hide(); map:Show(); pin:SetShown(enabled)
      fastBadge:Hide(); selectedTab:Hide(); tabLine:Hide(); columns:Hide()
    elseif key == "professionIndicators" or key == "professionIndicatorPosition" then
      preview.context:SetText(W.Text("Professions preview")); windowTitle:SetText(W.Text("Professions preview"))
      fastBadge:Hide(); selectedTab:Hide(); tabLine:Hide(); columns:Hide()
      tabs:Hide(); writTab:Hide(); professions:Show()
      for _, entry in ipairs(professions.rows) do
        local showBadge = (key == "professionIndicatorPosition" or enabled)
          and (entry.order.kind ~= "writ" or W.db.enableWrits)
        entry.name:SetText(W.SafeText(W.ItemLabel(entry.recipe)))
        entry.badge:SetShown(showBadge)
        entry.badge:ClearAllPoints(); entry.name:ClearAllPoints()
        local before = showBadge and W.db.professionIndicatorPosition ~= "right"
        entry.name:SetPoint("TOPLEFT", before and 34 or 12, -5)
        entry.name:SetWidth(before and 312 or 316)
        if before then entry.badge:SetPoint("LEFT", 10, 0)
        else entry.badge:SetPoint("RIGHT", -2, 0) end
      end
    elseif key == "enableWrits" then
      writTab:SetShown(enabled)
      local order = enabled and writ or crate
      row(1, W.OrderName(order), order, true, bundleText(order.bundles[1]))
    elseif key == "showUnavailable" then
      row(1, W.OrderName(crate), crate, true, W.Text("Scanned price"))
      local missing = row(2, W.Text("Unpriced order"), crate, false, W.Text("No recorded price"))
      missing.highlight:Show(); missing:SetShown(not enabled)
    else
      row(1, W.OrderName(crate), crate, true, bundleText(crate.bundles[1]))
      if enabled then
        for i = 1, math.min(3, #crate.bundles) do
          local bundle = crate.bundles[i]
          local entry = row(i + 1, "", nil, i == 1)
          entry.highlight:Show(); entry.marker:Show()
          entry.goods:SetText(bundleText(bundle)); entry.goods:Show(); entry.cost:Show()
        end
      end
    end
  end
  for key, control in pairs(controls) do
    local field = key
    control:HookScript("OnEnter", function() preview.hoverKey = field; preview:Render() end)
    control:HookScript("OnLeave", function() preview.hoverKey = nil; preview:Render() end)
    control:HookScript("OnClick", function() preview.hoverKey, preview.focusKey = nil, field; preview:Render() end)
  end
  settings.professionIndicatorPosition:HookScript("OnEnter", function() preview.hoverKey = "professionIndicatorPosition"; preview:Render() end)
  settings.professionIndicatorPosition:HookScript("OnLeave", function() preview.hoverKey = nil; preview:Render() end)
  settings.professionIndicatorPosition:HookScript("OnClick", function() preview.hoverKey, preview.focusKey = nil, "professionIndicatorPosition"; preview:Render() end)
  preview:SetScript("OnHide", function() preview.hoverKey = nil end)
end

function W.ToggleSettings()
  if not W.db then return end
  GameTooltip:Hide()
  if not W.settings then buildSettings() end
  W.settings:SetShown(not W.settings:IsShown())
end

function W.ShowSettings(tab)
  if not W.db then return end
  if not W.settings then buildSettings() end
  W.settings:Show()
  if tab == "tooltips" then W.settings.tabs[2]:Click() end
end

function W.SetMinimapVisible(value)
  W.db.showMinimap = value and true or false
  if W.minimap then W.minimap:SetShown(W.db.showMinimap) end
  if W.optionsPanel then W.optionsPanel.minimap:SetChecked(W.db.showMinimap) end
  if W.settings then
    for _, check in ipairs(W.settings.checks) do
      if check.key == "showMinimap" then check:SetChecked(W.db.showMinimap) end
    end
  end
end

function W.RegisterOptions()
  if W.optionsPanel or not W.db then return end
  local modern = Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory
  if not modern and not InterfaceOptions_AddCategory then return end
  local panel = CreateFrame("Frame")
  panel.name = "WaylaidCost"
  panel:Hide()
  label(panel, "WaylaidCost", 16, -16, "GameFontNormalLarge")
  local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  check:SetSize(24, 24); check:SetPoint("TOPLEFT", 16, -55)
  local caption = label(check, "Show the minimap icon", 28, -5)
  caption:SetWidth(360)
  check:SetHitRectInsets(0, -360, 0, 0)
  check:SetScript("OnClick", function(self) W.SetMinimapVisible(self:GetChecked()) end)
  panel.minimap = check
  panel:SetScript("OnShow", function() check:SetChecked(W.db.showMinimap) end)
  local open = button(panel, "Settings", 220, 0, 0, function()
    GameTooltip:Hide()
    if HideUIPanel then
      if SettingsPanel then HideUIPanel(SettingsPanel) end
      if InterfaceOptionsFrame then HideUIPanel(InterfaceOptionsFrame) end
    end
    W.ShowSettings()
  end)
  open:ClearAllPoints(); open:SetPoint("TOPLEFT", 16, -100)
  panel.openSettings = open
  W.optionsPanel = panel
  if modern then
    W.optionsCategory = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(W.optionsCategory)
  else
    InterfaceOptions_AddCategory(panel)
  end
end

local function releaseRow(row)
  row:Hide()
  row.completed:Hide()
  row:SetScript("OnClick", nil); row:SetScript("OnEnter", nil)
  row.search:SetScript("OnClick", nil); row.search:SetScript("OnEnter", nil)
  row.goodsSearch:SetScript("OnClick", nil); row.goodsSearch:SetScript("OnEnter", nil)
  row.goodsSearch:Hide()
  row.expand:SetScript("OnClick", nil); row.quest:SetScript("OnClick", nil)
  row.name:SetText(W.Text("")); row.sub:SetText(W.Text("")); row.icon:SetTexture(nil)
  row.goodsLabel:SetText(""); row.goodsCost:SetText("")
  row.reputation:SetText("")
  for _, field in ipairs(row.cols) do field:SetText(W.Text("")) end
end

function W.ReleaseResults()
  W.results = nil
  W.goalCache = nil
  W.reputationComparison = nil
  W.comparisonPriceSources = nil
  -- Keep the reusable frames, but release closures that retain old quotes and
  -- purchase plans (including rows left over from a larger previous view).
  if W.panel then
    for _, row in ipairs(W.panel.rows) do releaseRow(row) end
  end
end

local function smoothScanProgress(bar, elapsed)
  local current, target = bar:GetValue(), bar.target
  local value = current + (target - current) * math.min(1, elapsed * 6)
  if math.abs(target - value) < 0.0001 then
    value = target; bar:SetScript("OnUpdate", nil)
  end
  bar:SetValue(value)
end

local function buildScanProgress(panel)
  local bar = CreateFrame("StatusBar", nil, panel, "BackdropTemplate")
  panel.scanProgress = bar
  bar:SetSize(300, 16); bar:SetPoint("BOTTOMLEFT", 15, 35)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetStatusBarColor(0.25, 0.55, 0.8, 0.9); bar:SetMinMaxValues(0, 1)
  bar:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  bar:SetBackdropColor(0.04, 0.06, 0.09, 1); bar:SetBackdropBorderColor(0.25, 0.32, 0.4, 1)
  bar.pulse = bar:CreateTexture(nil, "ARTWORK")
  bar.pulse:SetAllPoints(); bar.pulse:SetColorTexture(0.2, 0.48, 0.75, 0.45)
  bar.animation = bar.pulse:CreateAnimationGroup(); bar.animation:SetLooping("BOUNCE")
  -- Unknown Full Scan browse phases stay indeterminate.
  local pulse = bar.animation:CreateAnimation("Alpha")
  pulse:SetFromAlpha(0.25); pulse:SetToAlpha(0.85); pulse:SetDuration(0.7)
  bar.text = label(bar, "", 6, -1)
  bar.text:SetWidth(288); bar.text:SetHeight(14); bar.text:SetWordWrap(false); bar.text:SetJustifyH("CENTER")
  bar:SetScript("OnHide", function(self)
    self.animation:Stop(); self.indeterminate, self.session = nil, nil
    self:SetScript("OnUpdate", nil)
  end)
  bar:Hide()
end

function W.UpdateScanProgress()
  local p = W.panel
  if not p or not p.scanProgress then return false end
  local bar, state = p.scanProgress, W.scanProgress
  if not p:IsShown() or not state or state.kind ~= (W.IsWritView() and "writs" or "waylaid") then
    bar:Hide(); return false
  end
  local unknown = state.phase == "loading" or state.phase == "browse"
  local value = state.total > 0 and state.completed / state.total or 0
  if state.phase == "items" then
    -- Only interpolate towards received catalogue items. Waiting alone never
    -- advances the target; absent items are confirmed when the scan finishes.
    if bar.session ~= state.session then bar:SetValue(0); bar.session = state.session end
    bar.target = math.min(0.99, value)
    bar:SetScript("OnUpdate", bar:GetValue() < bar.target and smoothScanProgress or nil)
  else
    bar:SetScript("OnUpdate", nil); bar:SetValue(unknown and 0 or value)
  end
  bar.pulse:SetShown(unknown)
  if unknown ~= bar.indeterminate then
    bar.indeterminate = unknown
    if unknown then bar.animation:Play() else bar.animation:Stop() end
  end
  local detail
  if state.phase == "complete" then detail = W.Text("Scan complete")
  elseif state.phase == "loading" then detail = W.Text("Loading item data")
  elseif state.phase == "browse" then detail = W.Text("%d results received", state.results)
  elseif state.phase == "items" then detail = W.Text("Items received: %d/%d", state.completed, state.total)
  else detail = W.Text("%s: %d/%d", W.L(state.phase == "orders" and "Orders" or "Materials"), state.completed, state.total) end
  bar.text:SetText(W.Text(state.mode == "fast" and "Fast Scan" or "Full Scan") .. " · " .. detail)
  bar:Show()
  return true
end

function W.BuildUI(parent)
  local panel = CreateFrame("Frame", "WaylaidCostFrame", parent, "BackdropTemplate")
  W.panel = panel
  -- Leave Blizzard's money strip and bottom tabs outside our content area.
  panel:SetPoint("TOPLEFT", 4, -30); panel:SetPoint("BOTTOMRIGHT", -4, 30)
  panel:SetFrameLevel(parent:GetFrameLevel() + 20); backdrop(panel); panel:EnableMouse(true)
  local background = panel:CreateTexture(nil, "BACKGROUND")
  background:SetPoint("TOPLEFT", 3, -3); background:SetPoint("BOTTOMRIGHT", -3, 3)
  background:SetColorTexture(0.035, 0.045, 0.065, 1)
  panel.expanded, panel.rows = {}, {}
  panel.viewTabs = {}
  local tabX = 58
  for i, entry in ipairs({{"waylaid", "Waylaid Crates", 145}, {"writs", "Craftsman's Writs", 175}}) do
    local kind = entry[1]
    local tab = CreateFrame("Button", nil, panel)
    local tabWidth = W.Locale() == "enUS" and entry[3] or (i == 1 and 166 or 174)
    tab:SetSize(tabWidth, 27)
    tab:SetPoint("TOPLEFT", tabX, -10)
    tabX = tabX + tabWidth + 4
    tab.bg = tab:CreateTexture(nil, "BACKGROUND"); tab.bg:SetAllPoints()
    tab.selectedLine = tab:CreateTexture(nil, "ARTWORK")
    tab.selectedLine:SetPoint("BOTTOMLEFT", 0, 0); tab.selectedLine:SetPoint("BOTTOMRIGHT", 0, 0); tab.selectedLine:SetHeight(2)
    tab.selectedLine:SetColorTexture(0.95, 0.77, 0.35, 1)
    tab.label = label(tab, entry[2], 0, 0, "GameFontNormal")
    tab.label:ClearAllPoints(); tab.label:SetPoint("CENTER")
    tab:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
    tab:SetScript("OnClick", function() GameTooltip:Hide(); W.SetOrderKind(kind) end)
    tab:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(W.Text(entry[2]), 1, 0.82, 0.45)
      if kind == "writs" then W.AddWritResetDetails(GameTooltip) end
      GameTooltip:AddLine(W.Text("Each tab keeps its own scan. Switching tabs stops an active scan."), 0.8, 0.85, 0.9, true)
      GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.viewTabs[kind] = tab
  end
  panel.cashback = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  panel.cashback:SetSize(24, 24)
  local cashbackLabel = label(panel.cashback, "Cashback", 25, -6)
  panel.cashbackLabel = cashbackLabel
  local cashbackWidth = math.ceil(cashbackLabel:GetStringWidth())
  panel.cashback:SetPoint("TOPLEFT", 15, -47)
  panel.cashback:SetHitRectInsets(0, -cashbackWidth - 1, 0, 0)
  panel.cashback:SetScript("OnClick", function(self)
    W.db.cashback = self:GetChecked() and true or false
    panel.scroll:SetVerticalScroll(0); W.Refresh()
  end)
  panel.cashback:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(W.Text("Cashback"), 1, 0.82, 0.45)
    GameTooltip:AddLine(W.Text("Subtracts known turn-in payments. Orders with unknown payments show the full cost."), 0.8, 0.85, 0.9, true)
    GameTooltip:Show()
  end)
  panel.cashback:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local zoneFilter = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
  panel.zoneFilter = zoneFilter
  zoneFilter:SetSize(178, 24)
  zoneFilter:SetPoint("LEFT", panel.cashback, "RIGHT", cashbackWidth + 20, 0)
  zoneFilter:Hide()
  local function zoneSelected(zone) return W.writZone == zone end
  local function selectZone(zone)
    if zoneSelected(zone) then return end
    W.writZone = zone
    panel.scroll:SetVerticalScroll(0)
    W.Refresh()
  end
  zoneFilter:SetupMenu(function(_, root)
    local zones, seen = {}, {}
    for _, order in ipairs(WaylaidCostWrits) do
      for _, place in ipairs(order.turnIns or {}) do
        local zone = place.zone
        if zone and not seen[zone] then
          seen[zone] = true
          zones[#zones + 1] = {key = zone, text = W.L(zone)}
        end
      end
    end
    table.sort(zones, function(a, b) return a.text < b.text end)
    root:CreateTitle(W.L("Turn-in zone"))
    root:CreateRadio(W.L("All zones"), zoneSelected, selectZone)
    for _, zone in ipairs(zones) do root:CreateRadio(zone.text, zoneSelected, selectZone, zone.key) end
    root:CreateRadio(W.L("Unknown destination"), zoneSelected, selectZone, "")
  end)
  W.BuildProgress(panel)
  panel.summary = label(panel, "", 15, -85)
  panel.summary:SetPoint("TOPRIGHT", -265, -85)
  panel.summary:SetHeight(18)
  panel.summary:SetJustifyV("TOP")
  panel.estimatedPrices = label(panel, "Estimated prices", 0, 0)
  panel.estimatedPrices:ClearAllPoints(); panel.estimatedPrices:SetPoint("TOPRIGHT", -15, -85)
  panel.estimatedPrices:SetSize(245, 18); panel.estimatedPrices:SetJustifyH("RIGHT")
  panel.estimatedPrices:SetTextColor(1, 0.55, 0.15)
  panel.estimatedPrices:Hide()
  panel.estimateInfo = CreateFrame("Frame", nil, panel)
  panel.estimateInfo:SetAllPoints(panel.estimatedPrices)
  panel.estimateInfo:EnableMouse(true)
  panel.estimateInfo:SetScript("OnEnter", function(self) self.hovered = true; showEstimatedPrices(self) end)
  panel.estimateInfo:SetScript("OnLeave", function(self) self.hovered = nil; GameTooltip:Hide() end)
  panel.estimateInfo:SetScript("OnHide", function(self)
    if self.hovered then self.hovered = nil; GameTooltip:Hide() end
  end)
  panel.estimateInfo:Hide()
  panel.auctionatorInfo = CreateFrame("Frame", nil, panel)
  panel.auctionatorInfo:SetSize(18, 18); panel.auctionatorInfo:SetPoint("TOPRIGHT", -15, -85)
  panel.auctionatorInfo:EnableMouse(true)
  local modeIcon = panel.auctionatorInfo:CreateTexture(nil, "ARTWORK")
  modeIcon:SetAllPoints(); modeIcon:SetTexture(W.warningIcon)
  panel.auctionatorInfo:SetScript("OnEnter", function(self)
    self.hovered = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    W.AddAuctionatorDisplayHelp(GameTooltip); GameTooltip:Show()
  end)
  panel.auctionatorInfo:SetScript("OnLeave", function(self) self.hovered = nil; GameTooltip:Hide() end)
  panel.auctionatorInfo:SetScript("OnHide", function(self)
    if self.hovered then self.hovered = nil; GameTooltip:Hide() end
  end)
  panel.auctionatorInfo:Hide()
  panel.writReset = label(panel, "", 15, -86)
  panel.writReset:SetPoint("TOPRIGHT", -265, -86)
  panel.writReset:SetHeight(18)
  panel.writReset:Hide()
  panel.repComparison = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  panel.repComparison:SetPoint("TOPLEFT", panel, "TOPLEFT", 15, -106)
  panel.repComparison:SetSize(1, 24); panel.repComparison:EnableMouse(true)
  panel.repComparison:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  panel.repComparison:SetBackdropColor(0.12, 0.10, 0.04, 0.8)
  panel.repComparison:SetBackdropBorderColor(0.4, 0.32, 0.14, 0.7)
  panel.repComparison.text = label(panel.repComparison, "", 0, 0, "GameFontHighlight")
  panel.repComparison.text:ClearAllPoints()
  panel.repComparison.text:SetPoint("LEFT", panel.repComparison, "LEFT", 10, 0)
  panel.repComparison.text:SetHeight(16); panel.repComparison.text:SetJustifyV("MIDDLE")
  panel.repComparison.text:SetTextColor(0.9, 0.93, 0.97)
  panel.repComparison.text:SetJustifyH("LEFT"); panel.repComparison.text:SetWordWrap(false)
  panel.repComparison:SetScript("OnEnter", function(self)
    self.hovered = true
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    W.AddReputationComparisonTooltip(GameTooltip, W.reputationComparison)
    GameTooltip:Show()
  end)
  panel.repComparison:SetScript("OnLeave", function(self) self.hovered = nil; GameTooltip:Hide() end)
  panel.repComparison:SetScript("OnHide", function(self)
    if self.hovered then self.hovered = nil; GameTooltip:Hide() end
  end)
  panel.repComparison:Hide()
  panel.fast = button(panel, "Fast Scan", W.Locale() == "enUS" and 100 or 140, W.Locale() == "enUS" and -124 or -164, -11, function() W.Scan("fast") end)
  panel.fast:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(W.Text(W.IsWritView() and "Fast Scan" or "Fast Scan — estimate"), 1, 0.82, 0.45)
    GameTooltip:AddLine(W.Text(W.IsWritView() and "Reads the lowest listed prices for Writs and their required goods."
      or "Reads lowest-price summaries across all auction categories."), 1, 1, 1, true)
    GameTooltip:AddLine(W.Text("Estimated prices are identified above the list. Scan time depends on auction house responses and result pages."), 0.7, 0.8, 0.9, true)
    GameTooltip:Show()
  end)
  panel.fast:SetScript("OnLeave", function() GameTooltip:Hide() end)
  panel.scan = button(panel, "Full Scan", W.Locale() == "enUS" and 110 or 150, -14, -11, function() W.Scan("full") end)
  panel.scan:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(W.Text("Full Scan — verified prices and quantities"), 1, 0.82, 0.45)
    GameTooltip:AddLine(W.Text("Checks this view's orders, then their required goods or filling options. Requests respect the server limits."), 1, 1, 1, true)
    GameTooltip:AddLine(W.Text("Stay in this tab while scanning. Click the button again to stop. The last successful snapshot is saved."), 0.7, 0.8, 0.9, true)
    GameTooltip:Show()
  end)
  panel.scan:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local heading = panel:CreateTexture(nil, "BACKGROUND")
  panel.heading = heading
  heading:SetPoint("TOPLEFT", 12, -108); heading:SetPoint("TOPRIGHT", -30, -108); heading:SetHeight(23)
  heading:SetColorTexture(0.12, 0.15, 0.20, 1)
  panel.orderHeader = label(panel, "Crate", 66, -113, "GameFontHighlightSmall")
  panel.orderHeader:SetTextColor(0.86, 0.90, 0.95)
  panel.headers = {}
  for i, text in ipairs({ "Materials", "Cost / Favor", "Total cost" }) do
    panel.headers[i] = label(panel, text, 0, -113, "GameFontHighlightSmall")
    panel.headers[i]:SetTextColor(0.86, 0.90, 0.95)
  end
  panel.headers[3]:SetTextColor(1, 0.82, 0.45)
  local efficiencyHelp = CreateFrame("Frame", nil, panel)
  efficiencyHelp:SetAllPoints(panel.headers[2]); efficiencyHelp:EnableMouse(true)
  efficiencyHelp:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(W.Text(W.IsWritView() and "Cost / Rep" or "Cost / Favor"), 1, 0.82, 0.45, true)
    GameTooltip:AddLine(W.Text("Sorted by the unrounded ratio; displayed amounts are rounded up to the next copper."), 0.7, 0.75, 0.82, true)
    GameTooltip:Show()
  end)
  efficiencyHelp:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local scroll = CreateFrame("ScrollFrame", "WaylaidCostScrollFrame", panel, "UIPanelScrollFrameTemplate")
  panel.scroll = scroll
  scroll:SetPoint("TOPLEFT", 12, -133); scroll:SetPoint("BOTTOMRIGHT", -31, 35)
  local content = CreateFrame("Frame", nil, scroll); content:SetSize(1, 1); scroll:SetScrollChild(content)
  panel.content = content
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 48)))
  end)
  panel.status = label(panel, "", 15, 0); panel.status:ClearAllPoints()
  panel.status:SetPoint("BOTTOMLEFT", 15, 15); panel.status:SetPoint("BOTTOMRIGHT", -15, 15)
  panel.status:SetJustifyH("LEFT")
  panel.note = label(panel, "", 15, 0)
  panel.note:ClearAllPoints(); panel.note:SetPoint("BOTTOMLEFT", 15, 34); panel.note:SetTextColor(0.55, 0.61, 0.7)
  panel.note:SetPoint("BOTTOMRIGHT", -15, 34)
  panel.scanInfo = CreateFrame("Frame", nil, panel)
  panel.scanInfo:SetPoint("BOTTOMLEFT", 15, 11); panel.scanInfo:SetPoint("BOTTOMRIGHT", -15, 11); panel.scanInfo:SetHeight(20)
  panel.scanInfo:EnableMouse(true)
  panel.scanInfo:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(W.Text("Scan details"), 1, 0.82, 0.45)
    if W.auctionatorSource then
      GameTooltip:AddLine(W.Text(W.AuctionatorSourceLabel(W.auctionatorSource, W.IsWritView())), 1, 0.82, 0.45, true)
    elseif W.scannedAt then
      GameTooltip:AddLine(W.Text(W.scanTimeUnknown and "Snapshot date unknown" or ("Last scan: " .. date("%Y-%m-%d %H:%M", W.scannedAt) .. " (local time)")), 0.8, 0.85, 0.9)
      local detail = W.scanMode == "fast" and (W.IsWritView() and "Snapshot prices: check the auctions before buying."
        or "Estimates; stock at the lowest price is not verified.") or "Recorded prices and quantities; auctions may have changed."
      GameTooltip:AddLine(W.Text(detail), 0.8, 0.85, 0.9, true)
    end
    if W.message then GameTooltip:AddLine(W.Text(W.message), 0.8, 0.85, 0.9, true) end
    GameTooltip:Show()
  end)
  panel.scanInfo:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buildScanProgress(panel)
  local replay = CreateFrame("Button", nil, panel)
  panel.guideReplay = replay
  replay:SetSize(145, 20); replay:SetPoint("BOTTOMRIGHT", -15, 11)
  replay:SetFrameLevel(panel.scanInfo:GetFrameLevel() + 2)
  local guideLabel = label(replay, "Tutorial · /wcrate guide", 0, -3)
  replay.text = guideLabel
  guideLabel:SetWidth(145); guideLabel:SetJustifyH("RIGHT"); guideLabel:SetTextColor(0.55, 0.74, 0.94)
  guideLabel:SetHeight(18); guideLabel:SetWordWrap(false)
  replay:SetScript("OnClick", function() GameTooltip:Hide(); W.StartAuctionGuide() end)
  replay:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(W.Text("Replay the Waylaid guide"), 1, 0.82, 0.45)
    GameTooltip:AddLine(W.Text("/wcrate guide explains scans, receipts, reputation comparisons and planning."), 0.8, 0.85, 0.9, true)
    GameTooltip:Show()
  end)
  replay:SetScript("OnLeave", function() GameTooltip:Hide() end)
  panel.status:SetPoint("BOTTOMRIGHT", -170, 15)
  panel.scanInfo:SetPoint("BOTTOMRIGHT", -170, 11)
  panel.empty = label(content, "", 10, -20); panel.empty:SetWidth(600)
  W.BuildAuctionGuide(panel)

  panel:SetScript("OnSizeChanged", function() if W.results then W.Draw() end end)
  panel:SetScript("OnShow", function()
    if not W.scanning and W.db.auctionatorPrices ~= false and W.AuctionatorAPI() then
      local message, scanError = W.message, W.scanError
      W.LoadSnapshot()
      W.message, W.scanError = message, scanError
    end
    W.Refresh()
    if W.MaybeOfferAuctionGuide then W.MaybeOfferAuctionGuide() end
  end)
  panel:SetScript("OnHide", function()
    panel.auctionGuide:Stop()
    if panel.writResetTimer then panel.writResetTimer:Cancel(); panel.writResetTimer = nil end
    panel.progress.editor:Hide()
    W.CancelScan("Scan cancelled: left the tab")
    W.scanProgress = nil; panel.scanProgress:Hide()
    W.ReleaseResults()
    GameTooltip:Hide()
  end)
  panel:Hide()
end

local function valueTooltip(item, total, estimated, bundleName)
  GameTooltip:AddLine(W.Text(" "))
  local hasCashback = item.cashback and item.cashback > 0
  local heading = "Total cost"
  if total and hasCashback then heading = "Net cost (cashback included)" end
  GameTooltip:AddDoubleLine(W.Text(heading), W.Price(total), 1, 0.82, 0.45, 1, 1, 1)
  if hasCashback and W.TooltipFieldVisible("tooltipRewards") then
    GameTooltip:AddDoubleLine(W.Text("Cashback"),
      W.Money(item.cashback), 0.35, 1, 0.3, 0.35, 1, 0.3)
    if total and item.cashbackReported then
      GameTooltip:AddLine(W.Text("The estimate updates when you turn in a crate."), 0.8, 0.85, 0.9, true)
    end
  end
  if W.TooltipFieldVisible("tooltipRewards") then
    GameTooltip:AddDoubleLine(W.Text(item.crate.kind == "writ" and "Base reputation" or "Merchant Favor"),W.Text(item.rewardValue and tostring(item.rewardValue) or "Unknown / not set"), 0.8, 0.85, 0.9, 1, 1, 1)
  end
  if item.crate.kind == "writ" and W.TooltipFieldVisible("tooltipRewards") and total and item.rewardValue then
    GameTooltip:AddDoubleLine(W.Text("Cost / " .. item.rewardLabel), W.Price(total / item.rewardValue), 0.8, 0.85, 0.9, 1, 1, 1)
    if W.ShowTooltipExplanations() then
      GameTooltip:AddLine(W.Text("Sorted by the unrounded ratio; displayed amounts are rounded up to the next copper."), 0.6, 0.65, 0.7, true)
    end
  end
  if item.crate.kind ~= "writ" then
    local comparisonEstimated = W.AddFavorCostTooltip(GameTooltip, item.crate, item.quality, total and item.favor and total / item.favor)
    W.AddRowReceiptTooltip(GameTooltip, item, total, estimated)
    return comparisonEstimated
  end
end

local function tooltipHint()
  W.UpdateTooltipShiftHint(GameTooltip, W.IsWritView() and "writ" or "crate")
end

function W.EfficiencyHeading()
  if W.IsWritView() then return W.Text("Cost / Rep") end
  local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(3402)
  if not info or not info.iconFileID then return W.Text("Cost / Favor") end
  local template = W.dictionary and W.dictionary["Cost / Favor"] or "Cost / {favor}"
  return W.SafeText((template:gsub("{favor}", function() return "|T" .. info.iconFileID .. ":14:14|t" end)))
end

function W.UpdateReputationComparison()
  local panel = W.panel
  if not panel or not panel:IsShown() or not panel.repComparison then return end
  local text = W.ReputationComparisonText(W.reputationComparison)
  local field = panel.repComparison.text
  local available = math.max(1, panel:GetWidth() - 50)
  field:SetWidth(10000); field:SetText(text or "")
  local width = math.min(available, field:GetStringWidth())
  field:SetWidth(width); panel.repComparison:SetWidth(width + 20)
  panel.repComparison:SetShown(text ~= nil)
  -- Keep a fixed-height, content-sized label on the left after price or
  -- reputation updates, without expanding the top of the panel.
  local offset = text and panel.repComparison:GetHeight() + 6 or 0
  local headerY = -113 - offset
  panel.heading:ClearAllPoints()
  panel.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -108 - offset)
  panel.heading:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -30, -108 - offset)
  panel.orderHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", 66, headerY)
  for i, x in ipairs(panel.comparisonColumnX or {}) do
    panel.headers[i]:SetPoint("TOPLEFT", panel, "TOPLEFT", 12 + x, headerY)
  end
  panel.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -133 - offset)
  return text ~= nil
end

local function updateWritReset(panel)
  local seconds = W.IsWritView() and W.WritResetSeconds()
  panel.writReset:SetShown(seconds and true or false)
  if not seconds then
    if panel.writResetTimer then panel.writResetTimer:Cancel(); panel.writResetTimer = nil end
    return
  end
  local countdown, realmClock, localClock = W.WritResetDisplay(seconds, "%H:%M")
  local text = color(W.Text("Daily reset in") .. " " .. countdown, GOLD)
  if realmClock then text = text .. " · " .. W.Text("Realm time") .. " " .. realmClock end
  if localClock then text = text .. " · " .. W.Text("Local time") .. " " .. localClock end
  panel.writReset:SetText(W.SafeText(text))
  if panel.writResetTimer or not C_Timer.NewTimer then return end
  local resetAt = GetTime() + seconds
  local delay = seconds > 60 and (seconds - 1) % 60 + 1 or seconds + 1
  panel.writResetTimer = C_Timer.NewTimer(delay, function()
    panel.writResetTimer = nil
    if GetTime() >= resetAt then W.Draw() else updateWritReset(panel) end
  end)
end

function W.Draw()
  local p = W.panel
  if not p or not p:IsShown() then return end
  local writs = W.IsWritView()
  updateWritReset(p)
  local offset = W.UpdateReputationComparison() and p.repComparison:GetHeight() + 6 or 0
  local headerY = -113 - offset
  local scanning = W.UpdateScanProgress()
  p.scroll:SetPoint("BOTTOMRIGHT", -31, (W.scanError or scanning) and 57 or 35)
  W.UpdateProgress()
  p.viewTabs.writs:SetShown(W.db.enableWrits)
  for kind, tab in pairs(p.viewTabs) do
    local selected = kind == (writs and "writs" or "waylaid")
    tab.selected = selected
    tab.selectedLine:SetShown(selected)
    tab.bg:SetColorTexture(selected and 0.14 or 0.065, selected and 0.18 or 0.09, selected and 0.24 or 0.12, 1)
    tab.label:SetTextColor(selected and 1 or 0.65, selected and 0.87 or 0.71, selected and 0.55 or 0.79)
  end
  p.cashback:SetChecked(W.db.cashback)
  p.zoneFilter:SetShown(writs)
  p.headers[1]:SetText(W.Text(writs and "Required goods" or "Materials"))
  p.headers[2]:SetText(W.EfficiencyHeading())
  p.orderHeader:SetText(W.Text(writs and "Writ" or "Crate"))
  p.scan:SetText(W.Text(W.L(W.scanning and W.runningMode == "full" and "Stop" or "Full Scan")))
  p.fast:SetText(W.Text(W.L(W.scanning and W.runningMode == "fast" and "Stop" or "Fast Scan")))
  local auctionatorOnly = W.db.auctionatorOnly and W.db.auctionatorPrices ~= false
  p.scan:SetShown(not writs and (not auctionatorOnly or (W.scanning and W.runningMode == "full")))
  p.fast:SetShown(not auctionatorOnly or (W.scanning and W.runningMode == "fast"))
  p.fast:SetPoint("TOPRIGHT", writs and -14 or -22 - p.scan:GetWidth(), -11)
  -- Keep replay discoverable beside the top controls, with a narrow-layout
  -- fallback instead of overlapping translated tabs, scans or the zone filter.
  local replay = p.guideReplay
  local tabEnd = 58 + p.viewTabs.waylaid:GetWidth() + 4
  if W.db.enableWrits then tabEnd = tabEnd + p.viewTabs.writs:GetWidth() + 4 end
  local fastLeft = p:GetWidth() - (writs and 14 or 22 + p.scan:GetWidth()) - p.fast:GetWidth()
  local room = (auctionatorOnly and not W.scanning and p:GetWidth() - 14 or fastLeft) - tabEnd - 12
  replay.text:SetWidth(1000); replay.text:SetText(W.Text("Tutorial · /wcrate guide"))
  local fullWidth = replay.text:GetStringWidth()
  replay.text:SetText(W.Text("Tutorial"))
  local shortWidth = replay.text:GetStringWidth()
  local x, y = tabEnd + 6, -13
  if room < shortWidth + 8 then
    x = 15 + 24 + p.cashbackLabel:GetStringWidth() + (writs and 20 + p.zoneFilter:GetWidth() or 8) + 8
    room = p:GetWidth() - 20 - p.progress:GetWidth() - x - 8
    y = -49
  end
  replay:ClearAllPoints()
  if room >= shortWidth + 8 then
    replay.placement = "top"; replay:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    replay:SetWidth(math.min(room, math.max(145, fullWidth + 8)))
    if room >= fullWidth + 8 then replay.text:SetText(W.Text("Tutorial · /wcrate guide")) end
  else
    replay.placement = "footer"; replay:SetPoint("BOTTOMRIGHT", -15, 11); replay:SetWidth(145)
  end
  replay.text:SetWidth(replay:GetWidth()); replay.text:SetJustifyH("LEFT")
  p.status:SetPoint("BOTTOMRIGHT", replay.placement == "top" and -15 or -170, 15)
  p.scanInfo:SetPoint("BOTTOMRIGHT", replay.placement == "top" and -15 or -170, 11)
  if W.scanning and W.runningMode ~= "full" then p.scan:Disable() else p.scan:Enable() end
  if W.scanning and W.runningMode ~= "fast" then p.fast:Disable() else p.fast:Enable() end
  local width = math.max(1, p.scroll:GetWidth())
  p.content:SetWidth(width)
  local nameWidth = math.floor(width * 0.40)
  local costWidth = math.floor(width * 0.33)
  local priceWidth = 88
  local totalWidth = math.floor(width * 0.15)
  local ratioWidth = width - nameWidth - costWidth - totalWidth
  local columnX = {nameWidth, nameWidth + costWidth, width - totalWidth}
  p.comparisonColumnX = columnX
  local columnWidth = {costWidth, ratioWidth, totalWidth}
  for i, h in ipairs(p.headers) do
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 12 + columnX[i], headerY)
    h:SetWidth(columnWidth[i] - 9); h:SetJustifyH(i == 1 and "LEFT" or "RIGHT")
  end
  local results = W.results or {}
  local netCosts = false
  if W.db.cashback then
    for _, item in ipairs(results) do
      if item.total and item.cashback and item.cashback > 0 then netCosts = true; break end
    end
  end
  p.headers[3]:SetText(W.Text(netCosts and "Net cost" or "Total cost"))
  local used, y, priced, unavailable = 0, 0, 0, false
  local function acquire(height, isOption)
    local top, bottom = -4, -21
    used = used + 1
    local row = p.rows[used]
    if not row then
      row = CreateFrame("Button", nil, p.content); row:EnableMouse(true)
      row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
      row.accent = row:CreateTexture(nil, "ARTWORK")
      row.accent:SetPoint("TOPLEFT", 0, -3); row.accent:SetPoint("BOTTOMLEFT", 0, 3); row.accent:SetWidth(2)
      row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(26, 26); row.icon:SetPoint("TOPLEFT", 29, -10)
      row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      row.completed = label(row, "Turned in today", 0, 0)
      row.completed:SetTextColor(1, 0.57, 0.33)
      row.completed:SetJustifyH("RIGHT")
      row.expand = CreateFrame("Button", nil, row)
      row.expand:SetSize(22, 24)
      row.expand:SetNormalFontObject(GameFontHighlight)
      row.expand:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
      row.quest = button(row, "Quest", 52, -8, -27, nil)
      row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
      row:EnableMouseWheel(true)
      row:SetScript("OnMouseWheel", function(_, delta)
        local scroll = p.scroll
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - delta * 48)))
      end)
      row.name = label(row, "", 53, -8)
      row.search = CreateFrame("Button", nil, row)
      row.search:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
      row.search:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row.goodsSearch = CreateFrame("Button", nil, row)
      row.goodsSearch:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
      row.goodsSearch:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row.sub = label(row, "", 53, -29)
      row.cols = {}
      for i = 1, 3 do row.cols[i] = label(row, "", 0, -10, i == 3 and "GameFontHighlight" or "GameFontHighlightSmall") end
      row.goodsLabel = label(row, "", 0, -29)
      row.goodsCost = label(row, "", 0, -29)
      row.extraCost = label(row, "", 0, -29)
      row.reputation = label(row, "", 0, -21)
      row.reputation:SetTextColor(0.65, 0.71, 0.79)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
      p.rows[used] = row
    end
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y); row:SetSize(width, height)
    local nameX = isOption and 51 or 54
    local nameRight = isOption and nameWidth or nameWidth - priceWidth
    row.name:ClearAllPoints(); row.name:SetPoint("TOPLEFT", nameX, top)
    row.name:SetWidth(math.max(1, nameRight - nameX - 8))
    row.name:SetHeight(16)
    row.name:SetWordWrap(false)
    row.search:ClearAllPoints(); row.search:SetPoint("TOPLEFT", nameX, -1)
    row.search:SetSize(row.name:GetWidth(), 19)
    row.search:SetScript("OnClick", nil); row.search:SetScript("OnEnter", nil)
    row.search:Show()
    row.goodsSearch:SetScript("OnClick", nil); row.goodsSearch:SetScript("OnEnter", nil)
    row.goodsSearch:Hide()
    row.sub:ClearAllPoints(); row.sub:SetPoint("TOPLEFT", nameX, bottom)
    row.sub:SetWidth(math.max(1, nameWidth - nameX - 8)); row.sub:SetHeight(16)
    row.sub:SetWordWrap(false)
    row.icon:SetShown(not isOption); row.expand:SetShown(not isOption)
    row.icon:ClearAllPoints()
    local iconSize = isOption and 16 or 22
    row.icon:SetSize(iconSize, iconSize)
    row.icon:SetPoint("TOPLEFT", isOption and 31 or 25, isOption and -4 or -8)
    row.icon:SetTexture(nil)
    row.expand:SetPoint("TOPLEFT", 2, -7)
    row.completed:ClearAllPoints(); row.completed:SetPoint("TOPLEFT", columnX[3], bottom)
    row.completed:SetWidth(columnWidth[3] - 9); row.completed:SetHeight(16)
    row.completed:SetWordWrap(false)
    row.completed:Hide()
    row.expand:SetScript("OnClick", nil)
    row.accent:SetWidth(2); row.accent:SetColorTexture(0, 0, 0, 0)
    row.quest:Hide(); row.quest:SetScript("OnClick", nil)
    for i, field in ipairs(row.cols) do
      local left, span = columnX[i], columnWidth[i]
      if i == 1 and not isOption then left, span = nameRight, priceWidth end
      field:ClearAllPoints(); field:SetPoint("TOPLEFT", left, top)
      field:SetWidth(span - 9); field:SetJustifyH("RIGHT"); field:SetText(W.Text(""))
    end
    local goodsPriceInset = costWidth - priceWidth
    row.goodsLabel:ClearAllPoints(); row.goodsLabel:SetPoint("TOPLEFT", nameWidth, top)
    row.goodsLabel:SetWidth(math.max(1, goodsPriceInset - 4)); row.goodsLabel:SetHeight(16)
    row.goodsLabel:SetWordWrap(false); row.goodsLabel:SetJustifyV("TOP"); row.goodsLabel:SetJustifyH("LEFT")
    row.goodsLabel:SetText(""); row.goodsLabel:SetTextColor(0.77, 0.82, 0.88)
    row.goodsSearch:ClearAllPoints(); row.goodsSearch:SetPoint("TOPLEFT", nameWidth, -1)
    row.goodsSearch:SetSize(row.goodsLabel:GetWidth(), 19)
    row.goodsCost:ClearAllPoints(); row.goodsCost:SetPoint("TOPLEFT", nameWidth + goodsPriceInset, top)
    row.goodsCost:SetWidth(priceWidth - 9); row.goodsCost:SetJustifyH("RIGHT"); row.goodsCost:SetText("")
    row.reputation:ClearAllPoints(); row.reputation:SetPoint("TOPLEFT", columnX[2], bottom)
    row.reputation:SetWidth(columnWidth[2] - 9); row.reputation:SetJustifyH("RIGHT"); row.reputation:SetText("")
    -- The second line under Cost / Favor is free on crate rows.
    local extraLeft = writs and columnX[3] or columnX[2]
    row.extraCost:ClearAllPoints(); row.extraCost:SetPoint("TOPLEFT", extraLeft, bottom)
    row.extraCost:SetWidth(width - extraLeft - 9); row.extraCost:SetJustifyH("RIGHT")
    row.extraCost:SetWordWrap(writs)
    row.extraCost:SetText(""); row.extraCost:SetTextColor(1, 0.82, 0.45)
    row:SetScript("OnClick", nil); row:SetScript("OnEnter", nil); row:Show()
    y = y + height + 3
    return row
  end
  local highlighted, pricedCompleted, hasEstimatedPrices = false, false, false
  for index, item in ipairs(results) do
    local expanded = p.expanded[item.key]
    if expanded == nil then expanded = W.db.details end
    local estimatedPrices = W.HasEstimatedPrices(item)
    hasEstimatedPrices = hasEstimatedPrices or W.HasEstimatedPrices(item, expanded)
    if item.ratio then priced = priced + 1 end
    if W.scannedAt and not item.crateQuote.cost and not unavailable then
      unavailable = true
      local divider = acquire(27, true)
      divider.bg:SetColorTexture(0.04, 0.05, 0.065, 1)
      divider.name:SetWidth(width - 40)
      divider.search:Hide()
      divider.name:SetText(W.Text(color(W.scanMode == "fast" and "ORDERS WITHOUT AN ESTIMATE" or "ORDERS UNAVAILABLE TO BUY", MUTED))); divider.sub:SetText(W.Text(""))
    end
    local r = acquire(40)
    local function searchOrder()
      if item.best and W.SearchAuctionator({{name=item.crate.name, quantity=1, quality=item.quality},
        {name=item.best.name, quantity=item.best.quantity}}) then return end
      W.SearchInBuy(item.crate.name)
    end
    local code, qualityText = rarity(item.quality)
    local done = writs and W.WritIsDoneToday(item.crate)
    if done and item.ratio then pricedCompleted = true end
    local recommended = not highlighted and item.ratio and not done
    if recommended then highlighted = true end
    local alternate = index % 2 == 0 and 0.015 or 0
    r.bg:SetColorTexture(recommended and 0.085 or 0.055 + alternate, recommended and 0.16 or 0.075 + alternate,
      recommended and 0.10 or 0.095 + alternate, 1)
    if done then
      local red, green, blue, opacity = 1, 0.49, 0.27, 0.05
      r.bg:SetColorTexture((0.055 + alternate) * (1 - opacity) + red * opacity,
        (0.075 + alternate) * (1 - opacity) + green * opacity,
        (0.095 + alternate) * (1 - opacity) + blue * opacity, 1)
      r.accent:SetColorTexture(red, green, blue, 1)
      r.accent:SetWidth(3)
    elseif recommended then
      r.accent:SetColorTexture(0.35, 0.8, 0.3, 1)
    end
    r.icon:SetTexture((W.books[item.crate.name] and W.books[item.crate.name][1] and W.books[item.crate.name][1].icon) or (writs and "Interface\\Icons\\INV_Misc_Note_01" or W.icon))
    r.completed:SetShown(done)
    r.expand:SetText(W.Text(color(expanded and "-" or "+", MUTED)))
    local purchased = item.crateQuote.purchased or 1
    local orderName = W.OrderName(item.crate)
    if purchased > 1 then orderName = string.format("%d × %s", purchased, orderName) end
    r.name:SetText(W.Text(color(orderName, code)))
    if writs then
      local required = item.crate.bundles[1]
      local goodsName = W.ItemLabel(required[2])
      r.goodsLabel:SetText(W.Text(required[1] == 1 and goodsName or string.format("%d × %s", required[1], goodsName)))
    elseif item.best then
      r.goodsLabel:SetText(W.SafeText(string.format("%d × %s", item.best.quantity, W.ItemLabel(item.best.name))))
    end
    local orderEstimate = W.IsPriceEstimate(item.crateQuote, writs)
    local goods = item.best and item.best.quote
    r.cols[1]:SetText(W.Price(item.crateQuote.cost))
    r.goodsCost:SetText(W.Price(goods and goods.cost))
    r.cols[2]:SetText(color(W.Price(item.ratio), recommended and GREEN or (item.ratio and GOLD or MUTED)))
    r.cols[3]:SetText(color(W.Price(item.total), item.total and GOLD or MUTED))
    if item.receiptConversion then
      local conversion = item.receiptConversion
      r.reputation:SetText(W.Text("%s / rep", W.Price(conversion.ratio)))
      r.extraCost:ClearAllPoints(); r.extraCost:SetPoint("TOPLEFT", columnX[3], -21)
      r.extraCost:SetWidth(columnWidth[3] - 9)
    end
    if item.cashback and item.cashback > 0 then
      local amount = W.Price(item.cashback)
      r.extraCost:SetText(W.Text("Cashback") .. " " .. W.SafeText(amount))
      r.extraCost:SetTextColor(0.35, 1, 0.3)
    elseif netCosts and item.total and item.cashback == nil then
      r.extraCost:SetText(W.Text("Before cashback"))
      r.extraCost:SetTextColor(0.65, 0.71, 0.79)
    end
    if done then
      r.extraCost:ClearAllPoints(); r.extraCost:SetPoint("TOPRIGHT", r.completed, "TOPRIGHT", columnX[2] - width, 0)
      r.extraCost:SetWidth(costWidth - 9)
    end
    if writs then
      r.sub:SetText(W.Text(color(W.WritDestination(item.crate, true), MUTED)))
      if item.reputation then r.reputation:SetText(W.Text("+" .. item.reputation .. " rep")) end
      if not done and W.WritIsActive(item.crate) then
        r.quest:ClearAllPoints(); r.quest:SetPoint("TOPLEFT", nameWidth, -19); r.quest:SetHeight(19)
        r.quest:Show(); r.quest:SetScript("OnClick", function() W.OpenWritQuest(item.crate) end)
      end
    else
      local description = item.rewardValue and ("+" .. item.rewardValue .. " " .. item.rewardLabel) or "Reward unknown"
      if not W.scannedAt then description = description .. " · Run a scan to get prices"
      elseif not item.crateQuote.cost then description = description .. " · " .. W.CrateStatus(item.crateQuote)
      elseif not item.total then description = description .. (W.auctionatorSource and " · No Auctionator price saved" or W.scanMode == "fast" and " · Incomplete estimate" or " · Missing materials")
      end
      r.sub:SetText(W.Text(color(description, (not W.scannedAt or item.total) and MUTED or "|cffffac79")))
    end
    local function toggleDetails()
      GameTooltip:Hide(); p.expanded[item.key] = not expanded; W.Draw()
    end
    r.expand:SetScript("OnClick", toggleDetails)
    r:SetScript("OnClick", toggleDetails)
    r.search:SetScript("OnClick", searchOrder)
    local requiredName = writs and item.crate.bundles[1][2] or item.best and item.best.name
    if requiredName then
      r.goodsSearch:SetScript("OnEnter", function(self) searchTooltip(self, requiredName) end)
      r.goodsSearch:SetScript("OnClick", function() W.SearchInBuy(requiredName) end)
      r.goodsSearch:Show()
    end
    local function showOrder(self)
      if W.ShowTooltipExplanations() then
        planTooltip(self, W.ItemLabel(item.crate.name) .. " · " .. qualityText, item.crateQuote)
      else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(W.Text(W.ItemLabel(item.crate.name) .. " · " .. qualityText), 1, 0.82, 0.45)
        if not item.crateQuote.databaseEstimate and W.TooltipFieldVisible("tooltipStock")
          and (not item.crateQuote.cost or orderEstimate) then
          GameTooltip:AddLine(W.Text(W.Reason(item.crateQuote, writs)), 1, 0.68, 0.47, true)
        end
        if W.TooltipFieldVisible("tooltipStock") and item.crateQuote.extra and item.crateQuote.extra > 0 then
          GameTooltip:AddLine(W.Text("  Whole stacks: " .. item.crateQuote.purchased .. " purchased, " .. item.crateQuote.extra .. " extra."), 1, 0.68, 0.47, true)
        end
        if W.TooltipFieldVisible("tooltipStock") and item.crateQuote.mayIncludeOwn then GameTooltip:AddLine(W.Text("Summary stock includes your auctions; purchasable prices are not verified."), 1, 0.68, 0.47, true) end
      end
      GameTooltip:AddDoubleLine(W.Text(writs and "Writ" or "Crate"), W.Price(item.crateQuote.cost), 0.8, 0.85, 0.9, 1, 1, 1)
      for _, bundle in ipairs(item.bundles) do
        local text = bundle.quantity .. "× " .. W.ItemLabel(bundle.name)
        if bundle == item.best then text = color(text, GREEN) end
        GameTooltip:AddDoubleLine(W.Text(text), W.Price(bundle.quote.cost), 0.8, 0.85, 0.9, 1, 1, 1)
        W.AddOwnedItemTooltip(GameTooltip, W.itemIDs[bundle.name], bundle.quantity)
      end
      W.AddBankInventoryNote(GameTooltip)
      local comparisonEstimated = valueTooltip(item, item.total)
      if writs then W.AddWritCompletion(GameTooltip, item.crate) end
      if writs then
        if W.ShowTooltipExplanations() then W.AddWritDetails(GameTooltip, item.crate, true, true, item.cashback)
        elseif W.TooltipFieldVisible("tooltipDelivery") then GameTooltip:AddLine(W.Text(W.WritDestination(item.crate, true)), 0.8, 0.85, 0.9, true) end
      end
      if recommended and W.ShowTooltipExplanations() then GameTooltip:AddLine(W.Text(writs and "Best cost per reputation among Writs you can still turn in today."
        or "Best Favor efficiency among the displayed crates."), 0.35, 1, 0.3) end
      if not item.total and W.TooltipFieldVisible("tooltipStock") then
        for _, bundle in ipairs(item.bundles) do
          if not bundle.quote.cost then GameTooltip:AddLine(W.Text(bundle.quantity .. "× " .. W.ItemLabel(bundle.name) .. " : " .. W.Reason(bundle.quote, writs)), 1, 0.68, 0.47, true) end
        end
      end
      if W.ShowTooltipExplanations() then GameTooltip:AddLine(W.Text(expanded and "Click this row to collapse required goods." or "Click this row to expand required goods."), 0.65, 0.7, 0.78, true) end
      local ages = {}
      W.CollectTooltipPriceAge(ages, item.crateQuote)
      for _, bundle in ipairs(item.bundles) do W.CollectTooltipPriceAge(ages, bundle.quote) end
      W.AddTooltipPriceSource(GameTooltip, {scannedAt=W.scannedAt, mode=W.scanMode,
        timeUnknown=W.scanTimeUnknown, incomplete=W.incomplete, auctionatorSource=W.auctionatorSource},
        estimatedPrices or comparisonEstimated, ages)
      tooltipHint()
      GameTooltip:Show()
    end
    r:SetScript("OnEnter", showOrder)
    r.search:SetScript("OnEnter", function(self) searchTooltip(self, item.crate.name, item.best, writs and item.crate) end)
    if expanded then
      for _, bundle in ipairs(item.bundles) do
        local option = acquire(38, true)
        local bestOption = bundle == item.best
        option.bg:SetColorTexture(0.041, 0.053, 0.073, 1)
        if bestOption and not writs then option.accent:SetColorTexture(0.35, 0.8, 0.3, 1) end
        local optionName = bundle.quantity .. "× " .. W.ItemLabel(bundle.name)
        -- Reuse the row texture and scan metadata; no AH requests or update loop.
        local book = W.books[bundle.name]
        local icon = book and book[1] and book[1].icon
        local id = W.itemIDs[bundle.name]
        if not icon and id and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
        option.icon:SetTexture(icon or "Interface/Icons/INV_Misc_QuestionMark")
        option.icon:Show()
        option.name:SetText(W.Text(bestOption and not writs and color(optionName, GREEN) or optionName))
        local q = bundle.quote
        local bundleEstimate = W.IsPriceEstimate(q, writs)
        local estimated = item.cashbackReported or orderEstimate or bundleEstimate
        if not writs then option.goodsCost:SetText(W.Price(q.cost)) end
        local total = W.OrderTotal(item.crateQuote.cost, q.cost, item.cashback)
        if not writs then
          option.cols[2]:SetText(W.Price(total and item.rewardValue and total / item.rewardValue))
          option.cols[3]:SetText(W.Price(total))
        end
        local extraCost = not writs and q.cost and item.best and item.best.quote.cost
          and q.cost - item.best.quote.cost
        if extraCost and extraCost > 0 then
          option.extraCost:SetText(W.SafeText("+ " .. W.Price(extraCost)))
        elseif bestOption and not writs then
          option.extraCost:SetText(W.Text("Best option"))
          option.extraCost:SetTextColor(0.35, 1, 0.3)
        end
        local detail = W.Reason(q, writs)
        if q.cost then
          detail = q.databaseEstimate and "Auctionator"
            or string.format(q.estimated and "%d listed · %d needed" or "%d available · %d needed", q.available, q.required)
          local purchasedUnits = q.purchased or q.required
          if not writs or purchasedUnits > 1 then
            option.goodsLabel:SetJustifyH("RIGHT")
            option.goodsLabel:ClearAllPoints(); option.goodsLabel:SetPoint("TOPLEFT", nameWidth, writs and -4 or -21)
            option.goodsLabel:SetWidth(costWidth - 9)
            option.goodsLabel:SetText(W.Text(W.Price(q.cost / purchasedUnits) .. " / unit"))
          end
        end
        option.sub:SetText(W.Text(color(detail, (bundle.quote.cost or bundle.quote.reason == "skipped") and MUTED or "|cffffac79")))
        local function showGoods(self)
          planTooltip(self, bundle.quantity .. "× " .. W.ItemLabel(bundle.name), bundle.quote)
          W.AddOwnedItemTooltip(GameTooltip, W.itemIDs[bundle.name], bundle.quantity)
          W.AddBankInventoryNote(GameTooltip)
          local comparisonEstimated
          if not writs or W.ShowTooltipExplanations() then comparisonEstimated = valueTooltip(item, total, estimated, bundle.name) end
          if extraCost and extraCost > 0 then
            GameTooltip:AddDoubleLine(W.Text("Extra cost vs. best option"), W.SafeText("+ " .. W.Price(extraCost)), 1, 0.82, 0.45, 1, 0.82, 0.45)
          end
          if W.ShowTooltipExplanations() then GameTooltip:AddLine(W.Text("Click this row to collapse required goods."), 0.65, 0.7, 0.78) end
          local estimatedPrices = (q.cost and bundleEstimate)
            or ((not writs or W.ShowTooltipExplanations()) and total and estimated)
            or (not writs and total and W.TooltipFieldVisible("tooltipReceiptCost")
              and item.receiptConversion and item.receiptConversion.estimated)
          local ages = {}
          W.CollectTooltipPriceAge(ages, q)
          W.AddTooltipPriceSource(GameTooltip, {scannedAt=W.scannedAt, mode=W.scanMode,
            timeUnknown=W.scanTimeUnknown, incomplete=W.incomplete, auctionatorSource=W.auctionatorSource},
            estimatedPrices or comparisonEstimated, ages)
          tooltipHint()
          GameTooltip:Show()
        end
        option:SetScript("OnEnter", showGoods)
        option:SetScript("OnClick", toggleDetails)
        option.search:SetScript("OnEnter", function(self) searchTooltip(self, bundle.name) end)
        option.search:SetScript("OnClick", function() W.SearchInBuy(bundle.name) end)
      end
    end
  end
  for i = used + 1, #p.rows do releaseRow(p.rows[i]) end
  local showEstimates = hasEstimatedPrices and not W.QuietAuctionatorEstimates()
  p.estimatedPrices:SetShown(showEstimates)
  p.estimateInfo:SetShown(showEstimates)
  p.auctionatorInfo:SetShown(auctionatorOnly)
  p.estimatedPrices:SetPoint("TOPRIGHT", auctionatorOnly and -40 or -15, -85)
  local empty = ""
  if #results == 0 then
    if not W.scannedAt then empty = auctionatorOnly and "Scan with Auctionator to load prices." or "Run a scan to compare orders in this tab."
    elseif writs and W.writZone then empty = "No matching Writs. Try All zones or check General settings."
    else empty = "No matching orders. Check General settings." end
  end
  p.empty:SetText(W.Text(empty))
  p.content:SetHeight(math.max(y, p.scroll:GetHeight(), 70))
  p.scroll:UpdateScrollChildRect()
  p.scroll:SetVerticalScroll(math.min(p.scroll:GetVerticalScroll(), math.max(0, p.content:GetHeight() - p.scroll:GetHeight())))
  if highlighted then
    p.summary:SetText("")
  elseif pricedCompleted then
    p.summary:SetText(W.Text("No priced Writs left to turn in today."))
  elseif W.scannedAt then
    p.summary:SetText(W.Text("No cost / reward comparison available. Check prices and rewards."))
  else
    p.summary:SetText(W.Text(auctionatorOnly and "Scan with Auctionator to load prices."
      or writs and "Use Fast Scan for Writ prices." or "Choose Fast Scan for estimates or Full Scan for detailed prices."))
  end
  p.summary:SetShown(not p.writReset:IsShown())
  p.note:SetText(W.Text(W.scanError and ((W.scannedAt and "Previous snapshot kept" or "No new snapshot saved") .. " · Hover the scan status for the error or cancellation details.")
    or ""))
  p.note:SetTextColor(W.scanError and 1 or 0.55, W.scanError and 0.68 or 0.61, W.scanError and 0.47 or 0.7)
  p.note:SetShown(not scanning)
  if W.scanning then
    p.status:SetText(W.Text(W.message or "Scanning…")); p.status:SetTextColor(1, 0.82, 0.45)
  elseif W.auctionatorSource then
    p.status:SetText(W.Text(W.AuctionatorSourceLabel(W.auctionatorSource, writs))); p.status:SetTextColor(1, 0.82, 0.45)
  elseif W.scannedAt then
    local age = math.max(0, math.floor((time() - W.scannedAt) / 60))
    local elapsed = age < 1 and "Just now" or (age < 60 and (age .. " min ago") or (math.floor(age / 60) .. " h " .. age % 60 .. " min ago"))
    local stamp = W.scanTimeUnknown and "Snapshot date unknown" or elapsed
    local scanLabel = W.scanMode == "fast" and (writs and "Fast scan" or "Fast scan · Estimates") or "Full scan"
    p.status:SetText(W.Text(scanLabel .. " · " .. stamp .. " · " .. priced .. " ranked" .. (W.incomplete and " · INCOMPLETE" or "")))
    p.status:SetTextColor(age >= 15 and 1 or 0.7, age >= 15 and 0.65 or 0.78, age >= 15 and 0.35 or 0.86)
  else p.status:SetText(W.Text("No saved scan for this tab")); p.status:SetTextColor(0.7, 0.78, 0.86) end
end

