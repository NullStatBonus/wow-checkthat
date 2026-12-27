-- tests/zygote.lua and the client pool of tests/harness.lua: a copy of a warmed process gives the result that a process of its own gives.
local ns, test, T, finish, H = dofile("tests/harness.lua")()

local HEAD = 'local ns, test, T, finish, H = dofile("tests/harness.lua")()\n'
local WARM = HEAD .. 'local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)\n'
-- Runs the files with -j 1 and gives { [name] = the lines printed for it }, the whole output and the exit code. More than two level 9
-- files start the warmed process.
local function run(files, env)
    local dir = io.popen("mktemp -d"):read("*l")
    T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
    for name, body in pairs(files) do
        local f = assert(io.open(dir .. "/test_level9_" .. name .. ".lua", "w"))
        f:write((body:gsub("@DIR@", dir)))
        f:close()
    end
    -- A run that waits forever is ended after 60 seconds, with every process it started.
    -- A slot folder of its own: another run on this computer can hold the shared slots for minutes.
    local p = io.popen((env or "") .. " CT_ZYGOTE=1 CT_SLOT_DIR='" .. dir .. "/slots' CT_TEST_DIR='" .. dir .. "' python3 tests/fixtures/limit.py 60 luajit tests/run.lua -j 1 2>&1; echo EXIT:$?")
    local out = p:read("*a")
    p:close()
    return out, tonumber(out:match("EXIT:(%d+)%s*$")), dir
end
local PASS = 'print("1 passed, 0 failed")\n'

test("the warmed process reports every way in which a file or a test can fail", function()
    local out, code = run({
        good = WARM .. 'test("a", function() T.ok(H.stubClient) end) finish()',
        assertion = WARM .. 'test("a", function() T.eq(1, 2) end) finish()',
        cleanup = WARM .. 'test("a", function() T.finally(function() error("broken cleanup") end) end) finish()',
        signal = WARM .. 'local ffi = require("ffi") ffi.cdef("int raise(int s);") test("a", function() ffi.C.raise(9) end) finish()',
        exits = WARM .. 'test("a", function() os.exit(0) end) test("b", function() T.eq(1, 2) end) finish()',
        code = WARM .. 'os.exit(7)',
        load = 'this is not Lua',
        dies = 'local ffi = require("ffi") ffi.cdef("int raise(int s);") ffi.C.raise(9)',
    })
    T.eq(code, 1, out)
    T.ok(out:find("ok    test_level9_good", 1, true), out)
    for _, name in ipairs({ "assertion", "cleanup", "signal", "exits", "code", "load", "dies" }) do
        T.ok(out:find("FAIL  test_level9_" .. name, 1, true), name .. "\n" .. out)
    end
    T.ok(out:find("8 test file(s), 7 failed", 1, true), out)
    T.ok(out:find("signal 9", 1, true), out)
end)

test("a test that ends its copy is not run again", function()
    local out, code, dir = run({ a = PASS, b = PASS,
        c = WARM .. [[test("a", function()
    local seen = io.open("@DIR@/ran")
    if seen then return end
    io.open("@DIR@/ran", "w"):close()
    os.exit(0)
end) finish()]] })
    T.eq(code, 1, out)
    T.ok(out:find("did not finish", 1, true), out)
end)

test("a test run inside a test uses the slot of the warmed process", function()
    local inner = [[
local p = io.popen("CT_TEST_DIR='@DIR@/inner' CT_SLOTS=1 luajit tests/run.lua -j 1 2>&1")
local text = p:read("*a")
assert(text:find("1 test file(s), 0 failed", 1, true), text)
]]
    inner = inner .. 'assert(tonumber(io.popen("python3 -c \\"import os; print(os.getpriority(os.PRIO_PROCESS, 0))\\""):read("*l")) >= 10, "low priority, as tools/slots.py gives")\n'
    local body = 'os.execute("mkdir @DIR@/inner; echo \'print(1)\' > @DIR@/inner/test_a.lua")\n' .. inner .. PASS
    local out, code = run({ a = PASS, b = PASS, c = body }, "CI= CT_SLOTS=1 CT_SLOT_HELD=")
    T.eq(code, 0, out)
end)

test("a bad slot setting ends the run with failures and does not wait", function()
    local out, code = run({ a = PASS, b = PASS, c = PASS }, "CI= CT_SLOTS=abc")
    T.eq(code, 1, out)
    T.ok(out:find("3 failed", 1, true), out)
end)

test("a file reads its own globals and settings in the clients that were built before it", function()
    local out, code = run({ a = PASS,
        b = WARM .. [[FileGlobal = "set"
test("a", function() local _, s = W.at(9, function() return tostring(FileGlobal) end) T.eq(s.detail, "returned [set]") end) finish()]],
        c = HEAD .. [[test("a", function()
    T.eq(package.loaded["checkthat.recordedBundled"], nil)
    T.eq(package.loaded["checkthat.measuredValuesFile"], nil)
end) finish()]] })
    T.eq(code, 0, out)
end)

