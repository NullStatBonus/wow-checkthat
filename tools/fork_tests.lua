-- With CT_FORK=1, ct test loads the addon once for each group of tests with equal options, then runs each test in a copy of that process (fork).
-- A copy starts with the client and the addon as a fresh load leaves them, so tests stay isolated without a new load for each.
-- Without fork (Windows, a Lua without ffi) M.available is false and the runner loads the addon for each test, as it does by default.
-- CheckThat's own Lua suite uses the copies, too. CT_FORK=0 turns them off there.
local M = {}
-- Taken now: the fake client hides these from the addon while a test runs.
local io, os, debug, package, table, string = io, os, debug, package, table, string
local pairs, ipairs, next, type, tostring, loadstring, collectgarbage, math = pairs, ipairs, next, type, tostring, loadstring, collectgarbage, math
local ok, ffi = pcall(require, "ffi")
if os.getenv("CT_FORK") == "0" or not ok or ffi.os == "Windows" then return M end
local C = ffi.C
if not pcall(ffi.cdef, [[
int fork(void); int waitpid(int pid, int *status, int options); void _exit(int code); unsigned alarm(unsigned seconds);
int dup2(int from, int to); int fileno(void *file); void *fopen(const char *path, const char *mode); int fflush(void *file);
]]) or not pcall(function() return C.fork, C.waitpid, C.alarm end) then return M end
M.available = true
local TIMEOUT = 300 -- seconds: ct.py stops only the process it started, so each copy ends itself at the same limit
local NODES = 20000
local runs = 0
local CHANGED = "return false" -- what a copy writes when its test left state behind

