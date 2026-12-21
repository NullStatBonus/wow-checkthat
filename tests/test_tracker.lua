local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- The Categories window, driven through the real addon against the stub client.
local st = H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true })
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
CheckThatDB = nil
ns.addon:OnInitialize(); ns.addon:OnEnable()
local function stp(id) return { id = id, title = id, action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } } end
local function plan(n)
    local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "Many", sections = {} }
    for i = 1, n do p.sections[i] = { id = "c" .. i, title = "Cat " .. i, steps = { stp("s" .. i .. "a"), stp("s" .. i .. "b") } } end
    return p
end
local function start(n, picks, custom)
    ns.addon.db.profile.card.collapsed = false
    ns.addon.db.profile.card.textOpacity = 100
    ns.addon.db.profile.card.backgroundOpacity = 90
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(custom or plan(n)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local run = assert(ns.App.Start("KeepThat", picks))
    ns.Card.Show()
    return run
end
local function verdict(run, id, v)
    local _, ctx = ns.App.Current()
    ns.Run.Begin(run, ctx, id); ns.Run.Verdict(run, ctx, id, v); ns.Card.Refresh()
end
local function win() return _G.CheckThatCategories end
local view = ns.Tracker.window
local function rows() return view.rows end
local function shownRows() return #rows().items end
local function title(index) return rows().items[index].title end
local function contains(index, text)
    T.ok(title(index):find(text, 1, true), title(index) .. " should include " .. text)
end
local function more(i)
    rows().rows[i].secondary:Click()
    local labels = {}
    for _, b in ipairs(view.menu.buttons) do
        if b:IsVisible() then labels[#labels + 1] = b.title:GetText() end
    end
    return labels
end

test("the window is hidden until the player opens it, and /ct tracker toggles it", function()
    start(3)
    T.ok(win() == nil or not win():IsShown())
    local slash = assert(_G.SlashCmdList["ACECONSOLE_CT"])
    slash("tracker"); T.eq(win():IsShown(), true)
    slash("tracker"); T.eq(win():IsShown(), false)
    slash("tracker now"); T.eq(win():IsShown(), false, "surplus input is refused")
end)

test("it lists every category, also with a dozen and more, with color and words", function()
    local run = start(12)
    ns.Tracker.Show()
    T.eq(shownRows(), 12)
    contains(1, "Cat 1")
    contains(1, "untested · 0 passed, 0 failed, 2 open")
    T.ok(title(1):find("|cff", 1, true))
    verdict(run, "s1a", "pass"); verdict(run, "s2a", "fail"); verdict(run, "s3a", "pass"); verdict(run, "s3b", "pass")
    contains(1, "in progress · 1 passed, 0 failed, 1 open")
    contains(2, "failed · 0 passed, 1 failed, 1 open")
    contains(3, "passed · 2 passed, 0 failed, 0 open")
    T.ok(view.caption:IsVisible(), "summary remains readable above the list")
end)

test("a profile switch puts the Categories window in the new profile's place", function()
    start(3)
    ns.Tracker.Show()
    local db = ns.addon.db
    local function point() local c = win().calls.SetPoint; return c[1], c[3], c[4], c[5] end -- the last SetPoint call
    db.profile.card.trackerPos = { "TOPLEFT", "BOTTOMLEFT", 10, 20 }
    ns.Tracker.ApplyPosition()
    T.same({ point() }, { "TOPLEFT", "BOTTOMLEFT", 10, 20 }, "the saved place shows")
    db:SetProfile("Elsewhere") -- a new profile has no saved place
    T.same({ point() }, { "LEFT", "LEFT", 20, 0 }, "the new profile's place, with no reload")
    db:SetProfile("Default")
    T.same({ point() }, { "TOPLEFT", "BOTTOMLEFT", 10, 20 }, "back to the first profile's place")
    db.profile.card.trackerPos = nil
end)

test("a list longer than the window scrolls with the mouse wheel and says what shows", function()
    local run = start(20)
    ns.Tracker.Show()
    T.eq(shownRows(), 14)
    T.eq(view.more:GetText(), "Showing 1 to 14 of 20. Use the mouse wheel to see more.")
    win().scripts.OnMouseWheel(win(), -1); win().scripts.OnMouseWheel(win(), -1)
    contains(1, "Cat 3"); T.eq(view.more:GetText(), "Showing 3 to 16 of 20. Use the mouse wheel to see more.")
    for _ = 1, 30 do win().scripts.OnMouseWheel(win(), -1) end
    contains(14, "Cat 20")
    for _ = 1, 30 do win().scripts.OnMouseWheel(win(), 1) end
    contains(1, "Cat 1")
end)

test("page buttons move the list a page at a time and stop at the ends", function()
    local run = start(40)
    ns.Tracker.Show()
    T.eq(not H.command(view.up):IsEnabled(), true, "no page before the first")
    H.command(view.down):Click()
    contains(1, "Cat 15")
    H.command(view.down):Click(); H.command(view.down):Click()
    contains(14, "Cat 40"); T.eq(view.more:GetText(), "Showing 27 to 40 of 40. Use the mouse wheel to see more.")
    T.eq(H.command(view.down):IsEnabled(), false, "no page after the last")
    H.command(view.up):Click()
    contains(1, "Cat 13")
end)

test("a row says it takes a click, and Esc closes the window without a reload bringing it back", function()
    start(3)
    ns.Tracker.Show()
    T.ok(rows().items[1].tip:find("Go to first open step", 1, true))
    local registered = false
    for _, name in ipairs(_G.UISpecialFrames or {}) do if name == "CheckThatCategories" then registered = true end end
    T.eq(registered, true, "Esc is wired through UISpecialFrames")
    win():Hide()
    T.eq(ns.addon.db.profile.card.trackerOpen, false, "hidden by Esc: it stays closed")
    ns.Tracker.Show()
    -- Reload behavior is covered by test_tracker_cvn on both clients.
end)

test("a new run starts at the top of the list", function()
    start(40)
    ns.Tracker.Show()
    H.command(view.down):Click()
    contains(1, "Cat 15")
    start(40)
    contains(1, "Cat 1")
end)

test("a category that was not picked shows as not picked", function()
    local run = start(3, { "c1" })
    ns.Tracker.Show()
    contains(2, "not picked")
end)

test("only the category title jumps to the first open step; disabled titles still have More", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    verdict(run, "s1a", "pass")
    rows().rows[2]:Click()
    T.eq(ns.Run.CurrentId(run), "s2a")
    rows().rows[1]:Click()
    T.eq(ns.Run.CurrentId(run), "s1b")
    T.eq(run.steps.s1a.verdict, "pass")
    T.same(more(1), {"Go to first open step: Cat 1", "Rerun category: Cat 1"})
    T.eq(rows().rows[3]:IsEnabled(), false)
    T.same(more(3), {"Add to run: Cat 3"})
    T.eq(run.selected.c3, nil)
    view.menu.buttons[1]:Click()
    T.eq(run.selected.c3, true)
    T.eq(ns.Run.CurrentId(run), "s1b", "adding leaves the shown step")
    contains(3, "untested · 0 passed, 0 failed, 2 open")
end)

test("the active note keeps its draft across expansion and blocks Jump and More", function()
    local run = start(3)
    ns.Tracker.Show()
    local card = _G.CheckThatCard
    H.command(card.addNote):Click()
    local edit = card.notes.Field("note").inputs.value
    edit:SetText("draft")
    rows().rows[2]:Click()
    rows().rows[2].secondary:Click()
    T.eq(ns.Run.CurrentId(run), "s1a")
    T.ok(not ns.Tracker.MenuOpen())
    T.eq(rows().items[2].disabledReason, "Save or cancel the note first.")
    rows().rows[2].expand:Click()
    T.eq(rows().items[3].id, "step:s2a")
    T.eq(edit:GetText(), "draft")
    edit:GetScript("OnEscapePressed")(edit)
end)

test("a clean category offers Remove from run and a category with a result does not", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    verdict(run, "s1a", "pass")
    T.same(more(2), {"Go to first open step: Cat 2", "Remove from run: Cat 2"})
    view.menu.buttons[2]:Click()
    T.eq(run.selected.c2, nil)
    contains(2, "not picked")
end)

test("a failed step adds an option that reruns every failed and unverified step", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    verdict(run, "s1a", "pass"); verdict(run, "s2a", "fail")
    local items = more(1)
    T.eq(items[#items], "Rerun failed and unverified steps in all categories")
    T.same(more(3), {"Add to run: Cat 3", "Rerun failed and unverified steps in all categories"})
    ns.Tracker.Hide()
end)

test("More runs nothing until selected, and a stale item cannot change another run", function()
    local run = start(3)
    ns.Tracker.Show()
    verdict(run, "s1a", "pass")
    more(2)
    T.eq(ns.Run.CurrentId(run), "s1b")
    view.menu.buttons[1]:Click()
    T.eq(ns.Run.CurrentId(run), "s2a")
    T.ok(not ns.Tracker.MenuOpen())
    more(3)
    local old = view.menu.buttons[1]
    local nextRun = start(3)
    T.ok(not ns.Tracker.MenuOpen())
    old:Click()
    T.eq(ns.Run.CurrentId(nextRun), "s1a")
end)

test("More offers all actions and Escape closes only the active menu", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    verdict(run, "s1a", "pass"); verdict(run, "s1b", "pass")
    T.same(more(1), {"Rerun category: Cat 1"})
    T.same(more(2), {"Go to first open step: Cat 2", "Remove from run: Cat 2"})
    local list = view.menu.frame
    list:GetScript("OnKeyDown")(list, "A")
    T.eq(list.calls.SetPropagateKeyboardInput[1], true, "movement passes")
    T.ok(list:IsVisible())
    list:GetScript("OnKeyDown")(list, "ESCAPE")
    T.eq(list.calls.SetPropagateKeyboardInput[1], false)
    T.ok(not list:IsShown() and win():IsShown())
    more(1)
    T.eq(list.calls.SetPropagateKeyboardInput[1], true, "reopening after Escape passes movement keys")
    st.setCombat(true)
    list:GetScript("OnEvent")(list, "PLAYER_REGEN_DISABLED")
    st.setCombat(false)
    T.ok(not list:IsShown() and not list:IsKeyboardEnabled(), "combat dismisses the menu")
    more(1)
    ns.Tracker.Hide()
    T.ok(not list:IsShown())
end)

local function logged(text)
    for _, e in ipairs(ns.Log.Entries()) do if tostring(type(e) == "table" and e.msg or e):find(text, 1, true) then return true end end
    return false
end
local function toggle(i) rows().rows[i].expand:Click() end

local function watchingPlan()
    local p = plan(1)
    p.logs = { facts = { global = "CheckThatDB", path = "global.facts", format = "strings" } }
    local bg = p.sections[1].steps[2]
    bg.auto, bg.background, bg.verify = true, true, { "assertions" }
    bg.assertions = { { kind = "fact", source = "facts", addon = "KeepThat", key = "ready", op = "eq", value = 1 } }
    return p
end

for _, mode in ipairs({ "history", "start screen", "result hold" }) do
    test("background polling continues during " .. mode .. " without judging the active card", function()
        local past = start(1)
        assert(ns.App.End())
        local revision = past.revision
        local p = watchingPlan()
        local first = p.sections[1].steps[1]
        first.auto, first.verify, first.assertions = true, { "assertions" }, p.sections[1].steps[2].assertions
        if mode == "result hold" then table.insert(p.sections[1].steps, 1, stp("previous")) end
        local run = start(1, nil, p)
        local card = _G.CheckThatCard
        T.finally(function()
            ns.Card.EndHold()
            card.ticking = false
            st.timers = {}
        end)
        card.ticking = false; st.timers = {}
        if mode == "history" then
            assert(ns.App.OpenRun(past.runId))
            card:Hide()
        elseif mode == "start screen" then
            assert(ns.App.ImportPlan(assert(ns.Codec.Encode(plan(2)))))
        end
        ns.Card.Refresh()
        local ticks = st.timers
        st.timers = {}
        if mode == "result hold" then
            assert(ns.App.Verdict("pass"))
            T.ok(ns.Card.Hold("previous", "pass", "player"))
        end
        T.ok(CheckThat.Report("KeepThat", "ready", 1))
        for _, fn in ipairs(ticks) do fn() end
        T.eq(run.steps.s1b.verdict, "pass")
        T.eq(run.steps.s1a.verdict, "pending")
        T.eq(past.revision, revision)
        T.eq(ns.App.ShownId(), mode == "history" and past.runId or run.runId)
        T.eq(ns.App.OpenRecord(), run)
    end)
end

test("background results update expanded tracker rows while the manual card stays hidden", function()
    local run = start(1, nil, watchingPlan())
    ns.Tracker.Show(); toggle(1)
    local card = _G.CheckThatCard
    T.finally(function() card.ticking = false; st.timers = {}; ns.Tracker.Hide() end)
    card.ticking = false; st.timers = {}; ns.Card.Show(); card:Hide()
    local refresh, count = ns.Tracker.Refresh, 0
    H.stub(ns.Tracker, "Refresh", function() count = count + 1; refresh() end)
    local function tick()
        local q = st.timers; st.timers = {}
        for _, fn in ipairs(q) do fn() end
    end
    tick()
    T.eq(count, 0)
    T.ok(CheckThat.Report("KeepThat", "ready", 1))
    tick()
    T.eq(run.steps.s1b.verdict, "pass")
    contains(1, "in progress · 1 passed, 0 failed, 1 open")
    T.ok(title(3):find("passed", 1, true))
    T.eq(run.order[run.current], "s1a")
    T.eq(card:IsShown(), false)
    tick()
    T.eq(count, 1)
end)

test("opening the window is logged, so a plan step can wait for it", function()
    _G.SlashCmdList["ACECONSOLE_CT"]("debug on")
    start(3, { "c1", "c2" })
    ns.Tracker.Show()
    T.ok(logged("tracker open"))
end)

test("a row expands to its steps with result words and marks, and collapses again", function()
    _G.SlashCmdList["ACECONSOLE_CT"]("debug on")
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    T.eq(shownRows(), 3, "collapsed by default")
    verdict(run, "s1a", "pass"); verdict(run, "s1b", "fail")
    toggle(1)
    T.eq(shownRows(), 5)
    contains(2, "s1a"); T.eq(title(2):find("passed", 1, true) ~= nil, true)
    T.ok(title(2):find("ReadyCheck-Ready", 1, true), "a mark besides the word")
    contains(3, "s1b"); T.ok(title(3):find("failed", 1, true) and title(3):find("NotReady", 1, true))
    contains(4, "Cat 2")
    T.ok(logged("tracker expand c1"), "the toggle is logged")
    toggle(1)
    T.eq(shownRows(), 3); T.ok(logged("tracker collapse c1"))
end)

test("the steps of a category that is not picked read not picked, and a click on one does nothing", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    toggle(3)
    contains(4, "not picked")
    local before = ns.Run.CurrentId(run)
    local printed, print0 = 0, ns.Slash.Print
    ns.Slash.Print = function() printed = printed + 1 end
    rows().rows[4]:Click()
    ns.Slash.Print = print0
    T.eq(printed, 0, "it does nothing, not even a chat line")
    T.eq(ns.Run.CurrentId(run), before); T.eq(run.selected.c3, nil, "the category stays unpicked")
    T.eq(run.steps.s3a.verdict, "deselected")
end)

test("a step that is not for this client is listed as such and a click on it does nothing", function()
    local p = plan(2); p.sections[1].steps[2].clients = { "forever-camelot" }   -- the stub client is Era
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local run = assert(ns.App.Start("KeepThat", { "c1", "c2" }))
    ns.Card.Show(); ns.Tracker.Show(); toggle(1)
    contains(2, "open"); contains(3, "not for this client")
    local printed, print0 = 0, ns.Slash.Print
    ns.Slash.Print = function() printed = printed + 1 end
    local before = ns.Run.CurrentId(run)
    rows().rows[3]:Click()
    ns.Slash.Print = print0
    T.eq(printed, 0); T.eq(ns.Run.CurrentId(run), before); T.eq(run.steps.s1b.verdict, "inapplicable")
end)

test("a click on a step row shows that step and changes no result", function()
    local run = start(3, { "c1", "c2" })
    ns.Tracker.Show()
    verdict(run, "s1a", "pass")
    toggle(2)
    local counts = ns.Run.Counts(run)
    assert(rows().Anchor("step:s2b")):Click()
    T.eq(ns.Run.CurrentId(run), "s2b", "the card shows the step")
    local after = ns.Run.Counts(run)
    for k, v in pairs(counts) do T.eq(after[k], v, k) end
    T.eq(run.steps.s1a.verdict, "pass")
end)

test("a step named like a category opens as a step", function()
    local p = plan(2); p.sections[2].steps[1].id = "c1"   -- the step c1 sits in category c2
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local run = assert(ns.App.Start("KeepThat", { "c1", "c2" }))
    ns.Card.Show(); ns.Tracker.Show()
    toggle(2)
    assert(rows().Anchor("step:c1")):Click()
    T.eq(ns.Run.CurrentId(run), "c1", "the step, not the category")
end)

test("expanding steps counts in the paging and keeps the row limit", function()
    local run = start(10)
    ns.Tracker.Show()
    for i = 1, 3 do toggle(1 + (i - 1) * 3) end   -- three categories open: 10 + 6 rows
    T.eq(shownRows(), 14)
    T.eq(view.more:GetText(), "Showing 1 to 14 of 16. Use the mouse wheel to see more.")
end)

test("the expanded rows are forgotten when another run is shown", function()
    local run = start(3)
    ns.Tracker.Show(); toggle(1); T.eq(shownRows(), 5)
    start(3); ns.Tracker.Refresh()
    T.eq(shownRows(), 3)
end)

test("a reused row frame changes kind without keeping the old click, tooltip or button", function()
    local run = start(3)
    ns.Tracker.Show()
    local row = rows().rows[2]
    T.ok(row.expand:IsVisible() and row.secondary:IsVisible())
    toggle(1)
    T.eq(row.key, "step:s1a")
    T.ok(not row.expand:IsVisible() and not row.secondary:IsVisible())
    T.ok(row.tip:find("Click to show this step.", 1, true))
    toggle(1)
    T.eq(row.key, "category:c2")
    T.ok(row.tip:find("Go to first open step", 1, true))
end)

test("nothing of the expanded rows is drawn at zero opacity", function()
    local run = start(3)
    ns.Tracker.Show(); toggle(1)
    ns.addon.db.profile.card.textOpacity = 0
    ns.Tracker.ApplyAppearance()
    T.eq(rows().frame:GetAlpha(), 0)
    T.ok(not rows().frame:IsVisible(), "invisible rows cannot take input")
    T.ok(not rows().Focus(1, "expand"))
    ns.addon.db.profile.card.textOpacity = 100
    ns.Tracker.ApplyAppearance()
    T.ok(rows().frame:IsVisible())
end)

test("with no run the window says so", function()
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    ns.Tracker.Show()
    T.ok(view.status.message:GetText():find("No run", 1, true))
    T.eq(shownRows(), 0)
end)

test("expanding a category grows the window downward: the top edge stays put", function()
    start(3)
    ns.Tracker.Show()
    rawset(win(), "GetTop", function() return 500 end); rawset(win(), "GetLeft", function() return 20 end)
    toggle(1)
    local p = win().calls.SetPoint
    T.eq(p[1], "TOPLEFT"); T.eq(p[3], "BOTTOMLEFT"); T.eq(p[4], 20); T.eq(p[5], 500)
    win().calls.SetPoint = nil
    rawset(win(), "GetTop", function() return nil end)
    toggle(1)
    T.eq(win().calls.SetPoint, nil, "an unknown edge leaves the anchor alone")
end)

test("the position is saved and the window comes back after a reload if it was open", function()
    start(3)
    ns.Tracker.Show()
    win():GetScript("OnDragStart")(win())
    win():GetScript("OnDragStop")(win())
    T.ok(ns.addon.db.profile.card.trackerPos, "the position is kept")
    T.eq(ns.addon.db.profile.card.trackerOpen, true)
    ns.Tracker.Hide()
    T.eq(ns.addon.db.profile.card.trackerOpen, false)
end)

test("nothing is drawn at zero background opacity, and the text follows the text opacity", function()
    start(3)
    ns.Tracker.Show()
    ns.addon.db.profile.card.backgroundOpacity = 0
    ns.Tracker.ApplyAppearance()
    T.ok(not view.paint.fill:IsShown(), "no backdrop at zero")
    ns.addon.db.profile.card.textOpacity = 40
    ns.Tracker.ApplyAppearance()
    T.eq(view.caption:GetAlpha(), 0.4); T.eq(rows().frame:GetAlpha(), 0.4)
    ns.addon.db.profile.card.backgroundOpacity = 90; ns.addon.db.profile.card.textOpacity = 100
end)

test("a step that does not apply to this character says does not apply, not not for this client", function()
    local p = plan(2); p.sections[1].steps[2].clients = { "forever-camelot" }   -- the stub client is Era
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local run = assert(ns.App.Start("KeepThat", { "c1", "c2" }))
    local _, ctx = ns.App.Current()
    ns.Run.MarkInapplicable(run, ctx, "s1a", "This step needs a Mage.")      -- what a class requirement records
    local words = {}
    for _, s in ipairs(ns.App.CategorySteps("c1")) do words[s.id] = s.word end
    T.eq(words.s1a, "does not apply", "class or profession")
    T.eq(words.s1b, "not for this client", "the other client")
end)

finish()
