local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era Eclipse direction reports only changes between explicit valid directions", function()
    W.ok(9, function(ctx)
        local seen = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ECLIPSE_DIRECTION_CHANGE")
        frame:SetScript("OnEvent", function(_, _, direction, ...)
            T.eq(select("#", ...), 0)
            T.eq(GetEclipseDirection(), direction)
            seen[#seen + 1] = direction
        end)
        for _, direction in ipairs({ "sun", "moon", "moon", "none", "invalid", "sun" }) do
            ctx.character({ player = { eclipseDirection = direction } })
        end
        ctx.character({ player = {} })
        ctx.character({ player = { eclipseDirection = "moon" } })
        T.same(seen, { "moon", "none" })
    end, W.ERA)
end)

test("Forever player snapshots leave Eclipse unavailable", function()
    W.ok(9, function(ctx)
        local seen = W.watch("ECLIPSE_DIRECTION_CHANGE")
        ctx.character({ player = { eclipseDirection = "sun" } })
        ctx.character({ player = { eclipseDirection = "moon" } })
        T.eq(GetEclipseDirection, nil)
        T.same(seen, {})
    end, W.FOREVER)
end)

finish()
