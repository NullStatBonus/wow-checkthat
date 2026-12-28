-- /ct commands. Run(args, deps) is plain Lua: it returns the lines to print and calls deps for anything
-- that touches the game, so tests can drive it with fakes.
-- deps = { census() (returns "started", "busy" or "combat"), open(page), card(), importPrompt(), export(), macro(), reload(), report(), confirmClear(), setDebug(on), verdict(cmd, note), endRun() }
local _, ns = ...
local L = ns.L

local Slash = {}
ns.Slash = Slash

Slash.pages = { home = true, plans = true, appearance = true, advanced = true, about = true, profiles = true }

-- The addon a plan can name, in the spelling of its imported plan (or of Plan.SLASH), whatever case the player typed.
local function addonName(text)
    local want = tostring(text):lower()
    for name in pairs(ns.App.db and ns.App.db.plans or {}) do
        if name:lower() == want then return name end
    end
    for name in pairs(ns.Plan.SLASH) do
        if name:lower() == want then return name end
    end
end

-- "Step passed. The checks matched." in the player's language: one sentence for the result and one for the evidence.
-- A value a newer version wrote keeps its English word.
function Slash.VerdictLine(a)
    local verdicts = {
        pass = L["Step passed."], partial = L["Step marked partial."], fail = L["Step failed."], skip = L["Step skipped."],
        unverified = L["Step unverified."],
    }
    local evidence = {
        matched = L["The checks matched."], contradicts = L["A check did not match."], unverified = L["Some evidence is missing."],
        ["diagnostic-only"] = L["The step has no required checks."],
    }
    local line = verdicts[a.verdict] or L["Step %s."]:format(tostring(a.verdict))
    if not a.evidence then return line end
    return line .. " " .. (evidence[a.evidence] or L["Evidence: %s."]:format(tostring(a.evidence)))
end

local function pageList() return L["Unknown page. Pages: home, plans, appearance, advanced, profiles, about."] end

-- The CLI tab and /ct help show the same rows. Topic help comes last.
function Slash.Commands()
    return {
        { "/ct", L["Open or close the checklist."] },
        { "/ct import", L["Paste a plan string."] },
        { "/ct start <addon>", L["Start a run for an imported plan."] },
        { "/ct tracker", L["Open or close Categories."] },
        { "/ct export", L["Open the results string to copy it."] },
        { "/ct end", L["Ask to end the current run."] },
        { "/ct settings <page>", L["Open a settings page."] },
        { "/ct status", L["Show the current state."] },
        { "/ct get <key>", L["Read one setting, or list them all."] },
        { "/ct set <key> <value>", L["Change a setting."] },
        { "/ct debug <on/off>", L["Start or stop recording."] },
        { "/ct log", L["Open the debug report."] },
        { "/ct log clear", L["Ask to clear the recording."] },
        { "/ct help", L["List the commands."] },
    }, {
        { "/ct help appearance", L["Card settings and valid values."] },
        { "/ct help runs", L["Importing plans, verdicts and exports."] },
        { "/ct help diagnostics", L["Recording, copying and clearing diagnostic reports."] },
    }
end

-- Native dialog and fallback text escapes bars. Chat callers supply raw text to Print.
function Slash.Esc(text) return (tostring(text):gsub("|", "||")) end

function Slash.Print(text)
    local lib = ns.LTTProvider and ns.LTTProvider(14, "FormatChatLine")
    if lib then
        local line = lib.FormatChatLine(L["CheckThat"], tostring(text))
        if not line then return false end
        -- Calling the AceConsole library itself sends the already formatted line
        -- without the embedded addon's automatic prefix.
        local console = LibStub and LibStub("AceConsole-3.0", true)
        if console and console.Print then console:Print(line) elseif print then print(line) end
    else
        local line = Slash.Esc(text)
        if ns.addon then ns.addon:Print(line) elseif print then print(line) end
    end
    return true
end

-- Chat can take focus while the card still owns an unsaved draft.
local needsClosedNote = {
    back=true, next=true, undo=true, pass=true, partial=true, fail=true, skip=true,
    run=true, rerun=true, start=true, ["end"]=true, focus=true, import=true, reload=true,
}

