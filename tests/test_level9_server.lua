-- The shared offline server (#1137, tests/fake_server.lua) and its first flow, a purchase from a vendor (tools/server-rules/vendor.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"

local BLIZZARD = H.uiSourceDir("era") or H.uiSourceDir("forever")
local EVENTS = { "CHAT_MSG_LOOT", "PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "MERCHANT_UPDATE", "UI_ERROR_MESSAGE" }
local function shop(extra)
    local c = { money = 100, merchant = { name = "Test vendor", items = { { id = 42, name = "Test arrow", price = 10, numAvailable = 1 },
        { id = 43, name = "Test bread", price = 60 } } }, bags = { [0] = { size = 2, slots = {} } } }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
-- One test on both clients. fn gets ctx and the list of events heard since the last call of heard().
local function both(name, server, fn, how)
    for _, client in ipairs({ "era", "forever" }) do
        test("shared server: " .. client .. " " .. name, function()
            local ok, err
            local spec = { toc = client == "era" and ERA or FOREVER, level = 9, server = server, steps = { { hook = "t" } } }
            for k, v in pairs(how or {}) do spec[k] = v end
            local r = Runner.run(spec, { hooks = { t = function(ctx)
                local got = {}
                local function listen()
                    local f = CreateFrame("Frame")
                    for _, e in ipairs(EVENTS) do f:RegisterEvent(e) end
                    f:SetScript("OnEvent", function(_, e, a, b) got[#got + 1] = e == "UI_ERROR_MESSAGE" and e .. ":" .. tostring(b) or e end)
                end
                local function heard() local list = table.concat(got, " "); got = {}; return list end
                ok, err = pcall(fn, ctx, heard, listen)
                return true
            end } })
            if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
            if not ok then error(err, 0) end
        end)
    end
end
local function stock() return GetMerchantItemInfo and select(5, GetMerchantItemInfo(1)) or C_MerchantFrame.GetItemInfo(1).numAvailable end
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end

both("a purchase changes the client only when the reply arrives", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    BuyMerchantItem(1)
    T.eq(row(ctx).state, "sent")
    ctx.advance(0.6)
    T.eq(row(ctx).state, "handled"); T.eq(row(ctx).result, "bought")
    T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 0); T.eq(heard(), "")
    ctx.advance(0.6)
    T.eq(row(ctx).state, "heard")
    local era = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
    if era then T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 0); ctx.advance(0.4) end -- the message comes 0.4 s before the item
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1)
    T.eq(heard(), era and "CHAT_MSG_LOOT PLAYER_MONEY BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED MERCHANT_UPDATE"
        or "CHAT_MSG_LOOT BAG_UPDATE BAG_UPDATE PLAYER_MONEY MERCHANT_UPDATE BAG_UPDATE_DELAYED")
end)

both("two buyers want the last item", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    BuyMerchantItem(1)
    T.eq(ctx.server.act("Other", "buy", { item = 42 }), "bought") -- the other request reaches the server first
    ctx.settle()
    T.eq(row(ctx, 1).result, "sold-out"); T.eq(row(ctx, 2).by, "Other")
    T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 0)
    T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_VENDOR_SOLD_OUT .. " MERCHANT_UPDATE")
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 42, price = 10, numAvailable = 1 } } } }))
    BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).result, "sold-out") -- the vendor's stock belongs to the server, not to the window
end)

both("the other buyer comes too late and hears of no change", { delay = 1 }, function(ctx)
    ctx.character(shop())
    BuyMerchantItem(1); ctx.advance(0.6)
    T.eq(ctx.server.act("Other", "buy", { item = 42 }), "sold-out")
    ctx.settle()
    T.eq(GetMoney(), 90)
end)

