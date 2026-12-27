-- The auction house on the shared offline server (#1140, tests/fake_auction.lua, tools/server-rules/auction.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "PLAYER_MONEY", "BAG_UPDATE", "UI_ERROR_MESSAGE", "CHAT_MSG_SYSTEM", "UPDATE_PENDING_MAIL", "NEW_AUCTION_UPDATE", "AUCTION_ITEM_LIST_UPDATE",
    "AUCTION_OWNED_LIST_UPDATE", "AUCTION_BIDDER_LIST_UPDATE", "AUCTION_MULTISELL_START", "AUCTION_MULTISELL_UPDATE", "AUCTION_MULTISELL_FAILURE",
    "AUCTION_HOUSE_SHOW_NOTIFICATION", "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_FAILURE", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_NEW_RESULTS_RECEIVED", "COMMODITY_SEARCH_RESULTS_RECEIVED", "OWNED_AUCTIONS_UPDATED", "BIDS_UPDATED", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
    "BID_ADDED", "AUCTION_CANCELED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_NEW_BID_RECEIVED", "AUCTION_HOUSE_AUCTIONS_EXPIRED" }
-- fn gets ctx and heard(), the events since its last call. The messages of WoW Forever's queue are left out unless heard("all") asks for them.
-- The stock window of Blizzard's code sends requests of its own, so the exact sequences run without it. stock = true lets it open.
local function on(client, name, server, fn, stock)
    test("auction server: " .. client .. " " .. name, function()
        local ok, err
        local opts = {}
        if not stock then opts.uiSource = false end
        opts.hooks = { t = function(ctx)
            local got = {}
            local f = CreateFrame("Frame")
            for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end -- some exist on one client only
            f:SetScript("OnEvent", function(_, e, a, b)
                local short = e:gsub("^AUCTION_HOUSE_", ""):gsub("^THROTTLED_", "~")
                if e == "UI_ERROR_MESSAGE" then short = short .. ":" .. tostring(b) elseif e ~= "BAG_UPDATE" and e ~= "PLAYER_MONEY" and a ~= nil and type(a) ~= "table" then short = short .. ":" .. tostring(a) end
                got[#got + 1] = short
            end)
            local function heard(all)
                local out = {}
                for _, e in ipairs(got) do if all or e:sub(1, 1) ~= "~" and e ~= "BAG_UPDATE" and not e:find("RESULTS_RECEIVED", 1, true) then out[#out + 1] = e end end
                got = {}
                return table.concat(out, " ")
            end
            ok, err = pcall(fn, ctx, heard)
            return true
        end }
        local r = Runner.run({ toc = TOC[client], level = 9, server = server, steps = { { hook = "t" } } }, opts)
        if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
        if not ok then error(err, 0) end
    end)
end
local function era(...) on("era", ...) end
local function forever(...) on("forever", ...) end
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end
local function start(ctx, auctions, extra)
    local c = { money = 1000, bags = { [0] = { size = 4, slots = { { id = 42, name = "Test pelt", count = 5, maxStack = 20, sellPrice = 100 } } } } }
    for k, v in pairs(extra or {}) do c[k] = v end
    ctx.character(c)
    auctions.open = true
    ctx.state({ auctions = auctions })
    ctx.advance(0)
end
local NOTE = function(kind) return tostring(Enum.AuctionHouseNotification[kind]) end
local WRONG = function(kind) return "SHOW_ERROR:" .. tostring(Enum.AuctionHouseError[kind]) end

-- ===== Classic Era =====
local function search(ctx) QueryAuctionItems("", 0, 0, 0, false, -1, false, false, nil); ctx.settle(); ctx.advance(0.3) end
local function pelts(more)
    local r = { name = "Pelt", itemID = 7, count = 2, minBid = 100, buyoutPrice = 400 }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end

era("a search shows the house of the moment the server answered", { delay = 1 }, function(ctx, heard)
    start(ctx, { rows = { pelts(), pelts({ name = "Hide", itemID = 8 }) } }); heard()
    QueryAuctionItems("", 0, 0, 0, false, -1, false, false, nil)
    T.eq(CanSendAuctionQuery(), false); ctx.advance(0.4); T.eq(CanSendAuctionQuery(), true)
    T.eq(GetNumAuctionItems("list"), 0)
    ctx.advance(0.2); T.eq(ctx.server.act("Ann", "auctionbid", { item = 8 }), "bought")
    ctx.settle(); T.eq(heard(), "AUCTION_ITEM_LIST_UPDATE"); T.eq((select(2, GetNumAuctionItems("list"))), 2) -- out of date
    PlaceAuctionBid("list", 2, 400); ctx.settle()
    T.eq(row(ctx).result, "item-not-found"); T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_ITEM_NOT_FOUND); T.eq(GetMoney(), 1000)
    search(ctx); T.eq((select(2, GetNumAuctionItems("list"))), 1)
end)

era("a full scan waits 15 minutes", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts() } })
    QueryAuctionItems("", 0, 0, 0, false, -1, true, false, nil); ctx.settle(); ctx.advance(1)
    T.eq(GetNumAuctionItems("list"), 1)
    local one, all = CanSendAuctionQuery(); T.eq(one, true); T.eq(all, false)
    ctx.advance(900); T.eq((select(2, CanSendAuctionQuery())), true)
end)

era("a bid costs its price, and a higher own bid only the difference", { delay = 1 }, function(ctx, heard)
    start(ctx, { rows = { pelts() } }); search(ctx); heard()
    PlaceAuctionBid("list", 1, 100); ctx.advance(0.6)
    T.eq(row(ctx).result, "bid"); T.eq(GetMoney(), 1000); T.eq((select(11, GetAuctionItemInfo("list", 1))), 0)
    ctx.settle(); T.eq(GetMoney(), 900)
    T.eq((select(11, GetAuctionItemInfo("list", 1))), 100); T.eq((select(12, GetAuctionItemInfo("list", 1))), true); T.eq((select(9, GetAuctionItemInfo("list", 1))), 5)
    T.eq(GetNumAuctionItems("bidder"), 1)
    T.eq(heard(), "PLAYER_MONEY SHOW_NOTIFICATION:" .. NOTE("BidPlaced") .. " AUCTION_ITEM_LIST_UPDATE AUCTION_BIDDER_LIST_UPDATE")
    PlaceAuctionBid("list", 1, 104); ctx.settle(); T.eq(row(ctx).result, "bid-increment"); T.eq(GetMoney(), 900)
    PlaceAuctionBid("list", 1, 105); ctx.settle(); T.eq(row(ctx).result, "bid"); T.eq(GetMoney(), 895)
    start(ctx, { rows = { pelts({ buyoutPrice = 0 }) } }, { money = 50000 }); search(ctx); PlaceAuctionBid("list", 1, 24680); ctx.settle()
    T.eq((select(9, GetAuctionItemInfo("list", 1))), 1200) -- 5%, rounded down to two digits
end)

