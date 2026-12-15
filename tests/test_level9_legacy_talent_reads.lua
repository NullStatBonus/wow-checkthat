local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era legacy talent point budget is independent of unspent points", function()
    W.ok(9, function(ctx)
        assert(GetNumTalentPoints() == nil)
        ctx.character({ talents = { pointBudget = 0 } })
        assert(GetNumTalentPoints() == 0, "explicit zero talent points")
        ctx.character({ talents = { pointBudget = 5, unspent = 2 } })
        assert(GetNumTalentPoints() == 5, "talent point budget")
        assert(GetUnspentTalentPoints() == 2)
        T.raises(function() ctx.character({ talents = { pointBudget = -1 } }) end, "talents.pointBudget")
        assert(GetNumTalentPoints() == 5)
        ctx.character({ talents = {} })
        assert(GetNumTalentPoints() == nil)
    end, W.ERA)
end)

test("Legacy primary specialization ID comes from the talent snapshot", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        W.ok(9, function(ctx)
            assert(GetPrimarySpecialization() == nil)
            ctx.character({ talents = { primarySpecID = 71, tabs = { { id = 72 } } } })
            assert(GetPrimarySpecialization() == 71, "explicit primary specialization ID")
            T.raises(function() ctx.character({ talents = { primarySpecID = 0 } }) end, "talents.primarySpecID")
            if client == W.FOREVER then
                assert(GetNumTalentPoints == nil)
                T.raises(function() ctx.character({ talents = { pointBudget = 2 } }) end, "talents.pointBudget")
            end
            assert(GetPrimarySpecialization() == 71)
            ctx.character({ talents = { tabs = { { id = 72 } } } })
            assert(GetPrimarySpecialization() == nil)
        end, client)
    end
end)

W.finish()
