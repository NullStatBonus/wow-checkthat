local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("missing trait records return no values", function(ctx)
    assert(select("#", C_Traits.GetConfigInfo(1)) == 0)
    assert(select("#", C_Traits.GetDefinitionInfo(1)) == 0)
    assert(select("#", C_Traits.GetNodeInfo(1, 2)) == 0)
    ctx.character({ traits = { configs = { { name = "Build", nodes = { [2] = { ID = 2 } } } },
        definitions = { { spellID = 99 } } } })
    assert(C_Traits.GetConfigInfo(1).name == "Build")
    assert(C_Traits.GetDefinitionInfo(1).spellID == 99)
    assert(C_Traits.GetNodeInfo(1, 2).ID == 2)
end, "returned []")

W.both("missing equipment, mount and scenario records return no values", function(ctx)
    assert(select("#", C_EquipmentSet.GetEquipmentSetInfo(1)) == 0)
    assert(select("#", C_MountJournal.GetMountInfoByID(1)) == 0)
    assert(select("#", C_ScenarioInfo.GetCriteriaInfo(1)) == 0)
    ctx.state({ equipmentSets = { { id = 1, name = "Set" } }, mounts = { { mountID = 1, name = "Horse" } } })
    assert(select("#", C_EquipmentSet.GetEquipmentSetInfo(1)) == 9)
    assert(select("#", C_MountJournal.GetMountInfoByID(1)) == 13)
end, "returned []")

W.both("measured missing currency IDs yield to supplied rows", function(ctx)
    assert(select("#", C_CurrencyInfo.GetCurrencyInfo(1)) == 0)
    assert(select("#", C_CurrencyInfo.GetCurrencyInfo(2)) == 0)
    ctx.character({ currencies = { list = { { id = 1, name = "Marks", count = 5 } } } })
    assert(C_CurrencyInfo.GetCurrencyInfo(1).quantity == 5)
end, "returned []")

test("Era currency and friendship ID zero return no values", function()
    T.eq(W.ok(9, function()
        return select("#", C_CurrencyInfo.GetCurrencyInfo(0)), select("#", C_GossipInfo.GetFriendshipReputation(0)),
            C_GossipInfo.GetFriendshipReputation(1).standing
    end, W.ERA), "returned [0, 0, 0]")
end)

test("Forever specialization roles stop at the configured count", function()
    T.eq(W.ok(9, function(ctx)
        local missing = select("#", GetSpecializationRole(2))
        ctx.character({ talents = { tabs = { { name = "Arms" }, { name = "Protection", role = "TANK" } } } })
        return missing, GetSpecializationRole(1), GetSpecializationRole(2)
    end, W.FOREVER), "returned [0, DAMAGER, TANK]")
end)

W.finish()
