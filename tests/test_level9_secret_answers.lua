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
    for name, line in pairs({ ["if"] = 4, ["elseif"] = 5, ["while"] = 6, ["until"] = 7, ["not"] = 8, ["and"] = 9, ["or"] = 10, several = 23 }) do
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
forever("a method that the addon stored first, and one of the metatable, follow the marks of each frame", function(ctx)
    local f, g = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    local stored = UIParent.IsVisible
    ctx.secretAnswers(f, "IsVisible")
    T.eq(issecretvalue(stored(f)), true); T.eq(issecretvalue(getmetatable(f).__index.IsVisible(f)), true); T.eq(f.IsVisible(g), true)
    T.eq(issecretvalue((securecallfunction(f.IsVisible, f))), true)
    for _, kind in ipairs({ "MessageFrame", "ColorSelect", "SimpleHTML", "Slider" }) do -- types that nothing made before
        local x = CreateFrame(kind, nil, UIParent); ctx.secretAnswers(x, "IsVisible"); T.eq(issecretvalue(x:IsVisible()), true)
    end
    local after = f.IsVisible
    ctx.secretAnswers(f, false); T.eq(after(f), true)
end)
forever("a folder that only looks like Blizzard's is an addon", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(f, "IsVisible")
    T.eq(issecretvalue(loadstring("local v = (...):IsVisible() return v", "@MyAddon/Blizzard_Compat/Test.lua")(f)), true)
end)
forever("secrets of the character, a stored key, and texts that hold a secret", function(ctx, ops)
    ctx.character({ secrets = { health = true } })
    local h = UnitHealth("player")
    T.raises(function() ops.index(h) end, "attempt to index a secret number value"); T.raises(function() ops.call(h) end, "attempt to call a secret number value")
    T.raises(function() ops.store({}, h) end, "Secret.lua:28: attempt to store a table key"); T.raises(function() ops.field(h) end, "Secret.lua:29: attempt to store a table key")
    T.eq(ops.store({}, "k"), 1); T.eq(ops.field("k"), 1)
    for _, text in ipairs({ ops.join(h), string.format("%d", h), ("%d"):format(h), strjoin("-", h, "x") }) do T.eq(issecretvalue(text), true); T.eq(ops.kind(text), "string") end
    local f = CreateFrame("Frame", nil, UIParent); ctx.secretAnswers(f, "IsVisible")
    T.raises(function() ops.join(f:IsVisible()) end, "attempt to concatenate a secret boolean value")
end)
-- #1225: who a unit is, in a dungeon. A nameplate in a WoW Forever dungeon gave an addon secret texts.
local MOB = { name = "Trogg", guid = "Creature-0-1" }
local function units(level, client, fn, spec)
    local ok, err
    local s = { toc = "tests/fixtures/MockAddon/Secret.toc", level = level, steps = { { hook = "t" } } }
    for k, v in pairs(spec or {}) do s[k] = v end
    local r = Runner.run(s, { interface = client == "era" and 11509 or 16001, uiSource = level > 9 and H.uiSourceDir(client) or nil,
        hooks = { t = function(ctx) ok, err = pcall(fn, ctx, SecretOps); return true end } })
    if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps] and r.steps[#r.steps].detail or r.error), 0) end
    if not ok then error(err, 0) end
end
local function world(ctx, extra)
    local c = { nameplates = { MOB }, target = MOB, mouseover = { name = "Trogg", guid = "Creature-0-1", class = "WARRIOR" }, targettarget = { name = "Me", player = true },
        pet = { name = "Cat", guid = "Pet-0-1" }, focus = { name = "Stranger", guid = "Player-1-9", player = true },
        group = { type = "party", members = { { name = "Friend", guid = "Player-1-2", class = "MAGE" } } } }
    for k, v in pairs(extra or {}) do c[k] = v end
    ctx.character(c)
end
local function secret(name, unit) return issecretvalue((_G[name](unit))) end
if H.uiSourceDir("forever") then
    test("secret units: level 11, a Forever dungeon", function()
        units(11, "forever", function(ctx, ops)
            world(ctx)
            T.eq(secret("UnitGUID", "nameplate1"), false, "outside")
            for _, kind in ipairs({ "party", "raid" }) do
                world(ctx, { instance = { name = "Cave", type = kind } })
                for _, unit in ipairs({ "nameplate1", "target", "mouseover", "targettarget" }) do
                    for _, name in ipairs({ "UnitGUID", "UnitName", "UnitNameUnmodified", "GetUnitName" }) do T.eq(secret(name, unit), true, kind .. " " .. name .. " " .. unit) end
                    T.eq(C_Secrets.ShouldUnitIdentityBeSecret(unit), true, unit)
                end
                for _, unit in ipairs({ "player", "party1", "pet", "focus" }) do
                    for _, name in ipairs({ "UnitGUID", "UnitName", "UnitClass" }) do T.eq(secret(name, unit), false, kind .. " " .. name .. " " .. unit) end
                    T.eq(C_Secrets.ShouldUnitIdentityBeSecret(unit), false, unit)
                end
                T.eq(UnitGUID("nameplate9"), nil)
            end
            local guid = UnitGUID("nameplate1")
            T.eq(ops.kind(guid), "string")
            T.raises(function() ops.method(guid) end, "Secret.lua:19: attempt to index a secret string value")
            T.raises(function() ops.store({}, guid) end, "Secret.lua:28: attempt to store a table key that is a secret string value")
            T.raises(function() ops["=="](guid, "x") end, "Secret.lua:11: attempt to compare a secret string value")
            T.eq(ops["if"](guid), 1)
            world(ctx, { instance = { name = "Field", type = "pvp" } })
            T.eq(secret("UnitGUID", "nameplate1"), false, "a battleground is not measured")
        end)
    end)
    test("secret units: off by option, on level 10 and on Era", function()
        local function plain(ctx, ops)
            world(ctx, { instance = { name = "Cave", type = "party" } })
            for _, name in ipairs({ "UnitGUID", "UnitName" }) do T.eq(secret(name, "nameplate1"), false, name) end
            T.eq(ops.method({ GetName = function() return UnitGUID("nameplate1") end }), MOB.guid)
        end
        units(11, "forever", plain, { secrets = false })
        units(10, "forever", plain); units(10, "forever", plain, { secrets = true })
        units(11, "era", plain); units(11, "era", plain, { secrets = true })
    end)
end
forever("the checks do not count as work of the addon", function(ctx, ops)
    local compare = ops["=="]
    local prev = H.budgetFakeFree
    H.budgetFakeFree = true -- as the runner sets it for level 9
    local ok, err = H.budgeted(2400000, function() for i = 1, 50000 do compare(i, 0) end end)
    H.budgetFakeFree = prev
    T.ok(ok, tostring(err))
end)
forever("identity by hand hides the same units", function(ctx)
    world(ctx, { secrets = { identity = true } })
    T.eq(secret("UnitGUID", "target"), true); T.eq(secret("UnitGUID", "party1"), false)
    T.eq(secret("GetInspectSpecialization", "target"), secret("UnitGUID", "target") and GetInspectSpecialization("target") ~= nil)
    for _, readable in ipairs({ { guid = "Player-1-9" }, { guid = "Pet-0-1" }, { guid = "Pet-0-3" }, { guid = "Creature-0-7", controller = "player" } }) do
        readable.name = "Other"
        world(ctx, { secrets = { identity = true }, target = readable })
        T.eq(secret("UnitGUID", "target"), false, readable.guid)
    end
    world(ctx, { secrets = { identity = true } })
    world(ctx, { secrets = { identity = true }, target = { name = "Trogg", guid = "Creature-0-1", class = "WARRIOR" } })
    local class, token, id = UnitClass("target")
    T.eq(issecretvalue(class), true); T.eq(token, "WARRIOR"); T.eq(id, 1)
    local guid = UnitGUID("target")
    T.eq(issecretvalue(UnitTokenFromGUID(guid)), true, "a lookup takes the secret"); T.eq(issecretvalue((UnitNameFromGUID(guid))), true)
    local fs = UIParent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetFormattedText("%s!", (UnitName("target")))
    T.eq(issecretvalue(fs:GetText()), true, "a text made from a secret"); T.ok(tostring(fs.text) ~= "%s!")
    world(ctx, { secrets = { identity = true } })
    local calls = 0
    hooksecurefunc("UnitGUID", function() calls = calls + 1 end)
    T.eq(secret("UnitGUID", "target"), true, "after a hook"); T.eq(calls, 1)
    T.eq(issecretvalue(select(2, pcall(UnitGUID, "target"))), true, "through pcall")
    world(ctx, { secrets = { identity = false } })
    T.eq(secret("UnitGUID", "target"), false)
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
    T.raises(function() ops["<"]({}, {}) end, "Secret.lua:13: attempt to compare two table values"); T.eq(getmetatable(5), nil)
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
    if secretwrap then
        local a, b = secretwrap(1, 2)
        T.eq(issecretvalue(a) and issecretvalue(b), true)
    end
end, false)
test("secret answers: nothing stays behind after a run", function()
    local kinds, format, mt = type, string.format, debug.getmetatable(0)
    run("forever", function() T.eq(debug.getmetatable(0) ~= nil, true) end)
    T.eq(type, kinds); T.eq(string.format, format); T.eq(debug.getmetatable(0), mt)
end)
test("secret answers: a root with backslashes still names the simulator's files", function()
    local st = { frames = {} }
    dofile("tests/fake_secret_frames.lua")(st, "forever", "C:\\ct", {}, function(v) return v end)
    T.eq(loadstring("local trusted = ... local v = trusted(1) return v", "@C:\\ct/tests/harness.lua")(st.secretParts.trusted), true)
    T.eq(loadstring("local trusted = ... local v = trusted(1) return v", "@C:\\other/tests/harness.lua")(st.secretParts.trusted), false)
end)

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
    Guard.install({ row = function() end })
    T.finally(Guard.remove)
    local cases = { "1 + 2 == 3 and 'x' or 'y'", "not 1 == 2", "not (1 == 2)", "2 ^ 3 ^ 2 == 512", "-2 ^ 2 == -4", "'a' .. 'b' .. 'c' == 'abc'", "1 < 2 == true", "nil == false",
        "f() == 1", "1 == f()", "(f()) and select('#', f())", "select('#', (f()))", "select('#', n() == nil)", "#t == 2 and t[#t]", "t.x and t.x.y or t['z'] == nil", "{ a = 1 == 1, [1 == 1] = 2, not nil }[true]",
        "(function(...) return ... == 1 and select('#', ...) end)(1, 2)", "g{ 1 == 1 }", "g'x' == 'x'", "o:m(1 == 2) == false", "0x10 == 16 and 1e2 >= 100 and .5 <= 1", "[[a]] == 'a' --[[ == ]]", "t ~= nil and 1 ~= 2", "t or t.x and nil", "t.x and 1 or t.y and 2 or 3", "nil == t.x and t.y == nil or t.x", "not (t.x and 1) and -t[1] < 0", "#(t.x or t)" }
    local env = setmetatable({ f = function() return 1, 2 end, n = function() end, t = { 5, 6 }, g = function(v) return type(v) == "table" and v[1] or v end, o = { m = function(_, v) return v end } }, { __index = _G })
    for _, case in ipairs(cases) do
        local text = case:sub(1, 1) == "{" and "return (" .. case:gsub("}%[", "})[") or "return " .. case
        local a, b = setfenv(assert(loadstring(text)), env), setfenv(assert(loadstring(assert(Guard.rewrite(text)))), env)
        T.same({ b() }, { a() })
    end
    T.eq(Guard.rewrite("local x ="), nil)
    -- a call on the right can change a local that the left side names; an upvalue is read first
    for _, op in ipairs({ "==", "~=", "<", "<=", ">", ">=" }) do
        for _, code in ipairs({ "local a = 1 local function f() a = 2 return 1, 5 end return a OP f()", "local a = 2 local function f() a = 1 return 2 end local function g() return a OP f() end return g()",
            "local r = {} for a = 1, 2 do local function f() a = a + 1 return 2 end r[#r + 1] = tostring(a OP f()) end return table.concat(r)", "local t = { a = 1 } local function f() t.a = 2 return 1 end return t.a OP f()" }) do
            local text = code:gsub("OP", op)
            T.eq(assert(loadstring(assert(Guard.rewrite(text))))(), assert(loadstring(text))(), text)
        end
    end
    local long = "local x = ... return " .. ("x and "):rep(1000) .. "(" .. ("x or "):rep(1000) .. "1)"
    T.eq(assert(loadstring(assert(Guard.rewrite(long))))(7), 7)
end)

finish()
