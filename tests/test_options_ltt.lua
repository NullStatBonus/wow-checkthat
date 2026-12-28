local _, test, T, finish, H = dofile("tests/harness.lua")()

-- Drive LTT's real profile controls through CheckThat's settings window.
local function pick(control, name)
    control.buttons[1]:Click()
    for _, button in ipairs(control.menu.buttons) do
        if button:IsShown() and button.title:GetText():sub(5) == name then
            button:Click()
            return
        end
    end
    error("Missing profile choice " .. name)
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " shared Profiles confirms once and returns without changing run data", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local ns = {}
        local toc = client == "era" and "CheckThat_Vanilla.toc" or "CheckThat_Camelot.toc"
        H.loadToc(ns, "CheckThat/" .. toc)
        CheckThatDB = nil
        local lib = assert(LibStub("LibThatThat-1.0", true), "the pinned LTT must be packaged")
        local original, view, config = lib.NewSettingsWindow
        local createForm, appearance = lib.NewForm
        local createAbout, about = lib.NewAbout
        H.stub(lib, "NewSettingsWindow", function(host)
            config = host
            view = assert(original(host))
            return view
        end)
        H.stub(lib, "NewForm", function(parent, rows, ...)
            local form = assert(createForm(parent, rows, ...))
            for i, row in ipairs(rows) do if row.title == "Size" then appearance = form.rows[i] end end
            return form
        end)
        H.stub(lib, "NewFeaturePage", function() error("About descriptions must not navigate") end)
        H.stub(lib, "NewAbout", function(...)
            about = assert(createAbout(...))
            return about
        end)
        T.finally(function() if view then view.Close() end end)
        local launch, createLauncher = nil, lib.NewSettingsLauncher
        H.stub(lib, "NewSettingsLauncher", function(...)
            launch = assert(createLauncher(...))
            return launch
        end)
        local register, launcher = Settings.RegisterCanvasLayoutSubcategory
        H.stub(Settings, "RegisterCanvasLayoutSubcategory", function(parent, frame, name)
            if name == "Profiles" then launcher = frame end
            return register(parent, frame, name)
        end)
        local writes, rawCalls, attempts = {}, {}, 0
        local apply = assert(ns.Settings.ApplyProfile)
        H.stub(ns.Settings, "ApplyProfile", function(op, key, from)
            attempts = attempts + 1
            local ok, reason = apply(op, key, from)
            if ok then writes[#writes + 1] = { op, key, from } end
            return ok, reason
        end)
        ns.addon:OnInitialize()
        local function tick()
            local timers = st.timers
            st.timers = {}
            for _, callback in ipairs(timers) do callback() end
        end
        local db, app = ns.addon.db, ns.App.db
        local baseline = db:GetCurrentProfile()
        db.profile.card.scale = 135
        db.profile.debug = true
        local plan = assert(io.open("build/plans/dontdothat.ct"))
        local payload = plan:read("*a")
        plan:close()
        T.ok(ns.App.ImportPlan(payload))
        local run = assert(ns.App.Start("DontDoThat"))
        local plans, runs = app.plans, app.runs
        local runId = run.runId
        local savedRun = assert(ns.Codec.Decode(assert(ns.Codec.Encode(run))))
        local savedPlan = assert(ns.Codec.Decode(assert(ns.Codec.Encode(plans.DontDoThat))))
        db:SetProfile("Copy fixture")
        db.profile.card.scale = 120
        db:SetProfile(baseline)
        for _, method in ipairs({ "SetProfile", "CopyProfile", "ResetProfile", "DeleteProfile" }) do
            local originalMethod = db[method]
            H.stub(db, method, function(self, ...)
                rawCalls[#rawCalls + 1] = method
                return originalMethod(self, ...)
            end)
        end

        T.eq(LibStub("AceConfigDialog-3.0", true), nil)
        T.eq(LibStub("AceGUI-3.0", true), nil)
        assert(launcher, "Profiles has a Blizzard launcher"):Show()
        tick()
        T.ok(not ns.Options.IsOpen(), "showing the launcher never steals focus")
        assert(launch.Activate("profiles"))
        T.ok(view and view.frame:IsVisible(), "the actual LTT shell opens")
        T.eq(ns.Options.IsOpen(), true)
        local function header(expected)
            local count = 0
            for _, region in ipairs({ view.frame:GetRegions() }) do
                if region:GetObjectType() == "FontString" and region:IsVisible() and region:GetText() == expected then
                    count = count + 1
                end
            end
            T.eq(count, 1, "settings header " .. expected)
        end
        header("Profile: Default")
        T.eq(view.id, "profiles")
        T.eq(view.pane, nil, "Profiles uses the shared renderer")
        local profiles = assert(view.profiles)
        T.eq(#profiles.rows, 6)
        T.eq(#profiles.groups, 3)
        local question = profiles.question
        -- The target can become ineligible between opening a prompt and approving it.
        pick(profiles.delete, "Copy fixture")
        db.sv.profileKeys["Other - Realm"] = "Copy fixture"
        question.confirm:Click()
        T.eq(db.sv.profileKeys["Other - Realm"], "Copy fixture")
        T.ok(db.sv.profiles["Copy fixture"])
        question.cancel:Click()
        db.sv.profileKeys["Other - Realm"] = nil
        profiles.reset.buttons[1]:Click()
        local other = { keys = db.keys, sv = db.sv, GetCurrentProfile = db.GetCurrentProfile }
        ns.addon.db = other
        question.confirm:Click()
        ns.addon.db = db
        question.cancel:Click()
        profiles.switch.buttons[1]:Click()
        local keys = db.sv.profileKeys
        db.sv.profileKeys = false
        question.confirm:Click()
        db.sv.profileKeys = keys
        question.cancel:Click()
        profiles.reset.buttons[1]:Click()
        view.Close()
        question.confirm:Click()
        T.eq(attempts, 0, "changed assignment, owner, unavailable store and close block every write")
        T.eq(#rawCalls, 0)
        T.eq(#writes, 0)
        launcher:Hide()
        ns.Slash.Run("settings profiles", { open = ns.Options.Open })
        T.eq(view.profiles, profiles, "slash and the Blizzard launcher share the same controls")
        T.ok(view.frame:IsVisible())
        local prompts, openQuestion = 0, question.Open
        H.stub(question, "Open", function(...)
            prompts = prompts + 1
            return openQuestion(...)
        end)
        profiles.input:SetFocus()
        profiles.input:SetText("draft")
        view.Refresh()
        T.eq(profiles.input:GetText(), "draft")
        profiles.reset.buttons[1]:Click()
        T.ok(question.frame:IsShown(), "Reset requests one decision")
        T.ok(not profiles.input:HasFocus())
        T.eq(#writes, 0)
        question.cancel:Click()
        T.eq(db.profile.card.scale, 135)
        pick(profiles.delete, "Copy fixture")
        T.ok(question.frame:IsShown())
        question.frame:GetScript("OnKeyDown")(question.frame, "ESCAPE")
        T.eq(#writes, 0)
        T.ok(db.sv.profiles["Copy fixture"])
        T.eq(prompts, 2)
        profiles.input:SetText("LTT Fixture")
        profiles.input:GetScript("OnEnterPressed")(profiles.input)
        tick()
        T.eq(db:GetCurrentProfile(), "LTT Fixture")
        header("Profile: LTT Fixture")
        T.eq(db.profile.card.scale, 100)
        T.eq(db.profile.debug, true)
        T.eq(prompts, 2, "create needs no separate confirmation")
        T.eq(#writes, 1)
        T.eq(profiles.input:GetText(), "")
        pick(profiles.existing, baseline)
        T.eq(db:GetCurrentProfile(), "LTT Fixture")
        question.confirm:Click()
        question.confirm:Click()
        tick()
        T.eq(db:GetCurrentProfile(), baseline)
        T.eq(db.profile.card.scale, 135)
        T.eq(#writes, 2)
        profiles.switch.buttons[1]:Click()
        T.ok(question.frame:IsShown())
        question.confirm:Click()
        tick()
        T.eq(db:GetCurrentProfile(), db.keys.char)
        header("Profile: " .. db.keys.char)
        T.eq(#writes, 3)
        profiles.switch.buttons[1]:Click()
        question.confirm:Click()
        tick()
        T.eq(db:GetCurrentProfile(), baseline)
        T.eq(#writes, 4)
        pick(profiles.copy, "Copy fixture")
        T.eq(db.profile.card.scale, 135)
        question.confirm:Click()
        tick()
        T.eq(db.profile.card.scale, 120)
        T.eq(#writes, 5)
        profiles.reset.buttons[1]:Click()
        T.eq(db.profile.card.scale, 120)
        question.confirm:Click()
        tick()
        T.eq(db.profile.card.scale, 100)
        T.eq(#writes, 6)
        T.eq(db.profile.debug, true)
        pick(profiles.delete, "Copy fixture")
        T.ok(db.sv.profiles["Copy fixture"])
        question.confirm:Click()
        tick()
        T.eq(db.sv.profiles["Copy fixture"], nil)
        T.same(writes, {
            { "create", "LTT Fixture", baseline },
            { "switch", baseline, "LTT Fixture" },
            { "switch", db.keys.char, baseline },
            { "switch", baseline, db.keys.char },
            { "copy", "Copy fixture", baseline },
            { "reset", baseline, baseline },
            { "delete", "Copy fixture", baseline },
        })
        T.same(rawCalls, { "SetProfile", "SetProfile", "SetProfile", "SetProfile",
            "CopyProfile", "ResetProfile", "DeleteProfile" })
        T.eq(prompts, 8)
        T.eq(attempts, 7, "each accepted action reaches the store once")
        db.profile.card.scale = 135
        T.eq(app.plans, plans)
        T.eq(app.runs, runs)
        T.eq(app.runs[runId], run)
        T.eq(ns.App.OpenRecord(), run)
        T.same(run, savedRun, "saved run content")
        T.same(plans.DontDoThat, savedPlan, "imported plan content")
        view.frame:SetSize(440, 310)
        T.eq(view.id, "profiles", "compact navigation keeps the active page")
        for _, row in ipairs(profiles.rows) do
            T.ok(row.control.frame:GetWidth() > 0)
            T.ok(row.control.frame:GetWidth() <= view.frame:GetWidth())
        end
        profiles.input:SetText("Discard on navigation")
        profiles.reset.buttons[1]:Click()
        T.ok(question.frame:IsShown())
        ns.Options.Open("appearance")
        T.eq(view.id, "appearance")
        T.ok(not question.frame:IsShown())
        question.confirm:Click()
        T.eq(#writes, 7)
        T.eq(#rawCalls, 7)
        T.eq(profiles.input:GetText(), "")
        T.eq(view.status, nil, "the shared appearance renderer must load")
        T.eq(view.pane, nil, "custom appearance releases the Ace pane")
        T.eq(#view.tabs.buttons, 3, "Theme, Card and Sound; CheckThat shows no notices")
        for i, name in ipairs({ "Theme", "Card", "Sound", "Card" }) do
            local tab = view.tabs.buttons[i > 3 and 2 or i]
            T.eq(tab.title:GetText(), name)
            tab:Click()
            T.eq(view.status, nil, name)
        end
        local scale = assert(appearance, "the Card tab has a size")
        local input = scale.inputs.value
        input:SetText("160")
        input:GetScript("OnTextChanged")(input, true)
        view.Refresh()
        T.eq(input:GetText(), "160", "a same-page refresh keeps the typed draft")
        T.eq(db.profile.card.scale, 135, "a draft has no saved effect")
        T.ok(scale.Commit())
        T.eq(db.profile.card.scale, 160)
        input:SetText("999")
        input:GetScript("OnTextChanged")(input, true)
        T.ok(not scale.Commit())
        T.eq(db.profile.card.scale, 160, "invalid scale is rejected")
        ns.Options.Open("about")
        T.eq(view.id, "about")
        T.eq(view.status, nil, "the shared About diagnostics renderer must load")
        T.ok(about and not about.copyControl and about.form.frame:IsVisible())
        T.ok(about.cells[1][1]:IsVisible(), "library versions are shown immediately")
        T.ok(about.cells[1][4]:GetText():find("Matching",1,true))
        T.eq(view.status, nil)
        T.eq(view.tabs.buttons[2].title:GetText(), "CLI")
        view.tabs.buttons[2]:Click()
        T.ok(not about.form.frame:IsVisible())
        T.eq(view.status, nil, "CLI renders")
        local appearancePage
        for _, page in ipairs(config.pages) do
            if page.id == "appearance" then appearancePage = page; break end
        end
        local render, attempts = appearancePage.render, 0
        appearancePage.render = function(...)
            attempts = attempts + 1
            error("injected renderer failure")
        end
        ns.Options.Open("appearance")
        T.ok(view.status and view.frame:IsVisible(), "failure stays in the shared shell")
        view.Refresh()
        T.eq(attempts, 1, "refresh does not retry a failed renderer")
        appearancePage.render = render
        view.Retry()
        T.eq(view.status, nil, "explicit retry recovers the same page")
        view.Close()
        T.eq(view.pane, nil, "no Ace pane mounted")
        T.eq(ns.Options.IsOpen(), false)
        local first = view
        ns.Options.Open("profiles")
        T.eq(view, first, "reopen reuses the controller")
        T.eq(db:GetCurrentProfile(), baseline)
        view.Close()
        T.eq(view.pane, nil)
        local ids = {}
        T.ok(config.native and not config.fallback)
        T.same(config.formLayout, { headings = "rule", actions = "flow", maxWidth = 600 })
        T.eq(config.personalProfiles, true)
        for _, page in ipairs(config.pages) do
            ids[#ids+1] = page.id
            T.ok(page.render and not page.path, page.id)
            T.ok(ns.Options.Open(page.id))
            T.eq(view.status, nil, page.id .. " renders without recovery")
            if page.id == "home" or page.id == "plans" then
                local pick
                for _,row in ipairs(view.form.rows) do
                    if row.info and row.menu then pick = row end
                end
                T.ok(pick and pick.frame:IsVisible(), "stacked selector")
                T.ok(pick.info:GetText():find(page.id == "home" and "passed" or "ID", 1, true))
                pick.button.buttons[1]:Click()
                T.ok(pick.menu.buttons[1]:IsVisible())
                pick.button.buttons[1]:Click()
                T.ok(not pick.menu.frame:IsShown(), page.id .. " second click closes the selector")
                pick.button.buttons[1]:Click()
                T.ok(pick.menu.buttons[1]:IsVisible())
                pick.menu.Close()
            elseif page.id == "advanced" then
                local tabs = assert(view.tabs)
                T.eq(#tabs.buttons, 3)
                local runs = view.form
                T.ok(runs and runs.frame:IsVisible())
                for i, name in ipairs({"Runs & macro", "Self-check", "Debug"}) do
                    T.eq(tabs.buttons[i].title:GetText(), name)
                    tabs.buttons[i]:Click()
                    T.eq(view.id, "advanced")
                    T.eq(view.status, nil, name)
                    T.ok(view.form.frame:IsVisible())
                    T.eq(runs.frame:IsVisible(), i == 1)
                end
                local debugForm, reports = view.form, 0
                local report = debugForm.rows[6].buttons[1]
                local output = ns.Export.Show
                H.stub(ns.Export, "Show", function() reports = reports + 1 end)
                report:Click()
                T.eq(reports, 1)
                tabs.buttons[1]:Click()
                T.eq(view.form, runs)
                report:Click()
                T.eq(reports, 1, "hidden report action is inactive")
                tabs.buttons[3]:Click()
                T.eq(view.form, debugForm)
                report:Click()
                T.eq(reports, 2, "returning to Debug fires the action once")
                ns.Export.Show = output
            end
            header("Profile: Default")
        end
        T.same(ids, {"home", "plans", "appearance", "advanced", "profiles", "about"})
        local factory = lib.NewProfilesPage
        local originalLauncher = launch
        H.stub(lib, "NewProfilesPage", nil)
        ns.Options.Open("profiles")
        T.ok(launch ~= originalLauncher, "the old settings launcher is released on a provider change")
        T.ok(not view.profiles, "no substitute profile form")
        T.ok(ns.Options.Open("home"))
        lib.NewProfilesPage = factory
        T.ok(ns.Options.Open("profiles"))
        T.ok(view.profiles, "same provider regains Profiles")
        db:SetProfile("a|cffff0000b")
        tick()
        header("Profile: a||cffff0000b")
        local owner = ns.addon.db
        ns.addon.db = nil
        T.eq(config.scope(), "Profile: Unavailable")
        ns.addon.db = owner
        local provider = ns.LTTProvider
        local unavailable = {}
        H.stub(ns.Slash, "Print", function(message) unavailable[#unavailable + 1] = message end)
        H.stub(ns, "LTTProvider", function() return nil end)
        ns.Options.Open("profiles")
        T.ok(not first.frame:IsVisible(), "missing provider closes the shared shell")
        T.ok(#unavailable > 0)
        ns.Options.Open("appearance")
        T.eq(ns.Options.IsOpen(), false, "older-only providers have no second renderer")
        T.eq(#unavailable, 2)
        ns.LTTProvider = provider
        ns.Options.Open("profiles")
        T.ok(view.frame:IsVisible(), "restored provider reopens the shared shell")
        T.eq(view.pane, nil)
    end)
end

finish()
