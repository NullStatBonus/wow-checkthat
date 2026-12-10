-- CTProbeLoD (#424 H5): a load-on-demand addon with saved variables. CTProbe's H5 reader loads it with C_AddOns.LoadAddOn and reads
-- CTProbeLoD. It records what the game had done when each part ran: the saved variable at file scope, at its own ADDON_LOADED, at
-- VARIABLES_LOADED (which does not fire again after login), and whether the player was logged in. The counter in CTProbeLoDDB rises
-- each time the addon loads, so a /reload and a second load show whether the saved table came back.
CTProbeLoD = { order = {}, fileScope = { db = type(CTProbeLoDDB), loggedIn = IsLoggedIn() and true or false } }
local R = CTProbeLoD
R.order[#R.order + 1] = "file"
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
pcall(f.RegisterEvent, f, "VARIABLES_LOADED")
pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "CTProbeLoD" then return end
    R.order[#R.order + 1] = event
    local rec = { db = type(CTProbeLoDDB), loggedIn = IsLoggedIn() and true or false }
    if event == "ADDON_LOADED" then
        rec.counterBefore = type(CTProbeLoDDB) == "table" and CTProbeLoDDB.loads or nil
        CTProbeLoDDB = type(CTProbeLoDDB) == "table" and CTProbeLoDDB or {}
        CTProbeLoDDB.loads = (CTProbeLoDDB.loads or 0) + 1
        rec.counterAfter = CTProbeLoDDB.loads
    end
    R[event] = rec
end)
