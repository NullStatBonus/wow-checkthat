-- Trade on the shared offline server (#1141, tests/fake_trade.lua, tools/server-rules/trade.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "TRADE_REQUEST", "TRADE_REQUEST_CANCEL", "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
    "PLAYER_TRADE_MONEY", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE", "PLAYER_MONEY", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE" }
-- fn gets ctx, heard(), the events since its last call, and the client. seen is what a handler reads at the moment of an event.
local function on(clients, name, server, fn, stock)
    if stock and (os.getenv("CT_UI_SOURCE_ERA") or "") == "" then return end -- the window is Blizzard's code
    for client in clients:gmatch("%a+") do
        test("trade server: " .. client .. " " .. name, function()
            local ok, err
            local opts = {}
            if not stock then opts.uiSource = false end -- the stock window closes the trade when it cannot open, and clears its own marks
            opts.hooks = { t = function(ctx)
                local got = {}
                local f = CreateFrame("Frame")
                for _, e in ipairs(EVENTS) do f:RegisterEvent(e) end
                f:SetScript("OnEvent", function(_, e, a, b)
                    local short = e:gsub("^TRADE_", "")
                    if e:find("^UI_") then short = tostring(b) elseif a ~= nil then short = short .. ":" .. tostring(a) .. (b ~= nil and "," .. tostring(b) or "") end
                    got[#got + 1] = short
                end)
                local function heard() local text = table.concat(got, " | "); got = {}; return text end
                ok, err = pcall(fn, ctx, heard, client)
                return true
            end }
            local r = Runner.run({ toc = TOC[client], level = stock and 10 or 9, server = server, steps = { { hook = "t" } } }, opts)
            if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
            if not ok then error(err, 0) end
            if stock then T.eq(r.ok, true) end
        end)
    end
end
local BOTH = "era forever"
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end
local function ann(more) local u = { name = "Ann", player = true, distance = 2 }; for k, v in pairs(more or {}) do u[k] = v end; return u end
local function start(ctx, more)
    local c = { money = 1000, target = ann(), bags = { [0] = { size = 3, slots = { { id = 42, name = "Pelt", count = 5, maxStack = 20 }, { id = 43, name = "Ring", count = 1, bound = true } } } } }
    for k, v in pairs(more or {}) do c[k] = v end
    ctx.character(c)
end
local function act(ctx, kind, args) return ctx.server.act("Ann", kind, args) end
local function open(ctx, more)
    if UnitName("npc") then CloseTrade(); ctx.settle(); ctx.advance(1) end
    start(ctx, more); InitiateTrade("target"); ctx.settle(); act(ctx, "tradeanswer"); ctx.settle(); T.eq(UnitName("npc"), "Ann") end
local function put(slot, bagSlot) C_Container.PickupContainerItem(0, bagSlot); ClickTradeButton(slot) end

on(BOTH, "a request, a yes, offers of both sides and the swap", { delay = 1 }, function(ctx, heard, client)
    start(ctx); heard()
    InitiateTrade("target"); ctx.settle(); T.eq(heard(), ERR_INITIATE_TRADE_S:format("Ann")); T.eq(UnitName("npc"), nil)
    T.eq(act(ctx, "tradeanswer"), "answered"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), "SHOW"); T.eq(UnitName("npc"), "Ann")
    put(1, 1); T.eq(GetTradePlayerItemInfo(1), nil); ctx.settle(); T.eq(GetTradePlayerItemInfo(1), "Pelt"); T.eq(heard(), "PLAYER_ITEM_CHANGED:1")
    C_TradeInfo.SetTradeMoney(300); ctx.settle(); T.eq(GetPlayerTradeMoney(), 300); T.eq(heard(), "PLAYER_TRADE_MONEY")
    act(ctx, "tradeoffer", { slot = 2, item = { id = 50, name = "Ore", count = 3 }, money = 70 }); T.eq(GetTargetTradeMoney(), 0); ctx.settle()
    T.eq(GetTargetTradeMoney(), 70); T.eq(GetTradeTargetItemInfo(2), "Ore"); T.eq(heard(), "MONEY_CHANGED | TARGET_ITEM_CHANGED:2")
    T.eq(act(ctx, "tradeaccept"), "accepted"); ctx.settle(); T.eq(heard(), "ACCEPT_UPDATE:0,1")
    AcceptTrade(); T.eq(heard(), "ACCEPT_UPDATE:1,1"); T.eq(GetMoney(), 1000)
    ctx.advance(3); T.eq(GetMoney(), 770); T.eq(C_Item.GetItemCount(42), 0); T.eq(C_Item.GetItemCount(50), 3); T.eq(UnitName("npc"), nil)
    T.eq(row(ctx).result, "accepted")
    T.eq(heard(), client == "forever" and "CLOSED | CLOSED | " .. ERR_TRADE_COMPLETE .. " | PLAYER_MONEY" or "PLAYER_MONEY | CLOSED | " .. ERR_TRADE_COMPLETE)
end)
on("forever", "each side hears the end of a trade in its own recorded order", { delay = 1 }, function(ctx)
    local at, seen = nil, {}
    local f = CreateFrame("Frame"); f:RegisterEvent("TRADE_CLOSED"); f:RegisterEvent("PLAYER_MONEY")
    f:SetScript("OnEvent", function(_, e) at = at or GetTime(); seen[#seen + 1] = ("%s %.0f %d %s"):format(e, (GetTime() - at) * 1000 / 32, GetMoney(), tostring(UnitName("npc"))) end)
    local function finishTrade(last, plan)
        open(ctx); C_TradeInfo.SetTradeMoney(300); ctx.settle(); at, seen = nil, {}
        if last then act(ctx, "tradeaccept"); ctx.settle(); if plan then ctx.server.plan("tradeaccept", { order = plan }) end; AcceptTrade()
        else AcceptTrade(); ctx.settle(); T.eq(#seen, 0); act(ctx, "tradeaccept") end
        ctx.advance(3)
        T.eq(#seen, 3); T.eq(seen[1], "TRADE_CLOSED 0 1000 nil"); T.eq(seen[2], "TRADE_CLOSED 0 1000 nil"); T.eq(seen[3]:match("^PLAYER_MONEY %d+ (%d+ nil)$"), "700 nil")
        return row(ctx).order
    end
    T.eq(finishTrade(true), "accepted-last"); T.eq(finishTrade(false), "accepted-first"); T.eq(finishTrade(true, "accepted-first"), "accepted-first")
end)
on("forever", "a cancelled trade tells of the money and the request at once, or later", true, function(ctx, heard)
    open(ctx); heard(); CloseTrade(); ctx.advance(1); T.eq(heard(), "PLAYER_MONEY | REQUEST_CANCEL | CLOSED | CLOSED | " .. ERR_TRADE_CANCELLED); T.eq(GetMoney(), 1000)
    open(ctx); heard(); act(ctx, "tradeclose"); ctx.advance(0.09)
    T.eq(heard(), "CLOSED | CLOSED | " .. ERR_TRADE_CANCELLED); ctx.advance(1); T.eq(heard(), "PLAYER_MONEY | REQUEST_CANCEL")
end)
on("era", "a cancelled trade closes once", true, function(ctx, heard)
    open(ctx); heard(); act(ctx, "tradeclose"); ctx.settle(); T.eq(heard(), "CLOSED | " .. ERR_TRADE_CANCELLED); T.eq(UnitName("npc"), nil)
end)

on(BOTH, "the refusals of a request, each with its text", true, function(ctx, heard, client)
    local function ask(more, result, text, unit)
        start(ctx, more); heard(); InitiateTrade(unit or "target"); ctx.settle(); T.eq(row(ctx).result, result); T.eq(heard(), text or "")
    end
    ask({ player = { dead = true } }, "you-dead", ERR_PLAYER_DEAD); ctx.character({ player = { dead = false } })
    ask({ target = ann({ connected = false }) }, "no-target", ERR_GENERIC_NO_TARGET)
    ask({ target = ann({ dead = true }) }, "target-dead", ERR_TRADE_TARGET_DEAD)
    ask({ target = ann({ cooperative = false }) }, "wrong-faction", ERR_PLAYER_WRONG_FACTION)
    ask({ target = ann({ distance = 30 }) }, "too-far", ERR_TRADE_TOO_FAR)
    for result, text in pairs({ ["target-busy"] = ERR_PLAYER_BUSY_S:format("Ann"), ["you-stunned"] = ERR_GENERIC_STUNNED, ["target-stunned"] = ERR_TARGET_STUNNED,
        ["target-logging-out"] = ERR_TARGET_LOGGING_OUT, ["you-logging-out"] = "" }) do
        ctx.server.plan("tradeask", { fail = result }); ask({}, result, text)
    end
    ask({}, "asked", ERR_INITIATE_TRADE_S:format("Ann")); InitiateTrade("target"); ctx.settle()
    T.eq(row(ctx).result, client == "forever" and "asked" or "ignored-silently")
end)
on("forever", "a new request ends the old trade", true, function(ctx, heard)
    open(ctx); heard(); InitiateTrade("target"); ctx.settle(); T.eq(heard(), "CLOSED | " .. ERR_INITIATE_TRADE_S:format("Ann")); T.eq(UnitName("npc"), nil)
end)
on(BOTH, "the partner says no, is busy, or ignores the player", true, function(ctx, heard)
    for answer, text in pairs({ no = ERR_TRADE_CANCELLED, busy = ERR_PLAYER_BUSY_S:format("Ann"), ignore = ERR_IGNORING_YOU_S:format("Ann") }) do
        start(ctx); InitiateTrade("target"); ctx.settle(); heard()
        act(ctx, "tradeanswer", { answer = answer }); ctx.settle(); T.eq(heard(), text); T.eq(UnitName("npc"), nil)
    end
end)
on(BOTH, "a request of another player, with a yes and with a no", { delay = 1 }, function(ctx, heard)
    start(ctx); heard(); T.eq(act(ctx, "tradeask"), "asked"); T.eq(ctx.server.act("Ben", "tradeask"), "target-busy")
    ctx.settle(); T.eq(heard(), "REQUEST:Ann"); BeginTrade(); T.eq(UnitName("npc"), nil); ctx.settle(); T.eq(heard(), "SHOW"); T.eq(UnitName("npc"), "Ann")
    act(ctx, "tradeclose"); ctx.settle(); ctx.advance(1); heard(); act(ctx, "tradeask"); ctx.settle(); CancelTrade(); ctx.settle(); T.eq(heard(), "REQUEST:Ann | REQUEST_CANCEL")
    act(ctx, "tradeask"); act(ctx, "tradeclose"); ctx.settle(); BeginTrade(); ctx.settle(); T.eq(#ctx.server.log(), 8); T.eq(UnitName("npc"), nil)
    start(ctx, { player = { dead = true } }); T.eq(act(ctx, "tradeask"), "target-dead")
end)
on(BOTH, "a yes to a request that is gone closes the question", { delay = 1 }, function(ctx, heard)
    start(ctx); act(ctx, "tradeask"); ctx.settle(); heard(); act(ctx, "tradeclose"); BeginTrade(); ctx.settle()
    T.eq(row(ctx).result, "no-trade"); T.eq(heard(), "REQUEST_CANCEL | " .. ERR_TRADE_CANCELLED)
end)

on(BOTH, "a change of an offer takes both accepts back, and an accept of an older offer does not count", { delay = 1 }, function(ctx, heard)
    open(ctx); act(ctx, "tradeoffer", { money = 500 }); ctx.settle(); heard()
    AcceptTrade(); ctx.settle(); T.eq(heard(), "ACCEPT_UPDATE:1,0"); act(ctx, "tradeoffer", { money = 5 }); ctx.settle(); T.eq(heard(), "MONEY_CHANGED | ACCEPT_UPDATE:0,0")
    T.eq(row(ctx).order, nil)
    act(ctx, "tradeaccept"); ctx.advance(0.4); T.eq(heard(), ""); ctx.advance(0.2); T.eq(heard(), "ACCEPT_UPDATE:0,1"); T.eq(row(ctx).order, nil); act(ctx, "tradeoffer", { money = 1 }); act(ctx, "tradeaccept"); AcceptTrade(); ctx.settle()
    T.eq(row(ctx).result, "offer-changed"); T.eq(GetMoney(), 1000); T.eq(UnitName("npc"), "Ann"); T.eq(heard():match("[^|]+$"), " ACCEPT_UPDATE:0,1")
    AcceptTrade(); ctx.advance(3); T.eq(row(ctx).result, "accepted"); T.eq(GetMoney(), 1001)
end)
on(BOTH, "an accept is taken back", { delay = 1 }, function(ctx, heard)
    open(ctx); heard(); AcceptTrade(); CancelTradeAccept(); T.eq(heard(), "ACCEPT_UPDATE:1,0 | ACCEPT_UPDATE:0,0"); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle()
    T.eq(UnitName("npc"), "Ann"); act(ctx, "tradeaccept", { accept = false }); ctx.settle(); T.eq(heard(), "ACCEPT_UPDATE:0,1 | ACCEPT_UPDATE:0,0")
end)
on(BOTH, "an item that is gone, bound or offered twice", { delay = 1 }, function(ctx, heard)
    open(ctx); heard(); put(1, 2); ctx.settle(); T.eq(row(ctx).result, "trade-cancelled"); T.eq(heard(), ERR_TRADE_CANCELLED); put(7, 2); ctx.settle(); T.eq(GetTradePlayerItemInfo(7), "Ring")
    put(1, 1); put(2, 1); ctx.settle(); T.eq(row(ctx).result, "trade-cancelled"); T.eq(GetTradePlayerItemInfo(2), nil); heard()
    act(ctx, "tradeaccept"); ctx.settle(); ctx.character({ bags = { [0] = { size = 3, slots = {} } } }); AcceptTrade(); ctx.advance(3)
    T.eq(row(ctx).result, "trade-cancelled"); T.eq(UnitName("npc"), "Ann"); T.eq(heard():find(ERR_TRADE_CANCELLED, 1, true) ~= nil, true)
end)
on(BOTH, "the seventh slot stays with its owner, and a part of a stack goes", { delay = 1 }, function(ctx)
    open(ctx); put(7, 2); C_Container.SplitContainerItem(0, 1, 2); ClickTradeButton(1); act(ctx, "tradeoffer", { slot = 7, item = { id = 60, name = "Box" } }); ctx.settle()
    act(ctx, "tradeaccept"); ctx.settle(); AcceptTrade(); ctx.advance(3); T.eq(row(ctx).result, "accepted")
    T.eq(C_Item.GetItemCount(43), 1); T.eq(C_Item.GetItemCount(42), 3); T.eq(C_Item.GetItemCount(60), 0)
end)
on(BOTH, "money that is spent, and money over the limit", { delay = 1 }, function(ctx, heard, client)
    open(ctx); C_TradeInfo.SetTradeMoney(900); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle(); ctx.character({ money = 100 }); heard()
    AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "not-enough-money"); T.eq(GetMoney(), 100); T.eq(heard(), "ACCEPT_UPDATE:1,1 | " .. ERR_NOT_ENOUGH_MONEY .. " | ACCEPT_UPDATE:0,1")
    open(ctx); C_TradeInfo.SetTradeMoney(900); ctx.settle(); ctx.character({ money = 100 }); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "not-enough-money")
    ctx.character({ money = 1000 }); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "accepted"); ctx.character({ money = 100 }); heard()
    T.eq(act(ctx, "tradeaccept"), "not-enough-money"); ctx.settle(); T.eq(GetMoney(), 100); T.eq(heard(), ERR_NOT_ENOUGH_MONEY .. " | ACCEPT_UPDATE:0,0")
    open(ctx); act(ctx, "tradeoffer", { money = 99999999999 }); act(ctx, "tradeaccept"); ctx.settle(); heard(); AcceptTrade(); ctx.settle()
    T.eq(row(ctx).result, client == "forever" and "too-much-gold" or "trade-cancelled"); T.eq(GetMoney(), 1000)
end)
on(BOTH, "no room: nothing changes hands, whoever presses last", { delay = 1 }, function(ctx, heard)
    local full = { bags = { [0] = { size = 1, slots = { { id = 42, name = "Pelt", count = 5, maxStack = 20 } } } } }
    for _, last in ipairs({ true, false }) do
        open(ctx, full); act(ctx, "tradeoffer", { slot = 1, item = { id = 50, name = "Ore" }, money = 10 }); ctx.settle()
        if last then act(ctx, "tradeaccept"); ctx.settle(); heard(); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "no-room")
        else AcceptTrade(); ctx.settle(); heard(); T.eq(act(ctx, "tradeaccept"), "partner-no-room"); ctx.settle() end
        T.eq(heard():find(ERR_TRADE_BAG_FULL .. " | ACCEPT_UPDATE:0,0", 1, true) ~= nil, true); T.eq(GetMoney(), 1000); T.eq(C_Item.GetItemCount(50), 0); T.eq(UnitName("npc"), "Ann")
    end
    put(1, 1); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle(); AcceptTrade(); ctx.advance(3); T.eq(C_Item.GetItemCount(50), 1); T.eq(C_Item.GetItemCount(42), 0) -- the offered item makes room
end)
on(BOTH, "too far to accept, and the refusals that only a test can ask for", true, function(ctx, heard, client)
    open(ctx); ctx.character({ target = ann({ distance = 30 }) }); heard(); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "too-far")
    T.eq(heard(), "ACCEPT_UPDATE:1,0 | " .. ERR_TRADE_TOO_FAR .. " | ACCEPT_UPDATE:0,0"); T.eq(act(ctx, "tradeaccept"), "too-far"); ctx.settle(); T.eq(UnitName("npc"), "Ann"); T.eq(heard(), "")
    ctx.character({ target = ann() }); T.eq(act(ctx, "tradeaccept"), "accepted"); AcceptTrade(); ctx.advance(3); T.eq(UnitName("npc"), nil)
    -- a second press from too far away takes back the first
    open(ctx); AcceptTrade(); ctx.settle(); ctx.character({ target = ann({ distance = 30 }) }); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "too-far")
    act(ctx, "tradeaccept"); ctx.advance(3); T.eq(UnitName("npc"), "Ann")
    for result, text in pairs({ ["partner-no-room"] = ERR_TRADE_TARGET_BAG_FULL, ["too-many-unique"] = ERR_TRADE_MAX_COUNT_EXCEEDED, ["partner-too-many-unique"] = ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED }) do
        open(ctx); heard(); ctx.server.plan("tradeaccept", { fail = result }); AcceptTrade(); ctx.settle(); T.eq(heard(), "ACCEPT_UPDATE:1,0 | " .. text .. " | ACCEPT_UPDATE:0,0")
    end
