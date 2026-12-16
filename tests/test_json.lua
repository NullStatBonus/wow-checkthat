local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
test("json round trip with unicode and escapes", function()
    local v = { a = "x\n\"y\\", b = { 1, 2, 3 }, c = { d = true, e = 1.5 }, u = "caf\195\169 \240\159\152\128" }
    local s = assert(ns.Json.Encode(v))
    T.ok(not s:find("[\128-\255]"), "ascii only")
    T.same(assert(ns.Json.Decode(s)), v, "round trip")
end)
test("plain snapshot keys and values decode without joining fragments", function()
    local concat, joins = table.concat, 0
    H.stub(table, "concat", function(...)
        joins = joins + 1
        return concat(...)
    end)
    local row = assert(ns.Json.Decode('{"clients":["era","forever",""]}'))
    T.eq(joins, 0)
    T.same(row, { clients = { "era", "forever", "" } })
    T.same(assert(ns.Json.Decode([=[["","era","\u0065ra","forever"]]=])), { "", "era", "era", "forever" })
end)
test("json handles adjacent escapes and rejects truncated strings", function()
    T.eq(ns.Json.Decode([["\/\b\f\n\r\t\"\\\u0041z"]]), "/\b\f\n\r\t\"\\Az")
    for _, s in ipairs({ '"plain', '"escaped\\n', '"trailing\\', '{"key' }) do
        local value, err = ns.Json.Decode(s)
        T.ok(value == nil and err)
    end
end)
test("json canonical key order", function()
    T.eq(ns.Json.Encode({ b = 1, a = 2 }), '{"a":2,"b":1}')
end)
test("json rejects bad input", function()
    for _, bad in ipairs({ "{", '{"a":1,"a":2}', "[1,]", "nul", '{"a":null}', '"x" y', '"\\ud800"' }) do
        local v, err = ns.Json.Decode(bad)
        T.ok(v == nil and err, "should reject " .. bad)
    end
end)
test("json depth limit", function()
    local s = string.rep("[", 100) .. string.rep("]", 100)
    T.ok(ns.Json.Decode(s) == nil, "too deep")
end)
test("json encodes invalid UTF-8 as U+FFFD, one byte at a time (#351)", function()
    local function enc(bytes, toks)
        local out = {}
        for _, t in ipairs(toks) do
            if t == "Q" then out[#out + 1] = "\\" .. '"'
            elseif t:match("^%x%x%x%x$") then out[#out + 1] = "\\" .. "u" .. t
            else out[#out + 1] = t end
        end
        return '"' .. table.concat(out) .. '"'
    end
    local cases = {
        { { 255,255,255,255 }, { "fffd", "fffd", "fffd", "fffd" } },
        { { 244,144,128,128 }, { "fffd", "fffd", "fffd", "fffd" } },
        { { 237,160,128 }, { "fffd", "fffd", "fffd" } },
        { { 97,195,120 }, { "a", "fffd", "x" } },
        { { 195,34 }, { "fffd", "Q" } },
        { { 192,128 }, { "fffd", "fffd" } },
        { { 224,128,128 }, { "fffd", "fffd", "fffd" } },
        { { 240,128,128,128 }, { "fffd", "fffd", "fffd", "fffd" } },
        { { 226,130 }, { "fffd", "fffd" } },
        { { 128 }, { "fffd" } },
        { { 195,169 }, { "00e9" } },
        { { 240,159,152,128 }, { "d83d", "de00" } },
        { { 244,143,191,191 }, { "dbff", "dfff" } },
        { { 237,159,191 }, { "d7ff" } },
        { { 238,128,128 }, { "e000" } },
        { { 97,226,130,172,98 }, { "a", "20ac", "b" } },
    }
    for _, c in ipairs(cases) do
        local s = string.char(unpack(c[1]))
        local want = enc(c[1], c[2])
        T.eq(ns.Json.Encode(s), want, "bytes " .. table.concat(c[1], ","))
        T.ok(ns.Json.Decode(want) ~= nil, "output decodes " .. want)
    end
end)
finish()
