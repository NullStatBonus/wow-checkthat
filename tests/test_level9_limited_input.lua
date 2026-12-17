local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client.." limited input consumes only supplied allowances and never sends mouse input", function()
        W.withState(9, function(ctx, st)
            local kind, allowed = Enum.LimitedInputType, C_LimitedInput.LimitedInputAllowed
            local sample = { [kind.MouseMove] = true, [kind.MouseDown] = true, [kind.MouseUp] = true, [kind.MouseWheel] = true }
            ctx.state({ limitedInput = sample })
            local x, y = GetCursorPosition()
            local button = CreateFrame("Button")
            local events = {}
            for _, event in ipairs({ "OnMouseDown", "OnMouseUp", "OnMouseWheel", "OnClick" }) do
                button:SetScript(event, function() events[#events + 1] = event end)
            end
            ctx.hover(button)
            T.eq(select("#", SimulateMouseDown("LeftButton")), 0)
            T.eq(allowed(kind.MouseDown), false)
            T.eq(allowed(kind.MouseUp), true)
            SimulateMouseUp("LeftButton")
            T.eq(allowed(kind.MouseUp), false)
            T.eq(allowed(kind.MouseWheel), true)
            SimulateMouseWheel(-1)
            T.eq(allowed(kind.MouseWheel), false)
            T.eq(allowed(kind.MouseMove), true)
            SetCursorPosition(37, 81)
            T.eq(allowed(kind.MouseMove), false)
            T.same({ GetCursorPosition() }, { x, y })
            T.eq(#(st.blockedActions or {}), 0)
            ctx.state({ limitedInput = sample })
            SimulateMouseClick("RightButton")
            T.eq(allowed(kind.MouseDown), false)
            T.eq(allowed(kind.MouseUp), false)
            T.eq(allowed(kind.MouseWheel), true)
            T.same(events, {})
            SimulateMouseClick("RightButton")
            T.raises(ctx.assertClean, "1 blocked protected action(s), first: SimulateMouseClick")
        end, client)
    end)

    test(client.." denied clicks preserve the remaining allowance and record blocked attempts", function()
        W.withState(9, function(ctx, st)
            local kind = Enum.LimitedInputType
            ctx.state({ limitedInput = { [kind.MouseMove] = false, [kind.MouseDown] = true,
                [kind.MouseUp] = false, [kind.MouseWheel] = false } })
            SimulateMouseClick("Button4")
            T.eq(C_LimitedInput.LimitedInputAllowed(kind.MouseDown), true)
            SimulateMouseUp("Button4")
            SetCursorPosition(1, 2)
            SimulateMouseWheel(1)
            SimulateMouseDown("Button4")
            SimulateMouseDown("Button4")
            local names = {}
            for _, row in ipairs(st.blockedActions or {}) do names[#names + 1] = row.action end
            T.same(names, { "SimulateMouseClick", "SimulateMouseUp", "SetCursorPosition", "SimulateMouseWheel", "SimulateMouseDown" })
        end, client)
    end)

    test(client.." unknown, malformed and stock input calls stay unresolved", function()
        W.withState(9, function(ctx, st)
            local kind, allowed = Enum.LimitedInputType, C_LimitedInput.LimitedInputAllowed
            local seen, original = {}, st.onDefault
            st.onDefault = function(name) seen[#seen + 1] = name end
            ctx.state({ limitedInput = { [kind.MouseDown] = true } })
            SimulateMouseClick("LeftButton")
            SimulateMouseDown(nil)
            T.eq(allowed(kind.MouseDown), true)
            local stock = assert(loadstring('SimulateMouseDown("LeftButton")', "@Interface/AddOns/Blizzard_Fixture/Input.lua"))
            stock()
            T.eq(allowed(kind.MouseDown), true)
            ctx.state({ limitedInput = false })
            SimulateMouseWheel(1)
            T.same(seen, { "SimulateMouseClick", "SimulateMouseDown", "SimulateMouseDown", "SimulateMouseWheel" })
            T.eq(#(st.blockedActions or {}), 0)
            st.onDefault = original
        end, client)
    end)
end

W.finish()
