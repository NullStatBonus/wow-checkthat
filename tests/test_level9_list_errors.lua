-- An addon callback that throws inside the fake client's own scroll list must fail the test, as the game reports the error.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = dofile("tools/entry_runner.lua")

local function list(ctx, setup)
    local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
    box:SetSize(100, 100); box:SetPoint("CENTER")
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(20)
    view:SetElementInitializer("Button", function() end)
    setup(view)
    box:Init(view)
    local data = CreateDataProvider()
    data:Insert({ id = 1 })
    box:SetDataProvider(data); ctx.advance(0.1)
    data:Flush(); ctx.advance(0.1)
end
local function boom() error("ADDON-BUG") end
local cases = {
    ["row initializer"] = function(v) v:SetElementInitializer("Button", boom) end,
    ["element factory"] = function(v) v:SetElementFactory(boom) end,
    ["factory initializer"] = function(v) v:SetElementFactory(function(make) make("Button", boom) end) end,
    ["row resetter"] = function(v) v:SetElementResetter(boom) end,
    ["extent calculator"] = function(v) v:SetElementExtentCalculator(boom) end,
}
for _, entry in ipairs(W.BOTH) do
    local function run(setup)
        return Runner.run({ toc = entry[2], level = 9, steps = { { hook = "test" } } }, { uiSource = false,
            hooks = { test = function(ctx) list(ctx, setup) end } })
    end
    test(entry[1] .. ": a list without an error passes", function() T.eq(run(function() end).ok, true) end)
    for name, setup in pairs(cases) do
        test(entry[1] .. ": an error in a " .. name .. " fails the test", function()
            local r = run(setup)
            T.eq(r.ok, false)
            T.ok(tostring(r.steps[1].detail):find("ADDON-BUG", 1, true), tostring(r.steps[1].detail))
        end)
    end
end
finish()
