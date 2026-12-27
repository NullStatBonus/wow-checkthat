-- Secret answers of frames, and the operations that fail on them (#1176, tools/secret_guard.lua).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local Guard = dofile("tools/secret_guard.lua")
Guard.lua51 = dofile("tools/lua51_check.lua")

local function run(client, fn, secrets)
    local ok, err
    local r = Runner.run({ toc = "tests/fixtures/MockAddon/Secret.toc", level = 9, secrets = secrets ~= false or nil, steps = { { hook = "t" } } },
        { interface = client == "era" and 11509 or 16001, hooks = { t = function(ctx) ok, err = pcall(fn, ctx, SecretOps); return true end } })
    if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps] and r.steps[#r.steps].detail or r.error), 0) end
    if not ok then error(err, 0) end
end
local function each(name, fn, secrets)
    for _, client in ipairs({ "era", "forever" }) do test("secret answers: " .. client .. " " .. name, function() run(client, function(ctx, ops) fn(ctx, ops, client) end, secrets) end) end
end
local function forever(name, fn) test("secret answers: forever " .. name, function() run("forever", fn) end) end

forever("each operation on a secret boolean fails at its own line, as in the game", function(ctx, ops)
    local f = CreateFrame("Frame", nil, UIParent)
    T.eq(ctx.secretAnswers(f, "IsVisible"), true)
    local v = f:IsVisible()
    T.eq(issecretvalue(v), true)
    local BOOL = "attempt to perform boolean test on a secret boolean value"
    for name, line in pairs({ ["if"] = 4, ["elseif"] = 5, ["while"] = 6, ["until"] = 7, ["not"] = 8, ["and"] = 9, ["or"] = 10, several = 22 }) do
        local ok, err = pcall(ops[name], v)
        T.eq(ok, false); T.eq(tostring(err):match("Secret%.lua:(%d+: .*)$"), line .. ": " .. BOOL)
    end
    for name, line in pairs({ ["=="] = 11, ["~="] = 12, ["<"] = 13, [">="] = 14 }) do
        for _, other in ipairs({ true, 1, v }) do
            local ok, err = pcall(ops[name], v, other)
            T.eq(ok, false); T.eq(tostring(err):match("Secret%.lua:(%d+: .*)$"), line .. ": attempt to compare a secret boolean value")
        end
    end
    for _, name in ipairs({ "#", "+", "index", "call", "method" }) do T.eq(pcall(ops[name], v), false) end
    T.eq(issecretvalue(ops.keep(v)), true); T.eq(ops.kind(v), "boolean")
    T.eq(select(2, pcall(ops.text, v)), "text:2: " .. BOOL)
end)
forever("a secret number, text and nil: only a boolean fails a boolean test", function(ctx, ops)
    local f = CreateFrame("Frame", "SecretNamed", UIParent); f:SetFrameLevel(7)
    ctx.secretAnswers(f)
    T.eq(ops["if"](f:GetFrameLevel()), 1); T.eq(ops["not"](f:GetFrameStrata()), false); T.eq(ops["or"](f:GetAttribute("missing")), 1)
    T.eq(ops.kind(f:GetFrameLevel()), "number"); T.eq(ops.kind(f:GetParent()), "table"); T.eq(ops.kind(f:GetAttribute("missing")), "nil")
    T.eq(pcall(ops["=="], f:GetFrameLevel(), 7), false); T.eq(pcall(ops["<"], f:GetFrameLevel(), 9), false); T.eq(pcall(ops.method, f:GetParent()), false)
    T.eq(issecretvalue(f:IsForbidden()), true); T.eq(issecretvalue(f:GetName()), true)
end)
forever("the simulator keeps its own arithmetic, and only the named frame and methods change", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent); f:SetFrameLevel(300)
    ctx.secretAnswers(f, "GetFrameLevel", "GetParent")
    local child = CreateFrame("Frame", nil, f)
    T.eq(child:GetFrameLevel(), 301); T.eq(f:IsVisible(), true); T.eq(child:IsVisible(), true); T.eq(child:GetParent() == f, true)
    f:SetFrameLevel(310); T.eq(child:GetFrameLevel(), 311); f:Raise(); f:Hide(); T.eq(child:IsVisible(), false); ctx.advance(1)
    T.eq(ctx.secretAnswers(f, false), true); T.eq(f:GetFrameLevel() >= 310, true); T.eq(f:GetParent() == UIParent, true)
end)
forever("Blizzard's own code reads the plain answer, and an addon that calls through pcall does not", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(f, "IsVisible")
    local stock = loadstring("local v = (...):IsVisible() return v, type(v)", "@x/Interface/AddOns/Blizzard_SharedXML/Test.lua")
    T.same({ stock(f) }, { true, "boolean" })
    local _, v = pcall(f.IsVisible, f)
    T.eq(issecretvalue(v), true)
end)
forever("a walk over the children of UIParent, the case of the report", function(ctx, ops)
    local other = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(other, "IsVisible")
    local function walk() for _, child in ipairs({ UIParent:GetChildren() }) do ops["if"](child:IsVisible()) end end
    T.raises(walk, "attempt to perform boolean test on a secret boolean value")
    ctx.secretAnswers(other, false); walk()
end)
forever("a script of an XML file fails too", function(ctx)
    SecretOther = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(SecretOther, "IsVisible")
    local ok, err = pcall(SecretXmlFrame:GetScript("OnEvent"), SecretXmlFrame, "X")
    T.eq(ok, false); T.eq(tostring(err):match("Secret%.xml:(%d+): attempt to perform boolean test"), "2")
end)
each("the addon works as before when nothing is secret", function(_, ops)
    for name, want in pairs({ ["if"] = { 1, 2, 2 }, ["elseif"] = { 1, 2, 2 }, ["while"] = { 1, 2, 2 }, ["not"] = { false, true, true }, ["and"] = { 1, false, nil }, ["or"] = { true, 1, 1 }, several = { 3, false, nil } }) do
        T.eq(ops[name](true), want[1]); T.eq(ops[name](false), want[2]); T.eq(ops[name](nil), want[3])
    end
    T.eq(ops["=="]("a", "a"), true); T.eq(ops["=="](nil, false), false); T.eq(ops["~="](1, 2), true); T.eq(ops["<"](1, 2), true); T.eq(ops[">="]("a", "b"), true); T.eq(ops["#"]("abc"), 3)
    T.raises(function() ops["<"](1, "2") end, "attempt to compare number with string"); T.raises(function() ops["<"](nil, nil) end, "attempt to compare two nil values")
    T.raises(function() ops.call(5) end, "attempt to call"); T.eq(ops.kind(5), "number"); T.eq(ops.text(true), 1)
    local mt = { __eq = function() return true end, __lt = function() return true end }
    T.eq(ops["=="](setmetatable({}, mt), setmetatable({}, mt)), true); T.eq(ops["<"](setmetatable({}, mt), setmetatable({}, mt)), true)
end)
test("secret answers: era has no such answers", function() run("era", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    T.eq(ctx.secretAnswers(f, "IsVisible"), false); T.eq(f:IsVisible(), true)
end) end)
each("wrong uses are named", function(ctx)
    T.raises(function() ctx.secretAnswers({}, "IsVisible") end, "the first value is a frame")
    T.raises(function() ctx.secretAnswers(UIParent, "GetWidth") end, "GetWidth is not a method that can answer with a secret value")
end)
each("without the option nothing changes", function(ctx, ops)
    T.raises(function() ctx.secretAnswers(UIParent, "IsVisible") end, "set secrets = true")
    T.raises(function() ops.call(5) end, "attempt to call"); T.eq(debug.getmetatable(0), nil)
end, false)