both("money that is on its way out is not spent twice", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    BuyMerchantItem(2); BuyMerchantItem(2)
    ctx.settle()
    T.eq(row(ctx, 1).result, "bought"); T.eq(row(ctx, 2).result, "not-enough-money")
    T.eq(GetMoney(), 40); T.eq(C_Item.GetItemCount(43), 1)
    local said = "UI_ERROR_MESSAGE:" .. ERR_NOT_ENOUGH_MONEY
    local text = heard()
    local first, last = text:find(said, 1, true)
    T.eq(first ~= nil, true, said)
    T.eq((text:sub(1, first - 1) .. text:sub(last + 1)):find("UI_ERROR_MESSAGE", 1, true), nil, "one error only")
end)

both("full bags refuse the item and keep the money", true, function(ctx, heard, listen)
    ctx.character(shop({ bags = { [0] = { size = 1, slots = { { id = 7, count = 1 } } } } })); listen()
    BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).result, "cannot-store"); T.eq(GetMoney(), 100)
    T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_INV_FULL)
end)

both("the last free slot goes to one of two purchases", { delay = 1 }, function(ctx)
    ctx.character(shop({ money = 500, bags = { [0] = { size = 1, slots = {} } } }))
    BuyMerchantItem(1); BuyMerchantItem(2); ctx.settle()
    T.eq(row(ctx, 1).result, "bought"); T.eq(row(ctx, 2).result, "cannot-store")
    T.eq(GetMoney(), 490)
end)

both("a lost reply loses no money and no item", true, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    ctx.server.plan("buy", { drop = true })
    BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).state, "lost"); T.eq(row(ctx).result, "bought")
    T.eq(GetMoney(), 100); T.eq(heard(), "")
    ctx.reload()
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1)
    ctx.reload()
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1) -- once only
    T.eq(#ctx.server.log(), 1)
end)

both("a reload during a request keeps the purchase", { delay = 1 }, function(ctx)
    ctx.character(shop())
    BuyMerchantItem(1); ctx.reload()
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1); T.eq(row(ctx).result, "bought")
end)

both("closing the window does not cancel a request on its way", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    BuyMerchantItem(1); CloseMerchant(); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1)
    T.eq(heard(), WOW_PROJECT_ID == WOW_PROJECT_CLASSIC and "CHAT_MSG_LOOT PLAYER_MONEY BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED"
        or "CHAT_MSG_LOOT BAG_UPDATE BAG_UPDATE PLAYER_MONEY BAG_UPDATE_DELAYED") -- no window, so no list update
end)

both("money and items add up in any order of replies", { delay = { 0.1, 3 }, seed = 11 }, function(ctx)
    ctx.character(shop({ money = 200, bags = { [0] = { size = 3, slots = {} } } }))
    for i = 1, 8 do
        if i % 3 == 0 then ctx.server.plan("buy", { drop = true }) end
        BuyMerchantItem(i % 2 + 1); ctx.advance(0.3)
    end
    ctx.settle(); ctx.reload()
    local spent, arrows, bread = 0, 0, 0
    for _, r in ipairs(ctx.server.log()) do
        if r.result == "bought" then
            if r.args.item == 42 then spent, arrows = spent + 10, arrows + 1 else spent, bread = spent + 60, bread + 1 end
        end
    end
    T.eq(GetMoney(), 200 - spent); T.eq(C_Item.GetItemCount(42), arrows); T.eq(C_Item.GetItemCount(43), bread)
    T.eq(arrows, 1); T.eq(bread, 2)
end)

both("a late reply is overtaken by a later one", { delay = 0.2 }, function(ctx)
    ctx.character(shop())
    ctx.server.plan("buy", { delay = 4 })
    BuyMerchantItem(1); BuyMerchantItem(2)
    ctx.advance(1)
    T.eq(C_Item.GetItemCount(43), 1); T.eq(C_Item.GetItemCount(42), 0)
    ctx.advance(4)
    T.eq(C_Item.GetItemCount(42), 1); T.eq(GetMoney(), 30)
end)

