-- Read-only evidence: addon debug logs and state probes. Never writes to another addon's data.
local _, ns = ...
local Evidence = {}
ns.Evidence = Evidence

Evidence.TAIL = 12 -- lines of a log kept as the position where an attempt opened

local function walk(root, path)
    local v = root
    for part in tostring(path or ""):gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part] ~= nil and v[part] or v[tonumber(part) or part]
    end
    return v
end
Evidence.walk = walk

-- A log source is { global = "KeepThatDB", path = "global.log", format = "strings"|"entries" }.
-- Returns an array of message strings, or nil when the log cannot be read. For format entries it also returns the
-- entries' times ({ t, msg }) when every entry has a number t, else nil.
function Evidence.ReadLog(src, env)
    env = env or _G
    if type(src) ~= "table" then return nil end
    local root = env[src.global]
    if type(root) ~= "table" then return nil end
    local list = walk(root, src.path)
    if type(list) ~= "table" then return nil end
    local out, times = {}, src.format == "entries" and {} or nil
    for i, e in ipairs(list) do
        if src.format == "entries" then
            out[i] = type(e) == "table" and tostring(e.msg) or tostring(e)
            local t = type(e) == "table" and e.t
            if times and type(t) == "number" then times[i] = t else times = nil end
        else out[i] = tostring(e) end
    end
    return out, times
end

