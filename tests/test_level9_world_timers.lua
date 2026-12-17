local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("world timer events expose the new timer state "..client, function()
        T.eq(ok(9, function(ctx)
            local got = {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("WORLD_STATE_TIMER_START")
            listener:RegisterEvent("WORLD_STATE_TIMER_STOP")
            listener:SetScript("OnEvent", function(_, event, id)
                got[#got + 1] = J(event, id, GetWorldElapsedTime(id))
            end)
            local timers = { [9] = {name = "Timer", elapsed = 5, type = 1} }
            ctx.state({worldTimers = timers})
            ctx.state({worldTimers = timers})
            ctx.state({worldTimers = false})
            return table.concat(got, ",")
        end, client), "returned [WORLD_STATE_TIMER_START|9|Timer|5|1,WORLD_STATE_TIMER_STOP|9]")
    end)
end

test("navigation announces region replacement and arrival", function()
    T.eq(ok(9, function(ctx)
        local region = CreateFrame("Frame", "CTNavigationTest")
        local got = {}
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("NAVIGATION_FRAME_CREATED")
        listener:RegisterEvent("NAVIGATION_FRAME_DESTROYED")
        listener:RegisterEvent("NAVIGATION_DESTINATION_REACHED")
        listener:SetScript("OnEvent", function(_, event, payload)
            if event == "NAVIGATION_FRAME_CREATED" then
                got[#got + 1] = J(payload == region, C_Navigation.GetFrame() == region)
            elseif event == "NAVIGATION_FRAME_DESTROYED" then
                got[#got + 1] = J(C_Navigation.GetFrame() == nil)
            else
                got[#got + 1] = J(payload)
            end
        end)
        ctx.character({location = {navigation = {frameName = "CTNavigationTest"}}})
        local arrived = {location = {navigation = {frameName = "CTNavigationTest", reachedWaypoint = false}}}
        ctx.character(arrived)
        ctx.character(arrived)
        ctx.character({location = false})
        return table.concat(got, ",")
    end, W.FOREVER), "returned [true|true,false,true]")
end)

W.finish()
