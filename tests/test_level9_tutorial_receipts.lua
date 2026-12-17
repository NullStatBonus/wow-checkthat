local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("behavioral receipt trace captures timing without the notification ID", function(ctx)
    ctx.state({ telemetryRequests = {} })
    C_BehavioralMessaging.SendNotificationReceipt("opaque fixture ID", 0, 2.5)
    C_BehavioralMessaging.SendNotificationReceipt("opaque fixture ID", "0", 2.5)
    C_BehavioralMessaging.SendNotificationReceipt(secretwrap("private"), 0, 2.5)
    T.same(ctx.state().telemetryRequests, {
        { api = "C_BehavioralMessaging.SendNotificationReceipt", openTimeSeconds = 0, readTimeSeconds = 2.5 },
    })
end, "returned []")

test("Forever tutorial trace distinguishes starting and skipping", function()
    W.ok(9, function(ctx)
        ctx.state({ telemetryRequests = {} })
        C_Tutorial.SendTutorialStartButtonTelem(false)
        C_Tutorial.SendTutorialStartButtonTelem(true)
        C_Tutorial.SendTutorialStartButtonTelem(1)
        T.same(ctx.state().telemetryRequests, {
            { api = "C_Tutorial.SendTutorialStartButtonTelem", skipTutorial = false },
            { api = "C_Tutorial.SendTutorialStartButtonTelem", skipTutorial = true },
        })
    end, W.FOREVER)
end)

test("Forever trial level up traces only the requested dialog actions", function()
    W.ok(9, function(ctx)
        ctx.state({ telemetryRequests = {} })
        C_ExpansionTrial.OnTrialLevelUpDialogShown()
        C_ExpansionTrial.OnTrialLevelUpDialogClicked()
        T.same(ctx.state().telemetryRequests, {
            { api = "C_ExpansionTrial.OnTrialLevelUpDialogShown" },
            { api = "C_ExpansionTrial.OnTrialLevelUpDialogClicked" },
        })
    end, W.FOREVER)
end)

W.finish()
