local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.stubClient({ toc = 16000 })
H.plain(ns)
local Replay = dofile("tests/replay.lua")

local function step(id, extra)
    local s = { id = id, title = id, action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
local function log(line, label) return { kind = "log", source = "debug", equals = line, scope = "attempt", label = label or line } end
local function plan(steps)
    return assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "CheckThat", title = "t",
        logs = { debug = { global = "CheckThatDB", path = "global.log.entries", format = "entries", cap = 300 } },
        sections = { { id = "s", title = "S", steps = steps } } }))
end
local function has(list, text)
    for _, t in ipairs(list) do if t:find(text, 1, true) then return true end end
    return false
end
local function fresh() ns.App.db = nil end

test("the 0.17 plan replays with no problem", function()
    local f = io.open("build/plans/checkthat-0.17.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s, { hooks = dofile("tests/replay/checkthat-0.17.lua") })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 20)
end)

test("the 0.20 plan replays with no problem", function()
    local f = io.open("build/plans/checkthat-0.20.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s)
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 14)
end)

test("the 0.20.1 plan replays with no problem", function()
    local f = io.open("build/plans/checkthat-0.20.1.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s, { hooks = dofile("tests/replay/checkthat-0.20.1.lua") })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 9)
end)

test("the sounds plan replays with no problem (#229)", function()
    local f = io.open("build/plans/sounds.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s, { hooks = dofile("tests/replay/sounds.lua") })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 20)
end)

test("the Forever probe accepts early NPC evidence only on Forever", function()
    local file = assert(io.open("build/plans/ctprobe-forever.ct", "rb"))
    local plan = file:read("*a")
    file:close()
    local hooks = dofile("tests/replay/ctprobe-forever.lua")
    local out = Replay.run(ns, plan, { hooks = hooks, interface = 16001 })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.warnings, 0, table.concat(out.warnings, "; "))
    T.eq(#out.trace, 3)
    T.eq(#Replay.run(ns, plan, { hooks = hooks, interface = 11509 }).trace, 0)
end)

-- The CTProbe v19 collection plans (#424): every step settles once the readers' flags are set, on each client.
for _, c in ipairs({
    { "collect-session", 21, 21 }, { "collect-fresh", 4, 5 }, { "collect-checks", 6, 5 }, { "collect-retry", 4, 4 }, { "collect-v20", 7, 6 }, { "collect-v21", 10, 10 }, { "ctprobe-session", 3, 3 },
}) do
    test("the " .. c[1] .. " plan replays on both clients with no problem (#424)", function()
        local f = io.open("build/plans/" .. c[1] .. ".ct", "rb"); local s = f:read("*a"); f:close()
        local hooks = dofile("tests/replay/" .. c[1] .. ".lua")
        local forever = Replay.run(ns, s, { hooks = hooks, interface = 16000 })
        T.eq(#forever.problems, 0, table.concat(forever.problems, "; "))
        T.eq(#forever.trace, c[2])
        local era = Replay.run(ns, s, { hooks = hooks, interface = 11500 })
        T.eq(#era.problems, 0, table.concat(era.problems, "; "))
        T.eq(#era.trace, c[3])
    end)
end

-- The comparison with the simulator (#1108): a different answer is a fail, never unverified, because ct drift leaves unverified steps out.
test("the compare-forever plan passes on equal answers and fails on a different one (#1108)", function()
    local f = io.open("build/plans/compare-forever.ct", "rb"); local s = f:read("*a"); f:close()
    local hooks = dofile("tests/replay/compare-forever.lua")
    local out = Replay.run(ns, s, { hooks = hooks, interface = 16001 })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 118)
    hooks.wrong = { ["scroll.range"] = "(200 100 50 true)" }
    local other = Replay.run(ns, s, { hooks = hooks, interface = 16001 })
    T.eq(hooks.verdict, "fail")
    T.eq(#other.trace, 118, "the plan goes on after a different answer")
    T.eq(#Replay.run(ns, s, { hooks = hooks, interface = 11509 }).trace, 0, "no step on Classic Era")
end)
test("the compare-era plan passes on equal answers, on Classic Era only (#1108)", function()
    local f = io.open("build/plans/compare-era.ct", "rb"); local s = f:read("*a"); f:close()
    local hooks = dofile("tests/replay/compare-forever.lua")
    hooks.wrong = {}
    local out = Replay.run(ns, s, { hooks = hooks, interface = 11509 })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(#out.trace, 114)
    T.eq(#Replay.run(ns, s, { hooks = hooks, interface = 16001 }).trace, 0, "no step on Forever")
end)
test("the sample-layout plan passes on equal answers on both clients, and fails when one case differs (#1108)", function()
    local f = io.open("build/plans/sample-layout.ct", "rb"); local s = f:read("*a"); f:close()
    local hooks = dofile("tests/replay/compare-forever.lua")
    for _, interface in ipairs({ 11509, 16001 }) do
        local out = Replay.run(ns, s, { hooks = hooks, interface = interface })
        T.eq(#out.problems, 0, table.concat(out.problems, "; ")); T.eq(#out.trace, 2)
    end
    hooks.wrong = { layout = "(3000 compared 1 different 0 errors 0 unstable)" }
    hooks.late = 40
    Replay.run(ns, s, { hooks = hooks, interface = 11509 })
    T.eq(hooks.verdict, "fail")
end)

-- The tours of the lasting probe (#1134): each card settles when the journal has noted its situation, and passes at the start when it was noted before.
for _, c in ipairs({ { "journal-new", 16 }, { "journal-low", 24 }, { "journal-high", 25 }, { "journal-together", 9 } }) do
    test("the " .. c[1] .. " tour replays on both clients with no problem (#1134)", function()
        local f = io.open("build/plans/" .. c[1] .. ".ct", "rb"); local s = f:read("*a"); f:close()
        for _, interface in ipairs({ 16001, 11509 }) do
            local out = Replay.run(ns, s, { hooks = dofile("tests/replay/journal.lua"), interface = interface })
            T.eq(#out.problems, 0, table.concat(out.problems, "; "))
            T.eq(#out.trace, c[2])
        end
    end)
end

test("a within check in attempt scope replays and settles (#280)", function()
    fresh()
    local seqA = { kind = "log-sequence", source = "debug", scope = "attempt", label = "in time",
        sequence = { { contains = "[w] first" }, { contains = "[w] second", within = 5 } } }
    local out = Replay.run(ns, plan({ step("w", { auto = true, timeout = 30, verify = { "assertions" }, assertions = { seqA } }) }), { hooks = { action = {
        w = function(R)
            local g = R.env.CheckThatDB.global
            g.log = g.log or {}; g.log.entries = g.log.entries or {}
            local e = g.log.entries
            e[#e + 1] = { t = 100, msg = "[w] first" }
            e[#e + 1] = { t = 102, msg = "[w] second" }
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the timed sequence passes: " .. tostring(a and a.verdict))
        end } } })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
end)

test("a call refused in combat runs again when combat ends, and the step then passes (#225)", function()
    fresh()
    local fact = { kind = "fact", source = "facts", addon = "CheckThat", key = "entry.selftest.add", op = "eq", value = 5, label = "five" }
    local s = assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "CheckThat", title = "t",
        logs = { facts = { global = "CheckThatDB", path = "global.facts", format = "strings" } },
        sections = { { id = "s", title = "S", steps = {
            step("fight", { auto = true, timeout = 30, verify = { "assertions" }, assertions = { { kind = "state", probe = "in-combat", op = "eq", value = true } } }),
            step("call", { verify = { "player", "assertions" }, call = { addon = "CheckThat", entry = "selftest.add", args = { 2, 3 } }, assertions = { fact } }),
        } } } }))
    local seen = {}
    local out = Replay.run(ns, s, { hooks = { action = {
        fight = function(R)
            R.env.InCombat = function() return true end
            R.env.InCombatLockdown = function() return true end -- the dispatcher sees the same combat as the probe
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the fight step passes in combat")
        end,
        call = function(R)
            local rec = R.ns.App.OpenRecord().steps.call
            local a = rec.attempts[#rec.attempts]
            seen.wait, seen.first = a.callWait, R.env.CheckThatDB.global.facts[#R.env.CheckThatDB.global.facts]
            R.env.InCombat = function() return false end
            R.env.InCombatLockdown = function() return false end -- PLAYER_REGEN_ENABLED: the card refreshes
            R.App.Begin()
            seen.after = R.env.CheckThatDB.global.facts[#R.env.CheckThatDB.global.facts]
            seen.result = R.press("pass")
        end } } })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(seen.wait, true, "the call opened in combat and waits")
    T.eq(seen.first, "[CheckThat] entry.selftest.add=refused: in combat")
    T.eq(seen.after, "[CheckThat] entry.selftest.add=5", "called again after combat")
    T.eq(seen.result.verdict, "pass")
end)

test("a step that asserts its own result line is a problem", function()
    local out = Replay.run(ns, plan({ step("a", { verify = { "assertions" }, assertions = { log("[ct] step a pass") } }) }))
    T.ok(has(out.problems, "asserts the line its own result writes"), "named")
    T.ok(has(out.problems, "unverified"), "and the press leaves it unverified")
end)

test("an automatic step that never settles is a problem", function()
    local out = Replay.run(ns, plan({ step("a", { auto = true, timeout = 10, verify = { "assertions" },
        assertions = { { kind = "log", source = "debug", equals = "[ct] never written", absent = false, scope = "attempt", label = "x", diagnostic = false, } } }) }), { hooks = { action = { a = function() end } } })
    T.ok(has(out.problems, "has no result after its action"), table.concat(out.problems, "; "))
end)

test("checks the replay can write settle an automatic step and a manual one", function()
    local out = Replay.run(ns, plan({
        step("a", { auto = true, timeout = 10, verify = { "assertions" }, assertions = { log("[ct] one") } }),
        step("b", { verify = { "assertions" }, assertions = { log("[ct] two") } }) }))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.eq(out.trace[1], "a                    pass (auto)")
end)

test("a step the card shows twice is a warning, unless the hooks say it is meant", function()
    local steps = { step("a"), step("b") }
    local seen = false
    local hook = function(R) if not seen then seen = true; assert(R.App.Undo()) else R.press() end end
    local out = Replay.run(ns, plan(steps), { hooks = { action = { b = hook } } })
    T.ok(has(out.warnings, "a: the card shows this step a second time"), table.concat(out.warnings, "; "))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    seen = false
    local again = Replay.run(ns, plan(steps), { hooks = { revisits = { a = true, b = true }, action = { b = hook } } })
    T.eq(#again.warnings, 0, table.concat(again.warnings, "; "))
end)

test("an automatic step whose checks are never met is a problem", function()
    local out = Replay.run(ns, plan({ step("a", { auto = true, verify = { "assertions" }, assertions = { log("never has no ct prefix") } }) }))
    T.ok(has(out.problems, "a: the automatic step did not settle"), table.concat(out.problems, "; "))
    T.ok(has(out.warnings, "does not come from CheckThat"), "and the replay says why")
end)

test("a step that was never reached is a problem", function()
    local out = Replay.run(ns, plan({ step("a"), step("b") }), { hooks = { action = { a = function(R) R.press(); R.App.End() end } } })
    T.ok(has(out.problems, "b: never reached"), table.concat(out.problems, "; "))
end)
test("sample builds a line a Lua pattern matches", function()
    for _, pat in ipairs({ "^%[toast%] shown %d+$", "^%[merchant%] tinted [1-9]%d* of %d+ on page %d+$", "^%[toast%] move done at %u+ %-?%d+ %-?%d+$",
        "%[Other%]", "^%[recipes%] recipe probe: x source=.* stale=0 .*mismatches=0 ", "^%[opt%] %a+ on [^x]+$" }) do
        local s = Replay.sample(pat)
        T.ok(s and s:find(pat), pat .. " gave " .. tostring(s))
    end
    T.eq(Replay.sample("%1"), nil, "a back-reference has no sample")
end)

test("a plan that reads another addon's log replays with no hooks and says the evidence is assumed", function()
    local assertions = { { kind = "log", source = "debug", pattern = "^%[toast%] shown %d+$", scope = "attempt", label = "toast" },
        { kind = "log-sequence", source = "debug", scope = "attempt", label = "seq", sequence = { { contains = "first" }, { pattern = "^second %d$" } } } }
    local s = assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "KeepThat", title = "t",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings", cap = 300 } },
        sections = { { id = "s", title = "S", steps = { step("a", { auto = true, verify = { "assertions" }, assertions = assertions }) } } } }))
    local out = Replay.run(ns, s)
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.warnings, "evidence assumed"), table.concat(out.warnings, "; "))
end)

local function otherPlan(steps, cap)
    return assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "KeepThat", title = "t",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings", cap = cap or 300 },
            facts = { global = "CheckThatDB", path = "global.facts", format = "strings", cap = 300 } },
        sections = { { id = "s", title = "S", steps = steps } } }))
end
local function auto(id, assertions) return step(id, { auto = true, verify = { "assertions" }, timeout = 5, assertions = assertions }) end

test("a step that ends in Fail although the replay did what its checks need is a problem", function()
    local out = Replay.run(ns, otherPlan({ auto("a", { { kind = "log", source = "debug", contains = "x", scope = "attempt", label = "x" },
        { kind = "log", source = "debug", contains = "x", absent = true, scope = "attempt", label = "no x" } }) }))
    T.ok(has(out.problems, "a: the step failed"), table.concat(out.problems, "; "))
end)

test("a run-scoped absence check replays like an attempt-scoped one", function()
    local out = Replay.run(ns, otherPlan({ step("a"), auto("z", { { kind = "log", source = "debug", contains = "ok", scope = "run", label = "ok" },
        { kind = "log", source = "debug", contains = "boom", absent = true, scope = "run", label = "no boom" } }) }))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
end)

test("an async step passes at run start and is never shown; hooks can make a requirement unmet", function()
    local p = assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "KeepThat", title = "t",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings", cap = 300 } },
        requirements = { caster = { text = "This step needs a Mage.", class = { "MAGE" }, unmet = "inapplicable" } },
        sections = { { id = "s", title = "S", steps = {
            step("v", { auto = true, async = true, verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "version 2", label = "v" } } }),
            step("m", { requires = { "caster" } }), step("n") } } } }))
    local out = Replay.run(ns, p, { hooks = { unmet = { caster = true } } })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.trace, "v                    pass (at run start)"), table.concat(out.trace, " | "))
    T.ok(has(out.trace, "m                    inapplicable (This step needs a Mage.)"), table.concat(out.trace, " | "))
    local both = assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "KeepThat", title = "t",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings", cap = 300 } },
        requirements = { caster = { text = "This step needs a Mage.", class = { "MAGE" }, unmet = "inapplicable" } },
        sections = { { id = "s", title = "S", steps = {
            step("v", { requires = { "caster" }, auto = true, async = true, verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "version 2", label = "v" } } }),
            step("n") } } } }))
    local hb = Replay.run(ns, both, { hooks = { unmet = { caster = true } } })
    T.ok(has(hb.trace, "v                    inapplicable"), "an async step the hook makes unmet is not passed at start: " .. table.concat(hb.trace, " | "))
    local plain = Replay.run(ns, p)
    T.ok(has(plain.trace, "m                    pass"), "without the hook the step applies: " .. table.concat(plain.trace, " | "))
