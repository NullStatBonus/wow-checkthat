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
    local present, made = { [_G] = {}, [package.loaded] = {} }, {}
    for from, names in pairs(present) do for name in pairs(from) do names[name] = true end end
    local ok, err = pcall(chunk, ct)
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
    local roots = {}
    for i, t in ipairs(tests) do roots[2 * i - 1], roots[2 * i] = t.fn, t.options end
    for _, value in ipairs(made) do roots[#roots + 1] = value end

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
        roots = roots,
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
        testCallbacks = ctx.callbacks, gapTrace = trace, testName = t.name, failOnError = foe, forceErrors = job.forceErrors, optionalDeps = optDeps, cacheToc = true, timing = timing or nil, nojitUserCode = true }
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
    if singleShot then options.singleShot = true end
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

function M.inspect(job)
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
    return {
        done = false,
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
    local skip = { [loaded.ct] = true, [_G] = true }
    local function isDead(k) return Runner.isDeadWidget(here, k) end
    local before = Fork.fingerprint(loaded.roots, skip, isDead)
    local payload = runOnePayload(loaded, testIndex, nil, true)
    -- Skip dead widgets held only in weak-key tables (e.g. test_look's painted) without forcing GC across 300MB of CoW pages.
    local after = before and Fork.fingerprint(loaded.roots, skip, isDead)
    if before and after ~= before then
        Runner.zygote = nil
        Runner.dropDeadWidgets(here)
        if jit then jit.flush() end
        collectgarbage("restart")
        collectgarbage("collect")
        collectgarbage("collect")
        after = Fork.fingerprint(loaded.roots, skip, isDead)
    end
    local mutated = (not before) or (after ~= before)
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

function M.runSequentialFrom(job, startPos, firstFailDetail, beforeLoadHook, afterLoadHook)
    collectgarbage("setpause", 300)
    if beforeLoadHook then beforeLoadHook() end
    local loaded = loadJobFile(job)
    if afterLoadHook then afterLoadHook() end
    if loaded.error then
        return { loadError = loaded.out.error or "load failed" }
    end
    local entries = {}
    for pos = startPos, #loaded.selectedList do
        local testIndex = loaded.selectedList[pos]
        entries[pos] = runOnePayload(loaded, testIndex, pos == startPos and firstFailDetail or nil)
        if collectgarbage("count") > HEAP_KB then
            collectgarbage("collect")
            if collectgarbage("count") > HEAP_KB and jit then
                jit.flush()
                collectgarbage("collect")
            end
        end
    end
    return { entries = entries }
end

function M.mergeAndWrite(job, meta, committedPayloads, fileError)
    local baseOut = makeOut(job)
    baseOut.leftOut = meta.leftOut or 0
    baseOut.skippedScenarios = meta.skippedScenarios or {}
    if meta.filteredScenarios then baseOut.filteredScenarios = meta.filteredScenarios end
    baseOut.format = math.max(baseOut.format, meta.format or 1)
    if fileError then
        baseOut.error = fileError
        writeOutFile(job.out, baseOut)
        return true
    end
    local agg = makeAggregator(job, baseOut)
    for pos = 1, #(meta.selectedList or {}) do
        local p = committedPayloads[pos]
        if p and p.broken then
            local tName = (meta.names and meta.names[pos]) or "?"
            agg.fold({ name = tName }, false, nil, nil, nil, nil, nil, nil, nil, nil, nil)
            local last = agg.out.tests[#agg.out.tests]
            last.detail = p.detail
            last.ok = false
        elseif p then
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

    local tests, ct, roots, out = loaded.tests, loaded.ct, loaded.roots, loaded.out
    local selected = loaded.selected
    local trace
    if job.gapTrace then trace = { wanted = job.gapTrace, rows = out.gapTrace, seen = {} } end

    collectgarbage("setpause", 300)
    local share = Fork.available and os.getenv("CT_FORK") == "1"
    if share then for _, name in ipairs({ "jit.util", "string.buffer" }) do pcall(require, name) end end

    local timing, open = out.timing, io.open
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

    local shared, alone, carries = {}, {}, false
    local function groupKey(v)
        if type(v) == "string" then return "string:" .. #v .. ":" .. v end
        if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
        local parts = {}
        for key, value in pairs(v) do parts[#parts + 1] = groupKey(key) .. "=" .. groupKey(value) end
        table.sort(parts)
        return "{" .. table.concat(parts, "\1") .. "}"
    end
    local function groupSize(index)
        local key, n = groupKey(tests[index].options), 0
        for j = index, #tests do if selected(tests[j]) and groupKey(tests[j].options) == key then n = n + 1 end end
        return n
    end

    local agg = makeAggregator(job, out)
    for _, index in ipairs(loaded.selectedList) do
        local t = tests[index]
        local checks = job.checkScenarios and t.options.scenario and {}
        local calls = checks and { measuredCalls = {}, chosenDefaults = {}, windowAnswers = {}, mockAnswers = {} } or out
        local spec, options, foe, _, matched, review, observer, visual, sequence = buildSpecAndOptions(loaded, t, calls, trace, timing)
        options.checks = checks
        local plain = share and not (checks or observer or visual or trace or sequence)
        local rok, r
        if plain and not shared[t] and not carries and not alone[t] then
            local key, group = groupKey(t.options), {}
            for j = index, #tests do
                if selected(tests[j]) and groupKey(tests[j].options) == key then group[#group + 1] = tests[j] end
            end
            if #group > 1 then
                local own = { chosenDefaults = {}, windowAnswers = {}, mockAnswers = {}, measuredCalls = calls.measuredCalls and {} }
                for k, v in pairs(own) do options[k] = v end
                local done, broken, why, printed = Fork.run(group, job.out .. ".fork", function(forkPoint)
                    options.forkPoint = timing and function() handOver(); forkPoint() end or forkPoint
                    if timing then timing.loads, timing.reloads, timing.frames = 0, 0, 0 end
                    local fine, got = pcall(Runner.run, spec, options)
                    local kept = { ran = fine, problem = not fine and tostring(got) or nil, calls = own, r = {} }
                    if fine then for _, k in ipairs(CARRIED) do kept.r[k] = got[k] end end
                    if timing and fine then handOver() end
                    return kept
                end, function(test) options.hooks.test, options.testName = test.fn, test.name end, roots, { [ct] = true, [_G] = true })
                for test, result in pairs(done) do shared[test] = result end
                if timing then collect(group, done, broken) end
                for _, test in ipairs(group) do if not shared[test] and test ~= broken then alone[test] = true; break end end
                if broken then shared[broken] = { ran = false, problem = "the copy of the process that ran this test did not finish: " .. why, calls = {}, printed = printed, broken = true } end
                for k in pairs(own) do options[k] = calls[k] end
                options.forkPoint = nil
            end
        end
        local use = shared[t] and (not carries or shared[t].broken)
        if timing and shared[t] and not shared[t].broken then
            local kind = use and "kept" or "stale"
            timing[kind] = timing[kind] + 1
        end
        if use then
            local got = shared[t]
            rok, r = got.ran, got.ran and got.r or got.problem
            for k, v in pairs(got.calls) do addCounts(calls[k], v) end
            io.write(got.printed)
        else
            if plain and groupSize(index) > 1 then carries = true end
            local watch = share and not carries
            local before = watch and Fork.fingerprint(roots, { [ct] = true, [_G] = true })
            rok, r = pcall(Runner.run, spec, options)
            if watch and (not before or Fork.fingerprint(roots, { [ct] = true, [_G] = true }) ~= before) then carries = true end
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
