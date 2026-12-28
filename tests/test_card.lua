local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- The card's layout and menu, driven through the real addon against the stub client.
local st = H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true })
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
CheckThatDB = nil
ns.addon:OnInitialize(); ns.addon:OnEnable()
ns.Card.HOLD = 0 -- most tests press results back to back; the pause tests turn it on (pausing)

local LONG = "An extremely long title that cannot possibly fit inside the minimized card without being cut"

-- Imports the sample plan and starts a run; titles are then replaced in the stored plan.
local function startRun(title)
    local f = io.open("build/plans/keepthat.ct"); local s = f:read("*a"); f:close()
    local plan = assert(ns.App.ImportPlan(s))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    plan.title = title or plan.title
    local run = assert(ns.App.Start("KeepThat"))
    ns.Card.Show()
    return run, plan, _G.CheckThatCard
end
local function collapse(on) ns.addon.db.profile.card.collapsed = on; ns.Card.Refresh() end

test("a long step title stays one line in the collapsed card and two in the expanded one", function()
    local run, plan, card = startRun()
    plan.sections[1].steps[1].title = LONG
    collapse(true)
    T.eq(card.title:GetWidth(), 256, "collapsed width")
    T.eq(card.title:GetMaxLines(), 1, "collapsed: one line")
    T.eq(card.title:CanWordWrap(), false, "collapsed: no wrap, so the game cuts it with an ellipsis")
    collapse(false)
    T.eq(card.title:GetWidth(), 356, "expanded width")
    T.eq(card.title:GetMaxLines(), 2, "expanded: two lines")
    T.eq(card.title:CanWordWrap(), true)
end)

test("the collapsed card shows the full step title on hover", function()
    local run, plan, card = startRun()
    plan.sections[1].steps[1].title = LONG
    local shown
    H.stub(_G, "GameTooltip", { IsOwned = function() return false end, SetOwner = function() end,
        SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end })
    collapse(true)
    T.ok(card.titleHit.shown, "hover area over the title")
    card.titleHit.scripts.OnEnter(card.titleHit)
    T.eq(shown, LONG)
    card.titleHit.scripts.OnLeave(card.titleHit)
    T.eq(shown, nil, "tooltip hides")
    collapse(false)
    T.ok(not card.titleHit.shown, "no hover area in the expanded card")
end)

test("the header shows no step counter: the count under the category bar is the only one", function()
    local run, plan, card = startRun()
    T.eq(rawget(card, "step"), nil, "no counter in the header")
    collapse(true); T.eq(rawget(card, "step"), nil, "none when collapsed")
    collapse(false)
end)

-- Inspect host action descriptions here. test_card_ltt drives the mounted buttons on both clients.
local function menuApi()
    local made = {}
    H.stub(ns.Review, "Menu", function(_, items) made.items = items; return true end)
    return made
end
local function capturePrompt()
    H.stub(ns.Review, "Confirm", function(_, text, accept)
        st.popup = { text = text, OnAccept = accept }
        return true
    end)
end
local function typeNote(card, text)
    local input = card.notes.Field("note").inputs.value
    input:SetText(text)
    input:GetScript("OnTextChanged")(input, true)
    return input
end

test("the card menu control shows while a run is active and says Menu, so Run names only the step button", function()
    local run, plan, card = startRun()
    T.ok(card.headBtn.shown and card.headBtn.ctCommand.GetText() == "Menu", "a visible Menu control")
    T.ok(H.command(card.headBtn):IsEnabled())
    T.eq(card.head.text, "CheckThat", "the label is no longer a heading that hides the menu")
    local c = card.headBtn.calls.SetPoint
    T.ok(c[1] == "TOPLEFT" and c[2] == card.head and c[5] == 6, "Menu sits on the navigation line")
    ns.App.End(run.runId); ns.Card.Refresh()
    T.ok(not card.headBtn.shown, "no menu on an ended run")
end)

test("the card menu lists Import, Settings, End run and Clear plan in that order", function()
    local run, plan, card = startRun()
    local made = menuApi()
    H.command(card.headBtn):Click()
    local names = {}
    for i, item in ipairs(made.items) do names[i] = item[1] end
    T.same(names, { "Import...", "Settings", "End run...", "Clear plan...", "Results" })
end)

test("Settings in the card menu opens Home and preserves a run in progress", function()
    local run, plan, card = startRun()
    local first = run.order[run.current]
    ns.App.Verdict("skip"); ns.Card.Refresh()
    local current = run.current
    T.ok(run.order[current] ~= first)
    local made, selected = menuApi()
    H.stub(ns.Options, "Open", function(id) selected = id end)
    H.command(card.headBtn):Click()
    made.items[2][2](card.headBtn)
    T.eq(selected, "home")
    T.eq(ns.App.Current(), run)
    T.eq(ns.App.db.plans.KeepThat.plan, plan)
    T.eq(run.current, current)
    T.eq(run.steps[first].verdict, "skip")
    T.eq(run.endedAt, nil)
    T.ok(card:IsShown())
end)

test("Import in the card menu opens the import box and leaves the run alone", function()
    local run, plan, card = startRun()
    local made = menuApi()
    local opened
    local prompt = ns.Export.Prompt
    ns.Export.Prompt = function(title) opened = title end
    H.command(card.headBtn):Click()
    made.items[1][2]()
    ns.Export.Prompt = prompt; _G.MenuUtil = nil
    T.eq(opened, "Import a plan", "the import box opened")
    T.eq(run.endedAt, nil, "the run is unchanged")
end)

test("Clear plan asks first, naming the plan, then ends the run and forgets the plan", function()
    local run, plan, card = startRun("50% Plan")
    local made = menuApi()
    H.command(card.headBtn):Click()
    capturePrompt()
    made.items[4][2]()
    T.ok(st.popup and st.popup.text:find("50%% Plan", 1, true), "names the plan, with % kept safe for the dialog")
    T.ok(st.popup.text:find("results stay for export", 1, true), "says results are kept")
    T.eq(run.endedAt, nil, "nothing happens before the answer")
    T.ok(ns.App.db.plans.KeepThat, "the plan stays until the answer")
    st.popup.OnAccept()
    T.ok(run.endedAt, "the run ended")
    T.eq(ns.App.db.plans.KeepThat, nil, "the plan is forgotten")
    ns.Card.Refresh()
    T.eq(card.title.text, "Run ended"); T.ok(card.exportBtn.shown, "Export results stays")
end)

test("Clear plan with no dialog changes nothing", function()
    local run, plan, card = startRun()
    H.stub(ns.Review, "Confirm", function() return false end)
    ns.Card.ConfirmClear()
    T.eq(run.endedAt, nil); T.ok(ns.App.db.plans.KeepThat)
end)

local function importAgain() local f = io.open("build/plans/keepthat.ct"); local s = f:read("*a"); f:close(); return assert(ns.App.ImportPlan(s)) end

test("the start screen stays full width and keeps its text inside, even over a collapsed run", function()
    local run, plan, card = startRun()
    collapse(true)
    T.eq(card:GetWidth(), 280, "a collapsed run is narrow")
    importAgain() -- a new plan takes focus: the start screen shows
    ns.Card.Refresh()
    T.eq(card:GetWidth(), 380, "the start screen is full width")
    T.ok(card.start.shown, "Start run is visible")
    T.eq(card.title.text, "KeepThat sample test plan", "the plan title is the heading")
    collapse(false)
end)

