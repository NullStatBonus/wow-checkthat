local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
local function plan()
    return { kind = "plan", ct = 2, needs = 6, addon = "KeepThat", title = "Visual",
        sections = { { id = "s", title = "S", steps = {
            { id = "a", title = "A", action = { kind = "manual", text = "Click." }, expect = "Visible.", verify = { "player" },
                visual = { target = "Main", at = "before", checks = {
                    { id = "Label", kind = "text", equals = "Visible" },
                    { id = "Center", kind = "centered", withinPixels = 32 },
                    { id = "Fit", kind = "fits" }, { id = "Paint", kind = "painted" },
                    { id = "Hit", kind = "receivesPointer" },
                }, input = { id = "Click", kind = "click", at = "center", callbacks = 1 } } },
            { id = "b", title = "B", action = { kind = "manual", text = "Observe." }, expect = "Ready.", verify = { "player" },
                visual = { exclude = "native-only" } },
        } } } }
end
local function first(p) return p.sections[1].steps[1].visual end
local function valid(p) T.same(ns.Plan.Validate(p), {}) end
local function invalid(change)
    local p = plan()
    change(first(p), p)
    T.ok(#ns.Plan.Validate(p) > 0, "malformed visual plan accepted")
end
test("v2 validates strict visual data without rewriting it", function()
    local p = plan()
    local before = ns.Json.Encode(p)
    valid(p)
    T.eq(ns.Json.Encode(p), before)
    local v = first(p)
    v.input, v.subject, v.at = nil, "uniqueTextChild", "after"
    v.checks[1].equals = string.rep("é", 128)
    v.checks[2].withinPixels = 0
    p.sections[1].steps[2].visual.exclude = "nonvisual"
    valid(p)
end)
test("only v2 with revision 6 accepts visual data, on every expanded step", function()
    invalid(function(_, p) p.needs = nil end)
    invalid(function(_, p) p.needs = 5 end)
    invalid(function(_, p) p.ct = 1; p.needs = 5 end)
    invalid(function(_, p) p.sections[1].steps[2].visual = nil end)
    invalid(function(_, p) p.sections[1].steps[4] = p.sections[1].steps[2] end)
    invalid(function(_, p) p.sections.other = p.sections[1] end)
    invalid(function(_, p) p.sections[1].steps[1].visual = false end)
    invalid(function(_, p) p.sections[1].steps[2].visual.target = "Target" end)
    invalid(function(_, p) p.sections[1].steps[2].visual.exclude = "other" end)
end)
test("visual checks reject ambiguous shapes, IDs, text and bounds", function()
    invalid(function(v) v.exclude = "nonvisual" end)
    invalid(function(v) v.unknown = true end)
    invalid(function(v) v.target = "_Main" end)
    invalid(function(v) v.target = string.rep("A", 65) end)
    invalid(function(v) v.target = "A\n" end)
    invalid(function(v) v.at = "during" end)
    invalid(function(v) v.subject = "other" end)
    invalid(function(v) v.checks = {} end)
    invalid(function(v) v.checks[7] = v.checks[5] end)
    invalid(function(v) v.checks.other = v.checks[1] end)
    invalid(function(v) for i = 6, 17 do v.checks[i] = { id = "Check" .. i, kind = "fits" } end end)
    invalid(function(v) v.checks[1].id = "Center" end)
    invalid(function(v) v.checks[1].equals = "" end)
    invalid(function(v) v.checks[1].equals = string.rep("é", 129) end)
    invalid(function(v) v.checks[1].equals = string.char(255) end)
    invalid(function(v) v.checks[1].withinPixels = 1 end)
    invalid(function(v) v.checks[2].withinPixels = 33 end)
    invalid(function(v) v.checks[2].withinPixels = 0.5 end)
    invalid(function(v) v.checks[2].withinPixels = -1 end)
    invalid(function(v) v.checks[3].equals = "yes" end)
    invalid(function(v) v.checks[3].kind = "unknown" end)
end)
test("visual input requires a pointer check and matching before/self checkpoint", function()
    invalid(function(v) v.input.id = "Hit" end)
    invalid(function(v) v.input.kind = "press" end)
    invalid(function(v) v.input.at = "left" end)
    invalid(function(v) v.input.callbacks = 2 end)
    invalid(function(v) v.input.code = "return true" end)
    invalid(function(v) v.at = "after" end)
    invalid(function(v) v.subject = "uniqueTextChild" end)
    invalid(function(v) v.checks[5] = nil end)
end)
test("importing v2 preserves active v1 run and existing results format", function()
    local App = ns.App
    local db = {}
    local env = { time = function() return 1000 end,
        GetBuildInfo = function() return "1.15.7", "63000", "x", 11507 end,
        UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end }
    App.Init(db, env)
    local legacy = plan()
    legacy.ct, legacy.needs = 1, 5
    for _, st in ipairs(legacy.sections[1].steps) do st.visual = nil end
    valid(legacy)
    T.ok(App.ImportPlan(assert(ns.Codec.Encode(legacy))))
    T.ok(App.Start("KeepThat"))
    App.Begin()
    T.eq(App.Verdict("pass").verdict, "pass")
    local run = App.Current()
    local oldDigest = run.planDigest
    local oldExport = assert(App.Export(run.runId))
    local p = plan()
    local encoded = assert(ns.Codec.Encode(p))
    T.same(assert(ns.Codec.Decode(encoded)), p)
    T.same(assert(App.ImportPlan(encoded)), p)
    local newDigest = db.plans.KeepThat.digest
    T.ok(newDigest ~= oldDigest)
    db = assert(ns.Json.Decode(assert(ns.Json.Encode(db))))
    App.Init(db, env)
    T.same(db.plans.KeepThat.plan, p)
    T.same(db.planStore[oldDigest], legacy)
    T.eq(App.Current().planDigest, oldDigest)
    T.eq(App.Export(run.runId), oldExport)
    T.eq(assert(ns.Codec.Decode(oldExport)).ct, 1)
    T.eq(App.Recent()[1].id, newDigest)
    T.eq(App.Recent()[2].id, oldDigest)
    T.same(assert(App.UseRecent(oldDigest)), legacy)
    T.same(db.plans.KeepThat.plan, legacy)
    T.same(assert(App.UseRecent(newDigest)), p)
    T.same(db.plans.KeepThat.plan, p)

    local visualRun = assert(App.Start("KeepThat"))
    T.ok(visualRun.runId ~= run.runId)
    local current, ctx, step = App.Current()
    T.eq(current.planDigest, newDigest)
    T.same(ctx.plan, p)
    T.same(step.visual, first(p))
    App.Begin()
    T.eq(App.Verdict("fail").verdict, "fail")
    local newExport = assert(App.Export(visualRun.runId))
    T.eq(assert(ns.Codec.Decode(newExport)).ct, 1)

    db = assert(ns.Json.Decode(assert(ns.Json.Encode(db))))
    App.Init(db, env)
    T.eq(App.Export(run.runId), oldExport)
    T.eq(App.Export(visualRun.runId), newExport)
    T.ok(App.OpenRun(run.runId))
    current, ctx = App.Current()
    T.same(ctx.plan, legacy)
    T.eq(current.steps.a.verdict, "pass")
    T.ok(App.OpenRun(visualRun.runId))
    current, ctx = App.Current()
    T.same(ctx.plan, p)
    T.eq(current.steps.a.verdict, "fail")

    local before = ns.Json.Encode(db)
    first(p).input.callbacks = 2
    T.ok(not App.ImportPlan(assert(ns.Codec.Encode(p))))
    T.eq(ns.Json.Encode(db), before)
end)
finish()
