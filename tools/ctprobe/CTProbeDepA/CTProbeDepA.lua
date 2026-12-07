-- CTProbeDepA (#424 H3): has saved variables; CTProbeDepB depends on it. The counter rises each session, so a /reload shows whether
-- CTProbeDepB read this session's table or the one before.
CTProbeDepA = { fileScope = { db = type(CTProbeDepADB) }, order = { "file" } }
local R = CTProbeDepA
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
    if name ~= "CTProbeDepA" then return end
    R.order[#R.order + 1] = "ADDON_LOADED"
    R.addonLoaded = { db = type(CTProbeDepADB) }
    CTProbeDepADB = type(CTProbeDepADB) == "table" and CTProbeDepADB or {}
    R.addonLoaded.counterBefore = CTProbeDepADB.counter
    CTProbeDepADB.counter = (CTProbeDepADB.counter or 0) + 1
    R.addonLoaded.counterAfter = CTProbeDepADB.counter
end)
