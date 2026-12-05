-- Fixture (#368): loads before L8Child; records what it saw while loading.
L8ParentDB = { fromFileScope = true } -- a default its own file sets; the game keeps it when no saved value exists
L8Parent = { loadedDuring = select(2, C_AddOns.IsAddOnLoaded("L8Parent")), dbAtLoad = L8ParentDB }
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
    L8Parent.events = (L8Parent.events or "") .. name .. ";"
    if name == "L8Parent" then L8Parent.dbAtAddonLoaded = L8ParentDB and L8ParentDB.fromFileScope end
end)
