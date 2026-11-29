-- Judges a plan's checks against saved variables, offline.
--
--   luajit tools/replay_sv.lua PLAN.json FIXTURE.lua [FIXTURE.lua ...]     (prints the result as JSON)
--
-- PLAN.json is the plan as ct.py compiles it (cases expanded, sections merged). Each FIXTURE.lua is a SavedVariables file.
-- Every check reads the whole log, as scope session does: the step's own window is not in the fixture. A check that
-- needs that window to pass (absent, exactly, max, a fact that is missing) never passes here: it is "skipped". It can
-- still fail, when the whole log already contradicts it. A state probe needs the game and is "skipped". A capture check that passes
-- keeps its value for the later checks that read it as {name} (from the run's own record when the fixture has it); one that reads
-- a capture no check took is "skipped".
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local ns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", ns)
assert(loadfile(here .. "/CheckThat/Model/Plan.lua"))("CheckThat", ns) -- the pattern rules Evidence applies before it runs a pattern
assert(loadfile(here .. "/CheckThat/Model/Pattern.lua"))("CheckThat", ns) -- runs a plan's patterns with a step budget
assert(loadfile(here .. "/CheckThat/Model/Evidence.lua"))("CheckThat", ns)
local Evidence = ns.Evidence

local function fail(msg) io.stderr:write(msg, "\n"); os.exit(2) end

local f = io.open(arg[1], "rb") or fail("cannot open " .. tostring(arg[1]))
local plan, err = ns.Json.Decode(f:read("*a")); f:close()
if not plan then fail(err) end

local env = {}
for i = 2, #arg do
    local chunk, e = loadfile(arg[i], "t")
    if not chunk then fail(e) end
    setfenv(chunk, env)
    local ok, e2 = pcall(chunk)
    if not ok then fail(tostring(e2)) end
end

local function needsWindow(a)
    local c = a.count or {}
    return a.absent or c.exactly ~= nil or c.max ~= nil or (a.kind == "fact" and a.op == "missing")
end

local function label(a)
    return a.label or (a.kind .. " " .. tostring(a.equals or a.contains or a.pattern or a.key or a.probe or ""))
end

-- The values the plan's capture checks took, in step order (#225): a later check reads them as {name}. A value comes from the
-- run itself when the fixture holds CheckThat's saved variables: the newest run of the plan's addon, the captures of the attempt
-- that holds a step's pass or partial result (a step of that run with another result gives none). Without that record, the value
-- comes from the lines after the run's saved start position of the log, and only with neither from the whole saved log.
local caps = {}
local planRun
do
    local db = env.CheckThatDB
    local runs = type(db) == "table" and type(db.global) == "table" and db.global.runs
    for _, r in pairs(type(runs) == "table" and runs or {}) do
        if type(r) == "table" and r.addon == plan.addon and type(r.steps) == "table" and (not planRun or (tonumber(r.started) or 0) > (tonumber(planRun.started) or 0)) then planRun = r end
    end
end
local function captured(stepId, a, b)
    local rec = planRun and planRun.steps[stepId]
    if type(rec) == "table" then
        if rec.verdict ~= "pass" and rec.verdict ~= "partial" then return nil end
        for i = #(rec.attempts or {}), 1, -1 do
            local at = rec.attempts[i]
            if at.verdict then return type(at.captures) == "table" and type(at.captures[a.capture]) == "string" and at.captures[a.capture] or nil end
        end
        return nil
    end
    local start = planRun and type(planRun.snapshots) == "table" and planRun.snapshots[a.source]
    if start then
        local w = {}
        for k, v in pairs(b) do w[k] = v end
        w.scope = "run"
        return Evidence.Captured(w, { ["@run " .. tostring(a.source)] = start }, plan, env)
    end
    return Evidence.Captured(b, nil, plan, env)
end
local function judge(stepId, given)
    local a, missing = Evidence.Fill(given, plan, caps)
    if not a then return "skipped", Evidence.NoValue(missing) end
    if a.kind == "state" then return "skipped", "a state probe needs the game" end
    local src = plan.logs and plan.logs[a.source]
    if not (src and Evidence.ReadLog(src, env)) then return "skipped", "the fixture does not hold this log" end
    local b = {}
    for k, v in pairs(a) do b[k] = v end
    b.scope = "session"
    local r, why = Evidence.Check(b, nil, plan, env)
    if r == "pass" and type(a.capture) == "string" then caps[a.capture] = captured(stepId, a, b) end
    if r == "pass" then
        if needsWindow(a) then return "skipped", "not judged offline: this check needs the step's own window" end
        return "pass"
    end
    return "fail", why
end

local out = {}
for _, sec in ipairs(plan.sections) do
    for _, st in ipairs(sec.steps) do
        for _, a in ipairs(st.assertions or {}) do
            if not a.diagnostic then
                local r, why = judge(st.id, a)
                out[#out + 1] = { step = st.id, label = label(a), result = r, why = why }
            end
        end
    end
end
local s, e = ns.Json.Encode(out)
if not s then fail(e) end
io.write(s, "\n")
