local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever delivers explicit loot notifications with the generated payloads", function()
    T.eq(W.ok(9, function(ctx)
        local got = W.watch("ENCOUNTER_LOOT_RECEIVED", "CONFIRM_DISENCHANT_ROLL", "MAIN_SPEC_NEED_ROLL")
        local notifications = {
            encounterLoot = { encounterID = 112, itemID = 2589, itemLink = "item:2589", quantity = 2,
                itemName = "Linen Cloth", fileName = "cloth" },
            confirmDisenchant = { rollID = 3, rollType = 3 },
            mainSpecNeed = { rollID = 4, roll = 65, isWinning = false },
        }
        ctx.character({ lootNotifications = notifications })
        ctx.character({ money = 200 })
        ctx.character({ lootNotifications = notifications })
        return W.J(#got, got[1], got[2], got[3], got[4], #GetActiveLootRollIDs())
    end, W.FOREVER), "returned [6|ENCOUNTER_LOOT_RECEIVED|112|2589|item:2589|2|Linen Cloth|cloth|CONFIRM_DISENCHANT_ROLL|3|3|MAIN_SPEC_NEED_ROLL|4|65|false|ENCOUNTER_LOOT_RECEIVED|112|2589|item:2589|2|Linen Cloth|cloth|0]")
end)

test("loot notifications reject Era and validate required Forever payloads", function()
    W.charError({ lootNotifications = { confirmDisenchant = { rollID = 3, rollType = 3 } } },
        "lootNotifications needs Forever")
    T.eq(W.ok(9, function(ctx)
        local got = W.watch("MAIN_SPEC_NEED_ROLL")
        local success, err = pcall(ctx.character, { lootNotifications = { mainSpecNeed = { rollID = 4, roll = 65 } } })
        return W.J(success, tostring(err):find("lootNotifications.mainSpecNeed.isWinning needs a boolean", 1, true) ~= nil, #got)
    end, W.FOREVER), "returned [false|true|0]")
end)

test("invalid loot records leave money and pending notifications untouched", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ money = 25 })
        local events = W.watch("ENCOUNTER_LOOT_RECEIVED", "CONFIRM_DISENCHANT_ROLL")
        local function rejected(record)
            return not pcall(ctx.character, { money = 50, lootNotifications = record })
        end
        local badID = rejected({ confirmDisenchant = { rollID = -1, rollType = 3 } })
        local badCount = rejected({ encounterLoot = { encounterID = 112, itemID = 2589,
            itemLink = "item:2589", quantity = 1.5, itemName = "Linen Cloth", fileName = "cloth" } })
        return W.J(badID, badCount, GetMoney(), #events)
    end, W.FOREVER), "returned [true|true|25|0]")
end)

W.finish()
