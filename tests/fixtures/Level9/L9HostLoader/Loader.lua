-- At login the addon keeps a value in a name the runner hides (ffi), loads a sibling on demand, and reads the value back.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    ffi = "addon's own"
    L9_HOST_LOAD = { C_AddOns.LoadAddOn("L9HostLodB") }
    L9_HOST_FFI_AFTER = ffi
end)
