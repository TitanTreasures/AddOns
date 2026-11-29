local _, ns = ...
ns.font = "Arial"
ns.fontPath = "Interface\\AddOns\\DruidMinimal\\Media\\Arial.ttf"
ns.privateFontKeys = {
    "dmgfont", "namefont", "chatBubbleFont", "chatBubbleFontSize", "chatBubbleFontOutline",
    "nameplateFont", "nameplateFontSize", "nameplateFontOutline", "nameplateLargeFont",
    "nameplateLargeFontSize", "nameplateLargeFontOutline", "replaceBlizzFonts", "replaceNameFont",
    "replaceCombatFont", "replaceBubbleFont", "replaceNameplateFont", "blizzardFontSize", "noFontScale",
}
local media = LibStub("LibSharedMedia-3.0", true)
if media then media:Register("font", ns.font, ns.fontPath) end

local function fonts(t, seen)
    if seen[t] then return end
    seen[t] = true
    for key, value in pairs(t) do
        if type(value) == "table" then
            fonts(value, seen)
        elseif type(key) == "string" then
            if type(value) == "string" then
                if key == "font" or key:match("Font$") then t[key] = ns.font
                elseif key == "fontStyle" or key:match("FontOutline$") or key == "fontOutline" then t[key] = "OUTLINE" end
            elseif type(value) == "number" and value > 0 and (key == "fontSize" or key:match("FontSize$")) then
                t[key] = math.max(value, key == "hotkeyFontSize" and 16 or 14)
            end
        end
    end
end

function ns.ApplyFonts(E)
    local p, v = E.db, E.private.general
    p.general.font, p.general.fontSize, p.general.fontStyle = ns.font, 14, "OUTLINE"
    -- Materialize ElvUI's font settings through its own media workflow first.
    if E.GeneralMedia_ApplyToAll then E:GeneralMedia_ApplyToAll() end
    fonts(p, {})
    p.unitframe.font, p.unitframe.fontSize = ns.font, 14
    p.chat.font, p.chat.fontSize = ns.font, 14
    p.chat.tabFont, p.chat.tabFontSize = ns.font, 14
    for _, setting in pairs(p.general.fonts or {}) do
        setting.font = ns.font
        setting.size = math.max(setting.size or 14, 14)
        setting.enable = true
    end
    for name, b in pairs(p.actionbar) do
        if type(b) == "table" and (name:match("^bar%d+$") or name == "barPet" or name == "stanceBar") then
            b.hotkeyFont, b.hotkeyFontSize, b.hotkeyFontOutline = ns.font, 16, "OUTLINE"
        end
    end
    v.dmgfont, v.namefont, v.chatBubbleFont = ns.font, ns.font, ns.font
    v.nameplateFont, v.nameplateLargeFont = ns.font, ns.font
    v.chatBubbleFontSize, v.nameplateFontSize, v.nameplateLargeFontSize = 14, 14, 16
    v.chatBubbleFontOutline, v.nameplateFontOutline, v.nameplateLargeFontOutline = "OUTLINE", "OUTLINE", "OUTLINE"
    v.replaceBlizzFonts, v.replaceNameFont, v.replaceCombatFont = true, true, true
    v.replaceBubbleFont, v.replaceNameplateFont = true, true
    v.blizzardFontSize, v.noFontScale = false, false
    E:UpdateMedia()
    if E.UpdateBlizzardFonts then E:UpdateBlizzardFonts() end
    if E.UpdateBlizzardSpecialFonts then E:UpdateBlizzardSpecialFonts() end
end

function ns.HealKitFonts()
    if not DruidMinimalDB or DruidMinimalDB.state == "restored" then return end
    for _, name in ipairs({ "HealKitTimerFont", "HealKitCountFont", "HealKitDebuffTimerFont", "HealKitDebuffCountFont" }) do
        local font = _G[name]
        if font then font:SetFont(ns.fontPath, 13, "OUTLINE") end
    end
end
