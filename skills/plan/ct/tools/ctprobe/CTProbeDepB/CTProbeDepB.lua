-- CTProbeDepB (#424 H3): depends on CTProbeDepA. It records what CTProbeDepADB holds at its file scope and at its own ADDON_LOADED,
-- which is when an addon that depends on another reads that addon's saved variables. CTProbeDepBDB keeps the readings of the session before.
local depA = rawget(_G, "CTProbeDepA")
CTProbeDepB = { order = { "file" }, fileScope = {
    depADb = type(CTProbeDepADB), depACounter = type(CTProbeDepADB) == "table" and CTProbeDepADB.counter or nil,
    depAGlobal = type(depA), depAAddonLoadedSeen = depA and depA.addonLoaded and true or false } }
local R = CTProbeDepB
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
    if name == "CTProbeDepA" then R.order[#R.order + 1] = "DepA loaded"; return end
    if name ~= "CTProbeDepB" then return end
    R.order[#R.order + 1] = "ADDON_LOADED"
    R.addonLoaded = { depADb = type(CTProbeDepADB), depACounter = type(CTProbeDepADB) == "table" and CTProbeDepADB.counter or nil,
        depAGlobal = type(rawget(_G, "CTProbeDepA")), ownDb = type(CTProbeDepBDB), previousSession = type(CTProbeDepBDB) == "table" and CTProbeDepBDB.last or nil }
    CTProbeDepBDB = type(CTProbeDepBDB) == "table" and CTProbeDepBDB or {}
    CTProbeDepBDB.last = { depACounter = R.addonLoaded.depACounter }
end)
