-- Trade on the shared offline server (#1141, tools/server-rules/trade.md). Written new for CheckThat. No emulator code is copied or translated.
-- The server keeps the trade in st.server.mine.trade: who asked, both offers and who accepted. The client keeps S.trade, what the last answer told it.
-- So an offer can change while an accept is on its way, and both sides hear of a finished trade at different times.
-- The partner is another player of the test (ctx.server.act). How a finished or cancelled trade ends on the screen comes from published
-- observations of Forever (tests/fake_orders.lua). Every other order is assumed (gap R8).
-- S is the state of tests/fake_character.lua, which is made after this file loads. d holds its functions of the game, k its helpers.
return function(st, client, d, k)
    local S = setmetatable({}, { __index = function(_, key) return k.state()[key] end, __newindex = function(_, key, v) k.state()[key] = v end })
    local srv, forever = st.server, client == "forever"
    local fire = k.fire
    local TRADED, OWN_SLOT = 6, 7 -- the seventh slot never changes its owner
    local CAP = forever and 99999999999 or 2147483646
    local MARKS = { "id", "guid", "link", "name" }
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for key, v in pairs(t) do c[key] = copy(v) end; return c end
    local function whole(n) return type(n) == "number" and n >= 0 and n < math.huge and n % 1 == 0 end
    local function trade() return srv.mine.trade end
    local function side() return { items = {}, money = 0, accept = false, version = 0 } end
    local function begin(partner, by, record) srv.mine.trade = { partner = partner, by = by, record = record, me = side(), them = side() } end
    local function shown() return S.trade and not S.trade.request and S.trade or nil end
    -- The side that asks and the side across from it. who is nil for the player.
    local function sides(p) local t = trade(); if p.who then return t.them, t.me end; return t.me, t.them end

    -- ===== what the client hears =====
    -- { the client's text, true when it names the partner }. A result without a row is silent.
    local LINES = {
        ["you-dead"] = { "ERR_PLAYER_DEAD" }, ["you-stunned"] = { "ERR_GENERIC_STUNNED" }, ["target-dead"] = { "ERR_TRADE_TARGET_DEAD" },
        ["target-stunned"] = { "ERR_TARGET_STUNNED" }, ["target-logging-out"] = { "ERR_TARGET_LOGGING_OUT" },
        ["no-target"] = { "ERR_GENERIC_NO_TARGET" }, ["target-busy"] = { "ERR_PLAYER_BUSY_S", true }, ["wrong-faction"] = { "ERR_PLAYER_WRONG_FACTION" },
        ["too-far"] = { "ERR_TRADE_TOO_FAR" }, ["partner-busy"] = { "ERR_PLAYER_BUSY_S", true }, ["partner-ignores-you"] = { "ERR_IGNORING_YOU_S", true },
        ["trade-cancelled"] = { "ERR_TRADE_CANCELLED" }, ["not-enough-money"] = { "ERR_NOT_ENOUGH_MONEY" }, ["too-much-gold"] = { "ERR_TOO_MUCH_GOLD" },
        ["no-room"] = { "ERR_TRADE_BAG_FULL" }, ["partner-no-room"] = { "ERR_TRADE_TARGET_BAG_FULL" },
        ["too-many-unique"] = { "ERR_TRADE_MAX_COUNT_EXCEEDED" }, ["partner-too-many-unique"] = { "ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED" },
    }
    -- The same refusal seen from the other side of the trade.
    local ACROSS = { ["no-room"] = "partner-no-room", ["partner-no-room"] = "no-room", ["too-many-unique"] = "partner-too-many-unique",
        ["partner-too-many-unique"] = "too-many-unique" }
    local function say(event, key, name)
        local text = _G[key] or key
        fire(event, _G["LE_GAME_" .. key] or 0, name and text:format(name) or text)
    end
    local function refuse(result, name)
        local line = LINES[result]
        if line then say("UI_ERROR_MESSAGE", line[1], line[2] and (name or "") or nil) end
    end
    -- Both marks of the client. The event comes only for a change.
    local function mark(me, them)
        local t = shown()
        if not t or (t.playerAccepted == true) == me and (t.targetAccepted == true) == them then return false end
        t.playerAccepted, t.targetAccepted = me, them
        return true
    end
    local function tellMarks()
        local t = shown()
        if t then fire("TRADE_ACCEPT_UPDATE", t.playerAccepted and 1 or 0, t.targetAccepted and 1 or 0) end
    end

    -- ===== flows =====
    local function define(kind, flow)
        local failures = {}
        for name in flow.failures:gmatch("%S+") do failures[name] = true end
        flow.failures = failures
        srv.define(kind, flow)
    end
    local function send(kind, p, args) return srv.send(kind, p, args or {}) end
    -- Another player does it: the server decides now, and this client hears of it after half the delay.
    local function theirs(kind, p, args, who) p.who = who; return srv.send(kind, p, args, who, true) end
    local function known(kind, args, names)
        for key in pairs(args) do
            if not (" " .. names .. " "):find(" " .. tostring(key) .. " ", 1, true) then
                error(kind .. " has an unknown key " .. tostring(key) .. " (" .. (names == "" and "it has none" or names:gsub(" ", ", ")) .. ")", 0)
            end
        end
    end
    local function withPartner(kind, who, open)
        local t = trade()
        if not t or t.partner ~= who or open and not t.open then error(kind .. ": " .. who .. " has no " .. (open and "open " or "") .. "trade with the player", 0) end
    end

    -- What the server sees of the other player when the request arrives.
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function look(p)
        local unit = p.unit and d.UnitName(p.unit) == p.name and p.unit or nil
        for _, token in ipairs(TOKENS) do if not unit and d.UnitName(token) == p.name then unit = token end end
        if not unit then return end -- no unit of the test has this name now: what was seen last counts
        p.unit = unit
        p.online, p.dead = d.UnitIsConnected(p.unit), d.UnitIsDeadOrGhost(p.unit)
        p.friend, p.near = d.UnitCanCooperate("player", p.unit), d.CheckInteractDistance(p.unit, 2)
    end
    define("tradeask", {
        failures = "ignored-silently you-dead you-stunned you-logging-out no-target target-busy target-dead target-stunned target-logging-out wrong-faction too-far",
        done = "asked",
        start = function() srv.mine.trade = nil end, -- a logout ends the trade
        stage = function(_, p)
            if p.who then
                if trade() then return "target-busy" end
                return srv.kit.life() ~= "alive" and "target-dead" or nil
            end
            look(p)
            if trade() and not forever then return "ignored-silently" end
            if srv.kit.life() ~= "alive" then return "you-dead" end
            if not p.online then return "no-target" end
            if p.dead then return "target-dead" end
            if not p.friend then return "wrong-faction" end
            if not p.near then return "too-far" end
        end,
        accepted = function(p)
            p.closed = trade() ~= nil -- Forever: a new request ends the old trade
            if p.who then begin(p.who, "them") else begin(p.name, "me", p.record) end
        end,
        commit = function(p)
            if p.closed then p.closed = S.trade ~= nil and (S.trade.request and "TRADE_REQUEST_CANCEL" or "TRADE_CLOSED"); S.trade = nil end
            if p.who then S.trade = { request = p.who } end
        end,
        events = function(p)
            if p.closed then fire(p.closed) end
            if p.who then fire("TRADE_REQUEST", p.who) else say("UI_INFO_MESSAGE", "ERR_INITIATE_TRADE_S", p.name) end
        end,
        failed = function(p, result) if not p.who then refuse(result, p.name) end end,
        direct = function(args, who)
            known("tradeask", args, "")
            return theirs("tradeask", {}, args, who)
        end,
    })

    local ANSWERS = { yes = true, no = "trade-cancelled", busy = "partner-busy", ignore = "partner-ignores-you" }
    define("tradeanswer", {
        failures = "no-trade",
        done = "answered",
        stage = function(_, p)
            local t = trade()
            if not t or t.open or t.by ~= (p.who and "me" or "them") then return "no-trade" end
        end,
        accepted = function(p)
            local t = trade()
            p.name, p.record = t.partner, t.record
            if p.answer == "yes" then t.open = true else srv.mine.trade = nil end
        end,
        commit = function(p)
            p.asked = S.trade ~= nil and S.trade.request ~= nil
            S.trade = p.answer == "yes" and { partner = copy(p.record or { name = p.name }), version = 0 } or nil
        end,
        events = function(p)
            if p.answer == "yes" then fire("TRADE_SHOW") return end
            if p.who then refuse(ANSWERS[p.answer], p.name) elseif p.asked then fire("TRADE_REQUEST_CANCEL") end
        end,
        failed = function(p) if not p.who and S.trade and S.trade.request then S.trade = nil; fire("TRADE_REQUEST_CANCEL") end end,
        direct = function(args, who)
            known("tradeanswer", args, "answer")
            args.answer = args.answer or "yes"
            if not ANSWERS[args.answer] then error("tradeanswer needs answer: yes, no, busy or ignore", 0) end
            withPartner("tradeanswer", who)
            return theirs("tradeanswer", { answer = args.answer }, args, who)
        end,
    })

    -- The item that an offer names, when it is still there and may change its owner.
    local function offered(v, it, slot)
        local now = srv.kit.look(v, it.offerBag, it.offerSlot)
        if not now or now.count < it.count then return end
        for _, key in ipairs(MARKS) do if now[key] ~= it[key] then return end end
        if slot <= TRADED and (now.bound or now.isBound or now.tradeable == false) then return end
        return now
    end
    define("tradeoffer", {
        failures = "no-trade trade-cancelled not-enough-money",
        done = "offered",
        stage = function(v, p)
            local t = trade()
            if not t or not t.open then return "no-trade" end
            local mine = sides(p)
            if p.who then return end
            if p.money then return p.money > v.money and "not-enough-money" or nil end
            if not p.item then return end
            if not offered(v, p.item, p.slot) then return "trade-cancelled" end
            for _, it in pairs(mine.items) do if it.offerBag == p.item.offerBag and it.offerSlot == p.item.offerSlot then return "trade-cancelled" end end
        end,
        accepted = function(p)
            local mine, other = sides(p)
            p.cleared = mine.accept or other.accept
            mine.accept, other.accept, mine.version = false, false, mine.version + 1
            if p.money then mine.money = p.money end
            if p.slot then mine.items[p.slot] = copy(p.item) or nil end
            p.version = mine.version
        end,
        commit = function(p)
            local t = shown()
            if not t then return end
            local items, money = p.who and "targetItems" or "playerItems", p.who and "targetMoney" or "playerMoney"
            if p.money then t[money] = p.money end
            if p.slot then t[items] = t[items] or {}; t[items][p.slot] = copy(p.item) or nil end
            if p.who then t.version = p.version end
            p.marks = p.cleared and mark(false, false)
        end,
        events = function(p)
            if p.toCursor then k.setCursor({ type = "money", amount = p.toCursor }) end
            if p.money then fire(p.who and "TRADE_MONEY_CHANGED" or "PLAYER_TRADE_MONEY") end
            if p.slot then fire(p.who and "TRADE_TARGET_ITEM_CHANGED" or "TRADE_PLAYER_ITEM_CHANGED", p.slot) end
            if p.marks then tellMarks() end
        end,
        failed = function(p, result) if not p.who then refuse(result) end end,
        direct = function(args, who)
            known("tradeoffer", args, "slot item money")
            if args.money ~= nil and not whole(args.money) then error("tradeoffer: money is copper", 0) end
            if (args.slot == nil) ~= (args.item == nil) or args.slot ~= nil and not (whole(args.slot) and args.slot >= 1 and args.slot <= OWN_SLOT) then
                error("tradeoffer needs a slot from 1 to 7 and an item, or item = false to take it back", 0)
            end
            if args.item and (type(args.item) ~= "table" or type(args.item.id) ~= "number") then error("tradeoffer: an item is a table such as { id = 42, name = \"Ore\", count = 5 }", 0) end
            if args.money == nil and args.slot == nil then error("tradeoffer needs money, or a slot and an item", 0) end
            withPartner("tradeoffer", who, true)
            local p = { slot = args.slot, money = args.money, item = args.item and copy(args.item) }
            if p.item then p.item.count = p.item.count or 1 end
            return theirs("tradeoffer", p, args, who)
        end,
    })

    -- Everything changes hands in one step, or nothing does.
    local function swap(v, p)
        local t = trade()
        for slot, it in pairs(t.me.items) do if not offered(v, it, slot) then return "trade-cancelled" end end
        if v.money < t.me.money then return "not-enough-money" end
        if v.money - (forever and 0 or t.me.money) + t.them.money > CAP then return forever and "too-much-gold" or "trade-cancelled" end
        for slot = 1, TRADED do
            local it = t.me.items[slot]
            if it then srv.kit.remove(v, it.id, it.count, offered(v, it, slot)) end
        end
        for slot = 1, TRADED do
            local it = t.them.items[slot]
            if it and not srv.kit.give(v, it) then return "no-room" end
        end
        v.money = v.money - t.me.money + t.them.money
        p.done = true
    end
    define("tradeaccept", {
        failures = "no-trade offer-changed too-far not-enough-money too-much-gold trade-cancelled no-room partner-no-room too-many-unique partner-too-many-unique",
        done = "accepted",
        at = "TRADE_CLOSED",
        plain = function(p) return not p.done end, -- the recorded orders are of the end of a trade
        order = function(p) return p.who and "accepted-first" or nil end,
        stage = function(v, p)
            local t = trade()
            if not t or not t.open then return "no-trade" end
            local mine, other = sides(p)
            if not p.accept then mine.accept = false; return end
            local function back(result) mine.accept = false; return result end
            if not p.who then
                if p.version ~= other.version then return back("offer-changed") end
                p.name = t.partner
                look(p)
                if p.near == false then return back("too-far") end
                if v.money < mine.money then return back("not-enough-money") end
            end
            if not other.accept then mine.accept = true; return end
            local reason = swap(v, p)
            if not reason then return end
            p.done = nil
            if reason == "no-room" then mine.accept, other.accept = false, false
            elseif reason == "not-enough-money" or reason == "too-much-gold" then t.me.accept = false end
            p.mine = reason -- it is about the player, whoever pressed last
            return p.who and ACROSS[reason] or reason
        end,
        accepted = function(p)
            local t = trade()
            p.marks = { t.me.accept, t.them.accept }
            if p.done then srv.mine.trade = nil end
        end,
        commit = function(p)
            if p.done then S.trade = nil return end
            -- The client showed its own press already. A late answer does not bring back an accept that was taken back since.
            p.told = mark((shown() or {}).playerAccepted == true, p.marks[2])
        end,
        events = function(p)
            if not p.done then if p.told then tellMarks() end return end
            fire("TRADE_CLOSED")
            say("UI_INFO_MESSAGE", "ERR_TRADE_COMPLETE")
        end,
        failed = function(p, result)
            if p.mine then refuse(p.mine) elseif not p.who then refuse(result) else return end
            local t = trade()
            if mark(t ~= nil and t.me.accept, t ~= nil and t.them.accept) then tellMarks() end
        end,
        direct = function(args, who)
            known("tradeaccept", args, "accept")
            withPartner("tradeaccept", who, true)
            return theirs("tradeaccept", { accept = args.accept ~= false }, args, who)
        end,
    })

    define("tradeclose", {
        failures = "no-trade",
        done = "closed",
        at = "TRADE_CLOSED",
        plain = function(p) return not p.open end,
        stage = function() if not trade() then return "no-trade" end end,
        accepted = function(p) p.open, srv.mine.trade = trade().open == true, nil end,
        commit = function(p) p.asked = S.trade ~= nil and S.trade.request ~= nil; S.trade = nil end,
        events = function(p)
            -- Forever tells of the money and of a request too, although neither changed.
            if p.open and forever then fire("PLAYER_MONEY"); fire("TRADE_REQUEST_CANCEL") end
            if p.open then fire("TRADE_CLOSED") elseif p.asked then fire("TRADE_REQUEST_CANCEL") end
            say("UI_INFO_MESSAGE", "ERR_TRADE_CANCELLED")
        end,
        failed = function() end,
        direct = function(args, who)
            known("tradeclose", args, "")
            withPartner("tradeclose", who)
            return theirs("tradeclose", {}, args, who)
        end,
    })

    -- ===== the functions of the game =====
    -- With the server option each request goes out. Without it the older model answers, as before.
    local function request(name, fn)
        local older = d[name]
        d[name] = function(...)
            if srv.on then return fn(...) end
            return older(...)
        end
    end
    request("InitiateTrade", function(unit)
        if not d.UnitExists(unit) or k.same("player", unit) or not d.UnitIsHumanPlayer(unit) then return end
        local p = { unit = unit, name = d.UnitName(unit), record = copy(k.unitRec(unit)) }
        look(p)
        send("tradeask", p, { name = p.name })
    end)
    request("BeginTrade", function() if S.trade and S.trade.request then send("tradeanswer", { answer = "yes" }, { answer = "yes" }) end end)
    request("CancelTrade", function() if S.trade and S.trade.request then send("tradeanswer", { answer = "no" }, { answer = "no" }) end end)
    request("CloseTrade", function() if shown() then send("tradeclose", {}) end end)
    request("AcceptTrade", function()
        local t = shown()
        if not t then return end
        send("tradeaccept", { accept = true, version = t.version }, { accept = true })
        if mark(true, t.targetAccepted == true) then tellMarks() end -- the client shows its own press at once
    end)
    request("CancelTradeAccept", function()
        local t = shown()
        if not t or not t.playerAccepted then return end
        send("tradeaccept", { accept = false }, { accept = false })
        if mark(false, t.targetAccepted == true) then tellMarks() end
    end)
    local function offerMoney(n, toCursor) send("tradeoffer", { money = n, toCursor = toCursor }, { money = n }) end
    request("C_TradeInfo.SetTradeMoney", function(n)
        if shown() and whole(n) and n <= k.spendable(true) and n ~= d.GetPlayerTradeMoney() then offerMoney(n) end
    end)
    request("C_TradeInfo.AddTradeMoney", function()
        local held = d.GetCursorMoney()
        if not shown() or held == 0 or S.cursor.type ~= "money" or k.spendable() < 0 then return end
        k.setCursor(nil)
        offerMoney(d.GetPlayerTradeMoney() + held)
    end)
    local function pickup(n)
        if shown() and not S.cursor and whole(n) and n > 0 and n <= d.GetPlayerTradeMoney() then offerMoney(d.GetPlayerTradeMoney() - n, n) end
    end
    request("PickupTradeMoney", pickup)
    request("C_TradeInfo.PickupTradeMoney", pickup)
    request("ClickTradeButton", function(slot, remove)
        local t, c = shown(), S.cursor
        if not t or not whole(slot) or slot < 1 or slot > OWN_SLOT then return end
        if remove or not c then
            if (t.playerItems or {})[slot] then send("tradeoffer", { slot = slot, item = false }, { slot = slot }) end
            return
        end
        local from = c.from
        if c.type ~= "item" or not from or not from.bag or from.bag < 0 or from.guildTab then return end
        local item = k.cursorSource(c, false)
        if not item or item.locked or slot <= TRADED and item.tradeable == false then return end
        local row = copy(item)
        row.offerBag, row.offerSlot, row.count = from.bag, from.slot, c.split or item.count
        k.setCursor(nil)
        send("tradeoffer", { slot = slot, item = row }, { slot = slot, item = row.id, count = row.count })
    end)
end
