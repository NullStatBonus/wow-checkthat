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
        H.stub(lib, "NewForm", function(parent, rows, changed)
            local form = assert(createForm(parent, rows, changed))
            if rows[2] and rows[2].heading == "Size and opacity" then appearance = form end
            return form
        end)
        H.stub(lib, "NewAbout", function(...)
            about = assert(createAbout(...))
            return about
        end)
        T.finally(function() if view then view.Close() end end)
        local register, launcher = Settings.RegisterCanvasLayoutSubcategory
        H.stub(Settings, "RegisterCanvasLayoutSubcategory", function(parent, frame, name)
            if name == "Profiles" then launcher = frame end
            return register(parent, frame, name)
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
        local plan = assert(io.open("build/dontdothat.ct"))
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
        local writes, rawCalls, attempts = {}, {}, 0
        for _, method in ipairs({ "SetProfile", "CopyProfile", "ResetProfile", "DeleteProfile" }) do
            local originalMethod = db[method]
            H.stub(db, method, function(self, ...)
                rawCalls[#rawCalls + 1] = method
                return originalMethod(self, ...)
            end)
        end
        local apply = assert(ns.Settings.ApplyProfile)
        H.stub(ns.Settings, "ApplyProfile", function(op, key, from)
            attempts = attempts + 1
            local ok, reason = apply(op, key, from)
            if ok then writes[#writes + 1] = { op, key, from } end
            return ok, reason
        end)
        local dialog = LibStub("AceConfigDialog-3.0")
        local opens, originalOpen = 0, dialog.Open
        H.stub(dialog, "Open", function(...)
            opens = opens + 1
            return originalOpen(...)
        end)
        assert(launcher, "Profiles has a Blizzard launcher"):Show()
        tick()
        T.ok(view and view.frame:IsVisible(), "the actual LTT shell opens")
        T.eq(ns.Options.IsOpen(), true)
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
        T.eq(opens, 0)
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
        T.eq(opens, 0)
        T.ok(not dialog.popup or not dialog.popup:IsShown())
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
        T.eq(opens, 0)
        T.eq(view.status, nil, "the shared appearance renderer must load")
        T.eq(view.pane, nil, "custom appearance releases the Ace pane")
        local scale = assert(appearance.rows[3])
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
        T.ok(about and not about.detail:IsShown())
        about.toggle:Click()
        T.ok(about.detail:IsShown(), "the diagnostics list expands")
        T.eq(view.status, nil)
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
        T.eq(view.pane, nil, "the pooled Ace widgets are released")
        T.eq(ns.Options.IsOpen(), false)
        local first = view
        ns.Options.Open("profiles")
        T.eq(view, first, "reopen reuses the controller")
        T.eq(db:GetCurrentProfile(), baseline)
        view.Close()
        T.eq(view.pane, nil)
        T.eq(opens, 0)
        local provider = ns.LTTProvider
        local unavailable = {}
        H.stub(ns.Slash, "Print", function(message) unavailable[#unavailable + 1] = message end)
        H.stub(ns, "LTTProvider", function() return nil end)
        ns.Options.Open("profiles")
        T.ok(not first.frame:IsVisible(), "missing provider closes the shared shell")
        T.eq(dialog.OpenFrames.CheckThat, nil, "no legacy Profiles window")
        T.eq(opens, 0)
        T.ok(#unavailable > 0)
        ns.Options.Open("appearance")
        local originalDialog = assert(dialog.OpenFrames.CheckThat)
        T.ok(originalDialog.frame:IsVisible() and ns.Options.IsOpen(), "ordinary Ace fallback remains usable")
        originalDialog:Hide()
        opens = 0
        ns.LTTProvider = provider
        ns.Options.Open("profiles")
        T.ok(view.frame:IsVisible(), "restored provider reopens the shared shell")
        T.eq(view.pane, nil)
        T.eq(dialog.OpenFrames.CheckThat, nil)
        T.eq(opens, 0)
    end)
end

finish()
