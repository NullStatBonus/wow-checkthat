-- Fixture: what C_AddOns.IsAddOnLoaded answers while the addon loads (offline level 7). Not shipped.
local name, ns = ...
ns.atFile = { C_AddOns.IsAddOnLoaded(name) }
ns.checkThatAtFile = { C_AddOns.IsAddOnLoaded("CheckThat") }
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, ev, n)
    if ev == "ADDON_LOADED" and n == name then ns.atLoaded = { C_AddOns.IsAddOnLoaded(name) } end
    if ev == "PLAYER_LOGIN" then ns.checkThatAtLogin = { C_AddOns.IsAddOnLoaded("CheckThat") } end
end)
