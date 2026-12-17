local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Legacy finder idle counts remain in the default report", function()
    local _, run = W.ok(9, function() return SearchLFGGetNumResults() end, W.ERA)
    local defaulted
    for _, entry in ipairs(run.emptyCalls or {}) do
        if entry.name == "SearchLFGGetNumResults" then defaulted = entry.defaulted end
    end
    T.eq(defaulted, true)
end)

W.both("Legacy finder queries read their own named snapshot on both clients", function(ctx)
    local shown, total = SearchLFGGetNumResults()
    T.eq(shown, 0)
    T.eq(total, 0)
    T.eq(select("#", SearchLFGGetJoinedID()), 0)
    T.eq(select("#", SearchLFGGetResults(1)), 0)
    T.eq(select("#", SearchLFGGetPartyResults(1, 1)), 0)
    T.eq(select("#", SearchLFGGetEncounterResults(1)), 0)
    ctx.character({ lfg = {
        results = { { searchResultID = 7 } },
        legacySearch = {
            joinedID = 64, totalResults = 3,
            results = {
                {
                    name = "Leader", level = 60, areaName = "Vale", className = "Druid", comment = "Ready",
                    partyMembers = 2, bossKills = 1, gearRating = 42,
                    party = {
                        { name = "Tank", level = 59, areaName = "Crypt", comment = "Here", bossKills = 2, gearRating = 41 },
                    },
                    encounter = { name = "Crypt", encounterMask = 4 },
                },
                {
                    name = "Solo", level = 52, areaName = "Vale", className = "Mage", comment = "",
                    partyMembers = 0, bossKills = 0, gearRating = 0,
                },
            },
        },
    } })
    T.eq(W.J(SearchLFGGetNumResults()), "2|3")
    T.eq(SearchLFGGetJoinedID(), 64)
    T.eq(W.J(SearchLFGGetResults(1)), "Leader|60|Vale|Druid|Ready|2|1|42")
    T.eq(W.J(SearchLFGGetResults(2)), "Solo|52|Vale|Mage||0|0|0")
    T.eq(W.J(SearchLFGGetPartyResults(1, 1)), "Tank|59|Crypt|Here|2|41")
    T.eq(W.J(SearchLFGGetEncounterResults(1)), "Crypt|4")
    T.eq(SearchLFGGetResults(3), nil)
    T.eq(SearchLFGGetPartyResults(1, 2), nil)
    T.eq(SearchLFGGetEncounterResults(2), nil)
    ctx.character({ lfg = false })
    T.eq(SearchLFGGetJoinedID(), nil)
    return W.J(SearchLFGGetNumResults())
end, "returned [0|0]")

W.both("Invalid legacy finder fixtures preserve the prior snapshot", function(ctx)
    ctx.character({ lfg = { legacySearch = { joinedID = 64 } } })
    T.raises(function()
        ctx.character({ lfg = { legacySearch = { results = false } } })
    end, "lfg.legacySearch.results needs a list")
    T.raises(function()
        ctx.character({ lfg = { legacySearch = { totalResults = 0, results = { {} } } } })
    end, "lfg.legacySearch.totalResults needs a count")
    return SearchLFGGetJoinedID()
end, "returned [64]")

W.both("Premade finder can report a failed search with or without a reason", function(ctx)
    local events = W.watch("LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    ctx.character({ lfg = {
        searchFailure = "search timed out", searchCategory = 1,
        activities = { [11] = { categoryID = 1 }, [12] = { categoryID = 2 } },
        results = { { searchResultID = 7, activityIDs = { 11 } }, { searchResultID = 8, activityIDs = { 12 } } },
    } })
    C_LFGList.Search(2)
    local count, ids = C_LFGList.GetSearchResults()
    T.eq(count, 1)
    T.eq(ids[1], 7)
    ctx.character({ lfg = { searchFailure = true } })
    C_LFGList.Search(2)
    ctx.character({ lfg = { searchFailure = false } })
    C_LFGList.Search(2)
    return table.concat(events, ",")
end, "returned [LFG_LIST_SEARCH_FAILED|search timed out,LFG_LIST_SEARCH_FAILED|nil,LFG_LIST_SEARCH_RESULTS_RECEIVED]")

W.finish()
