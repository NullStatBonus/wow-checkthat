-- Usage (from the project root): luajit tests/run.lua [-j N] [file-pattern [test-name]]
-- Runs every tests/test_*.lua whose name contains the optional pattern, each in its own
-- process so tests cannot leak state into each other. Files run in parallel (-j N workers; default: the number of
-- cores, at most 8, or CT_JOBS); -j 1 runs them one at a time. Each file's output prints as one block when the file
-- ends. Prints failures in full, a summary, and exits non-zero if anything failed.
local args = {}
local jobs = tonumber(os.getenv("CT_JOBS") or "")
do
    local i = 1
    while arg and arg[i] do
        if arg[i] == "-j" then
            jobs = tonumber(arg[i + 1])
            if not jobs or jobs < 1 then print("-j needs a number of 1 or more"); os.exit(2) end
            i = i + 2
        else
            args[#args + 1] = arg[i]
            i = i + 1
        end
    end
end
local pattern = args[1]
local testName = args[2] -- passed to each file, which runs only tests whose name contains it
local NO_MATCH = 3 -- a file where testName matched no test (H.NO_MATCH)
local MAX_JOBS = 8

local function readCmd(cmd)
    local p = io.popen(cmd)
    local text = p:read("*a")
    p:close()
    return text
end

if not jobs then
    jobs = tonumber(readCmd("nproc 2>/dev/null"):match("%d+")) or tonumber(readCmd("sysctl -n hw.ncpu 2>/dev/null"):match("%d+")) or 2
    if jobs > MAX_JOBS then jobs = MAX_JOBS end
end

local files = {}
local ls = io.popen("ls tests/test_*.lua 2>/dev/null")
for line in ls:lines() do
    if not pattern or line:find(pattern, 1, true) then files[#files + 1] = line end
end
ls:close()

if #files == 0 then
    print("no tests match" .. (pattern and (" '" .. pattern .. "'") or ""))
    os.exit(1)
end

-- The biggest files start first, so the last one to finish is not a long file that started late.
local function sizeOf(path)
    local f = io.open(path, "rb")
    if not f then return 0 end
    local n = f:seek("end")
    f:close()
    return n
end
local order = {}
for i, file in ipairs(files) do order[i] = file end
table.sort(order, function(a, b)
    local sa, sb = sizeOf(a), sizeOf(b)
    if sa ~= sb then return sa > sb end
    return a < b
end)

-- One shell script runs a file and writes its output to a temp file; xargs keeps N of them going and each prints one
-- short "file exit-code" line when it ends. Output is read from the temp files, so blocks never interleave.
local tmp = readCmd("mktemp -d"):gsub("%s+$", "")
local script = tmp .. "/job.sh"
local sf = assert(io.open(script, "w"))
sf:write([[
f=$1
out="$2/$(basename "$f").out"
if [ -n "${CT_RUN_TESTNAME+x}" ]; then
    env -u CT_UI_SOURCE_ERA -u CT_UI_SOURCE_FOREVER luajit "$f" "$CT_RUN_TESTNAME" >"$out" 2>&1
else
    env -u CT_UI_SOURCE_ERA -u CT_UI_SOURCE_FOREVER luajit "$f" >"$out" 2>&1
fi
echo "$f $?"
]])
sf:close()
local list = assert(io.open(tmp .. "/files.txt", "w"))
for _, file in ipairs(order) do list:write(file, "\n") end
list:close()

local function shq(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
local env = testName and ("CT_RUN_TESTNAME=" .. shq(testName) .. " ") or ""
local p = io.popen(env .. "xargs -P " .. jobs .. " -n 1 -I{} sh " .. shq(script) .. " {} " .. shq(tmp) .. " < " .. shq(tmp .. "/files.txt"))

local failed, skipped, ran = {}, 0, 0
for line in p:lines() do
    local file, code = line:match("^(%S+) (%d+)$")
    if file then
        code = tonumber(code)
        local name = file:match("[^/]+$")
        local f = io.open(tmp .. "/" .. name .. ".out", "rb")
        local out = f and f:read("*a") or ""
        if f then f:close() end
        out = out:gsub("%s+$", "")
        if testName and code == NO_MATCH then
            skipped = skipped + 1
        elseif code == 0 then
            ran = ran + 1
            print(("ok    %-24s %s"):format(name, out:match("[^\n]*$")))
        else
            print(("FAIL  %s"):format(name))
            print((out:gsub("[^\n]*\n?", "      %0")))
            failed[#failed + 1] = name
        end
    end
end
p:close()
os.execute("rm -rf " .. shq(tmp))

if testName and ran == 0 and #failed == 0 then
    print(("no test matches '%s'"):format(testName))
    os.exit(1)
end
print(("\n%d test file(s), %d failed%s"):format(#files - skipped, #failed, skipped > 0 and (", %d skipped (no matching test)"):format(skipped) or ""))
os.exit(#failed == 0 and 0 or 1)
