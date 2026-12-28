-- Drive the actual compiled plan and LootCheck callbacks, without injected facts.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local loadAddon = loadfile
local file = assert(io.open("build/plans/lootcheck.ct", "rb"))
local plan = file:read("*a")
file:close()

local function loadClient(surface, db, saved)
    local ns = dofile("tests/harness.lua")()
    H.stubClient({ toc = surface.interface, client = surface, widgets = true, level8 = true, level9 = true })
    H.plain(ns)
    CheckThatDB = { global = db }
    CheckThat = ns.Facts.API()
    local env = ns.Adapter.Env()
    local version, build = surface.build:match("^(.+)%.(%d+)$")
    env.GetBuildInfo = function() return version, build, "", surface.interface end
    env.time = function() return 1700000000 end
    env.IsAddOnLoaded = function(name) return name == "LootCheck" end
    local loggedIn = false
    local unitName, fullName = env.UnitName, env.UnitFullName
    env.UnitName = function(...) if loggedIn then return unitName(...) end end
    env.UnitFullName = function(...) if loggedIn then return fullName(...) end end
    ns.App.Init(db, env)
    local loot = {}
    LootCheckDB = nil
    assert(loadAddon("examples/LootCheck/Core.lua"))("LootCheck", loot)
    LootCheckDB = saved
    local function fire(event, ...)
        if loot.panel:IsEventRegistered(event) then
            loot.panel:GetScript("OnEvent")(loot.panel, event, ...)
        end
    end
    fire("ADDON_LOADED", "LootCheck", false)
    loggedIn = true
    ns.App.MarkReloaded()
    fire("PLAYER_LOGIN")
    return ns.App, loot
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " LootCheck handoff through actual plan and callbacks", function()
        local restore = H.snapshot()
        T.finally(restore)
        local surface = assert(H.clientSurface(client))
        local db = {}
        local app, loot = loadClient(surface, db)
        T.ok(app.ImportPlan(plan))
        local run = assert(app.Start("LootCheck"))
        T.ok(app.Begin())
        T.ok(loot.panel:IsShown(), "run opened panel")
        loot.rows[12]:Click()
        T.eq(LootCheckDB.itemID, 8112)
        T.eq(app.AutoSettle().verdict, "pass", "tracked drop")
        T.ok(app.Begin())
        T.eq(app.AutoSettle(), nil, "reload must happen first")
        loot.rows[11]:Click()
        T.eq(LootCheckDB.itemID, 8112, "cannot change drop during reload card")
        T.eq(loot.last:IsShown(), false, "navigation held for reload")
        T.ok(app.Undo())
        T.ok(app.Begin())
        T.ok(loot.last:IsShown(), "Undo reopens the selection")
        loot.rows[12]:Click()
        T.eq(app.AutoSettle().verdict, "pass", "retake selection")
        T.ok(app.Begin())
        T.eq(loot.last:IsShown(), false, "retake holds the new selection")
        local saved = { itemID = LootCheckDB.itemID, heldRun = LootCheckDB.heldRun }
        restore()
        app, loot = loadClient(surface, db, saved)
        T.ok(loot.panel:IsShown(), "resumed run opened panel")
        T.eq(app.AutoSettle().verdict, "pass", "restored ID")
        T.ok(app.Begin())
        T.eq(loot.scroll:GetVerticalScroll(), 350, "restored offset")
        T.eq(loot.rows[12].title:GetText(), "Emberglass Blade")
        T.ok(loot.rows[12].marker:IsVisible())
        T.eq(app.AutoSettle(), nil, "visual verdict still requires player")
        restore()
        app, loot = loadClient(surface, db, saved)
        T.ok(app.Begin())
        loot.rows[11]:Click()
        T.eq(LootCheckDB.itemID, 8112, "selection still held on another reload")
        T.eq(loot.last:IsShown(), false)
        T.eq(loot.scroll:GetVerticalScroll(), 350)
        T.eq(app.AutoSettle(), nil, "pending visual card cannot pass on another reload")
        T.eq(app.Verdict("pass").verdict, "pass")
        T.eq(run.steps["loot.track"].verdict, "pass")
        T.eq(run.steps["loot.reload"].verdict, "pass")
        T.eq(run.steps["loot.visible"].verdict, "pass")
        T.ok(app.End(run.runId))
        T.eq(loot.panel:IsShown(), false)
    end)
end

finish()
