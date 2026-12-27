-- Runs the entries of a test run in copies of one warmed process (tests/run.lua starts it).
-- luajit tests/zygote.lua TMP WORKERS SLOTS(true|false) SPLIT(true|false) < files.txt
-- The parent loads the harness and builds the clients that most level 9 files need. Each worker takes entries from one shared queue, so the
-- biggest still start first. A level 9 file runs in a fork of the warmed process, any other file in a luajit of its own. A worker holds one
-- test slot (tools/slots.py) while it runs.
local tmp, workers, slots, split = arg[1], tonumber(arg[2]), arg[3] == "true", arg[4] == "true"
local ffi = require("ffi")
ffi.cdef[[
int fork(void); int waitpid(int pid, int *status, int options); void _exit(int code); int pipe(int fd[2]);
long read(int fd, void *buf, size_t n); long write(int fd, const void *buf, size_t n); int close(int fd);
int open(const char *path, int flags, ...); int dup2(int from, int to); int fflush(void *file);
int setenv(const char *name, const char *value, int over); int unsetenv(const char *name); long time(long *t); int getpid(void);
int execvp(const char *file, const char *const argv[]);
]]
local C = ffi.C
local files = {}
for line in io.lines() do files[#files + 1] = line end
local realDofile, exit, popen, open, execute = dofile, os.exit, io.popen, io.open, os.execute
arg = { [0] = "tests/zygote.lua" }
if os.getenv("CT_UI_SOURCE_ALLOW_TESTS") ~= "1" then C.unsetenv("CT_UI_SOURCE_ERA"); C.unsetenv("CT_UI_SOURCE_FOREVER") end
C.unsetenv("CT_TEST_PART")
C.setenv("CT_TEST_SURFACES", tmp, 1)
if split then C.setenv("CT_CALIBRATION_DIR", tmp, 1) else C.unsetenv("CT_CALIBRATION_DIR") end

realDofile("tests/surface_data.lua").install(tmp)
local ns, test, T, finish, H = realDofile("tests/harness.lua")()
local W = realDofile("tests/level9_helpers.lua")(test, T, H, finish)
H.forkHeld(9, W.FOREVER)
H.forkHeld(9, W.ERA)
if H.pool and H.pool.add then
    for _, client in ipairs({ "forever", "era" }) do H.pool.add({ kind = client .. "||", client = client }) end
end
collectgarbage("collect"); collectgarbage("collect"); collectgarbage("stop")

local queue = ffi.new("int[2]")
assert(C.pipe(queue) == 0)
for i = 1, #files do local s = ("%08d"):format(i); assert(C.write(queue[1], s, 8) == 8) end
C.close(queue[1])

local function child(file, part)
    if part then C.setenv("CT_TEST_PART", part, 1) end
    local calibration = file:find("_calibration%.lua$") and split
    if calibration then package.loaded["checkthat.splitCalibration"] = tmp else C.unsetenv("CT_CALIBRATION_DIR") end
    arg = { [0] = file }
    local used = {}
    dofile = function(path, ...)
        if not used[path] then
            used[path] = true
            if path == "tests/harness.lua" then return function() return ns, test, T, finish, H end end
            if path == "tests/level9_helpers.lua" then
                local make
                return function(t, ...)
                    if t == test then return W end
                    make = realDofile(path)
                    return make(t, ...)
                end
            end
        end
        return realDofile(path, ...)
    end
    math.randomseed(C.getpid())
    collectgarbage("restart", -1)
    local ok, err = xpcall(function() realDofile(file) end, debug.traceback)
    if not ok then io.stderr:write("luajit: ", tostring(err), "\n"); exit(1) end
    exit(0)
end
local function worker()
    local hold
    if slots then -- a small process holds the slot for this worker
        local mark = ("%s/hold-%d"):format(tmp, C.getpid())
        hold = popen("exec python3 tools/slots.py exec " .. mark .. " cat", "w")
        while true do local f = open(mark); if f then f:close(); break end; ffi.C.fflush(nil); execute("sleep 0.05") end
    end
    local buf, status = ffi.new("char[8]"), ffi.new("int[1]")
    while C.read(queue[0], buf, 8) == 8 do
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
        while C.waitpid(pid, status, 0) < 0 and ffi.errno() == 4 do end
        local code = status[0]
        code = code % 128 ~= 0 and 128 + code % 128 or math.floor(code / 256) % 256
        local line = ("%s %d %d\n"):format(entry, code, tonumber(C.time(nil) - start))
        C.write(1, line, #line)
    end
    if hold then hold:close() end
    C._exit(0)
end
local pids = {}
C.fflush(nil)
for i = 1, workers do local pid = C.fork(); if pid == 0 then worker() end; pids[i] = pid end
C.close(queue[0])
local status = ffi.new("int[1]")
local bad = 0
for _, pid in ipairs(pids) do while C.waitpid(pid, status, 0) < 0 and ffi.errno() == 4 do end; if status[0] ~= 0 then bad = 1 end end
C._exit(bad)
