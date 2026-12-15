local _, test, T, finish, H = dofile("tests/harness.lua")()

local loaders = {
    ArdenwealdGardening_LoadUI = "Blizzard_ArdenwealdGardening",
    CovenantCallings_LoadUI = "Blizzard_CovenantCallings",
    LandingSoulbinds_LoadUI = "Blizzard_LandingSoulbinds",
}

test("Forever covenant landing panels use stock load-on-demand entry points", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({
        client = assert(H.clientSurface("forever", ".")),
        widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source,
    })
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    local requested, available
    T.finally(H.stub(_G, "LoadAddOnWithErrorHandling", function(addon)
        requested = addon
        if not available then return false, "DISABLED" end
        return true
    end))
    for api, addon in pairs(loaders) do
        T.eq(st.installedFrom[api], "blizzard-ui", api)
        available = false
        T.same({_G[api]()}, {false, "DISABLED"}, api)
        T.eq(requested, addon, api)
        available, requested = true, nil
        T.eq(_G[api](), true, api)
        T.eq(requested, addon, api)
    end
    T.eq(rawget(_G, "CovenantCallings"), nil)
    T.eq(rawget(_G, "LandingSoulbind"), nil)
end)

finish()
