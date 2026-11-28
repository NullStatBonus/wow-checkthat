-- HelloCT: a tiny starter addon. It counts bag updates and saves the count.
-- Type /hello to see the count, /hello reset to start again from 0. Read this file top to bottom; it is the whole addon.
local name, ns = ...

-- The game fires ADDON_LOADED when this addon's files and saved variables are ready.
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == name then
        -- HelloCTDB is the saved variable named in the TOC files. It is nil the first time.
        HelloCTDB = HelloCTDB or { bags = 0 }
        frame:RegisterEvent("BAG_UPDATE")
    elseif event == "BAG_UPDATE" then
        -- One bag changed. Count it and keep the number for the next session.
        HelloCTDB.bags = HelloCTDB.bags + 1
    end
end)

-- /hello writes the count to chat. /hello reset sets it to 0 first, so a test starts from a known count.
SLASH_HELLOCT1 = "/hello"
SlashCmdList["HELLOCT"] = function(msg)
    if msg == "reset" and HelloCTDB then HelloCTDB.bags = 0 end
    local count = HelloCTDB and HelloCTDB.bags or 0
    print("HelloCT: " .. count .. " bag updates")
    -- CheckThat is optional. Check that it is there before you call it, so HelloCT works without it.
    -- Report records these values only while a CheckThat run is open. A plan step reads them.
    if CheckThat and CheckThat.Report then
        CheckThat.Report("HelloCT", "version", 100) -- 0.1.0 as major*10000 + minor*100 + patch
        CheckThat.Report("HelloCT", "bags", count)
    end
end

-- A plan can ask for the count by name (an "entry"). Offline checks use this.
-- The TOC names CheckThat in OptionalDeps, so CheckThat loads first when it is installed.
if CheckThat and CheckThat.Entry then
    CheckThat.Entry(name, "count", function() return HelloCTDB and HelloCTDB.bags or 0 end)
end
