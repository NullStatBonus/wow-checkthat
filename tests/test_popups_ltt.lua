local _, test, T, finish, H = dofile("tests/harness.lua")()

-- Popups share the theme of the card and tracker: black for a player from before the themes. Drive LTT's real controls
-- through each entry point.
local BLACK = { 0, 0, 0 }

local function load(client)
    T.finally(H.snapshot())
    local st = H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
    local ns = {}
    H.loadToc(ns, "CheckThat/" .. (client == "era" and "CheckThat_Vanilla.toc" or "CheckThat_Camelot.toc"))
    CheckThatDB = { profileKeys = { ["Someone - Realm"] = "Default" } } -- what 1.8.1 saved for a player who changed nothing
    local lib = assert(LibStub("LibThatThat-1.0", true))
    local fills, view = {}, nil
    local panel, settings = lib.NewPanel, lib.NewSettingsWindow
    local painted, owner = {}, {} -- the last color of each flat texture, and the panel that it fills
    local methods = getmetatable(UIParent:CreateTexture()).__index
    local paintFlat = methods.SetColorTexture
    H.stub(methods, "SetColorTexture", function(texture, r, g, b, a)
        painted[texture] = { r, g, b }
        if owner[texture] then fills[owner[texture]] = painted[texture] end
        return paintFlat(texture, r, g, b, a)
    end)
    H.stub(lib, "NewPanel", function(parent, rgb, ...)
        local frame, paint = panel(parent, rgb, ...)
        if frame then owner[paint.fill] = frame; fills[frame] = painted[paint.fill] end
        return frame, paint
    end)
    H.stub(lib, "NewSettingsWindow", function(host)
        view = assert(settings(host))
        return view
    end)
    T.finally(function() if view then view.Close() end end)
    ns.addon:OnInitialize()
    local file = assert(io.open("build/plans/dontdothat.ct"))
    local payload = file:read("*a")
    file:close()
    T.ok(ns.App.ImportPlan(payload))
    return ns, fills, function() return view end, st, payload
end

local function button(view, title)
    for _, row in ipairs(view.form.rows) do
        for _, b in ipairs(row.buttons or {}) do
            if b:IsVisible() and b.title:GetText() == title then return b end
        end
    end
    error("Missing settings button " .. title)
end

