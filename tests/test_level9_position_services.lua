local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Era returns fixture positions for creatures and game objects", function()
    T.eq(ok(9, function(ctx)
        local location = {
            closestUnits = { [42] = { x = 0.2, y = 0.3, distance = 8 } },
            closestObjects = { [42] = { x = 0, y = 0.7, distance = 0 } },
        }
        ctx.character({ location = location })
        local creature = J(ClosestUnitPosition(42))
        local object = J(ClosestGameObjectPosition(42))
        local missingCreature = select("#", ClosestUnitPosition(43))
        local missingObject = select("#", ClosestGameObjectPosition(43))
        location.closestUnits[42].distance = -1
        local valid = pcall(ctx.character, { location = location })
        local retained = J(ClosestUnitPosition(42)) == creature
        ctx.character({ location = false })
        return J(creature, object, missingCreature, missingObject, valid, retained,
            select("#", ClosestGameObjectPosition(42)))
    end, W.ERA), "returned [0.2|0.3|8|0|0.7|0|0|0|false|true|0]")
end)

W.finish()
