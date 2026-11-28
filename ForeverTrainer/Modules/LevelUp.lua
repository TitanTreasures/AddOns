local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ Chat reminders: once after login, and on each level-up that unlocks
spells. Counts only; the planner window holds the detail. ]]
local L, SpellAPI = FT.L, FT.SpellAPI
local module = { order = 20 }
FT.LevelUp = module

-- The spellbook is not complete at PLAYER_LOGIN; give it a few seconds.
local LOGIN_DELAY = 8

function module:Enable()
    if not self.loginScheduled then
        self.loginScheduled = true
        FT.API.After(LOGIN_DELAY, function() FT:SafeCall(module, "AnnounceLogin") end)
    end
    return true
end

function module:AnnounceLogin()
    if self.failed or not FT.db.settings.chatReminders or not FT.PlannerModule.enabled then return end
    local now = FT.PlannerModule:Build(nil, "").summary.NOW
    if now.count == 1 then
        FT:Print(L.loginOne:format(SpellAPI.FormatMoney(now.cost)))
    elseif now.count > 1 then
        FT:Print(L.loginMany:format(now.count, SpellAPI.FormatMoney(now.cost)))
    end
end

function module:OnEvent(event, level)
    if event ~= "PLAYER_LEVEL_UP" or not FT.db.settings.chatReminders or not FT.PlannerModule.enabled then return end
    level = tonumber(FT.API.Public(level))
    if not level then return end
    local count, cost = FT.Planner.UnlockedAt(FT.PlannerModule:Build(level, ""), level)
    if count == 1 then
        FT:Print(L.levelUpOne:format(level, SpellAPI.FormatMoney(cost)))
    elseif count > 1 then
        FT:Print(L.levelUpMany:format(level, count, SpellAPI.FormatMoney(cost)))
    end
end
