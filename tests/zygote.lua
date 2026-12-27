-- Runs the entries of a test run in copies of one warmed process (tests/run.lua starts it).
-- luajit tests/zygote.lua TMP WORKERS SLOTS(true|false) SPLIT(true|false) < files.txt
-- The parent loads the harness and builds the clients that most level 9 files need. Each worker takes entries from one shared queue, so the
-- biggest still start first. A level 9 or 10 file runs in a fork of the warmed process, any other file in a luajit of its own.
-- A worker holds one test slot (tools/slots.py) and takes a new one after 30 seconds, so that other runs on the computer get their turn.
local tmp, workers, slots, split = arg[1], tonumber(arg[2]), arg[3] == "true", arg[4] == "true"
local ffi = require("ffi")
ffi.cdef[[
int fork(void); int waitpid(int pid, int *status, int options); void _exit(int code); int pipe(int fd[2]);
long read(int fd, void *buf, size_t n); long write(int fd, const void *buf, size_t n); int close(int fd);
int open(const char *path, int flags, ...); int dup2(int from, int to); int fflush(void *file);
int setenv(const char *name, const char *value, int over); int unsetenv(const char *name); long time(long *t); int getpid(void);
int execvp(const char *file, const char *const argv[]); int getpriority(int which, unsigned who); int setpriority(int which, unsigned who, int prio);
]]
local C = ffi.C
local files = {}
for line in io.lines() do files[#files + 1] = line end
local realDofile, exit, popen, open, execute, remove = dofile, os.exit, io.popen, io.open, os.execute, os.remove
if os.getenv("CT_UI_SOURCE_ALLOW_TESTS") ~= "1" then C.unsetenv("CT_UI_SOURCE_ERA"); C.unsetenv("CT_UI_SOURCE_FOREVER") end
C.unsetenv("CT_TEST_PART")
C.setenv("CT_TEST_SURFACES", tmp, 1)
if split then C.setenv("CT_CALIBRATION_DIR", tmp, 1) else C.unsetenv("CT_CALIBRATION_DIR") end

-- The clients below are compared with the globals of the test file, so both globals that differ for each file are set once, here.
local loadAs -- in a copy: what dofile gives for the harness and the helpers that are loaded already
arg = { [0] = "tests/zygote.lua" }
dofile = function(path, ...)
    local ready = loadAs and loadAs(path)
    if ready then return ready end
    return realDofile(path, ...)
end
-- The settings that the helpers make for the files that use them.
local function settings()
    local out = {}
    for k, v in pairs(package.loaded) do if type(k) == "string" and k:find("^checkthat%.") and type(v) ~= "table" and type(v) ~= "function" then out[k] = v end end
    return out
end
local function use(from, to)
    for k in pairs(from) do if to[k] == nil then package.loaded[k] = nil end end
    for k, v in pairs(to) do package.loaded[k] = v end
end

realDofile("tests/surface_data.lua").install(tmp)
local ns, test, T, finish, H = realDofile("tests/harness.lua")()
local plain = settings()
local W = realDofile("tests/level9_helpers.lua")(test, T, H, finish)
local helped, forkTests = settings(), H.forkTests
H.forkHeld(9, W.FOREVER)
H.forkHeld(9, W.ERA)
if H.pool.fork then
    for _, client in ipairs({ "forever", "era" }) do H.pool.add({ kind = client .. "||", client = client }) end
end
H.warmGlobals = {}
for k, v in next, _G do H.warmGlobals[k] = v end
collectgarbage("collect"); collectgarbage("collect"); collectgarbage("stop")

local function child(file, part)
    if part then C.setenv("CT_TEST_PART", part, 1) end
    local calibration = file:find("_calibration%.lua$") and split
    if calibration then package.loaded["checkthat.splitCalibration"] = tmp else C.unsetenv("CT_CALIBRATION_DIR") end
    arg[0] = file
    use(helped, plain) -- until the file loads the helpers
    H.forkTests = nil
    local used = {}
    loadAs = function(path)
        if used[path] then return nil end
        used[path] = true
        if path == "tests/harness.lua" then return function() return ns, test, T, finish, H end end
        if path == "tests/level9_helpers.lua" then
            return function(t, ...)
                -- A test that stubs something first (os.getenv, a setting) loads helpers of its own: they read it while they load.
                if t ~= test or H.stubbed() then return realDofile(path)(t, ...) end
                use(plain, helped)
                H.forkTests = forkTests
                return W
            end
        end
    end
    math.randomseed(0) -- the same numbers in each run
    collectgarbage("restart", -1)
    local ok, err = xpcall(function() realDofile(file) end, debug.traceback)
    if not ok then io.stderr:write("luajit: ", tostring(err), "\n"); exit(1) end
    exit(0)
end
-- The exit code of a process that this one started, as a shell gives it.
local function ended(pid)
    local status = ffi.new("int[1]")
    while true do
        local got = C.waitpid(pid, status, 0)
        if got == pid then break end
        if got >= 0 or ffi.errno() ~= 4 then return 1 end -- 4: EINTR
    end
    local code = status[0]
    return code % 128 ~= 0 and 128 + code % 128 or math.floor(code / 256) % 256
end
local function text(path)
    local f = open(path)
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    remove(path)
    return s
end
local taken = 0
-- A small process holds the slot for this worker and says which one it is: a test run inside a test uses that slot too (CT_SLOT_HELD).
local function takeSlot()
    taken = taken + 1
    local mark = ("%s/hold-%d-%d"):format(tmp, C.getpid(), taken)
    local hold = popen(([[m='%s'; python3 tools/slots.py exec "$m.out" sh -c 'printf "%%s" "$CT_SLOT_HELD" > "$0.new"; mv "$0.new" "$0"; exec cat' "$m"; : > "$m.end"]]):format(mark:gsub("'", "'\\''")), "w")
    while true do
        local held = text(mark)
        if held then
            if held ~= "" then C.setenv("CT_SLOT_HELD", held, 1) end
            return hold
        end
        if text(mark .. ".end") then io.stderr:write("no test slot: tools/slots.py ended\n"); C._exit(1) end
        execute("sleep 0.05")
    end
end
local queue = ffi.new("int[2]")
assert(C.pipe(queue) == 0)
local function worker()
    C.close(queue[1])
    if slots and C.getpriority(0, 0) < 10 then C.setpriority(0, 0, 10) end -- as tools/slots.py does for a test process
    local outer, hold, since = os.getenv("CT_SLOT_HELD"), nil, nil
    local buf = ffi.new("char[8]")
    while true do
        if hold and C.time(nil) - since >= 30 then hold:close(); hold = nil end
        if slots and not hold then
            if outer then C.setenv("CT_SLOT_HELD", outer, 1) else C.unsetenv("CT_SLOT_HELD") end
            hold, since = takeSlot(), C.time(nil)
        end
        if C.read(queue[0], buf, 8) ~= 8 then break end
        local entry = files[tonumber(ffi.string(buf, 8))]
        local file, part = entry:match("^(.-)@(.*)$")
        file = file or entry
        local out = tmp .. "/" .. entry:gsub("[%%/]", { ["%"] = "%%", ["/"] = "%s" }) .. ".out"
        local start = C.time(nil)
        C.fflush(nil)
        local pid = C.fork()
        if pid == 0 then
            local fd = C.open(out, ffi.os == "OSX" and 0x601 or 0x241, ffi.cast("int", 384)) -- O_WRONLY|O_CREAT|O_TRUNC, 0600
            C.dup2(fd, 1); C.dup2(fd, 2); C.close(fd); C.close(queue[0])
            if file:find("/test_level9_") or file:find("/test_level10_") then child(file, part) end
            C.unsetenv("CT_CALIBRATION_DIR")
            C.unsetenv("CT_TEST_SURFACES")
            if part then C.setenv("CT_TEST_PART", part, 1) end
            C.execvp("luajit", ffi.new("const char *[3]", { "luajit", file }))
            C._exit(127)
        end
        local code = 1
        if pid > 0 then code = ended(pid)
        else local f = open(out, "w"); f:write("the system refused a new process for this file\n"); f:close() end
        local line = ("%s %d %d\n"):format(entry, code, tonumber(C.time(nil) - start))
        C.write(1, line, #line)
    end
    if hold then hold:close() end
    C._exit(0)
end
local pids, bad = {}, 0
C.fflush(nil)
for _ = 1, workers do
    local pid = C.fork()
    if pid == 0 then worker() end
    if pid > 0 then pids[#pids + 1] = pid else bad = 1 end
end
C.close(queue[0])
if #pids == 0 then C._exit(1) end
-- After the workers started: a long list does not fit in the pipe. When every worker is gone, the write ends this process.
for i = 1, #files do local s = ("%08d"):format(i); assert(C.write(queue[1], s, 8) == 8) end
C.close(queue[1])
for _, pid in ipairs(pids) do if ended(pid) ~= 0 then bad = 1 end end
C._exit(bad)
