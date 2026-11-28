-- Original implementation of the requested interaction; no EasyMarks code used.
local addonName = ...
local VERSION = "0.1.11-rc1"
local DEFAULTS = { enabled = true, interval = 0.35, scale = 1, timeout = 5 }
local db, cursorWheel, combatWheel, worldWheel, lastClick, lastWorldClick, opened, started, worldStarted
local noticeAt = -10
local targetRevision = 0
local restrictedStarted
local initError
local initialized, pendingInit
local toggleButton, mouseoverButton, worldToggleButton, targetDoubleClickReady, worldSupported
-- World-marker IDs differ from the matching unit-marker artwork IDs.
local WORLD_MARKER_IDS = { 5, 6, 3, 2, 7, 1, 4, 8 }
local inputProbes = {}
local targetHooks = setmetatable({}, { __mode = "k" })
local events = CreateFrame("Frame")
local bridgeEvents = CreateFrame("Frame")

BINDING_HEADER_EASYMARKSFOREVER = "EasyMarks Forever"
_G["BINDING_NAME_CLICK EasyMarksForeverToggle:LeftButton"] = "Toggle raid marker wheel (works in combat)"
_G["BINDING_NAME_CLICK EasyMarksForeverMouseover:LeftButton"] = "Target mouseover and open wheel (works in combat)"
_G["BINDING_NAME_CLICK EasyMarksForeverWorldToggle:LeftButton"] = "Toggle world marker wheel (works in combat)"

local function Say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100EasyMarks Forever:|r " .. message)
end

-- Secret values are never compared, used as table keys, or parsed.
local function Accessible(value)
    return not issecretvalue or not issecretvalue(value)
end

