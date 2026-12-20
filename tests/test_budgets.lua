-- Budgets (#438): saved-variables size after a fixed long run, and counts of frames, event registrations and OnUpdate handlers.
-- Raising a budget in tests/budgets.json is a reviewed change.
local ns, test, T, finish, H = dofile("tests/harness.lua")()

local st = H.stubClient({ client = "era" })

-- Track real CreateFrame calls, event registrations, and OnUpdate scripts on frames created by CheckThat + its libs.
local created = {}
local realCreate = _G.CreateFrame
_G.CreateFrame = function(...)
    local f = realCreate(...)
    created[#created + 1] = f
    local reg = {}
    f._budgetEvents = reg
    local origReg = rawget(f, "RegisterEvent")
    f.RegisterEvent = function(self, ev, ...)
        if type(ev) == "string" then reg[ev] = true end
        if type(origReg) == "function" then return origReg(self, ev, ...) end
    end
    local origUnreg = rawget(f, "UnregisterEvent")
    f.UnregisterEvent = function(self, ev, ...)
        if type(ev) == "string" then reg[ev] = nil end
        if type(origUnreg) == "function" then return origUnreg(self, ev, ...) end
    end
    local origUnregAll = rawget(f, "UnregisterAllEvents")
    f.UnregisterAllEvents = function(self, ...)
        for k in pairs(reg) do reg[k] = nil end
        if type(origUnregAll) == "function" then return origUnregAll(self, ...) end
    end
    return f
end

local function countWork()
    local events, onUpdate = 0, 0
    for _, f in ipairs(created) do
        local reg = rawget(f, "_budgetEvents")
        if type(reg) == "table" then
            for _, on in pairs(reg) do if on then events = events + 1 end end
        end
        local sc = rawget(f, "scripts")
        if type(sc) == "table" and type(sc.OnUpdate) == "function" then
            onUpdate = onUpdate + 1
        end
    end
    return #created, events, onUpdate
end

local function loadBudgets()
    local fh = assert(io.open("tests/budgets.json", "r"))
    local text = fh:read("*a"); fh:close()
    local data = assert(ns.Json.Decode(text), "tests/budgets.json decodes")
    return assert(data.budgets, "budgets table")
end

local function makeLongPlan(nSteps)
    local steps = {}
    for i = 1, nSteps do
        steps[i] = {
            id = "s." .. i,
            title = "Step " .. i,
            action = { kind = "manual", text = "Do action " .. i },
            expect = "Result " .. i .. " appears",
            verify = { "player" },
        }
    end
    return assert(ns.Codec.Encode({
        ct = 1,
        kind = "plan",
        addon = "BudgetProbe",
        title = "Fixed 50-step budget plan",
        sections = { { id = "main", title = "Main", steps = steps } },
    }))
end

local function runFixedSession(planStr, nSteps)
    local plan, err = ns.App.ImportPlan(planStr)
    T.ok(plan, err)
    ns.App.Start("BudgetProbe")
    ns.Card.Show()
    ns.Tracker.Refresh()
    local activeFrames, activeEvents, activeOnUpdate = countWork()
    for i = 1, nSteps do
        _G.CheckThat.Report("BudgetProbe", "step", i)
        ns.Card.Refresh()
        if i % 10 == 0 then
            ns.App.Verdict("fail", "Observed issue on step " .. i)
        elseif i % 7 == 0 then
            ns.App.Verdict("skip")
        else
            ns.App.Verdict("pass")
        end
    end
    ns.Card.Refresh()
    T.ok(ns.App.Export(), "export succeeds")
    if _G.CheckThatCard then _G.CheckThatCard:Hide() end
    return activeFrames, activeEvents, activeOnUpdate
end

test("budgets (#438): saved variables size and background work stay within recorded limits", function()
    H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
    local addon = ns.addon
    CheckThatDB = nil
    addon:OnInitialize()
    addon:OnEnable()
    ns.Card.HOLD = 0

    local budgets = loadBudgets()
    local framesIdle, eventsIdle, onUpdateIdle = countWork()

    local planStr = makeLongPlan(50)
    local _, eventsActive, onUpdateActive = runFixedSession(planStr, 50)
    local framesAfterRun1, eventsAfterRun1, onUpdateAfterRun1 = countWork()
    local savedBytes1 = #assert(ns.Json.Encode(CheckThatDB))

    -- Second 50-step run: checks for per-run frame/listener/OnUpdate leaks and bounded DB growth
    runFixedSession(planStr, 50)
    local framesAfterRun2, eventsAfterRun2, onUpdateAfterRun2 = countWork()
    local savedBytes2 = #assert(ns.Json.Encode(CheckThatDB))

    if os.getenv("CT_PRINT_BUDGETS") == "1" then
        io.write(string.format(
            "BUDGETS saved_bytes_run1=%d saved_bytes_run2=%d frames_idle=%d frames_after_run=%d events_idle=%d events_active=%d onupdate_idle=%d onupdate_active=%d\n",
            savedBytes1, savedBytes2, framesIdle, framesAfterRun1, eventsIdle, eventsActive, onUpdateIdle, onUpdateActive
        ))
    end

    T.ok(savedBytes1 <= budgets.saved_bytes_run1, ("saved_bytes_run1 %d > budget %d"):format(savedBytes1, budgets.saved_bytes_run1))
    T.ok(savedBytes2 <= budgets.saved_bytes_run2, ("saved_bytes_run2 %d > budget %d"):format(savedBytes2, budgets.saved_bytes_run2))
    T.ok(framesIdle <= budgets.frames_idle, ("frames_idle %d > budget %d"):format(framesIdle, budgets.frames_idle))
    T.ok(framesAfterRun1 <= budgets.frames_after_run, ("frames_after_run %d > budget %d"):format(framesAfterRun1, budgets.frames_after_run))
    T.ok(eventsIdle <= budgets.events_idle, ("events_idle %d > budget %d"):format(eventsIdle, budgets.events_idle))
    T.ok(eventsActive <= budgets.events_active, ("events_active %d > budget %d"):format(eventsActive, budgets.events_active))
    T.ok(onUpdateIdle <= budgets.onupdate_idle, ("onupdate_idle %d > budget %d"):format(onUpdateIdle, budgets.onupdate_idle))
    T.ok(onUpdateActive <= budgets.onupdate_active, ("onupdate_active %d > budget %d"):format(onUpdateActive, budgets.onupdate_active))

    -- No-leak invariants across repeated runs
    T.eq(framesAfterRun2, framesAfterRun1, "a second 50-step run creates no extra frames")
    T.eq(eventsAfterRun2, eventsAfterRun1, "a second 50-step run leaves no extra event registrations")
    T.eq(onUpdateAfterRun2, onUpdateAfterRun1, "a second 50-step run leaves no extra OnUpdate handlers")
end)

finish()
