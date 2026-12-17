local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever cancels the active master roll by slot without looting the item", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { legacyLoot = true }, loot = {
            { id = 2589, masterRoll = { rollID = 7, timeLeft = 90 } },
            { id = 2592, masterRoll = { rollID = 8, timeLeft = 80 } },
        }, lootRolls = { [8] = { item = { id = 2592 }, timeLeft = 40 } } })
        DoMasterLootRoll(1)
        ctx.advance(0)
        local heard = {}
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("CANCEL_LOOT_ROLL")
        listener:SetScript("OnEvent", function(_, _, id)
            heard[#heard + 1] = J(id, table.concat(GetActiveLootRollIDs(), ","), LootSlotHasItem(1))
        end)
        CancelMasterLootRoll(7)
        CancelMasterLootRoll(2)
        CancelMasterLootRoll(1)
        CancelMasterLootRoll(1)
        local remaining = table.concat(GetActiveLootRollIDs(), ",")
        DoMasterLootRoll(1)
        return J(table.concat(heard, ","), remaining, table.concat(GetActiveLootRollIDs(), ","))
    end, W.FOREVER), "returned [7|8|true|8|7,8]")
    T.eq(ok(9, function() return type(CancelMasterLootRoll) end, W.ERA), "returned [nil]")
end)

finish()
