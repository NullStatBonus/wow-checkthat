local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era preserves pending choices at each join without entering a queue", function()
    T.eq(W.final(function(ctx, st)
        local chosen = {}
        st.onChosen = function(name) chosen[#chosen+1] = name end
        ctx.character({lfg={traceJoinRequests=true, selected={}, dungeons={
            [11]={category=1}, [12]={category=1}, [33]={category=3},
        }}})
        local events = W.watch("LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "UPDATE_LFG_LIST")
        SetLFGDungeon(1, 12)
        SetLFGDungeon(1, 11)
        local n = select("#", JoinLFG(1))
        ClearAllLFGDungeons(1)
        SetLFGDungeon(1, 11)
        JoinSingleLFG(3, 33)
        JoinLFG(1)
        T.same(ctx.character().lfgJoinRequests, {
            {api="JoinLFG",category=1,ids={12,11}},
            {api="JoinSingleLFG",category=3,ids={33}},
            {api="JoinLFG",category=1,ids={11}},
        })
        T.same(chosen, {"JoinLFG","JoinSingleLFG","JoinLFG"})
        T.same(ctx.character().lfg.selected, { [1]={11} })
        T.same(GetLFGQueuedList(1), {})
        T.same(GetLFGQueuedList(3), {})
        T.same(events, {})
        T.eq(st.character.forReload().lfgJoinRequests, nil)
        ctx.character({reset=true})
        return W.J(n, ctx.character().lfgJoinRequests == nil, C_LFGInfo.IsLFDEnabled(), C_LFGInfo.IsLFREnabled())
    end, W.ERA), "returned [0|true|false|false]")
end)

test("Era unsupported joins retain typed and empty diagnostics", function()
    T.eq(W.final(function(ctx, st)
        local defaults, missing = 0, 0
        st.onDefault = function(name) if name == "JoinLFG" then defaults = defaults + 1 end end
        st.onEmpty = function(name) if name == "JoinSingleLFG" then missing = missing + 1 end end
        local lfg = {selected={[1]={11}},dungeons={[11]={category=1},[12]=true}}
        ctx.character({lfg=lfg})
        JoinLFG(1)
        JoinSingleLFG(1,11)
        lfg.traceJoinRequests = true
        ctx.character({lfg=lfg})
        JoinSingleLFG(1,11,nil)
        JoinSingleLFG(1,99)
        JoinSingleLFG(1,12)
        JoinSingleLFG(3,11)
        JoinSingleLFG(1)
        JoinLFG(1,nil)
        JoinLFG(3)
        ClearAllLFGDungeons(1)
        JoinLFG(1)
        return W.J(defaults,missing,ctx.character().lfgJoinRequests == nil)
    end, W.ERA), "returned [4|6|true]")
end)

test("Era join tracing requires an explicit boolean", function()
    W.charError({lfg={traceJoinRequests=1}}, "traceJoinRequests")
end)

W.finish()
