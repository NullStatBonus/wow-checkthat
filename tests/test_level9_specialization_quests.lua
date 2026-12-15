local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever specialization activation spells come from character data", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ talents = { activationSpells = { 40, 42 } } })
        local before = W.J(IsSpecializationActivateSpell(40), IsSpecializationActivateSpell(42),
            IsSpecializationActivateSpell(41))
        ctx.character({ talents = {} })
        return W.J(before, IsSpecializationActivateSpell(40))
    end, W.FOREVER), "returned [true|true|false|false]")
end)

test("Forever specialization talent lookup takes the specialization and grid position", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ talents = { tabs = {
            { talents = { { tier = 2, column = 1, id = 31 } } },
            { talents = { { tier = 2, column = 1, id = 32, name = "Second", icon = 17,
                selected = false, available = true, spellID = 56, isPVPTalentUnlocked = true,
                known = true, grantedByAura = false } } },
        } } })
        local get = GetTalentInfoBySpecialization
        return W.J(get(1, 2, 1), select("#", get(2, 1, 2)), W.J(get(2, 2, 1)))
    end, W.FOREVER), "returned [31|0|32|Second|17|false|true|56|true|2|1|true|false]")
end)

test("Era daily quest limit belongs to the quest fixture", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = { maxDailyQuests = 25, maxNumQuests = 20 } })
        local cap = GetMaxDailyQuests()
        ctx.character({ quests = { maxDailyQuests = 0 } })
        return W.J(cap, GetMaxDailyQuests())
    end, W.ERA), "returned [25|0]")
end)

W.finish()
