-- Fixture (#368): loads before L8Child; records what it saw while loading.
L8Parent = { loadedDuring = select(2, C_AddOns.IsAddOnLoaded("L8Parent")), dbAtLoad = L8ParentDB }
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name) L8Parent.events = (L8Parent.events or "") .. name .. ";" end)
