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
local LIB_MODE, LIB_HERE, LIB_RUNNER = ...
local here = LIB_HERE or (arg and arg[0] and arg[0]:match("^(.*)[/\\]tools[/\\][^/\\]*$")) or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local Json = jns.Json
local Runner = LIB_RUNNER or dofile(here .. "/tools/entry_runner.lua")
local SavedFile = dofile(here .. "/tools/saved_file.lua")
local Lua51 = dofile(here .. "/tools/lua51_check.lua")
local serverProblem = assert(loadfile(here .. "/tests/fake_server.lua"))().problem
local Fork = dofile(here .. "/tools/fork_tests.lua")
Fork.strict = true
local jitOff = jit and jit.off

local OPTIONS = { mocks = true, savedVariables = true, checkThat = true, clients = true, uncachedItems = true, character = true, perCharacter = true,
    level = true, state = true, failOnError = true, predicts = true, delayedServer = true, scenario = true, optionalDeps = true, savedVariablesFile = true, server = true, secrets = true, clientState = true }
local CLIENTS = { era = true, forever = true }
local LOAD_ORDER = { early = true, late = true, missing = true, installed = true } -- when CheckThat's global is there (docs/addon-tests.md)
local CARRIED = { "ok", "level", "steps", "interface", "build", "uiSourceProviders", "uiSourceNotLoaded", "nilReads", "freshSavedReads", "absenceEvidence", "emptyCalls",
    "handledErrors", "guessedKeys", "interactions", "warnings", "needsLevel10" }
local HEAP_KB = 200 * 1024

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

local function addCounts(into, from)
    for key, value in pairs(from) do
        if type(value) == "table" then into[key] = into[key] or {}; addCounts(into[key], value)
        elseif type(value) == "number" then into[key] = (into[key] or 0) + value
        else into[key] = value end
    end
end

local function makeOut(job)
    local out = { format = 1, file = job.file, tests = {}, nilReads = {}, emptyCalls = {}, handledErrors = {}, guessedKeys = {}, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {}, touched = {}, warnings = {}, skippedScenarios = {}, leftOut = 0 }
    if job.checkScenarios or job.trackMeasurements then out.measuredCalls = {} end
    if job.gapTrace then out.gapTrace = {} end
    if job.timing then out.timing = { loads = 0, reloads = 0, frames = 0, kept = 0, stale = 0, discarded = 0, reasons = {} } end
    return out
end

