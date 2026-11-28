local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ A side tab on the spellbook that opens the planner next to it. The tab
looks selected while the planner is open. ]]
local L = FT.L
local module = { order = 30 }
FT.SpellBookTabModule = module

-- Used by Forever's own Camelot ProfessionsBook; see tests/check_api.py.
local ICON = "Interface\\Icons\\INV_Scroll_04"

function module:Enable()
    if not self.waiting and not self.tab then
        self.waiting = true
        FT.SpellBook.WhenLoaded(function() FT:SafeCall(module, "Attach") end)
    end
    return true
end

function module:Disable()
    if self.tab then self.tab:Hide() end
end

function module:Attach()
    self.waiting = false
    if self.tab then return end
    local tab, reason = FT.SpellBook.CreateTab({
        icon = ICON,
        tooltipTitle = L.title,
        tooltipLines = function() return self:TooltipLines() end,
        onClick = function(button)
            if self.enabled and FT.PlannerModule.enabled then FT.PlannerModule:Toggle({ nextTo = button }) end
        end,
    })
    if not tab then
        FT:Debug("spellbook tab not created: " .. tostring(reason))
        return
    end
    self.tab = tab
    self:Sync()
end

function module:TooltipLines()
    local lines = {}
    if FT.PlannerModule.enabled then
        local now = FT.PlannerModule:Build(nil, "").summary.NOW
        lines[1] = { L.summaryNow:format(now.count, FT.SpellAPI.FormatMoney(now.cost)), 0.3, 1, 0.4 }
    end
    lines[#lines + 1] = { L.compartmentHint, 1, 1, 1, true }
    return lines
end

function module:Sync()
    if self.tab then FT.SpellBook.SetTabChecked(self.tab, FT.PlannerFrame:IsShown()) end
end