-- Lines added after the snapshot. Logs repeat the same startup block each session, so find the boundary by
-- position: if the snapshot tail sits exactly at the snapshot length, nothing rolled and the boundary is there.
-- Otherwise (ring rolled) take the last match. Several matches (a repeated run leaves the same lines) make the
-- boundary inexact: a line may be missed, so an absence cannot be shown. Returns array, or nil when the
-- boundary cannot be located (treat as unverified).
-- cap is how many lines the log keeps, when the plan says (a bounded list that drops the oldest line at the cap).
-- times (from ReadLog) and snapshot.times are the lines' times. With both, a tail line matches only at the same
-- time, and a tail whose times are not all equal finds one place: a log's clock does not run back, so the same
-- lines at the same times cannot be written again later. That boundary is exact even in a full ring with repeated
-- blocks (#158). A tail written within one tick of the clock falls back to the rules without times.
-- Returns the new lines, whether the boundary is exact, and the index in current of the first new line.
function Evidence.NewLines(snapshot, current, cap, times)
    if not current then return nil end
    if snapshot and (snapshot.unavailable or snapshot.norun) then return nil end -- unreadable when the step (or run) opened, or no run position
    if not snapshot then return current, true, 1 end
    -- A position is { n = length, tail = last lines }; runs saved before it hold the whole log as an array.
    local n = snapshot.tail and snapshot.n or #snapshot
    local tail = snapshot.tail or snapshot
    if not n or n == 0 then return current, true, 1 end
    local k = math.min(Evidence.TAIL, n) -- a long tail: startup blocks repeat every session, so a short one is ambiguous
    local tl = #tail
    local st = snapshot.tail and snapshot.times
    if not (st and times and #st == tl) then st = nil end
    local function tailAt(last)
        if last < k or last > #current or tl < k then return false end
        for j = 1, k do
            if current[last - k + j] ~= tail[tl - k + j] then return false end
            if st and times[last - k + j] ~= st[tl - k + j] then return false end
        end
        return true
    end
    local last, found = nil, 0
    if tailAt(n) then last = n
    else
        for i = k, #current do
            if tailAt(i) then found = found + 1; last = i end
        end
        if found == 0 then return nil end
    end
    -- A full ring rolls with every new line, so a boundary found by search is normal. It holds when the tail is
    -- distinctive. A tail made of one repeated line (a flood) can also match lines written after the step opened,
    -- and then a line between could be missed: an absence cannot be shown.
    local seen, distinct = {}, 0
    for j = 1, k do
        local l = tail[tl - k + j]
        if not seen[l] then seen[l] = true; distinct = distinct + 1 end
    end
    local exact = found <= 1 and distinct >= math.ceil(k / 2)
    if st and st[tl - k + 1] ~= st[tl] then
        -- Timed: the place found is the only one, unless the clock ran back (two places found).
        local out = {}
        for i = last + 1, #current do out[#out + 1] = current[i] end
        return out, found <= 1, last + 1
    end
    -- A log that keeps cap lines and holds fewer has never dropped one, so a boundary at the snapshot position is
    -- certain, however alike the lines are.
    if not exact and cap and last == n and #current < cap then exact = true end
    -- A full ring that again reads the saved tail may have rolled all the way: new lines pushed the old ones out and the
    -- last of them repeat the tail. "Nothing new" is then not certain.
    if cap and last == n and #current >= cap then exact = false end
    local out = {}
    for i = last + 1, #current do out[#out + 1] = current[i] end
    return out, exact, last + 1
end

-- Where an assertion's window starts: the attempt's own position of the source, or for scope run a copy of the
-- position the run saved when it started (Evidence.Snapshot puts it under this key when the attempt opens).
local function posKey(a) return a.scope == "run" and ("@run " .. tostring(a.source)) or a.source end
Evidence.PosKey = posKey

-- An attempt that has positions but none for this source cannot say which lines are new.
local function missingPosition(a, snapshots)
    return a.scope ~= "session" and snapshots ~= nil and snapshots[posKey(a)] == nil
end

-- Why a saved position cannot be used, or nil when it can.
local function positionProblem(a, snapshots)
    if missingPosition(a, snapshots) then return "log position missing (the step opened without it)" end
    local p = snapshots and snapshots[posKey(a)]
    if p and p.norun then return "run has no start position (it started before CheckThat saved one)" end
    if p and p.unavailable then
        return a.scope == "run" and "log was not readable when the run started" or "log was not readable when the step opened"
    end
end

Evidence.TOO_LONG = "a log line took too long to check with this pattern"
Evidence.PENDING = "still checking the log (the card tries again)"
-- Why a line was left unchecked: "pending" (this pass had no time left) is the one a later pass can settle, so it wins.
local function skipReason(kind) return kind == "pending" and Evidence.PENDING or Evidence.TOO_LONG end
local function worse(kind, new)
    if kind == "pending" or new == "pending" then return "pending" end
    return new or kind
end

-- Matches a plan pattern against a whole line with Pattern.Find, which gives up at a step budget. Returns whether it matched and
-- whether the line was left unchecked. A pattern Lua cannot read (Plan.PatternProblem) is never run: a plan stored before the
-- rule, or made by hand, must not raise on every refresh. A line that took too long is neither a match nor a miss.
local function safeFind(text, pattern)
    local ok, found, why = pcall(ns.Pattern.Find, text, pattern) -- a pattern the validator missed raises: it is not checked either
    if ok then return found, why end
    return nil, "over"
end

local function patternFinds(text, pattern)
    if type(text) ~= "string" or ns.Plan.PatternProblem(pattern) then return false end
    local found, why = safeFind(text, pattern)
    if found == nil then return false, why end
    return found
end

-- Returns whether the line matches, and why it could not be checked ("over" or "pending") when it could not.
local function lineMatches(a, line)
    if a.equals then return line == a.equals end
    if a.contains then return type(a.contains) == "string" and line:find(a.contains, 1, true) ~= nil end
    if a.pattern then return patternFinds(line, a.pattern) end
    return false
end

-- Why an assertion's pattern cannot be run, or nil: the result is then unverified (also for an absence or a count), never a pass.
local function patternBlock(a)
    local why
    if a.kind == "log" then why = a.pattern ~= nil and ns.Plan.PatternProblem(a.pattern)
    elseif a.kind == "log-sequence" then
        for _, m in ipairs(type(a.sequence) == "table" and a.sequence or {}) do
            why = type(m) == "table" and m.pattern ~= nil and ns.Plan.PatternProblem(m.pattern)
            if why then break end
        end
    elseif a.op == "matches" then why = ns.Plan.PatternProblem(a.value) end
    return why and (why .. "; it was not run") or nil
end

-- The new lines of a source for an assertion: scope session reads the whole log. Returns lines and whether the
-- boundary is exact, or nil and the reason the log cannot be judged.
local function window(a, snapshots, plan, env)
    local src = plan.logs and plan.logs[a.source]
    if not src then return nil, "unknown log source" end
    local current, times = Evidence.ReadLog(src, env)
    if not current then return nil, "log not readable (is debug on and the addon loaded?)" end
    if a.scope == "session" then return current, true, src end
    local problem = positionProblem(a, snapshots)
    if problem then return nil, problem end
    local lines, exact = Evidence.NewLines(snapshots and snapshots[posKey(a)], current, src.cap, times)
    if not lines then return nil, "log rolled over; evidence lost" end
    return lines, exact, src
end

-- How many matched against a count. Too many fails. Too few is unverified, as the line can still arrive. A count
-- that allows none follows the rules of an absence check: the log must be readable with a known boundary, and
-- a log that is not quiet must show some new line, or it may simply be off.
-- skipped: lines a pattern could not check. A line it could not check may have matched, so an upper bound cannot be shown.
local function judgeCount(n, c, lines, exact, src, a, skipped, skipKind)
    local lo = c.exactly or c.min or 0
    local hi = c.exactly or c.max or math.huge
    if n > hi then return "fail", ("%d matched, at most %d allowed"):format(n, hi) end
    if n < lo then
        if skipped and skipped > 0 then return "unverified", skipReason(skipKind) end -- lines left unchecked may have matched
        return "unverified", ("%d matched, %d needed"):format(n, lo)
    end
    if skipped and skipped > 0 and hi ~= math.huge then return "unverified", skipReason(skipKind) end
    -- A boundary that is not exact may have hidden lines. An upper bound cannot be shown then.
    if hi ~= math.huge and a.scope ~= "session" and exact == false then return "unverified", "log rolled over; a count cannot be shown" end
    if n == 0 then
        if a.scope ~= "session" and exact == false then return "unverified", "log rolled over; a line that is absent cannot be shown" end
        if #lines == 0 and not (src and src.quiet) then return "unverified", "no new log lines (is debug on?)" end
    end
    return "pass"
end

-- What a check looked at, kept with a failed or unverified outcome so a reviewer (or any tool) can name the lines that
-- decided it. Built from the same lines the check judged. Positions n count from 1 inside that window: the lines
-- after the step opened, or the whole retained log for scope session. All values are cut and plain.
Evidence.HITS, Evidence.HIT_LEN, Evidence.RULE_LEN, Evidence.VALUE_LEN = 3, 200, 120, 80

local function cut(s, n)
    s = tostring(s):gsub("%c", " ")
    return #s > n and s:sub(1, n) or s
end

local function valText(v)
    if type(v) == "table" then
        local t = {}
        for i = 1, math.min(#v, 4) do t[i] = tostring(v[i]) end
        return "{" .. table.concat(t, ",") .. "}"
    end
    return tostring(v)
end

-- lit false leaves the plan's literals out ("…"): the shape of a rule is safe to hand to a tool that may not show log text.
local function matcherText(a, lit)
    local function q(s) return lit and cut(s, 60) or "…" end
    if a.equals ~= nil then return ('equals "%s"'):format(q(a.equals)) end
    if a.contains ~= nil then return ('contains "%s"'):format(q(a.contains)) end
    if a.pattern ~= nil then return ('pattern "%s"'):format(q(a.pattern)) end
    return "a line"
end

local function countText(c)
    if c.exactly ~= nil then return "exactly " .. tostring(c.exactly) end
    if c.min ~= nil and c.max ~= nil then return tostring(c.min) .. " to " .. tostring(c.max) end
    if c.min ~= nil then return "at least " .. tostring(c.min) end
    if c.max ~= nil then return "at most " .. tostring(c.max) end
    return "any number"
end

local function ruleOf(a, lit)
    local r
    if a.kind == "log" then
        local m = matcherText(a, lit)
        if a.count then r = "count " .. countText(a.count) .. ": " .. m
        elseif a.absent then r = "absent: " .. m
        else r = "present: " .. m end
    elseif a.kind == "log-sequence" then
        r = ("sequence of %d lines"):format(#(a.sequence or {}))
    elseif a.kind == "fact" then
        r = ("fact [%s] %s %s %s"):format(cut(a.addon, 30), cut(a.key, 40), tostring(a.op), lit and cut(valText(a.value), 40) or "…")
        if a.count then r = r .. ", count " .. countText(a.count) elseif a.which then r = r .. ", " .. tostring(a.which) end
    else
        local what = a.name or (a.id ~= nil and ("id " .. tostring(a.id))) or (a.bag ~= nil and ("bag " .. tostring(a.bag))) or ""
        r = (what ~= "" and "%s %s %s %s" or "%s%s %s %s"):format(tostring(a.probe), what ~= "" and cut(what, 40) or "", tostring(a.op), lit and cut(valText(a.value), 40) or "…")
    end
    return cut(r, Evidence.RULE_LEN)
end

local function baseDetail(a)
    -- A run-scoped check saves since = "run" and no scope: scope is a closed list that older readers check.
    local logish = a.kind == "log" or a.kind == "log-sequence" or a.kind == "fact"
    return { kind = a.kind, scope = logish and a.scope ~= "run" and (a.scope == "session" and "session" or "attempt") or nil,
             since = logish and a.scope == "run" and "run" or nil, source = a.source, label = a.label, rule = ruleOf(a, true), shape = ruleOf(a, false) }
end

-- The first HITS entries of positions pos (a list of window positions), starting at pos[from].
local function takeHits(lines, pos, from, extra)
    local hits = {}
    for k = from, math.min(#pos, from + Evidence.HITS - 1) do
        local i = pos[k]
        local h = { n = i, line = cut(lines[i], Evidence.HIT_LEN) }
        if extra then extra(h, k) end
        hits[#hits + 1] = h
    end
    return #hits > 0 and hits or nil
end

-- A count that went over its upper bound keeps the first line past the bound, then those after it.
local function overflowFrom(c, n, result)
    local hi = c and (c.exactly or c.max)
    if result == "fail" and hi and hi < n then return hi + 1 end
    return 1
end

local function describeLog(a, lines, result)
    local d = baseDetail(a)
    if not lines then return d end
    local pos, unchecked = {}, 0
    for i, l in ipairs(lines) do
        local hit, left = lineMatches(a, l)
        if hit then pos[#pos + 1] = i elseif left then unchecked = unchecked + 1 end
    end
    d.window, d.matched = #lines, #pos
    if unchecked > 0 then d.unchecked = unchecked end -- lines a pattern could not be run on: not counted as misses
    d.hits = takeHits(lines, pos, overflowFrom(a.count, #pos, result))
    return d
end

-- Result: "pass" | "fail" | "unverified", the reason, and (when wantDetail) what the check looked at.
local function judgeLog(a, lines, exact, src)
    if a.count then
        local n, skipped, kind = 0, 0, nil
        for _, l in ipairs(lines) do
            local hit, left = lineMatches(a, l)
            if hit then n = n + 1 elseif left then skipped = skipped + 1; kind = worse(kind, left) end
        end
        return judgeCount(n, a.count, lines, exact, src, a, skipped, kind)
    end
    if a.absent and a.scope ~= "session" and exact == false then
        for _, l in ipairs(lines) do if lineMatches(a, l) then return "fail", "a forbidden line appeared" end end
        return "unverified", "log rolled over; a line that is absent cannot be shown"
    end
    local found, skipped = nil, nil
    for _, l in ipairs(lines) do
        local hit, left = lineMatches(a, l)
        if hit then found = true; break end
        if left then skipped = worse(skipped, left) end
    end
    if a.absent then
        if found then return "fail", "a forbidden line appeared" end
        if skipped then return "unverified", skipReason(skipped) end
        if #lines == 0 and not src.quiet then return "unverified", "no new log lines (is debug on?)" end
        return "pass"
    end
    if found then return "pass" end
    return "unverified", skipped and skipReason(skipped) or "no matching log line"
end

local function errorLog(src)
    return ns.Errors and src and src.global == "CheckThatDB" and src.path == "global.errors"
end

function Evidence.CheckLog(a, snapshots, plan, env, wantDetail)
    local block = patternBlock(a)
    if block then return "unverified", block, wantDetail and baseDetail(a) or nil end
    local lines, exact, src = window(a, snapshots, plan, env)
    if not lines then return "unverified", exact, wantDetail and describeLog(a, nil) or nil end
    local r, why = judgeLog(a, lines, exact, src)
    -- An addon-specific pattern can exclude the coverage notice. Silence still proves nothing.
    if r == "pass" and errorLog(src) and (a.absent or (a.count and (a.count.exactly or a.count.max))) then
        local pos = snapshots and snapshots[posKey(a)]
        local blind = (pos and pos.blind) or ns.Errors.Blind()
        for _, line in ipairs(lines) do
            if line:find(ns.Errors.BLIND_NOTICE, 1, true) then blind = true; break end
        end
        if blind then r, why = "unverified", ns.Errors.BLIND_NOTICE end
    end
    return r, why, wantDetail and r ~= "pass" and describeLog(a, lines, r) or nil -- a pass keeps none: no second scan
end

-- A fact is stored as the line "[addon] key=value". The value reads as a boolean, a number, or else text.
function Evidence.ParseValue(text)
    if text == "true" then return true elseif text == "false" then return false end
    if text:match("^%-?%d+%.?%d*$") or text:match("^%-?%.%d+$") or text:match("^%-?%d*%.?%d+[eE][%+%-]?%d+$") then
        local n = tonumber(text)
        if n then return n end
    end
    return text
end

function Evidence.ParseFact(line)
    local addon, key, text = tostring(line):match("^%[([^%]]*)%] ([^=]+)=(.*)$")
    if not addon then return nil end
    return addon, key, Evidence.ParseValue(text)
end

-- Operators over a value x (from a probe or a fact), the plan's value v and the assertion a.
local function isnum(x) return type(x) == "number" end
local ops = {
    eq = function(x, v) return x == v end,
    ne = function(x, v) return x ~= v end,
    gt = function(x, v) return isnum(x) and isnum(v) and x > v end,
    ge = function(x, v) return isnum(x) and isnum(v) and x >= v end,
    lt = function(x, v) return isnum(x) and isnum(v) and x < v end,
    le = function(x, v) return isnum(x) and isnum(v) and x <= v end,
    contains = function(x, v) return type(x) == "string" and type(v) == "string" and x:find(v, 1, true) ~= nil end,
    exists = function(x) return x ~= nil end,
    missing = function(x) return x == nil end,
    between = function(x, v) return isnum(x) and type(v) == "table" and isnum(v[1]) and isnum(v[2]) and x >= v[1] and x <= v[2] end,
    approx = function(x, v, a) return isnum(x) and isnum(v) and isnum(a.tolerance) and math.abs(x - v) <= a.tolerance end,
    matches = function(x, v)
        return (patternFinds(x, v))
    end,
    type = function(x, v) return type(x) == v end,
    ["in"] = function(x, v)
        if type(v) ~= "table" then return false end
        for _, e in ipairs(v) do if e == x then return true end end
        return false
    end,
}
Evidence.Ops = ops

-- One number a probe reads: a missing function, a raising call or any other answer reads nil, never a guess.
local function readNumber(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or type(v) ~= "number" then return nil end
    return v
end

local function isSecret(env, v)
    if v == nil then return false end
    local f = type(env) == "table" and (rawget(env, "IsSecret") or rawget(env, "issecretvalue")) or nil
    if type(f) ~= "function" then return false end
    local ok, s = pcall(f, v)
    return ok and s and true or false
end

-- Closed registry of read-only probes. env supplies the game (or a fake). A value the game hides reads nil, never a guess.
function Evidence.Probe(a, env)
    env = env or _G
    if a.probe == "addon-loaded" then
        local f = env.IsAddOnLoaded or (env.C_AddOns and env.C_AddOns.IsAddOnLoaded)
        if not f then return nil end
        local r = f(a.name)
        if r == nil then return nil end
        return r and true or false
    elseif a.probe == "global-value" then
        local root = env[a.name]
        if isSecret(env, root) then return nil end
        if a.path == nil then return root end
        if type(root) ~= "table" then return nil end
        local v = walk(root, a.path) -- a stored false stays false
        if isSecret(env, v) then return nil end
        return v
    elseif a.probe == "frame-shown" then
        local ok, shown = pcall(function()
            local f = env[a.name]
            if isSecret(env, f) or type(f) ~= "table" then return nil end
            local vis
            if type(f.IsVisible) == "function" then vis = f:IsVisible()
            elseif type(f.IsShown) == "function" then vis = f:IsShown() end
            if vis == nil or isSecret(env, vis) then return nil end
            return vis and true or false
        end)
        if not ok then return nil end
        return shown
    end
    if a.probe == "money" then
        return readNumber(env.GetMoney)
    elseif a.probe == "bag-free-slots" then
        local read = env.ContainerFreeSlots
        if type(read) ~= "function" then return nil end
        if a.bag ~= nil then return readNumber(read, a.bag) end
        local total = 0
        for bag = 0, 4 do
            local free = readNumber(read, bag)
            if free == nil then return nil end -- one bag unreadable: the sum is unknown, never a smaller number
            total = total + free
        end
        return total
    elseif a.probe == "item-count" then
        if type(a.id) ~= "number" then return nil end
        return readNumber(env.ItemCount, a.id)
    elseif a.probe == "frame-text" then
        -- env.FrameText (the adapter) also reads a hidden value as nil. The cut is inside the guard too, so nothing can raise outside it.
        local ok, text = pcall(function()
            local t
            if type(env.FrameText) == "function" then
                t = env.FrameText(a.name)
            else
                local f = env[a.name]
                if type(f) ~= "table" or type(f.GetText) ~= "function" then return nil end
                t = f:GetText()
            end
            if type(t) ~= "string" then return nil end
            return cut(t, Evidence.VALUE_LEN)
        end)
        if not ok then return nil end
        return text
    elseif a.probe == "bind-location" then
        -- env.BindLocation (the adapter) reads GetBindLocation; a value that is not text reads nil.
        local ok, text = pcall(function()
            local t = type(env.BindLocation) == "function" and env.BindLocation() or nil
            if type(t) ~= "string" then return nil end
            return cut(t, Evidence.VALUE_LEN)
        end)
        if not ok then return nil end
        return text
    elseif a.probe == "in-combat" then
        -- env.InCombat (the adapter) reads InCombatLockdown: true or false, never a guess when the game cannot say.
        local read = env.InCombat
        if type(read) ~= "function" then return nil end
        local ok, v = pcall(read)
        if not ok or type(v) ~= "boolean" then return nil end
        return v
    elseif a.probe == "frame-rect" then
        if type(env.FrameRect) ~= "function" then return nil end
        local ok, v = pcall(env.FrameRect, a.name)
        return ok and type(v) == "string" and not isSecret(env, v) and cut(v, Evidence.VALUE_LEN) or nil
    elseif a.probe == "frame-overlap" then
        if type(env.FrameOverlap) ~= "function" then return nil end
        local ok, v = pcall(env.FrameOverlap, a.name, a.other)
        if not ok or type(v) ~= "boolean" or isSecret(env, v) then return nil end
        return v
    elseif a.probe == "frame-alpha" then
        return readNumber(env.FrameAlpha, a.name)
    elseif a.probe == "frame-strata" then
        if type(env.FrameStrata) ~= "function" then return nil end
        local ok, v = pcall(env.FrameStrata, a.name)
        return ok and type(v) == "string" and not isSecret(env, v) and cut(v, Evidence.VALUE_LEN) or nil
    elseif a.probe == "frame-texture" then
        if type(env.FrameTexture) ~= "function" then return nil end
        local ok, v = pcall(env.FrameTexture, a.name)
        return ok and type(v) == "string" and not isSecret(env, v) and cut(v, Evidence.VALUE_LEN) or nil
    elseif a.probe == "frame-enabled" then
        if type(env.FrameEnabled) ~= "function" then return nil end
        local ok, v = pcall(env.FrameEnabled, a.name)
        if not ok or type(v) ~= "boolean" or isSecret(env, v) then return nil end
        return v
    elseif a.probe == "cvar-value" then
        if type(env.CVarValue) ~= "function" then return nil end
        local ok, v = pcall(env.CVarValue, a.name)
        return ok and type(v) == "string" and not isSecret(env, v) and cut(v, Evidence.VALUE_LEN) or nil
    elseif a.probe == "tooltip-line" then
        if type(env.TooltipLine) ~= "function" then return nil end
        local ok, v = pcall(env.TooltipLine, a.name, a.line)
        return ok and type(v) == "string" and not isSecret(env, v) and cut(v, Evidence.VALUE_LEN) or nil
    elseif a.probe == "is-secure" then
        if type(env.IsSecure) ~= "function" then return nil end
        local ok, v = pcall(env.IsSecure, a.name, a.key)
        if not ok or type(v) ~= "boolean" or isSecret(env, v) then return nil end
        return v
    end
end

-- Ordered matches: each item must appear after the previous one in the attempt window.
function Evidence.CheckSequence(a, snapshots, plan, env, wantDetail)
    local function bad(why, lines) return "unverified", why, wantDetail and (function() local d = baseDetail(a); if lines then d.window = #lines end; return d end)() or nil end
    local block = patternBlock(a)
    if block then return bad(block) end
    local src = plan.logs and plan.logs[a.source]
    if not src then return bad("unknown log source") end
    local current, times = Evidence.ReadLog(src, env)
    if not current then return bad("log not readable (is debug on and the addon loaded?)") end
    if a.scope ~= "session" then
        local problem = positionProblem(a, snapshots)
        if problem then return bad(problem) end
    end
    local lines, first
    if a.scope == "session" then
        lines, first = current, 1
    else
        local _
        lines, _, first = Evidence.NewLines(snapshots and snapshots[posKey(a)], current, src.cap, times) -- the second value is whether the boundary is exact
    end
    if not lines then return bad("log rolled over; evidence lost") end
    for _, m in ipairs(type(a.sequence) == "table" and a.sequence or {}) do
        if type(m) == "table" and m.within ~= nil then return Evidence.CheckTimedSequence(a, lines, first, times, wantDetail) end
    end
    local want, lastAt = 1, nil
    local skipped, unchecked = nil, 0
    for i, l in ipairs(lines) do
        if want <= #a.sequence then
            local hit, left = lineMatches(a.sequence[want], l)
            if hit then want = want + 1; lastAt = i elseif left then skipped = worse(skipped, left); unchecked = unchecked + 1 end
        end
    end
    local done = want > #a.sequence
    local d
    if wantDetail and not done then
        d = baseDetail(a)
        d.window, d.matched = #lines, want - 1
        if lastAt then d.hits = { { item = want - 1, n = lastAt, line = cut(lines[lastAt], Evidence.HIT_LEN) } } end
        if not done then d.stoppedAt = want end
        if unchecked > 0 then d.unchecked = unchecked end
    end
    if done then return "pass", nil, d end
    return "unverified", skipped and skipReason(skipped) or ("sequence stopped at item %d"):format(want), d
end

-- A timed log-sequence: an item's within (whole seconds) holds its line to at most that many seconds after the line of
-- the item before it. The chain goes forward: each item keeps every line it can reach from a placed line of the item
-- before it, paired with the latest such line (the one that leaves the least time), so an early match that leaves too
-- little time gives way to a later one. The first item with no reachable line is where the sequence stopped. A log that
-- keeps no time for every line of the window, or whose clock runs back in it, cannot judge the check: it is unverified.
function Evidence.CheckTimedSequence(a, lines, first, times, wantDetail)
    local open, unchecked = nil, 0 -- lines a pattern could not be run on, as in the untimed path: not counted as misses
    local function detail(matched, stopped)
        if not wantDetail then return nil end
        local d = baseDetail(a)
        d.window, d.matched = #lines, matched
        if stopped then d.stoppedAt = stopped end
        if unchecked > 0 then d.unchecked = unchecked end
        return d
    end
    local function stop(item, matched) -- a line left unchecked may have matched, so its reason wins, as in CheckSequence
        return "unverified", open and skipReason(open) or ("sequence stopped at item %d"):format(item), detail(matched, item)
    end
    local function bad(why) return "unverified", why, detail(0) end
    local at
    if times then
        at = {}
        for i = 1, #lines do
            local t = times[(first or 1) + i - 1]
            if type(t) ~= "number" then at = nil; break end
            at[i] = t
        end
    end
    if not at then return bad("this log keeps no time for these lines, so a within check cannot be judged") end
    for i = 2, #at do
        if at[i] < at[i - 1] then return bad("this log's clock runs back in these lines, so a within check cannot be judged") end
    end
    local hits = {}
    for k, m in ipairs(a.sequence) do
        local mine = {}
        for i, line in ipairs(lines) do
            local hit, left = lineMatches(m, line)
            if hit then mine[#mine + 1] = i elseif left then open = worse(open, left); unchecked = unchecked + 1 end
        end
        hits[k] = mine
    end
    local last = #a.sequence
    local placed = hits[1] -- the lines each item can end on, in order
    if #placed == 0 then return stop(1, 0) end
    for k = 2, last do
        local gap = a.sequence[k].within
        local now, p = {}, 0
        for _, j in ipairs(hits[k]) do
            while p < #placed and placed[p + 1] < j do p = p + 1 end -- placed[p]: the latest placed line before j
            if p > 0 and (not gap or at[j] - at[placed[p]] <= gap) then now[#now + 1] = j end
        end
        if #now == 0 then return stop(k, k - 1) end
        placed = now
    end
    return "pass", nil, detail(last)
end

-- A fact assertion. No fact is unverified, facts that break the operator fail. With count, the facts that pass
-- the operator are counted. The operator missing passes when no fact arrived.
local function describeFact(a, lines, cands, op, result)
    local d = baseDetail(a)
    d.window = #lines
    local okpos, badpos = {}, {}
    for k, c in ipairs(cands) do if op(c.v, Evidence.AsTarget(a, c.v), a) then okpos[#okpos + 1] = k else badpos[#badpos + 1] = k end end
    d.matched = #okpos
    local function pick(ks, from)
        local pos = {}
        for _, k in ipairs(ks) do pos[#pos + 1] = cands[k].n end
        return takeHits(lines, pos, from or 1, function(h, j) h.value = cut(valText(cands[ks[j]].v), Evidence.VALUE_LEN) end)
    end
    local all = {}
    for k = 1, #cands do all[k] = k end
    if a.count then
        d.hits = pick(okpos, overflowFrom(a.count, #okpos, result))
    elseif a.op == "missing" then
        d.matched = #cands
        d.hits = pick(all)
    elseif #cands > 0 then
        local which = a.which or "last"
        if which == "last" then d.hits = pick({ #cands })
        elseif which == "any" then d.hits = pick(badpos, math.max(1, #badpos - Evidence.HITS + 1))   -- the last rejected facts
        elseif result ~= "pass" then d.hits = pick(badpos)   -- all: facts that broke the operator
        end
    end
    return d
end

function Evidence.CheckFact(a, snapshots, plan, env, wantDetail)
    local op = ops[a.op]
    if not op then return "unverified", "unknown op", wantDetail and baseDetail(a) or nil end
    local block = patternBlock(a)
    if block then return "unverified", block, wantDetail and baseDetail(a) or nil end
    local lines, exact, src = window(a, snapshots, plan, env)
    if not lines then return "unverified", exact, wantDetail and baseDetail(a) or nil end
    local values, cands = {}, {}
    for i, l in ipairs(lines) do
        local addon, key, v = Evidence.ParseFact(l)
        if addon == a.addon and key == a.key then values[#values + 1] = v; cands[#cands + 1] = { n = i, v = v } end
    end
    -- A pattern that cannot be run on a value (it took too long, or this pass ran out of time) leaves that value open: not a match, not a miss.
    local usePattern = a.op == "matches" and ns.Plan.PatternProblem(a.value) == nil
    local function eval(v)
        if usePattern and type(v) == "string" then
            local found, why = safeFind(v, a.value)
            if found == nil then return nil, why end
            return found
        end
        return op(v, Evidence.AsTarget(a, v), a) and true or false
    end
    local r, why
    local verdicts, open, unchecked = {}, nil, 0
    for i, v in ipairs(values) do
        local res, left = eval(v)
        verdicts[i] = res
        if res == nil then open = worse(open, left); unchecked = unchecked + 1 end
    end
    if a.count then
        local n, skipped = 0, 0
        for i = 1, #values do if verdicts[i] then n = n + 1 elseif verdicts[i] == nil then skipped = skipped + 1 end end
        r, why = judgeCount(n, a.count, lines, exact, src, a, skipped, open)
    elseif a.op == "missing" then
        if #values > 0 then r, why = "fail", "the fact arrived"
        else r, why = judgeCount(0, { exactly = 0 }, lines, exact, src, a) end
    elseif #values == 0 then
        r, why = "unverified", "no matching fact"
    else
        local which = a.which or "last"
        if which == "last" then
            local last = verdicts[#values]
            if last == nil then r, why = "unverified", skipReason(open)
            elseif last then r = "pass" else r, why = "fail", "the last fact did not match" end
        else
            local any, all = false, true
            for i = 1, #values do
                if verdicts[i] then any = true elseif verdicts[i] == false then all = false end
            end
            if which == "any" then
                if any then r = "pass" -- a value that matched wins, whatever another did
                elseif open then r, why = "unverified", skipReason(open)
                elseif a.scope ~= "session" and exact == false then r, why = "unverified", "log rolled over; a fact that could match may be lost"
                else r, why = "fail", "no fact matched" end
            elseif not all then r, why = "fail", "a fact did not match" -- a value that broke it decides, whatever another did
            elseif open then r, why = "unverified", skipReason(open)
            elseif a.scope ~= "session" and exact == false then
                r, why = "unverified", "log rolled over; a fact that could contradict may be lost"
            else r = "pass" end
        end
    end
    local detail = wantDetail and r ~= "pass" and describeFact(a, lines, cands, op, r) or nil
    if detail and unchecked > 0 then detail.unchecked = unchecked end
    return r, why, detail
end

-- Probes that read the game: nil is a value the game did not give, never "not there", so exists cannot judge it.
local GAME_READ = { money = true, ["bag-free-slots"] = true, ["item-count"] = true, ["frame-text"] = true, ["bind-location"] = true, ["in-combat"] = true }
function Evidence.CheckState(a, env, wantDetail)
    local d = wantDetail and baseDetail(a) or nil -- cheap: no log scan; dropped by the caller for a pass
    if not ns.Plan.PROBES[a.probe] then return "unverified", "unknown probe", d end
    local op = ops[a.op]
    if not op then return "unverified", "unknown op", d end
    local block = patternBlock(a)
    if block then return "unverified", block, d end
    local x = Evidence.Probe(a, env)
    if a.op == "matches" and type(x) == "string" and ns.Plan.PatternProblem(a.value) == nil then
        local found, why = safeFind(x, a.value)
        if found == nil then return "unverified", skipReason(why), d end
    end
    -- The player's money is personal (CTProbe records it by type only), so a check of it never saves the amount.
    if d and x ~= nil and a.probe ~= "money" then d.observed = type(x) == "table" and "table" or cut(tostring(x), Evidence.VALUE_LEN) end
    if a.op == "missing" then -- a path that is not there, in a global that is
        local root = a.probe == "global-value" and a.path and (env or _G)[a.name]
        if type(root) ~= "table" then return "unverified", "value unavailable", d end
    elseif x == nil and (a.op ~= "exists" or GAME_READ[a.probe]) then return "unverified", "value unavailable", d end -- a game read never guesses
    return op(x, Evidence.AsTarget(a, x), a) and "pass" or "fail", nil, d
end

-- Values carried from one step to a later one (#225). A log check with a pattern may name a capture: when it passes, the
-- value its pattern captured (the first capture, or the whole match when the pattern has none) on the last matching line
-- of its window is kept on the attempt. A later step's check reads it as {name} in equals, contains, pattern or value.
-- Only a name the plan captures is a placeholder: any other {text} stays as it is, so a plan without capture is unchanged.
local namesCache = setmetatable({}, { __mode = "k" })
-- The set of names the plan's checks capture (empty when none).
function Evidence.CaptureNames(plan)
    if type(plan) ~= "table" then return {} end
    local hit = namesCache[plan]
    if hit then return hit end
    hit = {}
    for _, sec in ipairs(type(plan.sections) == "table" and plan.sections or {}) do
        for _, st in ipairs(type(sec) == "table" and type(sec.steps) == "table" and sec.steps or {}) do
            for _, a in ipairs(type(st) == "table" and type(st.assertions) == "table" and st.assertions or {}) do
                if type(a) == "table" and type(a.capture) == "string" then hit[a.capture] = true end
            end
        end
    end
    namesCache[plan] = hit
    return hit
end

local FILLED = { "equals", "contains", "pattern" }
-- Calls fn(text, isPattern, set) for each text of a check that may hold a placeholder; set(new) replaces it in a copy.
local function eachText(a, fn)
    for _, k in ipairs(FILLED) do if type(a[k]) == "string" then fn(a, k, k == "pattern") end end
    if type(a.sequence) == "table" then
        for _, m in ipairs(a.sequence) do
            if type(m) == "table" then for _, k in ipairs(FILLED) do if type(m[k]) == "string" then fn(m, k, k == "pattern") end end end
        end
    end
    if a.kind == "fact" or a.kind == "state" then
        if type(a.value) == "string" then fn(a, "value", a.op == "matches", true) end
        if type(a.value) == "table" then for i, v in ipairs(a.value) do if type(v) == "string" then fn(a.value, i, false, true) end end end
    end
end

-- The capture names a check reads, in order, each once.
function Evidence.Uses(a, plan)
    local names, out, seen = Evidence.CaptureNames(plan), {}, {}
    if type(a) ~= "table" or not next(names) then return out end
    eachText(a, function(box, k)
        for n in box[k]:gmatch("{([%w_]+)}") do
            if names[n] and not seen[n] then seen[n] = true; out[#out + 1] = n end
        end
    end)
    return out
end

local function copyDeep(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copyDeep(x) end
    return o
end

-- The check with each {name} the plan captures replaced by its value in caps ({ name = text }). A pattern gets the value with
-- its magic characters escaped. A value stays text; valueFilled marks it, so the check compares it as the type of what it reads
-- (Evidence.AsTarget): a number for a number, true or false for a boolean, text for text.
-- Returns the check itself when it uses no capture, or nil and the first name that has no value.
function Evidence.Fill(a, plan, caps)
    local uses = Evidence.Uses(a, plan)
    if #uses == 0 then return a end
    for _, n in ipairs(uses) do
        if type(caps) ~= "table" or type(caps[n]) ~= "string" then return nil, n end
    end
    local b = copyDeep(a)
    local names = Evidence.CaptureNames(plan)
    eachText(b, function(box, k, isPattern, isValue)
        local s = box[k]
        if isValue then b.valueFilled = true end
        box[k] = s:gsub("{([%w_]+)}", function(n)
            if not names[n] then return nil end
            local v = caps[n]
            return isPattern and v:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0") or v
        end)
    end)
    return b
end

-- A filled value v (text) as the type of x, the value a check read, so a captured "5102" equals a fact 5102 and a frame's
-- text "5102" alike. A list is converted item by item. Text that does not read as that type stays text, which never equals it.
local function asType(v, x)
    if type(v) ~= "string" then return v end
    if type(x) == "number" then
        local p = Evidence.ParseValue(v)
        return type(p) == "number" and p or v
    end
    if type(x) == "boolean" then
        if v == "true" then return true elseif v == "false" then return false end
    end
    return v
end
local AS_TEXT = { contains = true, matches = true, type = true, exists = true, missing = true } -- operators that read text or no value
function Evidence.AsTarget(a, x)
    if not a.valueFilled or AS_TEXT[a.op] then return a.value end
    if type(a.value) == "table" then
        local o = {}
        for i, v in ipairs(a.value) do o[i] = asType(v, x) end
        return o
    end
    return asType(a.value, x)
end

-- Why a check that reads a capture without a value cannot be judged.
function Evidence.NoValue(name)
    return ("no value for {%s}: no step of this run captured it"):format(tostring(name))
end

-- The value a passing capture check took: the first capture of its pattern on the last matching line of its window, or the
-- whole match when the pattern has none. Control characters become spaces; cut to VALUE_LEN. nil when no line matches.
-- Only a line Pattern.Find already matched within its budget is matched again for the value.
function Evidence.Captured(a, snapshots, plan, env)
    if type(a) ~= "table" or a.kind ~= "log" or type(a.pattern) ~= "string" or a.absent or ns.Plan.PatternProblem(a.pattern) then return nil end
    local lines = window(a, snapshots, plan, env)
    if not lines then return nil end
    for i = #lines, 1, -1 do
        local l = lines[i]
        if type(l) == "string" and patternFinds(l, a.pattern) then
            local ok, v = pcall(string.match, l, a.pattern)
            if not ok or v == nil then return nil end
            return cut(tostring(v), ns.Plan.CAPTURE_LEN or Evidence.VALUE_LEN)
        end
    end
    return nil
end

-- Ephemeral snapshot assertion (API_VERSION 5, #479): evaluates in-memory snapshot without storing raw tables in runs.
function Evidence.CheckSnapshot(a, wantDetail)
    local v = ns.Entries and ns.Entries.GetSnapshot(a.addon, a.key, a.path) or nil
    local op = Evidence.Ops[a.op]
    if not op then return "unverified", "unknown op " .. tostring(a.op), wantDetail and baseDetail(a) or nil end
    local d = wantDetail and baseDetail(a) or nil
    if d then d.observed = v ~= nil and cut(valText(v), Evidence.VALUE_LEN) or nil end
    if a.op == "exists" or a.op == "missing" then
        local ok = op(v)
        return ok and "pass" or "fail", not ok and ("snapshot %s.%s %s"):format(tostring(a.addon), tostring(a.key), a.op) or nil, d
    end
    if v == nil then return "unverified", ("snapshot %s.%s not available"):format(tostring(a.addon), tostring(a.key)), d end
    local ok = op(v, Evidence.AsTarget(a, v), a)
    if ok == nil then return "unverified", Evidence.TOO_LONG, d end
    return ok and "pass" or "fail", not ok and ("snapshot %s.%s was %s"):format(tostring(a.addon), tostring(a.key), valText(v)) or nil, d
end

-- Result, reason and, with wantDetail, the record of what the check looked at (see describeLog).
local function check(a, snapshots, plan, env, wantDetail)
    if a.kind == "log" then return Evidence.CheckLog(a, snapshots, plan, env, wantDetail) end
    if a.kind == "log-sequence" then return Evidence.CheckSequence(a, snapshots, plan, env, wantDetail) end
    if a.kind == "fact" then return Evidence.CheckFact(a, snapshots, plan, env, wantDetail) end
    if a.kind == "snapshot" then return Evidence.CheckSnapshot(a, wantDetail) end
    return Evidence.CheckState(a, env, wantDetail)
end
-- What records a result judges every line: no allowance, so a result never says "still checking" (only the live card does, in Preview).
-- caps: the values earlier steps of the run captured ({ name = text }); a check that reads one with no value is unverified.
function Evidence.Check(a, snapshots, plan, env, wantDetail, caps)
    local b, missing = Evidence.Fill(a, plan, caps)
    if not b then return "unverified", Evidence.NoValue(missing), wantDetail and baseDetail(a) or nil end
    return ns.Pattern.Unmetered(check, b, snapshots, plan, env, wantDetail)
end

-- Live view of the required checks of a step, without recording anything. Each item:
-- { label, state } where state is "met", "waiting", "bad" or "later" (an absence check is judged when the verdict is recorded).
local function preview(step, snapshots, plan, env, caps)
    local items = {}
    for _, given in ipairs(step.assertions or {}) do
        if not given.diagnostic then
            local a = Evidence.Fill(given, plan, caps)
            local item = { assertion = given, label = given.label }
            local upper = a and type(a.count) == "table" and (a.count.exactly ~= nil or a.count.max ~= nil)
            if not a then item.state = "waiting" -- a capture it reads has no value yet: never met, never bad
            elseif a.absent or upper or (a.kind == "fact" and a.op == "missing") then
                -- Judged at the verdict, but a line that already broke it cannot be taken back: show that at once.
                item.state = check(a, snapshots, plan, env) == "fail" and "bad" or "later"
                item.timed = true -- an automatic step judges it when its timeout ends
            else
                local r = check(a, snapshots, plan, env)
                item.state = (r == "pass" and "met") or (r == "fail" and "bad") or "waiting"
            end
            items[#items + 1] = item
        end
    end
    return items
end
function Evidence.Preview(step, snapshots, plan, env, caps)
    return ns.Pattern.Pass(preview, step, snapshots, plan, env, caps)
end

Evidence.EXCERPT, Evidence.EXCERPT_LEN = 20, 200 -- lines kept for each source of a failed attempt, and their length

-- The first new lines of each log the step checks, for the saved record of a failed or unverified attempt:
-- { [source] = { line, ... } }, or nil when there are none. Lines are cut. A log that cannot be read or whose
-- boundary is lost adds nothing. Reads only.
function Evidence.Excerpt(step, snapshots, plan, env)
    local out, any = {}, false
    for _, a in ipairs(step and step.assertions or {}) do
        local name = a.source
        local src = name and plan.logs and plan.logs[name]
        -- An excerpt starts where the step opened, so a run-scoped check (its window starts at the run) adds none.
        if src and not out[name] and snapshots and snapshots[name] and (a.kind == "log" or a.kind == "log-sequence" or a.kind == "fact") and a.scope ~= "session" and a.scope ~= "run" then
            local current, times = Evidence.ReadLog(src, env)
            local lines = current and Evidence.NewLines(snapshots[name], current, src.cap, times)
            if lines and #lines > 0 then
                local kept = {}
                for i = 1, math.min(#lines, Evidence.EXCERPT) do kept[i] = lines[i]:sub(1, Evidence.EXCERPT_LEN) end
                out[name], any = kept, true
            end
        end
    end
    return any and out or nil
end

local function logKind(a) return a.kind == "log" or a.kind == "log-sequence" or a.kind == "fact" end

-- Where one log stands now: { n, tail }, or { unavailable = true } when it cannot be read. An unreadable log is
-- not an empty one: marking it keeps old lines from counting as new later.
local function position(plan, env, name)
    local src = plan.logs and plan.logs[name]
    local lines, times
    if src then lines, times = Evidence.ReadLog(src, env) end
    if not lines then return { unavailable = true } end
    local tail, tt = {}, times and {} or nil
    for i = math.max(1, #lines - Evidence.TAIL + 1), #lines do
        tail[#tail + 1] = lines[i]
        if tt then tt[#tt + 1] = times[i] end
    end
    local blind = errorLog(src) and ns.Errors.Blind() or nil
    return { n = #lines, tail = tail, times = tt, blind = blind }
end

local function copyPos(p)
    local o = { n = p.n, unavailable = p.unavailable, blind = p.blind }
    if p.tail then o.tail = {}; for i, l in ipairs(p.tail) do o.tail[i] = l end end
    if p.times then o.times = {}; for i, t in ipairs(p.times) do o.times[i] = t end end
    return o
end

-- Where the logs a step checks stand when its attempt opens: { [source] = { n, tail } }. Only logs that an
-- attempt-scoped assertion of the step names are recorded. A run-scoped assertion gets a copy of the run's start
-- position (runSnaps) under its own key, or { norun = true } when the run saved none (it started before 0.21.0).
function Evidence.Snapshot(plan, env, step, runSnaps)
    local snaps = {}
    for _, a in ipairs(step and step.assertions or {}) do
        local name = a.source
        if logKind(a) and a.scope ~= "session" and name then
            local key = posKey(a)
            if not snaps[key] then
                if a.scope == "run" then
                    local p = type(runSnaps) == "table" and runSnaps[name]
                    snaps[key] = p and copyPos(p) or { norun = true }
                else
                    snaps[key] = position(plan, env, name)
                end
            end
        end
    end
    return snaps
end

-- Where the logs that a run-scoped assertion of the plan names stand when the run starts: { [source] = { n, tail } }.
function Evidence.RunSnapshot(plan, env)
    local snaps = {}
    for _, sec in ipairs(plan.sections or {}) do
        for _, st in ipairs(sec.steps or {}) do
            for _, a in ipairs(st.assertions or {}) do
                if logKind(a) and a.scope == "run" and a.source and not snaps[a.source] then snaps[a.source] = position(plan, env, a.source) end
            end
        end
    end
    return snaps
end

