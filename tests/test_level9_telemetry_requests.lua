local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("achievement telemetry records local requests only when enabled", function(ctx)
    C_AchievementTelemetry.ShowAchievements()
    T.eq(ctx.state().telemetryRequests, nil)
    ctx.state({ telemetryRequests = {} })
    C_AchievementTelemetry.ShowAchievements()
    C_AchievementTelemetry.LinkAchievementInWhisper(17)
    C_AchievementTelemetry.LinkAchievementInClub(42)
    C_AchievementTelemetry.LinkAchievementInClub("42")
    T.same(ctx.state().telemetryRequests, {
        { api = "C_AchievementTelemetry.ShowAchievements" },
        { api = "C_AchievementTelemetry.LinkAchievementInWhisper", achievementID = 17 },
        { api = "C_AchievementTelemetry.LinkAchievementInClub", achievementID = 42 },
    })
    ctx.state({ telemetryRequests = false })
    C_AchievementTelemetry.ShowAchievements()
    T.eq(ctx.state().telemetryRequests, nil)
end, "returned []")

test("Forever splash telemetry traces actions independently of splash state", function()
    W.ok(9, function(ctx)
        ctx.state({ telemetryRequests = {} })
        C_SplashScreen.SendSplashScreenActionLaunchedTelem()
        C_SplashScreen.SendSplashScreenCloseTelem()
        T.same(ctx.state().telemetryRequests, {
            { api = "C_SplashScreen.SendSplashScreenActionLaunchedTelem" },
            { api = "C_SplashScreen.SendSplashScreenCloseTelem" },
        })
    end, W.FOREVER)
end)

W.finish()
