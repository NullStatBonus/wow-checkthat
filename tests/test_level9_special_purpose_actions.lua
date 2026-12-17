local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("arrow hide removes only a local opted-in callout ID", function(ctx)
    local hide = C_ArrowCalloutManager.HideCallout
    local ack = C_ArrowCalloutManager.AcknowledgeCallout
    ctx.state({ arrowCallouts = { [42] = true } })
    hide(42)
    T.eq(ctx.state().arrowCallouts.ids[42], true)
    local options = { ids = { [42] = true, [19] = true }, hide = true }
    ctx.state({ arrowCallouts = options })
    hide(42, nil)
    hide("42")
    hide(21)
    T.eq(ctx.state().arrowCallouts.ids[42], true)
    T.eq(select("#", hide(42)), 0)
    hide(42)
    ack(42)
    ack(19)
    T.same(ctx.state().arrowCallouts.ids, { [19] = true })
    T.same(ctx.state().arrowCallouts.requests, { 19 })
    T.eq(options.ids[42], true)
    T.raises(function() ctx.state({ arrowCallouts = { ids = {}, hide = 1 } }) end, "arrowCallouts")
    return "ok"
end, "returned [ok]")

test("Forever monument close is a local one-shot with the documented event shape", function()
    W.withState(9, function(ctx)
        local close = C_Trophy.MonumentCloseMonumentUI
        local seen = W.watch("GARRISON_MONUMENT_CLOSE_UI")
        close()
        ctx.state({ garrison = { monument = { trophies = {}, open = false } } })
        close()
        T.same(seen, {})
        ctx.state({ garrison = { monument = { trophies = {}, open = true } } })
        close(nil)
        T.eq(ctx.state().garrison.monument.open, true)
        T.eq(select("#", close()), 0)
        close()
        T.eq(ctx.state().garrison.monument.open, false)
        T.same(seen, { "GARRISON_MONUMENT_CLOSE_UI" })
        T.eq(C_AddOns.IsAddOnLoaded("Blizzard_GarrisonUI"), false)
        T.raises(function()
            ctx.state({ garrison = { monument = { trophies = {}, open = 1 } } })
        end, "monument")
    end, W.FOREVER)
end)

W.both("dashboard reads only explicit account settings", function(ctx)
    local enabled = C_Debug.DashboardIsEnabled
    T.eq(enabled(), nil)
    for _, configured in ipairs({ false, true }) do
        ctx.state({ account = { debugDashboardEnabled = configured } })
        T.eq(enabled(), configured)
        T.eq(enabled(nil), nil)
    end
    T.raises(function() ctx.state({ account = { debugDashboardEnabled = 1 } }) end, "debugDashboardEnabled")
    T.eq(enabled(), true)
    ctx.state({ account = false })
    T.eq(enabled(), nil)
    return "ok"
end, "returned [ok]")

test("Forever kiosk policy and WoWLabs membership read only explicit settings", function()
    W.withState(9, function(ctx)
        local policy = Kiosk.ShouldDeleteAllCharacters
        local member = C_WoWLabsMatchmaking.IsWowLabsMatchmakingMember
        T.eq(policy(), nil)
        T.eq(member(), nil)
        ctx.state({ account = { kioskSession = { shouldDeleteAllCharacters = true } } })
        T.eq(policy(), nil)
        for _, configured in ipairs({ false, true }) do
            ctx.state({ account = { kioskEnabled = true, kioskSession = { shouldDeleteAllCharacters = configured },
                wowLabsMatchmakingMember = configured } })
            T.eq(policy(), configured)
            T.eq(policy(nil), nil)
            T.eq(member(), configured)
            T.eq(member(nil), nil)
            T.eq(ctx.state().account.kioskSession.shouldDeleteAllCharacters, configured)
        end
        T.raises(function()
            ctx.state({ account = { kioskEnabled = true, kioskSession = { shouldDeleteAllCharacters = "yes" } } })
        end, "shouldDeleteAllCharacters")
        T.raises(function() ctx.state({ account = { wowLabsMatchmakingMember = 1 } }) end, "wowLabsMatchmakingMember")
        T.eq(policy(), true)
        T.eq(member(), true)
        ctx.state({ account = false })
        T.eq(policy(), nil)
        T.eq(member(), nil)
    end, W.FOREVER)
end)

W.finish()
