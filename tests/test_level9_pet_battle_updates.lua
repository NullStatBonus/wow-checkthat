local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever pet battle stat changes publish deltas after installing the snapshot", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("PET_BATTLE_HEALTH_CHANGED", "PET_BATTLE_MAX_HEALTH_CHANGED", "PET_BATTLE_XP_CHANGED",
            "PET_BATTLE_LEVEL_CHANGED", "PET_BATTLE_PET_TYPE_CHANGED")
        local frame, health = CreateFrame("Frame")
        frame:RegisterEvent("PET_BATTLE_HEALTH_CHANGED")
        frame:SetScript("OnEvent", function(_, _, owner, slot) health = C_PetBattles.GetHealth(owner, slot) end)
        local pet = { health = 100, maxHealth = 100, xp = 20, level = 2, petType = 1 }
        local battle = { [1] = { active = 1, pet } }
        ctx.state({ petBattle = battle })
        pet.health, pet.maxHealth, pet.xp, pet.level, pet.petType = 80, 120, 25, 3, 2
        ctx.state({ petBattle = battle })
        ctx.state({ petBattle = battle })
        ctx.state({ petBattle = false })
        return W.J(health, table.concat(events, ","))
    end, W.FOREVER), "returned [80|PET_BATTLE_HEALTH_CHANGED|1|1|-20,PET_BATTLE_MAX_HEALTH_CHANGED|1|1|20,"
        .. "PET_BATTLE_XP_CHANGED|1|1|5,PET_BATTLE_LEVEL_CHANGED|1|1|3,PET_BATTLE_PET_TYPE_CHANGED|1|1|2]")
end)

test("Forever pet battle aura events identify instances on pets and weather", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("PET_BATTLE_AURA_APPLIED", "PET_BATTLE_AURA_CANCELED", "PET_BATTLE_AURA_CHANGED")
        local battle = { [0] = { [0] = {} }, [2] = { active = 1, { auras = {
            { auraID = 42, instanceID = 11, turnsRemaining = 2 }, { auraID = 42, instanceID = 12, turnsRemaining = 2 },
        } } } }
        ctx.state({ petBattle = battle })
        battle[2][1].auras = {
            { auraID = 42, instanceID = 12, turnsRemaining = 1 }, { auraID = 42, instanceID = 13, turnsRemaining = 3 },
        }
        battle[0][0].auras = { { auraID = 55, instanceID = 15, turnsRemaining = 4 } }
        ctx.state({ petBattle = battle })
        battle[2][1].auras[1], battle[2][1].auras[2] = battle[2][1].auras[2], battle[2][1].auras[1]
        ctx.state({ petBattle = battle })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [PET_BATTLE_AURA_APPLIED|0|0|15,PET_BATTLE_AURA_CANCELED|2|1|11,"
        .. "PET_BATTLE_AURA_CHANGED|2|1|12,PET_BATTLE_AURA_APPLIED|2|1|13]")
end)

test("Era pet battle snapshots do not start the Forever stat or aura events", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("PET_BATTLE_HEALTH_CHANGED", "PET_BATTLE_AURA_APPLIED")
        local battle = { [1] = { { health = 100 } } }
        ctx.state({ petBattle = battle })
        battle[1][1] = { health = 50, auras = { { auraID = 42, instanceID = 12 } } }
        ctx.state({ petBattle = battle })
        return #events
    end, W.ERA), "returned [0]")
end)

W.finish()