local function Flag(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and Accessible(value) and type(value) == "boolean" then return value end
end

local function ReadableFrame(frame)
    if not Accessible(frame) or frame == nil then return false end
    local ok, forbidden = pcall(function() return frame.IsForbidden and frame:IsForbidden() end)
    return ok and Accessible(forbidden) and not forbidden
end

local function FrameField(frame, name)
    if not ReadableFrame(frame) then return nil end
    local ok, value = pcall(function() return frame[name] end)
    if ok and Accessible(value) then return value end
end

local function ParentFrame(frame)
    if not ReadableFrame(frame) then return nil end
    local ok, parent = pcall(function() return frame:GetParent() end)
    if ok and ReadableFrame(parent) then return parent end
end

local function Exists(unit)
    if not Accessible(unit) or type(unit) ~= "string" then return false end
    local ok, value = pcall(UnitExists, unit)
    return ok and Accessible(value) and value and true or false
end

local function GUID(unit)
    if not Exists(unit) then return nil end
    local ok, value = pcall(UnitGUID, unit)
    if ok and Accessible(value) and type(value) == "string" then return value end
end

local function SameUnit(a, b)
    if not Exists(a) or not Exists(b) then return false end
    local ok, value = pcall(UnitIsUnit, a, b)
    return ok and Accessible(value) and value and true or false
end

local function FrameUnit(frame)
    for _, field in ipairs({ "namePlateUnitToken", "unit", "displayedUnit" }) do
        local unit = FrameField(frame, field)
        if Exists(unit) then return unit end
    end
    if not ReadableFrame(frame) then return nil end
    local ok, unit = pcall(function() return frame:GetAttribute("unit") end)
    if ok and Exists(unit) then return unit end
end

local function GetFoci()
    if GetMouseFoci then
        local ok, foci = pcall(GetMouseFoci)
        if ok and Accessible(foci) and type(foci) == "table" then return foci end
    elseif GetMouseFocus then
        local ok, focus = pcall(GetMouseFocus)
        if ok and ReadableFrame(focus) then return { focus } end
        if ok and Accessible(focus) and focus == nil then return {} end
    end
    -- An unavailable query is not evidence that the cursor is over the world.
    return nil
end

local function DescendsFrom(frame, ancestor)
    for _ = 1, 20 do
        if not ReadableFrame(frame) then return false end
        if frame == ancestor then return true end
        frame = ParentFrame(frame)
    end
    return false
end

local function OverWheel()
    for _, focus in ipairs(GetFoci() or {}) do
        if DescendsFrom(focus, cursorWheel) or DescendsFrom(focus, combatWheel)
            or DescendsFrom(focus, worldWheel) then return true end
    end
    return false
end

local function WorldUnderMouse()
    local foci = GetFoci()
    if not foci then return false end
    if #foci == 0 then return true end
    for _, focus in ipairs(foci) do
        local frame, inWorld = focus, false
        for _ = 1, 20 do
            if not ReadableFrame(frame) then break end
            if frame == WorldFrame then inWorld = true; break end
            local token = FrameUnit(frame)
            if token and token:match("^nameplate%d+$") then
                inWorld = true; break
            end
            frame = ParentFrame(frame)
        end
        if not inWorld then return false end
    end
    return true
end

-- Only accepts mouseover over the world/nameplates or a frame exposing a unit.
-- An unrelated UI panel must not mark the player's stale current target.
local function ClickedUnit()
    local foci = GetFoci()
    if not foci then return nil end
    local unit
    for _, focus in ipairs(foci) do
        local frame, accepted = focus, false
        for _ = 1, 20 do
            if not ReadableFrame(frame) then break end
            if frame == WorldFrame then accepted = true; break end
            local candidate = FrameUnit(frame)
            if candidate then unit, accepted = unit or candidate, true; break end
            frame = ParentFrame(frame)
        end
        if not accepted then return nil end
    end
    if unit then return unit end
    if Exists("mouseover") then return "mouseover" end
end

local function StableUnit(unit)
    -- mouseover disappears as soon as the user moves onto the wheel.
    for _, candidate in ipairs({"target", "focus", "player", "pet"}) do
        if SameUnit(unit, candidate) then return candidate end
    end
    if unit ~= "mouseover" and Exists(unit) then return unit end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if not ok or not Accessible(plates) or type(plates) ~= "table" then return nil end
        for _, plate in ipairs(plates) do
            local token = FrameUnit(plate) or FrameUnit(FrameField(plate, "UnitFrame"))
            if token and SameUnit(unit, token) then return token end
        end
    end
end

local function CloseCursor()
    if InCombatLockdown() then return end
    if cursorWheel then cursorWheel:Hide() end
    opened, lastClick = nil, nil
end

local function CloseWorld()
    if InCombatLockdown() then return end
    if worldWheel then worldWheel:Hide() end
    lastWorldClick = nil
end

local function ValidOpening()
    return opened and GUID(opened.unit) == opened.guid
end

local POST_MARK = [[
    if not down then control:Hide() end
]]

-- Native protected-button double clicks can run secure snippets during
-- combat. GLOBAL_MOUSE_UP remains an ordinary Lua event and cannot do so.
local TARGET_DOUBLE_PRE = [[
    if button == "LeftButton" and control:GetAttribute("enabled")
        and SecureCmdOptionParse("[combat] yes; no") == "yes" then
        return nil, true
    end
]]
local TARGET_DOUBLE_POST = [[
    if not UnitExists("target") then return end
    control:GetFrameRef("cursor"):Hide()
    control:GetFrameRef("world"):Hide()
    local wheel = control:GetFrameRef("wheel")
    wheel:Hide()
    wheel:ClearAllPoints()
    wheel:SetPoint("CENTER", "$cursor", "BOTTOMLEFT", 0, 0)
    wheel:Show()
]]

-- A genuine bound input runs target selection through Blizzard's native
-- action, then opens the wheel securely. No world overlay or propagation.
local MOUSEOVER_OPEN_PRE = [[
    if button ~= "LeftButton" or down or not control:GetAttribute("enabled")
        or not UnitExists("mouseover") then
        return false
    end
    return nil, true
]]

local function SetEnabled(enabled)
    toggleButton:SetAttribute("enabled", enabled)
    if worldToggleButton then worldToggleButton:SetAttribute("enabled", enabled and worldSupported) end
end

local function InstallTargetDoubleClick()
    if not toggleButton or InCombatLockdown() then return end
    local frame = _G.TargetFrame
    if not frame or targetHooks[frame] then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    if not frame.HasScript or not frame:HasScript("OnDoubleClick") then return end
    if not frame.IsProtected or not frame:IsProtected() then return end
    -- Wrap the original native handler; retain its normal click behavior.
    local ok = pcall(toggleButton.WrapScript, toggleButton, frame, "OnDoubleClick", TARGET_DOUBLE_PRE, TARGET_DOUBLE_POST)
    if ok then targetHooks[frame] = true; targetDoubleClickReady = true end
end

-- Hidden, one-pixel widgets only. This compares native input capabilities;
-- it never listens over the world, shows a probe, or changes live UI frames.
local function InputCheck()
    if InCombatLockdown() then
        Say("Run /emf inputcheck outside combat so hidden test frames can be prepared.")
        return
    end
    local version, build = GetBuildInfo()
    Say("Input check v" .. VERSION .. " | client " .. tostring(version) .. " build " .. tostring(build))
    local cases = {
        { "plain Frame", "Frame" },
        { "plain Button", "Button" },
        { "secure Frame", "Frame", "SecureHandlerStateTemplate" },
        { "secure Button", "Button", "SecureHandlerStateTemplate" },
        { "secure double-click Button", "Button", "SecureHandlerDoubleClickTemplate" },
        { "secure click Button", "Button", "SecureHandlerClickTemplate" },
    }
    for index, definition in ipairs(cases) do
        local ok, report = pcall(function()
            local frame = inputProbes[index]
            if not frame then
                frame = CreateFrame(definition[2], nil, UIParent, definition[3])
                frame:Hide()
                inputProbes[index] = frame
                frame:SetSize(1, 1)
            end
            frame:SetMouseClickEnabled(true)
            frame:SetMouseMotionEnabled(true)
            if not frame.SetPropagateMouseClicks or not frame.SetPropagateMouseMotion then
                return "propagation setters missing"
            end
            frame:SetPropagateMouseClicks(true)
            frame:SetPropagateMouseMotion(true)
            local clicks = frame.CanPropagateMouseClicks and tostring(frame:CanPropagateMouseClicks()) or "unknown"
            local motion = frame.CanPropagateMouseMotion and tostring(frame:CanPropagateMouseMotion()) or "unknown"
            -- Match the original SRTI overlay's motion-disabled setup too.
            frame:SetMouseMotionEnabled(false)
            local clicksWithoutMotion = frame.CanPropagateMouseClicks and tostring(frame:CanPropagateMouseClicks()) or "unknown"
            return "protected=" .. tostring(frame:IsProtected())
                .. " clicks=" .. clicks .. " motion=" .. motion
                .. " clicks(motion off)=" .. clicksWithoutMotion
                .. " double-click=" .. tostring(frame:HasScript("OnDoubleClick"))
        end)
        Say(definition[1] .. ": " .. (ok and report or ("error: " .. tostring(report))))
    end
    Say("Check complete. All test frames remain hidden.")
end

local function RefreshPortrait(wheel, unit)
    if not wheel or not wheel.portrait then return end
    unit = unit or "target"
    if Exists(unit) and SetPortraitTexture then
        local ok = pcall(SetPortraitTexture, wheel.portrait, unit)
        if ok then return end
    end
    wheel.portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
end

local function ResetIcons(wheel)
    wheel.animating = false
    for _, button in ipairs(wheel.buttons) do
        if button.icon then
            button.visualSize, button.desiredSize = 24, 24
            button.icon:SetSize(24, 24)
            button.icon:SetDrawLayer("ARTWORK", 0)
        end
    end
end

local function AnimateIcons(wheel, elapsed)
    if not wheel.animating then return end
    local moving = false
    for _, button in ipairs(wheel.buttons) do
        if button.icon then
            local size = button.visualSize
            local wanted = button.desiredSize
            if math.abs(size - wanted) > 0.1 then
                size = size + (wanted - size) * math.min(1, elapsed * 24)
                moving = true
            else
                size = wanted
            end
            button.visualSize = size
            -- Resize only the artwork. Protected button geometry and its
            -- marking action remain unchanged, including during combat.
            button.icon:SetSize(size, size)
        end
    end
    wheel.animating = moving
end

local function MakeWheel(name, isCursor, isWorld)
    local wheel = CreateFrame("Frame", name, UIParent, "SecureHandlerStateTemplate")
    -- A startup error must never leave a half-built panel on screen.
    wheel:Hide()
    wheel:SetSize(160, 160)
    wheel:SetPoint("CENTER", UIParent, "CENTER", 0, 110)
    wheel:SetFrameStrata("DIALOG")
    wheel:SetClampedToScreen(true)
    wheel:EnableMouse(true)
    wheel.buttons = {}
    -- Floating icons only: no rectangle, title, tooltip, or close label.
    -- Artwork sits above the portrait so an enlarged icon overlaps the rim
    -- naturally without changing protected frame levels on hover.
    local artwork = CreateFrame("Frame", nil, wheel)
    artwork:SetAllPoints(wheel)
    artwork:SetFrameLevel(wheel:GetFrameLevel() + 4)
    artwork:EnableMouse(false)

    local function AddMarker(index, x, y)
        local button = CreateFrame("Button", name .. "Marker" .. index, wheel, "SecureActionButtonTemplate")
        button:SetSize(index == 0 and 64 or 30, index == 0 and 64 or 30)
        button:SetPoint("CENTER", wheel, "CENTER", x, y)
        button:RegisterForClicks("AnyUp")
        button:SetAttribute("useOnKeyDown", false)
        button:SetAttribute("type1", isWorld and "worldmarker" or "raidtarget")
        -- The opening gesture keeps Ctrl held. Match any modifier on left
        -- click while leaving right click free to cancel without an action.
        button:SetAttribute("*type1", isWorld and "worldmarker" or "raidtarget")
        local actionMarker = index
        if isWorld then actionMarker = WORLD_MARKER_IDS[index] end
        -- A missing marker on the world clear action clears all ground markers.
        button:SetAttribute("marker", actionMarker)
        button:SetAttribute("action", index == 0 and "clear" or "set")
        if not isWorld then button:SetAttribute("unit", "target") end
        -- Modifier keys should not silently change the action's unit.
        button:SetAttribute("checkselfcast", false)
        button:SetAttribute("checkfocuscast", false)
        local image = (index > 0 and artwork or button):CreateTexture(nil, "ARTWORK")
        image:SetPoint("CENTER", button, "CENTER", 0, 0)
        if index > 0 then
            image:SetSize(24, 24)
            image:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index)
            button.icon = image
            button.visualSize, button.desiredSize = 24, 24
        else
            image:SetSize(66, 66)
            image:SetTexture(isWorld and "Interface\\Buttons\\UI-GroupLoot-Pass-Up" or "Interface\\Icons\\INV_Misc_QuestionMark")
            local mask = button:CreateMaskTexture(nil, "ARTWORK")
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(image)
            image:AddMaskTexture(mask)
            if isWorld then wheel.clearIcon = image else wheel.portrait = image end
            local rim = button:CreateTexture(nil, "OVERLAY")
            rim:SetPoint("CENTER", button, "CENTER", 0, 0)
            rim:SetSize(76, 76)
            rim:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Textures\\PortraitRing")
        end
        button:SetScript("OnEnter", function(self)
            if self.icon then
                self.desiredSize = 48
                self.icon:SetDrawLayer("OVERLAY", 7)
                wheel.animating = true
            end
        end)
        button:SetScript("OnLeave", function(self)
            if self.icon then
                self.desiredSize = 24
                self.icon:SetDrawLayer("ARTWORK", 0)
                wheel.animating = true
            end
        end)
        if isCursor then
            button:SetScript("PreClick", function(self)
                -- The combat state driver hides this wheel before clicks can
                -- target it in combat. Never mutate protected attributes there.
                if InCombatLockdown() then return end
                local valid = ValidOpening()
                self:SetAttribute("type1", valid and "raidtarget" or nil)
                self:SetAttribute("*type1", valid and "raidtarget" or nil)
                if not valid then Say("That unit changed or disappeared. Double-click it again.") end
            end)
        end
        if isWorld and index > 0 then
            button:SetScript("PostClick", function(_, mouseButton, down)
                -- Observe the native result; never retry a protected action
                -- from ordinary Lua, including when combat is active.
                if mouseButton == "LeftButton" and not down and Flag(SpellIsTargeting) == false then
                    if Flag(IsInGroup) == false then
                        Say("World markers require a party or raid. Join a group and try again.")
                    else
                        Say("Ground placement did not start. Check marking permissions and test /wm "
                            .. actionMarker .. " directly; /emf status shows diagnostics.")
                    end
                end
            end)
        end
        -- Close in the secure environment, including during combat.
        -- Blizzard requires a string pre-handler. The second returned value
        -- is the message that enables the post-handler; an empty pre-handler
        -- would not run POST_MARK even though it passed validation.
        wheel:WrapScript(button, "OnClick", "return nil, true", POST_MARK)
        wheel.buttons[#wheel.buttons + 1] = button
    end
    -- Match the reference: star at twelve o'clock, then clockwise.
    local order = { 1, 2, 3, 4, 5, 6, 7, 8 }
    for position, marker in ipairs(order) do
        local angle = math.rad(90 - (position - 1) * 45)
        AddMarker(marker, 54 * math.cos(angle), 54 * math.sin(angle))
    end
    AddMarker(0, 0, 0)

    local close = CreateFrame("Button", name .. "Close", wheel, "SecureHandlerClickTemplate")
    close:SetAllPoints(wheel)
    close:SetFrameLevel(wheel:GetFrameLevel())
    close:RegisterForClicks("RightButtonUp")
    close:SetFrameRef("wheel", wheel)
    close:SetAttribute("_onclick", [[self:GetFrameRef("wheel"):Hide()]])
    -- Marker buttons stay above the full-panel close button. Right clicking
    -- a marker also closes via the wrapped OnClick, without applying a mark.
    for _, button in ipairs(wheel.buttons) do button:SetFrameLevel(wheel:GetFrameLevel() + 2) end
    wheel:Hide()
    return wheel
end

local function ApplyScale()
    if InCombatLockdown() then return end
    cursorWheel:SetScale(db.scale)
    combatWheel:SetScale(db.scale)
    if worldWheel then worldWheel:SetScale(db.scale) end
end

local function PositionAtCursor(wheel)
    local scale = wheel:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local halfW, halfH = wheel:GetWidth() / 2, wheel:GetHeight() / 2
    local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale() / scale
    local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale() / scale
    x = math.max(halfW, math.min(x / scale, screenW - halfW))
    y = math.max(halfH, math.min(y / scale, screenH - halfH))
    wheel:ClearAllPoints()
    wheel:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        x * scale / UIParent:GetEffectiveScale(), y * scale / UIParent:GetEffectiveScale())
