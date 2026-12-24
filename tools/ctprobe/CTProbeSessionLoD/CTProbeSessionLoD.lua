-- Companion of CTProbeSession (#1086): notes when its file runs and when it hears its own ADDON_LOADED.
local note = CTProbeSessionNote or function() end
note("lod:file")
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name) if name == "CTProbeSessionLoD" then note("lod:ADDON_LOADED") end end)
C_Timer.After(0, function() note("lod:timer0") end)
