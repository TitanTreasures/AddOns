-- Your own macros on a click slot: picked by name from the game's macro list, run on
-- the frame you click, and explained line by line in the slot's tooltip.
--
-- Aiming: a plain "/cast Heal" would land on your target, so every /cast, /use, /castsequence and
-- /castrandom clause with no unit of its own gets the frame's unit ("/cast [@party2] Heal"). A frame
-- keeps its unit for life, so this stays right mid-fight (mouseover can fall back to you or your
-- target on Forever). Left as written:
-- clauses that name a unit, gear and bag slots (/use 13), spells that only land on you (no range)
-- and every other command.
--
-- Commands are matched through the game's own alias lists (SLASH_CAST1, SLASH_CAST2... for the
-- player's language), so a French /lancer is a /cast; the English names below are only a fallback.
local _, HK = ...
local L = HK.L

local COMMANDS = {
  CAST = { "/cast", "/spell" }, USE = { "/use" }, CASTSEQUENCE = { "/castsequence" },
  CASTRANDOM = { "/castrandom" }, STOPCASTING = { "/stopcasting" }, STOPMACRO = { "/stopmacro" },
  CANCELAURA = { "/cancelaura" }, CANCELFORM = { "/cancelform" }, DISMOUNT = { "/dismount" },
  STOPSPELLTARGET = { "/stopspelltarget" }, CANCELQUEUEDSPELL = { "/cancelqueuedspell" },
  TARGET = { "/target", "/tar" }, TARGET_EXACT = { "/targetexact" }, CLEARTARGET = { "/cleartarget" },
  TARGET_LAST_TARGET = { "/targetlasttarget" }, ASSIST = { "/assist" }, FOCUS = { "/focus" },
  CLEARFOCUS = { "/clearfocus" }, STARTATTACK = { "/startattack" }, STOPATTACK = { "/stopattack" },
  PET_ATTACK = { "/petattack" }, EQUIP = { "/equip", "/eq" }, EQUIP_TO_SLOT = { "/equipslot" },
  CLICK = { "/click" }, SCRIPT = { "/run", "/script" }, CONSOLE = { "/console" },
  SAY = { "/say", "/s" }, YELL = { "/yell", "/y", "/shout", "/sh" }, PARTY = { "/party", "/p" },
  RAID = { "/raid", "/ra" }, RAID_WARNING = { "/raidwarning", "/rw" }, GUILD = { "/guild", "/g" },
  EMOTE = { "/emote", "/em", "/e", "/me" }, WHISPER = { "/whisper", "/w", "/tell", "/t" },
}
-- the commands that take [conditions] (chat lines don't: their text is said as typed)
local OPTIONS = {
  CAST = true, USE = true, CASTSEQUENCE = true, CASTRANDOM = true, STOPCASTING = true, STOPMACRO = true,
  CANCELAURA = true, CANCELFORM = true, DISMOUNT = true, TARGET = true, TARGET_EXACT = true,
  CLEARTARGET = true, TARGET_LAST_TARGET = true, ASSIST = true, FOCUS = true, CLEARFOCUS = true,
  STARTATTACK = true, STOPATTACK = true, PET_ATTACK = true, EQUIP = true, EQUIP_TO_SLOT = true, CLICK = true,
  STOPSPELLTARGET = true, CANCELQUEUEDSPELL = true,
}
-- their conditions about "it" (help, dead...) would test your target: they get the frame's unit too
-- ("/stopmacro [dead]" before a heal stops on a dead frame, not on a dead target)
local CHECKS = { STOPMACRO = true, STOPCASTING = true }
local ABOUT_UNIT = { help = true, harm = true, dead = true, exists = true }
local AIMED = { CAST = true, USE = true, CASTSEQUENCE = true, CASTRANDOM = true }

local byAlias
local function commandOf(word)
  if not byAlias then
    byAlias = {}
    for key, english in pairs(COMMANDS) do
      for _, a in ipairs(english) do byAlias[a:lower()] = key end
      local i = 1
      while type(_G["SLASH_" .. key .. i]) == "string" do
        byAlias[_G["SLASH_" .. key .. i]:lower()] = key
        i = i + 1
      end
    end
  end
  return byAlias[word:lower()]
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local ACCENTS = { ["É"] = "é", ["È"] = "è", ["Ê"] = "ê", ["À"] = "à", ["Ç"] = "ç", ["Ü"] = "ü", ["Ö"] = "ö", ["Ä"] = "ä" }
local function lowerFirst(s)
  for up, low in pairs(ACCENTS) do
    if s:sub(1, #up) == up then return low .. s:sub(#up + 1) end
  end
  return (s:gsub("^%u", string.lower))
end

-- "[a,b][c] x; [d] y" -> { { groups = { { "a", "b" }, { "c" } }, arg = "x" }, { groups = { { "d" } }, arg = "y" } }
local function parseClauses(text)
  local list = {}
  for part in (text .. ";"):gmatch("(.-);") do
    local rest, groups = trim(part), {}
    while true do
      local inner, after = rest:match("^%[(.-)%]%s*(.*)$")
      if not inner then break end
      local conds = {}
      for c in inner:gmatch("[^,]+") do
        c = trim(c)
        if c ~= "" then conds[#conds + 1] = c end
      end
      groups[#groups + 1] = conds
      rest = after
    end
    list[#list + 1] = { groups = groups, arg = rest }
  end
  return list
end

local function clauseText(c)
  local groups = {}
  for i, g in ipairs(c.groups) do groups[i] = "[" .. table.concat(g, ",") .. "]" end
  local text = table.concat(groups) -- ("[a][b]", the game's own spelling)
  if c.arg ~= "" then text = (text ~= "" and text .. " " or "") .. c.arg end
  return text
end

-- a condition that names a unit ("@player", "target=focus"), or nil
local function unitOf(cond)
  return cond:match("^@(.+)$") or cond:lower():match("^target%s*=%s*(.+)$")
end
local function aboutUnit(g)
  for _, cond in ipairs(g) do
    if ABOUT_UNIT[cond:lower():gsub("^no", "")] then return true end
  end
end
local function groupUnit(g)
  for _, cond in ipairs(g) do
    local u = unitOf(cond)
    if u then return u end
  end
end

-- the spell a /cast or /use argument names ("!Renew", "Heal(Rank 2)"), if it's a spell you know
local function spellInfo(arg)
  local name = arg:gsub("^!", "")
  local info = C_Spell.GetSpellInfo(name)
  if not info then info = C_Spell.GetSpellInfo((name:gsub("%s*%(.-%)%s*$", ""))) end
  -- (a spell you don't know yet, by its ID: the store shot's level 60 macro on a younger priest)
  if not info and HK.showcaseBinds and HK.SPELL_IDS and HK.SPELL_IDS[name] then info = C_Spell.GetSpellInfo(HK.SPELL_IDS[name]) end
  return info, name
end
-- lands only on you (Inner Fire, Nature's Swiftness, Prayer of Healing): the game gives it no range
local function selfOnly(arg)
  local info = spellInfo(arg)
  return info and (info.maxRange or 0) == 0
end

-- reads a macro once: each line with its command and clauses, which clauses HealKit aims at the
-- frame, and the text the frame runs ({UNIT} stands for the frame's unit)
local function analyse(body)
  local lines = {}
  for raw in (body .. "\n"):gmatch("(.-)\r?\n") do
    local line = { raw = raw, run = raw }
    local word, args = trim(raw):match("^(/%S+)%s*(.*)$")
    line.key = word and commandOf(word)
    line.word, line.args = word, args
    if line.key and OPTIONS[line.key] then
      line.clauses = parseClauses(args or "")
      local changed = false
      for _, c in ipairs(line.clauses) do
        local single = line.key == "CAST" or line.key == "USE"
        local aim = AIMED[line.key] and c.arg ~= "" and not (single and (c.arg:find("^%d") or selfOnly(c.arg)))
        if CHECKS[line.key] then
          for _, g in ipairs(c.groups) do
            if not groupUnit(g) and aboutUnit(g) then
              g[#g + 1] = "@{UNIT}"
              changed = true
            end
          end
        elseif aim then
          if #c.groups == 0 then
            c.groups = { { "@{UNIT}" } }
            c.aimed, changed = true, true
          else
            for _, g in ipairs(c.groups) do
              if not groupUnit(g) then
                g[#g + 1] = "@{UNIT}"
                c.aimed, changed = true, true
              end
            end
          end
        end
      end
      if changed then
        local parts = {}
        for i, c in ipairs(line.clauses) do parts[i] = clauseText(c) end
        line.run = word .. " " .. table.concat(parts, "; ")
      end
    end
    lines[#lines + 1] = line
  end
  return lines
end

-- the store shot's macro (screenshot mode, Showcase.lua): read and explained like a real one, so the
-- picture never depends on the macros of whoever takes it
HK.SHOWCASE_MACROS = { ["Emergency"] = "#showtooltip Flash Heal\n/stopcasting\n/cast Inner Focus\n/cast Flash Heal" }
function HK:MacroInfo(name)
  local body = self.showcaseBinds and self.SHOWCASE_MACROS[name]
  if body then
    local info = C_Spell.GetSpellInfo(self.SPELL_IDS["Flash Heal"])
    return name, info and info.iconID or 134400, body
  end
  return GetMacroInfo(name)
end

HK.macroLastBody = {} -- (each bound macro's text when last read: a rename is found by it)
local function linesOf(name)
  local _, _, body = HK:MacroInfo(name)
  if not body then return nil end
  HK.macroLastBody[name] = body
  return analyse(body)
end

-- the text the frame runs, its unit filled in
function HK:MacroText(name, unit)
  local lines = linesOf(name)
  if not lines then return nil end
  local out = {}
  for i, l in ipairs(lines) do out[i] = (l.run:gsub("{UNIT}", unit)) end
  return table.concat(out, "\n")
end

-- a macro's icon; the question mark means "whatever it casts", so the spell it would cast now
function HK:MacroIcon(name)
  local _, icon = self:MacroInfo(name)
  if icon == 134400 and GetMacroSpell then
    local id = GetMacroSpell(name)
    local info = id and C_Spell.GetSpellInfo(id)
    if info then return info.iconID end
  end
  return icon or 134400
end

-- In words ---------------------------------------------------------------------------------------

local function unitWords(u)
  u = u:lower()
  if u == "{unit}" or u == "mouseover" then return L["the player you click"], true end
  if u == "player" then return L["you"] end
  if u == "target" then return L["your target"] end
  if u == "targettarget" then return L["your target's target"] end
  if u == "focus" then return L["your focus"] end
  if u == "pet" then return L["your pet"] end
  local n = u:match("^party(%d)$")
  if n then return L["party member %s"]:format(n) end
  n = u:match("^raid(%d+)$")
  if n then return L["raid member %s"]:format(n) end
  return u
end

-- modifier names as the Healing tab's column headers spell them (Option on a Mac; the game's own
-- SHIFT_KEY_TEXT is in capitals)
local function modName(key)
  for _, col in ipairs(HK.MODS or {}) do
    if col.prefix == key .. "-" then return col.label end
  end
  return key:sub(1, 1):upper() .. key:sub(2)
end
local function modWords(list)
  local names = {}
  for k in (list or "shift/ctrl/alt"):gmatch("[^/]+") do
    names[#names + 1] = modName((k:lower():gsub("^[lr](%a+)$", "%1")))
  end
  return table.concat(names, L[" or "])
end

-- a condition in words ("" = nothing to say), or nil when HealKit doesn't know it (the line then
-- shows it as written); a second value says it can't happen from this slot: "enemy" or "button".
-- aimed: the group goes to the frame you click (a friend who's there); btn: the slot's mouse button
-- (nil for hover keys, which send their own virtual buttons)
local function condWords(cond, aimed, btn, held)
  local word, value = cond:match("^(%a+):?(.*)$")
  if not word then return nil end
  local name = word:lower()
  local neg = name:sub(1, 2) == "no" and name ~= "nodead" and true or false
  if name == "nodead" then neg = true end
  if neg then name = name:sub(3) end
  if value == "" then value = nil end
  if name == "help" then
    if aimed then return "", neg and "enemy" or nil end
    return neg and L["if it's not a friend"] or L["if it's a friend"]
  end
  if name == "harm" then
    if aimed then return "", (not neg) and "enemy" or nil end
    return neg and L["if it's not an enemy"] or L["if it's an enemy"]
  end
  if name == "exists" then
    if aimed then return "", neg and "enemy" or nil end
    return neg and L["if there's no one"] or L["if there's someone"]
  end
  if name == "dead" then
    -- (on a frame's unit, say whose: "they" reads as nobody in particular)
    if aimed then return neg and L["if the player you click is alive"] or L["if the player you click is dead"] end
    return neg and L["if they're alive"] or L["if they're dead"]
  end
  if name == "combat" then return neg and L["out of combat"] or L["in combat"] end
  if name == "mod" or name == "modifier" then
    -- the slot's column already picks the modifier (Shift + click runs the Shift column), so on a
    -- known slot this is always or never true ([mod:shift] in a No key slot never fires)
    if held then
      local hit = false
      if value then
        -- (held: the slot's keys, "shift" or "alt-shift" for a combo column)
        for k in value:gmatch("[^/]+") do
          local key = k:lower():gsub("^[lr](%a+)$", "%1")
          if ("-" .. held .. "-"):find("-" .. key .. "-", 1, true) then hit = true end
        end
      else
        hit = held ~= ""
      end
      if neg then hit = not hit end
      return "", (not hit) and "modifier" or nil, modWords(value)
    end
    return neg and L["without %s"]:format(modWords(value)) or L["while you hold %s"]:format(modWords(value))
  end
  if name == "mounted" then return neg and L["when not mounted"] or L["while mounted"] end
  if name == "stealth" then return neg and L["when not stealthed"] or L["while stealthed"] end
  if name == "swimming" then return neg and L["when not swimming"] or L["while swimming"] end
  if name == "indoors" then return neg and L["outdoors"] or L["indoors"] end
  if name == "outdoors" then return neg and L["indoors"] or L["outdoors"] end
  if name == "channeling" then return neg and L["when not channeling"] or L["while channeling"] end
  if name == "group" then
    if value == "raid" then return neg and L["when not in a raid"] or L["in a raid"] end
    if value == "party" then return neg and L["when not in a party"] or L["in a party"] end
    return neg and L["when you're solo"] or L["in a group"]
  end
  if name == "form" or name == "stance" then
    if value then return neg and L["not in form %s"]:format(value) or L["in form %s"]:format(value) end
    return neg and L["out of any form"] or L["in a form"]
  end
  if name == "pet" then return neg and L["without a pet out"] or L["with a pet out"] end
  if name == "known" and value then return neg and L["if you don't know %s"]:format(value) or L["if you know %s"]:format(value) end
  if name == "btn" or name == "button" then
    -- the game passes the button that ran the macro: this slot's, or a hover key's own name
    local hit = false
    for b in (value or "1"):gmatch("[^/]+") do if btn and tonumber(b) == btn then hit = true end end
    if neg then hit = not hit end
    return "", (not hit) and "button" or nil
  end
  return nil
end

-- one [..] group in words: who it lands on (nil = the game's default), whether that's the player you
-- click, the "when" text ("" = always), and why it can't happen from this slot (or nil)
local function groupWords(g, btn, held)
  local aimed = groupUnit(g) == "{UNIT}"
  local who, green, whens, never, neverKeys = nil, false, {}, nil, nil
  for _, cond in ipairs(g) do
    local u = unitOf(cond)
    if u then
      who, green = unitWords(u)
    else
      local w, no, keys = condWords(cond, aimed, btn, held)
      if w == nil then w = L["if [%s]"]:format(cond) end -- (a condition HealKit can't put in words)
      if w ~= "" then whens[#whens + 1] = w end
      if no and not never then never, neverKeys = no, keys end
    end
  end
  return who, green, table.concat(whens, L[" and "]), never, neverKeys
end
local slotWords
local SLOT_GLOBALS = { "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT",
  "LEGSSLOT", "FEETSLOT", "WRISTSLOT", "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT",
  "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT" }
local function gearWords(arg)
  local bag, slot = arg:match("^(%d+)%s+(%d+)$")
  if bag then
    local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(tonumber(bag), tonumber(slot))
    local item = info and info.itemID and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(info.itemID)
    if item then return L["Uses %s from your bags"]:format(item) end
    return L["Uses the item in bag %s, slot %s"]:format(bag, slot)
  end
  local n = tonumber(arg:match("^(%d+)$"))
  if not n then return nil end
  local where, item = slotWords(n)
  if item then return L["Uses %s (%s)"]:format(where, item) end
  return L["Uses %s"]:format(where)
end
-- a gear slot in words ("your top trinket") and the item you wear there, if the game knows it
slotWords = function(n)
  -- the possessive sits in each phrase: languages agree it with the noun ("votre bijou", "vos gants")
  local slotName = _G[SLOT_GLOBALS[n] or ""]
  local where = n == 13 and L["your top trinket"] or n == 14 and L["your bottom trinket"] or n == 10 and L["your gloves"]
    or (type(slotName) == "string" and L["your %s slot"]:format(slotName:lower())) or L["gear slot %s"]:format(n)
  local id = GetInventoryItemID and GetInventoryItemID("player", n)
  return where, id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
end

-- one entry of a sequence or a random pick: "13" is your top trinket
local function entryWords(s)
  s = trim(s):gsub("^!", "")
  local n = tonumber(s:match("^(%d+)$"))
  return n and (slotWords(n)) or s
end
local function listWords(csv)
  local items = {}
  for s in csv:gmatch("[^,]+") do items[#items + 1] = entryWords(s) end
  if #items <= 1 then return items[1] or "" end
  return table.concat(items, ", ", 1, #items - 1) .. L[" or "] .. items[#items]
end

-- a sequence: its entries in order ("Renew, then Power Word: Shield") and, on a line of its own,
-- when it starts over (or nil)
local function sequenceWords(arg)
  local reset, spells = arg:match("^reset=(%S+)%s+(.*)$")
  spells = spells or arg
  local items = {}
  for s in spells:gmatch("[^,]+") do items[#items + 1] = entryWords(s) end
  local list, again = table.concat(items, L[", then "]), nil -- (spells and gear alike)
  if reset then
    local whens = {}
    for r in reset:gmatch("[^/]+") do
      r = r:lower()
      -- (the game restarts the timer with every click: CastSequenceManager)
      if tonumber(r) then whens[#whens + 1] = L["%s s after your last click"]:format(r)
      elseif r == "target" then whens[#whens + 1] = L["when your target changes"]
      elseif r == "combat" then whens[#whens + 1] = L["when a fight ends"]
      else whens[#whens + 1] = L["when you hold %s"]:format(modWords(r)) end
    end
    again = L["Starts over %s"]:format(table.concat(whens, L[" or "]))
  end
  return list, again
end

-- what a clause does, as a function of who it lands on (nil: no target named), or nil if it does
-- nothing worth a line; also whether the target part makes sense (gear and chat have none)
local function actionOf(key, c)
  local arg = c.arg
  if key == "CAST" or key == "USE" then
    if arg == "" then return nil end
    local gear = gearWords(arg)
    if gear then return function() return gear end, false end
    local info, name = spellInfo(arg)
    name = name:gsub("(%S)%(", "%1 (") -- ("Heal(Rank 2)" reads "Heal (Rank 2)")
    if info then
      return function(who) return who and L["Casts %s on %s"]:format(name, who) or L["Casts %s"]:format(name) end, true
    end
    -- an item by name (a potion goes to you, a bandage to whoever: no way to tell), or a spell you
    -- don't know yet: no promise about who gets it
    return function() return L["Uses %s"]:format(name) end, false
  elseif key == "CASTSEQUENCE" then
    -- what happens first, the order after the colon, the reset on a line of its own
    local list, again = sequenceWords(arg)
    return function(who)
      return who and L["Each click casts the next one on %s: %s"]:format(who, list) or L["Each click casts the next one: %s"]:format(list)
    end, true, again
  elseif key == "CASTRANDOM" then
    local list = listWords(arg)
    return function(who)
      return who and L["Each click casts one at random on %s: %s"]:format(who, list) or L["Each click casts one at random: %s"]:format(list)
    end, true
  elseif key == "TARGET" or key == "TARGET_EXACT" then
    return function(who)
      local t = arg ~= "" and arg or who
      return t and L["Targets %s"]:format(t) or nil
    end, arg == ""
  elseif key == "ASSIST" or key == "FOCUS" then
    local tpl = key == "ASSIST" and L["Targets the target of %s"] or L["Makes %s your focus"]
    return function(who) return tpl:format(arg ~= "" and arg or who or L["your target"]) end, arg == ""
  end
  local fixed = ({
    STOPCASTING = L["Stops the spell you're casting"],
    STOPMACRO = L["Stops the macro here"],
    CANCELAURA = L["Removes %s from you"]:format(arg),
    CANCELFORM = L["Leaves your shapeshift form"],
    DISMOUNT = L["Gets off your mount"],
    STOPSPELLTARGET = L["Cancels a spell waiting for a target"],
    CANCELQUEUEDSPELL = L["Cancels the spell queued next"],
    CLEARTARGET = L["Clears your target"],
    TARGET_LAST_TARGET = L["Targets your previous target again"],
    CLEARFOCUS = L["Clears your focus"],
    STARTATTACK = L["Starts attacking"],
    STOPATTACK = L["Stops attacking"],
    PET_ATTACK = L["Sends your pet to attack"],
    EQUIP = L["Equips %s"]:format(arg),
    EQUIP_TO_SLOT = L["Equips %s"]:format((arg:gsub("^%d+%s+", ""))),
  })[key]
  if fixed then return function() return fixed end, false end
end

-- a clause in words, one entry per [..] group ("Or, ..." after the first): green when it lands on
-- the player you click. What can't happen from this slot (only on an enemy, another mouse button,
-- another modifier column) is left out: the tooltip says what a click here does; the
-- macro's own text sits under it for the rest. Also returns how many were left out.
local function clauseLines(key, c, btn, held)
  if key == "CLICK" then
    return { { text = L["Presses %s (may not work from a frame)"]:format(c.arg), color = "warn" } }
  end
  local action, targeted, extra = actionOf(key, c)
  local nothing = false
  if not action and AIMED[key] and c.arg == "" and #c.groups > 0 then
    -- "/cast [mod:shift]; Heal": nothing while you hold Shift
    action, targeted, nothing = function() return L["Does nothing"] end, false, true
  end
  if not action then return {} end
  local groups = #c.groups > 0 and c.groups or { {} }
  local variants, always = {}, {}
  for _, g in ipairs(groups) do
    local who, green, when, never, keys = groupWords(g, btn, held)
    if not targeted then who, green = nil, false end
    variants[#variants + 1] = { who = who, green = green, when = when, never = never, keys = keys }
    if when == "" and not never then always[who or ""] = true end
  end
  local out, seen, sure, dropped = {}, {}, false, 0
  for _, v in ipairs(variants) do
    if v.when == "" and not v.never then sure = true end
    if v.never then dropped = dropped + 1 end
    -- "[@mouseover,nodead][] Heal": a group with no condition for the same player covers the others,
    -- and two groups that read the same say it once
    local id = (v.who or "") .. "|" .. v.when .. "|" .. tostring(v.never)
    local covered = (always[v.who or ""] and v.when ~= "") or seen[id]
    seen[id] = true
    local text = not covered and not v.never and action(v.who)
    if text then
      if v.when ~= "" then text = L["%s, %s"]:format(text, v.when) end
      if #out > 0 then text = L["Or, %s"]:format(lowerFirst(text)) end
      out[#out + 1] = { text = text, color = nothing and "dim" or v.green and "green" or "normal" }
      -- a second line about the same action (a sequence's reset), once
      if extra then out[#out + 1] = { text = extra, color = "normal", detail = true } extra = nil end
    end
  end
  return out, sure, dropped -- (sure: always happens from this slot, so later clauses never run)
end

local CHAT = { SAY = "Says: %s", YELL = "Yells: %s", PARTY = "Says in party chat: %s",
  RAID = "Says in raid chat: %s", RAID_WARNING = "Raid warning: %s", GUILD = "Says in guild chat: %s",
  EMOTE = "Emote: %s" }

-- the macro in words, one entry per line ({ text, color = "green" | "normal" | "dim" | "warn" }),
-- then notes; nil when the macro is gone
-- btn: the slot's mouse button (nil for hover keys); held: its column's modifier ("" = No key,
-- "shift"...; nil = unknown, conditions then read as written)
function HK:MacroWords(name, btn, held)
  local lines = linesOf(name)
  if not lines then return nil end
  local out, notes, sawT, sequence, dropped = {}, {}, false, false, 0
  for _, l in ipairs(lines) do
    local raw = trim(l.raw)
    local first = #out + 1 -- (this line's first step: "Then, ..." after an earlier one)
    if raw == "" or raw:find("^#") then
      -- #showtooltip / #show only pick the icon and tooltip, and other # lines are ignored
    elseif not l.word then
      out[#out + 1] = { text = L[CHAT.SAY]:format(raw), color = "normal" } -- (plain text is said)
      sawT = sawT or raw:find("%%t") ~= nil
    elseif l.key and CHAT[l.key] then
      out[#out + 1] = { text = L[CHAT[l.key]]:format(l.args), color = "normal" }
      sawT = sawT or l.args:find("%%t") ~= nil
    elseif l.key == "WHISPER" then
      local who, msg = l.args:match("^(%S+)%s*(.*)$")
      out[#out + 1] = { text = L["Whispers to %s: %s"]:format(who or "", msg or ""), color = "normal" }
      sawT = sawT or (msg or ""):find("%%t") ~= nil
    elseif l.key == "SCRIPT" then
      out[#out + 1] = { text = L["Runs a script"], color = "dim" }
    elseif l.key == "CONSOLE" then
      out[#out + 1] = { text = L["Changes a game setting"], color = "dim" }
    elseif l.clauses then
      -- "/cast [mod:shift] A; B": B is what happens otherwise, unless A always happens from this slot
      -- (B never runs, so it isn't shown) or A never does (B is then simply what happens)
      local live = false
      for _, c in ipairs(l.clauses) do
        local ws, sure, gone = clauseLines(l.key, c, btn, held)
        dropped = dropped + (gone or 0)
        for j, w in ipairs(ws) do
          if live and j == 1 and w.color ~= "dim" then w.text = L["Otherwise, %s"]:format(lowerFirst(w.text)) end
          out[#out + 1] = w
        end
        for _, w in ipairs(ws) do if w.color ~= "dim" then live = true end end
        if sure then break end
      end
      if l.key == "CASTSEQUENCE" then sequence = true end
    else
      out[#out + 1] = { text = L["Runs as written: %s"]:format(raw), color = "dim" }
    end
    if first > 1 and out[first] then
      out[first].text = L["Then, %s"]:format(lowerFirst(out[first].text))
    end
  end
  -- everything in it needs another column, button or an enemy: say so rather than an empty tooltip
  if #out == 0 and dropped > 0 then out[1] = { text = L["Does nothing from this slot"], color = "dim" } end
  if sawT then notes[#notes + 1] = L["%t is your target's name, not the player you click."] end
  -- the game keeps one place in a sequence per macro text, so every frame moves the same one on
  if sequence then notes[#notes + 1] = L["One sequence for all your frames: clicking another frame continues it."] end
  return out, notes
end

-- Following edits ---------------------------------------------------------------------------------

-- a macro edited, renamed or deleted in the game's macro window: the slots using it follow after
-- the fight, and only when one of them changed (the event also fires at login and for other macros)
local macroBodies = {}
local function renamedTo(body)
  local numAccount, numChar = GetNumMacros()
  local first = (MAX_ACCOUNT_MACROS or 120) + 1
  local found, count = nil, 0
  for _, range in ipairs({ { 1, numAccount or 0 }, { first, first + (numChar or 0) - 1 } }) do
    for i = range[1], range[2] do
      local name, _, b = GetMacroInfo(i)
      if name and b == body then found, count = name, count + 1 end
    end
  end
  return count == 1 and found or nil -- (two macros with that text: a copy, not a rename)
end
local function boundMacrosChanged()
  local changed = false
  -- (both sides of the Healing tab: friends and enemies)
  local all = {}
  for _, v in pairs(HK.cdb and HK.cdb.binds or {}) do all[#all + 1] = v end
  for _, v in pairs(HK.cdb and HK.cdb.harmBinds or {}) do all[#all + 1] = v end
  for _, v in ipairs(all) do
    -- renamed in the macro window: the slot follows it by its text (a delete leaves it missing)
    local last = v.kind == "macro" and HK.macroLastBody[v.name]
    if last and not GetMacroInfo(v.name) then
      local new = renamedTo(last)
      if new then v.name = new end
    end
    if v.kind == "macro" then
      local _, _, body = GetMacroInfo(v.name)
      body = body or false
      if macroBodies[v.name] ~= body then macroBodies[v.name] = body changed = true end
    end
  end
  return changed
end
local macroWatch = CreateFrame("Frame")
macroWatch:RegisterEvent("UPDATE_MACROS")
macroWatch:SetScript("OnEvent", function()
  if not HK.cells or not boundMacrosChanged() then return end
  HK:ApplyBindings()
  if HK.RefreshConfig then HK.RefreshConfig() end
end)
