local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever kiosk requests report intent without granting state changes", function()
    T.eq(W.final(function(ctx, st)
        local missing, chosen = {}, {}
        st.onEmpty = function(name) missing[#missing + 1] = name end
        st.onChosen = function(name) chosen[#chosen + 1] = name end
        ctx.state({ account = { kioskSession = {} } })
        Kiosk.EnableGodMode()
        T.eq(ctx.state().account.kioskSession.godModeRequested, nil)
        ctx.state({ account = { kioskEnabled = true } })
        Kiosk.EnableGodMode()
        local seed = { isActive = false, isHousingResetPending = false }
        ctx.state({ account = { kioskEnabled = true, kioskSession = seed } })
        Kiosk.EnableGodMode(nil)
        local session = ctx.state().account.kioskSession
        T.eq(session.godModeRequested, nil)
        local n = select("#", Kiosk.EnableGodMode())
        Kiosk.StartSession(10)
        Kiosk.RequestHousingReset()
        T.same(missing, {"Kiosk.EnableGodMode", "Kiosk.EnableGodMode", "Kiosk.EnableGodMode"})
        T.same(chosen, {"Kiosk.EnableGodMode", "Kiosk.StartSession", "Kiosk.RequestHousingReset"})
        T.eq(seed.godModeRequested, nil)
        ctx.state({ account = { kioskEnabled = true, kioskSession = session } })
        return W.J(n, session.godModeRequested, session.isActive, session.isHousingResetPending,
            ctx.state().account.kioskSession.godModeRequested == nil)
    end, W.FOREVER), "returned [0|true|false|false|true]")
end)

test("Era keeps only its censused kiosk start request", function()
    T.eq(W.final(function(ctx, st)
        local chosen
        st.onChosen = function(name) chosen = name end
        ctx.state({ account = { kioskEnabled = true, kioskSession = {} } })
        Kiosk.StartSession()
        return W.J(chosen, Kiosk.EnableGodMode == nil, Kiosk.RequestHousingReset == nil)
    end, W.ERA), "returned [Kiosk.StartSession|true|true]")
end)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc.." kiosk login availability uses only synthetic fields", function()
        W.final(function(ctx, st)
            local missing, chosen = 0, 0
            st.onEmpty = function(name) if name == "Kiosk.GetKioskLoginInfo" then missing = missing + 1 end end
            st.onChosen = function(name) if name == "Kiosk.GetKioskLoginInfo" then chosen = chosen + 1 end end
            local function seed(enabled, available)
                ctx.state({ account = { kioskEnabled = enabled, kioskSession = { loginAvailable = available } } })
            end
            seed(false, true)
            T.eq(Kiosk.GetKioskLoginInfo(), nil)
            seed(true, nil)
            T.eq(Kiosk.GetKioskLoginInfo(), nil)
            seed(true, false)
            T.eq(Kiosk.GetKioskLoginInfo(), nil)
            seed(true, true)
            T.eq(Kiosk.GetKioskLoginInfo(nil), nil)
            T.raises(function() seed(true, "invalid") end, "loginAvailable")
            local function check(...)
                T.eq(select("#", ...), 3)
                T.same({...}, { "fixture-account", "fixture-placeholder", "realm.invalid" })
            end
            check(Kiosk.GetKioskLoginInfo())
            T.eq(chosen, 2)
            T.eq(missing, 3)
            T.same(ctx.state().account.kioskSession, { loginAvailable = true })
            seed(true, false)
            T.eq(Kiosk.GetKioskLoginInfo(), nil)
        end, toc)
    end)
end

W.finish()
