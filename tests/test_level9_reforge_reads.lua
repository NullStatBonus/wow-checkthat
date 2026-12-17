local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era selected reforge items expose explicit stats and options", function()
    W.ok(9, function(ctx)
        local api = C_Reforge
        T.eq(api.GetNumReforgeOptions(), 0)
        T.same(api.GetReforgeItemStats(), {})
        T.same(api.GetSourceReforgeStats(), {})
        T.same(api.GetDestinationReforgeStats(10, 12), {})
        local row = { id = 90, reforge = {
            index = 18,
            stats = { { name = "Haste", stat = 10, statValue = 30 } },
            sources = { { name = "Haste", stat = 10, statReduction = 12 } },
            options = {
                { reforgeID = 18, srcStatName = "Haste", srcStat = 10, srcStatReduction = 12,
                    dstStatName = "Crit", dstStat = 11, dstStatAddition = 12 },
                { reforgeID = 19, srcStatName = "Haste", srcStat = 10, srcStatReduction = 12,
                    dstStatName = "Mastery", dstStat = 12, dstStatAddition = 12 },
            },
        } }
        ctx.character({ bags = { [0] = { slots = { row } } } })
        C_Container.PickupContainerItem(0, 1)
        api.SetReforgeFromCursorItem()
        T.eq(api.GetNumReforgeOptions(), 2)
        local stats = api.GetReforgeItemStats()
        T.same(stats, row.reforge.stats)
        stats[1].statValue = 0
        T.same(api.GetReforgeItemStats(), row.reforge.stats)
        T.same(api.GetSourceReforgeStats(), row.reforge.sources)
        T.same(api.GetDestinationReforgeStats(10, 12), {
            { name = "Crit", stat = 11, statAddition = 12, reforgeID = 18 },
            { name = "Mastery", stat = 12, statAddition = 12, reforgeID = 19 },
        })
        T.same(api.GetDestinationReforgeStats(10, 0), {})
        T.same({ api.GetReforgeOptionInfo(19) }, { "Haste", 10, 12, "Mastery", 12, 12 })
        T.eq(select("#", api.GetReforgeOptionInfo(1)), 0)
        ctx.character({ bags = { [0] = { slots = { 91 } } } })
        T.eq(api.GetNumReforgeOptions(), 0)
        T.same(api.GetReforgeItemStats(), {})
    end, W.ERA)
end)

finish()
