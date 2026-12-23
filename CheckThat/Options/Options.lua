-- The settings pages. Each page is a pure function that returns an AceConfig group, so tests can build and
-- drive them without the game. Layout, sizes and wording follow DESIGN.md.
local _, ns = ...
local L = ns.L

local Options = {}
ns.Options = Options

local APP = "CheckThat"
Options.state = {}

local function profile() return ns.Settings.profile() end

local function page(name, order) return { type = "group", name = name, order = order, args = {} } end

-- Widget counters per group, kept outside the groups: AceConfig rejects any field it does not know.
local counts = setmetatable({}, { __mode = "k" })
local function add(group, key, widget)
    counts[group] = (counts[group] or 0) + 1
    widget.order = counts[group]
    group.args[key] = widget
    return widget
end

-- Body text is explicit neutral #DDDDDD unless it already carries a color.
local function neutral(value)
    if type(value) == "function" then
        return function(...) return neutral(value(...)) end
    end
    if type(value) ~= "string" or value == " " or value:find("^|c") then return value end
    return "|cffdddddd" .. value .. "|r"
end
Options.Neutral = neutral

local function text(group, key, body, hidden)
    return add(group, key, { type = "description", fontSize = "medium", width = "full", name = neutral(body), hidden = hidden })
end
local function grey(value) return "|cffaaaaaa" .. value .. "|r" end
local function note(group, key, body, hidden)
    return add(group, key, { type = "description", fontSize = "small", width = "full", name = body, hidden = hidden })
end
local function gap(group, key, hidden)
    return add(group, key, { type = "description", fontSize = "small", width = "full", name = " ", hidden = hidden })
end
local function introduction(group, heading, purpose)
    add(group, "pageTitle", { type = "header", name = heading })
    text(group, "intro", purpose)
    gap(group, "introGap")
end

local registry, window, launcher, provider, minor, profiles, shell
function Options.Notify(profileChanged)
    if registry then registry.Notify(APP) end
    -- Native pages have no registry binding for the window header.
    if profileChanged and window then window.Refresh() end
end

local function planValues()
    local out = {}
    for addon, rec in pairs(ns.App.db and ns.App.db.plans or {}) do
        out[addon] = addon .. " · " .. ns.Slash.Esc(ns.App.ShortTitle(rec.plan.title))
    end
    return out
end

local function totals(run)
    local c = ns.Run.Counts(run)
    local line = L["%d passed · %d failed · %d open"]:format(c.pass, c.fail, c.open)
    if c.partial > 0 then line = line .. L[" · %d partial"]:format(c.partial) end
    if c.skip > 0 then line = line .. L[" · %d skipped"]:format(c.skip) end
    if c.unverified > 0 then line = line .. L[" · %d unverified"]:format(c.unverified) end
    return line
end

local function runDetails(id)
    local run = ns.App.db.runs[id or ""]
    if not run then return L["Select a run first."] end
    return totals(run) .. " · " .. ns.Slash.Esc(run.character) .. (run.endedAt and L[", ended"] or "")
end

local function planDetails(id)
    local rec = ns.App.db.plans[id or ""]
    if not rec then return L["Select a plan first."] end
    local n = 0
    for _,section in ipairs(rec.plan.sections) do n = n + #section.steps end
    return (n == 1 and L["1 step"] or L["%d steps"]:format(n)) .. L[" · ID %s"]:format(tostring(rec.digest))
end

local function reviewAvailable()
    return ns.Review and ns.Review.Available and ns.Review.Available()
end

