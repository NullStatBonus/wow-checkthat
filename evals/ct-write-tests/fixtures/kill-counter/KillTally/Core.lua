-- KillTally counts how often the player gains experience, from any source, and keeps the total between sessions.
-- /tally prints the total. /tally reset sets it to 0.
local name = ...

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == name then
        KillTallyDB = KillTallyDB or { total = 0 }
        frame:RegisterEvent("PLAYER_XP_UPDATE")
    elseif event == "PLAYER_XP_UPDATE" and arg == "player" then
        KillTallyDB.total = KillTallyDB.total + 1
    end
end)

SLASH_KILLTALLY1 = "/tally"
SlashCmdList["KILLTALLY"] = function(msg)
    if msg == "reset" then KillTallyDB.total = 0 end
    print("KillTally: " .. KillTallyDB.total)
end
