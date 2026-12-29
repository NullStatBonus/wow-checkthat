-- Trade on the shared offline server (#1141, tools/server-rules/trade.md). Written new for CheckThat. No emulator code is copied or translated.
-- The server keeps the trade in st.server.mine.trade: who asked, both offers and who accepted. The client keeps S.trade, what the last answer told it.
-- So an offer can change while an accept is on its way, and both sides hear of a finished trade at different times.
-- One connection carries all requests of a trade, so none overtakes an earlier one, not even with a planned delay (line = "trade").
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
    local function begin(partner, by, record) srv.mine.trade = { partner = partner, by = by, record = record, me = side(), them = side(), press = 0 } end
    local function shown() return S.trade and not S.trade.request and S.trade or nil end
    -- A trade that ctx.character set is new to the server. served marks the trades that the server told the client of.
    local function adopt()
        local t = S.trade
        if not t or t.served then return end
        t.served, t.press, t.version = true, 0, t.version or 0
        begin(t.request or (t.partner or {}).name, "them", copy(t.partner))
        local new = trade()
        new.open = not t.request
        new.me.items, new.me.money, new.me.accept = copy(t.playerItems or {}), t.playerMoney or 0, t.playerAccepted == true
        new.them.items, new.them.money, new.them.accept, new.them.version = copy(t.targetItems or {}), t.targetMoney or 0, t.targetAccepted == true, t.version
    end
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

    -- The client shows its own press at once and numbers it. Each answer brings both marks as the server had them, and the number of the last
    -- press the server knew. So an answer never undoes a newer press. The partner's mark always comes from the server.
    local function snapshot(p)
        local t = trade()
        if not t or not t.open then return end
        t.press = p.press or t.press
        p.marks = { t.me.accept, t.them.accept, t.press }
    end
    local function settleMarks(p)
        local t, m = shown(), p.marks
        if not t or not m then return false end
        local own = t.playerAccepted == true
        if m[3] == t.press then own = m[1] end
        return mark(own, m[2])
    end
    -- The server has no such trade. A window that still shows one closes.
    local function orphan()
        if not S.trade then return end
        local event = S.trade.request and "TRADE_REQUEST_CANCEL" or "TRADE_CLOSED"
        S.trade = nil
        fire(event)
    end
    -- What the player asked for last, answered or not. An offer is compared with it.
    local function wanted(key, now) local p = shown().asked[key]; if p then return p.wanted end; return now end
    local function answered(p)
        local t = shown()
        if t and p.key and t.asked[p.key] == p then t.asked[p.key] = nil end
    end

    -- ===== flows =====
    local function define(kind, flow)
        flow.line = "trade"
        local refused = flow.refused
        flow.refused = function(p, result, forced)
            if forced and result == "no-trade" then srv.mine.trade = nil end
            if refused then refused(p, result) end
        end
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
        adopt()
        local t = trade()
        if not t or t.partner ~= who or open and not t.open then error(kind .. ": " .. who .. " has no " .. (open and "open " or "") .. "trade with the player", 0) end
    end

    -- What the server sees of the other player when the request arrives.
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function look(p)
        local name = p.who or p.name
        local unit = p.unit and d.UnitName(p.unit) == name and p.unit or nil
        for _, token in ipairs(TOKENS) do if not unit and d.UnitName(token) == name then unit = token end end
        if not unit then return end -- no unit of the test has this name now: what was seen last counts
        p.unit = unit
        p.online, p.dead = d.UnitIsConnected(p.unit), d.UnitIsDeadOrGhost(p.unit)
        p.friend, p.near = d.UnitCanCooperate("player", p.unit), d.CheckInteractDistance(p.unit, 2)
    end
    -- The trade of the one who asks. Forever ends it before it looks at the new request.
    local function own(p) local t = trade(); return t and (not p.who or t.partner == p.who) end
    local function endOwn(p) if forever and own(p) then p.closed, srv.mine.trade = true, nil end end
    define("tradeask", {
        failures = "ignored-silently you-dead you-stunned you-logging-out no-target target-busy target-dead target-stunned target-logging-out wrong-faction too-far",
        done = "asked",
        start = function() srv.mine.trade = nil end, -- a logout ends the trade
        stage = function(_, p)
            look(p)
            if own(p) and not forever then return "ignored-silently" end
            local alive = srv.kit.life() ~= "alive" and "player" or nil
            if p.who and p.dead or not p.who and alive then return "you-dead" end
            if not p.who and not p.online then return "no-target" end
            if trade() and not own(p) then return "target-busy" end
            if p.who and alive or not p.who and p.dead then return "target-dead" end
            if p.friend == false then return "wrong-faction" end
            if p.near == false then return "too-far" end
        end,
        refused = function(p, result) if result ~= "ignored-silently" then endOwn(p) end end,
        accepted = function(p)
            endOwn(p)
            if p.who then begin(p.who, "them", copy(p.unit and k.unitRec(p.unit))) else begin(p.name, "me", p.record) end
        end,
        commit = function(p)
            if p.closed then p.closed = S.trade ~= nil and (S.trade.request and "TRADE_REQUEST_CANCEL" or "TRADE_CLOSED"); S.trade = nil end
            if p.who then S.trade = { request = p.who, served = true } end
        end,
        events = function(p)
            if p.closed then fire(p.closed) end
            if p.who then fire("TRADE_REQUEST", p.who) else say("UI_INFO_MESSAGE", "ERR_INITIATE_TRADE_S", p.name) end
        end,
        failed = function(p, result)
            if p.closed then orphan() end
            if not p.who then refuse(result, p.name) end
        end,
        direct = function(args, who)
            known("tradeask", args, "")
            adopt()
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
            S.trade = p.answer == "yes" and { partner = copy(p.record or { name = p.name }), version = 0, served = true, press = 0, asked = {} } or nil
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
        local now = it.offerBag and srv.kit.look(v, it.offerBag, it.offerSlot)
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
            if p.money and not p.who and p.money > v.money then return "not-enough-money" end
            if not p.item then return end
            if p.who then
                if p.slot <= TRADED and (p.item.bound or p.item.isBound or p.item.tradeable == false) then return "trade-cancelled" end
            elseif not offered(v, p.item, p.slot) then return "trade-cancelled" end
            for _, it in pairs(mine.items) do
                if p.who and it.guid ~= nil and it.guid == p.item.guid or not p.who and it.offerBag == p.item.offerBag and it.offerSlot == p.item.offerSlot then
                    return "trade-cancelled"
                end
            end
        end,
        accepted = function(p)
            local mine, other = sides(p)
            if forever and p.money == mine.money then p.money = nil end -- the same amount again does nothing there
            if p.money or p.slot then mine.accept, other.accept, mine.version = false, false, mine.version + 1 end
            if p.money then mine.money = p.money end
            if p.slot then mine.items[p.slot] = copy(p.item) or nil end
            p.version = mine.version
            snapshot(p)
        end,
        replied = answered,
        commit = function(p)
            local t = shown()
            if not t then return end
            local items, money = p.who and "targetItems" or "playerItems", p.who and "targetMoney" or "playerMoney"
            if p.money then t[money] = p.money end
            if p.slot then t[items] = t[items] or {}; t[items][p.slot] = copy(p.item) or nil end
            if p.who then t.version = p.version end
            p.told = settleMarks(p)
        end,
        events = function(p)
            if p.toCursor and not S.cursor then k.setCursor({ type = "money", amount = p.toCursor }) end
            if p.money then fire(p.who and "TRADE_MONEY_CHANGED" or "PLAYER_TRADE_MONEY") end
            if p.slot then fire(p.who and "TRADE_TARGET_ITEM_CHANGED" or "TRADE_PLAYER_ITEM_CHANGED", p.slot) end
            if p.told then tellMarks() end
        end,
        failed = function(p, result)
            if p.who then return end
            refuse(result)
            if result == "no-trade" then orphan() end
        end,
        direct = function(args, who)
            known("tradeoffer", args, "slot item money")
            if args.money ~= nil and not whole(args.money) then error("tradeoffer: money is copper", 0) end
            if (args.slot == nil) ~= (args.item == nil) or args.slot ~= nil and not (whole(args.slot) and args.slot >= 1 and args.slot <= OWN_SLOT) then
                error("tradeoffer needs a slot from 1 to 7 and an item, or item = false to take it back", 0)
            end
            if args.item and (type(args.item) ~= "table" or type(args.item.id) ~= "number") then error("tradeoffer: an item is a table such as { id = 42, name = \"Ore\", count = 5 }", 0) end
            if args.money == nil and args.slot == nil then error("tradeoffer needs money, or a slot and an item", 0) end
            withPartner("tradeoffer", who, true)
            if args.item and args.item.count ~= nil and not (whole(args.item.count) and args.item.count > 0) then error("tradeoffer: the count of an item is 1 or more", 0) end
            local p = { slot = args.slot, money = args.money, item = args.item and copy(args.item) }
            if p.item then p.item.count = p.item.count or 1 end
            return theirs("tradeoffer", p, args, who)
        end,
    })

    -- Everything changes hands in one step, or nothing does.
    local function swap(v, p)
        local t = trade()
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
            if not p.accept then return end
            local _, other = sides(p)
            if not p.who and p.version ~= other.version then return "offer-changed" end
            p.name = t.partner
            look(p)
            if p.near == false then return "too-far" end
            if v.money < t.me.money then return "not-enough-money" end
            if v.money - (forever and 0 or t.me.money) + t.them.money > CAP then return forever and "too-much-gold" or "trade-cancelled" end
            for slot, it in pairs(t.me.items) do if not offered(v, it, slot) then return "trade-cancelled" end end
            local reason = other.accept and swap(v, p)
            return reason and (p.who and ACROSS[reason] or reason) or nil
        end,
        -- result is what the presser hears. p.mine is what the player hears.
        refused = function(p, result)
            p.done = nil
            p.mine = not p.who and result or ACROSS[result] or (result == "not-enough-money" or result == "too-much-gold") and result or nil
            local t = trade()
            if not t or not t.open then return end
            local mine = sides(p)
            if ACROSS[result] then t.me.accept, t.them.accept = false, false
            elseif result == "not-enough-money" or result == "too-much-gold" then t.me.accept = false
            else mine.accept = result == "trade-cancelled" end -- this refusal leaves the press recorded
            p.silent = p.who and result == "trade-cancelled" -- only the presser hears of it
            snapshot(p)
        end,
        accepted = function(p)
            sides(p).accept = p.accept
            if p.done then srv.mine.trade = nil else snapshot(p) end
        end,
        commit = function(p)
            if p.done then S.trade = nil return end
            p.told = settleMarks(p)
        end,
        events = function(p)
            if not p.done then if p.told then tellMarks() end return end
            fire("TRADE_CLOSED")
            say("UI_INFO_MESSAGE", "ERR_TRADE_COMPLETE")
        end,
        failed = function(p, result)
            if p.silent then return end
            if p.mine then refuse(p.mine) end
            if result == "no-trade" then if not p.who then orphan() end
            elseif settleMarks(p) then tellMarks() end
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
        -- Assumed by the publisher: the side that cancelled hears it all at once, the other side in two parts.
        order = function(p) return p.who and "closed-first" or nil end,
        stage = function() if not trade() then return "no-trade" end end,
        accepted = function(p) p.open, srv.mine.trade = trade().open == true, nil end,
        commit = function(p) p.asked = S.trade ~= nil and S.trade.request ~= nil; S.trade = nil end,
        events = function(p)
            -- Forever tells of the money and of a request too, although neither changed.
            if p.open and forever then fire("PLAYER_MONEY"); fire("TRADE_REQUEST_CANCEL") end
            if p.open then fire("TRADE_CLOSED") elseif p.asked then fire("TRADE_REQUEST_CANCEL") end
            say("UI_INFO_MESSAGE", "ERR_TRADE_CANCELLED")
        end,
        failed = function(p) if not p.who then orphan() end end,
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
            if not srv.on then return older(...) end
            adopt()
            if S.trade then S.trade.asked = S.trade.asked or {} end
            return fn(...)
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
        t.press = t.press + 1
        send("tradeaccept", { accept = true, version = t.version, press = t.press }, { accept = true })
        if mark(true, t.targetAccepted == true) then tellMarks() end -- the client shows its own press at once
    end)
    request("CancelTradeAccept", function()
        local t = shown()
        if not t or not t.playerAccepted then return end
        t.press = t.press + 1
        send("tradeaccept", { accept = false, press = t.press }, { accept = false })
        if mark(false, t.targetAccepted == true) then tellMarks() end
    end)
    local function offer(p, args) shown().asked[p.key] = p; send("tradeoffer", p, args) end
    local function offerMoney(n, toCursor) offer({ key = "money", wanted = n, money = n, toCursor = toCursor }, { money = n }) end
    local function offeredMoney() return wanted("money", d.GetPlayerTradeMoney()) end
    request("C_TradeInfo.SetTradeMoney", function(n)
        if shown() and whole(n) and n <= k.spendable(true) and n ~= offeredMoney() then offerMoney(n) end
    end)
    request("C_TradeInfo.AddTradeMoney", function()
        local held = d.GetCursorMoney()
        if not shown() or held == 0 or S.cursor.type ~= "money" or offeredMoney() > k.spendable(true) then return end
        k.setCursor(nil)
        offerMoney(offeredMoney() + held)
    end)
    local function pickup(n)
        if shown() and not S.cursor and whole(n) and n > 0 and n <= offeredMoney() then offerMoney(offeredMoney() - n, n) end
    end
    request("PickupTradeMoney", pickup)
    request("C_TradeInfo.PickupTradeMoney", pickup)
    request("ClickTradeButton", function(slot, remove)
        local t, c = shown(), S.cursor
        if not t or not whole(slot) or slot < 1 or slot > OWN_SLOT then return end
        if remove or not c then
            if wanted(slot, (t.playerItems or {})[slot]) then offer({ key = slot, wanted = false, slot = slot, item = false }, { slot = slot }) end
            return
        end
        local from = c.from
        if c.type ~= "item" or not from or not from.bag or from.bag < 0 or from.guildTab then return end
        local item = k.cursorSource(c, false)
        if not item or item.locked or slot <= TRADED and item.tradeable == false then return end
        local row = copy(item)
        row.offerBag, row.offerSlot, row.count = from.bag, from.slot, c.split or item.count
        k.setCursor(nil)
        offer({ key = slot, wanted = row, slot = slot, item = row }, { slot = slot, item = row.id, count = row.count })
    end)
end
