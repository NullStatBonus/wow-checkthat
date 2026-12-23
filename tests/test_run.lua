local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
local R = ns.Run
local function mk()
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t",
        logs = { debug = { global = "DB", path = "log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = {
            { id = "a", title = "A", action = { kind = "manual", text = "t" }, expect = "e",
              verify = { "player", "assertions" }, assertions = { { kind = "log", source = "debug", contains = "ok" } } },
            { id = "b", title = "B", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } },
            { id = "c", title = "C", clients = { "forever-camelot" }, action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } },
        } } } }
    local env = { DB = { log = { "old" } } }
    local ctx = { plan = plan, client = "classic-era", build = "1.15", character = "X", now = 100, env = env, planDigest = "d" }
    return R.New(ctx), ctx, env
end
-- #225: a step captures a value, a later step reads it as {npc}.
local function mkCapture()
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t",
        logs = { debug = { global = "DB", path = "log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = {
            { id = "learn", title = "A", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player", "assertions" },
              assertions = { { kind = "log", source = "debug", pattern = "^vendor learned: .- %(npc (%d+)%)", capture = "npc" } } },
            { id = "keep", title = "B", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player", "assertions" },
              assertions = { { kind = "log", source = "debug", contains = "kept npc {npc}" } } },
        } } } }
    local env = { DB = { log = { "old" } } }
    local ctx = { plan = plan, client = "classic-era", build = "1.15", character = "X", now = 100, env = env, planDigest = "d" }
    return R.New(ctx), ctx, env
end
test("a passing capture check keeps its value on the attempt, and a later step's check reads it (#225)", function()
    local run, ctx, env = mkCapture()
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 5102), new"
    local a = R.Verdict(run, ctx, "learn", "pass")
    T.eq(a.verdict, "pass"); T.same(a.captures, { npc = "5102" })
    T.same(R.Captures(run), { npc = "5102" })
    R.Begin(run, ctx, "learn") -- a retry that is still open keeps the value of the attempt that has a result
    T.same(R.Captures(run), { npc = "5102" }, "an open retry")
    table.remove(run.steps.learn.attempts)
    R.Begin(run, ctx, "keep")
    env.DB.log[#env.DB.log + 1] = "kept npc 5103"
    T.eq(R.Preview(run, ctx, "keep")[1].state, "waiting", "another npc does not match")
    env.DB.log[#env.DB.log + 1] = "kept npc 5102"
    T.eq(R.Preview(run, ctx, "keep")[1].state, "met")
    T.eq(R.Verdict(run, ctx, "keep", "pass").verdict, "pass")
end)
test("a check that reads a capture no step took is unverified, and Undo takes the value back (#225)", function()
    local run, ctx, env = mkCapture()
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 5102), new"
    R.Verdict(run, ctx, "learn", "pass")
    T.ok(R.Undo(run, ctx, "learn"))
    T.same(R.Captures(run), {}, "the undone attempt's value is gone")
    R.Begin(run, ctx, "keep")
    env.DB.log[#env.DB.log + 1] = "kept npc 5102"
    local a = R.Verdict(run, ctx, "keep", "pass")
    T.eq(a.verdict, "unverified"); T.eq(a.outcomes[1].why, "no value for {npc}: no step of this run captured it")
end)
test("only a step whose result is pass or partial supplies its value: a fail, a rerun or a Redo that did not pass take it back (#225)", function()
    local run, ctx, env = mkCapture()
    local learn = ctx.plan.sections[1].steps[1]
    learn.assertions[2] = { kind = "log", source = "debug", contains = "and saved" }
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 5102), new"
    local a = R.Verdict(run, ctx, "learn", "pass")
    T.eq(a.verdict, "unverified", "the other check is missing"); T.eq(a.captures, nil, "an unverified attempt keeps no value")
    T.same(R.Captures(run), {})
    learn.assertions[2] = nil
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 5102), new"
    T.eq(R.Verdict(run, ctx, "learn", "pass").verdict, "pass")
    T.same(R.Captures(run), { npc = "5102" })
    T.ok(R.Rerun(run, ctx, "s"))
    T.same(R.Captures(run), {}, "a rerun reopens the step: its value is gone")
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 5102), new"
    R.Verdict(run, ctx, "learn", "pass")
    R.Begin(run, ctx, "learn") -- Redo
    T.same(R.Captures(run), { npc = "5102" }, "while the Redo is open the pass stands")
    T.eq(R.Verdict(run, ctx, "learn", "fail").verdict, "fail")
    T.same(R.Captures(run), {}, "a Redo that failed: no value, also not the older pass")
    local atts = run.steps.learn.attempts
    atts[#atts].captures = { npc = "9" } -- a failed attempt that kept a value (as 1f4c5e8 wrote it), under a step record that says pass
    run.steps.learn.verdict = "pass"
    T.same(R.Captures(run), {}, "only the attempt that holds the result counts")
end)