era("the refusals of a bid, each with its text", true, function(ctx, heard)
    start(ctx, { rows = { pelts(), pelts({ bidAmount = 200, minIncrement = 10 }), pelts({ containsAccountItem = true }) } }); search(ctx); heard()
    local function try(index, price, result, text)
        PlaceAuctionBid("list", index, price); ctx.settle()
        T.eq(row(ctx).result, result); T.eq(heard(), text and "UI_ERROR_MESSAGE:" .. text or ""); T.eq(GetMoney(), ctx.character().money)
    end
    try(1, 99, "bid-too-low", ERR_AUCTION_BID_INCREMENT)
    try(2, 200, "higher-bid", ERR_AUCTION_HIGHER_BID)
    try(2, 209, "bid-increment", ERR_AUCTION_BID_INCREMENT)
    try(3, 400, "bid-own", ERR_AUCTION_BID_OWN)
    T.eq(GetMoney(), 1000)
    -- The money is gone between the click and the server.
    ctx.character({ money = 500 }); PlaceAuctionBid("list", 1, 400); PlaceAuctionBid("list", 2, 210); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq(GetMoney(), 100)
    if heard():find("UI_ERROR_MESSAGE", 1, true) then error("Era's server says nothing", 0) end
end)

era("the forced refusals", true, function(ctx, heard)
    start(ctx, { rows = { pelts() } }); search(ctx); heard()
    for result, text in pairs({ ["auctioneer-unreachable"] = "", ["restricted-account"] = "UI_ERROR_MESSAGE:" .. ERR_RESTRICTED_ACCOUNT_TRIAL }) do
        ctx.server.plan("auctionbid", { fail = result }); PlaceAuctionBid("list", 1, 400); ctx.settle()
        T.eq(row(ctx).result, result); T.eq(heard(), text); T.eq(GetMoney(), 1000)
    end
end)

era("a bid that comes first makes a buyout pay the rest", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts() } }); search(ctx)
    PlaceAuctionBid("list", 1, 100); PlaceAuctionBid("list", 1, 400); ctx.settle()
    T.eq(row(ctx, 3).result, "bid"); T.eq(GetMoney(), 600); T.eq(GetNumAuctionItems("list"), 0); T.eq(GetNumAuctionItems("bidder"), 0)
end)
era("a buyout over the price pays no more, once", { delay = 1 }, function(ctx, heard)
    start(ctx, { rows = { pelts() } }); search(ctx); heard()
    PlaceAuctionBid("list", 1, 450); PlaceAuctionBid("list", 1, 400); ctx.settle()
    T.eq(row(ctx, 2).result, "bid"); T.eq(row(ctx, 3).result, "item-not-found")
    T.eq(GetMoney(), 600); T.eq(GetNumAuctionItems("list"), 0); T.eq((select(2, GetNumAuctionItems("list"))), 0)
    T.eq(GetInboxNumItems(), 1); T.eq((select(4, GetInboxItem(1, 1))), 2)
    T.eq(heard(), "PLAYER_MONEY SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionWon") .. " AUCTION_ITEM_LIST_UPDATE AUCTION_BIDDER_LIST_UPDATE UPDATE_PENDING_MAIL UI_ERROR_MESSAGE:" .. ERR_ITEM_NOT_FOUND)
end)

local function toSlot() C_Container.PickupContainerItem(0, 1); ClickAuctionSellItemButton() end
era("a post takes the deposit and the stack", { delay = 1 }, function(ctx, heard)
    start(ctx, {}); toSlot(); heard()
    T.eq(GetAuctionDeposit(1, 100, 400, 2, 1), 10); T.eq(GetAuctionDeposit(3, 100, 400, 2, 1), 120)
    PostAuction(100, 400, 1, 2, 1); ctx.advance(0.6)
    T.eq(row(ctx).result, "posted"); T.eq(GetMoney(), 1000); T.eq(C_Item.GetItemCount(42), 5); T.eq(GetNumAuctionItems("owner"), 0)
    ctx.settle(); T.eq(GetMoney(), 990); T.eq(C_Item.GetItemCount(42), 3); T.eq(GetNumAuctionItems("owner"), 1); T.eq(GetAuctionItemTimeLeft("owner", 1), 2)
    T.eq(heard(), "PLAYER_MONEY CHAT_MSG_SYSTEM:" .. ERR_AUCTION_STARTED .. " NEW_AUCTION_UPDATE AUCTION_OWNED_LIST_UPDATE")
    search(ctx); T.eq((GetAuctionItemInfo("list", 1)), "Test pelt"); PlaceAuctionBid("list", 1, 400); ctx.settle(); T.eq(row(ctx).result, "bid-own")
end)
era("the list of the own listings follows a post after its own request", { delay = 1 }, function(ctx)
    start(ctx, { owner = { pelts() } }); GetOwnerAuctionItems(0); ctx.settle(); toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle()
    T.eq(GetNumAuctionItems("owner"), 2); T.eq((select(2, GetNumAuctionItems("owner"))), 2)
end)
era("several stacks go one after the other, and stop at the first refusal", { delay = 1 }, function(ctx, heard)
    start(ctx, {}); toSlot(); heard()
    PostAuction(100, 0, 1, 2, 2); ctx.settle()
    T.eq(C_Item.GetItemCount(42), 1); T.eq(GetMoney(), 980); T.eq(GetNumAuctionItems("owner"), 2)
    local once = "PLAYER_MONEY CHAT_MSG_SYSTEM:" .. ERR_AUCTION_STARTED .. " AUCTION_MULTISELL_UPDATE:%d NEW_AUCTION_UPDATE AUCTION_OWNED_LIST_UPDATE"
    T.eq(heard(), "AUCTION_MULTISELL_START:2 " .. once:format(1) .. " " .. once:format(2))
    start(ctx, {}); toSlot(); heard()
    PostAuction(100, 0, 1, 1, 3); ctx.advance(1); ctx.character({ money = 3 }); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq(GetNumAuctionItems("owner"), 1); T.eq(GetMoney(), 3); T.eq(C_Item.GetItemCount(42), 4)
    local text = heard(); if not text:find("UI_ERROR_MESSAGE:" .. ERR_NOT_ENOUGH_MONEY .. " AUCTION_MULTISELL_FAILURE", 1, true) then error(text, 0) end
end)
era("a post of an item that moved, or that is bound, takes nothing", { delay = 1 }, function(ctx, heard)
    start(ctx, {}); toSlot(); heard()
    PostAuction(100, 0, 1, 5, 1); C_Container.PickupContainerItem(0, 1); C_Container.PickupContainerItem(0, 2); ctx.settle()
    T.eq(row(ctx).result, "item-not-found"); T.eq(heard():find(ERR_ITEM_NOT_FOUND, 1, true) ~= nil, true); T.eq(GetMoney(), 1000); T.eq(C_Item.GetItemCount(42), 5)
    start(ctx, {}); toSlot(); PostAuction(100, 0, 1, 5, 1)
    ctx.character({ bags = { [0] = { size = 4, slots = { { id = 42, name = "Test pelt", count = 5, maxStack = 20, sellPrice = 100, bound = true } } } } }); ctx.settle(); T.eq(row(ctx).result, "not-tradeable")
    for result, text in pairs({ ["price-too-high"] = ERR_NOT_ENOUGH_MONEY, ["bid-above-buyout"] = ERR_AUCTION_HIGHER_BID, ["bad-duration"] = ERR_AUCTION_DATABASE_ERROR,
        ["too-many-auctions"] = ERR_AUCTION_DATABASE_ERROR, ["not-tradeable"] = ERR_AUCTION_BOUND_ITEM, ["restricted-account"] = ERR_RESTRICTED_ACCOUNT_TRIAL }) do
        start(ctx, {}); toSlot(); heard()
        ctx.server.plan("auctionpost", { fail = result }); PostAuction(100, 0, 1, 5, 1); ctx.settle()
        T.eq(row(ctx).result, result); T.eq(heard(), "UI_ERROR_MESSAGE:" .. text); T.eq(GetMoney(), 1000); T.eq(C_Item.GetItemCount(42), 5)
    end
end)

