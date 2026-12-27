-- tests/run.lua: parallel workers (-j N), one block of output for each file, the same summary and exit code for any N.
local ns, test, T, finish = dofile("tests/harness.lua")()

local function run(args, env)
    local p = io.popen((env or "") .. "luajit tests/run.lua " .. args .. " 2>&1; echo EXIT:$?")
    local out = p:read("*a")
    p:close()
    local code = tonumber(out:match("EXIT:(%d+)%s*$"))
    return (out:gsub("EXIT:%d+%s*$", "")), code
end

test("the mutation runner can run an older checkout with a single character test file", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local out, code = run("-j 1 test_level9_character",
        "mkdir '" .. dir .. "/tests' && cp tests/run.lua '" .. dir .. "/tests/' && cd '" .. dir ..
        "' && echo 'print(1)' > tests/test_level9_character.lua && ")
    T.eq(code, 0, out)
    T.ok(out:find("1 test file(s), 0 failed", 1, true), out)
end)

test("run.lua runs every matching file in parallel with the same lines and summary as one at a time", function()
    local serial, c1 = run("-j 1 test_pattern")
    local parallel, c2 = run("-j 4 test_pattern")
    T.eq(c1, 0, serial)
    T.eq(c2, 0, parallel)
    T.eq(serial:match("(%d+ test file%(s%), 0 failed)"), parallel:match("(%d+ test file%(s%), 0 failed)"))
    T.ok(serial:find("ok    test_pattern.lua", 1, true), serial)
    T.ok(parallel:find("ok    test_pattern.lua", 1, true), parallel)
end)

test("run.lua with several files prints one ok line for each file and counts them", function()
    local out, code = run("-j 3 test_lo")
    T.eq(code, 0, out)
    local n = 0
    for _ in ("\n" .. out):gmatch("\nok    test_lo") do n = n + 1 end
    local files = tonumber(io.popen("ls tests/test_lo*.lua | wc -l"):read("*a"))
    T.ok(files >= 2, "the pattern matches more than one file")
    T.eq(n, files, out)
    T.ok(out:find(files .. " test file(s), 0 failed", 1, true), out)
end)

test("two files of the same name keep their own output when they run at the same time", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for name, other in pairs({ a = "b", b = "a" }) do
        os.execute("mkdir '" .. dir .. "/" .. name .. "'")
        local f = assert(io.open(dir .. "/" .. name .. "/test_same.lua", "w"))
        -- Each file ends only after both have written their output.
        f:write(([[
print("output of %s")
print("summary of %s")
io.stdout:flush()
io.open("%s/%s.started", "w"):close()
for _ = 1, 200 do
    local f = io.open("%s/%s.started")
    if f then f:close(); break end
    os.execute("sleep 0.05")
end
os.exit(%d)
]]):format(name, name, dir, name, dir, other, name == "b" and 1 or 0))
        f:close()
    end
    local out, code = run("-j 2", "CT_SLOTS=off CT_TEST_DIR='" .. dir .. "/*' ")
    T.eq(code, 1, out)
    T.ok(out:find("ok    " .. dir .. "/a/test_same.lua summary of a", 1, true), out)
    T.ok(out:find("FAIL  " .. dir .. "/b/test_same.lua\n      output of b\n      summary of b", 1, true), out)
    T.ok(out:find("2 test file(s), 1 failed", 1, true), out)
end)

test("CI partitions include each file once across different worker counts and reject empty jobs", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for i = 1, 7 do
        local f = assert(io.open(dir .. "/test_" .. i .. ".lua", "w"))
        f:write("print(1)")
        f:close()
    end
    local env, seen = "CT_TEST_DIR='" .. dir .. "' ", {}
    for i = 1, 3 do
        local out, code = run("-j " .. i .. " --shard " .. i .. "/3", env)
        T.eq(code, 0, out)
        for name in out:gmatch("ok%s+test_(%d)%.lua") do
            T.ok(not seen[name], out)
            seen[name] = true
        end
    end
    for i = 1, 7 do T.ok(seen[tostring(i)]) end
    for _, bad in ipairs({ "0/3", "4/3", "x/2", "8/8" }) do
        local out, code = run("--shard " .. bad, env)
        T.ok(code ~= 0, out)
    end
end)

test("run.lua keeps running one test of one file by name, and fails on a name no file has", function()
    local out, code = run("test_pattern \"zzz no such test\"")
    T.eq(code, 1)
    T.ok(out:find("no test matches", 1, true), out)
end)

test("run.lua ignores an inherited test name without a name argument", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local f = assert(io.open(dir .. "/test_filter.lua", "w"))
    f:write('assert(arg[1] == nil)\nprint("1 passed")\n')
    f:close()
    local out, code = run("-j 1 test_filter", "CT_TEST_DIR='" .. dir .. "' CT_RUN_TESTNAME='zzz no such test' ")
    T.eq(code, 0, out)
    T.ok(out:find("ok    test_filter.lua", 1, true), out)
end)

