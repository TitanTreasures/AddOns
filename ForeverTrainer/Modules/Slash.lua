local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

local L = FT.L
local module = { order = 80 }
FT.Slash = module

local function words(message)
    local command, argument = tostring(message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    return (command or ""):lower(), (argument or ""):lower()
end

function module:Run(message)
    local command, argument = words(message)
    local planner = FT.PlannerModule
    if command == "" or command == "toggle" then planner:Toggle()
    elseif command == "show" then planner:Show()
    elseif command == "hide" then planner:Hide()
    elseif command == "help" then FT:Print(L.slashHelp)
    elseif command == "options" or command == "settings" then
        local opened, reason = FT.Options:Open()
        if not opened then FT:Print(reason) end
    elseif command == "status" then FT:DumpState()
    elseif command == "probe" then FT:RunProbe()
    elseif command == "debug" then FT:SetDebug(argument == "on" or (argument == "" and not FT:IsDebug()))
    elseif command == "reset" then FT:ResetSettings(); FT:Print(L.settingsReset)
    else FT:Print(L.unknownCommand .. " " .. L.slashHelp) end
end

-- Globals the client calls by name: the slash command and the addon
-- compartment entry declared in the TOC (## AddonCompartmentFunc).
function module:Enable()
    _G.SLASH_FOREVERTRAINER1, _G.SLASH_FOREVERTRAINER2 = "/ft", "/forevertrainer"
    _G.SlashCmdList = _G.SlashCmdList or {}
    _G.SlashCmdList.FOREVERTRAINER = function(message) module:Run(message) end
    _G.ForeverTrainer_OnAddonCompartmentClick = function()
        if FT.PlannerModule.enabled then FT.PlannerModule:Toggle() end
    end
    _G.ForeverTrainer_OnAddonCompartmentEnter = function(_, button)
        local lines = { { L.compartmentHint, 1, 1, 1, true } }
        if FT.PlannerModule.enabled then
            local now = FT.PlannerModule:Build(nil, "").summary.NOW
            table.insert(lines, 1, { L.summaryNow:format(now.count, FT.SpellAPI.FormatMoney(now.cost)), 0.3, 1, 0.4 })
        end
        FT.SpellAPI.ShowTextTooltip(button, L.title, lines)
    end
    _G.ForeverTrainer_OnAddonCompartmentLeave = function(_, button) FT.SpellAPI.HideTooltip(button) end
    return true
end

function module:Disable()
    if _G.SlashCmdList then _G.SlashCmdList.FOREVERTRAINER = nil end
end