end

local function OpenWorld()
    if not db.enabled or InCombatLockdown() then return end
    if not worldSupported then Say("World markers are unavailable or disabled on this client."); return end
    CloseCursor()
    combatWheel:Hide()
    lastWorldClick = nil
    PositionAtCursor(worldWheel)
    worldWheel:Show()
end

local function SelectedTargetInput(unit)
    if not Exists("target") then return false end
    if unit == "target" or SameUnit(unit, "target") then return true end
    -- World/model/nameplate left clicks normally select a target natively.
    -- When identity is unavailable, use the displayed target rather than
    -- attempting to preserve an unreadable mouseover or nameplate identity.
    local ok, inWorld = pcall(WorldUnderMouse)
    return ok and inWorld
end

local function OpenSelectedTarget(unit)
    if not db.enabled or InCombatLockdown() or not SelectedTargetInput(unit) then return end
    CloseCursor()
    CloseWorld()
    combatWheel:Hide()
    restrictedStarted = GetTime()
    PositionAtCursor(combatWheel)
    combatWheel:Show()
end

local function OpenCursor(unit)
    if not db.enabled or InCombatLockdown() then return end
    local guid = GUID(unit)
    if not guid then
        OpenSelectedTarget(unit)
        return
    end
    local stable = StableUnit(unit)
    if not stable then
        Say("Click to target that mob first, then double-click it again.")
        return
    end
    if GUID(stable) ~= guid then return end
    combatWheel:Hide()
    CloseWorld()
    opened = { unit = stable, guid = guid }
    RefreshPortrait(cursorWheel, stable)
    started = GetTime()
    for _, button in ipairs(cursorWheel.buttons) do
        button:SetAttribute("unit", stable)
        button:SetAttribute("type1", "raidtarget")
        button:SetAttribute("*type1", "raidtarget")
    end
    PositionAtCursor(cursorWheel)
    cursorWheel:Show()
