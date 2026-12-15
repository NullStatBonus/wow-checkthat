local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J, watch = W.ok, W.J, W.watch

test("Forever active delve data notifies party changes and shutdown", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("ACTIVE_DELVE_DATA_UPDATE")
        f:SetScript("OnEvent", function(_, _, ...)
            local active = C_DelvesUI.GetActiveDelveTier()
            seen[#seen + 1] = J(select("#", ...), active and active.tier,
                C_DelvesUI.IsEligibleForActiveDelveRewards("player"))
        end)
        ctx.state({ delves = { season = 1 } })
        ctx.state({ delves = { activeTier = { tier = 3 }, eligible = { player = true }, season = 1 } })
        ctx.state({ delves = { activeTier = { tier = 3 }, eligible = { player = true }, season = 2 } })
        ctx.state({ delves = { activeTier = { tier = 4 }, eligible = { player = true }, season = 2 } })
        ctx.state({ delves = { activeTier = { tier = 4 }, eligible = { player = false } } })
        ctx.state({ delves = false })
        ctx.state({ delves = false })
        return table.concat(seen, ",")
    end, W.FOREVER), "returned [0|3|true,0|4|true,0|4|false,0|nil|false]")
end)

test("Forever local delve entrance selection refreshes walk-in data", function()
    T.eq(ok(9, function(ctx)
        local events = watch("ACTIVE_DELVE_DATA_UPDATE", "WALK_IN_DATA_UPDATE")
        ctx.state({ delves = { entrance = { type = Enum.TieredEntranceType.Delve,
            tiers = { { tier = 2, unlocked = true } } } } })
        C_DelvesUI.SelectDelveEntranceTier(2)
        ctx.advance(0)
        return J(C_DelvesUI.GetActiveDelveTier().tier, table.concat(events, ","))
    end, W.FOREVER), "returned [2|WALK_IN_DATA_UPDATE]")
    T.eq(ok(9, function() return type(C_DelvesUI) end, W.ERA), "returned [nil]")
end)

finish()