test("the start screen shows the plan title, the step count under it, and the full title on hover", function()
    local run, plan, card = startRun()
    local p = importAgain()
    local rec = ns.App.db.plans[ns.App.db.ui.pendingStart]
    local n, all = #ns.Plan.Steps(rec.plan, ns.App.Client()), 0 -- the count is of the steps this client runs
    for _, s in ipairs(rec.plan.sections) do all = all + #s.steps end
    T.ok(n < all, "the sample plan has a step for the other client")
    ns.Card.Refresh()
    T.eq(card.title.text, rec.plan.title, "heading is the plan title")
    T.eq(card.status.message:GetText():gsub("^.- · ", ""), ("%d steps. Ready to test. Select Start run."):format(n), "count, status and instruction under it")
    T.eq(card.title:GetMaxLines(), 2, "two lines at most")
    local shown
    _G.GameTooltip = { SetOwner = function() end, SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end }
    T.ok(card.titleHit.shown, "hover area over the heading")
    card.titleHit.scripts.OnEnter(card.titleHit)
    T.eq(shown, rec.plan.title, "tooltip shows the full title")
    _G.GameTooltip = nil
    for i = #rec.plan.sections, 2, -1 do table.remove(rec.plan.sections, i) end
    rec.plan.sections[1].steps = { rec.plan.sections[1].steps[1] }
    ns.Card.Refresh()
    T.eq(card.status.message:GetText():gsub("^.- · ", ""), "1 step. Ready to test. Select Start run.", "one step is singular")
    ns.App.db.currentByChar = {}; ns.App.db.plans = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.lastImport = nil
    ns.Card.Refresh()
    T.eq(card.title.text, "No plan yet", "no plan: heading")
    T.eq(card.status.message:GetText(), "Plan · Select Import a plan to try the built-in self-test or paste a plan string.", "no plan: body")
    T.ok(not card.titleHit.shown, "no hover area without a plan")
end)

test("the first visible start button sits at the left edge", function()
    local run, plan, card = startRun()
    importAgain(); ns.Card.Refresh()
    local c = card.importAgain.calls.SetPoint
    T.ok(c[1] == "LEFT" and c[2] == card.start, "with a plan: Import a plan follows Start run")
    ns.App.db.currentByChar = {}; ns.App.db.plans = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.lastImport = nil
    ns.Card.Refresh()
    T.ok(not card.start.shown and card.importAgain.shown, "no plan: only Import a plan")
    c = card.importAgain.calls.SetPoint
    T.ok(c[1] == "BOTTOMLEFT" and c[2] == 12 and c[3] == 12, "Import a plan takes the place of Start run")
end)

test("the ended screen offers Start screen while a plan is loaded and Import a plan once it is cleared", function()
    local run, plan, card = startRun()
    ns.App.End(run.runId); ns.Card.Refresh()
    T.ok(card.exportBtn.shown and card.mainBtn.shown and not card.importAgain.shown, "plan loaded: Export results and Start screen")
    local run2 = assert(ns.App.Start("KeepThat"))
    ns.Card.Refresh()
    assert(ns.App.ClearPlan(run2.runId)); ns.Card.Refresh()
    T.ok(card.exportBtn.shown, "Export results stays first")
    T.ok(card.importAgain.shown and not card.mainBtn.shown, "plan cleared: Import a plan instead of Start screen")
    local c = card.importAgain.calls.SetPoint
    T.ok(c[1] == "LEFT" and c[2] == card.exportBtn, "it sits right of Export results")
    local opened
    local prompt = ns.Export.Prompt
    ns.Export.Prompt = function(title) opened = title end
    H.command(card.importAgain):Click()
    ns.Export.Prompt = prompt
    T.ok(opened, "it opens the import box")
end)

test("there is no Reload button: a reload request names /reload and the Run button does the work", function()
    local run, plan, card = startRun()
    T.eq(rawget(card, "reload"), nil, "no dedicated Reload button")
    plan.sections[1].steps[1].reload = "after_action"
    ns.Card.Refresh()
    T.ok(card.hint.text:find("/reload", 1, true) and not card.hint.text:find("Press Reload"), "the hint says what to type: " .. tostring(card.hint.text))
    ns.App.db.ui.shareReload = run.runId
    ns.Card.Refresh()
    T.ok(card.hint.text:find("Type /reload now", 1, true), "a share request names /reload: " .. tostring(card.hint.text))
    for _ = 1, #run.order do ns.App.Verdict("skip") end
    ns.Card.Refresh()
    T.ok(card.context.text:find("Type /reload now", 1, true), "the results screen says it too: " .. tostring(card.context.text))
    ns.App.db.ui.shareReload = nil
end)

test("only a screenshot step asks the player to press Print Screen", function()
    local _, plan, card = startRun()
    local step = plan.sections[1].steps[1]
    step.screenshot = true
    collapse(false)
    local hint = "Press Print Screen while the result is on screen."
    T.ok(card.hint.shown and card.hint.text:find(hint, 1, true), "screenshot hint is visible")
    step.screenshot = nil
    ns.Card.Refresh()
    T.ok(not card.hint.shown, "an ordinary step leaves no empty hint row")
end)

test("checks text names a fact check when the plan gives no label", function()
    local text = ns.Card.ChecksText({ { assertion = { kind = "fact" }, state = "waiting" } })
    T.ok(text:find("A fact from the addon matches", 1, true), text)
end)

-- The category tracker
local function stp(id) return { id = id, title = id, action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } } end
local function catPlan(n)
    local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "Cats", sections = {} }
    for i = 1, n do
        p.sections[i] = { id = "c" .. i, title = "Cat " .. i, steps = { stp("s" .. i .. "a"), stp("s" .. i .. "b") } }
    end
    return p
end
local function startCats(n, picks)
    ns.addon.db.profile.card.collapsed = false
    ns.addon.db.profile.card.textOpacity = 100
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(n)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local run = assert(ns.App.Start("KeepThat", picks))
    ns.Card.Show()
    return run, _G.CheckThatCard
end
local function verdict(run, id, v)
    local _, ctx = ns.App.Current()
    ns.Run.Begin(run, ctx, id); ns.Run.Verdict(run, ctx, id, v); ns.Card.Refresh()
end

test("the caption names the overall result in words", function()
    T.eq(ns.Card.Caption("red", { fail = 1, pass = 3, resolved = 4, total = 8 }), "1 failed · 3 of 8 passed")
    T.eq(ns.Card.Caption("red", { fail = 3, pass = 1, resolved = 4, total = 8 }), "3 failed · 1 of 8 passed")
    T.eq(ns.Card.Caption("blue", { pass = 1, resolved = 1, total = 8 }), "in progress · 1 of 8 passed")
    T.eq(ns.Card.Caption("yellow", { partial = 1, pass = 1, resolved = 2, total = 8 }), "1 partial · 1 of 8 passed")
    T.eq(ns.Card.Caption("yellow", { unverified = 2, pass = 0, resolved = 0, total = 8 }), "2 unverified · 0 of 8 passed")
    T.eq(ns.Card.Caption("yellow", { partial = 1, unverified = 2, pass = 4, resolved = 5, total = 8 }), "1 partial, 2 unverified · 4 of 8 passed")
    T.eq(ns.Card.Caption("green", { pass = 8, resolved = 8, total = 8 }), "passed · 8 of 8 passed")
    T.eq(ns.Card.Caption("blue", { pass = 0, resolved = 0, total = 8 }), "untested · 0 of 8 passed")
    T.eq(ns.Card.Caption("grey", { pass = 0, resolved = 3, total = 3 }), "all skipped · 0 of 3 passed")
end)

