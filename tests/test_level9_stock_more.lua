-- The stock PartyPose bootstrap is a dependency of the Camelot Island end screen.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function sourceClient(client)
    local source = H.uiSourceDir(client)
    if not source then return end
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
end

test("Forever PartyPose bootstrap respects the island panel load result", function()
    local st = sourceClient("forever")
    if not st then return end
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom.PartyPose_LoadUI, "blizzard-ui")
    T.eq(st.installedFrom.IslandsPartyPoseFrame_TryShow, "blizzard-ui")
    T.eq(IslandsPartyPoseFrame, nil)
    local loaded, calls = false, {}
    local frame = { LoadScreen = function(_, map, winner) calls[#calls + 1] = {"screen", map, winner} end }
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        if name == "Blizzard_PartyPoseUI" then return false, "DISABLED" end
        T.eq(name, "Blizzard_IslandsPartyPoseUI")
        if loaded then _G.IslandsPartyPoseFrame = frame end
        return loaded
    end)
    H.stub(_G, "IslandsPartyPoseFrame", nil)
    H.stub(_G, "ShowUIPanel", function(panel)
        T.eq(panel, frame)
        calls[#calls + 1] = {"show"}
    end)
    T.same({PartyPose_LoadUI()}, {false, "DISABLED"})
    GameEvent.HandleIslandCompleted(nil, "ISLAND_COMPLETED", 21, 1)
    T.same(calls, {})
    loaded = true
    GameEvent.HandleIslandCompleted(nil, "ISLAND_COMPLETED", 21, 1)
    T.same(calls, {{"screen", 21, 1}, {"show"}})
end)

test("Era omits the Forever PartyPose entry points", function()
    if not sourceClient("era") then return end
    T.eq(PartyPose_LoadUI, nil)
    T.eq(IslandsPartyPoseFrame_TryShow, nil)
end)

finish()
