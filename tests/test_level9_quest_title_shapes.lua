local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era quest title distinguishes the quest ID from the show-ID flag", function()
    W.ok(9, function(ctx)
        ctx.character({ quests = { { title = "Zone", header = true },
            { id = 413, title = "Delivery", level = 10, complete = true, suggestedGroup = 3 } } })
        T.eq(W.J(GetQuestLogTitle(0)), "nil|0|nil|false|false|nil|1|0|false|false|false|false|false|false|false|false|false")
        T.eq(W.J(GetQuestLogTitle(1)), "Zone|0|nil|true|false|nil|1|0|false|false|false|false|false|false|false|false|false")
        T.eq(W.J(GetQuestLogTitle(2)), "Delivery|10|nil|false|false|1|1|413|false|false|false|false|false|false|false|false|false")
        ctx.character({ location = { mapID = 1411 }, quests = { { id = 72, title = "Report", level = 11, mapID = 1411,
            displayQuestID = true, questTag = "Group", startEvent = true, isStory = true, hasLocalPOI = true } } })
        T.eq(W.J(GetQuestLogTitle(1)), "Report|11|Group|false|false|nil|1|72|true|true|true|true|false|false|true|false|false")
    end, W.ERA)
end)
for _, client in ipairs(W.BOTH) do
    test(client[1] .. " quest XP preserves total and client-specific base reward", function()
        W.ok(9, function(ctx)
            local forever = client[1] == "forever"
            T.eq(W.J(GetQuestLogRewardXP()), forever and "0|0" or "0")
            ctx.character({ quests = { { id = 1, title = "First", rewardXP = 430 },
                { id = 2, title = "Second", rewardXP = 500, baseRewardXP = 400 } } })
            T.eq(W.J(GetQuestLogRewardXP(1)), forever and "430|430" or "430")
            T.eq(W.J(GetQuestLogRewardXP(2)), forever and "500|400" or "500")
        end, client[2])
    end)
end
W.finish()
