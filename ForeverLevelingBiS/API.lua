local _, ns = ...

-- ForeverLevelingBiS_API: what other addons can read (bag addons and their
-- plugins, leveling guides): IsUpgrade, OnChanged (version 1); GetSpec,
-- GetSpecs, GetWeights, GetStatKeys, ScoreItem, GetGain (version 2); GetHit, GetDefense (version 3);
-- GetSpecLines, UPGRADE_GAIN, and a spec line and options for ScoreItem and GetGain (version 4,
-- asked for by Cufea for the Sorted plugin's off spec columns).
-- Documented for their authors in API.md, which ships in the zip: change it
-- with them. Every function is safe to call at any time (nil before
-- PLAYER_LOGIN, or for an unknown class or spec) and hands out copies. Keep
-- them stable; add new ones and bump `version`.

-- (UPGRADE_GAIN: the least gain the green bag arrow and tooltip box show, Tooltip.lua's UPGRADE.)
local API = { version = 4, UPGRADE_GAIN = ns.Tooltip.UPGRADE }
ForeverLevelingBiS_API = API

-- Internal: BagMarks.lua sets the bag answers and fires the listeners.
local listeners = {}
ns.API = {
    IsUpgrade = function() return false end,
    -- Runs every listener (each one's errors reported, without stopping the others).
    Fire = function()
        for _, func in ipairs(listeners) do xpcall(func, geterrorhandler()) end
    end,
}

local function Copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

-- The item ID and link for an item link or ID. With an ID, items missing from
-- Data/Items.lua (vendor gear, world drops) get their plain link from the
-- game, which ns.LinkItem reads their stats from: nil until it has loaded.
local function ItemArgs(link)
    if type(link) == "string" then return tonumber(link:match("item:(%d+)")), link end
    if type(link) ~= "number" then return nil end
    if ns.Items[link] then return link end
    local Info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, itemLink = Info(link)
    return link, itemLink
end

-- Spec line `line` (GetSpecLines' numbers: Tooltip.lua's Tip.SpecLines) as
-- the profile it scores with: nil or 1, the main spec; nil for any other value
-- that isn't a line now.
local function LineProfile(line)
    local p = ns.GetPlayer()
    if line == nil or line == 1 then return p end
    if type(line) ~= "number" then return nil end
    return (ns.Tooltip.SpecLines(p))[line]
end

function API.IsUpgrade(link) return ns.API.IsUpgrade(link) end

function API.OnChanged(func)
    if type(func) == "function" then listeners[#listeners + 1] = func end
end

function API.GetSpec()
    if not ns.charDB then return nil end
    local p = ns.GetPlayer()
    return p.spec, ns.WeightSetup(p), p.classFile
end

function API.GetSpecs(classFile)
    local specs = ns.Specs[classFile]
    return specs and Copy(specs) or nil
end

function API.GetWeights(classFile, spec, level, setup)
    if not ns.charDB then return nil end
    local p = ns.GetPlayer()
    classFile = classFile or p.classFile
    spec = spec or (classFile == p.classFile and p.spec) or (ns.Specs[classFile] and ns.Specs[classFile][1])
    if not (spec and ns.IsSpec(classFile, spec)) then return nil end
    level = math.max(1, math.min(tonumber(level) or p.level, ns.MAX_LEVEL))
    if not setup and classFile == p.classFile and spec == p.spec then setup = ns.WeightSetup(p) end
    local stats, source, profile = ns.GetWeights(classFile, spec, level, setup)
    if not stats then return nil end
    local out = Copy(stats)
    -- (% crit and hit as the scoring uses them: placeholder weights scale them with level)
    out.critPct = ns.CritPctWeight(classFile, spec, level, setup)
    out.hitPct = ns.HitPctWeight(classFile, spec, level, setup)
    local over = ns.HitPctOverWeight(classFile, spec, level, setup)
    out.hitPctOver = over ~= 0 and over or nil
    local info = { profile = profile ~= nil }
    -- The hit caps hitPct and hitPctOver are priced against (Hit.lua), first reached first.
    local kinds = ns.HitCapKinds(classFile, spec, level, setup)
    if kinds then
        if kinds.dropped then out.hitPctOver = nil end -- (no dual wield for a dual wielder's spec: nothing past its one cap)
        info.hitCaps = {}
        for i, kind in ipairs(kinds) do info.hitCaps[i] = { kind = kind, cap = ns.HIT_CAPS[kind] } end
    end
    if profile then
        info.source = profile.name
        local _, from = ns.WeightBracket(profile.brackets, level)
        info.fromLevel, info.toLevel = from, ns.MAX_LEVEL
        for _, b in ipairs(profile.brackets) do
            if b.upTo >= level then info.toLevel = math.min(b.upTo, ns.MAX_LEVEL) break end
        end
    else
        info.source = ns.Weights[classFile][spec].source
        info.fromLevel, info.toLevel = ns.DefaultWeightRange(classFile, spec, level, setup)
    end
    return out, info
end

function API.GetStatKeys()
    local out = {}
    for _, s in ipairs(ns.WeightStats) do out[#out + 1] = { key = s.key, label = s.label } end
    for _, s in ipairs(ns.SpeedStats) do out[#out + 1] = { key = s.key .. "Ref", label = s.key .. "Ref" } end
    return out
end

-- The player's spec lines, as item tooltips score them: the main spec first,
-- then the off specs that score (Settings' greyed-out ones left out).
function API.GetSpecLines()
    if not ns.charDB then return nil end
    local Tip = ns.Tooltip
    local lines, entries = Tip.SpecLines(ns.GetPlayer())
    local labels = Tip.LineLabels(lines)
    local out = {}
    for i, lp in ipairs(lines) do
        local setup = ns.WeightSetup(lp)
        local prof = ns.WeightProfiles.Resolve(lp.classFile, lp.spec, setup, lp.weights)
        local compare = lp.compare or Tip.Compare(lp.spec)
        out[i] = {
            spec = lp.spec,
            setup = setup,
            weights = prof and prof.name or ns.Weights[lp.classFile][lp.spec].source,
            compare = type(compare) == "number" and "set" or compare, -- (a set's ID is no use to others)
            talents = Tip.LinkedTalents(entries[i]),
            label = labels[i],
        }
    end
    return out
end

function API.ScoreItem(link, offHand, line)
    local id, itemLink = ItemArgs(link)
    if not (id and ns.charDB) then return nil end
    local p = LineProfile(line)
    if not p then return nil end
    local item = ns.LinkItem(id, itemLink)
    if not item then
        local Cached = C_Item and C_Item.IsItemDataCachedByID
        return nil, Cached ~= nil and not Cached(id)
    end
    if not item.slot then return nil end
    local score = ns.SlotScorer(p)
    if not score then return nil end
    return score(item, offHand and "offhand" or nil)
end

function API.GetHit()
    if not ns.charDB then return nil end
    local p = ns.GetPlayer()
    local standing = ns.HitStanding(p, ns.GetEquipped(nil))
    if not standing then return nil end
    local out = {}
    for i, s in ipairs(standing) do out[i] = Copy(s) end
    return out
end

-- The player's defense against the raid-boss crit cap, for a tank main spec
-- where caps count: { defense, cap }; else nil.
function API.GetDefense()
    if not ns.charDB then return nil end
    local d = ns.DefenseStanding(ns.GetPlayer(), ns.GetEquipped(nil))
    return d and Copy(d) or nil
end

-- `opts.carried`: the item is a copy in the player's bags or bank (as the bag
-- arrows judge them: Tooltip.lua's Held); `opts.later`: the gain of gear the
-- player can wear only later instead (the blue bag arrow's, Tip.LaterGain).
function API.GetGain(link, line, opts)
    local id, itemLink = ItemArgs(link)
    if not (id and ns.charDB) then return nil end
    local p = LineProfile(line)
    if not p then return nil end
    if type(opts) ~= "table" then opts = {} end
    return ns.Tooltip.Gain(id, itemLink, p, opts.carried and "carried" or nil, opts.later == true)
end
