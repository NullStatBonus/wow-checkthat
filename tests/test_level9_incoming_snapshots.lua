local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local currency, auction = "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED", "REPLICATE_ITEM_LIST_UPDATE"

test("Era snapshot notices deliver no payload and leave legacy auction and currency state alone", function()
    W.ok(9, function(ctx)
        local frame, seen = CreateFrame("Frame"), {}
        for _, name in ipairs({ currency, auction, "AUCTION_ITEM_LIST_UPDATE", "CURRENCY_DISPLAY_UPDATE" }) do
            frame:RegisterEvent(name)
        end
        frame:SetScript("OnEvent", function(_, event, ...)
            T.eq(select("#", ...), 0)
            seen[#seen + 1] = event
        end)
        ctx.state({ incomingAccountCurrency = true })
        ctx.state({ incomingAuctionReplication = true })
        ctx.state({ incomingAccountCurrency = true })
        ctx.advance(0)
        T.same(seen, { currency, auction, currency })
        T.eq(C_CurrencyInfo.RequestCurrencyDataForAccountCharacters, nil)
        T.eq(C_AuctionHouse and C_AuctionHouse.ReplicateItems, nil)
        T.eq(ctx.state().incomingAccountCurrency, nil)
        T.eq(ctx.state().incomingAuctionReplication, nil)
        T.raises(function() ctx.state({ incomingAccountCurrency = "true" }) end, "incomingAccountCurrency")
        T.raises(function() ctx.state({ incomingAuctionReplication = {} }) end, "incomingAuctionReplication")
    end, W.ERA)
end)

test("Forever requires actual requests and rejects Era snapshot notices", function()
    W.ok(9, function(ctx)
        local seen = W.watch(currency, auction)
        T.raises(function() ctx.state({ incomingAccountCurrency = true }) end, "incomingAccountCurrency")
        T.raises(function() ctx.state({ incomingAuctionReplication = true }) end, "incomingAuctionReplication")
        T.eq(#seen, 0)
        C_CurrencyInfo.RequestCurrencyDataForAccountCharacters()
        C_CurrencyInfo.RequestCurrencyDataForAccountCharacters()
        C_AuctionHouse.ReplicateItems()
        T.eq(#seen, 1)
        ctx.advance(0)
        T.eq(#seen, 2)
    end, W.FOREVER)
end)

finish()