function Slash.Run(args, deps)
    local cmd, rest = (args or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    local App = ns.App
    local noArgs = { import = true, export = true, macro = true, reload = true, fact = true, version = true, undo = true, back = true, next = true, ["end"] = true, categories = true, census = true, checkerrors = true }
    if noArgs[cmd] and rest ~= "" then return { L["Usage: /ct %s takes no arguments."]:format(cmd) } end
    if needsClosedNote[cmd] and ns.Card and ns.Card.NoteOpen and ns.Card.NoteOpen() then
        return { L["Save or cancel the note first."] }
    end
    if cmd == "" then deps.card(); return {}
    elseif cmd == "settings" then
        local page = rest:lower(); if page == "" then page = "home" end
        if page:find("%s") or not Slash.pages[page] then return { pageList() } end
        deps.open(page); return {}
    elseif cmd == "get" or cmd == "set" then
        local key, value = rest:match("^(%S+)%s*(.-)$")
        key = key and key:lower()
        if cmd == "get" and not key then return ns.Settings.Status() end
        if not key or (cmd == "get" and value ~= "") or (cmd == "set" and (value == "" or value:find("%s"))) then
            return { L["Usage: /ct get <key> or /ct set <key> <value>. Use /ct help appearance for keys."] }
        end
        if cmd == "get" then
            if not ns.Settings.keys[key] then return { ns.Settings.Syntax(key) } end
            return { L["%s = %s"]:format(key, ns.Settings.Value(key)) }
        end
        local _, reply = ns.Settings.Set(key, value:lower()); return { reply }
    elseif cmd == "help" then
        local topic = rest:lower()
        if topic:find("%s") then return { L["Topics: appearance, diagnostics, runs."] } end
        if topic == "appearance" then return {
            L["Keys: card.scale (25-250), card.background-opacity (0-100), card.text-opacity (0-100), card.locked (on or off), card.sound (on or off)."],
            L["Example: /ct set card.text-opacity 80. Open /ct settings appearance for the same options."] }
        elseif topic == "diagnostics" then return { L["Diagnostics: /ct debug on, /ct debug off, /ct log, /ct log clear (confirmation required), /ct fact (report a test fact during a run), /ct census (record the names available in this game session), /ct checkerrors (send a test error to see whether CheckThat receives Lua errors), /ct sound <name> (play one result sound)."] }
        elseif topic == "runs" then return {
            L["Runs: /ct import, /ct start <addon>, /ct end, /ct pass, /ct partial [note], /ct fail [note], /ct skip, /ct undo, /ct back, /ct next, /ct export, /ct macro, /ct macrorun <step id>, /ct reload. Categories: /ct categories, /ct tracker, /ct run <category or step id>, /ct rerun <category>, /ct rerun failed (retries the failed and unverified steps of all categories)."],
            L["Use /ct focus with the command from your verification report to run selected categories."] }
        elseif topic ~= "" then return { L["Topics: appearance, diagnostics, runs."] } end
        local out = {}
        for _, list in ipairs({ Slash.Commands() }) do
            for _, row in ipairs(list) do out[#out + 1] = row[1] .. "  " .. row[2] end
        end
        return out
    elseif cmd == "status" then
        local topic = rest:lower()
        if topic ~= "" and topic ~= "run" and topic ~= "settings" then return { L["Topics: run, settings."] } end
        App.Log("status requested")
        if topic == "run" then return { App.Status() } end
        if topic == "settings" then return ns.Settings.Status() end
        local out = { App.Status(), ns.Settings.ProfileLine(true) }
        for _, line in ipairs(ns.Settings.Status()) do out[#out + 1] = line end
        return out
    elseif cmd == "debug" then
        local v = rest:lower()
        if v ~= "on" and v ~= "off" then return { L["Usage: /ct debug on or /ct debug off."] } end
        local handled, why = deps.setDebug(v == "on")
        if why then return { L["Debug recording could not be changed."] } end
        if not handled then App.Log("debug " .. v) end
        return { v == "on" and L["Debug recording is on. Type /ct log to see the report."] or L["Debug recording is off."] }
    elseif cmd == "log" then
        local sub = rest:lower()
        if sub == "" then deps.report(); return {} end
        if sub == "clear" then deps.confirmClear(); return {} end
        return { L["Usage: /ct log or /ct log clear."] }
    elseif cmd == "import" then deps.importPrompt(); return {}
    elseif cmd == "focus" then
        local name, client, version, ids, digest = rest:match("^(%S+)%s+(%a+)%s+(%S+)%s+(.+)%s+(%x+)$")
        if not digest or #digest ~= 8 then return { L["Usage: /ct focus <addon> <client> <version> <categories> <checksum>."] } end
        local open = App.OpenRecord()
        if App.RunOpen() and (not open or ns.Run.Counts(open).open > 0) then
            return { L["Finish the open run before you start a focused check."] }
        end
        local rec = App.db.plans[name]
        if not rec or rec.digest ~= digest then return { L["Import the plan that came with this command."] } end
        if not ns.Plan.CLIENT_ALIAS[client] or App.Client() ~= ns.Plan.CLIENT_ALIAS[client] then
            return { L["Use the focus command for this game client."] }
        end
        if not App.env.IsAddOnLoaded or not App.env.IsAddOnLoaded(name) or ns.Adapter.AddonVersion(name) ~= version then
            return { L["Enable the requested addon version and reload before you start."] }
        end
        local available, picks = {}, {}
        for _, c in ipairs(App.CategoryChoices(rec.plan)) do available[c.id] = c.steps > 0 end
        for id in ids:gmatch("%S+") do
            if not available[id] then return { L["Use each available category only once. Copy the complete focus command."] } end
            available[id] = nil
            picks[#picks + 1] = id
        end
        local run, err = App.Start(name, picks)
        if not run then return { err } end
        deps.card(true)
        return { L["Started %s."]:format(run.runId) }
    elseif cmd == "start" then
        local addon = rest
        if addon == "" then
            local run = App.Current()
            addon = run and run.addon or ""
        end
        addon = addonName(addon)
        if not addon then return { L["Usage: /ct start <addon name>."] } end
        local run, err = App.Start(addon)
        if not run then return { err } end
        deps.card(true) -- show, never toggle: an open card would hide the new run
        return { L["Started %s."]:format(run.runId) }
    elseif cmd == "pass" or cmd == "partial" or cmd == "fail" or cmd == "skip" then
        return deps.verdict(cmd, rest ~= "" and rest or nil)
    elseif cmd == "back" or cmd == "next" then
        if not App.Goto(cmd == "back" and -1 or 1) then return { L["There is no run."] } end
        deps.card(true)
        return {}
    elseif cmd == "undo" then
        if not App.Undo() then return { L["Nothing to undo."] } end
        deps.card(true)
        return { L["Undone."] }
    elseif cmd == "end" then
        local run, err = App.CanEnd()
        if not run then return { err } end
        deps.endRun()
        return {}
    elseif cmd == "categories" then
        local rows, overall, total = App.Categories()
        if not rows then return { L["There is no run."] } end
        local out = {}
        for _, row in ipairs(rows) do out[#out + 1] = App.CategoryLine(row) end
        out[#out + 1] = L["Overall: %s, %d passed, %d failed, %d open"]:format(App.StateWord(overall, total), total.pass, total.fail, total.open)
        return out
    elseif cmd == "tracker" then
        if rest ~= "" then return { L["Usage: /ct tracker takes no arguments."] } end
        deps.tracker()
        return {}
    elseif cmd == "run" or cmd == "rerun" then
        if rest == "" or rest:find("%s") then
            return { cmd == "run" and L["Usage: /ct run <category or step id>."] or L["Usage: /ct rerun <category> or /ct rerun failed."] }
        end
        if cmd == "run" then
            local kind, id = App.Trigger(rest)
            if not kind then return { id } end
            deps.card(true)
            return { L["Showing step %s."]:format(id) }
        end
        local n, title = App.RerunCount(rest)
        if not n then return { title } end
        if n == 0 then return { App.NothingToReopen(rest, title) } end
        deps.confirmRerun(rest, n, title)
        return {}
    elseif cmd == "export" then deps.export(); return {}
    elseif cmd == "version" then
        -- 0.17.0 is the number 1700, so a plan can check "this version or newer" with a fact.
        local v = tostring(ns.version)
        local major, minor, patch = v:match("^(%d+)%.(%d+)%.(%d+)")
        if major then ns.Facts.Report("CheckThat", "version", major * 10000 + minor * 100 + patch) end
        return { L["CheckThat %s"]:format(v) }
    elseif cmd == "census" then
        local r, warning = deps.census()
        if r == "busy" then return { L["A client census is already running."] } end
        if r == "combat" then return { L["Run /ct census after combat ends."] } end
        if warning == "extra" then return { L["Client census started with other addons loaded. For a clean census, enable only CheckThat and CTProbe, reload and run /ct census again."] } end
        if warning == "unknown" then return { L["Client census started. CheckThat could not check which addons are loaded."] } end
        return { L["Client census started. Wait for the completion message before you reload or log out."] }
    elseif cmd == "fact" then
        local ok, why = ns.Facts.Report("CheckThat", "selftest", 1)
        if ok then return { L["Reported the test fact."] } end
        if why == "no run is open" then return { L["No run is open, so the test fact was not recorded."] } end
        return { L["The test fact was not recorded."] }
    elseif cmd == "checkerrors" then
        local got, coverage = ns.Errors.Probe()
        if got == nil then return { L["This client has no error handler, so no test error was raised."] } end
        local line
        if not got then line = L["CheckThat did not receive the test error. Do not rely on error checks now."]
        elseif coverage == "confirmed" then line = L["CheckThat received the test error. It can see Lua errors."]
        else line = L["CheckThat received the test error, but another addon changed the error handler. Reload before you use error checks."] end
        return { line, L["The game may show the test error."] }
    elseif cmd == "selftest" then
        local what = rest:lower()
        if what == "facts" then
            local ok = ns.Facts.Report("CheckThat", "level", 3)
            ok = ns.Facts.Report("CheckThat", "ratio", 0.5) and ok
            ok = ns.Facts.Report("CheckThat", "hit", 1) and ok
            ok = ns.Facts.Report("CheckThat", "hit", 1) and ok
            ok = ns.Facts.Report("CheckThat", "mode", "fast") and ok
            ok = ns.Facts.Report("CheckThat", "flag", true) and ok
            -- A value that changes each call keeps the last lines of the list different, so a count of exactly n or an
            -- absence can be shown (a tail of repeated lines cannot prove where the step began).
            Slash.seq = (Slash.seq or 0) + 1
            ok = ns.Facts.Report("CheckThat", "seq", (ns.Adapter.Now() or 0) * 100 + Slash.seq % 100) and ok
            if ok then return { L["Reported the test facts."] } end
            return { L["No run is open, so the test facts were not recorded."] }
        elseif what == "error" then
            if ns.App.RunOpen() then ns.Errors.Hook() end
            if ns.Adapter.RaiseTestError("CheckThat self-test error") then return { L["Raised a test error. The game may show its error window."] } end
            return { L["This client has no error handler, so no test error was raised."] }
        end
        return { L["Usage: /ct selftest facts or /ct selftest error."] }
    elseif cmd == "sound" then
        -- A developer command (#229): play one result sound, so a tester can learn them before a run.
        local name = rest:lower()
        if ns.Sound and ns.Sound.FILES[name] then
            if ns.Sound.Preview(name) then return {} end
            return { L["This client cannot play sound files."] }
        end
        return { L["Usage: /ct sound tick, chime-up, chime-down, attention or finish."] }
    elseif cmd == "macro" then deps.macro(); return {}
    elseif cmd == "macrorun" then
        if rest == "" or rest:find("%s") then return { L["Usage: /ct macrorun <step id>."] } end
        local line = App.MacroRun(rest)
        return line and { line } or {}
    elseif cmd == "reload" then deps.reload(); return {}
    end
    return { L["Unknown command. Type /ct help."] }
end

function Slash.ConfirmClear()
    local shown = ns.Log.ConfirmClear(function(accept, cancel)
        return ns.Adapter.Confirm(L["This removes the recorded lines. Plans, runs and settings stay."], accept, cancel,
            { title = L["Clear the recording?"], confirm = L["Clear recording"] })
    end, function() Slash.Print(L["Recording cleared."]) end)
    if not shown then Slash.Print(L["The confirmation window is not available. The recording stays as it is."]) end
end

function Slash.Register(addon)
    local deps = {
        tracker = function() if ns.Tracker then ns.Tracker.Toggle() end end,
        confirmRerun = function(what, n, title) if ns.Card then ns.Card.ConfirmRerun(what, n, title) end end,
        open = function(page) ns.Options.Open(page) end,
        card = function(show) if ns.Card then if show then ns.Card.Show() else ns.Card.Toggle() end end end,
        importPrompt = function() if ns.Card then ns.Card.ImportPrompt() end end,
        export = function() if ns.Card then ns.Card.ExportNow() end end,
        macro = function() if ns.Card then ns.Card.MakeMacro() end end,
        reload = function() ns.Adapter.Reload() end,
        census = function()
            return ns.Census.Start(function(warning)
                if warning == "extra" then
                    Slash.Print(L["Client census complete with other addons loaded. For a clean census, enable only CheckThat and CTProbe, reload and run /ct census again."])
                elseif warning == "unknown" then
                    Slash.Print(L["Client census complete. CheckThat could not check which addons were loaded."])
                else
                    Slash.Print(L["Client census complete. Type /reload or log out to save it."])
                end
            end,
                function() Slash.Print(L["The client census could not read the game's names. The saved census is unchanged."]) end)
        end,
        report = function()
            ns.Log.ShowReport(function() ns.Export.Show(L["CheckThat debug report"], ns.Log.Report()) end)
        end,
        setDebug = function(on)
            return ns.Log.SetDebug(on, function(value) addon.db.profile.debug = value end)
        end,
        confirmClear = Slash.ConfirmClear,
        endRun = function() if ns.Card then ns.Card.ConfirmEnd() end end,
        verdict = function(cmd, note)
            local a, err, step = ns.App.Verdict(cmd, note)
            if a and ns.Card then ns.Card.ResultSound(step, a.verdict, "player") end -- the sound only: /ct pass never paused the card
            if ns.Card then ns.Card.AfterVerdict(step); ns.Card.Refresh() end
            if not a then return { err } end
            return { Slash.VerdictLine(a) }
        end,
    }
    local function handler(msg)
        for _, line in ipairs(Slash.Run(msg, deps)) do Slash.Print(line) end
    end
    addon:RegisterChatCommand("ct", handler)
    addon:RegisterChatCommand("checkthat", handler)
end
