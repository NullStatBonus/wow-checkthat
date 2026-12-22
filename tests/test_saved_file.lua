-- The text of a saved variables file (tools/saved_file.lua, #1060): what the game wrote, damaged files and hostile files.
local _, test, T, finish = dofile("tests/harness.lua")()
local S = dofile("tools/saved_file.lua")
local function lines(...) return table.concat({ "", ... }, "\r\n") .. "\r\n" end

test("writes what the game writes", function()
    local vars = { DB = { list = { 1, 2, 3 }, s = 'a"b\\c\r\nd\0e\tf', [1.5] = 2, [-1] = 3, [true] = 4, n = { third = 1 / 3, big = 2 ^ 63, huge = 1e300 }, empty = {} }, Text = "x" }
    T.eq(S.write({ "DB", "Text", "Never" }, vars), lines("DB = {", "[-1] = 3,", "[1.5] = 2,", '["empty"] = {', "},", '["list"] = {', "1,", "2,", "3,", "},",
        '["n"] = {', '["big"] = 9.223372036854776e+18,', '["huge"] = 1e+300,', '["third"] = 0.3333333333333333,', "},",
        '["s"] = "a\\"b\\\\c\\r\\nd\\000e\tf",', "[true] = 4,", "}", 'Text = "x"', "Never = nil"))
end)
test("reads back what it wrote", function()
    local vars = { DB = { 1, { "two" }, false, name = "\195\169|cffff0000", ["a b"] = { [7] = "x" }, ["1"] = 1, neg = -12.5 } }
    T.same(S.read(S.write({ "DB" }, vars)), vars)
end)
test("reads the lines the game writes for values it skips", function()
    T.same(S.read(lines("DB = {", '["f"] = nil --[[ skipped inline function ]],', '["frame"] = {', "[0] = nil --[[ skipped userdata ]],", "},", '["inf"] = nil --[[ inf ]],',
        "1,", "nil,", "3,", '["z"] = -0,', "}", "Gone = nil")), { DB = { 1, nil, 3, frame = {}, z = 0 } })
end)
test("reads a file with indentation, comments and other quotes", function()
    T.same(S.read("-- by hand\nDB = {\n\t[\"a\"] = 'it\\'s', -- [1]\n\tb = 0x1F; { 1e3 },\n}"), { DB = { a = "it's", b = 31, { 1000 } } })
end)
test("sixteen digits survive a save", function()
    T.eq(S.number(0.1 + 0.2), 0.3)
    T.eq(S.number(2 ^ 53), 2 ^ 53)
    T.eq(S.number(math.huge), nil)
    T.eq(1 / S.number(-0), math.huge)
end)
test("a damaged file names the line and the reason", function()
    for text, want in pairs({
        ["DB = {\n1,\n"] = "line 3: a table has no end",
        ['DB = {\n["a"] = "cut'] = "line 2: a string has no end",
        ["DB = {\n1 2\n}"] = "line 2: a comma or } expected",
        ["DB = 1x"] = "line 1: not a number",
        ["DB ="] = "line 1: the file ends before a value",
        ["\0\0\0"] = "line 1: a variable name and = expected",
        ["DB = nil --[[ cut"] = "line 1: a comment has no end",
        ["DB = {} trailing"] = "line 1: a variable name and = expected",
    }) do
        local vars, why = S.read(text)
        T.eq(vars, nil, text)
        T.eq(why, want)
    end
end)
test("a file cannot run code", function()
    for _, text in ipairs({ "DB = os.exit()", "DB = (function() while true do end end)()", "os.exit()", "DB = { [print] = 1 }", "DB = a .. b", "\27LJ", "while true do end" }) do
        local vars, why = S.read(text)
        T.eq(vars, nil, text)
        T.ok(why)
    end
end)
test("tables nested without an end give an error, not a crash", function()
    local vars, why = S.read("DB = " .. ("{"):rep(1e6))
    T.eq(vars, nil)
    T.eq(why, "line 1: tables nest deeper than 190")
end)
test("a large file reads in good time", function()
    local rows = { "DB = {" }
    for i = 1, 200000 do rows[#rows + 1] = ('["key%d"] = "value %d",'):format(i, i) end
    rows[#rows + 1] = "}"
    local t0 = os.clock()
    local vars = S.read(table.concat(rows, "\r\n"))
    T.eq(vars.DB.key200000, "value 200000")
    T.ok(os.clock() - t0 < 5)
end)
finish()
