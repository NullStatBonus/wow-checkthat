local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("vehicle aim buttons record control requests on " .. client, function()
        T.eq(W.withState(9, function(ctx, st)
            local state = st.character.state()
            ctx.character({ player = { vehicle = true, controllingVehicle = false } })
            VehicleAimUpStart()
            local passenger = state.vehicleAimRequest == nil
            ctx.character({ player = { vehicle = true, controllingVehicle = true } })
            local seen = {}
            for _, action in ipairs({ VehicleAimUpStart, VehicleAimUpStop, VehicleAimDownStart, VehicleAimDownStop }) do
                action()
                local request = state.vehicleAimRequest or {}
                seen[#seen + 1] = W.J(request.direction, request.phase)
            end
            ctx.character({ player = { vehicle = false } })
            VehicleAimUpStart()
            local last = ctx.character().vehicleAimRequest
            ctx.character({reset = true})
            return W.J(passenger, table.concat(seen, ","), last and last.direction, ctx.character().vehicleAimRequest == nil)
        end, client), "returned [true|up|start,up|stop,down|start,down|stop|down|true]")
    end)
end

finish()
