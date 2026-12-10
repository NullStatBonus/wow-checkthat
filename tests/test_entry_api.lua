-- CheckThat.Entry and the auto step "call" field (issue 97).
local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
local App = ns.App

local function plan(call, expectLine)
    return { kind = "plan", ct = 1, addon = "KeepThat", title = "KT",
        logs = { facts = { global = "CheckThatDB", path = "global.facts", format = "strings" } },
        sections = { { id = "s", title = "S", steps = {
            { id = "kt.1", title = "Call", action = { kind = "manual", text = "t" }, expect = "e", auto = true, call = call,
              verify = { "assertions" }, assertions = { { kind = "log", source = "facts", equals = expectLine } } },
        } } } }
end

local combat = false
local function boot(p)
    combat = false
    local env = { time = function() return 1000 end, GetBuildInfo = function() return "1.15.7", "1", "x", 11507 end,
        UnitName = function() return "T" end, GetRealmName = function() return "R" end,
        InCombatLockdown = function() return combat end }
    local db = {}
    env.CheckThatDB = { global = db }
    App.Init(db, env)
    return db
end
local function start(p)
    local db = boot(p)
    assert(App.ImportPlan(assert(ns.Codec.Encode(p))))
    return db, assert(App.Start("KeepThat"))
end
local calls
local function register()
    calls = 0
    local api = ns.Facts.API()
    T.eq(api.Entry("KeepThat", "add", function(a, b) calls = calls + 1; return a + b end), true)
    T.eq(api.Entry("KeepThat", "boom", function() error("bad input", 0) end), true)
    return api
end

test("the public table has Entry and API version 3, and Entry refuses bad input", function()
    local db = boot(plan({ addon = "KeepThat", entry = "add" }, "x"))
    local api = ns.Facts.API()
    T.eq(api.API_VERSION, 5)
    T.eq(api.Commands("MyAddon", { "/my", "/myaddon" }), true, "an addon declares its own commands")
    T.eq(api.Commands("MyAddon", { "/run" }), false, "a denied command is refused")
    T.eq(api.Commands("MyAddon", { "/kt" }), false, "another known addon's command is refused")
    T.eq(api.Commands("MyAddon", "x"), false); T.eq(api.Commands(nil, { "/my" }), false)
    T.eq(api.Entry("A B", "x", function() end), false)
    T.eq(api.Entry("A", "x", "not a function"), false)
    T.eq(api.Entry("A", ("n"):rep(49), function() end), false)
    T.eq(api.Entry("A", "ok.name-1", function() end), true)
end)

test("an auto step calls its entry when it opens and passes from the fact line", function()
    local p = plan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, "[KeepThat] entry.add=5")
    local db = boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    T.eq(calls, 0)
    App.Begin()
    T.eq(calls, 1); T.eq(db.facts[1], "[KeepThat] entry.add=5")
    local a = App.AutoSettle()
    T.eq(a.verdict, "pass"); T.eq(a.by, "auto")
end)

test("a wrong return leaves the step unsettled and the fact line shows the value", function()
    local p = plan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, "[KeepThat] entry.add=6")
    local db = boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    App.Begin()
    T.eq(db.facts[1], "[KeepThat] entry.add=5"); T.eq(App.AutoSettle(), nil)
end)

test("an unregistered name, a throw and a call in combat are reported, not run", function()
    local p = plan({ addon = "KeepThat", entry = "nope" }, "x")
    local db = boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    App.Begin(); T.eq(db.facts[1], "[KeepThat] entry.nope=not registered")
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "boom" }), "threw: bad input")
    combat = true
    local before = calls
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { 1, 1 } }), "refused: in combat")
    T.eq(calls, before, "the entry did not run")
end)

test("an entry registers while a run is open, as after a reload that keeps the run", function()
    local p = plan({ addon = "KeepThat", entry = "add" }, "x")
    boot(p); App.ImportPlan(assert(ns.Codec.Encode(p))); App.Start("KeepThat")
    T.eq(ns.Facts.API().Entry("KeepThat", "late", function() end), true)
    T.eq(ns.Entries.Has("KeepThat", "late"), true)
end)

test("an attempt that stays open across a reload does not call the entry again", function()
    local p = plan({ addon = "KeepThat", entry = "add", args = { 1, 1 } }, "[KeepThat] entry.add=2")
    local db = boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    App.Begin(); App.Begin()
    T.eq(calls, 1)
end)

