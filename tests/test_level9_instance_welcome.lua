local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("taxi benchmark and low level raid setters notify only on transitions", function()
    local seen = W.watch("ENABLE_TAXI_BENCHMARK", "DISABLE_TAXI_BENCHMARK", "ENABLE_LOW_LEVEL_RAID", "DISABLE_LOW_LEVEL_RAID")
    SetTaxiBenchmarkMode(true, true)
    SetTaxiBenchmarkMode(true)
    T.ok(GetTaxiBenchmarkMode())
    SetTaxiBenchmarkMode()
    SetAllowLowLevelRaid(true)
    T.ok(GetAllowLowLevelRaid())
    SetAllowLowLevelRaid(false)
    SetAllowLowLevelRaid()
    return table.concat(seen, ",")
end, "returned [ENABLE_TAXI_BENCHMARK,DISABLE_TAXI_BENCHMARK,ENABLE_LOW_LEVEL_RAID,DISABLE_LOW_LEVEL_RAID]")

W.both("daily instance welcome and party mismatch wait for entry and ignore resizing", function(ctx)
    local seen = W.watch("DAILY_RESET_INSTANCE_WELCOME", "ENTERED_DIFFERENT_INSTANCE_FROM_PARTY")
    ctx.character({ group = { members = { { name = "Scout" } } }, instance = { loading = true } })
    local instance = { type = "party", instanceID = 3, name = "Keep", dailyResetSeconds = 5400, differentFromParty = true }
    ctx.character({ instance = instance })
    instance.groupSize, instance.dailyResetSeconds = 4, 5300
    ctx.character({ instance = instance })
    ctx.character({ instance = false, group = false })
    return table.concat(seen, ",")
end, "returned [DAILY_RESET_INSTANCE_WELCOME|Keep|5400,ENTERED_DIFFERENT_INSTANCE_FROM_PARTY]")

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " raid welcome uses the pinned time and lock fields", function()
        T.eq(W.ok(9, function(ctx)
            local seen = W.watch("RAID_INSTANCE_WELCOME")
            local raid = { name = "Hall", instanceID = 7, type = "raid",
                raidReset = { seconds = 93799, locked = true, extended = true } }
            ctx.character({ instance = raid })
            raid.raidReset.seconds = 0
            ctx.character({ instance = raid })
            ctx.character({ instance = { loading = true } })
            ctx.character({ instance = raid })
            return table.concat(seen, ",")
        end, client), client == W.ERA
            and "returned [RAID_INSTANCE_WELCOME|Hall|1|2|3|1,RAID_INSTANCE_WELCOME|Hall|0|0|0|1]"
            or "returned [RAID_INSTANCE_WELCOME|Hall|93799|1|1,RAID_INSTANCE_WELCOME|Hall|0|1|1]")
    end)
end

W.both("invalid reset notices preserve the old instance", function(ctx)
    ctx.character({ instance = { name = "Keep", type = "party" } })
    for _, row in ipairs({
        { name = "Hall", type = "raid", raidReset = { seconds = -1, locked = false } },
        { name = "Hall", type = "raid", raidReset = { seconds = 5, locked = "yes" } },
        { name = "Keep", dailyResetSeconds = 1.5 },
        { differentFromParty = 1 },
    }) do
        T.raises(function() ctx.character({ instance = row }) end, "instance.")
    end
    return (GetInstanceInfo())
end, "returned [Keep]")

W.finish()
