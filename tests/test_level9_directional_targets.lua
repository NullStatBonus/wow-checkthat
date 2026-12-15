local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " directional selection crosses zero and uses current eligible units on finish", function()
        W.withState(9, function(ctx)
            ctx.character({ input = { targetConeAngle = 0.6 }, nameplates = {
                { name = "Hidden", hostile = true, visible = false, targetBearing = 0, distance = 1 },
                { name = "Unknown", hostile = true, distance = 1 },
                { name = "Wide", hostile = true, targetBearing = 0.5, distance = 2 },
                { name = "Near", hostile = true, targetBearing = 2 * math.pi - 0.1, distance = 3 },
                { name = "Far", hostile = true, targetBearing = 0.1, distance = 8 },
            }, group = { members = { { name = "Friend", targetBearing = 0, distance = 1 } } } })
            local events = W.watch("PLAYER_TARGET_CHANGED")
            TargetDirectionEnemy(0.1)
            T.eq(UnitExists("target"), false)
            TargetDirectionFinished()
            T.eq(UnitName("target"), "Near")
            TargetDirectionEnemy(0.1, 1)
            TargetDirectionFinished()
            T.eq(UnitName("target"), "Wide")
            TargetDirectionEnemy(0)
            TargetDirectionFriend(0)
            TargetDirectionFinished()
            T.eq(UnitName("target"), "Friend")
            TargetDirectionEnemy(0)
            ctx.character({ nameplates = false })
            TargetDirectionFinished()
            T.eq(UnitName("target"), "Friend")
            T.same(events, { "PLAYER_TARGET_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_TARGET_CHANGED" })
        end, client)
    end)

    test(client .. " directional targeting requires an explicit cone and discards stale input", function()
        W.withState(9, function(ctx, st)
            local original, seen = st.onDefault, {}
            st.onDefault = function(name) seen[#seen + 1] = name end
            TargetDirectionFriend(0, 1)
            TargetDirectionFinished()
            T.same(seen, { "TargetDirectionFriend", "TargetDirectionFinished" })
            ctx.character({ input = { targetConeAngle = 1 }, nameplates = {
                { name = "Wolf", hostile = true, targetBearing = 0 } } })
            TargetDirectionEnemy(0)
            TargetDirectionEnemy(0/0)
            TargetDirectionFinished()
            T.eq(UnitExists("target"), false)
            TargetDirectionEnemy(0)
            ctx.character({ input = { targetConeAngle = 1 } })
            TargetDirectionFinished()
            T.eq(UnitExists("target"), false)
            T.raises(function() ctx.character({ input = { targetConeAngle = -1 } }) end, "targetConeAngle")
            T.raises(function() ctx.character({ nameplates = { { name = "Bad", targetBearing = math.huge } } }) end, "targetBearing")
            st.onDefault = original
        end, client)
    end)
end

W.finish()
