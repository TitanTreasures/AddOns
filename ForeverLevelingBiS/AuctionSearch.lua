local _, ns = ...

-- Searching the Auction House for gear on the lists, while it is open
-- (user, 11-26; mock canvas FZNDuFUrqMGcUXRQqawarW):
--   * right-click a tradeable item's row (the window's lists, the wish
--     list's lines): its name goes into the game's own search bar, searched
--     on Buy; buying stays in the game's window;
--   * the wish list's Search Auction House (the tracker's line under its
--     lines, the window's panel's foot): its tradeable items' names to
--     Auctionator (Auctionator.API.v1.MultiSearch), which searches them as a
--     shopping list on its Shopping tab. Without Auctionator it isn't there.
-- Tradeable: a BoE (a BoE source, a dungeon drop that binds when equipped)
-- or a craft that isn't bind-on-pickup. The name searched is the row's own,
-- with its random suffix ("Bandit Cinch of the Monkey", user 11-26); a row or
-- entry without a suffix searches the item's name, so every suffix shows.
-- Nothing found stays nothing found (no search of the item's name after it:
-- confusing, user 11-26).
-- Forever runs Retail's Auction House (AuctionHouseFrame, C_AuctionHouse).

local AS = {}
ns.AuctionSearch = AS

local CALLER = "Forever Leveling BiS" -- (Auctionator's caller ID: names its temporary shopping list)
local open = false

-- Whether the Auction House is open (its frame shown: DaylightUI keeps the
-- game's frame shown, out of sight, while its own window stands in for it).
function AS.IsOpen()
    local f = _G.AuctionHouseFrame
    return open or (f ~= nil and f.IsShown ~= nil and f:IsShown() == true)
end

-- Whether item `id` can be bought from another player.
function AS.Tradeable(id)
    local item = id and ns.Items[id]
    for _, s in ipairs(item and item.sources or {}) do
        if s.type == "boe" or (s.type == "drop" and s.boe) or (s.type == "crafted" and not s.bop) then
            return true
        end
    end
    return false
end

-- Whether a right-click on item `id`'s row searches it now.
function AS.CanSearch(id)
    return AS.IsOpen() and AS.Tradeable(id)
end

-- The game's search bar and its box, nil without them.
local function Bar()
    local f = _G.AuctionHouseFrame
    local bar = type(f) == "table" and f.SearchBar
    local box = type(bar) == "table" and bar.SearchBox
    if type(box) ~= "table" or not box.SetText then return nil end
    return f, bar, box
end

local function Run(bar, box, name)
    box:SetText(name)
    -- (DaylightUI takes a name put in the parked box and searches it in its
    -- own window, emptying the box: nothing left to search here)
    if box:GetText() ~= name then return false end
    if bar.StartSearch then
        bar:StartSearch()
    elseif bar.SearchButton and bar.SearchButton.Click then
        bar.SearchButton:Click()
    end
    return true
end

-- Searches the Auction House for item `id` with random suffix `suffix` (its
-- name with the suffix; without one, the item's name), on Buy. Returns
-- whether it went to the search bar.
function AS.Search(id, suffix)
    if not AS.CanSearch(id) then return false end
    local f, bar, box = Bar()
    if not f then return false end
    -- (from Sell, Auctions or another addon's tab: back on Buy, where the bar is)
    if bar.IsVisible and not bar:IsVisible() then
        local tab = _G.AuctionHouseFrameBuyTab
        if tab and tab.Click then tab:Click() end
        if not bar:IsVisible() and f.SetDisplayMode and _G.AuctionHouseFrameDisplayMode then
            f:SetDisplayMode(_G.AuctionHouseFrameDisplayMode.Buy)
        end
    end
    Run(bar, box, ns.ItemName(id, suffix))
    return true
end

-- Whether Auctionator can search a list of names now.
function AS.CanSearchAll()
    local api = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
    return AS.IsOpen() and type(api) == "table" and type(api.MultiSearch) == "function"
end

-- The names to search for `entries` ({ id, suffix? } each, a wish list's):
-- the tradeable ones, an entry with a random suffix by its name with it (the
-- same green "of the Monkey" and "of the Eagle" are two), each name once, in
-- the list's order.
function AS.Names(entries)
    local names, seen = {}, {}
    for _, e in ipairs(entries or {}) do
        if AS.Tradeable(e.id) then
            local name = ns.ItemName(e.id, e.suffix)
            if name and name ~= "" and not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
    end
    return names
end

-- Hands `entries`' tradeable names to Auctionator, which searches them on
-- its Shopping tab. Returns whether it took them.
function AS.SearchAll(entries)
    local names = AS.Names(entries)
    if not (names[1] and AS.CanSearchAll()) then return false end
    return (pcall(_G.Auctionator.API.v1.MultiSearch, CALLER, names))
end

-- The wish list shows its button only while the Auction House is open.
local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event)
    open = event == "AUCTION_HOUSE_SHOW"
    if ns.WishList and ns.WishList.Refresh then ns.WishList.Refresh() end
end)
