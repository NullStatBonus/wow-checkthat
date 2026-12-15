local _, ns = ...
ns.received = {}
C_ChatInfo.RegisterAddonMessagePrefix("CTEventProbe")
local frame = CreateFrame("Frame")
frame:RegisterAllEvents()
frame:RegisterEvent("ADDON_ACTION_BLOCKED")
frame:SetScript("OnEvent", function(_, event, ...)
    ns.received[#ns.received + 1] = { name = event, count = select("#", ...) }
    if event == "PLAYER_LOGIN" then
        ns.login = { GetMoney(), UnitXP("player"), C_Item.GetItemCount(118), GetNumActiveQuests() }
    end
end)
