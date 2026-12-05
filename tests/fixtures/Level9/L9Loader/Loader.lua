-- Calls LoadAddOn on siblings from PLAYER_LOGIN and keeps the answers in L9_LOADER.
L9_LOADER = {}
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    local R = L9_LOADER
    R.first = { C_AddOns.LoadAddOn("L9Lod") }
    R.second = { C_AddOns.LoadAddOn("L9Lod") }
    R.global = L9_LOD_LOADED
    R.loaded = { C_AddOns.IsAddOnLoaded("L9Lod") }
    R.legacy = { (LoadAddOn or C_AddOns.LoadAddOn)("L9LodChild") }
    R.plain = { C_AddOns.LoadAddOn("L9Plain") }
    R.bad = { C_AddOns.LoadAddOn("L9BadLod") }
    R.none = { C_AddOns.LoadAddOn("L9NotThere") }
end)
