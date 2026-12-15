local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("GetAttackPowerForStat applies Forever stat restrictions to known samples", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        W.ok(9, function(ctx)
            ctx.character({ stats = { attackPowerByStat = { [1] = { [20] = 32, [30] = 0 } } } })
            assert(GetAttackPowerForStat(1, 20) == 32)
            ctx.character({ secrets = { stats = true } })
            local value = GetAttackPowerForStat(1, 20)
            local zero = GetAttackPowerForStat(1, 30)
            if client == W.FOREVER then
                assert(issecretvalue(value), "restricted attack power is secret")
                assert(issecretvalue(zero), "restricted zero attack power is secret")
            else
                assert(value == 32 and zero == 0)
            end
            assert(GetAttackPowerForStat(1, 21) == nil)
            ctx.character({ secrets = false })
            assert(GetAttackPowerForStat(1, 20) == 32)
        end, client)
    end
end)

W.finish()