for _, n in ipairs({1, 2, 8, 9}) do
    test("shared progress keeps mixed results and caption for " .. n .. " categories", function()
        local run, card = startCats(n)
        local bar, slots, captionWidth = card.progress
        T.eq(rawget(card, "totals"), nil)
        T.eq(rawget(card, "summary"), nil)
        T.eq(card.catBtn:IsShown(), n > 1)
        local render = bar.RenderSegments
        H.stub(bar, "RenderSegments", function(w, text, segments, width)
            slots, captionWidth = segments, width
            return render(w, text, segments, width)
        end)
        verdict(run, "s1a", "pass")
        verdict(run, "s1b", "fail")
        T.eq(#slots, n > 8 and 1 or n)
        T.eq(slots[1].parts[1].fraction, n > 8 and 1/(2*n) or .5)
        T.eq(slots[1].parts[1].color, ns.Card.STATE_COLOR.green)
        T.eq(slots[1].parts[2].color, ns.Card.STATE_COLOR.red)
        T.ok(bar.label:GetText():find("1 failed", 1, true))
        T.ok(bar.label:GetText():find("2 of " .. 2*n .. " checked", 1, true))
        if n > 1 then T.ok(captionWidth <= 252) end
        collapse(true)
        T.ok(not card.catBtn:IsVisible() and bar.frame:IsVisible())
        T.ok(bar.label:GetText():find("1 failed", 1, true))
        T.eq(captionWidth, 256)
        collapse(false)
    end)
end

test("unpicked slots stay dark and partial checks stay amber", function()
    local run, card = startCats(3, {"c1", "c3"})
    local render, slots = card.progress.RenderSegments
    H.stub(card.progress, "RenderSegments", function(w, text, segments, width)
        slots = segments
        return render(w, text, segments, width)
    end)
    verdict(run, "s1a", "partial")
    T.eq(slots[1].parts[1].color, ns.Card.STATE_COLOR.yellow)
    T.ok(card.progress.label:GetText():find("1 of 4 checked", 1, true))
    T.eq(#slots[2].parts, 0)
    T.ok(slots[2].tip:find("not picked", 1, true))
    T.ok(slots[2].base[3] < slots[3].base[3])
end)

test("the Categories control opens the Categories window and closes it again", function()
    local run, card = startCats(3)
    H.command(card.catBtn):Click()
    T.eq(_G.CheckThatCategories:IsShown(), true)
    H.command(card.catBtn):Click()
    T.eq(_G.CheckThatCategories:IsShown(), false)
end)

test("the checks list carries an amber warning only when asked", function()
    local items = { { assertion = { kind = "log" }, state = "waiting" } }
    T.ok(not ns.Card.ChecksText(items, false, nil, false):find("cannot see Lua errors", 1, true))
    T.ok(ns.Card.ChecksText(items, false, nil, true):find("|cffffaa00CheckThat cannot detect new Lua errors.", 1, true))
    -- one blank line between the checks and the lines under them, and none among those lines or above a list alone
    local met = { { assertion = { kind = "log" }, state = "met" } }
    local text = ns.Card.ChecksText(met, false, 12, true)
    T.ok(text:find("|r\n\n|cff66ff66All checks detected. Press Pass.|r\n|cffffaa00CheckThat cannot detect new Lua errors.|r\nCheckThat records the result in 12 s.$"), text)
    T.ok(not ns.Card.ChecksText({ { assertion = { kind = "log" }, state = "waiting" } }):find("\n"), "no gap without a line under the checks")
end)

test("a step that reads the Lua error list shows the warning while nothing records errors", function()
    local p = catPlan(1)
    p.logs = { errors = { global = "CheckThatDB", path = "global.errors", format = "strings", quiet = true, cap = 100 } }
    p.sections[1].steps[1] = { id = "s1a", title = "No Lua error", action = { kind = "manual", text = "t" }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "errors", pattern = ".", absent = true } } }
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    assert(ns.App.Start("KeepThat")); ns.Card.Show()
    local covered = ns.Errors.Covered
    ns.Errors.Covered = function() return false end -- no handler of ours and no BugGrabber
    ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(ns.Errors.Blind(), true)
    T.ok(card.checks.text:find("cannot detect new Lua errors", 1, true), tostring(card.checks.text))
    ns.Errors.Covered = function() return true end
    ns.Card.Refresh(); ns.Card.UpdateChecks()
    T.ok(not card.checks.text:find("cannot detect new Lua errors", 1, true), "covered again: the warning goes")
    ns.Errors.Covered = function() return false end
    ns.Card.UpdateChecks()
    T.ok(card.checks.text:find("cannot detect new Lua errors", 1, true), "the live update lays the card out again and shows the warning")
    ns.Errors.Covered = covered
    local errors = { { message = "Another addon failed", counter = 1 } }
    H.stub(_G, "BugGrabberDB", { errors = errors })
    H.stub(ns.Adapter, "ErrorHookState", function() return "blocked" end)
    ns.Errors.Rebase()
    ns.Card.UpdateChecks()
    local before = ns.Errors.Count()
    errors[1].counter = 2
    ns.Card.UpdateChecks()
    T.eq(ns.Errors.Count(), before + 1, "the live checks sample errors reported by BugGrabber")
    ns.Card.UpdateChecks()
    T.eq(ns.Errors.Count(), before + 1, "an unchanged counter does not add another error")
    T.eq(ns.Run.Goto(ns.App.Current(), 1), 2)
    ns.Card.UpdateChecks()
    T.eq(card.checkStep, "s1a", "a timer between navigation and refresh must leave the old card intact")
end)

test("rerun asks first and reopens only when the player accepts", function()
    local run, card = startCats(2)
    verdict(run, "s1a", "pass")
    local dialog
    capturePrompt()
    ns.Card.ConfirmRerun("c1", 1, "Cat 1")
    dialog = st.popup
    T.ok(dialog.text:find("Rerun Cat 1? This reopens 1 completed step. Earlier", 1, true), dialog.text)
    T.eq(run.steps.s1a.verdict, "pass", "asking changes nothing")
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    dialog.OnAccept()
    T.eq(run.steps.s1a.verdict, "pending"); T.eq(said[1], "Reopened 1 step in Cat 1.")
    verdict(run, "s1a", "pass"); verdict(run, "s1b", "pass")
    ns.Card.ConfirmRerun("c1", 2, "Cat 1")
    T.ok(st.popup.text:find("reopens 2 completed steps", 1, true))
    st.popup.OnAccept()
    T.eq(said[2], "Reopened 2 steps in Cat 1."); ns.Slash.Print = print0
end)
test("rerun confirmation rejects changed IDs, verdicts and attempts even at the same count", function()
    capturePrompt()
    local run = startCats(2)
    verdict(run, "s1a", "fail")
    ns.Card.AskRerun("failed")
    local dialog = st.popup
    ns.App.Rerun("failed")
    verdict(run, "s1b", "fail")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "fail", "replacement failed ID must stay")
    ns.Card.AskRerun("c1")
    dialog = st.popup
    ns.Run.ResetRecord(run.steps.s1b, "skip")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "changed verdict must stay")
    ns.Card.AskRerun("c1")
    dialog = st.popup
    ns.App.Rerun("c1")
    verdict(run, "s1b", "skip")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "new attempt with the same verdict must stay")
    ns.Card.AskRerun("c1")
    dialog = st.popup
    local _, ctx = ns.App.Current()
    ns.Run.Begin(run, ctx, "s1a")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "new pending attempt must not be discarded")
    T.ok(run.steps.s1a.attempts[#run.steps.s1a.attempts])
    ns.Card.AskRerun("c1")
    dialog = st.popup
    verdict(run, "s2a", "pass")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "pending", "unrelated category changes allow confirmed scope")
    T.eq(run.steps.s2a.verdict, "pass")
end)
test("the Reopened chat line escapes a colored category title once (#349)", function()
    local run = startCats(2)
    verdict(run, "s1a", "pass")
    capturePrompt()
    local title = "|cffffd100Cat 1|r" -- as App.RerunCount returns it
    ns.Card.ConfirmRerun("c1", 1, title)
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    T.finally(function() ns.Slash.Print = print0 end)
    st.popup.OnAccept()
    T.eq(said[1], "Reopened 1 step in |cffffd100Cat 1|r.")
    T.ok(st.popup.text:find("||cffffd100Cat 1||r", 1, true))
end)
test("rerun failed asks about the failed steps and says nothing when none failed", function()
    local run = startCats(2)
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    capturePrompt()
    ns.Card.AskRerun("failed"); T.eq(said[1], "No step has failed or is unverified.")
    verdict(run, "s1a", "fail")
    ns.Card.AskRerun("failed")
    local dialog = st.popup
    T.ok(dialog.text:find("Rerun the 1 failed or unverified step? Earlier", 1, true), dialog.text)
    dialog.OnAccept(); T.eq(run.steps.s1a.verdict, "pending"); T.eq(said[2], "Reopened 1 failed or unverified step.")
    ns.Slash.Print = print0
end)

test("the start screen lists categories as checkboxes, all checked, and starts with the checked ones", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(3)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.cleared = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.ok(card.picks[1].check.shown and card.picks[3].check.shown); T.eq(card.picks[1].label.text, "Cat 1: 2 steps")
    -- clearing the second checkbox
    card.picks[2].control.control:Click()
    T.eq(ns.App.db.ui.cleared.KeepThat.c2, true)
    H.command(card.start):Click()
    local run = ns.App.Current()
    T.eq(run.selected.c1, true); T.eq(run.selected.c2, nil); T.eq(run.steps.s2a.verdict, "deselected")
end)

