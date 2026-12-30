-- Shared by tests/test_level9_*.lua: the runner, the fixtures and the helpers that more than one area uses.
-- Call it as dofile("tests/level9_helpers.lua")(test, T, H, finish) after loading the harness; end a file with W.finish().
return function(test, T, H, finish)
local Runner = dofile("tools/entry_runner.lua")
local FAKE_MEASURED = dofile("tests/fake_measured.lua") -- the entry runner hides dofile after the first run

-- The tests read their own fixtures, not the committed real data: the real measured values and the real recordings (atlases, spell flags,
-- traits, item classes, widget readings) would replace what a test sets up. A test that checks the real data opts in with withRealData.
local NO_MEASURED = "tests/fixtures/measured-values-none.json"
package.loaded["checkthat.measuredValuesFile"] = NO_MEASURED
package.loaded["checkthat.recordedBundled"] = false
-- Load outside the addon sandbox. Keep observations independent of the simulator's providers.
local candidateLog = os.getenv("CT_CALIBRATION_LOG")
local foreverBuildOrder = { ["1.60.1.71309"] = 1, ["1.60.1.71346"] = 2, ["1.60.1.71427"] = 3, ["1.60.1.71542"] = 4, ["1.60.1.71619"] = 5 }
local json = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
local function decode(file, open)
    local f = assert((open or io.open)(file, "rb"), "missing measurement: " .. file)
    local text = f:read("*a")
    f:close()
    return assert(json.Json.Decode(text))
end
local function inventory(client)
    return decode("tests/fixtures/CTProbe/" .. client .. "-inventory.json")
end
local function calibration(path)
    local source = "tools/clients/measured-gaps.json"
    local preview = (not path or path == source) and not candidateLog and package.loaded["checkthat.preview"]
    local log = not path and (candidateLog or preview)
    local batch = preview and package.loaded["checkthat.previewBatch"]
    local open = io.open
    local dir = (not path or path == source) and os.getenv("CT_CALIBRATION_DIR")
    local clients = not dir and decode(path or source).clients
    return function(st, id, replay)
        local surface = st.surface
        assert(id:match("^[A-Z]+%d+$"), "missing measurement: " .. id)
        if batch then
            if path then batch.companion = false else batch[id] = false end
        end
        local data = clients or decode(dir .. "/" .. id .. ".json", open)
        local client = assert(data[surface.client], "missing calibration client")
        local label = surface.client .. " " .. id
        -- An archived oracle still checks the new model, but earns no current evidence.
        local prior = surface.client == "forever" and (surface.build == "1.60.1.71542" or surface.build == "1.60.1.71619")
            and client.build == "1.60.1.71427"
        -- The parallel runner splits the bundled file. External candidate directories still require an exact match.
        local archive = prior and (not dir or dir == package.loaded["checkthat.splitCalibration"]) and (not path or path == source)
        if preview then
            local era = surface.client == "era" and client.build and client.build == surface.build
            local forever = surface.client == "forever" and foreverBuildOrder[surface.build]
                and (foreverBuildOrder[client.build] or 0) >= foreverBuildOrder[surface.build]
            assert(dir and (era or forever or prior), label .. " unsupported preview")
        else
            assert(archive or client.build and client.build == surface.build, label .. " calibration build mismatch")
        end
        local rows = assert(client.gaps[id], label .. " missing measurement")
        local selected, newest = {}, 0
        for key, reading in pairs(rows) do
            local build = reading.sourceBuild or client.build
            if preview then assert(reading.sourceBuild == client.build, label .. " stale preview") end
            local rank = build == client.build and math.huge or foreverBuildOrder[build]
            if build ~= client.build then
                assert((not path or path == source) and surface.client == "forever" and rank
                    and rank < (foreverBuildOrder[client.build] or 0), label .. " observation build mismatch")
            end
            if rank > newest then
                selected, newest = {}, rank
            end
            if rank == newest then selected[key] = reading end
        end
        -- Replay the newest available cohort when a candidate or single reading needs an isolated build.
        -- W13 compares one frame tree. Separate complete archives from the current census.
        if log or (not path and (not replay or id == "W13")) then rows = selected end
        local key = next(rows)
        assert(key and (replay or not next(rows, key)), label .. " needs one unambiguous measurement")
        local observed = false
        for profile, reading in pairs(rows) do
            if reading.v ~= nil then
                observed = true
                if replay then replay(reading.v, reading.sourceBuild or client.build, profile) end
            else
                local secret = id == "U4" and surface.client == "forever" and type(reading.err) == "string"
                    and reading.err:find("secret number value", 1, true)
                local overflow = id == "M5" and surface.client == "era"
                    and reading.err == "integer overflow attempting to store 2147483648"
                assert(secret or overflow, label .. " missing observation")
            end
        end
        assert(observed, label .. " missing observation")
        if batch then
            if not path then batch[id] = true end
        elseif log and not archive and newest == math.huge then
            local file = assert(open(log, "a"))
            assert(file:write(preview and "preview " or "", label, "\n"))
            assert(file:close())
        end
        if not replay then return rows[key].v, rows[key].sourceBuild or client.build, key end
    end