test("a capture check that does not pass keeps no value (#225)", function()
    local run, ctx, env = mkCapture()
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "nothing learned"
    local a = R.Verdict(run, ctx, "learn", "pass")
    T.eq(a.verdict, "unverified"); T.eq(a.captures, nil)
end)
test("a saved run from before captures (formatRev 7) reads as having none, and a saved value survives a reload (#225)", function()
    local run, ctx, env = mkCapture()
    T.same(R.Captures({ order = { "learn" }, steps = { learn = { verdict = "pass", attempts = { { n = 1, verdict = "pass", formatRev = 7 } } } } }), {}, "the old shape")
    R.Begin(run, ctx, "learn")
    env.DB.log[#env.DB.log + 1] = "vendor learned: Bob (npc 77), new"
    R.Verdict(run, ctx, "learn", "pass")
    local saved = ns.Json.Decode(assert(ns.Json.Encode(R.Export(run)))) -- what the saved variables give back after /reload
    T.same(R.Captures(saved), { npc = "77" })
    T.ok(R.FORMAT_REV >= 8)
end)
test("a new run is stamped with Run.MAJOR, not a literal (#252)", function()
    T.eq((mk()).ct, R.MAJOR)
    H.stub(R, "MAJOR", 9)
    T.eq((mk()).ct, 9)
end)
test("run marks other-client steps inapplicable", function()
    local run = mk()
    T.eq(run.steps.c.verdict, "inapplicable"); T.eq(#run.order, 2)
end)
test("pass with matching evidence advances", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a")
    env.DB.log[#env.DB.log + 1] = "ok line"
    local a = R.Verdict(run, ctx, "a", "pass")
    T.eq(a.verdict, "pass"); T.eq(a.evidence, "matched"); T.eq(R.CurrentId(run), "b")
end)
test("player pass with missing evidence is unverified, not pass", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "a")
    local a = R.Verdict(run, ctx, "a", "pass")
    T.eq(a.verdict, "unverified"); T.eq(a.claimed, "pass"); T.eq(R.CurrentId(run), "a")
end)
test("contradicting evidence fails", function()
    local run, ctx, env = mk()
    ctx.plan.sections[1].steps[1].assertions[1].absent = true
    R.Begin(run, ctx, "a")
    env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.Verdict(run, ctx, "a", "pass").verdict, "fail")
end)
test("a failed attempt keeps the first new log lines of the source its step checks, cut", function()
    local run, ctx, env = mk()
    ctx.plan.sections[1].steps[1].assertions[1].absent = true
    R.Begin(run, ctx, "a")
    env.DB.log[#env.DB.log + 1] = "ok line " .. ("x"):rep(300)
    for i = 1, 30 do env.DB.log[#env.DB.log + 1] = "more " .. i end
    local a = R.Verdict(run, ctx, "a", "pass")
    T.eq(a.verdict, "fail")
    local ex = a.excerpt.debug
    T.eq(#ex, ns.Evidence.EXCERPT, "at most 20 lines"); T.eq(#ex[1], ns.Evidence.EXCERPT_LEN, "each line cut"); T.eq(ex[2], "more 1")
    T.eq(a.snapshots, nil, "the bulky positions still go")
    T.eq(R.Export(run).steps.a.attempts[1].excerpt.debug[2], "more 1", "the export carries it")
end)
test("an unverified attempt keeps the lines too, and a pass or a step with no log check keeps none", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "unrelated"
    local a = R.Verdict(run, ctx, "a", "pass")
    T.eq(a.verdict, "unverified"); T.eq(a.excerpt.debug[1], "unrelated")
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    local b = R.Verdict(run, ctx, "a", "pass"); T.eq(b.verdict, "pass"); T.eq(b.excerpt, nil)
    R.Begin(run, ctx, "b"); local c = R.Verdict(run, ctx, "b", "fail", "broken"); T.eq(c.excerpt, nil, "nothing to read")
end)
test("an attempt with no saved position keeps no excerpt, so old lines are not shown as new", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "a"); run.steps.a.attempts[1].snapshots = {}
    local a = R.Verdict(run, ctx, "a", "pass"); T.eq(a.verdict, "unverified"); T.eq(a.excerpt, nil)
end)
test("a log that rolled keeps no excerpt and an unreadable one never stops the result", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a")
    env.DB = nil
    local a = R.Verdict(run, ctx, "a", "pass"); T.eq(a.verdict, "unverified"); T.eq(a.excerpt, nil)
end)
test("a run keeps the newest excerpts inside the byte budget and drops the oldest first", function()
    local run, ctx, env = mk()
    ctx.plan.sections[1].steps[1].assertions[1].absent = true
    local old = R.EXCERPT_BUDGET; R.EXCERPT_BUDGET = 700
    for i = 1, 4 do
        ctx.now = 100 + i
        R.Begin(run, ctx, "a")
        env.DB.log[#env.DB.log + 1] = ("ok line %d "):format(i) .. ("x"):rep(150)
        R.Verdict(run, ctx, "a", "pass")
        run.steps.a.verdict = "pending"
    end
    R.EXCERPT_BUDGET = old
    local at = run.steps.a.attempts
    T.eq(at[1].excerpt, nil, "the oldest lost its lines"); T.eq(at[2].excerpt, nil)
    T.ok(at[3].excerpt and at[4].excerpt, "the newest kept them")
end)
test("a new run says which format and which CheckThat wrote it, and each finished attempt says its format", function()
    ns.version = "9.9.9"
    local run, ctx = mk()
    T.eq(run.ct, 1); T.eq(run.formatRev, R.FORMAT_REV); T.eq(run.writerVersion, "9.9.9")
    T.eq(run.steps.a.attempts[1], nil, "no attempt yet")
    R.Begin(run, ctx, "a"); local a = R.Verdict(run, ctx, "a", "skip")
    T.eq(a.formatRev, R.FORMAT_REV, "stamped when it finishes")
    T.eq(R.Export(run).formatRev, R.FORMAT_REV); T.eq(R.Export(run).writerVersion, "9.9.9")
    ns.version = "unknown"
    R.Touch(run, 500)
    T.eq(run.writerVersion, "9.9.9", "an unknown version never replaces a known one")
end)
test("a run keeps the newest format it was written in, and a later writer updates who wrote it", function()
    ns.version = "1.0.0"
    local run, ctx = mk()
    run.formatRev, run.writerVersion = R.FORMAT_REV + 3, "5.0.0" -- written by a newer CheckThat that knew more
    ns.version = "1.0.1"; R.Touch(run, 600)
    T.eq(run.formatRev, R.FORMAT_REV + 3, "an older writer cannot lower it"); T.eq(run.writerVersion, "1.0.1")
end)
test("a run saved before the stamp is stamped when it changes, never before", function()
    ns.version = "2.0.0"
    local run, ctx = mk()
    run.formatRev, run.writerVersion = nil, nil
    T.eq(run.formatRev, nil)
    R.Touch(run, 700)
    T.eq(run.formatRev, R.FORMAT_REV); T.eq(run.writerVersion, "2.0.0")
end)
test("a new run records the version of the addon under test, and omits it when unknown", function()
    local run, ctx = mk()
    T.eq(run.targetVersion, nil, "no version given: the key is absent")
    ctx.targetVersion = "3.4.5"
    local run2 = R.New(ctx)
    T.eq(run2.targetVersion, "3.4.5"); T.eq(R.Export(run2).targetVersion, "3.4.5")
    for _, bad in ipairs({ "", "unknown", 5, false }) do
        ctx.targetVersion = bad
        T.eq(R.New(ctx).targetVersion, nil, "never records " .. tostring(bad))
    end
    T.ok(R.FORMAT_REV >= 3, "the revision that added the key")
    T.ok(R.FORMAT_REV >= 4, "the revision that added macroStale")
end)
test("an ended run is never touched again", function()
    local run, ctx = mk()
    local rev = run.revision
    T.eq(R.End(run, ctx.now), true); T.eq(run.revision, rev + 1, "End records itself once")
    T.eq(R.Touch(run, ctx.now + 5), false); T.eq(run.revision, rev + 1); T.ok(run.updated ~= ctx.now + 5)
end)
test("ResetRecord clears every per-result key", function()
    local rec = { verdict = "pass", evidence = "matched", reopened = true, macroStale = 3, attempts = { { n = 1 } } }
    R.ResetRecord(rec, "pending")
    T.eq(rec.verdict, "pending"); T.eq(rec.evidence, nil); T.eq(rec.reopened, nil); T.eq(rec.macroStale, 3); T.eq(#rec.attempts, 1)
    R.ResetRecord(rec, "deselected", true)
    T.eq(rec.macroStale, nil); T.eq(#rec.attempts, 0)
end)
test("a run of a newer major format is opaque", function()
    T.eq(R.Opaque({ ct = R.MAJOR + 1 }), true); T.eq(R.Opaque({ ct = R.MAJOR }), false); T.eq(R.Opaque({}), false); T.eq(R.Opaque(nil), false)
end)
test("diagnostic assertions never gate", function()
    local run, ctx = mk()
    ctx.plan.sections[1].steps[1].assertions[1].diagnostic = true
    R.Begin(run, ctx, "a")
    local a = R.Verdict(run, ctx, "a", "pass")
    T.eq(a.verdict, "pass"); T.eq(a.outcomes[1].result, "unverified")
    T.eq(a.evidence, "diagnostic-only", "never reports matched when nothing required ran")
end)
test("partial is gated by evidence like pass and moves on", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a")
    local a = R.Verdict(run, ctx, "a", "partial", "works but slow")
    T.eq(a.verdict, "unverified"); T.eq(a.claimed, "partial")
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    local b = R.Verdict(run, ctx, "a", "partial", "works but slow")
    T.eq(b.verdict, "partial"); T.eq(b.evidence, "matched"); T.eq(b.note, "works but slow")
    T.eq(R.CurrentId(run), "b", "moves on like a pass")
    T.eq(R.Counts(run).partial, 1)
end)
test("fail moves on; only missing evidence keeps the step open", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "b")
    R.Verdict(run, ctx, "b", "fail", "broken")
    T.eq(run.steps.b.verdict, "fail")
    T.ok(R.CurrentId(run) ~= "b", "moved on after Fail")
end)
test("navigation: back and forth, results screen only when nothing is pending, advance finds earlier pending steps", function()
    local run, ctx = mk()                     -- steps a, b (c is for the other client)
    T.eq(R.CurrentId(run), "a")
    T.eq(R.Goto(run, 1), 2); T.eq(R.CurrentId(run), "b")
    T.eq(R.Goto(run, 1), 2, "cannot pass the last step while a step is pending")
    T.eq(R.Goto(run, -5), 1, "clamped at the first step")
    -- finish b out of order, then a: advance returns to the pending one, then completes
    R.Goto(run, 1); R.Begin(run, ctx, "b"); R.Verdict(run, ctx, "b", "pass")
    T.eq(R.CurrentId(run), "a", "the earlier pending step is next")
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "skip")
    T.eq(run.current, #run.order + 1, "run complete")
    T.eq(R.Goto(run, -1), 2, "can go back from the results screen")
    T.eq(R.Goto(run, 1), 3, "and forward to it again")
end)
test("preview of the current attempt follows the log", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a")
    T.eq(R.Preview(run, ctx, "a")[1].state, "waiting")
    env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.Preview(run, ctx, "a")[1].state, "met")
end)
test("retry opens a fresh attempt and keeps history; undo reopens", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "fail", "bad")
    R.Begin(run, ctx, "a")
    T.eq(#run.steps.a.attempts, 2)
    R.Verdict(run, ctx, "a", "skip")
    T.eq(R.Undo(run, ctx, "a"), true)
    T.eq(#run.steps.a.attempts, 1); T.eq(run.steps.a.verdict, "pending")
end)
test("Undo and Rerun mark a reopened step; a result, or leaving the run, clears it", function()
    local run, ctx = mk()
    T.eq(run.steps.a.reopened, nil, "a new step is not reopened")
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "pass")
    T.eq(R.Undo(run, ctx, "a"), true)
    T.eq(#run.steps.a.attempts, 0, "the only attempt is gone"); T.eq(run.steps.a.reopened, true)
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "fail", "bad")
    T.eq(run.steps.a.reopened, nil, "a new result clears it")
    T.eq(R.Rerun(run, ctx, R.FAILED), 1)
    T.eq(run.steps.a.reopened, true); T.eq(run.steps.a.verdict, "pending"); T.eq(#run.steps.a.attempts, 1, "Rerun keeps the attempt")
    T.eq(run.steps.b.reopened, nil, "a step that never had a result stays unmarked")
end)
test("a rerun of a whole category marks only the steps that had a result", function()
    local run, ctx = mk()
    local cat = run.cat.a
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "pass")
    T.ok(R.Rerun(run, ctx, cat))
    T.eq(run.steps.a.reopened, true)
    for sid, rec in pairs(run.steps) do if sid ~= "a" and run.cat[sid] == cat then T.eq(rec.reopened, nil, sid) end end
end)
test("reload keeps an open attempt", function()
    local run, ctx = mk()
    local a1 = R.Begin(run, ctx, "a")
    T.eq(R.Begin(run, ctx, "a"), a1)
end)
test("a verdict across a patch preserves both builds but ending a run never rewrites attempts", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "b")
    ctx.build = "1.16"
    R.Verdict(run, ctx, "b", "pass")
    R.Begin(run, ctx, "a")
    R.Verdict(run, ctx, "a", "skip")
    ctx.build = "1.17"
    R.End(run, ctx.now)
    local saved = assert(ns.Json.Decode(assert(ns.Json.Encode(R.Export(run)))))
    local crossed = saved.steps.b.attempts[1]
    T.eq(crossed.build, "1.15")
    T.eq(crossed.finishedBuild, "1.16")
    T.eq(crossed.formatRev, R.FORMAT_REV)
    T.eq(saved.steps.a.attempts[1].build, "1.16")
    T.eq(saved.steps.a.attempts[1].finishedBuild, nil)
end)
test("revision bumps on every change and counts", function()
    local run, ctx = mk()
    local r0 = run.revision
    R.Begin(run, ctx, "b"); R.Verdict(run, ctx, "b", "pass")
    T.ok(run.revision > r0)
    local c = R.Counts(run)
    T.eq(c.pass, 1); T.eq(c.inapplicable, 1); T.eq(c.pending, 1)
end)
test("requirements block when probe fails", function()
    local run, ctx = mk()
    ctx.plan.requirements = { dbg = { text = "debug on", probe = "global-value", name = "DB", path = "debug", op = "eq", value = true } }
    local step = { requires = { "dbg" } }
    T.eq(#R.Blocked(ctx, step), 1)
    ctx.env.DB.debug = true
    T.eq(#R.Blocked(ctx, step), 0)
end)

test("an unverified step stays open: finishing the others does not complete the run", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "pass")        -- no evidence: unverified
    T.eq(run.steps.a.verdict, "unverified")
    R.Goto(run, 1); R.Begin(run, ctx, "b"); R.Verdict(run, ctx, "b", "pass")
    T.eq(R.CurrentId(run), "a", "the open step comes back")
    T.eq(R.Counts(run).open, 1)
end)
test("export keeps a step that is named snapshots", function()
    local run, ctx = mk()
    ctx.plan.sections[1].steps[2].id = "snapshots"
    run = R.New(ctx)
    R.Begin(run, ctx, "snapshots"); R.Verdict(run, ctx, "snapshots", "pass")
    local out = R.Export(run)
    T.ok(out.steps.snapshots and out.steps.snapshots.verdict == "pass", "step survives the export")
    T.ok(out.steps.a.attempts[1] == nil or out.steps.a.attempts[1].snapshots == nil)
end)
test("run ids differ per character", function()
    local _, ctx = mk()
    local r1 = R.New(ctx); ctx.character = "Other-Realm"; local r2 = R.New(ctx)
    T.ok(r1.runId ~= r2.runId, r1.runId .. " vs " .. r2.runId)
end)
test("addon-loaded requirement defaults to loaded, not merely answered", function()
    local run, ctx, env = mk()
    ctx.plan.requirements = { dfl = { text = "DFL", probe = "addon-loaded", name = "DFL" } }
    ctx.plan.sections[1].steps[2].requires = { "dfl" }
    env.IsAddOnLoaded = function() return false end
    T.eq(#R.Blocked(ctx, ctx.plan.sections[1].steps[2]), 1, "an unloaded addon blocks")
    env.IsAddOnLoaded = function() return true end
    T.eq(#R.Blocked(ctx, ctx.plan.sections[1].steps[2]), 0)
end)

-- Auto steps: the runner settles them from the evidence alone.
local function mkAuto(timeout)
    local run, ctx, env = mk()
    local st = ctx.plan.sections[1].steps[1]
    st.verify = { "assertions" }; st.auto = true; st.timeout = timeout
    return run, ctx, env, st
end
test("auto: a player pass is unchanged and carries no auto mark", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.Verdict(run, ctx, "a", "pass").by, nil)
end)
test("auto: the step passes by itself when the line appears", function()
    local run, ctx, env = mkAuto()
    R.Begin(run, ctx, "a")
    T.eq(R.AutoSettle(run, ctx, "a"), nil); T.eq(run.steps.a.verdict, "pending")
    env.DB.log[#env.DB.log + 1] = "ok line"
    local a = R.AutoSettle(run, ctx, "a")
    T.eq(a.verdict, "pass"); T.eq(a.evidence, "matched"); T.eq(a.by, "auto"); T.eq(a.claimed, "pass")
    T.eq(R.CurrentId(run), "b", "moves on")
end)
test("auto: nothing is recorded while a required check is still waiting", function()
    local run, ctx, env, st = mkAuto()
    st.assertions[2] = { kind = "log", source = "debug", contains = "second" }
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a"), nil)
    T.eq(run.steps.a.verdict, "pending"); T.eq(#run.steps.a.attempts, 1); T.eq(run.steps.a.attempts[1].verdict, nil)
end)
test("auto: a step that is not auto is never settled by the runner", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a"), nil); T.eq(run.steps.a.verdict, "pending")
end)
test("auto: the player's result comes first and is not overwritten", function()
    local run, ctx, env = mkAuto()
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "fail", "no")
    env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a"), nil)
    T.eq(run.steps.a.verdict, "fail"); T.eq(#run.steps.a.attempts, 1)
end)
test("auto: undo reopens the step and the runner can settle it again", function()
    local run, ctx, env = mkAuto()
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"; R.AutoSettle(run, ctx, "a")
    T.eq(R.UndoLast(run, ctx), true); T.eq(run.steps.a.verdict, "pending")
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok again"
    T.eq(R.AutoSettle(run, ctx, "a").verdict, "pass")
end)
local function stateStep(st)
    st.assertions = { { kind = "state", probe = "global-value", name = "G", path = "v", op = "eq", value = 2 } }
end
test("auto: at the timeout contradicting evidence records fail", function()
    local run, ctx, env, st = mkAuto(30); stateStep(st); env.G = { v = 1 }
    R.Begin(run, ctx, "a")
    ctx.now = 129; T.eq(R.AutoSettle(run, ctx, "a"), nil, "not due yet")
    ctx.now = 130
    local a = R.AutoSettle(run, ctx, "a")
    T.eq(a.verdict, "fail"); T.eq(a.evidence, "contradicts"); T.eq(a.by, "auto")
end)
test("auto: at the timeout missing evidence records unverified and the step stays open", function()
    local run, ctx = mkAuto(30)
    R.Begin(run, ctx, "a"); ctx.now = 131
    local a = R.AutoSettle(run, ctx, "a")
    T.eq(a.verdict, "unverified"); T.eq(a.by, "auto"); T.eq(R.CurrentId(run), "a")
end)
test("auto: a check that reads bad and then recovers before the timeout passes", function()
    local run, ctx, env, st = mkAuto(30); stateStep(st); env.G = { v = 1 }
    R.Begin(run, ctx, "a")
    ctx.now = 110; T.eq(R.AutoSettle(run, ctx, "a"), nil, "bad is not a failure before the timeout")
    env.G.v = 2; ctx.now = 120
    T.eq(R.AutoSettle(run, ctx, "a").verdict, "pass")
end)
test("auto: the timeout counts from when the attempt opened, also after a reload", function()
    local run, ctx, env, st = mkAuto(30); stateStep(st); env.G = { v = 1 }
    R.Begin(run, ctx, "a")
    ctx.now = 110; R.AutoSettle(run, ctx, "a")
    local saved = ns.Json and ns.Json.Decode and ns.Json.Decode(ns.Json.Encode(run)) or run
    ctx.now = 130
    T.eq(R.AutoSettle(saved, ctx, "a").verdict, "fail", "30 s after the open, not after the reload")
end)
test("auto: an unverified timeout does not loop; Redo lets the runner settle again", function()
    local run, ctx, env = mkAuto(30)
    R.Begin(run, ctx, "a"); ctx.now = 131; R.AutoSettle(run, ctx, "a")
    local b = R.Begin(run, ctx, "a")             -- the card opens the retry straight away
    T.eq(#run.steps.a.attempts, 2)
    ctx.now = 500; env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a"), nil, "no second automatic result until the player acts")
    T.eq(#run.steps.a.attempts, 2)
    R.Verdict(run, ctx, "a", "pass")             -- the player acts: unverified or pass, either closes it
    R.Begin(run, ctx, "a")                       -- the player acted, so a new attempt may settle itself
    env.DB.log[#env.DB.log + 1] = "ok again"
    T.eq(R.AutoSettle(run, ctx, "a").verdict, "pass")
end)
test("auto: settling reads only the evidence sources and sends no input", function()
    local run, ctx, env, st = mkAuto(30); stateStep(st); env.G = { v = 1 }
    local touched = {}
    ctx.env = setmetatable({}, { __index = function(_, k) touched[k] = true; return env[k] end })
    R.Begin(run, ctx, "a"); ctx.now = 200
    R.AutoSettle(run, ctx, "a")
    local extra = {}
    for k in pairs(touched) do if k ~= "DB" and k ~= "G" then extra[#extra + 1] = tostring(k) end end
    T.eq(#extra, 0, "touched: " .. table.concat(extra, ","))
end)

test("auto: a check that flips between the live read and the recording read does not fail the step early", function()
    local run, ctx, env, st = mkAuto(30); stateStep(st)
    local reads = 0
    setmetatable(env, { __index = function(_, k) if k == "G" then reads = reads + 1; return { v = reads == 1 and 2 or 1 } end end })
    R.Begin(run, ctx, "a")
    T.eq(R.AutoSettle(run, ctx, "a"), nil, "nothing is recorded when the recording read disagrees")
    T.eq(run.steps.a.verdict, "pending"); T.eq(run.steps.a.attempts[1].verdict, nil)
end)
test("auto: a step that asks for a reload waits for it, unless the timeout is due", function()
    local run, ctx, env, st = mkAuto(30); st.reload = "after_action"
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a"), nil, "checks are met but the reload has not happened")
    run.steps.a.attempts[1].reloaded = true
    T.eq(R.AutoSettle(run, ctx, "a").verdict, "pass")
    local run2, ctx2, env2, st2 = mkAuto(30); st2.reload = "after_action"
    R.Begin(run2, ctx2, "a"); ctx2.now = 131
    T.eq(R.AutoSettle(run2, ctx2, "a").verdict, "unverified", "the timeout still settles")
end)
test("auto: Undo is the player acting, so the step can settle itself again", function()
    local run, ctx, env = mkAuto(30)
    R.Begin(run, ctx, "a"); ctx.now = 131; R.AutoSettle(run, ctx, "a")     -- unverified by the runner
    R.Begin(run, ctx, "a")                                                 -- retry, waits for the player
    R.Verdict(run, ctx, "a", "skip")
    T.eq(R.UndoLast(run, ctx), true); T.eq(run.steps.a.verdict, "pending")
    local a = R.Begin(run, ctx, "a")
    T.eq(a.noauto, nil, "the reopened attempt may settle")
    env.DB.log[#env.DB.log + 1] = "ok again"
    T.eq(R.AutoSettle(run, ctx, "a").verdict, "pass")
end)
test("auto: a note typed while waiting is kept", function()
    local run, ctx, env = mkAuto()
    R.Begin(run, ctx, "a"); env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.AutoSettle(run, ctx, "a", "my note").note, "my note")
end)
test("auto: seconds left count from when the attempt opened", function()
    local run, ctx = mkAuto(30)
    R.Begin(run, ctx, "a")
    T.eq(R.TimeLeft(run, ctx, "a"), 30)
    ctx.now = 112; T.eq(R.TimeLeft(run, ctx, "a"), 18)
    ctx.now = 400; T.eq(R.TimeLeft(run, ctx, "a"), 0, "never negative")
end)
test("auto: no countdown without a timeout, without auto, or once the runner has handed over", function()
    local run, ctx = mkAuto(nil); R.Begin(run, ctx, "a")
    T.eq(R.TimeLeft(run, ctx, "a"), nil, "no timeout")
    local run2, ctx2 = mk(); R.Begin(run2, ctx2, "a")
    T.eq(R.TimeLeft(run2, ctx2, "a"), nil, "not an auto step")
    local run3, ctx3 = mkAuto(30); R.Begin(run3, ctx3, "a"); ctx3.now = 131; R.AutoSettle(run3, ctx3, "a"); R.Begin(run3, ctx3, "a")
    T.eq(R.TimeLeft(run3, ctx3, "a"), nil, "the retry after an automatic unverified waits for the player")
end)
test("end keeps every result and closes the run", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "b"); R.Verdict(run, ctx, "b", "pass")
    local rev = run.revision
    ctx.now = 200
    T.ok(R.End(run, 200)); T.eq(run.endedAt, 200); T.eq(run.revision, rev + 1)
    T.eq(run.steps.b.verdict, "pass"); T.eq(run.steps.a.verdict, "pending")
    T.eq(R.CurrentId(run), nil, "no step to resume")
    T.eq(R.End(run, 300), false, "a second end changes nothing"); T.eq(run.endedAt, 200)
    local a, err = R.Verdict(run, ctx, "a", "pass")
    T.ok(a == nil and err == "run ended"); T.eq(run.steps.a.verdict, "pending")
    T.eq(R.UndoLast(run, ctx), false); T.eq(R.Undo(run, ctx, "b"), false); T.eq(run.steps.b.verdict, "pass")
    T.eq(R.AutoSettle(run, ctx, "a"), nil)
end)
test("end drops the log snapshots of an open attempt and keeps the attempt", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "a")
    T.ok(run.steps.a.attempts[1].snapshots)
    R.End(run, 200)
    T.eq(#run.steps.a.attempts, 1); T.eq(run.steps.a.attempts[1].snapshots, nil)
end)
test("an attempt records a position only for the log its step checks", function()
    local run, ctx, env = mk()
    ctx.plan.logs.other = { global = "DB", path = "other", format = "strings" }
    env.DB.other = { "x" }
    R.Begin(run, ctx, "a")
    local snaps = run.steps.a.attempts[1].snapshots
    T.ok(snaps.debug and snaps.debug.n == 1 and snaps.debug.tail[1] == "old", "checked log")
    T.eq(snaps.other, nil, "unchecked log")
    R.Begin(run, ctx, "b")
    T.eq(next(run.steps.b.attempts[1].snapshots), nil, "a step with no log check records nothing")
end)
test("an older open attempt with a full snapshot still checks its new lines", function()
    local run, ctx, env = mk()
    R.Begin(run, ctx, "a")
    run.steps.a.attempts[1].snapshots = { debug = { "old" } } -- saved by an earlier version
    env.DB.log[#env.DB.log + 1] = "ok line"
    T.eq(R.Verdict(run, ctx, "a", "pass").verdict, "pass")
end)
test("a saved run without endedAt is not ended", function()
    local run, ctx = mk()
    T.eq(run.endedAt, nil); T.eq(R.CurrentId(run), "a")
    T.ok(R.Verdict(run, ctx, "b", "pass"))
end)
-- Automatic steps with a check that something did not happen: judged when the timeout ends
local function timedPlan(assertion)
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t", logs = { debug = { global = "DB", path = "log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = { { id = "t", title = "T", action = { kind = "manual", text = "t" }, expect = "e",
            verify = { "assertions" }, auto = true, timeout = 10, assertions = { assertion } } } } } }
    local env = { DB = { log = { "old" } } }
    local ctx = { plan = plan, client = "classic-era", build = "1", character = "X", now = 100, env = env, planDigest = "d" }
    return R.New(ctx), ctx, env
end
test("an automatic step with an absence check waits for its timeout and then passes", function()
    local run, ctx, env = timedPlan({ kind = "log", source = "debug", contains = "boom", absent = true })
    R.Begin(run, ctx, "t")
    env.DB.log[#env.DB.log + 1] = "fine"
    ctx.now = 105; T.eq(R.AutoSettle(run, ctx, "t"), nil, "silence so far: not yet")
    ctx.now = 110
    local a = R.AutoSettle(run, ctx, "t")
    T.eq(a.verdict, "pass"); T.eq(a.by, "auto"); T.eq(a.evidence, "matched")
end)
test("an automatic step with an absence check fails at once when the line appears", function()
    local run, ctx, env = timedPlan({ kind = "log", source = "debug", contains = "boom", absent = true })
    R.Begin(run, ctx, "t")
    env.DB.log[#env.DB.log + 1] = "boom"
    ctx.now = 103
    local a = R.AutoSettle(run, ctx, "t")
    T.eq(a.verdict, "fail"); T.eq(a.by, "auto"); T.eq(a.evidence, "contradicts")
end)
test("a count of exactly two waits, then passes; a third line fails it at once", function()
    local run, ctx, env = timedPlan({ kind = "log", source = "debug", contains = "hit", count = { exactly = 2 } })
    R.Begin(run, ctx, "t")
    env.DB.log[#env.DB.log + 1] = "hit"; env.DB.log[#env.DB.log + 1] = "fine"; env.DB.log[#env.DB.log + 1] = "hit"
    ctx.now = 104; T.eq(R.AutoSettle(run, ctx, "t"), nil, "two so far: more could come")
    env.DB.log[#env.DB.log + 1] = "x"; env.DB.log[#env.DB.log + 1] = "hit"
    ctx.now = 105
    T.eq(R.AutoSettle(run, ctx, "t").verdict, "fail", "a third")
    local run2, ctx2, env2 = timedPlan({ kind = "log", source = "debug", contains = "hit", count = { exactly = 2 } })
    R.Begin(run2, ctx2, "t")
    env2.DB.log[#env2.DB.log + 1] = "hit"; env2.DB.log[#env2.DB.log + 1] = "y"; env2.DB.log[#env2.DB.log + 1] = "hit"
    ctx2.now = 110
    T.eq(R.AutoSettle(run2, ctx2, "t").verdict, "pass", "two at the timeout")
end)
test("the timeout with the evidence missing records unverified, not a pass", function()
    local run, ctx = timedPlan({ kind = "log", source = "debug", contains = "hit", count = { exactly = 1 } })
    R.Begin(run, ctx, "t")
    ctx.now = 110
    T.eq(R.AutoSettle(run, ctx, "t").verdict, "unverified", "one was needed and none came")
end)

-- scope run: the lines since the run started, so a final no-error step sees errors from earlier steps but not from earlier runs.
local function mkRun(errs)
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t",
        logs = { errors = { global = "DB", path = "errs", format = "strings", quiet = true } },
        sections = { { id = "s", title = "S", steps = {
            { id = "a", title = "A", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } },
            { id = "z", title = "Z", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player", "assertions" },
              assertions = { { kind = "log", source = "errors", pattern = ".", absent = true, scope = "run" } } },
        } } } }
    local env = { DB = { errs = errs or {} } }
    local ctx = { plan = plan, client = "classic-era", build = "1.15", character = "X", now = 100, env = env, planDigest = "d" }
    return R.New(ctx), ctx, env
end
test("a run-scoped check sees an error raised in an earlier step", function()
    local run, ctx, env = mkRun()
    R.Begin(run, ctx, "a")
    env.DB.errs[#env.DB.errs + 1] = "boom in step a"
    R.Verdict(run, ctx, "a", "pass")
    R.Begin(run, ctx, "z")
    local z = R.Verdict(run, ctx, "z", "pass")
    T.eq(z.verdict, "fail", "an attempt scope would have missed it"); T.eq(z.outcomes[1].since, "run"); T.eq(z.outcomes[1].scope, nil, "scope keeps its old values")
end)
test("a run-scoped check ignores an error from before the run", function()
    local run, ctx, env = mkRun({ "old boom from yesterday" })
    R.Begin(run, ctx, "a"); R.Verdict(run, ctx, "a", "pass")
    R.Begin(run, ctx, "z")
    T.eq(R.Verdict(run, ctx, "z", "pass").verdict, "pass")
end)
test("a run-scoped check reads from the run's start even when the attempt opened later and the log grew", function()
    local run, ctx, env = mkRun({ "old" })
    env.DB.errs[#env.DB.errs + 1] = "boom before z opened"
    R.Begin(run, ctx, "z")
    for i = 1, 5 do env.DB.errs[#env.DB.errs + 1] = "noise " .. i end
    local snaps = run.steps.z.attempts[1].snapshots
    T.eq(snaps["@run errors"].n, 1, "a copy of the run's start position")
    T.eq(R.Verdict(run, ctx, "z", "pass").verdict, "fail")
end)
test("a run saved without start positions leaves a run-scoped check unverified", function()
    local run, ctx = mkRun()
    run.snapshots = nil -- a run started before the start positions existed
    R.Begin(run, ctx, "z")
    local z = R.Verdict(run, ctx, "z", "pass")
    T.eq(z.verdict, "unverified"); T.ok(tostring(z.outcomes[1].why):find("no start position", 1, true), z.outcomes[1].why)
end)
test("the run's start positions stay out of the export and go when the run ends", function()
    local run = mkRun({ "x" })
    T.ok(run.snapshots and run.snapshots.errors, "saved at start")
    T.eq(R.Export(run).snapshots, nil)
    R.End(run, 200); T.eq(run.snapshots, nil)
    local plain = mk(); T.eq(plain.snapshots, nil, "a plan with no run-scoped check saves none")
end)

-- Listed actions: the player's ticks are saved on the open attempt and never change the result.
local function mkSteps(steps, reqs, env)
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t", requirements = reqs,
        logs = { debug = { global = "DB", path = "log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = steps } } }
    env = env or { DB = { log = { "old" } } }
    local ctx = { plan = plan, client = "classic-era", build = "1.15", character = "X", now = 100, env = env, planDigest = "d" }
    return R.New(ctx), ctx, env
end
local function walk(id) return { id = id, title = id, action = { kind = "manual", text = { "Walk in.", "Wait.", "Walk out." } }, expect = "e", verify = { "player" } } end
test("ticks are saved on the open attempt, survive a reload and stay off the verdict", function()
    local run, ctx = mkSteps({ walk("w"), walk("x") })
    R.Begin(run, ctx, "w")
    T.ok(R.Tick(run, ctx, "w", 1, true)); T.ok(R.Tick(run, ctx, "w", 3, true)); T.ok(R.Tick(run, ctx, "w", 3, false))
    T.eq(R.Tick(run, ctx, "w", 4, true), false, "no fourth action"); T.eq(R.Tick(run, ctx, "w", 1, true), false, "already ticked")
    T.same(run.steps.w.attempts[1].ticks, { 100, false, false })
    local copy = ns.Json.Decode(ns.Json.Encode(run)) -- what /reload brings back
    T.same(copy.steps.w.attempts[1].ticks, { 100, false, false })
    local a = R.Verdict(run, ctx, "w", "fail", "missed one")
    T.eq(a.verdict, "fail"); T.same(a.ticks, { 100, false, false }, "kept with the result")
    T.eq(R.Tick(run, ctx, "w", 2, true), false, "a finished attempt does not change")
    R.Begin(run, ctx, "x"); T.eq(run.steps.x.attempts[1].ticks, nil, "a new attempt starts with none")
end)
test("a step with one action has nothing to tick", function()
    local run, ctx = mk()
    R.Begin(run, ctx, "b"); T.eq(R.Tick(run, ctx, "b", 1, true), false)
end)
-- Requirements: class and profession, and unmet = inapplicable.
local caster = { text = "This step needs a Mage or a Priest.", class = { "MAGE", "PRIEST" }, unmet = "inapplicable" }
local function hunter() return { DB = { log = {} }, UnitClass = function() return "Hunter", "HUNTER", 3 end } end
test("a Hunter gets a Mage step as inapplicable with the requirement's text", function()
    local s = walk("m"); s.requires = { "caster" }
    local run, ctx = mkSteps({ s, walk("n") }, { caster = caster }, hunter())
    T.eq(R.Unmet(ctx, s), caster.text); T.eq(#R.Blocked(ctx, s), 0, "not shown as blocked")
    R.MarkInapplicable(run, ctx, "m", caster.text)
    T.eq(run.steps.m.verdict, "inapplicable"); T.eq(run.steps.m.unmet, caster.text); T.eq(#run.steps.m.attempts, 0)
    T.eq(R.CurrentId(run), "n", "the card moves on")
    T.eq(R.Counts(run).inapplicable, 1); T.eq(R.Counts(run).open, 1, "progress leaves it out")
end)
test("a requirement holds when the game cannot say the class or the professions, and a blocking one stays blocked", function()
    local s = walk("m"); s.requires = { "caster", "tailor" }
    local reqs = { caster = caster, tailor = { text = "Tailoring", profession = { "Tailoring" } } }
    local _, ctx = mkSteps({ s }, reqs, { DB = { log = {} } })
    T.eq(R.Unmet(ctx, s), nil, "no UnitClass: unknown is not unmet"); T.eq(#R.Blocked(ctx, s), 0)
    ctx.env.GetNumSkillLines = function() return 2 end
    ctx.env.GetSkillLineInfo = function(i) if i == 1 then return "Professions", true, true end return "Mining", false end
    T.same(R.Blocked(ctx, s), { "Tailoring" }, "a profession it lacks blocks (unmet defaults to blocked)")
    ctx.env.GetSkillLineInfo = function(i) if i == 1 then return "Professions", true, true end return "Tailoring", false end
    T.eq(#R.Blocked(ctx, s), 0)
    ctx.env.GetProfessions = function() return 3, nil end; ctx.env.GetProfessionInfo = function() return "Alchemy" end
    T.same(R.Blocked(ctx, s), { "Tailoring" }, "a client with GetProfessions reads that")
    ctx.env.GetProfessions, ctx.env.GetProfessionInfo = nil, nil
    ctx.env.GetSkillLineInfo = function(i) if i == 1 then return "Professions", true, false end return "Mining", false end
    T.eq(#R.Blocked(ctx, s), 0, "a collapsed header hides its lines: unknown, so it holds")
    ctx.env.GetNumSkillLines = function() return 0 end
    T.eq(#R.Blocked(ctx, s), 0, "no skill lines yet: unknown")
end)
test("an ended run does not mark a step inapplicable", function()
    local s = walk("m"); s.requires = { "caster" }
    local run, ctx = mkSteps({ s }, { caster = caster }, hunter())
    R.End(run, 200)
    T.eq(R.MarkInapplicable(run, ctx, "m", caster.text), nil); T.eq(run.steps.m.verdict, "pending")
end)
test("a rerun clears the inapplicable reason so the step is checked again", function()
    local s = walk("m"); s.requires = { "caster" }
    local run, ctx = mkSteps({ s }, { caster = caster }, hunter())
    R.MarkInapplicable(run, ctx, "m", caster.text)
    R.ResetRecord(run.steps.m, "pending"); T.eq(run.steps.m.unmet, nil)
end)
-- Async steps: judged once when the run starts.
local function asyncStep(id, line) return { id = id, title = id, action = { kind = "manual", text = "Wait." }, expect = "e", verify = { "assertions" },
    auto = true, async = true, assertions = { { kind = "log", source = "debug", contains = line } } } end
test("an async step whose line is already in the log passes when the run starts, and the card skips it", function()
    local run, ctx = mkSteps({ asyncStep("v", "version 1.2"), walk("w") }, nil, { DB = { log = { "version 1.2 loaded" } } })
    T.eq(R.JudgeAtStart(run, ctx), 1)
    local a = run.steps.v.attempts[1]
    T.eq(a.verdict, "pass"); T.eq(a.by, "auto"); T.eq(a.at, "start"); T.eq(a.evidence, "matched")
    T.eq(R.CurrentId(run), "w")
    T.eq(run.steps.w.attempts[1], nil, "no attempt opened for the player")
end)
test("an async step without its line stays pending, opens nothing and settles on its turn", function()
    local run, ctx, env = mkSteps({ asyncStep("v", "version 1.2"), walk("w") })
    T.eq(R.JudgeAtStart(run, ctx), 0)
    T.eq(run.steps.v.verdict, "pending"); T.eq(#run.steps.v.attempts, 0); T.eq(R.CurrentId(run), "v")
    R.Begin(run, ctx, "v"); env.DB.log[#env.DB.log + 1] = "version 1.2 loaded"
    local a = R.AutoSettle(run, ctx, "v"); T.eq(a.verdict, "pass"); T.eq(a.at, nil, "settled on its turn")
end)
test("judging at start keeps the current step when it is still open", function()
    local run, ctx = mkSteps({ walk("w"), asyncStep("v", "ready") }, nil, { DB = { log = { "ready" } } })
    T.eq(R.JudgeAtStart(run, ctx), 1); T.eq(R.CurrentId(run), "w")
end)

test("a step that does not apply keeps its place after a category pick, and a rerun checks it again", function()
    local s = walk("m"); s.requires = { "caster" }; s.category = "one"
    local n = walk("n"); n.category = "one"
    local o = walk("o"); o.category = "two"
    local plan = { kind = "plan", ct = 1, addon = "KeepThat", title = "t", requirements = { caster = caster },
        categories = { { id = "one", title = "One" }, { id = "two", title = "Two" } },
        logs = { debug = { global = "DB", path = "log", format = "strings" } }, sections = { { id = "s", title = "S", steps = { s, n, o } } } }
    local ctx = { plan = plan, client = "classic-era", build = "1.15", character = "X", now = 100, env = hunter(), planDigest = "d", selected = { "one" } }
    local run = R.New(ctx)
    R.MarkInapplicable(run, ctx, "m", caster.text)
    R.Select(run, ctx, "two")
    T.same(run.order, { "m", "n", "o" }, "still in the order")
    T.eq(R.Trigger(run, ctx, "m"), "step", "it can be shown"); T.ok(R.Show(run, ctx, "m"))
    ctx.env.UnitClass = function() return "Mage", "MAGE" end
    T.eq(R.Rerun(run, ctx, "one"), 1, "the rerun reopens it")
    T.eq(run.steps.m.verdict, "pending"); T.eq(run.steps.m.unmet, nil); T.eq(R.Unmet(ctx, s), nil, "a Mage meets it now")
    R.Begin(run, ctx, "m"); R.Verdict(run, ctx, "m", "pass")
    T.eq(run.steps.m.unmet, nil)
    R.MarkInapplicable(run, ctx, "n", "reason"); R.Verdict(run, ctx, "n", "pass")
    T.eq(run.steps.n.unmet, nil, "a step with a result keeps no reason")
end)
test("an async step reads the whole log on every attempt, so it passes again after Undo", function()
    local run, ctx = mkSteps({ asyncStep("v", "version 1.2"), walk("w") }, nil, { DB = { log = { "version 1.2 loaded" } } })
    T.eq(R.JudgeAtStart(run, ctx), 1)
    T.ok(R.Undo(run, ctx, "v"))
    local a = R.Begin(run, ctx, "v"); T.eq(a.snapshots, nil, "no position: the whole log")
    T.eq(R.AutoSettle(run, ctx, "v").verdict, "pass")
end)

-- A recorded result is written once and never retried, so it is judged with no allowance: it never says "still checking the log".
local function longLog(ctx, env, match)
    ctx.plan.sections[1].steps[1].assertions[1] = { kind = "log", source = "debug", pattern = "item=(%d+).*TARGET.*count=(%d+)", scope = "session" }
    env.DB.log = {}
    for i = 1, 2001 do env.DB.log[i] = "item=" .. i .. " some ordinary log text about bags and vendors and slots, nothing to see here" end
    if match then env.DB.log[2001] = "item=7 the one TARGET line with count=3" end
end
test("a verdict on a long log is judged whole, whatever the card's allowance, and the saved attempt never says still checking", function()
    local keep = ns.Pattern.PASS_ALLOWANCE
    ns.Pattern.PASS_ALLOWANCE = 500
    for _, match in ipairs({ true, false }) do
        ns.Pattern.ClearCache()
        local run, ctx, env = mk()
        longLog(ctx, env, match)
        R.Begin(run, ctx, "a")
        local live = ns.Evidence.Preview(ctx.plan.sections[1].steps[1], run.steps.a.attempts[1].snapshots, ctx.plan, env)
        T.eq(live[1].state, "waiting", "the live card is cut short, which is fine")
        local a = R.Verdict(run, ctx, "a", "pass")
        if match then T.eq(a.verdict, "pass"); T.eq(a.evidence, "matched") else T.eq(a.verdict, "unverified") end
        for _, o in ipairs(a.outcomes) do T.ok(tostring(o.why) ~= ns.Evidence.PENDING, "an outcome says still checking: " .. tostring(o.why)) end
        local saved = ns.Json.Encode(R.Export(run))
        T.ok(not saved:find("still checking", 1, true), "nothing saved says still checking")
    end
    ns.Pattern.PASS_ALLOWANCE = keep
end)
test("a verdict recorded from inside a card pass is judged whole too", function()
    local keep = ns.Pattern.PASS_ALLOWANCE
    ns.Pattern.PASS_ALLOWANCE = 500
    ns.Pattern.ClearCache()
    local run, ctx, env = mk()
    longLog(ctx, env, true)
    R.Begin(run, ctx, "a")
    local a = ns.Pattern.Pass(function() return R.Verdict(run, ctx, "a", "pass") end)
    T.eq(a.verdict, "pass"); T.eq(a.evidence, "matched")
    ns.Pattern.PASS_ALLOWANCE = keep
end)
test("a step that settles by itself at its timeout is judged whole too", function()
    local keep = ns.Pattern.PASS_ALLOWANCE
    ns.Pattern.PASS_ALLOWANCE = 500
    ns.Pattern.ClearCache()
    local run, ctx, env = mk()
    local st = ctx.plan.sections[1].steps[1]
    longLog(ctx, env, false)
    st.assertions[1].absent = true; st.auto = true; st.timeout = 5; st.verify = { "assertions" }
    R.Begin(run, ctx, "a")
    ctx.now = ctx.now + 6
    local a = R.AutoSettle(run, ctx, "a")
    T.ok(a and a.verdict == "pass", "no line matches, so the absence holds: " .. tostring(a and a.verdict))
    for _, o in ipairs(a.outcomes) do T.ok(tostring(o.why) ~= ns.Evidence.PENDING) end
    ns.Pattern.PASS_ALLOWANCE = keep
end)

test("TickExpect records expect checkbox ticks without changing verdict", function()
    local s = walk("e"); s.expect = { "First check.", "Second check." }
    local run, ctx = mkSteps({ s })
    R.Begin(run, ctx, "e")
    T.ok(R.TickExpect(run, ctx, "e", 1, true))
    T.eq(run.steps.e.verdict, "pending")
    T.eq(run.steps.e.attempts[1].expectTicks[1], ctx.now)
    T.eq(run.steps.e.attempts[1].expectTicks[2], false)
    T.ok(R.TickExpect(run, ctx, "e", 1, false))
    T.eq(run.steps.e.attempts[1].expectTicks[1], false)
    R.End(run, ctx.now)
    T.eq(R.TickExpect(run, ctx, "e", 1, true), false, "an ended run refuses edits")
    T.eq(run.steps.e.attempts[1].expectTicks[1], false)
end)

local function bgStep(id, line, absent)
    local a = { kind = "log", source = "debug", contains = line }
    if absent then a.absent = true; a.scope = "run" end
    return { id = id, title = id, action = { kind = "manual", text = "Wait." }, expect = "e", verify = { "assertions" },
        auto = true, background = true, assertions = { a } }
end
test("background polling shares captures until a step supplies a new value", function()
    local provide = bgStep("provide", "unused")
    provide.assertions[1] = { kind = "log", source = "debug", pattern = "^learn (%d+)$", capture = "npc" }
    local run, ctx, env = mkSteps({ walk("w"), provide, bgStep("use", "use {npc}"), bgStep("quiet", "forbidden", true) })
    local captures, reads = R.Captures, 0
    H.stub(R, "Captures", function(r) reads = reads + 1; return captures(r) end)
    local rev = run.revision
    T.eq(R.ArmBackground(run, ctx), 3)
    T.ok(run.revision > rev)
    rev = run.revision
    T.eq(R.ArmBackground(run, ctx), 0)
    T.eq(#R.SettleBackground(run, ctx), 0)
    T.eq(run.revision, rev, "an idle poll must not create another saved revision")
    T.eq(reads, 1, "one scan for all waiting watchers")
    env.DB.log[2], env.DB.log[3], env.DB.log[4] = "learn 42", "use 42", "forbidden"
    T.eq(#R.SettleBackground(run, ctx), 3)
    T.eq(run.steps.use.verdict, "pass", "same tick sees the new capture")
    T.eq(run.steps.quiet.verdict, "fail", "do not wait for run end after a contradiction")
    T.eq(R.CurrentId(run), "w")
    R.End(run, 102)
    T.eq(R.ArmBackground(run, ctx), 0)
end)

test("a background pass without a capture keeps the cached values for waiting steps", function()
    local run, ctx, env = mkSteps({ bgStep("ready", "hit"), bgStep("waiting", "later") })
    R.ArmBackground(run, ctx)
    env.DB.log[2] = "hit"
    local captures, reads = R.Captures, 0
    H.stub(R, "Captures", function(r) reads = reads + 1; return captures(r) end)
    T.eq(#R.SettleBackground(run, ctx), 1)
    T.ok(reads <= 2, "at most one preview scan and one verdict scan")
end)

test("background retries ignore stale membership and save a newly opened attempt once", function()
    local dep = bgStep("dep", "wait")
    dep.requires = { "loaded" }
    local run, ctx, env = mkSteps({ walk("w"), dep }, { loaded = { probe = "addon-loaded", name = "Optional" } })
    run.bg.w = true
    ctx.plan.sections[1].steps[1].auto = true
    T.eq(R.ArmBackground(run, ctx), 0)
    T.eq(#run.steps.w.attempts, 0)
    run.bg.w = nil
    local rev = run.revision
    env.IsAddOnLoaded = function() return true end
    T.eq(#R.SettleBackground(run, ctx), 0)
    T.ok(run.revision > rev)
    rev = run.revision
    R.SettleBackground(run, ctx)
    T.eq(run.revision, rev)
    T.eq(#run.steps.dep.attempts, 1)
end)

test("background checks wait for a late dependency and distinguish run and attempt windows", function()
    local late, whole = bgStep("late", "found"), bgStep("whole", "found")
    late.requires, whole.requires = { "loaded" }, { "loaded" }
    whole.assertions[1].scope = "run"
    local run, ctx, env = mkSteps({ walk("w"), late, whole }, { loaded = { probe = "addon-loaded", name = "Optional" } })
    local loaded = false
    env.IsAddOnLoaded = function() return loaded end
    R.JudgeAtStart(run, ctx)
    env.DB.log[2] = "found"
    local rev = run.revision
    T.eq(#R.SettleBackground(run, ctx), 0)
    T.eq(run.revision, rev, "a blocked poll saves nothing")
    loaded, ctx.now = true, 105
    T.eq(#R.SettleBackground(run, ctx), 1)
    T.eq(run.steps.whole.verdict, "pass")
    T.eq(run.steps.late.attempts[1].started, 105)
    T.eq(run.steps.late.verdict, "pending")
    env.DB.log[3] = "found again"
    T.eq(#R.SettleBackground(run, ctx), 1)
    T.eq(R.CurrentId(run), "w")
    local saved = R.Export(run)
    T.eq(saved.steps.late.attempts[1].by, "auto")
    T.eq(saved.steps.late.attempts[1].snapshots, nil)
end)

test("an inapplicable background check and a blocked one cannot pass at run end", function()
    local mage, late = bgStep("mage", "hit"), bgStep("late", "never", true)
    mage.requires, late.requires = { "caster" }, { "loaded" }
    local run, ctx = mkSteps({ walk("first"), mage, walk("next"), late },
        { caster = caster, loaded = { probe = "addon-loaded", name = "Optional" } }, hunter())
    R.JudgeAtStart(run, ctx)
    T.eq(run.steps.mage.verdict, "inapplicable")
    T.eq(run.steps.mage.unmet, caster.text)
    T.eq(R.CurrentId(run), "first")
    R.FinalizeBackground(run, ctx)
    T.eq(run.steps.late.verdict, "unverified")
    T.eq(#run.steps.late.attempts, 0, "no attempt before the prerequisite")
end)

test("Undo rearms a background check without replacing the manual card", function()
    local run, ctx, env = mkSteps({ walk("w"), bgStep("bg", "hit") })
    R.JudgeAtStart(run, ctx)
    env.DB.log[2] = "hit"
    R.SettleBackground(run, ctx)
    T.ok(R.UndoLast(run, ctx))
    T.eq(R.CurrentId(run), "w")
    T.eq(#R.SettleBackground(run, ctx), 0)
    env.DB.log[3] = "another hit"
    T.eq(#R.SettleBackground(run, ctx), 1)
    T.eq(run.steps.bg.attempts[1].at, "background")
    T.eq(R.CurrentId(run), "w")
end)

test("a category added later also arms background checks", function()
    local _, ctx, env = mkSteps({ walk("w") })
    ctx.plan.sections[2] = { id = "extra", title = "Extra", steps = { bgStep("late", "later") } }
    ctx.selected = { "s" }
    local run = R.New(ctx)
    T.ok(R.Select(run, ctx, "extra"))
    R.JudgeAtStart(run, ctx, { "late" })
    env.DB.log[#env.DB.log + 1] = "later"
    R.SettleBackground(run, ctx)
    T.eq(run.steps.late.verdict, "pass")
    T.eq(R.CurrentId(run), "w")
end)

test("background step arms at start, settles mid-run without moving current step, and finalizes at run end", function()
    local run, ctx, env = mkSteps({ bgStep("b1", "hit-1"), walk("w"), bgStep("b2", "never-seen"), bgStep("b3", "forbidden", true) })
    T.eq(R.CurrentId(run), "w", "skips background step at run start")
    R.JudgeAtStart(run, ctx)
    T.eq(run.steps.b1.attempts[1].at, "background")
    T.eq(run.steps.b2.attempts[1].at, "background")
    T.eq(run.steps.b3.attempts[1].at, "background")
    R.Begin(run, ctx, "w")
    env.DB.log[#env.DB.log + 1] = "hit-1"
    local settled = R.SettleBackground(run, ctx)
    T.eq(#settled, 1); T.eq(settled[1].step.id, "b1"); T.eq(settled[1].attempt.verdict, "pass")
    T.eq(R.CurrentId(run), "w", "foreground step stays active")
    T.eq(run.steps.b2.verdict, "pending")
    T.eq(run.steps.b3.verdict, "pending")
    local fin = R.FinalizeBackground(run, ctx)
    T.eq(#fin, 2)
    T.eq(run.steps.b2.verdict, "unverified", "unmet positive background step records unverified at run end")
    T.eq(run.steps.b3.verdict, "pass", "uncontradicted run-scoped absence background step passes at run end")
end)


-- #1001: who opened and who finished each attempt.
test("an attempt says which CheckThat opened it, and who finished it only when that differs", function()
    H.stub(ns, "version", "1.5.0")
    local run, ctx = mk()
    R.Begin(run, ctx, "a"); local same = R.Verdict(run, ctx, "a", "skip")
    T.eq(same.writerVersion, "1.5.0"); T.eq(same.finishedWriter, nil)
    R.Begin(run, ctx, "b")
    run = assert(ns.Json.Decode(assert(ns.Json.Encode(run)))) -- a reload between open and verdict
    ns.version = "1.6.0"
    local up = R.Verdict(run, ctx, "b", "skip")
    T.eq(up.writerVersion, "1.5.0"); T.eq(up.finishedWriter, "1.6.0")
    ns.version = "1.7.0"; R.Touch(run, 900) -- only a save
    same = run.steps.a.attempts[1]
    T.eq(run.writerVersion, "1.7.0"); T.eq(same.writerVersion, "1.5.0"); T.eq(same.finishedWriter, nil)
    T.eq(up.finishedWriter, "1.6.0")
    T.eq(R.Export(run).steps.b.attempts[1].finishedWriter, "1.6.0")
end)
test("an unknown version is never written as a version, and an old attempt gets no opening writer", function()
    H.stub(ns, "version", "unknown")
    local run, ctx = mk()
    R.Begin(run, ctx, "a")
    T.eq(run.steps.a.attempts[1].writerVersion, nil)
    T.eq(R.Verdict(run, ctx, "a", "skip").finishedWriter, nil, "neither end is known")
    R.Begin(run, ctx, "b"); ns.version = "1.6.0"
    local a = R.Verdict(run, ctx, "b", "skip")
    T.eq(a.writerVersion, nil); T.eq(a.finishedWriter, "1.6.0")
    local again, ctx2 = mk()
    R.Begin(again, ctx2, "a"); ns.version = ""
    a = R.Verdict(again, ctx2, "a", "skip")
    T.eq(a.writerVersion, "1.6.0"); T.eq(a.finishedWriter, "unknown")
end)
test("background, async and held attempts keep the version that opened them", function()
    H.stub(ns, "version", "1.5.0")
    local run, ctx, env = mkSteps({ walk("w"), asyncStep("v", "ready"), bgStep("bg", "hit") }, nil, { DB = { log = { "ready" } } })
    R.JudgeAtStart(run, ctx)
    T.eq(run.steps.v.attempts[1].writerVersion, "1.5.0"); T.eq(run.steps.v.attempts[1].finishedWriter, nil)
    T.eq(run.steps.bg.attempts[1].writerVersion, "1.5.0")
    R.Begin(run, ctx, "w")
    T.eq(R.Verdict(run, ctx, "bg", "pass", nil, "auto", true), nil, "held: the line has not arrived")
    ns.version = "1.6.0"
    env.DB.log[2] = "hit"
    R.SettleBackground(run, ctx)
    T.eq(run.steps.bg.attempts[1].writerVersion, "1.5.0"); T.eq(run.steps.bg.attempts[1].finishedWriter, "1.6.0")
end)

-- #1002: the weaker of the error coverage at the opening and at the verdict.
test("an attempt records error coverage only when either end was not confirmed", function()
    local now = "confirmed"
    H.stub(ns.Errors, "Coverage", function() return now end)
    local run, ctx = mk()
    local function play(open, done)
        now = open; local r, c = mk(); R.Begin(r, c, "a")
        now = done; return R.Verdict(r, c, "a", "skip")
    end
    for _, row in ipairs({ { "confirmed", "confirmed" }, { "unconfirmed", "confirmed", "unconfirmed" },
        { "confirmed", "unconfirmed", "unconfirmed" }, { "blocked", "confirmed", "blocked" },
        { "unconfirmed", "blocked", "blocked" }, { "confirmed", "blocked", "blocked" } }) do
        local a = play(row[1], row[2])
        T.eq(a.errorCoverage, row[3], row[1] .. " then " .. row[2]); T.eq(a.openCoverage, nil)
    end
    now = "confirmed"
    R.Begin(run, ctx, "a"); run.steps.a.attempts[1].openCoverage = nil -- opened before formatRev 10
    local newer = R.New(ctx)
    R.Begin(newer, ctx, "a"); newer.steps.a.attempts[1].openCoverage = "a state of a later version"
    T.eq(R.Verdict(newer, ctx, "a", "skip").errorCoverage, "unconfirmed")
    T.eq(R.Verdict(run, ctx, "a", "skip").errorCoverage, "unconfirmed")
    R.Begin(run, ctx, "b")
    T.eq(run.steps.b.attempts[1].openCoverage, "confirmed")
    T.eq(R.Export(run).steps.b.attempts[1].openCoverage, nil, "saved variables only")
    R.End(run, 200)
    T.eq(run.steps.b.attempts[1].openCoverage, nil)
end)
finish()
