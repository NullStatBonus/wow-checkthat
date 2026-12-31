-- The harness's own assertions and runner behavior.
local ns, test, T, finish, H = dofile("tests/harness.lua")()

local SMALL = 1000000 -- a small budget, so a runaway loop trips it in a few milliseconds
local function msg(fn, ...) local ok, err = pcall(fn, ...); assert(not ok, "expected a failure"); return tostring(err) end

-- Runs a Lua file under luajit in its own process; returns its output and exit code.
local function run(body, arg1)
    local path = os.tmpname()
    local f = assert(io.open(path, "w")); f:write(body); f:close()
    local p = io.popen("luajit " .. path .. (arg1 and (" '" .. arg1 .. "'") or "") .. " 2>&1; echo EXIT:$?")
    local out = p:read("*a"); p:close(); os.remove(path)
    return out, tonumber(out:match("EXIT:(%d+)%s*$"))
end
local PRE = 'local ns, test, T, finish, H = dofile("tests/harness.lua")()\n'

test("basic frame parent walks stop at the root", function()
    T.finally(H.snapshot())
    H.stubClient()
    local p = CreateFrame("Frame", nil, UIParent)
    T.eq(CreateFrame("Frame", nil, p):GetParent(), p)
    T.eq(p:GetParent(), UIParent)
    T.eq(p:GetFrameLevel(), 1)
    T.eq(CreateFrame("Frame", nil, p):GetFrameLevel(), 2)
    T.eq(UIParent:GetParent(), nil)
end)

test("basic frames distinguish missing fields and children from chainable methods", function()
    T.finally(H.snapshot())
    H.stubClient()
    local frame = CreateFrame("Frame")
    T.eq(frame.primary, nil)
    T.eq(frame[1], nil)
    T.eq(frame.ScrollBar, nil)
    frame.ScrollBar = CreateFrame("Slider", nil, frame)
    T.eq(frame.ScrollBar:GetParent(), frame)
    frame:GetNormalTexture():SetTexCoord(0, 1, 0, 1)
end)

test("required simulator modules surface missing files and compiler errors", function()
    for _, reason in ipairs({ "missing file", "more than 200 local variables" }) do
        local out, code = run([[
local original = loadfile
loadfile = function(path, ...)
    if path:match("/fake_character%.lua$") then return nil, path .. ": " .. arg[1] end
    return original(path, ...)
end
]] .. PRE .. [[
H.stubClient({ client = "era", widgets = true, gameData = true, level8 = true, level9 = true })
]], reason)
        T.ok(code ~= 0 and out:find("fake_character.lua: " .. reason, 1, true), out)
    end
end)

test("H.budgeted stops a runaway script, passes a normal one and puts the JIT and the hook back", function()
    local hookBefore = debug.gethook()
    local ok, v = H.budgeted(SMALL, function(a) return a + 1 end, 41)
    T.eq(ok, true); T.eq(v, 42)
    local bad, err = H.budgeted(SMALL, function() while true do end end)
    T.eq(bad, false); T.ok(tostring(err):find("script ran too long", 1, true), tostring(err))
    local reads, rerr = H.budgeted(SMALL, function() for i = 1, 50000 do math.floor(i) end end)
    T.eq(reads, false, "50,000 calls in one script is over the budget"); T.ok(rerr)
    T.eq(debug.gethook(), hookBefore, "no hook is left behind")
    if jit then T.eq(jit.status(), true, "the JIT is back on") end
end)

test("a script that catches the budget error with pcall and loops again is stopped again; a nested call is counted by the outer one", function()
    local ok, err = H.budgeted(SMALL, function()
        pcall(function() while true do end end)
        while true do end
    end)
    T.eq(ok, false); T.ok(tostring(err):find("script ran too long", 1, true), tostring(err))
    local inner
    local ok2 = H.budgeted(SMALL, function()
        inner = { H.budgeted(SMALL, function() return "a", nil, nil end) }
    end)
    T.eq(ok2, true); T.eq(inner[1], true, "the nested call is a plain pcall"); T.eq(inner[2], "a")
    T.eq(select("#", H.budgeted(SMALL, function() return 1, nil, nil end)), 4, "trailing nils are kept")
    T.eq(debug.gethook(), nil, "no hook is left")
end)

test("the default budget stops a runaway loop and lets a long honest script run", function()
    T.eq(H.DEFAULT_BUDGET, 100000000)
    local ok, err = H.budgeted(H.DEFAULT_BUDGET, function() while true do end end)
    T.ok(not ok and tostring(err):find("script ran too long", 1, true), tostring(err))
    T.ok((H.budgeted(H.DEFAULT_BUDGET, function() for i = 1, 2000000 do math.floor(i) end return true end)), "2 million calls, a few ms in the game, are not a runaway")
end)

