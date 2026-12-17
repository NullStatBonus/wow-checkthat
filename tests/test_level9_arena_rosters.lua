local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era arena roster reads and selects per team in an enabled season", function()
    T.eq(W.ok(9, function(ctx)
        local pvp = { arenaSeasonUsesTeams = true, arenaTeams = {
            [2] = { name = "Triad", size = 3, captain = true, rosterSelection = 1, roster = {
                { name = "Captain", rank = 0, online = true },
                { name = "Member", rank = 1, online = false },
            } },
            [3] = { name = "Duo", size = 2, captain = false, roster = {} },
        } }
        T.eq(GetArenaTeamIndexBySize(3), nil)
        ctx.character({ pvp = pvp })
        T.eq(GetArenaTeamIndexBySize(3), 2)
        T.eq(GetArenaTeamIndexBySize(2), 3)
        T.eq(GetArenaTeamIndexBySize(5), nil)
        T.eq(IsInArenaTeam(), true)
        T.eq(IsArenaTeamCaptain(2), true)
        T.eq(IsArenaTeamCaptain(3), false)
        T.eq(GetNumArenaTeamMembers(2, 1), 2)
        T.eq(GetNumArenaTeamMembers(2, 0), 1)
        T.eq(GetNumArenaTeamMembers(3, 1), 0)
        T.eq(GetArenaTeamRosterSelection(2), 1)
        SetArenaTeamRosterSelection(2, 2)
        T.eq(GetArenaTeamRosterSelection(2), 2)
        T.eq(GetArenaTeamRosterSelection(3), nil)
        SetArenaTeamRosterSelection(2, 3)
        T.eq(GetArenaTeamRosterSelection(2), 2)
        pvp.arenaSeasonUsesTeams = false
        ctx.character({ pvp = pvp })
        return W.J(IsInArenaTeam(), GetArenaTeamIndexBySize(3), GetNumArenaTeamMembers(2, 1),
            GetArenaTeamRosterSelection(2), IsArenaTeamCaptain(2))
    end, W.ERA), "returned [nil|nil|nil|nil|nil]")
end)

test("Era arena inspection reads the separate named snapshot", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ pvp = { arenaSeasonUsesTeams = true, arenaTeams = {
            [2] = { name = "Personal", size = 3 },
        }, inspectArenaTeams = {
            [2] = { name = "Inspected", size = 2, rating = 1666, played = 10, wins = 8,
                playerPlayed = 9, playerRating = 1650, backgroundR = 0.1, backgroundG = 0.2, backgroundB = 0.3,
                emblem = 2, emblemR = 0.4, emblemG = 0.5, emblemB = 0.6,
                border = 3, borderR = 0.7, borderG = 0.8, borderB = 0.9 },
        } } })
        T.eq(GetInspectArenaTeamData(1), nil)
        T.eq(GetArenaTeam(2), "Personal")
        T.raises(function()
            ctx.character({ pvp = { inspectArenaTeams = { { name = "Invalid" } } } })
        end, "pvp.inspectArenaTeams")
        return W.J(GetInspectArenaTeamData(2))
    end, W.ERA), "returned [Inspected|2|1666|10|8|9|1650|0.1|0.2|0.3|2|0.4|0.5|0.6|3|0.7|0.8|0.9]")
end)

test("Forever omits Era arena roster queries", function()
    T.eq(W.ok(9, function()
        return W.J(rawget(_G, "GetArenaTeamIndexBySize"), rawget(_G, "GetNumArenaTeamMembers"),
            rawget(_G, "SetArenaTeamRosterSelection"), rawget(_G, "GetInspectArenaTeamData"))
    end, W.FOREVER), "returned [nil|nil|nil|nil]")
end)

W.finish()
