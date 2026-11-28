local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
local API = FT.API

--[[ The planner's tab on Blizzard's spellbook. Forever's own windows
(Professions, Character) hang LargeSideTabButtonTemplate tabs on their right
edge; this adds one, ours, to the spellbook page. It is parented to
PlayerSpellsFrame.SpellBookFrame so it shows and hides with that page without
a hook, and anchored to the outside of PlayerSpellsFrame. It joins no
Blizzard tab system (the category tabs' pool is rebuilt on every spell change,
and the search box reserves no room for extra tabs) and writes nothing to a
Blizzard frame. This is the only file that names a spellbook frame. ]]
local SpellBook = {}
FT.SpellBook = SpellBook

local ADDON = "Blizzard_PlayerSpells"
local TAB_TOP_OFFSET = -60 -- as Forever's Professions side tab

-- Blizzard_PlayerSpells is load-on-demand: callback runs now or when it loads.
function SpellBook.WhenLoaded(callback)
    local util = _G.EventUtil
    if type(util) ~= "table" or type(util.ContinueOnAddOnLoaded) ~= "function" then return false end
    return (pcall(util.ContinueOnAddOnLoaded, ADDON, callback))
end

--[[ options = { icon, tooltipTitle, tooltipLines() -> { { text, r, g, b, wrap } }, onClick(tab) } ]]
function SpellBook.CreateTab(options)
    local frame = _G.PlayerSpellsFrame
    local book = API.IsUsable(frame) and frame.SpellBookFrame or nil
    if not API.IsUsable(book) then return nil, "PlayerSpellsFrame.SpellBookFrame unavailable" end
    local ok, tab = pcall(CreateFrame, "Frame", "ForeverTrainerSpellBookTab", book, "LargeSideTabButtonTemplate")
    if not ok or not tab then return nil, "LargeSideTabButtonTemplate unavailable: " .. tostring(tab) end
    tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, TAB_TOP_OFFSET)
    tab:EnableMouse(true)
    tab.tooltipText = options.tooltipTitle
    -- The mixin's OnEnter calls this, then shows the tooltip.
    tab.GetTooltipTextSetupFunction = function()
        return function(tooltip)
            tooltip:SetText(options.tooltipTitle)
            for _, line in ipairs(options.tooltipLines and options.tooltipLines() or {}) do
                tooltip:AddLine(line[1], line[2] or 1, line[3] or 1, line[4] or 1, line[5] == true)
            end
            return true
        end
    end
    if tab.Icon then tab.Icon:SetTexture(options.icon) end
    if type(tab.SetFillToInterior) == "function" then tab:SetFillToInterior(true) end
    SpellBook.SetTabChecked(tab, false)
    if type(tab.SetCustomOnMouseUpHandler) == "function" then
        tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
            if button == "LeftButton" and upInside ~= false then options.onClick(tab) end
        end)
    end
    return tab
end

function SpellBook.SetTabChecked(tab, checked)
    if tab and type(tab.SetChecked) == "function" then pcall(tab.SetChecked, tab, checked == true) end
end
