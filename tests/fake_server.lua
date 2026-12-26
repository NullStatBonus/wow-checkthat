-- The shared offline server (#1137): requests, rules, replies, delays and failures, on the virtual clock. The rules come from the plain-word
-- sheets in tools/server-rules, never from the source of an emulator. "The server did it" and "the client heard of it" are two steps: the
-- server keeps its own stock, and what it owes the client waits in a list until the reply arrives. So a reply can be late, lost or overtaken,
-- and money and items are neither lost nor doubled.
-- Without the `server` option of a test only the old queue of delayedServer works, as before.
-- st.server.world outlives a reload or a new login (the runner hands it to the next client): stock, waiting plans, limits and the log.
return function(st)
    local srv = { on = false, steps = {}, owed = {}, flows = {} }
    st.serverQueue = st.serverQueue or {}
    -- A change that the older models send: at once, or with delayedServer when the test settles.
    function srv.change(fn)
        if st.delayedServer then st.serverQueue[#st.serverQueue + 1] = fn else fn() end
    end
    -- One step after a delay. It runs from the clock, or earlier when the test settles. Two steps due together keep their order.
    local function at(delay, fn)
        st.seq = st.seq + 1
        local step = { due = st.now + delay, seq = st.seq }
        function step.run()
            for i, s in ipairs(srv.steps) do
                if s == step then
                    table.remove(srv.steps, i)
                    return fn()
                end
            end
        end
        srv.steps[#srv.steps + 1] = step
        st.queue[#st.queue + 1] = { due = step.due, seq = step.seq, fn = step.run, every = delay, frame = st.frameNo }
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
        return ran
    end

    local function number(v) return type(v) == "number" and v >= 0 and v < math.huge end
    -- The same seed gives the same delays on every computer.
    local function latency()
        local delay, world = srv.delay, srv.world
        if type(delay) == "number" then return delay end
        world.seed = (world.seed * 16807) % 2147483647
        return delay[1] + (delay[2] - delay[1]) * world.seed / 2147483647
    end
    -- options: { delay = seconds or { least, most }, seed = n, limits = { [flow] = { count =, seconds = } } }
    function srv.start(options, world)
        local o = options == true and {} or options
        if type(o) ~= "table" then error("server is true or a table such as { delay = 0.1 }", 0) end
        for k in pairs(o) do
            if k ~= "delay" and k ~= "seed" and k ~= "limits" then error("server has an unknown key " .. tostring(k) .. " (delay, seed or limits)", 0) end
        end
        srv.delay = o.delay == nil and 0.1 or o.delay
        local range = type(srv.delay) == "table" and srv.delay
        if not number(srv.delay) and not (range and number(range[1]) and number(range[2]) and range[1] <= range[2]) then
            error("server.delay is seconds, or { least, most }", 0)
        end
        local seed = o.seed == nil and 1 or o.seed
        if type(seed) ~= "number" or seed % 1 ~= 0 or seed < 1 or seed >= 2147483647 then error("server.seed is a whole number from 1", 0) end
        srv.limits = o.limits == nil and {} or o.limits
        if type(srv.limits) ~= "table" then error("server.limits is a table such as { buy = { count = 1, seconds = 1 } }", 0) end
        for kind, limit in pairs(srv.limits) do
            if not srv.flows[kind] then error("server.limits names no flow: " .. tostring(kind), 0) end
            if type(limit) ~= "table" or not number(limit.count) or not number(limit.seconds) then
                error("server.limits." .. kind .. " is { count = n, seconds = n }", 0)
            end
        end
        srv.world = world or {}
        local w = srv.world
        w.seed, w.log, w.planned, w.sentAt, w.stock = w.seed or seed, w.log or {}, w.planned or {}, w.sentAt or {}, w.stock or {}
        srv.on = true
    end

    -- A flow is { api = the client function, failures = { name = true }, handle(args, forced), other(args) }. handle runs on the server. It
    -- returns the name of the result and what the client does when the reply arrives.
    local function flow(kind)
        if not srv.on then error("set the server option of the test first, such as server = true", 0) end
        local f = srv.flows[kind]
        if not f then error("the offline server has no flow " .. tostring(kind), 0) end
        return f
    end
    -- For the next request of this kind: { fail = name }, { drop = true } or { delay = seconds }. Plans wait in line, one for each request.
    function srv.plan(kind, plan)
        local f = flow(kind)
        if type(plan) ~= "table" then error("a plan is a table such as { drop = true }", 0) end
        for k in pairs(plan) do
            if k ~= "fail" and k ~= "drop" and k ~= "delay" then error("a plan has an unknown key " .. tostring(k) .. " (fail, drop or delay)", 0) end
        end
        if plan.fail ~= nil and not f.failures[plan.fail] then
            local names = {}
            for name in pairs(f.failures) do names[#names + 1] = name end
            table.sort(names)
            error(("%s cannot fail with %s. Use one of: %s"):format(kind, tostring(plan.fail), table.concat(names, ", ")), 0)
        end
        if plan.drop ~= nil and type(plan.drop) ~= "boolean" then error("a plan's drop is true or false", 0) end
        if plan.delay ~= nil and not number(plan.delay) then error("a plan's delay is seconds", 0) end
        local planned = srv.world.planned
        planned[kind] = planned[kind] or {}
        table.insert(planned[kind], { fail = plan.fail, drop = plan.drop, delay = plan.delay })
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
    function srv.send(kind, args, shown)
        local f = flow(kind)
        local plan = srv.world.planned[kind] and table.remove(srv.world.planned[kind], 1) or {}
        local row = { kind = kind, by = "player", args = shown, sent = st.now, state = "sent", source = "server rules" }
        table.insert(srv.world.log, row)
        if st.onChosen then st.onChosen(f.api, "server rules") end -- the answer comes from a rule, not from a recording
        if limited(kind) then row.result, row.state = "over-limit", "ignored" return end
        local half = (plan.delay or latency()) / 2
        at(half, function()
            local reply
            row.result, reply = f.handle(args, plan.fail)
            row.handled, row.state = st.now, "handled"
            if plan.drop then row.state = "lost" return end
            at(half, function()
                row.heard, row.state = st.now, "heard"
                if reply then reply() end
            end)
        end)
    end
    -- Another player's request. It reaches the server at once. The player's own client hears nothing of it.
    function srv.act(who, kind, args)
        if type(who) ~= "string" or who == "" then error("name the other player", 0) end
        local f = flow(kind)
        if not f.other then error("another player cannot " .. kind, 0) end
        local result = f.other(args or {})
        table.insert(srv.world.log, { kind = kind, by = who, args = args, sent = st.now, handled = st.now, state = "handled", result = result, source = "server rules" })
        return result
    end
    -- What the server did and the client does not show yet. pay() changes the client and returns false when it has no room for the change now.
    function srv.owe(debt) srv.owed[#srv.owed + 1] = debt end
    function srv.settleDebt(debt)
        for i, d in ipairs(srv.owed) do
            if d == debt then
                if debt.pay() == false then return false end
                table.remove(srv.owed, i)
                return true
            end
        end
        return true
    end
    -- A reload or a new login: requests on their way still reach the server. Then the client reads the true state, with no event.
    function srv.sync()
        if not srv.on then return end
        local fire = st.fireEvent
        st.fireEvent = nil
        local ok, err = pcall(function()
            st.settleServer()
            for _, debt in ipairs({ unpack(srv.owed) }) do srv.settleDebt(debt) end
        end)
        st.fireEvent = fire
        if not ok then error(err, 0) end
    end
    return srv
end
