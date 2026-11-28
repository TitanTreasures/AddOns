local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end

--[[ Glue between the game and the planner: reads the character once at login,
asks the client to load spell names, rebuilds the plan on spellbook, level and
money events (debounced, and only while the window is open), and answers the
window's clicks. Read-only: it never buys, casts or targets. ]]
local L, SpellAPI, Planner, UI = FT.L, FT.SpellAPI, FT.Planner, FT.PlannerFrame
local module = { order = 10, query = "", pending = {} }
FT.PlannerModule = module

-- The spellbook tab sits 60 px below the book's top; open level with the book.
local SPELLBOOK_TAB_RISE = 60

local function NameOf(spellId)
    local name = SpellAPI.GetSpellName(spellId)
    if not name then return nil end
    return FT.Format.StripRankNumeral(name, SpellAPI.GetSpellSubtext(spellId))
end

local function FullName(spellId)
    local name = NameOf(spellId)
    if not name then return L.unnamed:format(spellId) end
    local rank = SpellAPI.GetSpellSubtext(spellId)
    return rank and (name .. " (" .. rank .. ")") or name
end

function module:Enable()
    local player = SpellAPI.GetPlayer()
    self.player = player
    self.classData = player.classToken and FT.Data.classes[player.classToken] or nil
    self.spells = Planner.Spells(self.classData, player.faction, player.raceId)
    self:RequestNames()
    UI.handlers = {
        Shown = function()
            self:RequestNames()
            self:Refresh()
            self:SyncTab()
        end,
        Hidden = function() self:SyncTab() end,
        Search = function(text) self:SetQuery(text) end,
        Moved = function(point, relativePoint, x, y)
            if point and relativePoint and FT.IsFinite(x) and FT.IsFinite(y) then
                FT.db.settings.position = { point, relativePoint, x, y }
            end
        end,
        EnterRow = function(row) self:ShowTooltip(row) end,
        ClickRow = function(row, button) self:Click(row, button) end,
    }
    return true
end

function module:Disable()
    if UI.frame then UI.frame:Hide() end
end

function module:RequestNames()
    for _, spell in ipairs(self.spells or {}) do
        if not SpellAPI.RequestSpellData(spell.id) then self.pending[spell.id] = true end
    end
end

function module:Level()
    return math.max(SpellAPI.GetLevel() or 1, self.eventLevel or 0)
end

function module:Character()
    return FT:GetCharacter(self.player and self.player.guid) or { ignored = {} }
end

-- level/query default to the character's level and no search.
function module:Build(level, query)
    return Planner.Build(self.spells or {}, {
        level = level or self:Level(),
        isKnown = SpellAPI.IsKnown,
        overrides = self.classData and self.classData.overrides,
        ignored = self:Character().ignored,
        nameOf = NameOf,
        rankOf = SpellAPI.GetSpellSubtext,
        rankLabel = function(rank) return L.rank:format(rank) end,
        query = query,
    })
end

function module:Refresh()
    if not UI:IsShown() then return end
    UI:Render({
        result = self:Build(nil, self.query),
        collapsed = FT.db.settings.collapsed,
        money = SpellAPI.GetMoney(),
        player = self.player,
        query = self.query,
        hasData = self.classData ~= nil,
    })
end

function module:ScheduleRefresh()
    if self.scheduled or not UI:IsShown() then return end
    self.scheduled = true
    FT.API.After(0.2, function()
        self.scheduled = false
        self:Refresh()
    end)
end

--[[ options (all optional):
  nextTo  one of our frames to open beside, when the player never moved the window
  strata  "DIALOG" to sit above the Settings panel ]]
function module:Show(options)
    options = options or {}
    UI:Create(self.player and self.player.classToken)
    if not UI:IsShown() then
        local position = FT.db.settings.position
        if position or not (options.nextTo and UI:PlaceNextTo(options.nextTo, SPELLBOOK_TAB_RISE)) then
            UI:SetPosition(position)
        end
    end
    UI:SetStrata(options.strata)
    UI.frame:Show()
end

function module:Hide()
    if UI.frame then UI.frame:Hide() end
end

function module:Toggle(options)
    if UI:IsShown() then self:Hide() else self:Show(options) end
end

function module:SyncTab()
    local tab = FT.SpellBookTabModule
    if tab and tab.enabled then FT:SafeCall(tab, "Sync") end
end

function module:ResetPosition()
    FT.db.settings.position = nil
    UI:SetPosition(nil)
end

function module:SetQuery(text)
    local query = tostring(text or ""):lower():match("^%s*(.-)%s*$")
    if query == self.query then return end
    self.query = query
    UI:ScrollToTop()
    self:Refresh()
end

function module:ToggleIgnored(spellId)
    local ignored = self:Character().ignored
    ignored[spellId] = not ignored[spellId] or nil
    self:Refresh()
end

function module:ClearIgnored()
    local character = self:Character()
    for spellId in pairs(character.ignored) do character.ignored[spellId] = nil end
    self:Refresh()
end

function module:Click(row, button)
    if row.kind == "header" and row.section then
        local collapsed = FT.db.settings.collapsed
        collapsed[row.section.key] = not collapsed[row.section.key] or nil
        self:Refresh()
    elseif row.kind == "spell" and row.entry then
        if button == "LeftButton" and SpellAPI.IsShiftKeyDown() then
            SpellAPI.InsertSpellLink(row.entry.id)
        elseif button == "RightButton" and row.entry.status ~= "KNOWN" then
            SpellAPI.HideTooltip(row)
            self:ToggleIgnored(row.entry.id)
        end
    end
end

local STATUS_LINE = {
    NOW = function() return { L.ttNow, 0.3, 1, 0.4 } end,
    LEVEL = function(entry) return { L.ttLevel:format(entry.level), 1, 0.45, 0.35 } end,
    TALENT = function(entry) return { L.ttTalent:format(FullName(entry.talentId)), 0.78, 0.6, 1, true } end,
    IGNORED = function() return { L.ttIgnored, 0.85, 0.78, 0.45, true } end,
    KNOWN = function() return { L.ttKnown, 0.6, 0.6, 0.6 } end,
    PREVIOUS = function(entry)
        local names = {}
        for _, spellId in ipairs(entry.missing or {}) do names[#names + 1] = FullName(spellId) end
        return { L.ttPrevious:format(table.concat(names, ", ")), 1, 0.62, 0.15, true }
    end,
}

function module:ShowTooltip(row)
    local entry = row.entry
    if row.kind ~= "spell" or not entry then return end
    -- names of talents and outside prerequisites load on first hover
    if entry.talentId then SpellAPI.RequestSpellData(entry.talentId) end
    for _, spellId in ipairs(entry.missing or {}) do SpellAPI.RequestSpellData(spellId) end
    local lines = { false, STATUS_LINE[entry.status](entry) }
    for _, skill in ipairs(entry.skills or {}) do
        local skillName = L.skillNames[skill.skill] or ("#" .. tostring(skill.skill))
        lines[#lines + 1] = { L.ttSkill:format(skillName, skill.level or 0), 1, 0.82, 0 }
    end
    lines[#lines + 1] = { L.ttCost:format(SpellAPI.FormatMoney(entry.cost)), 1, 1, 1 }
    if entry.unreleased then lines[#lines + 1] = { L.ttUnreleased, 0.6, 0.6, 0.6, true } end
    lines[#lines + 1] = false
    if not entry.unreleased then lines[#lines + 1] = { L.ttHintLink, 0.5, 0.5, 0.5 } end
    if entry.status ~= "KNOWN" then
        lines[#lines + 1] = { entry.status == "IGNORED" and L.ttHintUnignore or L.ttHintIgnore, 0.5, 0.5, 0.5 }
    end
    if entry.unreleased then
        table.remove(lines, 1)
        SpellAPI.ShowTextTooltip(row, entry.rank and (entry.name .. " (" .. entry.rank .. ")") or entry.name, lines)
    else
        SpellAPI.ShowSpellTooltip(row, entry.id, lines)
    end
end

function module:OnEvent(event, ...)
    if event == "SPELL_DATA_LOAD_RESULT" then
        local spellId = FT.API.Public((...))
        if spellId and self.pending[spellId] then
            self.pending[spellId] = nil
            self:ScheduleRefresh()
        end
    elseif event == "PLAYER_LEVEL_UP" then
        local level = tonumber(FT.API.Public((...)))
        if level then self.eventLevel = level end
        self:ScheduleRefresh()
    elseif event == "LEARNED_SPELL_IN_SKILL_LINE" or event == "SPELLS_CHANGED" or event == "PLAYER_MONEY" then
        self:ScheduleRefresh()
    end
end
