local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever Talking Head queries reflect deferral and the current ignored line independently", function()
    T.eq(ok(9, function(ctx)
        local talking = C_TalkingHead
        local initial = J(talking.GetConversationsDeferred(), talking.IsCurrentTalkingHeadIgnored())
        ctx.character({ talkingHead = { text = "Original line" } })
        talking.SetConversationsDeferred(true)
        local deferred = J(talking.GetConversationsDeferred(), talking.IsCurrentTalkingHeadIgnored())
        talking.IgnoreCurrentTalkingHead()
        talking.SetConversationsDeferred(false)
        local ignored = J(talking.GetConversationsDeferred(), talking.IsCurrentTalkingHeadIgnored())
        ctx.character({ talkingHead = { text = "New line" } })
        return J(initial, deferred, ignored, talking.IsCurrentTalkingHeadIgnored())
    end, W.FOREVER), "returned [false|false|true|false|false|true|false]")
end)

test("Forever weather snapshots deliver one payload-free update after each change", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("WEATHER_CHANGED")
        f:SetScript("OnEvent", function(_, _, ...)
            local weather = C_Weather.GetCurrentWeather()
            seen[#seen + 1] = J(select("#", ...), weather.type, weather.intensity)
        end)
        local rain = { type = Enum.WeatherType.Rain, intensity = 0.5 }
        ctx.state({ weather = rain })
        C_Weather.GetCurrentWeather().intensity = 0
        ctx.state({ weather = rain })
        rain.intensity = 0.75
        local old = C_Weather.GetCurrentWeather().intensity
        ctx.state({ weather = rain })
        local malformed = pcall(ctx.state, { weather = { type = 999, intensity = 0 } })
        local kept = C_Weather.GetCurrentWeather().intensity
        ctx.state({ weather = false })
        return J(old, malformed, kept, C_Weather.GetCurrentWeather() == nil, table.concat(seen, ","))
    end, W.FOREVER), "returned [0.5|false|0.75|true|0|1|0.5,0|1|0.75]")
end)

test("Forever diel snapshots update the minimap's day query before dispatch", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("DIEL_CYCLE_CHANGED")
        f:SetScript("OnEvent", function(_, _, isDay)
            seen[#seen + 1] = J(isDay, C_DateAndTime.IsDayTime())
        end)
        local initial = C_DateAndTime.IsDayTime()
        ctx.state({ dielCycle = initial })
        ctx.state({ dielCycle = not initial })
        ctx.state({ dielCycle = not initial })
        local bad = pcall(ctx.state, { dielCycle = 1 })
        local preserved = C_DateAndTime.IsDayTime() == not initial
        ctx.state({ dielCycle = initial })
        return J(bad, preserved, table.concat(seen, ",") == J(not initial, not initial) .. "," .. J(initial, initial))
    end, W.FOREVER), "returned [false|true|true]")
    T.eq(ok(9, function() return J(type(C_Weather), type(C_DateAndTime.IsDayTime), type(C_TalkingHead)) end, W.ERA),
        "returned [nil|nil|nil]")
end)

finish()