era("a cancel returns the item by mail, and costs a part of the bid", { delay = 1 }, function(ctx, heard)
    start(ctx, { owner = { pelts({ bidAmount = 200, highBidder = "Ann" }), pelts() } }); heard()
    CancelAuction(1); ctx.settle()
    T.eq(row(ctx).result, "cancelled"); T.eq(GetMoney(), 990); T.eq(GetNumAuctionItems("owner"), 1); T.eq(GetInboxNumItems(), 1); T.eq((select(4, GetInboxItem(1, 1))), 2)
    T.eq(heard(), "PLAYER_MONEY SHOW_NOTIFICATION:" .. NOTE("AuctionRemoved") .. " AUCTION_OWNED_LIST_UPDATE UPDATE_PENDING_MAIL")
    CancelAuction(1); CancelAuction(1); ctx.settle()
    T.eq(row(ctx).result, "not-yours"); T.eq(GetMoney(), 990); T.eq(GetInboxNumItems(), 2)
    T.eq(heard():find("UI_ERROR_MESSAGE:" .. ERR_AUCTION_DATABASE_ERROR, 1, true) ~= nil, true)
end)
era("a cancel without the money for its cost is silent", { delay = 1 }, function(ctx, heard)
    start(ctx, { owner = { pelts({ bidAmount = 200 }) } }, { money = 10 }); heard()
    CancelAuction(1); ctx.character({ money = 9 }); heard(); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq(heard(), ""); T.eq(GetNumAuctionItems("owner"), 1); T.eq(GetMoney(), 9)
end)

era("a sale: the notice at once, the money by mail after an hour", { delay = 1 }, function(ctx, heard)
    start(ctx, {}); toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle(); heard()
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 42, price = 150 }), "bid"); T.eq(ctx.server.act("Ben", "auctionbid", { item = 42, price = 120 }), "higher-bid")
    T.eq(ctx.server.act("Ben", "auctionbid", { item = 42 }), "bought"); CancelAuction(1); ctx.settle()
    T.eq(row(ctx).result, "not-yours"); T.eq((select(16, GetAuctionItemInfo("owner", 1))), 1)
    T.eq(heard():find("SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionSold"), 1, true) ~= nil, true)
    ctx.advance(3500); T.eq(GetInboxNumItems(), 0); ctx.advance(101)
    T.eq(GetInboxNumItems(), 1); T.eq((select(5, GetInboxHeaderInfo(1))), 400 + 10 - 20); T.eq(heard(), "UPDATE_PENDING_MAIL")
    GetOwnerAuctionItems(0); ctx.settle(); T.eq(GetNumAuctionItems("owner"), 0)
end)
era("the end of the time: expired, won and sold", { delay = 1 }, function(ctx, heard)
    start(ctx, { rows = { pelts({ auctionID = 5 }) }, owner = { pelts({ auctionID = 6 }), pelts({ auctionID = 7, bidAmount = 200 }) } }); search(ctx)
    PlaceAuctionBid("list", 1, 100); ctx.settle(); heard()
    ctx.server.happen("auctionend", { auction = 5 }); ctx.settle()
    T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionWon") .. " UPDATE_PENDING_MAIL")
    ctx.server.happen("auctionend", { auction = 6 }); ctx.settle()
    T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionExpired") .. " UPDATE_PENDING_MAIL"); T.eq(GetInboxNumItems(), 2); T.eq(GetNumAuctionItems("owner"), 1)
    ctx.server.happen("auctionend", { auction = 7 }); ctx.settle(); T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionSold")); T.eq(GetInboxNumItems(), 2)
    T.eq((pcall(ctx.server.happen, "auctionend", { auction = 5 })), false)
end)
era("a higher bid of another player brings the money back by mail", { delay = 1 }, function(ctx, heard)
    start(ctx, { rows = { pelts() } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle(); heard()
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 7, price = 150 }), "bid"); PlaceAuctionBid("list", 1, 150); ctx.settle()
    T.eq(row(ctx).result, "higher-bid"); T.eq((select(12, GetAuctionItemInfo("list", 1))), false); T.eq((select(11, GetAuctionItemInfo("list", 1))), 150)
    T.eq(GetMoney(), 900); T.eq((select(5, GetInboxHeaderInfo(1))), 100)
    start(ctx, { rows = { pelts() } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle()
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 7 }), "bought"); PlaceAuctionBid("list", 1, 400); ctx.settle()
    T.eq(row(ctx).result, "item-not-found"); T.eq(GetNumAuctionItems("list"), 0)