test("helpers that a test loads after a stub read what the test set", function()
    local out, code = run({ a = PASS, b = PASS, c = HEAD .. [[
test("a", function()
    local getenv, asked = os.getenv, false
    H.stub(os, "getenv", function(key) if key == "CT_CALIBRATION_LOG" then asked = true end return getenv(key) end)
    dofile("tests/level9_helpers.lua")(test, T, H, finish)
    T.ok(asked, "the helpers read the environment again")
end) finish()]] })
    T.eq(code, 0, out)
end)

test("a file whose tests all change a shared table stops running them twice", function()
    local out, code, dir = run({ a = PASS, b = PASS, c = WARM .. [[
local seen = {}
for i = 1, 10 do
    test("t" .. i, function()
        seen[i] = true
        local f = io.open("@DIR@/runs", "a"); f:write("x"); f:close()
    end)
end
T.eq(#seen, 10)
local f = io.open("@DIR@/runs"); local runs = #f:read("*a"); f:close()
T.ok(runs <= 13, runs .. " runs of 10 tests")
local keep, last, fell = {}, 0, false
for i = 1, 200 do -- small objects: the collector does a little work for each one, and starts at twice the memory in use
    for j = 1, 1e5 do keep.last = { i, j } end
    fell = collectgarbage("count") < last
    if fell then break end
    last = collectgarbage("count")
end
T.ok(fell, "the garbage collector runs again")
finish()]] })
    T.eq(code, 0, out)
end)

test("a test that fails in its copy fails, also when its second run would pass", function()
    local out, code = run({ a = PASS, b = PASS, c = WARM .. [[
local seen = {}
test("first run only", function()
    seen.x = true
    local f = io.open("@DIR@/ran")
    if not f then io.open("@DIR@/ran", "w"):close(); error("lost failure") end
end)
finish()]] })
    T.eq(code, 1, out)
    T.ok(out:find("lost failure", 1, true), out)
end)

test("copies stop soon: at once with Blizzard's code, and also after many good copies", function()
    local out, code = run({ a = PASS, b = PASS, c = WARM .. [[
local seen = {}
for i = 1, 6 do
    test("t" .. i, function()
        H.pool.source = true
        seen[i] = true
        local f = io.open("@DIR@/source", "a"); f:write("x"); f:close()
    end)
end
local f = io.open("@DIR@/source"); T.eq(#f:read("*a"), 7, "runs of 6 tests"); f:close()
finish()]], d = WARM .. [[
local seen = {}
H.pool.cold = nil
for i = 1, 12 do
    test("good" .. i, function() H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true }) end)
end
T.ok(H.pool.cold < 0, "the pool gave clients: " .. tostring(H.pool.cold))
for i = 1, 10 do
    test("t" .. i, function()
        seen[i] = true
        local f = io.open("@DIR@/many", "a"); f:write("x"); f:close()
    end)
end
local f = io.open("@DIR@/many"); local runs = #f:read("*a"); f:close()
T.ok(runs <= 13, runs .. " runs of 10 tests")
finish()]] })
    T.eq(code, 0, out)
end)

test("a file on its own runs its first tests without a copy, a warmed process does not wait", function()
    local body = WARM .. [[
local f = io.open("@DIR@/copies", "w")
for i = 1, 8 do test("t" .. i, function() f:write(H.pool.child and "c" or "-"); f:flush() end) end
f:close()
finish()]]
    local out, code, dir = run({ a = PASS, b = PASS, c = body })
    T.eq(code, 0, out)
    local function copies()
        local f = assert(io.open(dir .. "/copies"))
        local text = f:read("*a"); f:close()
        return text
    end
    local function alone(env)
        local ok = os.execute(env .. " luajit '" .. dir .. "/test_level9_c.lua' > /dev/null")
        T.ok(ok == 0 or ok == true, env) -- LuaJIT builds differ in what this returns
    end
    T.eq(copies(), H.pool.fork and "cccccccc" or "--------", "warmed")
    alone("env -u CT_TEST_PART")
    T.eq(copies(), H.pool.fork and "------cc" or "--------", "on its own")
    alone("CT_TEST_PART=1/2")
    T.eq(copies(), "----", "only the tests that run count")
end)

test("a file that ends before its summary fails without a copy too", function()
    local out, code = run({ c = WARM .. 'test("a", function() os.exit(0) end) test("b", function() T.eq(1, 2) end) finish()' })
    T.eq(code, 1, out)
    T.ok(out:find("ended before its summary", 1, true), out)
end)

test("a test cannot change what a later test reads", function()
    local out, code = run({ a = PASS, b = PASS,
        c = WARM .. [[
package.loaded["my.module"] = { value = 1 }
local count = 0
test("module", function() package.loaded["my.module"].value = 2 end)
test("module after", function() T.eq(package.loaded["my.module"].value, 2, "as in one process") end)
test("local", function() count = count + 1 end)
test("local after", function() T.eq(count, 1, "as in one process") end)
finish()]], d = WARM .. [[
test("surface", function()
    local st = H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true })
    T.ok(H.pool.usedKind, "the pool gave this client")
    H.clientSurface("era").game.frames.LeakedFrame = {}
    T.eq(st.surface.game.frames.LeakedFrame, nil, "the client keeps its own data")
end)
finish()]] })
    T.eq(code, 0, out)
end)

finish()