end

local function MouseUp(button)
    if not db or not db.enabled then return end
    if InCombatLockdown() then lastClick, lastWorldClick = nil, nil; return end
    -- Wheel clicks are not a first click of another double-click sequence.
    if OverWheel() then lastClick, lastWorldClick = nil, nil; return end
    -- A placement reticle or targeted spell click must not start a wheel gesture.
    if SpellIsTargeting and Flag(SpellIsTargeting) ~= false then lastClick, lastWorldClick = nil, nil; return end
    if button ~= "LeftButton" then
        lastClick, lastWorldClick = nil, nil
        CloseCursor()
        CloseWorld()
        return
    end
    if IsControlKeyDown and IsControlKeyDown() then
        lastClick = nil
        local ok, inWorld = pcall(WorldUnderMouse)
        if not ok or not inWorld then lastWorldClick = nil; return end
        local now, x, y = GetTime(), GetCursorPosition()
        if lastWorldClick and now - lastWorldClick.time <= db.interval
            and (x - lastWorldClick.x)^2 + (y - lastWorldClick.y)^2 <= 24^2 then
            lastWorldClick = nil
            OpenWorld()
        else
            lastWorldClick = { time = now, x = x, y = y }
        end
        return
    end
    lastWorldClick = nil
    CloseWorld()
    local ok, unit = pcall(ClickedUnit)
    if not ok or not unit then lastClick = nil; CloseCursor(); return end
    local guid = GUID(unit)
    local now, x, y = GetTime(), GetCursorPosition()
    -- Pair ordinary click timing and position when identities are unreadable.
    -- The source is a public unit token, never a secret GUID. A target-change
    -- event cancels this pair; selection uses the native current-target wheel.
    if not guid then
        if not SelectedTargetInput(unit) then
            lastClick = nil
            if now - noticeAt > 5 then
                noticeAt = now
                Say("Select the mob, then double-click its model, nameplate or target frame.")
            end
            return
        end
        if lastClick and lastClick.restricted and lastClick.unit == unit
            and lastClick.targetRevision == targetRevision
            and now - lastClick.time <= db.interval
            and (x - lastClick.x)^2 + (y - lastClick.y)^2 <= 24^2 then
            lastClick = nil
            OpenSelectedTarget(unit)
        else
            CloseCursor()
            lastClick = { restricted = true, unit = unit, targetRevision = targetRevision,
                time = now, x = x, y = y }
        end
        return
    end
    if lastClick and lastClick.guid == guid and now - lastClick.time <= db.interval
        and (x - lastClick.x)^2 + (y - lastClick.y)^2 <= 24^2 then
        lastClick = nil
        OpenCursor(unit)
    else
        CloseCursor()
        lastClick = { guid = guid, time = now, x = x, y = y }
    end
