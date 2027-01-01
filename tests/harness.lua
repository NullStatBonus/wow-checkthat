-- Shared test setup. Each tests/test_*.lua starts with:
--   local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- and ends with finish(). Run one file with: luajit tests/test_json.lua   (from the repository root).
local H = {}
local rawprint = print
-- A previous client can hide require. The runner passes its loader privately.
local require = require or ...
local jitutil, upvalue = require("jit.util"), debug.getupvalue
-- Loading the allocator adds table.new to the host library. Keep it private.
local newTable
do
    local original, loaded = table.new, package.loaded["table.new"]
    newTable = require("table.new")
    table.new, package.loaded["table.new"] = original, loaded
end
local ret0 = jitutil.funcbc(function() end, 1) % 256
function H.emptyBody(fn)
    if type(fn) ~= "function" then return false end
    local info = jitutil.funcinfo(fn)
    if info.source and info.source:match("tests/fake_uisource%.lua$") then
        for i = 1, info.upvalues do
            local name, value = upvalue(fn, i)
            if name == "inner" and type(value) == "function" then fn = value; info = jitutil.funcinfo(fn); break end
        end
    end
    return info.bytecodes == 2 and jitutil.funcbc(fn, 1) % 256 == ret0
end
-- Only empty extension points get an observer. A client override can have real behavior.
local function observeHooks(st)
    st.emptyHooks = {}
    st.clientHooks = st.clientHooks or {}
    local function observe(t, key, path)
        local fn = type(t)=="table" and rawget(t,key)
        if H.emptyBody(fn) then
            local function notify(...)
                if st.onDefault then st.onDefault(path,...) end
                return fn(...)
            end
            st.emptyHooks[notify] = fn
            rawset(t,key,notify)
            st.clientHooks[path] = true
        end
    end
    for path in pairs(st.clientHooks) do
        local name,key = path:match("^([^.]+)%.([^.]+)$")
        observe(rawget(_G,name or "_G"),key or path,path)
    end
    -- BenchmarkUtil explicitly asks derived benchmarks to implement these.
    for key in ("OnStart OnIterationStart OnIterationFinish OnFinish RunIteration"):gmatch("%w+") do
        local path = "ScriptBenchmarkMixin."..key
        if st.installedFrom[path] == "blizzard-ui" then
            observe(rawget(_G,"ScriptBenchmarkMixin"),key,path)
        end
    end
    -- Reviewed empty dialog callbacks. Only observe the installed stock provider.
    local dialogs = rawget(_G, "StaticPopupDialogs")
    if not dialogs or not st.uiSource then return end
    local callbacks = {
        OnAccept = "ERROR_CINEMATIC ERR_SOR_STARTING_EXPERIENCE_INCOMPLETE GAMEMENU_EXTERNALEVENT_FAILURE",
        OnButton1 = "ON_BATTLEFIELD_AUTO_QUEUE_EJECT",
        OnButton3 = "GAME_SETTINGS_CONFIRM_DISCARD ON_BATTLEFIELD_AUTO_QUEUE ON_WORLD_PVP_QUEUE",
        OnCancel = [[
            CONFIRM_DELETE_EQUIPMENT_SET CONFIRM_DELETE_TRANSMOG_CUSTOM_SET
            CONFIRM_DELETING_CHARACTER_SPECIFIC_BINDINGS CONFIRM_GLYPH_PLACEMENT CONFIRM_GLYPH_REMOVAL
            CONFIRM_GUILD_RENAME_REFUND CONFIRM_HIGH_COST_ITEM CONFIRM_OVERWRITE_EQUIPMENT_SET
            CONFIRM_PURCHASE_GUILD_RENAME CONFIRM_PURCHASE_NONREFUNDABLE_ITEM CONFIRM_PURCHASE_TOKEN_ITEM
            CONFIRM_REDOCK_CHAT CONFIRM_RESET_TEXTTOSPEECH_SETTINGS CONFIRM_SAVE_EQUIPMENT_SET
            CONFIRM_TEAM_DISBAND ERROR_CINEMATIC ERR_SOR_STARTING_EXPERIENCE_INCOMPLETE
            GAME_SETTINGS_APPLY_DEFAULTS GUILD_IMPEACH
        ]],
        OnHide = [[
            CONFIRM_HIGH_COST_ITEM CONFIRM_PURCHASE_NONREFUNDABLE_ITEM CONFIRM_PURCHASE_TOKEN_ITEM
            CONFIRM_UPGRADE_ITEM
        ]],
        OnShow = [[
            CONFIRM_PURCHASE_NONREFUNDABLE_ITEM CONFIRM_PURCHASE_TOKEN_ITEM CONFIRM_REFUND_MAX_ARENA_POINTS
            CONFIRM_REFUND_MAX_HONOR CONFIRM_REFUND_MAX_HONOR_AND_ARENA EXTERNAL_LINK
        ]],
    }
    for field, names in pairs(callbacks) do
        for key in names:gmatch("%S+") do
            local path = "StaticPopupDialogs."..key.."."..field
            if st.installedFrom[path] == "blizzard-ui" then
                observe(rawget(dialogs,key),field,path)
            end
        end
    end
end
-- Read once: a strict client (H.applySurface) removes loadfile and dofile, as the game has neither.
local hostLoadfile = loadfile
-- Read once too: a strict client hides io and package from _G, and the recordings are decoded on first use, while an addon runs.
local hostIo, hostOs, hostPackage = io, os, rawget(_G, "package")
-- The fake client's own modules (tests/fake_*.lua) and CheckThat's Json.lua compile once per process: the runner loads this harness afresh for
-- each run, so the compiled chunks live in package.loaded. Each call of a chunk still runs it anew. Any other path is read each time.
local chunkCache = {}
do
    local pkg = rawget(_G, "package")
    if type(pkg) == "table" and type(pkg.loaded) == "table" then
        pkg.loaded["checkthat.chunks"] = pkg.loaded["checkthat.chunks"] or {}
        chunkCache = pkg.loaded["checkthat.chunks"]
    end
end
-- Our own test suite keeps its decoded JSON files (tests/decoded_json.lua). Off unless the Makefile names a folder.
local decodedJson
do
    local dir = hostOs.getenv("CT_DECODED")
    local chunk = dir and dir ~= "" and hostLoadfile((debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]+$") or ".") .. "/decoded_json.lua")
    decodedJson = chunk and chunk()(dir, hostIo, hostOs) or nil
end
local function loadfile(path, ...)
    if select("#", ...) > 0 or type(path) ~= "string" or not (path:find("[/\\]fake_[%w_]+%.lua$") or path:find("[/\\]Model[/\\]Json%.lua$")) then
        return hostLoadfile(path, ...)
    end
    local fn = chunkCache[path]
    if fn then return fn end
    local err
    fn, err = hostLoadfile(path)
    -- A missing model would silently leave census stubs in its place.
    if not fn and path:find("[/\\]fake_[%w_]+%.lua$") then error(err or ("cannot load " .. path), 2) end
    if fn and path:find("Json%.lua$") then
        local chunk = fn
        fn = function(name, ns, ...)
            local result = chunk(name, ns, ...)
            if type(ns) == "table" and ns.Json then
                if decodedJson then
                    ns.Json.Decode = decodedJson(ns.Json.Decode)
                else
                    local bc = H.binCache and H.binCache()
                    if bc and bc.enabled() then ns.Json.Decode = bc.wrapJsonDecode(ns.Json.Decode, 65536) end
                end
            end
            return result
        end
    end
    if fn then chunkCache[path] = fn end
    return fn, err
end
-- The host's newproxy, read before a level 9 run wraps it to count the finalizers addon code makes: the fake client's own proxies
-- (tests/fake_secure.lua's restricted tables) use this one, so they do not count as the addon's (tools/entry_runner.lua).
H.hostNewproxy = newproxy
H.hostSetfenv, H.hostGetfenv = debug.setfenv, debug.getfenv
local osdate, osclock, ostime0 = os.date, os.clock, os.time
-- The folder of this file: the level 8 modules (fake_*.lua) sit beside it.
local here = (debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]+$") or ".")
function H.binCache()
    local loaded = type(hostPackage) == "table" and hostPackage.loaded
    local bc = loaded and loaded["checkthat.binCache"]
    if bc == nil then
        local fn = hostLoadfile(here .. "/../tools/bin_cache.lua")
        bc = fn and fn() or false
        if loaded then loaded["checkthat.binCache"] = bc end
    end
    return bc or nil
end
do H.binCache() end
local debug = debug -- read now: a strict run hides debug from addon code, and the nil-read hook and debugstack still need it

-- Plain helpers the game defines and addons rely on: a stub that returns nothing would break them. The Lua ones follow
-- Blizzard_SharedXMLBase (TableUtil, MathUtil, FunctionUtil, Color, EnvironmentUtil) and Blizzard_SharedXML/ColorUtil; the C ones
-- (wipe, strsplit, strtrim, strjoin, strconcat) follow the wiki's pages for them (docs/contracts.md).
local function argError(n, fname, want, v)
    error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, fname, want, type(v) == "nil" and "no value" or type(v)), 3)
end
local function str(n, fname, v) -- what a C string argument takes: a string, or a number as its text
    if type(v) == "number" then return tostring(v) end
    if type(v) ~= "string" then argError(n, fname, "string", v) end
    return v
end
local function charSet(chars) return "[" .. chars:gsub("[%]%^%-%%]", "%%%0") .. "]" end
local function trim(s, chars, name, left, right)
    s = str(1, name, s)
    local set = charSet(chars ~= nil and str(2, name, chars) or " \t\r\n")
    if set == "[]" then return s end
    if left then s = s:gsub("^" .. set .. "+", "") end
    if right then s = s:gsub(set .. "+$", "") end
    return s
end
local COLOR = {} -- ColorMixin
-- string.format as the game reads it (#389; measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M6): "%2$s %1$s" takes
-- its arguments by position (a spec with no number takes the argument after the last spec, a numbered one counts as a spec too, "%0$s" is text);
-- %s takes a string or a number and raises "string expected, got <type>" for any other value or none; a number spec reads a missing or
-- non-numeric argument as 0; "%d" raises "integer overflow attempting to store <n>" from 2^31; an unknown or unfinished spec raises
-- "invalid option in `format'". The errors name the function '?'. LuaJIT's own string.format is used for each spec after that.
-- The functions of LuaJIT itself. Every copy of this file shares them, because a client can start inside another one, which has replaced them.
H.host = hostPackage and hostPackage.loaded["checkthat.host"] or { format = string.format, upper = string.upper, bit = rawget(_G, "bit") }
if hostPackage then hostPackage.loaded["checkthat.host"] = H.host end
local rawFormat = H.host.format
local NUMBER_SPECS, formats = {}, {}
for c in ("cdioxXeEfgGu"):gmatch(".") do NUMBER_SPECS[c] = true end
local function parseFormat(fmt)
    local items, pos = {}, 1
    while true do
        local s = fmt:find("%", pos, true)
        if not s then items[#items + 1] = fmt:sub(pos); break end
        if s > pos then items[#items + 1] = fmt:sub(pos, s - 1) end
        if fmt:sub(s + 1, s + 1) == "%" then
            items[#items + 1] = "%"; pos = s + 2
        elseif fmt:find("^0%$", s + 1) then
            items[#items + 1] = "%0$"; pos = s + 3
        else
            local n = fmt:match("^(%d+)%$", s + 1)
            local from = n and s + 1 + #n + 1 or s + 1
            local flags, width, prec, conv = fmt:match("^([%-+ #0]*)(%d*)(%.?%d*)(%a?)", from)
            local len = #flags + #width + #prec + #conv
            if conv == "" or not (NUMBER_SPECS[conv] or conv == "s" or conv == "q") or #width > 2 or #prec > 3 then
                items[#items + 1] = { bad = true }; break
            end
            items[#items + 1] = { index = n and tonumber(n), spec = "%" .. flags .. width .. prec .. conv, conv = conv }
            pos = from + len
        end
    end
    return items
end
local rawUpper = H.host.upper
-- Measured on both clients (CTSample strings, #1108): strupper, which Blizzard's Compat.lua takes from string.upper, writes "é" as "É". The other
-- letters with accents of Latin-1 are inferred (gap M8).
function H.gameUpper(s)
    if type(s) ~= "string" and type(s) ~= "number" then error(("bad argument #1 to '?' (string expected, got %s)"):format(s == nil and "no value" or type(s)), 2) end
    return (rawUpper(s):gsub("\195([\160-\190])", function(c) if c ~= "\183" then return "\195" .. string.char(c:byte() - 32) end end))
end
function H.gameFormat(fmt, ...)
    if type(fmt) == "number" then fmt = tostring(fmt) end
    if type(fmt) ~= "string" then error(("bad argument #1 to '?' (string expected, got %s)"):format(type(fmt) == "nil" and "no value" or type(fmt)), 2) end
    local items = formats[fmt]
    if not items then items = parseFormat(fmt); formats[fmt] = items end
    local n, out, seq = select("#", ...), {}, 0
    for i = 1, #items do
        local it = items[i]
        if type(it) == "string" then out[#out + 1] = it
        elseif it.bad then error("invalid option in `format'", 2)
        else
            seq = seq + 1
            local idx = it.index or seq
            local v = idx >= 1 and idx <= n and (select(idx, ...)) or nil
            if it.conv == "s" or it.conv == "q" then
                if type(v) == "number" then v = tostring(v) end
                if type(v) ~= "string" then
                    error(("bad argument #%d to '?' (string expected, got %s)"):format(idx + 1, (idx > n or idx < 1) and "no value" or type(v)), 2)
                end
            else
                v = tonumber(v) or 0
                if (it.conv == "d" or it.conv == "i") and (v >= 2 ^ 31 or v < -2 ^ 31) then
                    error(("integer overflow attempting to store %.14g"):format(v), 2)
                end
            end
            if it.conv == "c" and v == 0 then
                out[#out + 1] = ""
            else
                -- Measured (CTSample strings, #1108): a negative number has 32 bits in hexadecimal.
                if H.hex32 and (it.conv == "x" or it.conv == "X") and v <= -1 and v >= -2 ^ 31 then v = math.ceil(v) % 2 ^ 32 end
                out[#out + 1] = rawFormat(it.spec, v)
            end
        end
    end
    return table.concat(out)
end
-- debugstack(start, count1, count2) in the game's line form (#389): each Lua frame reads "[Interface/AddOns/<Folder>/<file>]:<line>:
-- in function ...", the form BugGrabber's stack shows (docs/contracts.md, measured on Forever 1.60.1); the wiki page API debugstack
-- gives only "file.lua:2: in function a" and "..." between the first count1 and last count2 lines. A path under an addon folder the
-- runner registered in H.addonRoots (folder path -> folder name) is rewritten; any other path stays as it is. Starts at the caller.
H.addonRoots = {}
local function gamePath(src)
    if src:sub(1, 1) ~= "@" then return src end
    local path = src:sub(2)
    for root, name in pairs(H.addonRoots) do
        if path:sub(1, #root + 1) == root .. "/" then return "Interface/AddOns/" .. name .. path:sub(#root + 1) end
    end
    local rest = path:match("[/\\]AddOns[/\\](.*)$")
    return rest and ("Interface/AddOns/" .. rest) or path
end
local POSITION = "^(%a?:?[^:\n\"]+):(%d+): (.*)$"
-- The path of an error's text in the game's form: no path of this machine goes into a report.
local function reportPath(src)
    local p = gamePath(src)
    if p:sub(1, 3) == "..." then -- the host cut a long path
        for _, name in pairs(H.addonRoots) do
            local _, stop = p:find("/" .. name .. "/", 1, true)
            if stop then return "Interface/AddOns/" .. name .. p:sub(stop) end
        end
        return p:match("[^/\\]*$")
    end
    if p:find("^[/\\]") or p:find("^%a:[/\\]") then return p:match("[^/\\]*$") end
    return p
end
function H.errorText(e)
    local out, rest = "", tostring(e)
    while true do -- an error that a coroutine passes on names both places
        local path, line, more = rest:match(POSITION)
        if not path then return out .. rest end
        out, rest = out .. reportPath("@" .. path) .. ":" .. line .. ": ", more
    end
end
local modelSource = "@" .. here .. "/"
-- Whether a chunk name or an error's path is the addon's or the test's. The host cuts a long path in an error to "...<its end>".
local function addonPath(path, st)
    if st.testPrefix and path:sub(1, #st.testPrefix - 1) == st.testPrefix:sub(2) then return true end
    for root, name in pairs(H.addonRoots) do
        if path:sub(1, #root + 1) == root .. "/" or path:sub(1, #root + 3) == "./" .. root .. "/"
            or path:sub(1, 3) == "..." and path:find("/" .. name .. "/", 1, true) then return true end
    end
    return false
end
-- Where the error e started (#1154): true when the addon or the test raised it, then its place. Call it from an xpcall message handler,
-- while the stack is there. It is the addon's when the innermost Lua frame is, when e's own position names its code (error(text, 2), a
-- coroutine), or when the fake client rejects the addon's own call without a position. st.lastError keeps the origin of the last error for
-- the fake client's own rethrow, after the stack is gone.
function H.errorSite(e, st)
    local first, named, caller
    local text = type(e) == "string" and e or ""
    local reporter = _G.geterrorhandler and _G.geterrorhandler()
    for level = 3, 60 do
        local i = debug.getinfo(level, "Slf")
        if not i then break end
        if i.what ~= "C" and i.func ~= reporter and i.func ~= st.errorHandler and i.func ~= _G.CallErrorHandler then
            first = first or i
            if not caller and i.source:sub(1, #modelSource) ~= modelSource then caller = i end
            local at = i.short_src .. ":" .. tostring(i.currentline) .. ":"
            if not named and text:sub(1, #at) == at then named = i end
        end
    end
    local model = not first or first.source:sub(1, #modelSource) == modelSource
    local noted = st.lastError
    if model and noted and rawequal(e, noted.value) then return noted.addon, noted.at end
    local origin = named or first
    local path, line, rest = text:match(POSITION)
    local place, addon
    local at, on, more = path, line, rest
    while at do -- a coroutine's error names both places
        if addonPath(at, st) then addon, place = true, reportPath("@" .. at) .. ":" .. on; break end
        at, on, more = more:match(POSITION)
    end
    addon = addon or first and addonPath(first.source:sub(2), st) or false
    if not addon and model and not path and caller and addonPath(caller.source:sub(2), st) then addon, origin = true, caller end
    if addon and first and not named and addonPath(first.source:sub(2), st) then origin = first end
    if not place then place = origin and ("%s:%d"):format(reportPath(origin.source), origin.currentline) or "?" end
    st.lastError = { value = e, at = place, addon = addon }
    return addon, place
end
-- For a call whose error goes to the error handler after the stack is gone: notes the origin and passes the error on.
function H.noteError(e)
    if H.errorState then H.errorSite(e, H.errorState) end
    return e
end
function H.debugstack(start, count1, count2)
    start, count1, count2 = tonumber(start) or 1, tonumber(count1) or 12, tonumber(count2) or 10
    local lines, level = {}, 1 + math.max(start, 1)
    while true do
        local i = debug.getinfo(level, "Slnf")
        if not i then break end
        local name = i.name and ("'" .. i.name .. "'") or ("<" .. gamePath(i.source) .. ":" .. tostring(i.linedefined) .. ">")
        -- measured (CTProbe v14, Era and Forever, gap M9): the chunk's own frame reads "in main chunk"
        if i.what == "main" then lines[#lines + 1] = ("[%s]:%d: in main chunk"):format(gamePath(i.source), i.currentline)
        elseif i.what == "C" then lines[#lines + 1] = "[C]: in function " .. name
        else lines[#lines + 1] = ("[%s]:%d: in function %s"):format(gamePath(i.source), i.currentline, name) end
        level = level + 1
    end
    if #lines > count1 + count2 then
        local cut = {}
        for k = 1, count1 do cut[#cut + 1] = lines[k] end
        cut[#cut + 1] = "..."
        for k = #lines - count2 + 1, #lines do cut[#cut + 1] = lines[k] end
        lines = cut
    end
    -- measured: every line ends with a newline except a cut one whose last line is "..." (debugstack(1, 1, 0) reads "[C]: in function 'pcall'\n...")
    return table.concat(lines, "\n") .. (#lines > 0 and lines[#lines] ~= "..." and "\n" or "")
end

local HELPERS = {
    Mixin = function(o, ...) for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end; return o end,
    -- CopyTable(settings, shallow): a deep copy unless shallow; a table inside itself recurses until the stack runs out, as the game's does
    CopyTable = function(t, shallow)
        local function copy(s)
            local c = {}
            for k, v in pairs(s) do if type(v) == "table" and not shallow then c[k] = copy(v) else c[k] = v end end
            return c
        end
        return copy(t)
    end,
    tContains = function(t, v) for _, x in pairs(t) do if x == v then return true end end; return false end,
    tIndexOf = function(t, v) for i, x in ipairs(t) do if x == v then return i end end end,
    tInvert = function(t) local out = {}; for k, v in pairs(t) do out[v] = k end; return out end,
    tDeleteItem = function(t, v)
        local size = #t
        for i = size, 1, -1 do if t[i] == v then table.remove(t, i) end end
        return size - #t
    end,
    tInsertUnique = function(t, v)
        for _, x in pairs(t) do if x == v then return nil end end
        table.insert(t, v)
        return #t
    end,
    tAppendAll = function(t, list) for _, v in ipairs(list) do table.insert(t, v) end end,
    tUnorderedRemove = function(t, i) if i ~= #t then t[i] = t[#t] end; table.remove(t) end,
    tFilter = function(t, pred, isIndexTable)
        local out = {}
        if isIndexTable then for _, v in ipairs(t) do if pred(v) then out[#out + 1] = v end end
        else for k, v in pairs(t) do if pred(v) then out[k] = v end end end
        return out
    end,
    -- wipe(t): empties t in place and returns it; the metatable stays
    wipe = function(t)
        if type(t) ~= "table" then argError(1, "wipe", "table", t) end
        for k in pairs(t) do t[k] = nil end
        return t
    end,
    -- strsplit(delimiters, text[, pieces]): every byte of delimiters splits; the last piece keeps the rest once there are pieces
    strsplit = function(d, s, pieces)
        d, s = str(1, "strsplit", d), str(2, "strsplit", s)
        if d == "" then return s end
        local set, out, at = charSet(d), {}, 1
        while not pieces or #out < pieces - 1 do
            local i = s:find(set, at)
            if not i then break end
            out[#out + 1] = s:sub(at, i - 1)
            at = i + 1
        end
        out[#out + 1] = s:sub(at)
        return unpack(out, 1, #out)
    end,
    -- strtrim(text[, chars]): chars defaults to space, tab, return and newline
    strtrim = function(s, chars) return trim(s, chars, "strtrim", true, true) end,
    strjoin = function(sep, ...)
        sep = str(1, "strjoin", sep)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = str(i + 1, "strjoin", (select(i, ...))) end
        return table.concat(parts, sep)
    end,
    strconcat = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = str(i, "strconcat", (select(i, ...))) end
        return table.concat(parts)
    end,
    tostringall = function(...) local t = { n = select("#", ...), ... }; for i = 1, t.n do t[i] = tostring(t[i]) end; return unpack(t, 1, t.n) end,
    date = function(...) return osdate(...) end,
    debugstack = function(...) return H.debugstack(...) end,
    GetTimePreciseSec = function() return osclock() end,
    debugprofilestop = function() return osclock() * 1000 end,
    -- The game's trig functions work in degrees.
    sin = function(d) return math.sin(math.rad(d)) end, cos = function(d) return math.cos(math.rad(d)) end,
    tan = function(d) return math.tan(math.rad(d)) end, asin = function(x) return math.deg(math.asin(x)) end,
    acos = function(x) return math.deg(math.acos(x)) end, atan = function(x) return math.deg(math.atan(x)) end,
    atan2 = function(y, x) return math.deg(math.atan2(y, x)) end,
    -- MathUtil defaults. Forever's native aliases have distinct argument checks at level 9 (M7).
    Clamp = function(v, lo, hi) if v > hi then return hi elseif v < lo then return lo end; return v end,
    Saturate = function(v) if v > 1 then return 1 elseif v < 0 then return 0 end; return v end,
    Lerp = function(a, b, t) return (1 - t) * a + t * b end,
    Round = function(v) if v < 0 then return math.ceil(v - 0.5) end; return math.floor(v + 0.5) end,
    PercentageBetween = function(v, a, b) if a == b then return 0 end; return (v - a) / (b - a) end,
    nop = function() end,
    -- GenerateClosure(f, ...) binds up to five values before the call's own; with more it makes nothing (the game also asserts)
    GenerateClosure = function(f, ...)
        local n, bound = select("#", ...), { ... }
        if n > 5 then return nil end
        return function(...)
            local args = {}
            for i = 1, n do args[i] = bound[i] end
            for i = 1, select("#", ...) do args[n + i] = (select(i, ...)) end
            return f(unpack(args, 1, n + select("#", ...)))
        end
    end,
    GenerateFlatClosure = function(f, ...)
        local n, bound = select("#", ...), { ... }
        if n > 5 then return nil end
        return function() return f(unpack(bound, 1, n)) end
    end,
    -- CreateColor(r, g, b, a): a ColorMixin object; a defaults to 1
    CreateColor = function(r, g, b, a)
        local c = {}
        for k, v in pairs(rawget(_G, "ColorMixin") or COLOR) do c[k] = v end
        c:OnLoad(r, g, b, a)
        return c
    end,
    -- SharedXML/ColorUtil.lua returns the original object, including nil for unknown classes.
    GetClassColorObj = function(class)
        local colors = rawget(_G, "RAID_CLASS_COLORS")
        if type(colors) == "table" then return colors[class] end
    end,
    -- GetClassColor(classFilename): r, g, b and the colour string from RAID_CLASS_COLORS, or white
    GetClassColor = function(class)
        local colors = rawget(_G, "RAID_CLASS_COLORS")
        local c = type(colors) == "table" and colors[class]
        if c then return c.r, c.g, c.b, c.colorStr end
        return 1, 1, 1, "ffffffff"
    end,
}
HELPERS.CreateFromMixins = function(...) return HELPERS.Mixin({}, ...) end
HELPERS.ClampedPercentageBetween = function(v, a, b) return HELPERS.Saturate(HELPERS.PercentageBetween(v, a, b)) end
HELPERS.CreateAndInitFromMixin = function(mixin, ...) local o = HELPERS.CreateFromMixins(mixin); o:Init(...); return o end
local function byte(x) return HELPERS.Round(x * 255) end
function COLOR:OnLoad(r, g, b, a) self:SetRGBA(r, g, b, a) end
function COLOR:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a or 1 end
function COLOR:SetRGB(r, g, b) self:SetRGBA(r, g, b, nil) end
function COLOR:GetRGB() return self.r, self.g, self.b end
function COLOR:GetRGBA() return self.r, self.g, self.b, self.a end
function H.colorHSL(self)
    local util = _G.C_ColorUtil
    local h, s, l = util.ConvertHSVToHSL(util.ConvertRGBToHSV(self.r, self.g, self.b))
    return h, s, l, self.a or 1
end
function COLOR:GetRGBAsBytes() return byte(self.r), byte(self.g), byte(self.b) end
function COLOR:GetRGBAAsBytes() return byte(self.r), byte(self.g), byte(self.b), byte(self.a or 1) end
function COLOR:IsRGBEqualTo(o) return self.r == o.r and self.g == o.g and self.b == o.b end
function COLOR:IsEqualTo(o) return self:IsRGBEqualTo(o) and self.a == o.a end
-- GenerateHexColor ignores alpha: "ff", then rrggbb in lower case. CreateColor(1, 0, 0.8, 0.2) gives "ffff00cc", the markup
-- "|cffff00cc" and GenerateHexColorNoAlpha "FF00CC" (measured, CTProbe v11, Era 1.15.9 and Forever 1.60.1).
function COLOR:GenerateHexColor() return ("ff%02x%02x%02x"):format(byte(self.r), byte(self.g), byte(self.b)) end
function COLOR:GenerateHexColorNoAlpha() return ("%.2X%.2X%.2X"):format(self:GetRGBAsBytes()) end
function COLOR:GenerateHexColorMarkup() return "|c" .. self:GenerateHexColor() end
function COLOR:WrapTextInColorCode(text) return "|c" .. self:GenerateHexColor() .. text .. "|r" end
H.HELPERS, H.ColorMixin = HELPERS, COLOR

-- Levels 5 and 6 keep the helpers they had before level 7 (backward compatibility, AGENTS.md): the same set, with the older
-- CopyTable (it stops at a table inside itself), strtrim, strjoin, strsplit and wipe. Level 7 has HELPERS.
local function copyTable(t, seen)
    if type(t) ~= "table" then return t end
    seen = seen or {}
    if seen[t] then return seen[t] end
    local c = {}; seen[t] = c
    for k, v in pairs(t) do c[k] = copyTable(v, seen) end
    return c
end
local LEVEL6_HELPERS = {
    Mixin = HELPERS.Mixin, CreateFromMixins = HELPERS.CreateFromMixins, tContains = HELPERS.tContains, tostringall = HELPERS.tostringall,
    CopyTable = function(t) return copyTable(t) end,
    strtrim = function(s, chars)
        chars = chars and ("[" .. chars:gsub("[%]%^%-%%]", "%%%0") .. "]") or "%s"
        return (s:gsub("^" .. chars .. "+", ""):gsub(chars .. "+$", ""))
    end,
    strjoin = function(sep, ...) return table.concat({ ... }, sep) end,
    date = function(...) return osdate(...) end,
    debugstack = function(...) return H.debugstack(...) end,
    GetTimePreciseSec = function() return osclock() end,
    debugprofilestop = function() return osclock() * 1000 end,
    sin = HELPERS.sin, cos = HELPERS.cos, tan = HELPERS.tan, asin = HELPERS.asin, acos = HELPERS.acos, atan = HELPERS.atan, atan2 = HELPERS.atan2,
}
LEVEL6_HELPERS.strsplit = function(d, s, n) local out = {}; for part in (s .. d):gmatch("(.-)" .. d:gsub("%p", "%%%0")) do out[#out + 1] = part end; return unpack(out) end
LEVEL6_HELPERS.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

-- Era's RAID_CLASS_COLORS (Blizzard_SharedXML/Vanilla/ClassColors.lua). Forever builds its table from C_ClassColor; the fake client
-- takes Forever's from the census (H.applySurface).
local ERA_CLASS_COLORS = { HUNTER = { 0.67, 0.83, 0.45 }, WARLOCK = { 0.53, 0.53, 0.93 }, PRIEST = { 1.0, 1.0, 1.0 }, PALADIN = { 0.96, 0.55, 0.73 },
    MAGE = { 0.25, 0.78, 0.92 }, ROGUE = { 1.0, 0.96, 0.41 }, DRUID = { 1.0, 0.49, 0.04 }, SHAMAN = { 0.96, 0.55, 0.73 }, WARRIOR = { 0.78, 0.61, 0.43 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, MONK = { 0.0, 1.00, 0.59 }, DEMONHUNTER = { 0.64, 0.19, 0.79 } }


-- A frame made from a Secure*Template is protected. Insecure code may not change it in combat, and the game
-- refuses to anchor it to anything but the screen (measured on Forever, docs/contracts.md).
local BLOCKED_IN_COMBAT = { SetAttribute = true, Show = true, Hide = true, SetShown = true, SetPoint = true,
    ClearAllPoints = true, SetSize = true, SetWidth = true, SetHeight = true, SetParent = true, SetScale = true }
local function combatRestricted(frames,k)
    return BLOCKED_IN_COMBAT[k] or frames.l9 and (k=="ClearAttribute" or k=="ClearAttributes"
        or k=="SetCollapsesLayout" or k=="ResizeToBoundsRect" or k=="FocusEnter" or k=="FocusExit")
end
local function inCombat() return _G.InCombatLockdown and _G.InCombatLockdown() end

-- A script and then its hooks, as Show and Hide run them.
local function runScript(f, ev, ...)
    -- The recorder reads slots 3–5 after a tail call. Two scripts can use the
    -- same game function, so keep the active registration as well as the target.
    local callback = rawget(f, "scripts")
    local slots, key = callback, ev
    callback = slots and slots[ev]
    local visual = ev == "OnClick" and H.visual
    if callback then
        if visual then visual.callback(f, callback) end
        callback(f, ...)
    end
    slots = rawget(f, "hooks")
    slots = slots and slots[ev]
    if slots then
        for i, hook in ipairs(slots) do
            callback, key = hook, i
            if visual then visual.callback(f) end
            callback(f, ...)
        end
    end
end

local REGION_KINDS = { texture = true, fontstring = true, line = true, masktexture = true, vectorgraphics = true }
-- Show and Hide run the OnShow and OnHide scripts and hooks, once for each real change.
local function setShown(f, v)
    v = v and true or false
    if f.shown == v then return end
    local frames = rawget(f, "_frames8")
    if frames and frames.l9 then
        local before = H.visible(f)
        f.shown = v
        local popupShown = frames.popupShown and frames.popupShown[f]
        if popupShown then popupShown(f, v) end
        if before ~= H.visible(f) then H.notifyVisibility(frames, f, v) end
        return
    end
    f.shown = v
    runScript(f, v and "OnShow" or "OnHide")
end

local stubFrame
-- The lines of each tooltip, off its own fields: an addon may name a field of any frame "lines" (#1170). The field still answers them
-- for the tests that read it, until an addon sets it.
local TIP = setmetatable({}, { __mode = "k" })
local function setTipLines(tip, lines)
    if rawget(tip, "lines") == TIP[tip] then rawset(tip, "lines", lines) end
    TIP[tip] = lines
end
-- A GameTooltip frame keeps the lines an addon adds (TIP[self] = { { left =, right =, color = {r, g, b} } }) and starts hidden,
-- as the game's tooltip does. Not modelled: whether a Set* call shows it and argument checks. Level 7 adds the TextLeftN regions (TOOLTIP7).
local TOOLTIP = {
    AddLine = function(self, text, r, g, b, wrap) TIP[self][#TIP[self] + 1] = { left = text, color = r and { r, g, b }, wrap = wrap } end,
    AddDoubleLine = function(self, left, right, lr, lg, lb, rr, rg, rb) TIP[self][#TIP[self] + 1] = { left = left, right = right, color = lr and { lr, lg, lb }, rightColor = rr and { rr, rg, rb } } end,
    SetText = function(self, text, r, g, b, _, wrap) setTipLines(self, { { left = text, color = r and { r, g, b }, wrap = wrap } }) end,
    ClearLines = function(self) setTipLines(self, {}) end,
    NumLines = function(self) return #TIP[self] end,
    SetOwner = function(self, owner) self.owner = owner; setTipLines(self, {}) end,
    GetOwner = function(self) return self.owner end,
    -- An item link or id sets the tooltip to an item and runs the client's item hooks at once (measured). It adds no lines.
    SetHyperlink = function(self, link) setTipLines(self, {}); if type(link) == "string" and link:find("item:", 1, true) then H.itemTooltipSet(self) end end,
    SetItemByID = function(self) setTipLines(self, {}); H.itemTooltipSet(self) end,
}

local function tooltipCallbacks(tip)
    -- A throwing script, hook or post call goes to the error handler and does not stop the tooltip call or the others.
    local function run(fn, ...)
        local ok, result = xpcall(fn, H.noteError, ...)
        if ok then return result end
        local handler = type(_G.geterrorhandler) == "function" and _G.geterrorhandler()
        if type(handler) == "function" then pcall(handler, result) end
    end
    local function dispatch(calls, kind, data, canStop)
        for _, key in ipairs({ "ALL", kind }) do
            for _, fn in ipairs(calls[key] or {}) do
                if run(fn, tip, data) and canStop then return true end
            end
        end
    end
    return dispatch,run
end

-- Runs the hooks an item tooltip fires: the OnTooltipSetItem script hooks on a client with the script path, the
-- TooltipDataProcessor callbacks on the processor path (Forever TooltipDataHandler.lua).
function H.itemTooltipSet(tip, lines)
    local frames = rawget(tip, "_frames")
    local mode = frames and frames.surface and frames.surface.tooltipHooks
    local it = rawget(tip, "_item")
    if frames and frames.l9 and it and frames.st and frames.st.requestItem then
        local id = it.id or (type(it.link) == "string" and tonumber(it.link:match("item:(%d+)")))
        local pending = frames.st.requestItem(id, false)
        if pending then pending.tooltip = true end
        if frames.st.auctionTip then frames.st.auctionTip(tip) end
    end
    local dispatch,run=tooltipCallbacks(tip)
    if mode == "script" or mode == nil then
        if tip.scripts.OnTooltipSetItem then run(tip.scripts.OnTooltipSetItem, tip) end
        for _, fn in ipairs(tip.hooks.OnTooltipSetItem or {}) do run(fn, tip) end
    end
    if mode ~= "processor" then return true end
    local function color(rgb)
        if rgb then return CreateColor(rgb[1], rgb[2], rgb[3]) end
    end
    local item, types = Enum.TooltipDataType.Item, Enum.TooltipDataLineType
    local data = { type = "item", lines = {} } -- keep the original post-call type
    for i, l in ipairs(lines or {}) do
        data.lines[i] = { type = l.type or (i == 1 and types.ItemName or types.None),
            leftText = l.left, rightText = l.right, leftColor = color(l.color), rightColor = color(l.rightColor) }
    end
    if dispatch(frames.preCalls, item, data, true) then return false end
    -- Forever's comparison manager reads numeric TooltipDataType and item identity
    -- from the primary info, independently of the legacy post-call data shape.
    if frames.l9 and it then
        local id = it.id
        if not id and type(it.link) == "string" then id = tonumber(it.link:match("item:(%d+)")) end
        tip.infoList = { { tooltipData = { type = item, id = id, hyperlink = it.link, guid = it.guid, lines = data.lines } } }
    end
    for _, line in ipairs(data.lines) do
        if not dispatch(frames.linePreCalls, line.type, line, true) then
            local l, r = line.leftColor or {}, line.rightColor or {}
            if line.rightText then
                tip:AddDoubleLine(line.leftText, line.rightText, l.r, l.g, l.b, r.r, r.g, r.b)
            elseif line.leftText then
                tip:AddLine(line.leftText, l.r, l.g, l.b, line.wrapText)
            end
            line.lineIndex = tip:NumLines()
            dispatch(frames.linePostCalls, line.type, line)
        end
    end
    dispatch(frames.postCalls, item, data)
    return true
end

-- The lines of a fake GameTooltip as { { left =, right = }, ... } (a copy), or nil when it is not one.
function H.tooltipLines(tip)
    local lines = type(tip) == "table" and TIP[tip]
    if not lines then return nil end
    local out = {}
    for i, l in ipairs(lines) do out[i] = { left = l.left, right = l.right, color = l.color, rightColor = l.rightColor, wrap = l.wrap } end
    return out
end


-- Offline level 7: the game's dialogs, chat, secure drivers, item data and tooltip text, modeled from Blizzard's UI source on
-- both clients (wow-ui-source, classic_era 1.15.9 and forever 1.60.1, read 2026-11-28; "era:line / forever:line" below) and,
-- where the game does it in C, from warcraft.wiki.gg. A rule marked "guess" is neither: it is in issue #298's list. Each such line names its gap id from tools/ctprobe/gaps.json (for example gap T1).

-- SecureCmdOptionParse (C; warcraft.wiki.gg "Secure command options"): clauses split by ";", each zero or more [conditions] and
-- a value; the first clause with a true bracket wins, a clause with none always wins, nothing matching gives nil. Inside a bracket
-- every comma-separated conditional must hold. The fake client knows combat and mod/modifier (with :shift, :ctrl, :alt and the
-- side forms :lshift, :rshift, :lctrl, :rctrl, :lalt, :ralt, joined by "/"), each with a "no" form; a target (@unit, target=) is
-- skipped. Any other conditional is false (a choice: issue #306), also a mod:<action> such as mod:SELFCAST. ctx.modifier presses the
-- left key, so [mod:lshift] holds with [mod:shift] (measured, CTProbe v11, Era 1.15.9 and Forever 1.60.1) and [mod:rshift] does not:
-- the wiki's "Macro conditionals" reads mod:rshift as the right Shift key, and the same for lctrl, rctrl, lalt and ralt (#310).
local KNOWN_COND = {
    combat = true, mod = true, modifier = true,
    exists = true, harm = true, help = true, dead = true,
    group = true, mounted = true, stealth = true, form = true, stance = true,
}
local function condTrue(tok, st, unit)
    tok = tok:match("^%s*(.-)%s*$")
    if tok == "" or tok:sub(1, 1) == "@" or tok:match("^target%s*=") then return true end
    local name, arg = tok:match("^([%a]+)%s*:?%s*(.-)$")
    if not name then return false end
    name = name:lower()
    local neg = false
    if not KNOWN_COND[name] and name:sub(1, 2) == "no" and KNOWN_COND[name:sub(3)] then neg, name = true, name:sub(3) end
    if not KNOWN_COND[name] then return false end
    local u = unit or "target"
    local v
    if name == "combat" then
        v = st.combat and true or false
    elseif name == "exists" then
        v = type(_G.UnitExists) == "function" and (_G.UnitExists(u) and true or false) or false
    elseif name == "harm" then
        v = type(_G.UnitExists) == "function" and _G.UnitExists(u) and type(_G.UnitCanAttack) == "function" and (_G.UnitCanAttack("player", u) and true or false) or false
    elseif name == "help" then
        v = type(_G.UnitExists) == "function" and _G.UnitExists(u) and type(_G.UnitIsFriend) == "function" and (_G.UnitIsFriend("player", u) and true or false) or false
    elseif name == "dead" then
        v = type(_G.UnitIsDeadOrGhost) == "function" and (_G.UnitIsDeadOrGhost(u) and true or false) or false
    elseif name == "group" then
        local inGrp = type(_G.IsInGroup) == "function" and (_G.IsInGroup() and true or false) or false
        local inRaid = type(_G.IsInRaid) == "function" and (_G.IsInRaid() and true or false) or false
        if arg == "" then
            v = inGrp or inRaid
        elseif arg:lower() == "raid" then
            v = inRaid
        elseif arg:lower() == "party" then
            v = inGrp and not inRaid
        else
            v = false
        end
    elseif name == "mounted" then
        v = type(_G.IsMounted) == "function" and (_G.IsMounted() and true or false) or false
    elseif name == "stealth" then
        v = type(_G.IsStealthed) == "function" and (_G.IsStealthed() and true or false) or false
    elseif name == "form" or name == "stance" then
        local cur = type(_G.GetShapeshiftForm) == "function" and (tonumber(_G.GetShapeshiftForm()) or 0) or 0
        if arg == "" then
            v = cur > 0
        else
            v = false
            for num in arg:gmatch("[^/]+") do
                local n = tonumber(num:match("^%s*(.-)%s*$"))
                if n and n == cur then v = true; break end
            end
        end
    else
        local mods = st.mods or {}
        if arg == "" then v = (mods.shift or mods.ctrl or mods.alt) and true or false
        else
            v = false
            for key in arg:gmatch("[^/]+") do
                local side, base = key:lower():match("^%s*([lr]?)(%a+)%s*$")
                if base and mods[base] and side ~= "r" then v = true end
            end
        end
    end
    if neg then return not v end
    return v
end
function H.optionParse(text, st)
    if type(text) ~= "string" then return nil end
    for clause in (text .. ";"):gmatch("([^;]*);") do
        if clause:match("%S") then
            local rest, groups = clause, {}
            while true do
                local g, after = rest:match("^%s*%[([^%]]*)%](.*)$")
                if not g then break end
                groups[#groups + 1] = g; rest = after
            end
            local hit = #groups == 0
            for _, g in ipairs(groups) do
                local unit = nil
                for tok in (g .. ","):gmatch("([^,]*),") do
                    local t = tok:match("^%s*(.-)%s*$")
                    local u = t:match("^@(.+)$") or t:match("^target%s*=%s*(.+)$")
                    if u and u ~= "" then unit = u end
                end
                local all = true
                for tok in (g .. ","):gmatch("([^,]*),") do if not condTrue(tok, st, unit) then all = false; break end end
                if all then hit = true; break end
            end
            if hit then return (rest:match("^%s*(.-)%s*$")) end
        end
    end
    return nil
end

-- SetAttribute at level 7 (wiki: API Frame:SetAttribute, UIHANDLER OnAttributeChanged): the name is case-insensitive (kept in lower
-- case), and OnAttributeChanged(self, name, value) runs on every call, also when the value is the same (wiki). The secure code of the
-- fake client (the state driver manager) sets attributes through this too, past the combat rule a protected frame has.
local function setAttr(f, name, value)
    if type(name) == "string" then name = name:lower() end
    local a = rawget(f, "attrs")
    if not a then a = {}; rawset(f, "attrs", a) end
    a[name] = value
    runScript(f, "OnAttributeChanged", name, value)
end
local function getAttr(f, name)
    if type(name) == "string" then name = name:lower() end
    local a = rawget(f, "attrs")
    if a then return a[name] end
end
H.setAttr = setAttr
H.setShown = function(f, v) return setShown(f, v) end

-- A tooltip line without a colour reads NORMAL_FONT_COLOR as the font string stores it (measured, CTProbe v11): green 209/255 on
-- Era 1.15.9 and 210/255 on Forever 1.60.1, as GetTextColor answers them.
local NORMAL_COLOR = { era = { 1, 0.81960791349411, 0 }, forever = { 1, 0.82352942228317, 0 } }
local function normalColor(frames)
    local client = frames and frames.surface and frames.surface.client
    return NORMAL_COLOR[client] or NORMAL_COLOR.era
end
-- The item id in an item id, an item link or "item:n" text, or nil.
local function itemId(x)
    if type(x) == "number" then return x end
    if type(x) == "string" then return tonumber(x:match("item:(%-?%d+)") or x:match("^%s*(%d+)%s*$")) end
end
H.itemId = itemId
-- What the client's item info answers for an item (GetItemInfo where it is a global, else C_Item.GetItemInfo), mocks and the
-- uncached gate included.
local function itemInfo(x)
    local f = rawget(_G, "GetItemInfo") or (type(rawget(_G, "C_Item")) == "table" and _G.C_Item.GetItemInfo)
    if type(f) ~= "function" then return nil end
    return f(x)
end


-- Level 7 (frames.real): a frame's widget state, kept off its own fields so an addon's self.parent or self.alpha stays its own.
local W = setmetatable({}, { __mode = "k" })
-- The order each state was made in. A state names other frames (its parent, its anchors), and LuaJIT's weak keys are no ephemerons: a frame
-- whose state reaches it again is never collected, nor its fake client. H.snapshot's restore drops the states made after it (perf/surface-cache).
local WBORN, wSerial = setmetatable({}, { __mode = "k" }), 0
local function ws(f) local s = W[f]; if not s then s = {}; W[f] = s; wSerial = wSerial + 1; WBORN[f] = wSerial end; return s end
-- next over widgets in the order they were made, then the other keys. Lua's own order follows memory addresses, which change from run to
-- run, so a pool gave the same stock frame another place each time. A loop can release the keys it reaches.
do
local walks = setmetatable({}, { __mode = "k" })
function H.bornNext(t, key)
    local walk = walks[t]
    if key == nil then
        local keys, others, widgets = {}, {}, false
        for k in next, t do
            if WBORN[k] then keys[#keys + 1], widgets = k, true else others[#others + 1] = k end
        end
        walk = nil
        if widgets then
            table.sort(keys, function(a, b) return WBORN[a] < WBORN[b] end)
            for _, k in ipairs(others) do keys[#keys + 1] = k end
            walk = { n = #keys, keys = setmetatable(keys, { __mode = "v" }), at = setmetatable({}, { __mode = "k" }) }
            for i = 1, walk.n do walk.at[keys[i]] = i end
        end
        walks[t] = walk
    end
    if not walk then return next(t, key) end
    -- A loop inside this one made a new walk without a key that was released: start with what is left.
    for i = (key ~= nil and walk.at[key] or 0) + 1, walk.n do
        local k = walk.keys[i]
        if k ~= nil and t[k] ~= nil then return k, t[k] end
    end
end
end
-- A replacement changes only the addon handler on an intrinsic control.
function H.eventScript(f,ev,fn)
    local frames = rawget(f, "_frames8")
    local st = frames and frames.st
    if fn then H.noteUpdater(f, ev) end
    if st and st.noteCallback then st.noteCallback(fn) end
    if st and st.traceScript then st.traceScript(rawget(f, "scripts"), ev, fn) end
    local map=W[f] and W[f].intrinsicScripts
    local hook=map and map[ev]
    if not hook or fn==hook.combined then return fn end
    hook.own=fn
    if not fn then hook.combined=hook.run
    elseif hook.pre then hook.combined=function(...) hook.run(...) return fn(...) end
    else hook.combined=function(...) fn(...) return hook.run(...) end end
    return hook.combined
end

-- Shown, with every parent shown too (the game's IsVisible). A loop of parents counts as hidden.
local function visible(f)
    local d = 0
    while type(f) == "table" do -- a parent that is no table (an addon passed a function, #387) ends the walk
        if not rawget(f, "shown") then return false end
        local frames = rawget(f, "_frames8")
        if frames and frames.rolesetFilter and frames.rolesetFilter(f) then return false end
        d = d + 1
        if d > 32 then
            local seen = {}
            while type(f) == "table" do
                if seen[f] or not rawget(f, "shown") then return false end
                local fr = rawget(f, "_frames8")
                if fr and fr.rolesetFilter and fr.rolesetFilter(f) then return false end
                seen[f] = true
                local wf = W[f]
                f = wf and wf.parent
            end
            return true
        end
        local wf = W[f]
        f = wf and wf.parent
    end
    return true
end
H.visible = visible
-- Measured (CTProbe gap W1, Era 1.15.9.71313 and Forever 1.60.1.71309): SetAlpha clamps to 0 to 1 and keeps a step of 1/255 (0.5 reads 0.50196).
-- W23: vertex and text channels use the same byte steps. Levels 7 and 8 keep the original values.
local colorSteps = false
-- A wrong argument to a widget an addon made (level 9). Measured for SetAlpha, SetWidth and SetFrameStrata on both clients (CTProbeWidgets).
function H.usage(self, ok, method, args)
    if not ok and W[self] and W[self].createdAs then error(("bad argument #2 to '?' (Usage: self:%s(%s))"):format(method, args), 3) end
end
local function colorChannel(a)
    a = tonumber(a) or 1
    if a < 0 then return 0 elseif a > 1 then return 1 end
    if colorSteps then return math.floor(a * 255 + 0.5) / 255 end
    return a
end
local function setColor(self, vertex, r, g, b, a)
    local state = ws(self)
    state.color = { colorChannel(r), colorChannel(g), colorChannel(b), colorChannel(a) }
    if vertex then state.alpha = state.color[4] end
end
-- A file or an atlas replaces the solid color that the texture has now, and a file also replaces the atlas. The renderer reads this.
function H.paintOver(self, file)
    local state = ws(self)
    state.atlasReplaced = file
    state.colorReplaced = state.s9 and state.s9["ColorTexture!"]
end
local function getColor(self, vertex)
    local state = W[self]
    local c = state and state.color
    local alpha = vertex and state and state.alpha
    if not c then c = H.fontColor(self) end
    if not c then return 1, 1, 1, alpha or 1 end
    return c[1], c[2], c[3], alpha or c[4] or 1
end
-- Level 9 keeps the creation name independent of addon fields. False marks an anonymous widget.
function H.widgetName(frame)
    local name = W[frame] and W[frame].widgetName
    if name == nil then name = rawget(frame, "name") end
    if type(name) == "string" then return name end
end
-- Level 9: a handler for a script the widget type lacks (OnClick on a plain Frame) fails in game, where a silent handler never runs offline.
-- The census holds each type's scripts (HasScript, measured on both clients). A name it holds for no type, or a type it lacks, is not judged,
-- nor is a stock or XML frame: the fake client builds some stock buttons as plain frames. Only the type a CreateFrame call named is certain.
local function needsScript(self, method, ev)
    local frames = rawget(self, "_frames8")
    local lists = frames and frames.l9 and frames.scripts
    local asked = lists and W[self] and W[self].createdAs
    if not asked then return end
    local known = frames.scriptOwners
    if not known then
        known = { types = {}, scripts = {} }
        for kind, list in pairs(lists) do
            known.types[kind:lower()] = kind
            for _, name in ipairs(list) do known.scripts[name] = known.scripts[name] or {}; known.scripts[name][kind] = true end
        end
        frames.scriptOwners = known
    end
    local kind, owners = known.types[asked:lower()], known.scripts[ev]
    if kind and owners and not owners[kind] then
        local name = H.widgetName(self)
        error(('%s:%s(): %s have a "%s" script'):format(kind, method, name and name .. " doesn't" or "Doesn't", ev), 3)
    end
end
function H.setClicking(self, on) ws(self).clicking = on or nil end
-- A click flips a CheckButton before its scripts run: SpellButton's PreClick calls SetChecked(false) to undo the flip
-- (Blizzard_UIPanels_Game SpellBookFrame.lua), and every settings checkbox reads GetChecked() in OnClick.
function H.toggleChecked(self)
    if tostring(rawget(self, "kind")):lower() == "checkbutton" then self:SetChecked(not self:GetChecked()) end
end
-- The getters level 7 answers with the right types; below it they are the chainable stub. The rest of a frame stays as it was.
local REAL = {
    GetName = H.widgetName,
    GetParent = function(self) return W[self] and W[self].parent end,
    SetParent = function(self, p)
        if type(p) == "string" then p = rawget(_G, p) end
        local fr, from = rawget(self, "_frames8"), ws(self).parent
        local seen = fr and fr.l9 and REGION_KINDS[tostring(rawget(self, "kind")):lower()] == nil and from ~= p
        local before = seen and H.visible(self)
        if seen then -- the last child of its new parent (measured by the order of OnHide, gap W23)
            fr.moved = (fr.moved or 0) + 1
            ws(self).childOrder = #fr + fr.moved * 1e-6
        end
        ws(self).parent = p
        if from ~= p then H.moveInIndex(fr, self, p, seen) end
        if seen and before ~= H.visible(self) then H.notifyVisibility(fr, self, not before) end
    end,
    -- level 7: attribute names are case-insensitive and SetAttribute runs OnAttributeChanged (setAttr, above)
    -- With three arguments (prefix, name, suffix) the first attribute that exists wins (wiki: API Frame GetAttribute, Matching order).
    GetAttribute = function(self, a, name, suffix)
        if name == nil then return getAttr(self, a) end
        a, name, suffix = tostring(a or ""), tostring(name), tostring(suffix or "")
        for _, key in ipairs({ a .. name .. suffix, "*" .. name .. suffix, a .. name .. "*", "*" .. name .. "*", name }) do
            local value = getAttr(self, key)
            if value ~= nil then return value end
        end
    end,
    SetAttribute = function(self, a, v) setAttr(self, a, v) end,
    -- Frame:SetAttributeNoHandler (wiki: API Frame:SetAttributeNoHandler) sets the attribute and runs no OnAttributeChanged script.
    -- Button:Click() runs OnClick(self, "LeftButton", false), as a player's click does (GameDialog.lua era 44-45 checks those values),
    -- also on a hidden button and on a shown one with a hidden parent (measured, CTProbe v11, Era 1.15.9 and Forever 1.60.1).
    Click = function(self, button, down)
        if H.visual then H.visual.clicking(self) end
        local frames = rawget(self, "_frames8")
        local callbacks = frames and frames.l9
        button, down = button or "LeftButton", down and true or false
        if not callbacks then return runScript(self, "OnClick", button, down) end
        -- Nothing happens on a disabled button or one already being clicked (wiki: API Button Click).
        local state = ws(self)
        if state.clicking then return end
        if type(self.IsEnabled) == "function" and self:IsEnabled() == false then
            H.toggleChecked(self) -- measured: a disabled check box still flips, and runs no script (CTProbeWidgets, gap W23)
            return
        end
        state.clicking = true
        H.toggleChecked(self)
        local ok, err = pcall(function()
            runScript(self, "PreClick", button, down)
            runScript(self, "OnClick", button, down)
            runScript(self, "PostClick", button, down)
        end)
        state.clicking = nil
        if not ok then error(err, 0) end
    end,
    -- W23: a fresh button has no label. Edit boxes start with an empty string.
    GetText = function(self)
        local frames = rawget(self, "_frames8")
        local label = frames and frames.l9 and W[self] and W[self].buttonLabel
        if label then return label:GetText() end
        if self.kind == "FontString" or frames and frames.l9 and (self.kind == "Button" or self.kind == "CheckButton") then return self.text end
        return self.text or ""
    end,
    -- A font string's colour: white until set (the tooltip fonts are 1, 1, 1, Blizzard_Fonts_Shared/Shared/FontStyles.xml:314-319).
    SetTextColor = function(self, r, g, b, a)
        if colorSteps then
            setColor(self, self.kind == "FontString", r, g, b, a)
        else
            ws(self).color = { r, g, b, a }
        end
    end,
    GetTextColor = function(self) return getColor(self, colorSteps and self.kind == "FontString") end,
    GetScript = function(self, ev) local sc = rawget(self, "scripts"); return sc and sc[ev] or nil end,
    -- SetScript replaces the handler and clears the hooks on it (wiki: ScriptRegion:HookScript)
    SetScript = function(self, ev, fn)
        if fn then needsScript(self, "SetScript", ev) end
        local sc = rawget(self, "scripts")
        if not sc then sc = H.scriptTable(rawget(self, "_frames8"), self); rawset(self, "scripts", sc) end
        sc[ev] = H.eventScript(self,ev,fn)
        local hk = rawget(self, "hooks")
        if hk then hk[ev] = nil end
    end,
    RegisterEvent = function(self, ev)
        if type(ev) == "string" then
            local e = rawget(self, "events")
            if type(e) ~= "table" then e = {}; rawset(self, "events", e) end
            e[ev] = true
            local fr = rawget(self, "_frames8")
            if fr then H.noteEventFrame(fr, self) end
            return true
        end
    end,
    UnregisterEvent = function(self, ev) local e = rawget(self, "events"); if type(e) == "table" and ev ~= nil then e[ev] = nil; return true end end,
    GetAlpha = function(self) return W[self] and W[self].alpha or 1 end,
    SetAlpha = function(self, a) H.usage(self, tonumber(a), "SetAlpha", "alpha"); ws(self).alpha = colorChannel(a) end,
    GetScale = function(self) return W[self] and W[self].scale or 1 end,
    SetScale = function(self, s) ws(self).scale = tonumber(s) or 1 end,
    GetID = function(self) return W[self] and W[self].id or 0 end,
    SetID = function(self, id) ws(self).id = tonumber(id) or 0 end,
    GetChecked = function(self) return W[self] and W[self].checked or false end,
    SetChecked = function(self, v) ws(self).checked = v and true or false end,
    GetValue = function(self) return W[self] and W[self].value or 0 end,
    SetValue = function(self, v) ws(self).value = tonumber(v) or 0 end,
    IsProtected = function(self) return self.protected, self.protected end,
    IsVisible = function(self) return visible(self) end,
}


-- Tooltip text at level 7 (#303). A named tooltip has the font strings <name>TextLeftN and <name>TextRightN, also as its keys
-- TextLeftN and TextRightN: the template makes them hidden (era Blizzard_SharedXML/Classic/GameTooltipTemplate.xml:25-104, eight
-- pairs; forever Blizzard_SharedXML/SharedTooltipTemplates.xml:35-46, two), and the fake client makes the next ones when a line needs
-- them, as the game does in C. AddLine, AddDoubleLine and SetText show the lines: GetText and GetTextColor answer the text and
-- colour, NORMAL_FONT_COLOR without one (wiki: API GameTooltip:AddLine). Measured (CTProbe v11, Era 1.15.9 and Forever 1.60.1, a
-- private GameTooltipTemplate tooltip): a line with no right text hides TextRightN and leaves its text nil; ClearLines and hiding a
-- shown tooltip clear it, and TextLeft1:GetText() reads nil after either; SetText shows a hidden tooltip; OnTooltipCleared runs when
-- ClearLines, Hide, SetOwner or SetItemByID clears a tooltip that has lines, and not when the tooltip is empty (SetOwner and
-- SetHyperlink on an empty one); GetItem's name is the item info's, not the link's [Name] text. The fake client counts a tooltip
-- set to an item as having lines (the game adds the item's lines; the fake adds none), and also runs OnTooltipCleared when SetText
-- or SetHyperlink replaces the lines of one (the probe called them on empty tooltips only; the wiki's "Widget script handlers" says
-- it runs when the content is cleared, and an empty tooltip has none, so ClearLines on one runs nothing). For an item with no item
-- info, GetItem answers the link's own text (unmeasured, chosen, gap T2: neither the source nor the wiki says).
local function tipStatic(frames)
    local t = frames.surface and frames.surface.templates and frames.surface.templates.GameTooltipTemplate
    if not t then return 8 end
    local n = 0
    for k in pairs(t.keys) do local i = tonumber(k:match("^TextLeft(%d+)$")); if i and i > n then n = i end end
    return n
end
local function tipRegion(tip, side, i)
    local key = "Text" .. side .. i
    local r = rawget(tip, key)
    if r then return r end
    local name = H.widgetName(tip)
    r = stubFrame(rawget(tip, "_frames"), nil, name and (name .. key) or nil, "FontString", tip)
    r.shown = false
    rawset(tip, key, r)
    if name then rawset(_G, name .. key, r) end -- also over a census frame of that name made earlier
    return r
end
local function tipSync(tip)
    local lines, upto = TIP[tip], rawget(tip, "_regions") or 0
    for i, l in ipairs(lines) do
        local left, right = tipRegion(tip, "Left", i), tipRegion(tip, "Right", i)
        left.text, left.shown = l.left, true
        ws(left).color = l.color or normalColor(rawget(tip, "_frames"))
        if l.right ~= nil then
            right.text, right.shown = l.right, true
            ws(right).color = l.rightColor or normalColor(rawget(tip, "_frames"))
        else
            right.text, right.shown = nil, false
        end
    end
    for i = #lines + 1, upto do
        local left, right = tipRegion(tip, "Left", i), tipRegion(tip, "Right", i)
        left.shown, right.shown, left.text, right.text = false, false, nil, nil
    end
    rawset(tip, "_regions", math.max(upto, #lines))
end
local function cancelTipFade(tip)
    local state = W[tip]
    if state and state.fadeTimer then
        state.fadeTimer:Cancel()
        state.fadeTimer = nil
    end
end
local function tipReset(tip)
    cancelTipFade(tip)
    local had = #TIP[tip] > 0 or rawget(tip, "_item") ~= nil
    local frames = rawget(tip, "_frames")
    if frames and frames.l9 and (rawget(tip, "_item") or rawget(tip, "_spell") or rawget(tip, "_unit") or rawget(tip, "processingInfo")) then
        rawset(tip, "processingInfo", nil)
        rawset(tip, "infoList", nil)
    end
    setTipLines(tip, {})
    rawset(tip, "_item", nil)
    rawset(tip, "_refreshItem", nil)
    rawset(tip, "_spell", nil)
    rawset(tip, "_unit", nil)
    rawset(tip, "_alternate", nil)
    tipSync(tip)
    if had then runScript(tip, "OnTooltipCleared") end
end
local TOOLTIP7 = setmetatable({
    AddLine = function(self, ...) TOOLTIP.AddLine(self, ...); tipSync(self) end,
    -- wiki (API GameTooltip:AddDoubleLine): with no text it adds nothing
    AddDoubleLine = function(self, left, right, ...)
        if left == nil and right == nil then return end
        TOOLTIP.AddDoubleLine(self, left, right, ...); tipSync(self)
    end,
    SetText = function(self, ...) tipReset(self); TOOLTIP.SetText(self, ...); tipSync(self); setShown(self, true) end,
    ClearLines = function(self) tipReset(self) end,
    SetOwner = function(self, owner) self.owner = owner; tipReset(self) end,
    SetHyperlink = function(self, link)
        tipReset(self)
        -- an item link shows a hidden tooltip (measured, CTProbe v11: SetHyperlink after Hide and SetOwner)
        if type(link) == "string" and link:find("item:", 1, true) then
            rawset(self, "_item", { link = link })
            if H.itemTooltipSet(self) then setShown(self, true) end
        end
    end,
    SetItemByID = function(self, id) tipReset(self); rawset(self, "_item", { id = id }); H.itemTooltipSet(self) end,
    GetItem = function(self)
        if rawget(self, "processingInfo") then return GameTooltipDataMixin.GetItem(self) end
        local it = rawget(self, "_item")
        if not it then
            if self._frames.st and self._frames.st.level10 then return end -- no value at all (measured on both clients: gap T2 on Era, #1108 on Forever)
            return nil
        end
        if it.name then return it.name, it.link end
        local name, link = itemInfo(it.id or it.link)
        if it.unavailable and not name then
            if self._frames.surface.client == "forever" then return end
            return it.unavailable, it.link or ("item:" .. it.id)
        end
        if it.id then return name, link end
        return name or it.link:match("|h%[(.-)%]|h"), link or it.link
    end,
    Hide = function(self) local was = self.shown; setShown(self, false); if was then tipReset(self) end end,
}, { __index = TOOLTIP })

-- Offline level 9: GameTooltip:IsOwned is true for the frame that SetOwner named, until Hide (Blizzard_SharedXML Classic/Mainline
-- SharedUIPanelTemplates.lua PanelTemplates hides a tab's tooltip when IsOwned(tab); unmeasured, chosen (gap T1): the wiki gives no more).
local TOOLTIP9
-- Level 9 (gap T3): the lines the character state gives a gear slot, bag slot, aura or spell (tests/fake_character.lua, st.frames.charTooltip).
-- charTip asks without showing anything; charTipShow fills the tooltip from the last answer and runs the item hooks.
local lastCharTip
local function charTip(self, kind, ...)
    local frames = rawget(self, "_frames")
    local src = frames and frames.charTooltip
    lastCharTip = src and src(kind, ...) or nil
    return lastCharTip
end
local function charTipShow(self, item, a, b, c)
    local lines = lastCharTip
    lastCharTip = nil
    setTipLines(self, {})
    local frames = rawget(self, "_frames")
    rawset(self, "_item", lines.item)
    if item and frames and frames.preCalls then
        if frames.l9 and lines.item and C_Item and C_Item.GetItemGUID and ItemLocation then
            if item == "SetBagItem" then
                lines.item.guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(a, b))
            elseif item == "SetInventoryItem" and a == "player" then
                lines.item.guid = C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(b))
            end
        end
        rawset(self, "_refreshItem", type(item) == "function" and item or function() self[item](self, a, b, c) end)
        if not H.itemTooltipSet(self, lines) then return false end
        setShown(self, true)
        return true
    end
    for i, l in ipairs(lines) do TIP[self][i] = { left = l.left, right = l.right, color = l.color, rightColor = l.rightColor } end
    tipSync(self)
    setShown(self, true)
    if item then H.itemTooltipSet(self) end
    return true
end
local function charAura(self, unit, index, filter, whenNone)
    tipReset(self)
    if charTip(self, "aura", unit, index, filter, whenNone) then
        charTipShow(self)
        local frames = rawget(self, "_frames")
        if frames and frames.surface and frames.surface.client == "forever" then return true end
    end
end
-- W24 supplies a frame owner. A data refresh bypasses Forever's repeat-click toggle.
local function showItemRef(self, link)
    local owner = self:GetOwner()
    if owner and self:IsOwned(owner) then tipReset(self) else self:SetOwner(_G.UIParent, "ANCHOR_PRESERVE") end
    if not charTip(self, "itemRef", link) then
        TOOLTIP7.SetHyperlink(self, link)
        local item = rawget(self, "_item")
        if item then item.referenceLink = link end
        return
    end
    return charTipShow(self, function() showItemRef(self, link) end)
end
local function primaryTip(tip, kind, id, guid, lines)
    local frames = rawget(tip, "_frames")
    if not (frames and frames.l9 and frames.preCalls) then return end
    local data = { type = Enum.TooltipDataType[kind], id = id, guid = guid, lines = {} }
    for i, line in ipairs(lines) do
        data.lines[i] = { type = line.type or Enum.TooltipDataLineType.None, leftText = line.left, rightText = line.right }
    end
    tip.infoList = { { tooltipData = data } }
end
-- T2 measures presence and arity only. Preserve named links and let later cache fills win.
local function unresolvedTooltip(tip, id)
    local it = rawget(tip, "_item")
    if not it or not id or itemInfo(id) then return end
    local forever = tip._frames.surface.client == "forever"
    it.unavailable = rawget(_G, "RETRIEVING_ITEM_INFO") or "Retrieving item information"
    if not forever then tip:AddLine(it.unavailable) end
    if it.id then return forever end
    if forever then return false end
end

TOOLTIP9 = {
    SetItemByID = function(self, id)
        TOOLTIP7.SetItemByID(self, id)
        return unresolvedTooltip(self, id)
    end,
    SetHyperlink = function(self, link)
        if self ~= rawget(_G, "ItemRefTooltip") then
            local id = type(link) == "string" and tonumber(link:match("^item:(%d+)$"))
            -- T4 uses the cached item lines without ItemRefTooltip's click toggle.
            if id then tipReset(self) end
            if id and itemInfo(id) and charTip(self, "itemRef", link) then
                local shown = charTipShow(self, "SetHyperlink", link)
                if self._frames.surface.client == "forever" then return shown end
                return
            end
            TOOLTIP7.SetHyperlink(self, link)
            if id then return unresolvedTooltip(self, id) end
            return
        end
        local item = rawget(self, "_item")
        if self._frames.surface.client == "forever" and link and item and item.referenceLink == link then
            self:Hide()
            return false
        end
        return showItemRef(self, link)
    end,
    GetLeftLine = function(self, i) return tipRegion(self, "Left", i) end,
    GetRightLine = function(self, i) return tipRegion(self, "Right", i) end,
    SetCustomLineSpacing = function(self, spacing) ws(self).lineSpacing = spacing end,
    GetCustomLineSpacing = function(self) return ws(self).lineSpacing end,
    SetOwner = function(self, owner, anchor, x, y)
        TOOLTIP7.SetOwner(self, owner, anchor, x, y)
        rawset(self, "_owned", true)
        rawset(self, "_spell", nil)
        rawset(self, "_anchor", type(anchor) == "string" and { anchor, x or 0, y or 0 } or nil)
    end,
    Hide = function(self) TOOLTIP7.Hide(self); rawset(self, "_owned", nil) end,
    IsOwned = function(self, frame) return rawget(self, "_owned") == true and frame ~= nil and self.owner == frame end,
    -- The anchor SetOwner (or SetAnchorType) gave, "ANCHOR_NONE" before one (wiki: API GameTooltip:SetAnchorType, GetAnchorType; the
    -- offsets are stored with it). Unmeasured, chosen (gap T1): the wiki gives no default for the anchor type.
    SetAnchorType = function(self, anchor, x, y) rawset(self, "_anchor", { anchor, x or 0, y or 0 }) end,
    GetAnchorType = function(self)
        local a = rawget(self, "_anchor")
        if not a then return "ANCHOR_NONE" end
        return a[1]
    end,
    -- SetPadding(right, bottom, left, top) is kept and GetPadding answers it (wiki: API GameTooltip:SetPadding); 0 before one.
    SetPadding = function(self, right, bottom, left, top) rawset(self, "_padding", { right or 0, bottom or 0, left or 0, top or 0 }) end,
    ClearPadding = function(self) rawset(self, "_padding", nil) end,
    -- Measured (CTProbe v19, gap T1): Era 1.15.9 answers two numbers (0, 0 before one was set), Forever 1.60.1 four (0, 0, 0, 0).
    GetPadding = function(self)
        local p = rawget(self, "_padding") or { 0, 0, 0, 0 }
        local frames = rawget(self, "_frames")
        if frames and frames.surface and frames.surface.client == "era" then return p[1], p[2] end
        return p[1], p[2], p[3], p[4]
    end,
    -- AppendText(text) adds the text to the end of the first line (wiki: API GameTooltip:AppendText); an empty tooltip has no line to add to.
    AppendText = function(self, text)
        local l = TIP[self][1]
        if not l or text == nil then return end
        l.left = tostring(l.left or "") .. tostring(text)
        tipSync(self)
    end,
    -- T1 on Forever 71427 saw a private tooltip shown immediately and hidden
    -- after two seconds. Use that upper bound, without inventing intermediate alpha.
    FadeOut = function(self)
        local frames = rawget(self, "_frames")
        if not self.shown or self == GameTooltip or not (frames and frames.surface
            and frames.surface.client == "forever" and C_Timer.NewTimer) then return end
        cancelTipFade(self)
        local state = ws(self)
        state.fadeTimer = C_Timer.NewTimer(2, function()
            state.fadeTimer = nil
            self:Hide()
        end)
    end,
    -- RefreshData() asks for the tooltip data again, so the post calls of the item run once more (measured, CTProbe v19, Forever 1.60.1, gap T4:
    -- 1 call after SetHyperlink, 2 after RefreshData). Era has no such method (the surface lists it only where the client has it).
    RefreshData = function(self)
        if rawget(self, "processingInfo") then return GameTooltipDataMixin.RefreshData(self) end
        local refresh, item = rawget(self, "_refreshItem"), rawget(self, "_item")
        if refresh then refresh()
        elseif item and item.link then self:SetHyperlink(item.link)
        elseif item then self:SetItemByID(item.id) end
    end,
    -- AddTexture(texture) puts a texture on the last line (wiki: API GameTooltip:AddTexture); with no line it does nothing.
    AddTexture = function(self, texture)
        local l = TIP[self][#TIP[self]]
        if l then l.texture = texture end
    end,
    -- AddFontStrings(left, right) hands the tooltip the font strings of its next line (Blizzard GameTooltip.xml); the fake keeps its own.
    AddFontStrings = function() end,
    -- T3 measures a white spell title on both clients and a true first result on Forever.
    SetSpellByID = function(self, id)
        tipReset(self)
        local lines = charTip(self, "SetSpellByID", id)
        local name = lines and lines[1].left
        if not name then
            local c = rawget(_G, "C_Spell")
            if type(c) == "table" and type(c.GetSpellName) == "function" then name = c.GetSpellName(id) end
            if name == nil and type(rawget(_G, "GetSpellInfo")) == "function" then
                local n = GetSpellInfo(id)
                name = type(n) == "table" and n.name or n
            end
            if type(name) ~= "string" or name == "" then return false end -- CTProbe T2: unknown spell
            lines = {{ left = name, color = { 1, 1, 1 } }}
            lastCharTip = lines
        end
        rawset(self, "_spell", { name = name, id = id })
        primaryTip(self, "Spell", id, nil, lines)
        charTipShow(self)
        local frames = rawget(self, "_frames")
        if frames and frames.surface and frames.surface.client == "forever" then return true end
    end,
    GetSpell = function(self)
        if rawget(self, "processingInfo") then return GameTooltipDataMixin.GetSpell(self) end
        local s = rawget(self, "_spell")
        if s then return s.name, s.id end
    end,
    Show = function(self)
        cancelTipFade(self)
        if #TIP[self] > 0 or ws(self).allowEmpty ~= false then setShown(self, true) end
    end,
    SetAllowShowWithNoLines = function(self, allow) ws(self).allowEmpty = allow end,
    SetCustomWordWrapMinWidth = function(self, width) ws(self).wrapMinWidth = width end,
    SetShrinkToFitWrapped = function(self, shrink) ws(self).shrinkToFitWrapped = shrink end,
    SetObjectTooltipPosition = function(self)
        -- The nameplate path in GameTooltip.lua sets the owner before positioning.
        if self.owner then self:ClearAllPoints(); self:SetPoint("BOTTOM", self.owner, "TOP") end
    end,
    AddAtlas = function(self, atlas, settings)
        local l = TIP[self][#TIP[self]]
        if l then l.atlas, l.textureSettings, l.texture = atlas, settings, nil end
    end,
    SetFrameStack = function(self, hidden, regions, changed)
        tipReset(self)
        local foci = H.state9.mouseFoci(true)
        for _, f in ipairs(foci) do self:AddLine(f:GetName() or f:GetObjectType()) end
        local index = math.min(ws(self).highlight or 1, #foci)
        if changed and #foci > 0 then index = index % #foci + 1 end
        ws(self).highlight = math.max(1, index)
        runScript(self, "OnTooltipSetFrameStack", foci[index])
        return foci[index]
    end,
    CopyTooltip = function(self, from)
        if from == self then return end
        tipReset(self)
        for i, line in ipairs(TIP[from] or {}) do
            TIP[self][i] = {}
            for k, v in pairs(line) do TIP[self][i][k] = v end
        end
        for _, key in ipairs({ "_item", "_unit", "_spell" }) do rawset(self, key, rawget(from, key)) end
        tipSync(self)
    end,
    GetUnit = function(self)
        if rawget(self, "processingInfo") then return GameTooltipDataMixin.GetUnit(self) end
        local u = rawget(self, "_unit")
        if u then return u.name, u.token, u.guid end
        return nil, nil
    end,
    IsUnit = function(self, token)
        local u = rawget(self, "_unit")
        return u ~= nil and (u.guid and u.guid == UnitGUID(token) or not u.guid and u.token == token)
    end,
    IsEquippedItem = function(self)
        local it = rawget(self, "_item")
        return it ~= nil and charTip(self, "equipped", it) == true
    end,
    AdvanceSecondaryCompareItem = function(self) rawset(self, "_alternate", not rawget(self, "_alternate")) end,
    ResetSecondaryCompareItem = function(self) rawset(self, "_alternate", nil) end,
    -- Classic GameTooltip_ShowCompareItem asks twice because SetOwner clears the shopping tips.
    SetCompareItem = function(self, other, source)
        local slots = charTip(source, "compare", rawget(source, "_item")) or {}
        if slots[2] and rawget(source, "_alternate") then slots[1], slots[2] = slots[2], slots[1] end
        local function fill(tip, slot)
            if not slot then tip:ClearLines(); return false end
            return tip:SetInventoryItem("player", slot) == true
        end
        return fill(self, slots[1]), fill(other, slots[2])
    end,
    -- An empty slot, an empty bag slot, an empty action and an aura that is not there show nothing and clear the tooltip (wiki: API
    -- GameTooltip:SetInventoryItem returns hasItem false, SetBagItem, SetAction and SetUnitAura return nothing). The idle character
    -- carries nothing, has no action and no aura.
    -- Measured (CTProbe v19, gap T2): an empty slot answers false on Forever 1.60.1 and nil, nil, 0 on Era 1.15.9 (three returns); a bag that does not
    -- exist answers false on Forever and nothing on Era; a missing spell and an empty unit answer false on both.
    SetInventoryItem = function(self, unit, slot)
        tipReset(self)
        local frames = rawget(self, "_frames")
        if charTip(self, "inventory", unit, slot) then
            local found = charTipShow(self, "SetInventoryItem", unit, slot)
            if frames and frames.surface and frames.surface.client == "era" then return found, false, 0 end
            return found
        end
        if frames and frames.surface and frames.surface.client == "era" then return nil, nil, 0 end
        return false
    end,
    SetBagItem = function(self, bag, slot)
        tipReset(self)
        local frames = rawget(self, "_frames")
        if charTip(self, "bag", bag, slot) then
            local found = charTipShow(self, "SetBagItem", bag, slot)
            if frames and frames.surface and frames.surface.client == "forever" then return found end
            return
        end
        if frames and frames.surface and frames.surface.client == "forever" then return false end
    end,
    SetUnit = function(self, token)
        tipReset(self)
        local lines = charTip(self, "SetUnit", token)
        if not lines then return false end
        rawset(self, "_unit", lines.unit)
        primaryTip(self, "Unit", nil, lines.unit.guid, lines)
        return charTipShow(self)
    end,
    SetUnitAura = function(self, unit, index, filter) return charAura(self, unit, index, filter, "helpful") end,
    SetUnitBuff = function(self, unit, index, filter) return charAura(self, unit, index, (filter or "") .. " HELPFUL") end,
    SetUnitDebuff = function(self, unit, index, filter) return charAura(self, unit, index, (filter or "") .. " HARMFUL") end,
}
for _, method in ipairs({ "SetUnitAuraByAuraInstanceID", "SetUnitBuffByAuraInstanceID", "SetUnitDebuffByAuraInstanceID",
    "SetCraftItem", "SetInventoryItemByID", "SetQuestLogItem", "SetQuestLogCurrency", "SetPetAction", "SetTrainerService",
    "SetShapeshift", "SetTrackingSpell", "SetCurrencyToken", "SetCurrencyTokenByID", "SetCurrencyByID", "SetBackpackToken",
    "SetLootCurrency", "SetEquipmentSet", "SetLootItem", "SetLootRollItem", "SetTotem", "SetTalent", "SetSpellBookItem",
    "SetTradeSkillItem", "SetCraftSpell", "SetToyByItemID", "SetAction", "SetAchievementByID", "SetAuctionItem", "SetAuctionSellItem",
    "SetBagItemChild", "SetBuybackItem", "SetEngravingRune", "SetExistingSocketGem", "SetGuildBankItem", "SetHeirloomByItemID",
    "SetInboxItem", "SetInstanceLockEncountersComplete", "SetItemKey", "SetLFGDungeonReward", "SetLFGDungeonShortageReward",
    "SetMerchantCostItem", "SetMerchantItem", "SetOutfit", "SetPossession", "SetQuestCurrency", "SetQuestItem", "SetQuestLogSpecialItem",
    "SetReforgeItem", "SetSendMailItem", "SetSocketGem", "SetSocketedItem", "SetTradePlayerItem", "SetTradeTargetItem",
    "SetTransmogrifyItem", "SetUpgradeItem" }) do
    TOOLTIP9[method] = function(self, ...)
        tipReset(self)
        local lines = charTip(self, method, ...)
        if lines then
            local shown = charTipShow(self, lines.item and method, ...)
            if method == "SetPetAction" or method:find("ByAuraInstanceID") then return shown end
        end
    end
end

-- Offline level 8 (#367): the value a documented widget method answers when nothing set it, from its return types
-- (tools/clients/widget-returns.json, Blizzard's generated API documentation). A number is 0, or 1 for a scale, alpha or colour;
-- a bool is false, or true from a setter (its success); a string is "" (a point "CENTER", a layer "ARTWORK"); a nilable return is nil; a widget is a stub widget;
-- anything else (a table, a vector) is nil. A method that returns nothing returns nothing.
local WIDGET_TYPES = { ScriptRegion = true, CScriptObject = true }
local function defaultReturn(frames, method, rtype, nilable)
    if nilable then return nil end
    if rtype == "bool" then return method:match("^Set") ~= nil end -- a setter's success (SetTexture, SetFont): it worked
    -- Keep non-null vector results usable without claiming native geometry.
    if frames.l9 and rtype == "vector3" and _G.CreateVector3D then return _G.CreateVector3D(0,0,0) end
    if rtype == "FramePoint" then return "CENTER" end
    if rtype == "DrawLayer" then return "ARTWORK" end
    if rtype == "string" or rtype == "cstring" or rtype == "textureAtlas" or rtype == "TBFFlags" or rtype == "FileAsset" then return "" end
    if rtype:match("^Simple") or WIDGET_TYPES[rtype] then return stubFrame(frames) end
    if rtype == "number" or rtype == "uiUnit" or rtype == "size" or rtype == "luaIndex" or rtype == "normalizedValue" or rtype == "fileID"
        or rtype:match("^Seconds") or rtype:match("^Duration") or rtype == "FrameTime" then
        if method:find("Scale", 1, true) or method:find("Alpha", 1, true) or method:find("Color", 1, true) then return 1 end
        return 0
    end
    return nil
end
H.defaultReturn = defaultReturn
local function typedMember(frames, k)
    local spec = frames.returns and frames.returns[k]
    if not spec then return nil end
    local nspec = #spec
    if nspec == 0 then
        return function(self, ...)
            if not frames.recorded10 then
                local c = rawget(self, "calls"); if not c then c = {}; rawset(self, "calls", c) end
                c[k] = { n = select("#", ...), ... }
            end
        end
    end
    local dynamic = false
    for i = 1, nspec do
        local rtype, nilable = spec[i][1], spec[i][2]
        if not nilable and (rtype == "vector3" or rtype:match("^Simple") or WIDGET_TYPES[rtype]) then dynamic = true; break end
    end
    if not dynamic then
        if nspec == 1 then
            local v1 = defaultReturn(frames, k, spec[1][1], spec[1][2])
            return function(self, ...)
                if not frames.recorded10 then
                    local c = rawget(self, "calls"); if not c then c = {}; rawset(self, "calls", c) end
                    c[k] = { n = select("#", ...), ... }
                end
                return v1
            end
        end
        local vals = {}
        for i = 1, nspec do vals[i] = defaultReturn(frames, k, spec[i][1], spec[i][2]) end
        return function(self, ...)
            if not frames.recorded10 then
                local c = rawget(self, "calls"); if not c then c = {}; rawset(self, "calls", c) end
                c[k] = { n = select("#", ...), ... }
            end
            return unpack(vals, 1, nspec)
        end
    end
    return function(self, ...)
        if not frames.recorded10 then
            local c = rawget(self, "calls"); if not c then c = {}; rawset(self, "calls", c) end
            c[k] = { n = select("#", ...), ... }
        end
        local out = {}
        for i, r in ipairs(spec) do out[i] = defaultReturn(frames, k, r[1], r[2]) end
        return unpack(out, 1, nspec)
    end
end
-- A texture or font string of a frame. Level 9 (#405): a name is the region's global name with $parent filled in, as the game
-- does for a named region (wiki: API Frame CreateFontString / CreateTexture, "name: Global name"; Blizzard's code names regions
-- "$parentText" and reads them back through _G). Levels 1-8 keep the name only on the real client and set no global.
function H.makeRegion(frames, parent, n, kind, layer, sublevel, template)
    if not frames.l9 then return stubFrame(frames, nil, frames.real and n or nil, kind, parent) end
    local name = type(n) == "string" and H.expandParent((n:gsub("%$Parent", "$parent")), parent) or nil
    local r = stubFrame(frames, template, name, kind, parent)
    if layer or sublevel then r:SetDrawLayer(layer or "ARTWORK", sublevel or 0) end
    if name then rawset(_G, name, r) end
    return r
end
-- Level 9 (feat/l9-widgetstate): setters keep their state and getters answer it (tests/fake_widgetstate.lua).
H.state9 = assert(loadfile(here .. "/fake_widgetstate.lua"))({ H = H, W = W, ws = ws, runScript = runScript, visible = visible,
    setColor = setColor, getColor = getColor,
    newActor = function(scene, name, template) return stubFrame(rawget(scene, "_frames8"), template, name, "ModelSceneActor", scene) end })
H.moveCursor = H.state9.moveCursor -- level 9: put the cursor over a frame, or at a point (tests/fake_widgetstate.lua)
-- Level 9 only (levels 7 and 8 keep the stub: the attribute stays unset).
local function setAttributeNoHandler9(self, a, v)
    if type(a) == "string" then a = a:lower() end
    local at = rawget(self, "attrs")
    if not at then at = {}; rawset(self, "attrs", at) end
    at[a] = v
end
local function member(frames, k, noCache)
    local mc = not noCache and frames.memberCache
    if mc then local hit = mc[k]; if hit then return hit end end
    local function cache(fn)
        if not noCache then
            mc = frames.memberCache
            if not mc then mc = {}; frames.memberCache = mc end
            mc[k] = fn
        end
        return fn
    end
    if frames.l9 and frames.real and k == "SetAttributeNoHandler" then return cache(setAttributeNoHandler9) end
    -- SecureHelper clears its dispatch key inside OnAttributeChanged.
    if frames.l9 and frames.real and k == "ClearAttribute" then
        return cache(function(self,name)
            local present=getAttr(self,name)~=nil
            setAttributeNoHandler9(self,name,nil)
            return present
        end)
    end
    if frames.l9 and frames.real and k == "ClearAttributes" then return cache(function(self) rawset(self, "attrs", {}) end) end
    if frames.l9 and k == "GetName" then return cache(function(self) return (H.widgetName(self)) end) end
    if frames.real and REAL[k] then return cache(REAL[k]) end
    -- Level 9 (feat/l9-v17-consumers): a method the measured widget readings (tests/fake_recorded.lua, st.measuredWidgets) answer; a method
    -- a model above answers (REAL8, the tooltip tables) never gets here.
    if frames.l9 and frames.measured9 and frames.measured9[k] then
        local measured, answer, NO, rest = frames.measured9, frames.measured9[k], frames.noAnswer9, nil
        return cache(function(self, ...) -- the measured answer, or (it answers NO) the answer without it
            local r = answer(self, ...)
            if r ~= NO then return r end
            if not rest then frames.measured9 = nil; rest = member(frames, k, true); frames.measured9 = measured end
            return rest(self, ...)
        end)
    end
    if k == "SetScript" then return cache(function(self, ev, fn)
        local sc = rawget(self, "scripts")
        if not sc then sc = H.scriptTable(frames, self); rawset(self, "scripts", sc) end
        sc[ev] = H.eventScript(self,ev,fn)
    end) end
    if k == "HookScript" then
        return cache(function(self, ev, fn)
            if fn then needsScript(self, "HookScript", ev) end
            -- A client on the processor path has no OnTooltipSetItem script on its tooltip: registering the hook fails (measured; the message is not).
            if ev == "OnTooltipSetItem" and TIP[self] and frames.surface and frames.surface.tooltipHooks == "processor" then
                error('Frame:HookScript(): GameTooltip doesn\'t have a "OnTooltipSetItem" script', 2)
            end
            -- Level 7: a hook on a script with no handler is the handler (wiki: "equivalent to SetScript"), and it returns true.
            local remember = frames.st and frames.st.traceScript
            if frames.st and frames.st.noteCallback then frames.st.noteCallback(fn) end
            local sc = rawget(self, "scripts")
            if not sc then sc = H.scriptTable(frames, self); rawset(self, "scripts", sc) end
            if frames.real and not sc[ev] then
                sc[ev] = fn
                if fn then H.noteUpdater(self, ev) end
                if remember then remember(sc, ev, fn) end
                return true
            end
            local hk = rawget(self, "hooks")
            if not hk then hk = {}; rawset(self, "hooks", hk) end
            hk[ev] = hk[ev] or {}; table.insert(hk[ev], fn)
            H.noteUpdater(self, ev)
            if remember then remember(hk[ev], #hk[ev], fn) end
            if frames.real then return true end
        end)
    end
    if k == "SetAttribute" then return cache(function(self, a, v)
        local at = rawget(self, "attrs"); if not at then at = {}; rawset(self, "attrs", at) end
        at[a] = v
    end) end
    -- Level 7: whether the widget type has a script handler, from the census (each kind's HasScript, measured 2026-11-28).
    if k == "HasScript" and frames.scripts then
        return cache(function(self, n)
            for _, s in ipairs(frames.scripts[self.kind or "Frame"] or frames.scripts.Frame or {}) do if s == n then return true end end
            return false
        end)
    end
    if k == "Show" then return cache(function(self) setShown(self, true) end) end
    if k == "Hide" then return cache(function(self) setShown(self, false) end) end
    if k == "IsShown" or k == "IsVisible" then return cache(function(self) return self.shown end) end
    -- A chainable frame here would never terminate a parent walk (e.g. an embedded library looking up a style).
    if k == "GetParent" and not frames.real then return cache(REAL.GetParent) end
    if k == "GetFrameLevel" and not frames.real then return cache(H.state9.levelOf) end
    if k == "GetPoint" and not frames.l9 then return cache(function() return "CENTER", nil, "CENTER", 0, 0 end) end
    if k == "GetStringHeight" and not frames.l9 then return cache(function() return 40 end) end
    if k == "GetStringWidth" and not frames.l9 then return cache(function() return 80 end) end
    if k == "GetText" then return cache(function(self) return self.text or "" end) end
    if k == "SetText" and not frames.l9 then return cache(function(self, v) self.text = v end) end
    if k == "SetShown" then return cache(function(self, v) setShown(self, v) end) end
    if k == "GetWidth" or k == "GetHeight" then return cache(function() return 100 end) end
    -- Level 7: a region has its name and its frame as parent
    if k == "CreateFontString" or k == "CreateTexture"
        or frames.l9 and (k == "CreateMaskTexture" or k == "CreateLine" or k == "CreateVectorGraphics") then
        local kind = k:sub(7)
        return cache(function(self, n, layer, template, sublevel)
            if kind == "FontString" then sublevel = nil end
            local region = H.makeRegion(frames, self, n, kind, layer, sublevel, kind == "VectorGraphics" and template or nil)
            if frames.l9 and kind == "FontString" then
                -- W23 probes Lua-created regions. Synthesized XML labels have their own defaults.
                ws(region).needsFont = true
                if template and template ~= "" then region:SetFontObject(template) end
            end
            if frames.l9 and not frames.recorded10 and frames.st and frames.st.sourceLocation then
                ws(region).sourceLocation = frames.st.sourceLocation(3)
            end
            if kind == "Line" and template == "MagnetismPreviewLineTemplate" then
                _G.Mixin(region, _G.MagnetismPreviewLineMixin)
            end
            return region
        end)
    end
    if k == "CreateAnimationGroup" then return cache(function(self) if frames.l9 then return H.makeAnimGroup(frames, self) end return stubFrame(frames) end) end
    -- Level 9: a setter keeps its state and the getter of its slot answers it; an unset getter answers its default.
    if frames.l9 then local m = H.state9.member(frames, k); if m then return cache(m) end end
    -- Level 8: a documented method answers its typed default (#367).
    local typed = frames.l8 and typedMember(frames, k)
    if typed then return cache(typed) end
    -- chainable: GetNormalTexture():SetTexCoord() works. The last arguments of each call are kept in .calls.
    local reuseAnswer = k:find("^Set") and not k:find("^Set[Uu]p") or k:find("^Update") or k:find("^Refresh")
    return cache(function(self, ...)
        if not frames.recorded10 then
            local c = rawget(self, "calls"); if not c then c = {}; rawset(self, "calls", c) end
            c[k] = { n = select("#", ...), ... }
        end
        -- At level 10 Blizzard's code makes such calls at each event: one answer for each method, or the client grows all the time. Only for
        -- a method that acts. One that makes an object gives a new one each time (AlertFrame:AddQueuedAlertFrameSubSystem).
        if not (reuseAnswer and frames.st and frames.st.level10) then return stubFrame(frames) end
        local w = ws(self)
        local answers = w.answers
        if not answers then answers = {}; w.answers = answers end
        local ans = answers[k]
        if not ans then ans = stubFrame(frames); answers[k] = ans end
        return ans
    end)
end

-- The names a frame of this widget type made from these templates (a comma or space list) answers to: the type's methods, and
-- the methods and child keys of each template the surface lists. Returns the allowed names and the child keys among them. A template the surface does not list (an addon's own, or one
-- nobody read from Blizzard's source) makes the frame take any method, so this returns nil.
function H.templateMethods(surface, kind, template, kindLower)
    local cache = surface.templateCache
    if not cache then cache = {}; surface.templateCache = cache end
    local kl = kindLower or kind:lower()
    local byTpl = cache[kl]
    if not byTpl then byTpl = {}; cache[kl] = byTpl end
    local hit = byTpl[template]
    if hit ~= nil then
        if hit == false then return nil end
        return hit.methods, hit.keys, hit.extra
    end
    local typeSet = surface.widgetsByLower[kl]
    local set, keys, extra = {}, {}, {}
    for n in pairs(typeSet) do set[n] = true end
    for name in template:gmatch("[^,%s]+") do
        local t = surface.templates and surface.templates[name]
        if not t then byTpl[template] = false; return nil end
        for n in pairs(t.methods) do
            if not set[n] then set[n] = true; extra[#extra + 1] = n end
        end
        for n in pairs(t.keys) do
            if not set[n] then set[n] = true; extra[#extra + 1] = n end
            keys[n] = true
        end
    end
    byTpl[template] = { methods = set, keys = keys, extra = extra }
    return set, keys, extra
end

-- Level 8: the frames whose parent is this one, in the order they were made (GetChildren: frames; GetRegions: textures and
-- font strings).
-- Level 9 (#399): a frame answered for a key the data does not hold (guessed) is no child the game has: GetChildren skips it, or a (gap W13)
-- walk that reads a few keys on every frame (ControlsIn: SearchBox, FilterButton) makes eight children per frame, to any depth.
H.guessedKeys = setmetatable({}, { __mode = "k" })
-- Level 9: the frames the census made and the children of its data: Blizzard's XML gives their buttons the Normal and Pushed textures
-- (CharacterFrame.xml RightPaneToggleButton), which the census cannot list, so a button of theirs answers a texture where an addon's own
-- idle button answers nil (tests/fake_recorded.lua).
H.blizzardFrames = setmetatable({}, { __mode = "k" })
-- Level 9 (fix/review-guess): the name a guessed frame was read by, and every key, call or number default the model made up with no (gap W13)
-- client data behind it, once per name in frames.guessed9, for the runner's warning. A typo (GameMenuFrame.Tilte) answers as
-- a frame, so only this record tells the author.
H.guessPath = setmetatable({}, { __mode = "k" })
-- Level 10: whether Blizzard's own code asks for the key. That says nothing about the addon, so the report leaves it out.
function H.stockAsks(frames)
    if not frames.built10 then return false end
    if frames.recorded10 then return true end -- the login is being built
    local source = "@" .. frames.st.uiSource.folder .. "/"
    for level = 3, 20 do
        local info = debug.getinfo(level, "S")
        if not info then return false end
        if info.source:sub(1, #source) == source then return true end
        if info.what ~= "C" and info.source:sub(1, #modelSource) ~= modelSource then return false end
    end
    return false
end
function H.noteGuess(frames, self, k)
    local base = H.widgetName(self) or H.guessPath[self]
    local label = (base and tostring(base) or "?") .. (k:sub(1, 1) == "(" and "" or ".") .. tostring(k)
    if H.stockAsks(frames) then return label end
    frames.guessed9 = frames.guessed9 or {}
    frames.seenGuess9 = frames.seenGuess9 or {}
    if not frames.seenGuess9[label] then
        frames.seenGuess9[label] = true
        frames.guessed9[#frames.guessed9 + 1] = label
    end
    return label
end
-- Moves one frame in the index below: with a whole login screen, a new index for each move takes minutes. A region drops the index.
function H.moveInIndex(frames, self, p, isFrame)
    local ix = frames and rawget(frames, "childIndex")
    if not ix then return end
    if ix.at[self] == nil then return end -- it joins with its new parent when the index grows
    local old = ix.kids[ix.at[self]]
    if old then
        for i = 1, #old do if old[i] == self then table.remove(old, i) break end end
    end
    if p ~= nil then
        local new = ix.kids[p]
        if not new then new = {}; ix.kids[p] = new end
        if isFrame then
            new[#new + 1] = self
            ix.moved = ix.moved or {}; ix.moved[self] = ws(self).childOrder
        else
            local myOrder = (W[self] and W[self].childOrder) or ix.pos[self] or 0
            local at = #new + 1
            local moved, pos = ix.moved, ix.pos
            while at > 1 do
                local prev = new[at - 1]
                local prevOrder = (moved and moved[prev]) or pos[prev] or 0
                if prevOrder <= myOrder then break end
                at = at - 1
            end
            table.insert(new, at, self)
        end
    end
    ix.at[self] = p or false
    if not p then ix.roots[self] = true elseif ix.at[p] == nil then ix.roots[p] = true end
end
-- The frames of a parent come from an index built once and grown with the frame list (a walk over a large tree scanned the whole list
-- for every frame); SetParent moves a frame in it, or drops it for a region.
local function frameIndex(frames)
    local ix = rawget(frames, "childIndex")
    -- at: the parent each frame is listed under. pos: its place in the frame list. roots: frames without a parent, and parents outside the list.
    if not ix then ix = { n = 0, kids = {}, at = {}, pos = {}, roots = {} }; rawset(frames, "childIndex", ix) end
    for i = ix.n + 1, #frames do
        local w = W[frames[i]]
        ix.at[frames[i]] = w and w.parent or false
        ix.pos[frames[i]] = i
        if not (w and w.parent) then ix.roots[frames[i]] = true end
        if w and w.parent ~= nil then
            local l = ix.kids[w.parent]
            if not l then l = {}; ix.kids[w.parent] = l end
            if ix.at[w.parent] == nil then ix.roots[w.parent] = true end
            local at, order = #l + 1, w.childOrder or i
            while ix.moved and at > 1 and ix.moved[l[at - 1]] and ix.moved[l[at - 1]] > order do at = at - 1 end
            if w.childOrder then ix.moved = ix.moved or {}; ix.moved[frames[i]] = order end
            table.insert(l, at, frames[i])
        end
    end
    ix.n = #frames
    return ix
end
-- The frames that are shown with all their parents, each with its place in the frame list. A login has tens of thousands of hidden frames,
-- so this walks down from the roots and leaves a hidden branch at its top.
function H.shownFrames(frames)
    local ix, out, seen = frameIndex(frames), {}, {}
    local function walk(f)
        if seen[f] or not rawget(f, "shown") then return end
        seen[f] = true
        if ix.pos[f] then out[f] = ix.pos[f] end
        for _, c in ipairs(ix.kids[f] or {}) do if W[c] and W[c].parent == f then walk(c) end end
    end
    -- A parent outside the list can have parents of its own, and a test can give a parent that is no frame. Such a value hides nothing.
    local function shownAbove(f, depth)
        return type(f) ~= "table" or depth > 100 or rawget(f, "shown") and shownAbove(W[f] and W[f].parent, depth + 1)
    end
    for f in pairs(ix.roots) do
        if type(f) ~= "table" then
            for _, c in ipairs(ix.kids[f] or {}) do if W[c] and W[c].parent == f then walk(c) end end
        elseif (not ix.pos[f] or not (W[f] and W[f].parent)) and shownAbove(W[f] and W[f].parent, 0) then walk(f) end
    end
    return out
end
local function indexedChildren(frames, self, regions, shownOnly)
    local ix, out = frameIndex(frames), {}
    for _, f in ipairs(ix.kids[self] or {}) do
        -- The flattened template census includes nested keys. Only real XML children belong in the traversal.
        if W[f] and not W[f].censusPlaceholder and not W[f].noChild and not H.guessedKeys[f] and W[f].parent == self
            and (not shownOnly or f.shown) and (REGION_KINDS[tostring(f.kind):lower()] or false) == regions then
            out[#out + 1] = f
        end
    end
    return out
end
local function childrenOf(frames, self, regions)
    local list = indexedChildren(frames, self, regions)
    -- Level 10: a recorded key whose kind nobody measured stands for a font string as often as for a frame. Blizzard's file made the
    -- children of this frame, and a layout that also counts such a stand-in measures from the corner of the screen.
    if frames.built10 and frames.built10[self] then
        for i = #list, 1, -1 do if ws(list[i]).unmeasured then table.remove(list, i) end end
    end
    return unpack(list)
end

-- Snapshot the recipients before callbacks can hide, move or show them again.
local function queueVisibility(frames, queue, f, event, initial, path)
    path = path or {}
    if path[f] then return end -- a parent chain that loops back
    path[f] = true
    -- Measured on both clients (CTProbeWidgets order.*, gap W23): the children come before their parent, and a frame that is
    -- visible after its template's OnLoad gets OnShow even when OnLoad hid and showed it.
    for _, child in ipairs(indexedChildren(frames, f, false, true)) do
        if not initial or ws(child).xmlTemplateChild then
            queueVisibility(frames, queue, child, event, initial, path)
        end
    end
    path[f] = nil
    queue[#queue + 1] = { f, event }
end

function H.notifyVisibility(frames, f, shown, initial)
    local event = shown and "OnShow" or "OnHide"
    local queue = frames.visibilityQueue
    if queue then
        queueVisibility(frames, queue, f, event, initial)
        return
    end
    queue = {}
    frames.visibilityQueue = queue
    queueVisibility(frames, queue, f, event, initial)
    local ok, err = pcall(function()
        local index = 1
        while index <= #queue do
            local change = queue[index]
            runScript(change[1], change[2])
            index = index + 1
        end
    end)
    frames.visibilityQueue = nil
    if not ok then error(err, 0) end
end
-- The widget types each type is (wiki: Widget API, the type hierarchy): IsObjectType("Frame") is true for a Button.
local WIDGET_PARENT = { button = "frame", checkbutton = "button", editbox = "frame", scrollframe = "frame", slider = "frame",
    statusbar = "frame", cooldown = "frame", gametooltip = "frame", colorselect = "frame", messageframe = "frame",
    scrollingmessageframe = "frame", simplehtml = "frame", model = "frame", playermodel = "model", dressupmodel = "playermodel",
    tabardmodel = "playermodel", cinematicmodel = "playermodel", modelscene = "frame", eventframe = "frame", dropdownbutton = "button",
    itembutton = "button", eventbutton = "button", dropdowntogglebutton = "button", auracontainer = "frame", minimap = "frame", movieframe = "frame", browser = "frame", frame = "region", texture = "region",
    masktexture = "texture", line = "texture", fontstring = "region", vectorgraphics = "region", region = "scriptregion", scriptregion = "object",
    animationgroup = "object", animation = "object", font = "object" }
-- Methods every widget has, whatever its type's census lists.
local UNIVERSAL8 = { GetObjectType = true, IsObjectType = true }
-- W23: the initial FontString size is a readback, not an explicit text wrapping constraint.
local function requestedDimension(self, axis)
    local frames = rawget(self, "_frames8")
    return W[self] and W[self][axis] or frames and frames.l9 and self.kind == "FontString" and 1 or 0
end
local function dimensions(self, ignoreRect)
    local w, h
    local frames = rawget(self, "_frames8")
    if frames and frames.l9 and not ignoreRect then w, h = H.state9.resolvedSize(self) end
    return w or requestedDimension(self, "w"), h or requestedDimension(self, "h")
end
function H.resizeWidget(f,w,h)
    local state=ws(f)
    local oldW,oldH=state.w or 0,state.h or 0
    if state.settled and state.sentW == nil then state.sentW, state.sentH = oldW, oldH end
    state.w,state.h=w or state.w,h or state.h
    w,h=w or oldW,h or oldH
    local frames = rawget(f, "_frames8")
    if frames and frames.l9 and not state.xmlSizeWrite and (w ~= oldW or h ~= oldH) then
        local intrinsic = state.intrinsicScripts and state.intrinsicScripts.OnSizeChanged
        -- Intrinsic callbacks become valid only after their XML OnLoad.
        if intrinsic then
            if rawget(f, "callbackTables") or rawget(f, "isScrollingMessageFrame") then runScript(f, "OnSizeChanged", w, h) end
        else frames.sizeDirty, state.resized = true, true end
    end
end
-- Measured on both clients (CTProbeWidgets, gap W23): SetSize runs no script. The layout does, when code reads the frame's size or at the
-- next frame: once for several changes, never for a frame with no anchor, and also when the frame it hangs on changed its size.
local function reportSize(f)
    local state = W[f]
    local points = state and state.s9 and state.s9.points
    if not points or #points == 0 then return end
    local w, h = dimensions(f)
    if state.sentW == w and state.sentH == h then return end
    -- A part of a stock frame or template has its first layout behind it: only a later change is news.
    local first = state.sentW == nil and (state.settled or state.census or not state.resized and not state.createdAs)
    state.sentW, state.sentH = w, h
    local sc, hk = rawget(f, "scripts"), rawget(f, "hooks")
    if first or not ((sc and sc.OnSizeChanged) or (hk and hk.OnSizeChanged)) or state.intrinsicScripts and state.intrinsicScripts.OnSizeChanged then return end
    runScript(f, "OnSizeChanged", w, h)
end
-- The stock interface is laid out before an addon loads, so its frames have nothing to report then.
function H.settleSizes(frames)
    frames.sizeDirty = nil
    for i = 1, #frames do
        local state = W[frames[i]]
        if state then state.settled = true end
    end
end
function H.reportSizes(frames)
    for _ = 1, 20 do -- a handler can change another size; what is still moving after 20 rounds goes on in the next frame
        if not frames.sizeDirty then return end
        frames.sizeDirty = nil
        local most, list = #frames, frames.sized or {}
        local i = H.nextUpdater(list, 0, 1)
        while i and i <= most do
            local f = frames[i]
            local sc, hk = rawget(f, "scripts"), rawget(f, "hooks")
            if sc and sc.OnSizeChanged or hk and hk.OnSizeChanged then reportSize(f) end
            i = H.nextUpdater(list, i, 1)
        end
    end
end
local function readDimensions(self, ignoreRect)
    local frames = rawget(self, "_frames8")
    local w, h = dimensions(self, ignoreRect)
    if frames and frames.l9 and rawget(self, "scripts") then reportSize(self) end -- the caller gets the size its script then may change
    return w, h
end
H.FRAME_KIND = {}
for _, kind in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar", "Cooldown", "GameTooltip" }) do
    H.FRAME_KIND[kind:upper()] = kind
end
local REAL8 = {
    GetObjectType = function(self)
        local kind = self.kind or "Frame"
        return H.FRAME_KIND[kind] or kind -- CreateFrame("BUTTON") makes a "Button" (measured)
    end,
    IsObjectType = function(self, t)
        if type(t) ~= "string" then return false end
        local want, k = t:lower(), tostring(self.kind or "Frame"):lower()
        for _ = 1, 12 do
            if not k then return false end
            if k == want then return true end
            k = WIDGET_PARENT[k]
        end
        return false
    end,
    GetChildren = function(self) return childrenOf(rawget(self, "_frames8"), self, false) end,
    GetRegions = function(self) return childrenOf(rawget(self, "_frames8"), self, true) end,
    GetNumChildren = function(self) return select("#", childrenOf(rawget(self, "_frames8"), self, false)) end,
    GetNumRegions = function(self) return select("#", childrenOf(rawget(self, "_frames8"), self, true)) end,
    -- A font object or font string keeps its font; a census font object answers its measured font (#369).
    SetFont = function(self, path, size, flags) ws(self).font = { path, size, flags or "" }; return true end,
    GetFont = function(self)
        local f = W[self] and W[self].font
        if not f then
            local fonts = rawget(self, "_frames8") and rawget(self, "_frames8").fonts
            f = fonts and H.widgetName(self) and fonts[H.widgetName(self)]
        end
        if f then return f[1], f[2], f[3] end
        -- W23: both widgets expose a Font reference before they have a font path or size.
        local frames = rawget(self, "_frames8")
        if frames and frames.l9 and (self.kind == "EditBox" or self.kind == "MessageFrame" or W[self] and W[self].needsFont) then
            local state = W[self] and W[self].s9
            local object = state and state.FontObject and state.FontObject[1]
            if not object or object == state.initialFont then
                -- W23: unstyled Lua font strings have a negative height but no rendered line.
                return nil, self.kind == "FontString" and -2836.6115722656 or 0, ""
            end
            if type(object) == "table" and type(object.GetObjectType) == "function" and object:GetObjectType() == "Font" then
                return object:GetFont()
            end
        end
        return "Fonts\\FRIZQT__.TTF", 12, "" -- (unmeasured, chosen, gap W7: the game's default font)
    end,
    -- W23: fresh frames start at 0 by 0.
    SetSize = function(self, w, h) H.resizeWidget(self,tonumber(w) or 0,tonumber(h) or 0) end,
    SetWidth = function(self, w) H.usage(self, tonumber(w), "SetWidth", "width"); H.resizeWidget(self,tonumber(w) or 0,nil) end,
    SetHeight = function(self, h) H.usage(self, tonumber(h), "SetHeight", "height"); H.resizeWidget(self,nil,tonumber(h) or 0) end,
    GetWidth = function(self, ignoreRect) local w = readDimensions(self, ignoreRect); return w end,
    GetHeight = function(self, ignoreRect) local _, h = readDimensions(self, ignoreRect); return h end,
    GetSize = readDimensions,
    SetMinMaxValues = function(self, lo, hi) local s = ws(self); s.lo, s.hi = tonumber(lo) or 0, tonumber(hi) or 0 end,
    GetMinMaxValues = function(self) return W[self] and W[self].lo or 0, W[self] and W[self].hi or 0 end,
    SetTexture = function(self, tex)
        local s = ws(self)
        s.texture = tex
        H.paintOver(self, true)
        if tex == nil then s.picture = false end -- an atlas set before is gone too
        return true
    end,
    GetTexture = function(self) return W[self] and W[self].texture end,
    SetScrollChild = function(self, c)
        ws(self).scrollChild = c
        if type(c) == "table" and ws(c).parent ~= self then
            ws(c).parent = self
            H.moveInIndex(rawget(c, "_frames8"), c, self, false)
        end
        local fr = rawget(self, "_frames8")
        if fr and fr.l9 then H.state9.scrollChildSet(self, c) end
    end,
    GetNineSlicePiece = function(self, name) return rawget(self, name) end,
    GetScrollChild = function(self) return W[self] and W[self].scrollChild end,
    GetEffectiveScale = function(self)
        local s, f, d = 1, self, 0
        while f do
            d = d + 1
            if d > 32 then
                local seen = {}
                while f and not seen[f] do seen[f] = true; s = s * (W[f] and W[f].scale or 1); f = W[f] and W[f].parent end
                return s
            end
            local wf = W[f]
            if wf then
                if wf.scale then s = s * wf.scale end
                f = wf.parent
            else
                break
            end
        end
        return s
    end,
}
-- Level 8 (#367): one metatable per widget type, as in the game: its __index is a table of the type's methods, so
-- getmetatable(f).__index.SetScript(other, ...) works and a method put there reaches every frame of the type, whatever its
-- templates (a template's methods go on the frame itself). Each method looks at the frame it is called on (a tooltip's lines,
-- a protected frame in combat) when it runs.
-- Level 9: a ScrollingMessageFrame is made in Lua on these clients, from Frame with FontableFrameMixin's methods mixed in
-- (wow-ui-source Blizzard_SharedXMLBase/ScrollingMessageFrame.lua and FontableFrameMixin.lua), so its census method list lacks them.
-- Level 9 (#410): ScrollingMessageFrameMixin's public methods (Blizzard_SharedXML/ScrollingMessageFrame.lua); the census lists none of them.
-- A setter keeps its value and the getter of the same name answers it; any other answers nothing.
local SMF9 = {}
for name in ([[GetNumMessages GetMessageInfo ForEachMessage RemoveMessagesByPredicate AdjustMessageColors TransformMessages
    ForEachVisibleLineText ForEachMessageInfoText SetScrollAllowed IsScrollAllowed ScrollByAmount ScrollUp ScrollDown PageUp PageDown
    ScrollToTop ScrollToBottom AddOnDisplayRefreshedCallback SetOnScrollChangedCallback GetOnScrollChangedCallback SetOnTextCopiedCallback
    GetOnTextCopiedCallback SetOnLineRightClickedCallback GetOnLineRightClickedCallback SetScrollOffset GetScrollOffset GetMaxScrollRange
    GetNumVisibleLines AtTop AtBottom SetMaxLines GetMaxLines GetPagingScrollAmount SetFading GetFading SetTimeVisible GetTimeVisible
    SetFadeDuration GetFadeDuration Clear SetInsertMode GetInsertMode SetTextCopyable IsTextCopyable IsSelectingText ResetAllFadeTimes
    BackFillMessage AddMessage]]):gmatch("%S+") do SMF9[name] = true end
local function smfMethod(k)
    local stem = k:match("^Set(.+)")
    if stem then return function(self, v) rawset(self, "smf_" .. stem, v) end end
    local g = k:match("^Get(.+)") or k:match("^Is(.+)")
    if g then
        local zero = { NumMessages = 0, MaxScrollRange = 0, NumVisibleLines = 0, ScrollOffset = 0, PagingScrollAmount = 1 }
        return function(self) local v = rawget(self, "smf_" .. g); if v == nil then v = zero[g] end; return v end
    end
    if k == "AtTop" or k == "AtBottom" then return function() return true end end
    return function() end
end
local FONTABLE9 = { SetFont = true, GetFont = true, SetFontObject = true, GetFontObject = true, SetTextColor = true, GetTextColor = true,
    SetJustifyH = true, GetJustifyH = true, SetJustifyV = true, GetJustifyV = true, SetShadowColor = true, GetShadowColor = true,
    SetShadowOffset = true, GetShadowOffset = true, SetSpacing = true, GetSpacing = true, SetIndentedWordWrap = true, GetIndentedWordWrap = true }
-- Level 9: the frames sharedMeta made for a key it only guessed is a child frame (a capitalised name no verb starts). Blizzard's (gap W13)
-- mixin methods read as such a name too (GameMenuFrame.Layout, WorldMapFrame.Minimize), and the census cannot tell them apart.
-- hooksecurefunc on one reads it as the method it is (see H.taint).
-- Level 9 (#410): a child named ScrollBox is Blizzard's WowScrollBoxList (or WowScrollBox) by parentKey convention, and the census
-- lost its template: it takes the ScrollBox methods (tests/fake_blizzard.lua) so its values (CalculateEdgeFade) are numbers.
function H.keyedMixin(key, frame, deferView)
    if key == "IconSelector" then
        rawset(frame, "GetPadding", function() return 0, 0, 0, 0, 0 end)
        rawset(frame, "GetStride", function() return 10 end)
        rawset(frame, "GetButtonWidth", function() return 36 end)
        return
    end
    if key == "slideOut" then
        local anim = { SetOffset = function() end, GetOffset = function() return 0, 0 end, SetDuration = function() end, GetDuration = function() return 0 end, GetObjectType = function() return "Translation" end }
        rawset(frame, "GetAnimations", function() return anim end)
        return
    end
    local m = key == "ScrollBox" and rawget(_G, "ScrollBoxListMixin") or key == "ScrollBar" and rawget(_G, "ScrollBarMixin")
    if not m then return end
    if type(m) == "table" then for k, v in pairs(m) do rawset(frame, k, v) end end
    -- XML-backed lists get their view in applyFields9 after ScrollTarget and Shadows exist.
    if key == "ScrollBox" and not deferView then H.defaultView9(frame) end
end
-- W23 measured these calls without arguments. Error wording is illustrative.
local NEEDS_ARGUMENT9 = { GetPointByName = true, GetScript = true, HasScript = true,
    IsObjectType = true, GetAttribute = true, GetInheritableForbiddenAspects = true,
    GetVertexOffset = true, GetMaskTexture = true, GetUnboundedStringWidthForText = true,
    GetFontStringByID = true, HasMessageByID = true }
-- W23 measured these SimpleHTML errors. Both pins require a text type before formatting arguments.
local HTML_TAG9 = { P = true, H1 = true, H2 = true, H3 = true }
local HTML_FORMAT_ARGS9 = {
    GetFont = 1, GetIndentedWordWrap = 1, GetShadowColor = 1, GetShadowOffset = 1, GetSpacing = 1,
    GetFontObject = 1, GetJustifyH = 1, GetJustifyV = 1, GetTextColor = 1,
    SetFont = 4, SetIndentedWordWrap = 2, SetShadowColor = 4, SetShadowOffset = 3, SetSpacing = 2,
    SetFontObject = 2, SetJustifyH = 2, SetJustifyV = 2, SetTextColor = 4,
}
-- Sliders and status bars keep their value between the minimum and maximum. An empty or reversed range is left alone (chosen, gap W23).
function H.inRange(self, value)
    local s = W[self]
    if not s or not s.lo or not s.hi or type(value) ~= "number" then return value end
    return math.min(math.max(value, s.lo), s.hi)
end
do -- the slider of level 10, in a block of its own: a Lua file holds at most 200 local variables
-- The nearest single precision number: the client keeps a slider's value and step as one.
local function single(v)
    if v == 0 or v ~= v or v == math.huge or v == -math.huge then return v end
    local m, e = math.frexp(v)
    m = m * 2 ^ 24
    local whole = math.floor(m)
    if m - whole > 0.5 or (m - whole == 0.5 and whole % 2 == 1) then whole = whole + 1 end -- a tie goes to the even number
    return math.ldexp(whole, e - 24)
end
-- Measured on both clients (CTSample values, #1108): a slider always keeps its value on a step from the minimum, also without SetObeyStepOnDrag,
-- and up from the middle. The maximum stays the maximum. The step of a new slider is 0.001, so a value can come back a little different.
local function onStep(self, value)
    local s, by = W[self], single(self:GetValueStep() or 0)
    value = math.min(math.max(single(value), s.lo), s.hi)
    if by <= 0 or value >= s.hi then return value end
    return math.min(s.hi, single(s.lo + single(math.floor(single(single(value - s.lo) / by) + 0.5) * by)))
end
-- The level 10 slider. It moves its value itself, so an addon that replaces SetValue is not called back.
function H.moveSlider(self, value, quiet)
    local s = ws(self)
    if s.lo == nil then value = single(value) else value = onStep(self, value) end -- only a recorded slider can lack its range here
    -- Measured on both clients (#1108): a move of 0.00000006 (0.9 on a new step) tells nothing, one of 0.0000005 (5 on a new step) does.
    -- The limit between them is inferred: the smallest step of a single precision 1 (gap W23).
    local tells = not s.value or math.abs(value - s.value) > 2 ^ -23
    s.value = value -- a small move is kept, so the value stays inside its range
    if tells and not quiet then runScript(self, "OnValueChanged", value, false) end
end
H.slider10 = {
    SetValue = function(self, real, recorded, value)
        if ws(self).lo ~= nil or recorded then H.moveSlider(self, tonumber(value) or 0) end
    end,
    SetValueStep = function(self, real, _, ...)
        real(self, ...)
        local s = ws(self)
        if s.value ~= nil and s.lo ~= nil then H.moveSlider(self, s.value) end
    end,
    SetMinMaxValues = function(self, real, _, lo, hi)
        local s = ws(self)
        lo, hi = single(tonumber(lo) or 0), single(tonumber(hi) or 0) -- single precision is inferred for the limits (gap W23)
        if lo > hi then error("Slider:SetMinMaxValues(): max must be >= min", 3) end
        if lo == s.lo and hi == s.hi then return end
        real(self, lo, hi)
        runScript(self, "OnMinMaxChanged", lo, hi)
        if s.value ~= nil then H.moveSlider(self, s.value) end -- a value that nobody set does not move and tells nothing
    end,
}
end
local NUMBER_SUFFIX9
local function decoration(k)
    return k:find("Inset") or k:find("NineSlice") or k:find("Border") or k:find("Background") or k:find("Overlay") or k:find("Portrait") or k == "Bg" or k == "BG"
end
local function sharedMeta(frames, kind, census)
    frames.meta8 = frames.meta8 or {}
    census = census and frames.l9 and type(kind) == "string" -- level 9 (#410): a census frame of a measured kind
    local key = (census and "census9:" or "") .. tostring(kind):lower()
    local mt = frames.meta8[key]
    if mt then return mt end
    local vector = frames.l9 and key == "vectorgraphics" and H.state9.vectorGraphics
    -- A key that is no method of the widget type reads nil, as in the game (level 7 answered any key with a stub method). A
    -- frame of no known type keeps answering any key. A level 8 model counts only where the census gives the type the method.
    local allowed = type(kind) == "string" and frames.surface and frames.surface.widgetsByLower and frames.surface.widgetsByLower[kind:lower()]
    -- Level 9 (#410): a type the census lists with no method at all (Minimap) is a type it did not measure.
    if frames.l9 and allowed and next(allowed) == nil then allowed = nil end
    local index = setmetatable({}, { __index = function(t, k)
        if type(k) ~= "string" then return nil end
        local w9 = frames.l9 and frames.widgets9 and frames.widgets9[key] -- level 9 (feat/l9-helpers): DropdownButton:SetupMenu and its mixin
        if w9 and w9[k] then return w9[k] end
        if allowed and not allowed[k] and not UNIVERSAL8[k] and not census and not (frames.l9 and key == "scrollingmessageframe" and (FONTABLE9[k] or SMF9[k])) then return nil end
        local requiresArg = frames.l9 and NEEDS_ARGUMENT9[k]
        local lineAnchor = frames.l9 and (key == "line" or key == "census9:line") and (k == "GetPoint" or k == "GetNumPoints")
        local htmlArgs = frames.l9 and (key == "simplehtml" or key == "census9:simplehtml") and HTML_FORMAT_ARGS9[k]
        local restricted = combatRestricted(frames, k)
        local hasTip = (frames.l9 and TOOLTIP9[k]) or TOOLTIP7[k]
        local hasSmf = frames.l9 and SMF9[k]
        local hasVec = vector and vector[k]
        local specialKind = k == "SetPoint" or k == "SetValue" or k == "GetValue" or k == "SetMinMaxValues" or (frames.l9 and H.slider10[k])
        local cachedReal, cachedGen
        local fn
        if not lineAnchor and not requiresArg and not htmlArgs and not restricted and not hasTip and not hasSmf and not hasVec and not specialKind then
            if REAL8[k] then
                fn = REAL8[k]
            else
                fn = function(self, ...)
                    local gen = frames.memberGen or 0
                    if cachedGen ~= gen then
                        cachedReal = member(frames, k)
                        cachedGen = gen
                    end
                    return cachedReal(self, ...)
                end
            end
        else
            local smfFn = hasSmf and smfMethod(k) or nil
            fn = function(self, ...)
                if lineAnchor then error("Line:" .. k .. "(): Wrong object type for function", 2) end
                if requiresArg and select("#", ...) == 0 then
                    error("Usage: " .. k .. " requires an argument", 2)
                end
                local real = hasVec
                    or (hasTip and type(self) == "table" and TIP[self] and hasTip)
                    or REAL8[k]
                    or (smfFn and type(self) == "table" and (tostring(rawget(self, "kind")):lower() == "scrollingmessageframe"
                        or (H.widgetName(self) or ""):match("^ChatFrame%d+$")) and smfFn)
                if not real then
                    local gen = frames.memberGen or 0
                    if cachedGen ~= gen then
                        cachedReal = member(frames, k)
                        cachedGen = gen
                    end
                    real = cachedReal
                end
                if restricted and type(self) == "table" and self.protected then
                    if inCombat() and not (frames.st and frames.st.secureCall and frames.st.secureCall(k, self)) then
                        if frames.st then
                            frames.st.blockedActions = frames.st.blockedActions or {}
                            frames.st.blockedActions[#frames.st.blockedActions + 1] = { addon = "Addon", action = k, frame = self.name }
                        end
                        for _, fr in ipairs(frames) do
                            local evs, sc = rawget(fr, "events"), rawget(fr, "scripts")
                            if type(evs) == "table" and evs.ADDON_ACTION_BLOCKED and type(sc) == "table" and sc.OnEvent then
                                pcall(sc.OnEvent, fr, "ADDON_ACTION_BLOCKED", "Addon", k)
                            end
                        end
                        error(("Interface action failed because of an AddOn: %s on protected frame %s in combat"):format(k, tostring(self.name)), 2)
                    end
                end
                -- Level 8: a protected frame anchors to any frame; one anchored to a font string ignores the call without an error
                -- (wiki: API ScriptRegionResizing SetPoint, Details). Level 7 raised for any frame but UIParent.
                if k == "SetPoint" and type(self) == "table" and self.protected then
                    local rel = select(2, ...)
                    if type(rel) == "string" then rel = rawget(_G, rel) end
                    if type(rel) == "table" and tostring(rel.kind):lower() == "fontstring" then return end
                end
                -- Both W23 runs set the value before the first range. Fresh bars and sliders stay at zero.
                if frames.l9 and k == "SetValue" and (key == "slider" or key == "statusbar") and ws(self).lo == nil then return end
                if frames.l9 and k == "SetValue" and kind and kind:lower() == "statusbar" then
                    local before = self:GetValue()
                    if frames.st and frames.st.level10 then before = ws(self).value end -- the first value always tells (#1108)
                    H.state9.setStatusValue(self, ...)
                    local value = self:GetValue()
                    if value ~= before then runScript(self, "OnValueChanged", value) end
                    return
                end
                local ten = frames.l9 and frames.st and frames.st.level10 and type(self) == "table"
                -- Measured on both clients (CTSample values, #1108): a status bar that has no value yet answers its minimum.
                if ten and k == "GetValue" and kind and kind:lower() == "statusbar" and W[self] and W[self].value == nil then return W[self].lo or 0 end
                if ten and H.slider10[k] and kind and kind:lower() == "slider" then return H.slider10[k](self, real, census, ...) end
                if frames.l9 and k == "SetMinMaxValues" and kind and (kind:lower() == "statusbar" or key == "slider") then
                    local lo, hi = self:GetMinMaxValues()
                    if ten and ws(self).lo == nil then lo = nil end -- the first range always tells, also 0 to 0
                    local from, to = tonumber((...)) or 0, tonumber((select(2, ...))) or 0
                    -- Measured (CTProbeWidgets, gap W23): a reversed range is an error on a Slider, and the upper value twice on a StatusBar.
                    if from > to then
                        if key == "slider" then error("Slider:SetMinMaxValues(): max must be >= min", 2) end
                        from = to
                    end
                    real(self, from, to, select(3, ...))
                    local newLo, newHi = self:GetMinMaxValues()
                    if newLo ~= lo or newHi ~= hi then runScript(self, "OnMinMaxChanged", newLo, newHi) end
                    -- A narrower range moves the value into it. A value that nobody set does not move and tells nothing (#1108).
                    if ten and ws(self).value == nil then return end
                    if H.inRange(self, self:GetValue()) ~= self:GetValue() then self:SetValue(self:GetValue()) end
                    return
                end
                if frames.l9 and key == "slider" and k == "SetValue" then
                    local before = self:GetValue()
                    real(self, H.inRange(self, tonumber((...)) or 0))
                    local value = self:GetValue()
                    if value ~= before then runScript(self, "OnValueChanged", value, false) end
                    return
                end
                if htmlArgs then
                    local tag = type((...)) == "string" and (...):upper()
                    if not HTML_TAG9[tag] or select(htmlArgs, ...) == nil then
                        error("Usage: SimpleHTML:" .. k .. " requires a text type and its formatting arguments", 2)
                    end
                    -- ItemTextFrame formats paragraphs and headings independently. Use the same font methods for each tag.
                    local state = ws(self)
                    state.htmlStyles = state.htmlStyles or {}
                    local style = state.htmlStyles[tag]
                    if not style then
                        style = { kind = "FontString", _frames8 = frames }
                        state.htmlStyles[tag] = style
                    end
                    if k == "SetFont" then real(style, select(2, ...)); return end
                    return real(style, select(2, ...))
                end
                return real(self, ...)
            end
        end
        rawset(t, k, fn)
        return fn
    end })
    -- Level 9 (fix/l9-idle2): the game's metatable __index of a widget type is a table holding every method of the type, and an addon
    -- reads it with next (OPie's exui copies it to build its own object API, then calls f:SetWidth on the result). The lazy table
    -- lists only the methods read so far, so every method the census gives the type is made now.
    if frames.l9 and allowed then
        for k in pairs(allowed) do local _ = index[k] end
        for k in pairs(UNIVERSAL8) do local _ = index[k] end
    end
    frames.methodTables = frames.methodTables or {} -- the option secrets of ct test wraps some methods (tests/fake_secret_frames.lua)
    table.insert(frames.methodTables, index)
    if frames.newMethods then frames.newMethods(index) end
    mt = { __index = index }
    -- Level 9 (#391): a frame of no known type (a key the census lists, a template's child) answers a key that is no widget method
    -- as a frame, since a child frame is read as Parent.Child.Grandchild (SettingsPanel.Container.SettingsList) and the census lists
    -- keys one level down only. A name that starts like a method (SetX, GetX, OnX) stays a method, and a call on a frame answers
    -- a chainable stub, so a Blizzard mixin method the census cannot name works too.
    -- #410: a frame of unknown kind, or a census frame (its kind is measured), answers a function only for a method-shaped key
    -- (capitalised: Blizzard adds methods in Lua, ChatFrame1:AddMessage) and nil for a lower-case or underscore field
    -- (frame.healthBar, btn._textOverlay): the game answers a table or nil there, never a method.
    if frames.l9 and (not allowed or census) then
        -- What an addon added to a widget type reaches the stock frames too. A frame of unknown type counts as a Frame.
        local plain = census and sharedMeta(frames, kind).__index or kind == nil and sharedMeta(frames, "Frame").__index or index
        local function guess(self, k)
            if census and k ~= nil and tostring(kind):lower() == "font" and not (allowed and allowed[k]) and not rawget(plain, k) then return nil end -- no Lua code adds to a font
            local added = not (allowed and allowed[k]) and rawget(plain, k)
            if added then return added end
            if allowed and (allowed[k] or UNIVERSAL8[k]) then return index[k] end
            if vector and vector[k] then return index[k] end
            local w9 = frames.widgets9 and frames.widgets9[key]
            if w9 and w9[k] then return index[k] end -- DropdownButton:SetupMenu
            -- Level 10: Blizzard's own code builds the frame, so a key that it did not set reads nil, as in the game.
            if census and allowed and frames.built10 and frames.built10[self] then return nil end
            if type(k) == "string" and not k:match("^%u") then return nil end
            -- A census frame of a measured kind has no method of another widget type (FriendsTooltip is a plain Frame made from
            -- TooltipBackdropTemplate, Blizzard_FriendsFrame/*/FriendsFrame.xml: no NumLines): nil, not a stub.
            -- FontableFrameMixin's methods (SetFont...) are on a chat frame of kind Frame, Blizzard_SharedXMLBase/FontableFrameMixin.lua.
            if census and allowed and frames.widgetMethod(k) and not FONTABLE9[k]
                and not ((H.widgetName(self) or ""):match("^ChatFrame%d+$") and SMF9[k]) then
                return nil
            end
            -- Only a group with SyncedAnimGroupMixin has PlaySynced.
            if frames.l9 and k=="PlaySynced" and rawget(self,"GetLooping") then return nil end
            -- EditModeBaseDialog probes these optional controls during the unsaved dialog's OnLoad.
            if (k=="LayoutNameEditBox" or k=="AcceptButton" or k=="CharacterSpecificLayoutCheckButton")
                and rawget(self,"name")=="EditModeUnsavedChangesDialog" then return nil end
            -- VanillaStyle names Tab1 and Tab2. PanelTemplates must fall back to the named buttons.
            if k == "Tabs" and H.widgetName(self) == "LFGParentFrame" then return nil end
            -- Era MailFrame/MerchantFrame XML names the tabs without a parentArray.
            -- Forever's FocusEffects defaults to self when the optional FocusFrameParent is absent.
            -- ItemButtonTemplate.lua only creates ProfessionQualityOverlay when a quality atlas is set.
            if frames.st and frames.st.uiSource then
                local name, client = H.widgetName(self), frames.surface.client
                local stockPanel = name == "MailFrame" or name == "MerchantFrame"
                if client == "era" and stockPanel and k == "Tabs" then return nil end
                if client == "forever" then
                    -- FrameGlowMixin uses the picker itself when it has a Border instead of a NineSlice.
                    if name == "ColorPickerFrame" and k == "NineSlice" then return nil end
                    if stockPanel and k == "FocusFrameParent" then return nil end
                    -- Merchant's XML uses ordinary ItemButton widgets. Their shared quality helper
                    -- probes the lazy overlay and falls back to SetItemButtonBorder_Base.
                    if (k == "ProfessionQualityOverlay" or k == "SetItemButtonBorder") and name then
                        local slot = tonumber(name:match("^MerchantItem(%d+)ItemButton$"))
                        if name == "MerchantBuyBackItemItemButton" or (slot and slot >= 1 and slot <= 12) then return nil end
                    end
                    if k == "ProfessionQualityOverlay" and name and name:match("^OpenMailAttachmentButton%d+$") then
                        local button = tonumber(name:match("%d+$"))
                        if button >= 1 and button <= 16 then return nil end
                    end
                end
            end
            -- GuildInfo.lua walks up to CommunitiesFrame. A guessed method on (gap W13)
            -- the intermediate details panel would swallow the edit click.
            if frames.l9 and k == "ToggleSubPanel" and H.widgetName(self) == "CommunitiesFrameGuildDetailsFrame" then return nil end
            -- A guessed child frame has no child of its own name: frame.NineSlice:FadeRegions walks frame.NineSlice.NineSlice... for (gap W13)
            -- ever otherwise (EllesmereUIBlizzardSkin WindowEngine FadeRegions); a NineSlice frame has no NineSlice (#410).
            -- An ALL-CAPS key (3+ chars, no lowercase) is an addon private tag (e.g. tooltip.ARKTTD), never a Blizzard widget method or child.
            if type(k) == "string" and #k >= 3 and not k:match("%l") and not (allowed and allowed[k]) and not UNIVERSAL8[k] then
                return nil
            end
            -- An iterator Blizzard adds in Lua (ManagedLayoutFrameMixin:EnumerateActive) visits nothing here (gap W13). A chainable stub
            -- would answer a new frame for each step, so the loop would never end.
            if type(k) == "string" and k:match("^Enumerate") and not frames.widgetMethod(k) then
                H.noteGuess(frames, self, k .. "()")
                return function() return function() end end
            end
            if frames.keyFrame(k) and not SMF9[k] then
                -- Classic LootFrame_OnHide clears this transient list. A guessed (gap W13)
                -- child would also clear manual loot's unrelated OnUpdate script.
                if frames.l9 and k == "AutoLootTable" and H.widgetName(self) == "LootFrame" then return nil end
                -- GetItemButtonIconTexture checks Icon before icon. A guessed region would hide the real texture. (gap W11)
                if k == "Icon" and rawget(self, "icon") then
                    -- Classic ContainerFrameItemButtonTemplate inherits the lowercase icon on a plain Button.
                    if rawget(self, "kind") == "ItemButton" or (frames.surface.client == "era"
                        and (H.widgetName(self) or ""):match("^ContainerFrame%d+Item%d+$")) then return nil end
                end
                if H.guessedKeys[self] == k then return nil end
                -- Guessed decoration has no decoration of its own, apart from an inset's art. An addon that strips every (gap W13)
                -- decoration key of every child would otherwise never reach the end.
                local held = H.guessedKeys[self]
                if held and decoration(held) and decoration(k) and not (held:find("Inset") and (k == "NineSlice" or k == "Bg")) then return nil end
                local ckind = nil
                if type(k) == "string" and (k == "Center" or k:match("Corner$") or k:match("Edge$") or k:match("Texture$")
                    or k:match("Icon$") or k:match("Bg$") or k:match("Background$")
                    or k:match("Overlay$") or k:match("Glow$") or k:match("Flash$") or k:match("Shadow$") or k:match("Spark$")) then
                    ckind = "Texture"
                end
                local c = stubFrame(frames, nil, nil, ckind, self)
                H.guessPath[c] = H.noteGuess(frames, self, k)
                H.guessedKeys[c] = k
                frames.guessedKeysList = frames.guessedKeysList or {}
                local gk = (tostring(H.widgetName(self) or self.kind or "Frame")) .. "." .. tostring(k)
                if not frames.guessedKeysSeen then frames.guessedKeysSeen = {} end
                if not frames.guessedKeysSeen[gk] and not H.stockAsks(frames) then
                    frames.guessedKeysSeen[gk] = true
                    frames.guessedKeysList[#frames.guessedKeysList + 1] = gk
                end
                H.keyedMixin(k, c)
                rawset(self, k, c)
                return c
            end
            -- A getter of a number Blizzard adds in Lua (GetSettingValue, GetValidFrameLevel) answers 0, not a stub frame: Lua 5.1 cannot
            -- compare a number with a table, so a stub cannot stand in for it (#410).
            if type(k) == "string" and k:match("^Get") and not frames.widgetMethod(k)
                and (k:sub(-2) == "ID" or (k:match("%u[%l%d]*$") and NUMBER_SUFFIX9[k:match("(%u[%l%d]*)$")])) then
                H.noteGuess(frames, self, k .. "()")
                local fn = k == "GetPadding" and function() return 0, 0, 0, 0, 0 end or function() return 0 end
                rawset(self, k, fn)
                return fn
            end
            return index[k]
        end
        -- getmetatable(f).__index is a table of methods, as in the game (HookPixelSnap reads mk.SetTexture on it), and the
        -- metatable is not protected (a library calls setmetatable(frame, ...), DBM-GUI): each frame gets its own pair, whose method
        -- table has a metatable that guesses (#410) (gap W13).
        mt = { __index = index, __factory = function(frame)
            local methods = setmetatable({}, { __index = function(_, k) return guess(frame, k) end,
                __newindex = function(_, k, v)
                    local held = rawget(frame, k)
                    if type(held) == "table" and H.guessedKeys[held] == k then rawset(frame, k, nil) end -- a real method replaces the guess (gap W13)
                    rawset(plain, k, v)
                end })
            -- A call on a guessed frame stays a chainable stub: Blizzard adds methods in Lua (SettingsPanel.Container:MarkDirty), which the (gap W13)
            -- census cannot name. Each call is recorded as guessed (gap W13).
            return { __index = methods, __call = function(callee) H.noteGuess(frames, callee, "()"); return stubFrame(frames) end }
        end }
    end
    frames.meta8[key] = mt
    if frames.rememberWidgetMeta then frames.rememberWidgetMeta(mt) end
    return mt
end

-- kind is the widget type. With a client surface (frames.surface, see H.stubClient), a frame of a listed type has only that
-- type's methods, plus those of its templates when the surface lists every one: any other name reads nil, so a call to it
-- fails as in the game. A frame of a type the surface does not list, or from a template it does not list, takes any method.
-- Coverage report (#394, tools/coverage.py): how the newest fake client answers widget method k. "modeled": it keeps or uses state;
-- "defaulted": a fixed or typed default; "stub": any method, answering a chainable stub.
local MEMBER_MODELED = { SetScript = true, HookScript = true, SetAttribute = true, HasScript = true, Show = true, Hide = true, IsShown = true,
    IsVisible = true, GetText = true, SetText = true, SetShown = true, CreateFontString = true, CreateTexture = true }
local MEMBER_CONSTANT = { GetPoint = true, GetStringHeight = true, GetStringWidth = true, GetWidth = true, GetHeight = true, CreateAnimationGroup = true }
function H.memberClass(frames, k)
    local idle = frames.l9 and H.state9.idleClass(frames, k)
    if idle then return idle end
    if REAL8[k] or TOOLTIP7[k] or (frames.l9 and TOOLTIP9[k]) or (frames.real and REAL[k]) or MEMBER_MODELED[k] then return "modeled" end
    if frames.l9 and H.state9.modeled(frames, k) then return "modeled" end -- feat/l9-widgetstate
    if MEMBER_CONSTANT[k] or (frames.returns and frames.returns[k]) then return "defaulted" end
    return "stub"
end

-- Level 8 (#391): a template name neither an addon's XML, Blizzard's templates (tools/templates_from_source.lua) nor the census
-- (templateNames, templates) holds is kept once, in order, for the runner's warning.
-- The game finds a template without regard to case (#157). sourceTemplates: names of Blizzard's XML that the census lacks, because their addon
-- loads on demand. The game knows them only after that. Here they never raise.
function H.foldedTemplate(surface, name)
    local lower = surface.templatesFolded
    if not lower then
        lower = {}
        for _, names in ipairs({ surface.game.templateNames, surface.templates or {}, surface.sourceTemplates or {} }) do
            for known in pairs(names) do if type(known) == "string" then lower[known:lower()] = true end end
        end
        surface.templatesFolded = lower
    end
    return lower[name:lower()]
end
H.inheritsCache = {}
function H.splitInherits(str)
    if type(str) ~= "string" or str == "" then return nil end
    local list = H.inheritsCache[str]
    if list ~= nil then return list or nil end
    list = {}
    for name in str:gmatch("[^,%s]+") do list[#list + 1] = name end
    H.inheritsCache[str] = list[1] and list or false
    return list[1] and list or nil
end
local function noteUnknownTemplate(frames, template, raise)
    local surface = frames.surface
    local game = surface and surface.game
    if not (game and game.templateNames) then return end
    local list = H.splitInherits(template)
    if not list then return end
    for i = 1, #list do
        local name = list[i]
        if not (frames.addonTemplates[name] or (frames.templates8 and frames.templates8[name]) or (surface.templates8 and surface.templates8[name])
                or game.templateNames[name] or (surface.templates and surface.templates[name])) then
            -- Forever 1.60.1.71619 raised this for CreateFrame (#1220). XML with a missing template only gets the warning: not measured (gap W12).
            if raise and not H.foldedTemplate(surface, name) then error("CreateFrame(): Couldn't find inherited node '" .. name .. "'", 0) end
            -- A test can use the same missing template before the addon does.
            if frames.l9 and frames.st and frames.st.onChosen then frames.st.onChosen("templates." .. name) end
            frames.unknownTemplates = frames.unknownTemplates or {}
            frames.seenUnknown = frames.seenUnknown or {}
            if not frames.seenUnknown[name] then
                frames.seenUnknown[name] = true
                frames.unknownTemplates[#frames.unknownTemplates + 1] = name
            end
        end
    end
end

-- Measured (CTProbe gap W12, Era 1.15.9.71313 and Forever 1.60.1.71309): CreateFrame with one of these census templates, which have no UI
-- source, raises "CreateFrame(): Cannot create a forbidden frame from a tainted context." for addon code.
H.FORBIDDEN_TEMPLATES = {}
H.FORBIDDEN_TEMPLATE_BUILD = {era="1.15.9.71313", forever="1.60.1.71309"}
for client, list in pairs({
    era = [[
        AuthChallengeButtonTemplate AuthChallengeEditBoxTemplate CompactUnitFrameDispelOverlayTemplate
        GoldBorderFrameTemplate PrivateAuraTemplate PrivateAuraUnitWatcherTemplate SecureTransferButtonTemplate
        StoreAutoCompleteButtonTemplate StoreBulletPointTemplate StoreButtonSmallTemplate StoreButtonTemplate
        StoreCategoryTemplate StoreCheckButtonTemplate StoreDropdownListTemplate StoreDropdownMenuButtonTemplate
        StoreDropdownMenuTemplate StoreEditBoxTemplate StoreGoldButtonTemplate StoreInsetFrameTemplate
        StoreProductCardSpecialMagnifierTemplate StoreProductCardTemplate StoreQuantitySelectionTemplate
        StoreSplashPairCardTemplate StoreSplashPrimaryCardTemplate StoreSplashSecondaryCardTemplate
        StoreSplashSingleCardTemplate StoreTooltipBackdrop StoreVASRaceFactionIconFrameTemplate WowTokenButtonTemplate
    ]],
    forever = [[
        AuthChallengeButtonTemplate AuthChallengeEditBoxTemplate CompactUnitFrameAnimatedDispelBorderTemplate
        CompactUnitFrameDispelOverlayTemplate CustomBuyButtonTemplate DefaultStoreCardTemplate
        ForbiddenTargetFrameAuraButtonTemplate ForbiddenTargetFrameBuffButtonTemplate
        ForbiddenTargetFrameDebuffButtonTemplate GoldBorderFrameTemplate HorizontalFullStoreCardWithBuyButtonTemplate
        HorizontalFullStoreCardWithNydusLinkButtonTemplate HorizontalLargeStoreCardTemplate
        HorizontalLargeStoreCardWithBuyButtonTemplate LargeStoreCardBuyButtonTemplate
        LargeStoreCardNydusLinkButtonTemplate LargeStoreCardTemplate MediumStoreCardTemplate
        MediumStoreCardWithBuyButtonTemplate NydusLinkButtonTemplate PingPinFrameTemplate PingSpotFrameTemplate
        PrivateAuraTemplate PrivateAuraUnitWatcherTemplate SecureTransferButtonTemplate SmallStoreCardTemplate
        StoreAutoCompleteButtonTemplate StoreBulletPointTemplate StoreButtonSmallTemplate StoreButtonTemplate
        StoreCategoryTemplate StoreCheckButtonTemplate StoreCheckButtonWithLabelTemplate StoreDropdownListTemplate
        StoreDropdownMenuButtonTemplate StoreDropdownMenuTemplate StoreEditBoxBaseTemplate
        StoreEditBoxHorizontalLabelTemplate StoreEditBoxTemplate StoreEditBoxWithAutoCompleteTemplate
        StoreGoldButtonTemplate StoreInsetFrameTemplate StoreProductCardSpecialMagnifierTemplate
        StoreQuantitySelectionTemplate StoreSubCategoryTemplate StoreTooltipBackdrop
        StoreVASRaceFactionIconFrameTemplate UnitPingIconFrameTemplate VerticalFullStoreCardWithBuyButtonTemplate
        VerticalLargePageableStoreCardWithBuyButtonTemplate VerticalLargeStoreCardTemplate
        VerticalLargeStoreCardWithBuyButtonTemplate WowTokenButtonTemplate
    ]],
}) do
    local set = {}
    for name in list:gmatch("%S+") do set[name] = true; set[name:lower()] = true end
    H.FORBIDDEN_TEMPLATES[client] = set
end

-- Level 9 (#406): "$parent" in the name of a frame or region is the parent's name; an unnamed parent hands it on to the nearest named
-- ancestor. Blizzard's UI writes CreateFrame("Frame", "$parentFoo", parent) and parent:CreateFontString("$parentText"); DBM-GUI looks up
-- _G["DBM_GUI_OptionsFramePanelContainer"] for a child of an unnamed wrapper, and DBM-StatusBarTimers _G[bar:GetName() .. "BarName"].
-- Unmeasured for an unnamed parent (DBM relies on it working) (gap W13).
function H.expandParent(name, parent)
    if type(name) ~= "string" or not name:find("$parent", 1, true) then return name end
    local p, pname, d = parent, nil, 0
    while type(p) == "table" and not pname do -- a parent chain that loops back ends the walk
        d = d + 1
        if d > 32 then
            local seen = {}
            while type(p) == "table" and not pname and not seen[p] do
                seen[p] = true
                pname = H.widgetName(p) or (p == rawget(_G, "UIParent") and "UIParent") or nil
                if not pname then p = type(p.GetParent) == "function" and p:GetParent() or nil end
            end
            break
        end
        pname = H.widgetName(p) or (p == rawget(_G, "UIParent") and "UIParent") or nil
        if not pname then p = type(p.GetParent) == "function" and p:GetParent() or nil end
    end
    return (name:gsub("%$parent", function() return pname or "" end))
end
-- The frames that have had an OnUpdate or an OnSizeChanged script, by their place in frames, in rising order: the clock and H.reportSizes
-- look only at these, not at each frame for each step (st.advance). frames only grows, so a place stays true. A frame stays in the list when its script is cleared.
H.framesOf = setmetatable({}, { __mode = "kv" }) -- the client of a frame; weak both ways, so an old client is still collected
function H.noteUpdater(f, ev)
    if ev ~= "OnUpdate" and ev ~= "OnSizeChanged" then return end
    local frames = H.framesOf[f]
    local n = frames and frames.places[f]
    local listed = n and frames.listed[ev]
    if not listed or listed[n] then return end
    listed[n] = true
    local list = ev == "OnUpdate" and frames.updaters or frames.sized
    local i = #list
    while i > 0 and list[i] > n do list[i + 1] = list[i]; i = i - 1 end
    list[i + 1] = n
end
function H.noteEventFrame(frames, f)
    local n = frames and frames.places and frames.places[f]
    if not n then return end
    local seen = frames.eventListed
    if not seen then seen = {}; frames.eventListed = seen; frames.eventFrames = {} end
    if seen[n] then return end
    seen[n] = true
    local list = frames.eventFrames
    local i = #list
    while i > 0 and list[i] > n do list[i + 1] = list[i]; i = i - 1 end
    list[i + 1] = n
end
-- An empty script table for a frame. The client writes some scripts straight into it, so the table reports a new OnUpdate itself.
-- SetScript and HookScript report it too: an addon can put a table of its own in the field "scripts".
function H.scriptTable(frames, f)
    if not frames.owners then
        local owners = setmetatable({}, { __mode = "k" })
        frames.owners, frames.listed, frames.updaters, frames.sized = owners, { OnUpdate = {}, OnSizeChanged = {} }, {}, {}
        frames.scriptMeta = { __newindex = function(t, k, v)
            rawset(t, k, v)
            if v ~= nil and (k == "OnUpdate" or k == "OnSizeChanged") then H.noteUpdater(frames[owners[t]], k) end
        end }
    end
    local t = setmetatable({}, frames.scriptMeta)
    frames.owners[t] = frames.places[f]
    return t
end
-- The next place in the rising list after n (step 1) or before it (step -1), or nil. The list can grow while a script runs.
function H.nextUpdater(list, n, step)
    local low, high = 1, #list + 1 -- the first entry above n (step 1), or the first at n or above (step -1)
    while low < high do
        local mid = math.floor((low + high) / 2)
        if list[mid] > n or step < 0 and list[mid] == n then high = mid else low = mid + 1 end
    end
    return list[step > 0 and low or low - 1]
end
function stubFrame(frames, template, name, kind, parent, census, register, initial)
    if template and frames.l8 and type(template) == "string" then noteUnknownTemplate(frames, template) end
    local eventType = frames.eventTypes and frames.eventTypes[kind]
    if eventType then kind = eventType.type end
    local intrinsic = frames.intrinsicBase and frames.intrinsicBase[kind] and kind -- level 10: its frame answers with the type it extends
    if intrinsic then kind = frames.intrinsicBase[intrinsic] end
    local kindLower = type(kind) == "string" and kind:lower() or nil
    local slim = frames.st and frames.st.level10
    local isRegion = slim and kindLower ~= nil and REGION_KINDS[kindLower] == true
    local f
    if isRegion then
        f = { shown = true, template = template, name = name, kind = kind }
    elseif slim then
        f = { shown = true, hooks = {}, attrs = {}, events = {}, template = template, name = name, kind = kind }
    else
        f = { shown = true, hooks = {}, attrs = {}, drivers = {}, events = {}, template = template, name = name, kind = kind }
    end
    if frames.l9 then ws(f).widgetName, ws(f).census = name or false, census or nil end
    if parent then ws(f).parent = parent end
    local km = frames.kindMethods and frames.kindMethods[kind]
    if km then for method, fn in pairs(km) do f[method] = fn end end -- tests/fake_stock.lua
    if initial then
        f.shown = not initial.hidden
        ws(f).id = initial.id
    end
    if template then
        local pc = H.protectedTplCache
        if not pc then pc = {}; H.protectedTplCache = pc end
        local pkey = frames.l9 and (template .. "\1") or template
        local prot = pc[pkey]
        if prot == nil then
            prot = (template:find("Secure", 1, true) or frames.l9 and template:lower():find("%f[%a]secure")) and true or false
            pc[pkey] = prot
        end
        f.protected = prot
    else
        f.protected = false
    end
    local idx = #frames + 1
    frames[idx] = f
    local places = frames.places
    if not places then places = setmetatable({}, { __mode = "k" }); frames.places = places end
    places[f], H.framesOf[f] = idx, frames
    if not isRegion then f.scripts = H.scriptTable(frames, f) end
    if kindLower == "gametooltip" then setTipLines(f, {}); f.shown = false; rawset(f, "_frames", frames) end
    local methods = frames.surface and kindLower and frames.surface.widgetsByLower[kindLower]
    local keys, extra
    if methods and template then methods, keys, extra = H.templateMethods(frames.surface, kind, template, kindLower) end
    if frames.l8 then
        rawset(f, "_frames8", frames)
        local mt = sharedMeta(frames, kind, census)
        if mt.__factory then mt = mt.__factory(f) end
        local made = setmetatable(f, mt)
        if register then register(made) end
        -- The census's template methods the type lacks (BackdropTemplate's SetBackdrop) go on the frame, as a mixin puts them.
        if extra and extra[1] then
            local tip9 = frames.l9 and TIP[f]
            for i = 1, #extra do
                local k = extra[i]
                if rawget(f, k) == nil then rawset(f, k, (tip9 and (TOOLTIP9[k] or TOOLTIP7[k])) or member(frames, k)) end
            end
        end
        -- Level 9 (#405): an EditBox has a text font string and a caret texture of its own, in that order, before any template's
        -- regions (a frame's GetRegions lists them; Blizzard's InputBoxTemplate regions follow).
        if frames.l9 and kindLower == "editbox" then
            ws(made).editBoxLabel = H.makeRegion(frames, made, nil, "FontString", "ARTWORK")
            frames.editBoxes9 = frames.editBoxes9 or {}
            table.insert(frames.editBoxes9, made)
            H.makeRegion(frames, made, nil, "Texture", "OVERLAY")
        elseif frames.l9 and kindLower == "cooldown" then
            ws(made).countdown = stubFrame(frames, nil, nil, "FontString", made)
        elseif frames.l9 and kindLower == "dropdownbutton" and rawget(f, "intrinsic") == nil then
            rawset(f, "intrinsic", "DropdownButton")
        end
        for k in pairs(keys or {}) do
            local child = stubFrame(frames, nil, nil, nil, made)
            rawset(f, k, child)
            if frames.l9 then ws(child).censusPlaceholder = true end
        end
        -- Level 9 (fix/l9-idle2): the intrinsic ItemButton makes its icon, Count and overlay regions (tests/fake_blizzard.lua), first.
        -- Level 9: every frame and region carries [0], its userdata handle in the game (OPie's Kindred asserts handler[0] on a frame).
        if frames.l9 and rawget(f, 0) == nil then rawset(f, 0, H.hostNewproxy()) end
        if frames.l9 and frames.created9 then frames.created9(made, parent, kind) end -- level 9 (feat/l9-v17-consumers): the measured widget state starts here
        if eventType then H.applyTemplates(frames, made, eventType.name)
        elseif frames.l9 and kind == "DropdownButton" and frames.st and frames.st.setupDropdownButton then frames.st.setupDropdownButton(made)
        elseif frames.l9 and kind == "ItemButton" and frames.templates8 and frames.templates8.ItemButton then H.applyTemplates(frames, made, "ItemButton")
        -- Level 9 with a UI source (#157): a frame of an intrinsic type the source declares (EventFrame, EventButton) takes its mixin and OnLoad.
        elseif frames.l9 and type(kind) == "string" and frames.templates8 and frames.templates8[intrinsic or kind] and frames.templates8[intrinsic or kind].intrinsic then
            H.applyTemplates(frames, made, intrinsic or kind)
        end
        if template and not frames.building then
            -- Child and parent OnLoad must see the inherited visibility. A handler may then change it.
            if frames.l9 and type(template) == "string" then H.applyRoot(frames, made, parent, nil, template) end
            H.applyTemplates(frames, made, template)
            -- A visible template first shows after its XML OnLoad scripts. The
            -- initial callback is required by DamageMeterSessionWindowTemplate
            -- and AuctionatorAHFrameTemplate's open-event setup.
            if frames.l9 and H.visible(made) then H.notifyVisibility(frames, made, true, true) end
        end
        if TIP[f] then for i = 1, tipStatic(frames) do tipRegion(made, "Left", i); tipRegion(made, "Right", i) end end
        return made
    end
    local made = setmetatable(f, { __index = function(t, k)
        if keys and keys[k] then -- a child the template makes (Text, ScrollBar): a frame of its own, kept on this one
            local child = stubFrame(frames, nil, nil, nil, t)
            rawset(t, k, child)
            return child
        end
        if methods and not methods[k] then return nil end
        -- A permissive method stub must not impersonate addon data or a missing template child.
        if not methods and (type(k) ~= "string" or not k:match("^%u") or k == "ScrollBar") then return nil end
        local fn = TIP[f] and ((frames.l9 and TOOLTIP9[k]) or (frames.real and TOOLTIP7 or TOOLTIP)[k]) or member(frames, k)
        if not (f.protected and combatRestricted(frames,k)) then return fn end
        return function(self, ...)
            if inCombat() and not (frames.st and frames.st.secureCall and frames.st.secureCall(k, self)) then
                if frames.st then
                    frames.st.blockedActions = frames.st.blockedActions or {}
                    frames.st.blockedActions[#frames.st.blockedActions + 1] = { addon = "Addon", action = k, frame = self.name }
                end
                for _, fr in ipairs(frames) do
                    local evs, sc = rawget(fr, "events"), rawget(fr, "scripts")
                    if type(evs) == "table" and evs.ADDON_ACTION_BLOCKED and type(sc) == "table" and sc.OnEvent then
                        pcall(sc.OnEvent, fr, "ADDON_ACTION_BLOCKED", "Addon", k)
                    end
                end
                error(("Interface action failed because of an AddOn: %s on protected frame %s in combat"):format(k, tostring(self.name)), 2)
            end
            if k == "SetPoint" then
                local rel = select(2, ...)
                if type(rel) == "string" then rel = rawget(_G, rel) end -- a frame name; SetPoint(point, x, y) has no relative frame
                if type(rel) == "table" and rel ~= _G.UIParent then error("Cannot anchor protected frames to regions", 2) end
            end
            return fn(self, ...)
        end
    end })
    if frames.real and TIP[f] then -- level 7: the template's hidden text regions (tipRegion)
        for i = 1, tipStatic(frames) do tipRegion(made, "Left", i); tipRegion(made, "Right", i) end
    end
    return made
end

-- Whether the code of a function has this name, such as "GetOwnerAuctionItems" in a call of it. With a frame and the method called, another
-- name in that code counts too when the frame keeps the method there: Blizzard's bars save Hide as HideBase.
do
    local constant = require("jit.util").funck
    local named = setmetatable({}, { __mode = "k" })
    H.hookOriginal = setmetatable({}, { __mode = "kv" }) -- what a hooksecurefunc wrapper replaced (the wrapper holds it, a strong value would keep a reloaded client)
    function H.codeNames(fn, name, frame, method)
        local known = named[fn]
        if not known then
            known = {}
            named[fn] = known
            local i = -1
            local value = constant(fn, i)
            while value ~= nil do
                if type(value) == "string" then known[value] = true end
                i = i - 1
                value = constant(fn, i)
            end
        end
        if known[name] or known[name:match("[^.]+$")] then return true end
        for other in pairs(frame and known or {}) do if (H.hookOriginal[rawget(frame, other)] or rawget(frame, other)) == method then return true end end
        return false
    end
end

-- Taint of global names (offline level 6, measured in game, docs/contracts.md): a game global that addon code replaces reads as
-- insecure from then on, and putting the original back does not clear it. st.checkTaint() compares each game global with the value
-- it had when the fake client was built and latches a change for good; issecurevariable and the runner call it, the runner
-- also after every step. A replace and a restore inside one step, with no check between, is not seen. hooksecurefunc runs the hook
-- after the original and leaves the name secure. A member of a table stays secure. From level
-- 10, Blizzard's code that names a tainted global may not change a protected frame in combat (st.secureCall).
function H.taint(st)
    st.tainted = {}
    st.taintedTables = setmetatable({}, { __mode = "k" })
    st.taintedExec = false
    local prevIsSecure = st.level9 and rawget(_G, "issecure") or nil
    _G.issecure = function()
        if st.taintedExec then return false end
        if type(prevIsSecure) == "function" then return prevIsSecure() end
        return true
    end
    -- Match the original client slot only. An addon may define a method with the same name.
    local forbidden = {}
    for path in pairs(st.forbiddenHooks or {}) do
        local ns, key = path:match("^([^.]+)%.(.+)$")
        local owner = _G
        if ns then owner = rawget(_G, ns) else key = path end
        if type(owner) == "table" and type(rawget(owner, key)) == "function" then
            forbidden[owner] = forbidden[owner] or {}
            forbidden[owner][key] = rawget(owner, key)
        end
    end
    st.runningHook = {}
    _G.hooksecurefunc = function(a, b, c)
        local tbl, name, fn = _G, a, b
        if type(a) == "table" then tbl, name, fn = a, b, c end
        local orig = tbl[name]
        if type(orig) == "table" and H.guessedKeys[orig] then orig = function() end end -- level 9: a guessed child frame is a mixin method (gap W13)
        if type(name) ~= "string" or type(orig) ~= "function" or type(fn) ~= "function" then
            error('Usage: hooksecurefunc([table,] "function", hookfunc)', 2)
        end
        if forbidden[tbl] and forbidden[tbl][name] == orig then
            error("secure hook forbidden for " .. name, 2)
        end
        local function pack(...) return { n = select("#", ...), ... } end
        local function wrapper(...)
            -- Only follow a wrapper invoked as the listener, never helpers it calls.
            local observe = st.eventListener == wrapper and st.observeListener
            if observe then observe(orig) end
            local r = pack(orig(...))
            if observe then observe(fn) end
            local prevExec = st.taintedExec
            st.taintedExec = true
            local outer = st.runningHook[wrapper]
            st.runningHook[wrapper] = fn -- a hook that ends in a tail call leaves no frame of its own
            -- A hook that throws does not change what the original returned: the error goes to the error handler.
            local ok, err = xpcall(fn, H.noteError, ...)
            st.taintedExec, st.runningHook[wrapper] = prevExec, outer
            if not ok then
                st.hookErrors = st.hookErrors or {}
                st.hookErrors[#st.hookErrors + 1] = tostring(err)
                local handler = type(_G.geterrorhandler) == "function" and _G.geterrorhandler()
                if type(handler) == "function" then pcall(handler, err) end
            end
            return unpack(r, 1, r.n)
        end
        H.hookOriginal[wrapper] = H.hookOriginal[orig] or orig
        if st.hookWrappers then st.hookWrappers[wrapper] = true end
        if st.secretParts then st.secretParts.pass(wrapper) end
        rawset(tbl, name, wrapper)
        if tbl == _G and st.secureValue and st.secureValue[name] ~= nil then st.secureValue[name] = wrapper end
        if tbl ~= _G and st.secureTables and st.secureTables[tbl] and st.secureTables[tbl][name] ~= nil then
            st.secureTables[tbl][name] = wrapper
        end
    end
    function st.refreshSecure()
        st.tainted = {}
        st.taintedTables = setmetatable({}, { __mode = "k" })
        for name in pairs(st.secureValue or {}) do
            st.secureValue[name] = rawget(_G, name)
        end
        for name in pairs(st.secureNil) do
            if rawget(_G, name) ~= nil then st.secureValue[name] = rawget(_G, name); st.secureNil[name] = nil end
        end
        for tbl, snap in pairs(st.secureTables or {}) do
            for k in pairs(snap) do snap[k] = rawget(tbl, k) end
        end
    end
    -- Whether a name that the client owns has another value than the client gave it. secureNil: the names that Blizzard's code cleared.
    st.secureNil = {}
    function st.globalChanged(name)
        local known = st.secureValue
        return known ~= nil and (known[name] ~= nil or st.secureNil[name] == true) and rawget(_G, name) ~= known[name]
    end
    -- Code of the fake client itself, by its folder: an addon can have a file named fake_chat.lua too.
    local function ownCode(source)
        local folder, name = source:match("^@(.*)[/\\]([^/\\]+)$")
        if folder and H.runnerSource and folder == H.runnerSource:match("^@(.*)[/\\]") then return true end -- tools/: the runner and what starts it
        return folder == here and (name == "harness.lua" or name:find("^fake_[%w_]+%.lua$") ~= nil)
    end
    local function foreign(fn)
        local info = type(fn) == "function" and debug.getinfo(fn, "S")
        local stock = st.uiSource and st.uiSource.folder and "@" .. st.uiSource.folder .. "/"
        return info and info.what ~= "C" and not (stock and info.source:sub(1, #stock) == stock) and not ownCode(info.source) or false
    end
    -- Level 10: a global that Blizzard's own code writes. The value is the client's, unless an addon or a test called that code.
    -- An addon's earlier change stays recorded. The nearest function that is not Blizzard's or the fake client's decides; an event, a timer or
    -- the player's input ends the search. LuaJIT drops the frame of a function that ends with "return other()", so the function that it started is asked too.
    -- Not seen: Blizzard's function as the body of a coroutine that an addon starts.
    local registered = setmetatable({}, { __mode = "k" }) -- Blizzard's functions that an addon or a test last gave to a script or a timer
    local function addonPath()
        local level = 3 -- the caller of the function that asks
        while not st.taintedExec do
            local info = debug.getinfo(level, "f")
            if not info then return false end
            if info.func == st.pathCall or info.func == H.inputDispatch then
                local above = debug.getinfo(level + 1, "f")
                if not (above and above.func == st.secureRun) then -- securecall keeps the path of its caller
                    local _, protect = debug.getlocal(level, 1)
                    local _, target = debug.getlocal(level, protect == H.budgeted and -2 or -1)
                    return foreign(target) or registered[target] or false
                end
            elseif foreign(info.func) then return true end
            level = level + 1
        end
        return true
    end
    -- Level 10: a script or a timer that an addon sets runs tainted, also when its function is Blizzard's. The last one to set it counts.
    st.noteCallback = st.level10 and function(fn)
        local stock = st.secureValue and st.uiSource and st.uiSource.folder
        if stock and type(fn) == "function" and debug.getinfo(fn, "S").source:sub(1, #stock + 2) == "@" .. stock .. "/" then
            registered[fn] = addonPath() or nil
        end
    end or nil
    function st.clientWrite(name, value)
        local known = st.secureValue
        if known and st.secure[name] then
            if st.globalChanged(name) then st.tainted[name] = true end
            if addonPath() then st.tainted[name] = true else known[name] = value; st.secureNil[name] = value == nil or nil end
        end
        rawset(_G, name, value)
    end
    -- Level 10: whether Blizzard's own code makes this call of a protected frame's method, with no addon or test code on its path. The game
    -- refuses such a call in combat only from tainted code. A path that is not clear counts as an addon's, so the call stays refused.
    -- LuaJIT drops the frame of a function that ends with "return other()". So Blizzard's nearest function must name the method, and each
    -- function on the path that holds a function of an addon may have started it. Not seen: a value that an addon wrote into Blizzard's frame
    -- or table, and a replaced global that only a function that is already finished has read.
    local stockPrefix = st.level10 and st.uiSource and st.uiSource.folder and "@" .. st.uiSource.folder .. "/"
    st.secureCall = stockPrefix and function(method, frame)
        if st.taintedExec then return false end
        local stock, named = {}, false
        local entered = false -- an event, a timer or the player's input started this path: the test below it stands for the server or the player
        local called = debug.getinfo(2, "f").func
        local function outside(fn)
            if type(fn) == "function" and registered[fn] then return true end
            return foreign(fn) and not (entered and st.testPrefix and debug.getinfo(fn, "S").source:sub(1, #st.testPrefix) == st.testPrefix)
        end
        local level = 2
        while true do
            local info = debug.getinfo(level, "Sf")
            if not info then break end
            local source, fn = info.source, info.func
            if outside(fn) then return false end
            if source:sub(1, #stockPrefix) == stockPrefix then
                if #stock == 0 and not named and not H.codeNames(fn, method, frame, called) then return false end
                stock[#stock + 1] = fn
                for i = 1, 60 do
                    local name, value = debug.getupvalue(fn, i)
                    if not name then break end
                    if outside(value) then return false end
                end
            elseif #stock == 0 and source:find("fake_", 1, true) and H.codeNames(fn, method) then named = true end
            if info.what ~= "C" and not foreign(fn) then
                for from = 1, -1, -2 do -- the locals, then the extra arguments
                    for i = from, from * 250, from do
                        local name, value = debug.getlocal(level, i)
                        if not name then break end
                        if outside(value) then return false end
                    end
                end
            end
            if fn == st.pathCall or fn == H.inputDispatch then
                local above = debug.getinfo(level + 1, "f")
                if not (above and above.func == st.secureRun) then entered = true end -- securecall keeps the path of its caller
            end
            level = level + 1
        end
        if not entered or #stock == 0 then return false end
        -- Blizzard's code that reads a global which an addon replaced is tainted from then on.
        st.checkTaint()
        for name in pairs(st.tainted) do
            for _, fn in ipairs(stock) do if H.codeNames(fn, name) then return false end end
        end
        return true
    end or nil
    function st.checkTaint()
        local prev = H.budgetPaused
        H.budgetPaused = true
        for name, value in pairs(st.secureValue or {}) do
            if rawget(_G, name) ~= value then st.tainted[name] = true end
        end
        for name in pairs(st.secureNil) do if st.globalChanged(name) then st.tainted[name] = true end end
        for tbl, snap in pairs(st.secureTables or {}) do
            local tt = st.taintedTables[tbl]
            for k, val in pairs(snap) do
                if rawget(tbl, k) ~= val then
                    if not tt then tt = {}; st.taintedTables[tbl] = tt end
                    tt[k] = true
                end
            end
        end
        H.budgetPaused = prev
    end
end

-- The CHAT_MSG_ events of each client's event list that ChatFrame1 is not registered for after UPDATE_CHAT_WINDOWS, with the
-- default chat tabs (measured, CTProbe v11, Era 1.15.9 and Forever 1.60.1): it gets the other 48 on Era and 57 on Forever. The set
-- follows the player's chat tab settings in game. CHAT_MSG_ADDON and CHAT_MSG_ADDON_LOGGED are never registered.
local CHAT_SKIPS = {
    era = { "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED", "CHAT_MSG_BN", "CHAT_MSG_BN_INLINE_TOAST_CONVERSATION", "CHAT_MSG_COMBAT_FACTION_CHANGE",
        "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_MISC_INFO", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_GUILD_ITEM_LOOTED", "CHAT_MSG_LOOT",
        "CHAT_MSG_MONEY", "CHAT_MSG_OPENING", "CHAT_MSG_PET_BATTLE_COMBAT_LOG", "CHAT_MSG_PET_INFO", "CHAT_MSG_PING", "CHAT_MSG_SKILL",
        "CHAT_MSG_TARGETICONS", "CHAT_MSG_TRADESKILLS", "CHAT_MSG_VOICE_TEXT" },
    forever = { "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED", "CHAT_MSG_BN", "CHAT_MSG_BN_INLINE_TOAST_CONVERSATION", "CHAT_MSG_CHANNEL_LEAVE_PREVENTED",
        "CHAT_MSG_COMBAT_MISC_INFO", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_OPENING", "CHAT_MSG_PET_BATTLE_COMBAT_LOG", "CHAT_MSG_PET_INFO",
        "CHAT_MSG_TARGETICONS", "CHAT_MSG_TRADESKILLS", "CHAT_MSG_VOICE_TEXT" },
}
for client, list in pairs(CHAT_SKIPS) do local s = {}; for _, ev in ipairs(list) do s[ev] = true end; CHAT_SKIPS[client] = s end
-- Whether ChatFrame1 registers this CHAT_MSG_ event on the client ("era" or "forever"; another client skips the addon ones only).
function H.isChatEvent(ev, client)
    if type(ev) ~= "string" or ev:sub(1, 9) ~= "CHAT_MSG_" then return false end
    local skips = CHAT_SKIPS[client] or { CHAT_MSG_ADDON = true, CHAT_MSG_ADDON_LOGGED = true }
    return not skips[ev]
end

-- The line ChatFrame1 adds for a chat event (#310), as ChatFrameMixin:MessageEventHandler builds it after the filters
-- (Blizzard_ChatFrameBase, era Classic/ChatFrameOverrides.lua 162-512 / forever Mainline/ChatFrameOverrides.lua 296-688; the helpers in
-- Shared/ChatFrameUtil.lua and Blizzard_SharedXML/LinkUtil.lua). Returns nil for a message the game does not add.
-- From the source: SYSTEM, LOOT, MONEY, SKILL, COMBAT_*, SPELL_*, BG_SYSTEM_* and the like add arg1 as it is. A message with a sender
-- (SAY, YELL, WHISPER, WHISPER_INFORM, PARTY, RAID, GUILD, OFFICER, EMOTE, CHANNEL and the rest) is the client's CHAT_<TYPE>_GET
-- format with the AFK, DND or GM flag and a player link, "|Hplayer:<arg2>:<arg11>:<chat group>:<target>|h[<name>]|h", then the
-- text with "%" doubled and runs of five or more spaces cut to four; a channel message gets "|Hchannel:channel:<arg8>|h[<arg4>]|h "
-- in front. The name drops the realm as Ambiguate does (wiki: "none" drops the player's own realm, "guild" drops any realm). A
-- GM whisper is not added. ACHIEVEMENT, IGNORED, FILTERED, RESTRICTED and PING use their own strings.
-- Not modeled: the language header (as if every message is in the player's language), the mobile icon for arg14, raid icon
-- expressions, the GUIDE and NEWCOMER tags, the chat frame's channel list (every channel message is shown), and the channel
-- notices, channel list and Battle.net toasts, which add arg1 as it is. The colour of the line is not kept in ctx.said.
local CHAT_PLAIN = { SYSTEM = true, SKILL = true, CURRENCY = true, MONEY = true, OPENING = true, TRADESKILLS = true, PET_INFO = true,
    TARGETICONS = true, BN_WHISPER_PLAYER_OFFLINE = true, LOOT = true, CHANNEL_LIST = true, CHANNEL_NOTICE = true,
    CHANNEL_NOTICE_USER = true, BN_INLINE_TOAST_ALERT = true, BN_INLINE_TOAST_BROADCAST = true, BN_INLINE_TOAST_BROADCAST_INFORM = true }
local CHAT_GROUP = {} -- CHAT_INVERTED_CATEGORY_LIST (Shared/ChatFrameConstants.lua 120-135, the same on both)
for group, list in pairs({ PARTY = { "PARTY_LEADER", "PARTY_GUIDE", "MONSTER_PARTY" }, RAID = { "RAID_LEADER", "RAID_WARNING" },
    GUILD = { "GUILD_ACHIEVEMENT", "GUILD_ITEM_LOOTED" }, WHISPER = { "WHISPER_INFORM", "AFK", "DND" },
    CHANNEL = { "CHANNEL_JOIN", "CHANNEL_LEAVE", "CHANNEL_NOTICE", "CHANNEL_USER", "CHANNEL_NOTICE_USER" },
    INSTANCE_CHAT = { "INSTANCE_CHAT_LEADER" }, BN_WHISPER = { "BN_WHISPER_INFORM" } }) do
    for _, t in ipairs(list) do CHAT_GROUP[t] = group end
end
local function chatLine(event, msgTime, ...)
    local arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13 = ...
    local kind = event:sub(10)
    if type(arg1) ~= "string" then return arg1 end
    if CHAT_PLAIN[kind] or kind:sub(1, 7) == "COMBAT_" or kind:sub(1, 6) == "SPELL_" or kind:sub(1, 10) == "BG_SYSTEM_" then return arg1 end
    if kind == "WHISPER" and arg6 == "GM" then return nil end -- the GMChat addon shows it (era 181-183)
    local sender = type(arg2) == "string" and arg2 or ""
    -- Ambiguate (C; wiki "API Ambiguate"), "guild" for GUILD and "none" else (ChatFrameUtil.GetDecoratedSenderName, era 977-1020 /
    -- forever 1076): in guild chat the sender is in the player's guild, so any realm goes; else only the player's own.
    local name = sender
    local realmName = rawget(_G, "GetNormalizedRealmName") and _G.GetNormalizedRealmName()
    if kind == "GUILD" then name = sender:match("^([^%-]+)%-") or sender
    elseif realmName and sender:sub(-#realmName - 1) == "-" .. realmName then name = sender:sub(1, -#realmName - 2) end
    local function link(display, lineID, group, target) -- GetPlayerLink (LinkUtil.lua era 151-158 / forever 154-161) and LinkUtil.FormatLink
        if lineID or group or target then
            return table.concat({ "|Hplayer", sender, lineID or 0, group or 0, target or "" }, ":") .. "|h" .. display .. "|h"
        end
        return "|Hplayer:" .. sender .. "|h" .. display .. "|h"
    end
    if kind:sub(1, 11) == "ACHIEVEMENT" or kind:sub(1, 17) == "GUILD_ACHIEVEMENT" then return (arg1:format(link("[" .. name .. "]"))) end
    if kind == "IGNORED" then return (rawget(_G, "CHAT_IGNORED") or "%s"):format(sender) end
    if kind == "FILTERED" then return (rawget(_G, "CHAT_FILTERED") or "%s"):format(sender) end
    if kind == "RESTRICTED" then return rawget(_G, "CHAT_RESTRICTED_TRIAL") or arg1 end
    local key = rawget(_G, "CHAT_" .. kind .. "_GET") or "" -- ChatFrameUtil.GetOutMessageFormatKey
    if kind == "PING" then return key:format(sender) .. arg1 end -- forever 430-441
    -- the message formatter (era 395-501 / forever 559-678)
    local pflag = "" -- ChatFrameUtil.GetPFlag (era 254-275 / forever 326-347)
    if arg6 == "GM" or arg6 == "DEV" then pflag = "|TInterface\\ChatFrame\\UI-ChatIcon-Blizz:12:20:0:0:32:16:4:28:0:16|t "
    elseif type(arg6) == "string" and arg6 ~= "" and arg6 ~= "GUIDE" and arg6 ~= "NEWCOMER" then pflag = rawget(_G, "CHAT_FLAG_" .. arg6) or "" end
    local showLink = not (kind:sub(1, 7) == "MONSTER" or kind:sub(1, 9) == "RAID_BOSS")
    local msg = arg1
    if showLink then msg = msg:gsub("%%", "%%%%") end
    msg = msg:gsub("     +", "    ") -- RemoveExtraSpaces
    local emote = kind == "EMOTE" or kind == "TEXT_EMOTE"
    local shown = name
    -- The name of a SAY, YELL or CHANNEL sender whose class is known (a unit the fake client keeps, by its GUID in arg12) carries the class
    -- colour inside the brackets, `[|cffRRGGBBname|r]` (measured, Era 1.15.9 and Forever 1.60.1, gap C7). Other kinds are unmeasured.
    if (kind == "SAY" or kind == "YELL" or kind == "CHANNEL") and type(arg12) == "string" and type(rawget(_G, "GetPlayerInfoByGUID")) == "function"
        and type(rawget(_G, "RAID_CLASS_COLORS")) == "table" then
        local _, class = _G.GetPlayerInfoByGUID(arg12)
        local c = class and _G.RAID_CLASS_COLORS[class]
        local str = type(c) == "table" and (c.colorStr or (c.GenerateHexColor and c:GenerateHexColor()))
        if type(str) == "string" and #str == 8 then shown = "|c" .. str .. name .. "|r" end
    end
    if _G.ChatFrameUtil and _G.ChatFrameUtil.ProcessSenderNameFilters and _G.ChatFrame1 and rawget(_G.ChatFrame1, "_frames8")
        and _G.ChatFrame1._frames8.l9 then
        if emote then name = _G.ChatFrameUtil.ProcessSenderNameFilters(event,name,...)
        else shown = _G.ChatFrameUtil.ProcessSenderNameFilters(event,shown,...) end
    end
    local display = emote and name or ("[%s]"):format(shown)
    local group = CHAT_GROUP[kind] or kind
    local target -- FCFManager_GetChatTarget (era Classic/FloatingChatFrame.lua 2280-2292 / forever Mainline 2784)
    if group == "CHANNEL" then target = tostring(arg8)
    elseif group == "WHISPER" or group == "BN_WHISPER" then target = sender:sub(1, 2) ~= "|K" and sender:upper() or sender end
    local playerLink
    if kind == "COMMUNITIES_CHANNEL" then playerLink = display
    elseif kind == "BN_WHISPER" or kind == "BN_WHISPER_INFORM" then -- GetBNPlayerLink (LinkUtil.lua era 160-162)
        playerLink = table.concat({ "|HBNplayer", sender, tostring(arg13), arg11 or 0, group, target or "" }, ":") .. "|h" .. display .. "|h"
    else playerLink = link(display, arg11, group, target) end
    local out
    if not showLink or sender == "" then
        if kind == "TEXT_EMOTE" then out = msg else out = (key .. msg):format(pflag .. sender, sender) end
    elseif kind == "EMOTE" then out = (key .. msg):format(pflag .. playerLink)
    elseif kind == "TEXT_EMOTE" then out = msg:gsub(sender, pflag .. playerLink, 1)
    elseif kind == "GUILD_ITEM_LOOTED" then out = msg:gsub("$s", link(display), 1)
    else out = (key .. msg):format(pflag .. playerLink) end
    if type(arg4) == "string" and #arg4 > 0 then -- the channel, ChatFrameUtil.ResolvePrefixedChannelName (era 51-54)
        out = "|Hchannel:channel:" .. tostring(arg8) .. "|h[" .. arg4 .. "]|h " .. out
    end
    -- Classic/ChatFrameOverrides.lua:496 and Mainline/ChatFrameOverrides.lua:672.
    local util = _G.ChatFrameUtil
    local timestampFormat = msgTime and util and util.GetTimestampFormat and util.GetTimestampFormat()
    if timestampFormat then
        local betterDate = _G.BetterDate or _G.TimeUtil.BetterDate
        out = betterDate(timestampFormat, msgTime) .. out
    end
    return out
end
function H.chatLine(event, ...)
    return chatLine(event, nil, ...)
end

-- The level 7 parts of H.stubClient (opts.widgets). It runs before H.applySurface, which drops any of these the client lacks.
function H.level7(st, opts)
    local frames = st.frames
    local function errorHandler(err) local h = _G.geterrorhandler and _G.geterrorhandler(); if type(h) == "function" then h(err) end end

    -- Chat (#302). DEFAULT_CHAT_FRAME is ChatFrame1 (Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:19 / :19). ChatFrame1's kind is the
    -- census's (Frame); AddMessage(text, r, g, b, id) keeps the text in the chat (st.said) and the whole line in st.chat.
    st.chat, st.sent = {}, {}
    -- Level 9 (#393): the object type the census measured for it, when it measured one; otherwise a Frame.
    local measured = st.level9 and st.surface and st.surface.game and st.surface.game.frames and st.surface.game.frames.ChatFrame1
    local cfKind = measured and measured.objType or "Frame"
    local cf = stubFrame(frames, nil, "ChatFrame1", cfKind, _G.UIParent)
    cf.visibleLines = {}
    cf.AcquireFontString = function(self) return self:CreateFontString() end
    cf.MarkDisplayDirty = function() end
    cf.kind = cfKind
    -- Level 9 (#410): the chat frame is a Frame with FontableFrameMixin (Blizzard_SharedXMLBase/FontableFrameMixin.lua) mixed in.
    if frames.l9 then
        for k in pairs(FONTABLE9) do rawset(cf, k, function(self, ...) return (REAL8[k] or member(frames, k))(self, ...) end) end
        for k in pairs(SMF9) do rawset(cf, k, smfMethod(k)) end
    end
    rawset(cf, "AddMessage", function(_, text, r, g, b, id)
        st.said[#st.said + 1] = text
        st.chat[#st.chat + 1] = { text = text, r = r, g = g, b = b, id = id }
    end)
    local function wireChatEditBox(box, owner)
        box.chatFrame = owner
        box.OnEditFocusGained, box.OnEditFocusLost = function() end, function() end
        box.OnTextChanged, box.OnTextSet = function() end, function() end
        box.OnEnterPressed, box.OnEscapePressed = function() end, function() end
        box.ClearChat = function() end
    end
    local eb = stubFrame(frames, nil, "ChatFrame1EditBox", "EditBox", cf)
    wireChatEditBox(eb, cf)
    cf.editBox = eb
    if type(cf.SetID) == "function" then cf:SetID(1) end
    _G.ChatFrame1, _G.ChatFrame1EditBox, _G.DEFAULT_CHAT_FRAME = cf, eb, cf
    if st.level9 then
        local addMsg = function(_, msg) if msg ~= nil then st.said[#st.said + 1] = tostring(msg) end end
        for i = 2, 10 do
            local cname = "ChatFrame" .. i
            if rawget(_G, cname) == nil then
                local cfi = stubFrame(frames, nil, cname, cfKind, _G.UIParent, true)
                cfi.visibleLines = {}
                cfi.AddMessage = addMsg
                cfi.AcquireFontString = cf.AcquireFontString
                cfi.MarkDisplayDirty = cf.MarkDisplayDirty
                if type(cfi.SetID) == "function" then cfi:SetID(i) end
                cfi.shown = false -- measured hidden after login, unless the player opened that chat window (#1040)
                rawset(_G, cname, cfi)
            end
            local ename = cname .. "EditBox"
            if rawget(_G, ename) == nil then
                local owner = rawget(_G, cname)
                local ebi = stubFrame(frames, nil, ename, "EditBox", owner)
                wireChatEditBox(ebi, owner)
                if owner then owner.editBox = ebi end
                rawset(_G, ename, ebi)
            end
        end
        local FRAME_INTERNAL = {
            scripts = true, hooks = true, attrs = true, drivers = true, events = true,
            lines = true, _frames = true, _frames8 = true, shown = true, template = true,
            name = true, kind = true, protected = true,
        }
        local function frameForeach(t, fn)
            local isFrame = type(t) == "table" and rawget(t, "_frames8") ~= nil
            for k, v in pairs(t) do
                if not (isFrame and FRAME_INTERNAL[k]) then
                    local r = fn(k, v)
                    if r ~= nil then return r end
                end
            end
        end
        _G.foreach = frameForeach
        table.foreach = frameForeach
    end
    -- print (Blizzard_PrintHandler/Blizzard_PrintHandler.lua:66-95 on both): the handler joins tostringall(...) with spaces and adds
    -- it to DEFAULT_CHAT_FRAME, with no colour; an error in the handler goes to the error handler. setprinthandler takes a function.
    local printHandler = function(...)
        local msg = table.concat({ HELPERS.tostringall(...) }, " ")
        if _G.DEFAULT_CHAT_FRAME then _G.DEFAULT_CHAT_FRAME:AddMessage(msg) end
    end
    _G.print = function(...)
        local ok, err = pcall(printHandler, ...)
        if not ok then errorHandler(err) end
    end
    _G.setprinthandler = function(fn) if type(fn) ~= "function" then error("Invalid print handler", 2) end; printHandler = fn end
    _G.getprinthandler = function() return printHandler end
    -- Message event filters (Blizzard_ChatFrameBase/Shared/ChatFrameFilters.lua, era 112-124 and 138-208 / forever 7 lines lower,
    -- ChatFrameUtil.AddMessageEventFilter at 195 / 202): filters run per event in the order they were added, the same function once;
    -- each gets (chatFrame, event, arg1..arg14) through securecallfunction. A true first return discards the message; otherwise a
    -- true second return replaces arg1..arg14 with the returns after it. ChatFrame_AddMessageEventFilter and
    -- ChatFrame_RemoveMessageEventFilter are the deprecated names (Blizzard_DeprecatedChatInfo/Deprecated_ChatFrame.lua:51, 76).
    local filters = {}
    local cu = {}
    for k, v in pairs(rawget(_G, "ChatFrameUtil") or {}) do cu[k] = v end
    function cu.AddMessageEventFilter(event, fn)
        filters[event] = filters[event] or {}
        for _, f in ipairs(filters[event]) do if f == fn then return end end
        table.insert(filters[event], fn)
    end
    function cu.RemoveMessageEventFilter(event, fn)
        for i, f in ipairs(filters[event] or {}) do if f == fn then table.remove(filters[event], i); return end end
    end
    function cu.ProcessMessageEventFilters(chatFrame, event, ...)
        local args = { n = select("#", ...), ... }
        for _, fn in ipairs(filters[event] or {}) do
            local call = rawget(_G, "securecallfunction") or function(f, ...) return f(...) end
            local r = { call(fn, chatFrame, event, unpack(args, 1, 14)) }
            if r[1] then return true, unpack(args, 1, 14) end
            if r[2] then for i = 1, 14 do args[i] = r[i + 1] end end
        end
        return false, unpack(args, 1, 14)
    end
    _G.ChatFrameUtil = cu
    _G.ChatFrame_AddMessageEventFilter, _G.ChatFrame_RemoveMessageEventFilter = cu.AddMessageEventFilter, cu.RemoveMessageEventFilter
    -- ChatFrame1 gets the CHAT_MSG_ events (ChatFrameOverrides.lua, era Classic/ 170-191 / forever Mainline/ 300-328): a message with
    -- arg16 set is skipped, the filters run, and one not discarded is added as H.chatLine builds it. Measured (CTProbe v11):
    -- ChatFrame1 gets a chat event before an addon's frame (it is made first here), and registers the events H.isChatEvent names.
    -- ChatFrame1 is Blizzard's frame (_blizzard): the offline runner gives it the level 7 event registration, registers it for the
    -- client's CHAT_MSG_ events (H.isChatEvent), and leaves it out of the frames an event step or ctx.fire counts.
    rawset(cf, "events", {})
    rawset(cf, "_blizzard", true)
    cf.scripts.OnEvent = function(self, event, ...)
        if type(event) ~= "string" or event:sub(1, 8) ~= "CHAT_MSG" then return end
        if (select(16, ...)) then return true end
        local r = { _G.ChatFrameUtil.ProcessMessageEventFilters(self, event, ...) }
        if r[1] then return true end
        local line = chatLine(event, st.level9 and _G.time(), unpack(r, 2, 15))
        if line ~= nil then self:AddMessage(line) end
    end
    -- SendChatMessage and C_ChatInfo.SendChatMessage (ChatInfoDocumentation.lua; the global is a forwarder in
    -- Blizzard_DeprecatedChatInfo/Deprecated_ChatInfo.lua:8-10 on both): the fake client records the call (st.sent) and sends nothing,
    -- so no CHAT_MSG_ event comes back.
    local function send(message, chatType, languageID, target)
        st.sent[#st.sent + 1] = { message = message, chatType = chatType, language = languageID, target = target }
        if st.sendChat and st.server.on then st.sendChat(message, chatType, target) end
    end
    _G.SendChatMessage = send
    local ci = {}
    for k, v in pairs(rawget(_G, "C_ChatInfo") or {}) do ci[k] = v end
    ci.SendChatMessage = send
    _G.C_ChatInfo = ci

    -- Attributes and state drivers (#306): Blizzard_RestrictedAddOnEnvironment/SecureStateDriver.lua, the same lines on both clients.
    -- RegisterStateDriver(f, state, values) is RegisterAttributeDriver(f, "state-" .. state, values) (26-32). A nil attribute or values,
    -- or an attribute starting with "_", does nothing (8-13); values "" removes the driver (160-161). Registering resolves it at once
    -- (163-164). resolveDriver (95-117): state-visibility "show" shows the frame and clears statehidden, "hide" hides it and sets
    -- statehidden, every pass; another attribute is set only when the value changes, "nil" clears it and a number text becomes a
    -- number. The manager (SecureStateDriverManager, hidden until the first driver, 150-154 and 179) resolves every driver on its
    -- OnUpdate every 0.2 seconds (63, 119-140), and after combat or a modifier key changes (its events set the timer to 0, 142-144
    -- and 185-196). Measured (CTProbe v11, Era 1.15.9 and Forever 1.60.1): a [combat] driver changes in the same frame as
    -- PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED, after the event and with InCombatLockdown() already true on entering; [mod:shift]
    -- and [mod:lshift] change in the same frame as MODIFIER_STATE_CHANGED, after it. So ctx.combat and ctx.modifier resolve the
    -- drivers right after the event handlers (st.resolveDrivers), as the manager's OnUpdate does later in that frame. Unregistering removes the driver only (18-21, 155-161): the attribute and the frame stay
    -- as they are. Drivers resolve in the order they were registered (the game uses pairs: a choice).
    local drivers = {}
    local function resolve(d)
        local f, attribute = d.frame, d.attribute
        local v = H.optionParse(d.values, st)
        if attribute == "state-visibility" then
            if v == "show" then setShown(f, true); setAttr(f, "statehidden", nil)
            elseif v == "hide" then setShown(f, false); setAttr(f, "statehidden", true) end
        elseif v ~= nil then
            if v == "nil" then v = nil else v = tonumber(v) or v end
            if v ~= getAttr(f, attribute) then setAttr(f, attribute, v) end
        end
    end
    local mgr = stubFrame(frames, nil, "SecureStateDriverManager", "Frame", _G.UIParent)
    mgr.kind, mgr.protected, mgr.shown = "Frame", true, false
    _G.SecureStateDriverManager = mgr
    local timer = 0
    function st.tick() for _, d in ipairs(drivers) do resolve(d) end end
    mgr.scripts.OnUpdate = function(_, elapsed)
        timer = timer - elapsed
        if timer <= 0 then timer = 0.2; st.tick() end
    end
    function st.wakeDrivers() timer = 0 end
    function st.resolveDrivers() timer = 0.2; st.tick() end
    function st.setCombat(v) st.combat = v and true or false; st.wakeDrivers() end
    _G.RegisterAttributeDriver = function(f, attribute, values)
        if attribute == nil or values == nil or tostring(attribute):sub(1, 1) == "_" then return end
        setShown(mgr, true)
        for i, d in ipairs(drivers) do
            if d.frame == f and d.attribute == attribute then table.remove(drivers, i); break end
        end
        if values == "" then return end
        local d = { frame = f, attribute = attribute, values = values }
        drivers[#drivers + 1] = d
        resolve(d)
    end
    _G.UnregisterAttributeDriver = function(f, attribute)
        for i = #drivers, 1, -1 do
            if drivers[i].frame == f and (attribute == nil or drivers[i].attribute == attribute) then table.remove(drivers, i) end
        end
    end
    _G.RegisterStateDriver = function(f, state, values) return _G.RegisterAttributeDriver(f, "state-" .. tostring(state), values) end
    _G.UnregisterStateDriver = function(f, state) return _G.UnregisterAttributeDriver(f, "state-" .. tostring(state)) end
    _G.SecureCmdOptionParse = function(text)
        -- Stock commands test an empty argument for a successful match.
        if st.level9 and text == "" then return "" end
        return H.optionParse(text, st)
    end
    -- Modifier keys (ctx.modifier): IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown and IsModifierKeyDown answer true or false.
    st.mods = { shift = false, ctrl = false, alt = false }
    _G.IsShiftKeyDown = function() return st.mods.shift end
    _G.IsControlKeyDown = function() return st.mods.ctrl end
    _G.IsAltKeyDown = function() return st.mods.alt end
    _G.IsModifierKeyDown = function() return st.mods.shift or st.mods.ctrl or st.mods.alt end
    -- ctx.modifier presses the left key (MODIFIER_STATE_CHANGED names LSHIFT, LCTRL or LALT), so the left forms answer the key and
    -- the right ones false (wiki: API IsLeftShiftKeyDown and the others, Macro conditionals' mod:lshift, mod:rshift, ...).
    for key, Name in pairs({ shift = "Shift", ctrl = "Control", alt = "Alt" }) do
        _G["IsLeft" .. Name .. "KeyDown"] = function() return st.mods[key] end
        _G["IsRight" .. Name .. "KeyDown"] = function() return false end
    end
    function st.setModifier(key, down) st.mods[key] = down and true or false; st.wakeDrivers() end

    -- Dialogs (#287): Blizzard_StaticPopup/StaticPopup.lua (SP, era / forever lines) and Blizzard_StaticPopup_Game/GameDialog.lua and
    -- .xml (GD). Four frames StaticPopup1 to StaticPopup4 (GD.xml era 334-349 / forever 348-363), hidden, with Button1 to Button4
    -- (StaticPopup1Button1, ids 1 to 4) and ExtraButton (id 5) whose OnClick calls StaticPopup_OnClick(dialog, id) (GD era 42-48 /
    -- forever 52-58). No frame is protected and no StaticPopup code reads combat, so a dialog shows and answers in combat too.
    local dialogs, shown = {}, {} -- shown: the shown dialogs, in the order they were shown (shownDialogFrames)
    st.textNow = H.textNow
    local popup = frames.l9 and assert(loadfile(here .. "/fake_popup.lua"))(st, shown, dialogs)
    if popup then
        st.popupTextTypes = popup
        frames.popupShown = frames.popupShown or {}
    end
    -- StaticPopup_CollapseTable checks IsShown, so a hidden ancestor does not
    -- remove a dialog from the pool's shown list. Update membership with the
    -- dialog's own shown flag, independently of its OnShow/OnHide scripts.
    local function syncPopupShown(d, state)
        for i = #shown, 1, -1 do if shown[i] == d then table.remove(shown, i) end end
        if state then
            shown[#shown + 1] = d
            if popup then table.sort(shown, function(a, b) return a:GetID() < b:GetID() end) end
        end
    end
    local function info(d) return d.which and _G.StaticPopupDialogs[d.which] end
    local function cancelAndHide(d, reason) -- SP 262-276 / 293-307: Hide first, then OnCancel(dialog, data, reason)
        d:Hide()
        local i = info(d)
        if i and i.OnCancel then i.OnCancel(d, d.data, reason) end
    end
    for n = 1, 4 do
        local name = "StaticPopup" .. n
        local d = stubFrame(frames, nil, name, "Frame", _G.UIParent)
        d.kind, d.shown = "Frame", false
        ws(d).id = n
        local text = stubFrame(frames, nil, name .. "Text", "FontString", d)
        d.Text = text
        local box = stubFrame(frames, nil, nil, "Frame", d)
        d.ButtonContainer = box
        box.Buttons = {}
        -- The edit box StaticPopupNEditBox (a census frame): kept hidden; only its text is modeled (cleared when the dialog hides,
        -- StaticPopup_OnHide SP 598-604 / forever 630-).
        local edit = stubFrame(frames, nil, name .. "EditBox", "EditBox", d)
        edit.shown = false
        d.EditBox = edit
        rawset(_G, name .. "EditBox", edit)
        local function button(id, bname)
            local b = stubFrame(frames, nil, bname, "Button", box)
            ws(b).id = id
            b.scripts.OnClick = function(self) _G.StaticPopup_OnClick(d, self:GetID()) end
            rawset(_G, bname, b)
            return b
        end
        for b = 1, 4 do box["Button" .. b] = button(b, name .. "Button" .. b); box.Buttons[b] = box["Button" .. b] end
        d.ExtraButton = button(5, name .. "ExtraButton")
        d.ExtraButton.shown = false
        rawset(d, "GetText", function(self) return self.Text:GetText() end) -- GD era 670 / forever 736
        rawset(d, "SetFormattedText", function(self, fmt, ...) self.Text:SetText(fmt:format(...)) end) -- GD era 674
        -- GameDialogMixin's getters (GD era 513-552 / forever 574-617): GetEditBox, GetEditBoxText, GetButton1 to GetButton4,
        -- GetButton(index) (ButtonContainer.Buttons[index], so 5 is nil), GetButtons and GetTextFontString; Forever also GetExtraButton.
        -- Not modeled: GetExtraFrame (the extra frame); GetItemFrame answers a plain frame.
        rawset(d, "GetEditBox", function(self) return self.EditBox end)
        rawset(d, "GetEditBoxText", function(self) local e = self:GetEditBox(); return e and e:GetText() or "" end)
        rawset(d, "GetButton", function(self, i) return self.ButtonContainer.Buttons[i] end)
        for b = 1, 4 do rawset(d, "GetButton" .. b, function(self) return self:GetButton(b) end) end
        rawset(d, "GetButtons", function(self) return self.ButtonContainer.Buttons end)
        rawset(d, "GetTextFontString", function(self) return self.Text end)
        -- Measured (gap W16, Era 1.15.9.71313 and Forever 1.60.1.71309): a shown dialog is a Frame on the DIALOG strata with one anchor
        -- and a width of 320, and GetItemFrame answers a Frame (the item frame is a plain stub here). Its height follows its text: not set.
        if frames.l9 then
            d:SetPoint("TOP", _G.UIParent, "TOP", 0, -135)
            d:SetWidth(320)
            local itemFrame = stubFrame(frames, nil, nil, "Frame", d)
            rawset(d, "GetItemFrame", function() return itemFrame end)
        end
        if st.surface and st.surface.client == "forever" then rawset(d, "GetExtraButton", function(self) return self.ExtraButton end) end
        -- OnShow, OnHide and OnUpdate call StaticPopup_OnShow, StaticPopup_OnHide and StaticPopup_OnUpdate (GD era 678-708 / forever 744-770).
        if popup then frames.popupShown[d] = syncPopupShown end
        d.scripts.OnShow = function(self)
            if not popup then syncPopupShown(self, true) end
            _G.StaticPopup_OnShow(self)
        end
        d.scripts.OnHide = function(self)
            if not popup then syncPopupShown(self, false) end
            _G.StaticPopup_OnHide(self)
        end
        d.scripts.OnUpdate = function(self, elapsed) _G.StaticPopup_OnUpdate(self, elapsed) end
        rawset(_G, name, d)
        rawset(_G, name .. "Text", text)
        dialogs[n] = d
    end
    -- StaticPopup_OnShow (SP 555-561 / 591-): dialogInfo.OnShow(dialog, data). StaticPopup_OnHide (SP 581-596 / 630-): the
    -- customOnHideScript once, then dialogInfo.OnHide(dialog, data). Neither runs OnCancel.
    _G.StaticPopup_OnShow = function(d)
        local i = info(d)
        if i and i.OnShow then i.OnShow(d, d.data) end
        if popup and st.surface.client=="forever" and i and i.OnShow and i.hasConfirmationEditBox and _G.InputUtil.IsMKBUIEnabled() then
            d:GetEditBox():SetFocus()
        end
        if popup and popup.events then popup.events:TriggerEvent("PopupOpened", d) end
    end
    _G.StaticPopup_OnHide = function(d)
        if d.customOnHideScript then local fn = d.customOnHideScript; d.customOnHideScript = nil; fn(d) end
        local i = info(d)
        if i and i.OnHide then i.OnHide(d, d.data) end
        local box=d:GetEditBox()
        if popup and box and rawget(box,"ClearText") then box:ClearText()
        elseif box then box:SetText("") end
        if popup then
            if d.enterClicksFirstButton then d:SetScript("OnKeyDown", nil) end
            _G.StaticPopup_ReleaseInsertedFrame(d)
            _G.GameDialogMixin.SetTextScripts(d,{})
            if popup.events then popup.events:TriggerEvent("PopupClosed", d) end
        end
    end
    -- StaticPopup_OnUpdate (SP 449-460 / 481-): a timeout counts down on the virtual clock; at 0 the dialog is cancelled with
    -- "timeout" unless timeoutInformationalOnly. A timeout of 0 never runs out.
    _G.StaticPopup_OnUpdate = function(d, elapsed)
        local i = info(d)
        if i and (d.timeleft or 0) > 0 then
            d.timeleft = math.max(d.timeleft - elapsed, 0)
            if d.timeleft <= 0 then
                if not i.timeoutInformationalOnly then cancelAndHide(d, "timeout") end
                return
            end
        end
        if popup and i then popup.tick(d, i, elapsed) end
    end
    -- StaticPopup_FindVisible (SP 126-138 / 156-): a shown dialog of which, matching data only for a "multiple" dialog.
    _G.StaticPopup_FindVisible = function(which, data)
        local i = _G.StaticPopupDialogs[which]
        if not i then return nil end
        for _, d in ipairs(shown) do if d.which == which and (not i.multiple or d.data == data) then return d end end
        return nil
    end
    -- StaticPopup_Visible (SP 140-151 / 179-): the name and frame of a shown dialog of which.
    _G.StaticPopup_Visible = function(which)
        for _, d in ipairs(shown) do if d.which == which then return d:GetName(), d end end
        return nil
    end
    -- StaticPopup_Show (SP 278-399 / 309-): an unknown which raises; OnAccept with OnButton1, or OnCancel with OnButton2, raises.
    -- exclusive cancels the first shown exclusive dialog (StaticPopup_HideExclusive, SP 925-937 / 988-), cancels cancels the dialogs of
    -- that which, both with "override". A shown dialog of the same which (FindVisible) is cancelled ("override", or only hidden with
    -- noCancelOnReuse) and its frame used again; else the first hidden frame. With all four in use OnCancel(nil, data) runs and Show
    -- returns nil. The frame gets which, data, timeleft (timeout or 0), hideOnEscape, exclusive and the custom OnHide; its text is
    -- text_arg1 when text is "" and else text formatted with text_arg1 and text_arg2 (GD era 110-118 / forever 124); a button shows
    -- when its buttonN text is set and DisplayButtonN, when there is one, says so (GD era 3-18, 281-305 / forever 319-). Not modeled:
    -- the whileDead and cinematic show conditions (the fake player is alive), the edit box, money and item frames, and sounds.
    _G.StaticPopup_Show = function(which, text1, text2, data, insertedFrame, customOnHideScript)
        local i = _G.StaticPopupDialogs[which]
        if not i then error("Dialog " .. tostring(which) .. " does not exist.", 2) end
        if i.OnAccept and i.OnButton1 then error("Dialog " .. tostring(which) .. " cannot have both OnAccept and OnButton1", 2) end
        if i.OnCancel and i.OnButton2 then error("Dialog " .. tostring(which) .. " cannot have both OnCancel and OnButton2", 2) end
        if popup and not popup.allowed(i, data) then return nil end
        if i.exclusive and popup then _G.StaticPopup_HideExclusive()
        elseif i.exclusive then
            for _, d in ipairs(shown) do if d.exclusive then cancelAndHide(d, "override"); break end end
        end
        if i.cancels then
            for k = #shown, 1, -1 do local d = shown[k]; if d and d.which == i.cancels then cancelAndHide(d, "override") end end
        end
        local d = _G.StaticPopup_FindVisible(which, data)
        if d then
            if not i.noCancelOnReuse then cancelAndHide(d, "override") else d:Hide() end
        else
            for _, x in ipairs(dialogs) do if not x.shown then d = x; break end end
        end
        if not d then
            if i.OnCancel then i.OnCancel(nil, data) end
            return nil
        end
        d.which, d.dialogInfo, d.data, d.timeleft = which, i, data, i.timeout or 0
        d.hideOnEscape, d.exclusive, d.enterClicksFirstButton = i.hideOnEscape, i.exclusive, i.enterClicksFirstButton
        d.insertedFrame, d.customOnHideScript = insertedFrame, customOnHideScript
        if popup and popup.spell[which] then
            d.Text:SetText(text1)
            i.text, i.timeout, d.timeleft = text1, text2, text2 or 0
        elseif popup and popup.deferred[which] then d.Text:SetText(" ")
        elseif i.text == "" then d.Text:SetText(text1)
        elseif type(i.text) == "string" then d.Text:SetText(i.text:format(text1, text2)) end
        d.Text.text_arg1, d.Text.text_arg2 = text1, text2
        for b = 1, 4 do
            local btn, label = d.ButtonContainer["Button" .. b], i["button" .. b]
            local can = i["DisplayButton" .. b]
            local on = label ~= nil and (not can or can(d, d.data)) and true or false
            btn.shown = on
            if on then btn:SetText(label) end
        end
        if popup then popup.prepare(d, i) end
        d:Show()
        if popup then d:Resize() end
        return d
    end
    -- StaticPopup_Hide (SP 418-430 / 450-): every shown dialog of which, newest first, when data is nil or the dialog's; OnHide runs,
    -- OnCancel does not.
    _G.StaticPopup_Hide = function(which, data)
        for k = #shown, 1, -1 do
            local d = shown[k]
            if d and d.which == which and (not data or data == d.data) then d:Hide() end
        end
    end
    -- StaticPopup_OnClick (SP 644-708 / 695-): nothing for a hidden dialog. With selectCallbackByIndex, button 1 OnAccept or OnButton1,
    -- 2 OnCancel or OnButton2, 3 OnButton3, 4 OnButton4, 5 OnExtraButton, each (dialog, data, "clicked"), and the dialog hides unless
    -- it returns true (no handler: it stays). Otherwise 1 runs OnAccept or OnButton1 (dialog, data, data2), 3 OnAlt (dialog, data,
    -- "clicked"), 5 OnExtraButton (dialog, data, data2), and 2 and 4 OnCancel (dialog, data, "clicked"); it hides unless OnAccept or
    -- OnCancel returned true, or it was button 3 with noCloseOnAlt, and only while it still shows the same which.
    _G.StaticPopup_OnClick = function(d, index)
        if not d:IsShown() then return end
        local which = d.which
        local i = _G.StaticPopupDialogs[which]
        if not i then return nil end
        if i.selectCallbackByIndex then
            local fn = ({ i.OnAccept or i.OnButton1, i.OnCancel or i.OnButton2, i.OnButton3, i.OnButton4, i.OnExtraButton })[index]
            if fn then
                local keep = fn(d, d.data, "clicked")
                if not keep and which == d.which then d:Hide() end
            end
            return
        end
        local hide = true
        if index == 1 then
            local fn = i.OnAccept or i.OnButton1
            if fn then hide = not fn(d, d.data, d.data2) end
        elseif index == 3 then
            if i.OnAlt then i.OnAlt(d, d.data, "clicked") end
        elseif index == 5 then
            if i.OnExtraButton then i.OnExtraButton(d, d.data, d.data2) end
        else
            if i.OnCancel then hide = not i.OnCancel(d, d.data, "clicked") end
        end
        if hide and which == d.which and (index ~= 3 or not i.noCloseOnAlt) then d:Hide() end
    end
    -- StaticPopup_EscapePressed (SP 781-798 / 846-861): every shown hideOnEscape dialog, newest first: era runs OnCancel(dialog, data,
    -- "clicked") unless noCancelOnEscape; Forever runs OnEscape when the dialog has one, else the same OnCancel
    -- (StaticPopup_CallEscapeHandler, forever 793-799); then it hides. Returns 1 when one closed, else nil.
    local forever = st.surface and st.surface.client == "forever"
    _G.StaticPopup_EscapePressed = function()
        local closed
        for k = #shown, 1, -1 do
            local d = shown[k]
            if d and d.hideOnEscape then
                local i = info(d)
                if i then
                    if forever and i.OnEscape then i.OnEscape(d, d.data, "clicked")
                    elseif i.OnCancel and not i.noCancelOnEscape then i.OnCancel(d, d.data, "clicked") end
                end
                d:Hide()
                closed = 1
            end
        end
        return closed
    end

    -- Item data that loads later (#304). The item ids in st.items.uncached have no data: GetItemInfo and C_Item.GetItemInfo answer
    -- nothing for them and ask for it (wiki: API GetItemInfo), as C_Item.RequestLoadItemDataByID does. Measured (CTProbe v11, Era
    -- 1.15.9 and Forever 1.60.1): GetItemInfo on an uncached item fires GET_ITEM_INFO_RECEIVED(id, true) only;
    -- C_Item.RequestLoadItemDataByID fires ITEM_DATA_LOAD_RESULT(id, true) only, also for an item that has data, which
    -- ContinueOnItemLoad needs (it never checks the cache: era Blizzard_ObjectAPI/Classic/Item.lua:271-275 / forever
    -- AsyncCallbackSystem.lua:47-56); its callback runs before an addon's frame gets the event. The events came 1 to 3 ms later with
    -- GetTime unchanged (the same frame), once on Era 1 frame (9 ms) and once 3 frames (25 ms) later. The fake client delivers before
    -- the virtual clock moves: at the start of the next st.advance, after the timers of a frame, and before the next frame, so the
    -- handler reads the GetTime of the call that asked. It cannot deliver inside the call that asked: the game's events come after
    -- the script that asked has returned. A timer later in the same frame can see no data yet (in game it could too). The runner sets
    -- st.fireEvent; the gate on the item info functions is st.gateItems (after mocks).
    st.items = { uncached = {}, pending = {}, order = {}, loaded = {} }
    -- load: C_Item.RequestLoadItemDataByID (ITEM_DATA_LOAD_RESULT, with data or not); else the item info functions
    -- (GET_ITEM_INFO_RECEIVED, only for an item with no data).
    local function request(id, load)
        if not id or (not load and not st.items.uncached[id]) then return end
        local p = st.items.pending[id]
        if not p then p = { id = id }; st.items.pending[id] = p; st.items.order[#st.items.order + 1] = p end
        if load then p.load = true else p.info = true end
        return p
    end
    st.requestItem = request
    local listener = {} -- ItemEventListener: item id to its callbacks (era Item.lua:255-306 / forever AsyncCallbackSystem.lua:30-85)
    local function dispatch(id, success)
        local list = listener[id]
        if not list then return end
        listener[id] = nil
        for _, cb in ipairs(list) do
            if cb ~= -1 and (success or forever) then -- era drops the callbacks of a failed load (Item.lua:255-266)
                local ok, err
                if forever then ok, err = xpcall(cb, H.noteError, id, success) else ok, err = xpcall(cb, H.noteError) end
                if not ok then errorHandler(err) end
            end
        end
        for k in pairs(list) do list[k] = nil end -- a cancel after this answers false
    end
    -- An ITEM_DATA_LOAD_RESULT a test fires (a failed load, success false) reaches the listener too, before the addon's frames.
    st.itemLoadResult = dispatch
    -- Share level 9's out-of-range ID convention with cooldowns. A missing recording alone never proves failure.
    local function missing(id)
        return st.pastData and st.pastData(id) and not (st.harvestedItems and st.harvestedItems[id])
    end
    function st.deliverItems()
        local order = st.items.order
        if #order == 0 then return end
        st.items.order, st.items.pending = {}, {}
        local fire = st.fireEvent or function() return 0 end
        for _, p in ipairs(order) do
            -- I4: failed loads precede the failed info reply.
            local id = p.id
            local failed = missing(id)
            if failed then
                st.items.uncached[id] = true
                if p.load then
                    dispatch(id, false)
                    local n, err = fire("ITEM_DATA_LOAD_RESULT", id, false)
                    if not n then return err end
                end
            else
                st.items.uncached[id] = nil
                st.items.loaded[id] = true
            end
            if p.info then local n, err = fire("GET_ITEM_INFO_RECEIVED", id, not failed); if not n then return err end end
            if p.tooltip and not failed then
                -- A sparse lookup without a dataInstanceID refreshes all interested tooltips.
                local n, err = fire("TOOLTIP_DATA_UPDATE", nil)
                if not n then return err end
            end
            if p.load and not failed then
                st.items.delivering = { id = p.id }
                dispatch(p.id, true) -- Blizzard's listener gets the event before an addon frame (measured, CTProbe v11)
                local n, err = fire("ITEM_DATA_LOAD_RESULT", p.id, true)
                st.items.delivering = nil
                if not n then return err end
            end
        end
    end
    st.beforeAdvance = st.deliverItems
    local item = {}
    for k, v in pairs(rawget(_G, "C_Item") or {}) do item[k] = v end
    item.RequestLoadItemDataByID = function(x)
        local id = itemId(x)
        local p = request(id, true)
        -- Asked again from a callback of the same item, the game answers inside the call (Forever 1.60.1.71619 and Era 1.15.9.71313, #1108; Forever's AsyncCallbackSystem.lua says the
        -- callback runs at once for data that is there). Once for each delivery, so a handler that always asks again cannot hang the test.
        local now = st.items.delivering
        if p and st.level10 and now and st.items.loaded[id] and now.id == id and not now[id] then
            now[id], p.load = true, nil
            dispatch(id, true)
            if st.fireEvent then st.fireEvent("ITEM_DATA_LOAD_RESULT", id, true) end
        end
    end
    item.IsItemDataCachedByID = function(x) local id = itemId(x); return not (id and (st.items.uncached[id] or missing(id))) end
    _G.C_Item = item
    -- The gate: wraps the item info functions the client has now (mocks included), so an uncached item answers nothing.
    local function packed(...) return { n = select("#", ...), ... } end
    function st.gateItems(only) -- only: gate this one name (a mock ctx.mock just set), else all of them
        -- nameFirst: the function's first answer is the item's name (GetItemInfo, GetItemNameByID), so a loaded item answers a name.
        local function gate(f, name, nameFirst)
            if type(f) ~= "function" then return f end
            return function(x, ...)
                local id = itemId(x)
                if id and st.items.uncached[id] then request(id, false); return end
                if st.level9 and nameFirst and id and st.items.loaded[id] then
                    -- Level 9 (#407): an item whose data has loaded has a name (wiki: API GetItemInfo, ITEM_DATA_LOAD_RESULT). The name is
                    -- the harvested one (st.harvestedItems, id to name) if there is one, else a placeholder; unmeasured, chosen (gap I5).
                    -- One call; the answer keeps its length. The placeholder is a default, so the answered-nothing report marks it.
                    local r = packed(f(x, ...))
                    if r[1] == nil or r[1] == "" then
                        local harvested = st.harvestedItems and st.harvestedItems[id]
                        if harvested then r[1] = harvested
                        else
                            r[1] = "Item " .. id
                            local on = st.onDefault -- called from here, so the report's caller is the addon's frame
                            if on then on(name, x, ...) end
                        end
                        if r.n < 1 then r.n = 1 end
                    end
                    return unpack(r, 1, r.n)
                end
                return f(x, ...)
            end
        end
        if (not only or only == "GetItemInfo") and rawget(_G, "GetItemInfo") then
            local wrapped = gate(rawget(_G, "GetItemInfo"), "GetItemInfo", true)
            rawset(_G, "GetItemInfo", wrapped)
            if st.secureValue and st.secureValue.GetItemInfo ~= nil then st.secureValue.GetItemInfo = wrapped end
        end
        local ci2 = rawget(_G, "C_Item")
        if type(ci2) == "table" then
            for _, k in ipairs({ "GetItemInfo", "GetItemNameByID", "GetItemQualityByID" }) do
                if (not only or only == "C_Item." .. k) and ci2[k] then
                    local wrapped = gate(ci2[k], "C_Item." .. k, k ~= "GetItemQualityByID")
                    ci2[k] = wrapped
                    if st.secureTables and st.secureTables[ci2] and st.secureTables[ci2][k] ~= nil then st.secureTables[ci2][k] = wrapped end
                end
            end
        end
    end
    -- Item and ItemMixin (Blizzard_ObjectAPI, era Classic/Item.lua / forever Mainline/Item.lua): CreateFromItemID needs a number and
    -- CreateFromItemLink a string (era 33-49 / forever 31-47). The fake client answers from what it knows, not through
    -- C_Item.DoesItemExistByID and GetItemInfoInstant: an item with an id or link is not empty, and the name, link, quality and icon
    -- come from the item info (nil until the data is in). IsItemDataCached is C_Item.IsItemDataCachedByID (era 216-225 / forever 293-302).
    -- ContinueOnItemLoad never calls back at once: it asks for the data and the callback runs when ITEM_DATA_LOAD_RESULT comes (era
    -- 233-306: every call asks, the callback gets no values; forever AsyncCallbackSystem.lua:47-85: the first waiter asks, the callback
    -- gets (id, success)). ContinueWithCancelOnItemLoad returns a function that cancels it and answers whether it did (era 277-290 /
    -- forever 58-68).
    local mixin = {}
    function mixin:Clear()
        self.itemID, self.itemLink = nil, nil
        if st.level9 then self.itemLocation, self.itemGUID = nil, nil end
    end
    function mixin:SetItemID(id) self:Clear(); self.itemID = id end
    function mixin:SetItemLink(link) self:Clear(); self.itemLink = link end
    function mixin:GetStaticBackingItem() return self.itemLink or self.itemID end
    -- IsItemEmpty is not C_Item.DoesItemExistByID (era 80-86 / forever 138-144): an item is empty when no item id can be read from it.
    function mixin:IsItemEmpty() return self:GetItemID() == nil end
    -- Level 9 ObjectAPI: locations refer to live slots. A GUID resolves its location on each read.
    local function atLocation(self, getter)
        if st.level9 and (self.itemLocation or self.itemGUID) then
            local loc = self:GetItemLocation()
            if loc and C_Item.DoesItemExist(loc) then return C_Item[getter](loc) end
        end
        return nil
    end
    function mixin:GetItemID() return self.itemID or itemId(self.itemLink) or atLocation(self, "GetItemID") end
    function mixin:GetItemLink()
        if not self:GetStaticBackingItem() then return atLocation(self, "GetItemLink") end
        local link = self.itemLink or select(2, itemInfo(self.itemID))
        if link == nil and st.level9 and self.itemID and st.items.loaded[self.itemID] then
            local name = self:GetItemName()
            if name then
                local on = st.onDefault
                if on then on("ItemMixin:GetItemLink", self.itemID) end
                if forever then
                    return ("|cnIQ1:|Hitem:%d::::::::60:1482:::::::::|h[%s]|h|r"):format(self.itemID, tostring(name))
                end
                return ("|cffffffff|Hitem:%d::::::::60::::::::::|h[%s]|h|r"):format(self.itemID, tostring(name))
            end
        end
        return link
    end
    function mixin:GetItemName()
        if not self:GetStaticBackingItem() then return atLocation(self, "GetItemName") end
        return (itemInfo(self:GetStaticBackingItem()))
    end
    function mixin:GetItemQuality()
        if not self:GetStaticBackingItem() then return atLocation(self, "GetItemQuality") end
        return (select(3, itemInfo(self:GetStaticBackingItem())))
    end
    function mixin:GetItemIcon()
        if not self:GetStaticBackingItem() then return atLocation(self, "GetItemIcon") end
        local icon = select(10, itemInfo(self:GetStaticBackingItem()))
        if icon == nil and st.level9 and self.itemID and st.items.loaded[self.itemID] then
            if self:GetItemName() then
                local on = st.onDefault
                if on then on("ItemMixin:GetItemIcon", self.itemID) end
                return 134400 -- INV_Misc_QuestionMark
            end
        end
        return icon
    end
    function mixin:IsItemDataCached()
        if self:IsItemEmpty() then return true end
        if not self:GetStaticBackingItem() then return atLocation(self, "IsItemDataCached") end
        return _G.C_Item.IsItemDataCachedByID(self:GetStaticBackingItem())
    end
    function mixin:IsDataEvictable() return true end
    -- The checks before waiting: era raises one Usage text for a callback that is not a function and for an empty item (era
    -- 233-239); Forever's ValidateForContinueOnItemLoad names the method and what is wrong (forever 309-327).
    local function validate(self, method, cb)
        if type(cb) ~= "function" then error(("Usage: NonEmptyItem:%s(callbackFunction): invalid callbackFunction"):format(method), 3) end
        if self:IsItemEmpty() then
            if self.itemLink then error(("Usage: NonEmptyItem:%s(callbackFunction) invalid itemLink: <%s>"):format(method, self.itemLink), 3) end
            if self.itemID then error(("Usage: NonEmptyItem:%s(callbackFunction) invalid itemID: <%d>"):format(method, self.itemID), 3) end
            error(("Usage: NonEmptyItem:%s(callbackFunction): invalid item"):format(method), 3)
        end
    end
    local function wait(self, cb, method)
        if forever then
            validate(self, method, cb)
        elseif type(cb) ~= "function" or self:IsItemEmpty() then
            error("Usage: NonEmptyItem:ContinueOnLoad(callbackFunction)", 3)
        end
        local id = self:GetItemID()
        listener[id] = listener[id] or {}
        local list = listener[id]
        list[#list + 1] = cb
        if not forever or #list == 1 then _G.C_Item.RequestLoadItemDataByID(id) end
        return list, #list
    end
    function mixin:ContinueOnItemLoad(cb) wait(self, cb, "ContinueOnItemLoad") end
    function mixin:ContinueWithCancelOnItemLoad(cb)
        local list, n = wait(self, cb, "ContinueWithCancelOnItemLoad")
        return function()
            if #list == 0 or list[n] == -1 then return false end
            list[n] = -1
            return true
        end
    end
    local itemApi = {}
    for k, v in pairs(rawget(_G, "Item") or {}) do itemApi[k] = v end
    if st.level9 then
        function mixin:SetItemLocation(loc) self:Clear(); self.itemLocation = loc end
        function mixin:GetItemLocation()
            if forever and self.itemGUID then return C_Item.GetItemLocation(self.itemGUID) end
            return self.itemLocation
        end
        function mixin:HasItemLocation() return self.itemLocation ~= nil end
        function mixin:GetItemGUID() return self.itemGUID or atLocation(self, "GetItemGUID") end
        function mixin:IsItemInPlayersControl()
            local loc = self:GetItemLocation()
            return loc and C_Item.DoesItemExist(loc)
        end
        function mixin:IsItemLocked() return self:IsItemInPlayersControl() and C_Item.IsLocked(self:GetItemLocation()) end
        function mixin:LockItem() atLocation(self, "LockItem") end
        function mixin:UnlockItem() atLocation(self, "UnlockItem") end
        function mixin:GetCurrentItemLevel()
            local backing = self:GetStaticBackingItem()
            if backing then return (C_Item.GetDetailedItemLevelInfo(backing)) end
            return atLocation(self, "GetCurrentItemLevel")
        end
        function mixin:GetInventoryType()
            local backing = self:GetStaticBackingItem()
            if backing then return C_Item.GetItemInventoryTypeByID(backing) end
            return atLocation(self, "GetItemInventoryType")
        end
        function mixin:GetInventoryTypeName()
            if not self:IsItemEmpty() then return select(4, C_Item.GetItemInfoInstant(self:GetItemID())) end
        end
        function mixin:GetItemQualityColor()
            if forever then return ColorManager.GetColorDataForItemQuality(self:GetItemQuality()) end
            return ITEM_QUALITY_COLORS[self:GetItemQuality()]
        end
        function itemApi:CreateFromItemLocation(loc)
            if type(loc) ~= "table" or type(loc.HasAnyLocation) ~= "function" or not loc:HasAnyLocation() then
                error("Usage: Item:CreateFromItemLocation(notEmptyItemLocation)", 2)
            end
            local o = HELPERS.CreateFromMixins(mixin); o:SetItemLocation(loc); return o
        end
        if forever then
            function mixin:SetItemGUID(guid) self:Clear(); self.itemGUID = guid end
            function itemApi:CreateFromItemGUID(guid)
                if type(guid) ~= "string" then error("Usage: Item:CreateFromItemGUID(itemGUIDString)", 2) end
                local o = HELPERS.CreateFromMixins(mixin); o:SetItemGUID(guid); return o
            end
            function itemApi:DoItemsMatch(a, b) return a and b and a:Matches(b) or false end
            function mixin:Matches(other)
                if not other then return false end
                local id = other:GetItemID()
                if id ~= nil and id == self:GetItemID() then return true end
                local loc = other:GetItemLocation()
                return loc ~= nil and loc:IsEqualTo(self:GetItemLocation())
            end
            function mixin:GetStackCount() return atLocation(self, "GetStackCount") end
            function mixin:GetItemMaxStackSize()
                local backing = self:GetStaticBackingItem()
                if backing then return C_Item.GetItemMaxStackSizeByID(backing) end
                return atLocation(self, "GetItemMaxStackSize")
            end
            function mixin:IsStackable()
                local size = self:GetItemMaxStackSize()
                return size and size > 1
            end
            function mixin:GetItemQualityColorRGB() return self:GetItemQualityColor().color:GetRGB() end
            mixin.ValidateForContinueOnItemLoad = validate
            function mixin:IsRecordDataCached() return self:IsItemDataCached() end
            function mixin:ContinueWithCancelOnRecordLoad(cb) return self:ContinueWithCancelOnItemLoad(cb) end
        end
    end
    function itemApi:CreateFromItemID(id)
        if type(id) ~= "number" then error("Usage: Item:CreateFromItemID(itemID)", 2) end
        local o = HELPERS.CreateFromMixins(mixin); o:SetItemID(id); return o
    end
    function itemApi:CreateFromItemLink(link)
        if type(link) ~= "string" then error("Usage: Item:CreateFromItemLink(itemLink)", 2) end
        local o = HELPERS.CreateFromMixins(mixin); o:SetItemLink(link); return o
    end
    function itemApi:CreateFromBagAndSlot(bagID, slotIndex)
        if st.level9 then
            if type(bagID) ~= "number" or type(slotIndex) ~= "number" then error("Usage: Item:CreateFromBagAndSlot(bagID, slotIndex)", 2) end
            return self:CreateFromItemLocation(ItemLocation:CreateFromBagAndSlot(bagID, slotIndex))
        end
        local o = HELPERS.CreateFromMixins(mixin)
        local il = rawget(_G, "ItemLocation")
        if il and type(il.CreateFromBagAndSlot) == "function" then o.itemLocation = il:CreateFromBagAndSlot(bagID, slotIndex) end
        local cc = rawget(_G, "C_Container")
        local link = cc and type(cc.GetContainerItemLink) == "function" and cc.GetContainerItemLink(bagID, slotIndex)
        if type(link) == "string" then o:SetItemLink(link) end
        return o
    end
    function itemApi:CreateFromEquipmentSlot(slot)
        if st.level9 then
            if type(slot) ~= "number" then error("Usage: Item:CreateFromEquipmentSlot(equipmentSlotIndex)", 2) end
            return self:CreateFromItemLocation(ItemLocation:CreateFromEquipmentSlot(slot))
        end
        local o = HELPERS.CreateFromMixins(mixin)
        local il = rawget(_G, "ItemLocation")
        if il and type(il.CreateFromEquipmentSlot) == "function" then o.itemLocation = il:CreateFromEquipmentSlot(slot) end
        local getID = rawget(_G, "GetInventoryItemID")
        local id = type(getID) == "function" and getID("player", slot)
        if type(id) == "number" then o:SetItemID(id) end
        return o
    end
    _G.ItemMixin, _G.Item = mixin, itemApi

    -- The character (#305): UnitName, UnitNameUnmodified, UnitFullName, GetRealmName and GetNormalizedRealmName follow opts.name and
    -- opts.realm. The normalized realm has no spaces or hyphens (wiki: API GetNormalizedRealmName).
    local id = st.playerIdentity
    _G.GetRealmName = function() return id.realm end
    _G.GetNormalizedRealmName = function() return id.norm end
    _G.UnitFullName = function() return id.name, id.norm end
end

local function installPathCall(st)
    -- A secure call or engine callback inherits the current path. Explicit
    -- forceinsecure taint must not escape back to its caller, even on error.
    local function restorePath(previous, ...)
        st.taintedExec = previous
        return ...
    end
    function st.pathCall(protect, ...)
        return restorePath(st.taintedExec, protect(...))
    end
end

-- A stub game client: enough API for the real Ace libraries and the addon files to load and run.
local function uiSourceModule()
    local M = assert(loadfile(here .. "/fake_uisource.lua"))()
    M.here, M.loadfile = here, loadfile
    return M
end
function H.stubClient(opts)
    opts = opts or {}
    local st = { frames = {}, said = {}, combat = false, macros = {} }
    local initRealm = opts.realm or "Realm"
    st.playerIdentity = { name = opts.name or "Tester", realm = initRealm, norm = (initRealm:gsub("[%s%-]", "")) }
    function st.setPlayerIdentity(name, realm)
        local r = realm or "Realm"
        st.playerIdentity.name = name or "Tester"
        st.playerIdentity.realm = r
        st.playerIdentity.norm = (r:gsub("[%s%-]", ""))
    end
    st.loadOnDemand = opts.loadOnDemand
    installPathCall(st)
    local surface = opts.client
    if type(surface) == "string" then surface = assert(H.clientSurface(surface)) end
    -- A nested client must not use the previous client's CVar readiness check.
    local parent = rawget(_G, "UIParent")
    local prior = type(parent) == "table" and rawget(parent, "_frames8")
    if opts.gameData and opts.level9 and type(prior) == "table" and rawget(prior, "l9") then
        rawset(_G, "EventUtil", nil)
    end
    st.frames.surface, st.surface = surface, surface
    st.frames.real = opts.widgets and true or false -- offline level 7: widget getters answer with the right types
    st.level8 = opts.level8 and true or false -- offline level 8: typed widget methods, one metatable per widget type (#367)
    st.frames.l8 = st.level8 and st.frames.real
    st.level10 = opts.level10 and true or false
    st.level11 = opts.level11 and true or false
    st.level9 = st.level8 and opts.level9 and true or false -- offline level 9 (#385-#393): needs level 8
    st.frames.l9 = st.level9 and st.frames.l8
    st.errorSite = function(e) return H.errorSite(e, st) end
    H.errorState = st
    if st.frames.l8 then st.frames.errorSite = st.errorSite end
    st.frames.widgetName = H.widgetName
    if st.frames.l9 then
        -- Level 9 (#408): the secure handler functions and the handlers SecureHandler*Template frames have (tests/fake_secure.lua).
        local secure = loadfile(here .. "/fake_secure.lua")
        if secure then st.frames.secureScripts = secure()(st, H) end
        -- Level 9 (#391): whether a key on a frame of no known type is a child frame: capitalised, no method of any widget type, and
        -- no verb a method starts with.
        local VERB = "^(Set|Get|Is|Has|On|Update|Refresh|Init|Enable|Disable|Register|Unregister|Create|Add|Remove|Clear|Reset|Select|Toggle|Release|Acquire|Apply|Show|Hide|Open|Close)%u"
        NUMBER_SUFFIX9 = { Width = true, Height = true, Level = true, Count = true, Size = true, Value = true, Scale = true, Alpha = true,
            Percentage = true, Extent = true, Index = true, ID = true, Number = true, Offset = true, Stride = true, Padding = true, Spacing = true }
        local NOUNS9 = { "Button", "Frame", "Text", "Icon", "Bar", "Texture", "Border", "Background", "Highlight", "ScrollBox", "ScrollBar",
            "Container", "Tab", "Title", "Label", "Header" }
        local known
        local function load()
            if known then return end
            known = {}
            for _, set in pairs(surface and surface.widgets or {}) do for n in pairs(set) do known[n] = true end end
            for n in pairs(UNIVERSAL8) do known[n] = true end
        end
        st.frames.widgetMethod = function(k) load(); return known[k] == true end
        st.frames.keyFrame = function(k)
            if type(k) ~= "string" or not k:match("^%u") then return false end
            if #k >= 3 and not k:match("%l") then return false end
            if k == "SetMaskTexture" then return false end
            load()
            if known[k] then return false end
            -- #410: a name that ends in a widget-like noun is a child frame even when it starts with a verb (CloseButton, ShowText).
            for _, noun in ipairs(NOUNS9) do
                if #k > #noun and k:sub(-#noun) == noun then return true end
            end
            for verb in VERB:match("%((.-)%)"):gmatch("[^|]+") do
                if k:sub(1, #verb) == verb and k:sub(#verb + 1, #verb + 1):match("%u") then return false end
            end
            return true
        end
    end
    st.frames.st = st
    st.frames.fields9 = st.frames.l9 and surface and surface.frameFields9 or nil
    st.frames.layout9 = st.frames.l9 and surface and surface.frameLayout9 or nil
    st.frames.parents9 = st.frames.l9 and surface and surface.parents9 or nil
    st.frames.returns = st.frames.l8 and surface and surface.widgetReturns or nil
    st.frames.state9 = st.frames.l9 and surface and surface.widgetState or nil -- level 9: each widget method's state role and slot
    st.frames.templates8 = st.frames.l8 and surface and surface.templates8 or nil
    -- Level 9 (#391): a template carrying "since": 9 (tools/templates_from_source.lua) is answered at level 9 only.
    if st.frames.templates8 and not st.frames.l9 then
        if not surface.templates8Old then
            local all = surface.templates8
            surface.templates8Old = setmetatable({}, { __index = function(_, n) local d = all[n]; if d and not d.since then return d end end })
        end
        st.frames.templates8 = surface.templates8Old
    elseif st.frames.templates8 then
        -- A level 8 template whose source has children the entry lacks (DropDownToggleButton, #408) carries them under "v9".
        if not surface.templates9 then
            local all = surface.templates8
            -- A template is found without regard to case (LiteMount's XML inherits "WoWScrollBoxList" for Blizzard's "WowScrollBoxList",
            -- and works in the game, #157): the exact name first.
            local lower
            surface.templates9 = setmetatable({}, { __index = function(_, n)
                local d = all[n]
                if d == nil and type(n) == "string" then
                    if not lower then lower = {}; for k in pairs(all) do if type(k) == "string" then lower[k:lower()] = k end end end
                    d = all[lower[n:lower()] or ""]
                end
                return d and d.v9 or d
            end })
        end
        st.frames.templates8 = surface.templates9
    end
    local addonTplLower = {}
    st.frames.addonTemplates = setmetatable({}, { -- level 8: the virtual frames an addon's XML defines (#374); case-insensitive as in game
        __index = function(_, k) return type(k) == "string" and addonTplLower[k:lower()] or nil end,
        __newindex = function(t, k, v)
            rawset(t, k, v)
            if type(k) == "string" then addonTplLower[k:lower()] = v end
        end,
    })
    if st.frames.l8 then H.activeFrames = st.frames end
    st.gameData = opts.gameData and true or false -- offline level 7: the census's values, tables and frames (H.applySurface)
    if st.frames.l9 then
        -- Pools.lua and FrameFactory.lua exclude themselves from creation locations.
        local excluded = {}
        _G.AddSourceLocationExclude = function(file) excluded[file] = true end
        st.sourceLocation = function(level)
            while true do
                local info = debug.getinfo(level, "Sl")
                if not info then return end
                local path = gamePath(info.source)
                if info.what ~= "C" and not excluded[path] and not excluded[path:match("[^/\\]+$")] then
                    return path .. ":" .. info.currentline
                end
                level = level + 1
            end
        end
        _G.GetSourceLocation = function() return (st.sourceLocation(3)) end
    end
    -- A template's child and root OnLoad can both look up the new frame by name.
    local function registerFrame(frame)
        local name = H.widgetName(frame)
        if name then _G[name] = frame end
        if st.frames.registerCreated then st.frames.registerCreated(frame) end
    end
    local function createFrame(kind, name, parent, template, initial, typed)
        if type(parent) == "string" then parent = rawget(_G, parent) end
        if st.frames.l9 then
            name = H.expandParent(name, parent)
            local forbidden = H.FORBIDDEN_TEMPLATES[surface and surface.client or ""]
            if forbidden and type(template) == "string" then
                local tlist = H.splitInherits(template)
                if tlist then
                    for i = 1, #tlist do
                        local t = tlist[i]
                        -- W11: the legacy template belongs to Classic XML. A local virtual template can supply it.
                        if surface.client == "forever" and t == "ItemButtonTemplate" and not st.frames.addonTemplates[t]
                                and not (st.frames.templates8 and st.frames.templates8[t]) then
                            error("CreateFrame(): Couldn't find inherited node 'ItemButtonTemplate'", 0)
                        end
                        if forbidden[t:lower()] then error("CreateFrame(): Cannot create a forbidden frame from a tainted context.", 0) end
                    end
                end
            end
        end
        if st.level10 and type(template) == "string" then noteUnknownTemplate(st.frames, template, true) end
        local f = stubFrame(st.frames, template, name, kind, parent, nil, st.frames.l9 and registerFrame, initial)
        if st.frames.l9 then
            local wf = ws(f)
            if not st.frames.recorded10 then wf.sourceLocation = st.sourceLocation(3) end
            wf.createdAs = typed and type(kind) == "string" and kind or nil
        elseif name then _G[name] = f end
        if st.setupCompactRaidGroup and template=="CompactRaidGroupTemplate" then st.setupCompactRaidGroup(f) end
        if st.setupGuildControlTemplate and (template=="BankTabPermissionTemplate" or template=="RankChangeTemplate") then
            st.setupGuildControlTemplate(f,template)
        end
        return f
    end
    st.frameFactory = createFrame
    -- Real types the census has no methods for (wiki: API CreateFrame, Frame types; Blizzard_SharedXML/UI.xsd). Any other name is a typo.
    local FRAME_TYPES = {}
    for kind in ([[archaeologydigsiteframe auracontainer aurabutton browser checkout cinematicmodel containedalertframe dropdownbutton
        eventbutton eventeditbox eventframe eventscrollframe fogofwarframe frame itembutton mapscene minimap movieframe offscreenframe
        poiframe questpoiframe scenariopoiframe tabardmodel taxirouteframe unitpositionframe vectorgraphics worldframe]]):gmatch("%S+") do
        FRAME_TYPES[kind] = true
    end
    local function knownFrameType(kind)
        local methods = surface and surface.widgetsByLower and surface.widgetsByLower[kind:lower()]
        if methods then return methods.SetFrameLevel or next(methods) == nil or kind:lower() == "scrollingmessageframe" end
        return FRAME_TYPES[kind:lower()] or st.frames.eventTypes and st.frames.eventTypes[kind]
            or st.frames.templates8 and st.frames.templates8[kind] or st.frames.addonTemplates[kind]
    end
    _G.CreateFrame = function(kind, name, parent, template)
        if st.frames.l9 and type(kind) == "string" and not knownFrameType(kind) then
            -- Measured wording (CTProbeWidgets, gap W23).
            error((surface.client == "forever" and "CreateFrame(): " or "CreateFrame: ") .. "Unknown frame type '" .. kind .. "'", 2)
        end
        return createFrame(kind, name, parent, template, nil, true)
    end
    if st.frames.l9 and surface.functions.CreateFrameWithOptions then
        local function read(options, key, expected)
            local value = rawget(options, key)
            if value ~= nil and (type(value) ~= expected or (_G.issecretvalue and _G.issecretvalue(value))) then
                error("CreateFrameWithOptions(): invalid " .. key, 0)
            end
            return value
        end
        _G.CreateFrameWithOptions = function(options)
            if type(options) ~= "table" or (_G.issecretvalue and _G.issecretvalue(options)) then
                error("CreateFrameWithOptions(): options must be a table", 0)
            end
            local kind = read(options, "frameType", "string")
            local eventType = st.frames.eventTypes and st.frames.eventTypes[kind]
            local methods = kind and surface.widgetsByLower[(eventType and eventType.type or kind):lower()]
            if not methods or not methods.SetFrameLevel then error("CreateFrameWithOptions(): invalid frameType", 0) end
            local name = read(options, "name", "string")
            local parent = read(options, "parent", "table")
            if parent and (rawget(parent, "_frames8") ~= st.frames or not W[parent] or not REAL8.IsObjectType(parent, "Frame")) then
                error("CreateFrameWithOptions(): invalid parent", 0)
            end
            local id = read(options, "id", "number")
            if id and not (id > -math.huge and id < math.huge) then error("CreateFrameWithOptions(): invalid id", 0) end
            local hidden = read(options, "hidden", "boolean")
            if read(options, "forbidden", "boolean") then
                error("CreateFrameWithOptions(): Cannot create a forbidden frame from a tainted context.", 0)
            end
            local inherits, templates = read(options, "inherits", "table"), {}
            if inherits then
                local count = 0
                for i, template in next, inherits do
                    if type(i) ~= "number" or i < 1 or i > #inherits or i % 1 ~= 0
                        or type(template) ~= "string" or (_G.issecretvalue and _G.issecretvalue(template))
                        or template == "" or template:find("[,%s]") then
                        error("CreateFrameWithOptions(): invalid inherits", 0)
                    end
                    templates[i] = template
                    count = count + 1
                end
                if count ~= #inherits then error("CreateFrameWithOptions(): invalid inherits", 0) end
            end
            return createFrame(kind, name, parent, #templates > 0 and table.concat(templates, ",") or nil,
                { hidden = hidden, id = id }, true)
        end
    end
    _G.UIParent = stubFrame(st.frames, nil, "UIParent", "Frame")
    if st.frames.l9 then
        -- The root fills the viewport unless a fixture explicitly sizes it.
        function _G.UIParent:GetWidth() return ws(self).w or (_G.GetScreenWidth and _G.GetScreenWidth()) or 0 end
        function _G.UIParent:GetHeight() return ws(self).h or (_G.GetScreenHeight and _G.GetScreenHeight()) or 0 end
        function _G.UIParent:GetSize() return self:GetWidth(), self:GetHeight() end
    end
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) st.said[#st.said + 1] = m end }
    _G.InCombatLockdown = function() return st.combat end
    _G.GetBuildInfo = function() return "1.15.7", "63000", "x", opts.toc or 11507 end
    _G.UnitName = function() return st.playerIdentity.name end
    _G.GetRealmName = function() return st.playerIdentity.realm end
    _G.ReloadUI = function() st.reloaded = true end
    _G.GetMacroIndexByName = function(n) return st.macros[n] and 1 or 0 end
    _G.GetMacroInfo = function(i) return "n", "i", st.macroBody end
    _G.CreateMacro = function(n, _, body) st.macros[n] = true; st.macroBody = body end
    _G.EditMacro = function(_, _, _, body) st.macroBody = body end
    _G.SlashCmdList = {}
    _G.UISpecialFrames = {}
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_Show = function(which) st.popup = _G.StaticPopupDialogs[which] end
    -- The error handler is one global slot, as in the game: seterrorhandler replaces it.
    -- It also records each error that reaches it (#409): the runner reports them as warnings, as the game's own handler shows them.
    st.handled = {}
    local handler = function(e)
        -- Endless recursion leaves no stack to read, so its origin is unknown. It is never a normal answer: it counts like an addon error.
        local addon = H.errorSite(e, st) or type(e) == "string" and e:find("stack overflow", 1, true) ~= nil
        local msg = H.errorText(e)
        local frames = {}
        -- The game's path for each frame (gamePath), not a path on this machine: the warning goes into reports and run records.
        for level = 2, 40 do
            local i = debug.getinfo(level, "Sln")
            if not i then break end
            local src = i.source or ""
            if i.what ~= "C" and not src:find("tests/harness.lua", 1, true) then
                frames[#frames + 1] = ("%s:%d: in function %s"):format(reportPath(src), i.currentline, i.name and ("'" .. i.name .. "'") or ("<" .. reportPath(src) .. ":" .. tostring(i.linedefined) .. ">"))
                if #frames == 4 then break end
            end
        end
        local stack = table.concat(frames, " <- ")
        -- The first addon error is always kept: it decides a level 10 test.
        if #st.handled < 50 or addon and not st.addonHandled then
            st.handled[#st.handled + 1] = { message = msg, stack = stack, addon = addon }
            st.addonHandled = st.addonHandled or addon
        end
        if st.notifyLuaError and not st.notifying then
            st.notifying = true
            pcall(st.notifyLuaError,msg,stack)
            st.notifying = nil
        end
        error(e, 0)
    end
    st.errors, st.errorHandler = {}, handler
    _G.geterrorhandler = function() return handler end
    -- A value that is not a function raises "Usage: seterrorhandler(errfunc)" and leaves the handler alone (measured, gap H10).
    _G.seterrorhandler = function(fn)
        if type(fn) ~= "function" then error("Usage: seterrorhandler(errfunc)", 0) end
        handler = fn
    end
    -- CallErrorHandler(...) calls the current handler with its arguments and returns what it returns (wiki: API CallErrorHandler).
    -- Level 9 only: below it the name is what the census made of it (a stub that answers nothing), as on main.
    if st.level9 then _G.CallErrorHandler = function(...) return handler(...) end
    else _G.CallErrorHandler = nil end
    _G.GetTime = function() return 1 end
    st.timers = {}
    _G.C_Timer = { After = function(_, fn) st.timers[#st.timers + 1] = fn end } -- queued; a test runs them
    st.scriptBudget = opts.scriptBudget -- see H.budgeted: applied to timer callbacks
    if opts.clock then H.clock(st, opts.clock) end
    -- The secure state driver: [combat] hide; show. The game applies it with its own privileges, also in combat,
-- and applies it again about five times a second. st.tick() is one such pass.
local function applyDriver(f)
    local d = rawget(f, "drivers")
    local cond = d and d.visibility
    if not cond then return end
    local fn = cond:find("[combat] hide", 1, true) and (st.combat and "hide" or "show") or "show"
    setShown(f, fn == "show")
end
st.driverFrames, st.driverSeen = {}, {}
_G.RegisterStateDriver = function(f, state, cond)
    local d = rawget(f, "drivers")
    if not d then d = {}; rawset(f, "drivers", d) end
    d[state] = cond
    if not st.driverSeen[f] then st.driverSeen[f] = true; st.driverFrames[#st.driverFrames + 1] = f end
    applyDriver(f)
end
_G.UnregisterStateDriver = function(f, state)
    local d = rawget(f, "drivers")
    if d then d[state] = nil end
end
function st.tick()
    for i = 1, #st.driverFrames do applyDriver(st.driverFrames[i]) end
end
function st.setCombat(v) st.combat = v and true or false; st.tick() end
-- What a click on a secure macro button runs: its macro text, or nil when the player cannot click it.
function st.click(f)
    local a = rawget(f, "attrs")
    if not f.shown or not a or a.type ~= "macro" then return nil end
    return a.macrotext
end
-- The game's own names are secure: here, every global the fake client set up before addon code ran (st.secure, taken at
-- the end of stubClient). A member of any other table counts as secure.
-- opts.allInsecure keeps the answer of offline level 1: false for every name.
_G.issecurevariable = function(t, k)
    if opts.allInsecure then return false end
    local name = t
    if type(t) == "table" then
        if t ~= _G then
            local snap = st.secureTables and st.secureTables[t]
            if snap and snap[k] ~= nil and rawget(t, k) ~= snap[k] then
                st.taintedTables[t] = st.taintedTables[t] or {}
                st.taintedTables[t][k] = true
            end
            if st.taintedTables and st.taintedTables[t] and st.taintedTables[t][k] then return false, "Addon" end
            if rawget(t, k) ~= nil and not (snap and snap[k] ~= nil) and not H.blizzardFrames[t] then return false, "Addon" end
            return true
        end
        name = k
    end
    if st.globalChanged and st.globalChanged(name) then
        st.tainted[name] = true
    end
    if st.tainted and st.tainted[name] then return false, "Addon" end
    if st.secure and st.secure[name] then return true end
    return false, "Addon"
end
    -- securecall(fn or a global's name, ...) and securecallfunction(fn, ...) return what fn returns. An error does not reach the caller:
    -- it goes to the error handler and the call returns nothing (wiki: API securecall). The fake client's default handler raises it
    -- again, so a test still sees it; an addon's own handler (seterrorhandler) gets it and the caller goes on.
    local function secureDone(ok, ...)
        if ok then return ... end
        st.errors[#st.errors + 1] = H.errorText((...))
        local handled, err = st.pathCall(pcall, handler, (...))
        if not handled then error(err, 0) end
    end
    local function secureRun(fn, ...) return secureDone(st.pathCall(xpcall, fn, H.noteError, ...)) end
    st.secureRun = secureRun
    _G.securecall = function(f, ...)
        if type(f) == "string" then f = rawget(_G, f) end
        return secureRun(f, ...)
    end
    _G.securecallfunction = function(f, ...) return secureRun(f, ...) end
    if st.level9 and surface and surface.functions.securecallmethod then
        _G.securecallmethod = function(object, method, ...) return secureRun(object[method], object, ...) end
    end
    -- secureexecuterange(t, fn, ...) calls fn(key, value, ...) for each pair; an error goes to the handler and the next pair runs
    _G.secureexecuterange = function(t, fn, ...)
        -- Pinned GlobalCallbackRegistry's frame calls TriggerEvent, which enumerates
        -- each callback table here. Exclude manual and nested registry notifications.
        local observe, base, listener, first
        if st.observeListener and st.uiSource and st.eventListener then
            base = "@" .. st.uiSource.folder .. "/Interface/AddOns/Blizzard_SharedXMLBase/"
            local frame = debug.getinfo(3, "Sf")
            if frame and frame.func == st.eventListener and frame.source == base .. "GlobalCallbackRegistry.lua"
                and debug.getinfo(2, "S").source == base .. "CallbackRegistry.lua" then
                observe, listener = st.observeListener, frame.func
            end
        end
        for k, v in pairs(t) do
            if observe and type(v) == "function" then
                local callback = v
                if debug.getinfo(v, "S").source == base .. "FunctionUtil.lua" then
                    local name, bound = upvalue(v, 1) -- GenerateClosure captures f before its bound arguments.
                    if name == "f" and type(bound) == "function" then callback = bound end
                end
                observe(callback)
                st.eventListener = listener -- the second callback table still belongs to the same frame
            end
            -- The default handler raises the error again. The other pairs still run first, as in the game.
            local ok, err = pcall(secureRun, fn, k, v, ...)
            if not ok and not first then first = { err } end
        end
        if first then error(first[1], 0) end
    end
    _G.print = function(...) st.said[#st.said + 1] = table.concat({ ... }, " ") end
    local helpers = opts.widgets and HELPERS or LEVEL6_HELPERS -- level 7 has the game's own strsplit and wipe
    _G.strsplit, _G.wipe = helpers.strsplit, helpers.wipe
    _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
    _G.UnitClass = function() return "Warrior", "WARRIOR", 1 end
    _G.UnitRace = function() return "Human", "Human", 1 end
    _G.GetLocale = function() return "enUS" end
    _G.strlenutf8 = function(s) return select(2, tostring(s):gsub("[^\128-\191]", "")) end -- characters, not bytes
    _G.GetCurrentRegion = _G.GetCurrentRegion or function() return 1 end
    _G.GetCurrentRegionName = function() return "US" end
    -- Level 9 (fix/l9-last): unitServer is a non-nil cstring in Blizzard's API documentation (UnitDocumentation.lua), "" for no server;
    -- OPie concatenates it ("4E-" .. first .. " " .. last). Levels 1-8 keep nil.
    -- Measured (CTProbe v19, gap U7): Era answers the name and nil for the server; Forever answers the name and a non-empty realm string.
    _G.UnitNameUnmodified = function() return st.playerIdentity.name, st.level9 and surface and surface.client == "forever" and st.playerIdentity.realm or nil end
    _G.GetNormalizedRealmName = function() return st.playerIdentity.norm end
    st.loggedIn = opts.loggedIn ~= false -- offline level 3 starts logged out and logs in at PLAYER_LOGIN
    st.reloadingUI = opts.reloadingUI == true
    _G.IsLoggedIn = function() return st.loggedIn end
    _G.tinsert, _G.tremove = table.insert, table.remove
    -- Level 9 (#389): the game patches the string library; addon code and "%1$s":format() read it too. Below it the host's own
    -- string.format stays, so "%1$s" raises as on main.
    string.format = st.level9 and H.gameFormat or rawFormat
    H.hex32 = st.level10
    string.upper = st.level10 and H.gameUpper or rawUpper
    colorSteps = st.level9
    _G.format = string.format
    -- M5 on both clients exposes global unpack only, even on hosts with Lua 5.2 extensions.
    if st.level9 then table.pack, table.unpack = nil, nil end
    -- The game's bit library answers unsigned 32-bit numbers (bit.bnot(0) is 4294967295, bit.lshift(1, 31) is 2147483648) and has no
    -- bit.tohex; LuaJIT's answers signed ones (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M5).
    if st.level9 and type(rawget(_G, "bit")) == "table" then
        local host, game = H.host.bit or rawget(_G, "bit"), {}
        for k, v in pairs(host) do game[k] = v end
        for _, k in ipairs({ "band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift" }) do
            local f = host[k]
            if f then game[k] = function(...) return f(...) % 4294967296 end end
        end
        if st.level10 then -- measured (CTSample strings, #1108): a fraction is cut, not rounded, and arshift keeps the sign
            local function cut(v) v = tonumber(v); return v and (v < 0 and math.ceil(v) or math.floor(v)) end
            for _, k in ipairs({ "band", "bor", "bxor" }) do
                local f = game[k]
                game[k] = function(...)
                    local n, args = select("#", ...), { ... }
                    for i = 1, n do args[i] = cut(args[i]) or args[i] end
                    return f(unpack(args, 1, n))
                end
            end
            game.arshift = host.arshift
        end
        -- Wiki Lua functions: bit.mod keeps the dividend's sign, including for negative inputs.
        game.mod = math.fmod
        game.tohex = nil
        _G.bit = game
    end
    _G.max, _G.min, _G.floor = math.max, math.min, math.floor
    if opts.widgets then H.level7(st, opts) end -- before the surface, which drops what the client lacks
    if surface then H.applySurface(st, surface) end
    local addonsList = opts.addons
    if addonsList then
        function st.setAddons(newList)
            for i = #addonsList, 1, -1 do addonsList[i] = nil end
            for i = 1, #newList do addonsList[i] = newList[i] end
            addonsList.preferences = newList.preferences
            addonsList._gen = (addonsList._gen or 0) + 1
            return addonsList -- the list this client reads: an addon that loads later goes in here
        end
    end
    local claimedByAddons = addonsList and H.addons(addonsList, st.level9) or {}
    if st.level8 and surface then -- offline level 8: default answers and Blizzard's Lua helpers (#370, #371)
        -- A private round trip tests the captured static data on its own build.
        -- Keep the actual API surface and candidate comparisons pinned.
        local dataBuild = surface.build
        if surface.client == "forever" and hostPackage.loaded["checkthat.preview"]
                and hostPackage.loaded["checkthat.staticSnapshot"] and not os.getenv("CT_CALIBRATION_LOG") then
            dataBuild = assert(hostPackage.loaded["checkthat.previewBuild"])
        end
        local lodProxy = (opts.loadOnDemand or opts.rebindable) and function(...)
            local fn = st.loadOnDemand
            if fn then return fn(...) end
        end or nil
        -- Level 9 (feat/bar-capi): the client's event list answers C_EventUtils.IsEventValid when the run gave none (tools/events/<client>.json).
        st.installed = H.level8(st, { client = surface.client, st = st, state9 = H.state9, sharedMeta = sharedMeta, addons = addonsList, events = opts.events or (st.level9 and H.eventList(surface.client) or nil), profile = opts.profile,
            cvars = surface.cvars, addonsRoot = opts.addonsRoot, data = H.harvestData(surface.client, opts.recordingsDirs, st.level9 and dataBuild or nil),
            recorded = st.level9 and H.recordedData(surface.client, opts.recordingsDirs, dataBuild) or nil,
            generateTextColorCode = COLOR.GenerateHexColor, qualityColors = surface.qualityColors, noteError = H.noteError, level9 = st.level9, level10 = st.level10, uiSource = st.level9 and type(opts.uiSource) == "string" and opts.uiSource or nil, claimed = claimedByAddons, loadOnDemand = lodProxy,
            inspectUISource = opts.inspectUISource, combatLog = function() return st.combatLog end })
        -- Apply stock XML to the captured frame identities after mixins and native APIs settle.
        -- Level 10 builds the frames of the login from the whole files (tests/fake_stock.lua): each frame runs its OnLoad once.
        local stock = st.level10 and st.uiSource and st.uiSource.folder
            and assert(loadfile(here .. "/fake_stock.lua"))()(st, H, opts.uiSource, assert(loadfile(here .. "/fake_xml.lua")), hostIo.open, uiSourceModule())
        for _, def in ipairs(st.managedFrames or {}) do
            local frame = not def.virtual and _G[def.name]
            local method = def.managedMethod or (def.mixin[1] and def.mixin[1] .. ".OnLoad")
            if def.virtual or ((frame or def.managedCreate) and st.installedFrom[method] == "blizzard-ui") then
                local later = stock and not def.virtual and stock.names[def.name]
                if def.managedFile and not later then H.compileXmlScripts(def, def.managedFile) end
                -- CallbackRegistry creates this table on first use. A generated child would take its place.
                if frame and def.inherits == "MainMenuBarMicroButton" then
                    frame.Event = rawget(frame, "Event") or {}
                end
                if not later then H.xmlWidget(def, frame) end
            end
        end
        if stock then stock.build() end
        if st.gameData and st.installPopupCallbacks then st.installPopupCallbacks() end
        st.frames.fonts = surface.fonts -- the measured font of each named font object (#369)
        st.frames.fontShadows = H.fontShadows
        if st.level10 then
            st.frames.fontColors = surface.fontColors
            st.publishedSpell = function(id) return H.publishedSpell(surface.client, surface.build, id) end
        end
    end
    if opts.taint then H.taint(st) end
    st.secure = {}
    for k in pairs(_G) do st.secure[k] = true end
    if opts.taint then
        st.secureValue = {}
        st.secureTables = setmetatable({}, { __mode = "k" })
        -- Lua's own names and the libraries the runner hides or puts back while addon code runs are not the game's: leave them out.
        local own = { string = 1, table = 1, math = 1, bit = 1, coroutine = 1, io = 1, os = 1, jit = 1, ffi = 1, debug = 1, package = 1,
            require = 1, dofile = 1, loadfile = 1, load = 1, module = 1, _G = 1, CheckThat = 1 }
        for k in pairs(st.secure) do
            if type(k) == "string" and not own[k] then
                local v = rawget(_G, k)
                st.secureValue[k] = v
                if type(v) == "table" and k:sub(1, 2) == "C_" then
                    local snap = {}
                    for fk, fv in pairs(v) do snap[fk] = fv end
                    st.secureTables[v] = snap
                end
            end
        end
    end
    if opts.level9 then H.settleSizes(st.frames) end
    -- A stock OnLoad can click a control, which plays its sound. That short sound has ended before any addon code runs.
    if st.activeSounds then st.activeSounds, st.soundHandle, st.checkboxAt = {}, 0, nil end
    return st
end

-- Loads CheckThat/<name>.lua with the addon's own (name, ns) arguments.
function H.module(ns, name)
    local chunk = assert(loadfile("CheckThat/" .. name .. ".lua"))
    chunk("CheckThat", ns)
end

-- Plain modules, in TOC order: everything that needs no frames.
function H.plain(ns)
    assert(loadfile("CheckThat/Libs/LibStub/LibStub.lua"))()
    assert(loadfile("CheckThat/Libs/LibDeflate/LibDeflate.lua"))()
    ns.LibDeflate = LibStub("LibDeflate")
    for _, m in ipairs({ "Locales/enUS", "Core/Init", "Core/Adapter", "Core/Defaults", "Model/Json", "Model/Codec", "Model/Plan", "Model/Pattern",
        "Model/Evidence", "Model/Facts", "Model/Entries", "Model/RunEvents", "Model/Errors", "Model/Blocked", "Model/Run", "Model/BuiltIn", "Model/App", "Core/Settings", "Debug/Log", "Core/Slash" }) do
        H.module(ns, m)
    end
end

-- The Lua files a TOC loads, in order, following Script and Include entries of the XML files it lists (paths
-- relative to each XML file, as in the game). Returns nil, err for a path that leaves the addon folder or an XML
-- file that cannot be read; the whole list is built before anything runs.
-- Offline level 8 (#368): what the TOC's variables and inline directives read on each client (wiki: TOC format, Variables and
-- Inline directives). Era is the vanilla game type in the classic family, Forever the camelot type in the mainline family.
H.TOC_GAME = {
    -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap H1): Era loads a file that names only forever or only camelot, as it does for
    -- a name no client has, so it does not know them (unknown); standard, mainline, tbc, wrath, cata and mists skip a file on Era. Forever skips
    -- standard, classic, vanilla, tbc, wrath, cata and mists. Whether a list that names an unknown and a known type reads the known ones is not measured (gap H1).
    era = { game = "Vanilla", family = "Classic", types = { vanilla = true, classic = true }, unknown = { forever = true, camelot = true } },
    forever = { game = "Camelot", family = "Mainline", types = { camelot = true, forever = true, mainline = true } },
}
local KNOWN_GAME_TYPES = {}
for t in ("standard forever camelot mists cata wrath tbc vanilla plunderstorm wowhack mainline classic"):gmatch("%a+") do KNOWN_GAME_TYPES[t] = true end
-- A TOC line with its [Variable]s filled in and its [Directive value]s read. Returns the line without them, or nil when a
-- directive leaves the line out on this client (an AllowLoadGameType that names known types but not this one, an
-- ExcludeLoadGameType that names it, an AllowLoadTextLocale without the locale, Glue or Secure only).
function H.tocLine(line, client, locale, skipBootstrap)
    local g = H.TOC_GAME[client] or H.TOC_GAME.era
    locale = locale or "enUS"
    local keep = true
    local text = line:gsub("%[%s*([%a]+)%s*([^%]]*)%]", function(name, value)
        local n = name:lower()
        local list = {}
        for v in value:gmatch("[^,%s]+") do list[#list + 1] = v:lower() end
        if n == "family" and value == "" then return g.family end
        if n == "game" and value == "" then return g.game end
        if (n == "textlocale" or n == "regionaltextlocale") and value == "" then return locale end
        if n == "allowloadgametype" then
            local known, hit = false, false
            for _, v in ipairs(list) do if KNOWN_GAME_TYPES[v] and not (g.unknown and g.unknown[v]) then known = true end; if g.types[v] then hit = true end end
            if known and not hit then keep = false end
            return ""
        elseif n == "excludeloadgametype" then
            for _, v in ipairs(list) do if g.types[v] then keep = false end end
            return ""
        elseif n == "allowloadtextlocale" then
            local hit = false
            for _, v in ipairs(list) do if v == locale:lower() then hit = true end end
            if not hit then keep = false end
            return ""
        elseif n == "allowload" then
            if list[1] == "glue" then keep = false end
            return ""
        elseif n == "allowloadenvironment" then
            if list[1] == "secure" then keep = false end
            return ""
        elseif n == "bootstrap" or n == "loadintoenvironment" then
            if n == "bootstrap" and skipBootstrap then keep = false end
            return ""
        end
        return nil -- not a directive: the text stays (a file name with brackets)
    end)
    if not keep then return nil end
    return text
end

-- Offline level 8 (#368): the addons a TOC needs first, in order: { name, required } for each name on a Dependencies,
-- RequiredDeps or Dep* line (required) and on an OptionalDeps line (optional), after the line's inline directives.
function H.tocDeps(toc, client, locale)
    local f = io.open(toc, "r")
    if not f then return {} end
    local text = f:read("*a"); f:close()
    local out, seen = {}, {}
    for l in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local line = H.tocLine(l, client, locale)
        local key, value = (line or ""):match("^%s*##%s*([^:]-)%s*:%s*(.-)%s*$")
        key = key and key:lower()
        local required = key and (key == "dependencies" or key == "requireddeps" or key:match("^dep") ~= nil)
        if key and (required or key == "optionaldeps") then
            for n in value:gmatch("[^,%s]+") do
                if not seen[n:lower()] then seen[n:lower()] = true; out[#out + 1] = { name = n, required = required } end
            end
        end
    end
    return out
end

-- The TOC the client loads from an addon folder (wiki: TOC format, client suffixes): Era reads name_Vanilla.toc, then
-- name_Classic.toc; Forever reads name_Camelot.toc, name_Forever.toc, then name_Mainline.toc; then name.toc. nil when none is there.
function H.pickToc(folder, name, client)
    local suffixes = client == "forever" and { "_Camelot", "_Forever", "_Mainline", "" } or { "_Vanilla", "_Classic", "" }
    for _, s in ipairs(suffixes) do
        local p = folder .. "/" .. name .. s .. ".toc"
        local f = io.open(p, "r")
        if f then f:close(); return p end
    end
    return nil
end

-- tests/fake_xml.lua, read once.
local xmlModule
function H.xmlModule()
    if not xmlModule then xmlModule = assert(loadfile(here .. "/fake_xml.lua"))("runtime") end
    return xmlModule
end

-- Folds "a/./b" and "a/x/../b"; a path that climbs above its start keeps its leading "..".
function H.foldPath(p)
    local parts = {}
    for seg in p:gmatch("[^/]+") do
        if seg == ".." and #parts > 0 and parts[#parts] ~= ".." then parts[#parts] = nil
        elseif seg ~= "." then parts[#parts + 1] = seg end
    end
    return (p:sub(1, 1) == "/" and "/" or "") .. table.concat(parts, "/")
end

-- Level 9: the game finds a file whatever its case (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap H7: real.LUA runs
-- Real.lua). On a disk that keeps case, each missing segment is matched against its folder's listing; a disk that ignores case never gets here.
local function caselessPath(path)
    local f = io.open(path)
    if f then f:close(); return path end
    local out = path:sub(1, 1) == "/" and "" or "."
    for seg in path:gmatch("[^/]+") do
        local cand = (out == "." and seg) or (out .. "/" .. seg)
        local g = io.open(cand)
        if g then g:close(); out = cand
        else
            local ls = io.popen("ls -a " .. ("'" .. (out == "" and "/" or out):gsub("'", "'\\''") .. "'") .. " 2>/dev/null")
            local found
            if ls then
                for name in ls:lines() do if name:lower() == seg:lower() then found = name; break end end
                ls:close()
            end
            if not found then return path end
            out = (out == "." and found) or (out .. "/" .. found)
        end
    end
    return out
end
H.caselessPath = caselessPath

-- opts (offline level 8, #368): client and locale for H.tocLine; root, the folder that holds the addon folders (a path may
-- reach a sibling addon folder, never above root); warnings, a list that gets one line per file the TOC lists and the disk
-- lacks (the game skips such a file). Without opts the rules of levels 1 to 7 hold: no directives, no "..", a missing XML fails.
function H.tocFiles(toc, opts)
    local out = {}
    local function bad(p) return p:find("..", 1, true) or p:match("^[/\\]") or p:match("^%a:") end
    local rootFolded = opts and opts.root and H.foldPath((opts.root:gsub("\\", "/")))
    local function inside(path)
        local f = H.foldPath(path)
        return rootFolded and f:sub(1, #rootFolded + 1) == rootFolded .. "/" and not f:find("/../", 1, true)
    end
    local tocDir = toc:match("^(.*)/[^/]+$") or "."
    local function add(base, rel)
        rel = rel:gsub("\\", "/"):gsub("^%s+", ""):gsub("%s+$", "")
        if rel == "" then return true end
        if bad(rel) then
            if not (opts and opts.root and not rel:match("^[/\\]") and not rel:match("^%a:") and inside(base .. "/" .. rel)) then
                return nil, "a TOC file path leaves the addon folder: " .. rel
            end
        end
        local path = base .. "/" .. rel
        if opts and opts.root then path = H.foldPath(path) end
        if opts and opts.xmlCaseless and base ~= tocDir then
            -- Level 9 (#405): a file an XML names that is not beside the XML is looked for from the addon folder. RXPGuides'
            -- DB/forever.xml names DB/shared.lua and DB/forever/db.lua that way, and the addon works in the game
            -- (the rule is unmeasured, chosen (gap H7) from that; the file beside the XML wins).
            local near = io.open(path)
            if near then near:close()
            else
                local alt = tocDir .. "/" .. rel
                if opts.root then alt = H.foldPath(alt) end
                -- every candidate is held to the same rule as the first: a path that climbs ("..") stays inside the addons root
                local far = (not bad(rel) or inside(alt)) and io.open(alt)
                if far then far:close(); path = alt end
            end
        end
        if opts and opts.l9 then path = caselessPath(path) end
        if opts and opts.inputs then opts.inputs[path] = true end
        if opts and opts.warnings then
            local probe = io.open(path)
            if not probe then
                opts.warnings[#opts.warnings + 1] = ("%s lists %s, which does not exist: the game skips it"):format(toc, rel)
                return true
            end
            probe:close()
        end
        if path:match("%.xml$") and opts and opts.xml then
            -- Level 8 (#374): the file's widgets and inline <Script> bodies load in order with its Script and Include files.
            local f = io.open(path)
            if not f then return nil, "cannot read " .. path end
            local text = f:read("*a"); f:close()
            local X = H.visualXML or H.xmlModule()
            local xdir = path:match("^(.*)/[^/]+$")
            for _, item in ipairs(X.items(X.parse(text, opts.xmlCaseless), opts.l9, nil, opts.l9)) do
                if item.kind == "widget" then
                    H.compileXmlScripts(item.def, path, opts.warnings, opts.rewrite)
                    out[#out + 1] = { widget = item.def, file = path }
                elseif item.file then
                    local ok, err = add(xdir, item.file)
                    if not ok then return nil, err end
                elseif item.body and item.body:match("%S") then
                    out[#out + 1] = { script = item.body, file = path }
                end
            end
        elseif path:match("%.xml$") then
            local f = io.open(path)
            if not f then return nil, "cannot read " .. path end
            local xml = f:read("*a"):gsub("<!%-%-.-%-%->", ""); f:close()
            local dir = path:match("^(.*)/[^/]+$")
            for kind, file in xml:gmatch('<(%a+)%s+file="([^"]+)"') do
                if opts and opts.l9 then kind = kind:sub(1, 1):upper() .. kind:sub(2):lower() end -- level 9 (#406): <script> and <include> in lower case
                if kind == "Script" or kind == "Include" then
                    local ok, err = add(dir, file)
                    if not ok then return nil, err end
                end
            end
        elseif path:lower():match("%.lua$") then -- the extension reads in any case (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap H7: real.LUA runs Real.lua)
            out[#out + 1] = path
        end
        return true
    end
    local dir = toc:match("^(.*)/[^/]+$") or "."
    for line in io.lines(toc) do
        line = line:gsub("\r", "")
        if line:match("%S") and not line:match("^%s*#") then
            if opts and opts.client then line = H.tocLine(line, opts.client, opts.locale, opts.skipBootstrap) end
            if line then
                local ok, err = add(dir, line)
                if not ok then return nil, err end
            end
        end
    end
    return out
end

-- Keep the test's actual target in the first local even when LuaJIT drops
-- its frame on a tail call. Preserve every result, including trailing nils.
local nativePcall, nativeXpcall = pcall, xpcall
local function results(...) return ... end
local function testPcall(...)
    local target = ...
    return results(nativePcall(...))
end
local function testXpcall(...)
    local target = ...
    return results(nativeXpcall(...))
end
local function testDispatch(target, ...)
    return results(target(...))
end

-- Records the calls to the client's stubs that answer nothing (H.applySurface) made by code under prefixes (sources
-- "@<folder>/"), less the paths that contain an exclude. The returned function stops it and gives a list of
-- { name, count, args } sorted by name; args are the first call's arguments when all are numbers, strings or booleans (at most 4).
-- Level 9 (#385): a call that a typed default answered (tests/fake_typed.lua, st.onDefault) is recorded too, marked defaulted.
function H.recordEmptyCalls(st, prefixes, excludes, measured, chosen, namespace, mocks)
    local seen = {}
    local hear
    if st.secretParts then st.secretParts.pass(testDispatch); st.secretParts.pass(testPcall); st.secretParts.pass(testXpcall) end
    local modelPrefix = "@" .. here .. "/"
    local stockPrefix = st.uiSource and st.uiSource.folder and "@" .. st.uiSource.folder .. "/"
    st.onEmpty = function(name, ...) return hear(name, false, ...) end
    local uiFailure = {}
    st.onUIFailure = function(name, at) return hear(name, uiFailure, at) end
    st.onDefault = function(name, ...) return hear(name, true, ...) end
    -- One line of Blizzard's pinned auction window takes ten values of GetItemInfo and uses the name, link, quality, level and icon (#1208).
    -- The two WoW Tokens have no recorded type names. On another line the call counts again.
    local UNUSED = { [5] = true, [6] = true, [7] = true, [8] = true, [9] = true }
    for p = 11, 18 do UNUSED[p] = true end
    st.unusedItemInfo = stockPrefix and function()
        if st.askedByStock("GetItemInfo") ~= "named" then return end -- an addon's hook or callback asked
        for level = 3, 24 do
            local info = debug.getinfo(level, "Sl")
            if not info then return end
            if info.source:sub(1, #stockPrefix) == stockPrefix then
                return info.currentline == 359 and info.source:match("Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates%.lua$") and UNUSED or nil
            end
        end
    end or nil
    if mocks then st.onMock = function(name, result) return hear(name, "mock", result) end end
    if chosen then
        st.onChosen = function(name, source) return hear(name, "chosen", source) end
        st.onRequest = st.onChosen
    end
    st.peekEmptyCalls = function()
        local out = {}
        for _, e in pairs(seen) do
            out[#out + 1] = { name = e.name, count = e.count, defaulted = e.defaulted, uiSourceError = e.uiSourceError, at = e.at }
        end
        return out
    end
    local function addonSource(file)
        for _, p in ipairs(prefixes) do
            if file and file:sub(1, #p) == p then
                local rest = "/" .. file:sub(#p + 1):lower()
                for _, x in ipairs(excludes or {}) do if rest:find(x, 1, true) then return false end end
                return true
            end
        end
        if file and st.testPrefix and file:sub(1, #st.testPrefix) == st.testPrefix then return false end
    end
    local function fromStock(fn)
        return stockPrefix and type(fn) == "function" and debug.getinfo(fn, "S").source:sub(1, #stockPrefix) == stockPrefix
    end
    -- Code of the addon, its libraries or the test: neither Blizzard's nor the fake client's.
    local function foreign(fn)
        local source = debug.getinfo(fn, "S").source
        return source ~= "=[C]" and not fromStock(fn) and source ~= modelPrefix .. "harness.lua" and source:sub(1, #modelPrefix + 5) ~= modelPrefix .. "fake_"
    end
    st.foreignCode = foreign
    local observed = setmetatable({}, { __mode = "kv" })
    st.observeTestCall = function(fn, field, kind)
        if type(fn) ~= "function" then return fn end
        -- Earlier levels tracked named namespace functions and local aliases.
        if not st.level9 then
            if kind == "name" then
                if rawget(_G, field) == fn then return fn end
            elseif not field or not namespace or rawget(namespace, field) ~= fn then return fn end
        end
        if fn == nativePcall then return st.level9 and testPcall or fn end
        if fn == nativeXpcall then return st.level9 and testXpcall or fn end
        if not observed[fn] then
            if addonSource(debug.getinfo(fn, "S").source) or st.countStock and fromStock(fn) then
                observed[fn] = function(...) return testDispatch(fn, ...) end
            else
                observed[fn] = fn
            end
        end
        return observed[fn]
    end
    -- Whether Blizzard's code called the function that hear reports. "return UnitStat(unit)" leaves no frame of the Blizzard function, so the
    -- dispatchers below hold it. Levels here: 1 this function, 2 hear, 3 the stub, 4 its caller.
    local names = H.codeNames
    -- certain: the name of the function that was called. Then the answer is only true when nothing speaks against it. "named": the code of
    -- Blizzard's function has that name. "stock": it has not, so it called through a field, or an addon callback ended in a tail call, which
    -- leaves no frame. What the function returns goes to Blizzard's code in both cases.
    local function stockCaller(certain)
        for level = certain and 2 or 4, certain and 24 or 13 do
            local info = debug.getinfo(level, "Sf")
            if not info then return false end
            local file, fn = info.source, info.func
            if file == modelPrefix .. "harness.lua" then
                -- A script handler or a secure call: the function that it runs is in its first locals.
                if fn == runScript or fn == st.secureRun or fn == testDispatch or fn == testPcall or fn == testXpcall then
                    local _, target = debug.getlocal(level, fn == runScript and 3 or 1)
                    if fromStock(target) then return certain and "stock" or true end
                    if certain and type(target) == "function" and foreign(target) then return false end
                elseif certain and st.runningHook and st.runningHook[fn] and foreign(st.runningHook[fn]) then return false end
            elseif certain and file ~= "=[C]" and file:sub(1, #modelPrefix + 5) ~= modelPrefix .. "fake_" then
                return file:sub(1, #stockPrefix) == stockPrefix and (names(fn, certain) and "named" or "stock")
            elseif file:sub(1, 1) == "@" and file:sub(1, #modelPrefix + 5) ~= modelPrefix .. "fake_" then
                return file:sub(1, #stockPrefix) == stockPrefix
            end
        end
        return false
    end
    -- Whether the addon or the test called the Blizzard function that asked, so it can use the answer: a frame of theirs comes before the script, the
    -- event or the timer that the simulator ran.
    local function calledByForeign()
        for level = 3, 250 do
            local info = debug.getinfo(level, "Sf")
            if not info then return false end
            local file, fn = info.source, info.func
            if fn == testDispatch or st.runningHook and st.runningHook[fn] and foreign(st.runningHook[fn]) then return true end
            if fn == runScript then
                local _, target = debug.getlocal(level, 3)
                return type(target) == "function" and foreign(target)
            end
            if file:match("/tools/entry_runner%.lua$") or file:match("/tools/addon_test%.lua$") then return false end
            if foreign(fn) then return true end
        end
        return true
    end
    st.askedByStock = stockPrefix and function(name) local by = stockCaller(name); return by end or nil
    -- A frame method that Blizzard's documentation lists without a return value, such as Minimap:UpdateBlips. A window cannot show its answer.
    local function returnsNothing(name)
        local method = name:match("^widgetMethods%.(.+)$")
        local returns = method and st.surface and st.surface.widgetReturns and st.surface.widgetReturns[method]
        return type(returns) == "table" and #returns == 0
    end
    hear = function(name, defaulted, ...)
        -- Level 11: Blizzard's code asked, and the answer is assumed. A result that such a window shows rests on it too (#1142).
        -- A mixin method is Blizzard's own Lua, often an empty hook, and so are the names of stockEmpty. They are no answers of the client or the server.
        -- The windows also ask during the login (#1186).
        if (st.countStock or st.onLoginAnswer) and chosen and stockPrefix and (type(defaulted) == "boolean" or defaulted == "chosen") and not name:find("Mixin.", 1, true)
            and not (st.stockEmpty and st.stockEmpty[name]) and not (type(defaulted) == "boolean" and returnsNothing(name)) and stockCaller() then
            -- Certain that a window asked, not an addon's hook that ends in a tail call: the report names the answer and keeps the score. The addon cannot
            -- help a value that nobody recorded (#1142). Its own calls count below, and so does a Blizzard function that the addon or the test called.
            local certain = stockCaller(name) == "named" and not (st.countStock and calledByForeign())
            if not st.countStock then if certain then st.onLoginAnswer(name) end
            elseif certain and st.onStockAnswer then st.onStockAnswer(name)
            else chosen["blizzard." .. name] = true end
        end
        local trace = st.traceGap and (type(defaulted) == "boolean" or defaulted == "chosen" or defaulted == "mock")
        local mock = trace and defaulted == "mock" and (...) or nil
        -- The first file frame above the stub decides: test code is skipped, anything else counts. A tail call (return GetCVar(x))
        -- leaves no frame for its caller in LuaJIT, so a runner frame there means the addon's caller was lost: it counts too.
        local src
        local widget = defaulted == true and name:match("^widgetMethods%.")
        local camera = widget or name == "GetUICameraInfo"
        local measurement = defaulted == "exact" or defaulted == "derived" or defaulted == "nearest"
        -- A custom aura group calls settablesecurity through the stock Lua map and a simulator bridge.
        local auraMap = name == "settablesecurity" and st.stockAuraGroups
        local clientFrame
        for level = 3, 12 do -- 1 hear (onEmpty and onDefault tail-call it, leaving no frame), 2 the stub, 3 its caller
            local info = debug.getinfo(level, "S")
            if not info then break end
            local file = info.source or ""
            if file == modelPrefix .. "harness.lua" then
                local caller = debug.getinfo(level, "f").func
                -- Look through secure dispatch, but keep a tail-called addon callback as the owner.
                if caller == st.pathCall then
                    local bridge = debug.getinfo(level + 1, "f")
                    if bridge and bridge.func == st.secureRun then file = "" end
                elseif caller == runScript or caller == st.secureRun or caller == testDispatch
                    or caller == testPcall or caller == testXpcall then
                    local _, target = debug.getlocal(level, caller == runScript and 3 or 1)
                    src = type(target) == "function" and debug.getinfo(target, "S").source
                    local addon = addonSource(src)
                    if addon ~= nil then
                        if trace then st.traceGap(name, nil, target, mock); trace = false end
                        if not addon then return end
                        break
                    elseif caller == runScript then
                        if trace then
                            local _, slots = debug.getlocal(level, 4)
                            local _, key = debug.getlocal(level, 5)
                            local site = st.scriptSites[slots] and st.scriptSites[slots][key]
                            if site and site.fn == target then
                                st.traceGap(name, nil, nil, mock, site)
                                trace = false
                            end
                        end
                    elseif caller == st.secureRun then
                        file = ""
                    else
                        if trace then st.traceGap(name, nil, nil, mock) end
                        return
                    end
                end
            end
            -- Shared helpers can sit between a price fallback and the addon.
            local model = (measurement or defaulted == "chosen" or auraMap) and file:sub(1, #modelPrefix) == modelPrefix
                and file:sub(#modelPrefix + 1):match("^fake_[%w_]+%.lua$")
            local stock = (measurement or auraMap) and stockPrefix and file:sub(1, #stockPrefix) == stockPrefix
                and ("/" .. file:sub(#stockPrefix + 1)):match("/Blizzard_[^/]+/")
            -- Look through camera helpers to attribute their native calls to the caller.
            if model or stock then
                clientFrame = level
            elseif file:sub(1,1) == "@" and not (camera and (file:match("/Blizzard_SharedXML/[^/]+/ModelFrames%.lua$")
                or file:match("tests/fake_shared_utils%.lua$") or file:match("tests/fake_uisource%.lua$"))) then
                src = file
                break
            end
        end
        if trace then st.traceGap(name, nil, nil, mock) end
        -- Template OnLoad runs synchronously inside CreateFrame. Follow only harness frames
        -- to its caller, keeping addon callbacks and uncertain origins in the report.
        if st.frameFactory and src == modelPrefix .. "harness.lua" then
            for level = 3, 16 do
                local info = debug.getinfo(level, "Sf")
                if not info then break end
                if info.func == st.frameFactory then
                    local caller = debug.getinfo(level + 1, "S")
                    local file = caller and caller.source
                    if addonSource(file) == false then src, clientFrame = file, level end
                    break
                end
                if info.what ~= "C" and info.source ~= src then break end
            end
        end
        -- Only an excluded test file can call a named namespace helper here.
        -- A nil source classification means runner setup or an unrelated file.
        local owner = addonSource(src)
        if clientFrame and owner == nil then return end
        -- An alert may be displayed from a later event after the caller returned.
        -- The queue is modeled, but its missing setup still leaves the display unverified.
        local missingAlertSetup = src and src:match("tests/fake_alerts%.lua$") and name:match("^%w+Alert%w*System%.setUpFunction$")
        -- Explicit GameEvent registrations outlive the caller. Surface gaps in
        -- the dispatched handler without exporting internal event arguments.
        local eventGap = (type(defaulted) == "boolean" or defaulted == uiFailure) and
            ((src and (src:match("tests/fake_gameevent[%w_]*%.lua$") or src:match("/Blizzard_Game/%w+/EventImplementation%.lua$")))
                or (defaulted == uiFailure and name:match("^GameEvent%.")))
        if src and not missingAlertSetup and not eventGap and not owner
            and (clientFrame or not (src:find("tests/harness.lua", 1, true) or src:find("tools/entry_runner.lua", 1, true))) then
            -- LuaJIT may drop an addon helper's frame for "return SomeAPI()".
            local level = clientFrame or 2
            local call = debug.getinfo(level, "nf")
            local fn
            if owner == false and (call.namewhat == "local" or call.namewhat == "upvalue") then
                -- The caller still holds the function even when the addon frame is gone.
                -- The last visible local wins when an inner scope shadows a name.
                local caller = debug.getinfo(level + 1, "f")
                if not caller then return end
                for i = 1, 200 do
                    local key, value
                    if call.namewhat == "local" then key, value = debug.getlocal(level + 1, i)
                    else key, value = upvalue(caller.func, i) end
                    if not key then break end
                    if key == call.name then fn = value end
                end
            elseif namespace and (call.namewhat == "field" or call.namewhat == "method")
                and call.name ~= name:match("[^.]+$") then
                fn = rawget(namespace, call.name)
            end
            if type(fn) ~= "function" or fn == call.func or not addonSource(debug.getinfo(fn, "S").source) then return end
            if clientFrame and (call.namewhat == "field" or call.namewhat == "method") then
                -- The test may have called a stock API with the same field name as an addon helper.
                for _, holder in next, _G do
                    if type(holder) == "table" and rawget(holder, call.name) == call.func then return end
                end
            end
        end
        if defaulted == "mock" then
            local result = ...
            local counts = mocks[name] or {}
            mocks[name] = counts
            counts[result] = (counts[result] or 0) + 1
            return
        end
        if defaulted == "chosen" then
            chosen[(...) == "inferred" and "inferred." .. name or name] = true
            return
        end
        if type(defaulted) == "string" then
            local counts = measured[name] or {}
            measured[name] = counts
            counts[defaulted] = (counts[defaulted] or 0) + 1
            local build, redacted = ...
            if redacted then counts.redacted = (counts.redacted or 0) + 1 end
            local source = not build and "unknown" or st.surface and build == st.surface.build and "current" or "stale"
            counts[source] = (counts[source] or 0) + 1
            return
        end
        local e = seen[name]
        if not e then
            e = { name = name, count = 0 }
            local n, args, plain = select("#", ...), {}, true
            for i = 1, n do
                local v = select(i, ...)
                local t = type(v)
                -- a number must be finite: the result is JSON, which has no inf or nan
                if (t == "number" and v == v and v ~= math.huge and v ~= -math.huge) or t == "string" or t == "boolean" then args[i] = v else plain = false end
            end
            if not eventGap and not widget and plain and n <= 4 then e.args = args end
            if defaulted then e.defaulted = true end
            seen[name] = e
        end
        if defaulted == uiFailure then e.uiSourceError, e.defaulted, e.args, e.at = true, nil, nil, e.at or (...) end
        e.count = e.count + 1
    end
    if measured then st.onMeasured = hear end
    return function()
        st.onRequest, st.observeTestCall = nil, nil
        st.onEmpty, st.onDefault, st.onMeasured, st.onChosen, st.onUIFailure = nil, nil, nil, nil, nil
        local list = {}
        for _, e in pairs(seen) do list[#list + 1] = e end
        table.sort(list, function(a, b) return a.name < b.name end)
        return list
    end
end

-- Loads every file a TOC lists, in order, following embeds.xml Script/Include entries.
-- Records the global names that code read as nil. prefixes lists debug source prefixes ("@path/to/folder/") of the
-- code to watch; excludes lists lower-case path pieces to leave out (such as "/libs/"), matched without regard to case. Only string keys count. Returns stop(): it
-- removes the hook, gives back _G's earlier metatable and returns the sorted list of names.
function H.recordNilReads(prefixes, excludes, counts)
    local seen, old = counts or {}, getmetatable(_G)
    local function watched(src) -- excludes are matched in the path below the watched folder, not above it
        for _, p in ipairs(prefixes) do
            if src:sub(1, #p) == p then
                local rest = "/" .. src:sub(#p + 1):lower()
                for _, x in ipairs(excludes or {}) do if rest:find(x, 1, true) then return false end end
                return true
            end
        end
        return false
    end
    local mt = {}
    for k, v in pairs(old or {}) do mt[k] = v end -- keep __newindex and any other field
    mt.__index = function(t, k)
        local oi = old and old.__index
        local v
        if type(oi) == "function" then v = oi(t, k) elseif type(oi) == "table" then v = oi[k] end
        if v ~= nil then return v end -- false counts: only nil falls through
        if type(k) == "string" then
            local info = debug.getinfo(2, "S")
            if info and watched(info.source or "") then seen[k] = (seen[k] or 0) + 1 end
        end
        return nil
    end
    setmetatable(_G, mt)
    return function()
        setmetatable(_G, old)
        local list = {}
        for k in pairs(seen) do list[#list + 1] = k end
        table.sort(list)
        return list
    end
end

-- A client surface: what one game client defines, from tools/clients/<client>.json (made by tools/client_slice.py from
-- an in-game census). Returns { client, build, interface, functions = set, namespaces = {C_X = set}, widgets = {Type = set},
-- templates = {Name = {methods = set, keys = set}} (from tools/template_slice.py; absent in an older file) }.
-- The decoded surface is kept once per process (package.loaded outlives the harness the runner loads afresh for each run), by root and
-- client; cloneSurface deep-copies mutable tables (functions, namespaces, widgets, game.frames, ...) while sharing static read-only
-- reference tables (SHARED_SURFACE_KEYS, SHARED_GAME_KEYS) across runs. A failed read is not kept.
local function surfaceCache()
    local pkg = hostPackage
    local loaded = type(pkg) == "table" and type(pkg.loaded) == "table" and pkg.loaded
    if not loaded then return { entries = {}, decodes = 0 } end
    loaded["checkthat.clientSurface"] = loaded["checkthat.clientSurface"] or { entries = {}, decodes = 0 }
    return loaded["checkthat.clientSurface"]
end
H.surfaceCache = surfaceCache
local function deepCopy(v, seen)
    if type(v) ~= "table" then return v end
    local c = seen[v]
    if c then return c end
    c = {}
    seen[v] = c
    for k, x in next, v do c[deepCopy(k, seen)] = deepCopy(x, seen) end
    local mt = getmetatable(v)
    if mt then setmetatable(c, mt) end
    return c
end
-- Read-only reference tables on a decoded surface that no caller mutates: sharing them avoids copying several megabytes of static
-- client data on every test while still isolating mutable tables (functions, namespaces, widgets, game.frames, ...).
local SHARED_SURFACE_KEYS = { frameFields9 = true, frameLayout9 = true, parents9 = true, templates8 = true, widgetReturns = true, widgetState = true,
    cvars = true, returns = true, fonts = true, qualityColors = true }
local SHARED_GAME_KEYS = { values = true, strings = true, enums = true, scripts = true, templateNames = true }
local function cloneSurface(s)
    local seen, c = {}, {}
    for k, v in next, s do
        if SHARED_SURFACE_KEYS[k] then
            c[k] = v
        elseif k == "game" and type(v) == "table" then
            local g = {}
            for gk, gv in next, v do
                g[gk] = SHARED_GAME_KEYS[gk] and gv or deepCopy(gv, seen)
            end
            c[k] = g
        else
            c[k] = deepCopy(v, seen)
        end
    end
    return c
end
local decodeSurface
local Pool = { list = {}, asked = {}, surfaces = {} } -- surfaces: one for each client, which every pooled client of it shares
-- A file runs its first tests without a copy: what they read stays for the next ones. A file with few tests took twice as long with copies.
-- A process that already holds a client starts at once.
Pool.FIRST = 6
H.pool = Pool
function H.clientSurface(client, root)
    local e = Pool.child and (root == nil or root == ".") and Pool.surfaces[client]
    if e and not e.handed then e.handed = true; return e.surface end
    root = root or "."
    local cache = surfaceCache()
    local key = root .. "\0" .. tostring(client)
    local s = cache.entries[key]
    if not s then
        local err
        s, err = decodeSurface(client, root)
        if not s then return nil, err end
        cache.entries[key] = s
    end
    return cloneSurface(s)
end
decodeSurface = function(client, root)
    surfaceCache().decodes = surfaceCache().decodes + 1
    local bc = H.binCache()
    local surfStamp = bc and bc.enabled() and bc.stamps.root == root and bc.stamps["surface:" .. client]
    local surfKey = surfStamp and ("surface_" .. client .. "_" .. surfStamp:sub(1, 12))
    if surfKey then
        local cached = bc.get(surfKey, surfStamp)
        if type(cached) == "table" and cached.client == client and type(cached.widgets) == "table" then
            cached.widgetsByLower = {}
            for w, methods in pairs(cached.widgets) do cached.widgetsByLower[w:lower()] = methods end
            return cached
        end
    end
    local jns = {}
    assert(loadfile(root .. "/CheckThat/Model/Json.lua"))("CheckThat", jns, "snapshot")
    local f = io.open(root .. "/tools/clients/" .. client .. ".json", "r")
    if not f then return nil, "no client surface for " .. client .. " (tools/clients/" .. client .. ".json)" end
    local m, err = jns.Json.Decode(f:read("*a")); f:close()
    if not m then return nil, err end
    if m.client ~= client then return nil, ("no client surface for %s (the file says %s)"):format(client, tostring(m.client)) end -- a case-blind file system
    local function set(list) local s = {}; for _, n in ipairs(list) do s[n] = true end; return s end
    local s = { client = m.client, build = m.build, interface = m.interface, functions = set(m.functions), namespaces = {}, widgets = {} }
    s.lacksBase = {}
    for _, n in ipairs({ "dofile", "load", "loadfile", "module", "require" }) do if not s.functions[n] then s.lacksBase[n] = true end end
    for ns, list in pairs(m.namespaces) do s.namespaces[ns] = set(list) end
    s.tooltipHooks = m.tooltipHooks -- "script" (OnTooltipSetItem) or "processor" (TooltipDataProcessor); measured, docs/contracts.md
    s.templates = {}
    for name, t in pairs(m.templates or {}) do s.templates[name] = { methods = set(t.methods or {}), keys = set(t.keys or {}) } end
    -- The census rev 2 data (offline level 7: H.stubClient({ gameData = true })): the game's values, strings, enums, the tables
    -- beyond C_ (member types, fields one level down, number keys as "#n"), named frames, scripts and template names.
    s.game = {}
    for _, k in ipairs({ "values", "strings", "enums", "tables", "keyed", "fields", "nested", "frames", "scripts", "templateNames" }) do s.game[k] = m[k] end
    -- The Forever login census excludes the demand-loaded player choice panel.
    if client == "forever" then
        local choice = io.open(root .. "/tools/clients/player-choice.json", "r")
        if choice then
            s.playerChoice = assert(jns.Json.Decode(choice:read("*a")))
            choice:close()
        end
    end
    -- Census rev 3 (#369): the measured fixed values offline level 8 answers with.
    s.cvars, s.returns, s.fonts, s.qualityColors = m.cvars, m.returns, m.fonts, m.qualityColors
    s.widgetsByLower = {}
    for w, list in pairs(m.widgets) do s.widgets[w] = set(list); s.widgetsByLower[w:lower()] = s.widgets[w] end -- CreateFrame("frame") works
    -- Offline level 8 (#374): Blizzard's virtual templates (tools/templates_from_source.lua).
    -- Offline level 9 (#399): the fields and nested keys of Blizzard's named frames (tools/frame_fields_from_source.lua).
    local ff = io.open(root .. "/tools/clients/frame-fields.json", "r")
    if ff then
        local t = jns.Json.Decode(ff:read("*a")); ff:close()
        s.frameFields9 = t and t.clients and t.clients[client]
        s.parents9 = t and t.parents and t.parents[client] -- measured parents (gap W13); "" is no parent
        -- AuraFrame_OnLoad gives each its list of buttons. The empty list says that no button was made: chosen (gap W13).
        for _, name in ipairs({ "BuffFrame", "DebuffFrame", "ExternalDefensivesFrame" }) do
            local node = s.frameFields9 and s.frameFields9[name]
            if type(node) == "table" then node.f = node.f or {}; node.f.auraFrames = node.f.auraFrames or { "{}" } end
        end
    end
    local lf = io.open(root .. "/tools/clients/frame-layout.json", "r") -- sizes and anchors of the same frames
    if lf then
        local t = jns.Json.Decode(lf:read("*a")); lf:close()
        s.frameLayout9 = t and t.clients and t.clients[client]
    end
    local cf = io.open(root .. "/tools/clients/font-colors.json", "r") -- text colors of the stock fonts (tools/font_colors.py)
    if cf then
        local t = jns.Json.Decode(cf:read("*a")); cf:close()
        s.fontColors, s.sourceTemplates = {}, {}
        for name in (t and t.clients and t.clients[client] and t.clients[client].templates or ""):gmatch("%S+") do s.sourceTemplates[name] = true end
        for code, names in pairs(t and t.clients and t.clients[client] and t.clients[client].colors or {}) do
            local color = { 1, 1, 1, 1 }
            for i = 1, 3 do color[i] = tonumber(code:sub(i * 2 - 1, i * 2), 16) / 255 end
            for name in names:gmatch("%S+") do s.fontColors[name] = color end
        end
    end
    local layouts = io.open(root .. "/tools/clients/slice-layouts.json", "r")
    if layouts then
        local t = jns.Json.Decode(layouts:read("*a")); layouts:close()
        s.sliceLayouts = t and t.clients and t.clients[client]
    end
    local tf = io.open(root .. "/tools/clients/templates.json", "r")
    if tf then
        local t = jns.Json.Decode(tf:read("*a")); tf:close()
        s.templates8 = t and t.clients and t.clients[client]
    end
    -- Offline level 8 (#367): each documented widget method's return types (tools/widget_returns.lua).
    local rf = io.open(root .. "/tools/clients/widget-returns.json", "r")
    if rf then
        local r = jns.Json.Decode(rf:read("*a")); rf:close()
        s.widgetReturns = r and r.clients and r.clients[client]
        s.widgetState = r and r.state and r.state[client]
    end
    if surfKey then
        local toSave = {}
        for k, v in pairs(s) do if k ~= "widgetsByLower" then toSave[k] = v end end
        bc.put(surfKey, surfStamp, toSave)
    end
    return s
end


-- What the game's own Lua aliases are: strsub is string.sub, tinsert is table.insert, floor is math.floor, mod is math.fmod.
-- helpers: HELPERS (level 7, the default) or LEVEL6_HELPERS.
local function luaAlias(name, helpers)
    helpers = helpers or HELPERS
    if helpers[name] then return helpers[name] end
    if name == "mod" then return math.fmod end
    if name == "strrev" then return string.reverse end
    if name == "getn" then return table.getn end
    for _, lib in ipairs({ string, table, math }) do if type(lib[name]) == "function" then return lib[name] end end
    local s = name:match("^str(%l+)$")
    if s and type(string[s]) == "function" then return string[s] end
    local t = name:match("^t(%l+)$")
    if t and type(table[t]) == "function" then return table[t] end
    return nil
end

-- Makes the global table look like the client's: every global function the client lacks becomes nil, every function the
-- client has that nothing set becomes a stub that returns nothing (st.generated names them), and the C_ namespaces get
-- the same treatment member by member. GetBuildInfo gives the client's real build. Lua's base functions and library
-- tables are left alone.
local LUA_BASE = {}
for n in ("assert collectgarbage dofile error gcinfo getfenv getmetatable ipairs load loadfile loadstring module newproxy next "
    .. "pairs pcall print rawequal rawget rawset require select setfenv setmetatable tonumber tostring type unpack xpcall"):gmatch("%S+") do
    LUA_BASE[n] = true
end
-- Whether a name is Lua's own: a base function, a function of a Lua library table (string.format), or the game's alias of one (strsub).
-- The game's Lua helpers (Mixin, date) are not: an addon test may need to fix what they answer. The offline runner reads this for mocks.
local LUA_TABLES = { string = true, table = true, math = true, bit = true, coroutine = true, os = true, io = true, debug = true, jit = true, package = true }
function H.luaFunction(name)
    local ns = name:match("^([^%.]+)%.")
    if ns then return LUA_TABLES[ns] == true end
    return LUA_BASE[name] == true or LUA_TABLES[name] == true or (not HELPERS[name] and luaAlias(name) ~= nil)
end
-- Offline level 7: the census's game data (H.clientSurface s.game). A global the fake client or an earlier step already set
-- stays as it is. Values and strings become globals. Each table beyond C_ is built from its member types: a function is a
-- stub that returns nothing, a table member is built one level down (nested), and the fields give its numbers, booleans
-- and strings; a number key "#n" becomes the number n. A named frame is made of its measured kind the first time it is
-- read, with its child keys, so the 9000 to 15000 frames cost nothing until a test reads one.
function H.applyGameData(st, game, generic)
    -- XML hidden="true" on the panel roots and inactive character pages.
    local hiddenPanels = { GameMenuFrame = true, SettingsPanel = true, KeyBindingFrame = true, BankFrame = true,
        DropDownList1 = true, DropDownList2 = true, DropDownList3 = true,
        GossipFrame = true, BasicMessageDialog = true, FriendsFrame = true, LFGParentFrame = true, CharacterFrame = true, DeadlyDebuffFrame = true,
        ReputationFrame = true, PetPaperDollFrame = true, SkillFrame = true, HonorFrame = true,
        TokenFrame = true, PVPRankFrame = true, SkillsFrame = true, StatisticsFrame = true,
        QuestLogFrame = true, WorldMapFrame = true }
    for k, v in pairs(game.values or {}) do if rawget(_G, k) == nil then rawset(_G, k, v) end end
    for k, v in pairs(game.strings or {}) do if rawget(_G, k) == nil then rawset(_G, k, v) end end
    local fields, nested, keyed = game.fields or {}, game.nested or {}, game.keyed or {}
    local function key(k) local n = type(k) == "string" and k:match("^#(%-?%d+)$"); return n and tonumber(n) or k end
    -- The game's own helpers in Lua's tables, where the fake client has them (Forever's math.clamp is Clamp), and ColorMixin's
    -- methods on a colour (RAID_CLASS_COLORS.WARRIOR): a stub that returns nothing would break the addon where the game works.
    local REAL = { math = { clamp = HELPERS.Clamp, round = HELPERS.Round, lerp = HELPERS.Lerp, saturate = HELPERS.Saturate },
        table = { contains = HELPERS.tContains, indexof = HELPERS.tIndexOf, wipe = HELPERS.wipe },
        string = { split = HELPERS.strsplit, trim = HELPERS.strtrim, join = HELPERS.strjoin } }
    if st.level9 then
        -- M7. Keep the library and global aliases on the same implementation.
        REAL.string.split = function(delimiter, ...)
            if delimiter == nil then error("bad argument #1 to '?' (string expected, got nil)", 2) end
            return HELPERS.strsplit(delimiter, ...)
        end
        REAL.string.trim = function(value, chars)
            if value == nil then error("bad argument #1 to '?' (Usage: local trimmed = string.trim(str [, characters]))", 2) end
            return HELPERS.strtrim(value, chars)
        end
        REAL.table.wipe = function(t)
            if type(t) ~= "table" then error("bad argument #1 to '?' (table expected, got " .. type(t) .. ")", 2) end
            return HELPERS.wipe(t)
        end
        if strsplit then strsplit, string.split = REAL.string.split, REAL.string.split end
        if strtrim then strtrim, string.trim = REAL.string.trim, REAL.string.trim end
        if wipe then wipe, table.wipe = REAL.table.wipe, REAL.table.wipe end
        if st.surface.client == "forever" then
            REAL.table.indexof = function(t, item) return (HELPERS.tIndexOf(t, item)) end
            REAL.math.clamp = function(value, lo, hi)
                if type(value) ~= "number" then error("bad argument #1 to '?' (Usage: local clampedValue = math.clamp(value, minimum, maximum))", 2) end
                return HELPERS.Clamp(value, lo, hi)
            end
            REAL.math.lerp = function(a, b, amount)
                if type(amount) ~= "number" then error("bad argument #3 to '?' (Usage: local interpolatedValue = math.lerp(startValue, endValue, amount))", 2) end
                return HELPERS.Lerp(a, b, amount)
            end
            -- Forever LuaMathExtensionsDocumentation: ties away from zero, including negative places.
            REAL.math.round = function(value, places)
                if type(value) ~= "number" then error("bad argument #1 to '?' (Usage: local roundedValue = math.round(value [, decimalPlaces]))", 2) end
                local scale = 10 ^ (places or 0)
                return HELPERS.Round(value * scale) / scale
            end
            if tIndexOf then tIndexOf = REAL.table.indexof end
            if Clamp then Clamp = REAL.math.clamp end
            if Lerp then Lerp = REAL.math.lerp end
            if Round then Round = REAL.math.round end
        end
    end
    -- Level 9 only: below it these stay the generic stub, as on main.
    local REAL9 = { math = {
            -- Forever's C math (wiki: math library additions; Blizzard_SharedXMLBase/MathUtil.lua aliases them): normalize is PercentageBetween, sign is -1, 0 or 1,
            -- wrap folds a value into the half-open interval [min, max).
            isfinite = function(v) return math.abs(v) < math.huge end,
            isinf = function(v) return math.abs(v) == math.huge end,
            isnan = function(v) return v ~= v end,
            remap = function(v, a, b, c, d) return HELPERS.Lerp(c, d, HELPERS.PercentageBetween(v, a, b)) end,
            normalize = HELPERS.PercentageBetween, sign = function(v) return v > 0 and 1 or (v < 0 and -1 or 0) end,
            wrap = function(v, lo, hi) if hi == lo then return lo end return lo + (v - lo) % (hi - lo) end },
        string = {
            concat = HELPERS.strconcat, gfind = string.gmatch,
            ltrim = function(s, chars) return trim(s, chars, "ltrim", true, false) end,
            rtrim = function(s, chars) return trim(s, chars, "rtrim", false, true) end,
            contains = function(s, part) return string.find(s, part, 1, true) ~= nil end,
            startswith = function(s, prefix) return string.sub(s, 1, #prefix) == prefix end,
            endswith = function(s, suffix) return suffix == "" or string.sub(s, -#suffix) == suffix end,
        },
        table = {
            count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end,
            create = function(array, nodes) return newTable(array, nodes or 0) end,
            isempty = function(t) return next(t) == nil end,
            removevalue = HELPERS.tDeleteItem,
            removeunordered = function(t, index)
                index = index or #t
                if index < 1 or index > #t or index % 1 ~= 0 then return nil end
                local value = t[index]
                HELPERS.tUnorderedRemove(t, index)
                return value
            end,
            getcountinfo = function(t)
                local count, positive, largest = 0, 0, 0
                for key in pairs(t) do
                    count = count + 1
                    if type(key) == "number" and key > 0 and key % 1 == 0 then
                        positive, largest = positive + 1, math.max(largest, key)
                    end
                end
                return count, positive, largest
            end,
        },
    }
    local function fill(path, types, out, depth)
        local colour = types and types.WrapTextInColorCode == "function" and fields[path] and fields[path].r ~= nil
        for k, t in pairs(types or {}) do
            local kk = key(k)
            if rawget(out, kk) == nil then
                local real = (REAL[path] and REAL[path][k]) or (st.level9 and REAL9[path] and REAL9[path][k]) or (colour and COLOR[k])
                if colour and st.level9 and k == "GetHSL" then real = H.colorHSL end
                if t == "function" and real then rawset(out, kk, real)
                elseif t == "function" then rawset(out, kk, generic(path .. "." .. k))
                elseif t == "table" and depth < 2 then rawset(out, kk, fill(path .. "." .. k, nested[path .. "." .. k], {}, depth + 1)) end
            end
        end
        for k, v in pairs(fields[path] or {}) do local kk = key(k); if rawget(out, kk) == nil then rawset(out, kk, v) end end
        return out
    end
    local names = {}
    for name in pairs(game.tables or {}) do names[name] = true end
    for name in pairs(keyed) do names[name] = true end -- a table with number keys only (ITEM_QUALITY_COLORS)
    for name in pairs(names) do
        local t = rawget(_G, name)
        if t == nil then t = {}; rawset(_G, name, t) end
        if type(t) == "table" and rawget(t, 0) == nil then
            fill(name, (game.tables or {})[name], t, 1)
            if keyed[name] then fill(name, keyed[name], t, 1) end
        end
    end
    local frames, widgets = game.frames or {}, st.surface and st.surface.widgets or {}
    if next(frames) then
        local old = getmetatable(_G)
        local oldIndex = old and old.__index
        local mt = {}
        for k, v in pairs(old or {}) do mt[k] = v end
        mt.__index = function(t, k)
            local f = type(k) == "string" and frames[k]
            -- ChatFrameUtil resets these session aliases to nil. A recorded
            -- edit box must not reappear after focus is cleared.
            if f and st.frames.l9 and (k == "LAST_ACTIVE_CHAT_EDIT_BOX" or k == "ACTIVE_CHAT_EDIT_BOX" or k == "CHAT_FOCUS_OVERRIDE") then return nil end
            -- Level 9: SELECTED_CHAT_FRAME is the chat frame the player has selected, ChatFrame1 until a tab is clicked (FloatingChatFrame.lua
            -- FCF_SelectDockFrame); a second frame without AddMessage would break every print that uses it (AceConfigCmd-3.0 does).
            if f and st.frames.l9 and k == "SELECTED_CHAT_FRAME" and rawget(t, "DEFAULT_CHAT_FRAME") then
                rawset(t, k, rawget(t, "DEFAULT_CHAT_FRAME"))
                return rawget(t, k)
            end
            if f and f.kind then
                -- Any method: Blizzard adds methods in Lua (ChatFrame1:AddMessage), which a widget type's list does not hold.
                -- Level 9 (#410): the measured kind goes to stubFrame, so the widget type, its typed methods and the tooltip model apply;
                -- level 9 also prefers the frame's own object type when the census measured one (#393).
                local kind9 = st.frames.l9 and (f.objType or f.kind) or nil
                local fr = stubFrame(st.frames, nil, k, kind9, nil, true)
                local recorded = st.frames.recorded10 -- level 10: first read while the login is built, and still a recorded frame
                if recorded then recorded[fr] = true end
                fr.kind = kind9 or f.kind -- the measured kind, for GetObjectType and HasScript
                rawset(t, k, fr) -- before its keys and parent: a child that reads its parent (Level 9) finds this one
                if st.frames.l9 then
                    H.blizzardFrames[fr] = true
                    if k:match("^ChatFrame%d+$") and rawget(fr, "visibleLines") == nil then rawset(fr, "visibleLines", {}) end
                    if (k == "StatusTrackingBarManager" or k == "MainStatusTrackingBarContainer" or k == "SecondaryStatusTrackingBarContainer") and rawget(fr, "bars") == nil then rawset(fr, "bars", {}) end
                    if hiddenPanels[k] or k == "ContainerFrameCombinedBags" or k:match("^ContainerFrame%d+$") then fr.shown = false end
                    if k == "PetActionBar" and rawget(fr, "actionButtons") == nil then rawset(fr, "actionButtons", {}) end
                    if k == "DeveloperConsole" and rawget(fr, "AddMessage") == nil then rawset(fr, "AddMessage", function() end) end
                    if k == "MicroMenu" and rawget(fr, "GenerateButtonInfos") == nil then rawset(fr, "GenerateButtonInfos", function() return {} end) end
                end
                if f.protected then fr.protected = true end -- measured: IsProtected was true for it in game
                local data9 = st.frames.l9 and st.frames.fields9 and st.frames.fields9[k]
                if not data9 and st.frames.l9 and st.frames.fields9 then
                    -- CommunitiesFrame.xml names these children globally and by parentKey.
                    -- Their measured fields are stored under the parentKey.
                    local panel = st.frames.fields9.CommunitiesFrame
                    local children = panel and panel.c
                    if children and k == "CommunitiesFrameCommunitiesList" then
                        data9 = children.CommunitiesList
                    elseif children and k == "CommunitiesFrameGuildDetailsFrameNews" then
                        local details = children.GuildDetailsFrame
                        data9 = details and details.c and details.c.News
                    end
                end
                for _, ck in ipairs(f.keys or {}) do
                    -- Level 9 (#391): Blizzard names a child by its parent ($parentMoneyFrame, ContainerFrame1MoneyFrame): when the census
                    -- measured that frame, the key is that frame, with its kind and its own keys.
                    local named = st.frames.l9 and frames[k .. ck]
                    if named and named.kind and type(ck) == "string" then rawset(fr, ck, t[k .. ck])
                    else
                        local child = stubFrame(st.frames, nil, nil, nil, fr) -- kind not measured: any method (gap W13)
                        ws(child).unmeasured = true
                        if recorded then recorded[child] = true end
                        if st.frames.l9 then
                            H.keyedMixin(ck, child, type(data9) == "table" and data9.c and data9.c[ck])
                            H.blizzardFrames[child] = true
                        end
                        rawset(fr, ck, child)
                    end
                end
                if data9 then H.applyFields9(st.frames, fr, data9) end
                -- Level 9 (#399): GetParent of a census frame is its XML parent, or else the census frame whose name it starts with
                -- (ChatFrame2EditBox: $parentEditBox of ChatFrame2).
                if st.frames.l9 and ws(fr).parent == nil then
                    -- Measured first (CTProbe gap W13, frame-fields.json "parents"): a frame the probe read has the parent it had in game.
                    local measured = st.frames.parents9 and st.frames.parents9[k]
                    local pn = measured ~= nil and measured ~= "" and measured or (type(data9) == "table" and data9.p or nil)
                    if measured == "" then pn = nil
                    elseif not pn then
                        for i = #k - 1, 1, -1 do
                            local sub = k:sub(1, i)
                            if type(frames[sub]) == "table" and frames[sub].kind then pn = sub; break end
                        end
                    end
                    local parent = pn and pn ~= k and t[pn]
                    if type(parent) == "table" then ws(fr).parent = parent end
                end
                local layout9 = st.frames.layout9 and st.frames.layout9[k]
                if layout9 then
                    if layout9.h then fr.shown = false end -- measured hidden after login (#1040); no event, as at creation
                    H.applyLayout9(fr, layout9, frames)
                end
                rawset(t, k, fr)
                if st.setupTimeControls and (k:match("^TimeManager") or k:match("^Stopwatch")) then st.setupTimeControls(k) end
                if k=="PetStableFrame" and st.setupStableModel then st.setupStableModel(fr) end
                if (k=="TargetFrameSpellBar" or k=="FocusFrameSpellBar") and st.setupSpellBar then st.setupSpellBar(fr) end
                if k=="PartyFrame" and st.setupPartyFrame then st.setupPartyFrame(fr) end
                if k=="PartyMemberBuffTooltip" and st.setupPartyBuffTooltip then st.setupPartyBuffTooltip(fr) end
                if k=="LFGParentFrame" and st.setupLFGParent then st.setupLFGParent(fr) end
                if k=="LFGListingFrame" and st.setupLFGListing then st.setupLFGListing(fr) end
                if k=="ChatConfigFrame" and st.setupChatConfig then st.setupChatConfig(fr) end
                if k=="CompactRaidFrameContainer" and st.setupCompactRaidFrameContainer then st.setupCompactRaidFrameContainer(fr) end
                if k=="ScriptErrorsFrame" and st.setupScriptErrorsFrame then st.setupScriptErrorsFrame(fr) end
                if k=="SettingsPanel" and st.setupAccessibilityFontPreview then st.setupAccessibilityFontPreview(fr) end
                if k=="GameMenuFrame" and st.setupGameMenuFrame then st.setupGameMenuFrame(fr) end
                if k=="SocialUIFrame" and st.setupSocialUIFrame then st.setupSocialUIFrame(fr) end
                if k=="FriendsFrame" and st.setupGuildStatus then st.setupGuildStatus(fr) end
                if k=="GuildRenameFrame" and st.setupGuildRenameFrame then st.setupGuildRenameFrame(fr) end
                if k=="GuildControlUI" and st.setupGuildControlUI then st.setupGuildControlUI(fr) end
                if k=="GuildControlPopupFrame" and st.setupGuildControlPopupFrame then st.setupGuildControlPopupFrame(fr) end
                if k=="CommunitiesGuildTextEditFrame" and st.setupCommunitiesGuildTextEditFrame then st.setupCommunitiesGuildTextEditFrame(fr) end
                if k=="UIWidgetManager" and st.setupWidgetManager then st.setupWidgetManager(fr) end
                if k=="CommunitiesFrame" and st.setupCommunitiesFrame then st.setupCommunitiesFrame(fr) end
                if k=="CommunitiesTicketManagerDialog" and st.setupClubTickets then st.setupClubTickets(fr) end
                if k=="CommunitiesSettingsDialog" and st.setupClubSettingsDialog then st.setupClubSettingsDialog(fr) end
                if k=="CommunitiesAvatarPickerDialog" and st.setupAvatarPickerDialog then st.setupAvatarPickerDialog(fr) end
                if k=="SuperTrackedFrame" and st.setupSuperTrackedFrame then st.setupSuperTrackedFrame(fr) end
                return fr
            end
            if type(oldIndex) == "function" then return oldIndex(t, k) elseif type(oldIndex) == "table" then return oldIndex[k] end
        end
        setmetatable(_G, mt)
    end
    st.frames.scripts = game.scripts
    st.frames.memberCache = nil
    st.frames.memberGen = (st.frames.memberGen or 0) + 1
end

-- Level 9 (#399): a census frame's fields and nested keys from Blizzard's source (tools/frame_fields_from_source.lua). A node is
-- its widget type or { t, f = fields, c = children }. A field is a number, boolean, string, or { "CreateX" } for the constructor
-- called with no arguments ("{}": an empty table); Blizzard's OnLoad sets it on self (CharacterFrameSidePaneMixin:OnLoad).
-- What the census or an earlier step put on the frame stays.
local function fieldValue9(v)
    if type(v) ~= "table" then return v end
    if v[1] == "{}" then return {} end
    local make = type(v[1]) == "string" and rawget(_G, v[1]) -- rawget: not a census global made on demand
    if type(make) == "function" then
        local ok, obj = pcall(make)
        if ok then return obj end
    end
    return {}
end
-- The size and anchors Blizzard's XML gives a census frame and its parentKey children (tools/frame_fields_from_source.lua --layout).
-- Written straight into the state: the game did this before any addon loaded, so no script runs and no call is recorded. What a model
-- or an addon set stays. An anchor to a frame the client does not have is left out, with the frame's other anchors.
local function anchorTarget9(fr, rel, census)
    local at = ws(fr).parent
    if not rel or rel == "" then return at end
    if rel:sub(1, 1) == "=" then
        at = fr
        for key in rel:sub(2):gmatch("[^%.]+") do
            if type(at) ~= "table" then return nil end
            if key == "$parent" then at = ws(at).parent else at = rawget(at, key) end
        end
        return type(at) == "table" and at or nil
    end
    if rel:find("$parent", 1, true) then
        while at and not H.widgetName(at) do at = ws(at).parent end
        if not at then return nil end
        rel = rel:gsub("%$parent", (H.widgetName(at)))
    end
    local target = rawget(_G, rel) or census[rel] and _G[rel]
    return type(target) == "table" and target or nil
end
function H.applyLayout9(fr, node, census)
    local state = ws(fr)
    if node.z and state.w == nil and state.h == nil then state.w, state.h = node.z[1], node.z[2] end
    state.s9 = state.s9 or {}
    if (node.a or node.all) and not (state.s9.points and state.s9.points[1]) then
        local points = {}
        if node.all and state.parent then
            for _, corner in ipairs({ "TOPLEFT", "BOTTOMRIGHT" }) do
                points[#points + 1] = { point = corner, rel = state.parent, relPoint = corner, x = 0, y = 0 }
            end
        end
        for _, a in ipairs(not node.all and node.a or {}) do
            local rel = anchorTarget9(fr, a[2], census)
            if not rel or rel == fr then points = {}; break end
            points[#points + 1] = { point = a[1], rel = rel, relPoint = a[3] or a[1], x = a[4] or 0, y = a[5] or 0 }
        end
        if not (state.s9.points and state.s9.points[1]) then state.s9.points, state.xmlPlaced = points, true end
    end
    local keys = {} -- sorted: an anchor can build another frame, and a replay needs the same frames in the same order
    for key in pairs(node.c or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local child = rawget(fr, key)
        if type(child) == "table" and rawget(child, 0) ~= nil then H.applyLayout9(child, node.c[key], census) end
    end
end
function H.applyFields9(frames, fr, node, nested)
    if type(node) ~= "table" then return end
    -- Level 9 (fix/l9-last): a ScrollFrame answers GetScrollChild with its XML <ScrollChild> frame when the census names it
    -- (ItemTextScrollFrame: ItemTextPageScrollChild, Blizzard_UIPanels_Game ItemTextFrame.xml). SetScrollChild still replaces it.
    if node.s and ws(fr).scrollChild == nil then
        local child = _G[node.s] -- a census frame is made on demand by the _G metatable
        if type(child) == "table" and child ~= fr then
            ws(fr).scrollChild = child
            if ws(child).parent == nil then ws(child).parent = fr end -- SetScrollChild parents it to the scroll frame
        end
    end
    -- Level 9 (fix/final-regress): the mixins the frame's XML names (mixin="ScrollBoxSelectorMixin", also through its templates). The game
    -- copies each onto the frame when it makes it, a later one over an earlier one, so a method of Blizzard's own (GetStride,
    -- GetView) answers on a census frame. A key the frame already has stays. A mixin table the client does not load is skipped.
    -- Only a keyed child (nested): a top-level census frame is not initialized as the game does (its OnLoad does not run), so a real
    -- method of its mixin answers nil where the stub answered an object (WorldMapFrame:GetCanvas). Only the scroll widgets' mixins
    -- (ScrollBox*, ScrollBar*, Blizzard_SharedXML Scroll/ and Selector/): they read only fields of their own frame. A page mixin (a
    -- portrait frame's SetTitle) would make an addon reach code that needs the layout the fake client does not give Blizzard's frames.
    if nested and type(node.m) == "table" then
        local merged
        for _, name in ipairs(node.m) do
            local mix = type(name) == "string" and (name:find("^ScrollBox") or name:find("^ScrollBar")) and rawget(_G, name)
            if type(mix) == "table" then
                merged = merged or {}
                for k, v in pairs(mix) do merged[k] = v end
            end
        end
        for k, v in pairs(merged or {}) do
            if rawget(fr, k) == nil then rawset(fr, k, v) end
        end
    end
    for k, v in pairs(node.f or {}) do
        if rawget(fr, k) == nil then rawset(fr, k, fieldValue9(v)) end
    end
    local keys = {} -- sorted, so that each run makes the children in the same order
    for key in pairs(node.c or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local sub = node.c[key]
        local child = rawget(fr, key)
        local t = type(sub) == "table" and sub.t or sub
        if child == nil then
            if t == "Texture" then child = fr:CreateTexture()
            elseif t == "FontString" then child = H.makeRegion(frames, fr, nil, t)
            elseif t == "MaskTexture" then child = fr:CreateMaskTexture()
            else
                child = stubFrame(frames, nil, nil, t, fr)
                H.keyedMixin(key, child, true)
                H.blizzardFrames[child] = true
            end
            rawset(fr, key, child)
        end
        if type(child) == "table" and type(sub) == "table" then H.applyFields9(frames, child, sub, true) end
        -- Named buttons such as ChatFrame3Tab are used by stock Lua during startup.
        if key == "Text" and t == "FontString" and (node.t == "Button" or node.t == "CheckButton") then
            fr:SetFontString(child)
        end
        H.defaultView9(child)
    end
end
-- Level 9 (fix/final-regress): a ScrollBox list of Blizzard's frames has its view from its owner's OnLoad (ScrollUtil.
-- InitScrollBoxListWithScrollBar, Blizzard_SharedXML Scroll/ScrollUtil.lua), which the fake client does not run for a census frame.
-- An addon that walks the rows (ScrollBox:ForEachFrame) then read a nil view. The list gets an empty linear view, as the game gives
-- it, so the walk finds no rows. A view an addon or the game code set stays.
function H.defaultView9(box)
    local mix = rawget(_G, "ScrollBoxListMixin") -- only a frame that has Blizzard's own list methods (a stub answers any method)
    -- rawget: a stub frame answers any method name by making an object, which a read here must not do
    if type(box) ~= "table" or type(mix) ~= "table" or type(mix.ForEachFrame) ~= "function" or rawget(box, "ForEachFrame") ~= mix.ForEachFrame then return end
    if type(rawget(box, "GetView")) ~= "function" or type(rawget(box, "SetView")) ~= "function" then return end
    local make = rawget(_G, "CreateScrollBoxListLinearView")
    if type(make) ~= "function" then return end
    local ok, view = pcall(box.GetView, box)
    if not ok or view ~= nil then return end
    local made, v = pcall(make)
    if made and v then pcall(box.SetView, box, v) end
end

function H.applySurface(st, surface)
    st.generated = {}
    -- A stub that answers nothing. st.onEmpty (H.recordEmptyCalls) hears each call, for the "answered nothing" report (#372).
    -- st.generated[name] is the stub itself, so the coverage report (#394) can tell a stub that a later module replaced.
    local function generic(name)
        local fn = function(...) local on = st.onEmpty; if on then on(name, ...) end end
        st.generated[name] = fn
        return fn
    end
    for k, v in pairs(_G) do -- also what an earlier fake client or load in this process left behind
        -- Lua's base functions stay unless the client lacks them too (dofile, load, loadfile, module, require).
        local base = LUA_BASE[k] and not surface.lacksBase[k]
        if type(k) == "string" and type(v) == "function" and not base and not surface.functions[k] then rawset(_G, k, nil) end
        if type(k) == "string" and type(v) == "table" and k:match("^C_") and not surface.namespaces[k] then rawset(_G, k, nil) end
    end
    for name in pairs(surface.functions) do
        if rawget(_G, name) == nil then
            local helpers = st.frames.real and HELPERS or LEVEL6_HELPERS
            if name == "GetClassColorObj" and not st.level9 then helpers = LEVEL6_HELPERS end
            rawset(_G, name, luaAlias(name, helpers) or generic(name))
        end
    end
    -- Level 9 (#389) answers debugstack in the game's line form; below it the traceback text stays, as on main.
    if surface.functions.debugstack then
        rawset(_G, "debugstack", st.level9 and function(...) return H.debugstack(...) end or function() return debug.traceback("", 2) end)
    end
    for ns, members in pairs(surface.namespaces) do
        -- A new table: the one an earlier fake client made stays as it was, so H.snapshot can put it back.
        local old, t = rawget(_G, ns), {}
        if type(old) == "table" then for k, v in pairs(old) do if type(v) ~= "function" or members[k] then t[k] = v end end end
        for k in pairs(members) do if t[k] == nil then t[k] = generic(ns .. "." .. k) end end
        rawset(_G, ns, t)
    end
    -- The game's string and table libraries carry its C helpers too (wiki: string.split, string.trim, string.join, table.wipe). H.snapshot
    -- puts the library tables back after a run.
    -- Level 7 only (backward compatibility): levels 5 and 6 keep what they had before.
    for lib, names in pairs(st.frames.real and { [string] = { split = "strsplit", trim = "strtrim", join = "strjoin" }, [table] = { wipe = "wipe" } } or {}) do
        for k, g in pairs(names) do if surface.functions[g] then lib[k] = HELPERS[g] end end
    end
    if st.frames.real and surface.functions.CreateColor and rawget(_G, "ColorMixin") == nil then
        local mixin = HELPERS.Mixin({}, COLOR)
        if st.level9 then mixin.GetHSL = H.colorHSL end
        rawset(_G, "ColorMixin", mixin)
    end
    if st.frames.real and surface.client == "era" and surface.functions.GetClassColor and rawget(_G, "RAID_CLASS_COLORS") == nil then
        local colors = {}
        for class, c in pairs(ERA_CLASS_COLORS) do
            colors[class] = HELPERS.CreateColor(c[1], c[2], c[3])
            colors[class].colorStr = colors[class]:GenerateHexColor()
        end
        rawset(_G, "RAID_CLASS_COLORS", colors)
    end
    -- Forever's RAID_CLASS_COLORS without the census's game data: its measured colours, each with ColorMixin's methods copied in and
    -- no metatable, as both clients have them (measured, CTProbe v11). With the game data H.applyGameData builds the same table.
    if st.frames.real and surface.client == "forever" and not st.gameData and surface.functions.GetClassColor and rawget(_G, "RAID_CLASS_COLORS") == nil then
        local colors = {}
        for path, c in pairs(surface.game and surface.game.fields or {}) do
            local class = path:match("^RAID_CLASS_COLORS%.([%u]+)$")
            if class and c.r then
                colors[class] = HELPERS.Mixin({}, COLOR)
                colors[class].r, colors[class].g, colors[class].b, colors[class].colorStr = c.r, c.g, c.b, c.colorStr
            end
        end
        if next(colors) then rawset(_G, "RAID_CLASS_COLORS", colors) end
    end
    local enum = {} -- a new table: an Enum an earlier client made stays as it was, so H.snapshot can put it back
    for k, v in pairs(rawget(_G, "Enum") or {}) do enum[k] = v end
    rawset(_G, "Enum", enum)
    local game = st.gameData and surface.game or nil
    -- Offline level 7: every enum with its measured values (census of 2026-11-28).
    if game and game.enums then
        for name, vals in pairs(game.enums) do local e = {}; for k, v in pairs(vals) do e[k] = v end; enum[name] = e end
    end
    -- Without measured enums: Enum.GameRule holds only the rules AceDB-3.0 reads for the Forever character key (#288),
    -- with the values from warcraft.wiki.gg (the census of 2026-11-28 measured the same on Forever).
    if surface.namespaces.C_GameRules then
        enum.GameRule = enum.GameRule or { HardcoreRuleset = 10, PvPRuleset = 213, RPRuleset = 214 }
    end
    if game then H.applyGameData(st, game, generic) end
    if game and surface.playerChoice then st.choiceStub = generic end
    -- Populate ITEM_QUALITY_COLORS[q].color (ColorMixin) when r/g/b are present (matches Blizzard's Color.lua / RareScanner).
    local iqc = rawget(_G, "ITEM_QUALITY_COLORS")
    local mkColor = rawget(_G, "CreateColor")
    if type(iqc) == "table" and type(mkColor) == "function" then
        for _, entry in pairs(iqc) do
            if type(entry) == "table" and entry.color == nil and type(entry.r) == "number" and type(entry.g) == "number" and type(entry.b) == "number" then
                entry.color = mkColor(entry.r, entry.g, entry.b, 1)
            end
        end
    end
    if st.frames.l9 and rawget(_G, "DebuffTypeColor") == nil then
        rawset(_G, "DebuffTypeColor", {
            none = { r = 0.80, g = 0, b = 0 },
            [""] = { r = 0.80, g = 0, b = 0 },
            Magic = { r = 0.20, g = 0.60, b = 1.00 },
            Curse = { r = 0.60, g = 0.00, b = 1.00 },
            Disease = { r = 0.60, g = 0.40, b = 0.00 },
            Poison = { r = 0.00, g = 0.60, b = 0.00 },
            Bleed = { r = 0.80, g = 0.00, b = 0.00 },
        })
    end
    -- A client on the processor path (surface.tooltipHooks) has TooltipDataProcessor; one on the script path has none (measured).
    if surface.tooltipHooks == "processor" then
        enum.TooltipDataType = enum.TooltipDataType or { Item = 0 }
        local function register(key, name)
            local calls = {}
            st.frames[key] = calls
            return function(kind, fn)
                if type(fn) ~= "function" then error("Usage: TooltipDataProcessor." .. name .. "(type, callback)", 2) end
                if not kind then return end
                calls[kind] = calls[kind] or {}
                table.insert(calls[kind], fn)
            end
        end
        st.frames.tooltipCallbacks=tooltipCallbacks
        st.frames.tooltipWidgetMethod=function(key) return TOOLTIP9[key] or TOOLTIP7[key] end
        rawset(_G, "TooltipDataProcessor", {
            AllTypes = "ALL",
            AddTooltipPreCall = register("preCalls", "AddTooltipPreCall"),
            AddTooltipPostCall = register("postCalls", "AddTooltipPostCall"),
            AddLinePreCall = register("linePreCalls", "AddLinePreCall"),
            AddLinePostCall = register("linePostCalls", "AddLinePostCall"),
        })
    elseif surface.tooltipHooks == "script" then
        rawset(_G, "TooltipDataProcessor", nil)
    end
    -- The game's own tooltip, which records the lines an addon adds (H.tooltipLines).
    if surface.widgets.GameTooltip and rawget(_G, "GameTooltip") == nil then
        -- The game's tooltip has the methods of GameTooltipTemplate too (Forever generates SetHyperlink and the other Set* ones there).
        local template = surface.templates and surface.templates.GameTooltipTemplate and "GameTooltipTemplate" or nil
        _G.GameTooltip = stubFrame(st.frames, template, "GameTooltip", "GameTooltip")
    end
    local version, build = tostring(surface.build):match("^(%d+%.%d+%.%d+)%.(%d+)$")
    _G.GetBuildInfo = function() return version or surface.build, build or "", "", surface.interface end
end

function H.eventOrders() return assert(loadfile(here .. "/fake_orders.lua"))() end -- the recorded orders of the server's replies; a test can plant a fault
-- What is wrong with a test's server option (tests/fake_server.lua), or nil.
function H.serverProblem(options) return assert(loadfile(here .. "/fake_server.lua"))().problem(options) end

-- A virtual clock (offline level 4). GetTime, time and C_Timer read it; st.advance(seconds) moves it on and runs each
-- timer that comes due, in the order the game would: by due time, then by the order they were made. A timer a callback
-- makes runs too when it comes due inside the same advance. clock.start is GetTime at the start (default 1) and
-- clock.epoch is what time() returns at GetTime 1. Returns nothing; st.now is the clock.
function H.clock(st, clock)
    if not st.pathCall then installPathCall(st) end
    clock = type(clock) == "table" and clock or {}
    local start = clock.start or 1
    local epoch = clock.epoch or 1764028800 -- 2025-11-25 00:00 UTC
    local ostime = os.time -- read now: the runner hides os from addon code
    st.now, st.queue, st.seq = start, {}, 0
    st.sessionStart = clock.sessionStart or start
    local function add(seconds, fn, handle, level)
        if type(seconds) ~= "number" or type(fn) ~= "function" then error("Usage: C_Timer(seconds, callback)", level) end
        st.seq = st.seq + 1
        local entry = { due = st.now + math.max(seconds, 0), seq = st.seq, fn = fn, handle = handle, every = seconds, frame = st.frameNo }
        if st.noteCallback then st.noteCallback(fn) end
        if st.callbackTraceSite then entry.traceSite = st.callbackTraceSite(fn) end
        st.queue[#st.queue + 1] = entry
    end
    local function handle(seconds, fn, iterations)
        if iterations ~= nil and type(iterations) ~= "number" then error("Usage: C_Timer.NewTicker(seconds, callback[, iterations])", 3) end
        local h = { cancelled = false, left = iterations }
        function h.Cancel(self) (self or h).cancelled = true end
        function h.IsCancelled(self) return (self or h).cancelled end
        add(seconds, fn, h, 4)
        return h
    end
    _G.GetTime = function() return st.now end
    _G.time = function(t) -- epoch at GetTime 1, also after a reload; time{year=...} as in the game
        if type(t) == "table" then return ostime(t) end
        return epoch + math.floor(st.now - 1)
    end
    _G.C_Timer = {
        After = function(seconds, fn) add(seconds, fn, nil, 3) end,
        NewTimer = function(seconds, fn) return handle(seconds, fn, 1) end,
        NewTicker = function(seconds, fn, iterations) return handle(seconds, fn, iterations) end,
    }
    st.timers = st.queue
    -- Level 7 (clock.precise): GetTimePreciseSec, debugprofilestop and date read the virtual clock too. GetTimePreciseSec is 0 at
    -- GetTime 1; debugprofilestop counts milliseconds from debugprofilestart, or from GetTime 1; date formats the virtual time() in UTC,
    -- so a test gets the same text on every machine.
    if clock.precise then
        _G.GetTimePreciseSec = function() return st.now - 1 end
        _G.debugprofilestart = function() st.profileStart = st.now end
        _G.debugprofilestop = function() return (st.now - (st.profileStart or 1)) * 1000 end
        _G.date = function(fmt, t)
            fmt = fmt == nil and "%c" or fmt
            if type(fmt) == "string" and fmt:sub(1, 1) ~= "!" then fmt = "!" .. fmt end
            return osdate(fmt, t or (epoch + math.floor(st.now - 1)))
        end
    end
    -- Level 7 (clock.frameStep): the clock moves in frames of that many seconds, and after each frame every visible frame's OnUpdate
    -- script runs with (self, elapsed), then its hooks. The timers due in a frame run before its OnUpdate scripts.
    st.frameStep = clock.frameStep
    -- Returns the number of callbacks run, and the first error a callback raised (the others still run, as in the game).
    -- A wait stops after st.maxCallbacks callbacks with an error, so timers that keep making 0-second timers cannot hang it. With frames, a long
    -- wait may run more: a timer of each frame, as Blizzard's status bars have, needs 32 callbacks a second.
    st.maxCallbacks = 100000
    function st.advance(seconds)
        local target, ran, firstErr = st.now + math.max(seconds or 0, 0), 0, nil
        local most = math.max(st.maxCallbacks, st.frameStep and 1000 * (seconds or 0) or 0)
        -- Level 7: item data that was asked for comes in before the clock moves (H.level7): at the start of the advance, after the
        -- timers due in each frame (before its OnUpdate scripts) and at the start of each later frame, so the event handler reads
        -- the GetTime of the timer or OnUpdate that asked.
        local function deliver()
            if not st.beforeAdvance then return end
            local ok, err = pcall(st.beforeAdvance)
            if (not ok or err) and not firstErr then firstErr = tostring(err) end
        end
        deliver()
        local function onUpdate(elapsed)
            st.frames.tick9 = (st.frames.tick9 or 0) + 1
            -- StaticPopup registers a separate tick for dialogs hidden by their parents.
            if st.shownPopups and #st.shownPopups > 0 then
                local ok, err = st.pathCall(H.budgeted, st.scriptBudget, _G.StaticPopup_UpdateAll, elapsed)
                if not ok and not firstErr then firstErr = tostring(err) end
            end
            if st.frames.sizeDirty then
                local ok, err = st.pathCall(H.budgeted, st.scriptBudget, H.reportSizes, st.frames)
                if not ok and not firstErr then firstErr = tostring(err) end
            end
            if st.frames.editBoxes9 then H.drawBoxText(st.frames.editBoxes9, visible) end
            if st.frames.textDirty then
                for _, box in ipairs(H.takeChangedText(st.frames, visible)) do
                    local ok, err = st.pathCall(H.budgeted, st.scriptBudget, runScript, box, "OnTextChanged", H.textInserted(box))
                    if not ok and not firstErr then firstErr = tostring(err) end
                end
            end
            -- W3: On both clients the newer one-shot frame runs before the older counter.
            local reverse = st.level9 and st.surface
            local step, list = reverse and -1 or 1, st.frames.updaters or {}
            local i = H.nextUpdater(list, reverse and #st.frames + 1 or 0, step)
            while i do
                local f = st.frames[i]
                local sc = rawget(f, "scripts")
                local fn = sc and sc.OnUpdate
                if fn and visible(f) then
                    local ok, err = st.pathCall(H.budgeted, st.scriptBudget, fn, f, elapsed)
                    if not ok and not firstErr then firstErr = tostring(err) end
                    local hk = rawget(f, "hooks")
                    for _, hook in ipairs(hk and hk.OnUpdate or {}) do
                        ok, err = st.pathCall(H.budgeted, st.scriptBudget, hook, f, elapsed)
                        if not ok and not firstErr then firstErr = tostring(err) end
                    end
                end
                i = H.nextUpdater(list, i, step)
            end
        end
        -- Runs the timers due by upto; returns false when the callback limit stopped the wait.
        -- Level 9 (#388): a timer made in a frame, even with a delay of 0, runs from the next frame on (t.frame is the frame that made it).
        local function runDue(upto)
            st.frameNo = (st.frameNo or 0) + 1
            while true do
                local best, bi
                for i, t in ipairs(st.queue) do
                    if t.due <= upto and not (st.level9 and t.frame == st.frameNo) and (not best or t.due < best.due or (t.due == best.due and t.seq < best.seq)) then best, bi = t, i end
                end
                if not best then return true end
                if ran >= most then
                    firstErr = firstErr or ("timers ran %d times in one wait: use a shorter wait, or look for a timer that keeps making 0-second timers"):format(ran)
                    return false
                end
                table.remove(st.queue, bi)
                local h = best.handle
                if not (h and h.cancelled) then
                    st.now = math.max(st.now, best.due)
                    ran = ran + 1
                    local previous = st.timerTraceOrigin
                    if st.callbackTraceSite then st.timerTraceOrigin = best.traceSite end
                    local ok, err = st.pathCall(H.budgeted, st.scriptBudget, best.fn, h)
                    if st.callbackTraceSite then st.timerTraceOrigin = previous end
                    if not ok and not firstErr then firstErr = tostring(err) end
                    if h and not h.cancelled then
                        if h.left then h.left = h.left - 1 end
                        if not h.left or h.left > 0 then
                            st.seq = st.seq + 1
                            best.due, best.seq, best.frame = st.now + math.max(best.every, 0.0001), st.seq, st.frameNo -- a 0-second ticker still moves on
                            st.queue[#st.queue + 1] = best
                        elseif not st.level10 then -- a timer that ran out is not cancelled (measured on Forever 1.60.1.71619, #1108)
                            h.cancelled = true
                        end
                    end
                end
            end
        end
        if not st.frameStep then
            runDue(target)
        else
            local frames = math.ceil((target - st.now) / st.frameStep - 1e-9) -- whole frames, the last one shorter when seconds is not a multiple
            local start = st.now
            if frames <= 0 then runDue(target); deliver() end -- a wait of 0 still runs the timers due now (C_Timer.After(0, fn)), and no OnUpdate
            for i = 1, frames do
                if st.timing then st.timing.frames = st.timing.frames + 1 end -- ct test --timing
                local stop = math.min(start + i * st.frameStep, target)
                local before = math.max(start + (i - 1) * st.frameStep, start)
                if i > 1 then deliver() end
                if not runDue(stop) then break end
                deliver()
                st.now = stop
                onUpdate(stop - before)
                if st.finishPointerFrame then st.finishPointerFrame() end
                if st.pendingFirstFrame then
                    local _, err = st.fireEvent("FIRST_FRAME_RENDERED")
                    if err and not firstErr then firstErr = tostring(err) end
                end
                if st.sampleVisual then st.sampleVisual() end
            end
        end
        st.now = target
        return ran, firstErr
    end
end

-- Offline level 7: the virtual clock moves in frames of this many seconds, and OnUpdate scripts run once a frame. 1/32 s adds up
-- exactly in binary, so 32 frames are one second.
H.FRAME_STEP = 1 / 32

-- Level 7: C_AddOns.GetAddOnMetadata and C_AddOns.IsAddOnLoaded (and the older globals, on a client that has them) answer for the
-- addons in list: { name =, fields = H.tocFields(toc), state = function() return loadedOrLoading, loaded end }. Names and fields
-- are matched without regard to case. Only Title, Notes, Author, Version and X- fields are read. Measured (CTProbe v11, Era 1.15.9
-- and Forever 1.60.1): keys ignore case (TITLE, title, x-ctprobe), Interface and SavedVariables read nil though the TOC has them,
-- a key with no TOC line reads nil, and an addon not installed answers one nil without an error. Any other addon is not loaded.
-- level9 (#393): any "## Key: Value" line of the TOC answers (Category, IconTexture, Group, Title, X- fields...) except the fields below.
-- Measured (CTProbe v14 measure.addons.checkThat, Era 1.15.9 and Forever 1.60.1, 2026-12-06, gap W4): Interface, SavedVariables, OptionalDeps,
-- RequiredDeps, Dependencies and IconAtlas read nil though the TOC has them; docs/contracts.md holds the answer.
H.HIDDEN_TOC = { interface = true, savedvariables = true, optionaldeps = true, requireddeps = true, dependencies = true, iconatlas = true }
function H.addons(list, level9)
    local byName, claimed, gen = {}, {}, list._gen or 0
    for _, a in ipairs(list) do byName[a.name:lower()] = a end
    local function find(n)
        if (list._gen or 0) ~= gen then
            byName, gen = {}, list._gen or 0
            for _, a in ipairs(list) do byName[a.name:lower()] = a end
        end
        if level9 and type(n) == "number" then return list[n] end
        if type(n) ~= "string" then return nil end
        if not byName[n:lower()] then -- the list grows when a load-on-demand addon loads (level 9, #400)
            for _, a in ipairs(list) do byName[a.name:lower()] = a end
        end
        return byName[n:lower()]
    end
    local function meta()
        return function(n, field)
            local a = find(n)
            if not a then return nil end
            local k = type(field) == "string" and field:lower() or ""
            -- AddonList.lua reads Group by index. Without a declared group, use the addon itself.
            if level9 and k == "group" then return a.fields.group or a.name end
            if level9 then return not H.HIDDEN_TOC[k] and a.fields[k] or nil end
            if k == "title" or k == "notes" or k == "author" or k == "version" or k:sub(1, 2) == "x-" then return a.fields[k] end
            return nil
        end
    end
    local function loaded(n)
        local a = find(n)
        if not a then return false, false end
        local loading, done = a.state()
        return loading and true or false, done and true or false
    end
    local ca = rawget(_G, "C_AddOns")
    if type(ca) == "table" then
        if ca.GetAddOnMetadata then ca.GetAddOnMetadata = meta(); claimed[#claimed + 1] = "C_AddOns.GetAddOnMetadata" end
        if ca.IsAddOnLoaded then ca.IsAddOnLoaded = loaded; claimed[#claimed + 1] = "C_AddOns.IsAddOnLoaded" end
    end
    if rawget(_G, "GetAddOnMetadata") then rawset(_G, "GetAddOnMetadata", meta()); claimed[#claimed + 1] = "GetAddOnMetadata" end
    if rawget(_G, "IsAddOnLoaded") then rawset(_G, "IsAddOnLoaded", loaded); claimed[#claimed + 1] = "IsAddOnLoaded" end
    return claimed -- the paths now answered here, so no later default replaces them
end

-- Offline level 8 (#374): builds a frame from its templates as the game does: each template's inherited templates first, then
-- its mixins (a global table's members, copied), its key values, its child frames and regions (made with their own templates,
-- kept on the frame by parentKey and parentArray, and as a global by name with $parent filled in), and its script handlers (a
-- method of the frame, a global function, or an addon's inline handler). The OnLoad handlers run last, once the whole frame
-- is built; an error in one is kept in frames.templateErrors and the frame stays (unmeasured, chosen, gap H7). Templates come from the
-- addon's XML first, then Blizzard's (tools/clients/templates.json). A template neither has leaves the frame as it was.
local HANDLER_ARGS = { OnEvent = "self, event, ...", OnUpdate = "self, elapsed", OnClick = "self, button, down", OnEnter = "self, motion",
    OnLeave = "self, motion", OnMouseDown = "self, button", OnMouseUp = "self, button, upInside", OnValueChanged = "self, value, userInput",
    OnMinMaxChanged = "self, min, max", OnTextChanged = "self, userInput", OnAttributeChanged = "self, name, value", OnSizeChanged = "self, width, height",
    OnMouseWheel = "self, delta", OnDragStart = "self, button", OnKeyDown = "self, key", OnKeyUp = "self, key", OnChar = "self, text",
    OnTooltipSetItem = "self", OnHyperlinkClick = "self, link, text, button", OnHyperlinkEnter = "self, link, text",
    OnEnterPressed = "self", OnEscapePressed = "self", OnEditFocusGained = "self", OnEditFocusLost = "self" }
local function kvValue(value, vtype, level9)
    if vtype == "number" then return tonumber(value) end
    if vtype == "boolean" then return value == "true" end
    if vtype == "global" then
        local v = rawget(_G, value)
        if v ~= nil or not level9 or type(value) ~= "string" or not value:find(".", 1, true) then return v end
        -- TalentFrameBaseTemplate references methods such as TalentButtonUtil.GetSpecializedMixin.
        -- Walk raw fields only. A missing key must not invoke an addon's __index.
        v = _G
        for part in (value .. "."):gmatch("([^.]*)%.") do
            if type(v) ~= "table" or not part:match("^[%a_][%w_]*$") then return nil end
            v = rawget(v, part)
        end
        return v
    end
    if vtype == "nil" then return nil end
    return value
end
-- onLoads: { order = {frames}, fn = {[frame] = handler} }: one OnLoad per frame; a later definition (the frame's own after its
-- template's) replaces it unless it says inherit="prepend" or "append" (wiki: XML Scripts, inherit).
local function newOnLoads() return { order = {}, fn = {} } end
local function runOnLoads(onLoads, onError, childrenFirst, site)
    local order = onLoads.order
    if childrenFirst and #order > 1 then
        -- Level 9 (#157): the game fires a child's OnLoad before its parent's (the XML is built bottom up), so a parent's OnLoad finds its
        -- children set up (ScrollBarMixin:OnLoad calls RegisterCallback on its steppers). Deepest first, a level in document order.
        local depth, idx = {}, {}
        for i, fr in ipairs(order) do
            local d, p, n = 0, fr, 0
            while p and n < 50 do
                local gp = type(p) == "table" and rawget(p, "GetParent") or (type(p) == "table" and p.GetParent)
                local ok, np = pcall(gp or function() end, p)
                p = ok and np or nil
                if p then d = d + 1 end
                n = n + 1
            end
            depth[fr], idx[fr] = d, i
        end
        order = {}
        for i, fr in ipairs(onLoads.order) do order[i] = fr end
        table.sort(order, function(a, b) if depth[a] ~= depth[b] then return depth[a] > depth[b] end return idx[a] < idx[b] end)
    end
    for _, fr in ipairs(order) do
        local addon, at
        local ok, err = xpcall(onLoads.fn[fr], function(e)
            if site then addon, at = site(e) end
            return e
        end, fr)
        -- Endless recursion can end before the handler finds a place. It counts like an addon error, as in the error handler.
        if not ok and site and type(err) == "string" and err:find("stack overflow", 1, true) then addon, at = true, at or "?" end
        if not ok then onError(err, addon, at) end
    end
end
function H.xmlSize(f, def)
    if def.orientation then f:SetOrientation(def.orientation) end
    if def.minValue or def.maxValue then
        local lo, hi = f:GetMinMaxValues()
        f:SetMinMaxValues(def.minValue or lo, def.maxValue or hi)
    end
    local frames = rawget(f, "_frames8")
    if frames and frames.st and frames.st.level10 then
        if def.valueStep then f:SetValueStep(def.valueStep) end
        if def.defaultValue then H.moveSlider(f, def.defaultValue, true) end -- no script runs for it (assumed, gap W23)
    end
    if def.pushedTextOffset then f:SetPushedTextOffset(unpack(def.pushedTextOffset)) end
    local size = def.size
    if size then
        -- Inherited scripts can already be attached while XML sizes and children
        -- are still being assembled. Declarative dimensions precede OnLoad.
        local state = ws(f)
        local previous = state.xmlSizeWrite
        state.xmlSizeWrite = true
        if size[1] ~= 0 and type(f.SetWidth) == "function" then pcall(f.SetWidth, f, size[1]) end
        if size[2] ~= 0 and type(f.SetHeight) == "function" then pcall(f.SetHeight, f, size[2]) end
        state.xmlSizeWrite = previous
    end
end

-- Level 10: a <ButtonText> with no font of its own shows the <NormalFont> of its button. A later template can change that font.
function H.xmlLabelFont(f)
    local label, font = ws(f).buttonLabel, f:GetNormalFontObject()
    if label and font and ws(label).buttonFont10 then label:SetFontObject(font); ws(label).needsFont = true end -- GetFont reads the font object
end
-- Level 10: the color of a text, the font of a button's label and clampedToScreen, as the XML writes them.
function H.xmlLook(frames, f, def)
    if not (frames.st and frames.st.level10) then return end
    local c = def.color
    if c and c.name then
        local known = rawget(_G, c.name)
        c = type(known) == "table" and known.GetRGBA and { known:GetRGBA() } or nil
    end
    if c and type(f.SetTextColor) == "function" then f:SetTextColor(c[1], c[2], c[3], c[4]) end
    if def.normalFont10 and type(f.SetNormalFontObject) == "function" and _G[def.normalFont10] then -- made on first read
        f:SetNormalFontObject(def.normalFont10)
        H.xmlLabelFont(f)
    end
    if def.clampedToScreen ~= nil and type(f.SetClampedToScreen) == "function" then f:SetClampedToScreen(def.clampedToScreen) end
end
do
local METHOD_THUNKS, FUNC_THUNKS = {}, {}
local function emptyScript() end
local function methodThunk(name)
    local fn = METHOD_THUNKS[name]
    if not fn then
        fn = function(self, ...) local m = self[name]; if type(m) == "function" then return m(self, ...) end end
        METHOD_THUNKS[name] = fn
    end
    return fn
end
local function funcThunk(name)
    local fn = FUNC_THUNKS[name]
    if not fn then
        fn = function(...) local g = rawget(_G, name); if type(g) == "function" then return g(...) end end
        FUNC_THUNKS[name] = fn
    end
    return fn
end
local function scriptTbl(frames, f)
    local sc = rawget(f, "scripts")
    if not sc then sc = H.scriptTable(frames, f); rawset(f, "scripts", sc) end
    return sc
end
local applyDef, applyName
applyName = function(frames, f, onLoads, seen, name, depth)
    if depth > 20 or seen[name] then return end
    seen[name] = true
    local addon = frames.addonTemplates[name]
    if frames.l9 and addon and addon.inherits then noteUnknownTemplate(frames, addon.inherits) end
    local def = addon or (frames.templates8 and frames.templates8[name])
    if name:find("Secure", 1, true) or (def and def.protected) then f.protected = true end
    if def then applyDef(frames, f, onLoads, seen, def, depth) end
    if frames.l9 and frames.bindPowerBar and (name == "UnitPowerBarAltTemplate" or name == "UnitPowerBarAltPillTemplate") then
        frames.bindPowerBar(f, name)
    elseif frames.l9 and frames.animatedBars and frames.animatedBars[name] and not frames.addonTemplates[name] then
        frames.animatedBars[name](f, onLoads)
    elseif frames.l9 and name == "OptionsListButtonTemplate" and not addon then
        -- DeprecatedTemplates.xml sets these in inline OnLoad scripts. AceGUI's tree reads both.
        rawset(f, "toggle", rawget(f, "Toggle")); rawset(f, "text", rawget(f, "Text"))
    elseif frames.bindPlateLevel and name == "BaseNamePlateUnitFrameTemplate" then
        frames.bindPlateLevel(f)
    elseif frames.l9 and (name == "ActionButtonTemplate" or name == "ActionBarButtonTemplate") then
        local fname = H.widgetName(f)
        for _, key in ipairs({ "HotKey", "Count", "Name" }) do
            local overlay = rawget(f, "TextOverlayContainer")
            if overlay and rawget(overlay, key) then rawset(f, key, overlay[key]) end
            if rawget(f, key) == nil and type(f.CreateFontString) == "function" then
                local font = key == "Name" and "GameFontHighlightSmallOutline" or key == "Count" and "NumberFontNormal"
                    or frames.surface.client == "era" and "LetterAndNumberFontNormalSmallGray" or "NumberFontNormalSmallGray"
                local fs = f:CreateFontString(fname and (fname .. key) or nil, "OVERLAY", font)
                rawset(f, key, fs)
                if fname then rawset(_G, fname .. key, fs) end
            end
        end
        if rawget(f, "icon") == nil and type(f.CreateTexture) == "function" then
            local tex = f:CreateTexture(fname and (fname .. "Icon") or nil, "BACKGROUND")
            rawset(f, "icon", tex)
            if fname then rawset(_G, fname .. "Icon", tex) end
        end
    end
end
applyDef = function(frames, f, onLoads, seen, def, depth, skipInherits)
    if not skipInherits and def.inherits then
        local list = H.splitInherits(def.inherits)
        if list then
            for i = 1, #list do applyName(frames, f, onLoads, seen, list[i], depth + 1) end
        end
    end
    -- Lua-created roots and XML instances both inherit sizes before OnLoad.
    if frames.l9 then H.xmlSize(f, def) end
    H.xmlLook(frames, f, def)
    if def.visualApprox then ws(f).visualApprox = def.visualApprox end
    if def == frames.customAuraTemplate then
        H.customAura = H.customAura or assert(loadfile(here .. "/fake_aura_container.lua"))()
        H.customAura(f, frames.st and frames.st.stockAuraGroups)
    end
    -- Mainline/GameTooltip.xml replaces the inherited clear script with an inline body omitted by the census.
    if frames.l9 and def.name == "GameTooltipTemplate" and def.inherits == "SharedTooltipTemplate" then
        scriptTbl(frames, f).OnTooltipCleared = function(tip)
            GameTooltip_ClearMoney(tip)
            SharedTooltip_ClearInsertedFrames(tip)
        end
    end
    local mixins = def.mixin
    if mixins and mixins[1] then
        local tip9 = frames.l9 and TIP[f] ~= nil
        for i = 1, #mixins do
            local t = rawget(_G, mixins[i])
            if type(t) == "table" then
                -- Level 9: keep measured widget methods ahead of the tooltip mixin.
                if tip9 then
                    for k, v in pairs(t) do if not (TOOLTIP9[k] or TOOLTIP7[k]) then rawset(f, k, v) end end
                else
                    for k, v in pairs(t) do rawset(f, k, v) end
                end
            end
        end
    end
    local kvs = def.keyValues
    if kvs and kvs[1] then
        local l9 = frames.l9
        for i = 1, #kvs do
            local kv = kvs[i]
            local key = kv[4] == "number" and tonumber(kv[1]) or kv[1]
            if key ~= nil then rawset(f, key, kvValue(kv[2], kv[3], l9)) end
        end
    end
    if frames.l9 and def.historyLines then f:SetHistoryLines(def.historyLines) end
    if frames.l9 and def.editBoxFont then
        local label, font = ws(f).editBoxLabel, rawget(_G, def.editBoxFont)
        if label and font then label:SetFontObject(font) end
    end
    if def.id then local fn = f.SetID; if type(fn) == "function" then fn(f, def.id) end end
    local children = def.children
    if children and children[1] then
        for i = 1, #children do H.xmlChild(frames, f, children[i], onLoads) end
    end
    if frames.l9 and def.text ~= nil and f:IsObjectType("Button") then
        f:SetText(rawget(_G, def.text) or def.text)
    end
    if frames.l9 and def.NormalFont then
        local label = ws(f).buttonLabel
        if label then
            label:SetFontObject(def.NormalFont)
            f:SetNormalFontObject(label:GetFontObject())
            ws(label).needsFont = true
        end
    end
    -- SharedUIPanelTemplates.xml assigns NormalFont to ButtonText. The old
    -- census retained the region but omitted its style.
    if frames.l9 and def.name == "PanelTabButtonTemplate" and not frames.addonTemplates[def.name]
            and frames.surface and frames.surface.client == "forever" and frames.fonts and frames.fonts.GameFontNormalSmall then
        local label = ws(f).buttonLabel
        if label and not ws(label).font then
            label:SetFontObject("GameFontNormalSmall")
            ws(label).needsFont = true
        end
    end
    if frames.l9 and def.name=="EditModeSettingCheckboxTemplate" then
        -- EditModeTemplates.xml uses inline scripts on the child button.
        f.Button:SetScript("OnClick",function() f:OnCheckButtonClick() end)
        f.Button:SetScript("OnEnter",function() f:OnEnter() end)
        f.Button:SetScript("OnLeave",function() f:OnLeave() end)
    end
    if frames.l9 and def.name=="SpinnerTemplate" and frames.st and frames.st.setupSpinner then frames.st.setupSpinner(f) end
    if frames.l9 and def.name=="PartyMemberFrameTemplate" and frames.st and frames.st.setupPartyMemberFrame then
        frames.st.setupPartyMemberFrame(f)
    end
    if frames.l9 and def.name=="UnitPositionFrameTemplate" and frames.st and frames.st.setupUnitPositionFrame then
        frames.st.setupUnitPositionFrame(f)
    end
    if frames.l9 and def.scrollChildName and not ws(f).scrollChild then
        H.xmlChild(frames, f, { type = "Frame", name = def.scrollChildName, scrollChild = true }, onLoads)
    end
    local secScripts = frames.secureScripts and def.name and frames.secureScripts[def.name]
    if secScripts then
        local sc = scriptTbl(frames, f)
        for handler, fn in pairs(secScripts) do
            if not sc[handler] then sc[handler] = fn end
        end
    end
    local scripts = def.scripts
    if scripts and scripts[1] then
        local sc = scriptTbl(frames, f)
        for i = 1, #scripts do
            local s = scripts[i]
            local fn
            if s.method then fn = methodThunk(s.method)
            elseif s.func then fn = funcThunk(s.func)
            elseif s.compiled then fn = s.compiled
            elseif s.empty and frames.l9 then fn = emptyScript end -- <OnShow></OnShow> cancels the inherited handler
            if fn then
                -- Level 9 (#157): an intrinsic type's handlers (EventButton's OnLoad_Intrinsic) run with the frame's own, the OnLoad first and
                -- the others after (the XML's intrinsicOrder="postcall"): a later definition no longer replaces them.
                local inherit = s.inherit
                if frames.l9 then
                    local isOnLoad = s.handler == "OnLoad"
                    local kept = not isOnLoad and W[f] and W[f].intrinsicScripts and W[f].intrinsicScripts[s.handler]
                    if def.intrinsic and not isOnLoad then
                        local state = ws(f)
                        state.intrinsicScripts = state.intrinsicScripts or {}
                        state.intrinsicScripts[s.handler] = { run = fn, pre = s.intrinsicOrder == "precall", combined = fn }
                    elseif def.intrinsic then
                        onLoads.intrinsic = onLoads.intrinsic or {}
                        onLoads.intrinsic[f] = { fn = fn }
                    elseif kept and (inherit == "append" or inherit == "prepend") then
                        -- H.eventScript adds the built-in part again, so only the frame's own part joins.
                        local before, now = kept.own, fn
                        if before and inherit == "prepend" then fn = function(...) before(...); return now(...) end
                        elseif before then fn = function(...) now(...); return before(...) end end
                        inherit = nil
                    elseif isOnLoad and onLoads.intrinsic and onLoads.intrinsic[f] then
                        -- Two templates can both have an OnLoad. The built-in one stays first, and only the frame's own is replaced or joined.
                        local m, now = onLoads.intrinsic[f], fn
                        local builtin, before, own = m.fn, m.own, now
                        if before and inherit == "prepend" then own = function(...) before(...); return now(...) end
                        elseif before and inherit == "append" then own = function(...) now(...); return before(...) end end
                        m.own, inherit, fn = own, nil, nil
                        onLoads.fn[f] = function(...) builtin(...); return own(...) end
                    end
                end
                if not fn then -- chained into the OnLoad already queued
                elseif s.handler == "OnLoad" then
                    local before = onLoads.fn[f]
                    if not before then onLoads.order[#onLoads.order + 1] = f; onLoads.fn[f] = fn
                    elseif inherit == "prepend" then onLoads.fn[f] = function(...) before(...); return fn(...) end
                    elseif inherit == "append" then onLoads.fn[f] = function(...) fn(...); return before(...) end
                    else onLoads.fn[f] = fn end
                elseif inherit == "prepend" and sc[s.handler] then
                    local before = sc[s.handler]
                    sc[s.handler] = function(...) before(...); return fn(...) end
                elseif inherit == "append" and sc[s.handler] then
                    local after = sc[s.handler]
                    sc[s.handler] = function(...) fn(...); return after(...) end
                else sc[s.handler] = H.eventScript(f,s.handler,fn) end
            end
        end
    end
end
function H.applyInlineDef(frames, f, def, onLoads)
    if not (def.mixin or def.keyValues or def.children or def.scripts or def.id
        or def.historyLines or def.editBoxFont or def.text ~= nil or def.size or def.orientation
        or def.minValue or def.maxValue or def.valueStep or def.defaultValue or def.pushedTextOffset
        or def.color or def.normalFont10 or def.clampedToScreen ~= nil or def.visualApprox
        or def.NormalFont or def.scrollChildName) then return end
    applyDef(frames, f, onLoads, nil, def, 0, true)
end
function H.applyTemplates(frames, f, templates, onLoads)
    if not templates or templates == "" then return end
    local top = onLoads == nil
    onLoads = onLoads or newOnLoads()
    local list = H.splitInherits(templates)
    if list then
        local seen = {}
        for i = 1, #list do applyName(frames, f, onLoads, seen, list[i], 0) end
    end
    if top then
        runOnLoads(onLoads, function(err, addon, at)
            frames.templateErrors = frames.templateErrors or {}
            table.insert(frames.templateErrors, tostring(err))
            if at then
                frames.onLoadErrors = frames.onLoadErrors or {}
                table.insert(frames.onLoadErrors, { message = H.errorText(err), stack = at, addon = addon })
            end
        end, frames.l9 and frames.templates8 and true or false, frames.errorSite)
    end
end
end
-- Makes a frame for a template child or an XML widget. A frame goes through the client's CreateFrame, so the runner's event
-- registration reaches it as it does a frame addon code makes; a texture or font string is a region of its parent. The
-- templates are applied by the caller.
local XML_REGIONS = { texture = true, fontstring = true, masktexture = true, line = true }
-- Level 9 (fix/l9-idle2): an animation group keeps whether it plays. Play starts it (OnPlay), Pause holds it, Stop and Finish end it
-- (OnStop, OnFinished). Blizzard's wiki: AnimationGroup:Play, Stop, Pause, Finish, IsPlaying, IsPaused, IsDone. Progress uses the simulated clock. A
-- positive-length group completes or loops at a simulated cycle boundary (callback order measured in gap W9).
do
local function animClock() return _G.GetTime() end
local function animTiming(state, anim)
    local groups, offset, total = {}, 0, 0
    for _, a in ipairs(state.anims) do
        local order = a:GetOrder() or 1
        groups[order] = math.max(groups[order] or 0, a:GetStartDelay() + a:GetDuration() + a:GetEndDelay())
    end
    for order, length in pairs(groups) do
        total = total + length
        if anim and order < (anim:GetOrder() or 1) then offset = offset + length end
    end
    return total, offset
end
local function animElapsed(state, total)
    if state.done then return total end
    local t = state.playing and animClock() - state.started or state.elapsed or 0
    if state.looping == "REPEAT" and total > 0 then return t % total end
    if state.looping == "BOUNCE" and total > 0 then return total - math.abs(t % (2 * total) - total) end
    return math.min(total, t)
end
local function animFire(g, name, ...)
    local sc = rawget(g, "scripts")
    local fn = sc and sc[name]
    if type(fn) == "function" then
        local ok, err = xpcall(fn, H.noteError, g, ...)
        if not ok then local h = rawget(_G, "geterrorhandler"); if type(h) == "function" then h()(err) end end
    end
end
local function animCancelBoundary(state)
    if state.timer then state.timer:Cancel(); state.timer = nil end
end
local function animFinish(g, state)
    animCancelBoundary(state)
    state.controls = nil
    local was = state.playing or state.paused
    state.playing, state.paused, state.done, state.pending = false, false, true, nil
    if was then animFire(g, "OnFinished", false) end
end
local animScheduleBoundary
animScheduleBoundary = function(g, state, delay)
    state.timer = _G.C_Timer.NewTimer(delay, function()
        state.timer = nil
        local total = animTiming(state)
        if state.looping == "NONE" or state.pending then
            animFinish(g, state)
        elseif total > 0 then
            animScheduleBoundary(g, state, total)
            animFire(g, "OnLoop")
        end
    end)
end
local function animRearm(g, state)
    animCancelBoundary(state)
    local total = animTiming(state)
    if not state.playing or total <= 0 or not _G.C_Timer.NewTimer then return end
    local played = animClock() - state.started
    if state.looping ~= "NONE" then played = played % total end
    animScheduleBoundary(g, state, math.max(total - played, 0))
end
local function animControl(a)
    local info = W[a] and W[a].animInfo
    return info and info.state.controls and info.state.controls[a]
end
local function animPosition(a)
    local info = W[a].animInfo
    local state = info.state
    local c = state.controls and state.controls[a]
    if c then
        if c.started then return animClock() - c.started - a:GetStartDelay() end
        return c.held or 0
    end
    local total, offset = animTiming(state, a)
    return animElapsed(state, total) - offset - a:GetStartDelay()
end
local function animSetControl(a, c)
    local state = W[a].animInfo.state
    state.controls = state.controls or {}
    state.controls[a] = c
end
local ANIM_METHODS = {
    IsPlaying = function(a)
        local info = W[a] and W[a].animInfo
        if not info or W[a].parent ~= info.group then return false end
        local c = animControl(a)
        if c then return c.started ~= nil end
        return info.state.playing
    end,
    IsPaused = function(a)
        local info = W[a] and W[a].animInfo
        if not info or W[a].parent ~= info.group then return false end
        local c = animControl(a)
        if c then return c.held ~= nil end
        return info.state.paused
    end,
    IsStopped = function(a) return not a:IsPlaying() and not a:IsPaused() end,
    Play = function(a)
        local info = W[a] and W[a].animInfo
        if not info or W[a].parent ~= info.group then return end
        local held = a:IsPaused() and animPosition(a)
        animSetControl(a, { started = animClock() - (held and held + a:GetStartDelay() or 0) })
    end,
    Restart = function(a)
        local info = W[a] and W[a].animInfo
        if info and W[a].parent == info.group then animSetControl(a, { started = animClock() }) end
    end,
    Pause = function(a) if a:IsPlaying() then animSetControl(a, { held = animPosition(a) }) end end,
    Stop = function(a)
        local info = W[a] and W[a].animInfo
        if info and W[a].parent == info.group then animSetControl(a, {}) end
    end,
    SetPlaying = function(a, play)
        if play then
            if not a:IsPlaying() then a:Play() end
        elseif not a:IsStopped() then a:Stop() end
    end,
    GetRegionParent = function(a)
        local info = W[a] and W[a].animInfo
        if info and W[a].parent == info.group then return info.parent end
    end,
    GetElapsed = function(a)
        local info = W[a] and W[a].animInfo
        if not info or W[a].parent ~= info.group then return 0 end
        return math.max(0, math.min(a:GetDuration(), animPosition(a)))
    end,
    GetProgress = function(a)
        local duration = a:GetDuration()
        return duration > 0 and a:GetElapsed() / duration or 0
    end,
    IsDelaying = function(a)
        if a:IsStopped() then return false end
        local t = animPosition(a)
        return (t >= -a:GetStartDelay() and t < 0) or (t >= a:GetDuration() and t < a:GetDuration() + a:GetEndDelay())
    end,
}
local ANIM_TRANS_SET_OFFSET = function(a, dx, dy)
    assert(type(dx) == "number" and type(dy) == "number", "SetOffset requires two numbers")
    local info = W[a].animInfo
    info.dx, info.dy = dx, dy
end
local ANIM_TRANS_GET_OFFSET = function(a)
    local info = W[a].animInfo
    return info.dx or 0, info.dy or 0
end
local ANIM_TRANS_METHODS = {}
for k, fn in pairs(ANIM_METHODS) do ANIM_TRANS_METHODS[k] = fn end
ANIM_TRANS_METHODS.SetOffset, ANIM_TRANS_METHODS.GetOffset = ANIM_TRANS_SET_OFFSET, ANIM_TRANS_GET_OFFSET
local function animMetaFor(frames, animType)
    local cache = frames.animMetaCache
    if not cache then cache = {}; frames.animMetaCache = cache end
    local key = animType or "Animation"
    local mt = cache[key]
    if mt ~= nil then return mt or nil end
    local base = sharedMeta(frames, key)
    if base.__factory then
        cache[key] = false
        return nil
    end
    local idx = setmetatable({}, { __index = base.__index })
    for k, fn in pairs(ANIM_METHODS) do idx[k] = fn end
    if animType == "Translation" then
        idx.SetOffset, idx.GetOffset = ANIM_TRANS_SET_OFFSET, ANIM_TRANS_GET_OFFSET
    end
    mt = { __index = idx }
    cache[key] = mt
    return mt
end
local ANIM_GROUP_METHODS = {
    GetDuration = function(g) return (animTiming(W[g].animGroup)) end,
    GetElapsed = function(g) local st = W[g].animGroup; return animElapsed(st, animTiming(st)) end,
    GetProgress = function(g) local st = W[g].animGroup; local total = animTiming(st); return total > 0 and animElapsed(st, total) / total or 0 end,
    CreateAnimation = function(g, animType, name)
        local frames = rawget(g, "_frames8")
        local state = W[g].animGroup
        local a = stubFrame(frames, nil, name, animType or "Animation", g)
        state.anims[#state.anims + 1] = a
        ws(a).animInfo = { group = g, state = state, parent = state.parent, dx = 0, dy = 0 }
        local amt = animMetaFor(frames, animType)
        if amt then
            setmetatable(a, amt)
        else
            local mset = animType == "Translation" and ANIM_TRANS_METHODS or ANIM_METHODS
            local curMt = getmetatable(a)
            local curIdx = curMt and curMt.__index
            local origMeta = type(curIdx) == "table" and getmetatable(curIdx)
            local origIdx = origMeta and origMeta.__index
            if type(origIdx) == "function" then
                setmetatable(curIdx, {
                    __index = function(t, k)
                        local fn = mset[k]
                        if fn ~= nil then return fn end
                        return origIdx(t, k)
                    end,
                    __newindex = origMeta.__newindex,
                })
            else
                for k, fn in pairs(mset) do rawset(a, k, fn) end
            end
        end
        return a
    end,
    GetAnimations = function(g) return unpack(W[g].animGroup.anims) end,
    Play = function(g, reverse, offset)
        local state = W[g].animGroup
        state.controls = nil
        offset = type(offset) == "number" and offset or 0
        state.started, state.elapsed, state.pending = animClock() - offset, offset, nil
        state.playing, state.paused, state.done = true, false, false
        animRearm(g, state)
        animFire(g, "OnPlay")
    end,
    Pause = function(g)
        local state = W[g].animGroup
        if not state.playing then return end
        animCancelBoundary(state)
        state.elapsed = animClock() - state.started
        state.playing, state.paused = false, true
        animFire(g, "OnPause")
    end,
    Stop = function(g)
        local state = W[g].animGroup
        local frames = rawget(g, "_frames8")
        animCancelBoundary(state)
        state.controls = nil
        state.elapsed, state.pending = 0, nil
        local was = state.playing or state.paused
        state.playing, state.paused, state.done = false, false, false
        -- Stopped in the frame that started it, a group gives OnStop only (measured on Forever 1.60.1.71619, #1108). Whether OnFinished follows in a
        -- later frame is not measured. After some frames both come (gap W9).
        local fresh = frames.st and frames.st.level10 and animClock() == state.started
        if was then animFire(g, "OnStop"); if not fresh then animFire(g, "OnFinished", true) end end
    end,
    Finish = function(g)
        local state = W[g].animGroup
        if not state.playing or state.looping == "NONE" or animTiming(state) <= 0 then return animFinish(g, state) end
        state.pending = true
    end,
    IsPlaying = function(g) return W[g].animGroup.playing end,
    IsPaused = function(g) return W[g].animGroup.paused end,
    IsDone = function(g) return W[g].animGroup.done end,
    Resume = function(g)
        local state = W[g].animGroup
        if not state.paused then return end
        state.started = animClock() - state.elapsed
        state.playing, state.paused = true, false
        animRearm(g, state)
        animFire(g, "OnPlay")
    end,
    SetPlaying = function(g, play)
        local state = W[g].animGroup
        if play then
            if state.paused then g:Resume() elseif not state.playing then g:Play() end
        elseif state.playing or state.paused then g:Stop() end
    end,
    IsPendingFinish = function(g) return W[g].animGroup.pending ~= nil end,
    GetLoopState = function(g)
        local state = W[g].animGroup
        if not (state.playing or state.paused) then return "NONE" end
        local total = animTiming(state)
        local t = state.playing and animClock() - state.started or state.elapsed
        if state.looping == "BOUNCE" and total > 0 and t % (2 * total) >= total then return "REVERSE" end
        return "FORWARD"
    end,
    SetLooping = function(g, v)
        local state = W[g].animGroup
        if state.looping == v then return end
        state.looping = v
        animRearm(g, state)
    end,
    GetLooping = function(g) return W[g].animGroup.looping end,
    GetObjectType = function() return "AnimationGroup" end,
}
ANIM_GROUP_METHODS.Restart = ANIM_GROUP_METHODS.Play
local function animGroupMeta(frames)
    local mt = frames.animGroupMeta
    if mt ~= nil then return mt or nil end
    local base = sharedMeta(frames, "AnimationGroup")
    if base.__factory then
        frames.animGroupMeta = false
        return nil
    end
    local idx = setmetatable({}, { __index = base.__index })
    for k, fn in pairs(ANIM_GROUP_METHODS) do idx[k] = fn end
    mt = { __index = idx }
    frames.animGroupMeta = mt
    return mt
end
function H.makeAnimGroup(frames, parent)
    local level10 = frames.st and frames.st.level10
    local g = stubFrame(frames, nil, nil, level10 and "AnimationGroup" or nil, parent)
    local ownerState = ws(g)
    ownerState.noChild = true -- a parent has the group, but GetChildren gives frames only
    local state = { playing = false, paused = false, done = false, looping = "NONE", anims = {}, parent = parent }
    ownerState.animGroup = state
    if parent then
        local owner = ws(parent)
        owner.animationGroups = owner.animationGroups or {}
        owner.animationGroups[#owner.animationGroups + 1] = g
    end
    ownerState.s9 = ownerState.s9 or {}
    ownerState.s9.anims = state.anims
    local mt = level10 and animGroupMeta(frames)
    if mt then
        setmetatable(g, mt)
        -- Preserve rawget checks on CreateAnimation, GetAnimations, and GetLooping using the shared function references.
        rawset(g, "CreateAnimation", ANIM_GROUP_METHODS.CreateAnimation)
        rawset(g, "GetAnimations", ANIM_GROUP_METHODS.GetAnimations)
        rawset(g, "GetLooping", ANIM_GROUP_METHODS.GetLooping)
    else
        for k, fn in pairs(ANIM_GROUP_METHODS) do rawset(g, k, fn) end
    end
    return g
end
end
local function xmlMake(frames, template, name, kind, parent)
    if frames.l9 and kind == "AnimationGroup" then return H.makeAnimGroup(frames, parent) end
    local outer = frames.building -- an intrinsic type (ItemButton) makes its own children here, and the frame around them is still being built
    frames.building = true
    local f
    local create = rawget(_G, "CreateFrame")
    if not XML_REGIONS[tostring(kind):lower()] and type(create) == "function" then
        local ok, made = pcall(create, kind, name, parent, template)
        f = ok and made or nil
    end
    f = f or stubFrame(frames, template, name, kind, parent)
    if frames.recorded10 then frames.built10[f] = true end
    frames.building = outer or false
    return f
end
-- Level 9 (#405): the attributes a virtual template sets on its root (parentKey, parentArray, hidden, setAllPoints) reach each
-- instance that inherits it and does not set them itself. Blizzard's UI.xsd lists them as attributes of every frame element, and
-- an inherited template's attributes apply to the frame built from it (Blizzard_SharedXML uses parentKey/parentArray on
-- templates, such as ScrollBar and Layouts-style containers). Each template's own value beats the ones it inherits, and a later
-- name in an inherits list beats an earlier one.
do
local EMPTY_ROOT = {}
local function takeRootAttrs(frames, out, seen, name, depth)
    if depth > 20 or seen[name] then return end
    seen[name] = true
    local def = frames.addonTemplates[name] or (frames.templates8 and frames.templates8[name])
    if not def then return end
    if def.inherits then
        local list = H.splitInherits(def.inherits)
        if list then
            for i = 1, #list do takeRootAttrs(frames, out, seen, list[i], depth + 1) end
        end
    end
    if def.parentKey then out.parentKey = def.parentKey end
    if def.parentArray then out.parentArray = def.parentArray end
    if def.hiddenSet then out.hidden = def.hidden end
    if def.setAllPoints ~= nil then out.setAllPoints = def.setAllPoints end
end
function H.rootAttrs(frames, templates)
    if not templates or templates == "" then return EMPTY_ROOT end
    local list = H.splitInherits(templates)
    if not list then return EMPTY_ROOT end
    local out, seen = {}, {}
    for i = 1, #list do takeRootAttrs(frames, out, seen, list[i], 0) end
    return out
end
end
-- The frame's own attributes (own may be nil) over the inherited ones, applied to the frame and to its parent.
function H.applyRoot(frames, f, parent, own, templates)
    local inh = H.rootAttrs(frames, templates)
    local key = (own and own.parentKey) or inh.parentKey
    local array = (own and own.parentArray) or inh.parentArray
    local hidden, all = inh.hidden, inh.setAllPoints
    if own then
        if own.hiddenSet then hidden = own.hidden end
        if own.setAllPoints ~= nil then all = own.setAllPoints end
    end
    if hidden then f.shown = false end
    if all then local fn = f.SetAllPoints; if type(fn) == "function" then pcall(fn, f) end end
    if type(parent) == "table" then
        if key then
            local previous = W[rawget(parent, key)]
            if previous and previous.censusPlaceholder then previous.parent = nil end
            rawset(parent, key, f)
        end
        if array then
            local arr = rawget(parent, array)
            if not arr then arr = {}; rawset(parent, array, arr) end
            arr[#arr + 1] = f
        end
    end
end
-- Level 9 (fix/final-regress): the <Size> and <Anchors> of a frame's XML, the inherited templates' first. The game sets them before
-- OnLoad, so a frame an addon reads in its own OnLoad or later (GetRect, GetPoint) has its place (Blizzard UI.xsd FrameType: Size,
-- Anchors; an anchor's relativeTo names a global frame, relativeKey is "$parent" or "$parent.key"; $parent is the parent's name). An
-- anchor to a frame that does not exist is left out, as the game rejects it.
function H.xmlLayout(frames, f, def, parent, depth)
    depth = depth or 0
    if depth > 20 then return end
    if def.inherits then
        local list = H.splitInherits(def.inherits)
        if list then
            local addonT = frames.addonTemplates
            for i = 1, #list do
                local t = addonT[list[i]]
                if t then H.xmlLayout(frames, f, t, parent, depth + 1) end
            end
        end
    end
    if depth == 0 then H.xmlSize(f, def) end
    local anchors = def.anchors
    if not anchors or not anchors[1] then return end
    local pname = type(parent) == "table" and H.widgetName(parent) or nil
    local setPoint = f.SetPoint
    if type(setPoint) ~= "function" then return end
    for i = 1, #anchors do
        local a = anchors[i]
        local rel
        if a.relativeTo then
            local nm = a.relativeTo
            if nm:find("$", 1, true) then nm = nm:gsub("%$[pP]arent", pname or "") end
            rel = rawget(_G, nm)
        elseif a.relativeKey then
            local keys = a._relKeys
            if keys == nil then
                local rest = a.relativeKey:match("^%$[pP]arent(.*)$")
                if rest == nil then
                    keys = false
                else
                    keys = {}
                    for k in rest:gmatch("%.([^.]+)") do keys[#keys + 1] = k end
                end
                a._relKeys = keys
            end
            if keys == false then
                rel = nil
            else
                rel = parent
                for j = 1, #keys do
                    rel = type(rel) == "table" and rawget(rel, keys[j]) or nil
                end
            end
        else rel = parent end
        if type(rel) == "table" and a.point then
            pcall(setPoint, f, a.point, rel, a.relativePoint or a.point, a.x, a.y)
        end
    end
end
-- One child of a template or an XML frame: made with its own templates, then its inline definition.
function H.xmlChild(frames, parent, c, onLoads)
    local pname = H.widgetName(parent)
    local name = c.name and (pname and c.name:gsub("%$[pP]arent", pname) or (not c.name:find("$", 1, true) and c.name)) or nil
    if frames.l9 and c.name and not pname then name = H.expandParent((c.name:gsub("%$Parent", "$parent")), parent) end
    local child
    if frames.l9 and rawget(parent, "CreateAnimation") and rawget(parent, "GetAnimations") then
        child = parent:CreateAnimation(c.type, name)
        if c.duration then child:SetDuration(c.duration) end
        if c.startDelay then child:SetStartDelay(c.startDelay) end
        if c.endDelay then child:SetEndDelay(c.endDelay) end
        if c.order then child:SetOrder(c.order) end
    else
        child = xmlMake(frames, c.inherits, name, c.type, parent)
        if c.looping and child.SetLooping then child:SetLooping(c.looping) end -- <AnimationGroup looping="REPEAT">
    end
    -- An intrinsic type (EventButton) comes before the template's own: its mixin and OnLoad_Intrinsic, then the child's (#157).
    if frames.l9 and c.intrinsicType and frames.templates8 and frames.templates8[c.intrinsicType] and frames.templates8[c.intrinsicType].intrinsic then
        H.applyTemplates(frames, child, c.intrinsicType, onLoads)
    end
    if c.inherits then H.applyTemplates(frames, child, c.inherits, onLoads) end
    H.applyInlineDef(frames, child, c, onLoads)
    if frames.l9 then H.xmlLayout(frames, child, c, parent) end
    H.xmlLook(frames, child, c)
    if frames.l9 and c.drawLayer then child:SetDrawLayer(c.drawLayer) end
    if c.art then
        if c.art.file then child:SetTexture(c.art.file) end
        if c.art.uv then child:SetTexCoord(unpack(c.art.uv)) end
        if c.art.alpha then child:SetAlpha(c.art.alpha) end
        if c.atlas then
            child:SetAtlas(c.atlas, c.art.useAtlasSize)
        end
    elseif frames.l9 and c.atlas then child:SetAtlas(c.atlas) end
    if frames.l9 and c.part and H.state9.setPart then H.state9.setPart(parent, c.part, child) end -- a button's own texture part, under no key
    if c.text and c.type == "FontString" then child.text = rawget(_G, c.text) or c.text end
    if frames.l9 then
        ws(child).xmlTemplateChild = true
        H.applyRoot(frames, child, parent, c, c.inherits)
        -- Older census definitions keep the label's key but omit the ButtonText tag.
        local label = c.buttonText or c.visualLabel or (c.buttonText == nil and c.parentKey == "Text") or c.parentKey == "text"
        if c.type == "FontString" and label and parent:IsObjectType("Button") then
            parent:SetFontString(child)
            if frames.st.level10 and c.buttonText and not c.inherits then
                ws(child).buttonFont10 = true
                H.xmlLabelFont(parent)
            end
            if c.visualLabel then
                -- PanelTemplates_TabResize clears the width to read the intrinsic label width.
                local width = child.GetWidth
                rawset(child, "GetWidth", function(self)
                    local w = width(self)
                    return w == 0 and self:GetStringWidth() or w
                end)
            end
        end
        if frames.setupUnitPingIcon and (frames.built10 or c.parentKey == "pingIconFrame") and c.inherits == "UnitPingIconFrameTemplate" then frames.setupUnitPingIcon(child) end
    else
        if c.hidden then child.shown = false end
        if c.parentKey then rawset(parent, c.parentKey, child) end
        if c.parentArray then
            local arr = rawget(parent, c.parentArray) or {}
            arr[#arr + 1] = child
            rawset(parent, c.parentArray, arr)
        end
    end
    if name then rawset(_G, name, child) end
    if c.scrollChild and type(parent.SetScrollChild) == "function" then parent:SetScrollChild(child) end
    return child
end
-- Level 10: a recorded child that the login's own replaced. Neither its name nor a key of its parent leads to it any more, so it leaves the
-- parent, takes no events and is not drawn. A recorded child that no file makes again stays.
function H.dropReplaced(frames, parent)
    local recorded, held = frames.recorded10, nil
    if not recorded then return end
    local function drop(f)
        for _, regions in ipairs({ false, true }) do
            for _, c in ipairs(indexedChildren(frames, f, regions)) do if recorded[c] and not frames.built10[c] then drop(c) end end
        end
        if not REGION_KINDS[tostring(f.kind):lower()] and f.UnregisterAllEvents then f:UnregisterAllEvents() end
    end
    for _, regions in ipairs({ false, true }) do
        for _, c in ipairs(indexedChildren(frames, parent, regions)) do
            local name = H.widgetName(c)
            if recorded[c] and not frames.built10[c] and not (name and rawget(_G, name) == c) then
                if not held then
                    held = {}
                    for _, v in next, parent do
                        held[v] = true
                        if type(v) == "table" and v ~= frames and not rawget(v, "_frames8") then for _, x in next, v do held[x] = true end end
                    end
                end
                if name or not held[c] then
                    drop(c)
                    ws(c).parent = nil
                    rawset(c, "shown", false)
                end
            end
        end
    end
end
-- An addon's XML widget at load time (#374): a virtual one becomes a template; any other is made now, with its parent, its
-- templates and its inline definition, and its OnLoad runs. A Font element makes a font object (CreateFont, #371).
-- onError(message, addon, place), when given, hears an error of an OnLoad, and the others still run, as in the game. Without it the first stops the call.
function H.xmlWidget(def, existing, onError)
    local frames = H.activeFrames
    if not frames then return end
    -- Level 9 (#390): a virtual Font is a named font object too (Blizzard_Fonts_Shared FontStyles.xml: <Font name="..." virtual="true">
    -- makes a global font object; the game's virtual flag only matters to frames). Levels 1-8 make no font of it.
    local font = def.type == "Font" or def.type == "FontFamily"
    if def.virtual and not (font and frames.l9) then
        -- Level 10: the two Era tab templates stay as fake_uisource.lua reads them, with the art sizes that the tab resize needs.
        local known = frames.recorded10 and frames.templates8 and frames.templates8[def.name]
        if def.name and not (known and known.tabLayout) then frames.addonTemplates[def.name] = def end
        return
    end
    if font then
        local mk = rawget(_G, "CreateFont")
        if type(mk) == "function" and def.name then
            local font = mk(def.name)
            local from = def.inherits and rawget(_G, def.inherits)
            if type(font) == "table" and type(from) == "table" and font.CopyFontObject then pcall(font.CopyFontObject, font, from) end
            if type(font) == "table" then H.xmlLook(frames, font, def) end
        end
        return
    end
    local parent = def.parent and rawget(_G, def.parent) or (def.type ~= "GameTooltip" and rawget(_G, "UIParent")) or nil
    local onLoads = newOnLoads()
    local name = def.name and def.name:gsub("%$[pP]arent", parent and H.widgetName(parent) or "") or nil
    local f = existing or xmlMake(frames, def.inherits, name, def.type, parent)
    if name then rawset(_G, name, f) end
    if existing and frames.built10 then -- level 10: the recorded frame becomes the one that Blizzard's file describes, with its built-in type
        frames.built10[f] = true
        if frames.recorded10 then frames.rebuilt10[#frames.rebuilt10 + 1] = f end
        local kind = frames.templates8 and frames.templates8[def.type]
        if kind and kind.intrinsic then H.applyTemplates(frames, f, def.type, onLoads) end
    end
    if def.inherits then H.applyTemplates(frames, f, def.inherits, onLoads) end
    H.applyInlineDef(frames, f, def, onLoads)
    H.xmlLook(frames, f, def)
    if frames.l9 then
        H.xmlLayout(frames, f, def, parent)
        -- #405: the template's attributes too (its parentKey and parentArray name a key of the parent frame; the frame's own win)
        local own = { hidden = def.hidden, hiddenSet = def.hiddenSet, setAllPoints = def.setAllPoints }
        H.applyRoot(frames, f, nil, own, def.inherits)
        if parent then H.applyRoot(frames, f, parent, { parentKey = def.parentKey, parentArray = def.parentArray }, def.inherits) end
    elseif def.hidden then f.shown = false end
    if existing and frames.recorded10 then H.dropReplaced(frames, f) end
    runOnLoads(onLoads, onError or function(err) error(err, 0) end, frames.l9 and frames.templates8 and true or false, onError and frames.errorSite) -- an addon's own OnLoad error is the addon's: it fails the load
    return f
end
-- Compiles the inline handler bodies of an addon's XML definition (and its children) as the game does: function(<handler's
-- arguments>) <body> end, named after the file so the nil-read report and the error lines point at it.
-- The body is read with Lua 5.1's string escapes (tools/lua51_check.lua fixText), as a .lua file is. Each finding and a body that
-- does not compile go to warnings (a list), and that handler is left out, as the game leaves it out with an error.
local lua51, xmlDofile, xmlCompile, xmlSetfenv = nil, dofile, loadstring, setfenv
function H.compileXmlScripts(def, file, warnings, rewrite, scope)
    local scripts = def.scripts
    if scripts and scripts[1] then
        for i = 1, #scripts do
            local s = scripts[i]
            if not warnings and not rewrite and s._bc then
                local chunk = xmlCompile(s._bc, "@" .. file, "b")
                if chunk then
                    if jit then jit.off(chunk, true) end
                    if scope then xmlSetfenv(chunk, scope) end
                    s.compiled = chunk()
                end
            elseif s.body and s.body:match("%S") and not s.method and not s.func then
                lua51 = lua51 or xmlDofile(here .. "/../tools/lua51_check.lua")
                if warnings then
                    for _, m in ipairs(lua51.checkText(s.body, file .. " <" .. tostring(s.handler) .. ">")) do
                        warnings[#warnings + 1] = m
                    end
                end
                local body = lua51.fixText(s.body)
                local code = "return function(" .. (HANDLER_ARGS[s.handler] or "self, ...") .. ") " .. body .. "\nend"
                local chunk, err = xmlCompile(rewrite and rewrite(code, file) or code, "@" .. file) -- rewrite gives only code that compiles
                if chunk and jit then jit.off(chunk, true) end
                if chunk and scope then xmlSetfenv(chunk, scope) end -- the global table that Blizzard's scripts write to (level 10)
                if chunk then s.compiled = chunk()
                elseif warnings then warnings[#warnings + 1] = ("%s: the %s handler does not compile, so it is left out: %s"):format(file, tostring(s.handler), tostring(err)) end
            elseif not s.method and not s.func then s.empty = true end
        end
    end
    local children = def.children
    if children and children[1] then
        for i = 1, #children do H.compileXmlScripts(children[i], file, warnings, rewrite, scope) end
    end
end
function H.precompileXmlScripts(def, file)
    local scripts = def.scripts
    if scripts and scripts[1] and string.dump then
        lua51 = lua51 or xmlDofile(here .. "/../tools/lua51_check.lua")
        for i = 1, #scripts do
            local s = scripts[i]
            if not s._bc and s.body and s.body:match("%S") and not s.method and not s.func then
                local body = lua51.fixText(s.body)
                local code = "return function(" .. (HANDLER_ARGS[s.handler] or "self, ...") .. ") " .. body .. "\nend"
                local chunk = xmlCompile(code, "@" .. file)
                if chunk then s._bc = string.dump(chunk) end
            end
        end
    end
    local children = def.children
    if children and children[1] then
        for i = 1, #children do H.precompileXmlScripts(children[i], file) end
    end
end

-- Offline level 8 (#373): the game data CTProbe's /ctp harvest recorded (ct recordings writes <client>-maps.json and
-- <client>-spells.json): the bundled ones in tools/recordings, then each folder in dirs (an addon's own recordings), a later
-- entry replacing an earlier one. Returns { maps = { [id] = ... }, spells = { [id] = ... } } with number keys, or nil.
-- A file's decoded entries, read once per process (a spells file is over a megabyte). The runner loads this harness afresh for
-- each run, so the cache lives in package.loaded, which outlives it.
local harvestCache = {}
do
    local pkg = rawget(_G, "package")
    if type(pkg) == "table" and type(pkg.loaded) == "table" then
        pkg.loaded["checkthat.harvestCache"] = pkg.loaded["checkthat.harvestCache"] or {}
        harvestCache = pkg.loaded["checkthat.harvestCache"]
    end
end
-- The caches here outlive the run that filled them. A closure that held this harness (H) would keep its whole fake client in memory until
-- the process ends, so they call offBudget of the harness whose budget runs now (owner). With none, there is no budget to pause. The call
-- is written out at each place: a helper would add a call that the script pays for.
-- A cached provider can belong to a different harness instance than the runner. Only the owner of the active debug hook can suspend and
-- restore its budget.
local budgetState = package.loaded["checkthat.budgetState"] or {}
package.loaded["checkthat.budgetState"] = budgetState
-- One spelling per folder, so the harness the runner loads (here is "./tests") and a test's own (here is "tests") share one cache entry.
local function normPath(p) p = tostring(p); while p:sub(1, 2) == "./" and #p > 2 do p = p:sub(3) end; return p end
-- A recording's decoded JSON (a table), read once per process and shared by H.harvestData and H.recordedData; false when the file is
-- missing or holds no JSON object. The decode is the fake client's work, not the addon's: it runs outside the script budget
-- (H.offBudget), since it often starts inside an addon's handler (the first item or spell call). Only a result that cannot change is
-- kept: the JSON object, or a file that is not JSON ("json: ..."). Any other failure (an error raised inside the decode) is not
-- kept, and the second value is true: the next read tries again, and a caller keeps nothing it built from the failure.
local function decodedFile(jns, path)
    local key = "recorded\0" .. path
    if harvestCache[key] == nil then
        local f = hostIo.open(path, "r")
        if not f then harvestCache[key] = false; return false end
        local text = f:read("*a")
        f:close()
        local owner, ok, data, err = budgetState.owner
        if owner then ok, data, err = pcall(owner.offBudget, jns.Json.Decode, text) else ok, data, err = pcall(jns.Json.Decode, text) end
        if ok and type(data) == "table" then harvestCache[key] = data
        elseif ok and data == nil and type(err) == "string" and err:match("^json:") then harvestCache[key] = false
        elseif ok and data ~= nil then harvestCache[key] = false -- JSON that is not an object
        else return false, true end
    end
    return harvestCache[key]
end
-- Whether the JSON text's top-level object has key with an object or a list that is not empty, without decoding it: a scan of the
-- brackets and strings that looks at a key only at depth 1, so the same name inside an entry ("instant" in an item row) is not it.
local function topLevelHas(text, key)
    local depth, pos = 0, 1
    while true do
        local s = text:find('[{}%[%]"]', pos)
        if not s then return false end
        local c = text:byte(s)
        if c == 34 then -- a string: find its end past escapes
            local j = s + 1
            local e
            while true do
                e = text:find('["\\]', j)
                if not e then return false end
                if text:byte(e) == 92 then j = e + 2 else break end
            end
            pos = e + 1
            if depth == 1 and text:sub(s + 1, e - 1) == key then
                local v = text:match("^%s*:%s*()", pos)
                if v then -- a key, not a value: its value is the answer
                    local open = text:sub(v, v)
                    if open ~= "{" and open ~= "[" then return false end
                    return text:match("^%s*([^%s])", v + 1) ~= (open == "{" and "}" or "]")
                end
            end
        else
            depth = depth + ((c == 123 or c == 91) and 1 or -1)
            pos = s + 1
        end
    end
end
H.topLevelHas = topLevelHas
-- Whether a recording's top-level object key holds at least one entry, read without decoding the file when it is not decoded yet.
-- Kept once per process.
local function fileHas(path, key)
    local data = harvestCache["recorded\0" .. path]
    if data ~= nil then return type(data) == "table" and type(data[key]) == "table" and next(data[key]) ~= nil end
    local pk = "has\0" .. key .. "\0" .. path
    if harvestCache[pk] == nil then
        local found = false
        local f = hostIo.open(path, "r")
        if f then found = topLevelHas(f:read("*a"), key); f:close() end
        harvestCache[pk] = found
    end
    return harvestCache[pk]
end
-- Keys of a data table built on their first read (builders: key -> function returning the value), and how to tell without building one
-- whether it holds entries (has: key -> function). H.dataHas reads it. Lives in package.loaded alongside harvestCache so a second
-- load of tests/harness.lua in the same process still sees the lazy probes for cached tables (#473).
local lazyHas = setmetatable({}, { __mode = "k" })
do
    local pkg = rawget(_G, "package")
    if type(pkg) == "table" and type(pkg.loaded) == "table" then
        pkg.loaded["checkthat.lazyHas"] = pkg.loaded["checkthat.lazyHas"] or setmetatable({}, { __mode = "k" })
        lazyHas = pkg.loaded["checkthat.lazyHas"]
    end
end
local function lazyKeys(t, builders, has)
    lazyHas[t] = has
    -- A builder runs outside the script budget (it decodes the big recordings, often inside an addon's handler). It is kept until it
    -- builds a whole value: one that returns a second value true (a file it reads failed to decode) answers this read and builds again
    -- on the next.
    return setmetatable(t, { __index = function(self, k)
        local build = builders[k]
        if not build then return nil end
        local owner, v, partial = budgetState.owner
        if owner then v, partial = owner.offBudget(build) else v, partial = build() end
        if partial then return v end
        builders[k] = nil
        rawset(self, k, v)
        return v
    end })
end
-- Whether data[key] (a table H.harvestData or H.recordedData returned) holds an entry, without building a key that is not built yet.
function H.dataHas(data, key)
    if type(data) ~= "table" then return false end
    local has = rawget(data, key) == nil and lazyHas[data] and lazyHas[data][key]
    if has then return has() and true or false end
    local v = data[key]
    return type(v) == "table" and next(v) ~= nil
end
local function staticSnapshotPath()
    local strict = hostPackage.loaded["checkthat.staticSnapshot"]
    return strict or hostPackage.loaded["checkthat.bundledSnapshot"], strict ~= nil
end
local function staticSourceKey(build, fixture)
    if not build then return "" end
    local path, strict = staticSnapshotPath()
    return "\0" .. (strict and "static" or "bundled") .. "\0" .. (path or "") .. "\0" .. (fixture or "")
end
-- Keep only the observations used by static providers from the larger probe bundle.
-- from: only the item rows of the complete reading of that older build.
local function recordedGaps(jns, client, build, fixture, from)
    if not build then return end
    local path, strict = staticSnapshotPath()
    local cacheKey = "recordedGaps\0" .. (path or "") .. "\0" .. (fixture or "")
    if not harvestCache[cacheKey] then
        local f = hostIo.open(path or here .. "/../tools/clients/measured-gaps.json", "rb")
        if path then assert(f, "missing static snapshot") end
        if not f then return end
        local text = f:read("*a")
        f:close()
        local captures = {}
        local clients = assert(jns.Json.Decode(text)).clients
        for name, data in pairs(clients) do
            local function fromBuild(row, source)
                return (row.sourceBuild or data.build) == source
            end
            local builds = { data.build }
            if fixture and fixture ~= data.build then builds = { fixture, data.build } end
            local capture = { build = data.build, specs = {}, trees = {}, availability = {} }
            -- Select the build before checking uniqueness. Never merge item fields across builds.
            local byBuild = {}
            for _, row in pairs(data.gaps.I6 or {}) do
                local source = row.sourceBuild or data.build
                -- false marks ambiguous builds, including three or more captures.
                byBuild[source] = byBuild[source] == nil and row or false
            end
            local items = byBuild[data.build]
            if items == nil and fixture then items = byBuild[fixture] end
            if items and type(items.v) == "table" and items.v.complete == true then
                capture.items = items.v.items
            end
            capture.itemBuilds = byBuild
            local trait = { nodes = {}, hashes = {} }
            -- Historical fixtures can fill holes. Current rows take precedence at each provider key.
            for _, source in ipairs(builds) do
                local trees = {}
                for key, row in pairs(data.gaps.S3 or {}) do
                    local reading = row.v
                    if type(reading) == "table" and type(reading.specs) == "table" and fromBuild(row, source) then
                        capture.specs = reading.specs
                        local classID = reading.classID
                        if type(classID) == "number" and type(reading.tabs) == "table" then
                            local first = not trees[classID]
                            trees[classID] = true
                            capture.trees[classID] = #reading.tabs > 0 and reading.tabs or nil
                            if first then capture.availability[classID] = nil end
                            local s5 = data.gaps.S5 and data.gaps.S5[key]
                            if s5 and type(s5.v) == "table" and fromBuild(s5, source) then
                                capture.availability[classID] = s5.v
                            end
                        end
                    end
                end
                if name == "forever" then
                    -- S4 records ordered node IDs. S13 records tree hashes independently of any loadout.
                    for _, row in pairs(data.gaps.S4 or {}) do
                        if type(row.v) == "table" and fromBuild(row, source) then
                            for _, tree in ipairs(row.v.trees or {}) do
                                local result = tree.nodeList
                                local nodes = result and result.n == 1 and result.v and result.v[1]
                                if type(tree.treeID) == "number" and type(nodes) == "table" and #nodes == tree.nodeCount then
                                    trait.nodes[tree.treeID] = nodes
                                end
                            end
                        end
                    end
                    for _, row in pairs(data.gaps.S13 or {}) do
                        if type(row.v) == "table" and fromBuild(row, source) then
                            for _, hash in ipairs(row.v.hashes or {}) do
                                if hash.ok and type(hash.treeID) == "number" and type(hash.v) == "table" and #hash.v == 16 then
                                    trait.hashes[hash.treeID] = hash.v
                                end
                            end
                        end
                    end
                end
            end
            if next(trait.nodes) or next(trait.hashes) then capture.trait = trait end
            captures[name] = capture
        end
        harvestCache[cacheKey] = captures
    end
    local capture = harvestCache[cacheKey][client]
    if from then
        local row = capture and capture.itemBuilds[from]
        return row and type(row.v) == "table" and row.v.complete == true and row.v.items or nil
    end
    if strict then
        assert(capture and capture.build == build, "wrong static snapshot")
    end
    if capture and capture.build == build then return capture end
    -- Historical static round trips only. A candidate or explicit snapshot must match the client.
    if fixture == "1.60.1.71309" and not strict and client == "forever" and (build == "1.60.1.71542" or build == "1.60.1.71619")
            and capture and capture.build == "1.60.1.71427" then return capture end
end
-- The published item table of the census build (tools/published_items.py, #1208): what no reading has. Returns nil for another build, else a
-- function that answers the description of an item and whether the older reading of its fields still holds.
local function publishedItems(jns, client, build)
    local data = build and decodedFile(jns, normPath(here .. "/../tools/clients/published-items.json"))
    local own = data and data.clients and data.clients[client]
    if not own or own.build ~= build then return end
    local function set(text)
        local first, last = {}, {}
        for a, b in (text or ""):gmatch("(%d+)%-?(%d*)") do first[#first + 1], last[#last + 1] = tonumber(a), tonumber(b) or tonumber(a) end
        return function(id)
            local low, high = 1, #first
            while low <= high do
                local mid = math.floor((low + high) / 2)
                if id < first[mid] then high = mid - 1 elseif id > last[mid] then low = mid + 1 else return true end
            end
            return false
        end
    end
    local none, holds = set(own.none), set(own.reading and own.reading.holds)
    return function(id) return own.text[tostring(id)] or none(id) and "" or nil, holds(id) end, own.reading and own.reading.build
end
-- Cast time (milliseconds), least and greatest range of a spell from the published tables of the census build (tools/published_spells.py, #1220).
-- 0, 0, 0 for a spell without them. Nothing for another build.
function H.publishedSpell(client, build, id)
    local key = "publishedSpells\0" .. client
    local own = harvestCache[key]
    if own == nil then
        local jns, chunk = {}, loadfile(here .. "/../CheckThat/Model/Json.lua")
        if chunk then chunk("CheckThat", jns, "snapshot") end
        local data, again
        if chunk then data, again = decodedFile(jns, normPath(here .. "/../tools/clients/published-spells.json")) end
        if again then return end -- a failure that can pass: the next call reads the file
        local raw = data and data.clients and data.clients[client]
        own = raw and { build = raw.build, facts = {} } or false
        for fact, steps in pairs(raw and raw.spells or {}) do
            local cast, least, greatest = fact:match("^(%S+) (%S+) (%S+)$")
            local row, last = { tonumber(cast), tonumber(least), tonumber(greatest) }, 0
            for step in steps:gmatch("%d+") do last = last + tonumber(step); own.facts[last] = row end
        end
        harvestCache[key] = own
    end
    if not own or own.build ~= build then return end
    local row = own.facts[id]
    if row then return row[1], row[2], row[3] end
    return 0, 0, 0
end
function H.harvestData(client, dirs, build)
    if package.loaded["checkthat.recordedBundled"] == false then build = nil end
    local jns = {}
    local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
    if not chunk then return nil end
    chunk("CheckThat", jns, "snapshot")
    local folders = { normPath(here .. "/../tools/recordings") }
    for _, d in ipairs(dirs or {}) do folders[#folders + 1] = normPath(d) end
    local mergedKey = client .. "\0" .. (build or "") .. "\0" .. table.concat(folders, "\0")
    local fixture = hostPackage.loaded["checkthat.historicalFixture"]
    local sourceKey = staticSourceKey(build, fixture)
    mergedKey = mergedKey .. sourceKey
    if harvestCache[mergedKey] ~= nil then return harvestCache[mergedKey] or nil end
    local out, any = { maps = {}, spells = {} }, false
    -- Level 9 (feat/bar-capi): item records. The calls the bundled recordings hold (C_Item.GetItemInfo, GetItemInfo, ...Instant) first, then
    -- each folder's <client>-items.json ({ items = { [id] = { returns = {...}, n =, nils = {...} } or { instant = {...} } } }), a later one replacing.
    local function itemRecord(e)
        local list = e.returns or e.info
        if type(list) ~= "table" then
            if type(e.instant) == "table" then return { instant = e.instant, name = e.name } end
            -- a named-field row: CTProbe v15 (name, quality, level, equipLoc, icon, classID, subClassID) and v17, which adds nReturns, nilReturns,
            -- family, stats, spellName, spellID, usable, noMana, set and isKeystone; every field is kept (tests/fake_recorded.lua reads them)
            if type(e.name) == "string" then local r = {}; for k, v in pairs(e) do r[k] = v end; return r end
            return nil
        end
        local info = { n = tonumber(e.n) or #list }
        for i = 1, info.n do info[i] = list[i] end
        for _, i in ipairs(e.nils or {}) do info[i] = nil end -- the recording keeps a placeholder where the game answered nil
        return { info = info, name = info[1], link = info[2], quality = info[3], icon = info[10], sellPrice = info[11] }
    end
    local bundled = {} -- the item calls of the bundled <client>.json (a small file, read now)
    for _, d in ipairs({ folders[1] }) do
        local path = d .. "/" .. client .. ".json"
        local entries = harvestCache[path]
        if entries == nil then
            entries = false
            local f = io.open(path, "r")
            if f then
                local data = jns.Json.Decode(f:read("*a")); f:close()
                entries = {}
                for _, call in pairs(type(data) == "table" and data.calls or {}) do
                    local api = type(call) == "table" and call.api
                    local id = type(call.args) == "table" and tonumber(call.args[1])
                    if id and (api == "C_Item.GetItemInfo" or api == "GetItemInfo") then entries[id] = itemRecord(call) end
                end
            end
            harvestCache[path] = entries
        end
        for id, v in pairs(entries or {}) do if v then bundled[id] = v end end
    end
    -- The items files are over 5 MB each: out.items is built on its first read (perf/surface-cache), so a run that asks for no item decodes none.
    local function buildItems()
        local items, partial = {}, false
        for id, v in pairs(bundled) do items[id] = v end
        for _, d in ipairs(folders) do
            local path = d .. "/" .. client .. "-items.json"
            local pin = d == folders[1] and build
            local key = pin and (path .. "\0" .. pin) or path
            if pin then key = key .. sourceKey end
            local entries = harvestCache[key]
            if entries == nil then
                entries = false
                local data, failed = decodedFile(jns, path)
                if failed then partial = true
                elseif data then
                    entries = {}
                    local capture = recordedGaps(jns, client, pin, fixture)
                    local fields = capture and capture.items
                    -- A frozen replay (a historical fixture or an explicit snapshot) sees only its own data.
                    local published, from
                    if not fixture and not select(2, staticSnapshotPath()) then published, from = publishedItems(jns, client, pin) end
                    local older = published and from and not fields and recordedGaps(jns, client, pin, nil, from)
                    for k, v in pairs(type(data.items) == "table" and data.items or {}) do
                        local id = tonumber(k)
                        local rec = id and type(v) == "table" and itemRecord(v)
                        local description, holds
                        if rec and published then description, holds = published(id) end
                        if rec and rec.itemDescription == nil then rec.itemDescription = description end
                        if rec and holds and older and older[k] then -- an older reading fills only what this build's record lacks
                            local x = assert(jns.Json.Decode(older[k]))
                            for field, value in pairs({ minLevel = x.l, maxStack = x.s, sellPrice = x.p, bindType = x.b, expansionID = x.x, setID = x.t,
                                isCraftingReagent = x.r == 1 }) do
                                if rec[field] == nil then rec[field] = value end
                            end
                        end
                        if rec and fields and fields[k] then
                            local x = assert(jns.Json.Decode(fields[k]))
                            rec.minLevel, rec.maxStack, rec.sellPrice = x.l, x.s, x.p
                            rec.bindType, rec.expansionID, rec.setID = x.b, x.x, x.t
                            if x.r == 0 or x.r == 1 then rec.isCraftingReagent = x.r == 1 end
                        end
                        if rec then entries[id] = rec end
                    end
                end
                if not failed then harvestCache[key] = entries end
            end
            -- A later row replaces an earlier one field by field: a named-field row (v15, v17) keeps the full return list (info) a recorded call gave.
            for id, v in pairs(entries or {}) do
                local old = items[id]
                if old and old ~= v then local m = {}; for k, x in pairs(old) do m[k] = x end; for k, x in pairs(v) do m[k] = x end; v = m end
                items[id] = v
            end
        end
        return items, partial
    end
    for _, d in ipairs(folders) do
        for _, kind in ipairs({ "maps", "spells" }) do
            local path = d .. "/" .. client .. "-" .. kind .. ".json"
            local entries = harvestCache[path]
            if entries == nil then
                entries = false
                local f = io.open(path, "r")
                if f then
                    local data = jns.Json.Decode(f:read("*a")); f:close()
                    entries = {}
                    for k, v in pairs(type(data) == "table" and data[kind] or {}) do
                        local id = tonumber(k)
                        if id then entries[id] = v end
                    end
                end
                harvestCache[path] = entries
            end
            for id, v in pairs(entries or {}) do out[kind][id] = v; any = true end
        end
    end
    if next(bundled) then any = true end
    local itemFiles = {}
    for _, d in ipairs(folders) do itemFiles[#itemFiles + 1] = d .. "/" .. client .. "-items.json" end
    if not any then -- whether any item file adds an item decides nil, as before: read them now (a client with no maps, spells or bundled items)
        for _, p in ipairs(itemFiles) do
            local f = io.open(p, "r")
            if f then f:close(); out.items = H.offBudget(buildItems); any = next(out.items) ~= nil; break end
        end
    end
    if rawget(out, "items") == nil then
        lazyKeys(out, { items = buildItems }, { items = function()
            if next(bundled) then return true end
            for _, p in ipairs(itemFiles) do if fileHas(p, "items") then return true end end
            return false
        end })
    end
    harvestCache[mergedKey] = any and out or false -- shared by every load of this process: the answers only read it
    return any and out or nil
end

-- Level 9 (feat/bar-capi): the client's event names (tools/events/<client>.json, "events"), read once. nil when there is no file.
function H.eventList(client)
    local cache = package.loaded["checkthat.eventList"]
    if not cache then cache = {}; package.loaded["checkthat.eventList"] = cache end
    if cache[client] == nil then
        cache[client] = false
        local jns = {}
        local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
        local f = chunk and io.open(here .. "/../tools/events/" .. client .. ".json", "r")
        if f then
            chunk("CheckThat", jns, "snapshot")
            local data = jns.Json.Decode(f:read("*a")); f:close()
            if type(data) == "table" and type(data.events) == "table" then cache[client] = data.events end
        end
    end
    return cache[client] or nil
end

-- Level 9 (feat/l9-v17-consumers): the static game data CTProbe v17 recorded beyond maps, spells and items (ct recordings writes
-- <client>-atlases.json, -spellflags.json, -traits.json, -itemclasses.json and -widgets.json; the items file has "instant" rows, the spellflags file
-- "schoolStrings"). The bundled files in tools/recordings, then each folder in dirs, a later entry replacing an earlier one. Returns
-- { atlases = { [name] = {...} }, spellflags = { [id] = {...} }, schoolStrings = { [school] = text }, traits = { tabs, specs, entries, definitions },
-- itemclasses = { [id] = { name, sub } }, instant = { [id] = { n, v } }, widgets = { section = ... } }, or nil when no file exists. Read once per process.
function H.recordedData(client, dirs, build)
    local jns = {}
    local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
    if not chunk then return nil end
    chunk("CheckThat", jns, "snapshot")
    -- A test sets package.loaded["checkthat.recordedBundled"] = false to leave the committed recordings out and read its fixtures only.
    local folders = package.loaded["checkthat.recordedBundled"] == false and {} or { normPath(here .. "/../tools/recordings") }
    for _, d in ipairs(dirs or {}) do folders[#folders + 1] = normPath(d) end
    if package.loaded["checkthat.recordedBundled"] == false then build = nil end
    local mergedKey = "recorded\0" .. client .. "\0" .. (build or "") .. "\0" .. table.concat(folders, "\0")
    local fixture = hostPackage.loaded["checkthat.historicalFixture"]
    local sourceKey = staticSourceKey(build, fixture)
    mergedKey = mergedKey .. sourceKey
    if harvestCache[mergedKey] ~= nil then return harvestCache[mergedKey] or nil end
    local out, any = { atlases = {}, traits = {}, itemclasses = {}, widgets = {} }, false
    local capture = recordedGaps(jns, client, build, fixture)
    if capture and next(capture.specs) then out.talentCalibration = capture; any = true end
    if capture and capture.trait then
        local nodes = {}
        for id, list in pairs(capture.trait.nodes) do nodes[id] = list end
        out.traitCalibration = { nodes = nodes, hashes = capture.trait.hashes }
        any = true
    end
    local function read(path) return decodedFile(jns, path) end
    local function merge(into, from, numeric)
        for k, v in pairs(type(from) == "table" and from or {}) do
            local key = numeric and tonumber(k) or k
            if key ~= nil then into[key] = v; any = true end
        end
    end
    for i, d in ipairs(folders) do
        local pre = d .. "/" .. client .. "-"
        local a = read(pre .. "atlases.json"); if a then merge(out.atlases, a.atlases) end
        local t = read(pre .. "traits.json")
        if t and type(t.traits) == "table" then
            if i > 1 and ((type(t.traits.tabs) == "table" and next(t.traits.tabs))
                or (type(t.traits.specs) == "table" and next(t.traits.specs))) then
                out.talentCalibration = nil
            end
            if i > 1 and out.traitCalibration and type(t.traits.specs) == "table" then
                for _, spec in pairs(t.traits.specs) do
                    if type(spec) == "table" and spec.treeID and type(spec.nodes) == "table" then
                        out.traitCalibration.nodes[spec.treeID] = nil
                    end
                end
            end
            for _, part in ipairs({ "tabs", "specs", "entries", "definitions" }) do
                out.traits[part] = out.traits[part] or {}
                merge(out.traits[part], t.traits[part], true)
            end
        end
        local c = read(pre .. "itemclasses.json"); if c then merge(out.itemclasses, c.itemclasses, true) end
        local w = read(pre .. "widgets.json"); if w and type(w.widgets) == "table" then merge(out.widgets, w.widgets) end
    end
    -- The spell flags and items files are over 5 MB each: spellflags, schoolStrings and instant are built on their first read (perf/surface-cache).
    local function lazy(file, key)
        return function()
            local into, partial = {}, false
            for _, d in ipairs(folders) do
                local data, failed = read(d .. "/" .. client .. "-" .. file)
                if failed then partial = true elseif data then merge(into, data[key], true) end
            end
            return into, partial
        end
    end
    local lazyFiles = { spellflags = "spellflags.json", schoolStrings = "spellflags.json", instant = "items.json" }
    local builders, has = {}, {}
    for key, file in pairs(lazyFiles) do
        builders[key] = lazy(file, key)
        has[key] = function()
            for _, d in ipairs(folders) do if fileHas(d .. "/" .. client .. "-" .. file, key) then return true end end
            return false
        end
    end
    lazyKeys(out, builders, has)
    if not any then -- whether these files add an entry decides nil, as before: build them now (no atlases, traits, item classes or widgets)
        for _, key in ipairs({ "spellflags", "schoolStrings", "instant" }) do if next(out[key]) then any = true end end
    end
    harvestCache[mergedKey] = any and out or false
    return any and out or nil
end

-- Level 9 (#385): the documented return types of the client's functions (tools/clients/function-returns.json), read once.
function H.functionReturns(client, build)
    local cache = package.loaded["checkthat.functionReturns"]
    if not cache then
        cache = {}
        local jns = {}
        local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
        local f = io.open(here .. "/../tools/clients/function-returns.json", "r")
        if chunk and f then
            chunk("CheckThat", jns, "snapshot")
            local data = jns.Json.Decode(f:read("*a"))
            cache = type(data) == "table" and data.clients or {}
            package.loaded["checkthat.functionArgs"] = type(data) == "table" and data.args or {} -- optional key: older files have none
            package.loaded["checkthat.functionSources"] = type(data) == "table" and data.source or {}
            package.loaded["checkthat.forbiddenHooks"] = type(data) == "table" and data.forbiddenHooks or {}
            package.loaded["checkthat.functionArrays"] = type(data) == "table" and data.arrays or {} -- optional key (#407)
        end
        if f then f:close() end
        package.loaded["checkthat.functionReturns"] = cache
    end
    local source = (package.loaded["checkthat.functionSources"] or {})[client]
    local version, id = tostring(source):match(" (%d+%.%d+%.%d+) %((%d+)%)$")
    local forbidden
    if version and version .. "." .. id == build then
        forbidden = (package.loaded["checkthat.forbiddenHooks"] or {})[client]
    end
    return cache[client], (package.loaded["checkthat.functionArgs"] or {})[client], (package.loaded["checkthat.functionArrays"] or {})[client], forbidden
end

-- Level 9: the wiki signatures of the globals the documentation lacks (tools/clients/undocumented-returns.json), read once. Returns the
-- entries of one client in the shape of function-returns.json: returns { path = { { type, nilable }, ... } }, args { path = { { name, type } } },
-- and voids { path = true } for a function the wiki lists with no return. A lookup-by-id entry gets an index argument, so it stays a stub.
function H.undocumentedReturns(client)
    local cache = package.loaded["checkthat.undocumentedReturns"]
    if not cache then
        cache = {}
        local jns = {}
        local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
        local f = io.open(here .. "/../tools/clients/undocumented-returns.json", "r")
        if chunk and f then
            chunk("CheckThat", jns, "snapshot")
            local data = jns.Json.Decode(f:read("*a"))
            cache = type(data) == "table" and type(data.clients) == "table" and data.clients or {}
        end
        if f then f:close() end
        package.loaded["checkthat.undocumentedReturns"] = cache
    end
    local out = { returns = {}, args = {}, voids = {} }
    for path, e in pairs(cache[client] or {}) do
        local spec = {}
        for i, r in ipairs(e.returns or {}) do spec[i] = { r[2], r[3] == true } end
        out.returns[path] = spec
        local allNil = true
        for _, r in ipairs(spec) do if not r[2] then allNil = false end end
        local byIndex = e.lookup
        for _, x in ipairs(e.args or {}) do
            local n = tostring(x[1]):lower() -- the rule of looksUp in tests/fake_typed.lua
            if n:sub(-5) == "index" or n == "slot" or n == "line" then byIndex = true end
        end
        if allNil and not byIndex then out.voids[path] = true end -- no return, or nothing that cannot be nil
        local a = {}
        for i, x in ipairs(e.args or {}) do a[i] = { x[1], x[2] } end
        if e.lookup then a[#a + 1] = { "id", "luaIndex" } end
        out.args[path] = a
    end
    return out
end

-- Offline level 8 (#370, #371): installs tests/fake_defaults.lua and tests/fake_blizzard.lua. A def goes in only where the client has
-- the name and level 7 left a stub that answers nothing (st.generated); a table def fills the members of the client's table.
-- env: see tests/fake_defaults.lua. Returns the names installed.
-- The local Blizzard UI source for a client (#157): given (a folder, or false for none), else CT_UI_SOURCE_ERA / CT_UI_SOURCE_FOREVER from
-- .ct.env (tools/ct.py puts them in the environment). Unset: nil, and the hand ports stay the answer.
function H.uiSourceDir(client, given)
    if given == false then return nil end
    if type(given) == "string" and given ~= "" then return given end
    -- A test file (luajit tests/test_x.lua) gives the same results whatever the tester's .ct.env sets: only a run that names a folder reads one.
    local script = type(arg) == "table" and arg[0] or ""
    if script:match("[/\\]?test_[%w_]*%.lua$") and os.getenv("CT_UI_SOURCE_ALLOW_TESTS") ~= "1" then return nil end
    local v = os.getenv(client == "era" and "CT_UI_SOURCE_ERA" or client == "forever" and "CT_UI_SOURCE_FOREVER" or "CT_UI_SOURCE_NONE")
    return v and v ~= "" and v or nil
end

-- Use the inventory's reviewed provider for each build. A different provider can simulate an outcome.
local function requestProviders(client)
    local cache = package.loaded["checkthat.requestProviders"]
    if not cache then
        local ns = {}
        assert(loadfile(here .. "/../CheckThat/Model/Json.lua"))("CheckThat", ns, "snapshot")
        local f = assert(io.open(here .. "/../tools/model-scopes.json", "r"))
        local data = f:read("*a")
        f:close()
        cache = { era = {}, forever = {} }
        for _, row in ipairs(assert(ns.Json.Decode(data))) do
            if row[4] == "request-only" then
                for target, providers in pairs(cache) do
                    if row[1] == "both" or row[1] == target then
                        for path in row[5]:gmatch("%S+") do providers[path] = row[2] end
                    end
                end
            end
        end
        package.loaded["checkthat.requestProviders"] = cache
    end
    return cache[client]
end

-- A test can retain addon tables across a reload. Remove only guards installed
-- since its snapshot, without keeping any of those tables alive.
local frozenPlain, freezeSerial = setmetatable({}, { __mode = "k" }), 0
local freezeGuard = { __newindex = function() error("cannot modify a frozen table", 2) end }
local function guardPlain(t)
    freezeSerial = freezeSerial + 1
    frozenPlain[t] = freezeSerial
    debug.setmetatable(t, freezeGuard)
end

function H.level8(st, env)
    local chunkCache = package.loaded["checkthat.chunkCache"]
    if not chunkCache then chunkCache = {}; package.loaded["checkthat.chunkCache"] = chunkCache end
    local function cachedLoadfile(path)
        local c = chunkCache[path]
        if c ~= nil then return c or nil end
        local fn, err = loadfile(path)
        if fn then chunkCache[path] = fn; return fn end
        return nil, err
    end
    env.guardPlain, env.freezeGuard = guardPlain, freezeGuard
    local requests = env.level9 and requestProviders(env.client)
    env.chatLine = chatLine
    env.isRegion = function(o)
        return W[o] ~= nil and type(rawget(o, "kind")) == "string" and REAL8.IsObjectType(o, "Region")
    end
    local installed = {}
    st.installedFrom = {} -- path -> the file that installed it, or "census" (the coverage report, #394)
    for _, p in ipairs(env.claimed or {}) do st.installedFrom[p] = "addons" end -- level 7's answers: no typed default replaces them
    local function put(path, value, from)
        local ns, member = path:match("^([^%.]+)%.(.+)$")
        if ns then
            local t = rawget(_G, ns)
            if type(t) == "table" and st.generated[path] then
                rawset(t, member, value)
                installed[#installed + 1] = path
                st.installedFrom[path] = from
                -- The global tooltip copied its mixins during applySurface, before the models existed.
                if env.level9 and ns:find("Mixin$") then
                    local tip = rawget(_G, "GameTooltip")
                    local bar = tip and rawget(tip, "StatusBar")
                    if tip and rawget(tip, member) == st.generated[path] then rawset(tip, member, value) end
                    if bar and rawget(bar, member) == st.generated[path] then rawset(bar, member, value) end
                end
            end
        elseif type(value) == "table" and type(rawget(_G, path)) == "table" then
            local t = rawget(_G, path)
            for k, v in pairs(value) do
                if t[k] == nil or st.generated[path .. "." .. k] then rawset(t, k, v); st.installedFrom[path .. "." .. k] = from end
            end
            installed[#installed + 1] = path; st.installedFrom[path] = from
        elseif st.generated[path] then
            rawset(_G, path, value); installed[#installed + 1] = path; st.installedFrom[path] = from
        end
    end
    -- Tables Blizzard's frames make in their OnLoad, which the census reads as frames' keys only (Blizzard_MapCanvas
    -- MapCanvasMixin:OnLoad sets pinPools; AddonCompartment.lua sets registeredAddons).
    local onLoadTables = { ["WorldMapFrame.pinPools"] = {}, ["AddonCompartmentFrame.registeredAddons"] = {} }
    -- Level 9 (fix/l9-idle2): WorldMapMixin:OnLoad sets self.questLogWidth = 333 (Blizzard_WorldMap/Blizzard_WorldMap.lua:106, forever
    -- 1.60.1; classic_era 1.15.9 has no such field). Leatrix_Maps adds it to a width when the quest log is shown.
    if st.level9 and env.client == "forever" then onLoadTables["WorldMapFrame.questLogWidth"] = 333 end
    -- WorldMapMixin:OnLoad also sets self.overlayFrames = {} (Blizzard_WorldMap.lua:450; the Cata and Wrath files of classic_era too).
    if st.level9 and env.client == "forever" then onLoadTables["WorldMapFrame.overlayFrames"] = {} end -- measured (gap W22): Era reads nil
    local onLoadPaths = {}
    for path in pairs(onLoadTables) do onLoadPaths[#onLoadPaths + 1] = path end
    table.sort(onLoadPaths) -- a first read makes the frame, and the preview numbers frames in the order they are made
    for _, path in ipairs(onLoadPaths) do
        local make = onLoadTables[path]
        local fname, key = path:match("^([^%.]+)%.(.+)$")
        if st.surface and st.surface.game and st.surface.game.frames and st.surface.game.frames[fname] then
            local f = _G[fname] -- made on first read
            if type(f) == "table" and rawget(f, key) == nil then rawset(f, key, make); installed[#installed + 1] = path end
        end
    end
    -- The census's measured answers (#369) win over the picked ones: they go in after the modules below.
    local measured = {}
    for name, rec in pairs(st.surface and st.surface.returns or {}) do -- { n = count, v = { ["1"] = value, ... } } (tools/client_slice.py)
        local vals, n = {}, rec.n or 0
        for k, v in pairs(rec.v or {}) do local i = tonumber(k); if i then vals[i] = v end end
        measured[name] = function() return unpack(vals, 1, n) end
    end
    if st.level9 then
        -- Addon UI loads in game, including before PLAYER_LOGIN and on UI reload.
        put("C_Glue.IsOnGlueScreen", function() return false end, "capi-state")
        put("C_Glue.IsFirstLoadThisSession", function() return not st.reloadingUI end, "capi-state")
    end
    -- SharedXMLBase/Color.lua consumes the palette during the first source pass.
    -- Recover only paired ColorMixin globals and matching text codes. Text codes ignore alpha.
    if st.level9 and st.surface and st.surface.game then
        local game, tags = st.surface.game
        put("C_ColorUtil.GenerateTextColorCode", env.generateTextColorCode)
        function st.uiColor(name)
            local c = (game.fields or {})[name]
            local methods = (game.tables or {})[name]
            if c and methods and methods.GenerateHexColorMarkup == "function" and c.r and c.g and c.b and c.a
                and (game.strings or {})[name.."_CODE"] == ("|c"..env.generateTextColorCode(c)) then
                return c
            end
        end
        put("C_UIColor.GetColors", function()
            if not tags then
                tags = {}
                for name in pairs(game.fields or {}) do
                    if st.uiColor(name) then tags[#tags+1] = name end
                end
                table.sort(tags)
            end
            local rows = {}
            for i, name in ipairs(tags) do
                local c = game.fields[name]
                rows[i] = {baseTag=name, color=HELPERS.CreateColor(c.r,c.g,c.b,c.a)}
            end
            return rows
        end, "census-data")
    end
    -- Level 9 (#157): Blizzard's own Lua for the names still census stubs, from a local source (tests/fake_uisource.lua). Before the hand
    -- ports below: they skip what it installed, so the real definition wins and the hand port stays where there is no source.
    st.bornNext, env.bornNext = H.bornNext, H.bornNext
    if st.level9 and (env.uiSource or env.client == "forever") then
        env.emptyBody = H.emptyBody
        local chunk = cachedLoadfile(here .. "/fake_uisource.lua")
        env.loadfile = cachedLoadfile
        env.compileXmlScripts = H.compileXmlScripts
        local source = chunk and chunk()
        if source and env.client == "forever" then st.moduleValue = source.moduleValue end
        if source and env.uiSource then
            for _, path in ipairs(source.load(st, env.uiSource, env.client, env)) do installed[#installed + 1] = path end
        end
    end
    -- Level 9: a call the fake defaults answer with nothing on purpose reaches the answered-nothing report (st.onDefault, set while a
    -- run records) and is sourced "<file> (nothing)", which the coverage report counts apart.
    env.onDefault = function(path, ...) local on = st.onDefault; if on then return on(path, ...) end end
    env.isAddonSource = function(source)
        local path = gamePath(source):gsub("\\", "/")
        return path:match("^Interface/AddOns/") ~= nil and not path:match("^Interface/AddOns/Blizzard_")
    end
    env.nothingNames = {}
    if H.state9 then H.state9.pointerGet, H.state9.pointerSet = nil, nil end
    local files = { "fake_blizzard.lua", "fake_defaults.lua", "fake_encoding.lua" }
    if env.level9 then files[#files + 1] = "fake_character.lua" end -- level 9: the character state model (answers FROM st.character)
    if env.level9 then files[#files + 1] = "fake_capi.lua"; files[#files + 1] = "fake_capi_state.lua" end -- level 9: the item database, event list, game rules, registries (feat/bar-capi)
    if env.level9 then files[#files + 1] = "fake_final.lua" end -- level 9: state models of the last calls addons make (feat/bar-final)
    if env.level9 then st.server = assert(cachedLoadfile(here .. "/fake_server.lua"))().new(st, env.client == "era" and "era" or "forever", H.eventOrders()) end
    for _, file in ipairs(files) do
        local chunk = cachedLoadfile(here .. "/" .. file)
        if chunk then
            env.loadfile, env.root, env.io = cachedLoadfile, here:match("^(.*)[/\\]tests$") or ".", io
            local defs = chunk()(env)
            local names = {}
            for path in pairs(defs) do names[#names + 1] = path end
            table.sort(names) -- a table before its members
            for _, path in ipairs(names) do
                -- feat/bar-final: a model of fake_final.lua replaces a picked answer of fake_defaults.lua (never a model or a measurement).
                if file == "fake_final.lua" and env.finalOverride and env.finalOverride[path]
                    and (st.installedFrom[path] == "fake_defaults.lua" or st.installedFrom[path] == "fake_defaults.lua (nothing)"
                        or (env.finalOverride[path] == "noop" and st.installedFrom[path] == "fake_blizzard.lua (nothing)")) then
                    local ns, member = path:match("^([^%.]+)%.(.+)$")
                    local holder = ns and rawget(_G, ns) or _G
                    if type(holder) == "table" then rawset(holder, member or path, defs[path]); st.installedFrom[path] = file; installed[#installed + 1] = path end
                end
                local provider = (file == "fake_capi.lua" or file == "fake_capi_state.lua") and env.capiSources and env.capiSources[path]
                    or file == "fake_character.lua" and "character-state"
                    or (file == "fake_defaults.lua" and env.behaviorNames and env.behaviorNames[path]) and "fake_defaults.lua (behavior)"
                    or (file == "fake_defaults.lua" and env.harvestNames and env.harvestNames[path]) and "harvest"
                    or (env.nothingNames[path] ~= nil and env.nothingNames[path] == defs[path]) and file .. " (nothing)" or file
                if requests and requests[path] == provider then
                    local fn = defs[path]
                    defs[path] = function(...)
                        if st.onRequest then st.onRequest(path) end
                        return fn(...) -- preserve caller attribution for unsupported arguments
                    end
                end
                put(path, defs[path], provider)
                -- A function the harness itself defines (UnitName) and the character model wraps: the model answers, the harness answers for the player.
                if file == "fake_character.lua" and env.characterForce and env.characterForce[path] and not st.generated[path] and type(rawget(_G, path)) == "function" then
                    rawset(_G, path, defs[path]); installed[#installed + 1] = path; st.installedFrom[path] = "character-state"
                end
            end
        end
    end
    -- ChatFrameEditBox.xml gives the named FontString a parent key before voice chat initializes.
    if st.level9 then
        for i = 1, 10 do
            local name = "ChatFrame" .. i .. "EditBox"
            local box, prompt = rawget(_G, name), _G[name .. "Prompt"]
            if box and prompt and not box.prompt then
                box.prompt = prompt
                prompt:Hide()
            end
        end
    end
    -- Level 9, late pass: Blizzard's Lua of the addons a flavored TOC names (Classic Era's Blizzard_SharedXML_Vanilla.toc), for the names the hand
    -- ports above left census stubs.
    if st.level9 and env.uiSource then
        local chunk = cachedLoadfile(here .. "/fake_uisource.lua")
        env.loadfile = cachedLoadfile
        if chunk then for _, path in ipairs(chunk().load(st, env.uiSource, env.client, env, true)) do installed[#installed + 1] = path end end
    end
    for name, fn in pairs(measured) do
        if not (env.level9Names and env.level9Names[name]) then put(name, fn, "census") end
    end
    if env.level9 then -- offline level 9 (tests/fake_blizzard.lua): members the census frames keep, and templates the census lost children of
        local names9 = {}
        for fname in pairs(env.frames9 or {}) do names9[#names9 + 1] = fname end
        table.sort(names9) -- as above
        for _, fname in ipairs(names9) do
            local members = env.frames9[fname]
            local f = st.surface and st.surface.game and st.surface.game.frames and st.surface.game.frames[fname] and _G[fname]
            if type(f) == "table" then
                for k, v in pairs(members) do rawset(f, k, v); installed[#installed + 1] = fname .. "." .. k; st.installedFrom[fname .. "." .. k] = "fake_blizzard.lua" end
            end
        end
        st.frames.widgets9 = env.widgets9
        -- Named census widgets can have a method table before the model is installed.
        for _, key in ipairs({ "tabardmodel", "census9:tabardmodel" }) do
            local mt = st.frames.meta8 and st.frames.meta8[key]
            if mt then for name, method in pairs(env.widgets9[key]) do rawset(mt.__index, name, method) end end
        end
        -- one cursor and one mouse focus (H.moveCursor, ctx.character input): tests/fake_widgetstate.lua; what the character state or the
        -- defaults answer without a cursor moved stays the answer
        H.state9.setFrames(st.frames)
        local prevPos, prevFocus = rawget(_G, "GetCursorPosition"), rawget(_G, "GetMouseFocus")
        if type(prevPos) == "function" then _G.GetCursorPosition = function() local x, y = H.state9.cursorPixels(); if x then return x, y end; return prevPos() end end
        if type(prevFocus) == "function" then _G.GetMouseFocus = function() local f = H.state9.mouseFoci()[1]; if f then return f end; return prevFocus() end end
    end
    -- Panel setup depends on the frames and tables supplied by H.applySurface.
    if env.level9 and st.gameData then
        if env.after9 then env.after9() end
        assert(cachedLoadfile(here .. "/fake_chat.lua"))(st, installed, env.client == "era")
        assert(cachedLoadfile(here .. "/fake_unit_popup.lua"))(st, installed, env.client == "era")
        local function regionMetatable(kind)
            local meta
            return function()
                if not meta then
                    local methods = {}
                    for key in pairs(st.surface.widgets[kind] or {}) do
                        methods[key] = REAL8[key] or member(st.frames,key)
                    end
                    meta = {__index=methods}
                end
                return meta
            end
        end
        st.frames.fontStringMetatable = regionMetatable("FontString")
        st.frames.textureMetatable = regionMetatable("Texture")
        st.applyTemplate = function(f, template) H.applyTemplates(st.frames, f, template) end
        for _, name in ipairs({"grid", "status", "powerbar", "questframe", "questinfo", "questlog", "maptracking", "areapins", "mapfilters", "dropdownbutton", "worldquest", "scrollcontroller", "scrollbar", "scrollselection", "eventframe", "eventbutton", "eventedit", "scrollview", "mapscroll", "paperdoll", "mail", "lootframe", "textspan", "shared_utils", "controls", "tracker", "nameplate", "castbar", "plateauras", "platehealth", "buffframe", "platedriver", "orbit", "modelscene", "scenecontrols", "stablemodel", "talentbutton", "talentframe", "talentedges", "actionbuttons", "animatedbars", "widgetbars", "vieweritem", "tradeframe", "bankbuttons", "equipmentmanager", "moneydisplay", "reputationframe", "friendbuttons", "multicast", "chatdelivery", "voicecontrols", "lfglisting", "partyframes", "compositor", "helptip", "glowemitter", "tooltipdata", "communityrows", "bagmanager", "worldpins", "colorquality", "iconselection", "pagedcontent", "resizelayout", "pingframes", "prompted", "unitactions", "trackingrows", "collectiongaps", "companionchoices", "clientpanels", "classpower", "diminishtray", "supertracked", "messagehistory", "canvascontrols", "accountsettings", "trackermodules", "channelcontrols", "gamedialog", "textsize", "devconsole", "reportframe", "lootcontrols", "socialtoast", "voicetest", "meterwindows", "metermenus", "quickkeys", "panelspells", "paneltransform", "rosterbuttons", "micromenu", "bagbar", "overridemenu", "uierrors", "compartment", "quickjoin", "recruitfriend", "recentallies", "socialframe", "socialbnet", "socialignore", "socialraid", "communitylist", "communitiesframe", "communitymembers", "communitychat", "clubtickets", "clubsettings", "clublanguage", "guildutil", "guildnews", "guilddetails", "guildpreferences", "guildcontrol", "guildstatus", "guildrename", "guildachievements", "interactionmanager", "guildbank", "tutorials", "voiceactivity", "queuecontrols", "rewardrows", "statrows", "reprows", "icons", "platepreview", "editsystem", "editdialogs", "loadsystem", "timecontrols", "speechcommands", "combataudio", "privateaurasettings", "groupmap", "raidmanager", "dropdowncontrols", "modelpreview", "audioalerts", "playercontrols", "coolcontrols", "bagcontrols", "statcontrols", "viewercontrols", "capstonecontrols", "smartcontrols", "editsystems", "viewerlayout", "bookcontrols", "tipcontrols", "tutorialbase", "tutorialtalents", "tutorialprofessions", "consolecontrols", "tutorialbags", "padtarget", "gamepadmode", "headercontrols", "barcontrols", "gossipcontrols", "friendcontrols", "navigationcontrols", "keycontrols", "trackingbars", "chatcontrols", "speechcontrols", "itemcontrols", "addoncontrols", "petbar", "settingsnavigation", "spinnercontrols", "chatdock", "compactcontrols", "merchantcontrols", "panelhelpers", "interfacecontrols", "settingsinputs", "editframecontrols", "targetcontrols", "padbars", "padbuttons", "padflyouts", "vignettepins", "mapregions", "mapunits", "mapquests", "worldmapcontrols", "visualalerts", "panelcontrols", "containerframes", "popupdifficulty", "unitpopupshared", "settingsmodel", "settingsregistrar", "combatlogutil", "dialogactions", "targetbars", "actionedit", "itemdialogs", "socialdialogs", "talentdisplay", "lfgbrowse", "menucallbacks", "unitindicators", "listviewextent", "canvasdetail", "widgetactions", "slicebuttons", "widgetrows", "popupsocial", "popuploot", "bnetfriends", "channelactions", "questdetails", "accessibility", "stockindicators", "socialcommands", "poibutton", "windows", "scrolllist", "scrolldrag", "spellsearch", "chatconfig", "flowcontainer", "unitposition", "channelframe", "searchboxlist", "portraitframe", "widgetcontainer", "gameevent", "compact"}) do
            assert(cachedLoadfile(here .. "/fake_" .. name .. ".lua"))(st, installed, env.client == "era", env.events, here, cachedLoadfile)
        end
        if st.loadTutorials and st.installTutorialClass then st.loadTutorials(installed) end
        st.loadTutorials = nil
        -- SoftCursor.xml binds stick input and display changes to the shared cursor.
        local cursor = st.installedFrom["SoftCursorMixin.OnLoad"] == "blizzard-ui" and _G.SoftCursor
        if cursor then
            cursor:Hide()
            st.applyTemplate(cursor, "MetallicSoftCursorPointerTemplate")
            Mixin(cursor, SoftCursorMixin)
            for _, script in ipairs({"OnShow", "OnHide", "OnUpdate", "OnGamePadStick", "OnEvent"}) do
                cursor:SetScript(script, cursor[script])
            end
            cursor:OnLoad()
        end
        -- Mainline/MirrorTimer.xml puts three anonymous timer bars on the named container.
        local bars = st.installedFrom["MirrorTimerContainerMixin.OnLoad"] == "blizzard-ui" and _G.MirrorTimerContainer
        if bars and st.installedFrom["MirrorTimerMixin.Setup"] == "blizzard-ui" then
            st.applyTemplate(bars, "VerticalLayoutFrame")
            Mixin(bars, MirrorTimerContainerMixin)
            for i = 1, 3 do
                local bar = CreateFrame("Frame", nil, bars, "MirrorTimerTemplate")
                bar.layoutIndex = i
            end
            bars:SetScript("OnEvent", bars.OnEvent)
            bars:OnLoad()
        end
        -- Both QuestTimer XML variants bind these scripts on the existing frame.
        local timer = st.installedFrom["QuestTimerMixin.OnLoad"] == "blizzard-ui" and _G.QuestTimerFrame
        if timer then
            Mixin(timer, QuestTimerMixin)
            timer:SetScript("OnEvent", timer.OnEvent)
            timer:SetScript("OnUpdate", timer.OnUpdate)
            timer:OnLoad()
        end
        -- HelpPlate.xml binds the shared tooltip and runs its load script.
        local tip = rawget(_G, "HelpPlateTooltip")
        if tip and tip.Text and tip.LingerAndFade and st.installedFrom["HelpPlateTooltipMixin.OnLoad"] == "blizzard-ui" then
            Mixin(tip, HelpPlateTooltipMixin)
            tip:SetScript("OnHide", tip.OnHide)
            tip:OnLoad()
        end
        assert(cachedLoadfile(here .. "/fake_alerts.lua"))(st, installed, here, cachedLoadfile)
        if not env.inspectUISource and (env.client == "era" or env.client == "forever") then
            local rows = assert(cachedLoadfile(here .. "/fake_inherited_" .. env.client .. ".lua"))()
            assert(cachedLoadfile(here .. "/fake_inherited.lua"))(st,installed,rows)
            observeHooks(st)
        end
        if env.client == "forever" and st.surface.game and st.surface.game.templateNames
            and st.surface.game.templateNames.CustomAuraContainerTemplate then
            st.frames.customAuraTemplate = {name = "CustomAuraContainerTemplate", type = "AuraContainer"}
            env.templates9 = env.templates9 or {}
            env.templates9.CustomAuraContainerTemplate = st.frames.customAuraTemplate
        end
        if st.frames.eventTypes then
            env.templates9 = env.templates9 or {}
            for name,def in pairs(st.frames.eventTypes) do
                if not env.templates9[name] then env.templates9[name] = def end
            end
        end
        if env.templates9 and st.frames.templates8 then st.frames.templates8 = setmetatable(env.templates9, { __index = st.frames.templates8 }) end
        -- After the inherited methods and the templates: the panel's frames copy their mixins here, and its list makes rows.
        if not env.inspectUISource then assert(cachedLoadfile(here .. "/fake_settingspanel.lua"))(st, installed, env.client == "era") end
    end
    -- Level 9 (#385): documented functions nothing above answers get their typed default (tests/fake_typed.lua).
    if st.level9 then
        local returns, args, arrays, forbidden = H.functionReturns(env.client, st.surface and st.surface.build)
        st.forbiddenHooks = forbidden
        -- id to name, built on the first read: the harvested items are decoded only when a call asks for one (perf/surface-cache)
        local data = type(env.data) == "table" and env.data or nil
        if data then
            st.harvestedItems = setmetatable({}, { __index = function(t, k)
                local harvested = data.items
                if rawget(data, "items") ~= nil then setmetatable(t, nil) end -- a partial build (a decode failed) is read again next time
                if type(harvested) == "table" then
                    for id, v in pairs(harvested) do rawset(t, tonumber(id) or id, type(v) == "table" and v.name or v) end
                end
                return rawget(t, k)
            end })
        end
        local typed = cachedLoadfile(here .. "/fake_typed.lua")
        if typed and returns then
            -- The undocumented globals (wiki signatures) join the documented ones; a documented entry wins.
            local u = H.undocumentedReturns(env.client)
            local r2, a2 = {}, {}
            for p, v in pairs(u.returns) do r2[p] = v end
            for p, v in pairs(u.args) do a2[p] = v end
            for p, v in pairs(returns) do r2[p] = v end
            for p, v in pairs(args or {}) do a2[p] = v end
            local paths, nothing = typed()(st, r2, a2, arrays, u.voids)
            for _, path in ipairs(paths) do
                -- A function whose idle answer is nothing is told apart for the coverage report (#394).
                st.installedFrom[path] = nothing and nothing[path] and "fake_typed.lua (nothing)" or "fake_typed.lua"
                installed[#installed + 1] = path
            end
        end
    end
    -- Level 9 (feat/ctprobe-values): what the game answered on a tester's client (tools/clients/measured-values.json, ct.py values) replaces a typed
    -- default, a stub and a picked answer that is not a model (tests/fake_measured.lua).
    if st.level9 then
        local measured9 = H.measuredValues(env.client)
        local fn = measured9 and cachedLoadfile(here .. "/fake_measured.lua")
        if fn then for _, path in ipairs(fn()(st, measured9)) do installed[#installed + 1] = path end end
    end
    -- Level 9 (feat/l9-v17-consumers): the static data CTProbe v17 recorded (atlases, spell flags, traits, item classes, item fields, map groups,
    -- widget readings) feeds the functions above (tests/fake_recorded.lua); a client with no recording keeps its answers.
    if st.level9 and env.recorded or (st.level9 and type(env.data) == "table" and next(env.data)) then
        local fn = cachedLoadfile(here .. "/fake_recorded.lua")
        if fn then
            local ctx = { data = env.data, client = env.client, blizzard = H.blizzardFrames,
                part = H.state9.getPart, has = H.dataHas, width = function(f) return W[f] and W[f].w or 0 end,
                visibleLines = H.state9.visibleLines, paintOver = H.paintOver }
            for _, path in ipairs(fn()(st, env.recorded or {}, ctx)) do installed[#installed + 1] = path end
        end
    end
    if st.installSpellFlags then st.installSpellFlags() end
    if st.level9 then
        local fn = cachedLoadfile(here .. "/fake_answers.lua")
        if fn then fn()(st, env.client) end
        local needs = not (st.uiSource and not st.uiSource.error) and H.level10Needs(env.client)
        fn = needs and cachedLoadfile(here .. "/fake_level10.lua")
        if fn then fn()(st, needs, here) end
    end
    if st.installFallbacks then
        st.installFallbacks(installed)
        st.installFallbacks = nil
    end
    return installed
end

-- What level 9 is proven to answer differently without Blizzard's UI code: name -> sentence (tools/clients/level10-needs.json), read once.
function H.level10Needs(client)
    local data = package.loaded["checkthat.level10Needs"]
    if data == nil then
        data = false
        local f = io.open(here .. "/../tools/clients/level10-needs.json", "r")
        local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
        if f and chunk then
            local jns = {}
            chunk("CheckThat", jns, "snapshot")
            data = jns.Json.Decode(f:read("*a")) or false
        end
        if f then f:close() end
        package.loaded["checkthat.level10Needs"] = data
    end
    return data and data[client] or nil
end

-- Level 9: the measured return values of one client (tools/clients/measured-values.json, written by ct.py values), read once. A test sets
-- package.loaded["checkthat.measuredValuesFile"] to read another file (a test: tests/fixtures/measured-values.json; the entry runner makes its
-- own harness, so the setting lives in package.loaded); nil when the client has none.
function H.measuredValues(client)
    local file = package.loaded["checkthat.measuredValuesFile"] or (here .. "/../tools/clients/measured-values.json")
    package.loaded["checkthat.measuredValues"] = package.loaded["checkthat.measuredValues"] or {}
    local cache = package.loaded["checkthat.measuredValues"]
    if cache[file] == nil then
        cache[file] = false
        local f = io.open(file, "r")
        local chunk = loadfile(here .. "/../CheckThat/Model/Json.lua")
        if f and chunk then
            local jns = {}
            chunk("CheckThat", jns, "snapshot")
            local ok, data = pcall(jns.Json.Decode, f:read("*a"))
            if ok and type(data) == "table" and type(data.clients) == "table" then cache[file] = data.clients end
        end
        if f then f:close() end
    end
    local all = cache[file]
    local entry = all and all[client]
    return type(entry) == "table" and entry.functions or nil
end

-- Every "## Key: Value" line of a TOC, keyed by the key in lower case; the first line for a key wins. nil when the file cannot be read.
function H.tocFields(toc)
    local f = io.open(toc, "r")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    local out = {}
    for l in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local key, value = l:match("^%s*##%s*([^:]-)%s*:%s*(.-)%s*$")
        if key and key ~= "" and out[key:lower()] == nil then out[key:lower()] = value end
    end
    return out
end

-- What a TOC says about saved variables: the names on its SavedVariables and SavedVariablesPerCharacter lines, in order,
-- and whether LoadSavedVariablesFirst is 1. Returns nil when the file cannot be read.
function H.tocMeta(toc)
    local f = io.open(toc, "r")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    local meta, seen = { savedVariables = {}, savedVariablesFirst = false, perCharacter = {} }, {}
    for l in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local key, value = l:match("^%s*##%s*([%w]+)%s*:%s*(.-)%s*$")
        if key == "SavedVariables" or key == "SavedVariablesPerCharacter" then
            for n in value:gmatch("[^,%s]+") do
                if not seen[n] then seen[n] = true; meta.savedVariables[#meta.savedVariables + 1] = n end
                if key == "SavedVariablesPerCharacter" then meta.perCharacter[#meta.perCharacter + 1] = n end
            end
        elseif key == "LoadSavedVariablesFirst" then
            meta.savedVariablesFirst = value == "1"
        end
    end
    return meta
end

-- Takes a copy of the global table and of the standard library tables. restore() removes every key added since and
-- puts the old values back, so the next load starts as the first did: an addon's globals, LibStub and its libraries
-- are gone. It works in one Lua state, so a change elsewhere (such as a type's metatable) is not undone.
local LIBRARY_TABLES = { "string", "table", "math", "bit", "coroutine" }
function H.wSerial() return wSerial, freezeSerial end
function H.isDeadWidget(t)
    return type(t) == "table" and rawget(t, "_frames8") ~= nil
        and (W[t] == nil or (H.deadBornCutoff ~= nil and (WBORN[t] or 0) > H.deadBornCutoff))
end
function H.dropBornAfter(born)
    if born then
        for f, n in pairs(WBORN) do
            if n > born then W[f] = nil; WBORN[f] = nil end
        end
    end
    H.deadBornCutoff = nil
end
do
    local cells = {}
    for i = 1, 255 do
        local n = debug.getupvalue(H.state9.setFrames, i)
        if not n then break end
        if n == "cursor" or n == "frameList" then cells[#cells + 1] = i end
    end
    function H.captureStateCells()
        local c = { errorState = H.errorState, activeFrames = H.activeFrames, pointerGet = H.state9.pointerGet, pointerSet = H.state9.pointerSet, colorSteps = colorSteps }
        for _, i in ipairs(cells) do local _, v = debug.getupvalue(H.state9.setFrames, i); c[i] = { v } end
        return c
    end
    function H.applyStateCells(c)
        H.errorState, H.activeFrames, H.state9.pointerGet, H.state9.pointerSet, colorSteps = c.errorState, c.activeFrames, c.pointerGet, c.pointerSet, c.colorSteps
        for _, i in ipairs(cells) do debug.setupvalue(H.state9.setFrames, i, c[i][1]) end
    end
end
function H.snapshot(bornOverride, frozenOverride)
    local function copy(t) local c = {}; for k, v in next, t do c[k] = v end; return c end
    local g = copy(_G)
    local gmt = getmetatable(_G) -- level 7 makes named frames on first read through _G's metatable: put the old one back
    local libs = {}
    for _, n in ipairs(LIBRARY_TABLES) do if type(g[n]) == "table" then libs[g[n]] = copy(g[n]) end end
    -- A LibStub loaded before the snapshot keeps its registry: copy the tables a library registers in as well.
    local stub = g.LibStub
    if type(stub) == "table" then
        libs[stub] = copy(stub)
        for _, n in ipairs({ "libs", "minors" }) do if type(stub[n]) == "table" then libs[stub[n]] = copy(stub[n]) end end
        -- A later load of a newer minor changes a registered library in place: keep each one's fields too.
        if type(stub.libs) == "table" then
            for _, lib in next, stub.libs do if type(lib) == "table" and not libs[lib] then libs[lib] = copy(lib) end end
        end
    end
    local function put(t, c)
        for k in next, copy(t) do if c[k] == nil then rawset(t, k, nil) end end
        for k, v in next, c do rawset(t, k, v) end
    end
    local born, frozenAt = bornOverride or wSerial, frozenOverride or freezeSerial
    local hex32 = H.hex32
    local errorState = H.errorState -- it holds the whole client that reads it (#1154)
    -- keepWidgets: the globals go back but the widget states stay (the runner's reload: a frame the test file holds across
    -- ctx.reload keeps answering what it was set to, as it did before the states were dropped). Without it, the widget states
    -- made since the snapshot belong to the fake client it removes: they are dropped, so that client can be collected.
    -- "carry" does the same for a reload, but the states go with their frames, so what the test does not hold can be collected.
    local carried = false
    return function(keepWidgets, skipBornLo, skipBornHi, skipFrozenLo, skipFrozenHi)
        local fastCarry = keepWidgets == "fastCarry"
        local fastEnd = keepWidgets == "fastEnd"
        local carry = keepWidgets == "carry" or fastCarry
        if carry or not keepWidgets then
            for t, serial in next, frozenPlain do
                if serial > frozenAt and not (skipFrozenLo and serial > skipFrozenLo and serial <= skipFrozenHi) then
                    if debug.getmetatable(t) == freezeGuard then debug.setmetatable(t, nil) end
                    frozenPlain[t] = nil
                end
            end
        end
        H.errorState, H.hex32 = errorState, hex32
        put(_G, g)
        setmetatable(_G, gmt)
        for t, c in pairs(libs) do put(t, c) end
        -- Single-shot forked workers skip touching W/WBORN to avoid CoW page faults on 65k-132k shared widget states before _exit(0).
        if fastEnd then
            H.deadBornCutoff = born
            return
        end
        if fastCarry then return end
        -- At a reload each old frame takes its state along: in W the states would keep the whole old client (#1248).
        -- They go into the environment of the frame's own userdata (f[0], as in the game), which no addon code can see.
        -- An object without one keeps its state here.
        if carry or not keepWidgets then
            for f, n in pairs(WBORN) do
                if n > born and not (skipBornLo and n > skipBornLo and n <= skipBornHi) then
                    local ud = carry and rawget(f, 0)
                    if type(ud) == "userdata" then H.hostSetfenv(ud, { frame = f, state = W[f] }) end
                    if not carry or type(ud) == "userdata" then W[f] = nil; WBORN[f] = nil end
                end
            end
        end
        if carry then
            carried, getmetatable(W).__index = true, function(_, f)
                local ud = type(f) == "table" and rawget(f, 0)
                local env = type(ud) == "userdata" and H.hostGetfenv(ud)
                return env and rawget(env, "frame") == f and rawget(env, "state") or nil
            end
        elseif carried and not keepWidgets then
            carried, getmetatable(W).__index = false, nil
        end
    end
end

function H.loadToc(ns, toc)
    for _, path in ipairs(assert(H.tocFiles(toc))) do assert(loadfile(path))("CheckThat", ns) end
end

-- Undo list for the running test: H.stub and T.finally push here, test() unwinds it after the test, pass or fail.
local undo, running = {}, false
function H.stubbed() return #undo > 0 end -- the running test changed something it will put back
-- Puts everything back, newest first. Returns the last error of a cleanup.
function H.unwind()
    local failed
    for i = #undo, 1, -1 do
        local uok, uerr = pcall(undo[i])
        if not uok then failed = tostring(uerr) end
        undo[i] = nil
    end
    return failed
end

-- Sets t[key] = value and restores the old value (nil too) after the test, also when the test fails.
-- Exercise the actual button on both shared and native command paths.
function H.command(frame)
    local control = rawget(frame, "ctCommand")
    return control and control.buttons[1] or frame
end

function H.stub(t, key, value)
    assert(running, "H.stub outside a test: it would be undone after the first test")
    local old = rawget(t, key)
    if t ~= _G and t ~= hostPackage.loaded then H.pool.stubs = true end -- _G and the settings are compared
    undo[#undo + 1] = function() rawset(t, key, old) end
    rawset(t, key, value)
end

-- Script-time budget (#155). The game stops an addon script that runs too long ("script ran too long"), which a plain pcall
-- never shows offline. H.budgeted(budget, fn, ...) is pcall with a count hook: an instruction costs 1 and a call 20, and the
-- call raises once the cost passes budget. No budget (nil or false) is a plain pcall. Measured in game (docs/contracts.md): a call
-- costs about 8 loop turns, so 20 units is near right; the game ran 1.2 billion units (3.5 s) without stopping a script, so its
-- limit is higher than that. H.DEFAULT_BUDGET is far below the game's limit: it stops a runaway loop offline, not a slow script. The offline runner uses it from level 5 on, and tests pass their own
-- budget to stubClient({ scriptBudget = n }) for timer callbacks. A coroutine the script starts has no hook, so its work is not counted.
H.DEFAULT_BUDGET = 100000000
local CALL_COST, COUNT_STEP = 20, 100
local EARLY = 2000000 -- instructions
-- Level 9 (#400): the runner's own work for a load-on-demand addon (reading the TOC, the Lua 5.1 scan, compiling) is not the
-- script's: while this is set the hook counts nothing. The addon's files run counted.
H.budgetPaused = false
H.budgetFakeFree = false -- level 9: the fake client's own calls and instructions are not counted (set by the runner for each run)
-- Read now: the offline runner hides jit (and may hide debug) from addon code, and a budgeted call can start while they are hidden.
-- Without jit.off a compiled loop never reaches the hook.
local debug, jit = debug, rawget(_G, "jit")
local HARNESS_SRC = debug.getinfo(1, "S").short_src
-- fn(...) outside the script budget: the fake client's own work that a call of the addon starts (decoding a recording on the first
-- item or spell call) is not the addon's. Inside a budgeted call the count hook is taken off and the JIT turned on for it, so a large
-- decode runs at full speed; both are put back after, and the traces it compiled are flushed so no compiled loop skips the hook later.
local CLIENT_SNAPS = {}
-- Cache one pre-initialized post-stubClient snapshot per (client, level) key and restore it on subsequent runs (#475).
function H.clientSnapshot(key, initFn)
    local snap = CLIENT_SNAPS[key]
    if snap then
        snap()
        return true
    end
    initFn()
    CLIENT_SNAPS[key] = H.snapshot()
    return false
end

local jitDirty = true
H.budgetNojit = false
H.nojitSeen = setmetatable({}, { __mode = "k" })
function H.offBudget(fn, ...)
    local owner = budgetState.owner
    if owner and owner ~= H then return owner.offBudget(fn, ...) end
    local paused = H.budgetPaused
    H.budgetPaused = true
    local hook, mask, count
    local active = owner and debug.sethook
    local noJitOff = budgetState.noJitOff
    if active then
        hook, mask, count = debug.gethook()
        debug.sethook()
        if jit and not noJitOff then jit.on(); jitDirty = true end
    end
    local r = (function(...) return { n = select("#", ...), ... } end)(pcall(fn, ...))
    if active then
        if jit and not noJitOff then
            if jitDirty then jit.flush(); jitDirty = false end
            jit.off()
        end
        -- Each new hook starts its count again. A loop of such calls would never leave the first instructions of H.budgeted.
        if hook and budgetState.exact then budgetState.exact() -- no hook: a pause inside a pause
        elseif hook then debug.sethook(hook, mask, count) end
    end
    H.budgetPaused = paused
    if not r[1] then error(r[2], 0) end
    return (unpack or table.unpack)(r, 2, r.n)
end
-- Whose code a function is, for the hook below. Found once for each function: the hook runs millions of times while a client starts (#1248).
-- Fields of H, because this file is at Lua's limit of 200 locals. Not of budgetState: harnesses with other paths share that one.
H.codeOwners = setmetatable({}, { __mode = "k" })
function H.codeOwnerOf(fn)
    local owners = H.codeOwners
    local owner = owners[fn]
    if not owner then
        local info = debug.getinfo(fn, "S")
        local src = info.short_src
        owner = info.what == "C" and "C" or src:find("AddOns/Blizzard_", 1, true) and "stock"
            or (src == HARNESS_SRC or src:find("tests/fake_", 1, true) or src:find("tools/entry_runner", 1, true)
            or src:find("tools/lua51_check", 1, true) or src:find("tools/secret_guard", 1, true)) and "client" or "addon"
        owners[fn] = owner
    end
    return owner
end
function H.codeOwnerAt(level)
    local info = debug.getinfo(level + 1, "f")
    local fn = info and info.func
    if not fn then return nil end
    return H.codeOwnerOf(fn)
end
function H.budgeted(budget, fn, ...)
    -- A nested call (a handler that fires another budgeted callback) is counted by the outer call, so it is a plain pcall.
    if not budget or not debug.sethook or budgetState.owner then return pcall(fn, ...) end
    local oldHook, oldMask, oldCount = debug.gethook()
    -- Fast path when user/stock code is loaded with PROTO_NOJIT and budget is the runaway guard: keep harness traces alive
    -- without global jit.flush()/jit.off(), and sample every 4000 instructions instead of every call + 100 instructions.
    if H.budgetFakeFree and H.budgetNojit and budget >= H.DEFAULT_BUDGET then
        if jit and type(fn) == "function" and not H.nojitSeen[fn] then
            H.nojitSeen[fn] = true
            if H.codeOwnerOf(fn) ~= "client" then jit.off(fn, true); jit.flush(fn, true) end
        end
        local spent, ownerAt, step = 0, H.codeOwnerAt, 4000
        budgetState.owner = H
        budgetState.noJitOff = true
        debug.sethook(function()
            if H.budgetPaused then return end
            local level = 2
            local owner = ownerAt(2)
            while owner == "stock" or level > 3 and owner == "C" do
                level = level + 1
                owner = ownerAt(level)
            end
            if owner == "client" then return end
            spent = spent + step
            if spent > budget then
                local where = debug.getinfo(2, "S")
                if where and (where.short_src == HARNESS_SRC or where.what == "C") then return end
                error(("script ran too long: it used more than %d instructions; the game stops a script that runs too long"):format(budget), 0)
            end
        end, "", step)
        local function done(...)
            debug.sethook()
            if oldHook then debug.sethook(oldHook, oldMask, oldCount) end
            budgetState.owner = nil
            budgetState.noJitOff = nil
            return ...
        end
        return done(pcall(fn, ...))
    end
    local jitWasOn = jit and jit.status and jit.status()
    -- Compiled loops skip the hook: turn the JIT off, and flush only when traces may have compiled since the last flush (#423, #475).
    if jit then
        if jitWasOn or jitDirty then jit.flush(); jitDirty = false end
        jit.off()
    end
    local spent, callBatch, ownerAt = 0, 0, H.codeOwnerAt
    budgetState.owner = H
    -- The hook stays on once it trips, so a script that catches the error with pcall and loops again is stopped again.
    -- It never raises in this file's own code or in a C function, so it cannot fire after fn returns, while the hook is
    -- being taken off: the error always lands inside the script.
    local function exact(ev)
        if H.budgetPaused then return end
        local cost = COUNT_STEP
        if ev ~= "count" then
            if H.budgetFakeFree then
                callBatch = callBatch + 1
                if callBatch < 32 then return end
                callBatch = 0
                cost = CALL_COST * 32
            else
                cost = CALL_COST
            end
        end
        -- Level 9 (fix/final-regress): the fake client's own work is not the addon's. A game method is one call; here it is a chain of Lua
        -- calls (a position read walks the anchors, a CVar read looks up a table), which used the addon's budget (a large skin addon
        -- ran out of it in a PLAYER_LOGIN handler that the game runs in well under a second). Only the work in the addon's and
        -- Blizzard's own files counts.
        if H.budgetFakeFree then
            local level = 2
            local owner = ownerAt(2)
            if owner == "C" and ev ~= "count" then level = 3; owner = ownerAt(3) end -- a C function counts for the code that called it
            -- Blizzard's Lua counts for the code that called it too: the fake client's layout reads CVars through CvarUtil.lua.
            while owner == "stock" or level > 3 and owner == "C" do
                level = level + 1
                owner = ownerAt(level)
            end
            if owner == "client" then return end
        end
        spent = spent + cost
        if spent > budget then
            local where = debug.getinfo(2, "S")
            if where and (where.short_src == HARNESS_SRC or where.what == "C") then return end
            error(("script ran too long: it used more than %d units of work (an instruction counts 1, a call 20); the game stops a script that runs too long"):format(budget), 0)
        end
    end
    -- The hook on each call makes the client's own work much slower, and nearly every script ends early. An instruction makes at most one call,
    -- so a script cannot pass a large budget in its first EARLY instructions. Only the ones after them are counted one by one.
    if budget > EARLY * (CALL_COST + 1) then
        budgetState.exact = function() budgetState.exact = nil; debug.sethook(exact, "c", COUNT_STEP) end
        debug.sethook(function()
            if H.budgetPaused then return end
            spent = EARLY
            budgetState.exact()
        end, "", EARLY)
    else
        debug.sethook(exact, "c", COUNT_STEP)
    end
    local function done(...)
        debug.sethook()
        if oldHook then debug.sethook(oldHook, oldMask, oldCount) end
        if jitWasOn then jit.on(); jitDirty = true end
        budgetState.owner, budgetState.exact = nil, nil
        return ...
    end
    return done(pcall(fn, ...))
end

-- Exit code of a file whose name filter matched no test; tests/run.lua reads it.
H.NO_MATCH = 3

-- A value as the failure message shows it: strings quoted, tables one level deep, so "nil" and nil differ.
local function fmt(v)
    local ty = type(v)
    if ty == "string" then return ("%q"):format(v) end
    if ty ~= "table" then return ty == "nil" and "nil" or ("%s %s"):format(ty, tostring(v)) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for i, k in ipairs(keys) do
        if i > 8 then parts[#parts + 1] = "..."; break end
        local x = v[k]
        parts[#parts + 1] = ("%s=%s"):format(tostring(k), type(x) == "table" and "{...}" or fmt(x))
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

-- The first path where a and b differ, with both values, or nil when they are equal.
local function firstDiff(a, b, path)
    if type(a) ~= "table" or type(b) ~= "table" then
        if a == b then return nil end
        return path, a, b
    end
    local keys, seen = {}, {}
    for k in pairs(a) do keys[#keys + 1] = k; seen[k] = true end
    for k in pairs(b) do if not seen[k] then keys[#keys + 1] = k end end
    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
    for _, k in ipairs(keys) do
        local p, x, y = firstDiff(a[k], b[k], path .. "." .. tostring(k))
        if p then return p, x, y end
    end
    return nil
end

-- Clients built ahead of a test. CT_POOL=0 turns this off. test() runs each test in a copy of the process (tools/fork_tests.lua), so the parent can keep
-- one finished client for each kind and each test uses it up in its own copy: a fork costs a few milliseconds, a new client 150 to 300.
-- A test that asks for a kind the parent does not hold builds its own. When a second test asks for it, the parent builds one for the tests that follow.
do
    local Fork = hostLoadfile and hostLoadfile(here .. "/../tools/fork_tests.lua")
    Fork = Fork and (hostOs.getenv("CT_POOL") ~= "0") and Fork() or {}
    Pool.fork = Fork.available and Fork or nil
    local FLAGS = { widgets = true, gameData = true, level8 = true, level9 = true }
    local build, KEEP = H.stubClient, 4
    local dbg, _G, setmetatable, rawset, next = debug, _G, setmetatable, rawset, next
    -- The state of the widget model that points to the newest client.
    local cells = {}
    for i = 1, 255 do
        local n = dbg.getupvalue(H.state9.setFrames, i)
        if not n then break end
        if n == "cursor" or n == "frameList" then cells[#cells + 1] = i end
    end
    assert(#cells == 2)
    local function capture()
        local c = { errorState = H.errorState, activeFrames = H.activeFrames, pointerSet = H.state9.pointerSet }
        for _, i in ipairs(cells) do local _, v = dbg.getupvalue(H.state9.setFrames, i); c[i] = { v } end
        return c
    end
    local function apply(c)
        H.errorState, H.activeFrames, H.state9.pointerSet = c.errorState, c.activeFrames, c.pointerSet
        for _, i in ipairs(cells) do dbg.setupvalue(H.state9.setFrames, i, c[i][1]) end
    end
    local function shallow(t) local c = {}; for k, v in next, t do c[k] = v end; return c end
    local function equal(a, b)
        for k, v in next, a do if b[k] ~= v then return false end end
        for k in next, b do if a[k] == nil then return false end end
        return true
    end
    local function same(a, b)
        if a == b then return true end
        if type(a) ~= "table" or type(b) ~= "table" then return false end
        for k, v in next, a do if not same(v, b[k]) then return false end end
        for k in next, b do if a[k] == nil then return false end end
        return true
    end
    -- Whether a source folder is the whole UI code of a client, not the few files of a test.
    local ERA, FOREVER = hostOs.getenv("CT_UI_SOURCE_ERA"), hostOs.getenv("CT_UI_SOURCE_FOREVER")
    local function real(dir) return dir and (dir == ERA or dir == FOREVER) end
    -- The kind of client these options ask for, or nil for options that only a new client can serve.
    local function kind(opts)
        local surface, clock = opts.client, ""
        local client, source = type(surface) == "table" and surface.client or surface, ""
        if type(client) ~= "string" then return nil end
        for k in next, FLAGS do if opts[k] ~= true then return nil end end
        for k, v in next, opts do
            if k == "clock" then
                if type(v) ~= "table" or dbg.getmetatable(v) then return nil end
                local list = {}
                for ck, cv in next, v do
                    if type(cv) ~= "number" and type(cv) ~= "string" and type(cv) ~= "boolean" then return nil end
                    list[#list + 1] = tostring(ck) .. "=" .. type(cv) .. ("%.17g"):format(type(cv) == "number" and cv or 0) .. tostring(cv)
                end
                table.sort(list)
                clock = "clock:" .. table.concat(list, ",")
            elseif k == "uiSource" then
                if type(v) ~= "string" and v ~= false or real(v) then return nil end
                source = tostring(v)
            elseif not FLAGS[k] and k ~= "client" then return nil end
        end
        return client .. "|" .. source .. "|" .. clock, client
    end
    -- What a build reads besides its options: a changed setting of these means another client.
    local function settings()
        local out = {}
        for k, v in next, hostPackage.loaded do if type(k) == "string" and type(v) ~= "table" and type(v) ~= "function" and k:find("^checkthat%.") then out[#out + 1] = k .. "=" .. tostring(v) end end
        table.sort(out)
        return table.concat(out, ";")
    end
    -- In the parent, between two tests.
    function Pool.add(want)
        local base, back, from = shallow(_G), H.snapshot(), wSerial
        local cell = capture()
        local clock
        if want.clock then clock = {}; for k, v in next, want.clock do clock[k] = v end end
        local shared = Pool.surfaces[want.client] or { surface = H.clientSurface(want.client) }
        Pool.surfaces[want.client] = shared
        local surface = shared.surface
        local st = build({ client = surface, clock = clock, uiSource = want.uiSource, widgets = true, gameData = true, level8 = true, level9 = true })
        local e = { kind = want.kind, client = want.client, st = st, from = from, to = wSerial, shared = shared, clock = clock, base = base,
            settings = settings(), enter = H.snapshot(), cells = capture() }
        back(true)
        apply(cell)
        shared.copy = cloneSurface(surface) -- a build adds only the caches of its templates
        table.insert(Pool.list, 1, e)
        base, back = nil, nil
        Pool.rest()
        local old = Pool.list[KEEP + 1]
        if old then
            for f, n in next, shallow(WBORN) do if n > old.from and n <= old.to then W[f] = nil; WBORN[f] = nil end end
            Pool.list[KEEP + 1] = nil
        end
    end
    -- A copy shares the parent's memory until one of them writes to it, and the collector writes to every object: the parent keeps it off.
    local kept
    function Pool.rest()
        local count = collectgarbage("count")
        if not kept or count > 1.5 * kept then collectgarbage("collect"); kept = collectgarbage("count") end
        collectgarbage("stop")
    end
    function H.stubClient(opts)
        if not Pool.child or type(opts) ~= "table" then
            local main = hostPackage.loaded["checkthat.poolMain"] -- a run of the entry runner has a harness of its own
            if main and main.child then
                main.built = true
                if type(opts) == "table" and real(opts.uiSource) then main.source = true end
            end
            return build(opts)
        end
        local want, client = kind(opts)
        if real(opts.uiSource) then Pool.source = true end -- Blizzard's code: too big to copy for each test
        if not want or Pool.stubs then Pool.built = true; return build(opts) end
        local e, now = nil, settings()
        for _, c in ipairs(Pool.list) do if c.kind == want and not c.used and c.settings == now and equal(_G, c.base) then e = c; break end end
        if not e then
            if not Pool.wantNow and equal(_G, Pool.start) then
                local clock
                if opts.clock then clock = {}; for k, v in next, opts.clock do clock[k] = v end end
                Pool.wantNow = { kind = want, client = client, clock = clock, uiSource = opts.uiSource }
            end
            Pool.built = true
            return build(opts)
        end
        local s = opts.client
        if s ~= e.shared.surface and type(s) == "table" or not same(e.shared.surface, e.shared.copy) then
            -- The test changed the surface it was given, or uses one of its own.
            return build(opts)
        end
        e.used, Pool.usedKind = true, want
        e.shared.handed = true -- this client keeps the surface: the next caller gets one of its own
        e.enter(true)
        apply(e.cells)
        if opts.clock then -- the test keeps its own clock table: the client reads and writes that one from now on
            for k in next, shallow(e.clock) do e.clock[k] = nil end
            setmetatable(e.clock, { __index = opts.clock, __newindex = opts.clock })
        end
        return e.st
    end
end
return function()
    local ns = {}
    local T, fails, pass = {}, 0, 0
    function T.eq(a, b, msg)
        if a ~= b then error(("%s: expected %s, got %s"):format(msg or "eq", fmt(b), fmt(a)), 2) end
    end
    function T.ok(v, msg) if not v then error(msg or "expected truthy", 2) end end
    local function deepEq(a, b) return firstDiff(a, b, "") == nil end
    T.deepEq = deepEq
    -- Deep compare that names the first differing path.
    function T.same(a, b, msg)
        local path, x, y = firstDiff(a, b, "")
        if path then
            error(("%s: differs at %s: expected %s, got %s"):format(msg or "same", path == "" and "<root>" or path:sub(2), fmt(y), fmt(x)), 2)
        end
    end
    -- fn must raise, and the message must contain the plain text pattern.
    function T.raises(fn, pat, msg)
        local ok, err = pcall(fn)
        if ok then error((msg or "raises") .. ": expected an error, the call succeeded", 2) end
        if pat and not tostring(err):find(pat, 1, true) then
            error(("%s: expected an error containing %s, got %s"):format(msg or "raises", fmt(pat), fmt(tostring(err))), 2)
        end
    end
    function T.finally(fn)
        assert(running, "T.finally outside a test")
        undo[#undo + 1] = fn
    end
    local pattern = arg and arg[1]
    local batch = hostPackage and hostPackage.loaded["checkthat.previewBatch"]
    if batch and os.getenv("CT_CALIBRATION_LOG") then batch = nil end
    local outcomes = batch and {}
    local client = batch and assert(os.getenv("CT_PREVIEW_CLIENT"))
    local suffix = client == "era" and "Vanilla" or "Camelot"
    local function trace(e)
        local tb = debug.traceback(tostring(e), 2)
        return (tb:gsub("\n[^\n]*tests/harness%.lua[^\n]*", ""))
    end
    -- tests/run.lua runs a very large file in parts: part i of n runs every n-th test (CT_TEST_PART="i/n").
    local part, parts, position = (hostOs.getenv("CT_TEST_PART") or ""):match("^(%d+)/(%d+)$")
    part, parts, position = tonumber(part), tonumber(parts), 0
    -- Whether the nth test from here on will run here: the same choice as test() makes for its part and the name filter.
    function H.willRun(n, name)
        local i, of = (hostOs.getenv("CT_TEST_PART") or ""):match("^(%d+)/(%d+)$")
        i, of = tonumber(i), tonumber(of)
        return not (i and (position + n) % of ~= i % of) and not (pattern and not name:find(pattern, 1, true))
    end
    local function test(name, fn)
        if position == 0 then -- read at the first test: a warmed process loads this file before it knows its part
            part, parts = (hostOs.getenv("CT_TEST_PART") or ""):match("^(%d+)/(%d+)$")
            part, parts = tonumber(part), tonumber(parts)
        end
        position = position + 1
        if part and position % parts ~= part % parts then return end
        if pattern and not name:find(pattern, 1, true) then return end
        if batch and not (name:lower():find("%f[%a]" .. client .. "%f[%A]") or name:find(suffix, 1, true)) then return end
        local function whole()
            running = true
            local ok, err = xpcall(fn, trace)
            running = false
            for i = #undo, 1, -1 do
                local uok, uerr = pcall(undo[i])
                if not uok then
                    ok, err = false, (ok and "" or tostring(err) .. "\n") .. "cleanup failed: " .. tostring(uerr)
                end
                undo[i] = nil
            end
            return ok, err
        end
        local ok, err, failed
        local Fork = Pool.fork and H.forkTests and not batch and (Pool.list[1] or pass + fails >= Pool.FIRST) and Pool.fork
        if Fork then
            Pool.path = Pool.path or hostOs.tmpname()
            Pool.stubs, Pool.start = nil, {}
            for k, v in next, _G do Pool.start[k] = v end
            local r, why = Fork.call(function()
                Pool.child = true
                hostPackage.loaded["checkthat.poolMain"] = Pool
                collectgarbage("restart", -1)
                local roots = { fn } -- and the modules that the file loaded: a test can change one that a later test reads
                for k, v in next, hostPackage.loaded do
                    if type(k) == "string" and type(v) == "table" and not k:find("^checkthat%.") and not k:find("^jit") and k ~= "ffi" then roots[#roots + 1] = v end
                end
                local before = Fork.fingerprint(roots, H.forkTests)
                if not before then return { changed = true } end
                local cok, cerr = whole()
                if Fork.fingerprint(roots, H.forkTests) ~= before then return { changed = true, source = Pool.source, failed = not cok and tostring(cerr) or nil } end
                return { ok = cok and true or false, err = tostring(cerr), used = Pool.usedKind, cold = Pool.built, source = Pool.source, want = Pool.wantNow, held = Pool.heldNow }
            end, Pool.path)
            if r and r.ok ~= nil then
                ok, err = r.ok, r.err
                -- A client built in the copy is built with cold traces: a file whose tests mostly do that runs faster in one process.
                -- So does a file that loads Blizzard's code: a copy of such a client costs more than it saves.
                Pool.cold = math.max(-3, (Pool.cold or 0) + (r.cold and 1 or r.used and -1 or 0))
                if r.source or Pool.cold >= 3 then H.forkTests = nil; collectgarbage("restart", -1)
                else
                    if r.held then H.forkHeld(r.held.level, r.held.toc) end
                    if r.want then if Pool.asked[r.want.kind] then Pool.add(r.want) end; Pool.asked[r.want.kind] = true end
                    for i, e in ipairs(Pool.list) do if e.kind == r.used then table.insert(Pool.list, 1, table.remove(Pool.list, i)); break end end
                end
            elseif r and r.changed then
                -- This test runs a second time below. A file whose tests share a table would run each of them twice.
                Pool.cold = (Pool.cold or 0) + 2
                failed = r.failed -- the first run can leave a file that makes the second one pass
                if r.source or Pool.cold >= 3 then H.forkTests = nil end
            elseif not r and why then ok, err = false, "the copy of the process that ran this test did not finish: " .. why end -- never run it again: it could pass
        end
        if ok == nil then
            if Fork then collectgarbage("restart", -1) end
            ok, err = whole()
            if ok and failed then ok, err = false, failed end
            if Fork and H.forkTests then Pool.rest() end -- it stops the garbage collector, which only a parent of copies can do without
        end
        -- A private comparison counts only after assertions and cleanup succeed.
        if batch then
            if not ok and not next(batch) then outcomes.unknown = false end
            for id, read in pairs(batch) do
                if id ~= "companion" then outcomes[id] = ok and read and outcomes[id] ~= false end
                batch[id] = nil
            end
        end
        if ok then pass = pass + 1 else fails = fails + 1; rawprint("FAIL " .. name .. ": " .. tostring(err)) end
    end
    local function finish()
        if batch then
            local receipt = assert(hostIo.open(hostPackage.loaded["checkthat.preview"], "w"))
            for id, ok in pairs(outcomes) do assert(receipt:write(id, ok and " matched\n" or " failed\n")) end
            assert(receipt:write("done\n"))
            assert(receipt:close())
        end
        rawprint(("%d passed, %d failed"):format(pass, fails))
        if fails > 0 then os.exit(1) end
        os.exit((pattern and pass == 0) and H.NO_MATCH or 0)
    end
    ns.__plain = function() H.plain(ns) end
    return ns, test, T, finish, H
end
