local _, test, T, finish, H = dofile("tests/harness.lua")()

local function arenaClient(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Era arena team commands submit requests for the selected team", function()
    local st = arenaClient("era")
    local teams = {
        { name = "Pair", size = 2, captain = true, roster = { { name = "Ally", rank = 1 } } },
        { name = "Triad", size = 3, captain = false },
    }
    local function request() return st.character.get().pvp.arenaTeamRequest end
    st.character.set({ pvp = { arenaTeams = teams, arenaSeasonUsesTeams = false } })
    ArenaTeamInviteByName(1, "Rival")
    T.eq(request(), nil)

    st.character.set({ pvp = { arenaTeams = teams, arenaSeasonUsesTeams = true } })
    ArenaTeamLeave(3)
    ArenaTeamDisband(2)
    ArenaTeamSetLeaderByName(2, "Ally")
    ArenaTeamInviteByName(1, "")
    ArenaTeamUninviteByName(1, {})
    T.eq(request(), nil)

    ArenaTeamInviteByName(1, "Rival")
    T.same(request(), { action = "invite", teamIndex = 1, target = "Rival" })
    ArenaTeamUninviteByName(1, "Ally")
    T.same(request(), { action = "uninvite", teamIndex = 1, target = "Ally" })
    ArenaTeamSetLeaderByName(1, "Ally")
    T.same(request(), { action = "setLeader", teamIndex = 1, target = "Ally" })
    ArenaTeamDisband(1)
    T.same(request(), { action = "disband", teamIndex = 1 })
    ArenaTeamLeave(2)
    T.same(request(), { action = "leave", teamIndex = 2 })
    T.same(st.character.get().pvp.arenaTeams, teams)
end)

test("Era arena team invitation emits the fixture payload and accepts one response", function()
    local st = arenaClient("era")
    local function invitationEvents(pvp)
        local invites = {}
        for _, event in ipairs(st.character.set({ pvp = pvp })) do
            if event[1] == "ARENA_TEAM_INVITE_REQUEST" then invites[#invites + 1] = event end
        end
        return invites
    end
    local disabled = { arenaSeasonUsesTeams = false, arenaTeamInvite = { inviter = "Ally", teamName = "Pair" } }
    T.same(invitationEvents(disabled), {})
    AcceptArenaTeam()
    T.eq(st.character.get().pvp.arenaTeamRequest, nil)
    T.raises(function()
        st.character.set({ pvp = { arenaSeasonUsesTeams = true, arenaTeamInvite = { inviter = "Ally" } } })
    end, "pvp.arenaTeamInvite")

    local pvp = { arenaSeasonUsesTeams = true, arenaTeamInvite = disabled.arenaTeamInvite }
    T.same(invitationEvents(pvp), { { "ARENA_TEAM_INVITE_REQUEST", "Ally", "Pair", n = 3 } })
    T.same(invitationEvents(pvp), {})
    AcceptArenaTeam()
    T.eq(st.character.get().pvp.arenaTeamInvite, nil)
    T.eq(st.character.get().pvp.arenaTeams, nil)
    local accepted = { action = "accept", inviter = "Ally", teamName = "Pair" }
    T.same(st.character.get().pvp.arenaTeamRequest, accepted)
    DeclineArenaTeam()
    T.same(st.character.get().pvp.arenaTeamRequest, accepted)

    pvp.arenaTeamInvite = { inviter = "Rival", teamName = "Triad" }
    T.same(invitationEvents(pvp), { { "ARENA_TEAM_INVITE_REQUEST", "Rival", "Triad", n = 3 } })
    DeclineArenaTeam()
    T.eq(st.character.get().pvp.arenaTeamInvite, nil)
    T.same(st.character.get().pvp.arenaTeamRequest, { action = "decline", inviter = "Rival", teamName = "Triad" })
end)

test("Forever omits the Era arena team command surface", function()
    local st = arenaClient("forever")
    for _, name in ipairs({ "AcceptArenaTeam", "DeclineArenaTeam", "ArenaTeamInviteByName", "ArenaTeamUninviteByName",
        "ArenaTeamSetLeaderByName", "ArenaTeamDisband", "ArenaTeamLeave" }) do
        T.eq(rawget(_G, name), nil)
    end
    T.raises(function()
        st.character.set({ pvp = { arenaTeamInvite = { inviter = "Ally", teamName = "Pair" } } })
    end, "pvp.arenaTeamInvite")
end)

finish()
