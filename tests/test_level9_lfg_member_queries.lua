local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era suggested group size follows the open quest", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ questgiver = { available = { { id = 7, title = "Patrol", suggestedGroup = 3 },
            { id = 8, title = "Report" } } } })
        local closed = GetSuggestedGroupNum()
        SelectAvailableQuest(1)
        local group = GetSuggestedGroupNum()
        SelectAvailableQuest(2)
        return W.J(closed, group, GetSuggestedGroupNum())
    end, W.ERA), "returned [0|3|0]")
end)

test("Forever dungeon cap bar uses the dungeon's configured cap", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ lfg = { dungeons = { [21] = { rewardCap = {
            currencyID = 7, currencyQuantity = 2, specificQuantity = 3, specificLimit = 9,
            overallQuantity = 6, overallLimit = 18, periodPurseQuantity = 0, periodPurseLimit = 0,
            purseQuantity = 5, purseLimit = 11, isWeekly = false,
        } }, [22] = {} } } })
        return W.J(W.J(GetLFGDungeonRewardCapBarInfo(21)), (GetLFGDungeonRewardCapBarInfo(22)),
            (GetLFGDungeonRewardCapBarInfo(99)))
    end, W.FOREVER), "returned [7|21|3|9|6|18|0|0|5|11|nil|nil]")
end)

W.finish()