end)

test("the 0.21 plan replays with no problem", function()
    local f = io.open("build/plans/checkthat-0.21.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s)
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.trace, "ct2100.start         pass (at run start)"), table.concat(out.trace, " | "))
    local hooked = Replay.run(ns, s, { hooks = { unmet = { mage = true } } })
    T.eq(#hooked.problems, 0, table.concat(hooked.problems, "; "))
    T.ok(has(hooked.trace, "ct2100.mage          inapplicable"), table.concat(hooked.trace, " | "))
end)

test("the 1.1 plan replays with no problem, and its state step needs the game's answers", function()
    local f = io.open("build/plans/checkthat-1.1.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s, { hooks = dofile("tests/replay/checkthat-1.1.lua") })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.trace, "ct1100.within        pass (auto)"), table.concat(out.trace, " | "))
    T.ok(has(out.trace, "ct1100.state         pass (auto)"), table.concat(out.trace, " | "))
    local plain = Replay.run(ns, s)
    T.ok(#plain.problems > 0, "without the game's answers the state step stays unverified")
end)

test("the 1.1 probes and captures plan replays: a player step's call, a value kept across a reload (#67, #225)", function()
    local f = io.open("build/plans/checkthat-1.1-probes-captures.ct", "rb"); local s = f:read("*a"); f:close()
    local out = Replay.run(ns, s, { hooks = dofile("tests/replay/checkthat-1.1-probes-captures.lua") })
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    for _, line in ipairs({ "ct1101.combat        pass (auto)", "ct1101.call          pass", "ct1101.reload        pass (auto)", "ct1101.carry         pass (auto)" }) do
        T.ok(has(out.trace, line), line .. ": " .. table.concat(out.trace, " | "))
    end
    local plain = Replay.run(ns, s)
    T.ok(#plain.problems > 0, "without the game's answers the state steps stay unverified")
end)

test("the plan's own addon counts as loaded", function()
    local out = Replay.run(ns, otherPlan({ auto("a", { { kind = "state", probe = "addon-loaded", name = "KeepThat", op = "eq", value = true, scope = "attempt", label = "loaded" } }) }))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
end)

test("a fact made up for another addon is reported as assumed", function()
    local out = Replay.run(ns, otherPlan({ auto("a", { { kind = "fact", source = "facts", addon = "KeepThat", key = "k", op = "ge", value = 1, scope = "attempt", label = "k" } }) }))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.warnings, "evidence assumed"), table.concat(out.warnings, "; "))
end)

test("a count check gets as many lines as it needs, and none when it must be zero", function()
    local out = Replay.run(ns, otherPlan({ auto("a", { { kind = "log", source = "debug", contains = "x", count = { min = 3 }, scope = "attempt", label = "three" },
        { kind = "log", source = "debug", contains = "y", count = { exactly = 0 }, scope = "attempt", label = "no y" } }) }))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
end)

test("the written log keeps to the source's cap", function()
    local seq = { kind = "log-sequence", source = "debug", scope = "attempt", label = "two", sequence = { { contains = "first" }, { contains = "second" } } }
    local out = Replay.run(ns, otherPlan({ auto("a", { seq }), }, 1))
    T.ok(#out.problems > 0, "two lines cannot both sit in a log that holds one")
end)

test("a pattern that matches the step's own result line is a problem", function()
    local out = Replay.run(ns, plan({ step("a", { verify = { "assertions" }, assertions = { { kind = "log", source = "debug", pattern = "^%[ct%] step a %a+$", scope = "session", label = "own" } } }) }))
    T.ok(has(out.problems, "matches the line its own result writes"), table.concat(out.problems, "; "))
end)

test("sample finds a character for a class or set", function()
    for _, pat in ipairs({ "^%P$", "^[^!]$", "^[%]x]$", "^[%a_]+$" }) do
        local s = Replay.sample(pat)
        T.ok(s and s:find(pat), pat .. " gave " .. tostring(s))
    end
    T.eq(Replay.sample("^%z$"), nil)
end)

test("a check with no literal line is reported, not guessed", function()
    local s = assert(ns.Codec.Encode({ ct = 1, kind = "plan", addon = "KeepThat", title = "t",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings", cap = 300 } },
        sections = { { id = "s", title = "S", steps = { step("a", { auto = true, verify = { "assertions" }, timeout = 5,
            assertions = { { kind = "log", source = "debug", pattern = "%f[%w]", scope = "attempt", label = "x" } } }) } } } }))
    local out = Replay.run(ns, s)
    T.ok(has(out.warnings, "evidence not derived"), table.concat(out.warnings, "; "))
end)

-- #260: an absence check whose window is exact only because the log is below its cap, with few lines to spare.
local function capSteps()
    return { auto("a", { { kind = "log", source = "debug", contains = "x", count = { exactly = 8 }, scope = "attempt", label = "eight" } }),
        auto("b", { { kind = "log", source = "debug", contains = "x", scope = "attempt", label = "x" },
            { kind = "log", source = "debug", contains = "boom", absent = true, scope = "attempt", label = "no boom" } }) }
end

test("a step whose absence window is exact only below a near cap is named fragile", function()
    local out = Replay.run(ns, otherPlan(capSteps(), 12))
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(has(out.warnings, 'b: fragile log window (debug) for the check "no boom": the window was exact only because the log held 9 of its 12 lines, 3 to spare (margin 10)'), table.concat(out.warnings, "; "))
    T.ok(not has(out.warnings, "a: fragile"), "a has no absence or upper-count check")
end)

test("an upper-count check near the cap is named fragile too", function()
    local steps = capSteps()
    steps[2].assertions[2] = { kind = "log", source = "debug", contains = "boom", count = { max = 0 }, scope = "attempt", label = "none" }
    local out = Replay.run(ns, otherPlan(steps, 12))
    T.ok(has(out.warnings, 'b: fragile log window (debug) for the check "none"'), table.concat(out.warnings, "; "))
end)

test("a full ring that leaves the window inexact is named fragile", function()
    local out = Replay.run(ns, otherPlan(capSteps(), 8))
    T.ok(has(out.warnings, 'b: fragile log window (debug) for the check "no boom": the window was not exact'), table.concat(out.warnings, "; "))
end)

test("a log far below its cap, or a plan with no capped absence check, warns nothing new", function()
    local orig = ns.Evidence.NewLines
    local out = Replay.run(ns, otherPlan(capSteps(), 300))
    T.eq(ns.Evidence.NewLines, orig, "the replay puts Evidence.NewLines back")
    T.eq(#out.problems, 0, table.concat(out.problems, "; "))
    T.ok(not has(out.warnings, "fragile"), table.concat(out.warnings, "; "))
    for _, name in ipairs({ "build/plans/checkthat-0.20.ct", "build/plans/checkthat-0.21.ct" }) do
        local f = io.open(name, "rb")
        if f then
            local s = f:read("*a"); f:close()
            T.ok(not has(Replay.run(ns, s).warnings, "fragile"), name)
        end
    end
end)

test("the margin is a tenth of the cap and at least 10 lines", function()
    T.eq(Replay.margin(12), 10); T.eq(Replay.margin(300), 30); T.eq(Replay.margin(101), 11)
end)

finish()
