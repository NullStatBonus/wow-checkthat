-- The shared offline server (#1137): requests, rules, replies, delays and failures, on the virtual clock. The rules come from the plain-word
-- sheets in tools/server-rules. The logic of an emulator can guide a rule, but its code is never copied or translated. "The server did it" and "the client heard of it" are two steps: the
-- server keeps its own stock, and what it owes the client waits in a list until it arrives. The client's money and bags change in the order the server
-- handled the requests, so a reply can be late, lost or overtaken, and money and items are neither lost nor doubled.
-- What the client hears of an accepted request comes in a recorded order when there is one (tests/fake_orders.lua). Money, items, experience and the
-- quest log change in the frame of their own event. No recording shows what a function answers between two events of one frame.
-- Without the `server` option of a test only the old queue of delayedServer works, as before.
-- st.server.world outlives a reload or a new login (the runner hands it to the next client): stock, waiting plans, limits and the log.
local M = {}
local KINDS = { buy = true, sell = true, buyback = true, repair = true, train = true, bankslot = true, banktab = true, loot = true, questreward = true,
    hit = true, swing = true, offer = true, resurrect = true, healer = true, kill = true, cast = true, caststart = true, castend = true, interrupt = true, death = true, release = true, corpse = true, mailtake = true, maildelete = true, mailreturn = true, mailsend = true, questaccept = true, questabandon = true, taxi = true, gossip = true,
    auctionquery = true, auctionpost = true, auctionbid = true, auctioncancel = true, auctionquote = true, auctionbuy = true, auctionend = true,
    tradeask = true, tradeanswer = true, tradeoffer = true, tradeaccept = true, tradeclose = true,
    groupinvite = true, groupanswer = true, groupleave = true, groupremove = true, groupleader = true, groupassist = true, groupconvert = true, groupmove = true, grouploot = true, grouponline = true,
    groupready = true, groupreadyanswer = true, guildinvite = true, guildanswer = true, guildleave = true, guildremove = true, guildrank = true, guildleader = true, guilddisband = true,
    guildmotd = true, guildinfo = true, guildnote = true, guildranks = true, guildtakeover = true, guildroster = true, guildonline = true,
    chatsend = true, chataddon = true, chatjoin = true, chatleave = true, chatmod = true,
    finderlist = true, finderremove = true, finderend = true, findersearch = true, bgjoin = true, bginvite = true, bgexpire = true, bgenter = true, bgleave = true, bgexit = true,
    duelask = true, duelanswer = true, duelcancel = true, duelend = true, duelrange = true, summon = true, summonanswer = true, summonarrive = true }
local function number(v) return type(v) == "number" and v >= 0 and v < math.huge end
-- What is wrong with the server option of a test, or nil:
-- true, or { delay = seconds or { least, most }, seed = n, limits = { [flow] = { count =, seconds = } } }
function M.problem(o)
    if o == true then return nil end
    if type(o) ~= "table" then return "server is true or a table such as { delay = 0.1 }" end
    for k in pairs(o) do
        if k ~= "delay" and k ~= "seed" and k ~= "limits" then return "server has an unknown key " .. tostring(k) .. " (delay, seed or limits)" end
    end
    local range = type(o.delay) == "table" and o.delay
    if o.delay ~= nil and not number(o.delay) and not (range and number(range[1]) and number(range[2]) and range[1] <= range[2]) then
        return "server.delay is seconds, or { least, most }"
    end
    if o.seed ~= nil and (type(o.seed) ~= "number" or o.seed % 1 ~= 0 or o.seed < 1 or o.seed >= 2147483647) then return "server.seed is a whole number from 1" end
    if o.limits ~= nil and type(o.limits) ~= "table" then return "server.limits is a table such as { buy = { count = 1, seconds = 1 } }" end
    for kind, limit in pairs(o.limits or {}) do
        if not KINDS[kind] then return "server.limits names no flow: " .. tostring(kind) end
        if type(limit) ~= "table" or not number(limit.count) or not number(limit.seconds) then
            return "server.limits." .. kind .. " is { count = n, seconds = n }"
        end
    end
end
function M.new(st, client, orders)
    local srv = { on = false, steps = {}, owed = {}, flows = {} }
    st.serverQueue = st.serverQueue or {}
    -- A change that the older models send: at once, or with delayedServer when the test settles.
    function srv.change(fn)
        local function run() srv.catchUp(); fn() end
        if st.delayedServer then st.serverQueue[#st.serverQueue + 1] = run else run() end
    end
    -- When a test settles, the clock stands still and the steps run early. What a step starts still counts from the time of that step.
    local function now() return math.max(st.now, srv.time or 0) end
    -- One step at a time of the clock. It runs from the clock, or earlier when the test settles. Two steps due together keep their order.
    local function at(due, fn)
        st.seq = st.seq + 1
        local step = { due = due, seq = st.seq }
        -- A little early, so a wait of exactly the delay hears the reply. No frame number: a delay of 0 runs in the same frame.
        local timer = { due = due - 1e-6, seq = st.seq, every = 0 }
        function step.run()
            for i, s in ipairs(srv.steps) do if s == step then table.remove(srv.steps, i) break end end
            for i, t in ipairs(st.queue) do if t == timer then table.remove(st.queue, i) break end end
            local time = srv.time
            srv.time = due
            local ok, err = pcall(fn)
            srv.time = time
            if not ok then error(err, 0) end
        end
        timer.fn = step.run
        srv.steps[#srv.steps + 1] = step
        st.queue[#st.queue + 1] = timer
    end
    -- clockOnly: only the old queue; the steps of the server wait for the clock.
    function st.settleServer(clockOnly)
        local ran = 0
        while #st.serverQueue > 0 do
            table.remove(st.serverQueue, 1)()
            ran = ran + 1
        end
        while not clockOnly and #srv.steps > 0 do
            if ran >= 10000 then error("the offline server does not settle: each reply sends a new request", 0) end
            local first = srv.steps[1]
            for _, s in ipairs(srv.steps) do if s.due < first.due or s.due == first.due and s.seq < first.seq then first = s end end
            first.run()
            ran = ran + 1
        end
        srv.retry()
        return ran
    end

    -- The same seed gives the same delays on every computer.
    local function latency()
        local delay, world = srv.delay, srv.world
        if type(delay) == "number" then return delay end
        world.seed = (world.seed * 16807) % 2147483647
        return delay[1] + (delay[2] - delay[1]) * world.seed / 2147483647
    end
    -- options were checked by M.problem. who names the character, for what the server still owes it after a reload.
    function srv.start(options, world, who)
        local o = options == true and {} or options
        srv.delay, srv.limits, srv.world = o.delay or 0.1, o.limits or {}, world
        world.seed, world.log, world.planned, world.sentAt = world.seed or o.seed or 1, world.log or {}, world.planned or {}, world.sentAt or {}
        world.stock, world.owed = world.stock or {}, world.owed or {}
        world.owed[who] = world.owed[who] or {}
        world.mine = world.mine or {}
        world.mine[who] = world.mine[who] or {} -- what the server keeps for this character alone, such as its last deaths
        srv.lines = {}
        srv.owed, srv.mine, srv.clock, srv.who, srv.on = world.owed[who], world.mine[who], now, who, true
        for _, f in pairs(srv.flows) do if f.start then f.start() end end
        world.loggedOut = nil
    end

    -- A flow is { failures = { name = true }, handle(args, forced), other(args), start() }. handle runs on the server. It returns the name of
    -- the result and what the client does when the reply arrives.
    local function flow(kind)
        if not srv.on then error("set the server option of the test first, such as server = true", 0) end
        local f = srv.flows[kind]
        if not f then error("the offline server has no flow " .. tostring(kind), 0) end
        return f
    end
    -- A flow of one player: { failures, check(p), stage(v, p), accepted(p), commit(p), done = name, dead = name }, and what the client says:
    -- unlock(p), replied(p), say(p), announce(p), events(p), shown(p), failed(p, result). unlock tells its events one by one, before all others.
    -- fleeting(p) is true for a line of chat: when its reply is lost, nothing is left of it.
    -- at is the event that tells of commit. parts = { { event =, commit(p), events(p) } } are changes with an event of their own.
    -- stage decides once, on the server, against what the player has then. It makes the change on a view and returns the reason when it cannot.
    -- The view records what was taken and given, and that same record reaches the client later. So nothing the player does before the reply can
    -- undo an accepted request. stage and accepted keep in p what commit needs. commit changes what is not a slot, money or a currency.
    -- It runs before any event. dead is the result for a dead player.
    function srv.define(kind, flow)
        local function call(name, ...) if flow[name] then return flow[name](...) end end
        srv.flows[kind] = flow
        function flow.handle(p, forced)
            local world, v = srv.world, srv.truth()
            local before = v.money
            v.did = { spent = {}, took = {}, gave = {} }
            local player = st.character.state().player
            local dead = flow.dead and (player.dead or player.ghost) and flow.dead or nil
            local result = forced or dead or call("check", p) or flow.stage(v, p)
            if result then
                call("refused", p, result, forced ~= nil) -- what a refusal changes on the server, planned by a test or not
                local known = world.accepted or 0
                return result, function()
                    call("replied", p)
                    srv.catchUp(known) -- the answer of the server brings the true state too
                    call("failed", p, result)
                end
            end
            v.did.money, p.gave = v.money - before, v.did.gave
            p.accepted, world.accepted = true, (world.accepted or 0) + 1
            local debt = { flow = flow, kind = kind, p = p, effect = v.did, number = world.accepted }
            call("accepted", p)
            srv.owe(debt)
            return flow.done or "done", function()
                call("unlock", p)
                call("replied", p)
                call("say", p)
                srv.catchUp(debt.number)
                call("shown", p)
            end, debt
        end
    end
    -- The recorded orders of a flow on this client: { { name =, from =, build =, kind =, events = } }. The first one is the default.
    function srv.orders(kind)
        flow(kind)
        local list = {}
        for i, o in ipairs(orders.orders[client][kind] or {}) do
            local source = orders.sources[o.from]
            list[i] = { name = o.name, from = source.at, build = source.build, kind = source.kind, asked = o.asked, events = o.events,
                frames = source.frames, state = orders.visibility.evidence }
        end
        return list
    end
    local function order(kind, name)
        for i, o in ipairs(orders.orders[client][kind] or {}) do if o.name == name or not name and i == 1 then return o end end
    end
    local function say(event) if st.fireEvent then st.fireEvent(event) end end
    -- Splits what the server owes for one request by the frame that tells the client of it: money with PLAYER_MONEY, items with BAG_UPDATE, the
    -- parts of the flow with their own event, and the rest with flow.at. Until then the client's functions give the old answer.
    local function split(debt, frames)
        local f, effect, parts = debt.flow, debt.effect, {}
        local function part(event, kind, some, does)
            local e = { money = some.money or 0, took = some.took or {}, gave = some.gave or {}, spent = some.spent or {} }
            parts[#parts + 1] = { kind = kind, flow = does, p = debt.p, number = debt.number, effect = e, frame = orders.frameOf(client, frames, event) }
        end
        part(f.at, debt.kind, { spent = effect.spent }, { commit = f.commit })
        for _, x in ipairs(f.parts or {}) do part(type(x.event) == "function" and x.event(debt.p) or x.event, "part", {}, x) end
        if effect.money ~= 0 then part("PLAYER_MONEY", "part", { money = effect.money }, {}) end
        if #effect.took + #effect.gave > 0 then part("BAG_UPDATE", "part", { took = effect.took, gave = effect.gave }, {}) end
        for i, d in ipairs(srv.owed) do
            if d == debt then
                table.remove(srv.owed, i)
                for n, x in ipairs(parts) do table.insert(srv.owed, i + n - 1, x) end
                break
            end
        end
        return parts
    end
    -- An accepted request reaches the client in a recorded order, frame by frame. Before the events of a frame its part of the change is made.
    local function deliver(recorded, debt)
        local f, p, start = debt.flow, debt.p, now()
        local function call(name) if f[name] then f[name](p) end end
        local frames = orders.parse(recorded.events)
        local parts, last = split(debt, frames), orders.frameOf(client, frames, f.at)
        local function run(i)
            local fire, heard = st.fireEvent, {}
            if not fire then return end -- the client is closing: srv.sync brings the state
            if i > last and f.over and f.over(p) then return end
            if i == 1 then call("unlock") end
            st.fireEvent = function(...) heard[#heard + 1] = { inside = srv.kit.inside(), n = select("#", ...), ... } end
            local ok, err = pcall(function()
                if i == 1 then
                    call("replied")
                    call("say")
                    srv.catchUp(debt.number - 1)
                end
                for _, part in ipairs(parts) do
                    if part.frame == i then
                        part.frame = nil
                        if not part.done then part.done = srv.applyDebt(part) end
                    end
                end
                srv.forget()
                if i == 1 then call("announce"); call("events") end
                if i == last then call("shown") end
            end)
            st.fireEvent = fire
            if not ok then error(err, 0) end
            orders.add(client, frames, i, heard, recorded.asked)
            local before
            for _, step in ipairs(frames[i]) do
                local sent = step.sent or step.added and before and { { event = { step.event, n = 1 } } } or {}
                before = #sent > 0
                local count, tell = 0, st.fireEvent
                if not tell then return end
                -- A stock window can answer the event with the same event. The recording counts that one as a repeat too.
                local function counted(event, ...)
                    if event == step.event then count = count + 1 end
                    return tell(event, ...)
                end
                st.fireEvent = counted
                local fine, problem = pcall(function()
                    for n, x in ipairs(sent) do
                        x.event.done = true
                        local function send() counted(unpack(x.event, 1, x.event.n)) end
                        if not x.again or count < n then if x.event.inside then x.event.inside(send) else send() end end
                    end
                end)
                if st.fireEvent == counted then st.fireEvent = tell end
                if not fine then error(problem, 0) end
            end
        end
        for i = 2, #frames do at(start + frames[i].at / 1000, function() run(i) end) end
        run(1)
    end
    -- For the next request of this kind: { fail = name }, { drop = true }, { delay = seconds } or { order = name of a recorded order }.
    -- Plans wait in line, one for each request.
    function srv.plan(kind, plan)
        local f = flow(kind)
        if type(plan) ~= "table" then error("a plan is a table such as { drop = true }", 0) end
        for k in pairs(plan) do
            if k ~= "fail" and k ~= "drop" and k ~= "delay" and k ~= "order" then
                error("a plan has an unknown key " .. tostring(k) .. " (fail, drop, delay or order)", 0)
            end
        end
        if plan.fail ~= nil and not f.failures[plan.fail] then
            local names = {}
            for name in pairs(f.failures) do names[#names + 1] = name end
            table.sort(names)
            error(("%s cannot fail with %s. Use one of: %s"):format(kind, tostring(plan.fail), table.concat(names, ", ")), 0)
        end
        if plan.drop ~= nil and type(plan.drop) ~= "boolean" then error("a plan's drop is true or false", 0) end
        if plan.delay ~= nil and not number(plan.delay) then error("a plan's delay is seconds", 0) end
        if plan.order ~= nil and not (type(plan.order) == "string" and order(kind, plan.order)) then
            local names = {}
            for i, o in ipairs(srv.orders(kind)) do names[i] = o.name end
            error(("%s has no recorded order %s on %s. Use one of: %s"):format(kind, tostring(plan.order), client, #names > 0 and table.concat(names, ", ") or "none"), 0)
        end
        if kind == "auctionquery" and st.auctionUsed then st.auctionUsed(true) end -- the test is about the answer
        local planned = srv.world.planned
        planned[kind] = planned[kind] or {}
        table.insert(planned[kind], { fail = plan.fail, drop = plan.drop, delay = plan.delay, order = plan.order })
    end
    local function limited(kind)
        local limit = srv.limits[kind]
        if not limit then return false end
        local times = srv.world.sentAt[kind] or {}
        srv.world.sentAt[kind] = times
        while times[1] and times[1] <= st.now - limit.seconds do table.remove(times, 1) end
        if #times >= limit.count then return true end
        times[#times + 1] = st.now
        return false
    end
    -- shown is what the log says of the request. The log keeps "the server did it" (handled) apart from "the client heard of it" (heard).
    -- direct: another player asked. The server decides at once, and the client hears of it after half the delay. Returns the result then.
    function srv.send(kind, args, shown, by, direct)
        local f = flow(kind)
        if srv.onUse and not (args and args.window) then srv.onUse(kind) end
        local plan = srv.world.planned[kind] and table.remove(srv.world.planned[kind], 1) or {}
        local row = { kind = kind, by = by or "player", args = shown, sent = st.now, state = "sent", source = "server rules" }
        table.insert(srv.world.log, row)
        if by == nil and limited(kind) then row.result, row.state = "over-limit", "ignored" return end
        local wait = f.wait and f.wait(args) -- a time that the server knows, such as a cast time
        local delay = plan.delay or latency()
        -- Work of the server itself is done after its own wait. The client hears of it later, as of any reply.
        local handled = now() + (wait or delay / 2)
        local due = direct and now() + (plan.delay or delay / 2) or wait and handled + delay / 2 or now() + delay
        -- The requests and the answers of one line keep their order, as on one connection.
        local line = f.line and (srv.lines[f.line] or { handled = 0, heard = 0 })
        if line then
            srv.lines[f.line] = line
            if not direct and line.handled > handled then due, handled = due + line.handled - handled, line.handled end
            if not direct then line.handled, line.owner = handled, args end
        end
        local recorded = order(kind, plan.order or f.order and f.order(args))
        args.asked = recorded ~= nil and recorded.asked ~= nil -- the client already told what it tells at the request
        local function work()
            local reply, debt
            row.result, reply, debt = f.handle(args, plan.fail)
            row.handled, row.state = st.now, "handled"
            if line and line.owner == args then line.handled = 0 end -- ctx.settle() does not wait for the clock
            if plan.drop then
                row.state = "lost"
                if debt and f.fleeting and f.fleeting(args) then debt.done = true end -- it changed nothing, so no later answer brings it
                return
            end
            if line then
                -- The next answer waits for the last frame of this one.
                due = math.max(due, line.heard)
                local frames = recorded and debt and not (f.plain and f.plain(args)) and orders.parse(recorded.events) or {}
                local last = due + (#frames > 1 and frames[#frames].at + 1 or 0) / 1000
                line.heard = last
                at(last, function() if line.heard == last then line.heard = 0 end end)
            end
            at(due, function()
                row.heard, row.state = st.now, "heard"
                if not reply then return end
                -- A debt that is done came with another answer. Then the client heard of it already.
                if not recorded or not debt or f.plain and f.plain(args) or debt.done or debt.charged or not st.fireEvent then return reply() end
                row.order, row.orderFrom = recorded.name, orders.sources[recorded.from].kind .. " " .. orders.sources[recorded.from].build
                deliver(recorded, debt)
            end)
        end
        if direct then work() return row.result end
        at(handled, work)
        -- After the request is on its way: a callback can send the next one.
        for event, times in (recorded and recorded.asked or ""):gmatch("([%u_]+)%*?(%d*)") do
            for _ = 1, tonumber(times) or 1 do say(event) end
        end
    end
    -- What the server starts by itself, such as a death. ctx.server.plan can plan it like a request.
    function srv.happen(kind, args)
        local f = flow(kind)
        if not f.world then
            local names = {}
            for name, x in pairs(srv.flows) do if x.world then names[#names + 1] = name end end
            table.sort(names)
            error(kind .. " starts with the player. The server alone starts: " .. table.concat(names, ", "), 0)
        end
        args = f.world(args or {})
        local shown = {}
        for k, v in pairs(args) do shown[k] = v end
        srv.send(kind, args, shown, "server")
    end
    -- Another player's request. It reaches the server at once. The player's own client hears nothing of it.
    function srv.act(who, kind, args)
        if type(who) ~= "string" or who == "" then error("name the other player", 0) end
        local f = flow(kind)
        if not f.other and not f.direct then error("another player cannot " .. kind, 0) end
        if srv.onUse then srv.onUse(kind) end
        if args ~= nil and type(args) ~= "table" then error("the request is a table such as { item = 42 }", 0) end
        local shown = {}
        for k, v in pairs(args or {}) do shown[k] = v end
        if f.direct then return f.direct(shown, who) end
        local result = f.other(shown)
        table.insert(srv.world.log, { kind = kind, by = who, args = shown, sent = st.now, handled = st.now, state = "handled", result = result, source = "server rules" })
        return result
    end
    -- What the server did and the client does not show yet, in the order the server handled it. apply() shows it and returns false when
    -- something of it still waits, such as an item without room.
    function srv.owe(debt) srv.owed[#srv.owed + 1] = debt end
    -- Shows what the server did, up to one accepted request or all of it. The older models call it first: their answer brings the true state too.
    function srv.catchUp(last)
        if not srv.on or srv.staging then return end
        for _, debt in ipairs({ unpack(srv.owed) }) do
            if last and debt.number > last then break end
            -- A part that waits for its frame comes with that frame, unless the older models need the true state now.
            if not debt.done and not (last and debt.frame) then debt.done = srv.applyDebt(debt) end
        end
        srv.forget()
    end
    function srv.forget() for i = #srv.owed, 1, -1 do if srv.owed[i].done then table.remove(srv.owed, i) end end end
    -- An item that found no room waits until there is some.
    function srv.retry()
        if not srv.on then return end
        for _, debt in ipairs({ unpack(srv.owed) }) do
            if debt.charged and not debt.done then debt.done = srv.applyDebt(debt) end
        end
        srv.forget()
    end
    -- fn with no event: the client is closing, or a test sets the character.
    function srv.quietly(fn)
        local fire = st.fireEvent
        st.fireEvent = nil
        local ok, err = pcall(fn)
        st.fireEvent = fire
        if not ok then error(err, 0) end
    end
    -- A reload, a logout or a crash: requests on their way still reach the server. Then the client reads the true state.
    function srv.sync()
        if not srv.on then return end
        srv.quietly(function()
            if st.adoptMeetings then st.adoptMeetings() end -- what the test set or took away since the last request
            st.settleServer()
            srv.catchUp()
        end)
    end
    return srv
end
return M
