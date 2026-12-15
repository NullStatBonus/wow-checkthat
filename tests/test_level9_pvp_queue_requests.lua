local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Forever skirmish selection records only a fixture-backed request", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local function pvp() return st.character.get().pvp end
    st.character.set({ pvp = {} })
    JoinSkirmish(4)
    T.eq(pvp().skirmishRequest, nil)

    st.character.set({ pvp = { skirmishes = { [4] = { minPlayers = 0, maxPlayers = 3 } } } })
    JoinSkirmish("4")
    JoinSkirmish(3)
    JoinSkirmish(4, 1)
    T.eq(pvp().skirmishRequest, nil)
    JoinSkirmish(4)
    T.same(pvp().skirmishRequest, { arenaID = 4 })
    T.eq(pvp().queues, nil)
    T.eq(pvp().match, nil)
end)

test("Forever battlefield manager records only an eligible world area request", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local function pvp() return st.character.get().pvp end
    st.character.set({ pvp = { worldAreas = {
        { bgID = 21, name = "Lake", canQueue = false },
        { bgID = 42, name = "Ridge", canQueue = true },
    } } })
    BattlefieldMgrQueueRequest(2)
    BattlefieldMgrQueueRequest(21)
    BattlefieldMgrQueueRequest("42")
    T.eq(pvp().battlefieldMgrQueueRequest, nil)
    BattlefieldMgrQueueRequest(42)
    T.same(pvp().battlefieldMgrQueueRequest, { bgID = 42 })
    T.eq(pvp().queues, nil)
    T.eq(pvp().worldQueues, nil)
end)

for _, client in ipairs({ "era", "forever" }) do
    test("War Game start records the selected map and target on " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local function pvp() return st.character.get().pvp end
        st.character.set({ pvp = { warGameTypes = { { name = "Arena", gameType = 1 } }, selectedWarGameType = 1 } })
        StartWarGame("target", "Arena")
        T.eq(pvp().warGameRequest, nil)

        st.character.set({ target = { name = "Rival", player = true } })
        StartWarGame("target", "Different Arena")
        StartWarGame("target", "Arena", "true")
        T.eq(pvp().warGameRequest, nil)
        StartWarGame("target", "Arena")
        T.same(pvp().warGameRequest, { target = "target", map = "Arena" })
        T.eq(pvp().queues, nil)
        T.eq(pvp().match, nil)
        StartWarGame("target", "Arena", false)
        T.same(pvp().warGameRequest, { target = "target", map = "Arena", tournamentRules = false })
        st.character.set({ pvp = { warGameTypes = { { name = "header", gameType = 1 } }, selectedWarGameType = 1 } })
        StartWarGame("target", "header")
        T.eq(pvp().warGameRequest, nil)
    end)
end

finish()