-- A player step whose call runs when the step opens; its fact is judged with the step's checks when the player gives a result (#225).
local function playerPlan(call, check)
    local p = plan(call, "x")
    local st = p.sections[1].steps[1]
    st.auto, st.verify, st.assertions = nil, { "player", "assertions" }, { check }
    return p
end

test("plan validation: a call on an auto or a player step, text names and literal arguments", function()
    local function errs(call, auto)
        local p = plan(call, "x"); p.sections[1].steps[1].auto = auto
        if not auto then p.sections[1].steps[1].verify = { "player", "assertions" } end
        local e = ns.Plan.Validate(p); return table.concat(e, "; ")
    end
    T.ok(errs({ addon = "KeepThat", entry = "add", args = { 1, "a", true } }, true) == "", "valid call")
    T.eq(errs({ addon = "KeepThat", entry = "add" }, nil), "", "a player step may call an entry (#225)")
    T.ok(errs({ addon = "KeepThat" }, nil):find("call needs addon and entry", 1, true), "a player step's call is checked as well")
    T.ok(errs({ addon = "KeepThat" }, true):find("call needs addon and entry", 1, true))
    T.ok(errs({ addon = "KeepThat", entry = "add", args = { {} } }, true):find("call arg 1", 1, true))
    T.ok(errs({ addon = "KeepThat", entry = "add", extra = 1 }, true):find("unknown field extra", 1, true))
end)

test("a player step calls its entry once when it opens, and the player's pass is judged with the fact (#225)", function()
    local p = playerPlan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, { kind = "fact", source = "facts", addon = "KeepThat", key = "entry.add", op = "eq", value = 5 })
    local db = boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    T.eq(calls, 0)
    App.Begin(); App.Begin()
    T.eq(calls, 1, "called once, when the attempt opened"); T.eq(db.facts[1], "[KeepThat] entry.add=5")
    T.eq(App.AutoSettle(), nil, "a player step never settles itself")
    local a = App.Verdict("pass")
    T.eq(a.verdict, "pass"); T.eq(a.evidence, "matched"); T.eq(a.by, nil)
end)

test("a player step whose entry returns another value fails when the player passes it (#225)", function()
    local p = playerPlan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, { kind = "fact", source = "facts", addon = "KeepThat", key = "entry.add", op = "eq", value = 6 })
    boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    App.Begin()
    local a = App.Verdict("pass")
    T.eq(a.verdict, "fail"); T.eq(a.evidence, "contradicts")
end)

test("a call refused in combat runs again when combat ends, in the same attempt, for an auto and a player step (#225)", function()
    for _, auto in ipairs({ true, false }) do
        local p = auto and plan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, "[KeepThat] entry.add=5")
            or playerPlan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, { kind = "fact", source = "facts", addon = "KeepThat", key = "entry.add", op = "eq", value = 5 })
        local db = boot(p); register()
        assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
        combat = true
        local a = App.Begin()
        T.eq(calls, 0, "not called in combat"); T.eq(db.facts[1], "[KeepThat] entry.add=refused: in combat")
        T.eq(a.callWait, true, "the attempt waits for the end of combat")
        App.Begin(); if auto then T.eq(App.AutoSettle(), nil) end
        T.eq(calls, 0, "still in combat: no second call"); T.eq(#db.facts, 1, "and no second refused fact")
        combat = false
        if auto then
            local r = App.AutoSettle()
            T.eq(calls, 1, "called after combat"); T.eq(r and r.verdict, "pass", "auto: the retried fact settles the step")
        else
            App.Begin() -- the card's refresh after PLAYER_REGEN_ENABLED
            T.eq(calls, 1, "called after combat, in the same attempt"); T.eq(a.callWait, nil)
            App.Begin(); T.eq(calls, 1, "once")
            T.eq(App.Verdict("pass").verdict, "pass", "player: judged with the retried fact")
        end
    end
end)

test("a player's result after combat runs the waiting call before it is judged (#225)", function()
    local p = playerPlan({ addon = "KeepThat", entry = "add", args = { 2, 3 } }, { kind = "fact", source = "facts", addon = "KeepThat", key = "entry.add", op = "eq", value = 5 })
    boot(p); register()
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    combat = true; App.Begin(); combat = false
    T.eq(App.Verdict("pass").verdict, "pass"); T.eq(calls, 1)
end)

