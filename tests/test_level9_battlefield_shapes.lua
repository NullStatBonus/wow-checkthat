local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function sameTuple(expected, ...)
    assert(select("#", ...) == expected.n)
    for i = 1, expected.n do
        assert(select(i, ...) == expected[i], "slot " .. i)
    end
end

test("Era battlefield getters preserve idle and populated tuple positions", function()
    W.ok(9, function(ctx)
        sameTuple({ n = 15, "none", nil, 0, 0, 0, 0, false, false, false }, GetBattlefieldStatus(1))
        sameTuple({ n = 14, nil, nil, 0, 0, 0, 0, 0, 0, [12] = 0, [13] = 0, [14] = 0 }, GetBattlefieldScore(1))
        ctx.character({ pvp = {
            queues = { { status = "queued", mapName = "Warsong Gulch", instanceID = 7, minLevel = 10,
                maxLevel = 19, teamSize = 10, registeredMatch = true, eligibleInQueue = true,
                waitingOnOtherActivity = false, asGroup = true, longDescription = "Queue" } },
            scores = { { name = "Ash", killingBlows = 3, rank = 2, race = "Orc", class = "Warrior",
                classToken = "WARRIOR", healingDone = 9, ratingChange = 5, prematchMMR = 1500 } },
        } })
        sameTuple({ n = 15, "queued", "Warsong Gulch", 7, 10, 19, 10, true, true, false, [13] = true,
            [15] = "Queue" }, GetBattlefieldStatus(1))
        sameTuple({ n = 14, "Ash", 3, 0, 0, 0, 0, 2, "Orc", "Warrior", "WARRIOR", 0, 9, 5, 1500 },
            GetBattlefieldScore(1))
    end, W.ERA)
end)

test("Forever battlefield getters preserve idle and populated tuple positions", function()
    W.ok(9, function(ctx)
        sameTuple({ n = 12, "none", nil, 0, false, false, [12] = false }, GetBattlefieldStatus(1))
        sameTuple({ n = 17, nil, 0, 0, 0, 0, 0, nil, nil, nil, 0, 0, 0, 0, 0, 0, nil, 0 }, GetBattlefieldScore(1))
        ctx.character({ pvp = {
            queues = { { status = "confirm", mapName = "Arena", teamSize = 3, registeredMatch = true, suspendedQueue = true,
                queueType = "arena", gameType = 2, role = "HEALER", asGroup = true, shortDescription = "Arena",
                longDescription = "Arena Queue", isSoloQueued = false } },
            scores = { { name = "Ash", killingBlows = 3, honorableKills = 4, deaths = 1, honorGained = 10, faction = 1,
                raceName = "Orc", className = "Warrior", classToken = "WARRIOR", damageDone = 2, healingDone = 9,
                rating = 1400, ratingChange = 5, preMatchMMR = 1500, mmrChange = 8, talentSpec = "Arms", honorLevel = 12 } },
        } })
        sameTuple({ n = 12, "confirm", "Arena", 3, true, true, "arena", 2, "HEALER", true, "Arena", "Arena Queue", false },
            GetBattlefieldStatus(1))
        sameTuple({ n = 17, "Ash", 3, 4, 1, 10, 1, "Orc", "Warrior", "WARRIOR", 2, 9, 1400, 5, 1500, 8, "Arms", 12 },
            GetBattlefieldScore(1))
    end, W.FOREVER)
end)

test("Forever score sorting reads both the API and older fixture spelling for prematch rating", function()
    W.ok(9, function(ctx)
        ctx.character({ pvp = { scores = {
            { name = "Oak", prematchMMR = 10 }, { name = "Elm", preMatchMMR = 20 },
        } } })
        SortBattlefieldScoreData("mmrPre")
        T.eq(GetBattlefieldScore(1), "Elm")
        T.eq(select(14, GetBattlefieldScore(2)), 10)
    end, W.FOREVER)
end)
W.finish()
