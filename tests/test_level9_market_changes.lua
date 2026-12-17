local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("black market opens once and delivers explicit server notices", function(ctx)
    local seen = W.watch("BLACK_MARKET_OPEN", "BLACK_MARKET_OUTBID", "BLACK_MARKET_WON",
        "BLACK_MARKET_UNAVAILABLE", "BLACK_MARKET_CLOSE")
    local items = { { marketID = 7, itemID = 42, currBid = 20 } }
    ctx.state({ blackMarket = { open = true, items = items } })
    ctx.state({ blackMarket = { open = true, items = items, notices = {
        outbid = { marketID = 7, itemID = 42 }, won = { marketID = 9, itemID = 84 },
    } } })
    T.eq(ctx.state().blackMarket.notices, nil)
    T.eq(select(11, C_BlackMarket.GetItemInfoByID(7)), 20)
    C_BlackMarket.Close()
    ctx.advance(0)
    ctx.state({ blackMarket = { notices = { unavailable = true } } })
    T.eq(C_BlackMarket.GetNumItems(), 0)
    return table.concat(seen, ",")
end, "returned [BLACK_MARKET_OPEN,BLACK_MARKET_OUTBID|7|42,BLACK_MARKET_WON|9|84,BLACK_MARKET_CLOSE,BLACK_MARKET_UNAVAILABLE]")

W.both("malformed black market notices preserve the prior market", function(ctx)
    ctx.state({ blackMarket = { open = true, items = { { marketID = 7 } } } })
    local seen = W.watch("BLACK_MARKET_OUTBID", "BLACK_MARKET_WON")
    T.raises(function()
        ctx.state({ blackMarket = { notices = {
            outbid = { marketID = 7, itemID = 42 }, won = { marketID = 9, itemID = 0 },
        } } })
    end, "blackMarket.notices.won")
    return W.J(C_BlackMarket.GetNumItems(), #seen)
end, "returned [1|0]")

test("Forever item-key notification observers can read the incoming metadata", function()
    T.eq(W.ok(9, function(ctx)
        local auction = C_AuctionHouse
        local key, frame, seen = auction.MakeItemKey(2589), CreateFrame("Frame"), {}
        frame:RegisterEvent("ITEM_KEY_ITEM_INFO_RECEIVED")
        frame:SetScript("OnEvent", function(_, _, ...)
            T.eq(select("#", ...), 1)
            seen[#seen + 1] = W.J(..., auction.GetItemKeyInfo(key).itemName)
        end)
        local market = { rows = { { itemID = 2589, auctionID = 1 } } }
        ctx.state({ auctions = market })
        T.eq(auction.GetItemKeyInfo(key), nil)
        market.rows[1].itemKeyInfo = { itemName = "Linen Cloth" }
        market.notices = { itemKeyInfoReceivedID = 2589 }
        ctx.state({ auctions = market })
        T.eq(ctx.state().auctions.notices, nil)
        market.notices = nil
        ctx.state({ auctions = market })
        market.notices = { itemKeyInfoReceivedID = -1 }
        T.raises(function() ctx.state({ auctions = market }) end, "itemKeyInfoReceivedID")
        return W.J(#seen, unpack(seen))
    end, W.FOREVER), "returned [1|2589|Linen Cloth]")
end)

test("Era auctions do not accept modern item-key metadata notices", function()
    T.eq(W.ok(9, function(ctx)
        local seen = W.watch("ITEM_KEY_ITEM_INFO_RECEIVED")
        T.raises(function()
            ctx.state({ auctions = { notices = { itemKeyInfoReceivedID = 2589 } } })
        end, "itemKeyInfoReceivedID")
        return #seen
    end, W.ERA), "returned [0]")
end)

W.finish()
