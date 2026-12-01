-- FishMate: лагерь рыболова.
-- Ищет в сумках объекты лагеря (по списку названий), даёт защищённые кнопки
-- "поставить" и показывает, сколько ещё действуют их баффы.
-- Названия объектов и баффов в Forever могут отличаться от стандартных -
-- список правится командами /fm camp add|del|list.

local _, ns = ...
local L = ns.L
local db

local function MatchesCamp(name)
    if not name then return false end
    for _, n in ipairs(db.campNames) do
        if name:find(n, 1, true) then return true end
    end
    return false
end

function ns.CampItemsInBags()
    local found, seen = {}, {}
    ns.ForEachBagItem(function(id)
        if seen[id] then return end
        seen[id] = true
        local name = ns.ItemName(id)
        if MatchesCamp(name) then table.insert(found, { id = id, name = name }) end
    end)
    return found
end

function ns.CampBuffs()
    local res = {}
    ns.ForEachBuff(function(name, expiration)
        if MatchesCamp(name) then
            local left = (expiration and expiration > 0) and (expiration - GetTime()) or nil
            table.insert(res, { name = name, left = left })
        end
    end)
    return res
end

-- Кнопки создаёт UI.lua (ns.campButtons); настраиваем их только вне боя
function ns.UpdateCampButtons()
    local buttons = ns.campButtons
    if not buttons then return end
    if InCombatLockdown() then
        ns.campDirty = true
        return
    end
    ns.campDirty = false
    local items = ns.CampItemsInBags()
    for i, btn in ipairs(buttons) do
        local item = items[i]
        if item then
            btn:SetAttribute("type", "item")
            btn:SetAttribute("item", item.name)
            btn:SetText(ns.Truncate(item.name, 12))
            btn:Show()
        else
            btn:SetAttribute("type", nil)
            btn:SetAttribute("item", nil)
            btn:Hide()
        end
    end
end

function ns.CampText()
    local buffs = ns.CampBuffs()
    if #buffs > 0 then
        local parts = {}
        for _, b in ipairs(buffs) do
            table.insert(parts, b.name .. (b.left and (" " .. ns.FormatDuration(b.left)) or ""))
        end
        return L["Лагерь: "] .. table.concat(parts, ", ")
    end
    local items = ns.CampItemsInBags()
    if #items > 0 then
        return ns.modeOn and L["|cffffcc00Лагерь не стоит - поставьте кнопкой ниже|r"]
            or L["Лагерь: объекты в сумках есть"]
    end
    return L["Лагерь: объектов нет (/fm camp add <название>)"]
end

function ns.CampCommand(args)
    local action, name = args:match("^(%S*)%s*(.-)%s*$")
    action = (action or ""):lower()
    if action == "add" and name ~= "" then
        table.insert(db.campNames, name)
        ns.Print(L["добавлено в лагерь: "] .. name)
    elseif (action == "del" or action == "remove") and name ~= "" then
        for i, n in ipairs(db.campNames) do
            if n == name then
                table.remove(db.campNames, i)
                ns.Print(L["удалено из лагеря: "] .. name)
                break
            end
        end
    else
        ns.Print(L["объекты и баффы лагеря: "] .. table.concat(db.campNames, ", "))
        ns.Print(L["/fm camp add <название>, /fm camp del <название>"])
    end
    ns.UpdateCampButtons()
    if ns.RefreshUI then ns.RefreshUI() end
end

ns.OnInit(function() db = ns.db end)
ns.On("BAG_UPDATE_DELAYED", function() ns.UpdateCampButtons() end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if ns.campDirty then ns.UpdateCampButtons() end
end)