test("with every category cleared, Start run is off and the card says why", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(2)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    ns.App.db.ui.cleared = { KeepThat = { c1 = true, c2 = true } }
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(H.command(card.start):IsEnabled(), false); T.eq(card.pickNote.text, "Select at least one category.")
    ns.App.db.ui.cleared = nil
end)

test("a rerun question belongs to the run it was asked in", function()
    local run, card = startCats(2)
    verdict(run, "s1a", "pass")
    capturePrompt()
    ns.Card.ConfirmRerun("c1", 1, "Cat 1")
    local dialog = st.popup
    local other = startCats(2)                      -- another run takes the card
    dialog.OnAccept()
    T.eq(run.steps.s1a.verdict, "pass", "nothing was reopened in the first run")
    T.eq(other.steps.s1a.verdict, "pending", "or in the second")
end)

test("the progress bar and caption follow text opacity immediately", function()
    local _, card = startCats(9)
    for _, value in ipairs({0, 50, 100}) do
        ns.addon.db.profile.card.textOpacity = value
        ns.Card.ApplyAppearance()
        T.ok(math.abs(card.progress.frame:GetAlpha() - value/100) < 1/255)
    end
end)

test("the opacity settings reach an open picker before a run is drawn (#355)", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(30)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.cleared = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    rawset(card, "drawn", false) -- a fresh login: no run step or summary drawn yet
    H.command(card.chooseBtn):Click()
    local pk = ns.Picker.window
    T.finally(function() ns.addon.db.profile.card.textOpacity = 100; ns.Card.ApplyAppearance(); pk.frame:Hide() end)
    ns.addon.db.profile.card.textOpacity = 50
    ns.Card.ApplyAppearance()
    T.ok(math.abs(pk.scroll.frame:GetAlpha() - 0.5) < 1/255)
end)

test("with more than eight categories the card offers the picker, which pages and shares the picked set", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(30)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.cleared = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(card.chooseBtn:IsShown(), true); T.eq(card.pickNote:GetText(), "30 of 30 categories picked.")
    H.command(card.chooseBtn):Click()
    local pk = ns.Picker.window
    H.command(pk.down):Click(); H.command(pk.down):Click()
    T.eq(pk.rows[1].label:GetText(), "Cat 29: 2 steps", "a short last page keeps 14-row steps")
    H.command(pk.up):Click()
    T.eq(pk.rows[1].label:GetText(), "Cat 15: 2 steps")
    pk.frame:Hide()
    T.ok(not card.picks[9], "no inline boxes above eight")
    H.command(card.chooseBtn):Click()
    local win = ns.Picker.window
    T.eq(win.frame:IsShown(), true); T.eq(win.rows[14].check.frame:IsVisible(), true); T.eq(win.rows[15], nil)
    T.eq(win.more:GetText(), "Showing 1 to 14 of 30. Use the mouse wheel to see more.")
    H.command(win.down):Click()
    T.eq(win.rows[1].label:GetText(), "Cat 15: 2 steps")
    win.rows[1].check.control:Click()
    T.eq(ns.App.db.ui.cleared.KeepThat.c15, true); T.eq(card.pickNote:GetText(), "29 of 30 categories picked.")
    for i = 1, 30 do ns.App.SetPick("KeepThat", "c" .. i, false) end
    ns.Card.Refresh()
    T.eq(H.command(card.start):IsEnabled(), false); T.ok(win.status.message:GetText():find("Select at least one category.", 1, true))
    ns.App.db.ui.cleared = nil
    ns.Card.Refresh()
    H.command(card.start):Click()
    T.eq(win.frame:IsShown(), false, "Start run closes the picker")
end)

test("a bound key records the same result as the button, only with a step on the card", function()
    local run, card = startCats(2)
    _G.SlashCmdList["ACECONSOLE_CT"]("debug on")
    ns.Card.Refresh()
    T.eq(_G.BINDING_NAME_CHECKTHAT_FAIL, "Fail"); T.eq(type(_G.CheckThat_Key), "function")
    CheckThat_Key("pass")
    T.eq(run.steps.s1a.verdict, "pass"); T.eq(ns.Run.CurrentId(run), "s1b", "the card moves on, as for the button")
    card:Hide()
    CheckThat_Key("fail")
    T.eq(run.steps.s1b.verdict, "pending", "a hidden card records nothing")
    local lines = {}
    for _, e in ipairs(ns.Log.Entries()) do lines[#lines + 1] = e.msg end
    local joined = table.concat(lines, "\n")
    T.ok(joined:find("key pass", 1, true) and joined:find("key fail ignored: card not visible", 1, true), joined)
    card:Show(); ns.Card.Refresh()
    card.IsVisible = function() return false end -- the interface is hidden (Alt+Z): the card keeps its shown flag
    CheckThat_Key("fail")
    T.eq(run.steps.s1b.verdict, "pending", "hidden interface records nothing")
    card.IsVisible = nil
    CheckThat_Key("skip"); T.eq(run.steps.s1b.verdict, "skip")
    run.endedAt = 1; ns.Card.Refresh()
    CheckThat_Key("pass")
    T.eq(run.steps.s2a.verdict, "pending", "an ended run takes no key")
    run.endedAt = nil
    _G.SlashCmdList["ACECONSOLE_CT"]("debug off")
end)

test("the start screen names the variables the plan reads, and says nothing for a plan that reads none", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(2)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.ok(not card.reads.shown, "no variables, no note")
    local plan = ns.App.db.plans.KeepThat.plan
    plan.logs = { kt = { global = "KeepThatDB", path = "global.log", format = "strings" } }
    plan.sections[1].steps[1].assertions = { { kind = "state", probe = "global-value", name = "OtherAddonDB", op = "exists" } }
    ns.Card.Refresh()
    T.ok(card.reads.shown, "the note shows")
    T.eq(card.reads.text, "Reads: KeepThatDB, OtherAddonDB. A results string can include what they hold.")
    ns.App.db.currentByChar = {}; ns.App.db.plans = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.lastImport = nil
    ns.Card.Refresh()
    T.ok(not card.reads.shown, "no plan, no note")
end)

test("a plan with no step for this client says so on the start screen and turns Start run off", function()
    ns.addon.db.profile.card.collapsed = false
    local p = catPlan(3)
    for _, s in ipairs(p.sections) do s.clients = { "forever-camelot" }; for _, st in ipairs(s.steps) do st.clients = { "forever-camelot" } end end
    H.stub(ns.App, "Client", function() return "classic-era" end)
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(card.status.message:GetText():gsub("^.- · ", ""), "This plan is not for this game client. None of its steps run here.")
    T.eq(H.command(card.start):IsEnabled(), false, "Start run is off")
    T.ok(not card.pickNote.shown, "no category note")
    T.ok(not (card.picks[1] and card.picks[1].check.shown), "no category boxes")
    H.stub(ns.App, "Client", function() return "forever-camelot" end)
    ns.Card.Refresh()
    T.ok(card.status.message:GetText():find("Ready to test", 1, true)); T.eq(H.command(card.start):IsEnabled(), true)
end)

test("with more than eight categories all cleared, the card start screen turns Start run off", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(9)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    local off = {}
    for i = 1, 9 do off["c" .. i] = true end
    ns.App.db.ui.cleared = { KeepThat = off }
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(H.command(card.start):IsEnabled(), false); T.eq(card.pickNote.text, "Select at least one category.")
    ns.App.db.ui.cleared = nil
end)

-- The step card: a checklist of the player's actions, Expect as short lines, the checks under a heading, Setup that folds,
-- a note behind "Add note", and a pause on an automatic result.
local function runPlan(steps, extra)
    ns.Card.EndHold()
    _G.KeepThatDB = { global = { log = { "[kt] boot" } } }
    local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "Card",
        logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings" } },
        sections = { { id = "s", title = "S", steps = steps } } }
    for k, v in pairs(extra or {}) do p[k] = v end
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    local run = assert(ns.App.Start("KeepThat"))
    ns.addon.db.profile.card.collapsed = false
    ns.Card.Show()
    return run, _G.CheckThatCard
