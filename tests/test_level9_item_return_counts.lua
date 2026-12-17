local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- CTProbe values on Era 71313 and Forever 71427 distinguish no results from one nil.
for _, client in ipairs(W.BOTH) do
    test("Idle loot and item queries return no values on " .. client[1], function()
        W.withRealData()
        W.ok(9, function()
            T.eq(select("#", GetLootRollItemInfo(1)), 0, "roll info")
            T.eq(select("#", GetLootRollItemLink(1)), 0, "roll link")
            T.eq(select("#", GetLootSlotInfo(1)), 0, "slot")
            T.eq(select("#", GetQuestLogItemLink(1, 1)), 0, "quest reward")
            T.eq(select("#", C_Item.GetItemGem(6948, 1)), 0, "gem")
            T.eq(select("#", C_AzeriteItem.FindActiveAzeriteItem()), 0, "Azerite")
            local stats = C_Item.GetItemStats or GetItemStats
            T.eq(select("#", stats(25)), 0, "numeric item ID")
            T.eq(type(stats("item:25")), "table", "harvested link")
        end, client[2])
    end)
end

test("Era missing recipes and quest entries return no values", function()
    W.ok(9, function()
        T.eq(select("#", GetCraftItemLink(1)), 0)
        T.eq(select("#", GetTradeSkillItemLink(1)), 0)
        T.eq(select("#", IsQuestWatched(1)), 0)
        T.eq(select("#", C_QuestLog.GetQuestInfo(0)), 0)
        T.eq(select("#", C_QuestLog.GetQuestObjectives(0)), 0)
        T.eq(select("#", C_QuestLog.GetQuestObjectives(1)), 1)
    end, W.ERA)
end)

test("Forever missing waypoint text returns no values", function()
    W.ok(9, function(ctx)
        T.eq(select("#", C_QuestLog.GetNextWaypointText(1)), 0)
        ctx.character({ quests = { { id = 1, title = "Pass", waypointText = "Go north" } } })
        T.eq(C_QuestLog.GetNextWaypointText(1), "Go north")
    end, W.FOREVER)
end)

W.finish()