end)
era("a lost answer and a closed window leave the purchase done", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts(), pelts({ itemID = 9 }) } }); search(ctx)
    ctx.server.plan("auctionbid", { drop = true }); PlaceAuctionBid("list", 1, 400); PlaceAuctionBid("list", 2, 400); CloseAuctionHouse(); ctx.settle()
    T.eq(GetMoney(), 200); T.eq(GetInboxNumItems(), 2)
end)
era("a reload keeps the house and the money on its way", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts() } }); toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle()
    ctx.server.act("Ann", "auctionbid", { item = 42 }); ctx.settle(); ctx.server.act("Ann", "auctionbid", { item = 7 })
    ctx.reload(); T.eq(GetNumAuctionItems("owner"), 1); T.eq(GetMoney(), 990)
    ctx.advance(3601); T.eq((select(5, GetInboxHeaderInfo(1))), 390)
    T.eq((select(2, pcall(ctx.server.act, "Ann", "auctionbid", { item = 7 }))):find("no such listing", 1, true) ~= nil, true)
end)

-- ===== WoW Forever =====
local function pelt9(more)
    local r = { auctionID = 11, itemID = 7, name = "Pelt", minBid = 1000, buyoutAmount = 4000 }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end
local function wait(ctx) ctx.settle(); ctx.advance(0.3) end
local function rich(ctx, auctions, money) start(ctx, auctions, { money = money or 10000 }) end

forever("one message at a time, and the newest search replaces the one that waits", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { pelt9() } }); heard()
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {} }); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), false)
    C_AuctionHouse.SendBrowseQuery({ searchString = "a", sorts = {}, filters = {} }); C_AuctionHouse.SendBrowseQuery({ searchString = "Pelt", sorts = {}, filters = {} })
    T.eq(heard("all"), "~MESSAGE_SENT ~MESSAGE_QUEUED ~MESSAGE_DROPPED ~MESSAGE_QUEUED")
    ctx.advance(1); T.eq(heard("all"), "NEW_RESULTS_RECEIVED ~MESSAGE_RESPONSE_RECEIVED BROWSE_RESULTS_UPDATED"); T.eq(#C_AuctionHouse.GetBrowseResults(), 1)
    ctx.advance(0.3); T.eq(heard("all"), "~MESSAGE_SENT"); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), false)
    wait(ctx); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), true); T.eq(#ctx.server.log(), 2)
end)
-- The orders of build 1.60.1.70862, an earlier build: ForeverAPI commit d7ba56e51d12ad74b18ef3b1cc80ac855ce75427, dumps/1.60.1.70862/timeline_20261108-200900.json.gz,
-- scenario "auction house open". Only names and positions were taken: window 2 rows 121-128, window 3 rows 26 and 88-92, window 1 rows 107-137.
-- Left out: events of other systems, and the second OWNED_AUCTIONS_UPDATED that came with TOKEN_DISTRIBUTIONS_UPDATED.
forever("a search, goods and two lists tell their events in the recorded order", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { pelt9(), { auctionID = 14, itemID = 8, name = "Ore", unitPrice = 5, quantity = 2 } } }); heard("all")
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {} }); wait(ctx)
    T.eq(heard("all"), "~MESSAGE_SENT NEW_RESULTS_RECEIVED ~MESSAGE_RESPONSE_RECEIVED BROWSE_RESULTS_UPDATED ~SYSTEM_READY")
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(8), {}, false); wait(ctx)
    T.eq(heard("all"), "~MESSAGE_SENT NEW_RESULTS_RECEIVED ~MESSAGE_RESPONSE_RECEIVED COMMODITY_SEARCH_RESULTS_RECEIVED COMMODITY_SEARCH_RESULTS_UPDATED:8 ~SYSTEM_READY")
    C_AuctionHouse.QueryOwnedAuctions({}); C_AuctionHouse.QueryBids({}, {}); wait(ctx); wait(ctx)
    T.eq(heard("all"), "~MESSAGE_SENT ~MESSAGE_QUEUED ~MESSAGE_RESPONSE_RECEIVED OWNED_AUCTIONS_UPDATED ~MESSAGE_SENT ~MESSAGE_RESPONSE_RECEIVED BIDS_UPDATED ~SYSTEM_READY")
end)
forever("the 101st request in a minute finds the house busy", true, function(ctx, heard)
    rich(ctx, { rows = { pelt9() } })
    for _ = 1, 100 do C_AuctionHouse.QueryBids({}, {}); wait(ctx) end
    T.eq(row(ctx).result, "answered"); heard()
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {} }); wait(ctx)
    T.eq(row(ctx).result, "busy"); T.eq(heard(), "BROWSE_FAILURE " .. WRONG("IsBusy"))
    ctx.advance(60); C_AuctionHouse.QueryBids({}, {}); wait(ctx); T.eq(row(ctx).result, "answered")
end)
forever("a bid, a higher own bid and the exact buyout", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { pelt9() } }); heard()
    C_AuctionHouse.PlaceBid(11, 1000); ctx.advance(0.6); T.eq(row(ctx).result, "bid"); T.eq(GetMoney(), 10000); T.eq(C_AuctionHouse.GetNumBids(), 0)
    wait(ctx); T.eq(GetMoney(), 9000); T.eq(C_AuctionHouse.GetBidInfo(1).bidAmount, 1000); T.eq(C_AuctionHouse.GetBidInfo(1).isHighBidder, true)
    T.eq(heard(), "PLAYER_MONEY SHOW_NOTIFICATION:" .. NOTE("BidPlaced") .. " BID_ADDED:11 BIDS_UPDATED")
    C_AuctionHouse.PlaceBid(11, 1000); wait(ctx); T.eq(row(ctx).result, "higher-bid"); T.eq(heard(), WRONG("HigherBid"))
    C_AuctionHouse.PlaceBid(11, 3000); wait(ctx); T.eq(GetMoney(), 7000); T.eq(C_AuctionHouse.GetBidInfo(1).minBid, 3100)
    C_AuctionHouse.PlaceBid(11, 3099); wait(ctx); T.eq(row(ctx).result, "higher-bid"); T.eq(GetMoney(), 7000); heard()
    C_AuctionHouse.PlaceBid(11, 4000); wait(ctx); T.eq(GetMoney(), 6000); T.eq(C_AuctionHouse.GetNumBids(), 0); T.eq(GetInboxNumItems(), 1)
    T.eq(heard(), "PLAYER_MONEY SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionWon") .. " PURCHASE_COMPLETED:11 BIDS_UPDATED UPDATE_PENDING_MAIL")
