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

W.both("auction status notices identify the affected auction without changing ownership", function(ctx)
    local seen = W.watch("AUCTION_HOUSE_NEW_BID_RECEIVED", "AUCTION_HOUSE_AUCTIONS_EXPIRED", "AUCTION_HOUSE_SCRIPT_DEPRECATED")
    ctx.state({ auctions = { notices = { newBidID = 91, expiredID = 92, scriptDeprecated = true } } })
    T.raises(function() ctx.state({ auctions = { notices = { newBidID = -1 } } }) end, "newBidID")
    T.eq(ctx.state().auctions.notices, nil)
    return table.concat(seen, ",")
end, "returned [AUCTION_HOUSE_NEW_BID_RECEIVED|91,AUCTION_HOUSE_AUCTIONS_EXPIRED|92,AUCTION_HOUSE_SCRIPT_DEPRECATED]")

test("Forever auction query stages distinguish rejection, failure and published results", function()
    T.eq(W.ok(9, function(ctx)
        local a = C_AuctionHouse
        local seen = W.watch("AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
            "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
            "AUCTION_HOUSE_BROWSE_FAILURE")
        local frame, keys = CreateFrame("Frame"), {}
        frame:RegisterEvent("AUCTION_HOUSE_NEW_RESULTS_RECEIVED")
        frame:SetScript("OnEvent", function(_, _, ...)
            T.eq(select("#", ...), 1)
            local key = ...
            keys[#keys+1] = key and key.itemID or "browse"
            if key then key.itemID = 0 end
        end)
        ctx.state({ auctions = { open = true } })
        ctx.advance(1) -- Blizzard's auction frame sends its own queries when the house opens.
        for _, list in ipairs({ seen, keys }) do for i = #list, 1, -1 do list[i] = nil end end
        ctx.state({ auctions = { open = true, dropNextQuery = true, failNextBrowse = true,
            rows = { { itemID = 2589, auctionID = 1, minBid = 20 } } } })
        a.SendBrowseQuery({})
        T.ok(a.IsThrottledMessageSystemReady())
        T.same(seen, { "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" })
        a.SendBrowseQuery({})
        T.eq(a.IsThrottledMessageSystemReady(), false)
        ctx.advance(0)
        T.eq(#keys, 0)
        T.same(seen, { "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
            "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED" })
        a.SendBrowseQuery({})
        ctx.advance(0)
        local key = a.MakeItemKey(2589)
        a.SendSearchQuery(key, {})
        ctx.advance(0)
        return W.J(table.concat(keys, ","), key.itemID, a.GetNumItemSearchResults(key))
    end, W.FOREVER), "returned [browse,2589|2589|1]")
end)

W.finish()
