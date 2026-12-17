local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever panel close methods only close their matching interaction once", function()
    T.eq(W.ok(9, function(ctx)
        local kind = Enum.PlayerInteractionType
        local manager = C_PlayerInteractionManager
        local hidden = W.watch("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
        for i, pair in ipairs({
            {kind.ChromieTime, C_ChromieTime.CloseUI},
            {kind.ContributionCollector, C_ContributionCollector.Close},
            {kind.ItemInteraction, C_ItemInteraction.CloseUI},
            {kind.IslandQueue, C_IslandsQueue.CloseIslandsQueueScreen},
        }) do
            ctx.character({interaction={type=pair[1]}})
            if i == 1 then C_ContributionCollector.Close() else C_ChromieTime.CloseUI() end
            assert(manager.IsInteractingWithNpcOfType(pair[1]))
            pair[2]()
            pair[2]()
            assert(not manager.IsInteractingWithNpcOfType(pair[1]), i)
            assert(hidden[i] == W.J("PLAYER_INTERACTION_MANAGER_FRAME_HIDE",pair[1]))
        end
        return #hidden
    end, W.FOREVER), "returned [4]")
end)

test("Forever island queue reports configured difficulty rewards and interaction changes", function()
    T.eq(W.ok(9, function(ctx)
        local queue, kind = C_IslandsQueue, Enum.PlayerInteractionType.IslandQueue
        local events = W.watch("ISLANDS_QUEUE_OPEN", "ISLANDS_QUEUE_CLOSE")
        local row = {type=kind, maxGroupSize=3, difficulties={{difficultyId=7,previewRewardQuestId=42}}}
        ctx.character({interaction=row})
        ctx.character({interaction=row})
        queue.GetIslandDifficultyInfo()[1].difficultyId = 5
        local ok = pcall(ctx.character, {interaction={type=kind, difficulties={{difficultyId=9}}}})
        local info = queue.GetIslandDifficultyInfo()[1]
        local size = queue.GetIslandsMaxGroupSize()
        queue.CloseIslandsQueueScreen()
        return W.J(ok, info.difficultyId, info.previewRewardQuestId, size, table.concat(events, ","))
    end, W.FOREVER), "returned [false|7|42|3|ISLANDS_QUEUE_OPEN,ISLANDS_QUEUE_CLOSE]")
end)

test("Forever contribution request waits for a new fixture before completing", function()
    T.eq(W.ok(9, function(ctx)
        local api, result = C_ContributionCollector, Enum.ContributionResult
        local q = { activeContributions = {7,8}, contributions = {
            [7]={result=result.Success,hasPending=false},
            [8]={result=result.IncorrectState,hasPending=false},
            [9]={result=result.Success,hasPending=false},
        }}
        ctx.character({quests=q, interaction={type=Enum.PlayerInteractionType.ContributionCollector}})
        local seen = W.watch("CONTRIBUTION_COLLECTOR_PENDING")
        api.Contribute(8)
        api.Contribute(9)
        api.Contribute(7)
        api.Contribute(7)
        local pending = api.HasPendingContribution(7)
        ctx.character({quests=q})
        api.Close()
        api.Contribute(7)
        return W.J(pending, api.HasPendingContribution(7), table.concat(seen,","))
    end, W.FOREVER), "returned [true|false|CONTRIBUTION_COLLECTOR_PENDING|7|true|0,CONTRIBUTION_COLLECTOR_PENDING|7|false|0]")
end)

test("Era lacks the four Forever interaction namespaces", function()
    T.eq(W.ok(9, function()
        return W.J(type(C_ChromieTime), type(C_ContributionCollector), type(C_IslandsQueue), type(C_ItemInteraction))
    end, W.ERA), "returned [nil|nil|nil|nil]")
end)

W.finish()
