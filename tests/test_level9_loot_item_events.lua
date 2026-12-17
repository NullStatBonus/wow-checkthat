local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("loot availability and won rolls retain their distinct payloads", function(ctx)
    local events = W.watch("LOOT_ITEM_AVAILABLE", "LOOT_ITEM_ROLL_WON")
    local won = { itemLink = "item:2589", rollQuantity = 2, rollType = 1, roll = 84, upgraded = false }
    ctx.character({ lootNotifications = { itemAvailable = { itemTooltip = "Cloth", lootHandle = 33 }, rollWon = won } })
    ctx.character({ money = 100 })
    won.upgraded = true
    ctx.character({ lootNotifications = { rollWon = won } })
    return table.concat(events, ",")
end, "returned [LOOT_ITEM_AVAILABLE|Cloth|33,LOOT_ITEM_ROLL_WON|item:2589|2|1|84|false,LOOT_ITEM_ROLL_WON|item:2589|2|1|84|true]")

test("invalid loot batches fail before any notification", function()
    W.ok(9, function(ctx)
        local events = W.watch("LOOT_ITEM_AVAILABLE")
        local available = { itemTooltip = "Cloth", lootHandle = 33 }
        T.raises(function()
            ctx.character({ lootNotifications = { itemAvailable = available, cancelAll = true } })
        end, "lootNotifications needs Forever")
        T.raises(function()
            ctx.character({ lootNotifications = { itemAvailable = available, rollWon = {
                itemLink = "item:2589", rollQuantity = 2, rollType = 1, roll = 84,
            } } })
        end, "rollWon.upgraded")
        T.same(events, {})
    end, W.ERA)
end)

test("Era loot history auto-show identifies the roll and master loot mode", function()
    W.ok(9, function(ctx)
        ctx.state({ lootHistory = { { rollID = 61, itemLink = "item:2589", isMasterLoot = true } } })
        local events = W.watch("LOOT_HISTORY_AUTO_SHOW")
        ctx.character({ lootNotifications = { historyAutoShow = { rollID = 61, isMasterLoot = true } } })
        T.same(events, { "LOOT_HISTORY_AUTO_SHOW|61|true" })
        T.eq(C_LootHistory.GetItem(1), 61)
    end, W.ERA)
    W.ok(9, function(ctx)
        T.raises(function()
            ctx.character({ lootNotifications = { historyAutoShow = { rollID = 61, isMasterLoot = false } } })
        end, "historyAutoShow needs Era")
    end, W.FOREVER)
end)

W.finish()
