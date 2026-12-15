local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever quest skill queries read the open quest and inherit logged rewards", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({
            quests = { { id = 7, title = "Training", rewardSkill = { name = "Mining", icon = 73, points = 4, skillLineID = 186 } } },
            questgiver = { active = { { id = 7, title = "Training" } }, available = { { id = 8, title = "Travel" } } },
        })
        SelectActiveQuest(1)
        local function replace(skill)
            ctx.character({ questgiver = { current = { id = 8, title = "Travel", rewardSkill = skill } } })
        end
        T.raises(function() replace("Mining") end, "quest.rewardSkill")
        T.raises(function() replace({ points = -1 }) end, "quest.rewardSkill.points")
        local reward = W.J(GetRewardNumSkillUps(), GetRewardSkillLineID(), W.J(GetRewardSkillPoints()))
        SelectAvailableQuest(1)
        return W.J(reward, GetRewardNumSkillUps(), GetRewardSkillLineID())
    end, W.FOREVER), "returned [4|186|Mining|73|4|nil|nil]")
end)

test("Era quest talent and currency queries read the offer and configured capacity", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({
            quests = { maxRewardCurrencies = 4 },
            questgiver = { available = {
                { id = 7, title = "Training", rewardTalentPoints = 2, rewardCurrencies = { { currencyID = 3, totalRewardAmount = 5 } } },
                { id = 8, title = "Travel" },
            } },
        })
        SelectAvailableQuest(1)
        local reward = W.J(GetRewardTalentPoints(), GetNumRewardCurrencies(), GetMaxRewardCurrencies())
        SelectAvailableQuest(2)
        ctx.character({ quests = {} })
        return W.J(reward, GetRewardTalentPoints(), GetNumRewardCurrencies(), GetMaxRewardCurrencies())
    end, W.ERA), "returned [2|1|4|0|0|nil]")
end)

test("Era quest POI icon distinguishes pending and complete quests", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = {
            { id = 7, title = "Travel", complete = false, x = 0.25, y = 0.5, poiObjective = -1 },
            { id = 8, title = "Training", complete = true, x = 0, y = 1, poiObjective = 0 },
            { id = 9, title = "Report" },
        } })
        return W.J(W.J(QuestPOIGetIconInfo(7)), W.J(QuestPOIGetIconInfo(8)), QuestPOIGetIconInfo(9))
    end, W.ERA), "returned [false|0.25|0.5|-1|true|0|1|0|nil]")
end)

W.finish()
