local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("kiosk status reads require the existing account opt-in", function(ctx)
    local session = { isExpired = true, isCompetitive = true }
    ctx.state({ account = { kioskSession = session } })
    T.eq(Kiosk.IsEnabled(), false)
    T.eq(Kiosk.IsExpired(), false)
    T.eq(Kiosk.IsCompetitiveModeEnabled(), false)
    ctx.state({ account = { kioskEnabled = true, kioskSession = session } })
    T.eq(Kiosk.IsExpired(), true)
    T.eq(Kiosk.IsCompetitiveModeEnabled(), true)
    T.raises(function()
        ctx.state({ account = { kioskEnabled = true, kioskSession = { isExpired = "yes" } } })
    end, "isExpired")
    T.eq(Kiosk.IsExpired(), true)
end, "returned []")

test("Forever kiosk has explicit session timing and BlizzCon reads", function()
    W.ok(9, function(ctx)
        local one, two = Enum.KioskExperience.One, Enum.KioskExperience.Two
        local experience = Enum.Bc26Experience.Skyborne
        T.eq(C_BlizzCon2026.IsActive(), false)
        T.eq(C_BlizzCon2026.GetExperience(), nil)
        ctx.state({ account = { kioskEnabled = true, kioskSession = {
            isActive = true, isTimed = true, secondsRemaining = 0,
            durations = { [one] = 120 },
            blizzCon = { experience = experience, coldSwapEnabled = true },
        } } })
        T.eq(Kiosk.IsSessionActive(), true)
        T.eq(Kiosk.IsSessionTimed(), true)
        T.eq(Kiosk.GetSecondsRemaining(), 0)
        T.eq(Kiosk.GetSessionDuration(one), 120)
        T.eq(Kiosk.GetSessionDuration(two), nil)
        T.eq(C_BlizzCon2026.IsActive(), true)
        T.eq(C_BlizzCon2026.GetExperience(), experience)
        T.eq(C_BlizzCon2026.IsColdSwapFeatureEnabled(), true)
        ctx.state({ account = false })
        T.eq(Kiosk.IsSessionTimed(), false)
        T.eq(C_BlizzCon2026.IsColdSwapFeatureEnabled(), false)
    end, W.FOREVER)
end)

test("Era kiosk reports lobby status from its account snapshot", function()
    W.ok(9, function(ctx)
        ctx.state({ account = { kioskEnabled = true, kioskSession = { isInLobby = true } } })
        T.eq(Kiosk.IsInLobby(), true)
        T.eq(Kiosk.IsSessionTimed, nil)
        T.eq(C_BlizzCon2026, nil)
    end, W.ERA)
end)

W.finish()
