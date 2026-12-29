-- The auction house on the shared offline server (#1140, tests/fake_server.lua). Rules: tools/server-rules/auction.md.
-- The server keeps the house in st.server.world.house: every listing, its owner, its leader and its price. The client keeps the lists of its last
-- answers in S.auctions. So a list can be out of date, another player can be first, and a lost answer changes nothing on the server.
-- The order of the answers to searches and lists of WoW Forever comes from build 1.60.1.70862. Every other order is assumed (gap R8).
-- S is the state of tests/fake_capi_state.lua, C() the character.
return function(st, client, S, C)
    local srv = st.server
    local forever, M = client == "forever", {}
    local OWN, BIDS = forever and "owned" or "owner", forever and "bids" or "bidder"
    local SELLER_WAIT, FULL_SCAN_WAIT, NEXT_MESSAGE, PER_MINUTE, QUOTE_TIME = 3600, 900, 0.3, 100, 30
    local HOURS = { 2, 8, 24 }
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for k, v in pairs(t) do c[k] = copy(v) end; return c end
    local function fire(...) if st.fireEvent then st.fireEvent(...) end end
    local function market() return S.auctions end
    local function me() return srv.who or C().player.name or "player" end
    -- Another character of the same account: the server knows each one that the test logged in.
    local function sibling(name) return name ~= nil and name ~= me() and srv.world.mine[name] ~= nil end
    local visit = 0 -- counts the windows, so an answer to a closed one changes nothing
    local function whole(n) return type(n) == "number" and n > 0 and n % 1 == 0 end
    local function count(r) return r.quantity or r.count or 1 end
    local function buyout(r) return r.buyoutAmount or r.buyoutPrice or 0 end
    local function bidOf(r) return r.bidAmount or 0 end
    local function itemID(r) return r.itemID or r.id or r.itemKey and r.itemKey.itemID end
    local function isMine(e) return e.owner == me() end
    local function rate() return market().depositRate or 5 end

    -- ===== the house =====
    -- The first request reads the lists that the test placed. After that only the server changes the house.
    local function seed()
        local a, h = market(), { list = {}, last = 0, goods = {} }
        local kinds = { "rows", "list", OWN, BIDS }
        for _, kind in ipairs(kinds) do for _, r in ipairs(a[kind] or {}) do h.last = math.max(h.last, r.auctionID or 0) end end
        local byID = {}
        for _, kind in ipairs(kinds) do
            for _, r in ipairs(a[kind] or {}) do
                if not r.auctionID then h.last = h.last + 1; r.auctionID = h.last end
                local e = byID[r.auctionID]
                if not e then
                    e = { id = r.auctionID, row = copy(r) }
                    byID[e.id], h.list[#h.list + 1] = e, e
                end
                e.listed = e.listed or kind == "rows" or kind == "list"
                if kind == OWN or r.containsOwnerItem then e.owner = me() end
                e.account = e.account or r.containsAccountItem == true
                if kind == BIDS and r.highBidder ~= false or r.isHighBidder == true or kind ~= OWN and r.highBidder == true then e.leader = me() end
                e.sold = e.sold or r.saleStatus == 1 or r.status == 1
            end
        end
        for _, e in ipairs(h.list) do -- a bid has a bidder
            if e.row.unitPrice then h.goods[itemID(e.row)] = true end
            if not e.leader and bidOf(e.row) > 0 then e.leader = type(e.row.highBidder) == "string" and e.row.highBidder or "somebody" end
        end
        return h
    end
    local function house()
        local world = srv.world
        world.house = world.house or seed()
        return world.house
    end
    local function find(id)
        for i, e in ipairs(house().list) do if e.id == id then return e, i end end
    end
    -- The listing of a request. A test that placed a new house since then took it away.
    local function target(p) if p.house == house() then return find(p.id) end end
    local function drop(e)
        for i, x in ipairs(house().list) do if x == e then table.remove(house().list, i) return end end
    end
    function M.isGoods(id) return house().goods[id] == true end
    -- The ID of a row that the client shows. The rows that the test placed get one with the first request.
    function M.id(r) house(); return r.auctionID end
    -- What the server tells this player of a listing.
    local function told(e)
        local r = copy(e.row)
        r.auctionID = e.id
        if forever then
            r.isHighBidder, r.containsOwnerItem = e.leader == me(), isMine(e)
            if isMine(e) then r.status, r.bidder = e.sold and 1 or 0, e.leader end
            if sibling(e.owner) then r.containsAccountItem = true end
        elseif isMine(e) then r.saleStatus, r.highBidder = e.sold and 1 or 0, e.leader
        else r.highBidder = e.leader == me() end
        return r
    end
    local function list(test)
        local out = {}
        for _, e in ipairs(house().list) do if test(e) then out[#out + 1] = told(e) end end
        return out
    end
    function M.listed() return list(function(e) return e.listed and not e.sold end) end
    function M.of(kind)
        return list(kind == OWN and isMine or function(e) return e.leader == me() and not isMine(e) end)
    end

    -- ===== prices =====
    -- Era: 5% of the bid, rounded down to two leading digits (below 1 silver: to a step of 5), at least 1 copper.
    local function eraStep(bid)
        local n = math.floor(bid * 5 / 100)
        local step = 5
        while n >= step * 20 do step = step == 5 and 10 or step * 10 end
        return math.max(1, n - n % step)
    end
    -- Forever: 5% of the whole silver of the bid, rounded down to whole silver.
    local function foreverStep(bid) return math.floor(math.floor(bid / 100) * 5 / 100) * 100 end
    -- The deposit when the test gave none: a part of the vendor price for each 2 hours.
    function M.deposit(id, duration, n)
        local price, hours
        for _, bag in pairs(C().bags) do for _, it in pairs(bag.slots or {}) do if it.id == id then price = it.sellPrice or 0 end end end
        local sell = market().sell
        if not price and sell and sell.itemID == id then price = sell.sellPrice or 0 end
        hours = HOURS[duration]
        if not price or not hours or not whole(n) then return end
        if forever then return math.max(1, math.floor(price * n * rate() / 100)) * hours / 2 end
        return math.floor(price * n * hours / 2 * rate() / 100)
    end

    -- ===== letters and notices =====
    -- Items and money come by mail. Only this player's letters are kept.
    local function letter(subject, e, n, money)
        local r = e.row
        return { sender = "Auction House", subject = subject:format(r.name or ""), money = money or 0, canDelete = true,
            items = n and { { id = itemID(r), name = r.name, texture = r.texture, link = r.itemLink or r.link, quality = r.qualityID, count = n } } or {} }
    end
    local function post(p, l) p.letters = p.letters or {}; p.letters[#p.letters + 1] = l end
    local function putLetters(p)
        local c = C()
        c.mail = c.mail or {}
        for i, l in ipairs(p.letters or {}) do table.insert(c.mail, i, l) end
    end
    local function tellLetters(p) if p.letters and #p.letters > 0 then fire("UPDATE_PENDING_MAIL") end end
    -- A letter that comes later, or that waits for another character of the account. The clock of the server goes on over a reload.
    local function mailTo(name, l, delay, entry)
        local mine = srv.world.mine[name]
        if not mine then return end
        mine.auctionMail = mine.auctionMail or {}
        table.insert(mine.auctionMail, { at = srv.clock() + (delay or 0), letter = l, entry = entry })
    end
    local function expectMail()
        local mine = srv.mine
        for _, wait in ipairs({ unpack(mine.auctionMail or {}) }) do
            _G.C_Timer.After(math.max(0, wait.at - srv.clock()), function()
                if srv.mine ~= mine then return end
                for i, w in ipairs(mine.auctionMail) do
                    if w == wait then
                        table.remove(mine.auctionMail, i)
                        local p = { letters = { wait.letter } }
                        if wait.entry then drop(wait.entry) end
                        putLetters(p)
                        tellLetters(p)
                        return
                    end
                end
            end)
        end
    end
    local function text(name) return _G[name] or name end
    local function notice(kind, r)
        kind = _G.Enum.AuctionHouseNotification[kind]
        if r then fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", kind, r.name or "", r.auctionID) else fire("AUCTION_HOUSE_SHOW_NOTIFICATION", kind) end
    end
    -- { the client's text on Era, the error of WoW Forever }. false: the server says nothing.
    local ERRORS = {
        ["auctioneer-unreachable"] = { false, false },
        ["item-not-found"] = { "ERR_ITEM_NOT_FOUND", "ItemNotFound" },
        ["bid-own"] = { "ERR_AUCTION_BID_OWN", "BidOwn" },
        ["bid-too-low"] = { "ERR_AUCTION_BID_INCREMENT", "MinBid" },
        ["higher-bid"] = { "ERR_AUCTION_HIGHER_BID", "HigherBid" },
        ["bid-increment"] = { "ERR_AUCTION_BID_INCREMENT", "BidIncrement" },
        ["not-enough-money"] = { "ERR_NOT_ENOUGH_MONEY", "NotEnoughMoney" },
        ["not-yours"] = { "ERR_AUCTION_DATABASE_ERROR", "DatabaseError" },
        ["price-too-high"] = { "ERR_NOT_ENOUGH_MONEY", "DatabaseError" },
        ["bid-above-buyout"] = { "ERR_AUCTION_HIGHER_BID", "HigherBid" },
        ["bad-duration"] = { "ERR_AUCTION_DATABASE_ERROR", "IsBusy" },
        ["too-many-auctions"] = { "ERR_AUCTION_DATABASE_ERROR", "DatabaseError" },
        ["not-tradeable"] = { "ERR_AUCTION_BOUND_ITEM", "BoundItem" },
        ["restricted-account"] = { "ERR_RESTRICTED_ACCOUNT_TRIAL", "RestrictedAccountTrial" },
        ["busy"] = { "ERR_AUCTION_HOUSE_BUSY", "IsBusy" },
    }
    local function refuse(result, silent)
        local err = not silent and ERRORS[result]
        if not err then return end
        if not forever then srv.sayError(err[1])
        elseif err[2] then fire("AUCTION_HOUSE_SHOW_ERROR", _G.Enum.AuctionHouseError[err[2]]) end
    end

    -- ===== the client's lists =====
    -- The rows of a listing in each list that the client has. fn changes a row and returns true when the row goes.
    local function eachList(fn)
        local a, seen = market(), {}
        local function visit(rows)
            if type(rows) ~= "table" or seen[rows] then return end
            seen[rows] = true
            for i = #rows, 1, -1 do if fn(rows[i]) then table.remove(rows, i) end end
        end
        for _, kind in ipairs({ OWN, BIDS, "list" }) do visit(a[kind]) end
        for _, view in pairs(a.views or {}) do
            local before = #view.rows
            visit(view.rows)
            view.total = view.total and view.total - (before - #view.rows)
        end
        if a.browse then visit(a.browse.items) end
        for _, q in pairs(a.search or {}) do visit(q.rows); visit(q.all) end
    end
    local function forget(id)
        local a, shown = market(), 0
        for _, r in ipairs(a.list or {}) do if r.auctionID == id then shown = 1 end end
        eachList(function(r) return r.auctionID == id end)
        if a.total then a.total = a.total - shown end
        a.selection = nil
    end
    local function update(id, fields)
        eachList(function(r) if r.auctionID == id then for k, v in pairs(fields) do r[k] = v end end end)
    end
    local function add(kind, r)
        local a = market()
        a[kind] = a[kind] or {}
        for _, x in ipairs(a[kind]) do if x.auctionID == r.auctionID then return end end
        table.insert(a[kind], r)
        local view = (a.views or {})[kind]
        if view and view.rows ~= a[kind] then table.insert(view.rows, copy(r)); view.total = view.total and view.total + 1 end
    end
    local LISTS = { list = "AUCTION_ITEM_LIST_UPDATE", owner = "AUCTION_OWNED_LIST_UPDATE", bidder = "AUCTION_BIDDER_LIST_UPDATE",
        owned = "OWNED_AUCTIONS_UPDATED", bids = "BIDS_UPDATED" }

    -- ===== messages of WoW Forever =====
    -- One message at a time. The next one waits until the answer came and the system is ready again.
    function M.closed() visit = visit + 1 end
    local function transmit(p)
        market().message = p
        fire("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT")
        srv.send(p.kind, p, p.shown)
    end
    local function answered(p)
        if not forever or not p.kind or p.answered or p.visit ~= visit then return end
        p.answered = true
        fire("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED")
        _G.C_Timer.After(NEXT_MESSAGE, function()
            local a = market()
            if a.message ~= p then return end -- the window closed
            a.message = nil
            -- A message that waits goes out at once. The system is ready only when none waits.
            local following = a.waiting and table.remove(a.waiting, 1)
            if following then transmit(following) else fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end
        end)
    end
    -- What tells one item from another of the same ID.
    local MARKS = { "id", "name", "link", "guid", "sellPrice" }
    -- Level 11: Blizzard's window searches and reads its lists by itself. Such a query is only named in the report while the addon and the test
    -- use no auction data (#1202). A post, a bid or a purchase changes the character and always counts. The server keeps both marks, so that
    -- they stay across a reload.
    local windowCalls = false -- whether Blizzard's window surely made the call that runs now: a request is only its own when its code names it
    local function watching() return srv.on and srv.onWindow and st.askedByStock and not srv.world.auctionUsed end
    function st.auctionUsed()
        if not watching() then return end
        srv.world.auctionUsed = true
        if srv.world.windowAsked and srv.onUse then srv.onUse("auctionquery") end
    end
    function st.auctionCall(name)
        if not watching() then windowCalls = false; return end
        local by = st.askedByStock(name)
        windowCalls = by == "named"
        if not by then st.auctionUsed() end
    end
    -- The item tooltip of a row in Blizzard's window: addons hook the tooltip and read it.
    function st.auctionTip(tip)
        if not watching() then return end
        local window, owner = rawget(_G, forever and "AuctionHouseFrame" or "AuctionFrame"), tip.owner
        while window and type(owner) == "table" do
            if owner == window then return st.auctionUsed() end
            owner = owner.GetParent and owner:GetParent()
        end
    end
    -- The events that a query leads to. A handler of the addon or the test uses the answer.
    local ANSWERS = { "^AUCTION_[A-Z_]*LIST_UPDATE$", "^AUCTION_HOUSE_BROWSE_", "^AUCTION_HOUSE_NEW_RESULTS_", "^AUCTION_HOUSE_THROTTLED_",
        "_SEARCH_RESULTS_", "^OWNED_AUCTIONS_UPDATED$", "^BIDS_UPDATED$", "^REPLICATE_ITEM_LIST_UPDATE$", "^AUCTION_HOUSE_SHOW_ERROR$" }
    function st.auctionAnswer(event)
        if not watching() then return false end
        for _, pattern in ipairs(ANSWERS) do if event:find(pattern) then return true end end
        return false
    end
    function M.ask(kind, p, shown)
        if kind ~= "auctionquery" then
            st.auctionUsed()
        elseif windowCalls and watching() then
            p.window, srv.world.windowAsked = true, true
            srv.onWindow(kind)
        end
        p.house, p.visit = house(), visit
        if p.item and kind == "auctionpost" then
            p.marks = {}
            for _, k in ipairs(MARKS) do p.marks[k] = p.item[k] end
        end
        if not forever then return srv.send(kind, p, shown) end
        local a = market()
        p.kind, p.shown = kind, shown
        if not a.message then return transmit(p) end
        a.waiting = a.waiting or {}
        -- A newer search takes the place of the one that waits. A bid, a post or a cancel keeps its place.
        for i, w in ipairs(a.waiting) do
            if kind == "auctionquery" and w.kind == kind and w.list == p.list then
                table.remove(a.waiting, i)
                fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
                break
            end
        end
        table.insert(a.waiting, p)
        fire("AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED")
    end
    function M.ready() return market().message == nil end
    -- The client itself waits a little between two searches of Era.
    function M.canQuery(all)
        local a = market()
        if srv.clock() < (a.nextQuery or 0) - 1e-6 then return false end
        return not all or srv.clock() >= (srv.mine.nextFullScan or 0)
    end

    -- ===== flows =====
    local function define(kind, flow)
        local request = not flow.world -- not what the server tells by itself
        if request then flow.failures["auctioneer-unreachable"], flow.dead = true, "auctioneer-unreachable" end
        if forever and request then
            flow.failures.busy = true
            -- 100 requests in a minute, over every kind. A full scan does not count.
            flow.check = function(p)
                if p.list == "scan" then return end
                local times = srv.mine.auctionAsked or {}
                srv.mine.auctionAsked = times
                while times[1] and times[1] <= srv.clock() - 60 do table.remove(times, 1) end
                if #times >= PER_MINUTE then return "busy" end
                times[#times + 1] = srv.clock()
            end
        end
        local failed, shown = flow.failed, flow.shown
        flow.failed = function(p, result)
            answered(p)
            if failed then failed(p, result) else refuse(result) end
        end
        flow.shown = function(p) if shown then shown(p) end; answered(p) end
        local commit, events = flow.commit, flow.events
        flow.commit = function(p) putLetters(p); if commit and p.house == house() then commit(p) end end
        flow.events = function(p)
            if kind ~= "auctionquery" or p.visit ~= visit then answered(p) end -- a search answers between its own events
            if events then events(p) end
            tellLetters(p)
        end
        srv.define(kind, flow)
    end

    -- A search, or the own listings and bids. The server answers with what it has when the request arrives.
    define("auctionquery", {
        failures = {}, done = "answered",
        stage = function(_, p) p.publish = p.read() end,
        events = function(p) if p.visit == visit then p.publish(function() answered(p) end) end; p.publish = nil end,
        failed = function(p, result)
            if p.all then srv.mine.nextFullScan = nil end -- a refused scan does not start the wait
            if forever and p.list == "browse" and result == "busy" then fire("AUCTION_HOUSE_BROWSE_FAILURE") end
            refuse(result)
        end,
    })

    -- The money of the last bidder goes back by mail. The letters of strangers are not kept.
    local function refund(e, p)
        if not e.leader then return end
        local l = letter(text("AUCTION_OUTBID_MAIL_SUBJECT"), e, nil, bidOf(e.row))
        if e.leader == me() then post(p, l) else mailTo(e.leader, l) end
    end
    -- What is wrong with a bid, or nil, the price and whether it buys the listing. The rules are the same for every player.
    local function judge(r, amount)
        local now, buy = bidOf(r), buyout(r)
        if forever then
            local buys = buy > 0 and amount == buy
            if not buys and buy > 0 and (r.minBid or 0) == 0 and now == 0 then return "bid-increment" end
            if amount < math.max(r.minBid or 0, now > 0 and now + math.max(1, r.minIncrement or foreverStep(now)) or 1) then return "higher-bid" end
            return nil, amount, buys
        end
        if amount < (r.minBid or 0) then return "bid-too-low" end
        if amount <= now then return "higher-bid" end
        local buys = buy > 0 and amount >= buy
        local step = now > 0 and ((r.minIncrement or 0) > 0 and r.minIncrement or eraStep(now)) or 0
        if not buys and amount < now + step then return "bid-increment" end
        return nil, buys and buy or amount, buys
    end
    local function raise(e, price)
        e.row.bidAmount = price
        if forever then e.row.minBid = price + math.max(1, e.row.minIncrement or foreverStep(price)) else e.row.minIncrement = eraStep(price) end
    end
    define("auctionbid", {
        failures = { ["item-not-found"] = true, ["bid-own"] = true, ["higher-bid"] = true, ["bid-increment"] = true, ["not-enough-money"] = true,
            ["restricted-account"] = true, ["bid-too-low"] = not forever or nil },
        done = "bid",
        stage = function(v, p)
            local e = target(p)
            if not e or e.sold or e.row.unitPrice then return "item-not-found" end
            if isMine(e) or e.account or sibling(e.owner) then return "bid-own" end
            local reason
            reason, p.price, p.buy = judge(e.row, p.amount)
            if reason then return reason end
            local now = bidOf(e.row)
            return srv.kit.pay(v, p.price - (e.leader == me() and now or 0))
        end,
        accepted = function(p)
            local e = find(p.id)
            if e.leader ~= me() then refund(e, p) end
            e.leader = me()
            raise(e, p.price)
            if p.buy then
                post(p, letter(text("AUCTION_WON_MAIL_SUBJECT"), e, count(e.row)))
                drop(e)
            end
            p.row = told(e)
        end,
        commit = function(p)
            if p.buy then forget(p.id) return end
            update(p.id, { bidAmount = p.row.bidAmount, minBid = p.row.minBid, minIncrement = p.row.minIncrement, highBidder = p.row.highBidder, isHighBidder = p.row.isHighBidder })
            add(BIDS, copy(p.row))
        end,
        events = function(p)
            if p.buy then notice("AuctionWon", p.row) else notice("BidPlaced") end
            if not forever then
                fire(LISTS.list)
                fire(LISTS.bidder)
                return
            end
            if p.buy then
                fire("AUCTION_HOUSE_PURCHASE_COMPLETED", p.id)
                fire("ITEM_PURCHASED", itemID(p.row))
            else fire("BID_ADDED", p.id) end
            fire(LISTS.bids)
        end,
        -- Era's server says nothing when the money is short. The window does not send such a bid.
        failed = function(p, result) refuse(result, not forever and result == "not-enough-money") end,
        other = function(args) return M.otherBid(args) end,
    })

    function M.cancelCost(r) return r.cancelCost or math.floor(bidOf(r) * 5 / 100) end
    define("auctioncancel", {
        failures = { ["not-yours"] = true, ["not-enough-money"] = true },
        done = "cancelled",
        stage = function(v, p)
            local e = target(p)
            if not e or not isMine(e) or e.sold then return "not-yours" end
            return srv.kit.pay(v, M.cancelCost(e.row))
        end,
        accepted = function(p)
            local e = find(p.id)
            refund(e, p)
            p.row = told(e)
            post(p, letter(text("AUCTION_REMOVED_MAIL_SUBJECT"), e, count(e.row)))
            drop(e)
        end,
        commit = function(p) forget(p.id) end,
        events = function(p)
            notice("AuctionRemoved")
            if forever then fire("AUCTION_CANCELED", p.id) end
            fire(LISTS[OWN])
        end,
        failed = function(p, result) refuse(result, not forever and result == "not-enough-money") end,
    })

    -- One stack of an item, or on WoW Forever an amount of goods.
    define("auctionpost", {
        failures = { ["item-not-found"] = true, ["not-enough-money"] = true, ["not-tradeable"] = true, ["price-too-high"] = true, ["bad-duration"] = true,
            ["restricted-account"] = true, ["bid-above-buyout"] = not forever or nil, ["too-many-auctions"] = not forever or nil },
        done = "posted",
        start = function()
            expectMail()
            if srv.world.house then
                -- After a reload the client knows its own listings from the next answer. The house stays as it was.
                local a = market()
                a[OWN], a[BIDS], a.list, a.views, a.browse, a.search = M.of(OWN), M.of(BIDS), nil, nil, nil, nil
            end
        end,
        stage = function(v, p)
            local it = srv.kit.look(v, p.bag, p.slot)
            if not it or it.count < p.size then return "item-not-found" end
            for _, k in ipairs(MARKS) do if it[k] ~= p.marks[k] then return "item-not-found" end end
            -- Forever posts one item that does not stack, or goods.
            if forever and not p.unit and (p.size ~= 1 or (it.maxStack or 1) > 1) then return "item-not-found" end
            if it.bound or it.isBound or it.canAuction == false then return "not-tradeable" end
            local reason = srv.kit.pay(v, p.cost)
            if reason then return reason end
            p.sold = copy(it)
            srv.kit.remove(v, it.id, p.size, it)
        end,
        accepted = function(p)
            local h, it = house(), p.sold
            h.last = h.last + 1
            local r = { auctionID = h.last, itemID = it.id, name = it.name, texture = it.texture, qualityID = it.quality, classID = it.classID,
                subClassID = it.subClassID, level = it.level, usable = it.usable, minBid = p.bid, bidAmount = 0 }
            if forever then
                r.itemKey, r.itemLink, r.quantity, r.status = copy(p.key), it.link, p.size, 0
                r.unitPrice, r.buyoutAmount, r.bidAmount = p.unit, p.unit and p.unit * p.size or p.buy, nil
            else
                r.link, r.count, r.hasAllInfo, r.buyoutPrice, r.saleStatus = it.link, p.size, true, p.buy, 0
                r.timeLeft = p.duration + 1 -- the 2, 8 and 24 hour choices start in the bands 2, 3 and 4
            end
            local e = { id = h.last, row = r, listed = true, owner = me(), deposit = p.cost }
            table.insert(h.list, e)
            if r.unitPrice then h.goods[it.id] = true end
            p.id, p.row = e.id, told(e)
        end,
        commit = function(p)
            add(OWN, copy(p.row))
            if p.posted then p.posted() end
        end,
        events = function(p)
            if forever then
                fire("AUCTION_HOUSE_AUCTION_CREATED", p.id)
                fire(LISTS.owned)
                return
            end
            fire("CHAT_MSG_SYSTEM", text("ERR_AUCTION_STARTED"))
            if p.stacks > 1 then fire("AUCTION_MULTISELL_UPDATE", p.number, p.stacks) end
            fire("NEW_AUCTION_UPDATE")
            fire(LISTS.owner)
        end,
        shown = function(p) if p.following and st.fireEvent then p.following() end end, -- not while the client closes
        failed = function(p, result)
            refuse(result)
            if p.stopped then p.stopped() end
        end,
    })

    -- What the server says without a request of this player: a sale, a higher bid, or the end of the time.
    local function sold(e, p, price, deposit)
        local l = letter(text("AUCTION_SOLD_MAIL_SUBJECT"), e, nil, price + deposit - math.floor(price * 5 / 100))
        mailTo(e.owner, l, SELLER_WAIT, e.sold and e or nil)
        if isMine(e) then p.what = "sold"; expectMail() end
    end
    -- The listing ends: the item goes to the last bidder, or back to its owner.
    local function close(e, p)
        local owned = e.owner ~= nil and srv.world.mine[e.owner] ~= nil
        local receiver = e.leader or e.owner
        local l = letter(text(e.leader and "AUCTION_WON_MAIL_SUBJECT" or "AUCTION_EXPIRED_MAIL_SUBJECT"), e, count(e.row))
        e.sold = owned and e.leader ~= nil or nil
        if receiver == me() then
            p.what = e.leader and "won" or "expired"
            post(p, l)
        elseif receiver then mailTo(receiver, l) end
        if e.sold then sold(e, p, bidOf(e.row), e.deposit or 0) else drop(e) end
        p.row = told(e)
    end
    define("auctionend", {
        failures = { ["item-not-found"] = true },
        done = "told",
        world = function(args)
            for k in pairs(args) do if k ~= "auction" and k ~= "item" then error("auctionend has an unknown key " .. tostring(k) .. " (auction or item)", 0) end end
            return { id = M.pick(args).id, house = house() }
        end,
        stage = function(_, p)
            local e = target(p)
            if p.what then -- another player's request decided it
                if e and e == p.entry then p.row = told(e) end
                return
            end
            if not e or e.sold then return "item-not-found" end
            close(e, p)
            p.what = p.what or "ended"
        end,
        commit = function(p)
            if p.what == "won" or p.what == "expired" or p.what == "ended" or p.gone then forget(p.id) return end
            local r = p.row
            update(p.id, { bidAmount = r.bidAmount, minBid = r.minBid, minIncrement = r.minIncrement, highBidder = r.highBidder, isHighBidder = r.isHighBidder,
                status = r.status, saleStatus = r.saleStatus, quantity = r.quantity })
        end,
        events = function(p)
            if p.what == "sold" then notice("AuctionSold", p.row)
            elseif p.what == "expired" then
                notice("AuctionExpired", p.row)
                if forever then fire("AUCTION_HOUSE_AUCTIONS_EXPIRED", p.id) end
            elseif p.what == "won" then notice("AuctionWon", p.row)
            elseif p.what == "outbid" then notice("AuctionOutbid", p.row)
            elseif p.what == "bid" and forever then fire("AUCTION_HOUSE_NEW_BID_RECEIVED", p.id) end
        end,
        -- A test can take the notice away, never the letters.
        failed = function(p) putLetters(p); tellLetters(p) end,
    })
    local function announce(e, p)
        if not p.what then return end
        p.id, p.entry, p.house = e.id, e, house()
        p.row = p.row or told(e)
        srv.send("auctionend", p, { auction = e.id, what = p.what }, "server")
    end
    -- A listing that a test names by its ID or by its item. Of one item the oldest listing counts.
    function M.pick(args)
        if args.auction == nil and args.item == nil then error("name the listing: auction = its ID, or item = the item's ID", 0) end
        for _, e in ipairs(house().list) do
            if not e.sold and (args.auction == nil or e.id == args.auction) and (args.item == nil or itemID(e.row) == args.item) then return e end
        end
        error("the house has no such listing", 0)
    end
    -- Another player's bid or purchase. The server decides now. This client hears of it when the listing or the lead was its own.
    function M.otherBid(args)
        for k in pairs(args) do
            if k ~= "auction" and k ~= "item" and k ~= "price" then error("auctionbid has an unknown key " .. tostring(k) .. " (auction, item or price)", 0) end
        end
        local e, p = M.pick(args), {}
        local amount = args.price or buyout(e.row)
        if not whole(amount) then error("auctionbid needs a price: the listing has no buyout", 0) end
        local reason, price, buys = judge(e.row, amount)
        if reason then return reason end
        if e.leader == me() then p.what = "outbid" elseif isMine(e) then p.what = "bid" end
        refund(e, p)
        e.leader = "somebody"
        raise(e, price)
        if buys then
            p.gone = p.what == "outbid"
            close(e, p)
        end
        announce(e, p)
        return buys and "bought" or "bid"
    end

    if forever then
        -- The cheapest units first. Of one price the newest listing goes first. Nobody buys the goods of the own account.
        local function cheapest(item, n, stranger)
            local rows, cost, take, left = {}, 0, {}, n
            for i, e in ipairs(house().list) do
                if whole(e.row.unitPrice) and itemID(e.row) == item and not e.sold
                    and (stranger or not isMine(e) and not e.account and not sibling(e.owner)) then rows[#rows + 1] = { e = e, i = i } end
            end
            table.sort(rows, function(a, b)
                if a.e.row.unitPrice ~= b.e.row.unitPrice then return a.e.row.unitPrice < b.e.row.unitPrice end
                return a.i > b.i
            end)
            for _, x in ipairs(rows) do
                local some = math.min(left, count(x.e.row))
                take[#take + 1], cost, left = { e = x.e, n = some }, cost + some * x.e.row.unitPrice, left - some
                if left == 0 then return cost, take end
            end
        end
        local function takeUnits(take)
            for _, t in ipairs(take) do
                local e, p, left = t.e, {}, count(t.e.row) - t.n
                local owned = e.owner ~= nil and srv.world.mine[e.owner] ~= nil
                e.sold = owned and left == 0 or nil
                if left > 0 then e.row.quantity = left elseif not owned then drop(e) end
                if owned then sold(e, p, t.n * e.row.unitPrice, e.sold and e.deposit or 0) end
                announce(e, p)
            end
        end
        define("auctionquote", {
            failures = { ["no-quote"] = true },
            done = "quoted",
            stage = function(v, p)
                p.total = cheapest(p.item, p.count)
                if not p.total or p.total > v.money then srv.mine.quote = nil; return "no-quote" end
            end,
            -- Announced for 30 seconds. The server clears old quotes once a minute, so a late confirmation can still work.
            accepted = function(p)
                if p.cancelled then return end
                local last = srv.clock() + QUOTE_TIME
                srv.mine.quote = { item = p.item, total = p.total, ends = math.ceil(last / 60) * 60 }
            end,
            commit = function(p)
                if p.cancelled then return end
                market().quote = { id = p.item, n = p.count, total = p.total, expires = srv.clock() + (market().quoteDuration or QUOTE_TIME) }
            end,
            events = function(p) if not p.cancelled then fire("COMMODITY_PRICE_UPDATED", math.ceil(p.total / p.count), p.total) end end,
            failed = function(_, result) if result == "no-quote" then fire("COMMODITY_PRICE_UNAVAILABLE") else refuse(result) end end,
        })
        define("auctionbuy", {
            failures = { ["purchase-failed"] = true },
            done = "bought",
            stage = function(v, p)
                local quote = srv.mine.quote
                srv.mine.quote = nil
                if not quote or quote.item ~= p.item or srv.clock() >= quote.ends then return "purchase-failed" end
                local total, take = cheapest(p.item, p.count)
                if not total or total > quote.total or srv.kit.pay(v, total) then return "purchase-failed" end
                p.total, p.take = total, take
            end,
            accepted = function(p)
                p.row = told(p.take[1].e)
                post(p, letter(text("AUCTION_WON_MAIL_SUBJECT"), p.take[1].e, p.count))
                takeUnits(p.take)
            end,
            events = function(p)
                fire("COMMODITY_PURCHASE_SUCCEEDED")
                fire("COMMODITY_PURCHASED", p.item, p.count)
                fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", p.row.name or "", p.count)
            end,
            failed = function(_, result)
                fire("COMMODITY_PURCHASE_FAILED")
                if result ~= "purchase-failed" then refuse(result) end
            end,
            other = function(args)
                for k in pairs(args) do if k ~= "item" and k ~= "count" then error("auctionbuy has an unknown key " .. tostring(k) .. " (item or count)", 0) end end
                args.count = args.count or 1
                if type(args.item) ~= "number" or not whole(args.count) then error("auctionbuy needs item, the item's ID, and a whole count", 0) end
                local total, take = cheapest(args.item, args.count, true)
                if not total then return "purchase-failed" end
                takeUnits(take)
                return "bought"
            end,
        })
    end
    -- The test placed new lists: they are the house now.
    function M.placed()
        M.closed()
        if srv.on then srv.world.house, srv.mine.quote = nil, nil end
    end
    -- A cancelled quote buys nothing, also when its answer is still on the way.
    function M.cancelQuote()
        srv.mine.quote = nil
        if market().quoting then market().quoting.cancelled = true end
    end
    function M.queried(all)
        market().nextQuery = srv.clock() + NEXT_MESSAGE
        if all then srv.mine.nextFullScan = srv.clock() + FULL_SCAN_WAIT end
    end
    return M
end