both("each named failure can be forced and changes nothing", true, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    for name, text in pairs({ ["vendor-unreachable"] = ERR_VENDOR_TOO_FAR, ["not-sold-here"] = ERR_ITEM_NOT_FOUND, ["sold-out"] = ERR_VENDOR_SOLD_OUT,
        ["reputation-too-low"] = ERR_VENDOR_HATES_YOU, ["bad-quantity"] = ERR_CANT_BUY_QUANTITY or "ERR_CANT_BUY_QUANTITY", ["not-enough-tokens"] = ERR_VENDOR_MISSING_TURNINS, ["cannot-store"] = ERR_INV_FULL }) do
        ctx.server.plan("buy", { fail = name })
        BuyMerchantItem(1); ctx.settle()
        T.eq(row(ctx).result, name); T.eq(heard(), "UI_ERROR_MESSAGE:" .. text)
    end
    ctx.server.plan("buy", { fail = "player-dead" })
    BuyMerchantItem(1); ctx.settle()
    T.eq(heard(), ""); T.eq(GetMoney(), 100)
    T.raises(function() ctx.server.plan("buy", { fail = "bad-weather" }) end, "cannot fail with bad-weather")
    T.raises(function() ctx.server.plan("dance", {}) end, "no flow dance")
end)

both("limited stock fills up again with time", true, function(ctx)
    local function open() ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 42, price = 10, numAvailable = 2, restock = 60 } } } })) end
    open()
    BuyMerchantItem(1, 2); ctx.settle()
    open()
    T.eq(stock(), 0)
    ctx.advance(61); open()
    T.eq(stock(), 1)
end)

both("tokens that pay for one purchase cannot pay for the next", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = { items = { { id = 44, price = 0, costs = { { id = 7, count = 2 } } } } },
        bags = { [0] = { size = 1, slots = { { id = 7, count = 2 } } } } }))
    BuyMerchantItem(1); BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx, 1).result, "bought"); T.eq(row(ctx, 2).result, "not-enough-tokens")
    T.eq(C_Item.GetItemCount(7), 0); T.eq(C_Item.GetItemCount(44), 1)
end)

both("requests over the limit are ignored", { limits = { buy = { count = 1, seconds = 5 } } }, function(ctx)
    ctx.character(shop({ money = 500 }))
    BuyMerchantItem(2); BuyMerchantItem(2); ctx.settle()
    T.eq(row(ctx).result, "over-limit"); T.eq(GetMoney(), 440)
    ctx.advance(6); BuyMerchantItem(2); ctx.settle()
    T.eq(GetMoney(), 380)
end)

-- The findings of the two reviews of #1161.
both("a purchase dragged to a slot keeps its item when another reply comes first", true, function(ctx)
    ctx.character(shop())
    ctx.server.plan("buy", { delay = 1 }); ctx.server.plan("buy", { delay = 1.2 })
    PickupMerchantItem(1); C_Container.PickupContainerItem(0, 1)
    BuyMerchantItem(2); ctx.settle()
    T.eq(GetMoney(), 30); T.eq(C_Container.GetContainerItemID(0, 1), 42); T.eq(C_Container.GetContainerItemID(0, 2), 43)
end)

both("a lost drag to slot 2 leaves slot 1 free", true, function(ctx)
    ctx.character(shop())
    ctx.server.plan("buy", { drop = true })
    PickupMerchantItem(1); C_Container.PickupContainerItem(0, 2); ctx.settle(); ClearCursor()
    PickupMerchantItem(2); C_Container.PickupContainerItem(0, 1); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(C_Container.GetContainerItemID(0, 1), 43); T.eq(C_Container.GetContainerItemID(0, 2), 42)
end)

both("money the server took cannot pay for a repair", { delay = 1 }, function(ctx)
    local c = shop({ equipment = { [16] = { id = 9, durability = 1, maxDurability = 10 } } })
    c.merchant.canRepair, c.merchant.repairAllCost = true, 50
    ctx.character(c)
    BuyMerchantItem(2); ctx.advance(0.6)
    RepairAllItems(); ctx.settle()
    T.eq(row(ctx).kind, "repair"); T.eq(row(ctx).result, "not-enough-money")
    T.eq(GetMoney(), 40); T.eq(C_Item.GetItemCount(43), 1)
end)

