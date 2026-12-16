-- Drive the compiled pilot through both addons. No replay-generated evidence.
local path, interface = arg[1], tonumber(arg[2])
local exportCase = arg[4]
local version, build = assert(arg[3]):match("^(.+)%.(%d+)$")
assert(version and build)
local f = assert(io.open(path, "rb"))
local plan = f:read("*a")
f:close()
local function loadClient(db)
    local ns, _, _, _, H = dofile("tests/harness.lua")()
    H.stubClient({ toc = interface, widgets = true })
    local function metadata(name, key)
        if name == "RowCheck" and key == "Version" then return "0.1.0" end
    end
    GetAddOnMetadata = metadata
    if C_AddOns then C_AddOns.GetAddOnMetadata = metadata end
    H.plain(ns)
    CheckThatDB = { global = db }
    CheckThat = ns.Facts.API()
    local env = ns.Adapter.Env()
    env.GetBuildInfo = function() return version, build, "", interface end
    env.time = function() return 1700000000 end
    env.IsAddOnLoaded = function(name) return name == "RowCheck" end
    ns.App.Init(db, env)
    db.log.enabled = true
    local row = {}
    assert(loadfile("examples/RowCheck/Core.lua"))("RowCheck", row)
    row.panel:GetScript("OnEvent")(row.panel, "ADDON_LOADED", "RowCheck")
    return ns.App, row
end

local function check(offset, verdict, want, selected, export)
    local db = {}
    RowCheckDB = nil
    local app, row = loadClient(db)
    assert(app.ImportPlan(plan))
    local run = assert(app.Start("RowCheck"))
    assert(app.Begin())
    assert(row.selectLast:IsShown() and not row.check:IsShown(), "only Select row 12 should be available")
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
    -- Simulate an old manual report even though its button is hidden.
    row.check:GetScript("OnClick")(row.check)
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
    if export then io.write((assert(app.Export(run.runId))), "\n") end
    local result = assert(app.Verdict(verdict))
    assert(result.verdict == want, tostring(offset) .. ": expected " .. want .. ", got " .. result.verdict)
    if export then
        -- The player can end a completed run after a patch without replaying the cards.
        app.env.GetBuildInfo = function() return version, tostring(tonumber(build) + 1), "", interface end
        assert(app.End(run.runId))
        for _, record in pairs(run.steps) do
            for _, attempt in ipairs(record.attempts) do
                assert(attempt.build == arg[3] and not attempt.finishedBuild, "ending changed completed evidence")
            end
        end
        io.write((assert(app.Export(run.runId))), "\n")
    end
end

check(191, "pass", "pass", nil, not exportCase or exportCase == "pass")
check(192, "pass", "pass")
check(190, "pass", "fail", nil, exportCase == "offset")
if exportCase == "visual" then check(191, "fail", "fail", nil, true) end
check(193, "pass", "fail")
check(191, "pass", "fail", 11)
check(nil, "pass", "unverified")
check(192, "partial", "partial")
