local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local watch = W.watch

W.both("incoming duels to the death preserve their request type", function(ctx)
    local got = watch("DUEL_REQUESTED", "DUEL_TO_THE_DEATH_REQUESTED")
    ctx.state({ gameRules = { HardcoreRuleset = true }, duel = { name = "Scout", toTheDeath = true } })
    assert(ctx.state().duel.toTheDeath)
    CancelDuel()
    ctx.state({ duel = { name = "Guide" } })
    return table.concat(got, ",")
end, "returned [DUEL_TO_THE_DEATH_REQUESTED|Scout,DUEL_REQUESTED|Guide]")

W.both("ghost corpse range delivers enter and leave once", function(ctx)
    ctx.character({ player = { ghost = true } })
    local got = watch("CORPSE_IN_RANGE", "CORPSE_OUT_OF_RANGE")
    local location = { corpse = { mapID = 1, inRange = false } }
    ctx.character({ location = location })
    location.corpse.inRange = true
    ctx.character({ location = location })
    ctx.character({ location = location })
    location.corpse.inRange = false
    ctx.character({ location = location })
    ctx.character({ location = location })
    return table.concat(got, ",")
end, "returned [CORPSE_IN_RANGE,CORPSE_OUT_OF_RANGE]")

test("Forever player honor emits changes with engine payloads", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ player = { honor = 10, honorMax = 40, honorLevel = 2 } })
        local got = watch("HONOR_XP_UPDATE", "HONOR_LEVEL_UPDATE")
        ctx.character({ player = { honor = 10, honorMax = 40, honorLevel = 2 } })
        ctx.character({ player = { honor = 20, honorMax = 40, honorLevel = 2 } })
        ctx.character({ player = { honor = 20, honorMax = 40, honorLevel = 3 } })
        ctx.character({ player = { honor = 20, honorMax = 40, honorLevel = 2 } })
        ctx.character({ player = { honor = 20, honorMax = 60, honorLevel = 2 } })
        return table.concat(got, ",")
    end, W.FOREVER), "returned [HONOR_XP_UPDATE|player,HONOR_LEVEL_UPDATE|true,HONOR_LEVEL_UPDATE|false,HONOR_XP_UPDATE|player]")
end)

test("Forever combat config notifies only on a change of active ID", function()
    T.eq(W.ok(9, function(ctx)
        local traits = { activeConfigID = 1, configs = { { specID = 71 }, { specID = 72 } }, combatConfigs = { 1, 2 } }
        ctx.character({ talents = { tabs = { { id = 71, name = "A" }, { id = 72, name = "B" } } }, traits = traits })
        local got = watch("ACTIVE_COMBAT_CONFIG_CHANGED")
        ctx.character({ traits = traits })
        traits.activeConfigID = 2
        ctx.character({ traits = traits })
        C_ClassTalents.SwitchToSpecializationByIndex(2)
        C_ClassTalents.SwitchToSpecializationByIndex(1)
        ctx.advance(0)
        return table.concat(got, ","), C_ClassTalents.GetActiveConfigID()
    end, W.FOREVER), "returned [ACTIVE_COMBAT_CONFIG_CHANGED|2,ACTIVE_COMBAT_CONFIG_CHANGED|1, 1]")
end)

W.finish()
