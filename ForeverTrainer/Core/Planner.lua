local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ Pure planning logic. It never calls the game: everything the client knows
(level, learned spells, names) arrives through `ctx`, so tests drive it with
plain tables. Statuses, in priority order:
  KNOWN     learned, or deduced learned (see ResolveKnown)
  IGNORED   hidden by the player
  TALENT    needs a talent the character does not have
  LEVEL     required level above the character's (one section per level)
  NOW       trainable now
  PREVIOUS  level reached, but a previous rank is still missing ]]
local Planner = {}
FT.Planner = Planner

Planner.ORDER = { NOW = 1, PREVIOUS = 2, LEVEL = 3, TALENT = 4, IGNORED = 5, KNOWN = 6 }

local function racesMatch(spell, raceId)
    if spell.race == nil and spell.races == nil then return true end
    if raceId == nil then return false end
    if spell.race == raceId then return true end
    for _, race in ipairs(spell.races or {}) do
        if race == raceId then return true end
    end
    return false
end

-- Flattens a registered class into the spells this character can ever train.
function Planner.Spells(classData, faction, raceId)
    local spells = {}
    if type(classData) ~= "table" or type(classData.spellsByLevel) ~= "table" then return spells end
    for level, list in pairs(classData.spellsByLevel) do
        for _, spell in ipairs(list) do
            if (spell.faction == nil or spell.faction == faction) and racesMatch(spell, raceId) then
                spells[#spells + 1] = {
                    id = spell.id, level = level, cost = spell.cost, requiredIds = spell.requiredIds,
                    talentId = spell.requiredTalentId, skills = spell.skills,
                    fallbackName = spell.name, fallbackIcon = spell.icon, fallbackRank = spell.rank,
                }
            end
        end
    end
    table.sort(spells, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.id < b.id
    end)
    return spells
end

local function memo(isKnown)
    local cache = {}
    return function(id)
        local value = cache[id]
        if value == nil then
            value = isKnown(id) == true
            cache[id] = value
        end
        return value
    end
end

--[[ A spell counts as learned when the client says so, or when it can be
deduced: nobody holds rank 3 without having trained ranks 1 and 2, so the
prerequisites of a learned spell are learned too, and in a chain of ranks that
replace each other every rank below a learned one is. This keeps lower ranks
out of "to learn" even when the client stops reporting them. ]]
function Planner.ResolveKnown(spells, overrides, isKnown)
    local known, byId = {}, {}
    for _, spell in ipairs(spells) do
        byId[spell.id] = spell
        if isKnown(spell.id) then known[spell.id] = true end
    end
    for _, chain in ipairs(overrides or {}) do
        local highest = 0
        for index, id in ipairs(chain) do
            if known[id] or isKnown(id) then highest = index end
        end
        for index = 1, highest do known[chain[index]] = true end
    end
    local changed = true
    while changed do
        changed = false
        for _, spell in ipairs(spells) do
            if known[spell.id] and spell.requiredIds then
                for _, required in ipairs(spell.requiredIds) do
                    if byId[required] and not known[required] then
                        known[required] = true
                        changed = true
                    end
                end
            end
        end
    end
    return known
end

local function matches(entry, query)
    if query == nil or query == "" then return true end
    local text = ((entry.name or "") .. " " .. (entry.rank or "")):lower()
    return text:find(query, 1, true) ~= nil
end

local UNNAMED = "\255"

local function byLevelThenName(a, b)
    if a.level ~= b.level then return a.level < b.level end
    local an, bn = a.name or UNNAMED, b.name or UNNAMED
    if an ~= bn then return an < bn end
    return a.id < b.id
end

local function byNameThenLevel(a, b)
    local an, bn = a.name or UNNAMED, b.name or UNNAMED
    if an ~= bn then return an < bn end
    if a.level ~= b.level then return a.level < b.level end
    return a.id < b.id
end

local function bucket()
    return { count = 0, cost = 0 }
end

local function add(target, entry)
    target.count = target.count + 1
    target.cost = target.cost + (entry.cost or 0)
end

