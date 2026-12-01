-- FishMate: удобство во время рыбалки.
-- * Перед забросом закрывает окно торговца или диалог NPC (вызывается из PreClick кнопки заброса).
-- * Напоминает звуком, если удочка давно не заброшена.
-- * Прячет панели интерфейса на время рыбалки (прозрачность 0; в бою возвращает).
-- Защита от двойного нажатия и скрытие табличек/имён - в Mode.lua.
-- Только символы ASCII и кириллица.

local _, ns = ...
local L = ns.L
local D = ns.D
local db

---------------------------------------------------------------------------
-- Закрыть окна NPC перед забросом
---------------------------------------------------------------------------

function ns.CloseNpcWindows()
    if not db or not db.closeNpc or not ns.modeOn then return end
    local closed = false
    if MerchantFrame and MerchantFrame:IsShown() and CloseMerchant then
        CloseMerchant()
        closed = true
    end
    if GossipFrame and GossipFrame:IsShown() then
        if C_GossipInfo and C_GossipInfo.CloseGossip then
            C_GossipInfo.CloseGossip()
        elseif CloseGossip then
            CloseGossip()
        end
        closed = true
    end
    -- новый API взаимодействия с NPC (если он есть в клиенте)
    local api = C_PlayerInteractionManager
    local kinds = Enum and Enum.PlayerInteractionType
    if api and api.IsInteractingWithNpcOfType and api.ClearInteraction and kinds then
        for _, kind in ipairs({ "Merchant", "Gossip" }) do
            local k = kinds[kind]
            if k and api.IsInteractingWithNpcOfType(k) then
                pcall(api.ClearInteraction, k)
                closed = true
            end
        end
    end
    if closed then D("закрыл окно NPC перед забросом") end
end

---------------------------------------------------------------------------
-- Напоминание о перезабросе
---------------------------------------------------------------------------

local reminded = false

ns.OnTick(function()
    local delay = db.recastRemind or 0
    if delay <= 0 or not ns.modeOn or ns.castStartedAt or InCombatLockdown() then
        if ns.castStartedAt then reminded = false end
        return
    end
    if not ns.IsPoleEquipped() or (GetNumLootItems and GetNumLootItems() > 0) then return end
    local since = GetTime() - (ns.lastChannelEnd or ns.lastCast or GetTime())
    if since >= delay and not reminded then
        reminded = true
        if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175) end
        if UIErrorsFrame and UIErrorsFrame.AddMessage then
            UIErrorsFrame:AddMessage(L["FishMate: пора забрасывать"], 0.4, 0.8, 1)
        end
    end
end)

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit == "player" then reminded = false end
end)

---------------------------------------------------------------------------
-- Спрятать панели интерфейса (прозрачность, а не скрытие: так можно и в бою)
---------------------------------------------------------------------------

local UI_FRAMES = {
    "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarLeft", "MultiBarRight", "StanceBar", "StanceBarFrame", "PetActionBar",
    "PetActionBarFrame", "ObjectiveTrackerFrame", "QuestWatchFrame", "BuffFrame",
    "MicroButtonAndBagsBar", "MainMenuBarArtFrame",
}
local hidden = {}

local function HideUI()
    if not db.hideUI then return end
    for _, name in ipairs(UI_FRAMES) do
        local f = _G[name]
        if f and f.SetAlpha and f.GetAlpha and not hidden[name] then
            hidden[name] = f:GetAlpha()
            pcall(f.SetAlpha, f, 0)
        end
    end
end

local function RestoreUI()
    for name, alpha in pairs(hidden) do
        local f = _G[name]
        if f then pcall(f.SetAlpha, f, alpha or 1) end
    end
    wipe(hidden)
end
ns.RestoreHiddenUI = RestoreUI

function ns.ApplyHideUISetting()
    if ns.modeOn and db.hideUI and not InCombatLockdown() then HideUI() else RestoreUI() end
end

ns.OnModeChange(function(on)
    if on then HideUI() else RestoreUI() end
end)

-- в бою интерфейс нужен - возвращаем; после боя снова прячем
ns.On("PLAYER_REGEN_DISABLED", function() RestoreUI() end)
ns.On("PLAYER_REGEN_ENABLED", function() if ns.modeOn then HideUI() end end)
ns.On("PLAYER_LOGOUT", function() RestoreUI() end)

ns.OnInit(function() db = ns.db end)
