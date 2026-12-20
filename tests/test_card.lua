local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- The card's layout and menu, driven through the real addon against the stub client.
local st = H.stubClient()
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
-- Exercise the native fallback, including template failures and StaticPopup.
-- tests/test_card_ltt.lua drives the active provider on both clients.
ns.LTTProvider = function() end
CheckThatDB = nil
ns.addon:OnInitialize(); ns.addon:OnEnable()
ns.Card.HOLD = 0 -- most tests press results back to back; the pause tests turn it on (pausing)

local LONG = "An extremely long title that cannot possibly fit inside the minimized card without being cut"

-- Imports the sample plan and starts a run; titles are then replaced in the stored plan.
local function startRun(title)
    local f = io.open("build/keepthat.ct"); local s = f:read("*a"); f:close()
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
    T.eq(card.title.calls.SetWidth[1], 256, "collapsed width")
    T.eq(card.title.calls.SetMaxLines[1], 1, "collapsed: one line")
    T.eq(card.title.calls.SetWordWrap[1], false, "collapsed: no wrap, so the game cuts it with an ellipsis")
    collapse(false)
    T.eq(card.title.calls.SetWidth[1], 356, "expanded width")
    T.eq(card.title.calls.SetMaxLines[1], 2, "expanded: two lines")
    T.eq(card.title.calls.SetWordWrap[1], true)
end)

test("the collapsed card shows the full step title on hover", function()
    local run, plan, card = startRun()
    plan.sections[1].steps[1].title = LONG
    local shown
    _G.GameTooltip = { SetOwner = function() end, SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end }
    collapse(true)
    T.ok(card.titleHit.shown, "hover area over the title")
    card.titleHit.scripts.OnEnter(card.titleHit)
    T.eq(shown, LONG)
    card.titleHit.scripts.OnLeave(card.titleHit)
    T.eq(shown, nil, "tooltip hides")
    collapse(false)
    T.ok(not card.titleHit.shown, "no hover area in the expanded card")
    _G.GameTooltip = nil
end)

test("the header shows no step counter: the count under the category bar is the only one", function()
    local run, plan, card = startRun()
    T.eq(rawget(card, "step"), nil, "no counter in the header")
    collapse(true); T.eq(rawget(card, "step"), nil, "none when collapsed")
    collapse(false)
end)

