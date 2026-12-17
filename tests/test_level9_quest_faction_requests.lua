local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever quest faction processing records the selected reward request", function()
    W.ok(9, function(ctx)
        local function request() return ctx.character().quests.rewardFactionRequest end
        ctx.character({ quests = {
            { id = 11, title = "Hidden rewards", showRewards = false },
            { id = 12, title = "Visible rewards", reputationRewards = { { factionID = 7, rewardAmount = 20 } } },
        } })
        ProcessQuestLogRewardFactions()
        T.eq(request(), nil)
        C_QuestLog.SetSelectedQuest(11)
        ProcessQuestLogRewardFactions()
        T.eq(request(), nil)
        C_QuestLog.SetSelectedQuest(12)
        ProcessQuestLogRewardFactions(11)
        T.eq(request(), nil)
        T.eq(select("#", ProcessQuestLogRewardFactions()), 0)
        T.eq(request(), 12)
        T.eq(W.J(GetQuestLogRewardFactionInfo(1)), "7|20")
    end, W.FOREVER)
end)

W.finish()
