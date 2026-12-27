-- ct test loads the addon once for each group of tests with equal options, then runs each test in a copy of that process (fork).
-- A copy starts with the client and the addon as a fresh load leaves them, so tests stay isolated without a new load for each.
-- Without fork (Windows, a Lua without ffi) M.available is false and the runner loads the addon for each test, as it always did.
-- CT_FORK=0 turns it off.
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

-- Everything the test file can carry from one test to the next: the values its functions close over, and the modules it loaded.
local function fingerprint(roots, skip)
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
            out[#out + 1] = "meta=" .. mark(debug.getmetatable(v))
            for key, value in next, v do out[#out + 1] = mark(key) .. "=" .. mark(value) end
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
local function wait(pid)
    local status = ffi.new("int[1]")
    while C.waitpid(pid, status, 0) < 0 and ffi.errno() == 4 do end -- EINTR
    local signal, code = status[0] % 128, math.floor(status[0] / 256) % 256
    return signal ~= 0 and "it ended with signal " .. signal or code ~= 0 and "it ended with exit code " .. code or "it gave no result"
end
local function leave() C.fflush(nil); C._exit(0) end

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
-- Without a copy (the system refused one) the second value is nil too.
function M.call(fn, path)
    C.fflush(nil)
    local pid = C.fork()
    if pid < 0 then return nil end
    if pid == 0 then
        C.alarm(TIMEOUT)
        local ok, result = pcall(fn)
        if ok and type(result) == "table" then
            local f = io.open(path, "wb")
            f:write("return ", encode(result))
            f:close()
        end
        leave()
    end
    local why = wait(pid)
    local text = read(path)
    local chunk = text and text ~= "" and loadstring(text) -- os.tmpname leaves an empty file
    if chunk then return chunk() end
    return nil, why
end

-- run(forkPoint) runs Runner.run and calls forkPoint once the addon is loaded. It returns a table of plain values.
-- select(test) makes the copy run that test. roots and skip: see fingerprint.
-- Returns { [test] = result } for each test that ran; results[test].printed is what the load and the test printed.
-- The list ends before a test that left state behind for the next one: that test and the rest need the ordinary path.
function M.run(tests, base, run, select, roots, skip)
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
                wait(pid)
                -- That copy decoded the item data and took it with it. Decode it here once, for the copies that follow.
                if read(base .. ".items") and tests[i + 1] then
                    itemData(true)
                    collectgarbage("collect")
                    hadItems = true
                end
                local done = io.open(base .. "." .. i, "rb")
                if not done then break end
                done:close()
            end
            leave()
        end)
        if current and not hadItems and itemData() then
            local f = io.open(base .. ".items", "wb")
            f:write("read")
            f:close()
        end
        if current and before and fingerprint(roots, skip) == before then
            local f = io.open(base .. "." .. current, "wb")
            f:write("return ", encode(result))
            f:close()
        end
        leave()
    end
    wait(loader)
    local loaded, results = read(base .. ".load") or "", {}
    for i, test in ipairs(tests) do
        local text, printed = read(base .. "." .. i), read(base .. "." .. i .. ".print")
        local chunk = text and loadstring(text)
        if not chunk then break end
        results[test] = chunk()
        results[test].printed = loaded .. (printed or "")
    end
    return results
end
return M
