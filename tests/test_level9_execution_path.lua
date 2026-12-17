local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function fixture()
    return assert(loadstring([[
        local function status()
            local secure = issecure()
            return secure, canaccesssecrets()
        end
        local function taint()
            local before = issecure()
            local n = select("#", forceinsecure())
            return before, n, status()
        end
        return status, taint
    ]], "@Interface/AddOns/Blizzard_Fixture/Path.lua"))()
end

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " forced taint follows nested calls until the secure boundary returns", function()
        W.ok(9, function()
            local status, taint = fixture()
            T.same({ securecall(taint) }, { true, 0, false, false })
            T.same({ status() }, { true, true })
            local handled
            local original = geterrorhandler()
            seterrorhandler(function(err) handled = err; forceinsecure() end)
            securecallfunction(function()
                taint()
                T.eq(issecurevalue(GetTime), false)
                error("forced path")
            end)
            seterrorhandler(original)
            T.ok(handled and handled:find("forced path", 1, true))
            T.same({ status() }, { true, true })
            taint()
            T.same({ securecallfunction(status) }, { false, false })
            T.same({ status() }, { false, false })
        end, client)
    end)

    test(client .. " an independent runner step starts a fresh execution path", function()
        local r = W.Runner.run({ toc = client, level = 9, steps = { { hook = "first" }, { hook = "second" } } },
            { hooks = {
                first = function() forceinsecure() end,
                second = function()
                    local status = fixture()
                    T.eq(status(), true)
                end,
            } })
        for _, step in ipairs(r.steps) do T.ok(step.ok, step.detail) end
    end)

    test(client .. " forced taint stays within one event handler or timer", function()
        W.ok(9, function(ctx)
            local status, taint = fixture()
            local seen = {}
            local function observe() seen[#seen + 1] = status() end
            for _, fn in ipairs({ taint, observe }) do
                local f = CreateFrame("Frame")
                f:RegisterEvent("PLAYER_REGEN_ENABLED")
                f:SetScript("OnEvent", fn)
                C_Timer.After(0, fn)
            end
            ctx.fire("PLAYER_REGEN_ENABLED")
            ctx.advance(0.1)
            T.same(seen, { true, true })
            T.eq(status(), true)
        end, client)
    end)
end
finish()
