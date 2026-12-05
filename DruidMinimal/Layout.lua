local _, ns = ...

ns.profile = "Druid Minimal - PvE"
ns.keys = { "1", "2", "3", "4", "5", "Q", "E", "R", "F" }
ns.cvars = { nameplateShowFriends = "1", nameplateShowEnemies = "1", countdownForCooldowns = "1", questLogOpen = "0", miniWorldMap = "1", nameplateShowOnlyNameForFriendlyPlayerUnits = "0", nameplateShowFriendlyNPCs = "1" }

function ns.ConfigureProfile(E)
    local p = E.db
    local ab = p.actionbar
    for _, id in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 13, 14, 15 }) do
        local b = ab["bar" .. id]
        if b then
            b.enabled = id == 1 or id == 6
            if b.enabled then
                b.buttons = id == 6 and 8 or 9
                b.buttonsPerRow = b.buttons
                b.buttonSize = id == 6 and 26 or 36
                b.buttonHeight = b.buttonSize
                b.buttonSpacing = 3
                b.backdrop = false
                b.mouseover = id == 6
                b.alpha = 1
                b.showGrid = true
                b.hotkeytext = true
                b.macrotext = false
                b.hotkeyFontSize = 16
                b.visibility = "[petbattle] hide; show"
            end
        end
    end
    ab.lockActionBars = true
    ab.stanceBar.enabled = true
    ab.stanceBar.mouseover = true
    ab.stanceBar.buttonSize = 24
    ab.stanceBar.buttonHeight = 24
    ab.stanceBar.buttonSpacing = 3
    ab.stanceBar.backdrop = false
    ab.barPet.buttonSize = 26
    ab.barPet.buttonHeight = 26
    ab.barPet.buttonsPerRow = 10
    ab.barPet.backdrop = false
    -- Keep ElvUI's vehicle, possession, cat, bear and stealth paging intact.
    -- Page 10 receives the same damage buttons as caster form for Moonkin.

    local u = p.unitframe.units
    for _, name in ipairs({ "player", "target", "focus", "targettarget", "boss" }) do
        local f = u[name]
        if f then
            local small = name == "focus" or name == "targettarget"
            f.width = small and 150 or name == "boss" and 180 or 220
            f.height = small and 28 or 42
            f.infoPanel.enable = false
            f.portrait.enable = false
            f.power.height = small and 4 or 7
            f.power.attachTextTo = "Power"
            f.power.text_format = name == "player" and "[power:current]" or ""
            f.health.attachTextTo = "Health"
            f.health.position = "RIGHT"
            f.health.text_format = small and "[health:current:shortvalue]" or "[health:current:shortvalue] | [perhp]%"
            f.name.attachTextTo = "Health"
            f.name.position = "LEFT"
            f.name.text_format = "[name:short]"
            if f.aurabar then f.aurabar.enable = false end
            if f.castbar then
                f.castbar.width = name == "player" and 300 or f.width
                f.castbar.height = 18
                f.castbar.insideInfoPanel = false
                f.castbar.iconSize = 18
            end
        end
    end
    u.player.power.text_format = "[power:current]"
    u.player.RestIcon.enable = false
    u.player.CombatIcon.enable = false
    u.player.buffs.enable = false -- Buffs are already shown beside the minimap.
    for _, name in ipairs({ "party", "raid1", "raid2", "raid3", "raidpet", "tank", "assist" }) do
        if u[name] then u[name].enable = false end
    end
    for _, name in ipairs({ "ENEMY_NPC", "ENEMY_PLAYER" }) do
        local n = p.nameplates.units[name]
        if n then
            n.portrait.enable = false
            n.debuffs.enable = true
            -- Use ElvUI's native player-aura filter, including combat-safe timers.
            if n.debuffs.filterLists and n.debuffs.filterLists.group1 then
                local g = n.debuffs.filterLists.group1
                g.enable = true
                g.filter = "HARMFUL||PLAYER"
            end
        end
    end

    p.general.minimap.size = 160
    p.general.bottomPanel = false
    p.general.topPanel = false
    p.general.objectiveFrameHeight = 300
    p.general.objectiveFrameAutoHide = false
    p.auras.buffs.size = 28
    p.auras.debuffs.size = 32
    p.chat.panelWidth = 566
    p.chat.panelHeight = 180
    p.chat.panelWidthRight = 566
    p.chat.panelHeightRight = 112
    p.chat.separateSizes = true
    p.chat.fadeChatToggles = true
    p.RightChatPanelFaded = false
    p.databars.experience.width = 348
    p.databars.experience.height = 4
    p.databars.reputation.enable = false
    p.databars.threat.width = 220
    p.databars.threat.height = 6
    local movers = {
        ElvAB_1 = "BOTTOM,ElvUIParent,BOTTOM,0,68",
        ElvAB_3 = "BOTTOM,ElvUIParent,BOTTOM,0,108",
        ElvAB_6 = "BOTTOM,ElvUIParent,BOTTOM,0,36",
        ShiftAB = "BOTTOM,ElvUIParent,BOTTOM,0,154",
        ElvUF_PlayerMover = "BOTTOM,ElvUIParent,BOTTOM,-292,174",
        ElvUF_TargetMover = "BOTTOM,ElvUIParent,BOTTOM,292,174",
        ElvUF_TargetTargetMover = "BOTTOM,ElvUIParent,BOTTOM,327,138",
        ElvUF_FocusMover = "BOTTOM,ElvUIParent,BOTTOM,-327,138",
        ElvUF_PlayerCastbarMover = "BOTTOM,ElvUIParent,BOTTOM,0,222",
        ElvUF_TargetCastbarMover = "BOTTOM,ElvUIParent,BOTTOM,292,151",
        ElvUF_FocusCastbarMover = "BOTTOM,ElvUIParent,BOTTOM,-327,117",
        ElvUF_BossMover = "RIGHT,ElvUIParent,RIGHT,-55,50",
        LeftChatMover = "BOTTOMLEFT,ElvUIParent,BOTTOMLEFT,4,4",
        RightChatMover = "BOTTOMLEFT,ElvUIParent,BOTTOMLEFT,4,212",
        ExperienceBarMover = "BOTTOM,ElvUIParent,BOTTOM,0,25",
        MinimapMover = "TOPRIGHT,ElvUIParent,TOPRIGHT,-8,-8",
        ObjectiveFrameMover = "TOPRIGHT,ElvUIParent,TOPRIGHT,-75,-230",
        PetAB = "BOTTOM,ElvUIParent,BOTTOM,0,270",
    }
    for name, position in pairs(movers) do p.movers[name] = position end
