local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

local frame = CreateFrame("Frame")
FT.eventFrame, FT.eventErrors = frame, {}
local EVENTS = {
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_MONEY",
    "LEARNED_SPELL_IN_SKILL_LINE", "SPELLS_CHANGED", "SPELL_DATA_LOAD_RESULT",
}
local MODULES = {
    { "Planner", FT.PlannerModule }, { "LevelUp", FT.LevelUp }, { "SpellBookTab", FT.SpellBookTabModule },
    { "Slash", FT.Slash }, { "Options", FT.Options },
}
for _, item in ipairs(MODULES) do FT:RegisterModule(item[1], item[2]) end

function FT:HandleEvent(event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon ~= self.name then return end
        self:InitDatabase()
        self.API.UnregisterEvent(frame, "ADDON_LOADED")
        return
    end
    if event == "PLAYER_LOGIN" then
        local detected, detectError = pcall(self.API.DetectClient, self.API)
        if not detected then self:Warn("API detection failed: " .. tostring(detectError)) end
        self:ApplyModules(true)
        if self.Options then self:SafeCall(self.Options, "Setup") end
        self:Print(self.L.ready:format("v" .. self.version))
        return
    end
    self:Dispatch(event, ...)
end

frame:SetScript("OnEvent", function(_, event, ...) FT:HandleEvent(event, ...) end)
for _, event in ipairs(EVENTS) do
    local registered, reason = FT.API.RegisterEvent(frame, event)
    if not registered then FT.eventErrors[event] = reason end
end