--[[ ctx = { level, isKnown(id), ignored = { [id] = true }, overrides,
             nameOf(id), rankOf(id), rankLabel(number), query (lower case) }
Returns { level, sections, summary, pending }. Section totals follow the
search; the summary never does, so the header always tells the truth. ]]
function Planner.Build(spells, ctx)
    ctx = ctx or {}
    local level = ctx.level or 1
    local isKnown = memo(ctx.isKnown or function() return false end)
    local known = Planner.ResolveKnown(spells, ctx.overrides, isKnown)
    local ignored = ctx.ignored or {}
    local function learned(id) return known[id] or isKnown(id) end

    local summary = {
        NOW = bucket(), PREVIOUS = bucket(), TALENT = bucket(), IGNORED = bucket(), KNOWN = bucket(),
        levels = {},
    }
    local sections, byKey, pending = {}, {}, 0
    for _, spell in ipairs(spells) do
        local status, missing
        if known[spell.id] then
            status = "KNOWN"
        elseif ignored[spell.id] then
            status = "IGNORED"
        elseif spell.talentId and not learned(spell.talentId) then
            status = "TALENT"
        elseif spell.level > level then
            status = "LEVEL"
        else
            for _, required in ipairs(spell.requiredIds or {}) do
                if not learned(required) then
                    missing = missing or {}
                    missing[#missing + 1] = required
                end
            end
            status = missing and "PREVIOUS" or "NOW"
        end

        local entry = {
            id = spell.id, level = spell.level, cost = spell.cost, status = status, missing = missing,
            talentId = spell.talentId, skills = spell.skills,
            name = ctx.nameOf and ctx.nameOf(spell.id) or nil,
            rank = ctx.rankOf and ctx.rankOf(spell.id) or nil,
            icon = spell.fallbackIcon,
        }
        -- a spell announced before the client knows its id
        if entry.name == nil and spell.fallbackName then
            entry.name, entry.unreleased = spell.fallbackName, true
            if spell.fallbackRank and ctx.rankLabel then entry.rank = ctx.rankLabel(spell.fallbackRank) end
        end
        if entry.name == nil then pending = pending + 1 end

        if status == "LEVEL" then
            summary.levels[spell.level] = summary.levels[spell.level] or bucket()
            add(summary.levels[spell.level], entry)
        else
            add(summary[status], entry)
        end

        if matches(entry, ctx.query) then
            local key = status == "LEVEL" and ("L" .. spell.level) or status
            local section = byKey[key]
            if not section then
                section = { key = key, status = status, entries = {}, count = 0, cost = 0 }
                if status == "LEVEL" then section.level = spell.level end
                byKey[key] = section
                sections[#sections + 1] = section
            end
            section.entries[#section.entries + 1] = entry
            add(section, entry)
        end
    end

    table.sort(sections, function(a, b)
        local ao, bo = Planner.ORDER[a.status], Planner.ORDER[b.status]
        if ao ~= bo then return ao < bo end
        return (a.level or 0) < (b.level or 0)
    end)
    for _, section in ipairs(sections) do
        local grouped = section.status == "TALENT" or section.status == "IGNORED" or section.status == "KNOWN"
        table.sort(section.entries, grouped and byNameThenLevel or byLevelThenName)
    end

    local nextLevel
    for spellLevel in pairs(summary.levels) do
        if nextLevel == nil or spellLevel < nextLevel then nextLevel = spellLevel end
    end
    if nextLevel then
        summary.next = summary.levels[nextLevel]
        summary.next.level = nextLevel
    end
    return { level = level, sections = sections, summary = summary, pending = pending }
end

-- Spells whose required level is exactly `level` and that are trainable at it.
function Planner.UnlockedAt(result, level)
    local count, cost = 0, 0
    for _, section in ipairs(result.sections) do
        if section.status == "NOW" or section.status == "PREVIOUS" then
            for _, entry in ipairs(section.entries) do
                if entry.level == level then
                    count = count + 1
                    cost = cost + (entry.cost or 0)
                end
            end
        end
    end
    return count, cost
end