end

local function Initialize()
    if type(EasyMarksForeverDB) ~= "table" then EasyMarksForeverDB = {} end
    db = EasyMarksForeverDB
    for key, value in pairs(DEFAULTS) do
        local saved = db[key]
        if type(saved) ~= type(value) or (type(saved) == "number"
            and (saved ~= saved or saved == math.huge or saved == -math.huge)) then
            db[key] = value
        end
    end
    db.interval = math.max(0.15, math.min(db.interval, 0.8))
    db.scale = math.max(0.6, math.min(db.scale, 1.8))
    db.timeout = math.max(2, math.min(db.timeout, 15))
    cursorWheel = MakeWheel("EasyMarksForeverCursorWheel", true)
    combatWheel = MakeWheel("EasyMarksForeverCombatWheel", false)
    worldSupported = type(PlaceRaidMarker) == "function" and type(ClearRaidMarker) == "function"
    if IsRaidMarkerSystemEnabled and Flag(IsRaidMarkerSystemEnabled) ~= true then worldSupported = false end
    worldWheel = MakeWheel("EasyMarksForeverWorldWheel", false, true)
    ApplyScale()
    cursorWheel:SetAttribute("_onstate-combat", [[if newstate == "1" then self:Hide() end]])
    RegisterStateDriver(cursorWheel, "combat", "[combat] 1; 0")
    cursorWheel:SetScript("OnHide", function() opened = nil; ResetIcons(cursorWheel) end)
    combatWheel:SetScript("OnHide", function() restrictedStarted = nil; ResetIcons(combatWheel) end)
    combatWheel:SetScript("OnShow", function() RefreshPortrait(combatWheel, "target") end)
    combatWheel:SetScript("OnUpdate", function(_, elapsed)
        AnimateIcons(combatWheel, elapsed)
        if restrictedStarted and not InCombatLockdown() then
            if not Exists("target") or (GetTime() - restrictedStarted > db.timeout and not OverWheel()) then
                combatWheel:Hide()
            end
        end
    end)
    worldWheel:SetScript("OnShow", function()
        worldStarted = GetTime()
        lastClick, lastWorldClick = nil, nil
    end)
    worldWheel:SetScript("OnHide", function() lastWorldClick = nil; ResetIcons(worldWheel) end)
    worldWheel:SetScript("OnUpdate", function(_, elapsed)
        AnimateIcons(worldWheel, elapsed)
        if not InCombatLockdown() and worldStarted and GetTime() - worldStarted > db.timeout and not OverWheel() then
            CloseWorld()
        end
    end)
    cursorWheel:SetScript("OnUpdate", function(_, elapsed)
        AnimateIcons(cursorWheel, elapsed)
        if InCombatLockdown() then return end
        if not ValidOpening() or (GetTime() - started > db.timeout and not OverWheel()) then CloseCursor() end
    end)
    local toggle = CreateFrame("Button", "EasyMarksForeverToggle", UIParent, "SecureHandlerClickTemplate")
    toggleButton = toggle
    toggle:SetSize(0, 0)
    toggle:RegisterForClicks("AnyUp")
    toggle:SetFrameRef("wheel", combatWheel)
    toggle:SetFrameRef("cursor", cursorWheel)
    toggle:SetFrameRef("world", worldWheel)
    toggle:SetAttribute("enabled", db.enabled)
    toggle:SetAttribute("_onclick", [[
        if not self:GetAttribute("enabled") then return end
        self:GetFrameRef("cursor"):Hide()
        self:GetFrameRef("world"):Hide()
        local wheel = self:GetFrameRef("wheel")
        if wheel:IsShown() then
            wheel:Hide()
        elseif UnitExists("target") then
            wheel:ClearAllPoints()
            wheel:SetPoint("CENTER", "$cursor", "BOTTOMLEFT", 0, 0)
            wheel:Show()
        end
    ]])
    -- Bindings invoke buttons through native input. The mouseover action
    -- targets first; the secure post-handler then opens the current-target
    -- wheel. Both buttons have no screen area and capture no world clicks.
    local mouseover = CreateFrame("Button", "EasyMarksForeverMouseover", UIParent,
        "SecureActionButtonTemplate")
    mouseoverButton = mouseover
    mouseover:SetSize(0, 0)
    mouseover:RegisterForClicks("AnyUp")
    -- Run the target action on release even if action bars use key-down.
    mouseover:SetAttribute("useOnKeyDown", false)
    mouseover:SetAttribute("type1", "target")
    mouseover:SetAttribute("*type1", "target")
    mouseover:SetAttribute("unit", "mouseover")
    toggle:WrapScript(mouseover, "OnClick", MOUSEOVER_OPEN_PRE, TARGET_DOUBLE_POST)
    local worldToggle = CreateFrame("Button", "EasyMarksForeverWorldToggle", UIParent, "SecureHandlerClickTemplate")
    worldToggleButton = worldToggle
    worldToggle:SetSize(0, 0)
    worldToggle:RegisterForClicks("AnyUp")
    worldToggle:SetAttribute("enabled", db.enabled and worldSupported)
    worldToggle:SetFrameRef("world", worldWheel)
    worldToggle:SetFrameRef("cursor", cursorWheel)
    worldToggle:SetFrameRef("unitwheel", combatWheel)
    worldToggle:SetAttribute("_onclick", [[
        if not self:GetAttribute("enabled") then return end
        self:GetFrameRef("cursor"):Hide()
        self:GetFrameRef("unitwheel"):Hide()
        local wheel = self:GetFrameRef("world")
        if wheel:IsShown() then
            wheel:Hide()
        else
            wheel:ClearAllPoints()
            wheel:SetPoint("CENTER", "$cursor", "BOTTOMLEFT", 0, 0)
            wheel:Show()
        end
    ]])
    local ok = pcall(events.RegisterEvent, events, "GLOBAL_MOUSE_UP")
    if not ok then Say("Global mouse events unavailable. Use /emf or the wheel keybinding.") end
    InstallTargetDoubleClick()
    Say("Loaded. Ctrl+double-click the world for ground markers outside combat. Bind 'Toggle world marker wheel' for combat. /emf help.")
