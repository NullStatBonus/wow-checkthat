local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- The text window (report, results string, plan import) must draw above the card and the protected Run button.
H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true })
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
local lib = LibStub("LibThatThat-1.0")
local RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- Observe real constructors, including the window re-used on later requests.
local window, request, report, history, paste, picker
local newWindow, newMultiline, newControl = lib.NewWindow, lib.NewMultiline, lib.NewControl
lib.NewWindow = function(host)
    request = host
    window = assert(newWindow(host))
    return window
end
lib.NewMultiline = function(parent, options)
    local field = assert(newMultiline(parent, options))
    if options.mode == "paste" then paste = field else history = field end
    return field
end
lib.NewControl = function(parent, options)
    local view = assert(newControl(parent, options))
    if options.kind == "dropdown" then picker = view end
    return view
end
local function aboveCard(frame)
    local card = CheckThatCard
    -- Measured copy command from the built-in self-test, centered in the stub viewport.
    local viewport = card.viewport.frame
    local center = (viewport:GetTop() + viewport:GetBottom()) / 2
    local anchor = assert(card.secureAnchor)
    H.stub(anchor, "GetRight", function() return 1136 end)
    H.stub(anchor, "GetTop", function() return center+11 end)
    H.stub(anchor, "GetBottom", function() return center-11 end)
    ns.Card.PlaceSecure()
    T.ok(frame:IsVisible() and card.secure:IsShown())
    local layer = assert(RANK[frame:GetFrameStrata()])
    T.ok(layer > RANK[card.secure:GetFrameStrata()], "above the protected Run button")
    T.ok(layer > RANK[card:GetFrameStrata()], "above the card")
end
local function escape(edit) edit:GetScript("OnEscapePressed")(edit) end
local hint = "Press Ctrl+A to select everything, then Ctrl+C to copy."

test("the native read-only window draws above both the card and Run", function()
    CheckThatDB = nil
    ns.addon:OnInitialize()
    ns.addon:OnEnable()
    assert(ns.App.ImportPlan(ns.BuiltIn.selftest))
    assert(ns.App.Start("CheckThat"))
    assert(ns.App.ShowStep("self.secure"))
    ns.Card.Show()
    T.ok(ns.Export.Show("Results", "!CT1!x", nil, "export"))
    aboveCard(window.frame)
    report = window
    escape(history.edit)
end)

test("Escape clears the report and stale dismissal cannot close a replacement", function()
    local text = "line one\nline two"
    T.ok(ns.Export.Show("Report", text))
    T.eq(request.title, "Report")
    T.eq(report.status:GetText(), hint)
    local edit = history.edit
    T.ok(edit:HasFocus() and ns.Export.IsOpen() and ns.Review.BlocksKeys())
    T.eq(edit:GetText(), text)
    edit:SetText("typed")
    edit:GetScript("OnTextChanged")(edit, true)
    T.eq(edit:GetText(), text)
    escape(edit)
    T.ok(not ns.Export.IsOpen() and not ns.Review.BlocksKeys())
    T.eq(edit:GetText(), "", "release clears copied content")
    T.ok(ns.Export.Show("Second", "other"))
    local stale = edit:GetScript("OnEscapePressed")
    T.ok(ns.Export.Show("Third", "more"))
    stale(edit)
    T.ok(ns.Export.IsOpen())
    T.eq(edit:GetText(), "more")
    escape(edit)
    T.ok(not ns.Export.IsOpen())
end)

local function prompt(accept, choose, first)
    T.ok(ns.Export.Prompt("Paste a plan", "", accept, "Import", "Paste a plan", nil, {
        choices = { {id="A",text=first or "Plan A"}, {id="B",text="Plan B"} }, onChoose = choose,
    }))
end

test("paste and recent choices share one import window above the protected Run button", function()
    local input, calls, chosen = nil, 0
    prompt(function(value) input, calls = value, calls + 1 end)
    aboveCard(window.frame)
    local frame = window.frame
    T.eq(request.title, "Paste a plan")
    T.eq(paste.submit.title:GetText(), "Import")
    T.ok(paste.edit:HasFocus())
    T.ok(paste.SetDraft("!CT1!abc"))
    paste.submit:Click()
    T.ok(not ns.Export.IsOpen())
    T.ok(not paste.Submit())
    T.eq(calls, 1)
    T.eq(input, "!CT1!abc")
    prompt(nil, function(id) chosen=id end)
    T.eq(frame, window.frame)
    picker.buttons[1]:Click()
    local rows = picker.menu.buttons
    T.eq(rows[1].title:GetText(), "[ ] Plan A")
    T.eq(rows[2].title:GetText(), "[ ] Plan B")
    rows[2]:Click()
    T.eq(chosen, "B")
    T.ok(not ns.Export.IsOpen())
end)

