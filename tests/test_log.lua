local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)

test("recording off adds nothing; on is bounded", function()
    local store, on = { entries = {} }, false
    ns.Log.Bind(store, function() return on end, function() return 42 end)
    ns.Log.Record("a", "x"); T.eq(#store.entries, 0)
    on = true
    for i = 1, 400 do ns.Log.Record("a", "m" .. i) end
    T.eq(#store.entries, 300); T.eq(store.entries[300].msg, "[a] m400"); T.eq(store.entries[1].t, 42)
end)
test("failures are kept even when recording is off; clear keeps nothing else", function()
    local store = { entries = {}, other = "keep" }
    ns.Log.Bind(store, function() return false end)
    ns.Log.failures = {}
    ns.Log.Failure("start", "boom")
    T.eq(#ns.Log.failures, 1); T.eq(#store.entries, 0)
    ns.Log.Clear(); T.eq(#ns.Log.failures, 0); T.eq(store.other, "keep")
end)
test("report opens successfully without the shared logger", function()
    H.stub(ns, "LTTProvider", function() return nil end)
    ns.Log.Bind({ entries = {} }, function() return false end)
    local calls = 0
    T.eq(ns.Log.ShowReport(function() calls = calls + 1 end), true)
    T.eq(calls, 1)
end)
test("reports include known profile settings and leave private extension fields alone", function()
    local profile = {debug=false, loginCheck=false, private="do not export",
        card={scale=110, backgroundOpacity=0, locked=false, unknown={value="do not export"}}}
    H.stub(ns, "addon", {db={profile=profile}})
    local report = ns.Log.Report()
    T.ok(report:find("card.backgroundOpacity = 0", 1, true))
    T.ok(report:find("card.locked = false", 1, true))
    T.ok(not report:find("do not export", 1, true))
    T.eq(profile.card.unknown.value, "do not export")
end)

test("report names the stored runs, the run limit and the plan copies", function()
    ns.App.Init({ runs = { a = {}, b = {} }, planStore = { x = {} }, runLimit = 30 }, {})
    local r = ns.Log.Report()
    T.ok(r:find("Stored: 2 runs %(limit 30%), 1 plan copies"), r)
end)
test("report names the saved data rev, and says when it is newer than this version reads", function()
    ns.App.Init({ runs = {}, planStore = {} }, {})
    T.ok(ns.Log.Report():find(("Saved data: rev %d\n"):format(ns.App.DB_REV), 1, true), ns.Log.Report())
    ns.App.Init({ runs = {}, planStore = {}, dbRev = ns.App.DB_REV + 1 }, {})
    T.ok(ns.Log.Report():find(("Saved data: rev %d (newer than this version's %d, left as it is)"):format(ns.App.DB_REV + 1, ns.App.DB_REV), 1, true), ns.Log.Report())
end)

test("report writes a line with the stored counts, and the report holds it", function()
    local store = { enabled = true, entries = {} }
    ns.App.Init({ runs = { a = {} }, planStore = {}, runLimit = 30, log = store }, {})
    ns.Log.Bind(store, function() return true end)
    local r = ns.Log.Report()
    T.eq(store.entries[#store.entries].msg, "[ct] report requested: Stored: 1 runs (limit 30), 0 plan copies")
    T.ok(r:find("report requested: Stored: 1 runs", 1, true), "the report shows its own line")
end)
test("report lists the variables the plan of the run reads", function()
    local env = { time = function() return 1000 end, UnitName = function() return "T" end, GetRealmName = function() return "R" end }
    ns.App.Init({}, env)
    local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "t", logs = { kt = { global = "KeepThatDB", path = "global.log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = { { id = "a", title = "A", action = { kind = "manual", text = "x" }, expect = "e", verify = { "player" } } } } } }
    ns.App.db.plans.KeepThat = { plan = p, digest = "d" }
    ns.App.db.planStore.d = p
    T.ok(not ns.Log.Report():find("Plan reads:", 1, true), "no run, no line")
    T.ok(ns.App.Start("KeepThat"))
    T.ok(ns.Log.Report():find("Plan reads: KeepThatDB\n", 1, true), ns.Log.Report())
    p.logs = nil
    T.ok(ns.Log.Report():find("Plan reads: none\n", 1, true), "a plan that reads nothing says so")
end)
test("report names version, settings area and log state", function()
    ns.Log.Bind({ entries = { { t = 1, msg = "[ct] hello" } } }, function() return true end)
    local r = ns.Log.Report()
    T.ok(r:find("CheckThat") and r:find("Failures:") and r:find("%[ct%] hello") and r:find("recording"), r)
end)
test("report counts the reported facts and shows the last", function()
    local facts = { "[KeepThat] a=1", "[KeepThat] b=2" }
    ns.App.Init({ runs = {}, planStore = {}, facts = facts }, {})
    T.ok(ns.Log.Report():find("Facts: 2, last: [KeepThat] b=2", 1, true), "count and last")
    ns.App.Init({ runs = {}, planStore = {} }, {})
    T.ok(ns.Log.Report():find("Facts: 0, last: none", 1, true), "none yet")
end)
test("the report names the recorded errors and the handler state", function()
    ns.Errors.Bind({ "boom" }, function() return 1 end, function() return true end)
    local rep = ns.Log.Report()
    T.ok(rep:find("Errors: 1 recorded, handler: ", 1, true), rep)
    T.ok(not rep:find("Last error stack", 1, true), "no stack kept")
    ns.Errors.Bind({ "boom" }, function() return 1 end, function() return true end, nil, { "100.001 A.lua:1 / B.lua:2" })
    T.ok(ns.Log.Report():find("Last error stack: 100.001 A.lua:1 / B.lua:2", 1, true), "the newest stack")
end)

test("library diagnostics read the active providers afresh and identify only embedded provenance", function()
    H.stub(ns, "LibThatThatPins", nil)
    H.stub(ns, "LTTProvider", nil)
    H.module(ns, "Libs/LibThatThat-1.0/LibThatThat-1.0")
    H.module(ns, "Libs/LibThatThat-1.0/Versions")
    local pin = ns.LibThatThatPins[1]
    local lib = LibStub(pin.major)
    local versionReport, calls = lib.VersionReport, 0
    H.stub(lib, "VersionReport", function(pins)
        calls = calls + 1
        T.eq(pins, ns.LibThatThatPins)
        return versionReport(pins)
    end)
    H.stub(LibStub.libs, pin.major, lib)
    H.stub(LibStub.minors, pin.major, pin.minor)
    ns.Log.Bind({ entries = { { t = 0, msg = "[legacy] evidence" } } }, function() return false end)
    local function row(active, status)
        local report = ns.Log.Report()
        T.ok(report:find("[0] [legacy] evidence", 1, true), "old report history remains")
        local line = assert(report:match("LibThatThat%-1%.0 [^\n]+"), "LTT diagnostics")
        T.ok(line:find("embedded=" .. pin.minor .. " active=" .. active .. " status=" .. status, 1, true), line)
        T.ok(line:find("embeddedRevision=" .. pin.revision, 1, true), line)
        T.ok(line:find("embeddedSHA256=" .. pin.sha256, 1, true), line)
        T.ok(line:find("activeSource=unknown", 1, true), line)
        T.ok(not line:find("activeSHA256=", 1, true))
    end
    row(pin.minor, "matching")
    LibStub.minors[pin.major] = pin.minor + 1
    row(pin.minor + 1, "newer")
    T.eq(calls, 2, "use the current helper on every report")
    LibStub.minors[pin.major] = 13
    row("13", "older")
    LibStub.libs[pin.major], LibStub.minors[pin.major] = nil, nil
    row("-", "missing")
    T.eq(calls, 2, "never invoke an unavailable provider")
end)

local function sharedLogger()
    H.module(ns, "Libs/LibThatThat-1.0/LibThatThat-1.0")
    local lib = LibStub("LibThatThat-1.0")
    H.stub(ns, "LTTProvider", function(minor, method)
        T.eq(minor, 14); T.eq(method, "NewLogger"); return lib
    end)
    H.stub(_G, "date", function(fmt) T.eq(fmt, "%H:%M:%S"); return "12:34:56" end)
end

test("shared logger preserves evidence messages, clock and mixed history", function()
    sharedLogger()
    local db = { global = { log = { entries = { "old string", { t = 41, msg = "[ct] old timed" } } } } }
    local store, on, now = db.global.log, false, 42.25
    ns.Log.Bind(store, function() return on end, function() return now end)
    local function setDebug(value) on = value end
    ns.Log.Record("ct", "not recorded")
    T.eq(#store.entries, 2)
    local oldReport = ns.Log.Report()
    T.ok(oldReport:find("old string", 1, true) and oldReport:find("[41] [ct] old timed", 1, true))
    T.eq(ns.Log.SetDebug(true, setDebug), true)
    T.same(store.entries[3], { t = 42.25, msg = "[ct] debug on", display = "12:34:56 [CheckThat] [DEBUG] [Log] debug log turned on" })
    now = 43.5
    ns.Log.Record("ct", "sound chime-up for snd.start")
    T.same(store.entries[4], { t = 43.5, msg = "[ct] sound chime-up for snd.start", display = "12:34:56 [CheckThat] [INFO] [ct] sound chime-up for snd.start" })
    local source = { global = "CheckThatDB", path = "global.log.entries", format = "entries" }
    local lines, times = ns.Evidence.ReadLog(source, { CheckThatDB = db })
    T.same(lines, { "old string", "[ct] old timed", "[ct] debug on", "[ct] sound chime-up for snd.start" }); T.eq(times, nil)
    table.remove(store.entries, 1)
    lines, times = ns.Evidence.ReadLog(source, { CheckThatDB = db })
    T.same(times, { 41, 42.25, 43.5 })
    local snap = { tail = { lines[1], lines[2] }, n = 2, times = { 41, 42.25 } }
    T.same((ns.Evidence.NewLines(snap, lines, 300, times)), { "[ct] sound chime-up for snd.start" })
    ns.Log.Failure("card", "error\nline")
    T.eq(store.entries[4].msg, "[card] FAILED: error\nline")
    T.eq(store.entries[4].display, "12:34:56 [CheckThat] [ERROR] [card] FAILED: error\\x0Aline")
    local report = ns.Log.Report()
    T.ok(report:find("12:34:56 [CheckThat] [INFO] [ct] sound chime-up for snd.start", 1, true))
    T.ok(not report:find("[44] 12:34:56", 1, true))
    T.eq(ns.Log.SetDebug(false, setDebug), true)
    local before = #store.entries
    ns.Log.Record("ct", "hidden")
    T.eq(#store.entries, before)
    ns.Log.Failure("card", "off")
    T.eq(#store.entries, before)
    T.eq(ns.Log.failures[#ns.Log.failures].message, "off")
    T.eq(ns.Log.SetDebug(true, setDebug), true)
    for i = 1, 310 do ns.Log.Record("ct", "burst " .. i) end
    T.eq(#store.entries, 300)
    T.eq(store.entries[1].msg, "[ct] burst 11")
    T.eq(store.entries[300].msg, "[ct] burst 310")
    now = 40
    ns.Log.Record("ct", "clock reversed")
    T.eq(store.entries[300].t, 40)
    local provider = ns.LTTProvider
    H.stub(ns, "LTTProvider", function() end)
    ns.Log.Record("ct", "older provider")
    T.same(store.entries[300], { t = 40, msg = "[ct] older provider" })
    ns.LTTProvider = provider
    ns.Log.Record("ct", "new provider")
    T.eq(store.entries[300].msg, "[ct] new provider")
    T.eq(store.entries[300].display, "12:34:56 [CheckThat] [INFO] [ct] new provider")
end)

test("shared clear cancels stale requests and affects only diagnostic history", function()
    sharedLogger()
    local store = { entries = {}, unchanged = true }
    ns.Log.Bind(store, function() return true end, function() return 1 end)
    ns.Log.Failure("card", "test")
    local accept, cancel, cleared
    local function confirm(a, c) accept, cancel = a, c; return true end
    local function done() cleared = (cleared or 0) + 1 end
    T.ok(ns.Log.ConfirmClear(confirm, done))
    local stale = accept
    cancel(); stale()
    T.eq(#store.entries, 1); T.eq(cleared, nil)
    T.ok(ns.Log.ConfirmClear(confirm, done)); stale = accept
    T.ok(ns.Log.ConfirmClear(confirm, done)); stale()
    T.eq(#store.entries, 1)
    ns.Log.CancelClear(); accept()
    T.eq(#store.entries, 1)
    T.ok(ns.Log.ConfirmClear(confirm, done)); stale = accept
    local nextStore = { entries = { "new binding" } }
    ns.Log.Bind(nextStore, function() return true end)
    stale(); T.same(nextStore.entries, { "new binding" })
    T.ok(ns.Log.ConfirmClear(confirm, done)); accept(); accept()
    T.same(nextStore.entries, {}); T.eq(cleared, 1); T.eq(#ns.Log.failures, 0)
    T.eq(#store.entries, 1); T.eq(store.unchanged, true)
end)

finish()
