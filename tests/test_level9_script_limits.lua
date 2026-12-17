local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever script limits are independent of sampled CPU usage", function()
    T.eq(W.ok(9, function(ctx)
        local limits = {
            luaScriptBucketThrottleMaxMsPerSecondNormal = 12.5,
            luaScriptBucketThrottleMaxMsPerSecondRestricted = 4,
            luaScriptBucketThrottleMaxMsBurstNormal = 30,
            luaScriptBucketThrottleMaxMsBurstRestricted = 8,
        }
        ctx.character({ player = { scriptBucketThrottleLimits = limits, scriptCPU = 2 } })
        GetScriptBucketThrottleLimits().luaScriptBucketThrottleMaxMsBurstNormal = 1
        ResetCPUUsage()
        T.same(GetScriptBucketThrottleLimits(), limits)
        for _, bad in ipairs({ -1, false, math.huge, "12" }) do
            limits.luaScriptBucketThrottleMaxMsPerSecondNormal = bad
            T.raises(function()
                ctx.character({ player = { scriptBucketThrottleLimits = limits } })
            end, "scriptBucketThrottleLimits")
        end
        return GetScriptBucketThrottleLimits().luaScriptBucketThrottleMaxMsPerSecondNormal
    end, W.FOREVER), "returned [12.5]")
    T.eq(W.ok(9, function() return type(GetScriptBucketThrottleLimits) end, W.ERA), "returned [nil]")
end)

W.finish()
