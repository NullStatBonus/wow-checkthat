-- tests/run.lua: parallel workers (-j N), one block of output for each file, the same summary and exit code for any N.
local ns, test, T, finish = dofile("tests/harness.lua")()

local function run(args)
    local p = io.popen("luajit tests/run.lua " .. args .. " 2>&1; echo EXIT:$?")
    local out = p:read("*a")
    p:close()
    local code = tonumber(out:match("EXIT:(%d+)%s*$"))
    return (out:gsub("EXIT:%d+%s*$", "")), code
end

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

test("run.lua keeps running one test of one file by name, and fails on a name no file has", function()
    local out, code = run("test_pattern \"zzz no such test\"")
    T.eq(code, 1)
    T.ok(out:find("no test matches", 1, true), out)
end)

test("run.lua refuses -j without a number of 1 or more", function()
    local out, code = run("-j 0 test_pattern")
    T.eq(code, 2, out)
    T.ok(out:find("-j needs a number", 1, true), out)
    local _, code2 = run("-j")
    T.eq(code2, 2)
end)

finish()