local function scenarioCallsInto(out, calls, run)
    local evidence = {}
    for _, key in ipairs({ "mockAnswers", "measuredCalls" }) do
        if calls[key] then
            for api, counts in pairs(calls[key]) do
                out[key] = out[key] or {}
                local totals = out[key][api] or {}
                out[key][api] = totals
                for kind, count in pairs(counts) do totals[kind] = (totals[kind] or 0) + count end
                evidence[key] = calls[key]
            end
        end
    end
    local function add(key, name)
        local names = evidence[key] or {}
        evidence[key] = names
        names[#names + 1] = name
    end
    for api in pairs(calls.windowAnswers or {}) do out.windowAnswers[api] = true end
    for api in pairs(calls.chosenDefaults or {}) do
        out.chosenDefaults[api] = true
        add("chosenDefaults", api)
    end
    if run then
        for _, e in ipairs(run.emptyCalls or {}) do
            add(e.uiSourceError and "uiSourceErrors" or e.defaulted and "typedDefaults" or "unmodeledStubs", e.name)
        end
        for _, name in ipairs(run.guessedKeys or {}) do add("guessedKeys", name) end
        for _, name in ipairs(run.nilReads or {}) do
            if not (run.freshSavedReads and run.freshSavedReads[name]) and not (run.absenceEvidence and run.absenceEvidence[name]) then add("nilReads", name) end
        end
        for name, proved in pairs(run.absenceEvidence or {}) do
            if not proved then add("unverifiedAbsences", name) end
        end
    end
    if next(evidence) then return evidence end
end

local function loadJobFile(job)
    if job.cacheStamps then
        local bc = package.loaded["checkthat.binCache"] or dofile(here .. "/tools/bin_cache.lua")
        package.loaded["checkthat.binCache"] = bc
        bc.setStamps(job.cacheStamps)
    end
    if job.surfaces and not package.loaded["checkthat.surfacesInstalled:" .. tostring(job.client)] then
        dofile(here .. "/tests/surface_data.lua").install(job.surfaces, here, { job.client })
        package.loaded["checkthat.surfacesInstalled:" .. tostring(job.client)] = true
    end
    package.loaded["checkthat.staticSnapshot"] = job.staticSnapshot
    package.loaded["checkthat.bundledSnapshot"] = job.bundledSnapshot

    local tests = {}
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
        local lvl = (options or {}).level
        if lvl ~= nil and (type(lvl) ~= "number" or lvl % 1 ~= 0 or lvl < 7 or lvl > Runner.LEVEL) then
            error(("ct.test %q: level is a whole number from 7 to %d"):format(name, Runner.LEVEL), 2)
        end
        local clients = (options or {}).clients
        if clients ~= nil then
            local bad = type(clients) ~= "table" or #clients == 0
            if not bad then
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

    local out = makeOut(job)
    if job.testDir then
        package.path = job.testDir .. "/?.lua;" .. package.path
        if jitOff and package.loaders and package.loaders[2] and not package.loaded["checkthat.nojitLoaderInstalled"] then
            package.loaded["checkthat.nojitLoaderInstalled"] = true
            local origLoader = package.loaders[2]
            package.loaders[2] = function(modname)
                local res = origLoader(modname)
                if type(res) == "function" then jitOff(res, true) end
                return res
            end
        end
    end

    local chunk, lerr = loadfile(job.file)
    if not chunk then out.error = "the test file cannot be loaded: " .. tostring(lerr); return { out = out, error = true } end
    if jitOff then jitOff(chunk, true) end
    local callbacks = { busy = false }
    local source = assert(io.open(job.file, "rb"))
    local text = source:read("*a")
    source:close()
    local factory = Lua51.guardTestCalls(text, "@" .. job.file)
    if factory then
        if jitOff then jitOff(factory, true) end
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
    if not ok then out.error = "the test file raised " .. tostring(err); return { out = out, error = true } end
    if #tests == 0 then out.error = "the test file registers no test (ct.test)"; return { out = out, error = true } end

    local function selected(t)
        local forClient = not (t.options.clients and job.client)
        for _, client in ipairs(t.options.clients or {}) do if client == job.client then forClient = true end end
        return forClient and (not job.name or t.name == job.name or (not job.exactName and t.name:find(job.name, 1, true) ~= nil))
    end
    if not job.pinnedSource then
        for _, t in ipairs(tests) do
            if selected(t) and t.level >= 10 and t.level <= Runner.LEVEL then
                out.needsUiSource, out.error = true, Runner.needsSource(job.client, t.level)
                return { out = out, error = true, needsUiSource = true }
            end
        end
    end
    local SKIP, roots = { [ct] = true, [_G] = true, [callbacks] = true }, {}
    for i, t in ipairs(tests) do roots[2 * i - 1], roots[2 * i] = t.fn, t.options end
    for _, value in ipairs(made) do roots[#roots + 1] = value end
    -- What the tests share, as text, or nil when it holds something whose state cannot be read. files and isDead: see Fork.fingerprint.
    local function state(files, isDead)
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
        return Fork.fingerprint(all, SKIP, files, isDead)
    end
    -- Why the tests of this file cannot share a load, or nil. outside: see Fork.hidden. The second value is true when a word in the text is the
    -- reason, and nothing when a test can leave state that only the same process has.
    local function ordered(outside, isDead)
        if seeded then return "it sets the random numbers" end
        local files = { ["@" .. job.file] = true }
        if not state(files, isDead) then return "its state cannot be compared" end
        for name in pairs(files) do
            local path = name:match("^@(.*)$")
            -- The file's own code and its helpers, not these tools.
            if path and path:sub(1, #here + 7) ~= here .. "/tools/" and path:sub(1, #here + 7) ~= here .. "/tests/" then
                local f = io.open(path, "rb")
                local why = f and Fork.hidden(f:read("*a"), outside) or not f and "a helper that cannot be read"
                if f then f:close() end
                if why then return "it uses " .. why, true end
            end
        end
    end
    -- The random numbers start again for each load (1) and each test (2), so a test finds the same ones alone and in a shared load. A file that
    -- sets them itself keeps its own.
    local function seed(from) if not seeded then reseed(from or 2) end end

    local selectedList = {}
    for index, t in ipairs(tests) do
        local forClient = true
        if t.options.clients and job.client then
            forClient = false
            for i = 1, #t.options.clients do if t.options.clients[i] == job.client then forClient = true end end
        end
        local named = not job.name or t.name == job.name or (not job.exactName and t.name:find(job.name, 1, true))
        if named and not forClient then out.leftOut = out.leftOut + 1 end
        if job.checkScenarios and t.options.scenario and not (forClient and named) then
            out.skippedScenarios[#out.skippedScenarios + 1] = t.options.scenario
            if forClient then
                out.format = math.max(out.format, 2)
                out.filteredScenarios = out.filteredScenarios or {}
                out.filteredScenarios[#out.filteredScenarios + 1] = t.options.scenario
            end
        end
        if forClient and named then selectedList[#selectedList + 1] = index end
    end

    local sources, sharedRead = {}, false
    local function sourceLines(path)
        if not sources[path] then
            local lines, f = {}, io.open(path, "r")
            if f then for line in f:lines() do lines[#lines + 1] = (line:gsub("%-%-.*", "")) end; f:close() end
            sources[path] = lines
        end
        return sources[path]
    end
    local function computeTouched(t, target)
        local function touch(src)
            for _, c in ipairs(CLAIMS) do if src:find(c[2]) then target[c[1]] = true end end
        end
        local info = debug.getinfo(t.fn, "S")
        local lines = sourceLines(info.source:sub(2))
        touch(table.concat(lines, "\n", info.linedefined, math.min(info.lastlinedefined, #lines)))
        if sharedRead then return end
        sharedRead = true
        local inTest, rest = {}, {}
        for _, other in ipairs(tests) do
            local o = debug.getinfo(other.fn, "S")
            if o.source:sub(2) == job.file then for n = o.linedefined, o.lastlinedefined do inTest[n] = true end end
        end
        for n, line in ipairs(sourceLines(job.file)) do if not inTest[n] then rest[#rest + 1] = line end end
        touch(table.concat(rest, "\n"))
    end

    return {
        job = job,
        ct = ct,
        tests = tests,
        selected = selected,
        selectedList = selectedList,
        callbacks = callbacks,
        state = state,
        ordered = ordered,
        seed = seed,
        out = out,
        computeTouched = computeTouched,
    }
end

local function pinnedSourceOf(job, t)
    if t.level < 10 then return job.uiSource end
    return job.pinnedSource or false
end

local function buildSpecAndOptions(ctx, t, calls, trace, timing)
    local job = ctx.job
    local spec = { toc = job.toc, uiHelpers = job.uiHelpers, level = t.level, mocks = t.options.mocks, savedVariables = t.options.savedVariables, savedFiles = t.savedFiles,
        uncachedItems = t.options.uncachedItems, state = t.options.state, clientState = t.options.clientState, character = t.options.character, perCharacter = t.options.perCharacter,
        delayedServer = t.options.delayedServer, server = t.options.server, secrets = t.options.secrets, recordings = job.recordings, steps = { { hook = "test" } } }
    local foe = t.options.failOnError
    if job.forceErrors then foe = true elseif foe == nil then foe = job.failOnError end
    if foe ~= nil then foe = foe and true or false end
    local optDeps = t.options.optionalDeps
    if optDeps == nil then optDeps = job.optionalDeps end
    if optDeps == nil then optDeps = true end
    local checks = job.checkScenarios and t.options.scenario and {}
    spec.absenceRules = checks and job.absenceRules and job.absenceRules[t.options.scenario]
    local sequence = job.eventSequences and job.eventSequences[t.options.scenario]
    local matched = sequence and {}
    local review = job.checkpoints and job.checkpoints[t.options.scenario]
    local observer = review and dofile(here .. "/tools/plan_observer.lua")(here, review)
    local visual = job.visual and (not job.visual.verify or review) and assert(loadfile(here .. "/tools/visual/capture.lua"))(here, Json, job.visual, t.name, review, t.options.scenario)
    local options = { visual = visual, prepare = visual and visual.prepare, uiSource = pinnedSourceOf(job, t), eventSequence = sequence, matchedEvents = matched, checks = checks, measuredCalls = calls.measuredCalls, chosenDefaults = calls.chosenDefaults, windowAnswers = calls.windowAnswers, mockAnswers = calls.mockAnswers, root = here, hooks = { test = t.fn }, hooksFile = job.file, testDir = job.testDir,
        interface = job.interface, addonName = job.addon, checkThat = t.options.checkThat or "early", observer = observer,
        testCallbacks = ctx.callbacks, gapTrace = trace, testName = t.name, failOnError = foe, forceErrors = job.forceErrors, optionalDeps = optDeps, cacheToc = true, timing = timing or nil, nojitUserCode = true, forkPoint = ctx.seed }
    return spec, options, foe, checks, matched, review, observer, visual, sequence
end

local function makeAggregator(job, baseOut)
    local out = baseOut or makeOut(job)
    local seen, failed, empty, warned, seenHandled, seenGuessed = {}, false, {}, {}, {}, {}
    local expected, notLoaded = {}, {}

    local function fold(tMeta, rok, r, calls, checks, matched, review, observerResult, foe, touchedMap, timingDelta)
        local res = { name = tMeta.name, ok = false, matchedEvents = matched }
        if checks then
            res.fidelity = scenarioCallsInto(out, calls, rok and r)
            if res.fidelity then out.format = math.max(out.format, 3) end
        elseif calls then
            if calls.measuredCalls then addCounts(out.measuredCalls, calls.measuredCalls) end
            if calls.mockAnswers then addCounts(out.mockAnswers, calls.mockAnswers) end
            for k in pairs(calls.chosenDefaults or {}) do out.chosenDefaults[k] = true end
            for k in pairs(calls.windowAnswers or {}) do out.windowAnswers[k] = true end
        end
        if tMeta.predicts then res.predicts = tMeta.predicts end
        if tMeta.scenario then res.scenario, res.checks = tMeta.scenario, checks end
        if not rok then
            res.detail = "the runner failed: " .. tostring(r)
        else
            out.interface = out.interface or r.interface
            out.build = out.build or r.build
            if r.level >= 10 then out.pinnedCode = true end
            if (job.uiSource or (job.sourceScenarios and job.sourceScenarios[tMeta.scenario])) and not r.uiSourceProviders then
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
                    res.expectedAbsent[n] = tMeta.absenceRules[n].check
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
            if job.forceErrors or tMeta.failOnError ~= false then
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
            for _, s in ipairs(r.steps or {}) do
                if not s.ok then
                    res.failedCheck = s.failedCheck
                    res.detail = (s.kind == "load" and "the addon did not load: " or "") .. tostring(s.detail)
                    break
                end
            end
        end
        if observerResult and res.ok then
            if observerResult.problem then
                res.detail = observerResult.problem
                res.ok = false
            else
                res.observed = observerResult.observed
            end
        end
        if not res.ok then failed = true end
        for k in pairs(touchedMap or {}) do out.touched[k] = true end
        if out.timing and timingDelta then
            out.timing.loads = out.timing.loads + (timingDelta.loads or 0)
            out.timing.reloads = out.timing.reloads + (timingDelta.reloads or 0)
            out.timing.frames = out.timing.frames + (timingDelta.frames or 0)
        end
        out.tests[#out.tests + 1] = res
        return res
    end

    local function finalize()
        out.freshSavedReads = seen
        if job.absenceRules then out.expectedAbsent = expected; out.format = math.max(out.format, 4) end
        for n in pairs(seen) do out.nilReads[#out.nilReads + 1] = n end
        table.sort(out.nilReads)
        for _, e in pairs(empty) do out.emptyCalls[#out.emptyCalls + 1] = e end
        table.sort(out.emptyCalls, function(a, b) return a.name < b.name end)
        for gk in pairs(seenGuessed) do out.guessedKeys[#out.guessedKeys + 1] = gk end
        table.sort(out.guessedKeys)
        return out, failed
    end

    return { out = out, fold = fold, finalize = finalize }
end

local function writeOutFile(path, out)
    local of = assert(io.open(path, "w"))
    of:write(Json.Encode(out), "\n")
    of:close()
end

local function runOnePayload(ctx, testIndex, overrideFailDetail, singleShot)
    local job = ctx.job
    local t = ctx.tests[testIndex]
    local checks = job.checkScenarios and t.options.scenario and {}
    local calls = { measuredCalls = (job.checkScenarios or job.trackMeasurements) and {} or nil, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {} }
    local timing = job.timing and { loads = 0, reloads = 0, frames = 0 } or nil
    local spec, options, foe, _, matched, review, observer = buildSpecAndOptions(ctx, t, calls, nil, timing)
    options.checks = checks
    if singleShot then options.singleShot = true else options.pauseGC = true end -- a single test runs with the collector off already
    ctx.seed(1)
    local rok, r = pcall(Runner.run, spec, options)
    local keptR
    if rok then
        keptR = {}
        for _, k in ipairs(CARRIED) do keptR[k] = r[k] end
    else
        keptR = tostring(r)
    end
    local observerResult
    if observer then
        local prob = observer.problem()
        if prob then
            observerResult = { problem = prob }
        else
            local obs = {}
            for i, card in ipairs(review.cards) do obs[i] = card.step.id end
            observerResult = { observed = obs }
        end
    end
    if overrideFailDetail and rok and keptR.ok then
        keptR.ok = false
        keptR.steps = { { kind = "hook", ok = false, detail = overrideFailDetail } }
    end
    local touchedMap = {}
    ctx.computeTouched(t, touchedMap)
    local tMeta = { name = t.name, predicts = t.options.predicts, scenario = t.options.scenario, failOnError = t.options.failOnError, absenceRules = spec.absenceRules }
    return {
        tMeta = tMeta,
        rok = rok,
        r = keptR,
        calls = calls,
        checks = checks,
        matched = matched,
        observerResult = observerResult,
        foe = foe,
        touched = touchedMap,
        timing = timing,
    }
end

local M = {}

-- A file that reaches outside the process (files, processes, ffi) could do that work twice here. It loads once and runs in one process:
-- ct.py starts this file for it, as with CT_ZYGOTE=0.
local function alone(job)
    local out = makeOut(job)
    out.alone = true
    writeOutFile(job.out, out)
    return { done = true }
end
function M.inspect(job)
    local f = io.open(job.file, "rb")
    local hidden = f and Fork.hidden(f:read("*a"), true)
    if f then f:close() end
    if hidden then return alone(job) end
    local loaded = loadJobFile(job)
    if loaded.error then
        writeOutFile(job.out, loaded.out)
        return { done = true, error = true, needsUiSource = loaded.needsUiSource and true or false }
    end
    if #loaded.selectedList == 0 then
        local agg = makeAggregator(job, loaded.out)
        local out = agg.finalize()
        writeOutFile(job.out, out)
        return { done = true, error = false }
    end
    local fresh, outside = loaded.ordered(true, function(k) return Runner.isDeadWidget(here, k) end)
    if outside then return alone(job) end -- a helper does
    return {
        done = false,
        fresh = fresh, -- why the tests must run in order, or nil
        selectedList = loaded.selectedList,
        leftOut = loaded.out.leftOut,
        skippedScenarios = loaded.out.skippedScenarios,
        filteredScenarios = loaded.out.filteredScenarios,
        format = loaded.out.format,
        names = (function()
            local list = {}
            for i, idx in ipairs(loaded.selectedList) do list[i] = loaded.tests[idx].name end
            return list
        end)(),
        reloads = (function()
            local list = {}
            local lines = {}
            local fh = io.open(job.file, "r")
            if fh then for line in fh:lines() do lines[#lines + 1] = line end; fh:close() end
            for i, idx in ipairs(loaded.selectedList) do
                local n = 0
                local info = debug.getinfo(loaded.tests[idx].fn, "S")
                if info and info.source == "@" .. job.file and info.linedefined > 0 then
                    local chunk = table.concat(lines, "\n", info.linedefined, math.min(info.lastlinedefined, #lines))
                    for _ in chunk:gmatch("%.reload%s*%(") do n = n + 1 end
                    for _ in chunk:gmatch("%.quit%s*%(") do n = n + 1 end
                    for _ in chunk:gmatch("%.crash%s*%(") do n = n + 1 end
                end
                list[i] = n
            end
            return list
        end)(),
    }
end

function M.runSingle(job, testIndex, beforeLoadHook, afterLoadHook)
    if beforeLoadHook then beforeLoadHook() end
    local loaded = loadJobFile(job)
    if afterLoadHook then afterLoadHook() end
    if loaded.error then
        return { loadError = loaded.out.error or "load failed" }
    end
    local function isDead(k) return Runner.isDeadWidget(here, k) end
    local before = loaded.state(nil, isDead)
    if not before then return { mutated = true } end
    local payload = runOnePayload(loaded, testIndex, nil, true)
    -- Skip dead widgets held only in weak-key tables (e.g. test_look's painted) without forcing GC across 300MB of CoW pages.
    local after = loaded.state(nil, isDead)
    if after ~= before then
        Runner.zygote = nil
        Runner.dropDeadWidgets(here)
        if jit then jit.flush() end
        collectgarbage("restart")
        collectgarbage("collect")
        collectgarbage("collect")
        after = loaded.state(nil, isDead)
    end
    local mutated = after ~= before
    local failed = (not payload.rok) or (not payload.r.ok)
    local failDetail
    if failed then
        if not payload.rok then failDetail = "the runner failed: " .. tostring(payload.r)
        else
            for _, s in ipairs(payload.r.steps or {}) do
                if not s.ok then failDetail = (s.kind == "load" and "the addon did not load: " or "") .. tostring(s.detail); break end
            end
        end
    end
    return { mutated = mutated, failed = failed, failDetail = failDetail, payload = payload }
end

-- onTest(pos, name) is called before each test: the limit is for one test, not for the rest of the file. onEntry(pos, entry) gets each result
-- at once, so a later test that crashes takes none with it.
-- count: the tests the first load of the file selected. crashed: the ones that never run again, by their place.
function M.runSequentialFrom(job, startPos, count, crashed, firstFailDetail, beforeLoadHook, afterLoadHook, onTest, onEntry)
    collectgarbage("setpause", 300)
    if beforeLoadHook then beforeLoadHook() end
    local loaded = loadJobFile(job)
    if afterLoadHook then afterLoadHook() end
    if loaded.error then
        return { loadError = loaded.out.error or "load failed" }
    end
    if #loaded.selectedList ~= count then
        return { loadError = ("the test file made %d tests, and %d when it loaded again"):format(count, #loaded.selectedList) }
    end
    for pos = startPos, count do
        local testIndex = loaded.selectedList[pos]
        if not crashed[pos] then
            onTest(pos, loaded.tests[testIndex].name)
            onEntry(pos, runOnePayload(loaded, testIndex, pos == startPos and firstFailDetail or nil))
        end
        if collectgarbage("count") > HEAP_KB then
            collectgarbage("collect")
            if collectgarbage("count") > HEAP_KB and jit then
                jit.flush()
                collectgarbage("collect")
            end
        end
    end
    return { last = count }
end

function M.mergeAndWrite(job, meta, committedPayloads, fileError)
    local baseOut = makeOut(job)
    baseOut.leftOut = meta.leftOut or 0
    baseOut.skippedScenarios = meta.skippedScenarios or {}
    if meta.filteredScenarios then baseOut.filteredScenarios = meta.filteredScenarios end
    baseOut.format = math.max(baseOut.format, meta.format or 1)
    if baseOut.timing then baseOut.timing.fresh = meta.fresh end
    if fileError then
        baseOut.error = fileError
        writeOutFile(job.out, baseOut)
        return true
    end
    local agg = makeAggregator(job, baseOut)
    for pos = 1, #(meta.selectedList or {}) do
        local p = committedPayloads[pos] or { broken = true, detail = "the runner lost the result of this test" }
        if p.broken then
            local tName = (meta.names and meta.names[pos]) or "?"
            agg.fold({ name = tName }, false, nil, nil, nil, nil, nil, nil, nil, nil, nil)
            local last = agg.out.tests[#agg.out.tests]
            last.detail = p.detail
            last.ok = false
        else
            agg.fold(p.tMeta, p.rok, p.r, p.calls, p.checks, p.matched, nil, p.observerResult, p.foe, p.touched, p.timing)
        end
    end
    local out, failed = agg.finalize()
    writeOutFile(job.out, out)
    return failed
end

local function runStandalone(jobPath)
    local f = assert(io.open(jobPath, "r"))
    local job = assert(Json.Decode(f:read("*a")))
    f:close()
    local function finish(out, code)
        writeOutFile(job.out, out)
        os.exit(code)
    end
    local loaded = loadJobFile(job)
    if loaded.error then finish(loaded.out, 1) end

    local tests, out, selected, state, seed = loaded.tests, loaded.out, loaded.selected, loaded.state, loaded.seed
    local trace
    if job.gapTrace then trace = { wanted = job.gapTrace, rows = out.gapTrace, seen = {} } end

    collectgarbage("setpause", 300)
    -- Tests with equal options share one load where that cannot change a result. CT_FORK=0 loads the addon for each test. CT_FORK=1 also shares in
    -- a file that uses something the state check cannot see, such as a coroutine (#1257).
    local share, fresh = Fork.available and os.getenv("CT_FORK") ~= "0", nil
    Fork.strict = os.getenv("CT_FORK") ~= "1"
    if share and Fork.strict then
        fresh = loaded.ordered()
        share = not fresh
    end
    -- The harness loads these on first use (string.buffer only with CT_DECODED). Loaded later than now, they would look like modules that a test loaded.
    if share then for _, name in ipairs({ "jit.util", "string.buffer" }) do pcall(require, name) end end

    -- ct test --timing: counts only, never a name from a test or the game. Each process adds the work that it did itself, so a load that a
    -- group shares counts once. A copy that crashed adds nothing.
    local timing, open = out.timing, io.open
    if job.limit then Fork.TIMEOUT = job.limit end
    -- ct.py stops this file when no new line comes for job.limit seconds. A "+" before the name: a copy of the process works, which ends itself at the limit.
    local function progress(t, copy)
        local pf = open(job.out .. ".progress", "ab")
        if pf then pf:write(copy and "+" or "-", (t.name:gsub("[\r\n]", " ")), "\n"); pf:close() end
    end
    if timing then timing.fresh = fresh end
    local function handOver()
        local tf = open(job.out .. ".timing", "ab")
        if tf then tf:write(timing.loads, " ", timing.reloads, " ", timing.frames, "\n"); tf:close() end
        timing.loads, timing.reloads, timing.frames = 0, 0, 0
    end
    local function collect(group, done, broken)
        local tf, kept, reason = open(job.out .. ".timing", "rb"), 0, nil
        for _ in pairs(done) do kept = kept + 1 end
        if tf then
            for loads, reloads, frames in tf:read("*a"):gmatch("(%d+) (%d+) (%d+)\n") do
                timing.loads, timing.reloads, timing.frames = timing.loads + loads, timing.reloads + reloads, timing.frames + frames
            end
            tf:close()
            os.remove(job.out .. ".timing")
        end
        if broken then reason = "a copy did not finish" elseif not tf then reason = "the addon did not load" elseif kept < #group then reason = "a test left state behind" end
        if reason then timing.discarded, timing.reasons[reason] = timing.discarded + 1, (timing.reasons[reason] or 0) + 1 end
    end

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

    local agg = makeAggregator(job, out)
    for _, index in ipairs(loaded.selectedList) do
        local t = tests[index]
        local checks = job.checkScenarios and t.options.scenario and {}
        local calls = checks and { measuredCalls = {}, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {} } or out
        local spec, options, foe, _, matched, review, observer, visual, sequence = buildSpecAndOptions(loaded, t, calls, trace, timing)
        options.checks = checks
        options.pauseGC = true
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
        local observerResult
        if observer then
            local prob = observer.problem()
            if prob then observerResult = { problem = prob }
            else
                local obs = {}
                for i, card in ipairs(review.cards) do obs[i] = card.step.id end
                observerResult = { observed = obs }
            end
        end
        local touchedMap = {}
        loaded.computeTouched(t, touchedMap)
        local tMeta = { name = t.name, predicts = t.options.predicts, scenario = t.options.scenario, failOnError = t.options.failOnError, absenceRules = spec.absenceRules }
        -- When checks is nil, calls IS out (already mutated directly by Runner.run), so pass nil for calls to avoid double-adding counts.
        agg.fold(tMeta, rok, r, checks and calls or nil, checks, matched, review, observerResult, foe, touchedMap, nil)
        if collectgarbage("count") > HEAP_KB then
            collectgarbage("collect")
            if collectgarbage("count") > HEAP_KB and jit then
                jit.flush()
                collectgarbage("collect")
            end
        end
    end
    local finalOut, failed = agg.finalize()
    finish(finalOut, failed and 1 or 0)
end

if LIB_MODE == "lib" then return M end
runStandalone(arg[1])
