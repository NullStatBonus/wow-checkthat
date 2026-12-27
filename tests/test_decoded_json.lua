-- The decoded copies of large JSON files (tests/decoded_json.lua).
local _, test, T, finish = dofile("tests/harness.lua")()
local dir = os.tmpname()
os.remove(dir)
local make = assert(loadfile("tests/decoded_json.lua"))()
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
local calls = 0
local function decode(text, ...) calls = calls + 1; return ns.Json.Decode(text, ...) end
local wrap = make(dir, io, os)
local function text(name) return '{"name":"' .. name .. '","list":[1,2.5,true,"x"],"long":"' .. ("y"):rep(100000) .. '"}' end
local function copies()
    local p = io.popen("ls '" .. dir .. "' 2>/dev/null")
    local out = {}
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end
if not wrap then test("decoded JSON: this LuaJIT has no string.buffer", function() end) finish() return end
local cached = wrap(decode)

test("decoded JSON: the second read gives the same tables without a decode, and a new table each time", function()
    local a, b, c = cached(text("a")), nil, nil
    calls = 0
    b, c = cached(text("a")), cached(text("a"))
    T.eq(calls, 0); T.same(b, a); T.eq(b ~= c, true); T.eq(b.list[2], 2.5); T.eq(#copies(), 1)
end)
test("decoded JSON: a changed file never reads the old copy", function()
    cached(text("a")); calls = 0
    T.eq(cached(text("b")).name, "b"); T.eq(calls, 1); T.eq(cached(text("a")).name, "a"); T.eq(calls, 1)
end)
test("decoded JSON: a damaged copy is decoded again", function()
    cached(text("a"))
    for _, name in ipairs(copies()) do local f = io.open(dir .. "/" .. name, "wb"); f:write("broken"); f:close() end
    calls = 0; T.eq(cached(text("a")).name, "a"); T.eq(calls, 1); calls = 0; cached(text("a")); T.eq(calls, 0)
end)
test("decoded JSON: short text, bad text and more arguments go to the decoder", function()
    local n = #copies()
    calls = 0; cached("[1]"); cached("[1]"); T.eq(calls, 2)
    local v, err = cached("{" .. (" "):rep(100000)); T.eq(v, nil); T.eq(type(err), "string"); T.eq(#copies(), n)
    calls = 0; cached(text("a"), 1); T.eq(calls, 1)
end)
test("decoded JSON: a folder that cannot be made changes no answer", function()
    local blocked = make("/dev/null/x", io, os)(decode)
    T.eq(blocked(text("a")).name, "a"); T.eq(blocked(text("a")).name, "a")
end)
test("decoded JSON: the harness stores copies only in the folder of CT_DECODED", function()
    local home = dir .. "-home"
    local function files(env)
        os.execute("rm -rf '" .. home .. "' && mkdir -p '" .. home .. "'")
        local ok = os.execute("env HOME='" .. home .. "' XDG_CACHE_HOME='" .. home .. "' CT_DECODED='" .. env .. "' luajit tests/test_level9_auction_services.lua >/dev/null 2>&1")
        T.eq(ok == true or ok == 0, true)
        local p = io.popen("find '" .. home .. "' -type f | wc -l")
        local n = tonumber(p:read("*a"))
        p:close()
        os.execute("rm -rf '" .. home .. "'")
        return n
    end
    T.eq(files(""), 0)
    T.eq(files(home .. "/decoded") > 0, true)
end)
os.execute("rm -rf '" .. dir .. "'")
finish()
