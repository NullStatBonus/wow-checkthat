local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era arena queries read an explicit season and indexed roster", function()
    T.eq(W.ok(9, function(ctx)
        local pvp = { arenaSeasonUsesTeams = true, arenaTeams = {
            [2] = { name = "Example Team", size = 3, rating = 1500, played = 8, wins = 5,
                seasonPlayed = 20, seasonWins = 12, playerPlayed = 7, seasonPlayerPlayed = 19,
                rank = 4, playerRating = 1490, backgroundR = 0.1, backgroundG = 0.2, backgroundB = 0.3,
                emblem = 2, emblemR = 0.4, emblemG = 0.5, emblemB = 0.6,
                border = 3, borderR = 0.7, borderG = 0.8, borderB = 0.9,
                roster = { { name = "Captain", rank = 0, level = 60, class = "Mage", online = false,
                    played = 7, wins = 4, seasonPlayed = 19, seasonWins = 11, rating = 1490 } } },
        } }
        T.eq(GetCurrentArenaSeasonUsesTeams(), nil)
        ctx.character({ pvp = pvp })
        T.eq(GetCurrentArenaSeasonUsesTeams(), true)
        T.eq(GetArenaTeam(1), nil)
        T.eq(GetArenaTeamRosterInfo(2, 2), nil)
        T.eq(W.J(GetArenaTeam(2)), "Example Team|3|1500|8|5|20|12|7|19|4|1490|0.1|0.2|0.3|2|0.4|0.5|0.6|3|0.7|0.8|0.9")
        T.eq(W.J(GetArenaTeamRosterInfo(2, 1)), "Captain|0|60|Mage|false|7|4|19|11|1490")
        T.raises(function() ctx.character({ pvp = { arenaSeasonUsesTeams = 1 } }) end, "pvp.arenaSeasonUsesTeams")
        T.raises(function() ctx.character({ pvp = { arenaTeams = { { name = "Missing size" } } } }) end, "pvp.arenaTeams")
        pvp.arenaSeasonUsesTeams = false
        ctx.character({ pvp = pvp })
        T.eq(GetCurrentArenaSeasonUsesTeams(), false)
        T.eq(GetArenaTeam(2), nil)
        T.eq(GetArenaTeamRosterInfo(2, 1), nil)
        ctx.character({ pvp = false })
        return GetCurrentArenaSeasonUsesTeams() == nil
    end, W.ERA), "returned [true]")
end)

test("Era season numbers are independent of team availability", function()
    T.eq(W.ok(9, function(ctx)
        local idle = W.J(GetCurrentArenaSeason(), GetPreviousArenaSeason())
        ctx.character({ pvp = { season = 5, previousArenaSeason = 3, arenaSeasonUsesTeams = false } })
        local active = W.J(GetCurrentArenaSeason(), GetPreviousArenaSeason())
        ctx.character({ pvp = false })
        return W.J(idle, active, GetCurrentArenaSeason(), GetPreviousArenaSeason())
    end, W.ERA), "returned [0|0|5|3|0|0]")
end)

test("Forever has no legacy arena team query globals", function()
    T.eq(W.ok(9, function()
        return W.J(rawget(_G, "GetCurrentArenaSeasonUsesTeams"), rawget(_G, "GetArenaTeam"), rawget(_G, "GetArenaTeamRosterInfo"))
    end, W.FOREVER), "returned [nil|nil|nil]")
end)

W.finish()
