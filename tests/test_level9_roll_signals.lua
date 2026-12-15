local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever bonus rolls retain result flags after an absent currency ID", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("BONUS_ROLL_STARTED", "BONUS_ROLL_RESULT")
        ctx.state({ bonusRoll = { started = true } })
        local result = { typeIdentifier = "item", itemLink = "item:2589", quantity = 1, specID = 71, sex = 2,
            personalLootToast = false, isSecondaryResult = true, corrupted = false }
        ctx.state({ bonusRoll = { result = result } })
        result.isSecondaryResult = "invalid"
        local invalid = pcall(ctx.state, { bonusRoll = { started = true, result = result } })
        return W.J(invalid, table.concat(events, ","))
    end, W.FOREVER), "returned [false|BONUS_ROLL_STARTED,BONUS_ROLL_RESULT|item|item:2589|1|71|2|false|nil|true|false]")
end)

test("Forever loot history navigation targets an encounter from the current history", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ lootHistory = { encounterInfos = {
            { encounterID = 11, encounterName = "First", startTime = 0, duration = 60 },
            { encounterID = 12, encounterName = "Second", startTime = 60, duration = 60 },
        } } })
        local history = C_LootHistory
        local events = W.watch("LOOT_HISTORY_GO_TO_ENCOUNTER", "LOOT_HISTORY_UPDATE_ENCOUNTER")
        ctx.state({ lootHistoryEncounter = 12 })
        ctx.state({ lootHistoryEncounter = 99 })
        local valid = pcall(ctx.state, { lootHistoryEncounter = "12" })
        return W.J(valid, #history.GetAllEncounterInfos(), history.GetInfoForEncounter(12).encounterName, table.concat(events, ","))
    end, W.FOREVER), "returned [false|2|Second|LOOT_HISTORY_GO_TO_ENCOUNTER|12]")
end)

W.finish()
