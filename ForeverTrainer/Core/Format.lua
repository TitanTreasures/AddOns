local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
FT.Format = {}
function FT.Format.Number(value)
    value = math.floor(tonumber(value) or 0)
    local sign = value < 0 and "-" or ""
    local text = tostring(math.abs(value))
    return sign .. text:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^%s", "")
end
function FT.Format.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    local rest, parts = copper % 100, {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return sign .. table.concat(parts, " ")
end

local ROMAN = { I = 1, V = 5, X = 10 }
local function RomanValue(numeral)
    local total, previous = 0, 0
    for index = #numeral, 1, -1 do
        local value = ROMAN[numeral:sub(index, index)]
        total = value < previous and total - value or total + value
        previous = value
    end
    return total
end

-- Some trainers name ranks twice ("Instant Poison II", subtext "Rank 2"); keep
-- the subtext and drop the numeral when both say the same rank.
function FT.Format.StripRankNumeral(name, subtext)
    if type(name) ~= "string" then return name end
    local base, numeral = name:match("^(.-)%s+([IVX]+)$")
    local rank = type(subtext) == "string" and tonumber(subtext:match("%d+")) or nil
    if base and rank and RomanValue(numeral) == rank then return base end
    return name
end
