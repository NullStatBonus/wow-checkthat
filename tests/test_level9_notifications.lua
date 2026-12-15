local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("monthly activity links use the matching activity record", function()
    W.ok(9, function(ctx)
        local link = "|Hperksactivity:17|h[Test]|h"
        ctx.state({ perksActivities = { activities = { { ID = 17, chatLink = link }, { ID = 18 } } } })
        T.eq(C_PerksActivities.GetPerksActivityChatLink(17), link)
        T.eq(C_PerksActivities.GetPerksActivityChatLink(18), nil)
        T.eq(C_PerksActivities.GetPerksActivityChatLink(999), nil)
    end, W.FOREVER)
end)

test("monthly activity tracking reports changes with readable state", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ perksActivities = { activities = { { ID = 17, activityName = "Test" } } } })
        local api = C_PerksActivities
        local changes = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED")
        frame:SetScript("OnEvent", function(_, _, id, added)
            changes[#changes + 1] = W.J(id, added, api.GetPerksActivityInfo(id).tracked, #api.GetTrackedPerksActivities().trackedIDs)
        end)
        api.AddTrackedPerksActivity(999)
        api.AddTrackedPerksActivity(17)
        api.AddTrackedPerksActivity(17)
        api.GetPerksActivitiesInfo().activities[1].activityName = "changed"
        api.RemoveTrackedPerksActivity(17)
        api.RemoveTrackedPerksActivity(17)
        return table.concat(changes, ",") .. "," .. api.GetPerksActivityInfo(17).activityName
    end, W.FOREVER), "returned [17|true|true|1,17|false|false|0,Test]")
end)

test("splash request delivers a copied payload immediately", function()
    T.eq(W.ok(9, function(ctx)
        local result = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("OPEN_SPLASH_SCREEN")
        frame:SetScript("OnEvent", function(_, _, info)
            result[#result + 1] = info and W.J(info.header, info.gameMenuRequest) or "nil"
            if info then info.header = "changed" end
        end)
        ctx.character({ splashScreen = { canView = false } })
        C_SplashScreen.RequestLatestSplashScreen(false)
        ctx.character({ splashScreen = { canView = true, info = { header = "News" } } })
        C_SplashScreen.RequestLatestSplashScreen(true)
        C_SplashScreen.RequestLatestSplashScreen(false)
        return table.concat(result, ",")
    end, W.FOREVER), "returned [nil,News|true,News|false]")
end)

W.both("toast queue announces display with its first entry readable", function(ctx)
    local got = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("DISPLAY_EVENT_TOASTS")
    frame:SetScript("OnEvent", function(_, _, ...)
        local nextToast = C_EventToastManager.GetNextToastToDisplay()
        got[#got + 1] = W.J(select("#", ...), nextToast and nextToast.title)
    end)
    ctx.state({ toasts = { { title = "First" } } })
    return table.concat(got, ",")
end, "returned [0|First]")

test("level-up toast lookup copies entries without consuming the display queue", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_EventToastManager
        ctx.state({ toasts = { { title = "Queued" } }, levelUpToasts = { [10] = { { title = "Unlocked" } } } })
        api.GetLevelUpDisplayToastsFromLevel(10)[1].title = "changed"
        return W.J(api.GetLevelUpDisplayToastsFromLevel(10)[1].title, api.GetNextToastToDisplay().title,
            select("#", api.GetLevelUpDisplayToastsFromLevel(9)))
    end, W.FOREVER), "returned [Unlocked|Queued|0]")
end)

W.finish()