end

local function Command(message)
    if not db then
        Say(pendingInit and "Waiting for combat to end before loading. Your saved settings are preserved."
            or "Addon is not ready. Reload outside combat.")
        return
    end
    local command, argument = message:match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "help" then
        Say("/emf opens target wheel; /emf world opens ground-marker wheel; /emf hide; /emf on|off; /emf scale 0.6-1.8; /emf speed 0.15-0.8; /emf reset; /emf status; /emf inputcheck.")
        Say("In combat: hover a model/nameplate and use the 'Target mouseover and open wheel' binding, or double-click the default target portrait. Bindings are under Options > Keybindings > EasyMarks Forever. The wheel marks CURRENT TARGET. Plain world double clicks work outside combat only.")
        Say("Ground markers: Ctrl+double-click the world outside combat or use 'Toggle world marker wheel' in combat. Choose an icon, then click the ground with the reticle. The center clears ALL world markers. Right-click closes.")
        return
    elseif command == "inputcheck" then
        InputCheck()
        return
    elseif command == "status" then
        local version, build, _, interface = GetBuildInfo()
        Say("v" .. VERSION .. " | client " .. tostring(version) .. " build " .. tostring(build) .. " interface " .. tostring(interface)
            .. " | enabled: " .. tostring(db.enabled) .. " | combat: " .. tostring(InCombatLockdown())
            .. " | combat target-frame double click: " .. (targetDoubleClickReady and "installed" or "unavailable")
            .. " | mouseover opener: " .. (mouseoverButton and "ready" or "unavailable")
            .. " | world markers: " .. (worldSupported and "available" or "unavailable")
            .. " | combat model/nameplate double click: use mouseover binding"
            .. " | wheel marks current target, at cursor.")
        if GetBindingKey then
            local first, second = GetBindingKey("CLICK EasyMarksForeverMouseover:LeftButton")
            Say("Mouseover binding: " .. (first or "unassigned") .. (second and (", " .. second) or ""))
            first, second = GetBindingKey("CLICK EasyMarksForeverWorldToggle:LeftButton")
            Say("World-marker binding: " .. (first or "unassigned") .. (second and (", " .. second) or ""))
        end
        local function FlagText(fn, ...)
            local value = Flag(fn, ...)
            return value == nil and "unknown" or tostring(value)
        end
        Say("Ground-marker state | system enabled: " .. FlagText(IsRaidMarkerSystemEnabled)
            .. " | in group: " .. FlagText(IsInGroup) .. " | in raid: " .. FlagText(IsInRaid)
            .. " | leader: " .. FlagText(UnitIsGroupLeader, "player")
            .. " | assistant: " .. FlagText(UnitIsGroupAssistant, "player")
            .. " | placement active: " .. FlagText(SpellIsTargeting))
        if initError then Say("Startup error: " .. tostring(initError)) end
        return
    end
    if command == "hide" then
        if InCombatLockdown() then Say("Right-click an icon or press the wheel key to close during combat."); return end
        for _, name in ipairs({"EasyMarksForeverCursorWheel", "EasyMarksForeverCombatWheel", "EasyMarksForeverWorldWheel"}) do
            if _G[name] then _G[name]:Hide() end
        end
        opened, lastClick, lastWorldClick = nil, nil, nil
        return
    end
    if initError then Say("Startup failed. /emf status shows the error; /emf hide closes any leftover panel."); return end
    if InCombatLockdown() then
        Say("Use your wheel keybinding during combat. Settings can be changed after combat.")
        return
    end
    if command == "" then
        CloseCursor()
        CloseWorld()
        if db.enabled then
            if combatWheel:IsShown() then combatWheel:Hide()
            elseif Exists("target") then PositionAtCursor(combatWheel); combatWheel:Show()
            else Say("Select a target first.") end
        end
    elseif command == "on" or command == "off" then
        db.enabled = command == "on"
        SetEnabled(db.enabled)
        CloseCursor(); CloseWorld(); combatWheel:Hide()
        Say(db.enabled and "Enabled." or "Disabled.")
    elseif command == "world" then
        if argument ~= "" then Say("Use /emf world to toggle the ground-marker wheel."); return end
        if worldWheel:IsShown() then CloseWorld() else OpenWorld() end
    elseif command == "scale" or command == "speed" then
        local value = tonumber(argument)
        local low, high = command == "scale" and 0.6 or 0.15, command == "scale" and 1.8 or 0.8
        if not value or value ~= value or value < low or value > high then
            Say("Use /emf " .. command .. " " .. low .. "-" .. high); return
        end
        CloseCursor(); CloseWorld(); combatWheel:Hide()
        if command == "scale" then db.scale = value; ApplyScale() else db.interval = value end
        Say(command .. " set to " .. value)
    elseif command == "reset" then
        for key, value in pairs(DEFAULTS) do db[key] = value end
        SetEnabled(true)
        CloseCursor(); CloseWorld(); combatWheel:Hide(); ApplyScale()
        Say("Settings reset.")
    else
        Say("Unknown command. Use /emf help.")
    end
