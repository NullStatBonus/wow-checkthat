local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever quest item usability checks the item location, target and range", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({
            bags = { [0] = { slots = { 41, 42 } } },
            target = { name = "Object", questItemRanges = { [41] = false, [42] = true } },
        })
        local first = ItemLocation:CreateFromBagAndSlot(0, 1)
        local second = ItemLocation:CreateFromBagAndSlot(0, 2)
        local empty = ItemLocation:CreateFromBagAndSlot(0, 3)
        local canUse = C_QuestItemUse.CanUseQuestItemOnObject
        local before = W.J(canUse(first, "target", false), canUse(first, "target", true),
            canUse(second, "target", true), canUse(empty, "target", true), canUse(first, "focus", false))
        ctx.character({ target = false })
        return W.J(before, canUse(first, "target", false))
    end, W.FOREVER), "returned [true|false|true|false|false|false]")
end)

test("Forever contribution reward queries read the requested contribution and its resource costs", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = { contributions = {
            [7] = { rewardQuestID = 71, awaitingRewardQuestData = true, currencyID = 19, currencyAmount = 12 },
            [8] = { rewardQuestID = 81, awaitingRewardQuestData = false, itemID = 51, itemCount = 3 },
        } } })
        local c = C_ContributionCollector
        local before = W.J(c.GetRewardQuestID(7), c.GetRewardQuestID(8), c.IsAwaitingRewardQuestData(7),
            c.IsAwaitingRewardQuestData(8), W.J(c.GetRequiredContributionCurrency(7)),
            W.J(c.GetRequiredContributionItem(8)), select("#", c.GetRequiredContributionItem(7)))
        ctx.character({ quests = {} })
        return W.J(before, c.GetRewardQuestID(7), c.IsAwaitingRewardQuestData(7))
    end, W.FOREVER), "returned [71|81|true|false|19|12|51|3|0|0|false]")
end)

W.finish()
