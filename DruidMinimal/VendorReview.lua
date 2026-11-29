local _, ns = ...
local active, manual, queued, window, status, scroll, content, larger = false, false, false
local rows, pending = {}, {}
local dismissed = false

local function merchantOpen()
    return MerchantFrame and MerchantFrame:IsShown()
end

local function money(value)
    return value and value > 0 and GetMoneyString(math.floor(value + 0.5)) or "Unknown"
end

local function itemLocation(bag, slot)
    return ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag, slot)
end

local function guid(location)
    return location and C_Item.GetItemGUID and C_Item.GetItemGUID(location)
end

function ns.VendorCandidate(bag, slot, fresh)
    if InCombatLockdown() then return nil end
    local api = DruidMinimalInventoryAPI
    if not api or not api.ProfessionCacheReady() then return nil end
    local item = C_Container.GetContainerItemInfo(bag, slot)
    if not item or not item.itemID or not item.stackCount or item.isLocked or item.isRefundable or item.hasNoValue then return nil end
    local location = itemLocation(bag, slot)
    local verdict = api.Classify(item.itemID, item.hyperlink, location, fresh)
    if verdict.kind ~= "review" then return nil end
    local prices = api.Prices(item.hyperlink)
    if not prices.vendor or prices.vendor <= 0 then return nil end
    local name = C_Item.GetItemInfo(item.hyperlink or item.itemID)
    if not name then return nil end
    local reason
    if verdict.priceReason == "noprice" then reason = "No auction quote - review before selling"
    elseif verdict.priceReason == "stale" then reason = "Old auction quote - review before selling"
    elseif verdict.priceReason == "deposit" then reason = "Small AH return after fees / deposit risk"
    else reason = "Low auction premium over vendor value" end
    return {
        bag = bag, slot = slot, itemID = item.itemID, link = item.hyperlink, guid = guid(location),
        name = name, icon = item.iconFileID, count = item.stackCount, quality = item.quality,
        vendor = prices.vendor * item.stackCount,
        auction = prices.ah and prices.ah * item.stackCount, reason = reason,
        stale = verdict.priceReason == "stale", noPrice = verdict.priceReason == "noprice",
    }
end

