local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era loads the stock macro editor before reporting it loaded", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    W.ok(9, dofile("tools/coverage_lod.lua"), W.ERA)
end)

test("Era keeps the load-on-demand fallback when stock source is unavailable", function()
    local function fallback()
        local oldSave = MacroFrame_SaveMacro
        local loaded = C_AddOns.LoadAddOn("Blizzard_MacroUI")
        return W.J(loaded, MacroFrame_SaveMacro == oldSave, MacroFrame == nil, MacroFrameText == nil)
    end
    local result = W.Runner.run({ toc = W.ERA, level = 9, steps = { { hook = "load" } } },
        { uiSource = false, hooks = { load = fallback } })
    local step = result.steps[#result.steps]
    T.ok(step.ok, step.detail)
    T.eq(step.detail, "returned [true|true|true|true]")
end)

finish()
