local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ /ft probe: what no offline layer can see. It checks the planner's spell
ids against this client (DoesSpellExist), counts what the spellbook reports
as learned, and saves the report to ForeverTrainerDB.lastProbe so a tester can
paste it from WTF/Account/<account>/SavedVariables/ForeverTrainer.lua after a
/reload, without reading any Lua. ]]

function FT:DumpState()
    self:Print("version " .. self.version .. ", client " .. tostring(self.API.clientFlavor)
        .. " " .. tostring(self.API.version) .. " (" .. tostring(self.API.tocversion) .. ")")
    for _, key in ipairs(self.API.FLAGS) do self:Print(key .. "=" .. tostring(self.API[key])) end
    for _, key in ipairs(self.moduleOrder) do
        local status, reason = self:ModuleStatus(key)
        self:Print("module " .. key .. "=" .. status .. (reason and (" (" .. reason .. ")") or ""))
    end
    for event, reason in pairs(self.eventErrors or {}) do self:Print("event " .. event .. " refused: " .. reason) end
end

function FT:RunProbe()
    local lines = {}
    local function out(text)
        lines[#lines + 1] = text
        self:Print(text)
    end
    local API, SpellAPI = self.API, self.SpellAPI
    out("version " .. self.version .. ", client " .. tostring(API.clientFlavor) .. " " .. tostring(API.version)
        .. " (" .. tostring(API.tocversion) .. "), locale " .. API.GetLocale())
    local flags = {}
    for _, key in ipairs(API.FLAGS) do flags[#flags + 1] = key .. "=" .. tostring(API[key]) end
    out(table.concat(flags, " "))
    for _, key in ipairs(self.moduleOrder) do
        local status, reason = self:ModuleStatus(key)
        if status ~= "enabled" then out("module " .. key .. "=" .. status .. (reason and (" (" .. reason .. ")") or "")) end
    end

    local planner = self.PlannerModule
    local player = planner.player or {}
    out(("player class=%s race=%s faction=%s level=%s"):format(tostring(player.classToken), tostring(player.raceId),
        tostring(player.faction), tostring(SpellAPI.GetLevel())))
    local spells = planner.spells or {}
    local unknownToClient, unanswered, uncached, learned = {}, 0, 0, 0
    for _, spell in ipairs(spells) do
        local exists = SpellAPI.SpellExists(spell.id)
        if exists == false then unknownToClient[#unknownToClient + 1] = spell.id
        elseif exists == nil then unanswered = unanswered + 1 end
        if not SpellAPI.IsSpellDataCached(spell.id) then uncached = uncached + 1 end
        if SpellAPI.IsKnown(spell.id) then learned = learned + 1 end
    end
    out(("data: %d spells for this character, %d reported learned, %d not cached, %d missing on this client, %d unanswered")
        :format(#spells, learned, uncached, #unknownToClient, unanswered))
    if #unknownToClient > 0 then
        out("missing ids: " .. table.concat(unknownToClient, " ", 1, math.min(#unknownToClient, 40)))
    end
    if planner.enabled then
        local result = planner:Build(nil, "")
        local parts = {}
        for _, section in ipairs(result.sections) do
            parts[#parts + 1] = section.key .. "=" .. section.count .. "/" .. section.cost .. "c"
        end
        out("plan at level " .. result.level .. ": " .. table.concat(parts, " "))
    end
    if self.db then
        self.db.lastProbe = { version = self.version, lines = lines }
        out("saved to ForeverTrainerDB.lastProbe; /reload to write it to disk")
    end
end
