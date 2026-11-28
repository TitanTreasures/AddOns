local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
local API = FT.API
function API.IsUsable(region)
    if not region then return false end
    local ok, forbidden = pcall(function() return region.IsForbidden and region:IsForbidden() end)
    return ok and not forbidden
end
function API.SafeGet(region, method, ...)
    if not API.IsUsable(region) or type(region[method]) ~= "function" then return nil end
    local ok, value = pcall(region[method], region, ...)
    return ok and API.Public(value) or nil
end