end
local function kt(line) KeepThatDB.global.log[#KeepThatDB.global.log + 1] = line end
local function pausing() H.stub(ns.Card, "HOLD", 3); st.timers = {}; T.finally(function() ns.Card.EndHold(); st.timers = {} end) end
local manual = function(id, extra)
    local s = { id = id, title = "Step " .. id, action = { kind = "manual", text = "Do it." }, expect = "It works.", verify = { "player" } }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end

test("a copyable command serves as its own instruction", function()
    local _, card = runPlan({ manual("a", { action = { kind = "copy-slash", text = "/reload" } }) })
    T.ok(not card.rows[2].label:IsVisible() and not card.rows[2].body:IsVisible())
    T.eq(card.copies[1].commandLabel:GetText(), "Command")
    T.eq(card.copies[1].copyLabel:GetText(), "Copy")
    T.eq(card.copies[1].ctCommand.GetText(), "/reload")
    T.ok(card.copies[1]:IsVisible())
end)

test("listed actions are checkboxes the player ticks, saved on the attempt and never a result", function()
    local run, card = runPlan({ manual("a", { action = { kind = "manual", text = { "Walk in.", "Wait.", "Walk out." } } }), manual("b") })
    T.eq(card.acts[1].label.text, "Walk in."); T.eq(card.acts[3].label.text, "Walk out."); T.ok(card.acts[3].box.shown)
    T.eq(card.acts[2].on, false)
    T.ok(card.acts[2].control.control:IsEnabled(), "an open step's boxes take clicks")
    card.acts[2].control.control:Click()
    local ticks = run.steps.a.attempts[1].ticks
    T.ok(ticks[1] == false and ticks[2] and ticks[3] == false, "only the second action is ticked")
    T.eq(card.acts[2].on, true, "the box shows the tick")
    card.acts[2].hit.scripts.OnClick(card.acts[2].hit)
    T.eq(run.steps.a.attempts[1].ticks[2], false, "a click on the label toggles it back")
    T.eq(run.steps.a.verdict, "pending", "ticks are no result")
    T.ok(card.pass.shown, "Pass needs no ticks")
    card.acts[1].control.control:Click()
    ns.Card.Verdict("fail")
    H.command(card.prevBtn):Click()
    T.ok(not card.acts[1].control.control:IsEnabled(), "a finished step shows its ticks read-only")
    T.eq(card.acts[1].on, true)
    card.acts[2].control.control:Click()
    T.eq(run.steps.a.attempts[1].ticks[2], false, "a finished attempt does not change")
end)

test("steps use shared checkboxes for ticks and preserve attempt ownership", function()
    local run, card = runPlan({ manual("a", { action = { kind = "manual", text = { "Walk.", "Wait." } } }), manual("b") })
    local check = card.acts[1].control
    T.ok(check and check.control:IsVisible())
    check.control:Click()
    T.ok(run.steps.a.attempts[1].ticks[1])
    T.eq(run.steps.a.verdict, "pending")
end)

test("Expect as a list shows checkboxes that never record a result, and single-item Do shows a checkbox", function()
    local run, card = runPlan({
        manual("a", { action = { kind = "manual", text = { "Click once." } }, expect = { "The question closes.", "Nothing is asked inside." } }),
        manual("b"),
    })
    T.ok(card.acts[1] and card.acts[1].box.shown, "1-item Do list renders a checkbox")
    T.eq(card.acts[1].label.text, "Click once.")
    T.ok(card.exActs[1] and card.exActs[1].box.shown, "Expect item 1 renders a checkbox")
    T.ok(card.exActs[2] and card.exActs[2].box.shown, "Expect item 2 renders a checkbox")
    T.eq(card.exActs[1].label.text, "The question closes.")
    T.eq(card.exActs[2].label.text, "Nothing is asked inside.")
    card.exActs[1].control.control:Click()
    T.eq(run.steps["a"].verdict, "pending", "ticking Expect never records a verdict")
    T.ok(card.exActs[1].on, "Expect checkbox stays ticked")
    ns.App.Verdict("pass"); ns.Card.Refresh()
    T.eq(card.rows[3].body.text, "It works.")
    T.ok(not card.exActs[1].box.shown, "string Expect hides checkboxes")
end)

test("Card skips background steps in navigation", function()
    local bg = { id = "bg", title = "BG", action = { kind = "manual", text = "Wait." }, expect = "Done.", verify = { "assertions" }, auto = true, background = true,
        assertions = { { kind = "log", source = "debug", contains = "bg-hit", label = "BG hit" } } }
    local run, card = runPlan({ bg, manual("fg") })
    T.eq(run.order[run.current], "fg", "card opens directly on foreground step")
    T.eq(card.title.text, "Step fg")
    T.finally(function() st.timers = {} end)
    card.ticking = false; st.timers = {}; ns.Card.Show()
    card:Hide()
    local function tick()
        local q = st.timers; st.timers = {}
        for _, fn in ipairs(q) do fn() end
    end
    tick()
    kt("bg-hit"); tick()
    T.eq(run.steps.bg.verdict, "pass", "hidden manual card still observes later evidence")
    T.eq(run.order[run.current], "fg")
    T.eq(card:IsShown(), false)
    tick()
    T.eq(card.ticking, false, "stop when no background work remains")
end)

test("a background result updates visible progress without consuming the current note", function()
    local bg = { id = "bg", title = "BG", action = { kind = "manual", text = "Wait." }, expect = "Done.",
        verify = { "assertions" }, auto = true, background = true,
        assertions = { { kind = "log", source = "debug", contains = "bg-hit" } } }
    local run, card = runPlan({ bg, manual("fg") })
    H.command(card.addNote):Click()
    typeNote(card, "draft")
    local initial = card.progress.label:GetText()
    kt("bg-hit")
    T.eq(ns.Card.AutoSettle(), nil, "no foreground result")
    T.eq(run.steps.bg.verdict, "pass")
    T.ok(card.progress.label:GetText() ~= initial, "visible progress increases")
    T.eq(card.title.text, "Step fg")
    T.eq(card.notes.Field("note").inputs.value:GetText(), "draft")
end)

test("hidden card polls until a background prerequisite loads", function()
    local loaded = false
    H.stub(ns.App.env, "IsAddOnLoaded", function(name) return name ~= "Optional" or loaded end)
    local bg = { id = "bg", title = "BG", action = { kind = "manual", text = "Wait." }, expect = "Done.", verify = { "assertions" },
        auto = true, background = true, requires = { "dep" },
        assertions = { { kind = "log", source = "debug", contains = "bg-hit", label = "BG hit" } } }
    local run, card = runPlan({ bg, manual("fg") }, { requirements = { dep = { text = "Load the addon.", probe = "addon-loaded", name = "Optional" } } })
    T.finally(function() st.timers = {}; card.ticking = false end)
    card.ticking = false; st.timers = {}; ns.Card.Show(); card:Hide()
    local function tick()
        local q = st.timers; st.timers = {}
        for _, fn in ipairs(q) do fn() end
    end
    tick()
    T.eq(#run.steps.bg.attempts, 0)
    T.ok(card.ticking, "poll while waiting for the dependency")
    loaded = true
    tick()
    kt("bg-hit"); tick(); tick()
    T.eq(run.steps.bg.verdict, "pass")
    T.eq(run.order[run.current], "fg")
    T.eq(card:IsShown(), false)
    T.eq(card.ticking, false)
end)

test("the checks list has a heading and no step shows a banner", function()
    local _, card = runPlan({ manual("a"), manual("b", { verify = { "player", "assertions" }, assertions = { { kind = "log", source = "debug", contains = "x", label = "X" } } }) })
    T.ok(not card.checksHead.shown, "a player step has no heading")
    T.eq(rawget(card, "banner"), nil, "no banner")
    ns.App.Verdict("pass"); ns.Card.Refresh()
    T.ok(card.checksHead.shown); T.eq(card.checksHead.text, "Automatic checks")
    T.ok(card.checks.text:find("X", 1, true))
end)

test("Setup folds to one line, opens by itself the first time and keeps the player's choice", function()
    local run, card = runPlan({ manual("a", { setup = "Stand at the Deadmines entrance. Open the question." }), manual("b", { setup = "Stand still." }) },
        { preamble = "Use a level 20 character." })
    T.ok(card.fold.shown); T.eq(card.fold.ctCommand.GetText(), "− Setup")
    T.ok(card.context.shown and card.context.text:find("Before you start: Use a level 20 character.", 1, true), "the preamble is inside the fold")
    H.command(card.fold):Click()
    T.ok(not card.context.shown, "closed by a click")
    T.eq(card.fold.ctCommand.GetText(), "+ Setup: Stand at the Deadmines entrance.")
    ns.App.db.ui.setupSeen.ids[run.runId .. "/a"] = true
    card.setupOpen = {} -- what a reload forgets
    ns.Card.Refresh()
    T.ok(not card.context.shown, "a step seen before in this run stays closed")
    ns.App.Verdict("pass"); ns.Card.Refresh()
    T.ok(card.context.shown and card.context.text == "Stand still.", "the next step opens the first time")
end)

test("the note is one Add note line until the player opens it", function()
    local _, card = runPlan({ manual("a"), manual("b") })
    T.ok(card.addNote.shown); T.ok(not card.note.shown)
    H.command(card.addNote):Click()
    T.ok(card.note.shown and card.noteActions.shown, "the box opens")
    typeNote(card, "slow"); ns.Card.Verdict("pass")
    T.ok(card.addNote.shown and not card.note.shown, "the next step starts closed again")
end)

test("after a reload the hint line says Reloaded", function()
    local run, card = runPlan({ manual("a"), manual("b") })
    run.steps.a.attempts[1].reloaded = true; ns.Card.Refresh()
    T.ok(card.hint.shown and card.hint.text:find("Reloaded.", 1, true), tostring(card.hint.text))
end)

test("an automatic result stays on screen and fades to the next step; a result press then judges nothing", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Open your bags." }, expect = "Bags open.",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "bags opened" } } }
    local run, card = runPlan({ auto, manual("b"), manual("c") })
    st.timers = {}
    kt("bags opened")
    T.ok(ns.Card.AutoSettle(), "recorded")
    T.eq(run.steps.a.verdict, "pass"); T.eq(select(3, ns.App.Current()).id, "b", "the run moved on")
    T.eq(card.title.text, "Auto", "the card still shows the recorded step")
    T.eq(card.result.text, "Passed"); T.eq(card.recorded.text, "Recorded by CheckThat")
    T.ok(not card.pass.shown and not card.redo.shown)
    T.eq(#run.steps.b.attempts, 0, "the next step has not opened: its time starts when it shows")
    T.eq(ns.Card.AutoSettle(), nil, "nothing settles during the pause")
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    ns.Card.KeyVerdict("pass")
    ns.Slash.Print = print0
    T.eq(run.steps.b.verdict, "pending", "a key press meant for the passed step does not judge the next one")
    T.eq(said[1], "The card now shows the next step. That press recorded no result.")
    T.eq(card.title.text, "Step b", "the press ended the pause")
    -- a second result held to its end by the timers, with the card fading
    local _, card2 = runPlan({ auto, manual("b") })
    st.timers = {}
    kt("bags opened"); ns.Card.AutoSettle()
    T.eq(card2.title.text, "Auto")
    local queued = st.timers; st.timers = {}
    for _, fn in ipairs(queued) do fn() end
    T.ok(#queued > 0, "the hold schedules a fade")
    T.eq(card2.title.text, "Step b", "the next step shows when the pause ends")
    T.eq(card2:GetAlpha(), 1, "at full opacity")
end)

test("the results window says the results include the character and realm (#250)", function()
    local run = startRun()
    local got
    H.stub(ns.Export, "Show", function(title, text, note) got = { title, note } end)
    ns.Card.ExportNow(run.runId)
    T.same(got, { "Results string", "The results include your character and realm name." })
end)
test("a step's cleanup shows on the next step until that one has a result (#247)", function()
    local run, card = runPlan({ manual("a", { cleanup = "Turn the addon on again." }), manual("b"), manual("c") })
    T.ok(not card.cleanup.shown, "nothing before a result")
    ns.Card.Verdict("fail")
    T.eq(card.title.text, "Step b")
    T.ok(card.cleanup.shown); T.eq(card.cleanup.text, "First, after the last step: Turn the addon on again.")
    T.eq(ns.App.db.ui.cleanup.step, "a", "saved, so a reload keeps it")
    ns.Card.Verdict("pass")
    T.eq(card.title.text, "Step c"); T.ok(not card.cleanup.shown, "gone once the next step has a result")
    T.eq(ns.App.db.ui.cleanup, nil)
end)
test("a held result shows the step's cleanup under it", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Open your bags." }, expect = "Bags open.",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "bags opened" } }, cleanup = "Close your bags." }
    local run, card = runPlan({ auto, manual("b") })
    st.timers = {}
    table.insert(_G.KeepThatDB.global.log, "bags opened")
    T.ok(ns.Card.AutoSettle(), "recorded")
    T.eq(card.result.text, "Passed")
    T.ok(card.cleanup.shown); T.eq(card.cleanup.text, "Then: Close your bags.")
end)
test("a collapsed or hidden card does not pause on an automatic result", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "went" } } }
    local _, card = runPlan({ auto, manual("b") })
    ns.addon.db.profile.card.collapsed = true; ns.Card.Refresh()
    kt("went"); T.ok(ns.Card.AutoSettle())
    ns.addon.db.profile.card.collapsed = false; ns.Card.Refresh()
    T.eq(card.title.text, "Step b")
end)

test("a step that does not apply says why, and a step passed at run start says so", function()
    local env = ns.App.env
    local real = env.UnitClass
    env.UnitClass = function() return "Hunter", "HUNTER" end
    _G.KeepThatDB = { global = { log = { "[kt] ready" } } }
    local ok, err = pcall(function()
        local asyncStep = { id = "v", title = "Ready", auto = true, async = true, action = { kind = "manual", text = "Wait." }, expect = "e",
            verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "ready" } } }
        local p = { kind = "plan", ct = 1, addon = "KeepThat", title = "Card", requirements = { caster = { text = "This step needs a Mage.", class = { "MAGE" }, unmet = "inapplicable" } },
            logs = { debug = { global = "KeepThatDB", path = "global.log", format = "strings" } },
            sections = { { id = "s", title = "S", steps = { asyncStep, manual("m", { requires = { "caster" } }), manual("n") } } } }
        ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
        assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
        local run = assert(ns.App.Start("KeepThat"))
        ns.Card.Show()
        local card = _G.CheckThatCard
        T.eq(card.title.text, "Step n", "the card passed over both")
        T.eq(run.steps.m.verdict, "inapplicable")
        H.command(card.prevBtn):Click()
        T.eq(card.status.message:GetText(), "Result · Does not apply: This step needs a Mage.")
        T.ok(not card.redo.shown, "no Redo: a rerun checks the step again")
        T.ok(card.progress.label:GetText():find("1 of 2 checked", 1, true), "progress leaves the step out: one of two steps resolved")
        H.command(card.prevBtn):Click()
        T.eq(card.status.message:GetText(), "Result · Recorded: Pass (checked by CheckThat when the run started)")
    end)
    env.UnitClass = real
    assert(ok, err)
