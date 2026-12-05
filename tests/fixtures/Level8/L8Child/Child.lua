-- Fixture (#368): reads what its dependency set up.
local _, ns = ...
ns.parent = L8Parent
ns.shared = L8SharedFromParentFolder
ns.parentLoaded = C_AddOns.IsAddOnLoaded("L8Parent")
