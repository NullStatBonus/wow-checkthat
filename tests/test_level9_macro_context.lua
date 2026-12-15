local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("level 9 macro context comes from the client fixture", function(ctx)
    assert(GetRunningMacro() == nil and GetRunningMacroButton() == nil)
    ctx.character({ macros = {
        { name = "Account" }, { name = "Character", character = true, body = "/run error('macro body executed')" },
        runningIndex = 121, runningButton = "RightButton",
    } })
    assert(GetRunningMacro() == 121)
    assert(GetRunningMacroButton() == "RightButton")
    assert(GetMacroInfo(GetRunningMacro()) == "Character")
    ctx.character({ macros = { runningButton = "LeftButton" } })
    assert(GetRunningMacro() == nil)
    assert(GetRunningMacroButton() == "LeftButton")
    ctx.character({ macros = { { name = "Idle" } } })
    assert(GetRunningMacro() == nil and GetRunningMacroButton() == nil)
end, "returned []")

test("level 9 rejects invalid running macro context", function()
    W.charError({ macros = { runningIndex = 1.5 } }, "macros.runningIndex")
    W.charError({ macros = { runningButton = true } }, "macros.runningButton")
end)

W.finish()
