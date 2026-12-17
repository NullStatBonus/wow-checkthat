local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("both clients announce an available achievement list once per arrival", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local events = W.watch("RECEIVED_ACHIEVEMENT_LIST")
            ctx.character({ achievements = {} })
            ctx.character({ achievements = { available = true, [7] = { name = "Win" } } })
            ctx.character({ achievements = { available = true, [7] = { name = "Win again" } } })
            return W.J(CanShowAchievementUI(), #events, events[1])
        end, toc), "returned [true|1|RECEIVED_ACHIEVEMENT_LIST]")
    end
end)

test("Forever publishes only the current achievement search after the request", function()
    T.eq(W.ok(9, function(ctx)
        local events = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ACHIEVEMENT_SEARCH_UPDATED")
        frame:SetScript("OnEvent", function(_, event, ...)
            events[#events + 1] = W.J(event, select("#", ...), GetFilteredAchievementID(1))
        end)
        ctx.character({ achievements = { available = true, [7] = { name = "Race" }, [8] = { name = "Win" } } })
        SetAchievementSearchString("race")
        SetAchievementSearchString("win")
        local early = W.J(#events, GetFilteredAchievementID(1))
        ctx.advance(0)
        SetAchievementSearchString("race")
        ClearAchievementSearchString()
        ctx.advance(0)
        return W.J(early, #events, events[1])
    end, W.FOREVER), "returned [0|8|1|ACHIEVEMENT_SEARCH_UPDATED|0|8]")
end)

test("Forever announces completion of existing bonus scenario criteria", function()
    T.eq(W.ok(9, function(ctx)
        local scenario = { scenarioID = 1, steps = {
            [1] = { criteria = { { criteriaID = 3, completed = false } } },
            [2] = { isBonusStep = true, criteria = { { criteriaID = 7, completed = false } } },
        } }
        local events = W.watch("CRITERIA_COMPLETE")
        ctx.state({ scenario = scenario })
        scenario.steps[1].criteria[1].completed = true
        scenario.steps[2].criteria[1].completed = true
        ctx.state({ scenario = scenario })
        ctx.state({ scenario = scenario })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [CRITERIA_COMPLETE|7]")
end)

W.finish()
