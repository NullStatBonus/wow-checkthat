local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("latest statistic queries unpack the current character and comparison lists", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({
                target = { guid = "Player-1-00000002", name = "Scout" },
                achievements = {
                    available = true,
                    latestUpdatedStats = { 19, 12 },
                    comparisons = { target = { latestUpdatedStats = { 12, 19 } } },
                    [12] = { name = "Races", statistic = 3 },
                    [19] = { name = "Duels", statistic = 5 },
                },
            })
            local player = W.J(GetLatestUpdatedStats())
            local before = select("#", GetLatestUpdatedComparisonStats())
            local selected = SetAchievementComparisonUnit("target")
            local comparison = W.J(GetLatestUpdatedComparisonStats())
            ClearAchievementComparisonUnit()
            return W.J(player, before, selected, comparison, select("#", GetLatestUpdatedComparisonStats()))
        end, toc), "returned [19|12|0|true|12|19|0]")
    end
end)

test("Forever achievement UI sends search tab and focused achievement to native state", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ achievements = { available = true, [27] = { name = "Win" } } })
        SwitchAchievementSearchTab(3)
        SetFocusedAchievement(27)
        local selection = ctx.character().achievements
        SetFocusedAchievement()
        return W.J(selection.searchTabIndex, selection.focusedAchievementID,
            ctx.character().achievements.focusedAchievementID == nil)
    end, W.FOREVER), "returned [3|27|true]")
end)

test("achievement requests before a catalog arrives use empty statistic lists", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        W.ok(9, function(ctx)
            assert(select("#", GetLatestUpdatedStats()) == 0)
            assert(select("#", GetLatestUpdatedComparisonStats()) == 0)
            SwitchAchievementSearchTab(2)
            assert(ctx.character().achievements.searchTabIndex == 2)
            ctx.character({ achievements = false })
            if SetFocusedAchievement then
                SetFocusedAchievement(14)
                assert(ctx.character().achievements.focusedAchievementID == 14)
            end
        end, toc)
    end
end)

test("latest statistics require ordered lists of IDs", function()
    W.ok(9, function(ctx)
        T.raises(function() ctx.character({ achievements = { latestUpdatedStats = { 0 } } }) end, "latestUpdatedStats")
        T.raises(function()
            ctx.character({ achievements = { comparisons = { target = { latestUpdatedStats = "bad" } } } })
        end, "latestUpdatedStats")
    end)
end)

W.finish()
