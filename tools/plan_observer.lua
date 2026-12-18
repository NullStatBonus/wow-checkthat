-- Observe the real scenario at named checks. Never drive the addon or write its logs.
return function(root, review)
    local ns = {}
    for _, name in ipairs({ "Plan", "Pattern", "Evidence", "Entries", "Facts" }) do
        assert(loadfile(root .. "/CheckThat/Model/" .. name .. ".lua"))("CheckThat", ns)
    end
    local plan, cards = review.plan, review.cards
    assert(loadfile(root .. "/CheckThat/Core/Adapter.lua"))("CheckThat", ns)
    local env, lines = ns.Adapter.Env(), {}
    env.CheckThatDB = { global = { facts = lines } }
    local source, offset, run, baseline
    local windows, seen = {}, {}
    local caps, index, calls, labels = {}, 1, {}, {}
    local commands, reloads = {}, 0
    local failure
    for i, card in ipairs(cards) do labels[card.check] = i end

    local function openNext()
        while cards[index] do
            local step = cards[index].step
            if not step.background and not step.async then
                windows[index] = ns.Evidence.Snapshot(plan, env, step, baseline)
                return
            end
            index = index + 1
        end
    end

    -- ctx.reload creates a fresh Facts list. Keep earlier lines in the observer's own run.
    local function collect(facts)
        if facts ~= source then source, offset = facts, 0 end
        for i = offset + 1, #facts do lines[#lines + 1] = facts[i] end
        offset = #facts
    end
    local function start(facts, current)
        if run or current.addon ~= plan.addon then
            failure = "expected one run for " .. plan.addon
            return
        end
        source, offset, run = facts, #facts, current
        baseline = ns.Evidence.RunSnapshot(plan, env)
        for i, card in ipairs(cards) do
            if card.step.background then windows[i] = ns.Evidence.Snapshot(plan, env, card.step, baseline) end
        end
        openNext()
    end
    local function entry(addon, name, args, result)
        -- Format the observed return tuple exactly once, without calling the entry again.
        ns.Entries.Register(addon, name, function() return unpack(result, 2, result.n) end)
        calls[#calls + 1] = { addon = addon, entry = name, args = args,
            outcome = ns.Entries.Outcome({ addon = addon, entry = name }) }
    end
    local function matches(call, actual)
        local args = call.args or {}
        if actual.addon ~= call.addon or actual.entry ~= call.entry or #args ~= actual.args.n then return false end
        for i, arg in ipairs(args) do if actual.args[i] ~= arg then return false end end
        return true
    end
    local function check(label, facts, current, strict)
        if not labels[label] or failure then return end
        local i = labels[label]
        local step, snapshots = cards[i].step, windows[i]
        local passive = step.async or step.background
        local prefix = step.id .. ": "
        failure = prefix .. "missing, repeated or out-of-order scenario check"
        if seen[i] or (not passive and index ~= i) then return end
        if not run or current ~= run then failure = prefix .. "expected an active addon run"; return end
        collect(facts)
        if step.reload == "after_action" and reloads ~= 1 then
            failure = prefix .. "expected one reload"
            return
        end
        if not passive then
            local action = step.action
            local expected = action.kind == "copy-slash" and { action.text } or action.commands or {}
            local pos = 1
            for _, line in ipairs(expected) do
                for _, name in ipairs(plan.commands or {}) do
                    if (line:match("^%S+") or ""):lower() == name:lower() then
                        if commands[pos] ~= line then failure = prefix .. "expected command " .. line; return end
                        pos = pos + 1
                    end
                end
            end
        end
        if step.call then
            local found
            for _, call in ipairs(calls) do
                if matches(step.call, call) then
                    if found then failure = prefix .. "ambiguous entry call"; return end
                    found = call
                end
            end
            if not found then failure = prefix .. "missing entry call " .. step.call.entry; return end
            ns.Facts.Bind(lines, function() return 0 end, function() return true end)
            if not ns.Facts.Report(found.addon, "entry." .. found.entry, found.outcome) then return end
        end
        for i, a in ipairs(step.assertions or {}) do
            if not a.diagnostic then
                -- Strict mode independently rejects any handled error across all loads.
                -- It can cover a quiet run-wide error check, never a positive error claim.
                local log = (plan.logs or {})[a.source]
                local quiet = strict and a.kind == "log" and a.absent and a.scope == "run"
                    and log and log.global == "CheckThatDB" and log.path == "global.errors"
                local status = quiet and "pass" or ns.Evidence.Check(a, snapshots, plan, env, false, caps)
                if status ~= "pass" then
                    failure = prefix .. "actual assertion " .. i .. " " .. status
                    return
                end
                if a.capture then caps[a.capture] = ns.Evidence.Captured(a, snapshots, plan, env) end
            end
        end
        failure, seen[i] = nil, true
        if passive then return end
        index, calls = index + 1, {}
        commands, reloads = {}, 0
        openNext()
    end
    local function problem()
        if failure then return failure end
        for i, card in ipairs(cards) do
            if not seen[i] then return card.step.id .. ": scenario never reached " .. card.check end
        end
    end
    return { start = start, check = check, entry = entry, problem = problem,
        entries = function(entries) ns.Entries.GetSnapshot = entries.GetSnapshot end,
        command = function(line) commands[#commands + 1] = line end,
        reload = function(facts) collect(facts); reloads = reloads + 1 end }
end
