local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Forever rated PvP choices record eligible requests", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local function request() return st.character.get().pvp.ratedQueueRequest end
    local options = { wargameBattlegrounds = false, ratedBattlegrounds = false, ratedArenas = false,
        ratedSoloShuffle = true, ratedBGBlitz = false }
    st.character.set({ pvp = { options = options, ratedAllowed = false } })
    JoinRatedSoloShuffle()
    T.eq(request(), nil)

    st.character.set({ pvp = { options = options, ratedAllowed = true } })
    JoinRatedBattlefield()
    JoinRatedSoloShuffle(nil)
    T.eq(request(), nil)
    JoinRatedSoloShuffle()
    T.eq(request(), "soloShuffle")
    T.eq(st.character.get().pvp.queues, nil)

    options.ratedBattlegrounds, options.ratedSoloShuffle = true, false
    st.character.set({ pvp = { options = options, ratedAllowed = true } })
    JoinRatedSoloShuffle()
    JoinRatedBattlefield(1)
    T.eq(request(), nil)
    JoinRatedBattlefield()
    T.eq(request(), "battleground")
    T.eq(st.character.get().pvp.queues, nil)

    JoinArena()
    T.eq(request(), "battleground")
    options.ratedArenas = true
    st.character.set({ pvp = { options = options, ratedAllowed = true } })
    JoinArena(1, 1, 1)
    T.eq(request(), nil)
    JoinArena()
    T.eq(request(), "arena")
    T.eq(st.character.forReload().pvp.ratedQueueRequest, nil)
    T.eq(st.character.get().pvp.queues, nil)
    T.eq(st.character.get().pvp.match, nil)
end)

finish()