end)
forever("the refusals of a bid, each with its code", true, function(ctx, heard)
    rich(ctx, { rows = { pelt9(), pelt9({ auctionID = 12, containsAccountItem = true }), pelt9({ auctionID = 13, minBid = 0 }), { auctionID = 14, itemID = 8, name = "Ore", unitPrice = 5, quantity = 2 } } }, 900); heard()
    local function try(id, price, result, code)
        C_AuctionHouse.PlaceBid(id, price); wait(ctx)
        T.eq(row(ctx).result, result); T.eq(heard(), code and WRONG(code) or ""); T.eq(GetMoney(), 900)
    end
    try(99, 10, "item-not-found", "ItemNotFound")
    try(14, 5, "item-not-found", "ItemNotFound") -- goods take no bid
    try(12, 4000, "bid-own", "BidOwn")
    try(13, 500, "bid-increment", "BidIncrement")
    try(11, 999, "higher-bid", "HigherBid")
    try(11, 1000, "not-enough-money", "NotEnoughMoney")
    ctx.server.plan("auctionbid", { fail = "auctioneer-unreachable" }); try(11, 1000, "auctioneer-unreachable")
    ctx.server.plan("auctionbid", { fail = "restricted-account" }); try(11, 1000, "restricted-account", "RestrictedAccountTrial")
    ctx.server.plan("auctionbid", { fail = "busy" }); try(11, 1000, "busy", "IsBusy")
end)
forever("two buyers: the first one wins", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { pelt9() } }); heard(); C_AuctionHouse.PlaceBid(11, 4000)
    T.eq(ctx.server.act("Ann", "auctionbid", { auction = 11 }), "bought"); wait(ctx)
    T.eq(row(ctx).result, "bought"); T.eq(ctx.server.log()[1].result, "item-not-found"); T.eq(GetMoney(), 10000); T.eq(heard(), WRONG("ItemNotFound"))
end)

local function goods(id, unit, n, more)
    local r = { auctionID = id, itemID = 8, name = "Ore", unitPrice = unit, quantity = n }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end
forever("goods: a quote, then the cheapest units by mail", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { goods(21, 30, 5), goods(22, 10, 5), goods(23, 1, 5, { containsOwnerItem = true }) } }); heard()
    C_AuctionHouse.StartCommoditiesPurchase(8, 7); wait(ctx); T.eq(heard(), "COMMODITY_PRICE_UPDATED:16"); T.eq(C_AuctionHouse.GetQuoteDurationRemaining() > 28, true)
    C_AuctionHouse.ConfirmCommoditiesPurchase(8, 7); wait(ctx)
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 10000 - 110); T.eq((select(4, GetInboxItem(1, 1))), 7)
    T.eq(heard(), "PLAYER_MONEY COMMODITY_PURCHASE_SUCCEEDED UPDATE_PENDING_MAIL")
    C_AuctionHouse.StartCommoditiesPurchase(8, 4); wait(ctx); T.eq(row(ctx).result, "no-quote"); T.eq(heard(), "COMMODITY_PRICE_UNAVAILABLE")
    C_AuctionHouse.ConfirmCommoditiesPurchase(8, 1); wait(ctx); T.eq(row(ctx).result, "purchase-failed"); T.eq(heard(), "COMMODITY_PURCHASE_FAILED"); T.eq(GetMoney(), 9890)
end)
forever("goods: a higher price fails, a lower one costs less", { delay = 1 }, function(ctx)
    rich(ctx, { rows = { goods(21, 30, 5), goods(22, 10, 5) } })
    C_AuctionHouse.StartCommoditiesPurchase(8, 5); wait(ctx); T.eq(ctx.server.act("Ann", "auctionbuy", { item = 8, count = 1 }), "bought")
    C_AuctionHouse.ConfirmCommoditiesPurchase(8, 5); wait(ctx); T.eq(row(ctx).result, "purchase-failed"); T.eq(GetMoney(), 10000)
    C_AuctionHouse.StartCommoditiesPurchase(8, 6); wait(ctx); C_AuctionHouse.ConfirmCommoditiesPurchase(8, 4); wait(ctx)
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 9960) -- the amount of the quote is not compared
end)
forever("goods: of one price the newest listing goes first", true, function(ctx)
    rich(ctx, { rows = { goods(21, 10, 5), goods(22, 10, 5) } })
    C_AuctionHouse.StartCommoditiesPurchase(8, 5); wait(ctx); C_AuctionHouse.ConfirmCommoditiesPurchase(8, 5); wait(ctx)
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(8), {}, false); wait(ctx)
    T.eq(C_AuctionHouse.GetNumCommoditySearchResults(8), 1); T.eq(C_AuctionHouse.GetCommoditySearchResultInfo(8, 1).auctionID, 21)
end)
forever("goods: a quote ends at the next minute after its 30 seconds", true, function(ctx)
    rich(ctx, { rows = { goods(21, 10, 5) } })
    C_AuctionHouse.StartCommoditiesPurchase(8, 1); wait(ctx); T.eq(C_AuctionHouse.GetQuoteDurationRemaining() <= 30, true)
    ctx.advance(90); C_AuctionHouse.ConfirmCommoditiesPurchase(8, 1); wait(ctx); T.eq(row(ctx).result, "purchase-failed"); T.eq(GetMoney(), 10000)
end)