test("an unavailable renderer opens neither a second editor nor an Ace fallback", function()
    T.eq(LibStub("AceGUI-3.0", true), nil)
    T.eq(LibStub("AceConfigDialog-3.0", true), nil)
    H.stub(ns, "LTTProvider", function() end)
    T.ok(not ns.Export.Show("Report", "local report"))
    T.ok(not ns.Export.Prompt("Import", "", function() error("must not submit") end, "Import"))
    T.ok(not ns.Export.IsOpen())
    T.eq(rawget(_G, "CheckThatTextBox"), nil)
end)

test("the privacy note precedes the hint and is cleared on the next report", function()
    local note = "The results include your character and realm name."
    T.ok(ns.Export.Show("Results string", "!CT1!x", note, "export"))
    T.eq(report.status:GetText(), note .. " " .. hint)
    T.ok(ns.Export.Show("Report", "text"))
    T.eq(report.status:GetText(), hint)
    escape(history.edit)
    T.ok(not ns.Export.IsOpen())
end)

test("wrapped recent plan titles stay inside their own choice", function()
    local long = ("Long plan title "):rep(8)
    prompt(nil, function() end, long)
    picker.buttons[1]:Click()
    local rows = picker.menu.buttons
    local b = rows[1]
    T.eq(b.title:GetText(), "[ ] " .. long)
    T.ok(b.title:GetWidth() < b:GetWidth())
    T.ok(b.title:GetStringHeight() <= b:GetHeight())
    T.ok(b.bottom <= rows[2].top)
    picker.menu.Close()
    paste.Cancel()
    T.ok(not ns.Export.IsOpen())
end)
test("a failed paste stays local and Escape releases the verdict keys", function()
    local attempts = 0
    prompt(function()
        attempts = attempts + 1
        return false, "Invalid checksum"
    end)
    paste.SetDraft("!CT1!damaged")
    paste.submit:Click()
    T.eq(attempts, 1)
    T.eq(paste.Draft(), "!CT1!damaged")
    T.eq(window.status:GetText(), "Invalid checksum")
    T.ok(paste.edit:HasFocus() and ns.Review.BlocksKeys())
    escape(paste.edit)
    T.ok(not ns.Export.IsOpen() and not ns.Review.BlocksKeys())
    T.eq(paste.Draft(), "")
    T.eq(attempts, 1)
end)

test("a second prompt cannot replace the first draft or take its acceptance", function()
    local calls = 0
    prompt(function() calls = calls + 1 end)
    paste.SetDraft("!CT1!first")
    T.ok(not ns.Export.Prompt("Other", "", function() calls = calls + 10 end, "Import"))
    T.eq(paste.Draft(), "!CT1!first")
    paste.submit:Click()
    T.eq(calls, 1)
    T.ok(not ns.Export.IsOpen())
end)

-- Game globals stay in Core/Adapter.lua. UI/ and Debug/ may build their own frames (AGENTS.md, Conventions).
test("Model, Options and Core use no game globals outside the adapter", function()
    local GLOBALS = { "CreateFrame", "UIParent", "InCombatLockdown", "GetTime", "hooksecurefunc", "GameTooltip", "GetBuildInfo" }
    local bad = {}
    local p = io.popen("find CheckThat/Model CheckThat/Options CheckThat/Core -name '*.lua' ! -name Adapter.lua")
    for path in p:lines() do
        local n = 0
        for line in io.lines(path) do
            n = n + 1
            line = " " .. line:gsub("%-%-.*$", "") .. " "
            for _, g in ipairs(GLOBALS) do
                -- a bare name: not a field (x.G, x:G) and not part of a longer name
                if line:find("[^%w_.:]" .. g .. "[^%w_]") then bad[#bad + 1] = ("%s:%d %s"):format(path, n, g) end
            end
            -- C_* namespaces
            if line:find("[^%w_.:\"']C_%u%w*%.") then bad[#bad + 1] = ("%s:%d C_*"):format(path, n) end
        end
    end
    p:close()
    T.ok(#bad == 0, "game globals outside the adapter: " .. table.concat(bad, ", "))
end)
test("no other addon is required: the TOC files declare optional dependencies only", function()
    for _, path in ipairs({ "CheckThat/CheckThat_Vanilla.toc", "CheckThat/CheckThat_Camelot.toc" }) do
        local f = io.open(path); local toc = f:read("*a"); f:close()
        for key in toc:gmatch("\n## (%a+):") do
            T.ok(key ~= "Dependencies" and key ~= "RequiredDeps" and key ~= "Dep", path .. " declares " .. key)
        end
        T.ok(toc:find("## OptionalDeps:", 1, true), path)
    end
end)
test("the error code reads BugGrabber's saved list only through a guarded read", function()
    local f = io.open("CheckThat/Model/Errors.lua"); local src = f:read("*a"); f:close()
    T.ok(src:find('genv and genv.BugGrabberDB', 1, true), "BugGrabberDB is read from the adapter's environment, never as a bare global")
    T.ok(not src:find("[^%w_.]BugGrabberDB"), "no bare BugGrabberDB global")
end)
finish()
