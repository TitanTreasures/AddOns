local toast = CreateFrame("Frame", "TwitchEmoteToastFrame", UIParent, "BackdropTemplate")
local db, icon, senderText, emoteText
local lastShown, lastEmote, lastEmoteTime = -100, nil, -100
local channels = {
    CHAT_MSG_GUILD = "Guild",
    CHAT_MSG_PARTY = "Party",
    CHAT_MSG_PARTY_LEADER = "Party",
    CHAT_MSG_INSTANCE_CHAT = "Party",
    CHAT_MSG_INSTANCE_CHAT_LEADER = "Party",
}
local isSecret = issecretvalue or function() return false end

local function printMessage(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff70d5a4Emote Toast:|r " .. message)
end

local function applyPosition()
    local p = db.point or { "BOTTOMRIGHT", "BOTTOMRIGHT", -40, 300 }
    toast:ClearAllPoints()
    toast:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function findEmote(message)
    local result
    local pack = TwitchEmotes_defaultpack or {}
    -- Links and existing texture markup are not emote names.
    message = message:gsub("|H.-|h.-|h", ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for word in message:gmatch("%S+") do
        local name = word
        if not pack[name] then name = word:gsub("^%p+", ""):gsub("%p+$", "") end
        if pack[name] then result = name; break end
    end
    return result
end

local function showEmote(name, sender, channel, preview)
    local now = GetTime()
    if not preview and (not db.enabled or not db.locked or now - lastShown < 4 or (name == lastEmote and now - lastEmoteTime < 12)) then return end
    local entry = TwitchEmotes_defaultpack and TwitchEmotes_defaultpack[name]
    local path = entry and entry:match("^([^:]+)")
    if not path then return end
    local animation = TwitchEmotes_animation_metadata and TwitchEmotes_animation_metadata[path]
    toast.animation = animation
    local height, width = entry:match(":(%d+):(%d+)")
    width, height = animation and animation.frameWidth or tonumber(width) or 64, animation and animation.frameHeight or tonumber(height) or 64
    local scale = 64 / math.max(width, height)
    icon:SetSize(width * scale, height * scale)
    icon:SetTexture(path)
    icon:SetTexCoord(0, 1, 0, 1)
    if animation then icon:SetTexCoord(TwitchEmotes_GetTexCoordsForFrame(animation, 0)) end
    senderText:SetText(channel .. " - " .. Ambiguate(sender, "short"))
    senderText:SetTextColor(channel == "Guild" and 0.4 or 0.65, channel == "Guild" and 1 or 0.8, channel == "Guild" and 0.5 or 1)
    emoteText:SetText(name)
    toast.started, toast.elapsed = now, 0
    toast:SetAlpha(1)
    toast:Show()
    if not preview then lastShown, lastEmote, lastEmoteTime = now, name, now end
end

local function preview()
    showEmote("peepoHappy", UnitName("player"), db.locked and "Preview" or "Drag to move", true)
end

local function initialize()
    TwitchEmoteToastDB = TwitchEmoteToastDB or {}
    db = TwitchEmoteToastDB
    if db.enabled == nil then db.enabled = true end
    if db.locked == nil then db.locked = true end
    toast:SetSize(276, 88)
    toast:SetClampedToScreen(true)
    toast:SetMovable(true)
    toast:SetFrameStrata("HIGH")
    toast:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    toast:SetBackdropColor(0.035, 0.035, 0.045, 0.88)
    toast:SetBackdropBorderColor(0.35, 0.25, 0.5, 0.9)
    applyPosition()
    icon = toast:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER", toast, "LEFT", 46, 0)
    senderText = toast:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    senderText:SetPoint("TOPLEFT", 90, -22)
    senderText:SetSize(176, 16)
    senderText:SetJustifyH("LEFT")
    emoteText = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emoteText:SetPoint("TOPLEFT", 90, -45)
    emoteText:SetSize(176, 20)
    emoteText:SetJustifyH("LEFT")
    toast:RegisterForDrag("LeftButton")
    toast:EnableMouse(not db.locked)
    toast:SetScript("OnDragStart", function() if not db.locked then toast:StartMoving() end end)
    toast:SetScript("OnDragStop", function()
        toast:StopMovingOrSizing()
        local point, _, relativePoint, x, y = toast:GetPoint()
        db.point = { point, relativePoint, x, y }
    end)
    toast:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 1 / 30 then return end
        self.elapsed = 0
        local age = GetTime() - self.started
        if db.locked and age >= 3 then self:Hide(); return end
        if db.locked then self:SetAlpha(math.min(1, (3 - age) / 0.5)) end
        if self.animation and (not Emoticons_Settings or Emoticons_Settings.ENABLE_ANIMATEDEMOTES ~= false) then
            icon:SetTexCoord(TwitchEmotes_GetTexCoordsForFrame(self.animation, TwitchEmotes_GetCurrentFrameNum(self.animation)))
        end
    end)
    for event in pairs(channels) do toast:RegisterEvent(event) end
    SLASH_TWITCHEMOTETOAST1 = "/emotetoast"
    SlashCmdList.TWITCHEMOTETOAST = function(message)
        local command = message:lower():match("^%s*(.-)%s*$")
        if command == "test" then preview()
        elseif command == "unlock" then
            db.locked = false
            toast:EnableMouse(true)
            preview()
            printMessage("Drag the popup, then use /emotetoast lock.")
        elseif command == "lock" then
            toast:StopMovingOrSizing()
            db.locked = true
            toast:EnableMouse(false)
            toast:Hide()
        elseif command == "on" or command == "off" then
            db.enabled = command == "on"
            toast:Hide()
            printMessage(db.enabled and "Popups enabled." or "Popups disabled; chat emotes are unchanged.")
        elseif command == "reset" then
            db.point = nil
            applyPosition()
            preview()
        else printMessage("/emotetoast test | unlock | lock | on | off | reset") end
    end
end

toast:Hide()
toast:RegisterEvent("PLAYER_LOGIN")
toast:SetScript("OnEvent", function(_, event, message, sender)
    if event == "PLAYER_LOGIN" then initialize(); return end
    if not db or not db.enabled or not db.locked then return end
    if event:find("INSTANCE_CHAT", 1, true) and IsInRaid() then return end
    if Emoticons_Settings and Emoticons_Settings[event] == false then return end
    if isSecret(message) or isSecret(sender) or type(message) ~= "string" or type(sender) ~= "string" then return end
    local emote = findEmote(message)
    if emote then showEmote(emote, sender, channels[event], false) end
end)
