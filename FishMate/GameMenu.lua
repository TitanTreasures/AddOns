-- FishMate: как открыть аддон без мыши - ящик аддонов у миникарты и сочетание на геймпаде.
local _, ns = ...
local L = ns.L
local db

-- Что открыть по кнопке: с контроллером - панель с управлением крестовиной
-- (а если кнопки рыбалки ещё не назначены - мастер), без контроллера - просто панель
function ns.OpenFromGameMenu()
    if ns.PadActive and ns.PadActive() then
        if ns.modeOn then
            -- во время рыбалки меню не листается: подсказываем, как выйти
            ns.Print(L["идёт рыбалка. Выйти: "] .. (db.padExitKey and ns.KeyName(db.padExitKey) or "-"))
            return
        end
        if ns.NavMenu then ns.NavMenu() end
        if not ns.PadKeysReady() and ns.navActive then ns.TogglePadSetup(true) end
        return
    end
    if ns.panel and not ns.panel:IsShown() and ns.TogglePanel then ns.TogglePanel() end
end

---------------------------------------------------------------------------
-- Ящик аддонов у миникарты (addon compartment). В интерфейсе для геймпада WoW Forever
-- это штатный путь к аддонам: круговое главное меню игры аддоны не показывает.
---------------------------------------------------------------------------
function FishMate_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then
        if ns.ToggleSettings then ns.ToggleSettings() end
    else
        ns.OpenFromGameMenu()
    end
end
function FishMate_OnAddonCompartmentEnter(_, menuItem)
    GameTooltip:SetOwner(menuItem or UIParent, "ANCHOR_LEFT")
    GameTooltip:SetText("FishMate")
    GameTooltip:AddLine(L["ЛКМ / A: панель FishMate. ПКМ: настройки."], 1, 1, 1, true)
    GameTooltip:Show()
end
function FishMate_OnAddonCompartmentLeave() GameTooltip:Hide() end

ns.OnInit(function() db = ns.db end)
