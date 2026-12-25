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
    ["row OnHide"] = function(v) v:SetElementInitializer("Button", function(f) f:SetScript("OnHide", boom) end) end,
    ["use of the factory's missing return value"] = function(v)
        v:SetElementFactory(function(make) if make("Button") == nil then boom() end end)
    end,
    ["factory that makes no row"] = function(v) v:SetElementFactory(function() end) end,
    ["row resetter"] = function(v) v:SetElementResetter(boom) end,
    ["extent calculator"] = function(v) v:SetElementExtentCalculator(boom) end,
}
for _, entry in ipairs(W.BOTH) do
    test(entry[1] .. ": a row has its data before the initializer, and one bad row does not stop the others", function()
        W.withState(9, function(ctx)
            local handled, ran, order, counts, made, reset = 0, {}, {}, {}, 0, nil
            local before = geterrorhandler()
            seterrorhandler(function() handled = handled + 1 end)
            local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
            box:SetSize(100, 100); box:SetPoint("CENTER")
            local view = CreateScrollBoxListLinearView()
            view:SetElementExtent(20)
            view:SetElementInitializer("Button", function(frame, item)
                T.eq(frame:GetElementData(), item)
                ran[item.id] = true
                if item.id == 1 then boom() end
            end)
            view:SetElementResetter(function() counts[#counts + 1] = #view:GetFrames() end)
            view:SetFrameFactoryResetter(function(pool, frame, new)
                T.ok(pool, "the resetter gets the pool")
                if new then made = made + 1 else reset = frame:GetElementData().id end
            end)
            box:Init(view)
            box:RegisterCallback("OnAcquiredFrame", function(_, _, item) order[#order + 1] = "acquired" .. item.id end, order)
            box:RegisterCallback("OnInitializedFrame", function(_, _, item) order[#order + 1] = "ready" .. item.id end, order)
            local data = CreateDataProvider()
            data:Insert({ id = 1 }, { id = 2 })
            box:SetDataProvider(data); ctx.advance(0.1)
            seterrorhandler(before)
            -- In any order: Blizzard's code keys the initializers by frame.
            T.ok(ran[1] and ran[2], "both rows ran")
            T.ok(handled >= 1)
            T.ok(made >= 2, "the resetter runs for a new frame")
            T.eq(table.concat({ order[1], order[2], order[3] }, " "), "acquired1 acquired2 ready2")
            local last = box:FindFrameByPredicate(function() return true end)
            counts = {}
            box:RemoveDataProvider()
            T.eq(table.concat(counts, " "), "2 1", "each released row leaves the list")
            T.eq(last and last.GetElementData, nil)
            T.ok(reset, "the frame factory's resetter gets the pool, the frame and new")
        end, entry[2])
    end)
    local function run(setup)
        return Runner.run({ toc = entry[2], level = 9, steps = { { hook = "test" } } }, { uiSource = false,
            hooks = { test = function(ctx) list(ctx, setup) end } })
    end
    test(entry[1] .. ": a list without an error passes", function() T.eq(run(function() end).ok, true) end)
    for name, setup in pairs(cases) do
        test(entry[1] .. ": an error in a " .. name .. " fails the test", function()
            local r = run(setup)
            T.eq(r.ok, false)
            T.ok(tostring(r.steps[1].detail):find(name:find("no row") and "frame was not returned" or "ADDON-BUG", 1, true), tostring(r.steps[1].detail))
        end)
    end
end
finish()