test("a large budget is measured by samples, close to the exact count", function()
    -- One turn costs the same under each budget, so ten times the turns use ten times the units.
    local works = {
        calls = function(n) for i = 1, n do math.floor(i) end end,
        tables = function(n) local t = {}; for i = 1, n do t[i % 50 + 1] = { i }; if i % 3 == 0 then t[1] = tostring(i) end end end,
        mixed = function(n) for _ = 1, n / 100 do for j = 1, 400 do local _ = j * 2 end; for j = 1, 100 do math.floor(j) end end end,
    }
    for name, work in pairs(works) do
        local low, high = 100000, 9900000 -- under 10 million units each one counts
        while high - low > low * 0.01 do
            local mid = math.floor((low + high) / 2)
            if H.budgeted(mid, work, 100000) then high = mid else low = mid end
        end
        T.ok(high * 10 > 12000000, name .. ": the work is large enough to be sampled")
        local ok, err = H.budgeted(high * 10 * 0.95, work, 1000000)
        T.ok(not ok and tostring(err):find("script ran too long", 1, true), name .. ": 5% under the need: " .. tostring(err))
        T.eq((H.budgeted(high * 10 * 1.05, work, 1000000)), true, name .. ": 5% over the need")
    end
    T.eq(debug.gethook(), nil, "no hook is left")
end)

test("pauses do not hide the work between them from a large budget", function()
    local pause = function() end
    for _, turns in ipairs({ 300, 1500, 5000, 20000 }) do
        local function work() for _ = 1, 30000000 / turns do H.offBudget(pause); for _ = 1, turns do end end end -- 30 million units and more
        local ok, err = H.budgeted(15000000, work)
        T.ok(not ok and tostring(err):find("script ran too long", 1, true), turns .. " turns between two pauses: " .. tostring(err))
        T.eq((H.budgeted(60000000, work)), true, turns .. " turns between two pauses: enough")
    end
end)

test("pauses in a sample do not make an honest script more expensive", function()
    local pause = function() end
    for lead = 7000, 9400, 200 do -- one of these ends in the first sample after a gap
        local ok, err = H.budgeted(10000000, function()
            for _ = 1, lead do end
            for _ = 1, 100000 do pause(); H.offBudget(pause) end -- about 4 million units. The limit stops a script only in its own Lua code
        end)
        T.ok(ok, lead .. ": " .. tostring(err))
    end
end)

test("the default budget stops a runaway loop that calls the client's own work each time", function()
    local ok, err = H.budgeted(H.DEFAULT_BUDGET, function() while true do H.offBudget(function() end); for _ = 1, 1000000 do end end end)
    T.ok(not ok and tostring(err):find("script ran too long", 1, true), tostring(err))
    T.eq(debug.gethook(), nil, "no hook is left")
end)

test("#916: cached providers exclude decoding from another harness budget and restore the limit", function()
    local _, _, _, _, provider = dofile("tests/harness.lua")()
    local function work() local sum = 0 for i = 1, 100000 do sum = sum + i end return sum end
    local ok, value = H.budgeted(10000, provider.offBudget, work)
    T.ok(ok, tostring(value))
    T.eq(value, 5000050000)
    local ran, err = H.budgeted(10000, function()
        provider.offBudget(work)
        work()
    end)
    T.eq(ran, false)
    T.ok(tostring(err):find("script ran too long", 1, true), tostring(err))
end)

test("#423: a loop compiled before the budgeted call is still charged", function()
    if not jit then return end
    local function work(n) local s = 0 for i = 1, n do s = s + i % 7 end return s end
    for _ = 1, 200 do work(1000) end -- compiled now
    local ok, err = H.budgeted(10000, work, 100000)
    T.eq(ok, false, "100,000 loop turns are over a budget of 10,000"); T.ok(tostring(err):find("script ran too long", 1, true), tostring(err))
    T.eq(jit.status(), true, "the JIT is back on")
end)

test("a budget can be small, and no budget is a plain pcall", function()
    T.eq((H.budgeted(100, function() for i = 1, 1000 do end end)), false)
    T.eq((H.budgeted(false, function() for i = 1, 3000000 do end return true end)), true)
    T.eq((H.budgeted(nil, function() return true end)), true)
end)

test("a timer callback that runs too long reports through advance, and later timers still run", function()
    local st = H.stubClient({ clock = {}, scriptBudget = SMALL })
    local ran = false
    C_Timer.After(1, function() while true do end end)
    C_Timer.After(2, function() ran = true end)
    local n, err = st.advance(5)
    T.eq(n, 2); T.ok(err and err:find("script ran too long", 1, true), tostring(err)); T.ok(ran)
    local st2 = H.stubClient({ clock = {} })
    C_Timer.After(1, function() for i = 1, 3000000 do end end)
    T.eq(select(2, st2.advance(2)), nil, "without a budget the same callback finishes")
end)

