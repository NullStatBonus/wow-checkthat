local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever TOC imports share only successful earlier modules in the same load", function()
    local prior
    for i = 1, 2 do
        W.ok(9, function(ctx)
            local ns = ctx.ns
            T.ok(ns.record and ns.relative == ns.record and ns.nested == ns.record, "lost local module")
            T.ok(ns.record ~= prior)
            T.ok(ns.loaded and L9ModuleChildOK, "nested module load")
            T.eq(ns.restored, ns.record)
            prior = ns.record
            T.eq(ns.flag, false)
            T.eq(ns.early, nil)
            T.eq(ns.bad, nil)
        end, W.FX .. "L9Modules/L9Modules_Camelot.toc")
    end
end)

W.finish()