local SWORD = { [0] = { size = 4, slots = { { id = 43, name = "Test sword", count = 1, sellPrice = 100 } } } }
local function armed(ctx, auctions) start(ctx, auctions, { money = 10000, bags = SWORD }) end
forever("a post takes the deposit, and its own listing cannot be bought", { delay = 1 }, function(ctx, heard)
    armed(ctx, {}); heard()
    local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
    T.eq(C_AuctionHouse.CalculateItemDeposit(loc, 1, 1), 5); T.eq(C_AuctionHouse.CalculateItemDeposit(loc, 3, 1), 60)
    C_AuctionHouse.PostItem(loc, 1, 1, 100, 400); ctx.advance(0.6); T.eq(row(ctx).result, "posted"); T.eq(C_Item.GetItemCount(43), 1)
    wait(ctx); T.eq(GetMoney(), 9995); T.eq(C_Item.GetItemCount(43), 0); T.eq(C_AuctionHouse.GetNumOwnedAuctions(), 1)
    local id = C_AuctionHouse.GetOwnedAuctionInfo(1).auctionID
    T.eq(heard(), "PLAYER_MONEY AUCTION_CREATED:" .. id .. " OWNED_AUCTIONS_UPDATED")
    C_AuctionHouse.PlaceBid(id, 400); wait(ctx); T.eq(row(ctx).result, "bid-own"); heard()
    C_AuctionHouse.CancelAuction(id); C_AuctionHouse.CancelAuction(id); wait(ctx); T.eq(row(ctx, 3).result, "cancelled")
    T.eq(heard():find("SHOW_NOTIFICATION:" .. NOTE("AuctionRemoved") .. " AUCTION_CANCELED:" .. id .. " OWNED_AUCTIONS_UPDATED UPDATE_PENDING_MAIL", 1, true) ~= nil, true)
    wait(ctx); T.eq(row(ctx).result, "not-yours"); T.eq(heard(), WRONG("DatabaseError")); T.eq(GetInboxNumItems(), 1)
end)
forever("the refusals of a post, each with its code", true, function(ctx, heard)
    for result, code in pairs({ ["item-not-found"] = "ItemNotFound", ["not-enough-money"] = "NotEnoughMoney", ["not-tradeable"] = "BoundItem",
        ["price-too-high"] = "DatabaseError", ["bad-duration"] = "IsBusy", ["restricted-account"] = "RestrictedAccountTrial" }) do
        rich(ctx, {}); heard(); ctx.server.plan("auctionpost", { fail = result })
        C_AuctionHouse.PostItem(ItemLocation:CreateFromBagAndSlot(0, 1), 1, 1, 100, 400); wait(ctx)
        T.eq(row(ctx).result, result); T.eq(heard(), WRONG(code)); T.eq(GetMoney(), 10000); T.eq(C_Item.GetItemCount(42), 5)
    end
end)
forever("sold goods, a new bid, an end without a bid", { delay = 1 }, function(ctx, heard)
    rich(ctx, { owned = { pelt9({ auctionID = 31 }), pelt9({ auctionID = 32 }) } }); heard()
    T.eq(ctx.server.act("Ann", "auctionbid", { auction = 31, price = 1500 }), "bid"); wait(ctx); T.eq(heard(), "NEW_BID_RECEIVED:31"); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).bidAmount, 1500)
    ctx.server.happen("auctionend", { auction = 31 }); wait(ctx); T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionSold")); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).status, 1)
    ctx.server.happen("auctionend", { auction = 32 }); wait(ctx); T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionExpired") .. " AUCTIONS_EXPIRED:32 UPDATE_PENDING_MAIL")
    ctx.advance(3601); T.eq((select(5, GetInboxHeaderInfo(1))), 1500 - 75)
end)
forever("closing the window forgets the messages that wait", { delay = 1 }, function(ctx)
    rich(ctx, { rows = { pelt9(), pelt9({ auctionID = 12 }) } })
    C_AuctionHouse.PlaceBid(11, 4000); C_AuctionHouse.PlaceBid(12, 4000); C_AuctionHouse.CloseAuctionHouse(); wait(ctx); wait(ctx)
    T.eq(#ctx.server.log(), 1); T.eq(GetMoney(), 6000); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), true)
end)

forever("an answer to the closed window does not free the new one", { delay = 1 }, function(ctx)
    rich(ctx, { rows = { pelt9() } }); C_AuctionHouse.QueryBids({}, {}); C_AuctionHouse.CloseAuctionHouse()
    rich(ctx, { rows = { pelt9() } }); ctx.server.plan("auctionquery", { delay = 5 }); C_AuctionHouse.QueryBids({}, {}); ctx.advance(2)
    T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), false); ctx.advance(4); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), true)
end)

-- ===== what the reviews found =====
local function money(i) return (select(5, GetInboxHeaderInfo(i))) end
era("another character of the account owns nothing of the first one, and its letters wait", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts({ auctionID = 5 }) } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle()
    toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle()
    ctx.reload({ character = { name = "Alt" } }); ctx.character({ money = 1000 })
    T.eq(GetNumAuctionItems("owner"), 0); T.eq(GetNumAuctionItems("bidder"), 0)
    search(ctx); T.eq(GetNumAuctionItems("list"), 2); PlaceAuctionBid("list", 2, 400); ctx.settle(); T.eq(row(ctx).result, "bid-own")
    ctx.server.act("Ann", "auctionbid", { item = 42 }); ctx.server.act("Ann", "auctionbid", { item = 7 }); ctx.settle(); ctx.advance(3601)
    T.eq(GetInboxNumItems(), 0); T.eq(GetMoney(), 1000)
    ctx.reload({ character = { name = "Tester" } }); ctx.advance(0.1)
    T.eq(GetInboxNumItems(), 2); T.eq(money(1) + money(2), 100 + 390)
end)
era("death and a refused notice do not take the refund or the money of a sale", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts() } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle(); toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle()
    ctx.character({ player = { dead = true } })
    ctx.server.act("Ann", "auctionbid", { item = 7 }); ctx.settle(); T.eq(GetInboxNumItems(), 1); T.eq(money(1), 100)
    ctx.server.act("Ann", "auctionbid", { item = 42 }); ctx.settle(); ctx.advance(3601); T.eq(GetInboxNumItems(), 2)
    ctx.character({ player = { dead = false } }); start(ctx, { rows = { pelts() } }); local before = GetInboxNumItems(); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle()
    ctx.server.plan("auctionend", { fail = "item-not-found" }); ctx.server.act("Ann", "auctionbid", { item = 7 }); ctx.settle(); T.eq(GetInboxNumItems(), before + 1)
end)
era("a limit on notices does not take a refund", { delay = 1, limits = { auctionend = { count = 0, seconds = 60 } } }, function(ctx)
    start(ctx, { rows = { pelts() } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle()
    ctx.server.act("Ann", "auctionbid", { item = 7 }); ctx.settle(); T.eq(GetInboxNumItems(), 1)
end)
era("an old outbid notice does not hide a newer own bid", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts({ buyoutPrice = 0 }) } }); search(ctx); PlaceAuctionBid("list", 1, 100); ctx.settle()
    ctx.server.plan("auctionend", { delay = 6 }); ctx.server.act("Ann", "auctionbid", { item = 7, price = 150 })
    PlaceAuctionBid("list", 1, 200); ctx.settle()
    T.eq((select(11, GetAuctionItemInfo("list", 1))), 200); T.eq((select(12, GetAuctionItemInfo("list", 1))), true); T.eq(GetMoney(), 700); T.eq(money(1), 100)
