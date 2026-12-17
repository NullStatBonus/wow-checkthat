local _, ns = ...
ns.received = {}
C_ChatInfo.RegisterAddonMessagePrefix("CTEventProbe")
local frame = CreateFrame("Frame")
frame:RegisterAllEvents()
frame:RegisterEvent("ADDON_ACTION_BLOCKED")
frame:SetScript("OnEvent", function(_, event, ...)
    local types = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        types[i] = issecretvalue and issecretvalue(value) and "secret" or type(value)
    end
    ns.received[#ns.received + 1] = { name = event, count = #types, types = table.concat(types, ",") }
    if event == "PLAYER_LOGIN" then
        ns.login = { GetMoney(), UnitXP("player"), C_Item.GetItemCount(118), GetNumActiveQuests() }
    end
end)
