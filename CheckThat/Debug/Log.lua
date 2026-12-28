-- Bounded debug log, and the text of /ct log. Lines are "[area] message". State lives in a table the
-- caller binds (the saved global.log) so tests need no game.
local _, ns = ...

local Log = { MAX = 300, failures = {} }
ns.Log = Log

local store, enabled, clock = nil, function() return false end, function() return 0 end
local logger, factory, pendingMessage, debugSetter, stopping, pendingClear

function Log.CancelClear()
    if pendingClear then pendingClear() end
end

local function activeLogger()
    local lib = ns.LTTProvider and ns.LTTProvider(14, "NewLogger")
    local new = store and lib and lib.NewLogger
    if new ~= factory then
        Log.CancelClear()
        factory, logger = new, nil
        if new then
            local ok, bound = pcall(new, { addon = "CheckThat", limit = Log.MAX,
                entries = function() return store.entries end,
                recording = function() return not stopping and enabled() and true or false end,
                debug = function() return enabled() and true or false end,
                setDebug = function(on) debugSetter(on) end,
                clock = function() return clock() or 0 end,
                timestamp = function()
                    local stamp = ns.Adapter.LogTimestamp()
                    if stamp then return stamp end
                    -- Offline or an unavailable display clock. Never substitute
                    -- this display stamp for the bound evidence clock.
                    local t = math.floor(clock() or 0)
                    return ("%02d:%02d:%02d"):format(math.floor(t / 3600) % 24, math.floor(t / 60) % 60, t % 60)
                end,
                level = "DEBUG",
                onChange = function(action)
                    if action == "append" and pendingMessage then
                        local entry = store.entries[#store.entries]
                        -- Preserve the evidence payload read by already-compiled plans and
                        -- prior clients. Keep the shared display line on the same record.
                        entry.display, entry.msg = entry.msg, pendingMessage
                    end
                end,
            })
            if ok then logger = bound end
        end
    end
    return logger
end

-- store = { entries = {...} }; isEnabled() says whether recording is on; clk() gives the time.
function Log.Bind(s, isEnabled, clk)
    Log.CancelClear()
    logger, factory = nil, nil
    store = s
    store.entries = store.entries or {}
    enabled = isEnabled or enabled
    clock = clk or clock
end

function Log.Enabled()
    local log = activeLogger()
    if log then return log.IsEnabled("INFO") end
    return store ~= nil and enabled() and true or false
end

local function write(level, area, message)
    if not store or not enabled() then return end
    area, message = tostring(area), tostring(message)
    local legacy = ("[%s] %s"):format(area, message)
    local log = activeLogger()
    if log then
        if not log.IsEnabled(level) then return end
        local displayArea = area:gsub("[%c|%[%]]", " ")
        local display = message:gsub("%c", function(c) return ("\\x%02X"):format(c:byte()) end)
        pendingMessage = legacy
        log.Log(level, displayArea:find("%S") and displayArea or "Log", display:find("%S") and display or "(empty)")
        pendingMessage = nil
        return
    end
    local e = store.entries
    e[#e + 1] = { t = clock() or 0, msg = legacy }
    while #e > Log.MAX do table.remove(e, 1) end
end

function Log.Record(area, message) write("INFO", area, message) end

-- A failure that turned something off for the session. Kept for the report even when recording is off.
function Log.Failure(area, message)
    Log.failures[#Log.failures + 1] = { area = tostring(area), message = tostring(message) }
    write("ERROR", area, "FAILED: " .. tostring(message))
end

function Log.Entries() return store and store.entries or {} end

function Log.SetDebug(on, setter)
    local log = activeLogger()
    if not log then setter(on); return false end
    -- The old off command stopped recording before logging; keep that history.
    pendingMessage, debugSetter, stopping = "[ct] debug on", setter, not on
    local ok, err = log.HandleCommand(on and "debug on" or "debug off")
    pendingMessage, debugSetter, stopping = nil, nil, nil
    return ok, not ok and err or nil
end

function Log.ShowReport(show)
    local log = activeLogger()
    if log then return log.HandleCommand("log", { show = show }) end
    show()
    return true
end

-- Clears the recorded lines and failures only. Plans, runs and settings stay.
function Log.Clear()
    Log.CancelClear()
    local log = activeLogger()
    if log then
        if not log.Clear() then return false end
    elseif store then store.entries = {} end
    Log.failures = {}
    return true
end

function Log.ConfirmClear(confirm, cleared)
    Log.CancelClear()
    local log = activeLogger()
    local bound, entries = store, store and store.entries
    local function ask(accept, cancel)
        local function invalidate()
            if pendingClear ~= invalidate then return end
            pendingClear = nil
            if cancel then cancel() end
        end
        pendingClear = invalidate
        local function acceptCurrent()
            if pendingClear ~= invalidate then return end
            if activeLogger() ~= log or pendingClear ~= invalidate or store ~= bound or store and store.entries ~= entries then
                invalidate(); return
            end
            pendingClear = nil
            if accept() then
                Log.failures = {}
                if cleared then cleared() end
            end
        end
        local shown = confirm(acceptCurrent, invalidate)
        if not shown then invalidate() end
        return shown
    end
    if log then return log.HandleCommand("log clear", { confirmClear = ask }) end
    return ask(Log.Clear)
end

-- Never traverse extension tables from another version of the profile.
local function settingsLines(profile, defaults, prefix, out)
    local keys = {}
    for key in pairs(defaults) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local v, path = profile[key], prefix .. key
        if type(v) == type(defaults[key]) then
            if type(v) == "table" then settingsLines(v, defaults[key], path .. ".", out)
            else out[#out + 1] = ("  %s = %s"):format(path, tostring(v)) end
        end
    end
end

local function versionReport()
    local pins = ns.LibThatThatPins
    if type(pins) ~= "table" or #pins == 0 then return end
    local lib = ns.LTTProvider and ns.LTTProvider(14, "VersionReport")
    if lib then
        local ok, report = pcall(lib.VersionReport, pins)
        if ok and type(report) == "string" and report ~= "" then
            return (report:gsub(" source=", " embeddedRevision="):gsub(" sha256=", " embeddedSHA256="))
        end
    end
    -- Keep known embedded metadata available even when the shared helper cannot run.
    local lines = {}
    for i, pin in ipairs(pins) do
        local active
        if type(LibStub) == "table" then
            local ok, provider, minor = pcall(LibStub.GetLibrary, LibStub, pin.major, true)
            if ok and type(provider) == "table" and type(minor) == "number" and minor >= 0 and minor % 1 == 0 then
                active = minor
            end
        end
        local status = not active and "missing" or active < pin.minor and "older"
            or active > pin.minor and "newer" or "matching"
        lines[i] = ("%s embedded=%d active=%s status=%s embeddedRevision=%s embeddedSHA256=%s activeSource=unknown"):format(
            pin.major, pin.minor, active or "-", status, pin.revision or "unknown", pin.sha256 or "unknown")
    end
    return table.concat(lines, "\n")
end

-- The report text. English only (debug output is not translated).
function Log.Report()
    local out = { ("CheckThat %s, client %s, build %s"):format(tostring(ns.version),
        ns.App and ns.App.Client() or "?", ns.App and ns.App.Build() or "?"), "", "Settings:" }
    local db = ns.addon and ns.addon.db
    if db then
        out[#out + 1] = "  profile = " .. tostring(ns.Settings.ProfileName())
        settingsLines(db.profile, ns.defaults.profile, "", out)
        local themes = ns.Settings.Themes()
        if themes then
            local look = themes.Look()
            out[#out + 1] = ("  look = %s%s, opacity %s, text %s, icons %s, scale %s, own color %s"):format(themes.Selected(),
                themes.Joined() and " (all compatible addons)" or "", tostring(look.opacity or 1), tostring(look.textOpacity or 1),
                tostring(look.iconOpacity or 1), tostring(look.scale or 1), look.color and "yes" or "no")
        end
        for _, key in ipairs({ "pos", "trackerPos" }) do
            local point = db.profile.card and db.profile.card[key]
            if type(point) == "table" then
                for i = 1, 4 do
                    if type(point[i]) == (i < 3 and "string" or "number") then
                        out[#out+1] = ("  card.%s.%d = %s"):format(key, i, tostring(point[i]))
                    end
                end
            end
        end
    end
    out[#out + 1] = "  presentation contract = v1"
    local versions = versionReport()
    if versions then
        out[#out + 1] = ""
        out[#out + 1] = "Libraries (embedded provenance; active source unknown):"
        out[#out + 1] = versions
    end
    out[#out + 1] = ""
    out[#out + 1] = "Run: " .. (ns.App and ns.App.db and ns.App.Status() or "none")
    if ns.App and ns.App.db then
        local _, ctx = ns.App.Current()
        if ctx then
            local reads = ns.App.PlanReads(ctx.plan)
            out[#out + 1] = "Plan reads: " .. (#reads > 0 and table.concat(reads, ", ") or "none")
            local offered, missing = ns.App.CommandsCheck(ctx.plan)
            if #offered + #missing > 0 then
                out[#out + 1] = ("Plan commands: offered %s; not offered %s"):format(#offered > 0 and table.concat(offered, ", ") or "none", #missing > 0 and table.concat(missing, ", ") or "none")
            end
        end
    end
    if ns.App and ns.App.db then
        local runs, plans = 0, 0
        for _ in pairs(ns.App.db.runs) do runs = runs + 1 end
        for _ in pairs(ns.App.db.planStore) do plans = plans + 1 end
        local stored = ("Stored: %d runs (limit %d), %d plan copies"):format(runs, ns.App.RunLimit(), plans)
        out[#out + 1] = stored
        local rev = ns.App.db.dbRev
        out[#out + 1] = ("Saved data: rev %s%s"):format(tostring(rev), type(rev) == "number" and rev > ns.App.DB_REV and (" (newer than this version's %d, left as it is)"):format(ns.App.DB_REV) or "")
        local newer = ns.App.FutureCount()
        out[#out + 1] = ("Run format: ct %d, revision %d, written by %s%s"):format(ns.Run.MAJOR, ns.Run.FORMAT_REV, tostring(ns.version),
            newer > 0 and (", %d saved run(s) from a newer CheckThat kept untouched"):format(newer) or "")
        if ns.Facts then out[#out + 1] = ("Facts: %d, last: %s"):format(ns.Facts.Count(), ns.Facts.Last() or "none") end
        local rows, overall = ns.App.Categories()
        if rows then
            out[#out + 1] = "Categories: overall " .. overall
            for _, r in ipairs(rows) do
                out[#out + 1] = ("  %s: %s%s, %d of %d done"):format(r.id, r.state, r.picked and "" or " (not picked)", r.counts.resolved, r.counts.total)
            end
        end
        if ns.Errors then
            out[#out + 1] = ("Errors: %d recorded, handler: %s, coverage: %s"):format(ns.Errors.Count(), ns.Errors.HookState(), ns.Errors.Coverage())
            if ns.Blocked then out[#out + 1] = ("Blocked actions: %d recorded"):format(ns.Blocked.Count()) end
            local stack = ns.Errors.LastStack()
            if stack then out[#out + 1] = "Last error stack: " .. stack end
        end
        ns.App.Log("report requested: " .. stored)
    end
    out[#out + 1] = ""
    out[#out + 1] = "Failures:"
    if #Log.failures == 0 then out[#out + 1] = "  none" end
    for _, f in ipairs(Log.failures) do out[#out + 1] = ("  [%s] %s"):format(f.area, f.message) end
    out[#out + 1] = ""
    out[#out + 1] = ("Log (%s, last %d lines):"):format(Log.Enabled() and "recording" or "recording off", Log.MAX)
    local log, entries = activeLogger(), Log.Entries()
    local lines = log and log.Lines(Log.MAX)
    for i = math.max(1, #entries - Log.MAX + 1), #entries do
        local entry = entries[i]
        local line = lines and lines[i - math.max(0, #entries - Log.MAX)] or (type(entry) == "table" and entry.msg or entry)
        if type(entry) == "table" and type(entry.display) == "string" then
            out[#out + 1] = entry.display
        elseif type(entry) == "table" and type(entry.t) == "number" then
            out[#out + 1] = ("[%.0f] %s"):format(entry.t, tostring(line))
        else out[#out + 1] = tostring(line) end
    end
    return table.concat(out, "\n")
end