local function texts(frame, out)
    out = out or {}
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsVisible() then out[#out + 1] = region:GetText() end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsVisible() then texts(child, out) end
    end
    return out
end
local function says(frame, text) return table.concat(texts(frame), "\n"):find(text, 1, true) ~= nil end

for _, client in ipairs({ "era", "forever" }) do
    for _, case in ipairs({
        { page = "plans", title = "Unload plan", store = "plans" },
        { page = "home", title = "Delete run", store = "runs" },
    }) do
        test(client .. " " .. case.title .. " warns only when the selection changes and writes once", function()
            local ns, fills, window = load(client)
            local App, id = ns.App, nil
            if case.store == "runs" then id = assert(App.Start("DontDoThat")).runId; ns.Options.state.run = id
            else id = "DontDoThat"; App.db.ui.pendingStart = id end
            local item = assert(App.db[case.store][id])
            T.ok(ns.Options.Open(case.page))
            local view = window()
            button(view, case.title):Click()
            local prompt = assert(view.form.prompt)
            T.ok(prompt.frame:IsVisible())
            T.same(fills[prompt.frame], BLACK, "the question is black")
            for _, text in ipairs({ "Unavailable", "Selection changed", "Review this change" }) do
                T.ok(not says(prompt.frame, text), "no warning while valid: " .. text)
            end
            -- Another record takes the same ID while the question is open.
            local copy = assert(ns.Codec.Decode(assert(ns.Codec.Encode(item))))
            App.db[case.store][id] = copy
            prompt.confirm:Click()
            T.eq(App.db[case.store][id], copy, "a changed selection blocks the write")
            T.ok(says(prompt.frame, "Unavailable") and says(prompt.frame, "Selection changed. Try again."), "it says why")
            prompt.cancel:Click()
            view.Refresh()
            button(view, case.title):Click()
            prompt.confirm:Click()
            T.eq(App.db[case.store][id], nil, "one confirm removes it")
            T.ok(not prompt.frame:IsVisible())
        end)
    end

    test(client .. " menus, questions and the import box are black", function()
        local ns, fills, window, _, payload = load(client)
        local App = ns.App
        assert(App.Start("DontDoThat"))
        ns.Card.Show()
        ns.Card.ConfirmEnd()
        T.same(fills[ns.Review.confirm.frame], BLACK, "card question")
        ns.Review.confirm.cancel:Click()
        T.ok(ns.Review.Menu(_G.CheckThatCard, { { "One", function() end } }))
        T.same(fills[ns.Review.menu.frame], BLACK, "card menu")
        ns.Review.Cancel()
        ns.Tracker.Show()
        T.same(fills[ns.Tracker.window.menu.frame], BLACK, "tracker menu")
        T.same(fills[ns.Tracker.window.filter.menu.frame], BLACK, "tracker filter")
        ns.Options.Open("plans")
        local selector
        for _, row in ipairs(window().form.rows) do if row.info and row.menu then selector = row end end
        T.same(fills[assert(selector).menu.frame], BLACK, "Settings selector")
        window().Close()

        local lib = LibStub("LibThatThat-1.0")
        local results, controls, boxes = nil, {}, {}
        local newWindow, newControl, newMultiline = lib.NewWindow, lib.NewControl, lib.NewMultiline
        H.stub(lib, "NewWindow", function(host) results = assert(newWindow(host)); return results end)
        H.stub(lib, "NewControl", function(parent, o)
            local control = assert(newControl(parent, o))
            if o.kind == "dropdown" then controls[#controls + 1] = control end
            return control
        end)
        H.stub(lib, "NewMultiline", function(parent, o)
            local box = assert(newMultiline(parent, o))
            boxes[#boxes + 1] = box
            return box
        end)
        T.ok(ns.Review.Show())
        T.same(fills[assert(controls[1]).menu.frame], BLACK, "Results filter")
        results.Close()
        T.ok(ns.Export.Prompt("Import a plan", payload, function() return false end, "Import", nil, nil, {}))
        T.same(fills[assert(controls[2]).menu.frame], BLACK, "recent plans")
        T.same(fills[assert(boxes[1]).scroll:GetParent()], BLACK, "import box")
        results.Close()
    end)

    test(client .. " Settings reopen after another addon loads a newer library", function()
        local ns, fills, window = load(client)
        T.ok(ns.Options.Open("plans"))
        local first = window()
        first.Close()
        local file = assert(io.open("CheckThat/Libs/LibThatThat-1.0/LibThatThat-1.0.lua"))
        local source = file:read("*a")
        file:close()
        local newer, n = source:gsub('NewLibrary%("LibThatThat%-1%.0", (%d+)%)', function(minor)
            return ('NewLibrary("LibThatThat-1.0", %d)'):format(minor + 1)
        end)
        T.eq(n, 1)
        assert(ns.App.Start("DontDoThat"))
        ns.Card.Show()
        local card = _G.CheckThatCard
        T.same(fills[card], BLACK, "the open card before the newer library")
        assert(loadstring(newer, "@newer LibThatThat"))("Peer", {})
        H.stub(C_Timer, "After", function(_, run) run() end)
        T.ok(ns.Settings.Themes().Select("frostguard"))
        T.ok(fills[card] and fills[card][1] > .1, "a card from the older library follows a theme picked in the newer one")
        local lib = LibStub("LibThatThat-1.0")
        local create, second = lib.NewSettingsWindow, nil
        H.stub(lib, "NewSettingsWindow", function(host) second = assert(create(host)); return second end)
        for _, page in ipairs({ "plans", "home", "profiles" }) do
            T.ok(ns.Options.Open(page), page)
            T.ok(second and second ~= first and second.frame:IsVisible(), "a fresh window")
            T.eq(second.status, nil, page .. " renders without recovery")
        end
        second.Close()
    end)
end

finish()