both("another trade shows what the server did before", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 2, slots = { { id = 7, count = 1 } } } } }))
    BuyMerchantItem(1); ctx.advance(0.6)
    C_Container.PickupContainerItem(0, 1); DeleteCursorItem()
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1); T.eq(C_Item.GetItemCount(7), 0)
    ctx.settle(); T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1)
end)

both("an item without room waits until there is some", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 1, slots = {} }, [1] = { size = 1, bagType = 4, slots = { { id = 7, count = 1 } } } } }))
    BuyMerchantItem(1); ctx.advance(0.6)
    C_Container.PickupContainerItem(1, 1); C_Container.PickupContainerItem(0, 1)
    T.eq(C_Container.GetContainerItemID(0, 1), 7)
    ctx.settle(); T.eq(C_Item.GetItemCount(42), 0); T.eq(GetMoney(), 90)
    ctx.reload(); T.eq(C_Item.GetItemCount(42), 0); T.eq(GetMoney(), 90)
    C_Container.PickupContainerItem(0, 1); C_Container.PickupContainerItem(1, 1)
    ctx.settle(); T.eq(C_Item.GetItemCount(42), 1); T.eq(GetMoney(), 90)
end)

both("a stack that pays in part takes the new item once", true, function(ctx)
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 42, quantity = 3, costs = { { id = 42, count = 2 } }, maxStack = 20 } } },
        bags = { [0] = { size = 2, slots = { { id = 42, count = 5, maxStack = 20 } } } } }))
    BuyMerchantItem(1); ctx.settle()
    T.eq(C_Item.GetItemCount(42), 6)
end)

both("tokens still on their way can pay", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 7, price = 10 }, { id = 44, costs = { { id = 7, count = 1 } } } } } }))
    BuyMerchantItem(1); BuyMerchantItem(2); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(C_Item.GetItemCount(7), 0); T.eq(C_Item.GetItemCount(44), 1)
end)

both("spent currency stays spent after a reload", true, function(ctx)
    local vendor = { name = "Test vendor", items = { { id = 44, costs = { { currencyID = 55, count = 2 } } } } }
    ctx.character(shop({ currencies = { list = { { id = 55, name = "Marks", count = 2 } } }, merchant = vendor }))
    BuyMerchantItem(1); ctx.settle(); ctx.reload()
    T.eq(GetMerchantNumItems(), 0) -- a reload closes the vendor
    ctx.character({ merchant = vendor })
    BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).result, "not-enough-tokens"); T.eq(C_Item.GetItemCount(44), 1)
end)

both("another character does not lose the purchase of the first", { delay = 1 }, function(ctx)
    ctx.character(shop())
    BuyMerchantItem(1); ctx.advance(0.6)
    ctx.reload({ character = { name = "Second", realm = "Here" } })
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 100); T.eq(ctx.server.act("Other", "buy", { item = 42 }), "sold-out")
    ctx.reload({ character = { name = "Tester", realm = "Realm" } })
    T.eq(GetMoney(), 90); T.eq(C_Item.GetItemCount(42), 1)
end, { character = { name = "Tester", realm = "Realm" } })

both("an older reply does not show older stock", true, function(ctx)
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 42, price = 10, numAvailable = 3 } } } }))
    ctx.server.plan("buy", { delay = 2 })
    BuyMerchantItem(1); ctx.advance(1.1); BuyMerchantItem(1); ctx.advance(0.7) -- on Era the stock comes 0.4 s after the message
    T.eq(stock(), 1)
    ctx.advance(1); T.eq(stock(), 1)
end)

both("the server checks stock before reputation", true, function(ctx)
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 42, price = 10, numAvailable = 0, isPurchasable = false } } } }))
    BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).result, "sold-out")
end)

