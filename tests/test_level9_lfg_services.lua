local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever legacy browse replays configured searches and sort orders", function()
    W.ok(9, function(ctx)
        local events = W.watch("UPDATE_LFG_LIST")
        ctx.character({ lfg = { legacySearch = {
            browse = { typeID = 2, dungeonID = 64, sortOrders = { name = { 2, 1 } } },
            totalResults = 3,
            results = {
                { name = "Zed", level = 60, areaName = "Vale", className = "Druid", comment = "", partyMembers = 0, bossKills = 0, gearRating = 0 },
                { name = "Ash", level = 52, areaName = "Vale", className = "Mage", comment = "", partyMembers = 0, bossKills = 0, gearRating = 0,
                  encounter = { name = "Crypt", encounterMask = 4 } },
            },
        } } })
        T.eq(W.J(SearchLFGGetNumResults()), "0|0")
        SearchLFGJoin(1, 64)
        T.eq(SearchLFGGetJoinedID(), nil)
        SearchLFGJoin(2, 64)
        T.eq(SearchLFGGetJoinedID(), 64)
        T.eq(W.J(SearchLFGGetNumResults()), "2|3")
        T.eq(SearchLFGGetResults(1), "Zed")
        SearchLFGSort("healer")
        SearchLFGSort("name")
        T.eq(SearchLFGGetResults(1), "Ash")
        T.eq(W.J(SearchLFGGetEncounterResults(1)), "Crypt|4")
        RefreshLFGList()
        SearchLFGLeave()
        SearchLFGLeave()
        T.eq(SearchLFGGetJoinedID(), nil)
        T.eq(W.J(SearchLFGGetNumResults()), "0|0")
        T.same(events, { "UPDATE_LFG_LIST", "UPDATE_LFG_LIST", "UPDATE_LFG_LIST", "UPDATE_LFG_LIST" })
    end, W.FOREVER)
end)

test("Forever legacy listing comments update the server tuple", function()
    W.ok(9, function(ctx)
        local events = W.watch("LFG_UPDATE")
        ctx.character({ lfg = {
            legacySearch = {},
            dungeons = { [64] = { name = "Crypt" } },
            queue = { id = 64, category = LE_LFG_CATEGORY_LFR, mode = "listed", comment = "Old" },
        } })
        T.eq(select(6, GetLFGInfoServer(LE_LFG_CATEGORY_LFR)), "Old")
        SetLFGComment("Ready")
        T.eq(select(6, GetLFGInfoServer(LE_LFG_CATEGORY_LFR)), "Ready")
        SetLFGComment("Ready")
        SetLFGComment(7)
        SetLFGComment("")
        T.eq(select(6, GetLFGInfoServer(LE_LFG_CATEGORY_LFR)), "")
        T.same(events, { "LFG_UPDATE", "LFG_UPDATE" })
    end, W.FOREVER)
end)

test("Forever raid choice order reads the configured dungeon IDs and headers", function()
    W.ok(9, function(ctx)
        ctx.character({ lfg = {
            dungeons = { [64] = { name = "Crypt" }, [93] = { name = "Vault" } },
            raidChoiceOrder = { -2, 93, 64 },
        } })
        T.same(GetLFRChoiceOrder(), { -2, 93, 64 })
        local out = { 64, 93, -4, 65 }
        T.eq(GetLFRChoiceOrder(out), out)
        T.same(out, { -2, 93, 64 })
    end, W.FOREVER)
end)

test("Legacy browse in Era leaves the original snapshot available", function()
    W.ok(9, function(ctx)
        local events = W.watch("UPDATE_LFG_LIST", "LFG_UPDATE")
        ctx.character({ lfg = { legacySearch = {
            joinedID = 64,
            browse = { typeID = 2, dungeonID = 64 },
        } } })
        SearchLFGLeave()
        SearchLFGJoin(2, 64)
        RefreshLFGList()
        SetLFGComment("Ready")
        T.eq(SearchLFGGetJoinedID(), 64)
        T.same(events, {})
    end, W.ERA)
end)

test("Legacy browse rejects a sort order that repeats a result", function()
    W.ok(9, function(ctx)
        local row = { name = "Ash", level = 52, areaName = "Vale", className = "Mage",
            comment = "", partyMembers = 0, bossKills = 0, gearRating = 0 }
        T.raises(function()
            ctx.character({ lfg = { legacySearch = {
                browse = { typeID = 2, dungeonID = 64, sortOrders = { name = { 2, 2 } } },
                results = { row, row },
            } } })
        end, "lfg.legacySearch.browse sort order must cover each result")
    end, W.FOREVER)
end)

W.finish()
