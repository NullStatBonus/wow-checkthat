-- Usage (from the project root): luajit tests/run.lua [-j N] [--shard I/N] [--addon] [file-pattern [test-name]]
-- Runs every tests/test_*.lua whose name contains the optional pattern, each in its own
-- process so tests cannot leak state into each other. Files run in parallel (-j N workers; default: the number of
-- cores, at most 8, or CT_JOBS); -j 1 runs them one at a time. Each file's output prints as one block when the file
-- ends. Prints failures in full, a summary, and exits non-zero if anything failed.
-- CT_TIME_LIMIT=N also fails a file (or a part of a very large one) that takes more than N seconds, and lists the slowest ones.
local args = {}
io.stdout:setvbuf("line") -- Show completed files immediately in CI, even when redirected.
local addonOnly = false
local function jobCount(v) local n = tonumber(v); if n and n >= 1 and n == math.floor(n) then return n end end
local jobs, shard, count
do
    local env = os.getenv("CT_JOBS")
    if env and env ~= "" then
        jobs = jobCount(env)
        if not jobs then print("CT_JOBS needs a number of 1 or more"); os.exit(2) end
    end
end
do
    local i = 1
    while arg and arg[i] do
        if arg[i] == "-j" then
            jobs = jobCount(arg[i + 1])
            if not jobs then print("-j needs a number of 1 or more"); os.exit(2) end
            i = i + 2
        elseif arg[i] == "--shard" then
            local a, b = (arg[i + 1] or ""):match("^(%d+)/(%d+)$")
            shard, count = jobCount(a), jobCount(b)
            if not shard or not count or shard > count then print("--shard needs I/N with 1 <= I <= N"); os.exit(2) end
            i = i + 2
        elseif arg[i] == "--addon" then
            addonOnly = true
            i = i + 1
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
    jobs = jobCount(readCmd("nproc 2>/dev/null"))
        or jobCount(readCmd("sysctl -n hw.ncpu 2>/dev/null"))
        or jobCount(readCmd("getconf _NPROCESSORS_ONLN 2>/dev/null")) or 2
    if jobs > MAX_JOBS then jobs = MAX_JOBS end
end

