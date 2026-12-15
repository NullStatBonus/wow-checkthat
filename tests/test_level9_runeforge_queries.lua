local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Runeforge power and slot data are detached from the fixture", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_LegendaryCrafting
        local fixture = { powers = { [15] = { name = "Power", iconFileID = 320, slots = { "Head", "Hands" } } } }
        ctx.state({ runeforge = fixture })
        T.raises(function() ctx.state({ runeforge = { powers = { [15] = { slots = { 1 } } } } }) end, "slots")
        fixture.powers[15].name = "Edited"
        local info = api.GetRuneforgePowerInfo(15)
        info.slots[1] = "Edited"
        api.GetRuneforgePowerSlots(15)[2] = "Edited"
        return W.J(info.runeforgePowerID, info.name, info.iconFileID, table.concat(api.GetRuneforgePowerSlots(15), ","),
            api.GetRuneforgePowerInfo(99), #api.GetRuneforgePowerSlots(99))
    end, W.FOREVER), "returned [15|Power|320|Head,Hands|nil|0]")
end)

test("Forever Runeforge item queries use the specified location rather than the item ID", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = {
            { id = 2589, runeforge = { legendary = true, cost = { { currencyID = 1, amount = 30 } } } },
            { id = 2589, runeforge = { legendary = true, maxLevel = true } },
            { id = 2589, runeforge = { validBase = true } },
        } } } })
        local api = C_LegendaryCrafting
        local function at(index) return ItemLocation:CreateFromBagAndSlot(0, index) end
        local first, second, third = at(1), at(2), at(3)
        api.GetRuneforgeLegendaryCost(first)[1].amount = 0
        local cost = api.GetRuneforgeLegendaryCost(first)[1]
        return W.J(api.IsRuneforgeLegendary(first), api.IsRuneforgeLegendaryMaxLevel(first),
            api.IsRuneforgeLegendary(second), api.IsRuneforgeLegendaryMaxLevel(second), api.IsValidRuneforgeBaseItem(third),
            api.IsRuneforgeLegendary(third), cost.currencyID, cost.amount, #api.GetRuneforgeLegendaryCost(at(4)))
    end, W.FOREVER), "returned [true|false|true|true|true|false|1|30|0]")
end)

test("Era does not expose the Runeforge native namespace", function()
    T.eq(W.ok(9, function() return type(C_LegendaryCrafting) end, W.ERA), "returned [nil]")
end)

W.finish()
