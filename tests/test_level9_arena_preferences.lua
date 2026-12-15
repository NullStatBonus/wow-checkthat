local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era previous team format stays independent of the current season", function()
    W.withState(9, function(ctx, st)
        local chosen, missing
        st.onChosen = function(name) chosen = name end
        st.onEmpty = function(name) missing = name end
        ctx.character({pvp={arenaSeasonUsesTeams=true}})
        T.eq(select("#", GetPreviousArenaSeasonUsesTeams()), 0)
        T.eq(missing, "GetPreviousArenaSeasonUsesTeams")
        ctx.character({pvp={arenaSeasonUsesTeams=true, previousArenaSeasonUsesTeams=false}})
        T.eq(GetPreviousArenaSeasonUsesTeams(), false)
        T.eq(chosen, "GetPreviousArenaSeasonUsesTeams")
        T.eq(GetCurrentArenaSeasonUsesTeams(), true)
        ctx.character({pvp={arenaSeasonUsesTeams=false, previousArenaSeasonUsesTeams=true}})
        T.eq(GetPreviousArenaSeasonUsesTeams(), true)
        T.eq(GetCurrentArenaSeasonUsesTeams(), false)
        T.eq(select("#", GetPreviousArenaSeasonUsesTeams(1)), 0)
        T.raises(function() ctx.character({pvp={previousArenaSeasonUsesTeams=1}}) end, "previousArenaSeasonUsesTeams")
        T.eq(GetPreviousArenaSeasonUsesTeams(), true)
    end, W.ERA)
end)

test("Era offline roster preference supplies the explicit member filter without changing selection", function()
    W.withState(9, function(ctx, st)
        local chosen, missing = {}, {}
        st.onChosen = function(name) chosen[name] = true end
        st.onEmpty = function(name) missing[name] = true end
        local pvp = {arenaSeasonUsesTeams=true, arenaTeams={{name="Pair",size=2,rosterSelection=1,
            roster={{name="A",rank=0,online=true},{name="B",rank=1,online=false}}}}}
        ctx.character({pvp=pvp})
        SetArenaTeamRosterShowOffline(true)
        T.eq(select("#", GetArenaTeamRosterShowOffline()), 0)
        T.ok(missing.SetArenaTeamRosterShowOffline and missing.GetArenaTeamRosterShowOffline)
        pvp.arenaTeamRosterShowOffline = false
        ctx.character({pvp=pvp})
        local events = W.watch("ARENA_TEAM_ROSTER_UPDATE")
        T.eq(GetNumArenaTeamMembers(1,GetArenaTeamRosterShowOffline()), 1)
        T.eq(select("#", SetArenaTeamRosterShowOffline(true)), 0)
        T.ok(chosen.SetArenaTeamRosterShowOffline and chosen.GetArenaTeamRosterShowOffline)
        T.eq(GetNumArenaTeamMembers(1,GetArenaTeamRosterShowOffline()), 2)
        T.eq(GetNumArenaTeamMembers(1,false), 1)
        SetArenaTeamRosterShowOffline(0)
        SetArenaTeamRosterShowOffline(false, nil)
        T.eq(GetArenaTeamRosterShowOffline(), true)
        T.eq(GetArenaTeamRosterSelection(1), 1)
        SetArenaTeamRosterShowOffline(false)
        T.eq(GetArenaTeamRosterShowOffline(), false)
        T.same(events, {})
        T.raises(function() ctx.character({pvp={arenaTeamRosterShowOffline=1}}) end, "arenaTeamRosterShowOffline")
        pvp.arenaSeasonUsesTeams = false
        ctx.character({pvp=pvp})
        SetArenaTeamRosterShowOffline(true)
        T.eq(select("#", GetArenaTeamRosterShowOffline()), 0)
        T.eq(ctx.character().pvp.arenaTeamRosterShowOffline, false)
    end, W.ERA)
end)

test("Forever omits Era team format and roster settings", function()
    W.ok(9, function(ctx)
        for _, name in ipairs({"GetPreviousArenaSeasonUsesTeams","GetArenaTeamRosterShowOffline","SetArenaTeamRosterShowOffline"}) do
            T.eq(rawget(_G, name), nil)
        end
        for _, key in ipairs({"previousArenaSeasonUsesTeams","arenaTeamRosterShowOffline"}) do
            T.raises(function() ctx.character({pvp={[key]=false}}) end, key)
        end
    end, W.FOREVER)
end)

W.finish()
