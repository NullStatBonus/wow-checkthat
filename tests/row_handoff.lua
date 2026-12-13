-- Drive the compiled pilot through both addons. No replay-generated evidence.
local path, interface = arg[1], tonumber(arg[2])
local f = assert(io.open(path, "rb"))
local plan = f:read("*a")
f:close()
local function loadClient(db)
    local ns, _, _, _, H = dofile("tests/harness.lua")()
    H.stubClient({ toc = interface, widgets = true })
    H.plain(ns)
    CheckThatDB = { global = db }
    CheckThat = ns.Facts.API()
    local env = ns.Adapter.Env()
    env.IsAddOnLoaded = function(name) return name == "RowCheck" end
    ns.App.Init(db, env)
    db.log.enabled = true
    local row = {}
    assert(loadfile("examples/RowCheck/Core.lua"))("RowCheck", row)
    row.panel:GetScript("OnEvent")(row.panel, "ADDON_LOADED", "RowCheck")
    return ns.App, row
end

local function check(offset, verdict, want, selected)
    local db = {}
    RowCheckDB = nil
    local app, row = loadClient(db)
    assert(app.ImportPlan(plan))
    local run = assert(app.Start("RowCheck"))
    assert(app.Begin())
    -- The previous test build was still loaded when the new plan arrived.
    local report = CheckThat.Report
    CheckThat.Report = function(addon, key, value)
        return report(addon, key, key == "version" and 101 or value)
    end
    row.selectLast:Click()
    assert(not app.AutoSettle(), "stale version accepted")
    CheckThat.Report = report
    row.selectLast:Click()
    assert(app.AutoSettle().verdict == "pass", "version and selection")
    assert(app.Begin())
    -- A correct measurement made before reload must never pass the final step.
    row.scroll.GetVerticalScroll = function() return 192 end
    row.check:Click()
    assert(not app.AutoSettle() and run.steps["row.saved"].verdict == "pending")
    app, row = loadClient(db)
    app.MarkReloaded()
    app.Log("resumed run " .. run.runId .. " after load")
    assert(app.AutoSettle().verdict == "pass", "reload")
    assert(run.steps["row.saved"].verdict == "pass", "background callback")
    if selected then RowCheckDB.selected = selected end
    if offset then row.scroll.GetVerticalScroll = function() return offset end
    else row.scroll.GetVerticalScroll = function() error("missing reading") end end
    assert(app.Begin())
    assert(not app.AutoSettle(), "automatic checks cannot judge clipping")
    local result = assert(app.Verdict(verdict))
    assert(result.verdict == want, tostring(offset) .. ": expected " .. want .. ", got " .. result.verdict)
end

check(191, "pass", "pass")
check(192, "pass", "pass")
check(190, "pass", "fail")
check(193, "pass", "fail")
check(191, "pass", "fail", 11)
check(nil, "pass", "unverified")
check(192, "partial", "partial")
