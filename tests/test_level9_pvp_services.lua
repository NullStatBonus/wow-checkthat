local _, test, T, finish, H = dofile("tests/harness.lua")()

local function pvpClient(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Era arena roster requests follow the open team and supported sort keys", function()
    local st = pvpClient("era")
    local teams = {
        { name = "Pair", size = 2, roster = { { name = "Ally", rank = 0 } } },
        { name = "Triad", size = 3 },
    }
    local function request() return st.character.get().pvp.arenaTeamRequest end
    st.character.set({ pvp = { arenaTeams = teams, arenaSeasonUsesTeams = false } })
    ArenaTeamRoster(1)
    T.eq(request(), nil)

    st.character.set({ pvp = { arenaTeams = teams, arenaSeasonUsesTeams = true } })
    SortArenaTeamRoster("name")
    ArenaTeamRoster(3)
    T.eq(request(), nil)
    ArenaTeamRoster(1)
    T.same(request(), { action = "roster", teamIndex = 1 })
    SortArenaTeamRoster("invalid")
    T.same(request(), { action = "roster", teamIndex = 1 })
    for _, key in ipairs({ "name", "class", "played", "won", "seasonplayed", "seasonwon", "rating" }) do
        SortArenaTeamRoster(key)
        T.same(request(), { action = "sortRoster", teamIndex = 1, sortType = key })
    end
    T.same(st.character.get().pvp.arenaTeams, teams)
    ArenaTeamRoster(2)
    SortArenaTeamRoster("name")
    T.same(request(), { action = "sortRoster", teamIndex = 2, sortType = "name" })
    CloseArenaTeamRoster()
    SortArenaTeamRoster("class")
    T.same(request(), { action = "closeRoster", teamIndex = 2 })
end)

test("Era roster update fixtures preserve the optional query flag", function()
    local st = pvpClient("era")
    local function update(enabled, fixture)
        local events = {}
        for _, event in ipairs(st.character.set({ pvp = {
            arenaSeasonUsesTeams = enabled, arenaTeamRosterUpdate = fixture,
        } })) do
            if event[1] == "ARENA_TEAM_ROSTER_UPDATE" then events[#events + 1] = event end
        end
        return events
    end
    T.same(update(false, { allowQuery = true }), {})
    T.same(update(true, { allowQuery = true }), { { "ARENA_TEAM_ROSTER_UPDATE", true, n = 2 } })
    T.same(update(true, { allowQuery = false }), { { "ARENA_TEAM_ROSTER_UPDATE", false, n = 2 } })
    T.same(update(true, {}), { { "ARENA_TEAM_ROSTER_UPDATE", n = 1 } })
    T.same(update(true), {})
    T.raises(function() update(true, { allowQuery = 1 }) end, "pvp.arenaTeamRosterUpdate")
end)

test("Forever omits Era arena roster requests", function()
    local st = pvpClient("forever")
    for _, name in ipairs({ "ArenaTeamRoster", "CloseArenaTeamRoster", "SortArenaTeamRoster" }) do
        T.eq(rawget(_G, name), nil)
    end
    T.raises(function()
        st.character.set({ pvp = { arenaTeamRosterUpdate = {} } })
    end, "pvp.arenaTeamRosterUpdate")
end)

finish()
