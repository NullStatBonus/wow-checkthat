local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever monthly activity tags and themes come from isolated fixture data", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_PerksActivities
        local idle = W.J(#api.GetAllPerksActivityTags().tagName, api.GetPerksUIThemePrefix())
        ctx.state({ perksActivities = { tags = { "Dungeons", "Exploration" }, themePrefix = "spring" } })
        api.GetAllPerksActivityTags().tagName[1] = "Edited"
        return W.J(idle, table.concat(api.GetAllPerksActivityTags().tagName, ","), api.GetPerksUIThemePrefix())
    end, W.FOREVER), "returned [0||Dungeons,Exploration|spring]")
end)

test("Forever clearing pending monthly completions preserves the activity catalog", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_PerksActivities
        local idle = #api.GetPerksActivitiesPendingCompletion().pendingIDs
        ctx.state({ perksActivities = { pendingIDs = { 18, 17 }, activities = { { ID = 17, completed = true, tracked = true } } } })
        local pending = api.GetPerksActivitiesPendingCompletion().pendingIDs
        pending[1] = 1
        local unchanged = table.concat(api.GetPerksActivitiesPendingCompletion().pendingIDs, ",")
        local invalid = pcall(ctx.state, { perksActivities = { pendingIDs = { "invalid" } } })
        api.ClearPerksActivitiesPendingCompletion()
        api.ClearPerksActivitiesPendingCompletion()
        return W.J(idle, unchanged, invalid, #api.GetPerksActivitiesPendingCompletion().pendingIDs,
            api.GetPerksActivityInfo(17).completed, api.GetTrackedPerksActivities().trackedIDs[1])
    end, W.FOREVER), "returned [0|18,17|false|0|true|17]")
end)

test("Era has no Perks Activities namespace", function()
    T.eq(W.ok(9, function() return type(C_PerksActivities) end, W.ERA), "returned [nil]")
end)

W.finish()