test("a 42 character entry name records its fact, and a longer one is refused", function()
    local p = plan({ addon = "KeepThat", entry = ("n"):rep(42) }, "x")
    local db = boot(p)
    T.eq(ns.Facts.API().Entry("KeepThat", ("n"):rep(42), function() return 1 end), true)
    T.eq(ns.Facts.API().Entry("KeepThat", ("n"):rep(43), function() return 1 end), false)
    assert(App.ImportPlan(assert(ns.Codec.Encode(p)))); assert(App.Start("KeepThat"))
    App.Begin()
    T.eq(db.facts[1], "[KeepThat] entry." .. ("n"):rep(42) .. "=1")
    local bad = plan({ addon = "KeepThat", entry = ("n"):rep(43) }, "x")
    T.ok(table.concat(ns.Plan.Validate(bad), "; "):find("entry is 1 to 42", 1, true))
end)

test("when the game cannot say whether the player is in combat, no entry runs", function()
    local p = plan({ addon = "KeepThat", entry = "add", args = { 1, 1 } }, "x")
    local env = { time = function() return 1000 end, GetBuildInfo = function() return "1.15.7", "1", "x", 11507 end,
        UnitName = function() return "T" end, GetRealmName = function() return "R" end }
    local db = {}
    env.CheckThatDB = { global = db }
    App.Init(db, env)
    register()
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { 1, 1 } }), "refused: in combat")
    T.eq(calls, 0)
    env.InCombatLockdown = function() error("broken") end
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { 1, 1 } }), "refused: in combat")
    env.InCombatLockdown = function() return nil end   -- the game's own "not in combat" answer on older clients
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { 1, 1 } }), "2")
end)

test("a malformed call is refused before dispatch, in the dispatcher and in the validator", function()
    boot(plan({ addon = "KeepThat", entry = "add" }, "x")); register()
    local before = calls
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { a = 1 } }), "invalid call")
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { { 1 }, 2 } }), "invalid call")
    T.eq(ns.Entries.Outcome({ addon = "KeepThat", entry = "add", args = { 1, nil, 3 } }), "invalid call")
    T.eq(ns.Entries.Outcome({ addon = {}, entry = "add" }), "invalid call")
    T.eq(calls, before, "nothing ran")
    local named = plan({ addon = "KeepThat", entry = "add", args = { a = 1 } }, "x")
    T.ok(table.concat(ns.Plan.Validate(named), "; "):find("call args must be a list", 1, true))
end)

test("API 5: combat-aware step.suite pauses on combat, runs teardown, and CheckThat.Snapshot evaluates ephemerally (#479)", function()
    local inCombat, log = false, {}
    local p = plan({ addon = "KeepThat", entry = "add" }, "x")
    boot(p)
    ns.Entries.Bind(function() return inCombat end)
    ns.Entries.ClearSnapshots()
    local api = ns.Facts.API()
    api.Entry("KeepThat", "s1", function() log[#log + 1] = "s1"; return "ok1" end)
    api.Entry("KeepThat", "s2", function() log[#log + 1] = "s2"; inCombat = true; return "ok2" end)
    api.Entry("KeepThat", "s3", function() log[#log + 1] = "s3"; return "ok3" end)
    api.Entry("KeepThat", "td", function() log[#log + 1] = "td" end)
    local suite = {
        { addon = "KeepThat", entry = "s1", teardown = "td" },
        { addon = "KeepThat", entry = "s2" },
        { addon = "KeepThat", entry = "s3", teardown = "td" },
    }
    T.ok(ns.Entries.ValidSuite(suite))
    local st = ns.Entries.RunSuite(suite, nil, 10)
    T.eq(st.paused, true, "pauses cleanly when combat begins mid-suite")
    T.eq(st.done, false)
    T.same(log, { "s1", "td", "s2" })
    inCombat = false
    ns.Entries.RunSuite(suite, st, 10)
    T.eq(st.done, true)
    T.same(log, { "s1", "td", "s2", "s3", "td" })

    -- Ephemeral snapshots
    T.eq(api.Snapshot("KeepThat", "ui", { rows = 3, nested = { visible = true } }), true)
    T.eq(ns.Entries.GetSnapshot("KeepThat", "ui", "rows"), 3)
    T.eq(ns.Entries.GetSnapshot("KeepThat", "ui", "nested.visible"), true)
    local r = ns.Evidence.CheckSnapshot({ kind = "snapshot", addon = "KeepThat", key = "ui", path = "rows", op = "eq", value = 3 })
    T.eq(r, "pass")
    local r2 = ns.Evidence.CheckSnapshot({ kind = "snapshot", addon = "KeepThat", key = "ui", path = "rows", op = "eq", value = 99 })
    T.eq(r2, "fail")
end)

finish()
