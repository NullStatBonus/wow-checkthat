L9_LOD_LOADED = (L9_LOD_DEP and "dep first, " or "dep late, ") .. tostring(select("#", ...))
L9_LOD_EVENTS = L9_LOD_EVENTS or {}
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name) L9_LOD_EVENTS[#L9_LOD_EVENTS + 1] = name end)
local c = { C_AddOns.LoadAddOn("L9Lod") } -- its own call while loading counts as loaded
L9_LOD_SELF = c[1]