-- CT_TEST_DIR: another folder of test_*.lua files (tests/test_runner.lua points it at fixtures of its own)
local dir = os.getenv("CT_TEST_DIR") or "tests"
local files = {}
-- --addon skips pure fake-client, CTProbe and runner-meta suites (for CheckThat/ mutation runs, #439).
local function isNonAddon(path)
    local base = path:match("[^/]+$") or path
    return base:find("^test_ctprobe") ~= nil
        or base:find("^test_level8") ~= nil
        or base:find("^test_level9_") ~= nil or base:find("^test_level10_") ~= nil
        or base:find("^test_fake_") ~= nil
        or base == "test_entries.lua"
        or base == "test_runner.lua"
        or base == "test_zygote.lua"
end
local ls = io.popen("ls " .. dir .. "/test_*.lua 2>/dev/null")
for line in ls:lines() do
    local matches = not pattern or line:find(pattern, 1, true)
    -- Mutation comparisons also use this runner on revisions before the suite was split.
    local parts = line == "tests/test_level9_character.lua" and not addonOnly and loadfile("tests/character/parts.lua")
    if parts then
        for _, path in ipairs(parts()) do
            if matches or path:find(pattern, 1, true) then files[#files + 1] = path end
        end
    elseif matches and (not addonOnly or not isNonAddon(line)) then
        files[#files + 1] = line
    end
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
-- A very large file runs in parts, side by side: "path@2/4" runs every fourth test of the file, from the second (tests/harness.lua reads
-- CT_TEST_PART). One file used to keep the whole run waiting. A run by test name stays whole.
local PART_BYTES = 90000
local sizes, whole = {}, files
files = {}
for _, file in ipairs(whole) do
    local size = sizeOf(file)
    local parts = testName and 1 or math.min(8, math.ceil(size / PART_BYTES))
    if parts <= 2 then files[#files + 1] = file; sizes[file] = size
    else
        for i = 1, parts do
            local entry = ("%s@%d/%d"):format(file, i, parts)
            files[#files + 1] = entry
            sizes[entry] = size / parts
        end
    end
end
local function pathOf(entry) return (entry:gsub("@%d+/%d+$", "")) end
-- The output file of an entry, one for each path: two folders can hold a file of the same name. The job script makes the same name.
local function outOf(entry) return (entry:gsub("[%%/]", { ["%"] = "%%", ["/"] = "%s" })) .. ".out" end
-- The name to print: the file name, or the whole path when another file of this run has the same name.
local sameName = {}
for _, path in ipairs(whole) do
    local base = path:match("[^/]+$")
    sameName[base] = (sameName[base] or 0) + 1
end
local function nameOf(entry)
    local path = pathOf(entry)
    local base = path:match("[^/]+$")
    return (sameName[base] > 1 and path or base) .. (entry:match("@%d+/%d+$") or ""):gsub("/", "-")
end
local function distinct(list)
    local seen, n = {}, 0
    for _, entry in ipairs(list) do
        local path = entry:gsub("@.*", "")
        if not seen[path] then seen[path] = true; n = n + 1 end
    end
    return n
end
table.sort(files, function(a, b)
    local sa, sb = sizes[a], sizes[b]
    if sa ~= sb then return sa > sb end
    return a < b
end)
-- Same ordering on every CI host, independent of local process count.
if shard then
    if count > #files then print("more shards than test files"); os.exit(2) end
    local selected = {}
    for i = shard, #files, count do selected[#selected + 1] = files[i] end
    files = selected
end

-- One shell script runs a file and writes its output to a temp file; xargs keeps N of them going and each prints one
-- short "file exit-code" line when it ends. Output is read from the temp files, so blocks never interleave.
local tmp = readCmd("mktemp -d"):gsub("%s+$", "")
local function shq(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
assert(tmp ~= "", "missing temporary directory")
local calibrationFiles, level9Files = 0, 0
for _, file in ipairs(files) do
    if (file:match("/test_level9_") or file:match("/test_level10_")) then level9Files = level9Files + 1 end
    if pathOf(file):match("_calibration%.lua$") then calibrationFiles = calibrationFiles + 1 end
end
-- A single wave can read the source concurrently without waiting for preparation.
local prepare = calibrationFiles > jobs
if prepare then
    local ok = os.execute("luajit tests/calibration_data.lua " .. shq(tmp))
    if ok ~= 0 and ok ~= true then
        os.execute("rm -rf " .. shq(tmp))
        error("calibration data preparation failed")
    end
end
local surfaces = level9Files > 2 * jobs and pcall(require, "string.buffer")
if surfaces then
    local ok, err = pcall(function() dofile("tests/surface_data.lua").prepare(tmp) end)
    if not ok then
        os.execute("rm -rf " .. shq(tmp))
        error(err)
    end
end
local script = tmp .. "/job.sh"
local sf = assert(io.open(script, "w"))
sf:write([[
entry=$1
slots=$5
f=${1%@*}
unset CT_TEST_PART
case "$entry" in *@*) export CT_TEST_PART="${entry##*@}" ;; esac
unset CT_CALIBRATION_DIR
case "$f" in
    *_calibration.lua) if [ "$3" = true ]; then export CT_CALIBRATION_DIR="$2"; fi ;;
esac
out="$2/$(printf '%s\n' "$entry" | sed 's/%/%%/g; s|/|%s|g').out"
if [ "$CT_UI_SOURCE_ALLOW_TESTS" != 1 ]; then
    unset CT_UI_SOURCE_ERA CT_UI_SOURCE_FOREVER
fi
case "$f:$4" in
    */test_level9_*.lua:true|*/test_level10_*.lua:true)
        export CT_TEST_SURFACES="$2"
        set -- -e 'dofile("tests/surface_data.lua").install(os.getenv("CT_TEST_SURFACES"))' ;;
    *) set -- ;;
esac
if [ -n "${CT_CALIBRATION_DIR:-}" ]; then
    set -- -e 'package.loaded["checkthat.splitCalibration"] = os.getenv("CT_CALIBRATION_DIR")' "$@"
fi
if [ -n "${CT_RUN_TESTNAME+x}" ]; then set -- "$@" "$f" "$CT_RUN_TESTNAME"; else set -- "$@" "$f"; fi
start=$(date +%s)
if [ "$slots" = true ]; then
    # waits for a test slot, notes the time, then becomes luajit: a wait on a busy computer is no slow test
    CT_START=$out.start python3 tools/slots.py exec "$out" sh -c 'date +%s > "$CT_START"; exec luajit "$@"' sh "$@"
else
    luajit "$@" >"$out" 2>&1
fi
code=$?
if [ -s "$out.start" ]; then start=$(cat "$out.start"); fi
echo "$entry $code $(($(date +%s) - start))"
]])
sf:close()
local list = assert(io.open(tmp .. "/files.txt", "w"))
for _, file in ipairs(files) do list:write(file, "\n") end
list:close()

-- All runs on this computer share the test slots of tools/slots.py. CI has the machine to itself.
local slots = os.getenv("CT_SLOTS") or ""
slots = slots ~= "off" and slots ~= "0" and (slots ~= "" or (os.getenv("CI") or "") == "")
    and readCmd("test -f tools/slots.py && python3 -c 'print(1)' 2>/dev/null"):find("1", 1, true) ~= nil
local env = "export CT_SLOT_NOTICE=" .. shq(tmp .. "/slot-notice") .. "; "
env = env .. (testName and ("CT_RUN_TESTNAME=" .. shq(testName) .. " ") or "unset CT_RUN_TESTNAME; ")
-- -I{} runs one file for each line (it implies one argument at a time). The last line is xargs' own exit code: it stops early
-- (125 and up) when a job is killed by a signal, and io.popen's close does not give the code in LuaJIT.
-- With enough level 9 files a warmed process runs them in copies of itself (tests/zygote.lua). CT_ZYGOTE=0 turns it off.
local zygote = io.open("tests/zygote.lua") -- tools/mutate.py puts this runner in an older tree without it
if zygote then zygote:close() end
local warm = zygote and surfaces and not testName and os.getenv("CT_ZYGOTE") ~= "0" and os.getenv("CT_FORK") ~= "0" and pcall(require, "ffi")
local p = warm and io.popen(env .. "luajit tests/zygote.lua " .. shq(tmp) .. " " .. jobs .. " " .. tostring(slots) .. " " .. tostring(prepare) .. " < " .. shq(tmp .. "/files.txt") .. "; echo \"xargs-exit $?\"")
    or io.popen(env .. "xargs -P " .. jobs .. " -I{} sh " .. shq(script) .. " {} " .. shq(tmp) .. " " .. tostring(prepare) .. " " .. tostring(surfaces) .. " " .. tostring(slots) .. " < " .. shq(tmp .. "/files.txt") .. "; echo \"xargs-exit $?\"")

local limit = jobCount(os.getenv("CT_TIME_LIMIT"))
local times = {}
local failed, skipped, ran = {}, 0, 0
local reported, xargsExit = {}, nil
for line in p:lines() do
    local file, code, seconds = line:match("^(%S+) (%d+) (%d+)$")
    local x = line:match("^xargs%-exit (%d+)$")
    if x then
        xargsExit = tonumber(x)
    elseif file then
        reported[file] = true
        code = tonumber(code)
        local name = nameOf(file)
        local f = io.open(tmp .. "/" .. outOf(file), "rb")
        local out = f and f:read("*a") or ""
        if f then f:close() end
        out = out:gsub("%s+$", "")
        times[#times + 1] = { name = name, seconds = tonumber(seconds) }
        if code == 0 and limit and tonumber(seconds) > limit then
            code, out = 1, ("FAIL  took %s seconds, more than the limit of %d"):format(seconds, limit)
        end
        if code == 0 and not out:find("%d+ passed") then
            local source = io.open(pathOf(file), "rb")
            if source then
                if source:read("*a"):find("tests/harness.lua", 1, true) then
                    code, out = 1, out .. "\nFAIL  the file ended before its summary: something called os.exit"
                end
                source:close()
            end
        end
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

if limit then
    table.sort(times, function(a, b) return a.seconds > b.seconds end)
    print("\nslowest:")
    for i = 1, math.min(10, #times) do print(("%5d s  %s"):format(times[i].seconds, times[i].name)) end
end

-- A file that never reported (its job was killed, or xargs stopped before it) did not pass.
local missing = {}
for _, file in ipairs(files) do if not reported[file] then missing[#missing + 1] = nameOf(file) end end
if #missing > 0 then
    print(("FAIL  %d test file(s) never reported a result: %s"):format(#missing, table.concat(missing, ", ")))
    for _, name in ipairs(missing) do failed[#failed + 1] = name end
end
if xargsExit ~= 0 then
    print(("FAIL  the test jobs stopped early (xargs exit %s)"):format(tostring(xargsExit)))
    if #failed == 0 then failed[#failed + 1] = "xargs" end
end

if testName and ran == 0 and #failed == 0 then
    print(("no test matches '%s'"):format(testName))
    os.exit(1)
end
print(("\n%d test file(s), %d failed%s"):format(distinct(files) - skipped, distinct(failed), skipped > 0 and (", %d skipped (no matching test)"):format(skipped) or ""))
os.exit(#failed == 0 and 0 or 1)