end)

test("the title uses the card's title font, or the stock large font without CreateFont", function()
    local card = _G.CheckThatCard
    T.eq(card.titleFont, "CheckThatCardTitle")
    H.stub(_G, "CreateFont", nil)
    T.eq(ns.Card.TitleFont(), "GameFontHighlightLarge")
end)

test("an automatic unverified result does not pause the card: the step stays open for the player", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, timeout = 5, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "never" } } }
    local run, card = runPlan({ auto, manual("b") })
    local real = ns.App.env.time
    ns.App.env.time = function() return (real and real() or 0) + 100 end
    local a = ns.Card.AutoSettle()
    ns.App.env.time = real
    T.eq(a.verdict, "unverified"); T.eq(select(3, ns.App.Current()).id, "a")
    T.ok(card.pass.shown, "the result buttons stay: no pause")
    ns.Card.KeyVerdict("skip")
    T.eq(run.steps.a.verdict, "skip", "the player's press counts")
end)

test("ending the run during the pause shows the results at once, and a key with the game UI hidden leaves the pause alone", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "went" } } }
    local run, card = runPlan({ auto, manual("b") })
    st.timers = {}
    kt("went"); T.ok(ns.Card.AutoSettle()); T.eq(card.title.text, "Auto")
    card.IsVisible = function() return false end
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    ns.Card.KeyVerdict("pass")
    ns.Slash.Print = print0; card.IsVisible = nil
    T.eq(said[1], "Open the checklist and show a step to record a result with a key.")
    ns.Card.Refresh(); T.eq(card.title.text, "Auto", "still paused")
    ns.App.End(run.runId); ns.Card.Refresh()
    T.eq(card.title.text, "Run ended")
    st.timers = {}