end)
on(BOTH, "a lost answer, and a reload that ends the trade", { delay = 1 }, function(ctx, heard)
    open(ctx); C_TradeInfo.SetTradeMoney(300); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle(); ctx.server.plan("tradeaccept", { drop = true }); AcceptTrade(); ctx.settle()
    T.eq(row(ctx).state, "lost"); T.eq(GetMoney(), 1000); ctx.reload(); T.eq(GetMoney(), 700); T.eq(UnitName("npc"), nil)
    T.eq((pcall(ctx.server.act, "Ann", "tradeaccept")), false)
    open(ctx); ctx.reload(); T.eq(UnitName("npc"), nil); T.eq((pcall(ctx.server.act, "Ann", "tradeaccept")), false)
end)
on(BOTH, "a wrong request of a test says what is wrong", true, function(ctx)
    open(ctx)
    for text, args in pairs({ ["unknown key"] = { gold = 1 }, ["copper"] = { money = -1 }, ["slot from 1 to 7"] = { slot = 8, item = { id = 1 } }, ["an item is a table"] = { slot = 1, item = 42 }, ["needs money"] = {} }) do
        T.raises(function() act(ctx, "tradeoffer", args) end, text)
    end
    T.raises(function() ctx.server.act("Ben", "tradeaccept") end, "Ben has no open trade"); T.raises(function() act(ctx, "tradeanswer", { answer = "maybe" }) end, "yes, no, busy or ignore")
end)
on(BOTH, "the stock window goes through a whole trade", true, function(ctx)
    open(ctx); T.eq(TradeFrame:IsShown(), true)
    act(ctx, "tradeoffer", { slot = 1, item = { id = 50, name = "Ore", count = 3 }, money = 70 }); put(1, 1); ctx.settle(); ctx.advance(1)
    act(ctx, "tradeaccept"); ctx.settle(); ctx.advance(1); TradeFrameTradeButton:Click(); ctx.advance(3)
    T.eq(row(ctx).result, "accepted"); T.eq(GetMoney(), 1070); T.eq(C_Item.GetItemCount(50), 3); T.eq(TradeFrame:IsShown(), false)
end, true)