-- The rewriter: the same lines, the same results, and code that still compiles.
test("secret answers: the rewriter reads every Lua file of the repository", function()
    local p = io.popen("find CheckThat tests tools -name '*.lua' -not -path '*/fixtures/*'")
    local n = 0
    for path in p:lines() do
        local f = assert(io.open(path, "rb")); local text = f:read("*a"); f:close()
        local original = loadstring(text, "@x")
        local rejected = false -- such as goto, which the game's Lua 5.1 does not have
        for _, m in ipairs((Guard.lua51.checkText(text, "x"))) do rejected = rejected or not Guard.lua51.isWarning(m) end
        if original and not rejected and not text:find("^#") then
            local code, why = Guard.rewrite(Guard.lua51.fixText(text))
            if not code then error(path .. ": " .. tostring(why), 0) end
            T.eq(select(2, code:gsub("\n", "")), select(2, text:gsub("\r\n", "\n"):gsub("\n", "")))
            local fine, bad = loadstring(code, "@x")
            if not fine then error(path .. ": " .. tostring(bad), 0) end
            n = n + 1
        end
    end
    p:close()
    T.eq(n > 300, true)
end)
test("secret answers: expressions keep their value and order", function()
    Guard.install(function() end)
    T.finally(Guard.remove)
    local cases = { "1 + 2 == 3 and 'x' or 'y'", "not 1 == 2", "not (1 == 2)", "2 ^ 3 ^ 2 == 512", "-2 ^ 2 == -4", "'a' .. 'b' .. 'c' == 'abc'", "1 < 2 == true", "nil == false",
        "f() == 1", "1 == f()", "(f()) and select('#', f())", "select('#', (f()))", "select('#', n() == nil)", "#t == 2 and t[#t]", "t.x and t.x.y or t['z'] == nil", "{ a = 1 == 1, [1 == 1] = 2, not nil }[true]",
        "(function(...) return ... == 1 and select('#', ...) end)(1, 2)", "g{ 1 == 1 }", "g'x' == 'x'", "o:m(1 == 2) == false", "0x10 == 16 and 1e2 >= 100 and .5 <= 1", "[[a]] == 'a' --[[ == ]]", "t ~= nil and 1 ~= 2", "t or t.x and nil", "t.x and 1 or t.y and 2 or 3", "nil == t.x and t.y == nil or t.x" }
    local env = setmetatable({ f = function() return 1, 2 end, n = function() end, t = { 5, 6 }, g = function(v) return type(v) == "table" and v[1] or v end, o = { m = function(_, v) return v end } }, { __index = _G })
    for _, case in ipairs(cases) do
        local text = case:sub(1, 1) == "{" and "return (" .. case:gsub("}%[", "})[") or "return " .. case
        local a, b = setfenv(assert(loadstring(text)), env), setfenv(assert(loadstring(assert(Guard.rewrite(text)))), env)
        T.same({ b() }, { a() })
    end
    T.eq(Guard.rewrite("local x ="), nil)
end)

finish()
