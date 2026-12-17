local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era team arena and skirmish requests use Classic button arguments", function()
    W.withState(9, function(ctx, st)
        local missed, chosen = {}, {}
        st.onEmpty = function(name) missed[name] = true end
        st.onChosen = function(name) chosen[name] = true end
        local pvp = { arenaTeams = { { name = "Pair", size = 2 } }, skirmishes = { [2] = {} } }
        ctx.character({pvp=pvp})
        JoinArena(1, 1, 1)
        JoinSkirmish(3)
        T.eq(ctx.character().pvp.arenaJoinRequest, nil)
        T.eq(ctx.character().pvp.skirmishRequest, nil)
        T.ok(missed.JoinArena and missed.JoinSkirmish)
        pvp.arenaSeasonUsesTeams = true
        ctx.character({pvp=pvp})
        local events = W.watch("UPDATE_BATTLEFIELD_STATUS")
        JoinArena()
        JoinArena(1, 1)
        JoinArena(2, 1, 1)
        JoinArena(1, 1, 1, nil)
        JoinSkirmish(2, true)
        T.eq(ctx.character().pvp.arenaJoinRequest, nil)
        T.eq(ctx.character().pvp.skirmishRequest, nil)
        T.eq(select("#", JoinArena(1, 1, 1)), 0)
        T.same(ctx.character().pvp.arenaJoinRequest, {teamIndex=1})
        JoinSkirmish(2, 1)
        T.same(ctx.character().pvp.skirmishRequest, {arenaID=2,asGroup=true})
        JoinSkirmish(2)
        T.same(ctx.character().pvp.skirmishRequest, {arenaID=2,asGroup=false})
        T.ok(chosen.JoinArena and chosen.JoinSkirmish)
        T.eq(ctx.character().pvp.queues, nil)
        T.eq(ctx.character().pvp.match, nil)
        T.same(events, {})
        local saved = st.character.forReload().pvp
        T.eq(saved.arenaJoinRequest, nil)
        T.eq(saved.skirmishRequest, nil)
    end, W.ERA)
end)

test("Era rated battleground intent requires both explicit gates", function()
    W.withState(9, function(ctx, st)
        local chosen = {}
        st.onChosen = function(name) chosen[name] = true end
        local options = {wargameBattlegrounds=false,ratedBattlegrounds=false,ratedArenas=false,
            ratedSoloShuffle=false,ratedBGBlitz=false}
        local pvp = {options=options,ratedAllowed=true,rewardsAvailable=true}
        ctx.character({pvp=pvp})
        JoinRatedBattlefield()
        T.eq(ctx.character().pvp.ratedQueueRequest, nil)
        options.ratedBattlegrounds, pvp.ratedAllowed = true, false
        ctx.character({pvp=pvp})
        JoinRatedBattlefield()
        T.eq(ctx.character().pvp.ratedQueueRequest, nil)
        pvp.ratedAllowed = true
        ctx.character({pvp=pvp})
        JoinRatedBattlefield(1)
        T.eq(ctx.character().pvp.ratedQueueRequest, nil)
        JoinRatedBattlefield()
        T.eq(ctx.character().pvp.ratedQueueRequest, "battleground")
        T.eq(ctx.character().pvp.queues, nil)
        RequestPVPOptionsEnabled()
        RequestPVPRewards()
        T.ok(chosen.JoinRatedBattlefield and chosen.RequestPVPOptionsEnabled and chosen.RequestPVPRewards)
        T.raises(function() ctx.character({pvp={options={}}}) end, "pvp.options")
        T.raises(function() ctx.character({pvp={rewardsAvailable=1}}) end, "pvp.rewardsAvailable")
    end, W.ERA)
end)

W.finish()
