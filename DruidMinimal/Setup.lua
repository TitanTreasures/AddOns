local _, ns = ...
local E, HK
local frame = CreateFrame("Frame")
local TRAVEL_BODY = "#showtooltip\n/cancelform [nomod:shift,nocombat,noswimming,outdoors]\n/cast [swimming] !Aquatic Form; [indoors] !Cat Form; [combat][mod:shift] !Travel Form; Striped Nightsaber"
local slots, expected = {}, {}
for _, first in ipairs({ 1, 25, 109 }) do
    for i = 0, 8 do slots[#slots + 1] = first + i end
end
for i = 61, 72 do slots[#slots + 1] = i end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, value in pairs(v) do out[k] = copy(value) end
    return out
end

local function say(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff70d5a4Druid Minimal:|r " .. message)
end

local function book()
    local known = {}
    local bank = Enum.SpellBookSpellBank.Player
    for i = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if line and not line.shouldHide then
            for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                local s = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                if s and s.name and s.spellID and not s.isPassive then known[s.name] = s.spellID end
            end
        end
    end
    return known
end

local function harm(spell)
    return "#showtooltip " .. spell .. "\n/cast [@mouseover,harm,nodead][harm,nodead] " .. spell
end

local function cast(spell)
    return "#showtooltip " .. spell .. "\n/cast " .. spell
end

local function manifest()
    local known = book()
    local dot = known["Insect Swarm"] and "Insect Swarm" or "Faerie Fire"
    local main = {
        { "Wrath", cast("Wrath") }, { "Starfire", cast("Starfire") },
        { "Moonfire", harm("Moonfire") }, { "Swarm", harm(dot) },
        { "Hurricane", "#showtooltip Hurricane\n/cast [nochanneling:Hurricane] Hurricane" },
        { "Roots", harm("Entangling Roots") }, { "Hibernate", harm("Hibernate") },
        { "Tranquility", "#showtooltip Tranquility\n/cast [nochanneling:Tranquility] Tranquility" },
        { "Barkskin", cast("Barkskin") },
    }
    -- Targeted heals, buffs, dispels and resurrection live on HealKit, not a keyboard row.
    local secondary = {}
    local utility = {
        { "Travel", TRAVEL_BODY },
        { "Prowl", "#showtooltip Prowl\n/cast [nostealth,nocombat] !Cat Form\n/cast [nocombat] Prowl" },
        { spell = "Dash" }, { spell = "Moonkin Form" }, { spell = "Nature's Grasp" },
        { "Trinket 1", "#showtooltip\n/use 13" }, { "Trinket 2", "#showtooltip\n/use 14" },
        { "Hearth", "#showtooltip\n/use item:6948" },
    }
    return main, secondary, utility, known
end

local city = { "City", "/cleartarget\n/targetexact [mod:shift] Olivia Burnside; Auctioneer Jaxon\n/targetexact [noexists,nomod:shift] Olivia Burnside\n/targetexact [noexists] Newton Burnside\n/targetexact [noexists] John Burnside" }

local function snapshotChat()
    local saved = {}
    for _, name in ipairs(CHAT_FRAMES) do
        local chat = _G[name]
        if chat and chat:GetID() > 0 then
            local point, relative, relativePoint, x, y = chat:GetPoint()
            saved[chat:GetID()] = {
                name = GetChatWindowInfo(chat:GetID()), groups = { GetChatWindowMessages(chat:GetID()) },
                channels = { GetChatWindowChannels(chat:GetID()) }, docked = chat.isDocked,
                point = { point, relative and relative:GetName() or "UIParent", relativePoint, x, y },
                width = chat:GetWidth(), height = chat:GetHeight(), shown = chat:IsShown(),
                locked = select(8, GetChatWindowInfo(chat:GetID())),
            }
        end
    end
    return saved
end

local function configureParty()
    if InCombatLockdown() then ns.pendingParty = true; return end
    local db = DruidMinimalDB
    local chat
    for _, name in ipairs(CHAT_FRAMES) do
        local candidate = _G[name]
        if candidate and candidate:GetID() > 2 and GetChatWindowInfo(candidate:GetID()) == "Party" then chat = candidate; break end
    end
    if not db.partyChatConfigured or not chat then
        db.partyChatBackup = db.partyChatBackup or snapshotChat()
        if not chat then
            chat = FCF_OpenNewWindow("Party")
            assert(chat, "No chat window slot available for Party.")
            db.partyChatCreated = true
        end
        chat:RemoveAllMessageGroups()
        local channels = { GetChatWindowChannels(chat:GetID()) }
        for i = 1, #channels, 2 do chat:RemoveChannel(channels[i]) end
        chat:AddMessageGroup("PARTY")
        chat:AddMessageGroup("PARTY_LEADER")
        FCF_DockFrame(chat)
        FCF_SetLocked(chat, true)
        FCF_SavePositionAndDimensions(chat)
        db.partyChatID = chat:GetID()
        db.partyChatConfigured = true
        FCF_SelectDockFrame(chat)
    end
    ns.pendingParty = nil
end

local function configureLoot()
    local db = DruidMinimalDB
    local chat = db.lootID and _G["ChatFrame" .. db.lootID]
    if not chat then
        -- Reuse ElvUI's existing loot pane, leaving other user-created tabs intact.
        local id = E.db.chat.panelSnapRightID
        if id and id ~= 1 and id ~= 2 then chat = _G["ChatFrame" .. id] end
        if not chat then chat = FCF_OpenNewWindow("Loot") end
        assert(chat, "No chat window slot available for loot.")
        db.lootID = chat:GetID()
    end
    FCF_UnDockFrame(chat)
    FCF_SetWindowName(chat, "Loot")
    chat:RemoveAllMessageGroups()
    local channels = { GetChatWindowChannels(chat:GetID()) }
    for i = 1, #channels, 2 do
        ChatFrame1:AddMessageGroup("CHANNEL")
        ChatFrame1:AddChannel(channels[i])
        chat:RemoveChannel(channels[i])
    end
    for _, group in ipairs({ "LOOT", "MONEY", "CURRENCY", "COMBAT_XP_GAIN", "COMBAT_FACTION_CHANGE", "SKILL" }) do
        chat:AddMessageGroup(group)
        ChatFrame1:RemoveMessageGroup(group)
    end
    E.db.chat.panelSnapping = true
    E.db.chat.panelSnapLeftID = 1
    E.db.chat.panelSnapRightID = chat:GetID()
    local CH = E:GetModule("Chat")
    CH.LeftChatWindow, CH.RightChatWindow = ChatFrame1, chat
    if RightChatPanel then RightChatPanel:Show() end
    chat:Show()
    CH:PositionChats()
    FCF_SetLocked(chat, true)
    FCF_SavePositionAndDimensions(chat)
    -- Saving invokes ElvUI's snap hook; keep the explicit pane assignment.
    E.db.chat.panelSnapRightID = chat:GetID()
    CH.LeftChatWindow, CH.RightChatWindow = ChatFrame1, chat
    CH:PositionChats()
end

local function restoreChat(saved)
    for id, s in pairs(saved or {}) do
        local chat = _G["ChatFrame" .. id]
        if chat then
            chat:RemoveAllMessageGroups()
            for _, group in ipairs(s.groups) do chat:AddMessageGroup(group) end
            local channels = { GetChatWindowChannels(id) }
            for i = 1, #channels, 2 do chat:RemoveChannel(channels[i]) end
            for i = 1, #s.channels, 2 do chat:AddChannel(s.channels[i]) end
            FCF_SetWindowName(chat, s.name)
            if s.docked then FCF_DockFrame(chat)
            elseif id ~= 1 and id ~= 2 then FCF_UnDockFrame(chat) end
            local p = s.point
            if p[1] then
                chat:ClearAllPoints()
                chat:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])
            end
            chat:SetSize(s.width, s.height)
            chat:SetShown(s.shown)
            FCF_SetLocked(chat, s.locked)
            FCF_SavePositionAndDimensions(chat)
        end
    end
end

local function readAction(slot)
    local kind, id, subtype = GetActionInfo(slot)
    local a = { kind = kind, id = id, subtype = subtype }
    if kind == "macro" then a.name, a.icon, a.body = GetMacroInfo(id) end
    if kind and kind ~= "spell" and kind ~= "item" and kind ~= "macro" then
        error("Action slot " .. slot .. " contains " .. tostring(kind) .. "; it was left unchanged.")
    end
    return a
end

local function put(slot, a)
    if a.kind == "spell" then C_Spell.PickupSpell(a.id)
    elseif a.kind == "macro" then
        local id = GetMacroIndexByName(a.name)
        assert(id and id > 0, "Missing macro: " .. tostring(a.name))
        PickupMacro(id)
    elseif a.kind == "item" then PickupItem(a.id)
    elseif a.kind then error("Unsupported action: " .. a.kind)
    else
        if HasAction(slot) then PickupAction(slot); ClearCursor() end
        return
    end
    assert(GetCursorInfo(), "Could not pick up action for slot " .. slot)
    PlaceAction(slot)
    ClearCursor()
end

local function snapshot()
    local b = {
        profile = E.data:GetCurrentProfile(), actions = {}, bindings = {}, cvars = {},
        healKit = copy(HK.db), healKitClicks = copy(HK.cdb.binds), details = {},
        date = date("%Y-%m-%d %H:%M:%S"), bindingSet = GetCurrentBindingSet(), chat = snapshotChat(),
        mapOptions = { worldMap = E.private.general.worldMap, skin = E.private.skins.blizzard.worldmap },
    }
    for _, slot in ipairs(slots) do b.actions[slot] = readAction(slot) end
    for i = 1, GetNumBindings() do
        local v = { GetBinding(i) }
        for j = 3, #v do if v[j] then b.bindings[v[j]] = v[1] end end
    end
    for name in pairs(ns.cvars) do b.cvars[name] = C_CVar.GetCVar(name) end
    if Details and Details.GetAllInstances then
        for id, instance in ipairs(Details:GetAllInstances()) do
            if instance.baseframe then
                b.details[id] = { active = instance.ativa, position = copy(instance.posicao), libwindow = copy(instance.libwindow) }
            end
        end
    end
    return b
end

local function refreshMacros()
    if InCombatLockdown() then ns.pendingMacros = true; return end
    if not DruidMinimalDB.ownedMacros then return end
    local groups = { manifest() }
    for g = 1, 3 do
        for _, a in ipairs(groups[g]) do
            if a[1] then
                local name = "DM " .. a[1]
                local owned = DruidMinimalDB.ownedMacros[name]
                local id = GetMacroIndexByName(name)
                local body = id and id > 0 and select(3, GetMacroInfo(id)) or nil
                -- Respect later edits made by the player.
                if owned and body == owned and body ~= a[2] then
                    EditMacro(id, name, nil, a[2])
                    DruidMinimalDB.ownedMacros[name] = a[2]
                end
            end
        end
    end
    ns.pendingMacros = nil
end

local function bind(key, command)
    DruidMinimalDB.changedKeys[key] = true
    assert(SetBinding(key, command), "Could not bind " .. key)
    expected[key] = command
end

local function configureBindings()
    expected = {}
    local toClear = {}
    for i = 1, GetNumBindings() do
        local v = { GetBinding(i) }
        if v[1]:match("^ACTIONBUTTON%d+$") or v[1]:match("^MULTIACTIONBAR%d+BUTTON%d+$")
            or v[1]:match("^ELVUIBAR%d+BUTTON%d+$") or v[1]:match("^SHAPESHIFTBUTTON%d+$") then
            for j = 3, #v do toClear[v[j]] = true end
        end
    end
    for key in pairs(toClear) do bind(key) end
    for i, key in ipairs(ns.keys) do
        bind(key, "ACTIONBUTTON" .. i)
    end
    bind("A", "STRAFELEFT")
    bind("D", "STRAFERIGHT")
    bind("Z", "MACRO DM Travel")
    bind("SHIFT-Z", "MACRO DM Travel")
    bind("MOUSEWHEELUP", "INTERACTTARGET")
    bind("MOUSEWHEELDOWN", "MACRO DM City")
    bind("SHIFT-MOUSEWHEELDOWN", "MACRO DM City")
    bind("CTRL-MOUSEWHEELUP", "CAMERAZOOMIN")
    bind("CTRL-MOUSEWHEELDOWN", "CAMERAZOOMOUT")
    local formKeys = { ["Bear Form"] = "CTRL-1", ["Dire Bear Form"] = "CTRL-1", ["Cat Form"] = "CTRL-2", ["Travel Form"] = "CTRL-3", ["Aquatic Form"] = "CTRL-4", ["Moonkin Form"] = "CTRL-5" }
    for i = 1, GetNumShapeshiftForms() do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        local info = C_Spell.GetSpellInfo(spellID)
        if info and formKeys[info.name] then bind(formKeys[info.name], "SHAPESHIFTBUTTON" .. i) end
    end
    SaveBindings(2) -- Character only; leave account bindings and other characters intact.
    DruidMinimalDB.expectedBindings = copy(expected)
end

local function ensureMacro(a)
    local db = DruidMinimalDB
    local name = "DM " .. a[1]
    assert(#name <= 16 and #a[2] <= 255, "Macro exceeds client limits: " .. name)
    local id = GetMacroIndexByName(name)
    if id == 0 then
        id = CreateMacro(name, 134400, a[2], true)
        assert(id and id > 0, "Could not create " .. name)
        db.ownedMacros[name] = a[2]
    else
        local owned = db.ownedMacros[name]
        assert(owned, "Existing macro name collision: " .. name)
        local _, _, body = GetMacroInfo(id)
        if body == owned and body ~= a[2] then
            EditMacro(id, name, nil, a[2])
            db.ownedMacros[name] = a[2]
        end
    end
    return { kind = "macro", name = name }
end

local function fixTravel()
    local db = DruidMinimalDB
    if db.state ~= "applied" or db.travelRevision == 1 then return end
    if InCombatLockdown() then ns.pendingTravel = true; return end
    local id = GetMacroIndexByName("DM Travel")
    assert(id and id > 0, "DM Travel is missing. Use /druidui apply to recreate it.")
    local name, icon, body = GetMacroInfo(id)
    -- This replacement is explicitly requested. Preserve the actual old macro even
    -- when it differs from the setup's ownership record or has a trailing newline.
    db.travelBackup = db.travelBackup or {
        name = name, icon = icon, body = body,
        z = GetBindingAction("Z"), shiftZ = GetBindingAction("SHIFT-Z"),
    }
    assert(#TRAVEL_BODY <= 255, "Travel macro is too long.")
    EditMacro(id, nil, nil, TRAVEL_BODY)
    local updated = select(3, GetMacroInfo(id))
    local function clean(text) return (text or ""):gsub("\r", ""):gsub("%s+$", "") end
    assert(clean(updated) == clean(TRAVEL_BODY), "Travel macro did not update; reload outside combat and retry.")
    db.ownedMacros["DM Travel"] = updated
    bind("Z", "MACRO DM Travel")
    bind("SHIFT-Z", "MACRO DM Travel")
    db.expectedBindings = db.expectedBindings or {}
    db.expectedBindings.Z, db.expectedBindings["SHIFT-Z"] = "MACRO DM Travel", "MACRO DM Travel"
    SaveBindings(2)
    db.travelRevision, ns.pendingTravel = 1, nil
end

local function configureActions()
    local main, secondary, utility, known = manifest()
    local groups = { main, secondary, utility }
    local needed = GetMacroIndexByName("DM City") == 0 and 1 or 0
    for _, group in ipairs(groups) do
        for _, a in ipairs(group) do
            if a[1] and GetMacroIndexByName("DM " .. a[1]) == 0 then needed = needed + 1 end
        end
    end
    local _, characterCount = GetNumMacros()
    assert(characterCount + needed <= (MAX_CHARACTER_MACROS or 30), "Not enough character macro slots; no existing macros were removed.")
    DruidMinimalDB.ownedMacros = DruidMinimalDB.ownedMacros or {}
    ensureMacro(city)
    for g, group in ipairs(groups) do
        for i, a in ipairs(group) do
            local action
            if a[1] then
                action = ensureMacro(a)
            elseif known[a.spell] then action = { kind = "spell", id = known[a.spell] }
            else action = {} end
            local slot = (g == 1 and 1 or g == 2 and 25 or 61) + i - 1
            put(slot, action)
            if g == 1 then put(108 + i, action) end
        end
    end
end

local function configureClicks()
    local db = DruidMinimalDB
    HK.cdb.touched = HK.cdb.touched or {}
    db.addedClicks = db.addedClicks or {}
    if not HK.cdb.binds["alt-3"] then
        HK.cdb.binds["alt-3"] = { kind = "spell", name = "Rebirth" }
        db.addedClicks["alt-3"] = true
        HK.cdb.touched["alt-3"] = true
    end
    HK:ApplyBindings()
end

local balanceKeys = { "1", "2", "3", "4", "5", "Q", "E", "R", "F", "G" }
local balanceFields = { "enabled", "buttons", "buttonsPerRow", "buttonSize", "buttonHeight", "buttonSpacing", "mouseover", "showGrid", "hotkeytext", "macrotext", "visibility" }

local function activeGroup()
    local getGroup = C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup or GetActiveTalentGroup
    local group = getGroup and getGroup()
    return group
end

-- Bindings and the ElvUI profile are shared between specs; actions are spec-specific.
-- Only switch the controls here, never rewrite actions when changing specialization.
local function syncBalanceControls(force)
    local db = DruidMinimalDB
    local b = db.balanceBackup or db.restoBarBackup
    if not b then return end
    -- Both specs now use these two rows. Preserve later manual key and bar edits.
    if db.restoBarsRevision == 1 and not force then ns.pendingBalance = nil; return end
    if InCombatLockdown() then ns.pendingBalance = true; return end
    expected = copy(db.expectedBindings or {})
    local enabled = db.state == "applied" and (activeGroup() == b.group or (db.restoBarsConfigured and b.group ~= false))
    for i, key in ipairs(balanceKeys) do
        local command = enabled and ("ACTIONBUTTON" .. i) or b.bindings[key]
        bind(key, command ~= "" and command or nil)
        key = "ALT-" .. key
        command = enabled and ("MULTIACTIONBAR3BUTTON" .. i) or b.bindings[key]
        bind(key, command ~= "" and command or nil)
    end
    SaveBindings(2)
    db.expectedBindings = copy(expected)
    for _, id in ipairs({ 1, 3 }) do
        local bar = E.db.actionbar["bar" .. id]
        for _, field in ipairs(balanceFields) do bar[field] = b.bars[id][field] end
        if enabled then
            bar.enabled = true
            bar.buttons = 10
            bar.buttonsPerRow = 10
            bar.buttonSize = 36
            bar.buttonHeight = 36
            bar.buttonSpacing = 3
            bar.mouseover = false
            bar.showGrid = true
            bar.hotkeytext = true
            bar.macrotext = false
            bar.visibility = "[petbattle] hide; show"
        end
    end
    E:UpdateAll()
    ns.pendingBalance = nil
end

local function setupRestoBars()
    if InCombatLockdown() then ns.pendingRestoBars = true; return end
    local db = DruidMinimalDB
    if not db.restoBarBackup then
        local saved = {
            group = 0,
            bindings = {},
            bars = {},
        }
        for _, key in ipairs(balanceKeys) do
            saved.bindings[key] = GetBindingAction(key) or ""
            saved.bindings["ALT-" .. key] = GetBindingAction("ALT-" .. key) or ""
        end
        for _, id in ipairs({ 1, 3 }) do
            saved.bars[id] = {}
            for _, field in ipairs(balanceFields) do saved.bars[id][field] = E.db.actionbar["bar" .. id][field] end
        end
        db.restoBarBackup = saved
    end
    db.restoBarsConfigured = true
    syncBalanceControls(true)
    db.restoBarsRevision = 1
    ns.pendingRestoBars = nil
    say("Two action rows enabled for both specs: 1-5, Q/E/R/F/G and their Alt keys. Existing spells were left in place.")
end

local function balanceKeysHelp()
    say("1 Wrath; 2 Starfire; 3 Faerie Fire; 4 Moonkin; 5 Hurricane. Alt-1 Moonfire; Alt-2 Swarm.")
    say("Q Roots; E Hibernate; R Innervate; F Barkskin; G Nature's Grasp. Alt: 3 racial; 4 Dash; 5 Tranquility; Q Rejuvenation; E Regrowth; R Rebirth; F Curse; G Poison. Unlearned spells leave empty slots.")
end

local function setupBalance()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(not GetCursorInfo(), "Clear your cursor first.")
    assert(DruidMinimalDB.state == "applied", "Apply the Druid Minimal layout first.")
    local group = assert(activeGroup(), "Could not determine the active talent group.")
    local known = book()
    assert(known["Insect Swarm"], "Switch to your Balance spec with Insect Swarm learned first.")
    local db = DruidMinimalDB
    assert(not db.balanceBackup or db.balanceBackup.group == group, "Balance setup belongs to your other spec. Switch back before changing it.")
    if not db.balanceBackup then
        local b = {
            group = group,
            actions = {},
            bindings = {},
            bars = {},
        }
        for _, first in ipairs({ 1, 25, 109 }) do
            for i = 0, 9 do b.actions[first + i] = readAction(first + i) end
        end
        for _, key in ipairs(balanceKeys) do
            b.bindings[key] = GetBindingAction(key) or ""
            b.bindings["ALT-" .. key] = GetBindingAction("ALT-" .. key) or ""
        end
        for _, id in ipairs({ 1, 3 }) do
            b.bars[id] = {}
            for _, field in ipairs(balanceFields) do b.bars[id][field] = E.db.actionbar["bar" .. id][field] end
        end
        db.balanceBackup = b
    end
    local main = { "Wrath", "Starfire", "Faerie Fire", "Moonkin Form", "Hurricane", "Entangling Roots", "Hibernate", "Innervate", "Barkskin", "Nature's Grasp" }
    local secondary = { "Moonfire", "Insect Swarm", known["Elune's Light"] and "Elune's Light" or known["Read Leyline"] and "Read Leyline" or "War Stomp", "Dash", "Tranquility", "Rejuvenation", "Regrowth", "Rebirth", "Remove Curse", known["Abolish Poison"] and "Abolish Poison" or "Cure Poison" }
    local macros = { ["Moonfire"] = "DM Moonfire", ["Insect Swarm"] = "DM Swarm", ["Hurricane"] = "DM Hurricane" }
    for g, spells in ipairs({ main, secondary }) do
        for i, spell in ipairs(spells) do
            local action = {}
            if known[spell] then
                local macro = macros[spell]
                if macro and GetMacroIndexByName(macro) > 0 then
                    action = { kind = "macro", name = macro }
                else
                    action = { kind = "spell", id = known[spell] }
                end
            end
            put((g == 1 and 1 or 25) + i - 1, action)
            if g == 1 then put(108 + i, action) end
        end
    end
    syncBalanceControls(true)
    say("Balance bars applied to this spec. /druidui balanceundo restores its previous bars.")
    balanceKeysHelp()
end

local function undoBalance()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(not GetCursorInfo(), "Clear your cursor first.")
    local b = assert(DruidMinimalDB.balanceBackup, "No Balance bar backup exists.")
    assert(activeGroup() == b.group, "Switch to the Balance spec before restoring its bars.")
    for slot, action in pairs(b.actions) do put(slot, action) end
    local group = b.group
    b.group = false
    syncBalanceControls(true)
    b.group = group
    DruidMinimalDB.balanceBackup = nil
    say("Previous Balance-spec bars and controls restored.")
end

local function configureDetails()
    if not (Details and Details.GetAllInstances) then return end
    for id = 1, 2 do
        local instance = Details:GetInstance(id)
        if not instance and Details.CreateInstance then instance = Details:CreateInstance(id) end
        if instance then
            local saved = DruidMinimalDB.backup.details[id]
            if not saved then
                saved = { active = false, position = copy(instance.posicao), libwindow = copy(instance.libwindow) }
                DruidMinimalDB.backup.details[id] = saved
            end
            if not saved.appearance then
                saved.appearance = { row = copy(instance.row_info), title = copy(instance.attribute_text), segment = instance.segmento, attribute = instance.atributo, subattribute = instance.sub_atributo }
            end
            if not instance.ativa then instance:EnableInstance() end
            local row = instance.row_info
            row.font_face, row.font_face_file, row.font_size, row.height = ns.font, ns.fontPath, 14, 22
            row.textL_outline, row.textR_outline = true, true
            if instance.attribute_text then
                instance.attribute_text.text_face, instance.attribute_text.text_size = ns.font, 14
            end
            instance:ChangeSkin()
            instance:SetDisplay(nil, id, 1) -- Damage Done and Healing Done, independently visible.
            instance:RestoreMainWindowPosition({ x = UIParent:GetWidth() / 2 - 150, y = -UIParent:GetHeight() / 2 + (id == 1 and 105 or 270), largura = 280, altura = 138 })
            instance:SaveMainWindowPosition()
        end
    end
end

local function captureAccessibility()
    local b = DruidMinimalDB.backup
    if not b.privateFonts then
        b.privateFonts = {}
        for _, key in ipairs(ns.privateFontKeys) do b.privateFonts[key] = E.private.general[key] end
        b.privateAuras = { enable = E.private.auras.enable, disableBlizzard = E.private.auras.disableBlizzard }
    end
    for name in pairs(ns.cvars) do
        if b.cvars[name] == nil then b.cvars[name] = C_CVar.GetCVar(name) end
    end
end

function ns.Audit()
    local db = DruidMinimalDB
    local audit = { profile = E.data:GetCurrentProfile(), bindings = {}, actions = {}, errors = {}, healKitClicks = copy(HK.cdb.binds), auraTimers = HK.db.auraTimers, layout = HK.db.activeLayout }
    for key, command in pairs(db.expectedBindings or {}) do
        audit.bindings[key] = GetBindingAction(key)
        if audit.bindings[key] ~= command then audit.errors[#audit.errors + 1] = "Binding " .. key end
    end
    for _, slot in ipairs(slots) do
        local kind, id = GetActionInfo(slot)
        audit.actions[slot] = { kind = kind, id = id, name = kind == "macro" and GetMacroInfo(id) or kind == "spell" and C_Spell.GetSpellName(id) or nil }
    end
    if db.backup then
        for key, original in pairs(db.backup.healKitClicks) do
            if db.giftBuffConfigured and db.giftBuffBackup and db.giftBuffBackup[key] then
                original = { kind = "spell", name = "Gift of the Wild" }
            end
            local current = HK.cdb.binds[key]
            if not current or current.kind ~= original.kind or current.name ~= original.name or current.spellID ~= original.spellID then
                audit.errors[#audit.errors + 1] = "HealKit click " .. key
            end
        end
    end
    db.audit = audit
end

local function apply()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(not GetCursorInfo(), "Clear the item or spell on your cursor first.")
    local db = DruidMinimalDB
    assert(not db.balanceBackup, "Use /druidui balanceundo in the Balance spec before reapplying the full layout.")
    if not db.backup then
        assert(not E.data.profiles[ns.profile], "A profile with this name already exists.")
        db.backup = snapshot()
    end
    -- Extend an existing version 1 backup before changing newly managed settings.
    db.backup.chat = db.backup.chat or snapshotChat()
    db.backup.mapOptions = db.backup.mapOptions or { worldMap = E.private.general.worldMap, skin = E.private.skins.blizzard.worldmap }
    for name in pairs(ns.cvars) do
        if db.backup.cvars[name] == nil then db.backup.cvars[name] = C_CVar.GetCVar(name) end
    end
    db.changedKeys = db.changedKeys or {}
    db.state = "applying"
    captureAccessibility()
    ns.PrepareReminderProfile(true)
    configureActions()
    E.data:SetProfile(ns.profile)
    if not db.profileCreated then
        E.data:CopyProfile(db.backup.profile)
        db.profileCreated = true
    end
    ns.ConfigureProfile(E)
    ns.ConfigureAccessibility(E)
    ns.ConfigureHealKit(HK)
    configureClicks()
    configureBindings()
    for name, value in pairs(ns.cvars) do C_CVar.SetCVar(name, value) end
    ns.ConfigureMap(E)
    configureLoot()
    configureDetails()
    ns.StartRuntime(E, HK)
    E:UpdateAll()
    C_Timer.After(1, function()
        if not InCombatLockdown() then configureLoot() end
        ns.ApplyRuntime()
        ns.Audit()
    end)
    db.state = "applied"
    db.version = 3
    fixTravel()
    say("Layout applied: HealKit on the right, Arial text, separate damage/healing meters. /reload to save; /fr for buff reminders.")
end

local function upgradeAccessibility()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    local db = DruidMinimalDB
    captureAccessibility()
    ns.ConfigureAccessibility(E)
    ns.ConfigureHealKit(HK)
    configureDetails()
    for name, value in pairs(ns.cvars) do C_CVar.SetCVar(name, value) end
    ns.StartRuntime(E, HK)
    E:UpdateAll()
    C_Timer.After(1, function() ns.ApplyRuntime(); ns.Audit() end)
    db.version, db.state = 3, "applied"
    fixTravel()
    say("Arial and larger keys applied. HealKit is on the right; objectives hidden; both meters enabled. /reload to save, /fr for reminders.")
end

local function restore()
    assert(not InCombatLockdown(), "Wait until combat ends.")
    assert(not GetCursorInfo(), "Clear your cursor first.")
    local db = DruidMinimalDB
    assert(not db.balanceBackup, "Use /druidui balanceundo in the Balance spec before restoring the full layout.")
    local b = assert(db.backup, "No backup exists.")
    local party = db.partyChatID and _G["ChatFrame" .. db.partyChatID]
    if db.partyChatCreated and party and GetChatWindowInfo(party:GetID()) == "Party" then FCF_Close(party) end
    db.partyChatConfigured, db.partyChatCreated, db.partyChatID = nil, nil, nil
    if ns.RestoreFishing then ns.RestoreFishing(true) end
    if ns.RestoreInventory then ns.RestoreInventory(true) end
    ns.StopRuntime(E, HK)
    db.restoBarsConfigured, db.restoBarsRevision, db.restoBarBackup = nil, nil, nil
    for slot, action in pairs(b.actions) do put(slot, action) end
    for key in pairs(db.changedKeys or {}) do SetBinding(key) end
    for key in pairs(db.changedKeys or {}) do if b.bindings[key] then SetBinding(key, b.bindings[key]) end end
    SaveBindings(2)
    E.data:SetProfile(b.profile)
    local leftID, rightID = E.db.chat.panelSnapLeftID, E.db.chat.panelSnapRightID
    restoreChat(b.chat)
    E.db.chat.panelSnapLeftID, E.db.chat.panelSnapRightID = leftID, rightID
    local CH = E:GetModule("Chat")
    CH.LeftChatWindow = leftID and _G["ChatFrame" .. leftID]
    CH.RightChatWindow = rightID and _G["ChatFrame" .. rightID]
    if b.mapOptions then
        E.private.general.worldMap = b.mapOptions.worldMap
        E.private.skins.blizzard.worldmap = b.mapOptions.skin
    end
    for key, value in pairs(b.privateFonts or {}) do E.private.general[key] = value end
    for key, value in pairs(b.privateAuras or {}) do E.private.auras[key] = value end
    for key in pairs(db.addedClicks or {}) do
        local v = HK.cdb.binds[key]
        if v and v.kind == "spell" and v.name == "Rebirth" then
            HK.cdb.binds[key], HK.cdb.touched[key] = nil, nil
        end
    end
    for k in pairs(HK.db) do HK.db[k] = nil end
    for k, v in pairs(b.healKit) do HK.db[k] = copy(v) end
    HK:PlaceAnchor()
    HK:Layout()
    HK:HideBlizzardFrames()
    HK:UpdateTimerFont()
    HK:RefreshAuras()
    HK:RefreshBuffs()
    HK:ApplyBindings()
    if HK.UpdateMinimapButton then HK:UpdateMinimapButton() end
    for name, value in pairs(b.cvars) do C_CVar.SetCVar(name, value) end
    if Details and Details.GetInstance then
        for id, saved in pairs(b.details) do
            local instance = Details:GetInstance(id)
            if instance then
                if saved.appearance then
                    instance.row_info = copy(saved.appearance.row)
                    instance.attribute_text = copy(saved.appearance.title)
                    instance:ChangeSkin()
                    instance:SetDisplay(saved.appearance.segment, saved.appearance.attribute, saved.appearance.subattribute)
                end
                instance.posicao, instance.libwindow = copy(saved.position), copy(saved.libwindow)
                instance:RestoreMainWindowPosition()
                if saved.active and not instance.ativa then instance:EnableInstance()
                elseif not saved.active and instance.ativa then instance:ShutDown() end
            end
        end
    end
    -- Keep created macros: deleting them could affect actions the player added later.
    db.state = "restored"
    db.expectedBindings = {}
    for key in pairs(db.changedKeys or {}) do db.expectedBindings[key] = b.bindings[key] end
    E:UpdateAll()
    say("Previous profile, actions, controls and HealKit appearance restored. /reload to save.")
end

local function run(fn)
    local ok, err = pcall(fn)
    if not ok then
        DruidMinimalDB.error = tostring(err)
        say(tostring(err) .. " Use /druidui restore if needed.")
    else DruidMinimalDB.error = nil end
end

local function initialize()
    E = ElvUI and ElvUI[1]
    HK = HealKit
    if not (E and E.Initialized and HK and HK.db and HK.cdb) then C_Timer.After(1, initialize); return end
    if E.myclass ~= "DRUID" or E.mynameRealm ~= "Cedric Twigory" then return end
    DruidMinimalDB = DruidMinimalDB or {}
    SLASH_DRUIDMINIMAL1 = "/druidui"
    SlashCmdList.DRUIDMINIMAL = function(message)
        if message == "balance" then run(setupBalance)
        elseif message == "balanceundo" then run(undoBalance)
        elseif message == "restobar" then run(setupRestoBars)
        elseif message == "gift" then run(function() ns.ConfigureGiftBuff(true) end)
        elseif message == "restore" then run(restore)
        elseif message == "apply" then run(apply)
        elseif message == "frames" then run(function()
            assert(not InCombatLockdown(), "Wait until combat ends.")
            ns.ConfigureHealKit(HK)
        end)
        elseif message == "icons" then run(ns.ToggleIcons)
        elseif message == "keys" then
            if DruidMinimalDB.balanceBackup and activeGroup() == DruidMinimalDB.balanceBackup.group then
                balanceKeysHelp()
            else
                say("1 Wrath; 2 Starfire; 3 Moonfire; 4 Swarm/Faerie Fire; 5 Hurricane; Q Roots; E Hibernate; R Tranquility; F Barkskin. Healing and buffs use HealKit clicks.")
            end
            say("Z smart mount/forms; Shift-Z force Travel; scroll up interact; scroll down auctioneer (Shift for banker); Ctrl-scroll zoom. Ctrl-1/2/3/4/5 Bear/Cat/Travel/Aquatic/Moonkin.")
            say("HealKit buffs: Ctrl-middle Gift of the Wild; Ctrl-right Thorns. Hover a HealKit frame to see your other current click bindings.")
        else
            ns.Audit()
            say("State: " .. tostring(DruidMinimalDB.state) .. ". /druidui balance | balanceundo | restobar | gift | keys | frames | icons | apply | restore; /fr for reminders; /ls for layers.")
        end
    end
    frame:RegisterEvent("SPELLS_CHANGED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    if DruidMinimalDB.state == "applied" and (DruidMinimalDB.version or 0) == 2 then
        if InCombatLockdown() then ns.pendingUpgrade = true else run(upgradeAccessibility) end
    elseif not DruidMinimalDB.state or (DruidMinimalDB.state ~= "restored" and (DruidMinimalDB.version or 0) < 3) then
        if InCombatLockdown() then ns.pendingApply = true else run(apply) end
    elseif DruidMinimalDB.state == "applied" then
        run(refreshMacros)
        run(function() ns.StartRuntime(E, HK) end)
        ns.Audit()
    end
    if DruidMinimalDB.state == "applied" then
        run(fixTravel)
        run(configureParty)
        if DruidMinimalDB.restoBarsRevision ~= 1 then run(setupRestoBars) end
    end
    if DruidMinimalDB.balanceBackup then run(syncBalanceControls) end
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and ns.pendingParty then run(configureParty) end
    if event == "PLAYER_REGEN_ENABLED" and ns.pendingRestoBars then run(setupRestoBars) end
    if event == "PLAYER_LOGIN" then C_Timer.After(2, initialize)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" and E and HK then
        C_Timer.After(1, function() run(syncBalanceControls) end)
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pendingBalance then run(syncBalanceControls)
    elseif event == "PLAYER_LOGOUT" and E and HK then ns.Audit()
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pendingApply then ns.pendingApply = nil; run(apply)
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pendingUpgrade then ns.pendingUpgrade = nil; run(upgradeAccessibility)
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pendingTravel then run(fixTravel)
    elseif event == "SPELLS_CHANGED" or (event == "PLAYER_REGEN_ENABLED" and ns.pendingMacros) then
        if DruidMinimalDB and DruidMinimalDB.state == "applied" then run(refreshMacros) end
    end
end)
