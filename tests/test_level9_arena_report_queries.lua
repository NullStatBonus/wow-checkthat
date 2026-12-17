local _, test, T, finish, H = dofile("tests/harness.lua")()
local function arenaClient(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Era arena report selection keeps only a known team name", function()
    local st = arenaClient("era")
    local function useTeams(enabled)
        st.character.set({ pvp = { arenaSeasonUsesTeams = enabled, arenaTeams = {
            [1] = { name = "Duo", size = 2 },
            [2] = { name = "Triad", size = 3 },
        } } })
    end

    useTeams(false)
    SetPendingReportArenaTeamName("Duo")
    T.eq(st.character.get().pvp.pendingReportArenaTeamName, nil)
    useTeams(true)
    SetPendingReportArenaTeamName("Duo")
    T.eq(st.character.get().pvp.pendingReportArenaTeamName, "Duo")
    SetPendingReportArenaTeamName("Unknown")
    SetPendingReportArenaTeamName({})
    T.eq(st.character.get().pvp.pendingReportArenaTeamName, "Duo")
    SetPendingReportArenaTeamName("Triad")
    T.eq(st.character.get().pvp.pendingReportArenaTeamName, "Triad")
    T.eq(GetArenaTeam(1), "Duo")
    T.eq(st.character.get().pvp.arenaTeamRequest, nil)
end)

test("Forever omits the Era arena report selection", function()
    arenaClient("forever")
    T.eq(rawget(_G, "SetPendingReportArenaTeamName"), nil)
end)

finish()