end

-- Load trusted probe code before the runner hides loadfile. Only synthetic inputs
-- enter these readers, so compare the unredacted values in memory.
local function probeReaders(...)
    local files = { assert(loadfile("tools/ctprobe/CTProbe/Gaps.lua")) }
    for _, suffix in ipairs({ ... }) do
        local module = suffix == "AtlasNames" and suffix or "Gaps" .. suffix
        files[#files + 1] = assert(loadfile("tools/ctprobe/CTProbe/" .. module .. ".lua"))
    end
    return function()
        local ns = { say = function() end, pack = function(...) return { n = select("#", ...), ... } end,
            valueEncode = function(v) return v end }
        for _, file in ipairs(files) do file("CTProbe", ns) end
        return function(id, ...)
            local reader = ns.gaps.readers[id]
            return (reader.fn or reader.spec.read)(...)
        end
    end
end

local function withRealData(historical)
    if historical and not candidateLog then
        package.loaded["checkthat.historicalFixture"] = historical
        T.finally(function() package.loaded["checkthat.historicalFixture"] = nil end)
    end
    package.loaded["checkthat.measuredValuesFile"] = nil
    package.loaded["checkthat.recordedBundled"] = nil
    T.finally(function()
        package.loaded["checkthat.measuredValuesFile"] = NO_MEASURED
        package.loaded["checkthat.recordedBundled"] = false
    end)
end

local FX = "tests/fixtures/Level9/"
local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"
-- A loaded client that waits at its first step (a paused coroutine). Each test's function runs in a copy of the process that goes on from
-- there, so the client is built once and no test sees another. The ordinary path stays for a test that stubs something the client may
-- read, gives its own spec, or changes a local that it reads later. CT_FORK=0 turns this off.
local Fork = dofile("tools/fork_tests.lua")
local waiting, HELD = {}, 2 -- the newest clients: each holds its own memory
local forkFile, tmpname, remove = nil, os.tmpname, os.remove
local skip = { [_G] = true, [T] = true, [H] = true, [Runner] = true, [package] = true, [test] = true, [Fork] = true }
for _, lib in ipairs({ string, table, math, os, io, debug, coroutine, package.loaded }) do skip[lib] = true end
local function settings() return tostring(package.loaded["checkthat.measuredValuesFile"]) .. tostring(package.loaded["checkthat.recordedBundled"]) .. tostring(package.loaded["checkthat.historicalFixture"]) end
local fileSettings = settings()
local function held(level, toc)
    -- Clients that a warmed process built before this file: not for a file that set globals of its own.
    if H.warmGlobals then
        for k, v in next, H.warmGlobals do if rawget(_G, k) ~= v then waiting = {} end end
        for k in next, _G do if H.warmGlobals[k] == nil then waiting = {} end end
        H.warmGlobals = nil
    end
    local key = level .. "\0" .. toc .. "\0" .. settings()
    for i, c in ipairs(waiting) do
        if c.key == key then table.insert(waiting, 1, table.remove(waiting, i)); return c end
    end
    -- In the copy of one test: the parent builds this client too, for the tests that follow.
    if H.pool.child and settings() == fileSettings then H.pool.heldNow = { level = level, toc = toc } end
    local c = { key = key }
    local back = H.snapshot()
    local co = coroutine.create(function()
        return Runner.run({ toc = toc, level = level, steps = { { hook = "t" } } }, { hooks = { t = function(...) return c.fn(...) end },
            loaded = function(_, st) c.st = st end, forkPoint = function() c.enter = H.snapshot(); coroutine.yield(c) end })
    end)
    local ok, state = coroutine.resume(co)
    back(true)
    if not ok or state ~= c then c.failed = true else c.co = co end
    table.insert(waiting, 1, c)
    waiting[HELD + 1] = nil
    return c
end
H.forkHeld = held
local function forked(level, fn, toc, withClient)
    if not Fork.available or H.stubbed() or level < 9 then return nil end
    if not forkFile then forkFile = tmpname(); remove(forkFile) end -- on first use: a copy of a warmed process needs a name of its own
    local c = held(level, toc)
    if c.failed then return nil end
    local r, why, broken = Fork.call(function()
        local before = Fork.fingerprint({ fn }, skip)
        c.enter(true)
        c.fn = withClient and function(ctx) return fn(ctx, c.st) end or fn
        local ok, r = coroutine.resume(c.co)
        if H.unwind() then return nil end -- the ordinary run reports a cleanup that fails
        if ok and before and Fork.fingerprint({ fn }, skip) == before then return r end
    end, forkFile)
    if broken then error("the copy of the process that ran this function did not finish: " .. why, 0) end -- never run it again: it could pass
    return r
end
local function at(level, fn, toc, spec)
    local shared = spec == nil and forked(level, fn, toc or ERA)
    if shared then return shared, shared.steps[#shared.steps] end
    local s = { toc = toc or ERA, level = level, steps = { { hook = "t" } } }
    for k, v in pairs(spec or {}) do s[k] = v end
    local r = Runner.run(s, { hooks = { t = fn } })
    return r, r.steps[#r.steps]
end
local function ok(level, fn, toc, spec)
    local r, s = at(level, fn, toc, spec)
    T.ok(s and s.ok, tostring(s and s.detail))
    return s.detail, r
end
local BOTH = { { "era", ERA }, { "forever", FOREVER } }
-- both, helpers and helpers2 each describe a hook with its expected answer at level 9 and, for a change, at level 8, on both clients.
-- They only queue it: W.finish() runs every queued hook as a step of ONE run for each client and level (a client is built once, not
-- once for each hook), then registers the tests, with their own names, to compare each step with its expected answer. The hooks
-- share a client, so a hook that leaves a global the next one reads is described with solo = true and runs in a run of its own.
local queue = {}
local function queued(name, fn, expect, old, guard, solo)
    queue[#queue + 1] = { name = name, fn = fn, expect = expect, old = old, guard = guard, solo = solo }
end
local function stepsOf(level, toc, list, pick)
    local hooks, steps, index = {}, {}, {}
    for i, e in ipairs(list) do
        local fn = pick(e)
        if fn then hooks["h" .. i] = fn; steps[#steps + 1] = { hook = "h" .. i }; index[i] = #steps end
    end
    if #steps == 0 then return {}, index end
    local r = Runner.run({ toc = toc, level = level, steps = steps }, { hooks = hooks })
    local got = {}
    for _, s in ipairs(r.steps) do got[s.step] = s end
    return got, index
end
local function flush()
    local list = queue
    queue = {}
    local together, alone = {}, {}
    -- A part of a file (or a run by test name) runs only the hooks of the tests it reports.
    local mine = {}
    for i, e in ipairs(list) do if H.willRun(i, e.name) then mine[#mine + 1] = e end end
    for _, e in ipairs(mine) do if e.solo then alone[#alone + 1] = e else together[#together + 1] = e end end
    local found = {} -- found[entry][client index][level] = the step result
    local function record(set, ci, level, pick)
        local got, index = stepsOf(level, BOTH[ci][2], set, pick)
        for i, e in ipairs(set) do
            if index[i] then
                found[e] = found[e] or {}
                found[e][ci] = found[e][ci] or {}
                found[e][ci][level] = got[index[i]] or { ok = false, detail = "the step did not run" }
            end
        end
    end
    local function wrapped(e) return function() if not rawget(_G, e.guard) then return "missing" end return e.fn() end end
    for ci = 1, #BOTH do
        record(together, ci, 9, function(e) return e.guard and wrapped(e) or e.fn end)
        record(together, ci, 8, function(e) return e.old ~= nil and e.fn or nil end)
        for _, e in ipairs(alone) do
            record({ e }, ci, 9, function() return e.guard and wrapped(e) or e.fn end)
            record({ e }, ci, 8, function() return e.old ~= nil and e.fn or nil end)
        end
    end
    local function detail(e, ci, level)
        local s = found[e] and found[e][ci] and found[e][ci][level]
        T.ok(s and s.ok, tostring(s and s.detail))
        return s.detail
    end
    for _, e in ipairs(list) do
        test(e.name, function()
            local ran = 0
            for ci, c in ipairs(BOTH) do
                local got = detail(e, ci, 9)
                if not e.guard or got ~= "returned [missing]" then
                    ran = ran + 1
                    T.eq(got, e.expect, c[1])
                    if e.old ~= nil then T.eq(detail(e, ci, 8), e.old, c[1] .. " at level 8") end
                end
            end
            if e.guard then T.ok(ran > 0, "no client has " .. e.guard) end
        end)
    end
end
local function both(name, fn, expect, old, solo) queued(name, fn, expect, old, nil, solo) end
local helpers = both
local function helpers2(name, guard, fn, expect, old, solo) queued(name, fn, expect, old, guard, solo) end
local function finishAll() flush(); finish() end
local HB = { { "era", ERA }, { "forever", FOREVER } }
local HB = BOTH
local function handled(r) local n = {} for _, w in ipairs(r.warnings or {}) do if w:find("reached the error handler", 1, true) then n[#n + 1] = w end end return n end
local function snippet(body)
    local f = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
    f:Execute(body)
    return f, GetManagedEnvironment(f)
end
local function withMeasured(path)
    local old = package.loaded["checkthat.measuredValuesFile"]
    package.loaded["checkthat.measuredValuesFile"] = path
    T.finally(function() package.loaded["checkthat.measuredValuesFile"] = old end)
end
local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
local function watch(...) -- a frame that records the events it gets
    local got = {}
    local f = CreateFrame("Frame")
    for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
    f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
    return got
end
local function charError(spec, text)
    local _, s = at(9, function(ctx) ctx.character(spec) end, ERA)
    T.eq(s.ok, false)
    T.ok(tostring(s.detail):find(text, 1, true), tostring(s.detail))
end
local function withState(level, fn, toc, spec, uiSource)
    local st
    local r = spec == nil and uiSource == nil and forked(level, fn, toc or ERA, true) or Runner.run(spec and (function() local s = { toc = toc or ERA, level = level, steps = { { hook = "t" } } }; for k, v in pairs(spec) do s[k] = v end; return s end)()
        or { toc = toc or ERA, level = level, steps = { { hook = "t" } } }, { uiSource = uiSource, loaded = function(_, s) st = s end, hooks = { t = function(ctx) return fn(ctx, st) end } })
    local s = r.steps[#r.steps]
    T.ok(s and s.ok, tostring(s and s.detail))
    return s.detail, r
end
local REC = { recordings = "tests/fixtures/Level9Rec" }
local function tmpTree(files)
    local dir = os.tmpname()
    os.remove(dir)
    os.execute("mkdir -p " .. dir)
    for path, text in pairs(files) do
        local sub = path:match("^(.*)/[^/]*$")
        if sub then os.execute("mkdir -p " .. dir .. "/" .. sub) end
        local f = assert(io.open(dir .. "/" .. path, "w")); f:write(text); f:close()
    end
    return dir
end
local function final(fn, toc, spec) return withState(9, fn, toc, spec) end
-- W23 stores color channels as bytes, including colors taken from the UI palette.
local function widgetColor(r,g,b,a)
    local function channel(x) return math.floor(x * 255 + .5) / 255 end
    return {channel(r),channel(g),channel(b),a and channel(a)}
end
local api = { decode = decode, inventory = inventory, widgetColor = widgetColor, probeReaders = probeReaders, calibration = calibration, Runner = Runner, FAKE_MEASURED = FAKE_MEASURED, withRealData = withRealData, FX = FX, ERA = ERA, FOREVER = FOREVER, at = at, ok = ok,
    both = both, BOTH = BOTH, helpers = helpers, HB = HB, helpers2 = helpers2, finish = finishAll, handled = handled, snippet = snippet, withMeasured = withMeasured, J = J, watch = watch, charError = charError,
    withState = withState, REC = REC, tmpTree = tmpTree, final = final }
skip[api] = true -- the helpers hold the waiting clients: nothing a test changes
for _, v in pairs(api) do if type(v) == "function" then skip[v] = true end end
skip[H.pool] = true
H.forkTests = skip
return api
end
