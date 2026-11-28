local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
function FT:IsDebug() return self.db and self.db.debug or false end
function FT:SetDebug(enabled)
    if self.db then self.db.debug = enabled and true or false end
    self:Print("debug " .. (enabled and "enabled" or "disabled"))
end
function FT:Debug(...) if self:IsDebug() then print("|cff888888FT debug:|r", ...) end end
function FT:Warn(...) print("|cffff9900ForeverTrainer warning:|r", ...) end
function FT:SafeCall(module, method, ...)
    local fn = module and module[method]
    if type(fn) ~= "function" or (module.failed and method ~= "Disable") then return false end
    local ok, result = pcall(fn, module, ...)
    if not ok then
        module.failed, module.failureReason = true, method .. ": " .. tostring(result)
        module.enabled = false
        if method ~= "Disable" and type(module.Disable) == "function" then pcall(module.Disable, module) end
        self:Warn("module '" .. tostring(module.key) .. "' failed: " .. module.failureReason)
    end
    return ok, result
end