-- Everything the test file can carry from one test to the next: the values its functions close over, and the modules it loaded.
local function fingerprint(roots, skip, isDeadKey)
    local out, seen, count, queue = {}, {}, 0, {}
    local function mark(v)
        local kind = type(v)
        if kind ~= "table" and kind ~= "function" then return kind .. ":" .. tostring(v) end
        if kind == "function" then kind = tostring(v) end -- another function in its place can look the same from outside
        if not seen[v] and not skip[v] then
            count = count + 1
            seen[v] = count
            queue[#queue + 1] = v
        end
        return kind .. "#" .. tostring(seen[v] or "skipped")
    end
    for _, root in ipairs(roots) do out[#out + 1] = mark(root) end
    local names = {}
    for name in pairs(package.loaded) do
        name = tostring(name)
        if not name:find("^checkthat%.") then names[#names + 1] = name end -- the harness registers its own caches there on first use
    end
    table.sort(names)
    out[#out + 1] = table.concat(names, ",")
    local at = 1
    while queue[at] do
        if count > NODES then return nil end -- too much to compare: the caller treats it as changed
        local v = queue[at]
        at = at + 1
        if type(v) == "function" then
            for i = 1, 255 do
                local name, value = debug.getupvalue(v, i)
                if not name then break end
                out[#out + 1] = name .. "=" .. mark(value)
            end
        else
            local mt = debug.getmetatable(v)
            out[#out + 1] = "meta=" .. mark(mt)
            local weakK = isDeadKey and type(mt) == "table" and type(mt.__mode) == "string" and mt.__mode:find("k", 1, true) ~= nil
            for key, value in next, v do
                if not (weakK and isDeadKey(key)) then
                    out[#out + 1] = mark(key) .. "=" .. mark(value)
                end
            end
        end
    end
    return table.concat(out, "\n")
end

local function encode(v)
    if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v) or type(v) == "number" and ("%.17g"):format(v) or tostring(v) end
    local out = {}
    for key, value in pairs(v) do
        if type(value) ~= "function" and type(value) ~= "userdata" then out[#out + 1] = "[" .. encode(key) .. "]=" .. encode(value) end
    end
    return "{" .. table.concat(out, ",") .. "}"
end
local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    os.remove(path)
    return text
end
local function printTo(path)
    C.fflush(nil)
    local f = C.fopen(path, "wb")
    if f ~= nil then C.dup2(C.fileno(f), 1) end
end
-- Waits for a copy. Returns nil when it ended normally, else what went wrong.
local function wait(pid)
    local status, got = ffi.new("int[1]"), nil
    repeat got = C.waitpid(pid, status, 0) until got >= 0 or ffi.errno() ~= 4 -- EINTR
    if got ~= pid then return "its end could not be read" end
    local signal, code = status[0] % 128, math.floor(status[0] / 256) % 256
    return signal ~= 0 and "it ended with signal " .. signal or code ~= 0 and "it ended with exit code " .. code or nil
end
local function leave() C.fflush(nil); C._exit(0) end
-- A copy that cannot write its file ends with an exit code, so the process that waits for it knows.
local function write(path, text)
    local f = io.open(path, "wb")
    local done = f and f:write(text)
    if not (f and f:close() and done) then C._exit(1) end
end

-- The harness decodes its item data (over 5 MB of JSON) on the first read (H.harvestData). Without build, whether every client data
-- table read so far holds its items. With build, reads them.
local function itemData(build)
    for _, data in pairs(package.loaded["checkthat.harvestCache"] or {}) do
        if type(data) == "table" and rawget(data, "maps") and rawget(data, "spells") and rawget(data, "items") == nil then
            if not build then return false end
            local _ = data.items
        end
    end
    return true
end

M.fingerprint = fingerprint
-- call(fn, path) runs fn in a copy of the process and returns the table of plain values it gave, or nil and why it gave none.
-- Without a copy (the system refused one) the second value is nil too. The third value is true when the copy broke: a crash, a time limit or
-- an incomplete result. Never run such a function again: it could pass.
function M.call(fn, path)
    C.fflush(nil)
    local pid = C.fork()
    if pid < 0 then return nil end
    if pid == 0 then
        C.alarm(TIMEOUT)
        local ok, result = pcall(fn)
        if ok and type(result) == "table" then
            write(path, "return " .. encode(result))
        end
        leave()
    end
    local why = wait(pid)
    local text = read(path)
    if why then return nil, why, true end
    if not text or text == "" then return nil, "it gave no result" end -- os.tmpname leaves an empty file
    local chunk = loadstring(text)
    if not chunk then return nil, "it wrote an incomplete result", true end
    return chunk()
end

-- run(forkPoint) runs Runner.run and calls forkPoint once the addon is loaded. It returns a table of plain values.
-- select(test) makes the copy run that test. roots and skip: see fingerprint.
-- Returns { [test] = result } for each test that ran; results[test].printed is what the load and the test printed.
-- The list ends before a test that left state behind for the next one: that test and the rest need the ordinary path.
-- It also ends at a test whose copy broke. That test and the reason are the second and third value. Do not run it again: it could pass.
function M.run(tests, base, run, select, roots, skip)
    runs = runs + 1
    base = base .. runs -- a copy that outlived its loader never writes into the files of a later group
    C.fflush(nil)
    local loader = C.fork()
    if loader < 0 then return {} end
    if loader == 0 then
        C.alarm(TIMEOUT)
        printTo(base .. ".load")
        local current, before, hadItems
        local result = run(function()
            before = fingerprint(roots, skip)
            collectgarbage("collect")
            hadItems = itemData()
            for i, test in ipairs(tests) do
                C.fflush(nil)
                C.alarm(TIMEOUT + 30) -- the limit is for one test, not for the group
                local pid = C.fork()
                if pid == 0 then
                    C.alarm(TIMEOUT)
                    printTo(base .. "." .. i .. ".print")
                    current = i
                    select(test)
                    return
                end
                if pid < 0 then break end
                local why = wait(pid)
                write(base .. "." .. i .. ".end", why or "")
                if why then break end
                -- That copy decoded the item data and took it with it. Decode it here once, for the copies that follow.
                if read(base .. ".items") and tests[i + 1] then
                    itemData(true)
                    collectgarbage("collect")
                    hadItems = true
                end
                local done = io.open(base .. "." .. i, "rb")
                local text = done and done:read(#CHANGED)
                if done then done:close() end
                if not text or text == CHANGED then break end
            end
            leave()
        end)
        if current and not hadItems and itemData() then
            write(base .. ".items", "read")
        end
        if current and before and fingerprint(roots, skip) == before then
            write(base .. "." .. current, "return " .. encode(result))
        elseif current then
            write(base .. "." .. current, CHANGED)
        end
        leave()
    end
    local lost = wait(loader)
    local loaded, results, files = read(base .. ".load") or "", {}, {}
    os.remove(base .. ".items")
    for i in ipairs(tests) do files[i] = { read(base .. "." .. i) or false, read(base .. "." .. i .. ".print") or "", read(base .. "." .. i .. ".end") or false } end
    for i, test in ipairs(tests) do
        local text, printed, ended = files[i][1], files[i][2], files[i][3]
        local why = not ended and lost or ended ~= "" and ended or nil -- no word from the loader: how the loader itself ended counts
        local chunk = text and loadstring(text)
        if ended and not chunk then why = why or (text and "it wrote an incomplete result" or "it gave no result") end
        if why then return results, test, why, loaded .. printed end
        if not chunk or text == CHANGED then break end
        results[test] = chunk()
        results[test].printed = loaded .. printed
    end
    return results
end
return M
