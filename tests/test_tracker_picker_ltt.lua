local _, test, T, finish, H = dofile("tests/harness.lua")()

local function plan(n)
    local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "Many", sections = {} }
    for i = 1, n do
        local id = "s" .. i
        p.sections[i] = { id = "c" .. i, title = "Category " .. i, steps = {
            { id = id, title = "Check " .. i, action = { kind = "manual", text = "Do it" }, expect = "Done", verify = { "player" } },
        } }
    end
    return p
end

local function setup(client)
    T.finally(H.snapshot())
    local surface = assert(H.clientSurface(client, "."))
    local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true,
        uiSource = H.uiSourceDir(client) })
    local ns = {}
    H.loadToc(ns, "CheckThat/CheckThat_" .. (client == "era" and "Vanilla" or "Camelot") .. ".toc")
    CheckThatDB = nil
    ns.addon:OnInitialize(); ns.addon:OnEnable()
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(plan(40)))))
    return ns, assert(ns.LTTProvider(14, "NewControl", "NewTracker")), st
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " shared tracker pages, expands independently, shows and hides without changing run", function()
        local ns, lib, st = setup(client)
        local original, view, options = lib.NewTracker
        local control, previous, nextPage, filter = lib.NewControl
        H.stub(lib, "NewControl", function(parent, o)
            local v = assert(control(parent, o))
            if o.title == "Previous" then previous = v end
            if o.title == "Next" then nextPage = v end
            if o.kind == "dropdown" then filter = v end
            return v
        end)
        H.stub(lib, "NewTracker", function(parent, o)
            options, view = o, assert(original(parent, o))
            return view
        end)
        local run = assert(ns.App.Start("KeepThat"))
        ns.Tracker.Show()
        T.ok(view and view.frame:IsVisible(), "shared tracker mounted")
        T.eq(options.expandIcon, "plain")
        T.eq(options.outline, false)
        T.eq(options.fit, true)
        T.eq(options.rowHeight, 20)
        T.eq(#view.items, 14)
        T.eq(view.items[1].id, "category:c1")
        local firstStep, before = ns.Run.CurrentId(run), view.selected
        view.rows[2].secondary:Click()
        T.ok(ns.Tracker.MenuOpen())
        T.eq(view.selected, before, "More leaves selection alone")
        view.rows[1].expand:Click()
        T.eq(view.items[2].id, "step:s1")
        T.eq(view.items[2].indent, 47)
        T.eq(view.items[2].separator, true)
        T.ok(view.items[2].title:find("^Check 1"))
        local function left(row) return select(4, row:GetPoint()) end
        T.eq(left(view.rows[2]) - left(view.rows[1]), 20)
        T.eq(ns.Run.CurrentId(run), firstStep)
        T.eq(view.selected, before, "expansion did not select"); T.ok(not ns.Tracker.MenuOpen())
        view.rows[2]:Click()
        T.eq(ns.Run.CurrentId(run), "s1")
        T.eq(view.selected, "step:s1")
        view.rows[1].expand:Click()
        T.eq(view.items[2].id, "category:c2")
        T.eq(view.items[2].separator, nil)
        T.eq(left(view.rows[2]), left(view.rows[1]))
        local win = _G.CheckThatCategories
        ns.Card.Show()
        win:GetScript("OnDragStart")(win)
        T.ok(win:IsKeyboardEnabled())
        CheckThatCard:GetScript("OnDragStart")(CheckThatCard)
        T.ok(not CheckThatCard:IsKeyboardEnabled(), "a second drag cannot take Escape from the tracker")
        win:GetScript("OnDragStop")(win)
        T.ok(not win:IsKeyboardEnabled())
        win:GetScript("OnMouseWheel")(win, -1)
        T.eq(view.items[1].id, "category:c2")
        ns.Tracker.Hide(); T.eq(win:IsShown(), false)
        ns.Tracker.Show(); T.eq(view.items[1].id, "category:c2")
        T.eq(ns.Run.CurrentId(run), "s1")
        nextPage.buttons[1]:Click()
        T.eq(view.items[1].id, "category:c16")
        previous.buttons[1]:Click()
        T.eq(view.items[1].id, "category:c2")
        T.eq(view.frame:IsKeyboardEnabled(), false)
        T.eq(filter.frame:GetWidth(),120)
        T.ok(filter.frame:GetTop() < ns.Tracker.window.close:GetBottom())
        T.ok(ns.Tracker.window.more:GetTop() < view.frame:GetBottom() - 10)
        local menu = filter.menu
        filter = filter.buttons[1]
        filter:Click()
        T.ok(ns.Tracker.MenuOpen())
        filter:Click()
        T.ok(not ns.Tracker.MenuOpen())
        filter:Click()
        menu.frame:GetScript("OnKeyDown")(menu.frame, "ESCAPE")
        T.ok(not ns.Tracker.MenuOpen())
        filter:Click()
        st.setCombat(true)
        menu.frame:GetScript("OnEvent")(menu.frame, "PLAYER_REGEN_DISABLED")
        T.ok(not ns.Tracker.MenuOpen(), "combat releases an open menu")
        filter:Click()
        view.rows[1]:Click()
        T.ok(not ns.Tracker.MenuOpen(), "no keyboard menu can reopen in combat")
        st.setCombat(false)
        win:GetScript("OnEvent")(win, "PLAYER_REGEN_ENABLED")
        filter:Click()
        menu.buttons[3]:Click()
        T.eq(filter.title:GetText(), "Needs review")
        T.eq(#view.items, 0, "review filter excludes untouched checks")
        local _, ctx = ns.App.Current()
        ns.Run.Begin(run, ctx, "s1"); ns.Run.Verdict(run, ctx, "s1", "fail")
        ns.Tracker.Refresh()
        T.eq(view.items[1].id, "category:c1")
        T.eq(#view.items, 1)
        local provider = ns.LTTProvider
        ns.LTTProvider = function() return nil, "missing" end
        ns.Tracker.Refresh()
        T.eq(view.frame:IsVisible(), false)
        T.ok(ns.Tracker.window.status.frame:IsVisible() and ns.Tracker.window.status.button:IsVisible())
        T.eq(run.steps.s1.verdict, "fail")
        ns.LTTProvider = provider
        ns.Tracker.window.status.button:Click()
        T.eq(view.frame:IsVisible(), true, "Retry restores the shared renderer")
        T.eq(ns.Tracker.window.status.frame:IsVisible(), false)
        T.eq(#view.items, 1, "filter survives the return")
    end)

    test(client .. " tracker fits wrapped labels and scrolls only when screen space runs out", function()
        local ns, lib = setup(client)
        local run = assert(ns.App.Start("KeepThat"))
        H.stub(UIParent, "GetHeight", function() return 900 end)
        ns.Tracker.Show()
        local view = ns.Tracker.window.rows
        local scroll = view.scroll
        local short = scroll:GetHeight()
        T.ok(short >= 14 * 20)
        T.eq(scroll:GetVerticalScrollRange(), 0)
        local first = run.categories[1].title
        run.categories[1].title = string.rep("A long category title ", 5)
        ns.Tracker.Refresh()
        T.ok(scroll:GetHeight() > short, "a wrapped title grows before scrolling")
        for _, c in ipairs(run.categories) do c.title = string.rep("Long category title ", 6) end
        ns.Tracker.Refresh()
        T.eq(CheckThatCategories:GetHeight(), 500, "the entire tracker has a fixed upper limit")
        scroll:UpdateScrollChildRect() -- as the next frame does
        T.ok(scroll:GetVerticalScrollRange() > 0)
        scroll:GetScript("OnMouseWheel")(scroll, -1)
        T.ok(scroll:GetVerticalScroll() > 0)
        T.eq(view.items[1].id, "category:c1", "scroll the current page first")
        scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
        scroll:GetScript("OnMouseWheel")(scroll, -1)
        T.eq(view.items[1].id, "category:c2", "move to the next row on reaching the boundary")
        T.eq(scroll:GetVerticalScroll(), 0)
        for _, c in ipairs(run.categories) do c.title = first end
        ns.Tracker.Refresh()
        T.eq(scroll:GetVerticalScrollRange(), 0)
        UIParent.GetHeight = function() return 300 end
        ns.Tracker.Refresh()
        T.ok(scroll:GetVerticalScrollRange() > 0)
        UIParent.GetHeight = function() return 900 end
        ns.Tracker.Refresh()
        T.eq(scroll:GetVerticalScrollRange(), 0)
    end)

    test(client .. " list construction failure offers one retry and never replays a host action", function()
        local ns, lib = setup(client)
        local create, scroll = lib.NewTracker, lib.NewScrollArea
        ns.Card.Show()
        H.stub(lib, "NewScrollArea", function() error("missing scroll area") end)
        ns.Picker.Show("KeepThat")
        local picker = ns.Picker.window
        T.ok(picker.status.button:IsVisible())
        T.ok(not picker.body:IsVisible())
        lib.NewScrollArea = scroll
        picker.status.button:Click()
        T.ok(picker.body:IsVisible())
        T.eq(ns.App.Current(), nil)
        ns.Picker.Hide()
        local run = assert(ns.App.Start("KeepThat"))
        local revision = run.revision
        H.stub(lib, "NewTracker", function() return nil, "tracker" end)
        ns.Tracker.Show()
        local tracker = ns.Tracker.window
        T.ok(tracker.status.button:IsVisible())
        lib.NewTracker = create
        tracker.status.button:Click()
        T.ok(tracker.body:IsVisible())
        T.eq(run.revision, revision)
    end)

    test(client .. " picker keeps IDs during reorder, resize, combat and a stale mouse release", function()
        local ns, _, st = setup(client)
        ns.Card.Show()
        ns.Picker.Show("KeepThat")
        local picker = ns.Picker.window
        local check = picker.rows[1].check.control
        check:GetScript("OnMouseDown")(check, "LeftButton")
        ns.Picker.Refresh()
        check:SetChecked(false)
        check:GetScript("OnClick")(check, "LeftButton")
        T.eq(ns.App.Picks("KeepThat")[1].picked, false, "refresh preserves a click on the same category")
        T.eq(ns.App.db.ui.cleared.KeepThat.c1, true)
        check:GetScript("OnMouseDown")(check, "LeftButton")
        local sections = ns.App.db.plans.KeepThat.plan.sections
        sections[1], sections[2] = sections[2], sections[1]
        ns.Picker.Refresh()
        T.eq(picker.rows[1].cat, "c2")
        check:GetScript("OnClick")(check, "LeftButton")
        T.eq(ns.App.db.ui.cleared.KeepThat.c2, nil)
        T.eq(ns.App.db.ui.cleared.KeepThat.c1, true)
        H.stub(UIParent, "GetHeight", function() return 300 end)
        ns.Picker.Refresh()
        picker.scroll.frame:UpdateScrollChildRect() -- as the next frame does
        T.ok(picker.scroll.frame:GetVerticalScrollRange() > 0)
        T.ok(not picker.rows[2].check.control:GetChecked())
        st.setCombat(true)
        picker.frame:GetScript("OnEvent")(picker.frame, "PLAYER_REGEN_DISABLED")
        T.ok(not H.command(picker.start):IsEnabled())
        H.command(picker.start):Click()
        T.eq(ns.App.Current(), nil)
        st.setCombat(false)
        picker.frame:GetScript("OnEvent")(picker.frame, "PLAYER_REGEN_ENABLED")
        T.ok(H.command(picker.start):IsEnabled())
        picker.close:Click()
        T.ok(not picker.frame:IsShown() and CheckThatCard:IsShown())
    end)

    test(client .. " Plans, checklist and category picker ask before replacing an active run", function()
        local ns = setup(client)
        local g = ns.Options.Plans(2).args
        local run = assert(ns.App.Start("KeepThat"))
        ns.Card.Show()
        g.pick.set(nil, "KeepThat")
        g.start.func()
        local dialog = assert(ns.Review.confirm)
        T.ok(dialog.frame:IsVisible())
        dialog.cancel:Click()
        T.eq(ns.App.Current(), run)
        H.command(CheckThatCard.start):Click()
        T.ok(dialog.frame:IsVisible())
        dialog.cancel:Click()
        T.eq(ns.App.Current(), run)
        ns.Picker.Show("KeepThat")
        H.command(ns.Picker.window.start):Click()
        T.ok(dialog.frame:IsVisible())
        T.eq(ns.App.Current(), run)
        dialog.confirm:Click()
        T.ok(ns.App.Current() ~= run)
    end)

    test(client .. " shared picker checks only change the selected plan and retain paging", function()
        local ns, lib = setup(client)
        local original, checks, commands = lib.NewControl, {}, {}
        H.stub(lib, "NewControl", function(parent, options)
            local v = assert(original(parent, options))
            if options.kind == "check" then checks[#checks + 1] = v end
            if options.kind == "button" then commands[options.title] = v end
            return v
        end)
        ns.Card.Show()
        H.command(_G.CheckThatCard.chooseBtn):Click()
        local win = _G.CheckThatPicker
        T.ok(win:IsShown())
        T.eq(#checks, 14)
        T.eq(ns.App.Picks("KeepThat")[1].picked, true)
        checks[1].control:Click()
        T.eq(ns.App.Picks("KeepThat")[1].picked, false)
        T.eq(ns.App.Current(), nil, "picking cannot start a run")
        win:GetScript("OnMouseWheel")(win, -1)
        checks[1].control:Click()
        T.eq(ns.App.Picks("KeepThat")[2].picked, false)
        T.eq(ns.App.Picks("KeepThat")[3].picked, true)
        T.eq(#checks, 14, "shared check controls are reused")
        commands["None"].buttons[1]:Click()
        for _, c in ipairs(ns.App.Picks("KeepThat")) do T.eq(c.picked, false) end
        T.eq(commands["Start run"].buttons[1]:IsEnabled(), false)
        commands["Start run"].buttons[1]:Click()
        T.eq(ns.App.Current(), nil, "disabled command does not start")
        local message
        H.stub(ns.Slash, "Print", function(text) message = text end)
        ns.Card.StartPicked()
        T.eq(message, "Pick at least one category that has steps for this client.")
        T.ok(win:IsVisible(), "a failed start leaves the picker open for correction")
        commands["All"].buttons[1]:Click()
        for _, c in ipairs(ns.App.Picks("KeepThat")) do T.eq(c.picked, true) end
        T.eq(commands["Start run"].buttons[1]:IsEnabled(), true)
        commands["Start run"].buttons[1]:Click()
        T.ok(ns.App.Current(), "one explicit Start command begins the chosen plan")
        ns.Picker.Hide()
        T.eq(win:IsShown(), false)
    end)
end

finish()
