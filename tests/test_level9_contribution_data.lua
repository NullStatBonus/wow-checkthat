local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever contribution map pins and creature lists preserve their native shapes", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = {
            contributionCollectorsByMap = { [12] = {
                { areaPoiID = 31, position = { x = 0.25, y = 0.75 }, name = "Collector",
                    atlasName = "collector-pin", collectorCreatureID = 55 },
            } },
            contributionsByCreature = { [55] = { 9, 7 }, [56] = { 8 } },
            activeContributions = { 8, 9, 7 },
        } })
        local c = C_ContributionCollector
        local pin = c.GetContributionCollectorsForMap(12)[1]
        local x, y = pin.position:GetXY()
        local before = W.J(pin.areaPoiID, x, y, pin.name, pin.atlasName, pin.collectorCreatureID,
            W.J(c.GetManagedContributionsForCreatureID(55)), W.J(c.GetManagedContributionsForCreatureID(56)),
            W.J(c.GetActive()), #c.GetContributionCollectorsForMap(99))
        pin.position.x = 1
        local again = c.GetContributionCollectorsForMap(12)[1].position:GetXY()
        ctx.character({ quests = {} })
        return W.J(before, again, #c.GetContributionCollectorsForMap(12),
            select("#", c.GetManagedContributionsForCreatureID(55)), select("#", c.GetActive()))
    end, W.FOREVER), "returned [31|0.25|0.75|Collector|collector-pin|55|9|7|8|8|9|7|0|0.25|0|0|0]")
end)

test("Forever contribution state and appearance use the requested contribution and state", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = { contributions = {
            [7] = { name = "Workshop", description = "Build it", orderIndex = 2, result = 4,
                state = { contributionState = 1, contributionPercentageComplete = 0.5, startTime = 1100 },
                appearanceByState = { [1] = { stateName = "Building", stateColor = { r = 1, g = 0.5, b = 0 },
                    tooltipLine = "%s complete", tooltipUseTimeRemaining = false, statusBarAtlas = "bar",
                    borderAtlas = "border", bannerAtlas = "banner" } },
                atlases = { [1] = "building" }, buffs = { 71, 72 }, hasPending = false },
            [8] = { state = { contributionState = 2, contributionPercentageComplete = 1,
                timeOfNextStateChange = 1400, startTime = 1200 }, hasPending = true },
        } } })
        local c = C_ContributionCollector
        local state, progress, nextChange, startTime = c.GetState(7)
        local a = c.GetContributionAppearance(7, state)
        local r, g, b = a.stateColor:GetRGB()
        a.stateName = "changed"
        local _, _, nextChange8 = c.GetState(8)
        return W.J(c.GetName(7), c.GetDescription(7), c.GetOrderIndex(7), c.GetContributionResult(7),
            state, progress, nextChange == nil, startTime, nextChange8, r, g, b,
            c.GetContributionAppearance(7, state).stateName, a.tooltipLine, a.tooltipUseTimeRemaining,
            a.statusBarAtlas, a.borderAtlas, a.bannerAtlas, c.GetContributionAppearance(7, 2) == nil,
            c.GetAtlases(7)[1], W.J(c.GetBuffs(7)), c.HasPendingContribution(7), c.HasPendingContribution(8))
    end, W.FOREVER), "returned [Workshop|Build it|2|4|1|0.5|true|1100|1400|1|0.5|0|Building|%s complete|false|bar|border|banner|true|building|71|72|false|true]")
end)

test("Forever contribution queries return documented or typed defaults without fixtures", function()
    T.eq(W.ok(9, function()
        local c = C_ContributionCollector
        local state, amount, nextChange, startTime = c.GetState(7)
        local atlases = c.GetAtlases(7)
        atlases[0] = "changed"
        return W.J(state == Enum.ContributionState.None, amount, nextChange == nil, startTime,
            next(c.GetAtlases(7)) == nil, c.GetName(7) == "", c.GetDescription(7) == "", c.GetOrderIndex(7),
            c.HasPendingContribution(7), c.GetContributionAppearance(7, state) == nil,
            c.GetContributionResult(7) == nil, select("#", c.GetBuffs(7)))
    end, W.FOREVER), "returned [true|0|true|0|true|true|true|0|false|true|true|0]")
end)

test("Classic Era lacks the Forever contribution namespace", function()
    T.eq(W.ok(9, function() return C_ContributionCollector == nil end), "returned [true]")
end)

W.finish()