local function menuApi()
    local made = {}
    _G.MenuUtil = { CreateContextMenu = function(owner, gen)
        made.items = {}
        gen(owner, { CreateButton = function(_, text, fn) made.items[#made.items + 1] = { text, fn } end })
    end }
    return made
end

test("the card menu control shows while a run is active and says Menu with an arrow, so Run names only the step button", function()
    local run, plan, card = startRun()
    T.ok(card.headBtn.shown and card.headBtn.label.text == "Menu", "a visible Menu control")
    T.ok(card.headBtn.arrow and card.headBtn.calls.SetHighlightTexture, "dropdown arrow and hover highlight")
    T.eq(card.head.text, "CheckThat", "the label is no longer a heading that hides the menu")
    local c = card.headBtn.calls.SetPoint
    T.ok(c[1] == "LEFT" and c[2] == card.head, "centered on the title line, not at a fixed offset")
    ns.App.End(run.runId); ns.Card.Refresh()
    T.ok(not card.headBtn.shown, "no menu on an ended run")
end)

test("the card menu lists Import, Settings, End run and Clear plan in that order", function()
    local run, plan, card = startRun()
    local made = menuApi()
    card.headBtn.scripts.OnClick(card.headBtn)
    local names = {}
    for i, item in ipairs(made.items) do names[i] = item[1] end
    T.same(names, { "Import...", "Settings", "End run...", "Clear plan..." })
    _G.MenuUtil = nil
end)

test("Settings in the card menu opens Home and preserves a run in progress", function()
    local run, plan, card = startRun()
    local first = run.order[run.current]
    ns.App.Verdict("skip"); ns.Card.Refresh()
    local current = run.current
    T.ok(run.order[current] ~= first)
    local made, dialog = menuApi(), LibStub("AceConfigDialog-3.0")
    T.finally(function() _G.MenuUtil = nil end)
    local opened, selected
    H.stub(dialog, "Open", function(_, app) opened = app end)
    H.stub(dialog, "SelectGroup", function(_, app, page) selected = { app, page } end)
    card.headBtn.scripts.OnClick(card.headBtn)
    T.eq(made.items[2][1], "Settings")
    made.items[2][2](card.headBtn)
    T.eq(opened, "CheckThat")
    T.same(selected, { "CheckThat", "home" })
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
    card.headBtn.scripts.OnClick(card.headBtn)
    made.items[1][2]()
    ns.Export.Prompt = prompt; _G.MenuUtil = nil
    T.eq(opened, "Import a plan", "the import box opened")
    T.eq(run.endedAt, nil, "the run is unchanged")
end)

test("Clear plan asks first, naming the plan, then ends the run and forgets the plan", function()
    do local d = LibStub("AceConfigDialog-3.0"); d.frame.apps = {}; d.frame.closing = {} end -- the stub client has no settings window
    local run, plan, card = startRun("50% Plan")
    local made = menuApi()
    card.headBtn.scripts.OnClick(card.headBtn)
    st.popup = nil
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
    _G.MenuUtil = nil
end)

test("Clear plan with no dialog changes nothing", function()
    local run, plan, card = startRun()
    local popups = _G.StaticPopup_Show
    _G.StaticPopup_Show = nil
    ns.Card.ConfirmClear()
    _G.StaticPopup_Show = popups
    T.eq(run.endedAt, nil); T.ok(ns.App.db.plans.KeepThat)
end)

local function importAgain() local f = io.open("build/keepthat.ct"); local s = f:read("*a"); f:close(); return assert(ns.App.ImportPlan(s)) end

test("the start screen stays full width and keeps its text inside, even over a collapsed run", function()
    local run, plan, card = startRun()
    collapse(true)
    T.eq(card.calls.SetWidth[1], 280, "a collapsed run is narrow")
    importAgain() -- a new plan takes focus: the start screen shows
    ns.Card.Refresh()
    T.eq(card.calls.SetWidth[1], 380, "the start screen is full width")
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
    T.eq(card.context.text, ("%d steps. Ready to test. Select Start run."):format(n), "count, status and instruction under it")
    T.eq(card.title.calls.SetMaxLines[#card.title.calls.SetMaxLines], 2, "two lines at most")
    local shown
    _G.GameTooltip = { SetOwner = function() end, SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end }
    T.ok(card.titleHit.shown, "hover area over the heading")
    card.titleHit.scripts.OnEnter(card.titleHit)
    T.eq(shown, rec.plan.title, "tooltip shows the full title")
    _G.GameTooltip = nil
    for i = #rec.plan.sections, 2, -1 do table.remove(rec.plan.sections, i) end
    rec.plan.sections[1].steps = { rec.plan.sections[1].steps[1] }
    ns.Card.Refresh()
    T.eq(card.context.text, "1 step. Ready to test. Select Start run.", "one step is singular")
    ns.App.db.currentByChar = {}; ns.App.db.plans = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.lastImport = nil
    ns.Card.Refresh()
    T.eq(card.title.text, "No plan yet", "no plan: heading")
    T.eq(card.context.text, "Select Import a plan to try the built-in self-test or paste a plan string.", "no plan: body")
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
    do local d = LibStub("AceConfigDialog-3.0"); d.frame.apps = {}; d.frame.closing = {} end
    assert(ns.App.ClearPlan(run2.runId)); ns.Card.Refresh()
    T.ok(card.exportBtn.shown, "Export results stays first")
    T.ok(card.importAgain.shown and not card.mainBtn.shown, "plan cleared: Import a plan instead of Start screen")
    local c = card.importAgain.calls.SetPoint
    T.ok(c[1] == "LEFT" and c[2] == card.exportBtn, "it sits right of Export results")
    local opened
    local prompt = ns.Export.Prompt
    ns.Export.Prompt = function(title) opened = title end
    card.importAgain.scripts.OnClick()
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
    T.ok(not card.hint.shown or not card.hint.text:find(hint, 1, true), "ordinary step has no screenshot hint")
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
local function color(tex) local c = tex.calls.SetColorTexture; return { c[1], c[2], c[3] } end
local function shownParts(seg) local n = 0; for _, t in ipairs(seg.parts) do if t.shown then n = n + 1 end end; return n end
local function verdict(run, id, v)
    local _, ctx = ns.App.Current()
    ns.Run.Begin(run, ctx, id); ns.Run.Verdict(run, ctx, id, v); ns.Card.Refresh()
end

test("the tracker layout: none for one category, segments for two to eight, one bar beyond", function()
    local function rows(n, picked)
        local out = {}
        for i = 1, n do out[i] = { id = "c" .. i, title = "C" .. i, state = "grey", picked = picked ~= false and true,
            counts = { resolved = 0, total = 2, open = 2, pass = 0, fail = 0 } } end
        return out
    end
    T.eq(ns.Card.Tracker(rows(1), "grey", { total = 2, resolved = 0 }, 356), nil)
    local two = ns.Card.Tracker(rows(2), "grey", { total = 4, resolved = 0 }, 356)
    T.eq(two.mode, "segments"); T.eq(#two.segs, 2); T.eq(two.segs[1].w, 177); T.eq(two.segs[2].x, 179)
    local eight = ns.Card.Tracker(rows(8), "grey", { total = 16, resolved = 0 }, 356)
    T.eq(#eight.segs, 8)
    local last = eight.segs[8]
    T.ok(last.x + last.w <= 356, "the last segment stays inside the card")
    local nine = ns.Card.Tracker(rows(9), "red", { total = 18, resolved = 9 }, 356)
    T.eq(nine.mode, "bar"); T.eq(nine.state, "red")
    local nr = rows(9); for _, x in ipairs(nr) do x.counts.pass = 1; x.counts.fail = 1 end
    local split = ns.Card.Tracker(nr, "red", { total = 18, pass = 9, fail = 9, resolved = 18, open = 0 }, 356)
    T.eq(#split.parts, 2); T.eq(split.parts[1].state, "green"); T.eq(split.parts[1].w, 178); T.eq(split.parts[2].state, "red"); T.eq(split.parts[2].x, 178)
    local r = rows(3); r[2].picked = false; r[2].state = "off"; r[2].counts = { resolved = 0, total = 0, open = 0, pass = 0, fail = 0 }
    local segs = ns.Card.Tracker(r, "grey", { total = 4, resolved = 0 }, 356).segs
    T.eq(#segs, 3, "an unpicked category keeps its place"); T.eq(#segs[2].parts, 0)
end)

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

test("the card shows one segment per category, colored by state, with the caption", function()
    local run, card = startCats(3)
    local shown = 0
    for _, s in ipairs(card.segs) do if s.back.shown then shown = shown + 1 end end
    T.eq(shown, 3); T.ok(card.segs[1].back.shown and card.segs[3].back.shown)
    T.eq(card.barBack.shown, false, "the plain bar gives way to the segments")
    T.eq(card.caption.text, "untested · 0 of 6 passed"); T.ok(card.catBtn.shown)
    T.eq(shownParts(card.segs[1]), 0, "nothing colored at zero progress")
    verdict(run, "s1a", "pass")
    T.eq(shownParts(card.segs[1]), 1); T.eq(color(card.segs[1].parts[1])[2], 0.8, "the passed half is green")
    T.eq(card.segs[1].parts[1].calls.SetSize[1], 59, "half of the 117 unit segment")
    verdict(run, "s1b", "pass")
    T.eq(card.segs[1].parts[1].calls.SetSize[1], 117, "all passed: the whole segment")
    verdict(run, "s2a", "fail"); verdict(run, "s2b", "pass")
    T.eq(shownParts(card.segs[2]), 2, "one failed and one passed: two colors in one segment")
    T.eq(color(card.segs[2].parts[1])[2], 0.8, "green first"); T.eq(color(card.segs[2].parts[2])[1], 0.9, "red last")
    T.eq(card.caption.text, "1 failed · 3 of 6 passed")
    T.eq(card.segs[2].hit.tip, "Cat 2 (c2): failed, 1 passed, 1 failed, 0 open", "the tooltip says it in words")
end)

test("yellow shows a partial step, and blue stays for steps not yet tested", function()
    local run, card = startCats(3)
    verdict(run, "s1a", "partial")
    T.eq(color(card.segs[1].parts[1])[1], 1); T.eq(color(card.segs[1].parts[1])[2], 0.82, "yellow: a partial result")
    T.eq(card.caption.text, "1 partial · 0 of 6 passed")
    verdict(run, "s2a", "pass")
    T.eq(color(card.segs[2].parts[1])[2], 0.8, "green for the passed step"); T.eq(card.segs[2].back.calls.SetColorTexture[3], 0.3, "the track behind stays dim blue: a step is untested")
    verdict(run, "s3a", "skip"); verdict(run, "s3b", "skip")
    T.eq(shownParts(card.segs[3]), 0, "only skips: nothing colored")
end)

test("the content moves down by the caption row only when the tracker shows", function()
    local run, card = startCats(3)
    local with = card.title.calls.SetPoint
    local run2, card2 = startCats(1)
    local without = card2.title.calls.SetPoint
    T.eq(with[5] - without[5], -12, "the title sits 12 lower (SetPoint takes the negative y)")
end)

test("one category keeps the plain bar and no caption", function()
    local run, card = startCats(1)
    T.eq(card.barBack.shown, true); T.eq(card.caption.shown, false); T.eq(card.catBtn.shown, false)
    for _, s in ipairs(card.segs) do T.eq(s.back.shown, false) end
end)

test("more than eight categories show one bar colored by the overall state", function()
    local run, card = startCats(9)
    T.eq(card.barBack.shown, true)
    for _, s in ipairs(card.segs) do T.eq(s.back.shown, false) end
    verdict(run, "s1a", "fail"); verdict(run, "s2a", "pass")
    T.eq(color(card.barParts[1])[2], 0.8, "green for the passed step"); T.eq(color(card.barParts[2])[1], 0.9, "red for the failed one")
    T.ok(card.caption.text:find("1 failed", 1, true))
end)

test("nothing of the tracker is drawn at zero text opacity", function()
    local run, card = startCats(3)
    ns.addon.db.profile.card.textOpacity = 0
    ns.Card.Refresh()
    T.eq(card.segs[1].back.shown, false); T.eq(shownParts(card.segs[1]), 0)
    ns.addon.db.profile.card.textOpacity = 100
end)

test("the collapsed card keeps the caption and the title moves down with it", function()
    local run, card = startCats(3)
    collapse(true)
    T.eq(card.caption.shown, true); T.eq(card.catBtn.shown, false, "the Categories list is in the full card")
    collapse(false)
end)

local function captureMenu()
    local got = {}
    _G.MenuUtil = { CreateContextMenu = function(owner, gen)
        local root = { CreateButton = function(_, label, fn) got[#got + 1] = { label, fn } end }
        gen(owner, root)
    end }
    return got
end
test("the Categories control opens the Categories window and closes it again", function()
    local run, card = startCats(3)
    card.catBtn.scripts.OnClick(card.catBtn)
    T.eq(_G.CheckThatCategories:IsShown(), true)
    card.catBtn.scripts.OnClick(card.catBtn)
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
    _G.StaticPopup_Show = function() end
    ns.Card.ConfirmRerun("c1", 1, "Cat 1")
    dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    T.ok(dialog.text:find("Rerun Cat 1? This reopens 1 completed step. Earlier", 1, true), dialog.text)
    T.eq(run.steps.s1a.verdict, "pass", "asking changes nothing")
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    dialog.OnAccept()
    T.eq(run.steps.s1a.verdict, "pending"); T.eq(said[1], "Reopened 1 step in Cat 1.")
    verdict(run, "s1a", "pass"); verdict(run, "s1b", "pass")
    ns.Card.ConfirmRerun("c1", 2, "Cat 1")
    T.ok(_G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM.text:find("reopens 2 completed steps", 1, true))
    _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM.OnAccept()
    T.eq(said[2], "Reopened 2 steps in Cat 1."); ns.Slash.Print = print0
end)
test("rerun confirmation rejects changed IDs, verdicts and attempts even at the same count", function()
    _G.StaticPopup_Show = function() end
    local run = startCats(2)
    verdict(run, "s1a", "fail")
    ns.Card.AskRerun("failed")
    local dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    ns.App.Rerun("failed")
    verdict(run, "s1b", "fail")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "fail", "replacement failed ID must stay")
    ns.Card.AskRerun("c1")
    dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    ns.Run.ResetRecord(run.steps.s1b, "skip")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "changed verdict must stay")
    ns.Card.AskRerun("c1")
    dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    ns.App.Rerun("c1")
    verdict(run, "s1b", "skip")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "new attempt with the same verdict must stay")
    ns.Card.AskRerun("c1")
    dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    local _, ctx = ns.App.Current()
    ns.Run.Begin(run, ctx, "s1a")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "skip", "new pending attempt must not be discarded")
    T.ok(run.steps.s1a.attempts[#run.steps.s1a.attempts])
    ns.Card.AskRerun("c1")
    dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    verdict(run, "s2a", "pass")
    dialog.OnAccept()
    T.eq(run.steps.s1b.verdict, "pending", "unrelated category changes allow confirmed scope")
    T.eq(run.steps.s2a.verdict, "pass")
end)
test("the Reopened chat line escapes a colored category title once (#349)", function()
    local run = startCats(2)
    verdict(run, "s1a", "pass")
    _G.StaticPopup_Show = function() end
    local title = "|cffffd100Cat 1|r" -- as App.RerunCount returns it
    ns.Card.ConfirmRerun("c1", 1, title)
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    T.finally(function() ns.Slash.Print = print0 end)
    _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM.OnAccept()
    T.eq(said[1], "Reopened 1 step in |cffffd100Cat 1|r.")
    T.ok(_G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM.text:find("||cffffd100Cat 1||r", 1, true))
end)
test("rerun failed asks about the failed steps and says nothing when none failed", function()
    local run = startCats(2)
    local said = {}
    local print0 = ns.Slash.Print; ns.Slash.Print = function(m) said[#said + 1] = m end
    _G.StaticPopup_Show = function() end
    ns.Card.AskRerun("failed"); T.eq(said[1], "No step has failed or is unverified.")
    verdict(run, "s1a", "fail")
    ns.Card.AskRerun("failed")
    local dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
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
    card.picks[2].check.GetChecked = function() return false end
    card.picks[2].check.scripts.OnClick(card.picks[2].check)
    T.eq(ns.App.db.ui.cleared.KeepThat.c2, true)
    card.start.scripts.OnClick(card.start)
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
    T.eq(card.start.calls.SetEnabled[1], false); T.eq(card.pickNote.text, "Select at least one category.")
    ns.App.db.ui.cleared = nil
end)

test("a rerun question belongs to the run it was asked in", function()
    local run, card = startCats(2)
    verdict(run, "s1a", "pass")
    _G.StaticPopup_Show = function() end
    ns.Card.ConfirmRerun("c1", 1, "Cat 1")
    local dialog = _G.StaticPopupDialogs.WOWCHECKTHAT_CONFIRM
    local other = startCats(2)                      -- another run takes the card
    dialog.OnAccept()
    T.eq(run.steps.s1a.verdict, "pass", "nothing was reopened in the first run")
    T.eq(other.steps.s1a.verdict, "pending", "or in the second")
end)

test("the opacity setting reaches the overall bar and hides the tracker at zero at once", function()
    local run, card = startCats(9)
    T.eq(card.barBack.shown, true)
    ns.addon.db.profile.card.textOpacity = 0
    ns.Card.ApplyAppearance()
    T.eq(card.barBack.shown, false, "no redraw call from the test: the setting path alone hides it")
    ns.addon.db.profile.card.textOpacity = 50
    ns.Card.ApplyAppearance()
    T.eq(card.barBack.shown, true); T.eq(card.barBack.calls.SetAlpha[1], 0.5)
    ns.addon.db.profile.card.textOpacity = 100
    ns.Card.ApplyAppearance()
end)

test("the opacity settings reach an open picker before a run is drawn (#355)", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(30)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.cleared = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    rawset(card, "drawn", false) -- a fresh login: no run step or summary drawn yet
    card.chooseBtn.scripts.OnClick(card.chooseBtn)
    local pk = _G.CheckThatPicker
    T.finally(function() ns.addon.db.profile.card.textOpacity = 100; ns.Card.ApplyAppearance(); pk:Hide() end)
    ns.addon.db.profile.card.textOpacity = 50
    ns.Card.ApplyAppearance()
    T.eq(pk.rows[1].label.calls.SetAlpha[1], 0.5)
end)

test("with more than eight categories the card offers the picker, which pages and shares the picked set", function()
    ns.addon.db.profile.card.collapsed = false
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(catPlan(30)))))
    ns.App.db.currentByChar = {}; ns.App.db.ui.pendingStart = nil; ns.App.db.ui.cleared = nil
    ns.Card.Show(); ns.Card.Refresh()
    local card = _G.CheckThatCard
    T.eq(card.chooseBtn.shown, true); T.eq(card.pickNote.text, "30 of 30 categories picked.")
    card.chooseBtn.scripts.OnClick(card.chooseBtn)
    local pk = _G.CheckThatPicker
    pk.down.scripts.OnClick(pk.down); pk.down.scripts.OnClick(pk.down)
    T.eq(pk.rows[1].label.text, "Cat 29: 2 steps", "a short last page keeps 14-row steps")
    pk.up.scripts.OnClick(pk.up)
    T.eq(pk.rows[1].label.text, "Cat 15: 2 steps")
    pk:Hide()
    T.ok(not card.picks[9] or not card.picks[9].check.shown, "no inline boxes above eight")
    card.chooseBtn.scripts.OnClick(card.chooseBtn)
    local win = _G.CheckThatPicker
    T.eq(win:IsShown(), true); T.eq(win.rows[14].check.shown, true); T.eq(win.rows[15], nil)
    T.eq(win.more.text, "Showing 1 to 14 of 30. Use the mouse wheel to see more.")
    win.down.scripts.OnClick(win.down)
    T.eq(win.rows[1].label.text, "Cat 15: 2 steps")
    win.rows[1].check.GetChecked = function() return false end
    win.rows[1].check.scripts.OnClick(win.rows[1].check)
    T.eq(ns.App.db.ui.cleared.KeepThat.c15, true); T.eq(card.pickNote.text, "29 of 30 categories picked.")
    for i = 1, 30 do ns.App.SetPick("KeepThat", "c" .. i, false) end
    ns.Card.Refresh()
    T.eq(card.start.calls.SetEnabled[#card.start.calls.SetEnabled], false); T.eq(win.none.text, "Select at least one category.")
    ns.App.db.ui.cleared = nil
    ns.Card.Refresh()
    card.start.scripts.OnClick(card.start)
    T.eq(win:IsShown(), false, "Start run closes the picker")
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
    T.eq(card.context.text, "This plan is not for this game client. None of its steps run here.")
    T.eq(card.start.calls.SetEnabled[1], false, "Start run is off")
    T.ok(not card.pickNote.shown, "no category note")
    T.ok(not (card.picks[1] and card.picks[1].check.shown), "no category boxes")
    H.stub(ns.App, "Client", function() return "forever-camelot" end)
    ns.Card.Refresh()
    T.ok(card.context.text:find("Ready to test", 1, true)); T.eq(card.start.calls.SetEnabled[1], true)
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
    T.eq(card.start.calls.SetEnabled[1], false); T.eq(card.pickNote.text, "Select at least one category.")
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

test("listed actions are checkboxes the player ticks, saved on the attempt and never a result", function()
    local run, card = runPlan({ manual("a", { action = { kind = "manual", text = { "Walk in.", "Wait.", "Walk out." } } }), manual("b") })
    T.eq(card.acts[1].label.text, "Walk in."); T.eq(card.acts[3].label.text, "Walk out."); T.ok(card.acts[3].box.shown)
    T.eq(card.acts[2].box.calls.SetChecked[1], false)
    T.ok(card.acts[2].box.calls.Enable and not card.acts[2].box.calls.Disable, "an open step's boxes take clicks")
    card.acts[2].box.scripts.OnClick(card.acts[2].box)
    local ticks = run.steps.a.attempts[1].ticks
    T.ok(ticks[1] == false and ticks[2] and ticks[3] == false, "only the second action is ticked")
    T.eq(card.acts[2].box.calls.SetChecked[1], true, "the box shows the tick")
    card.acts[2].hit.scripts.OnClick(card.acts[2].hit)
    T.eq(run.steps.a.attempts[1].ticks[2], false, "a click on the label toggles it back")
    T.eq(run.steps.a.verdict, "pending", "ticks are no result")
    T.ok(card.pass.shown, "Pass needs no ticks")
    card.acts[1].box.scripts.OnClick(card.acts[1].box)
    ns.Card.Verdict("fail")
    card.prevBtn.scripts.OnClick()
    T.ok(card.acts[1].box.calls.Disable, "a finished step shows its ticks read-only")
    T.eq(card.acts[1].box.calls.SetChecked[1], true)
    card.acts[2].box.scripts.OnClick(card.acts[2].box)
    T.eq(run.steps.a.attempts[1].ticks[2], false, "a finished attempt does not change")
end)

test("without the checkbox template an action shows a text box with [ ] and [x]", function()
    local real = _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, template, ...)
        if template == "UICheckButtonTemplate" then error("no such template") end
        return real(kind, name, parent, template, ...)
    end
    local ok, err = pcall(function()
        local card = _G.CheckThatCard
        for _, r in ipairs(card.acts) do r.box:Hide(); r.label:Hide(); r.hit:Hide() end
        card.acts = {}
        local run = runPlan({ manual("a", { action = { kind = "manual", text = { "One.", "Two." } } }) })
        T.eq(card.acts[1].box.mark.text, "[ ]")
        card.acts[1].box.scripts.OnClick(card.acts[1].box)
        T.eq(card.acts[1].box.mark.text, "[x]"); T.ok(run.steps.a.attempts[1].ticks[1])
    end)
    _G.CreateFrame = real
    local card = _G.CheckThatCard
    for _, r in ipairs(card.acts) do r.box:Hide(); r.label:Hide(); r.hit:Hide() end
    card.acts = {}
    assert(ok, err)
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
    card.exActs[1].box.scripts.OnClick(card.exActs[1].box)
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
    card.addNote.scripts.OnClick()
    card.note:SetText("draft")
    local initial = card.barFill.calls.SetWidth[1]
    kt("bg-hit")
    T.eq(ns.Card.AutoSettle(), nil, "no foreground result")
    T.eq(run.steps.bg.verdict, "pass")
    T.ok(card.barFill.calls.SetWidth[1] > initial, "visible progress increases")
    T.eq(card.title.text, "Step fg")
    T.eq(card.note:GetText(), "draft")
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
    T.ok(card.fold.shown); T.eq(card.fold.label.text, "- Setup: Stand at the Deadmines entrance.")
    T.ok(card.context.shown and card.context.text:find("Before you start: Use a level 20 character.", 1, true), "the preamble is inside the fold")
    card.fold.scripts.OnClick(card.fold)
    T.ok(not card.context.shown, "closed by a click")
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
    card.addNote.scripts.OnClick(card.addNote)
    T.ok(card.note.shown and card.noteLabel.shown, "the box opens")
    card.note:SetText("slow"); ns.Card.Verdict("pass")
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
    T.ok(card2.calls.SetAlpha, "the card faded")
    T.eq(card2.title.text, "Step b", "the next step shows when the pause ends")
    T.eq(card2.calls.SetAlpha[1], 1, "at full opacity")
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
        card.prevBtn.scripts.OnClick()
        T.eq(card.recorded.text, "Does not apply: This step needs a Mage.")
        T.ok(not card.redo.shown, "no Redo: a rerun checks the step again")
        T.eq(card.barFill.calls.SetWidth[1], 178, "progress leaves the step out: one of two steps resolved")
        card.prevBtn.scripts.OnClick()
        T.eq(card.recorded.text, "Recorded: Pass (checked by CheckThat when the run started)")
    end)
    env.UnitClass = real
    assert(ok, err)
end)

test("the title uses the card's title font, or the stock large font without CreateFont", function()
    local card = _G.CheckThatCard
    T.eq(card.titleFont, "GameFontHighlightLarge", "the fake client has no CreateFont")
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
    card.addNote.scripts.OnClick(card.addNote); card.note:SetText("slow door")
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
        local c = card.result.calls.SetTextColor
        seen[#seen + 1] = c and table.concat({ c[1], c[2], c[3] }, ",")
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
    H.stub(_G, "GameTooltip", { SetOwner = function() end, SetText = function(_, t) shown = t end, Show = function() end, Hide = function() shown = nil end })
    local want = { pass = "The step worked as expected.", partial = "The step mostly worked, with a small problem.",
        fail = "The step did not work as expected.", skip = "You cannot test this step now." }
    for k, text in pairs(want) do
        T.eq(card[k].text, ({ pass = "Pass", partial = "Partial", fail = "Fail", skip = "Skip" })[k], "the label stays short")
        card[k].scripts.OnEnter(card[k]); T.eq(shown, text, k)
        card[k].scripts.OnLeave(card[k]); T.eq(shown, nil, k .. " tooltip hides")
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
    T.eq(card.mainBtn.text, "Start screen")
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