function ns.CollectVendorCandidates(includeLarge)
    local items, hidden = {}, 0
    if InCombatLockdown() then return items, hidden end
    if DruidMinimalInventoryAPI and DruidMinimalInventoryAPI.Invalidate then DruidMinimalInventoryAPI.Invalidate() end
    local lastBag = math.max(NUM_BAG_SLOTS or 4, (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 0)
    for bag = 0, lastBag do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = ns.VendorCandidate(bag, slot)
            if item then
                if includeLarge or item.count <= 5 then items[#items + 1] = item else hidden = hidden + 1 end
            end
        end
    end
    table.sort(items, function(a, b)
        if a.count ~= b.count then return a.count < b.count end
        if a.vendor ~= b.vendor then return a.vendor < b.vendor end
        return a.name < b.name
    end)
    return items, hidden
end

local function text(parent, size, point, x, y, value)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(ns.fontPath, size, "OUTLINE")
    fs:SetPoint(point, x, y)
    fs:SetText(value or "")
    return fs
end

local function createWindow()
    if window then return end
    window = CreateFrame("Frame", "DruidMinimalVendorReview", UIParent, "BackdropTemplate")
    window:SetSize(690, 414)
    local savedPoint = DruidMinimalDB.vendorReviewPoint
    if savedPoint then window:SetPoint(savedPoint[1], UIParent, savedPoint[2], savedPoint[3], savedPoint[4])
    else window:SetPoint("CENTER") end
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        DruidMinimalDB.vendorReviewPoint = { point, relativePoint, x, y }
    end)
    window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    window:SetBackdropColor(0.06, 0.07, 0.08, 0.97)
    window:SetBackdropBorderColor(0.25, 0.3, 0.32, 1)
    text(window, 16, "TOPLEFT", 16, -14, "Review for vendor")
    status = text(window, 13, "TOPLEFT", 16, -41)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function() manual = false; window:Hide() end)
    larger = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    larger:SetPoint("TOPLEFT", 12, -62)
    larger:SetSize(26, 26)
    larger.label = text(larger, 13, "LEFT", 30, 0, "Show stacks larger than 5")
    larger:SetScript("OnClick", function(self)
        DruidMinimalDB.vendorReviewShowLarge = self:GetChecked() and true or false
        ns.RefreshVendorReview()
    end)
    text(window, 12, "TOPLEFT", 17, -96, "ITEM / WHY IT IS HERE")
    text(window, 12, "TOPLEFT", 337, -96, "QTY")
    text(window, 12, "TOPLEFT", 383, -96, "VENDOR")
    text(window, 12, "TOPLEFT", 478, -96, "CACHED AH")
    scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -116)
    scroll:SetPoint("BOTTOMRIGHT", -30, 16)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(642, 1)
    scroll:SetScrollChild(content)
    UISpecialFrames[#UISpecialFrames + 1] = "DruidMinimalVendorReview"
    window:Hide()
    window:SetScript("OnHide", function() manual, dismissed = false, true end)
end

function ns.SellReviewedStack(item)
    if InCombatLockdown() or not merchantOpen() then return false, "Open a vendor to sell this stack." end
    local key = item.bag .. ":" .. item.slot
    if pending[key] then return false, "Waiting for the previous sale." end
    local current = ns.VendorCandidate(item.bag, item.slot, true)
    if not current or current.itemID ~= item.itemID or current.link ~= item.link or current.count ~= item.count
        or (item.guid and current.guid ~= item.guid) then
        return false, "Item or protection changed. Review the updated list."
    end
    pending[key] = current
    C_Container.UseContainerItem(item.bag, item.slot)
    return true
end

local function row(index)
    if rows[index] then return rows[index] end
    local r = CreateFrame("Frame", nil, content)
    r:SetSize(642, 48)
    r:SetPoint("TOPLEFT", 0, -(index - 1) * 48)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(28, 28)
    r.icon:SetPoint("TOPLEFT", 3, -6)
    r.name = text(r, 14, "TOPLEFT", 39, -3)
    r.name:SetWidth(274)
    r.name:SetJustifyH("LEFT")
    r.why = text(r, 12, "TOPLEFT", 39, -24)
    r.why:SetTextColor(0.85, 0.76, 0.45)
    r.count = text(r, 14, "TOPLEFT", 327, -7)
    r.vendor = text(r, 13, "TOPLEFT", 371, -7)
    r.auction = text(r, 13, "TOPLEFT", 466, -7)
    r.sell = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.sell:SetPoint("TOPRIGHT", 0, -3)
    r.sell:SetSize(74, 26)
    r.sell:SetText("Sell stack")
    if r.sell.Text then r.sell.Text:SetFont(ns.fontPath, 12, "OUTLINE") end
    r.sell:SetScript("OnClick", function()
        local ok, message = ns.SellReviewedStack(r.item)
        if not ok then status:SetText(message) end
        if ok then r.sell:Disable() end
    end)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function()
        if not InCombatLockdown() then GameTooltip:SetOwner(r, "ANCHOR_LEFT"); GameTooltip:SetBagItem(r.item.bag, r.item.slot); GameTooltip:Show() end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[index] = r
    return r
end

function ns.RefreshVendorReview()
    if not active or InCombatLockdown() then if window then window:Hide() end; return end
    if not manual and (not merchantOpen() or dismissed) then if window then window:Hide() end; return end
    createWindow()
    local showLarge = DruidMinimalDB.vendorReviewShowLarge == true
    larger:SetChecked(showLarge)
    local items, hidden = ns.CollectVendorCandidates(showLarge)
    if #items == 0 and hidden == 0 and not manual then window:Hide(); return end
    local summary = #items .. " suggestions"
    if hidden > 0 then summary = summary .. " | " .. hidden .. " larger stacks hidden" end
    if not merchantOpen() then summary = summary .. " | Open a vendor to sell" end
    local api = DruidMinimalInventoryAPI
    if api and not api.ProfessionCacheReady() then summary = "Open each crafting profession once to protect its materials." end
    status:SetText(summary)
    for i, item in ipairs(items) do
        local r = row(i)
        r.item = item
        r.icon:SetTexture(item.icon)
        r.name:SetText(item.name)
        r.why:SetText(item.reason)
        r.count:SetText(item.count)
        r.vendor:SetText(money(item.vendor))
        r.auction:SetText(item.auction and (money(item.auction) .. (item.stale and " *" or "")) or "Unknown")
        local key = item.bag .. ":" .. item.slot
        local p = pending[key]
        if p and (p.itemID ~= item.itemID or p.count ~= item.count or p.guid ~= item.guid) then pending[key] = nil end
        r.sell:SetEnabled(merchantOpen() and not pending[key])
        r:Show()
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #items * 48))
    window:Show()
end

function ns.OpenVendorReview()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(DruidMinimalInventoryAPI, "Restart WoW to load the vendor-review integration.")
    active, manual, dismissed = true, true, false
    ns.RefreshVendorReview()
end

function ns.StartVendorReview()
    active, dismissed = true, false
    if merchantOpen() then ns.RefreshVendorReview() end
end
function ns.StopVendorReview()
    active, manual, pending = false, false, {}
    if window then window:Hide() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW", "SKILL_LINES_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then if window then window:Hide() end; return end
    if event == "MERCHANT_SHOW" then dismissed = false end
    if event == "MERCHANT_CLOSED" then pending, manual = {}, false; if window then window:Hide() end; return end
    if not active or queued or (not manual and not merchantOpen()) then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; ns.RefreshVendorReview() end)
end)