end)

test("a hidden card does not pause on an automatic result", function()
    pausing()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "went" } } }
    local _, card = runPlan({ auto, manual("b") })
    card:Hide()
    kt("went"); T.ok(ns.Card.AutoSettle())
    ns.Card.Show()
    T.eq(card.title.text, "Step b")
end)

test("an auto step settles after /ct pass with the card closed on the manual step before it (#345)", function()
    local auto = { id = "b", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "went" } } }
    local run, card = runPlan({ manual("a"), auto, manual("c") })
    T.finally(function() st.timers = {} end)
    local function rounds(n) for _ = 1, n do local q = st.timers; st.timers = {}; for _, fn in ipairs(q) do fn() end end end
    card.ticking = false; st.timers = {}; ns.Card.Show() -- earlier tests drop queued timers: start the loop afresh
    card:Hide(); rounds(2)
    T.eq(card.ticking, false, "the loop stopped: the card is closed on a manual step")
    _G.SlashCmdList["ACECONSOLE_CT"]("pass")
    T.eq(select(3, ns.App.Current()).id, "b")
    kt("went"); rounds(2)
    T.eq(run.steps.b.verdict, "pass", "the step settles with the card still closed")
    T.eq(select(3, ns.App.Current()).id, "c"); T.ok(not card:IsShown())
    rounds(2); T.eq(card.ticking, false, "the loop stops again on the manual step")
end)

test("an auto step still times out after /ct pass with the card closed on the manual step before it (#345)", function()
    local auto = { id = "b", title = "Auto", auto = true, timeout = 5, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "never" } } }
    local run, card = runPlan({ manual("a"), auto, manual("c") })
    local real = ns.App.env.time
    T.finally(function() ns.App.env.time = real; st.timers = {} end)
    local function rounds(n) for _ = 1, n do local q = st.timers; st.timers = {}; for _, fn in ipairs(q) do fn() end end end
    card.ticking = false; st.timers = {}; ns.Card.Show()
    card:Hide(); rounds(2)
    T.eq(card.ticking, false, "the loop stopped: the card is closed on a manual step")
    _G.SlashCmdList["ACECONSOLE_CT"]("pass")
    ns.App.env.time = function() return (real and real() or 0) + 100 end
    rounds(1)
    T.eq(run.steps.b.verdict, "unverified", "the timeout records the result with the card still closed")
end)

