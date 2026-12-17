local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever loot journal reads only the configured class and specialization results", function()
    T.eq(ok(9, function(ctx)
        local general = { { setID = 20, itemLevel = 80, name = "General" } }
        local class = { { setID = 21, itemLevel = 92, name = "Class" } }
        ctx.state({ lootJournal = {
            setsByClassAndSpec = { [0] = { [0] = general }, [1] = { [71] = class } },
            itemsBySet = { [20] = { { itemID = 12, icon = 34, invType = 1 } }, [21] = {} },
        } })
        general[1].name = "Changed"
        C_LootJournal.GetItemSetItems(20)[1].icon = 35
        local row = C_LootJournal.GetItemSetItems(20)[1]
        local configured = J(C_LootJournal.GetItemSets()[1].name, C_LootJournal.GetItemSets(0, 0)[1].setID,
            C_LootJournal.GetItemSets(1, 71)[1].itemLevel, C_LootJournal.GetItemSets(1, 72) == nil,
            row.itemID, row.icon, row.invType, #C_LootJournal.GetItemSetItems(21))
        local malformed = pcall(ctx.state, { lootJournal = { itemsBySet = { [20] = { { itemID = 0 } } } } })
        local preserved = C_LootJournal.GetItemSets()[1].name
        ctx.state({ lootJournal = false })
        return J(configured, malformed, preserved, C_LootJournal.GetItemSetItems(20) == nil)
    end, W.FOREVER), "returned [General|20|92|true|12|34|1|0|false|General|true]")
    T.eq(ok(9, function() return type(C_LootJournal) end, W.ERA), "returned [nil]")
end)

test("Forever allied races read a copied list of racial ability records", function()
    T.eq(ok(9, function(ctx)
        local abilities = { { name = "Scout", description = "See farther", icon = 4 } }
        ctx.state({ account = { alliedRaceAbilities = { [27] = abilities, [28] = {} } } })
        abilities[1].name = "Changed"
        local output = C_AlliedRaces.GetAllRacialAbilitiesFromID(27)
        output[1].icon = 7
        local malformed = pcall(ctx.state, { account = { alliedRaceAbilities = { [27] = { [2] = abilities[1] } } } })
        local row = C_AlliedRaces.GetAllRacialAbilitiesFromID(27)[1]
        return J(malformed, row.name, row.description, row.icon, #C_AlliedRaces.GetAllRacialAbilitiesFromID(28),
            C_AlliedRaces.GetAllRacialAbilitiesFromID(29) == nil)
    end, W.FOREVER), "returned [false|Scout|See farther|4|0|true]")
end)

finish()
