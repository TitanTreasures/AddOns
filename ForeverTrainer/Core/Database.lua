local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(target[key]) ~= type(value) then target[key] = type(value) == "table" and FT.Copy(value) or value
        elseif type(value) == "table" then ApplyDefaults(target[key], value) end
    end
end

local function ValidPosition(position)
    return type(position) == "table" and type(position[1]) == "string" and type(position[2]) == "string"
        and FT.IsFinite(position[3]) and FT.IsFinite(position[4])
end

local function Migrate(db)
    local version = tonumber(db.dbVersion) or 1
    if version < 2 then
        -- v1 stored trainer snapshots, reminders and history: nothing carries over.
        db.history, db.lastProbe = nil, nil
        db.characters = {}
        if type(db.settings) == "table" then
            for key in pairs(db.settings) do
                if FT.defaults.settings[key] == nil then db.settings[key] = nil end
            end
        end
    end
end

function FT:InitDatabase()
    if type(ForeverTrainerDB) ~= "table" then
        if ForeverTrainerDB ~= nil then self:Warn("invalid database root; starting fresh") end
        ForeverTrainerDB = {}
    end
    local db = ForeverTrainerDB
    Migrate(db)
    ApplyDefaults(db, self.defaults)
    db.dbVersion = self.CURRENT_DB_VERSION
    if db.settings.position ~= nil and not ValidPosition(db.settings.position) then db.settings.position = nil end
    for key, collapsed in pairs(db.settings.collapsed) do
        if type(key) ~= "string" or collapsed ~= true then db.settings.collapsed[key] = nil end
    end
    for guid, character in pairs(db.characters) do
        if type(guid) ~= "string" or type(character) ~= "table" then db.characters[guid] = nil
        elseif type(character.ignored) ~= "table" then character.ignored = {} end
    end
    self.db = db
end

function FT:GetCharacter(guid)
    if not self.db or type(guid) ~= "string" then return nil end
    local character = self.db.characters[guid]
    if type(character) ~= "table" then
        character = { ignored = {} }
        self.db.characters[guid] = character
    end
    return character
end

function FT:ResetSettings()
    if not self.db then return end
    self.db.settings = self.Copy(self.defaults.settings)
    self.db.debug = false
    if self.PlannerModule and self.PlannerModule.enabled then self.PlannerModule:ResetPosition() end
    if self.Options and self.Options.RefreshOptions then self.Options:RefreshOptions() end
end