test("a result the player records pauses the card too: one result word, who recorded it, the note, and nothing else", function()
    pausing()
    local cues = {}
    H.stub(ns.Sound, "Cue", function(name) cues[#cues + 1] = name end)
    H.stub(ns.addon.db.profile, "debug", true)
    local run, card = runPlan({ manual("a", { action = { kind = "manual", text = { "Walk in.", "Walk out." } } }), manual("b") })
    H.command(card.addNote):Click(); typeNote(card, "slow door")
    ns.Card.Verdict("fail")
    T.eq(run.steps.a.verdict, "fail"); T.eq(select(3, ns.App.Current()).id, "b", "the run moved on")
    T.eq(card.title.text, "Step a", "the card still shows the recorded step")
    T.eq(card.result.text, "Failed"); T.ok(card.result.shown)
    T.eq(card.recorded.text, "Recorded by you  -  slow door")
    T.ok(not card.rows[2].label.shown and not card.rows[3].label.shown, "no Do and no Expect while it holds")
    T.ok(not card.acts[1].box.shown, "no checkboxes while it holds")
    T.ok(not card.pass.shown and not card.redo.shown and not card.addNote.shown)
    T.same(cues, { "tick" }, "one sound for the result")
    local lines = {}
    for _, e in ipairs(ns.Log.Entries()) do lines[#lines + 1] = e.msg end
    T.ok(table.concat(lines, "\n"):find("card holds a for 3 s", 1, true))
    ns.Card.Verdict("pass") -- a double press
    T.eq(run.steps.b.verdict, "pending", "a second press never judges the next step")
    T.eq(card.title.text, "Step b")
    T.ok(not card.result.shown, "the result word goes with the pause")
end)

test("each result word has its own color, and an automatic result plays its own sound", function()
    pausing()
    local cues = {}
    H.stub(ns.Sound, "Cue", function(name) cues[#cues + 1] = name end)
    local _, card = runPlan({ manual("a"), manual("b"), manual("c"), manual("d"), manual("e") })
    local seen = {}
    for _, v in ipairs({ "pass", "partial", "fail", "skip" }) do
        ns.Card.Verdict(v)
        seen[#seen + 1] = card.result.text
        local r,g,b = card.result:GetTextColor()
        seen[#seen + 1] = ("%.2g,%.2g,%.2g"):format(r,g,b)
        ns.Card.EndHold(); ns.Card.Refresh()
    end
    T.same(seen, { "Passed", "0.6,1,0.6", "Partial", "1,0.67,0", "Failed", "1,0.4,0.4", "Skipped", "0.67,0.67,0.67" })
    local auto = { id = "x", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "went" } } }
    runPlan({ auto, manual("y") })
    cues = {}
    kt("went"); T.ok(ns.Card.AutoSettle())
    T.same(cues, { "chime-up" })
end)

local function autoStep(id, text)
    return { id = id, title = "Step " .. id, auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e", verify = { "assertions" },
        assertions = { { kind = "log", source = "debug", contains = text } } }
end
test("a plan's resultPause shortens the pause after an automatic result, and the player's press keeps the full one", function()
    pausing()
    local cues, waits = {}, {}
    H.stub(ns.Sound, "Cue", function(name) cues[#cues + 1] = name end)
    local after = ns.Adapter.After
    H.stub(ns.Adapter, "After", function(sec, fn) waits[#waits + 1] = sec; return after(sec, fn) end)
    local steps = function() return { autoStep("a", "went"), manual("b"), manual("c") } end
    local _, card = runPlan(steps(), { resultPause = 0 })
    kt("went"); T.ok(ns.Card.AutoSettle())
    T.eq(card.title.text, "Step b", "the next step shows at once"); T.ok(not card.result.shown)
    T.same(cues, {}, "no chime for each quick pass")
    ns.Card.Verdict("pass")
    T.eq(card.title.text, "Step b", "the player's own result stays on screen"); T.same(cues, { "tick" })
    ns.Card.Verdict("pass"); T.eq(select(3, ns.App.Current()).id, "c", "a double press still judges nothing")
    _, card = runPlan(steps(), { resultPause = 1 })
    waits = {}; kt("went"); T.ok(ns.Card.AutoSettle())
    T.eq(card.result.text, "Passed"); T.eq(waits[1], 1); T.same(cues, { "tick", "chime-up" })
    _, card = runPlan(steps())
    waits = {}; kt("went"); T.ok(ns.Card.AutoSettle()); T.eq(waits[1], 3, "without the key the pause stays")
end)
test("a plan with a short pause looks at its auto steps more often", function()
    pausing()
    local waits = {}
    H.stub(ns.Adapter, "After", function(sec) waits[#waits + 1] = sec; return true end)
    local function rate(steps, extra)
        local _, card = runPlan(steps, extra)
        waits = {}; card.ticking = false; ns.Card.Refresh(); return waits[#waits]
    end
    T.eq(rate({ autoStep("a", "went"), manual("b") }, { resultPause = 0 }), 0.1)
    T.eq(rate({ autoStep("a", "went"), manual("b") }), 0.5)
    T.eq(rate({ autoStep("a", "went"), manual("b") }, { resultPause = 2 }), 0.5)
end)

test("the last step pauses on its result, then shows Run complete; an unverified press does not pause", function()
    pausing()
    local run, card = runPlan({ manual("a"), manual("b", { verify = { "player", "assertions" }, assertions = { { kind = "log", source = "debug", contains = "never" } } }) })
    ns.Card.Verdict("pass"); ns.Card.EndHold(); ns.Card.Refresh()
    ns.Card.Verdict("pass")
    T.eq(run.steps.b.verdict, "unverified")
    T.ok(card.pass.shown and not card.result.shown, "the step stays open: no pause")
    ns.Card.Verdict("skip")
    T.eq(card.title.text, "Step b"); T.eq(card.result.text, "Skipped")
    local queued = st.timers; st.timers = {}
    for _, fn in ipairs(queued) do fn() end
    T.eq(card.title.text, "Run complete", "the results show when the pause ends")
end)

test("the title font is the large font two points larger with an outline when the client has CreateFont", function()
    local set
    local obj = { CopyFontObject = function() end, SetFont = function(_, path, size, flags) set = { path, size, flags } end }
    H.stub(_G, "CheckThatCardTitle", nil)
    H.stub(_G, "CreateFont", function(name) _G[name] = obj; return obj end)
    H.stub(_G, "GameFontHighlightLarge", { GetFont = function() return "Fonts\\FRIZQT__.TTF", 16 end })
    T.finally(function() _G.CheckThatCardTitle = nil end)
    T.eq(ns.Card.TitleFont(), "CheckThatCardTitle")
    T.same(set, { "Fonts\\FRIZQT__.TTF", 18, "OUTLINE" })
    _G.CreateFont = function() error("refused") end; _G.CheckThatCardTitle = nil
    T.eq(ns.Card.TitleFont(), "GameFontHighlightLarge", "a refusal keeps the stock font")
end)

test("each result button explains its result on hover and hides the tooltip on leave", function()
    local run, plan, card = startRun()
    local shown
    H.stub(_G, "GameTooltip", { IsOwned = function() return true end, SetOwner = function() end, SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end })
    local want = { pass = "The step worked as expected.", partial = "The step mostly worked, with a small problem.",
        fail = "The step did not work as expected.", skip = "You cannot test this step now." }
    for k, text in pairs(want) do
        T.eq(card[k].ctCommand.GetText(), ({ pass = "Pass", partial = "Partial", fail = "Fail", skip = "Skip" })[k], "the label stays short")
        local button = H.command(card[k])
        button:GetScript("OnEnter")(button); T.eq(shown, text, k)
        button:GetScript("OnLeave")(button); T.eq(shown, nil, k .. " tooltip hides")
    end
end)

test("an unverified reason reads in the player's words, and a debug hint names the addon under test", function()
    local W = ns.Card.Why
    T.eq(W("no new log lines (is debug on?)", "KeepThat"), "no new log lines from KeepThat; check that its debug log is on")
    T.eq(W("log not readable (is debug on and the addon loaded?)", "Keep|That"),
        "the log of Keep||That cannot be read; check that it is loaded and its debug log is on", "a bar is doubled")
    T.eq(W("no matching log line", "KeepThat"), "no matching log line")
    T.eq(W("no matching fact", "KeepThat"), "the addon reported no matching fact")
    T.eq(W(ns.Evidence.TOO_LONG, "KeepThat"), "a log line took too long to check")
    T.eq(W(ns.Evidence.PENDING, "KeepThat"), "CheckThat is still checking the log")
    T.eq(W("log position missing (the step opened without it)", "KeepThat"), "the step opened without a place in the log")
    T.eq(W("log was not readable when the step opened", "KeepThat"), "the log could not be read when the step opened")
    T.eq(W("log rolled over; a count cannot be shown", "KeepThat"), "the log rolled over")
    T.eq(W("sequence stopped at item 3", "KeepThat"), "line 3 of the sequence did not appear")
    T.eq(W("1 matched, 2 needed", "KeepThat"), "1 of 2 matching lines appeared")
    T.eq(W(ns.Evidence.NoValue("runid"), "KeepThat"), "no earlier step captured {runid}")
    T.eq(W("pattern is not valid; it was not run", "KeepThat"), "the plan has a pattern that CheckThat cannot run")
    T.eq(W("something new", "KeepThat"), "check /ct log for details", "an unknown reason points to /ct log")
end)

test("the ended screen's second button says Start screen, and its text leads with /reload", function()
    local run, plan, card = startRun()
    ns.App.End(run.runId); ns.Card.Refresh()
    T.eq(card.mainBtn.ctCommand.GetText(), "Start screen")
    T.ok(card.context.text:find("^Type /reload or log out to save this run%. Select Export results to copy a results string to share%."), card.context.text)
end)

test("an absence check says it is checked when the step gets its result", function()
    local text = ns.Card.ChecksText({ { assertion = { kind = "log" }, label = "No error line", state = "later" } }, false)
    T.ok(text:find("No error line  (checked when the step gets its result)", 1, true), text)
end)

test("the start screen puts what the plan reads and what it runs on separate lines", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(2)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil
    H.stub(ns.App, "ReadsNote", function() return "Reads: KeepThatDB. A results string can include what they hold." end)
    H.stub(ns.App, "CommandsNote", function() return "Run buttons: /kt." end)
    ns.Card.Show(); ns.Card.Refresh()
    T.eq(_G.CheckThatCard.reads.text, "Reads: KeepThatDB. A results string can include what they hold.\nRun buttons: /kt.")
end)

test("the import box hint names the Choose a plan list", function()
    local hint
    H.stub(ns.Export, "Prompt", function(_, _, _, _, h) hint = h end)
    ns.Card.ImportPrompt()
    T.eq(hint, "Paste a plan string that starts with !CT1!, or select one in Choose a plan.")
end)

test("the macro message says how to find the macro", function()
    local said = {}
    H.stub(ns.Slash, "Print", function(m) said[#said + 1] = m end)
    startRun(); ns.Card.MakeMacro()
    T.ok(said[#said] and said[#said]:find("^Macro .+ is ready%. Type /macro, drag it to an action bar, and click it%.$"), tostring(said[#said]))
end)

test("a tracker error cannot stop background polling", function()
    local _, card = runPlan({ manual("fg") })
    T.finally(function() st.timers = {}; card.ticking = false end)
    card.ticking = false; st.timers = {}; ns.Card.Show()
    H.stub(ns.App, "AutoSettle", function() return nil, nil, true end)
    H.stub(ns.Tracker, "Refresh", function() error("tracker display failed") end)
    local q = st.timers; st.timers = {}
    for _, fn in ipairs(q) do fn() end
    T.ok(#st.timers > 0, "another tick is scheduled")
end)

test("a live-check error or refused timer never stops automatic checks permanently", function()
    local auto = { id = "a", title = "Auto", auto = true, action = { kind = "wait-event", text = "Go." }, expect = "e",
        verify = { "assertions" }, assertions = { { kind = "log", source = "debug", contains = "done" } } }
    local run, card = runPlan({ auto, manual("b") })
    st.timers = {}; card.ticking = false
    ns.Card.Show()
    -- 1. If UpdateChecks throws, tick catches it and still reschedules so AutoSettle keeps working.
    local failOnce = true
    local realUpdate = ns.Card.UpdateChecks
    H.stub(ns.Card, "UpdateChecks", function()
        if failOnce then failOnce = false; error("boom") end
        return realUpdate()
    end)
    local q1 = st.timers; st.timers = {}
    T.ok(#q1 > 0, "tick scheduled")
    for _, fn in ipairs(q1) do fn() end
    T.ok(#st.timers > 0, "tick rescheduled after UpdateChecks error")
    kt("done")
    local q2 = st.timers; st.timers = {}
    for _, fn in ipairs(q2) do fn() end
    T.eq(run.steps.a.verdict, "pass", "AutoSettle still ran after UpdateChecks error")
    -- 2. If Adapter.After refuses to schedule, card.ticking resets to false so a later Refresh restarts it.
    local _, card2 = runPlan({ auto, manual("b") })
    st.timers = {}
    card2.ticking = false
    local realAfter = ns.Adapter.After
    H.stub(ns.Adapter, "After", function() return false end)
    ns.Card.Refresh()
    T.eq(card2.ticking, false, "refused timer leaves ticking false")
    ns.Adapter.After = realAfter
    ns.Card.Refresh()
    T.eq(card2.ticking, true, "later Refresh restarts ticking")
    T.ok(#st.timers > 0, "timer is scheduled once After succeeds")
end)

finish()
