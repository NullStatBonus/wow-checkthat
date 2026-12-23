local ns, test, T, finish, H = dofile("tests/harness.lua")()
local st = H.stubClient({})
H.plain(ns)

local function body(line) return (tostring(line):gsub("^%d+%.%d+ %[[^%]]*%] ", "")) end -- the line without its time, counter and addon tag
local function tagOf(line) return tostring(line):match("^%d+%.%d+ %[([^%]]*)%] ") end
local function bind(open, now)
    local list, t = {}, { now = now or 100, open = open ~= false }
    ns.Errors.Bind(list, function() return t.now end, function() return t.open end)
    return list, t
end

test("an error is one line while a run is open", function()
    local list = bind()
    T.eq(ns.Errors.Record("Interface\\AddOns\\X\\a.lua:3: boom"), true)
    T.eq(body(list[1]), "Interface\\AddOns\\X\\a.lua:3: boom")
    T.eq(ns.Errors.Count(), 1)
end)

test("nothing is recorded when no run is open", function()
    local list = bind(false)
    T.eq(ns.Errors.Record("boom"), false); T.eq(#list, 0)
end)

test("each line names the addon whose file path the message carries", function()
    local list = bind()
    ns.Errors.Record("Interface\\AddOns\\KeepThat\\Core.lua:12: boom")
    ns.Errors.Record("Interface/AddOns/DontDoThat/Log.lua:3: boom")
    ns.Errors.Record("[string \"x\"]:1: no path")
    ns.Errors.Record("Interface\\AddOns\\KeepThat\\Libs\\Ace\\a.lua:9: from a library")
    T.eq(tagOf(list[1]), "KeepThat"); T.eq(tagOf(list[2]), "DontDoThat"); T.eq(tagOf(list[3]), "?")
    T.eq(tagOf(list[4]), "KeepThat", "a library inside an addon is the addon's")
    ns.Errors.Record(("x"):rep(500) .. "Interface\\AddOns\\Late\\a.lua")
    T.eq(tagOf(list[5]), "Late", "the tag is read before the cut"); T.eq(#body(list[5]), ns.Errors.LEN)
end)

test("a message is cut, flattened and made text", function()
    local list = bind()
    ns.Errors.Record(("x"):rep(500)); T.eq(#body(list[1]), ns.Errors.LEN)
    ns.Errors.Record("a\nb\tc"); T.eq(body(list[2]), "a b c")
    ns.Errors.Record({}); T.ok(body(list[3]):find("^table:"), list[3])
    ns.Errors.Record(nil); T.eq(body(list[4]), "nil")
end)

test("the list keeps the newest lines", function()
    local list, t = bind()
    for i = 1, 250 do
        if i % 20 == 0 then t.now = t.now + 1 end
        ns.Errors.Record("e" .. i)
    end
    T.eq(#list, ns.Errors.MAX); T.eq(body(list[#list]), "e250")
end)

test("a flood is limited each second and the debug log says so once", function()
    local list, t = bind()
    local entries = {}
    ns.Log.Bind({ entries = entries, enabled = true }, function() return true end, function() return t.now end)
    for i = 1, 300 do ns.Errors.Record("e" .. i) end
    T.eq(#list, ns.Errors.RATE)
    T.eq(ns.Errors.Record(setmetatable({}, { __tostring = function() error("formatted a dropped error") end })), false)
    local dropped = 0
    for _, e in ipairs(entries) do if tostring(e.msg):find("dropped errors", 1, true) then dropped = dropped + 1 end end
    T.eq(dropped, 1)
    t.now = t.now + 1
    T.eq(ns.Errors.Record("later"), true)
end)

test("the handler records and passes the error and its results on", function()
    local list = bind()
    local seen
    local h = ns.Errors.Handler(function(msg, extra) seen = { msg, extra }; return "r1", "r2" end)
    local a, b = h("boom", 7)
    T.eq(seen[1], "boom"); T.eq(seen[2], 7); T.eq(a, "r1"); T.eq(b, "r2"); T.eq(body(list[1]), "boom")
end)

test("a previous handler that raises is contained: we record, say so, and never raise in the game's handler", function()
    local list, t = bind()
    local entries = {}
    ns.Log.Bind({ entries = entries, enabled = true }, function() return true end, function() return t.now end)
    local h = ns.Errors.Handler(function(msg) error("again: " .. msg, 0) end)
    local ok, a = pcall(h, "boom")
    T.eq(ok, true, "no error escapes our handler"); T.eq(a, nil); T.eq(body(list[1]), "boom")
    local said = false
    for _, e in ipairs(entries) do if tostring(e.msg):find("previous error handler raised", 1, true) then said = true end end
    T.ok(said, "the debug log says the earlier handler raised")
end)

test("recording never raises, even when the debug log does", function()
    bind()
    local real = ns.Log.Record
    ns.Log.Record = function() error("log broke") end
    T.eq(pcall(ns.Errors.Record, "boom"), true)
    ns.Log.Record = real
end)

test("an error handler chained over ours does not record twice", function()
    local list = bind()
    local ours = ns.Errors.Handler(function() end)
    local theirs = ns.Errors.Handler(ours) -- ours placed over ours, as after a second hook
    theirs("boom")
    T.eq(#list, 1)
end)

test("a handler that calls the installed handler cannot recurse through the same wrapper", function()
    local list = bind()
    local wrapper, calls = nil, 0
    wrapper = ns.Errors.Handler(function()
        calls = calls + 1
        if calls < 5 then wrapper("nested") end
        return "forwarded"
    end)
    T.eq(wrapper("first"), "forwarded")
    T.eq(calls, 1)
    T.eq(#list, 1)
    T.eq(wrapper("second"), "forwarded")
    T.eq(calls, 2)
    T.eq(#list, 2)
end)

test("release restores only a handler CheckThat still owns", function()
    bind()
    local old, other = function() end, function() end
    _G.seterrorhandler(old)
    T.eq(ns.Errors.Hook(), true)
    ns.Adapter.ReleaseErrors()
    T.eq(_G.geterrorhandler(), old)
    T.eq(ns.Errors.HookState(), "off")
    T.eq(ns.Errors.Hook(), true)
    _G.seterrorhandler(other)
    ns.Adapter.ReleaseErrors()
    T.eq(_G.geterrorhandler(), other)
end)

test("the hook sets the handler once and sets it again when another addon replaced it", function()
    local list = bind()
    local sets = 0
    local realSet = _G.seterrorhandler
    _G.seterrorhandler = function(fn) sets = sets + 1; realSet(fn) end
    T.eq(ns.Errors.HookState(), "off")
    T.eq(ns.Errors.Hook(), true); T.eq(sets, 1); T.eq(ns.Errors.HookState(), "current")
    T.eq(ns.Errors.Hook(), true); T.eq(sets, 1, "still ours: nothing to set")
    local theirs = function() end
    realSet(theirs)
    T.eq(ns.Errors.HookState(), "replaced")
    T.eq(ns.Errors.Hook(), true); T.eq(sets, 2); T.eq(ns.Errors.HookState(), "current")
    local handler = _G.geterrorhandler()
    pcall(handler, "boom"); T.eq(body(list[1]), "boom", "the installed handler records")
    _G.seterrorhandler = realSet
end)

test("without error handler functions the hook does nothing and does not raise", function()
    local get, set = _G.geterrorhandler, _G.seterrorhandler
    _G.seterrorhandler = nil
    T.eq(ns.Errors.Hook(), nil)
    _G.seterrorhandler = set; _G.geterrorhandler = nil
    T.eq(ns.Errors.Hook(), nil); T.eq(ns.Errors.HookState(), "off")
    _G.geterrorhandler = get
    _G.geterrorhandler = function() error("no") end
    T.eq(ns.Errors.Hook(), nil)
    _G.geterrorhandler = get
end)

-- BugGrabber takes the one handler slot and turns seterrorhandler into a no-op (docs/contracts.md).
local function takeSlotLikeBugGrabber()
    local grab = function() end
    local realSet = _G.seterrorhandler
    realSet(grab)
    local real = realSet
    _G.seterrorhandler = function() end
    return grab, real
end
test("the debug log names the handler state when it changes, once", function()
    local list, t = bind()
    local entries = {}
    ns.Log.Bind({ entries = entries, enabled = true }, function() return true end, function() return t.now end)
    _G.seterrorhandler(function() end)
    ns.Errors.Hook(); ns.Errors.Hook()
    local n, last = 0
    for _, e in ipairs(entries) do if tostring(e.msg):find("handler ", 1, true) then n = n + 1; last = e.msg end end
    T.eq(n, 1, "unchanged state is not logged again"); T.ok(last:find("handler current", 1, true), tostring(last))
end)

test("a no-op seterrorhandler is noticed: the hook reports blocked, not set", function()
    local list = bind()
    local grab, real = takeSlotLikeBugGrabber()
    local hooked, why = ns.Errors.Hook()
    T.eq(hooked, nil); T.eq(why, "blocked"); T.eq(ns.Errors.HookState(), "blocked")
    _G.seterrorhandler = real
    T.eq(ns.Errors.Hook(), true, "once the slot can be set again, it is"); T.eq(ns.Errors.HookState(), "current")
end)

test("with the handler blocked, errors are read from BugGrabber's counters", function()
    local list, t = bind()
    local db = { BugGrabberDB = { errors = { { message = "old", counter = 4 } } } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db)
    local grab, real = takeSlotLikeBugGrabber()
    ns.Errors.Hook()
    T.eq(ns.Errors.Sample(), 0, "the first call only takes the counters")
    db.BugGrabberDB.errors[1].counter = 6            -- a repeat of an old error: no new entry, the counter rises
    db.BugGrabberDB.errors[2] = { message = "new", counter = 1 }
    T.eq(ns.Errors.Sample(), 3)
    T.eq(body(list[1]), "old"); T.eq(body(list[2]), "old"); T.eq(body(list[3]), "new")
    T.eq(ns.Errors.Sample(), 0, "the same counters record nothing twice")
    _G.seterrorhandler = real
end)

test("sampling does nothing when our handler is current, with no run open, or without BugGrabber", function()
    local list, t = bind()
    local db = { BugGrabberDB = { errors = { { message = "x", counter = 1 } } } }
    ns.Errors.Bind(list, function() return t.now end, function() return t.open end, db)
    _G.seterrorhandler(function() end) -- some other handler; ours is set next
    ns.Errors.Hook()
    T.eq(ns.Errors.HookState(), "current")
    ns.Errors.Sample(); db.BugGrabberDB.errors[1].counter = 9
    T.eq(ns.Errors.Sample(), 0, "our handler sees errors itself")
    t.open = false
    T.eq(ns.Errors.Sample(), 0)
    ns.Errors.Bind(list, function() return t.now end, function() return true end, {})
    T.eq(ns.Errors.Sample(), 0, "no BugGrabber, nothing to read")
end)

test("rebase makes the next sample take new counters, so errors before the run do not count", function()
    local list, t = bind()
    local db = { BugGrabberDB = { errors = { { message = "x", counter = 1 } } } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db)
    local grab, real = takeSlotLikeBugGrabber()
    ns.Errors.Hook(); ns.Errors.Sample()
    db.BugGrabberDB.errors[1].counter = 5
    ns.Errors.Rebase()
    T.eq(ns.Errors.Sample(), 0); T.eq(#list, 0)
    _G.seterrorhandler = real
end)

test("with nothing recording, judging a result records a line, so silence cannot pass", function()
    local list, t = bind()
    local real = _G.seterrorhandler
    _G.seterrorhandler = function() end      -- blocked, and no BugGrabber to read
    _G.geterrorhandler()                       -- the slot holds some other handler
    ns.Errors.Bind(list, function() return t.now end, function() return true end, {})
    T.eq(ns.Errors.Covered(), false)
    T.eq(ns.Errors.Check(), true); T.ok(list[1]:find("cannot see Lua errors", 1, true), list[1])
    T.eq(tagOf(list[1]), "CheckThat", "the line is ours, whatever its text")
    _G.seterrorhandler = real
    ns.Errors.Hook()
    T.eq(ns.Errors.Covered(), true); T.eq(ns.Errors.Check(), false, "covered: nothing added")
    local db = { BugGrabberDB = { errors = {} } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db)
    _G.seterrorhandler(function() end)         -- another addon's handler: not ours
    T.eq(ns.Errors.Covered(), true, "BugGrabber's list is readable")
end)

test("sampling compares whole snapshots: a message BugGrabber dropped starts again, and the rate limit applies to the rises", function()
    local list, t = bind()
    local db = { BugGrabberDB = { errors = { { message = "e", counter = 9 } } } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db)
    local real = _G.seterrorhandler
    _G.seterrorhandler(function() end); _G.seterrorhandler = function() end
    ns.Errors.Hook(); ns.Errors.Sample()
    db.BugGrabberDB.errors = {}                         -- cleared
    ns.Errors.Sample()
    db.BugGrabberDB.errors = { { message = "e", counter = 1 } }  -- raised again after the clear
    T.eq(ns.Errors.Sample(), 1, "the first occurrence after a clear is seen")
    db.BugGrabberDB.errors[1].counter = 41             -- 40 rises at once
    T.eq(ns.Errors.Sample(), ns.Errors.RATE - 1, "limited to the rate, one line already used")
    _G.seterrorhandler = real
end)

test("every line is different, so a list of the same error can still show where a step began", function()
    local list, t = bind()
    for _ = 1, 4 do ns.Errors.Record("CheckThat self-test error") end
    local seen = {}
    for _, l in ipairs(list) do T.ok(not seen[l], "a repeated line: " .. l); seen[l] = true end
    T.ok(list[1]:find("^%d+%.%d+ %[%?%] CheckThat self%-test error$"), list[1])
    -- the absence check that was unverified in a real run (four identical lines) now has a boundary
    local plan = { logs = { q = { global = "DB", path = "errors", format = "strings", quiet = true } } }
    local a = { kind = "log", source = "q", pattern = ".", absent = true }
    local env = { DB = { errors = list } }
    local snaps = ns.Evidence.Snapshot(plan, env, { assertions = { a } })
    T.eq((ns.Evidence.CheckLog(a, snaps, plan, env)), "pass", "no new error since the step opened")
    ns.Errors.Record("later")
    T.eq((ns.Evidence.CheckLog(a, snaps, plan, env)), "fail", "an error after it opened")
end)

test("a plan can ask for one addon's errors with the documented pattern", function()
    local list = bind()
    local plan = { logs = { q = { global = "DB", path = "errors", format = "strings", quiet = true } } }
    local a = { kind = "log", source = "q", pattern = "%[KeepThat%]", absent = true }
    local env = { DB = { errors = list } }
    local snaps = ns.Evidence.Snapshot(plan, env, { assertions = { a } })
    ns.Errors.Record("Interface\\AddOns\\Other\\a.lua:1: boom")
    T.eq((ns.Evidence.CheckLog(a, snaps, plan, env)), "pass", "an error of another addon does not fail it")
    ns.Errors.Record("Interface\\AddOns\\KeepThat\\a.lua:1: boom")
    T.eq((ns.Evidence.CheckLog(a, snaps, plan, env)), "fail", "an error of the addon does")
end)

test("the first error of a step keeps a short call stack, with the key of its line", function()
    local list, t = bind(); local stacks = {}
    ns.Errors.Bind(list, function() return t.now end, function() return true end, nil, stacks)
    local real = _G.debugstack
    _G.debugstack = function() return "A.lua:1\nB.lua:2" end
    local h = ns.Errors.Handler(function() end)
    h("e1"); h("e2")
    T.eq(#list, 2); T.eq(#stacks, 1, "one stack for the step")
    T.eq(stacks[1]:match("^(%S+) "), list[1]:match("^(%S+) "), "same time and counter as the error line")
    T.ok(stacks[1]:find("A.lua:1 / B.lua:2", 1, true), stacks[1])
    ns.Errors.StepStarted(); h("e3"); T.eq(#stacks, 2, "the next step keeps one again")
    _G.debugstack = function() return ("s"):rep(2000) end
    ns.Errors.StepStarted(); h("e4")
    T.eq(#stacks[3]:gsub("^%S+ ", ""), ns.Errors.STACK, "cut")
    for _ = 1, 30 do ns.Errors.StepStarted(); h("more") end
    T.eq(#stacks, ns.Errors.STACKS, "the newest are kept")
    _G.debugstack = real
end)

test("a stack that cannot be read keeps nothing and never stops the error from being recorded", function()
    local list, t = bind(); local stacks = {}
    ns.Errors.Bind(list, function() return t.now end, function() return true end, nil, stacks)
    local real = _G.debugstack
    _G.debugstack = function() error("no stack") end
    T.eq(ns.Errors.Record("boom", ns.Adapter.Stack), true); T.eq(#stacks, 0)
    _G.debugstack = nil
    T.eq(ns.Adapter.Stack(), nil); T.eq(ns.Errors.Record("boom", ns.Adapter.Stack), true); T.eq(#stacks, 0)
    _G.debugstack = function() return "later" end
    ns.Errors.Record("boom", ns.Adapter.Stack); T.eq(#stacks, 1, "a failed read did not use up the step's stack")
    _G.debugstack = real
end)

test("with the handler blocked, the stack comes from BugGrabber's entry", function()
    local list, t = bind(); local stacks = {}
    local db = { BugGrabberDB = { errors = { { message = "old", counter = 1, stack = "OLD" } } } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db, stacks)
    local grab, real = takeSlotLikeBugGrabber()
    ns.Errors.Hook(); ns.Errors.Sample()
    db.BugGrabberDB.errors[2] = { message = "new", counter = 1, stack = "Foo.lua:1\nBar.lua:2" }
    T.eq(ns.Errors.Sample(), 1); T.eq(#stacks, 1)
    T.ok(stacks[1]:find("Foo.lua:1 / Bar.lua:2", 1, true), stacks[1])
    _G.seterrorhandler = real
end)

test("another addon taking the handler is noticed: set again at most once a second, logged a few times", function()
    local list, t = bind()
    local entries = {}
    ns.Log.Bind({ entries = entries, enabled = true }, function() return true end, function() return t.now end)
    local sets, realSet = 0, _G.seterrorhandler
    _G.seterrorhandler = function(fn) sets = sets + 1; realSet(fn) end
    ns.Errors.Hook(); T.eq(sets, 1)
    T.eq(ns.Errors.Watch(), false, "ours is still the handler"); T.eq(sets, 1)
    realSet(function() end)                      -- another addon takes the slot
    T.eq(ns.Errors.Watch(), true); T.eq(sets, 2); T.eq(ns.Errors.HookState(), "current")
    realSet(function() end)
    T.eq(ns.Errors.Watch(), false, "not again in the same second"); T.eq(sets, 2)
    t.now = t.now + 1
    T.eq(ns.Errors.Watch(), true); T.eq(sets, 3)
    for _ = 1, 10 do t.now = t.now + 1; realSet(function() end); ns.Errors.Watch() end
    local said = 0
    for _, e in ipairs(entries) do if tostring(e.msg):find("took the error handler", 1, true) then said = said + 1 end end
    T.eq(said, 5, "a fight between two addons cannot flood the debug log")
    for _ = 1, 40 do t.now = t.now + 1; realSet(function() end); ns.Errors.Watch() end
    T.ok(sets <= 2 + ns.Errors.REHOOKS, "the number of wrappers is bounded: " .. sets)
    t.open = false; realSet(function() end); t.now = t.now + 1
    T.eq(ns.Errors.Watch(), false, "nothing is watched with no run open")
    _G.seterrorhandler = realSet
end)

test("blind says so only while a run is open and nothing records errors", function()
    local list, t = bind()
    local real = _G.seterrorhandler
    _G.seterrorhandler = function() end
    ns.Errors.Hook()                                  -- blocked, and no BugGrabber
    T.eq(ns.Errors.Blind(), true)
    t.open = false; T.eq(ns.Errors.Blind(), false)
    t.open = true; ns.Errors.Bind(list, function() return t.now end, function() return true end, { BugGrabberDB = { errors = {} } })
    T.eq(ns.Errors.Blind(), false, "BugGrabber's list can be read")
    _G.seterrorhandler = real
end)

test("the kept stack starts at the code that raised the error, not at our own handler frames", function()
    local list, t = bind(); local stacks = {}
    ns.Errors.Bind(list, function() return t.now end, function() return true end, nil, stacks)
    local real = _G.debugstack
    _G.debugstack = function()
        return "[Interface/AddOns/CheckThat/Model/Errors.lua]:45: in function <x>\n[C]: in function 'pcall'\n"
            .. "[Interface/AddOns/CheckThat/Model/Errors.lua]:83: in function <y>\n[C]: in function 'pcall'\n"
            .. "[Interface/AddOns/KeepThat/Bags.lua]:12: in function 'Sort'\n[Interface/AddOns/CheckThat/Model/Errors.lua]:1: later"
    end
    ns.Errors.Record("boom", ns.Adapter.Stack)
    T.ok(stacks[1]:find("%d+%.%d+ %[Interface/AddOns/KeepThat/Bags.lua%]:12", 1), stacks[1])
    T.ok(stacks[1]:find("Errors.lua]:1: later", 1, true), "only the leading frames go")
    -- a stack that BugGrabber kept is not ours to trim
    ns.Errors.StepStarted()
    ns.Errors.Record("bang", "[C]: in function 'pcall' / [x]:1")
    T.ok(stacks[2]:find("%d+%.%d+ %[C%]: in function 'pcall'"), stacks[2])
    _G.debugstack = real
end)

test("client error frame observes once without owning the global handler", function()
    ns.Adapter.ReleaseErrors()
    local list, t = bind()
    local prior, observer, hooks = geterrorhandler(), nil, 0
    local frame = { DisplayMessageInternal = function() end }
    H.stub(_G, "ScriptErrorsFrame", frame)
    H.stub(_G, "hooksecurefunc", function(f, method, fn)
        T.eq(f, frame); T.eq(method, "DisplayMessageInternal")
        hooks, observer = hooks + 1, fn
    end)
    T.eq(ns.Errors.Hook(), true)
    T.eq(geterrorhandler(), prior)
    T.eq(ns.Errors.Covered(), true)
    observer(frame, "warning", 1)
    observer(frame, "Interface/AddOns/Test/file.lua:2: boom", 0, "stack", "private locals")
    T.eq(#list, 1); T.eq(tagOf(list[1]), "Test")
    ns.Adapter.ReleaseErrors()
    observer(frame, "idle", 0)
    T.eq(#list, 1)
    T.eq(ns.Errors.Hook(), true); T.eq(hooks, 1)
    H.stub(_G, "geterrorhandler", function() return frame.DisplayMessageInternal end)
    T.eq(ns.Errors.Covered(), false)
    T.eq(ns.Errors.Check(), true)
    ns.Adapter.ReleaseErrors()
end)

test("a filtered error check cannot pass during a blind interval or across recovery", function()
    local list = bind()
    local state = "current"
    H.stub(ns.Adapter, "ErrorHookState", function() return state end)
    local env = { CheckThatDB = { global = { errors = list } } }
    local plan = { logs = { errors = { global = "CheckThatDB", path = "global.errors", format = "strings", quiet = true } } }
    local a = { kind = "log", source = "errors", pattern = "%[Target%]", absent = true }
    local function snapshot() return ns.Evidence.Snapshot(plan, env, { assertions = {a} }) end
    local function result(snaps) return (ns.Evidence.CheckLog(a, snaps, plan, env)) end
    local before = snapshot()
    state = "blocked"
    ns.Errors.Check()
    local during = snapshot()
    T.eq(result(during), "unverified")
    state = "current"
    ns.Errors.Check()
    T.eq(result(before), "unverified")
    T.eq(result(during), "unverified")
    T.eq(result(snapshot()), "pass")
    ns.Errors.Record("boom", nil, "Target")
    T.eq(result(before), "fail", "a real error remains decisive")
end)

test("blind ticks keep one line per step and a new line after recovery", function()
    local list, t = bind()
    local state = "blocked"
    H.stub(ns.Adapter, "ErrorHookState", function() return state end)
    T.eq(ns.Errors.Check(), true)
    for _ = 1, 120 do
        t.now = t.now + 1
        T.eq(ns.Errors.Check(), false)
    end
    T.eq(#list, 1)
    ns.Errors.StepStarted()
    T.eq(ns.Errors.Check(), true)
    T.eq(ns.Errors.Check(), false)
    state = "current"
    T.eq(ns.Errors.Check(), false)
    state = "blocked"
    T.eq(ns.Errors.Check(), true)
    T.eq(#list, 3)
    T.ok(list[1] ~= list[2] and list[2] ~= list[3])
end)

test("an idle execution warning leaves the in-run warning armed", function()
    local list, t = bind(false)
    local msg = "insecure scripts exceeded execution limit for addon CheckThat"
    H.stub(ns, "Log", { Record = function() ns.Errors.Warning("LUA_WARNING", msg) end })
    ns.Errors.Warning("LUA_WARNING", msg)
    T.eq(#list, 0)
    t.open = true
    ns.Errors.Warning("LUA_WARNING", msg)
    ns.Errors.Warning("LUA_WARNING", msg)
    T.eq(#list, 1)
    T.eq(body(list[1]), "CheckThat exceeded the script execution limit")
end)

test("a failed client observer cannot prove clean execution", function()
    bind()
    H.stub(_G, "ScriptErrorsFrame", { DisplayMessageInternal = function() end })
    H.stub(_G, "hooksecurefunc", function() error("unavailable") end)
    local prior = geterrorhandler()
    ns.Errors.Hook()
    T.eq(geterrorhandler(), prior)
    T.eq(ns.Errors.Blind(), true)
    ns.Adapter.ReleaseErrors()
end)


-- #1002: coverage, and the player's check of it.
local function frameClient()
    ns.Adapter.ReleaseErrors()
    local list, t = bind()
    local real, realGet = _G.geterrorhandler(), _G.geterrorhandler
    local c = { list = list, t = t, shown = 0 }
    local frame = { DisplayMessageInternal = function() end }
    H.stub(_G, "ScriptErrorsFrame", frame)
    H.stub(_G, "hooksecurefunc", function(f, method, fn)
        local original = f[method]
        f[method] = function(...) original(...); fn(...) end
    end)
    c.forwarding = function(msg) c.shown = c.shown + 1; frame:DisplayMessageInternal(msg, 0) end
    c.swallowing = function() end
    local handler = real
    H.stub(_G, "geterrorhandler", function() return handler end)
    c.set = function(fn) handler = fn end
    return c
end
local function check() return ns.Slash.Run("checkerrors", {}) end
local RECEIVED = "CheckThat received the test error. It can see Lua errors."
local MISSED = "CheckThat did not receive the test error. Do not rely on error checks now."
local CHANGED = "CheckThat received the test error, but another addon changed the error handler. Reload before you use error checks."

test("a forwarding handler is unconfirmed until a message arrives, and the marker is not an error", function()
    local c = frameClient()
    c.set(c.forwarding)
    ns.Errors.Hook()
    T.eq(ns.Errors.Coverage(), "unconfirmed"); T.eq(ns.Errors.Covered(), true)
    T.eq(c.shown, 0, "nothing is sent without the command")
    local out = check()
    T.same(out, { RECEIVED, "The game may show the test error." })
    T.eq(c.shown, 1); T.eq(#c.list, 0, "the marker is not recorded"); T.eq(ns.Errors.Coverage(), "confirmed")
end)
test("a real error through the error frame confirms coverage", function()
    local c = frameClient()
    c.set(c.forwarding)
    ns.Errors.Hook()
    geterrorhandler()("Interface/AddOns/Test/a.lua:1: boom")
    T.eq(#c.list, 1); T.eq(ns.Errors.Coverage(), "confirmed")
end)
test("a handler installed first that swallows errors stays unconfirmed", function()
    local c = frameClient()
    c.set(c.swallowing)
    ns.Errors.Hook()
    T.eq(check()[1], MISSED)
    T.eq(ns.Errors.Coverage(), "unconfirmed"); T.eq(#c.list, 0)
end)
test("a new handler starts again, and one set after the watch blocks coverage", function()
    local c = frameClient()
    c.set(c.forwarding)
    ns.Errors.Hook(); check()
    c.set(c.swallowing)
    T.eq(ns.Errors.Coverage(), "blocked")
    T.eq(check()[1], MISSED)
    c.set(c.forwarding)
    T.eq(ns.Errors.Coverage(), "unconfirmed", "the earlier message no longer counts")
    c.set(function(msg) c.forwarding(msg) end)
    T.eq(check()[1], CHANGED); T.eq(ns.Errors.Coverage(), "blocked")
    ns.Adapter.ReleaseErrors()
    H.stub(_G, "ScriptErrorsFrame", { DisplayMessageInternal = function() end })
    ns.Errors.Hook()
    T.eq(ns.Errors.Coverage(), "unconfirmed", "a new frame has passed nothing")
end)
test("a new error frame has passed nothing, even with the same handler", function()
    local c = frameClient()
    c.set(c.forwarding)
    ns.Errors.Hook(); check()
    H.stub(_G, "ScriptErrorsFrame", { DisplayMessageInternal = function() end })
    ns.Errors.Hook()
    T.eq(ns.Errors.Coverage(), "unconfirmed")
end)
test("after a reload the error frame must pass a message again", function()
    local c = frameClient()
    c.set(c.forwarding)
    ns.Errors.Hook(); check()
    T.eq(ns.Errors.Coverage(), "confirmed")
    -- A reload runs the file again: its state is gone and the game's frame has no hook of ours.
    H.stub(_G, "ScriptErrorsFrame", { DisplayMessageInternal = function() end })
    H.stub(ns, "Adapter", ns.Adapter)
    assert(loadfile("CheckThat/Core/Adapter.lua"))("CheckThat", ns)
    ns.Errors.Hook()
    T.eq(ns.Errors.Coverage(), "unconfirmed")
end)
test("with no run open the check leaves no hook behind", function()
    local list, t = bind(false)
    ns.Adapter.ReleaseErrors()
    local before = geterrorhandler()
    T.eq(check()[1], RECEIVED)
    T.eq(geterrorhandler(), before); T.eq(#list, 0)
end)
test("BugGrabber's list is confirmed coverage, and its copy of the marker is never a line", function()
    ns.Adapter.ReleaseErrors()
    local list, t = bind()
    local db = { BugGrabberDB = { errors = {} } }
    ns.Errors.Bind(list, function() return t.now end, function() return true end, db)
    local grab, real = takeSlotLikeBugGrabber()
    local grabbing = function(msg) table.insert(db.BugGrabberDB.errors, { message = msg, counter = 1 }) end
    real(grabbing)
    ns.Errors.Hook(); ns.Errors.Sample()
    T.eq(ns.Errors.Coverage(), "confirmed")
    T.eq(check()[1], RECEIVED)
    grabbing("Interface/AddOns/Test/a.lua:1: after")
    T.eq(ns.Errors.Sample(), 1); T.eq(#list, 1); T.ok(list[1]:find("after", 1, true), list[1])
    real(function() end)
    db.BugGrabberDB = nil
    T.eq(ns.Errors.Coverage(), "blocked")
    _G.seterrorhandler = real
end)
finish()
