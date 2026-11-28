local _, namespace = ...
local FT = _G.FT
if FT ~= namespace then return end
function FT:RegisterModule(key, module)
    if self.modules[key] then error("module registered twice: " .. key) end
    module.key, module.order, module.enabled = key, module.order or 100, false
    self.modules[key] = module
    table.insert(self.moduleOrder, key)
    table.sort(self.moduleOrder, function(a, b) return self.modules[a].order < self.modules[b].order end)
end
function FT:ApplyModule(module, force)
    local shouldEnable = self.db ~= nil and not module.failed
    if shouldEnable and (force or not module.enabled) then
        if self:SafeCall(module, "Enable") then module.enabled = true end
    elseif not shouldEnable and module.enabled then
        module.enabled = false
        self:SafeCall(module, "Disable")
    end
end
function FT:ApplyModules(force)
    for _, key in ipairs(self.moduleOrder) do self:ApplyModule(self.modules[key], force) end
end
function FT:Dispatch(event, ...)
    for _, key in ipairs(self.moduleOrder) do
        local module = self.modules[key]
        if module.enabled and type(module.OnEvent) == "function" then self:SafeCall(module, "OnEvent", event, ...) end
    end
end
function FT:ModuleStatus(key)
    local module = self.modules[key]
    if not module then return "unknown" end
    if module.failed then return "failed", module.failureReason end
    return module.enabled and "enabled" or "disabled"
end