end)
era("other players keep the rules, and an outbid raises the next bid", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts({ buyoutPrice = 0 }) } }, { money = 50000 }); search(ctx); PlaceAuctionBid("list", 1, 200); ctx.settle()
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 7, price = 201 }), "bid-increment"); T.eq(ctx.server.act("Ann", "auctionbid", { item = 7, price = 50 }), "bid-too-low")
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 7, price = 10000 }), "bid"); ctx.settle(); T.eq((select(9, GetAuctionItemInfo("list", 1))), 500)
    PlaceAuctionBid("list", 1, 10005); ctx.settle(); T.eq(row(ctx).result, "bid-increment")
end)
era("the leader pays only the difference of a buyout", { delay = 1 }, function(ctx)
    start(ctx, { rows = { pelts({ buyoutPrice = 900 }) } }); search(ctx); PlaceAuctionBid("list", 1, 400); ctx.settle()
    PlaceAuctionBid("list", 1, 900); ctx.settle(); T.eq(row(ctx).result, "bid"); T.eq(GetMoney(), 100); T.eq(GetInboxNumItems(), 1)
end)
era("a new house of the test takes the requests and payments of the old one away", { delay = 1 }, function(ctx)
    start(ctx, {}); toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle(); ctx.server.act("Ann", "auctionbid", { item = 42 }); ctx.settle()
    start(ctx, { rows = { pelts({ auctionID = 1 }) } }); search(ctx); ctx.advance(3601); search(ctx); T.eq(GetNumAuctionItems("list"), 1)
    PlaceAuctionBid("list", 1, 400); ctx.state({ auctions = { open = true, rows = { pelts({ auctionID = 1, name = "Hide" }) } } }); ctx.settle()
    T.eq(row(ctx).result, "item-not-found"); T.eq(GetMoney(), 1000)
end)
era("a reload stops the stacks that were not sent", { delay = 1 }, function(ctx)
    start(ctx, {}); toSlot(); PostAuction(100, 0, 1, 1, 5); ctx.advance(0.2); ctx.reload()
    T.eq(#ctx.server.log(), 1); T.eq(C_Item.GetItemCount(42), 4); T.eq(GetNumAuctionItems("owner"), 1)
end)
era("a stack that moves away between two posts ends the posting", { delay = 1 }, function(ctx, heard)
    start(ctx, {}); toSlot(); heard(); PostAuction(100, 0, 1, 2, 2); ctx.advance(0.6)
    C_Container.PickupContainerItem(0, 1); C_Container.PickupContainerItem(0, 2); ctx.advance(0.4)
    C_Container.PickupContainerItem(0, 2); C_Container.PickupContainerItem(0, 1); ctx.settle()
    T.eq(#ctx.server.log(), 1); T.eq(heard():find("AUCTION_MULTISELL_FAILURE", 1, true) ~= nil, true); T.eq(C_Item.GetItemCount(42), 3)
end)

forever("another item in the slot is not sold at the old deposit", { delay = 1 }, function(ctx)
    armed(ctx, {}); C_AuctionHouse.PostItem(ItemLocation:CreateFromBagAndSlot(0, 1), 1, 1, 100, 400)
    ctx.character({ bags = { [0] = { size = 4, slots = { { id = 43, name = "Better sword", count = 1, sellPrice = 1000 } } } } }); wait(ctx)
    T.eq(row(ctx).result, "item-not-found"); T.eq(GetMoney(), 10000); T.eq(C_Item.GetItemCount(43), 1)
end)
forever("PostItem takes one item that does not stack", true, function(ctx)
    rich(ctx, {}); C_AuctionHouse.PostItem(ItemLocation:CreateFromBagAndSlot(0, 1), 1, 1, 100, 400); wait(ctx)
    T.eq(row(ctx).result, "item-not-found"); T.eq(C_Item.GetItemCount(42), 5)
end)
forever("a cancelled quote buys nothing, also when its answer comes later", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { goods(21, 10, 5) } })
    C_AuctionHouse.StartCommoditiesPurchase(8, 2); wait(ctx); C_AuctionHouse.CancelCommoditiesPurchase(); C_AuctionHouse.ConfirmCommoditiesPurchase(8, 2); wait(ctx)
    T.eq(row(ctx).result, "purchase-failed"); heard()
    C_AuctionHouse.StartCommoditiesPurchase(8, 2); C_AuctionHouse.CancelCommoditiesPurchase(); wait(ctx); T.eq(heard(), ""); T.eq(C_AuctionHouse.GetQuoteDurationRemaining(), 0)
    C_AuctionHouse.ConfirmCommoditiesPurchase(8, 2); wait(ctx); T.eq(row(ctx).result, "purchase-failed"); T.eq(GetMoney(), 10000)
end)
forever("a buyout below the lowest next bid is refused, for every player", { delay = 1 }, function(ctx)
    rich(ctx, { rows = { pelt9() } }); C_AuctionHouse.PlaceBid(11, 5000); wait(ctx); T.eq(GetMoney(), 5000)
    C_AuctionHouse.PlaceBid(11, 4000); wait(ctx); T.eq(row(ctx).result, "higher-bid"); T.eq(GetMoney(), 5000)
    T.eq(ctx.server.act("Ann", "auctionbid", { auction = 11 }), "higher-bid"); T.eq(ctx.server.act("Ann", "auctionbid", { auction = 11, price = 6000 }), "bid"); wait(ctx)
    T.eq(C_AuctionHouse.GetBidInfo(1).minBid, 6300); T.eq(money(1), 5000)
end)
forever("goods stay goods when the last unit is sold, and a sold listing is unknown", true, function(ctx, heard)
    rich(ctx, { rows = { goods(21, 10, 5), pelt9() } }); local k = C_AuctionHouse.MakeItemKey(8)
    C_AuctionHouse.SendSearchQuery(k, {}, false); wait(ctx); T.eq(C_AuctionHouse.GetNumCommoditySearchResults(8), 1); T.eq(C_AuctionHouse.GetAuctionInfoByID(21).unitPrice, 10)
    ctx.server.act("Ann", "auctionbuy", { item = 8, count = 5 }); heard(); C_AuctionHouse.SendSearchQuery(k, {}, false); wait(ctx)
    T.eq(heard(), "COMMODITY_SEARCH_RESULTS_UPDATED:8"); T.eq(C_AuctionHouse.GetNumCommoditySearchResults(8), 0); T.eq(C_AuctionHouse.GetAuctionInfoByID(21), nil)
    C_AuctionHouse.PlaceBid(11, 4000); wait(ctx); T.eq(C_AuctionHouse.GetAuctionInfoByID(11), nil)
end)
forever("an answer to a closed window fills no new one", { delay = 1 }, function(ctx, heard)
    rich(ctx, { rows = { pelt9() } }); C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {} }); ctx.advance(0.6)
    C_AuctionHouse.CloseAuctionHouse(); ctx.state({ auctions = { open = true } }); heard(); ctx.settle(); T.eq(#C_AuctionHouse.GetBrowseResults(), 0); T.eq(heard("all"), "")
end)
forever("a full scan is not one of the 100 requests, and a refused one can be asked again", true, function(ctx)
    rich(ctx, { rows = { pelt9() } })
    for _ = 1, 100 do C_AuctionHouse.QueryBids({}, {}); wait(ctx) end
    ctx.server.plan("auctionquery", { fail = "auctioneer-unreachable" }); C_AuctionHouse.ReplicateItems(); wait(ctx); T.eq(row(ctx).result, "auctioneer-unreachable")
    C_AuctionHouse.ReplicateItems(); wait(ctx); T.eq(row(ctx).result, "answered"); T.eq(C_AuctionHouse.GetNumReplicateItems(), 1)
    local n = #ctx.server.log(); C_AuctionHouse.ReplicateItems(); wait(ctx); T.eq(#ctx.server.log(), n)
end)
forever("other players buy the own goods, part by part", { delay = 1 }, function(ctx, heard)
    rich(ctx, { owned = { goods(21, 10, 5) } }); heard()
    T.eq(ctx.server.act("Ann", "auctionbuy", { item = 8, count = 2 }), "bought"); wait(ctx)
    T.eq(heard(), "SHOW_FORMATTED_NOTIFICATION:" .. NOTE("AuctionSold")); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).quantity, 3); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).status, 0)
    ctx.server.act("Ann", "auctionbuy", { item = 8, count = 3 }); wait(ctx); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).status, 1)
    ctx.advance(3601); T.eq(GetInboxNumItems(), 2); T.eq(money(1) + money(2), 19 + 29)
    C_AuctionHouse.QueryOwnedAuctions({}); wait(ctx); T.eq(C_AuctionHouse.GetNumOwnedAuctions(), 0)