both("another player's request is checked and works with a closed window", true, function(ctx)
    T.raises(function() ctx.server.act("Other", "buy", { item = 42 }) end, "open the vendor first")
    ctx.character(shop())
    for _, count in ipairs({ -2, 0.5, "x" }) do
        T.raises(function() ctx.server.act("Other", "buy", { item = 42, count = count }) end, "whole number from 1")
    end
    T.raises(function() ctx.server.act("Other", "buy", {}) end, "needs item")
    CloseMerchant()
    local asked = { item = 42 }
    T.eq(ctx.server.act("Other", "buy", asked), "bought"); asked.item = 1
    T.eq(row(ctx).args.item, 42); T.eq(ctx.server.act("Other", "buy", { item = 42 }), "sold-out")
end)

both("a new character state is newer than an old purchase", true, function(ctx)
    ctx.character(shop())
    ctx.server.plan("buy", { drop = true }); BuyMerchantItem(2); ctx.settle()
    local c = shop(); c.reset = true; ctx.character(c)
    BuyMerchantItem(2); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 40)
    ctx.reload(); T.eq(GetMoney(), 40); T.eq(C_Item.GetItemCount(43), 1)
end)

both("a wait of exactly the delay hears the reply, and settle leaves no timer", { delay = 0.2 }, function(ctx)
    ctx.character(shop())
    BuyMerchantItem(1); ctx.advance(0.2); T.eq(row(ctx).state, "heard")
    ctx.server.plan("buy", { delay = 0 }); BuyMerchantItem(2); ctx.advance(0); T.eq(row(ctx).state, "heard")
    ctx.character({ money = 500 }); BuyMerchantItem(2); ctx.settle()
    local ran = ctx.advance(2)
    if not BLIZZARD then T.eq(ran, 0) end -- Blizzard's own code has timers too
end)

both("settle and the clock give the same order", true, function(ctx, heard, listen)
    ctx.character(shop({ money = 200 }))
    ctx.server.plan("buy", { delay = 4 }); BuyMerchantItem(1); ctx.advance(2.1)
    ctx.server.plan("buy", { delay = 3 }); BuyMerchantItem(2); ctx.settle()
    local log = ctx.server.log()
    T.eq(log[1].result .. log[2].result, "boughtbought"); T.eq(GetMoney(), 130)
end)

both("a stack limit of the vendor holds", true, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 1, slots = {} } }, merchant = { name = "Test vendor", items = { { id = 60, price = 1, maxStack = 1 } } } }))
    BuyMerchantItem(1, 2); ctx.settle()
    T.eq(row(ctx).result, "cannot-store")
end)

test("shared server: the same seed gives the same delays", function()
    local function delays(seed)
        local list
        Runner.run({ toc = ERA, level = 9, server = { delay = { 0.1, 2 }, seed = seed }, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
            ctx.character(shop({ money = 500 }))
            for _ = 1, 3 do BuyMerchantItem(2); ctx.advance(3) end
            list = {}
            for i, r in ipairs(ctx.server.log()) do list[i] = ("%.4f"):format(r.heard - r.sent) end
            return true
        end } })
        return table.concat(list, " ")
    end
    T.eq(delays(7), delays(7))
    if delays(7) == delays(8) then error("another seed gave the same delays", 0) end
end)

test("shared server: a wrong option stops the test with its reason", function()
    for text, server in pairs({ ["unknown key dealy"] = { dealy = 1 }, ["server.delay is seconds"] = { delay = -1 }, ["server.seed"] = { seed = 0 },
        ["names no flow: dance"] = { limits = { dance = { count = 1, seconds = 1 } } } }) do
        local r = Runner.run({ toc = ERA, level = 9, server = server, steps = { { hook = "t" } } }, { hooks = { t = function() return true end } })
        local said = tostring(r.error)
        for _, s in ipairs(r.steps or {}) do said = said .. " " .. tostring(s.detail) end
        if not said:find(text, 1, true) then error(("no %q in %s"):format(text, said), 0) end
    end
end)

W.finish()
