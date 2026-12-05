local _, ns = ...
local E = ElvUI and ElvUI[1]
if not E or E.mynameRealm ~= "Cedric Twigory" then return end

local CLASP, SLOT = 260308, 14
local button, pending

local function say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff70d5a4Postal Clasp:|r " .. message)
end

local function settings()
    local db = DruidMinimalDB or {}
    DruidMinimalDB = db
    db.postalClasp = db.postalClasp or {}
    return db.postalClasp
end

local function equippedSlot()
    local result
    for slot = 13, 14 do
        if GetInventoryItemID("player", slot) == CLASP then result = slot; break end
    end
    return result
end

local function findItem(id)
    local bagID, slotID
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = C_Container.GetContainerItemInfo(bag, slot)
            if item and item.itemID == id and not item.isLocked then bagID, slotID = bag, slot; break end
        end
        if bagID then break end
    end
    return bagID, slotID
end

local function freeSlot()
    local bagID, slotID
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (not family or family == 0) then
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                if not C_Container.GetContainerItemInfo(bag, slot) then bagID, slotID = bag, slot; break end
            end
        end
        if bagID then break end
    end
    return bagID, slotID
end

local function tooltip()
    local saved = settings().returnTo
    local slot = equippedSlot()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(CLASP)
    GameTooltip:AddLine(" ")
    if slot then
        if saved and saved.slot == slot and saved.itemID then
            local name = C_Item.GetItemInfo(saved.itemID) or ("item " .. saved.itemID)
            GameTooltip:AddLine("Click to restore " .. name .. ".", 0.4, 1, 0.6, true)
        else
            GameTooltip:AddLine("Click to put the clasp back in your bags.", 0.4, 1, 0.6, true)
        end
    else
        GameTooltip:AddLine("Click to equip in your lower trinket slot.", 0.4, 1, 0.6, true)
    end
    GameTooltip:AddLine("Shift-drag to move. Swapping requires leaving combat.", 0.75, 0.75, 0.75, true)
    GameTooltip:Show()
end

local function refresh()
    if not button then return end
    local slot = equippedSlot()
    local carried = findItem(CLASP)
    local active = DruidMinimalDB.state ~= "restored"
    button:SetShown(active)
    button.icon:SetDesaturated(not slot and not carried)
    button.state:SetText(slot and "ON" or "OFF")
    button.state:SetTextColor(slot and 1 or 0.65, slot and 0.82 or 0.65, slot and 0.2 or 0.65)
    if slot then
        button.glow:Show()
        if not button.pulse:IsPlaying() then button.pulse:Play() end
    else
        button.pulse:Stop()
        button.glow:Hide()
    end
    if GameTooltip:IsOwned(button) then tooltip() end
end

local function finishSwap()
    if not pending then return end
    local action = pending
    pending = nil
    local current = GetInventoryItemID("player", action.slot)
    if current == action.itemID then
        if action.itemID ~= CLASP then settings().returnTo = nil end
    else
        if action.itemID == CLASP then settings().returnTo = action.previous end
        say("The swap did not complete. Check the game error and click again when ready.")
    end
    refresh()
end

local function toggle()
    if pending then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then say("Leave combat, then click again to swap trinkets."); return end
    if UnitIsDeadOrGhost("player") then say("You must be alive to swap trinkets."); return end
    if UnitCastingInfo("player") or UnitChannelInfo("player") then say("Finish casting, then click again."); return end
    if GetCursorInfo() then say("Put down the item on your cursor first."); return end

    local db = settings()
    local slot = equippedSlot()
    local target = CLASP
    local bag, bagSlot
    local previous = db.returnTo
    if slot then
        target = previous and previous.slot == slot and previous.itemID or nil
        if target then
            bag, bagSlot = findItem(target)
            if not bag then say("Your previous trinket is not available in your bags. Retrieve it before switching back."); return end
        else
            bag, bagSlot = freeSlot()
            if not bag then say("You need a free normal bag slot to remove the clasp."); return end
        end
    else
        bag, bagSlot = findItem(CLASP)
        if not bag then say("The clasp is not available in your bags."); return end
        slot = SLOT
        db.returnTo = {
            slot = slot,
            itemID = GetInventoryItemID("player", slot),
        }
    end

    pending = {
        slot = slot,
        itemID = target,
        previous = previous,
    }
    local ok, err = pcall(function()
        if target then
            local equip = C_Item.EquipItemByName or EquipItemByName
            assert(equip, "The game does not provide an equipment API.")
            equip(target, slot)
        else
            PickupInventoryItem(slot)
            if CursorHasItem() then C_Container.PickupContainerItem(bag, bagSlot) end
            if CursorHasItem() then ClearCursor() end
        end
    end)
    if not ok then say(tostring(err)) end
    C_Timer.After(0.5, finishSwap)
    refresh()
end

local function resetPosition()
    settings().point = nil
    button:ClearAllPoints()
    button:SetPoint("BOTTOM", UIParent, "BOTTOM", 220, 68)
end

local function initialize()
    local db = settings()
    button = CreateFrame("Button", "DruidMinimalPostalClaspButton", UIParent)
    button:SetSize(40, 40)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:SetMovable(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    if db.point then button:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    else button:SetPoint("BOTTOM", UIParent, "BOTTOM", 220, 68) end

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.05, 0.05, 0.05, 0.9)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 2, -2)
    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    button.icon:SetTexture(C_Item.GetItemIconByID(CLASP) or 959837)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    button.glow = button:CreateTexture(nil, "OVERLAY")
    button.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    button.glow:SetBlendMode("ADD")
    button.glow:SetVertexColor(1, 0.8, 0.1)
    button.glow:SetSize(72, 72)
    button.glow:SetPoint("CENTER")
    button.pulse = button.glow:CreateAnimationGroup()
    button.pulse:SetLooping("REPEAT")
    local fadeOut = button.pulse:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0.35); fadeOut:SetDuration(0.65); fadeOut:SetOrder(1)
    local fadeIn = button.pulse:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0.35); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.65); fadeIn:SetOrder(2)
    button.state = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.state:SetPoint("BOTTOM", 0, 3)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.label:SetPoint("TOP", button, "BOTTOM", 0, -3)
    button.label:SetText("Clasp")

    button:SetScript("OnClick", function() if not IsShiftKeyDown() then toggle() end end)
    button:SetScript("OnEnter", tooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then self:StartMoving() end
    end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        db.point = { point, relativePoint, x, y }
    end)
    refresh()
end

SLASH_DRUIDCLASP1 = "/clasp"
SlashCmdList.DRUIDCLASP = function(message)
    if not button then return end
    if message == "reset" then resetPosition()
    elseif message == "help" then say("Click the Clasp button to equip/restore. Shift-drag to move; /clasp reset restores its position.")
    else toggle() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then initialize() else refresh() end
end)
