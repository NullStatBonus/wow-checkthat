local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("deleting and returning mail close the removed inbox index", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ mail = { { subject = "Return" }, { subject = "Delete", canDelete = true } } })
            local got = W.watch("CLOSE_INBOX_ITEM")
            DeleteInboxItem(1)
            DeleteInboxItem(2)
            ReturnInboxItem(1)
            ReturnInboxItem(1)
            return W.J(#got, got[1], got[2], GetInboxNumItems())
        end, toc), "returned [2|CLOSE_INBOX_ITEM|2|CLOSE_INBOX_ITEM|1|0|0]")
    end
end)

test("a bag open request sends its bag index once per transition", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local got = W.watch("BAG_OPEN")
            local bags = { [1] = { slots = { 2589 }, openRequested = true } }
            ctx.character({ bags = bags })
            ctx.character({ bags = bags })
            local malformed = pcall(ctx.character, { bags = { [1] = { openRequested = 1 } } })
            bags[1].openRequested = false
            ctx.character({ bags = bags })
            bags[1].openRequested = true
            ctx.character({ bags = bags })
            return W.J(#got, got[1], got[2], malformed)
        end, toc), "returned [2|BAG_OPEN|1|BAG_OPEN|1|false]")
    end
end)

test("auction availability and delivery delays generate distinct events", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local got = W.watch("AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_DISABLED",
                "AUCTION_HOUSE_ITEM_DELIVERY_DELAY_UPDATE")
            ctx.state({ auctions = { open = true, disabled = true } })
            ctx.state({ auctions = { open = true, disabled = true } })
            ctx.state({ auctions = { open = true, purchasedItemDeliveryDelay = 0, cancelledItemDeliveryDelay = 60 } })
            ctx.state({ auctions = { open = true, purchasedItemDeliveryDelay = 0, cancelledItemDeliveryDelay = 60 } })
            ctx.state({ auctions = { open = true, purchasedItemDeliveryDelay = 1 } })
            return W.J(#got, got[1], got[2], got[3])
        end, toc), "returned [3|AUCTION_HOUSE_DISABLED|AUCTION_HOUSE_SHOW|AUCTION_HOUSE_ITEM_DELIVERY_DELAY_UPDATE|0|60]")
    end
end)

W.finish()
