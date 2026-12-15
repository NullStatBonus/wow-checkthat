local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("mouselook overrides keep local binding state", function(ctx)
    ctx.character({ bindings = { list = { { key1 = "CTRL-BUTTON4", command = "OPENALLBAGS" } } } })
    T.eq(select("#", SetMouselookOverrideBinding("ctrl-button4", "TOGGLEGAMEMENU")), 0)
    local function request() return ctx.character().bindings.mouselookOverrideRequest end
    T.same(request(), { key = "CTRL-BUTTON4", command = "TOGGLEGAMEMENU" })
    T.eq(GetBindingAction("CTRL-BUTTON4", true), "OPENALLBAGS")
    T.eq(IsMouselooking(), false)
    SetMouselookOverrideBinding("CTRL-BUTTON4", false)
    T.eq(request().command, "TOGGLEGAMEMENU")
    SetMouselookOverrideBinding("CTRL-BUTTON4")
    T.same(request(), { key = "CTRL-BUTTON4" })
    T.eq(GetBindingAction("CTRL-BUTTON4", true), "OPENALLBAGS")
end, "returned []")

W.finish()