test("T.eq tells nil from the string nil, and 1 from the string 1", function()
    T.ok(msg(T.eq, nil, "nil"):find('expected "nil", got nil', 1, true))
    T.ok(msg(T.eq, "1", 1):find('expected number 1, got "1"', 1, true))
end)

test("T.same names the first differing path and both values", function()
    T.same({ a = { 1, 2 } }, { a = { 1, 2 } })
    local m = msg(T.same, { a = { b = { 1, 2, 3 } } }, { a = { b = { 1, 2, 4 } } }, "plan")
    T.ok(m:find("plan: differs at a.b.3: expected number 4, got number 3", 1, true), m)
    T.ok(msg(T.same, { x = 1 }, {}):find("differs at x: expected nil, got number 1", 1, true))
    T.ok(msg(T.same, 1, 2):find("differs at <root>", 1, true))
end)

test("T.deepEq still answers true or false", function()
    T.eq(T.deepEq({ 1, { 2 } }, { 1, { 2 } }), true)
    T.eq(T.deepEq({ 1 }, { 1, 2 }), false)
    T.eq(T.deepEq({ 1 }, "x"), false)
end)

test("T.raises fails when the call succeeds or the message differs, and shows the message", function()
    T.raises(function() error("boom now") end, "boom")
    T.raises(function() error("anything") end)
    T.ok(msg(T.raises, function() end, "boom"):find("the call succeeded", 1, true))
    local m = msg(T.raises, function() error("a typo: nil index") end, "protected")
    T.ok(m:find('expected an error containing "protected"', 1, true) and m:find("a typo: nil index", 1, true), m)
end)

test("H.stub and T.finally refuse to register outside a test", function()
    local out, code = run(PRE .. [[
local ok, err = pcall(H.stub, {}, "k", 1)
assert(not ok and tostring(err):find("outside a test", 1, true), tostring(err))
local ok2 = pcall(T.finally, function() end)
assert(not ok2)
test("a", function() end)
finish()]])
    T.eq(code, 0, out)
end)

test("a cleanup error is reported next to the test's own failure, and fails a passing test", function()
    local out, code = run(PRE .. [[
test("a", function() T.finally(function() error("restore broke") end); error("first") end)
test("b", function() T.finally(function() error("restore broke too") end) end)
finish()]])
    T.eq(code, 1); T.ok(out:find("first", 1, true) and out:find("cleanup failed: ", 1, true) and out:find("restore broke too", 1, true), out)
    T.ok(out:find("0 passed, 2 failed", 1, true), out)
end)

test("H.stub restores the old value, nil included, after a failed test", function()
    local out, code = run(PRE .. [[
local t = { keep = "old" }
test("a", function() H.stub(t, "keep", "new"); H.stub(t, "fresh", 1); error("boom") end)
test("b", function() T.eq(t.keep, "old"); T.eq(t.fresh, nil) end)
finish()]])
    T.eq(code, 1, "the failing test fails the file"); T.ok(out:find("FAIL a", 1, true) and not out:find("FAIL b", 1, true), out)
    T.ok(out:find("1 passed, 1 failed", 1, true), out)
end)

