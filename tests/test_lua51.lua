-- The Lua 5.1 scanner (tools/lua51_check.lua): each finding kind, and code that must pass.
local _, test, T, finish = dofile("tests/harness.lua")()
local L = dofile("tools/lua51_check.lua")

local function find(text) return L.checkText(text, "t.lua") end
test("a table with more constants than LuaJIT allows loads in parts, with its lines and values", function()
    local rows = { "local addon = ...\naddon.db = { -- a, b" }
    for i = 1, 70000 do rows[#rows + 1] = ('[%d] = { name = "n%d, }", [2] = max(%d, 1) },'):format(i, i, i) end
    rows[#rows + 1] = 'last = "x" }\naddon.line = debug.getinfo(1, "l").currentline'
    local text = table.concat(rows, "\n")
    local chunk, err = loadstring(text, "@big.lua")
    T.eq(chunk, nil)
    T.ok(err:find("65536 constants", 1, true), err)
    local addon = {}
    chunk = assert(loadstring(assert(L.split(text)), "@big.lua"))
    setfenv(chunk, { max = math.max, debug = debug, next = next })
    chunk(addon)
    for _, i in ipairs({ 1, 9000, 70000 }) do T.same(addon.db[i], { name = "n" .. i .. ", }", [2] = i }) end
    T.eq(addon.db.last, "x")
    T.eq(addon.line, 70004)
    T.eq(L.split("local t = { 1, 2 }"), nil)
    local twice = { 'a = 1' }
    for i = 1, 70000 do twice[#twice + 1] = '["k' .. i .. '"] = ' .. i end
    T.ok(L.split("local t = {" .. table.concat(twice, ",") .. "}"), "each key once")
    twice[#twice + 1] = '["a"] = nil'
    T.eq(L.split("local t = {" .. table.concat(twice, ",") .. "}"), nil, "a key that comes twice")
    local long = {}
    for i = 1, 70000 do long[i] = "[[value" .. i .. "]]" end
    T.eq(L.split("local t = {" .. table.concat(long, ",") .. "}"), nil, "long strings are positions, not keys")
    T.ok(loadstring(assert(L.split("\239\187\191" .. text)), "@bom.lua"), "a byte order mark is dropped, as in the game")
end)
test("test dispatch keeps keys, receivers, definitions, lines and multireturn", function()
    local text = [==[
local t, key = ...
function t:read(...) return self, ... end
function t.direct(...) return ... end
-- t.ignore()
local example = "t.ignore()"
local __ctCall = [=[t:ignore()]=]
local a, b, c = t[key()]: -- receiver
    read(false, nil)
return a, b, c, t.direct(1, nil, 3)
]==]
    local t, calls, lines = {}, 0, {}
    t[1] = t
    local run = assert(L.guardTestCalls(text:gsub("\n", "\r\n"), "@calls.lua"))(function(fn, field, kind)
        lines[#lines+1] = debug.getinfo(2, "l").currentline
        if kind == "method" then
            local f = fn[field]
            return function(...) return f(fn, ...) end
        end
        return fn
    end)
    local a, b, c, d, e, f = run(t, function() calls = calls + 1; return 1 end)
    T.eq(a, t); T.eq(b, false); T.eq(c, nil)
    T.eq(d, 1); T.eq(e, nil); T.eq(f, 3)
    T.eq(calls, 1)
    T.same(lines, {7, 7, 9})
end)

test("write guards avoid comparisons, constructors, comments and strings", function()
    T.eq(L.guardWrites([==[
        local x = {t.a, t.b, k = 2, [t.k] = 4}
        -- t.a = 3
        local text = [=[ a.b = 1 ]=]
        return t.a == "a.x = 5" or t[b] ~= nil or c.d <= 3 or x.y >= 2
    ]==], "@read.lua"), nil)
end)

test("write guards evaluate receiver chains once and keep line numbers", function()
    local factory = assert(L.guardWrites([[
local t, value = ...
t:child().field = value
t.children[t:index()].value = 2
t.field, value = 3, 4
return value
]], "@write.lua"))
    local child, calls, targets = {}, 0, {}
    local t = {children={child}, child=function() calls = calls + 1; return child end,
               index=function() calls = calls + 1; return 1 end}
    local fn = factory(function(target)
        targets[#targets+1] = target
        return target
    end)
    T.eq(fn(t, 1), 4)
    T.eq(calls, 2)
    T.same(targets, {child, child, t})
    T.same(child, {field=1, value=2})
    local fail = factory(function() return setmetatable({}, { __newindex=function() error("denied", 2) end }) end)
    T.raises(function() fail(t, 1) end, "write.lua:2:")
end)

local function one(text, want)
    local r = find(text)
    T.eq(#r, 1, table.concat(r, " | "))
    T.ok(r[1]:find(want, 1, true), r[1])
    return r[1]
end

test("goto as a statement fails with file and line", function()
    T.eq(one("local a = 1\nfor i = 1, 2 do\n  goto done\nend", "rejects goto"):match("^t.lua:(%d+):"), "3")
end)
test("a label fails", function() one("do ::top:: end", "rejects ::") end)
test("hex, z and u escapes in a short string fail, each with its own text", function()
    one([[local s = "\x41"]], "\\x")
    one([[local s = 'a\z b']], "\\z")
    one([[local s = "\u{48}"]], "\\u")
end)
test("an unknown escape is found as a warning, and fixText reads it as Lua 5.1 does (#375)", function()
    local m = one([[local s = "a\Mb"]], "reads \\M as the letter M")
    T.ok(L.isWarning(m), "an unknown escape is a warning")
    T.ok(L.isWarning(one([[local s = "\x41"]], "\\x")), "\\x is a warning")
    T.eq(L.isWarning(one("goto x", "rejects goto")), false, "goto is not")
    local fixed = L.fixText([[return "a\Mb", "\x41", "\\n", "\065", 'it\'s', "\u{48}"]])
    T.same({ assert(loadstring(fixed))() }, { "aMb", "x41", "\\n", "A", "it's", "u{48}" }, "the strings Lua 5.1 makes")
    T.eq(L.fixText("local a = 1\r\nlocal b = 2"), "local a = 1\nlocal b = 2", "a file with no such escape is only normalized")
end)
test("number suffixes LL, ULL and i fail", function()
    one("local n = 10LL", "suffix LL")
    one("local n = 5ull", "suffix ull")
    one("local n = 3i", "suffix i")
end)
test("numerals LuaJIT reads and Lua 5.1 rejects fail, whole numeral at a time", function()
    one("local n = 0x1p2i", "hex number")
    T.eq(#find("local n = 0x1p4"), 0, "M5: both clients read this as 16")
    one("local n = 0x1.8", "hex number")
    one("local n = 0b1010", "binary number")
    one("local n = 1_000", "_ inside a number")
    T.eq(#find("local n = 0xFF + 0x1e5 + 1e+5 + 3.5e2 + 0xA"), 0)
end)
test("Lua 5.1 rejects bit operators but keeps comparisons and literal text", function()
    for _, op in ipairs({ "&", "|", "<<", ">>", "~" }) do
        one("return 1 " .. op .. " 2", "bit operator")
    end
    T.eq(#find([[return a ~= b and a <= b and b >= a and "a & b | << >> ~" -- &]]), 0)
end)
test("a CR-only line ending ends a comment and counts as a line", function()
    T.eq(one("-- comment\rlocal a = 1\rgoto done", "rejects goto"):match("^t.lua:(%d+):"), "3")
    T.eq(one("a = 1\r\n-- c\n\rgoto done", "rejects goto"):match("^t.lua:(%d+):"), "3")
end)
test("a decimal escape, an escaped backslash before x, and normal numbers pass", function()
    T.eq(#find([[local s = "\065\\x41\n" local n = 0x1F + 1e5 + 2.5 + .5 + 3]]), 0)
end)
test("comments and long strings are skipped, and the line count stays right across them", function()
    T.eq(#find("-- goto x\n--[[ goto y\n::z:: \\x ]]\nlocal s = [==[ goto a ]] ::b:: 5LL ]==]\n--[==[\n10LL\n]==]"), 0)
    T.eq(one("--[[\n\n]]\nlocal s = [[\n\n]]\ngoto x", "goto"):match("^t.lua:(%d+):"), "7")
end)
test("goto used as a name passes", function()
    T.eq(#find("local goto = 1\nlocal t = { goto = 2 }\nt.goto = 3\nlocal x = t:goto()\ngoto = 4"), 0)
end)
test("goto used as a name after an operator passes, and goto at a statement start fails", function()
    T.eq(#find("local x = goto\nfoo()"), 0)
    T.eq(#find("local t = { a, goto }\nf(goto, goto)\nreturn goto\nx = a + goto\nlocal y = t[goto]"), 0)
    one("f()\ngoto done", "rejects goto")
    one("if a then goto done end", "rejects goto")
    one("x = 1; goto done", "rejects goto")
    one("local n = 1\ngoto done", "rejects goto")
    T.eq(#find("do ::a:: goto a end"), 2, "the label and the goto each count")
end)
test("a [[ inside a [[ ]] string or comment fails with the line, leveled brackets pass", function()
    T.eq(one("local a = 1\nlocal s = [[ x\n [[ y ]]", "nesting"):match("^t.lua:(%d+):"), "3")
    one("--[[ a [[ b ]]", "nesting")
    T.eq(#find("local s = [=[ [[ x ]] ]=]\n--[==[ [[ ]==]\nlocal t = [[ [ [x] ]]"), 0)
end)
test("a string that holds goto or :: passes", function() T.eq(#find([[local s = "goto x ::y:: 5LL"]]), 0) end)
test("an unreadable file is a finding", function() T.ok(L.check("tests/fixtures/none.lua")[1]:find("cannot read")) end)
test("the command line fails on a finding and passes on clean code", function()
    local p = io.popen("luajit tools/lua51_check.lua tests/fixtures/MockAddon/Goto.lua 2>&1"); local out = p:read("*a"); p:close()
    T.ok(out:find("Goto.lua:3: Lua 5.1 rejects goto", 1, true), out)
    local ok = os.execute("luajit tools/lua51_check.lua tests/fixtures/MockAddon/MockAddon_Vanilla.toc")
    T.ok(ok == 0 or ok == true, "the fixture TOC is clean")
end)
test("--globals reports a banned global that code reads, not a field of the same name", function()
    local path = os.tmpname()
    local f = io.open(path, "w"); f:write("local t = { os = 1 }\nlocal a = t.os\nlocal b = io.open\n"); f:close()
    local p = io.popen("luajit tools/lua51_check.lua --globals " .. path .. " 2>&1"); local out = p:read("*a"); p:close()
    os.remove(path)
    T.ok(out:find("reads the global io", 1, true), out)
    T.ok(not out:find("global os", 1, true), out)
end)
test("--globals catches _G.io and _G[\"os\"], not _G.other", function()
    local path = os.tmpname()
    local f = io.open(path, "w"); f:write('local a = _G.io\nlocal b = _G["os"].x\nlocal c = _G.fine\n'); f:close()
    local p = io.popen("luajit tools/lua51_check.lua --globals " .. path .. " 2>&1"); local out = p:read("*a"); p:close()
    os.remove(path)
    T.ok(out:find("reads the global io", 1, true), out)
    T.ok(out:find("reads the global os", 1, true), out)
    T.ok(not out:find("fine", 1, true), out)
end)
finish()