end

function ns.ConfigureHealKit(HK)
    local db = HK.db
    HK:SetPerGroup(true)
    for _, name in ipairs(HK.LAYOUT_NAMES) do
        local l = db.layouts[name]
        local party = name == "party" or name == "solo"
        l.frameScale = 100
        l.width = party and 140 or 96
        l.height = party and 54 or 48
        l.spacing = 3
        l.manaHeight = 6
        l.iconSize = 22
        l.dispelSize = 22
        l.fontSize = 0
        l.trimBrightness = 0
        l.healthText = "both"
        l.namePosition = "top"
        l.nameColor = "white"
        l.classColors = true
        l.rangeFade = 35
        l.barOpacity = 100
        l.oocFade = 0
        l.keepBlizzard = false
        l.showFrames = "always"
        l.petFrames = "party"
        l.groupDirection = "columns"
        l.groupsAcross = party and 1 or name == "raid10" and 2 or name == "raid20" and 4 or 8
        l.growFrom = "TOPLEFT"
        l.sortBy = "group"
        l.aggroGlow = 15
        l.dispelGlow = 20
        l.targetGlow = 5
        l.roleIconSize = 12
        l.leaderIconSize = 10
        l.classIconSize = 0
        l.missingSize = 10
        l.point = { "TOPLEFT", "CENTER", party and 275 or 195, party and 105 or 210 }
    end
    db.auraTimers = true
    db.buffHelper = false -- Forever Reminder supplies the separate out-of-combat reminders.
    db.targetFrame = "above"
    db.targetFriends = true
    db.unitTooltip = "ooc"
    db.bindingCard = "auto"
    -- Copy the selected layout without UseLayout saving the old flat settings over it.
    local current = HK:CurrentLayout()
    for _, k in ipairs(HK.LAYOUT_KEYS) do
        local v = db.layouts[current][k]
        db[k] = type(v) == "table" and { unpack(v) } or v
    end
    db.activeLayout = current
    HK:PlaceAnchor()
    HK:HideBlizzardFrames()
    HK:Layout()
    HK:UpdateTimerFont()
    HK:RefreshAuras()
    HK:RefreshBuffs()
    if ns.HealKitFonts then ns.HealKitFonts() end
end

function ns.ConfigureFriendlyNameplates(E)
    local p = E.db
    p.nameplates.showFriendlyCombat = "DISABLED"
    p.nameplates.visibility.showOnlyNames = false
    p.nameplates.visibility.friendly.npcs = true
    p.nameplates.enviromentConditions.friendlyEnabled = false
    for _, key in ipairs({ "FRIENDLY_PLAYER", "FRIENDLY_NPC" }) do
        local unit = p.nameplates.units[key]
        if unit then
            unit.enable = true
            unit.nameOnly = false
            unit.health.enable = true
        end
    end
end

function ns.ConfigureAccessibility(E)
    local p = E.db
    ns.ApplyFonts(E)
    p.general.objectiveFrameAutoHide = false
    ns.ConfigureFriendlyNameplates(E)
    E.private.auras.enable, E.private.auras.disableBlizzard = true, true
    p.unitframe.units.player.buffs.enable = false
    p.unitframe.units.player.debuffs.enable = false
    p.auras.buffs.size = 30
    p.auras.debuffs.size = 36
    p.auras.debuffs.growthDirection = "RIGHT_UP"
    p.auras.debuffs.wrapAfter = 8
    p.auras.debuffs.maxWraps = 2
    p.movers.DebuffsMover = "BOTTOMLEFT,ElvUF_PlayerMover,TOPLEFT,0,14"
end

function ns.ConfigureMap(E)
    -- Leatrix already provides the thin map frame. Avoid a second skin/coordinate layer.
    if LeaMapsDB and LeaMapsDB.SimpleMapFrame == "On" then
        E.private.general.worldMap = false
        E.private.skins.blizzard.worldmap = false
    end
    if WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.SetDisplayState then
        WorldMapFrame:SetDisplayState(2) -- Native minimized map without its quest sidebar.
    end
end
