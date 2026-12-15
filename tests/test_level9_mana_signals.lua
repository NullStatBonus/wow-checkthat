local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("legacy mana events reflect changed mana on " .. client, function()
        W.ok(9, function(ctx)
            local mana = Enum.PowerType.Mana
            local player = { class = "DRUID", powerType = Enum.PowerType.Energy, power = 40,
                powerByType = { [mana] = { power = 50, maxPower = 80 } } }
            local target = { name = "Caster", guid = "Creature-0-0-0-0-1-1", class = "MAGE", power = 60, maxPower = 80 }
            local group = { type = "party", members = { { name = "Friend", guid = "Player-1-9", class = "MAGE",
                power = 60, maxPower = 80 } } }
            ctx.character({ player = player, target = target, group = group })
            local events = W.watch("UNIT_MANA")
            local listener, readings = CreateFrame("Frame"), {}
            listener:RegisterEvent("UNIT_MANA")
            listener:SetScript("OnEvent", function(_, _, unit)
                readings[#readings + 1] = UnitPower(unit, mana)
            end)
            player.power = 30
            ctx.character({ player = player })
            player.powerByType[mana].power = 45
            ctx.character({ player = player })
            ctx.character({ player = player })
            target.maxPower = 90
            ctx.character({ target = target })
            target.power = 55
            ctx.character({ target = target })
            group.members[1].power = 59
            ctx.character({ group = group })
            T.same(readings, { 45, 55, 59 })
            T.eq(UnitPower("target", mana), 55)
            T.eq(UnitPower("party1", mana), 59)
            T.same(events, { "UNIT_MANA|player", "UNIT_MANA|target", "UNIT_MANA|party1" })
        end, client)
    end)
end

finish()
