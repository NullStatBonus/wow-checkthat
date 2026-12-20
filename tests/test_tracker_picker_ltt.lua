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
        local original, view = lib.NewTracker
        local control, previous, nextPage = lib.NewControl
        local textAction, filter, menu = ns.TextAction, nil, nil
        H.stub(ns, "TextAction", function(parent, label, ...)
            local b = textAction(parent, label, ...)
            if label == "All checks" then filter = b end
            return b
        end)
        local newMenu = lib.NewActionMenu
        H.stub(lib, "NewActionMenu", function(parent)
            local popup = newMenu(parent)
            if parent:GetParent() == CheckThatCategories then menu = popup end
            return popup
        end)
        H.stub(lib, "NewControl", function(parent, options)
            local v = assert(control(parent, options))
            if options.title == "Previous" then previous = v end
            if options.title == "Next" then nextPage = v end
            return v
        end)
        H.stub(lib, "NewTracker", function(parent, options)
            view = assert(original(parent, options))
            view.frame:EnableKeyboard(true) -- an idle tracker must release any inherited keyboard capture
            return view
        end)
        local run = assert(ns.App.Start("KeepThat"))
        ns.Tracker.Show()
        T.ok(view and view.frame:IsVisible(), "shared tracker mounted")
        T.eq(#view.items, 14)
        T.eq(view.items[1].id, "category:c1")
        local firstStep = ns.Run.CurrentId(run)
        view.rows[1].secondary:Click()
        T.eq(view.items[2].id, "step:s1")
        T.eq(ns.Run.CurrentId(run), firstStep)
        T.eq(view.selected, nil, "secondary did not select")
        view.rows[2]:Click()
        T.eq(ns.Run.CurrentId(run), "s1")
        T.eq(view.selected, "step:s1")
        view.rows[1].secondary:Click()
        T.eq(view.items[2].id, "category:c2")
        local win = _G.CheckThatCategories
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
        T.ok(filter.arrow and filter:GetHighlightTexture())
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
        filter:Click()
        menu.buttons[3]:Click()
        T.eq(filter.label:GetText(), "Needs review")
        T.eq(#view.items, 0, "review filter excludes untouched checks")
        local _, ctx = ns.App.Current()
        ns.Run.Begin(run, ctx, "s1"); ns.Run.Verdict(run, ctx, "s1", "fail")
        ns.Tracker.Refresh()
        T.eq(view.items[1].id, "category:c1")
        T.eq(#view.items, 1)
        local provider = ns.LTTProvider
        ns.LTTProvider = function() return nil, "missing" end
        ns.Tracker.Refresh()
        T.eq(view.frame:IsVisible(), false, "missing provider selects only legacy renderer")
        T.ok(win.rows[1]:IsVisible())
        ns.LTTProvider = provider
        ns.Tracker.Refresh()
        T.eq(view.frame:IsVisible(), true, "restored provider remounts shared renderer")
        T.eq(win.rows[1]:IsVisible(), false)
        T.eq(#view.items, 1, "filter survives the return")
    end)

    test(client .. " tracker fits wrapped labels and scrolls only when screen space runs out", function()
        local ns, lib = setup(client)
        local create, view, rowHeight = lib.NewTracker, nil, 26
        H.stub(lib, "NewTracker", function(parent, options)
            view = assert(create(parent, options))
            if not view.scroll.ScrollBar then view.scroll.ScrollBar = CreateFrame("Slider", nil, view.scroll) end
            -- Simulate taller, wrapped rows at the native font size.
            local refresh = view.Refresh
            view.Refresh = function(w, h)
                refresh(w, h)
                view.scroll:GetScrollChild():SetHeight(#view.items * rowHeight)
            end
            return view
        end)
        assert(ns.App.Start("KeepThat"))
        H.stub(UIParent, "GetHeight", function() return 900 end)
        ns.Tracker.Show()
        T.eq(view.scroll:GetHeight(), 14 * 26)
        T.eq(view.scroll:GetVerticalScrollRange(), 0)
        local scroll = view.scroll
        rowHeight = 44
        view.rows[1].secondary:Click()
        T.eq(CheckThatCategories:GetHeight(), 500, "the entire tracker has a fixed upper limit")
        T.ok(scroll:GetVerticalScrollRange() > 0 and scroll.ScrollBar:IsShown())
        scroll:SetVerticalScroll(12)
        rowHeight = 26
        view.rows[1].secondary:Click()
        T.eq(scroll:GetVerticalScroll(), 0)
        T.ok(not scroll.ScrollBar:IsShown())
        view.rows[1].secondary:Click()
        -- A late template update must not re-show the bar when the measured list fits.
        scroll.ScrollBar:Show()
        local handler = scroll:GetScript("OnScrollRangeChanged")
        if handler then handler(scroll, 0, 2) end
        for _, hook in ipairs(scroll.hooks.OnScrollRangeChanged or {}) do hook(scroll, 0, 2) end
        T.ok(not scroll.ScrollBar:IsShown())
        UIParent.GetHeight = function() return 300 end
        ns.Tracker.Refresh()
        T.ok(view.scroll:GetVerticalScrollRange() > 0)
        UIParent.GetHeight = function() return 900 end
        ns.Tracker.Refresh()
        T.eq(view.scroll:GetVerticalScrollRange(), 0)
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
