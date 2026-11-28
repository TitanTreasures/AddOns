local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
-- v2 (1.0.0): the trainer-window companion became a spell planner; v1 keys are dropped.
FT.CURRENT_DB_VERSION = 2
FT.defaults = {
    dbVersion = 2,
    debug = false,
    settings = {
        chatReminders = true,
        collapsed = { KNOWN = true, IGNORED = true },
    },
    characters = {},
}
function FT.Copy(source)
    local out = {}
    for key, value in pairs(source) do out[key] = type(value) == "table" and FT.Copy(value) or value end
    return out
end
function FT.IsFinite(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end
