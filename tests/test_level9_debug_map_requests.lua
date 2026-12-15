local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("debug map requests require local GM role and map data on " .. client, function()
        W.withState(9, function(ctx, st)
            local state, api = st.capi.get(), C_Debug
            local pin = { index = 7, size = 2, name = "Target", position = { x = .25, y = .75 } }
            ctx.state({ mapDebug = { [84] = { objects = { pin } } } })
            ctx.character({ location = { mapID = 1411 } })
            api.TeleportToMapLocation(84, .5, .25)
            api.TeleportToMapDebugObject(7)
            T.eq(state.mapDebugRequest, nil)
            ctx.character({ player = { gmClient = true } })
            api.TeleportToMapLocation(85, .5, .25)
            api.TeleportToMapLocation(84, 1.5, .25)
            api.TeleportToMapDebugObject(8)
            T.eq(state.mapDebugRequest, nil)
            T.eq(api.TeleportToMapLocation(84, .5, .25), nil)
            T.same(state.mapDebugRequest, { kind = "location", mapID = 84, x = .5, y = .25 })
            T.eq(api.TeleportToMapDebugObject(7), nil)
            T.same(state.mapDebugRequest, { kind = "object", mapID = 84, index = 7 })
            ctx.state({ mapDebug = { [84] = { objects = { pin } }, [85] = { objects = { pin } } } })
            api.TeleportToMapLocation(85, .5, .25)
            api.TeleportToMapDebugObject(7)
            T.same(state.mapDebugRequest, { kind = "location", mapID = 85, x = .5, y = .25 })
            T.eq(C_Map.GetBestMapForUnit("player"), 1411)
        end, client)
    end)
end

finish()
