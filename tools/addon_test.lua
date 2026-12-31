-- The Lua side of ct test (#273): runs one test file of an addon against one TOC. Each test is a fresh load of the addon in the
-- fake client at the default offline level (Runner.DEFAULT), with one hook step that calls the test function with ctx (docs/addon-tests.md).
--
--   luajit tools/addon_test.lua JOB.json
--   JOB: { "toc": path, "file": path, "out": path, "client": "era"|"forever"?, "interface": n?, "addon": name?, "testDir": path?, "name": text?,
--          "recordings": folder? }
--
-- Writes { "format": 1, "file", "interface", "tests": [ { "name", "ok", "detail" } ], "nilReads": [names], "leftOut": n, "error"?,
-- "emptyCalls": [ { "name", "count", "args"? } ], "warnings": [text] } to JOB.out, so
-- what the test file writes to stdout stays its own, and exits 1 when a test fails or the file cannot run. The test file runs with the
-- user's permissions, as a hooks file does.
local here = arg[0]:match("^(.*)[/\\]tools[/\\][^/\\]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local Json = jns.Json
local Runner = dofile(here .. "/tools/entry_runner.lua")

local f = assert(io.open(arg[1], "r"))
local job = assert(Json.Decode(f:read("*a")))
f:close()
if job.surfaces then
    dofile(here .. "/tests/surface_data.lua").install(job.surfaces, here, { job.client })
end
package.loaded["checkthat.staticSnapshot"] = job.staticSnapshot
package.loaded["checkthat.bundledSnapshot"] = job.bundledSnapshot

local OPTIONS = { mocks = true, savedVariables = true, checkThat = true, clients = true, uncachedItems = true, character = true, perCharacter = true,
    level = true, state = true, failOnError = true, predicts = true, delayedServer = true, scenario = true, optionalDeps = true, savedVariablesFile = true, server = true, secrets = true, clientState = true }
local CLIENTS = { era = true, forever = true }
local LOAD_ORDER = { early = true, late = true, missing = true, installed = true } -- when CheckThat's global is there (docs/addon-tests.md)
local tests = {}
-- savedVariablesFile: each file is read once, so tests that name it agree even when it changes during the run.
local SavedFile = dofile(here .. "/tools/saved_file.lua")
local savedFiles = {}
local function readSaved(name, path)
    if type(path) ~= "string" or path == "" then error(("ct.test %q: savedVariablesFile is a path, or { account = path, character = path }"):format(name), 3) end
    if savedFiles[path] then return savedFiles[path] end
    local full = path
    if not (path:match("^[/\\]") or path:match("^%a:")) then full = (job.file:match("^(.*)[/\\][^/\\]*$") or ".") .. "/" .. path end -- beside the test file
    local h, why, code = io.open(full, "rb")
    if not h and code == 2 then -- ENOENT: any other error is reported
        -- The file is gone and its .bak copy is there: Forever loads the copy and Era starts without saved data (measured, #1086).
        local copy = io.open(full .. ".bak", "rb")
        if copy and job.client == "forever" then h = copy
        elseif copy then
            copy:close()
            savedFiles[path] = { vars = {}, text = "" }
            return savedFiles[path]
        end
    end
    if not h then error(("ct.test %q: savedVariablesFile: %s"):format(name, tostring(why)), 3) end
    local text = h:read("*a")
    h:close()
    local vars, bad = SavedFile.read(text)
    -- A file that is not valid Lua loads nothing, also when a good .bak copy is there (measured, #1086, both clients). The text is only
    -- compiled as source, never run. A file that compiles holds something the game never writes, such as code: that is refused.
    if not vars and loadstring(text, "=saved", "t") then error(("ct.test %q: savedVariablesFile %s, %s. The game never writes such a file."):format(name, path, bad), 3) end
    savedFiles[path] = { vars = vars or {}, text = text, damaged = not vars and (path .. ", " .. bad) or nil }
    return savedFiles[path]
end
-- The test file's `...`: fields are only added, never removed or changed in meaning.
-- client and interface say which client this run of the file is for, so a file can pick its mocks before it registers tests.
local ct = { API = 11, client = job.client, interface = job.interface } -- 11: server and ctx.server, secrets and ctx.secretAnswers, clientState; 10: savedVariablesFile, ctx.quit, ctx.crash and ctx.savedText; 9: optional ctx.capture; 8: castResult; 7: scenario, delayedServer, ctx.settle, behavioral coverage; 6: ctx behavioral primitives; 5: predicts option; 4: failOnError; 3: ctx.character/state; 2: ctx.addonSent/level
local serverProblem = assert(loadfile(here .. "/tests/fake_server.lua"))().problem
function ct.test(name, options, fn)
    if fn == nil then fn, options = options, nil end
    if type(name) ~= "string" or name == "" then error("ct.test: the first value is the test's name", 2) end
    if type(fn) ~= "function" then error(("ct.test %q: the last value is the test function"):format(name), 2) end
    if options ~= nil and type(options) ~= "table" then error(("ct.test %q: the options are a table"):format(name), 2) end
    for k in pairs(options or {}) do
        if not OPTIONS[k] then error(("ct.test %q: unknown option %s (mocks, savedVariables, checkThat, clients, uncachedItems, character, perCharacter, level, state, failOnError, predicts, delayedServer, scenario, savedVariablesFile, server, secrets or clientState)"):format(name, tostring(k)), 2) end
    end
    local order = (options or {}).checkThat
    if type(order) == "table" then -- { api = n }: CheckThat's API as an older version had it (#339)
        local api, bad = order.api, false
        for k in pairs(order) do if k ~= "api" then bad = true end end
        if bad or type(api) ~= "number" or api < 1 or api % 1 ~= 0 then
            error(("ct.test %q: checkThat = { api = n } takes only api, a whole number from 1"):format(name), 2)
        end
    elseif order ~= nil and not LOAD_ORDER[order] then
        error(("ct.test %q: checkThat is \"early\", \"late\", \"missing\", \"installed\" or { api = n }, got %s"):format(name, tostring(order)), 2)
    end
    local lvl = (options or {}).level -- the offline level of this test, when it is not the default
    if lvl ~= nil and (type(lvl) ~= "number" or lvl % 1 ~= 0 or lvl < 7 or lvl > Runner.LEVEL) then
        error(("ct.test %q: level is a whole number from 7 to %d"):format(name, Runner.LEVEL), 2)
    end
    local clients = (options or {}).clients
    if clients ~= nil then
        local bad = type(clients) ~= "table" or #clients == 0
        if not bad then -- a list with no gaps: every key 1 to #clients, each a client
            for i = 1, #clients do if not CLIENTS[clients[i]] then bad = true end end
            for k in pairs(clients) do if type(k) ~= "number" or k < 1 or k > #clients or k % 1 ~= 0 then bad = true end end
        end
        if bad then error(("ct.test %q: clients is a list of \"era\" and \"forever\""):format(name), 2) end
    end
    local foe = (options or {}).failOnError
    if foe ~= nil and type(foe) ~= "boolean" then
        error(("ct.test %q: failOnError is true or false"):format(name), 2)
    end
    local preds = (options or {}).predicts
    if preds ~= nil then
        local bad = type(preds) ~= "table" or #preds == 0
        if not bad then
            for i = 1, #preds do if type(preds[i]) ~= "string" or preds[i] == "" then bad = true end end
            for k in pairs(preds) do if type(k) ~= "number" or k < 1 or k > #preds or k % 1 ~= 0 then bad = true end end
        end
        if bad then error(("ct.test %q: predicts is a list of step ids"):format(name), 2) end
    end
    local ds = (options or {}).delayedServer
    if ds ~= nil and type(ds) ~= "boolean" then
        error(("ct.test %q: delayedServer is true or false"):format(name), 2)
    end
    local server = (options or {}).server
    local serverErr = server ~= nil and serverProblem(server)
    if serverErr then error(("ct.test %q: %s"):format(name, serverErr), 2) end
    local secrets = (options or {}).secrets
    if secrets ~= nil and type(secrets) ~= "boolean" then error(("ct.test %q: secrets is true or false"):format(name), 2) end
    if secrets and (lvl or job.level or Runner.DEFAULT) < 9 then error(("ct.test %q: secrets needs offline level 9"):format(name), 2) end
    local areas = (options or {}).clientState
    if areas ~= nil and type(areas) ~= "table" then error(("ct.test %q: clientState is a table of ctx.state areas, such as { gameRules = { ... } }"):format(name), 2) end
    for _, k in ipairs({ "incomingChat", "incomingAddon", "incomingReportResult" }) do
        if areas and areas[k] ~= nil then error(("ct.test %q: clientState fires no events, so it cannot take %s. Use ctx.state in the test"):format(name, k), 2) end
    end
    if areas and (lvl or job.level or Runner.DEFAULT) < 9 then error(("ct.test %q: clientState needs offline level 9"):format(name), 2) end
    local sc = (options or {}).scenario
    if sc ~= nil and (type(sc) ~= "string" or sc == "") then
        error(("ct.test %q: scenario is a non-empty string"):format(name), 2)
    end
    local od = (options or {}).optionalDeps
    if od ~= nil and type(od) ~= "boolean" then
        error(("ct.test %q: optionalDeps is true or false"):format(name), 2)
    end
    local from, files = (options or {}).savedVariablesFile, nil
    if from ~= nil then
        if options.savedVariables ~= nil then error(("ct.test %q: use savedVariables or savedVariablesFile, not both"):format(name), 2) end
        if (lvl or job.level or Runner.DEFAULT) < 9 then error(("ct.test %q: savedVariablesFile needs offline level 9"):format(name), 2) end
        if type(from) ~= "table" then from = { account = from } end
        for k in pairs(from) do if k ~= "account" and k ~= "character" then error(("ct.test %q: savedVariablesFile takes account and character, got %s"):format(name, tostring(k)), 2) end end
        files = { account = from.account ~= nil and readSaved(name, from.account) or nil, character = from.character ~= nil and readSaved(name, from.character) or nil }
        if not next(files) then error(("ct.test %q: savedVariablesFile is a path, or { account = path, character = path }"):format(name), 2) end
    end
    tests[#tests + 1] = { name = name, options = options or {}, fn = fn, savedFiles = files, level = lvl or job.level or Runner.DEFAULT }
end

local out = { format = 1, file = job.file, tests = {}, nilReads = {}, emptyCalls = {}, handledErrors = {}, guessedKeys = {}, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {}, touched = {}, warnings = {}, skippedScenarios = {}, leftOut = 0 } -- leftOut: tests whose clients leave this client out
if job.checkScenarios or job.trackMeasurements then out.measuredCalls = {} end
local trace
if job.gapTrace then
    out.gapTrace = {}
    trace = { wanted = job.gapTrace, rows = out.gapTrace, seen = {} }
end
-- Keep the existing file totals, including calls from tests with no scenario.
local function scenarioCalls(calls, run)
    local evidence = {}
    for _, key in ipairs({ "mockAnswers", "measuredCalls" }) do
        for api, counts in pairs(calls[key]) do
            local totals = out[key][api] or {}
            out[key][api] = totals
            for kind, count in pairs(counts) do totals[kind] = (totals[kind] or 0) + count end
            evidence[key] = calls[key]
        end
    end
    local function add(key, name)
        local names = evidence[key] or {}
        evidence[key] = names
        names[#names + 1] = name
    end
    for api in pairs(calls.windowAnswers) do out.windowAnswers[api] = true end
    for api in pairs(calls.chosenDefaults) do
        out.chosenDefaults[api] = true
        add("chosenDefaults", api)
    end
    if run then
        for _, e in ipairs(run.emptyCalls or {}) do
            add(e.uiSourceError and "uiSourceErrors" or e.defaulted and "typedDefaults" or "unmodeledStubs", e.name)
        end
        for _, name in ipairs(run.guessedKeys or {}) do add("guessedKeys", name) end
        for _, name in ipairs(run.nilReads or {}) do
            if not run.freshSavedReads[name] and not (run.absenceEvidence and run.absenceEvidence[name]) then add("nilReads", name) end
        end
        for name, proved in pairs(run.absenceEvidence or {}) do
            if not proved then add("unverifiedAbsences", name) end
        end
    end
    if next(evidence) then return evidence end
end
local function finish(code)
    local of = assert(io.open(job.out, "w"))
    of:write(Json.Encode(out), "\n")
    of:close()
    os.exit(code)
end
-- require("helper") finds the addon's tests/helper.lua.
if job.testDir then package.path = job.testDir .. "/?.lua;" .. package.path end

local chunk, lerr = loadfile(job.file)
if not chunk then out.error = "the test file cannot be loaded: " .. tostring(lerr); finish(1) end
-- Bind the observer only during a test. Keep the native chunk as a fallback.
local callbacks = { busy = false } -- set from the start: the first call in a test would look like changed state
local source = assert(io.open(job.file, "rb"))
local text = source:read("*a")
source:close()
local factory = dofile(here .. "/tools/lua51_check.lua").guardTestCalls(text, "@" .. job.file)
if factory then
    chunk = factory(function(fn, field, kind)
        local receiver = fn
        if kind == "method" then fn = receiver[field] end
        if fn == nil and kind == "method" then error(("attempt to call method '%s' (a nil value)"):format(tostring(field)), 2) end
        -- The observer calls type and other globals. A test can replace one with its own function, whose calls come back here (#1225).
        if callbacks.observe and not callbacks.busy then
            callbacks.busy = true
            local fine, seen = pcall(callbacks.observe, fn, field, kind)
            callbacks.busy = false
            if not fine then error(seen, 0) end
            fn = seen
        end
        if kind == "method" then return function(...) return fn(receiver, ...) end end
        return fn
    end)
end
-- What the test file makes at its top level (globals, modules it requires) is shared by its tests, so a change to it counts.
local present, made = { [_G] = {}, [package.loaded] = {} }, {}
for from, names in pairs(present) do for name in pairs(from) do names[name] = true end end
-- What a test can change besides that: the fields of ct and of the host's libraries that a run does not put back.
local HOSTED, given = { ct, io, os, debug, package, rawget(_G, "jit") }, {}
local metas, metaOf = {}, debug.getmetatable -- a local: the fake client hides debug while state() runs in a load
for i, t in ipairs(HOSTED) do given[i], metas[i] = {}, metaOf(t) or false; for name, value in next, t do given[i][name] = value end end
local reseed, seeded = math.randomseed, false
math.randomseed = function(...) seeded = true; return reseed(...) end
local ok, err = pcall(chunk, ct)
math.randomseed = reseed
for from, names in pairs(present) do
    for name, value in pairs(from) do if not names[name] then made[#made + 1] = value end end
end
if not ok then out.error = "the test file raised " .. tostring(err); finish(1) end
if #tests == 0 then out.error = "the test file registers no test (ct.test)"; finish(1) end

-- The level is set when the test registers. Level 10 reads only the folder that tools/ct.py checked, never a variable.
local function pinnedSource(t)
    if t.level < 10 then return job.uiSource end
    return job.pinnedSource or false
end
local function selected(t)
    local forClient = not (t.options.clients and job.client)
    for _, client in ipairs(t.options.clients or {}) do if client == job.client then forClient = true end end
    return forClient and (not job.name or t.name == job.name or (not job.exactName and t.name:find(job.name, 1, true) ~= nil))
end
-- Level 10 needs Blizzard's own UI code (#1129). tools/ct.py finds it and starts this file again, or stops the run.
if not job.pinnedSource then
    for _, t in ipairs(tests) do
        if selected(t) and t.level >= 10 and t.level <= Runner.LEVEL then
            out.needsUiSource, out.error = true, Runner.needsSource(job.client, t.level)
            finish(1)
        end
    end
end

-- Collecting after a test does the collector's work at the cheapest time, so let it start later while a test runs.
collectgarbage("setpause", 300)
local HEAP_KB = 200 * 1024
local seen, failed, empty, warned, seenHandled, seenGuessed = {}, false, {}, {}, {}, {}
local expected, notLoaded = {}, {}
local Fork = dofile(here .. "/tools/fork_tests.lua")
local SKIP, roots = { [ct] = true, [_G] = true, [callbacks] = true }, {}
for i, t in ipairs(tests) do roots[2 * i - 1], roots[2 * i] = t.fn, t.options end
for _, value in ipairs(made) do roots[#roots + 1] = value end
local function state(files)
    -- What the file or a test added or replaced there counts with all it holds.
    local all, changes = { unpack(roots) }, {}
    for i, t in ipairs(HOSTED) do
        local meta = metaOf(t) or false
        if meta ~= metas[i] then changes[#changes + 1] = { i, "", meta } end
        for name, value in next, t do if given[i][name] ~= value then changes[#changes + 1] = { i, name, value } end end
        for name in next, given[i] do if rawget(t, name) == nil then changes[#changes + 1] = { i, name } end end
    end
    table.sort(changes, function(a, b) return a[1] < b[1] or a[1] == b[1] and tostring(a[2]) < tostring(b[2]) end)
    all[#all + 1] = changes
    return Fork.fingerprint(all, SKIP, files)
end
-- Tests with equal options share one load where that cannot change a result. CT_FORK=0 loads the addon for each test. CT_FORK=1 also shares in
-- a file that uses something the state check cannot see, such as a coroutine (#1257).
local share, fresh = Fork.available and os.getenv("CT_FORK") ~= "0", nil
Fork.strict = os.getenv("CT_FORK") ~= "1"
if share and Fork.strict and seeded then share, fresh = false, "it sets the random numbers" end
if share and Fork.strict then
    local files = { ["@" .. job.file] = true }
    if not state(files) then share, fresh = false, "its state cannot be compared" end
    for name in pairs(files) do
        local path = share and name:match("^@(.*)$")
        -- The file's own code and its helpers, not these tools.
        if path and path:sub(1, #here + 7) ~= here .. "/tools/" and path:sub(1, #here + 7) ~= here .. "/tests/" then
            local f = io.open(path, "rb")
            local why = f and Fork.hidden(f:read("*a")) or not f and "a helper that cannot be read"
            if f then f:close() end
            if why then share, fresh = false, "it uses " .. why end
        end
    end
end
-- The random numbers start again for each load (1) and each test (2), so a test finds the same ones alone and in a shared load. A file that
-- sets them itself keeps its own.
local function seed(from) if not seeded then reseed(from or 2) end end
-- The harness loads these on first use (string.buffer only with CT_DECODED). Loaded later than now, they would look like modules that a test loaded.
if share then for _, name in ipairs({ "jit.util", "string.buffer" }) do pcall(require, name) end end
-- ct test --timing: counts only, never a name from a test or the game. Each process adds the work that it did itself, so a load that a
-- group shares counts once. A copy that crashed adds nothing.
local timing, open = job.timing and { loads = 0, reloads = 0, frames = 0, kept = 0, stale = 0, discarded = 0, reasons = {} }, io.open
if job.limit then Fork.TIMEOUT = job.limit end
-- ct.py stops this file when no new line comes for job.limit seconds. A "+" before the name: a copy of the process works, which ends itself at the limit.
local function progress(t, copy)
    local f = open(job.out .. ".progress", "ab")
    if f then f:write(copy and "+" or "-", (t.name:gsub("[\r\n]", " ")), "\n"); f:close() end
end
if timing then timing.fresh = fresh end
out.timing = timing
local function handOver()
    local f = open(job.out .. ".timing", "ab")
    if f then f:write(timing.loads, " ", timing.reloads, " ", timing.frames, "\n"); f:close() end
    timing.loads, timing.reloads, timing.frames = 0, 0, 0
end
local function collect(group, done, broken)
    local f, kept, reason = open(job.out .. ".timing", "rb"), 0, nil
    for _ in pairs(done) do kept = kept + 1 end
    if f then
        for loads, reloads, frames in f:read("*a"):gmatch("(%d+) (%d+) (%d+)\n") do
            timing.loads, timing.reloads, timing.frames = timing.loads + loads, timing.reloads + reloads, timing.frames + frames
        end
        f:close()
        os.remove(job.out .. ".timing")
    end
    if broken then reason = "a copy did not finish" elseif not f then reason = "the addon did not load" elseif kept < #group then reason = "a test left state behind" end
    if reason then timing.discarded, timing.reasons[reason] = timing.discarded + 1, (timing.reasons[reason] or 0) + 1 end
end
local CARRIED = { "ok", "level", "steps", "interface", "build", "uiSourceProviders", "uiSourceNotLoaded", "nilReads", "freshSavedReads", "absenceEvidence", "emptyCalls",
    "handledErrors", "guessedKeys", "interactions", "warnings", "needsLevel10" }
local shared, alone, carries, changes = {}, {}, false, 0
-- A test left state behind, so the results of the later tests are stale. They share again from the new state. A file that does it again and again stops sharing.
local function changed()
    changes = changes + 1
    carries = changes >= 3
    for t, got in pairs(shared) do
        if not got.broken then
            if timing then timing.stale = timing.stale + 1 end
            shared[t] = nil
        end
    end
    alone = {}
end
-- Equal options give equal loads. A function is equal only to itself, and so is a table with a metatable or one that holds itself.
local ids, idCount = {}, 0
local function groupKey(v, above)
    if type(v) == "string" then return "string:" .. #v .. ":" .. v end -- the length keeps two fixtures from giving one key
    if type(v) == "number" then return ("%.17g"):format(v) end
    above = above or {}
    if type(v) == "boolean" then return tostring(v) end
    if type(v) ~= "table" or debug.getmetatable(v) or above[v] then
        if not ids[v] then idCount = idCount + 1; ids[v] = idCount end -- not tostring: a __tostring can give two of them one text
        return type(v) .. ":" .. ids[v]
    end
    above[v] = true
    local parts = {}
    for key, value in pairs(v) do parts[#parts + 1] = groupKey(key, above) .. "=" .. groupKey(value, above) end
    above[v] = nil
    table.sort(parts)
    return "{" .. table.concat(parts, "\1") .. "}"
end
-- The types of claim a test's source touches (#1084). Read from the text: a wrapper on a widget method would change the addon under test.
local CLAIMS = {}
local function claims(kind, prefix, names) for n in names:gmatch("%S+") do CLAIMS[#CLAIMS + 1] = { kind, prefix .. n .. "%s*%(" } end end
claims("layout", ":%s*", [[GetWidth GetHeight GetSize GetLeft GetRight GetTop GetBottom GetCenter GetRect GetScaledRect GetBoundsRect
    GetPoint GetPointByName GetStringWidth GetStringHeight GetUnboundedStringWidth GetWrappedWidth GetHitRectInsets IsMouseOver]])
claims("layout", "ctx%.", "moveCursor")
claims("drawing", ":%s*", [[GetTextColor GetShadowColor GetShadowOffset GetFont GetFontObject GetTexture GetAtlas GetTexCoord GetVertexColor
    GetBlendMode GetDrawLayer GetAlpha GetEffectiveAlpha GetBackdrop GetBackdropColor GetBackdropBorderColor GetStatusBarColor
    GetStatusBarTexture IsDesaturated]])
claims("events", "ctx%.", "fire advance settle combat")
claims("server", "ctx%.", "settle")
claims("server", "ctx%.server%.", "plan act log")
CLAIMS[#CLAIMS + 1] = { "server", "ctx%.state%s*%(%s*[^%s%)]" } -- ctx.state() only reads
local sources = {}
local function sourceLines(path)
    if not sources[path] then
        local lines, f = {}, io.open(path, "r")
        if f then for line in f:lines() do lines[#lines + 1] = (line:gsub("%-%-.*", "")) end; f:close() end
        sources[path] = lines
    end
    return sources[path]
end
local function touch(text)
    for _, c in ipairs(CLAIMS) do if text:find(c[2]) then out.touched[c[1]] = true end end
end
local sharedRead
local function touchTest(t)
    local info = debug.getinfo(t.fn, "S")
    touch(table.concat(sourceLines(info.source:sub(2)), "\n", info.linedefined, math.min(info.lastlinedefined, #sourceLines(info.source:sub(2)))))
    if sharedRead then return end
    sharedRead = true
    -- The rest of the test file holds the helpers. A test that did not run stays out.
    local inTest, rest = {}, {}
    for _, other in ipairs(tests) do
        local o = debug.getinfo(other.fn, "S")
        if o.source:sub(2) == job.file then for n = o.linedefined, o.lastlinedefined do inTest[n] = true end end
    end
    for n, line in ipairs(sourceLines(job.file)) do if not inTest[n] then rest[#rest + 1] = line end end
    touch(table.concat(rest, "\n"))
end
local function addCounts(into, from)
    for key, value in pairs(from) do
        if type(value) == "table" then into[key] = into[key] or {}; addCounts(into[key], value)
        elseif type(value) == "number" then into[key] = (into[key] or 0) + value
        else into[key] = value end
    end
end
for index, t in ipairs(tests) do
    local forClient = true -- a test with clients runs only on those clients
    if t.options.clients and job.client then
        forClient = false
        for i = 1, #t.options.clients do if t.options.clients[i] == job.client then forClient = true end end
    end
    local named = not job.name or t.name == job.name or (not job.exactName and t.name:find(job.name, 1, true))
    if named and not forClient then out.leftOut = out.leftOut + 1 end
    if job.checkScenarios and t.options.scenario and not (forClient and named) then
        out.skippedScenarios[#out.skippedScenarios + 1] = t.options.scenario
        if forClient then
            -- A name filter skips execution, not this client's scenario registration.
            out.format = math.max(out.format, 2)
            out.filteredScenarios = out.filteredScenarios or {}
            out.filteredScenarios[#out.filteredScenarios + 1] = t.options.scenario
        end
    end
    if forClient and named then
        local spec = { toc = job.toc, uiHelpers = job.uiHelpers, level = t.level, mocks = t.options.mocks, savedVariables = t.options.savedVariables, savedFiles = t.savedFiles,
            uncachedItems = t.options.uncachedItems, state = t.options.state, clientState = t.options.clientState, character = t.options.character, perCharacter = t.options.perCharacter,
            delayedServer = t.options.delayedServer, server = t.options.server, secrets = t.options.secrets, recordings = job.recordings, steps = { { hook = "test" } } }
        local foe = t.options.failOnError
        if job.forceErrors then foe = true elseif foe == nil then foe = job.failOnError end
        if foe ~= nil then foe = foe and true or false end -- unset stays unset: level 10 has its own default (#1154)
        local optDeps = t.options.optionalDeps
        if optDeps == nil then optDeps = job.optionalDeps end
        if optDeps == nil then optDeps = true end
        local checks = job.checkScenarios and t.options.scenario and {}
        spec.absenceRules = checks and job.absenceRules and job.absenceRules[t.options.scenario]
        local sequence = job.eventSequences and job.eventSequences[t.options.scenario]
        local matched = sequence and {}
        local calls = checks and { measuredCalls = {}, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {} } or out
        local review = job.checkpoints and job.checkpoints[t.options.scenario]
        local observer = review and dofile(here .. "/tools/plan_observer.lua")(here, review)
        local visual = job.visual and (not job.visual.verify or review) and assert(loadfile(here .. "/tools/visual/capture.lua"))(here, Json, job.visual, t.name, review, t.options.scenario)
        local options = { visual = visual, prepare = visual and visual.prepare, uiSource = pinnedSource(t), eventSequence = sequence, matchedEvents = matched, checks = checks, measuredCalls = calls.measuredCalls, chosenDefaults = calls.chosenDefaults, windowAnswers = calls.windowAnswers, mockAnswers = calls.mockAnswers, root = here, hooks = { test = t.fn }, hooksFile = job.file, testDir = job.testDir,
            interface = job.interface, addonName = job.addon, checkThat = t.options.checkThat or "early", observer = observer,
            testCallbacks = callbacks, gapTrace = trace, testName = t.name, failOnError = foe, forceErrors = job.forceErrors, optionalDeps = optDeps, cacheToc = true, timing = timing or nil, forkPoint = seed, pauseGC = true }
        local plain = share and not (checks or observer or visual or trace or sequence)
        local rok, r
        if plain and not shared[t] and not carries and not alone[t] then
            -- The tests from here on with these options share one load.
            local key, group = groupKey(t.options), {}
            for j = index, #tests do
                -- A test whose copy crashed has its result: a second run could pass and hide that.
                if selected(tests[j]) and not shared[tests[j]] and groupKey(tests[j].options) == key then group[#group + 1] = tests[j] end
            end
            if #group > 1 then
                local own = { chosenDefaults = {}, windowAnswers = {}, mockAnswers = {}, measuredCalls = calls.measuredCalls and {} }
                for k, v in pairs(own) do options[k] = v end
                progress(t, true)
                local done, broken, why, printed, errors = Fork.run(group, job.out .. ".fork", function(forkPoint)
                    options.forkPoint = function() if timing then handOver() end; forkPoint(); seed() end
                    seed(1)
                    if timing then timing.loads, timing.reloads, timing.frames = 0, 0, 0 end -- this process has its own count
                    local fine, got = pcall(Runner.run, spec, options)
                    local kept = { ran = fine, problem = not fine and tostring(got) or nil, calls = own, r = {} }
                    if fine then for _, k in ipairs(CARRIED) do kept.r[k] = got[k] end end
                    if timing and fine then handOver() end
                    return kept
                end, function(test) progress(test, true); options.hooks.test, options.testName = test.fn, test.name end, state)
                for test, result in pairs(done) do shared[test] = result end
                if timing then collect(group, done, broken) end
                -- The first test without a result left state behind. Another copy would only find that again.
                if not broken then for _, test in ipairs(group) do if not shared[test] then alone[test] = true; break end end end
                -- A second run could pass and hide the crash.
                if broken then shared[broken] = { ran = false, problem = "the copy of the process that ran this test did not finish: " .. why, calls = {}, printed = printed, errors = errors, broken = true } end
                for k in pairs(own) do options[k] = calls[k] end
                options.forkPoint = seed
            end
        end
        -- State that changed since makes a shared result stale, but never a crash: that test does not run again (#1264).
        if shared[t] then
            local got = shared[t]
            if timing and not got.broken then timing.kept = timing.kept + 1 end
            rok, r = got.ran, got.ran and got.r or got.problem
            for k, v in pairs(got.calls) do addCounts(calls[k], v) end
            io.write(got.printed)
            io.stderr:write(got.errors)
            shared[t] = nil
        else
            -- A test that leaves state for later ones has to run here.
            local watch = share and not carries
            local before = watch and state()
            progress(t)
            seed(1)
            rok, r = pcall(Runner.run, spec, options)
            if watch and (not before or state() ~= before) then changed()
            elseif alone[t] then carries = true end -- the shared load gave no result for another reason, such as an addon that does not load
        end
        local res = { name = t.name, ok = false, matchedEvents = matched }
        if checks then
            res.fidelity = scenarioCalls(calls, rok and r)
            if res.fidelity then out.format = 3 end
        end
        if t.options.predicts then res.predicts = t.options.predicts end
        if t.options.scenario then res.scenario, res.checks = t.options.scenario, checks end
        if not rok then
            res.detail = "the runner failed: " .. tostring(r)
        else
            out.interface = out.interface or r.interface
            out.build = out.build or r.build
            if r.level >= 10 then out.pinnedCode = true end -- the level that ran, not the one the test asked for
            if (job.uiSource or (job.sourceScenarios and job.sourceScenarios[t.options.scenario])) and not r.uiSourceProviders then
                out.uiSourceProviders = 0
            elseif not r.uiSourceProviders then
                out.withoutUiSource = true
            else
                out.uiSourceProviders = math.min(out.uiSourceProviders or r.uiSourceProviders, r.uiSourceProviders)
            end
            for _, id in ipairs(r.uiSourceNotLoaded or {}) do
                out.uiSourceNotLoaded = out.uiSourceNotLoaded or {}
                if not notLoaded[id] then notLoaded[id] = true; table.insert(out.uiSourceNotLoaded, id) end
            end
            for _, n in ipairs(r.nilReads or {}) do
                seen[n] = seen[n] ~= false and r.freshSavedReads[n] == true
                if r.absenceEvidence and r.absenceEvidence[n] then
                    res.expectedAbsent = res.expectedAbsent or {}
                    res.expectedAbsent[n] = spec.absenceRules[n].check
                    expected[n] = expected[n] ~= false
                else
                    expected[n] = false
                end
            end
            for _, e in ipairs(r.emptyCalls or {}) do
                if empty[e.name] then
                    empty[e.name].count = empty[e.name].count + e.count
                    if not e.defaulted then empty[e.name].defaulted = nil end
                else
                    empty[e.name] = { name = e.name, count = e.count, args = e.args, defaulted = e.defaulted }
                end
                if e.uiSourceError then
                    local row = empty[e.name]
                    row.uiSourceError, row.args, row.defaulted, row.at = true, nil, nil, row.at or e.at
                end
            end
            if job.forceErrors or t.options.failOnError ~= false then
                for _, e in ipairs(r.handledErrors or {}) do
                    local key = tostring(e.message) .. "\0" .. tostring(e.stack)
                    if not seenHandled[key] then
                        seenHandled[key] = true
                        local entry = { message = e.message, stack = e.stack }
                        if foe or e.failedTest then entry.failedTest = true end
                        out.handledErrors[#out.handledErrors + 1] = entry
                    elseif foe or e.failedTest then
                        for _, prev in ipairs(out.handledErrors) do
                            if prev.message == e.message and prev.stack == e.stack then prev.failedTest = true; break end
                        end
                    end
                end
            end
            for _, gk in ipairs(r.guessedKeys or {}) do seenGuessed[gk] = true end
            for _, name in ipairs(r.needsLevel10 or {}) do out.needsLevel10 = out.needsLevel10 or {}; out.needsLevel10[name] = true end
            res.interactions = r.interactions or 0
            for _, w in ipairs(r.warnings or {}) do if not warned[w] then warned[w] = true; out.warnings[#out.warnings + 1] = w end end
            res.ok = r.ok
            for _, s in ipairs(r.steps) do
                if not s.ok then
                    res.failedCheck = s.failedCheck
                    res.detail = (s.kind == "load" and "the addon did not load: " or "") .. tostring(s.detail)
                    break
                end
            end
        end
        if observer and res.ok then
            res.detail = observer.problem()
            res.ok = not res.detail
            if res.ok then
                res.observed = {}
                for i, card in ipairs(review.cards) do res.observed[i] = card.step.id end
            end
        end
        if not res.ok then failed = true end
        touchTest(t)
        out.tests[#out.tests + 1] = res
        -- A finished client is garbage. Collected here, the heap stays near one client however many tests the file holds.
        -- Compiled code holds the objects it was made for, a whole client among them, so it goes first (#1248).
        if collectgarbage("count") > HEAP_KB then
            if jit then jit.flush() end
            collectgarbage("collect")
        end
    end
end
out.freshSavedReads = seen
if job.absenceRules then out.expectedAbsent = expected; out.format = 4 end
for n in pairs(seen) do out.nilReads[#out.nilReads + 1] = n end
table.sort(out.nilReads)
for _, e in pairs(empty) do out.emptyCalls[#out.emptyCalls + 1] = e end
table.sort(out.emptyCalls, function(a, b) return a.name < b.name end)
for gk in pairs(seenGuessed) do out.guessedKeys[#out.guessedKeys + 1] = gk end
table.sort(out.guessedKeys)
finish(failed and 1 or 0)
