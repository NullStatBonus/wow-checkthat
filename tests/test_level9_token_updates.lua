local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("token status notice reads the committed market snapshot", function(ctx)
    local seen = {}
    local market = C_WowTokenPublic
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TOKEN_STATUS_CHANGED")
    frame:SetScript("OnEvent", function(_, _, ...)
        seen[#seen + 1] = W.J(select("#", ...), market.GetCommerceSystemStatus())
    end)
    ctx.state({ tokenMarket = { enabled = true, pollTimeSeconds = 30 } })
    ctx.state({ tokenMarket = { enabled = true, pollTimeSeconds = 45, statusChanged = true } })
    ctx.state({ tokenMarket = { enabled = true, pollTimeSeconds = 45, price = 100 } })
    T.raises(function()
        ctx.state({ tokenMarket = { statusChanged = "yes" } })
    end, "tokenMarket.statusChanged needs a boolean")
    T.eq(market.GetCurrentMarketPrice(), 100)
    ctx.state({ tokenMarket = false })
    return table.concat(seen, ",")
end, "returned [0|true|45|false]")

W.finish()