test("the character suite keeps the old file and name filters across parallel parts", function()
    local out, code = run("-j 2 tests/test_level9_character.lua 'item locations resolve recorded stack limits'")
    T.eq(code, 0, out)
    T.ok(out:find("test_level9_character_units.lua", 1, true), out)
    T.ok(out:find("1 passed, 0 failed", 1, true), out)
    T.ok(out:find("3 skipped", 1, true), out)
end)

test("run.lua refuses -j without a number of 1 or more", function()
    local out, code = run("-j 0 test_pattern")
    T.eq(code, 2, out)
    T.ok(out:find("-j needs a number", 1, true), out)
    local _, code2 = run("-j")
    T.eq(code2, 2)
end)

test("run.lua refuses CT_JOBS that is not a number of 1 or more, as it refuses -j", function()
    for _, v in ipairs({ "0", "-2", "abc", "1.5" }) do
        local out, code = run("test_pattern", "CT_JOBS=" .. v .. " ")
        T.eq(code, 2, v .. ": " .. out)
        T.ok(out:find("CT_JOBS needs a number", 1, true), out)
    end
    local out, code = run("test_pattern", "CT_JOBS=2 ")
    T.eq(code, 0, out)
    T.ok(not out:find("xargs:", 1, true), "xargs gave no warning (-I{} without -n): " .. out)
end)

test("run.lua forwards source paths only to opted-in workers", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local f = assert(io.open(dir .. "/test_source.lua", "w"))
    f:write([[
local enabled = os.getenv("CT_UI_SOURCE_ALLOW_TESTS") == "1"
assert(os.getenv("CT_UI_SOURCE_ERA") == (enabled and "era path" or nil))
assert(os.getenv("CT_UI_SOURCE_FOREVER") == (enabled and "forever path" or nil))
print("1 passed")
]])
    f:close()
    for _, opt in ipairs({ "0", "1" }) do
        local out, code = run("-j 1", "CT_TEST_DIR='" .. dir .. "' CT_UI_SOURCE_ERA='era path' CT_UI_SOURCE_FOREVER='forever path' CT_UI_SOURCE_ALLOW_TESTS=" .. opt .. " ")
        T.eq(code, 0, out)
    end
end)

test("run.lua fails a file over the time limit by name, and only when a limit is set", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for name, body in pairs({ ["test_quick.lua"] = 'print("1 passed")', ["test_slow.lua"] = 'os.execute("sleep 3") print("1 passed")' }) do
        local f = assert(io.open(dir .. "/" .. name, "w")); f:write(body, "\n"); f:close()
    end
    local out, code = run("-j 2", "CT_TEST_DIR='" .. dir .. "' CT_TIME_LIMIT=1 ")
    T.eq(code, 1, out)
    T.ok(out:find("FAIL  test_slow%.lua\n%s+FAIL  took %d+ seconds, more than the limit of 1"), out)
    T.ok(out:find("ok    test_quick", 1, true) and out:find("slowest:\n%s+%d+ s  test_slow%.lua"), out)
    out, code = run("-j 2", "CT_TEST_DIR='" .. dir .. "' ")
    T.eq(code, 0, out)
    T.ok(not out:find("slowest", 1, true), out)
end)

test("a wait for a test slot does not count as test time", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for _, name in ipairs({ "test_a.lua", "test_b.lua" }) do
        local f = assert(io.open(dir .. "/" .. name, "w")); f:write('os.execute("sleep 2") print("1 passed")\n'); f:close()
    end
    -- One slot: the second file waits 2 seconds, then runs for 2.
    local out, code = run("-j 2", "CI= CT_SLOTS=1 CT_SLOT_HELD= CT_SLOT_DIR='" .. dir .. "/slots' CT_TEST_DIR='" .. dir .. "' CT_TIME_LIMIT=3 ")
    T.eq(code, 0, out)
end)

test("run.lua falls back to getconf when nproc and sysctl are unavailable", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local function command(name, body)
        local file = assert(io.open(dir .. "/" .. name, "w"))
        file:write("#!/bin/sh\n", body, "\n")
        file:close()
        local ok = os.execute("chmod +x '" .. dir .. "/" .. name .. "'")
        assert(ok == 0 or ok == true)
    end
    command("nproc", "exit 1")
    command("sysctl", "exit 1")
    command("getconf", '[ "$1" = _NPROCESSORS_ONLN ] && echo 12')
    command("xargs", 'echo "$2" > "' .. dir .. '/jobs"; PATH=${PATH#*:} exec xargs "$@"')
    local env = "CT_JOBS= PATH='" .. dir .. "':$PATH "
    for args, expected in pairs({ test_pattern = "8", ["-j 1 test_pattern"] = "1" }) do
        local out, code = run(args, env)
        T.eq(code, 0, out)
        local file = assert(io.open(dir .. "/jobs"))
        T.eq(file:read("*l"), expected)
        file:close()
    end
end)

