local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("debug map fixtures return independent pins to the GM client role only", function(ctx)
    local objects, locations = C_Debug.GetMapDebugObjects, C_Debug.GetAllPortLocsForMap
    ctx.state({ mapDebug = { [84] = {
        objects = { { index = 7, size = 2, name = "Object", position = { x = .25, y = .75 } } },
        portLocations = { { name = "Location", atlasName = "FixtureAtlas", position = { x = .5, y = .25 } } },
    } } })
    T.eq(objects(84), nil)
    T.eq(locations(84), nil)
    ctx.character({ player = { gmClient = true } })
    local object, location = objects(84)[1], locations(84)[1]
    T.eq(object.index, 7)
    T.eq(object.size, 2)
    T.eq(object.name, "Object")
    T.eq(W.J(object.position:GetXY()), "0.25|0.75")
    T.eq(location.atlasName, "FixtureAtlas")
    T.eq(W.J(location.position:GetXY()), "0.5|0.25")
    object.position.x, location.name = 0, "Changed"
    T.eq(W.J(objects(84)[1].position:GetXY()), "0.25|0.75")
    T.eq(locations(84)[1].name, "Location")
    T.eq(objects(85), nil)
    T.raises(function()
        ctx.state({ mapDebug = { [84] = { objects = { { index = 7, size = 5 } } } } })
    end, "mapDebug.objects")
    T.eq(objects(84)[1].index, 7)
    ctx.character({ player = { gmClient = false } })
    T.eq(objects(84), nil)
    T.eq(locations(84), nil)
end, "returned []")

W.finish()