end)
forever("the cost of a cancel is what the server takes", true, function(ctx)
    rich(ctx, { owned = { pelt9({ auctionID = 31, bidAmount = 2000 }) } }); T.eq(C_AuctionHouse.GetCancelCost(31), 100)
    C_AuctionHouse.CancelAuction(31); wait(ctx); T.eq(GetMoney(), 9900)
end)

-- ===== with the stock window, when a run names a folder with Blizzard's code =====
local function result(ctx, kind)
    local out
    for _, r in ipairs(ctx.server.log()) do if r.kind == kind then out = r.result end end
    return out
end
era("the stock window stays open through a search, a purchase, a post and a sale", true, function(ctx)
    start(ctx, { rows = { pelts() } }); ctx.settle(); ctx.advance(1); search(ctx); T.eq((GetAuctionItemInfo("list", 1)), "Pelt")
    PlaceAuctionBid("list", 1, 400); ctx.settle(); T.eq(result(ctx, "auctionbid"), "bid"); T.eq(GetMoney(), 600); T.eq(GetInboxNumItems(), 1)
    toSlot(); PostAuction(100, 400, 1, 2, 1); ctx.settle(); T.eq(result(ctx, "auctionpost"), "posted"); T.eq(GetNumAuctionItems("owner"), 1)
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 42 }), "bought"); ctx.settle(); T.eq((select(16, GetAuctionItemInfo("owner", 1))), 1)
    CloseAuctionHouse(); ctx.settle(); ctx.advance(1); T.eq(GetMoney(), 590)
end, true)
forever("the stock window stays open through a search, a purchase, a post and a sale", true, function(ctx)
    armed(ctx, { rows = { pelt9(), goods(21, 10, 5) } }); ctx.settle(); ctx.advance(3)
    C_AuctionHouse.SendBrowseQuery({ searchString = "Pelt", sorts = {}, filters = {} }); ctx.advance(3); T.eq(#C_AuctionHouse.GetBrowseResults(), 1)
    C_AuctionHouse.PlaceBid(11, 4000); ctx.advance(3); T.eq(result(ctx, "auctionbid"), "bid"); T.eq(GetMoney(), 6000)
    C_AuctionHouse.StartCommoditiesPurchase(8, 2); ctx.advance(3); C_AuctionHouse.ConfirmCommoditiesPurchase(8, 2); ctx.advance(3); T.eq(result(ctx, "auctionbuy"), "bought"); T.eq(GetMoney(), 5980)
    C_AuctionHouse.PostItem(ItemLocation:CreateFromBagAndSlot(0, 1), 1, 1, 100, 400); ctx.advance(3); T.eq(result(ctx, "auctionpost"), "posted"); T.eq(C_AuctionHouse.GetNumOwnedAuctions(), 1)
    T.eq(ctx.server.act("Ann", "auctionbid", { item = 43 }), "bought"); ctx.advance(3); T.eq(C_AuctionHouse.GetOwnedAuctionInfo(1).status, 1); T.eq(C_AuctionHouse.IsThrottledMessageSystemReady(), true)
    C_AuctionHouse.CloseAuctionHouse(); ctx.settle(); ctx.advance(1); T.eq(result(ctx, "auctionquery"), "answered")
end, true)
test("a long wait runs a timer of each frame", function()
    local ok, n
    Runner.run({ toc = TOC.era, level = 9, steps = { { hook = "t" } } }, { uiSource = false, hooks = { t = function(ctx)
        local function tick() n = (n or 0) + 1; C_Timer.After(0, tick) end
        tick(); ok = pcall(ctx.advance, 3600)
        return true
    end } })
    T.eq(ok, true); T.eq(n > 100000, true)
end)

finish()
