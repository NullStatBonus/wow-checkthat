local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J, watch = W.ok, W.J, W.watch

test("Forever Islands queue requests only a difficulty from the open interaction", function()
    T.eq(ok(9, function(ctx)
        local api, kind = C_IslandsQueue, Enum.PlayerInteractionType.IslandQueue
        local interaction = { type = kind, difficulties = { { difficultyId = 7, previewRewardQuestId = 42 },
            { difficultyId = 8, previewRewardQuestId = 43 } } }
        ctx.character({ interaction = interaction })
        api.QueueForIsland(9)
        local rejected = ctx.character().interaction.requestedDifficultyID == nil
        api.QueueForIsland(7)
        local requested = ctx.character().interaction.requestedDifficultyID
        api.CloseIslandsQueueScreen()
        api.QueueForIsland(8)
        return J(rejected, requested, ctx.character().interaction.requestedDifficultyID, C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind))
    end, W.FOREVER), "returned [true|7|7|false]")
end)

test("Forever Islands preloads the configured reward through the quest cache", function()
    T.eq(ok(9, function(ctx)
        local api, kind = C_IslandsQueue, Enum.PlayerInteractionType.IslandQueue
        ctx.character({ interaction = { type = kind, difficulties = { { difficultyId = 7, previewRewardQuestId = 42 } } },
            quests = { { id = 42, title = "Island reward", rewardData = false },
                { id = 43, title = "Other reward", rewardData = false } } })
        local seen = watch("QUEST_DATA_LOAD_RESULT")
        api.RequestPreloadRewardData(43)
        api.RequestPreloadRewardData(42)
        api.RequestPreloadRewardData(42)
        ctx.advance(0)
        return table.concat(seen, ",")
    end, W.FOREVER), "returned [QUEST_DATA_LOAD_RESULT|42|true]")
    T.eq(ok(9, function() return type(C_IslandsQueue) end, W.ERA), "returned [nil]")
end)

finish()