test("level 9 batches prepare fresh client data and preserve isolated surfaces", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for i = 1, 5 do
        local file = assert(io.open(dir .. "/test_level9_surface_" .. i .. ".lua", "w"))
        file:write([[
local _, _, _, _, H = dofile("tests/harness.lua")()
local prepared = pcall(require, "string.buffer")
for _, client in ipairs({"era", "forever"}) do
    local key = ".\0" .. client
    assert((H.surfaceCache().entries[key] ~= nil) == prepared, "unexpected surface preparation")
    local s = H.clientSurface(client)
    assert(s.widgets.Frame and s.widgetsByLower.frame == s.widgets.Frame)
    s.game.frames.LeakedFrame = {}
    assert(not H.clientSurface(client).game.frames.LeakedFrame)
    assert(not pcall(H.clientSurface, client, os.getenv("CT_TEST_DIR")))
end
print("1 passed")
]])
        file:close()
    end
    local out, code = run("-j 2", "CT_TEST_DIR='" .. dir .. "' CT_TEST_SURFACES=stale ")
    T.eq(code, 0, out)
    T.ok(out:find("5 test file(s), 0 failed", 1, true), out)
end)

test("calibration jobs use fresh inputs and keep worker changes isolated", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for i = 1, 3 do
        local file = assert(io.open(dir .. "/test_" .. i .. "_calibration.lua", "w"))
        file:write([[
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local root = assert(os.getenv("CT_CALIBRATION_DIR"))
assert(root ~= "stale" and root ~= "")
local sample = W.calibration()
local st = { surface = { client = "era", build = H.clientSurface("era", ".").build } }
local row = sample(st, "U7")
assert(row.n == 2)
row.n = 0
assert(W.calibration()(st, "U7").n == 2)
local forever = { surface = { client = "forever", build = H.clientSurface("forever", ".").build } }
local _, origin = sample(forever, "U7")
assert(origin == "1.60.1.71427")
T.raises(function() sample(st, "../U7") end, "missing measurement")
print("1 passed")
]])
        file:close()
    end
    local out, code = run("-j 2", "CT_TEST_DIR='" .. dir .. "' CT_CALIBRATION_DIR=stale ")
    T.eq(code, 0, out)
    T.ok(out:find("3 test file(s), 0 failed", 1, true), out)
end)

test("run.lua fails and names a test file that never reports a result", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local function put(name, body) local f = assert(io.open(dir .. "/" .. name, "w")); f:write(body); f:close() end
    put("test_fine.lua", 'print("1 passed")\n')
    -- kills the shell that runs it, so the job never prints its "file code" line (as when the job is killed)
    put("test_vanish.lua", 'os.execute("kill -9 $(ps -o ppid= -p $PPID)")\nprint("1 passed")\n')
    local out, code = run("-j 1", "CT_TEST_DIR='" .. dir .. "' ")
    T.eq(code, 1, out)
    T.ok(out:find("never reported a result: [^\n]*test_vanish%.lua"), out)
    T.ok(not out:find("ok    test_vanish", 1, true), out)
end)

test("a very large test file runs in parts: each test runs once, a failure is kept and the file counts once", function()
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    local function put(broken)
        local f = assert(io.open(dir .. "/test_big.lua", "w"))
        f:write("local _, test, T, finish = dofile('tests/harness.lua')()\n")
        for i = 1, 10 do
            f:write(("test('case %d', function() local f = io.open(%q, 'a'); f:write('<%d>'); f:close(); T.ok(%d ~= %d) end)\n")
                :format(i, dir .. "/seen", i, i, broken))
        end
        f:write("finish()\n--" .. ("x"):rep(300000) .. "\n")
        f:close()
    end
    put(0)
    local env = "CT_TEST_DIR='" .. dir .. "' "
    local out, code = run("-j 2", env)
    T.eq(code, 0, out)
    T.ok(out:find("test_big.lua@1-4", 1, true), out)
    T.ok(out:find("1 test file(s), 0 failed", 1, true), out)
    local seen = io.open(dir .. "/seen"):read("*a")
    for i = 1, 10 do T.eq(select(2, seen:gsub("<" .. i .. ">", "")), 1, seen) end
    put(7)
    out, code = run("-j 2", env)
    T.eq(code, 1, out)
    T.ok(out:find("1 test file(s), 1 failed", 1, true), out)
end)

finish()
