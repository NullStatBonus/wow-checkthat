local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function watch()
    return W.watch("UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_LEVEL")
end

W.both("player resource events initialize once and ignore unrelated changes", function(ctx)
    local got = watch()
    ctx.character({ player = { expansion = 0, accountExpansion = 1 } })
    local first = #got
    ctx.character({ player = { expansion = 1, accountExpansion = 1 } })
    ctx.character({ player = { expansion = 1, accountExpansion = 1 } })
    local same = #got
    ctx.character({ reset = true, player = {} })
    return W.J(first, same, #got)
end, "returned [4|4|8]", nil, true)

W.both("player resource events follow independent effective changes", function(ctx)
    local player = { health = 50, maxHealth = 100, level = 10, class = "MAGE", power = 10, maxPower = 100 }
    local function apply() ctx.character({ player = player }) end
    apply()
    local got = watch()
    player.health = 60
    apply()
    player.maxHealth = 110
    apply()
    player.level = 11
    apply()
    player.power = 20
    apply()
    player.powerType = 3
    apply()
    player.dead = true
    apply()
    player.health = 80
    apply()
    player.dead = false
    apply()
    return table.concat(got, ",")
end, "returned [UNIT_HEALTH|player,UNIT_MAXHEALTH|player,UNIT_LEVEL|player,UNIT_POWER_UPDATE|player|MANA,UNIT_POWER_UPDATE|player|ENERGY,UNIT_HEALTH|player,UNIT_HEALTH|player]")

W.finish()