test("T.finally runs after the test, last registered first", function()
    local out, code = run(PRE .. [[
local order = {}
test("a", function() T.finally(function() order[#order + 1] = 1 end); T.finally(function() order[#order + 1] = 2 end) end)
test("b", function() T.eq(order[1], 2); T.eq(order[2], 1) end)
finish()]])
    T.eq(code, 0, out)
end)

test("a failing test prints a traceback without the harness's own frames", function()
    local out = run(PRE .. [[
local function deep() error("deep fail") end
test("a", function() deep() end)
finish()]])
    T.ok(out:find("FAIL a: ", 1, true) and out:find("stack traceback", 1, true), out)
    T.ok(out:find("'deep'", 1, true), "the helper frame shows: " .. out)
    T.ok(not out:find("tests/harness.lua", 1, true), out)
end)

test("a name filter that matches no test exits with the no-match code", function()
    local body = PRE .. 'test("alpha", function() end)\nfinish()'
    local _, none = run(body, "zzz")
    T.eq(none, H.NO_MATCH)
    local out, ok = run(body, "alp")
    T.eq(ok, 0, out)
    local _, plain = run(body)
    T.eq(plain, 0)
end)

test("run.lua passes the test name on, skips files with no match and fails when none match", function()
    local function runner(args)
        local p = io.popen("luajit tests/run.lua " .. args .. " 2>&1; echo EXIT:$?")
        local out = p:read("*a"); p:close()
        return out, tonumber(out:match("EXIT:(%d+)%s*$"))
    end
    local out, code = runner("test_harn 'T.same names the first'")
    T.eq(code, 0, out); T.ok(out:find("test_harness.lua", 1, true) and not out:find("test_plan.lua", 1, true), out)
    out, code = runner("test_harn 'no such test anywhere'")
    T.eq(code, 1, out); T.ok(out:find("no test matches", 1, true), out)
end)


-- The game's Lua helpers (Blizzard_SharedXMLBase and the wiki's pages for the C ones). A surface run changes the global table, so
-- each test puts it back.
-- level7: the helpers of offline level 7 (opts.widgets); without it, the ones levels 5 and 6 always had.
local function onClient(client, level7)
    local restore = H.snapshot()
    T.finally(restore)
    local opts = client and { client = client } or {}
    if level7 ~= false then opts.widgets = true end
    return H.stubClient(opts)
end

test("strsplit, strtrim, strjoin, strconcat and wipe answer as the game's do, with their string and table names", function()
    onClient("era")
    T.same({ strsplit(":", "hello:world:banana:apple", 3) }, { "hello", "world", "banana:apple" }, "pieces")
    T.same({ strsplit("ab", "1a2b3") }, { "1", "2", "3" }, "each byte splits")
    T.same({ strsplit("ab", "1ab2") }, { "1", "", "2" }, "an empty piece")
    T.same({ strsplit(".", "a.b") }, { "a", "b" }, "a magic character is plain")
    T.same({ strsplit(",", 12) }, { "12" }, "a number is its text")
    T.raises(function() strsplit(",", nil) end, "bad argument #2 to 'strsplit' (string expected, got no value)")
    T.same({ string.split(",", "x,y") }, { "x", "y" }, "string.split")
    T.eq(strtrim(" \t x \r\n"), "x"); T.eq(strtrim("\vx\v"), "\vx\v", "the default is space, tab, return and newline")
    T.eq(strtrim("///All\n\n", "/\n"), "All"); T.eq(string.trim("  y "), "y")
    T.eq(strjoin("/", "HE", "LL", "O"), "HE/LL/O"); T.eq(string.join("-", "a", 1), "a-1")
    T.eq(strconcat("hello", "world", 123), "helloworld123")
    local t = setmetatable({ 1, 2, a = 3 }, { __index = { foo = "bar" } })
    T.ok(wipe(t) == t, "wipe returns the table"); T.eq(next(t), nil); T.eq(t.foo, "bar", "the metatable stays")
    T.ok(table.wipe == wipe, "table.wipe")
end)

test("a plain fake client has the same strsplit and wipe", function()
    onClient()
    T.same({ strsplit(":", "a:b:c", 2) }, { "a", "b:c" }); T.eq(next(wipe({ 1 })), nil)
end)

test("levels 5 and 6 keep the helpers they had before level 7 (backward compatibility)", function()
    onClient("era", false)
    T.same({ strsplit(":", "a:b:c", 2) }, { "a", "b", "c" }, "the older strsplit ignores the piece count")
    local loop = {}; loop.self = loop
    T.ok(CopyTable(loop).self ~= nil, "the older CopyTable stops at a table inside itself")
    T.eq(strjoin("-", "a", "b"), "a-b")
    T.eq(rawget(_G, "ColorMixin"), nil, "no ColorMixin"); T.eq(rawget(_G, "RAID_CLASS_COLORS"), nil)
    T.eq(string.split, nil, "no string.split")
    T.eq(select("#", Clamp(5, 1, 3)), 0, "Clamp is the surface's stub that returns nothing, as before")
end)

test("the table, math, closure and colour helpers follow Blizzard's source", function()
    onClient("era")
    T.same(tInvert({ "a", "b" }), { a = 1, b = 2 }); T.eq(tContains({ x = 1 }, 1), true); T.eq(tContains({}, 1), false)
    T.eq(tIndexOf({ 5, 6 }, 6), 2); T.eq(tIndexOf({ 5 }, 7), nil)
    local list = { 1, 2, 1 }; T.eq(tDeleteItem(list, 1), 2); T.same(list, { 2 })
    local inner = { 1 }
    local deep, shallow = CopyTable({ inner }), CopyTable({ inner }, true)
    T.ok(deep[1] ~= inner, "deep"); T.same(deep, { { 1 } }); T.ok(shallow[1] == inner, "shallow")
    T.eq(Clamp(5, 1, 3), 3); T.eq(Clamp(-1, 0, 3), 0); T.eq(Clamp(2, 0, 3), 2)
    T.eq(Round(2.5), 3); T.eq(Round(-2.5), -3); T.eq(Round(2.4), 2); T.eq(Lerp(0, 10, 0.25), 2.5); T.eq(Saturate(2), 1)
    T.eq(GenerateClosure(function(a, b, c) return a .. b .. c end, "x", "y")("z"), "xyz")
    T.eq(GenerateClosure(print, 1, 2, 3, 4, 5, 6), nil, "more than five bound values make nothing")
    T.eq(select("#", nop()), 0)
    local c = CreateColor(1, 0.5, 0)
    T.same({ c:GetRGBA() }, { 1, 0.5, 0, 1 }); T.eq(c:GenerateHexColor(), "ffff8000"); T.eq(c:GenerateHexColorNoAlpha(), "FF8000")
    T.eq(c:WrapTextInColorCode("x"), "|cffff8000x|r"); T.ok(c:IsEqualTo(CreateColor(1, 0.5, 0, 1)))
    T.eq(type(ColorMixin.GetRGB), "function")
    T.same({ GetClassColor("WARRIOR") }, { 0.78, 0.61, 0.43, "ffc79c6e" }); T.same({ GetClassColor("NOPE") }, { 1, 1, 1, "ffffffff" })
end)

test("level 7 colours as CTProbe v11 measured: GenerateHexColor ignores alpha, and Forever has RAID_CLASS_COLORS without the game data", function()
    onClient("era")
    local c = CreateColor(1, 0, 0.8, 0.2)
    T.eq(c:GenerateHexColor(), "ffff00cc"); T.eq(c:GenerateHexColorMarkup(), "|cffff00cc"); T.eq(c:GenerateHexColorNoAlpha(), "FF00CC")
    T.eq(c:WrapTextInColorCode("x"), "|cffff00ccx|r")
end)

test("level 7 on Forever without the census's game data: RAID_CLASS_COLORS holds the measured colours", function()
    onClient("forever")
    local w = RAID_CLASS_COLORS.WARRIOR
    T.same({ GetClassColor("WARRIOR") }, { 0.77647060155869, 0.60784316062927, 0.42745098471642, "ffc69b6d" })
    T.eq(w:GenerateHexColor(), "ffc69b6d"); T.eq(type(w.GetRGB), "function"); T.eq(getmetatable(w), nil, "methods copied in, no metatable")
end)

test("securecall calls a function or a global's name and returns its results; an error goes to the error handler", function()
    local st = onClient()
    H.stub(_G, "CTSecureAdd", function(a, b) return a + b, nil end)
    T.eq(select("#", securecall("CTSecureAdd", 1, 2)), 2, "trailing nils are kept"); T.eq((securecall(CTSecureAdd, 2, 3)), 5)
    T.eq(securecallfunction(CTSecureAdd, 1, 1), 2)
    T.raises(function() securecall(function() error("boom", 0) end) end, "boom", "the fake client's default handler raises it again")
    local got
    seterrorhandler(function(e) got = e end)
    T.eq(select("#", securecall(function() error("quiet", 0) end)), 0, "nothing comes back"); T.eq(got, "quiet")
    local seen = {}
    secureexecuterange({ a = 1, b = 2 }, function(k, v, x) if k == "a" then error("skip", 0) end; seen[k] = v + x end, 10)
    T.same(seen, { b = 12 }, "the next pair runs after an error")
    T.same(st.errors, { "boom", "quiet", "skip" })
end)

test("seterrorhandler raises for a value that is not a function and keeps the handler (gap H10)", function()
    onClient()
    local before = geterrorhandler()
    T.eq(type(before), "function", "a handler exists before any addon sets one")
    T.raises(function() seterrorhandler(nil) end, "Usage: seterrorhandler(errfunc)")
    T.raises(function() seterrorhandler("x") end, "Usage: seterrorhandler(errfunc)")
    T.eq(geterrorhandler(), before, "the handler is unchanged")
    local mine = function() end
    seterrorhandler(mine); T.eq(geterrorhandler(), mine)
end)

test("a SAY, YELL or CHANNEL line colours the name by the sender's class when it is known (gap C7)", function()
    onClient()
    H.stub(_G, "GetPlayerInfoByGUID", function(g) if g == "Player-1-A" then return "Hunter", "HUNTER" end end)
    H.stub(_G, "RAID_CLASS_COLORS", { HUNTER = { colorStr = "ffabd473" } })
    for _, k in ipairs({ "SAY", "CHANNEL", "GUILD" }) do H.stub(_G, "CHAT_" .. k .. "_GET", "%s: ") end
    local function args(guid) return "", "", "", "", 0, 0, "", "", 7, guid end
    T.eq(H.chatLine("CHAT_MSG_SAY", "hi", "Bob", args("Player-1-A")), "|Hplayer:Bob:7:SAY:|h[|cffabd473Bob|r]|h: hi")
    T.ok(H.chatLine("CHAT_MSG_CHANNEL", "hi", "Bob", "", "2. Trade", "", "", 0, 2, "", "", 7, "Player-1-A"):find("[|cffabd473Bob|r]", 1, true), "channel")
    T.ok(H.chatLine("CHAT_MSG_SAY", "hi", "Bob", args("Player-1-B")):find("[Bob]", 1, true), "an unknown class stays plain")
    T.ok(H.chatLine("CHAT_MSG_GUILD", "hi", "Bob", args("Player-1-A")):find("[Bob]", 1, true), "other kinds are unmeasured and stay plain")
end)

test("level 9 cached widget getters release the discarded client", function()
    local alive = setmetatable({}, { __mode = "k" })
    local function make()
        local frames = { state9 = { GetScale = { "g", "Scale" } } }
        alive[frames] = true
        local get = H.state9.member(frames, "GetScale")
        T.eq(type(get), "function")
        T.eq(H.state9.member(frames, "GetScale"), get)
    end
    make()
    collectgarbage(); collectgarbage()
    T.eq(next(alive), nil)
end)

-- perf/surface-cache: a widget state names other frames (its parent, its anchors) and LuaJIT's weak keys are no ephemerons, so the states
-- kept every fake client a test made alive to the end of the process. restore() drops the states made since the snapshot.
test("a fake client's frames and state are collected after restore", function()
    local alive = setmetatable({}, { __mode = "k" })
    local function make()
        local restore = H.snapshot()
        local st = H.stubClient({ client = "era", widgets = true })
        local p = CreateFrame("Frame")
        local c = CreateFrame("Frame", nil, p)
        c:SetPoint("CENTER", p)
        p:SetSize(10, 10)
        alive[st], alive[p], alive[c] = true, true, true
        restore()
    end
    make()
    collectgarbage(); collectgarbage()
    local left = 0
    for _ in pairs(alive) do left = left + 1 end
    T.eq(left, 0, "nothing of the client stays")
end)

test("level 9 finds a TOC file whatever its case on a disk that keeps case (gap H7: real.LUA runs Real.lua)", function()
    local disk = { ["A/Sub/Real.lua"] = true }
    local dirs = { ["."] = { "A" }, ["A"] = { "Sub", "Other.lua" }, ["A/Sub"] = { "Real.lua" } }
    local function exists(p) return disk[p] or dirs[p] end
    H.stub(io, "open", function(p) if exists(p) then return { close = function() end } end end)
    H.stub(io, "popen", function(cmd)
        local d = cmd:match("^ls %-a '(.-)'")
        local list = dirs[d] or {}
        local i = 0
        return { lines = function() return function() i = i + 1; return list[i] end end, close = function() end }
    end)
    T.eq(H.caselessPath("A/Sub/real.LUA"), "A/Sub/Real.lua")
    T.eq(H.caselessPath("a/sub/REAL.lua"), "A/Sub/Real.lua")
    T.eq(H.caselessPath("A/Sub/Missing.lua"), "A/Sub/Missing.lua")
    T.eq(H.caselessPath("A/Sub/Real.lua"), "A/Sub/Real.lua")
end)

test("clientSnapshot caches initialized client state and restores dirty globals between runs (#475)", function()
    local inits = 0
    local hit1 = H.clientSnapshot("test_key_475", function()
        inits = inits + 1
        _G.SnapBaseGlobal = "clean"
    end)
    T.eq(hit1, false); T.eq(inits, 1); T.eq(_G.SnapBaseGlobal, "clean")
    _G.SnapBaseGlobal = "dirty"
    _G.SnapTempGlobal = 123
    local hit2 = H.clientSnapshot("test_key_475", function() inits = inits + 1 end)
    T.eq(hit2, true); T.eq(inits, 1, "initFn not re-run on cache hit")
    T.eq(_G.SnapBaseGlobal, "clean"); T.eq(_G.SnapTempGlobal, nil)
    _G.SnapBaseGlobal = nil
end)

test("mid-step taint tracking, hooksecurefunc execution taint, and ADDON_ACTION_BLOCKED (#477)", function()
    local restore = H.snapshot(); T.finally(restore)
    local st = H.stubClient({ client = "era", widgets = true, taint = true })
    -- Table-field taint on C_ namespaces
    T.eq((issecurevariable(C_Timer, "After")), true, "C_Timer.After starts secure")
    local origAfter = C_Timer.After
    hooksecurefunc(C_Timer, "After", function() end)
    T.eq((issecurevariable(C_Timer, "After")), true, "hooksecurefunc leaves C_Timer.After secure")
    C_Timer.After = function() end
    local sec, who = issecurevariable(C_Timer, "After")
    T.eq(sec, false); T.eq(who, "Addon", "replacing C_Timer.After taints it")
    C_Timer.After = origAfter
    T.eq((issecurevariable(C_Timer, "After")), false, "restoring does not clear table-field taint")
    -- Execution taint during hooksecurefunc post-hook
    local seenSecureInside
    T.eq(issecure(), true, "starts in secure execution")
    hooksecurefunc("print", function() seenSecureInside = issecure() end)
    print("hello")
    T.eq(seenSecureInside, false, "post-hook runs tainted")
    T.eq(issecure(), true, "execution returns to secure after post-hook")
    -- ADDON_ACTION_BLOCKED emitted on protected frame method in combat
    local blockedEvents = {}
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("ADDON_ACTION_BLOCKED")
    listener:SetScript("OnEvent", function(_, ev, addon, fn)
        blockedEvents[#blockedEvents + 1] = { ev = ev, addon = addon, fn = fn }
    end)
    local btn = CreateFrame("Button", "CTSecBtn477", UIParent, "SecureActionButtonTemplate")
    st.combat = true
    T.raises(function() btn:Hide() end, "Interface action failed")
    T.eq(#blockedEvents, 1, "ADDON_ACTION_BLOCKED fired")
    T.eq(blockedEvents[1].addon, "Addon")
    T.eq(blockedEvents[1].fn, "Hide")
    T.eq(#st.blockedActions, 1)
    T.eq(st.blockedActions[1].action, "Hide")
end)

test("state-driver conditionals cover exists, harm, help, dead, group, mounted, stealth, form (#477)", function()
    local restore = H.snapshot(); T.finally(restore)
    local st = H.stubClient({ client = "era", widgets = true })
    local units = { target = { exists = true, harm = true, help = false, dead = false }, focus = { exists = true, harm = false, help = true, dead = true } }
    H.stub(_G, "UnitExists", function(u) return units[u] and units[u].exists or false end)
    H.stub(_G, "UnitCanAttack", function(_, u) return units[u] and units[u].harm or false end)
    H.stub(_G, "UnitIsFriend", function(_, u) return units[u] and units[u].help or false end)
    H.stub(_G, "UnitIsDeadOrGhost", function(u) return units[u] and units[u].dead or false end)
    H.stub(_G, "IsInGroup", function() return true end)
    H.stub(_G, "IsInRaid", function() return false end)
    H.stub(_G, "IsMounted", function() return true end)
    H.stub(_G, "IsStealthed", function() return false end)
    H.stub(_G, "GetShapeshiftForm", function() return 2 end)
    T.eq(SecureCmdOptionParse("[exists,harm,nodead] attack; idle"), "attack")
    T.eq(SecureCmdOptionParse("[@focus,help,dead] res; none"), "res")
    T.eq(SecureCmdOptionParse("[group:raid] raid; [group:party] party; solo"), "party")
    T.eq(SecureCmdOptionParse("[mounted,nostealth] ride; walk"), "ride")
    T.eq(SecureCmdOptionParse("[form:1] bear; [form:2/3] cat; human"), "cat")
    T.eq(SecureCmdOptionParse("[noform:1] notbear; bear"), "notbear")
end)

-- st.clientWrite (level 10): a global that the client's own code writes stays secure, and one that an addon causes does not.
local function written(fn)
    _G.CT_WRITTEN = 1
    local st = H.stubClient({ taint = true })
    local ok, err = st.pathCall(pcall, fn(st))
    T.ok(ok, err)
    return st
end
local function addon(file, body) return function(st) return assert(loadstring("local write = ... return function() " .. body .. " end", "@" .. file))(st.clientWrite) end end
test("a global that the client clears stays its own until an addon sets it", function()
    _G.CT_WRITTEN = 1
    local st = H.stubClient({ taint = true })
    st.pathCall(pcall, st.clientWrite, "CT_WRITTEN", nil)
    st.checkTaint()
    T.eq(st.tainted.CT_WRITTEN, nil); T.eq((issecurevariable("CT_WRITTEN")), true)
    _G.CT_WRITTEN = 2
    T.eq((issecurevariable("CT_WRITTEN")), false)
    st.tainted = {}; st.checkTaint()
    T.eq(st.tainted.CT_WRITTEN, true)
end)
test("a write that an addon causes is tainted, by a tail call and from any file name", function()
    for file, body in pairs({ ["MyAddon/Core.lua"] = "return write('CT_WRITTEN', 5)", ["MyAddon/fake_chat.lua"] = "write('CT_WRITTEN', 5) local done", ["MyAddon/harness.lua"] = "write('CT_WRITTEN', 5) local done" }) do
        local st = written(addon(file, body))
        T.eq(_G.CT_WRITTEN, 5); T.eq(st.tainted.CT_WRITTEN, true, file)
    end
end)
test("OnUpdate scripts run in frame order, also when a script adds, removes or restores one during the pass", function()
    -- order: the old client goes up the frame list, level 9 goes down (reverse).
    T.finally(H.snapshot())
    for _, reverse in ipairs({ false, true }) do
        local st = H.stubClient({ client = reverse and "era" or nil, widgets = true, gameData = reverse, level8 = reverse, level9 = reverse,
            clock = { frameStep = 1 } })
        local f, ran = {}, {}
        for i = 1, 6 do f[i] = CreateFrame("Frame") end
        local function say(i) return function() ran[#ran + 1] = i end end
        local function pass() ran = {}; st.advance(1); return table.concat(ran, " ") end
        local function both(up, down) return reverse and down or up end
        for _, i in ipairs({ 5, 1, 3 }) do f[i]:SetScript("OnUpdate", say(i)) end -- set out of order
        T.eq(pass(), both("1 3 5", "5 3 1"))
        f[3]:SetScript("OnUpdate", nil)
        T.eq(pass(), both("1 5", "5 1"))
        f[3]:SetScript("OnUpdate", say(3))
        f[5]:Hide()
        T.eq(pass(), both("1 3", "3 1"))
        f[5]:Show()
        -- A script gives two frames their first script: only the one that the pass has not reached runs now.
        f[3]:SetScript("OnUpdate", function() ran[#ran + 1] = 3; f[2]:SetScript("OnUpdate", say(2)); f[4]:SetScript("OnUpdate", say(4)) end)
        T.eq(pass(), both("1 3 4 5", "5 3 2 1"))
        T.eq(pass(), both("1 2 3 4 5", "5 4 3 2 1"))
        -- A frame made during the pass comes after the others, so only the pass that goes up reaches it.
        f[6]:SetScript("OnUpdate", function() ran[#ran + 1] = 6; f[6]:SetScript("OnUpdate", nil); CreateFrame("Frame"):SetScript("OnUpdate", say(7)) end)
        T.eq(pass(), both("1 2 3 4 5 6 7", "6 5 4 3 2 1"))
        T.eq(pass(), both("1 2 3 4 5 7", "7 5 4 3 2 1"))
    end
end)

test("OnUpdate runs whatever way the script was set", function()
    for _, real in ipairs({ false, true }) do
        local ways = {
            ["after false"] = function(f, fn) f:SetScript("OnUpdate", false); f:SetScript("OnUpdate", fn) end,
            ["after clear"] = function(f, fn) f:SetScript("OnUpdate", print); f:SetScript("OnUpdate", nil); f:SetScript("OnUpdate", fn) end,
            ["own scripts field"] = function(f, fn) f.scripts = {}; f:SetScript("OnUpdate", fn) end,
            ["straight into the table"] = function(f, fn) f.scripts.OnUpdate = fn end,
        }
        if real then
            ways["hook without a script"] = function(f, fn) f:HookScript("OnUpdate", fn) end
            ways["hook in an own scripts field"] = function(f, fn) f.scripts = {}; f:HookScript("OnUpdate", fn) end
        end
        for name, set in pairs(ways) do
            local restore = H.snapshot()
            T.finally(restore)
            local st = H.stubClient({ client = real and "era" or nil, widgets = true, gameData = real, level8 = real, level9 = real, clock = { frameStep = 1 } })
            local ran = 0
            set(CreateFrame("Frame"), function() ran = ran + 1 end)
            st.advance(3)
            restore()
            T.eq(ran, 3, name .. (real and ", level 9" or ""))
        end
    end
end)

test("a pause inside a pause keeps the count of the default budget", function()
    local function twice() return H.offBudget(H.offBudget, function() return 5 end) end
    local ok, value = H.budgeted(H.DEFAULT_BUDGET, function()
        local v = twice()
        for _ = 1, 3000000 do end
        return v
    end)
    T.ok(ok, tostring(value)); T.eq(value, 5)
    local bad, err = H.budgeted(H.DEFAULT_BUDGET, function() twice(); while true do end end)
    T.ok(not bad and tostring(err):find("script ran too long", 1, true), tostring(err))
end)

test("each way to set an OnSizeChanged script tells the frame about its new size", function()
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = "era", clock = { frameStep = 1 / 32 }, widgets = true, gameData = true, level8 = true, level9 = true })
    local told = {}
    local function frame(name) local f = CreateFrame("Frame", nil, UIParent); f:SetPoint("CENTER"); f:SetSize(10, 10); return f, function() told[#told + 1] = name end end
    local all = {}
    for _, name in ipairs({ "script", "hook", "both", "none", "removed" }) do
        local f, tell = frame(name)
        if name == "script" or name == "both" or name == "removed" then f:SetScript("OnSizeChanged", tell) end
        if name == "hook" or name == "both" then f:HookScript("OnSizeChanged", tell) end
        if name == "removed" then f:SetScript("OnSizeChanged", nil) end
        all[#all + 1] = f
    end
    st.advance(0.1)
    told = {}
    for i = #all, 1, -1 do all[i]:SetSize(20, 20) end
    st.advance(0.1)
    restore()
    T.same(told, { "script", "hook", "both", "both" })
end)

finish()
