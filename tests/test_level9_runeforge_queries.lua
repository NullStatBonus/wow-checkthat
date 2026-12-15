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

test("Forever Runeforge lists preserve item, filter and journal scope", function()
    W.ok(9, function(ctx)
        local api, filter = C_LegendaryCrafting, Enum.RuneforgePowerFilter.Relevant
        ctx.state({ runeforge = {
            powerLists = { { primary = { 18 }, other = { 19 } } },
            journalLists = { { classID = 2, specID = 66, filter = filter, ids = { 19, 18 } } },
        } })
        ctx.character({ bags = { [0] = { slots = {
            { id = 90, runeforge = { powerLists = { { filter = filter, primary = { 20 }, other = {} } } } },
            { id = 90 },
        } } } })
        local base = ItemLocation:CreateFromBagAndSlot(0, 1)
        local primary, other = api.GetRuneforgePowers()
        T.same(primary, { 18 })
        T.same(other, { 19 })
        T.same(api.GetRuneforgePowers(base, filter), { 20 })
        T.same(api.GetRuneforgePowers(base), {})
        T.same(api.GetRuneforgePowers(ItemLocation:CreateFromBagAndSlot(0, 2), filter), {})
        local journal = api.GetRuneforgePowersByClassSpecAndCovenant
        journal(2, 66, nil, filter)[1] = 0
        T.same(journal(2, 66, nil, filter), { 19, 18 })
        T.same(journal(2, 66, 1, filter), {})
        T.raises(function() ctx.state({ runeforge = { journalLists = { { ids = { -1 } } } } }) end, "runeforge")
    end, W.FOREVER)
end)

test("Forever Runeforge description preserves location and ordered modifiers", function()
    W.ok(9, function(ctx)
        local api = C_LegendaryCrafting
        ctx.character({ bags = { [0] = { slots = {
            { id = 90, runeforge = { modifierInfo = {
                { powerID = 18, index = 1, modifiers = { 91, 92 }, name = "Haste", description = { "Line" } },
            } } },
        } } } })
        local base = ItemLocation:CreateFromBagAndSlot(0, 1)
        local ids = { 91, 92 }
        local name, lines = api.GetRuneforgeModifierInfo(base, 18, 1, ids)
        T.eq(name, "Haste")
        lines[1] = "changed"
        T.same(select(2, api.GetRuneforgeModifierInfo(base, 18, 1, ids)), { "Line" })
        T.eq(api.GetRuneforgeModifierInfo(base, 18, 2, ids), nil)
        T.eq(api.GetRuneforgeModifierInfo(base, 18, 1, { 92, 91 }), nil)
        local craft = api.MakeRuneforgeCraftDescription(base, 18, ids)
        ids[1] = 0
        T.eq(craft.baseItem:GetBagAndSlot(), 0)
        T.eq(craft.runeforgePowerID, 18)
        T.same(craft.modifiers, { 91, 92 })
    end, W.FOREVER)
end)

test("Era does not expose the Runeforge native namespace", function()
    T.eq(W.ok(9, function() return type(C_LegendaryCrafting) end, W.ERA), "returned [nil]")
end)

W.finish()