function Options.Home(order)
    local g = page(L["Home"], order)
    text(g, "intro", L["Review saved test results or return to the checklist in progress."])
    local function noRuns() return not (ns.App.db and #ns.App.Runs() > 0) end
    local function chosen()
        local id = Options.state.run
        return id and ns.App.db and ns.App.db.runs[id] and id or nil
    end
    local askedOpen, askedDelete
    local function runValues()
        local out = {}
        for _, row in ipairs(ns.App.db and ns.App.Runs() or {}) do
            local run = ns.App.db.runs[row.id]
            local when = run.started and ns.App.env.date and ns.App.env.date("%m-%d %H:%M",run.started) or tostring(run.started or "?")
            out[row.id] = when .. " · " .. ns.Slash.Esc(run.addon) .. " · " .. ns.Slash.Esc(ns.App.ShortTitle(run.planTitle or run.addon))
        end
        return out
    end
    local function runOrder()
        local out = {}
        for _, row in ipairs(ns.App.db and ns.App.Runs() or {}) do out[#out + 1] = row.id end
        return out
    end
    add(g, "h_runs", { type = "header", name = L["Past runs"], hidden = noRuns })
    note(g, "runsHelp", grey(L["Choose a saved run to open, export or review."]), noRuns)
    add(g, "runPick", { type = "select", width = 1.5, name = L["Run"], hidden = noRuns, values = runValues, sorting = runOrder,
        get = chosen, set = function(_, v) Options.state.run = v end })
    note(g, "runUnavailable", grey(L["Select a run first."]), function() return noRuns() or chosen() ~= nil end)
    note(g, "runOtherCharacter", grey(L["You cannot open an unfinished run from another character."]), function()
        local id = chosen()
        local run = id and ns.App.db.runs[id]
        return not run or run.endedAt or run.character == ns.App.Character()
    end)
    add(g, "runOpen", { type = "execute", name = L["Open run"], hidden = noRuns,
        confirm = function()
            local id = chosen()
            askedOpen = nil
            if not (id and ns.App.OpenAsks(id)) then return end
            askedOpen = { id = id, active = ns.App.db.currentByChar[ns.App.Character()],
                replaces = ns.App.OpenReplacesRun(id) }
            ns.App.Log("run open asked " .. id)
            if askedOpen.replaces then return L["Open this run? Your current run leaves the checklist and stays in Past runs."] end
            return L["Open this run to look at it? Your current run stays as it is."]
        end,
        disabled = function()
            local id = chosen()
            local run = id and ns.App.db.runs[id]
            return not run or (not run.endedAt and run.character ~= ns.App.Character())
        end,
        func = function()
            local id, asked = chosen(), askedOpen
            askedOpen = nil
            if asked and (id ~= asked.id or ns.App.db.currentByChar[ns.App.Character()] ~= asked.active
                or ns.App.OpenReplacesRun(id) ~= asked.replaces) then
                ns.Slash.Print(L["The run selection changed. Nothing was opened."]); return
            end
            local run, err = ns.App.OpenRun(id)
            if run then ns.Card.Show(); ns.Card.Refresh() else ns.Slash.Print(err) end
            Options.Notify()
        end })
    add(g, "runExport", { type = "execute", name = L["Export run"], hidden = noRuns, disabled = function() return not chosen() end,
        func = function() ns.Card.ExportNow(chosen()) end })
    add(g, "runReview", { type = "execute", name = L["View results"],
        hidden = function() return noRuns() or not reviewAvailable() end,
        disabled = function() return not chosen() end,
        func = function() if reviewAvailable() and chosen() then ns.Review.Show(chosen()) end end })
    add(g, "runDelete", { type = "execute", name = L["Delete run"], hidden = noRuns, disabled = function() return not chosen() end,
        confirm = function() -- a string would name a handler method, so the text comes from a function
            local id = chosen()
            askedDelete = id
            local text = id and ns.App.RunText(id) or ""
            if id then ns.App.Log("run delete asked " .. id) end
            return L["Delete the run %s? CheckThat removes its results. You cannot restore them."]:format((ns.Slash.Esc(text):gsub("%%", "%%%%")))
        end,
        func = function()
            local id, asked = chosen(), askedDelete
            askedDelete = nil
            if asked and id ~= asked then
                ns.Slash.Print(L["The run selection changed. Nothing was deleted."]); return
            end
            local ok, err = ns.App.DeleteRun(id)
            if not ok then ns.Slash.Print(err) end
            Options.state.run = nil
            ns.Card.Refresh()
            Options.Notify()
        end })
    gap(g, "g3", noRuns)
    local function viewed()
        local db = ns.App.db
        local run = db and db.runs[ns.App.ShownId()]
        return run and run.endedAt and run or nil
    end
    add(g, "h_run", { type = "header", name = function()
        return viewed() and L["Viewing saved run"] or L["Current run"]
    end })
    note(g, "runHelp", grey(L["Open the checklist to continue or review the recorded results."]))
    text(g, "runStatus", function()
        local run = ns.App.db and ns.App.db.runs[ns.App.ShownId() or ""]
        if not run then return L["No run."] end
        local status = ns.Slash.Esc(run.addon) .. " · " .. ns.Slash.Esc(run.planTitle or run.addon) .. " · " .. totals(run)
        if run.endedAt then return status .. " · " .. ns.Slash.Esc(run.runId) end
        if ns.Run.Counts(run).open == 0 then return L["%s (run complete)"]:format(status) end
        return status
    end)
    local TINT = { red = "|cffff6666", yellow = "|cffffd100", green = "|cff66ff66", blue = "|cff80bfff", grey = "|cffaaaaaa", off = "|cff888888" }
    text(g, "categories", function()
        if not ns.App.db then return "" end
        local rows, overall, sum = ns.App.Categories()
        if not rows or #rows < 2 then return "" end
        local lines = {}
        for _, r in ipairs(rows) do lines[#lines + 1] = TINT[r.state] .. ns.App.CategoryLine(r) .. "|r" end
        lines[#lines + 1] = L["Overall: %s, %d passed, %d failed, %d open"]:format(ns.App.StateWord(overall, sum), sum.pass, sum.fail, sum.open)
        return table.concat(lines, "\n")
    end, function()
        local rows = ns.App.db and ns.App.Categories()
        return not rows or #rows < 2
    end)
    add(g, "openCard", { type = "execute", name = L["Open checklist"], func = function() ns.Card.Show() end })
    add(g, "review", { type = "execute", name = L["View results"],
        hidden = function() return not reviewAvailable() end,
        disabled = function() return not (ns.App.db and ns.App.Current()) end,
        func = function()
            local run = viewed()
            if reviewAvailable() then ns.Review.Show(run and run.runId) end
        end })
    add(g, "export", { type = "execute", name = L["Export results"], func = function() ns.Card.ExportNow(ns.App.ShownId()) end,
        disabled = function() return not (ns.App.db and ns.App.Current()) end })
    add(g, "returnActive", { type = "execute", name = L["Return to active run"],
        hidden = function() return not viewed() or not ns.App.OpenRecord() end,
        func = function()
            local active = viewed() and ns.App.OpenRecord()
            if active and ns.App.OpenRun(active.runId) then
                ns.Card.Refresh()
                Options.Notify()
            end
        end })
    note(g, "exportUnavailable", grey(L["No run to export."]), function() return ns.App.db and ns.App.Current() end)
    gap(g, "g1")
    text(g, "next", L["Set the card size and opacity in Appearance. Collect problem reports in Advanced."])
    return g
end

function Options.Plans(order)
    local g = page(L["Plans"], order)
    text(g, "summary", L["Manage imported plans and choose which checks to run."])
    introduction(g, L["Imported plans"], L["Each plan lists the steps for one addon. A run keeps the plan it started with."])
    text(g, "list", function()
        local lines = {}
        for addon, rec in pairs(ns.App.db and ns.App.db.plans or {}) do
            local steps = 0
            for _, s in ipairs(rec.plan.sections) do steps = steps + #s.steps end
            lines[#lines + 1] = L["%s: %s (%d steps, ID %s)"]:format(addon, rec.plan.title, steps, tostring(rec.digest))
        end
        table.sort(lines)
        return #lines > 0 and table.concat(lines, "\n") or L["No plans are imported. Select Import a plan below."]
    end)
    gap(g, "g1")
    add(g, "h_start", { type = "header", name = L["Start a run"] })
    note(g, "startHelp", grey(L["Choose the categories to include in this run."]))
    add(g, "import", { type = "execute", name = L["Import a plan"], func = function() ns.Card.ImportPrompt() end })
    add(g, "pick", { type = "select", width = 1.5, name = L["Plan"], values = planValues,
        get = ns.App.PendingPlan, set = function(_, v)
            if not (ns.App.db and ns.App.db.plans[v]) then return end
            local ui = ns.App.db.ui
            ui.pendingStart, ui.lastImport = v, v
            Options.state.catPage = nil
            ns.Card.Refresh()
        end })
    local function hasPlan()
        return ns.App.db and ns.App.db.plans[ns.App.PendingPlan()]
    end
    note(g, "planUnavailable", grey(L["Select a plan first."]), hasPlan)
    -- One checkbox per category of the picked plan, in plan order, all checked until one is cleared.
    local SLOTS = 24
    local function picks()
        return ns.App.db and ns.App.Picks(ns.App.PendingPlan()) or {}
    end
    local function anyPicked()
        local list = picks()
        if #list < 2 then return true end
        for _, c in ipairs(list) do if c.picked and c.steps > 0 then return true end end
        return false
    end
    local function pages() return math.max(1, math.ceil(#picks() / SLOTS)) end
    local function page()
        if Options.state.pagePlan ~= hasPlan() then
            Options.state.pagePlan, Options.state.catPage = hasPlan(), nil
        end
        return math.min(Options.state.catPage or 0, pages() - 1)
    end
    local function at(i) return picks()[page() * SLOTS + i] end
    for i = 1, SLOTS do
        add(g, "cat" .. i, { type = "toggle", width = "full",
            name = function()
                local c = at(i)
                if not c then return "" end
                return c.steps == 1 and L["%s: 1 step"]:format(c.title) or L["%s: %d steps"]:format(c.title, c.steps)
            end,
            hidden = function() return #picks() < 2 or not at(i) end,
            get = function() local c = at(i); return c and c.picked end,
            set = function(_, v)
                local c = at(i)
                if c then ns.App.SetPick(ns.App.PendingPlan(), c.id, v); if ns.Card and ns.Card.Refresh then ns.Card.Refresh() end end
            end })
    end
    note(g, "pickNone", grey(L["Select at least one category."]), function() return anyPicked() end)
    add(g, "pickPage", { type = "description", fontSize = "small", width = "full",
        name = function()
            local n, first = #picks(), page() * SLOTS
            return grey(L["Showing %d to %d of %d."]:format(first + 1, math.min(n, first + SLOTS), n))
        end, hidden = function() return #picks() <= SLOTS end })
    add(g, "pickPrev", { type = "execute", width = 0.6, name = L["Previous page"],
        hidden = function() return #picks() <= SLOTS end, disabled = function() return page() == 0 end,
        func = function() Options.state.catPage = page() - 1; Options.Notify() end })
    add(g, "pickNext", { type = "execute", width = 0.6, name = L["Next page"],
        hidden = function() return #picks() <= SLOTS end, disabled = function() return page() >= pages() - 1 end,
        func = function() Options.state.catPage = page() + 1; Options.Notify() end })
    add(g, "start", { type = "execute", name = function()
            local rec = hasPlan()
            return rec and L["Start run · %s"]:format(ns.Slash.Esc(ns.App.ShortTitle(rec.plan.title, 32))) or L["Start run"]
        end,
        disabled = function() return not hasPlan() or not anyPicked() end,
        func = function() ns.Card.StartPicked() end })
    gap(g, "g2")
    add(g, "h_remove", { type = "header", name = L["Remove a plan"] })
    note(g, "removeHelp", grey(L["Unloading keeps saved runs and results. The built-in self-test remains available in Import."]))
    local askedPlan
    add(g, "remove", { type = "execute", name = L["Unload plan"],
        confirm = function()
            askedPlan = ns.App.db and ns.App.db.plans[ns.App.PendingPlan() or ""]
            return L["Unload this plan? Runs and results stay."]
        end,
        disabled = function() return not hasPlan() end,
        func = function()
            local addon = ns.App.PendingPlan()
            local asked = askedPlan
            askedPlan = nil
            if asked and asked ~= ns.App.db.plans[addon or ""] then
                ns.Slash.Print(L["The plan selection changed. Nothing was removed."]); return
            end
            ns.App.RemovePlan(addon)
            if ns.Card and ns.Card.Refresh then ns.Card.Refresh() end -- an open Start screen of the plan goes at once
            Options.Notify()
        end })
    return g
end

local function slider(group, key, name, desc)
    local k = ns.Settings.keys[key]
    return add(group, key, { type = "range", width = 1.5, name = name, desc = desc, min = k.min, max = k.max, step = 1,
        get = function() return ns.Settings.Get(key) end,
        set = function(_, v) ns.Settings.Set(key, v) end })
end

function Options.Appearance(order)
    local g = page(L["Appearance"], order)
    introduction(g, L["Checklist card"], L["Set size, opacity and position here. The card background is black."])
    add(g, "h_look", { type = "header", name = L["Size and opacity"] })
    slider(g, "card.scale", L["Scale"], L["Resize the card from 50 to 200 percent."])
    slider(g, "card.background-opacity", L["Background opacity"], L["The background is pure black. At 0 no background or border is drawn."])
    slider(g, "card.text-opacity", L["Text opacity"], L["Dim the card text."])
    gap(g, "g1")
    add(g, "h_pos", { type = "header", name = L["Position"] })
    note(g, "posHelp", grey(L["Drag the card to move it. Select Lock position to stop it moving."]))
    add(g, "card.locked", { type = "toggle", width = "full", name = L["Lock position"],
        get = function() return ns.Settings.Get("card.locked") end,
        set = function(_, v) ns.Settings.Set("card.locked", v) end })
    add(g, "reset", { type = "execute", name = L["Reset position"], func = function() ns.Settings.ResetPosition() end })
    note(g, "resetHelp", grey(L["Reset position changes only the position."]))
    gap(g, "g2")
    add(g, "h_sound", { type = "header", name = L["Sound"] })
    add(g, "card.sound", { type = "toggle", width = "full", name = L["Play result sounds"],
        desc = L["A short sound when a step gets its result, also while the card is hidden. The game's sound effects volume applies."],
        get = function() return ns.Settings.Get("card.sound") end,
        set = function(_, v) ns.Settings.Set("card.sound", v) end })
    return g
end

function Options.Advanced(order)
    local g = page(L["Advanced"], order)
    introduction(g, L["Runs, macro and troubleshooting"], L["Set how many runs to keep, the CT macro and the self-check, or collect a problem report. Choose a profile in Profiles."])
    add(g, "h_store", { type = "header", name = L["Stored runs"] })
    note(g, "storeHelp", grey(L["Set how many runs to keep. When you start a run, CheckThat deletes the oldest runs above this number. The current run of each character always stays."]))
    add(g, "runLimit", { type = "range", width = 1.5, name = L["Runs to keep"],
        min = ns.App.RUN_LIMIT.min, max = ns.App.RUN_LIMIT.max, step = 1,
        get = function() return ns.App.db and ns.App.RunLimit() or ns.App.RUN_LIMIT.default end,
        set = function(_, v)
            if not ns.App.db then return end
            ns.App.db.runLimit = v -- the slider fires while it is dragged: nothing is deleted until a run starts
            Options.Notify()
        end })
    gap(g, "g1b")
    add(g, "h_macro", { type = "header", name = L["Macro"] })
    add(g, "macroFollow", {
        type = "toggle", width = "full", name = L["Keep the CT macro on the current step"],
        get = function() return profile().macroFollow end,
        set = function(_, value)
            profile().macroFollow = value and true or false
            ns.App.Log("macroFollow " .. (value and "on" or "off"))
            if ns.Card then ns.Card.FollowMacro(true); ns.Card.Refresh() end
        end,
    })
    note(g, "macroFollowHelp", grey(L["CheckThat rewrites the CT macro with the commands of the current step. Put the macro on a bar and bind a key to it. The macro never records a result. You still press a result key. It changes only out of combat."]))
    gap(g, "g2")
    add(g, "h_selfcheck", { type = "header", name = L["Self-check"] })
    add(g, "loginCheck", {
        type = "toggle", width = "full", name = L["Run addon self-checks after login"],
        get = function() return profile().loginCheck end,
        set = function(_, value) profile().loginCheck = value and true or false; ns.App.Log("loginCheck " .. (value and "on" or "off")) end,
    })
    note(g, "loginCheckHelp", grey(L["After login and out of combat, CheckThat runs the self-checks that your imported plans name. It prints one line in chat. This runs code from other addons, so leave it off unless you test them. It takes effect at the next login."]))
    gap(g, "g3")
    add(g, "h_debug", { type = "header", name = L["Recording"] })
    add(g, "debug", {
        type = "toggle", width = "full", name = L["Enable debug recording"],
        get = function() return profile().debug end,
        set = function(_, value) profile().debug = value and true or false; ns.App.Log("debug " .. (value and "on" or "off")) end,
    })
    note(g, "debugHelp", grey(L["Turn recording on. Repeat the problem. Open the report. Press Ctrl+A, then Ctrl+C to copy it. Turn recording off."]))
    add(g, "h_report", { type = "header", name = L["Debug report"] })
    note(g, "reportHelp", grey(L["Review the recorded events before sharing them."]))
    add(g, "h_clear", { type = "header", name = L["Clear"] })
    note(g, "clearHelp", grey(L["Use /ct log clear to clear diagnostics after confirmation. Settings and saved runs stay the same."]))
    add(g, "clear", { type = "execute", name = L["Clear recording"], func = ns.Slash.ConfirmClear })
    add(g, "report", { type = "execute", width = 1.5, name = L["Show debug report"],
        func = function() ns.Export.Show(L["CheckThat debug report"], ns.Log.Report()) end })
    return g
end

function Options.Commands()
    return {
        { "ct", "/ct", L["Open the checklist."] },
        { "import", "/ct import", L["Paste a plan string."] },
        { "start", "/ct start <addon>", L["Start a run for an imported plan."] },
        { "debug", "/ct debug on", L["Record diagnostics while you repeat a problem."] },
        { "log", "/ct log", L["Copy the debug report to share it."] },
    }
end

function Options.About(order)
    local g = page(L["About"], order)
    add(g, "title", { type = "description", fontSize = "large", width = "full", name = L["CheckThat"] })
    note(g, "version", grey(L["Version %s"]:format(tostring(ns.version))))
    gap(g, "g0")
    text(g, "what", L["Guide a test run and record evidence for review."])
    gap(g, "g1")
    add(g, "h_cmds", { type = "header", name = L["Commands"] })
    local commands = Options.Commands()
    for _, c in ipairs(commands) do
        text(g, "cmd_" .. c[1], L["|cffdddddd%s|r  %s"]:format(c[2], grey(c[3])))
    end
    gap(g, "helpGap")
    add(g, "h_help", { type = "header", name = L["Find the right command"] })
    text(g, "helpAppearance", L["/ct help appearance - card settings and valid values."])
    text(g, "helpRuns", L["/ct help runs - importing plans, verdicts and exports."])
    text(g, "helpDiagnostics", L["/ct help diagnostics - recording, copying and clearing diagnostic reports."])
    note(g, "commandHelp", grey(L["Use /ct status to check settings. Use /ct get <key> to read a value. Use /ct set <key> <value> to change it."]))
    return g
end

Options.PAGES = { { "home", L["Home"] }, { "plans", L["Plans"] }, { "appearance", L["Appearance"] },
    { "advanced", L["Advanced"] }, { "profiles", L["Profiles"] }, { "about", L["About"] } }

function Options.Build()
    return {
        type = "group", name = L["CheckThat"], childGroups = "tree",
        args = { home = Options.Home(1), plans = Options.Plans(2), appearance = Options.Appearance(3),
            advanced = Options.Advanced(4), about = Options.About(5) },
    }
end

local built
function Options.Tree()
    if not built then built = Options.Build() end
    return built
end

local function formPage(lib, id, title, tab, keys)
    local args, items = Options.Tree().args[id].args, {}
    if not keys then
        keys = {}
        for key, widget in pairs(args) do keys[widget.order] = key end
    end
    local summary = id == "home" and "intro" or id == "plans" and "summary"
    if id == "plans" then
        local ordered = {}
        for _, key in ipairs(keys) do
            if key == "list" then
                ordered[#ordered+1], ordered[#ordered+2], ordered[#ordered+3] = "pick", "list", "import"
            elseif key ~= "pick" and key ~= "import" and key ~= "planUnavailable" and
                   (not key:match("^cat%d+$") or key=="cat1") then ordered[#ordered+1] = key end
        end
        keys = ordered
    end
    for _, key in ipairs(keys) do
        local widget = args[key]
        if key ~= summary and widget.name ~= " " then
            local item = { bind = { id, key } }
            if key=="pick" or key=="runPick" then
                item = {create=ns.SettingsUI.Selector(lib,widget,key=="pick" and planDetails or runDetails)}
            elseif key=="categories" or key=="cat1" then
                item = {create=ns.SettingsUI.CategoryRows(lib,args,id=="plans")}
            elseif key=="list" then
                item = {description=L["No plans are imported. Select Import a plan below."], visible=function() return not next(ns.App.db.plans) end}
            elseif widget.confirm then
                item.target = id == "plans" and function() return ns.App.db.plans[ns.App.PendingPlan()] end
                    or function() return ns.App.db.runs[Options.state.run] end
            end
            items[#items + 1] = item
        end
    end
    local page = assert(lib.NewFormPage({
        id = tab or id, title = title, app = APP, registry = registry, items = items,
        scope = ns.Settings.ProfileName, strings = {
            disabled = L["Unavailable"], unavailable = L["Unavailable"], stale = L["Selection changed. Try again."],
        },
    }))
    if summary then page.help = args[summary].name end
    return page
end

local function buildWindow(lib)
    if not registry then
        local bridge = assert(lib.NewSettingsRegistry())
        assert(bridge.Register(APP, Options.Tree))
        registry = bridge
    end
    local pages, categories = {}, {}
    for _, item in ipairs(Options.PAGES) do
        local id, title = item[1], item[2]
        local page
        if id == "profiles" then
            if lib.NewProfilesPage then
                local ok, result = pcall(lib.NewProfilesPage, { read = ns.Settings.ReadProfiles, apply = ns.Settings.ApplyProfile })
                if ok and type(result) == "table" and result.id == id and type(result.render) == "function" then page = result end
            end
            page = page or { id = id, title = title } -- LTT reserves this route and supplies the unavailable state.
        elseif id == "advanced" then
            page = assert(lib.NewTabbedPage({ id = id, title = title, scope = ns.Settings.ProfileName, tabs = {
                formPage(lib, id, L["Runs & macro"], "runs", {
                    "h_store", "storeHelp", "runLimit", "h_macro", "macroFollowHelp", "macroFollow",
                }),
                formPage(lib, id, L["Self-check"], "selfcheck", { "loginCheckHelp", "loginCheck" }),
                formPage(lib, id, L["Debug"], "debug", { "h_debug", "debugHelp", "debug", "h_report", "reportHelp", "report", "h_clear", "clearHelp", "clear" }),
            }}))
        elseif id == "appearance" or id == "about" then
            local ui = ns.SettingsUI
            local tabs = id == "appearance" and {
                { id = "card", title = L["Card"], render = ui.Appearance(lib) },
                { id = "sound", title = L["Sound"], render = ui.Appearance(lib, true) },
            } or {
                { id = "about", title = L["About"], render = ui.About(lib) },
                { id = "cli", title = L["CLI"], render = ui.CLI(lib) },
            }
            page = assert(lib.NewTabbedPage({ id = id, title = title, scope = ns.Settings.ProfileName, tabs = tabs }))
        else
            page = formPage(lib, id, title)
        end
        if page then
            if id == "home" or id == "plans" then page.group = L["Setup"]
            elseif id == "appearance" then page.group, page.help = L["Display"], L["Adjust the checklist card and result sounds."]
            elseif id == "advanced" then page.help = L["Manage saved runs, macro behavior and troubleshooting."]
            elseif id == "about" then page.help = L["Check the addon version, library providers and available commands."] end
            pages[#pages+1] = page
            categories[#categories+1] = { id = id, title = title }
        end
    end
    local view = assert(lib.NewSettingsWindow({
        native = true, app = APP, title = L["CheckThat"], icon = "Interface\\AddOns\\CheckThat\\Media\\icon.tga",
        addonTitle = L["Addon"],
        formLayout = { headings = "rule", actions = "flow", maxWidth = 600 },
        personalProfiles = true, popupRgb = {0, 0, 0},
        scope = function()
            local name = ns.Settings.ProfileName()
            local db = ns.addon.db
            local shown = name and lib.ProfileDisplayName and lib.ProfileDisplayName(name, db.keys and db.keys.char, db.sv and db.sv.profiles)
            return L["Profile: %s"]:format(shown or (name and ns.Slash.Esc(name)) or L["Unavailable"])
        end,
        pages = pages, recovery = {
            message = function(_, title) return L["Could not load %s. Try again or select another page."]:format(title) end,
            retry = L["Retry"],
            report = function(id, phase, err) ns.App.Log(("settings %s %s: %s"):format(id, phase, tostring(err))) end,
        },
    }))
    if lib.NewSettingsLauncher then
        local ok, result = pcall(lib.NewSettingsLauncher, view, {
            app = APP, title = L["CheckThat"], action = L["Open settings"], categories = categories, open = Options.Open,
        })
        if ok then launcher = result end
    end
    return view
end

local function settingsWindow()
    local lib, revision = ns.LTTProvider(18, "NewSettingsWindow", "NewFormPage", "NewSettingsRegistry", "NewTabbedPage")
    if window and (provider ~= lib or minor ~= revision or profiles ~= lib.NewProfilesPage or shell ~= lib.NewSettingsWindow) then
        window.Close()
        if launcher then launcher.Release() end
        if registry then registry.Release() end
        window, launcher, registry = nil, nil, nil
    end
    if window or not lib then return window end
    local ok, result = pcall(buildWindow, lib)
    if not ok then ns.App.Log("settings shell unavailable: " .. tostring(result)); return end
    window, provider, minor, profiles, shell = result, lib, revision, lib.NewProfilesPage, lib.NewSettingsWindow
    return window
end

function Options.Close()
    if window then window.Close() end
end

function Options.Open(pageName)
    if ns.Card and ns.Card.NoteOpen and ns.Card.NoteOpen() then
        ns.Slash.Print(L["Save or cancel the note first."])
        return false
    end
    local view = settingsWindow()
    if pageName == "profiles" and not (view and view.HasPage("profiles")) then
        ns.Slash.Print(L["Profile management is unavailable. Check the installed libraries and reload."])
        return false
    end
    if not view then ns.Slash.Print(L["Shared settings are unavailable."]); return false end
    ns.Adapter.CloseGameSettings()
    if (pageName or "home")=="home" and ns.App.db and not ns.App.db.runs[Options.state.run or ""] then
        local first = ns.App.Runs()[1]
        Options.state.run = first and first.id
    end
    return view.Open(pageName or "home")
end

function Options.IsOpen()
    return window and window.frame:IsVisible() or false
end

ns.Start(function(addon)
    for _, event in ipairs({ "OnProfileCopied", "OnProfileReset", "OnProfileDeleted" }) do
        addon.db.RegisterCallback(Options, event, function() Options.Notify() end)
    end
    settingsWindow()
end)
