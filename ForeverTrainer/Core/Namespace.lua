local addonName, FT = ...
if _G.FT and _G.FT ~= FT then
    print("ForeverTrainer disabled: global FT already belongs to another addon")
    return
end
_G.FT = FT
FT.name = addonName
FT.version = "1.1.0"
FT.modules, FT.moduleOrder = {}, {}
FT.COLOR = "|cff7fbfff"
function FT:Print(...) print(self.COLOR .. "ForeverTrainer:|r", ...) end