end

SLASH_EASYMARKSFOREVER1 = "/emf"
SLASH_EASYMARKSFOREVER2 = "/easymarksforever"
SlashCmdList.EASYMARKSFOREVER = Command
local function Start()
    if initialized or initError then return end
    if InCombatLockdown() then
        pendingInit = true
        Say("Loading after combat ends. /emf status shows readiness.")
        return
    end
    pendingInit = nil
    local ok, err = pcall(Initialize)
    if ok then
        initialized = true
    else
        initError = err
        events:UnregisterEvent("GLOBAL_MOUSE_UP")
        for _, name in ipairs({"EasyMarksForeverCursorWheel", "EasyMarksForeverCombatWheel", "EasyMarksForeverWorldWheel"}) do
            if _G[name] then _G[name]:Hide() end
        end
        Say("Startup failed: " .. tostring(err) .. ". Use /emf status to report it.")
    end
end
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:SetScript("OnEvent", function(self, event, argument)
    if event == "ADDON_LOADED" and argument == addonName then
        self:UnregisterEvent("ADDON_LOADED")
        Start()
    elseif event == "GLOBAL_MOUSE_UP" then
        MouseUp(argument)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingInit then Start()
        elseif initialized then CloseCursor(); InstallTargetDoubleClick() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        lastClick, lastWorldClick = nil, nil
    elseif event == "PLAYER_TARGET_CHANGED" then
        targetRevision = targetRevision + 1
        if lastClick and lastClick.restricted then lastClick = nil end
        if combatWheel and combatWheel:IsShown() then RefreshPortrait(combatWheel, "target") end
    elseif event == "PLAYER_LEAVING_WORLD" then
        CloseCursor()
        CloseWorld()
        if combatWheel and not InCombatLockdown() then combatWheel:Hide() end
    end
end)

-- Blizzard's unit frame may load after this addon. Never install hooks or
-- change protected handlers during lockdown; retry after combat if needed.
bridgeEvents:RegisterEvent("PLAYER_LOGIN")
bridgeEvents:RegisterEvent("ADDON_LOADED")
bridgeEvents:SetScript("OnEvent", function()
    if initError then return end
    InstallTargetDoubleClick()
    if targetDoubleClickReady then bridgeEvents:UnregisterAllEvents() end
end)
