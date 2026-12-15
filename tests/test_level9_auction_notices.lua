local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("auction notices deliver the documented payloads on each explicit update", function(ctx)
    local got = W.watch("AUCTION_HOUSE_SHOW_NOTIFICATION", "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",
        "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "AUCTION_HOUSE_SHOW_ERROR")
    local notices = Enum.AuctionHouseNotification
    local errors = Enum.AuctionHouseError
    ctx.state({ auctions = { notices = {
        notification = notices.BidPlaced,
        formatted = { notification = notices.AuctionSold, text = "Linen Cloth", auctionID = 42 },
        commodityWon = { commodityName = "Copper Ore", commodityQuantity = 3 },
        error = errors.NotEnoughMoney,
    } } })
    ctx.advance(1)
    local outbid = { notices = { formatted = { notification = notices.AuctionOutbid, text = "Linen Cloth" } } }
    ctx.state({ auctions = outbid })
    ctx.state({ auctions = outbid })
    ctx.state({ auctions = false })
    return W.J(#got, unpack(got))
end, "returned [6|AUCTION_HOUSE_SHOW_NOTIFICATION|0|AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION|4|Linen Cloth|42"
    .. "|AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION|Copper Ore|3|AUCTION_HOUSE_SHOW_ERROR|0"
    .. "|AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION|3|Linen Cloth|AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION|3|Linen Cloth]")

W.both("malformed auction notices leave the auction snapshot and event queue intact", function(ctx)
    ctx.state({ auctions = { ready = false } })
    local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_SHOW_NOTIFICATION")
    local invalid = { notification = Enum.AuctionHouseNotification.BidPlaced, formatted = { text = "Copper" } }
    local ok = pcall(ctx.state, { auctions = { open = true, notices = invalid } })
    local ready = CanSendAuctionQuery or C_AuctionHouse.IsThrottledMessageSystemReady
    return W.J(ok, (ready()), #got)
end, "returned [false|false|0]")

W.finish()
