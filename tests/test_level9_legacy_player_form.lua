local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era legacy form preference reads the player only when supplied", function()
    W.withState(9, function(ctx, st)
        local chosen, missed = nil, 0
        st.onChosen = function(name) chosen = name end
        st.onEmpty = function(name) if name == "WantsAlteredForm" then missed = missed + 1 end end
        T.eq(select("#", WantsAlteredForm()), 0)
        ctx.character({player={wantsAlteredForm=false},target={name="Other",wantsAlteredForm=true}})
        T.eq(WantsAlteredForm(), false)
        T.eq(C_UnitAuras.WantsAlteredForm("target"), true)
        T.eq(chosen, "WantsAlteredForm")
        T.eq(select("#", WantsAlteredForm("target")), 0)
        ctx.character({player={wantsAlteredForm=true}})
        T.eq(WantsAlteredForm(), C_UnitAuras.WantsAlteredForm("player"))
        T.eq(missed, 2)
    end, W.ERA)
end)

test("Forever exposes only the unit form query", function()
    W.ok(9, function(ctx)
        ctx.character({player={wantsAlteredForm=true}})
        T.eq(C_UnitAuras.WantsAlteredForm("player"), true)
        T.eq(WantsAlteredForm, nil)
    end, W.FOREVER)
end)

W.finish()