-- ===== crossing requests =====
on(BOTH, "a press after a change of the offer stays, although the answer to the change comes later", { delay = 1 }, function(ctx, heard)
    open(ctx); act(ctx, "tradeaccept"); ctx.settle(); heard()
    C_TradeInfo.SetTradeMoney(100); ctx.advance(0.1); AcceptTrade(); T.eq(heard(), "ACCEPT_UPDATE:1,1"); ctx.settle()
    T.eq(heard(), "PLAYER_TRADE_MONEY | ACCEPT_UPDATE:1,0"); T.eq(row(ctx).result, "accepted"); act(ctx, "tradeaccept"); ctx.advance(3); T.eq(GetMoney(), 900)
end)
on(BOTH, "an accept taken back stays back, however slow the first request is", { delay = 1 }, function(ctx, heard)
    open(ctx); C_TradeInfo.SetTradeMoney(300); ctx.settle(); heard(); ctx.server.plan("tradeaccept", { delay = 4 }); AcceptTrade(); ctx.advance(0.1); CancelTradeAccept()
    ctx.advance(5); T.eq(heard(), "ACCEPT_UPDATE:1,0 | ACCEPT_UPDATE:0,0"); T.eq(act(ctx, "tradeaccept"), "accepted"); ctx.advance(3); T.eq(GetMoney(), 1000); T.eq(UnitName("npc"), "Ann")
end)
on(BOTH, "a slow accept does not count for the next trade", { delay = 1 }, function(ctx)
    open(ctx); ctx.server.plan("tradeaccept", { delay = 6 }); AcceptTrade(); act(ctx, "tradeclose"); ctx.advance(1); act(ctx, "tradeask"); ctx.advance(1); BeginTrade(); ctx.advance(10)
    T.eq(UnitName("npc"), "Ann"); C_TradeInfo.SetTradeMoney(400); ctx.advance(2); T.eq(act(ctx, "tradeaccept"), "accepted"); ctx.advance(3); T.eq(GetMoney(), 1000); T.eq(UnitName("npc"), "Ann")
end)
on(BOTH, "a close after a slow accept comes too late", { delay = 1 }, function(ctx, heard, client)
    open(ctx); C_TradeInfo.SetTradeMoney(300); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle(); heard()
    ctx.server.plan("tradeaccept", { delay = 4 }); AcceptTrade(); ctx.advance(2.1); CloseTrade(); ctx.advance(6); T.eq(row(ctx).result, "no-trade"); T.eq(GetMoney(), 700)
    T.eq(heard(), "ACCEPT_UPDATE:1,1 | " .. (client == "forever" and "CLOSED | CLOSED | " .. ERR_TRADE_COMPLETE .. " | PLAYER_MONEY" or "PLAYER_MONEY | CLOSED | " .. ERR_TRADE_COMPLETE))
end)
on(BOTH, "money and an item taken back before the first answer", { delay = 1 }, function(ctx)
    open(ctx); C_TradeInfo.SetTradeMoney(300); C_TradeInfo.SetTradeMoney(0); put(1, 1); ClickTradeButton(1); ctx.settle(); T.eq(#ctx.server.log() >= 6, true)
    T.eq(GetPlayerTradeMoney(), 0); T.eq(GetTradePlayerItemInfo(1), nil); act(ctx, "tradeaccept"); ctx.settle(); AcceptTrade(); ctx.advance(3); T.eq(GetMoney(), 1000); T.eq(C_Item.GetItemCount(42), 5)
end)
on(BOTH, "money picked up from the offer does not replace what the cursor holds since", { delay = 1 }, function(ctx)
    open(ctx); C_TradeInfo.SetTradeMoney(300); ctx.settle(); C_TradeInfo.PickupTradeMoney(100); C_Container.PickupContainerItem(0, 1); ctx.settle()
    T.eq(GetCursorInfo(), "item"); T.eq(GetPlayerTradeMoney(), 200); ClearCursor(); C_TradeInfo.PickupTradeMoney(100); ctx.settle(); T.eq(GetCursorMoney(), 100)
end)
on(BOTH, "a refused press shows the partner as the server saw it then", { delay = 1 }, function(ctx, heard)
    open(ctx); act(ctx, "tradeoffer", { money = 1 }); AcceptTrade(); ctx.advance(0.6); act(ctx, "tradeaccept"); heard(); ctx.advance(0.41)
    T.eq(row(ctx, #ctx.server.log() - 1).result, "offer-changed"); T.eq(heard(), "ACCEPT_UPDATE:0,0"); ctx.advance(0.2); T.eq(heard(), "ACCEPT_UPDATE:0,1")
end)
-- ===== who may do what =====
on(BOTH, "an item change takes the accepts back and makes an older accept void", { delay = 1 }, function(ctx, heard)
    local ore = { slot = 1, item = { id = 50, name = "Ore", count = 2 } }
    open(ctx); AcceptTrade(); ctx.settle(); heard(); act(ctx, "tradeoffer", ore); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "offer-changed"); T.eq(heard():match("[^|]+$"), " ACCEPT_UPDATE:0,0")
    act(ctx, "tradeaccept"); ctx.settle(); put(1, 1); ctx.settle(); T.eq(heard(), "ACCEPT_UPDATE:0,1 | PLAYER_ITEM_CHANGED:1 | ACCEPT_UPDATE:0,0")
end)
on(BOTH, "an offered stack that shrank or became another item cancels the press and leaves it recorded", { delay = 1 }, function(ctx, heard)
    for _, now in ipairs({ { id = 42, name = "Pelt", count = 4, maxStack = 20 }, { id = 44, name = "Hide", count = 5 } }) do
        open(ctx); put(1, 1); ctx.settle(); ctx.character({ bags = { [0] = { size = 3, slots = { now } } } }); heard(); AcceptTrade(); ctx.settle()
        T.eq(row(ctx).result, "trade-cancelled"); T.eq(heard(), "ACCEPT_UPDATE:1,0 | " .. ERR_TRADE_CANCELLED)
        T.eq(act(ctx, "tradeaccept"), "trade-cancelled"); ctx.settle(); T.eq(heard(), "") -- only the presser hears of it
    end
end)
on(BOTH, "the stack on offer goes, not another stack of the same item", { delay = 1 }, function(ctx)
    open(ctx, { bags = { [0] = { size = 3, slots = { { id = 42, name = "Pelt", count = 5, maxStack = 20 }, { id = 42, name = "Pelt", count = 5, maxStack = 20 } } } } })
    put(1, 2); ctx.settle(); act(ctx, "tradeaccept"); ctx.settle(); AcceptTrade(); ctx.advance(3)
    T.eq(C_Container.GetContainerItemInfo(0, 1) ~= nil, true); T.eq(C_Container.GetContainerItemInfo(0, 2), nil)
end)
on(BOTH, "what the partner may not offer", { delay = 1 }, function(ctx)
    open(ctx); local function put2(slot, item) return act(ctx, "tradeoffer", { slot = slot, item = item }) end
    T.eq(put2(1, { id = 50, bound = true }), "trade-cancelled"); T.eq(put2(1, { id = 50, tradeable = false }), "trade-cancelled"); T.eq(put2(7, { id = 50, bound = true }), "offered")
    T.eq(put2(1, { id = 51, guid = "Item-1" }), "offered"); T.eq(put2(2, { id = 51, guid = "Item-1" }), "trade-cancelled"); T.eq(put2(2, { id = 51, guid = "Item-2" }), "offered")
    T.raises(function() put2(3, { id = 50, count = 0 }) end, "1 or more")
end)
on(BOTH, "money spent after the offer was sent", { delay = 1 }, function(ctx)
    open(ctx); C_TradeInfo.SetTradeMoney(900); ctx.settle(); ctx.character({ money = 500 }); T.eq(GetPlayerTradeMoney(), 900); C_TradeInfo.SetTradeMoney(500); ctx.settle()
    AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "accepted"); ctx.character({ money = 400 }); C_TradeInfo.SetTradeMoney(300); ctx.character({ money = 200 }); ctx.settle(); T.eq(row(ctx).result, "not-enough-money")
end)
on(BOTH, "money on offer can still be spent, and the offer stays as the server has it", { delay = 1 }, function(ctx)
    open(ctx, { merchant = { items = { { id = 70, name = "Bread", price = 500 } } } }); C_TradeInfo.SetTradeMoney(900); ctx.advance(2); BuyMerchantItem(1); ctx.advance(3)
    T.eq(ctx.server.log()[#ctx.server.log()].result, "bought"); T.eq(GetMoney(), 500); T.eq(GetPlayerTradeMoney(), 900); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "not-enough-money")
    C_TradeInfo.SetTradeMoney(400); ctx.settle(); T.eq(GetPlayerTradeMoney(), 400); AcceptTrade(); ctx.settle(); T.eq(row(ctx).result, "accepted")
end)
on(BOTH, "the same money again", { delay = 1 }, function(ctx, heard, client)
    open(ctx); act(ctx, "tradeoffer", { money = 50 }); AcceptTrade(); ctx.settle(); AcceptTrade(); ctx.settle(); heard()
    act(ctx, "tradeoffer", { money = 50 }); ctx.settle(); T.eq(heard(), client == "forever" and "" or "MONEY_CHANGED | ACCEPT_UPDATE:0,0")
end)
on(BOTH, "the partner asks from too far away, dead, or again", { delay = 1 }, function(ctx, heard, client)
    local function asks(more) start(ctx, { target = ann(more) }); return act(ctx, "tradeask") end
    T.eq(asks({ distance = 30 }), "too-far"); T.eq(asks({ dead = true }), "you-dead"); T.eq(asks({ cooperative = false }), "wrong-faction"); T.eq(asks({}), "asked"); ctx.settle()
    BeginTrade(); ctx.settle(); T.eq(UnitGUID("npc"), UnitGUID("target")); heard()
    T.eq(act(ctx, "tradeask"), client == "forever" and "asked" or "ignored-silently"); ctx.settle(); T.eq(heard(), client == "forever" and "CLOSED | REQUEST:Ann" or "")
end)
on("forever", "a new request ends the old trade also when it is refused", { delay = 1 }, function(ctx, heard)
    open(ctx); ctx.character({ target = ann({ distance = 30 }) }); heard(); InitiateTrade("target"); ctx.settle(); T.eq(row(ctx).result, "too-far")
    T.eq(heard(), "CLOSED | " .. ERR_TRADE_TOO_FAR); T.eq(UnitName("npc"), nil); T.eq((pcall(act, ctx, "tradeaccept")), false)
end)
on(BOTH, "a planned refusal changes the server as a real one does", { delay = 1 }, function(ctx, heard)
    open(ctx); act(ctx, "tradeaccept"); ctx.settle(); heard(); ctx.server.plan("tradeaccept", { fail = "partner-no-room" }); AcceptTrade(); ctx.settle()
    T.eq(heard(), "ACCEPT_UPDATE:1,1 | " .. ERR_TRADE_TARGET_BAG_FULL .. " | ACCEPT_UPDATE:0,0"); AcceptTrade(); ctx.advance(3); T.eq(UnitName("npc"), "Ann"); heard()
    ctx.server.plan("tradeaccept", { fail = "no-room" }); act(ctx, "tradeaccept"); ctx.settle(); T.eq(heard(), ERR_TRADE_TARGET_BAG_FULL .. " | ACCEPT_UPDATE:0,0")
end)
on(BOTH, "a trade that the test set", { delay = 1 }, function(ctx, heard)
    local function set() start(ctx, { trade = { partner = { name = "Ann" }, targetMoney = 5 } }); ctx.settle(); heard() end
    set(); CloseTrade(); ctx.advance(3); T.eq(row(ctx).result, "closed"); T.eq(UnitName("npc"), nil)
    set(); T.eq(act(ctx, "tradeaccept"), "accepted"); ctx.settle(); AcceptTrade(); ctx.advance(3); T.eq(row(ctx).result, "accepted"); T.eq(GetMoney(), 1005); T.eq(UnitName("npc"), nil)
    set(); ctx.server.plan("tradeclose", { fail = "no-trade" }); CloseTrade(); ctx.settle(); T.eq(UnitName("npc"), nil)
end)
on("era", "without the server option the older model answers at once", nil, function(ctx, heard)
    start(ctx); heard(); InitiateTrade("target"); T.eq(heard(), "SHOW"); C_TradeInfo.SetTradeMoney(10); T.eq(GetPlayerTradeMoney(), 10); CloseTrade(); T.eq(UnitName("npc"), nil)
end)

finish()
