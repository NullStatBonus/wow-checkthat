local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever quest loot reports item links and currency IDs in separate notifications", function()
    W.ok(9, function(ctx)
        local seen = W.watch("QUEST_LOOT_RECEIVED", "QUEST_CURRENCY_LOOT_RECEIVED")
        local item = { questID = 34, itemLink = "item:2589", quantity = 2 }
        local currency = { questID = 57, currencyID = 18, quantity = 3 }
        ctx.character({ lootNotifications = { questLoot = item, questCurrencyLoot = currency } })
        ctx.character({ money = 15 })
        ctx.character({ lootNotifications = { questLoot = item } })
        T.same(seen, {
            "QUEST_LOOT_RECEIVED|34|item:2589|2",
            "QUEST_CURRENCY_LOOT_RECEIVED|57|18|3",
            "QUEST_LOOT_RECEIVED|34|item:2589|2",
        })
    end, W.FOREVER)
end)

test("invalid quest loot rejects the entire notification batch", function()
    W.ok(9, function(ctx)
        local seen = W.watch("QUEST_LOOT_RECEIVED", "QUEST_CURRENCY_LOOT_RECEIVED")
        T.raises(function()
            ctx.character({ lootNotifications = {
                questLoot = { questID = 34, itemLink = "item:2589", quantity = 2 },
                questCurrencyLoot = { questID = 57, quantity = 3 },
            } })
        end, "questCurrencyLoot.currencyID")
        T.same(seen, {})
    end, W.FOREVER)
end)

W.finish()
