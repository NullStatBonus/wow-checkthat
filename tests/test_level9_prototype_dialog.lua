local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever captures dialog requests only for configured instances and choices", function()
    W.withState(9, function(ctx, st)
        local missed = {}
        st.onEmpty = function(name) missed[#missed + 1] = name end
        C_PrototypeDialog.EnsureRemoved(31)
        local options = { [31] = { [0] = true, [2] = true }, [8] = {} }
        ctx.state({ prototypeDialog = { options = options } })
        options[31][1] = true
        C_PrototypeDialog.SelectOption(31, 1)
        C_PrototypeDialog.SelectOption(8, 0)
        C_PrototypeDialog.EnsureRemoved(32)
        C_PrototypeDialog.EnsureRemoved(31, nil)
        C_PrototypeDialog.SelectOption(31, 0, false)
        T.eq(select("#", C_PrototypeDialog.SelectOption(31, 0)), 0)
        C_PrototypeDialog.SelectOption(31, 2)
        T.eq(select("#", C_PrototypeDialog.EnsureRemoved(8)), 0)
        T.same(ctx.state().prototypeDialog.requests, {
            { "SelectOption", 31, 0 }, { "SelectOption", 31, 2 }, { "EnsureRemoved", 8 },
        })
        T.eq(#missed, 6)
        for _, bad in ipairs({ {}, { options = { [1] = true } }, { options = { [1] = { [-1] = true } } },
            { options = { [1] = { [1] = "yes" } } }, { options = {}, requests = {} } }) do
            T.raises(function() ctx.state({ prototypeDialog = bad }) end, "prototypeDialog")
        end
        T.eq(#ctx.state().prototypeDialog.requests, 3)
        ctx.state({ prototypeDialog = false })
        C_PrototypeDialog.SelectOption(31, 2)
        T.eq(ctx.state().prototypeDialog, nil)
        T.eq(missed[7], "C_PrototypeDialog.SelectOption")
    end, W.FOREVER)
end)

test("Era does not expose prototype dialogs", function()
    W.withState(9, function(ctx)
        T.eq(C_PrototypeDialog, nil)
        T.raises(function() ctx.state({ prototypeDialog = { options = {} } }) end, "unknown area")
    end, W.ERA)
end)

W.finish()
