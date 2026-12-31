-- The offline entry runner (tools/entry_runner.lua) against the fixture addon. Issue 94.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

local function same(a, b) T.same(a, b, "lists") end
local TOC = "tests/fixtures/MockAddon/MockAddon_Vanilla.toc"
local function real(H, st) _G.GetItemInfo = function() return "Real Item" end end
local function run(spec, prepare) return (Runner.run(spec, { prepare = prepare or real })) end
local function names(r) local t = {}; for _, s in ipairs(r.steps) do t[#t + 1] = s.ok end; return t end

test("an entry returns the expected values, and a wrong expectation fails", function()
    local r = run({ toc = TOC, steps = {
        { call = { addon = "MockAddon", entry = "add", args = { 2, 3 } }, returns = { 5 } },
        { call = { addon = "MockAddon", entry = "add", args = { 2, 3 } }, returns = { 6 } },
    } })
    same(names(r), { true, false })
    T.ok(r.steps[2].detail:find("expected [6]", 1, true), r.steps[2].detail)
end)

test("an entry expected to throw passes on a matching error and fails on a normal return", function()
    local r = run({ toc = TOC, steps = {
        { call = { addon = "MockAddon", entry = "boom" }, throws = "bad input" },
        { call = { addon = "MockAddon", entry = "boom" }, throws = "other text" },
        { call = { addon = "MockAddon", entry = "add", args = { 1, 1 } }, throws = "anything" },
    } })
    same(names(r), { true, false, false })
end)

test("an entry that was not registered fails the step", function()
    local r = run({ toc = TOC, steps = { { call = { addon = "MockAddon", entry = "nope" } } } })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("not registered", 1, true))
end)

test("a mock set before load reaches a file-scope capture and a call-time lookup", function()
    local r = run({ toc = TOC, mocks = { GetItemInfo = { { args = { 7 }, returns = { "Mocked Seven" } }, { returns = { "Mocked Other" } } } },
        steps = {
            { call = { addon = "MockAddon", entry = "captured_name", args = { 7 } }, returns = { "Mocked Seven" } },
            { call = { addon = "MockAddon", entry = "live_name", args = { 9 } }, returns = { "Mocked Other" } },
            { mockCalls = { api = "GetItemInfo", count = 2 } },
        } })
    same(names(r), { true, true, true }); T.eq(r.steps[1].mocked, true)
end)

test("relative TOCs retain mock attribution and original call counts", function()
    for _, level in ipairs({ 7, 8, 9 }) do
        local answers = {}
        local r = Runner.run({ toc = "./" .. TOC, level = level,
            mocks = { GetItemInfo = { args = { 7 }, returns = { "seven" } } },
            steps = {
                { call = { addon = "MockAddon", entry = "captured_name", args = { 7 } }, returns = { "seven" } },
                { call = { addon = "MockAddon", entry = "live_name", args = { 9 } } },
            } }, { mockAnswers = answers })
        T.ok(r.ok, r.steps[1].detail)
        T.same(r.mockCalls, { GetItemInfo = 2 })
        T.same(answers, { GetItemInfo = { matched = 1, unmatched = 1 } }, "level " .. level)
    end
end)

test("a mock set after load misses the capture and reaches the call-time lookup", function()
    local r = run({ toc = TOC, mockAfterLoad = true, mocks = { GetItemInfo = { returns = { "Mocked" } } }, steps = {
        { call = { addon = "MockAddon", entry = "captured_name", args = { 1 } }, returns = { "Real Item" } },
        { call = { addon = "MockAddon", entry = "live_name", args = { 1 } }, returns = { "Mocked" } },
    } })
    same(names(r), { true, true })
end)

test("mocks are restored when the run ends, also for a dotted name", function()
    local real_fn
    local r = run({ toc = TOC, mocks = { GetItemInfo = { returns = { "M" } }, ["C_Item.GetItemCount"] = { returns = { 4 } } }, steps = {} },
        function() real_fn = function() return "Real Item" end; _G.GetItemInfo = real_fn; _G.C_Item = { GetItemCount = function() return 1 end } end)
    T.eq(_G.GetItemInfo, real_fn); T.eq(_G.C_Item.GetItemCount(), 1)
    same(r.mocks, { "C_Item.GetItemCount", "GetItemInfo" })
end)

test("a fake event reaches the handler and a later call sees the state", function()
    local r = run({ toc = TOC, steps = {
        { call = { addon = "MockAddon", entry = "events_seen" }, returns = { 0 } },
        { event = { name = "MERCHANT_SHOW", args = {} } },
        { call = { addon = "MockAddon", entry = "events_seen" }, returns = { 1, "MERCHANT_SHOW" } },
        { event = { name = "BAG_UPDATE" } },
    } })
    same(names(r), { false, true, true, false })
    T.ok(r.steps[1].detail:find("[0, nil]", 1, true), r.steps[1].detail)
    T.ok(r.steps[4].detail:find("no frame registered", 1, true))
end)

test("a mock for a name off the allow list stops the run before load", function()
    local replaced = false
    local r = run({ toc = TOC, mocks = { loadstring = { returns = { 1 } } }, steps = { { call = { addon = "MockAddon", entry = "add", args = { 1, 1 } }, returns = { 2 } } } },
        function() replaced = rawget(_G, "loadstring") end)
    T.eq(r.ok, false); T.eq(r.steps[1].step, 0); T.ok(r.steps[1].detail:find("loadstring is not on the allow list", 1, true), r.steps[1].detail)
    T.eq(_G.loadstring, replaced)
end)

test("a TOC line that leaves the addon folder stops the run before any file loads", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Escape.toc", steps = { { call = { addon = "MockAddon", entry = "add", args = { 1, 1 } }, returns = { 2 } } } })
    T.eq(r.ok, false); T.eq(r.steps[1].step, 0)
    T.ok(r.steps[1].detail:find("leaves the addon folder", 1, true), r.steps[1].detail)
end)

test("libraries listed through embeds.xml load first, with the addon's name, and a commented-out file does not", function()
    _G.MockLibs = nil
    local r = run({ toc = TOC, steps = { { call = { addon = "MockAddon", entry = "libs" }, returns = { "MockAddon", true, false } } } })
    same(names(r), { true })
end)

test("an XML path that leaves the addon folder stops the run before any file loads", function()
    _G.MockAddonRan = nil
    local r = run({ toc = "tests/fixtures/MockAddon/EscapeXml.toc", steps = { { call = { addon = "MockAddon", entry = "add", args = { 1, 1 } }, returns = { 2 } } } })
    T.eq(r.ok, false); T.eq(r.steps[1].step, 0)
    T.ok(r.steps[1].detail:find("leaves the addon folder: ../MockAddon/Core.lua", 1, true), r.steps[1].detail)
    T.eq(rawget(_G, "MockAddonRan"), nil)
end)

test("a step without a mock says so", function()
    local r = run({ toc = TOC, steps = { { call = { addon = "MockAddon", entry = "add", args = { 1, 2 } }, returns = { 3 } } } })
    T.eq(r.steps[1].mocked, false); same(r.mocks, {})
end)

local HIDDEN_TOC = "tests/fixtures/MockAddon/Hidden.toc"

test("at level 2 GetBuildInfo answers with the interface number from the TOC", function()
    local r = run({ toc = TOC, level = 2, steps = {} }, function() end)
    T.eq(r.interface, 11509); T.eq(r.level, 2)
    local r2 = run({ toc = HIDDEN_TOC, level = 2, steps = {} }, function() end)
    T.eq(r2.interface, 16001)
    T.eq(select(4, GetBuildInfo()), 16001, "the fake client keeps the last interface it was given")
end)

test("without a level the run keeps level 1: interface 11507 and every name insecure", function()
    local r = run({ toc = TOC, steps = {} }, function() end)
    T.eq(r.level, 1); T.eq(r.interface, 11507)
    T.eq(issecurevariable("CreateFrame"), false, "level 1 issecurevariable answers false")
    run({ toc = TOC, level = 2, steps = {} }, function() end)
    T.eq(issecurevariable("CreateFrame"), true, "level 2 knows the game names")
end)

test("an unknown level fails the load step and runs no addon file", function()
    local bad = Runner.LEVEL + 1
    local r = run({ toc = TOC, level = bad, steps = { { call = { addon = "MockAddon", entry = "add", args = { 1, 1 } }, returns = { 2 } } } })
    T.eq(r.ok, false)
    T.ok(r.steps[1].detail:find(("offline level %d is not supported"):format(bad), 1, true), r.steps[1].detail)
end)

test("a file that uses goto fails the load step with file:line text", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Goto.toc", steps = {} })
    T.eq(r.ok, false); T.eq(r.steps[1].kind, "load")
    T.ok(r.steps[1].detail:find("Goto.lua:3: Lua 5.1 rejects goto", 1, true), r.steps[1].detail)
end)

test("an escape the game reads as a letter loads with Lua 5.1's string and gives a warning (#375)", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Escapes.toc", level = 7, steps = {
        { call = { addon = "MockAddon", entry = "escapes" }, returns = { "InterfaceMinimapBorder", "x41" } } } })
    T.eq(r.ok, true, r.steps[1].detail)
    T.eq(#r.warnings, 3, table.concat(r.warnings, " | "))
    T.ok(r.warnings[1]:find("Escapes.lua:3: Lua 5.1 reads \\M", 1, true), r.warnings[1])
    T.ok(r.warnings[3]:find("Escapes.lua:4: Lua 5.1 reads \\x", 1, true), r.warnings[3])
end)

test("the run lists the game calls that answered nothing, with counts and the first call's arguments (#372)", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Escapes.toc", level = 7, mocks = { ["C_Map.GetMapInfo"] = { returns = { { name = "Orgrimmar" } } } },
        steps = { { call = { addon = "MockAddon", entry = "zoom" } } } })
    local by = {}
    for _, e in ipairs(r.emptyCalls) do by[e.name] = e end
    T.eq(by.GetCVar.count, 2, "two calls")
    T.same(by.GetCVar.args, { "minimapZoom" }, "the first call's arguments")
    T.eq(by["C_Map.GetMapInfo"], nil, "a mocked function answers, so it is not listed")
    T.eq(by.IsInGroup.count, 1, "a call from an entry counts")
end)

test("a call with a number JSON cannot hold keeps no arguments, and the result still encodes (#372)", function()
    local r, Json = Runner.run({ toc = "tests/fixtures/MockAddon/Escapes.toc", level = 7, steps = { { call = { addon = "MockAddon", entry = "inf" } } } })
    local seen
    for _, e in ipairs(r.emptyCalls) do if e.name == "GetNumGroupMembers" then seen = e end end
    T.ok(seen, "the call is listed")
    T.eq(seen.args, nil, "inf is no plain argument")
    T.ok(Json.Encode(r), "the result encodes")
end)

test("calls a hooks file makes are not the addon's (#372)", function()
    local r = Runner.run({ toc = "tests/fixtures/MockAddon/Escapes.toc", level = 7, steps = { { hook = "probe" } } },
        { hooks = { probe = function() GetCVar("fromTest") end }, hooksFile = "tests/test_entries.lua" })
    T.eq(r.ok, true)
    local n = 0
    for _, e in ipairs(r.emptyCalls) do
        if e.name == "GetCVar" then n = e.count end
        T.ok(not (e.args and e.args[1] == "fromTest"), "the test's call is not counted")
    end
    T.eq(n, 2, "the addon's two file-scope calls only")
end)

test("io is hidden from addon code: a guard sees nil, a call fails, and the globals come back", function()
    local realIo, realOs = io, os
    local r = run({ toc = HIDDEN_TOC, steps = {
        { call = { addon = "MockAddon", entry = "guard_io" }, returns = { true, false } },
        { call = { addon = "MockAddon", entry = "call_io" }, throws = "attempt to index global 'io'" },
    } })
    same(names(r), { true, true })
    T.ok(io == realIo and os == realOs, "io and os are back after the run")
    T.ok(type(jit) == "table" and type(require) == "function", "jit and require are back")
end)

test("the result lists globals the addon folder read as nil, and leaves Libs out", function()
    local r = run({ toc = HIDDEN_TOC, steps = {
        { call = { addon = "MockAddon", entry = "missing_api" }, returns = { false } },
    } })
    local got = {}
    for _, n in ipairs(r.nilReads) do got[n] = true end
    T.ok(got.C_NotInThisClient, "a call-time read is recorded")
    T.ok(got.io, "the guard's read of the hidden io is recorded")
    T.ok(not got.LibReadsNil, "a read inside Libs is left out")
    T.ok(not got.GetItemInfo, "the harness's own reads are not the addon's")
    T.eq(getmetatable(_G), nil, "the recorder removed its hook")
end)

test("a global the addon assigns to a hidden name does not leak to the host", function()
    T.eq(rawget(_G, "ffi"), nil)
    run({ toc = HIDDEN_TOC, steps = {} })
    T.eq(rawget(_G, "ffi"), nil, "ffi was nil before and stays nil")
end)

test("the nil recorder passes an old __index that returns nil or false", function()
    local H = select(5, dofile("tests/harness.lua")())
    local old = { __index = function(_, k) if k == "FalseKey" then return false end end }
    setmetatable(_G, old)
    local stop = H.recordNilReads({ "@x/" })
    T.eq(_G.FalseKey, false)
    T.eq(_G.NothingHere, nil)
    stop(); setmetatable(_G, nil)
    local stop2 = H.recordNilReads({ "@x/" })
    T.eq(_G.NothingElse, nil); stop2()
end)

test("the nil recorder passes an old __index table", function()
    local H = select(5, dofile("tests/harness.lua")())
    setmetatable(_G, { __index = { InTable = 5, FalseT = false } })
    local stop = H.recordNilReads({ "@x/" })
    T.eq(_G.InTable, 5); T.eq(_G.FalseT, false); T.eq(_G.Missing, nil)
    stop(); setmetatable(_G, nil)
end)

test("a throw outside the entry's pcall still restores the globals and the metatable, and fails the run", function()
    local realIo, realOs, realDofile = io, os, dofile
    local before = getmetatable(_G)
    local r = run({ toc = HIDDEN_TOC, steps = {
        { call = { addon = "MockAddon", entry = "guard_io", args = "not a list" } },
    } })
    T.eq(r.ok, false)
    T.eq(r.steps[1].kind, "error"); T.ok(r.steps[1].detail:find("the runner failed", 1, true), r.steps[1].detail)
    T.ok(io == realIo and os == realOs and dofile == realDofile, "hidden globals are back")
    T.eq(getmetatable(_G), before, "the recorder is off")
end)

test("the nil recorder keeps an existing _G metatable and puts it back exactly", function()
    local H = select(5, dofile("tests/harness.lua")())
    local seen = {}
    local old = { __newindex = function(t, k, v) seen[#seen + 1] = k; rawset(t, k, v) end, __index = function(_, k) if k == "OldProvided" then return 7 end end }
    setmetatable(_G, old)
    local stop = H.recordNilReads({ "@x/" }, { "/libs/" })
    T.eq(OldProvided, 7, "the earlier __index still answers")
    CtNewGlobal = 1
    T.eq(seen[1], "CtNewGlobal", "the earlier __newindex still runs")
    local names = stop()
    T.eq(getmetatable(_G), old, "the same metatable is back")
    rawset(_G, "CtNewGlobal", nil); setmetatable(_G, nil)
    T.eq(#names, 0)
end)

test("a Libs or Libraries folder is left out whatever its case", function()
    local H = select(5, dofile("tests/harness.lua")())
    local stop = H.recordNilReads({ "@x/" }, { "/libs/", "/libraries/" })
    for _, src in ipairs({ "@x/LIBS/a.lua", "@x/libraries/b.lua", "@x/Sub/Libraries/c.lua", "@x/Core.lua" }) do
        local fn = load("local v = Missing_" .. src:gsub("%W", "_") .. " return v", src)
        fn()
    end
    local names = stop()
    T.eq(#names, 1, table.concat(names, ","))
    T.ok(names[1]:find("Core_lua", 1, true), names[1])
end)

test("a Libs folder above the addon folder does not hide the addon's reads", function()
    local H = select(5, dofile("tests/harness.lua")())
    local stop = H.recordNilReads({ "@/home/u/libs/MyAddon/" }, { "/libs/" })
    local fn = load("local v = Missing_Above return v", "@/home/u/libs/MyAddon/Core.lua"); fn()
    local names = stop()
    T.eq(table.concat(names, ","), "Missing_Above")
end)

test("the fake client's issecurevariable: names set up before addon code are secure", function()
    local H = select(5, dofile("tests/harness.lua")())
    H.stubClient()
    T.eq(issecurevariable("CreateFrame"), true)
    _G.SomeAddonGlobal_X = 1
    T.eq(issecurevariable("SomeAddonGlobal_X"), false)
    T.eq(issecurevariable(_G, "SomeAddonGlobal_X"), false)
    T.eq(issecurevariable({}, "k"), true)
    _G.SomeAddonGlobal_X = nil
end)

local LIFE = "tests/fixtures/MockAddon/Life.toc"
local function call(entry, args, returns) return { call = { addon = "MockAddon", entry = entry, args = args }, returns = returns } end

test("level 3: a saved value replaces the value the file set", function()
    local r = run({ toc = LIFE, level = 3, savedVariables = { MockLifeDB = { from = "saved" } }, steps = { call("db", nil, { "saved" }) } })
    T.ok(r.ok, r.steps[1].detail)
end)

test("level 3: with no saved value the file's default is kept, and saved names are nil while the files run", function()
    _G.MockLifeDB = { from = "left over" }
    local r = run({ toc = LIFE, level = 3, steps = { call("db", nil, { "file" }), call("db_at_load", nil, { "nil" }) } })
    T.ok(r.ok, r.steps[1].detail .. " / " .. r.steps[2].detail)
    T.ok(r.ok, r.steps[1].detail)
end)

test("level 3: LoadSavedVariablesFirst assigns before the files, so the file's value wins", function()
    local r = run({ toc = "tests/fixtures/MockAddon/LifeFirst.toc", level = 3, savedVariables = { MockLifeDB = { from = "saved" } },
        steps = { call("db", nil, { "file" }), call("db_at_load", nil, { "saved" }) } })
    T.ok(r.ok, r.steps[1].detail .. " / " .. r.steps[2].detail)
end)

test("level 3: ADDON_LOADED with the folder name while logged out, then PLAYER_LOGIN and PLAYER_ENTERING_WORLD", function()
    local r = run({ toc = LIFE, level = 3, steps = { call("seen", nil,
        { "ADDON_LOADED MockAddon false false; PLAYER_LOGIN nil nil true; PLAYER_ENTERING_WORLD true false true" }) } })
    T.ok(r.ok, r.steps[1].detail)
end)

test("level 3: a frame that unregistered an event no longer gets it", function()
    local r = run({ toc = LIFE, level = 3, steps = { { event = { name = "ADDON_LOADED", args = { "MockAddon" } } } } })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("no frame registered ADDON_LOADED", 1, true), r.steps[1].detail)
end)

test("level 3: ADDON_LOADED says whether the folder holds Bindings.xml, and ADDONS_UNLOADING that the client stays open", function()
    _G.MockBindUnloading = nil
    local r = run({ toc = "tests/fixtures/MockBind/MockBind.toc", level = 3, steps = {
        { call = { addon = "MockBind", entry = "loaded" }, returns = { "MockBind true", "nil" } },
        { reload = true },
        { call = { addon = "MockBind", entry = "loaded" }, returns = { "MockBind true", "false" } } } })
    for _, s in ipairs(r.steps) do T.ok(s.ok, s.step .. ": " .. tostring(s.detail)) end
end)

test("level 2 sends no login events: an ADDON_LOADED step fires once and IsLoggedIn is true", function()
    local r = run({ toc = LIFE, level = 2, steps = { { event = { name = "ADDON_LOADED", args = { "MockAddon" } } },
        call("seen", nil, { "ADDON_LOADED MockAddon nil true" }) } })
    T.ok(r.ok, r.steps[2].detail)
end)

test("reload keeps only saved variables, as the game saves them, and logs in again", function()
    _G.MockLifeLoose = nil -- left by an earlier run in this process
    local r = run({ toc = LIFE, level = 3, steps = {
        call("set", { "changed" }, { 1 }), call("shape", nil, { true }), { reload = true },
        call("db", nil, { "changed" }), call("logouts", nil, { 1 }), call("upvalue", nil, { 0 }), call("loose", nil, { 1 }), call("logins", nil, { 2 }),
        call("shape_after", nil, { true, true, true, true }),
    } })
    for _, s in ipairs(r.steps) do T.ok(s.ok, s.kind .. " " .. s.step .. ": " .. tostring(s.detail)) end
    T.eq(#r.steps, 9)
    local seen = run({ toc = LIFE, level = 3, steps = { { reload = true }, call("seen") } })
    T.ok(seen.steps[2].detail:find("PLAYER_ENTERING_WORLD false true true", 1, true), seen.steps[2].detail)
end)

test("reload, groups and savedVariables need level 3, and a saved name must be declared", function()
    for _, spec in ipairs({ { toc = LIFE, level = 2, steps = { { reload = true } } },
        { toc = LIFE, level = 2, savedVariables = { MockLifeDB = {} }, steps = {} },
        { toc = LIFE, groups = { { steps = {} } } } }) do
        _G.MockLifeLoose = nil
        local r = run(spec)
        T.eq(r.ok, false); T.eq(r.steps[1].step, 0)
        T.ok(r.steps[1].detail:find("needs offline level 3", 1, true), r.steps[1].detail)
        T.eq(rawget(_G, "MockLifeLoose"), nil, "no addon file ran")
    end
    local r = run({ toc = LIFE, level = 3, savedVariables = { OtherDB = {} }, steps = {} })
    T.ok(r.steps[1].detail:find("savedVariables names OtherDB, which the TOC does not declare", 1, true), r.steps[1].detail)
end)

test("groups: each starts from a fresh load with its own mocks", function()
    _G.MockLifeLoose, _G.MockLifeFlag = nil, nil
    local r = run({ toc = LIFE, level = 3, mocks = { GetItemInfo = { returns = { "Block" } } }, groups = {
        { label = "a", mocks = { GetItemInfo = { returns = { "A" } } }, steps = { call("item", nil, { "A" }), call("flag", { "set" }, { "set" }),
            { mockCalls = { api = "GetItemInfo", count = 1 } } } },
        { label = "b", mocks = { GetItemInfo = { returns = { "B" } } }, steps = { call("item", nil, { "B" }), call("flag", nil, { "none" }), call("loose", nil, { 1 }),
            { mockCalls = { api = "GetItemInfo", count = 1 } } } },
        { steps = { call("item", nil, { "Block" }) } },
    } })
    for _, s in ipairs(r.steps) do T.ok(s.ok, ("group %s step %d: %s"):format(tostring(s.group), s.step, tostring(s.detail))) end
    T.eq(#r.steps, 8); T.eq(r.steps[4].group, 2); T.eq(r.steps[4].step, 1)
    T.ok(r.ok)
end)

test("an event reaches a frame that a handler created while the event ran, as before", function()
    _G.MockSpawned = nil
    local r = run({ toc = "tests/fixtures/MockAddon/Spawn.toc", steps = { { event = { name = "FOO" } } } })
    T.eq(r.steps[1].detail, "fired at 2 frame(s)")
end)

test("a handler that runs too long fails its event step with a budget message; a quick one passes", function()
    local steps = { { event = { name = "BAG_UPDATE", args = { 100 } } }, { event = { name = "BAG_UPDATE", args = { 6000000 } } } }
    local r = run({ toc = "tests/fixtures/MockAddon/Slow.toc", level = 5, steps = steps })
    T.ok(r.steps[1].ok, "100 reads are fine: " .. tostring(r.steps[1].detail))
    T.ok(not r.steps[2].ok and tostring(r.steps[2].detail):find("script ran too long", 1, true), tostring(r.steps[2].detail))
    local old = run({ toc = "tests/fixtures/MockAddon/Slow.toc", level = 4, steps = steps })
    T.ok(old.steps[2].ok, "below level 5 the same plan keeps its old result")
    T.ok(run({ toc = "tests/fixtures/MockAddon/Slow.toc", steps = steps }).steps[2].ok, "and so does a plan with no level")
end)

test("a tooltip step reads the lines the addon put on GameTooltip", function()
    local fill = { event = { name = "BAG_UPDATE", args = { 0 } } }
    local function tip(t) return { tooltip = t } end
    local steps = { fill, tip({ lines = 3 }), tip({ contains = "Sell price" }), tip({ line = 1, equals = "Title" }), tip({ line = 3, contains = "Right" }), tip({ equals = "Left" }),
        tip({ lines = 2 }), tip({ line = 2, equals = "Title" }), tip({ contains = "Nowhere" }), tip({ line = 9, contains = "x" }) }
    local r = run({ toc = "tests/fixtures/MockAddon/Tip.toc", level = 5, steps = steps })
    local ok = {}
    for i, s in ipairs(r.steps) do ok[i] = s.ok end
    T.same(ok, { true, true, true, true, true, true, false, false, false, false })
    T.ok(tostring(r.steps[7].detail):find("has 3 line(s), expected 2", 1, true), tostring(r.steps[7].detail))
    T.ok(tostring(r.steps[9].detail):find("Sell price: 5", 1, true), "a miss lists the lines: " .. tostring(r.steps[9].detail))
    T.ok(tostring(r.steps[10].detail):find("no line 9", 1, true), tostring(r.steps[10].detail))
    local empty = run({ toc = "tests/fixtures/MockAddon/Tip.toc", level = 5, steps = { tip({ lines = 0 }) } })
    T.ok(empty.steps[1].ok, "before the handler ran there are no lines")
    local grouped = run({ toc = "tests/fixtures/MockAddon/Tip.toc", level = 4, groups = { { steps = { tip({ lines = 0 }) } } } })
    T.ok(not grouped.ok and tostring(grouped.steps[1].detail):find("needs offline level 5", 1, true), "a tooltip step in a group below level 5: " .. tostring(grouped.steps[1].detail))
    local replaced = run({ toc = "tests/fixtures/MockAddon/Tip.toc", level = 5, steps = { tip({ lines = 0 }) } }, function() _G.GameTooltip = { SetOwner = function() end } end)
    T.ok(not replaced.steps[1].ok and tostring(replaced.steps[1].detail):find("replaced it", 1, true), tostring(replaced.steps[1].detail))
    local low = run({ toc = "tests/fixtures/MockAddon/Tip.toc", level = 4, steps = { tip({ lines = 0 }) } })
    T.ok(not low.ok and tostring(low.steps[1].detail):find("needs offline level 5", 1, true), tostring(low.steps[1].detail))
end)

local function secure(name, want) return { call = { addon = "MockAddon", entry = "secure", args = { name } }, returns = { want } } end
local function entry(name) return { call = { addon = "MockAddon", entry = name } } end

test("level 6: replacing a game global taints it for good, and putting the original back does not clear it", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Taint.toc", level = 6, steps = {
        secure("GetMoney", true), entry("replace"), secure("GetMoney", false), entry("restore"), secure("GetMoney", false),
        secure("GetTime", true), secure("MadeUpByTheAddon", false), secure("string", true), secure("os", true) } })
    local ok = {}
    for i, s in ipairs(r.steps) do ok[i] = s.ok end
    T.same(ok, { true, true, true, true, true, true, true, true, true }, "the runner's own hiding of io and os is not taint: " .. tostring(r.steps[8].detail))
end)

test("level 6: a replace in one step and a restore in the next is caught at the end of the first step", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Taint.toc", level = 6, steps = { entry("replace"), entry("restore"), secure("GetMoney", false) } })
    T.ok(r.steps[3].ok, tostring(r.steps[3].detail))
end)

test("level 6: hooksecurefunc leaves the name secure and the hook still runs", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Taint.toc", level = 6, steps = { entry("hook"), secure("GetMoney", true) } })
    T.ok(r.steps[1].ok and r.steps[2].ok, tostring(r.steps[2].detail))
    local H = select(5, dofile("tests/harness.lua")())
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ taint = true, client = "era" })
    local ran = {}
    local calls = 0
    rawset(_G, "GetMoney", function() calls = calls + 1; return 7 end)
    st.secureValue.GetMoney = rawget(_G, "GetMoney")
    hooksecurefunc("GetMoney", function(...) ran[#ran + 1] = select("#", ...) end)
    T.eq(GetMoney(1, 2), 7); T.eq(calls, 1); T.same(ran, { 2 }, "the hook gets the call's arguments after the original")
    T.raises(function() hooksecurefunc("NotAFunction", function() end) end, "Usage", "a name that is no function is a usage error")
    rawset(_G, "GetCoinage", function() return 3, nil, 5 end); st.secureValue.GetCoinage = rawget(_G, "GetCoinage")
    local handled = {}
    rawset(_G, "geterrorhandler", function() return function(e) handled[#handled + 1] = e end end)
    hooksecurefunc("GetCoinage", function() error("hook broke", 0) end)
    T.eq(select("#", GetCoinage()), 3, "the original's results survive, trailing nils too"); T.eq(handled[1], "hook broke", "the error goes to the error handler")
    st.checkTaint(); T.eq(st.tainted.GetMoney, nil)
end)

test("level 6: a replace and a restore inside one step is not seen, and levels 5 and below keep the old answer", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Taint.toc", level = 6, steps = { entry("replace_and_restore"), secure("GetMoney", true) } })
    T.ok(r.steps[2].ok, "the limit is documented: " .. tostring(r.steps[2].detail))
    local old = run({ toc = "tests/fixtures/MockAddon/Taint.toc", level = 5, steps = { entry("replace"), secure("GetMoney", true) } })
    T.ok(old.steps[2].ok, "at level 5 a replaced game global still reads secure: " .. tostring(old.steps[2].detail))
end)

test("level 3 fires the lifecycle events in the order measured in game, at login and at a reload", function()
    local r = run({ toc = "tests/fixtures/MockAddon/Order.toc", level = 3, steps = { { call = { addon = "MockAddon", entry = "order" } }, { reload = true }, { call = { addon = "MockAddon", entry = "order" } } } })
    local LOGIN = "ADDON_LOADED(MockAddon,false) VARIABLES_LOADED() PLAYER_LOGIN() PLAYER_ENTERING_WORLD(true,false) SPELLS_CHANGED()"
    T.ok(r.steps[1].ok and r.steps[1].detail:find(LOGIN, 1, true), r.steps[1].detail)
    local RELOAD = "PLAYER_LEAVING_WORLD() ADDONS_UNLOADING(false) PLAYER_LOGOUT() ADDON_LOADED(MockAddon,false) VARIABLES_LOADED() PLAYER_LOGIN() PLAYER_ENTERING_WORLD(false,true) SPELLS_CHANGED()"
    T.ok(r.steps[3].ok and r.steps[3].detail:find(LOGIN .. " " .. RELOAD, 1, true), r.steps[3].detail)
end)

-- CTProbe, 2026-12-12. Both clients gave the same complete reload interval.
-- Keep only modeled events, replace the addon name and retain IsLoggedIn at dispatch.
test("reload matches captured login state and payloads on both clients", function()
    local expected = "ADDON_LOADED(MockAddon,false)=false VARIABLES_LOADED()=false PLAYER_LOGIN()=true " ..
        "PLAYER_ENTERING_WORLD(false,true)=true SPELLS_CHANGED()=true PLAYER_LEAVING_WORLD()=true " ..
        "ADDONS_UNLOADING(false)=true PLAYER_LOGOUT()=true"
    for _, interface in ipairs({ 11509, 16001 }) do
        local r = Runner.run({ toc = "tests/fixtures/MockAddon/Order.toc", level = 9, steps = {
            { reload = true }, { reload = true },
            { call = { addon = "MockAddon", entry = "previous" }, returns = { expected } },
        } }, { interface = interface })
        T.eq(r.interface, interface)
        T.ok(r.ok, r.steps[#r.steps].detail)
    end
end)

local REC_ERA, REC_FOREVER = "tests/fixtures/MockAddon/Rec_Vanilla.toc", "tests/fixtures/MockAddon/Rec_Camelot.toc"
local function recCall(entry, id, returns) return { call = { addon = "MockAddon", entry = entry, args = { id } }, returns = returns } end

test("a mock can replay a call recorded in game, for the client the TOC names", function()
    local forever = run({ toc = REC_FOREVER, level = 5, mocks = { ["C_Item.GetItemInfo"] = { recording = "C_Item.GetItemInfo(6948)" } }, steps = {
        recCall("info_count", 6948, { 18 }), recCall("info_first", 6948, { "Hearthstone" }), recCall("info_count", 1, { 0 }),
        { call = { addon = "MockAddon", entry = "info_type", args = { 6948, 16 } }, returns = { "nil" } },
        { call = { addon = "MockAddon", entry = "info_type", args = { 6948, 15 } }, returns = { "number" } } } }) -- other arguments: no rule matches, the mock returns nothing
    local ok = {}
    for i, s in ipairs(forever.steps) do ok[i] = s.ok end
    T.same(ok, { true, true, true, true, true }, tostring(forever.steps[4].detail) .. " / " .. tostring(forever.steps[5].detail) .. " / " .. tostring(forever.steps[3].detail))
    local era = run({ toc = REC_ERA, level = 5, mocks = { GetItemInfo = { recording = "GetItemInfo(6948)" } }, steps = { recCall("info_old", 6948, { "Hearthstone" }) } })
    T.ok(era.steps[1].ok, "Era: " .. tostring(era.steps[1].detail))
    local arr = run({ toc = REC_FOREVER, level = 6, mocks = { ["C_Item.GetItemInfo"] = { { args = { 1 }, returns = { "x" } }, { recording = "C_Item.GetItemInfo(6948)" } } },
        steps = { recCall("info_first", 1, { "x" }), recCall("info_first", 6948, { "Hearthstone" }) } })
    T.ok(arr.steps[1].ok and arr.steps[2].ok, "the array form, mixed with a hand-written rule")
    local grouped = run({ toc = REC_FOREVER, level = 6, groups = { { label = "g", mocks = { ["C_Item.GetItemInfo"] = { recording = "C_Item.GetItemInfo(6948)" } }, steps = { recCall("info_count", 6948, { 18 }) } } } })
    T.ok(grouped.steps[1].ok, "a group's mock too")
end)

test("the committed recordings replay the vendor, trainer and auction scenes of #240", function()
    local function call(entry, i, returns) return { call = { addon = "MockAddon", entry = entry, args = { i } }, returns = returns } end
    local era = run({ toc = REC_ERA, level = 5, mocks = {
        GetTrainerServiceInfo = { { recording = "class:GetTrainerServiceInfo(2)" }, { recording = "GetTrainerServiceInfo(3)" } },
        GetTrainerServiceCost = { recording = "class:GetTrainerServiceCost(3)" },
        GetAuctionItemLink = { recording = "GetAuctionItemLink(list,1)" },
        GetMerchantItemInfo = { recording = "gear:GetMerchantItemInfo(2)" } }, steps = {
        call("trainer_row", 2, { "Mend Pet", "nil", "unavailable" }), call("trainer_row", 3, { "Journeyman Herbalist", "nil", "unavailable" }),
        call("trainer_cost", 3, { 1200 }), call("auction_link", 1, { "|cff0070dd|Hitem:13146::::::::::::::::::|h[Shell Launcher Shotgun]|h|r" }),
        call("vendor_price", 2, { 5065 }) } })
    for i, s in ipairs(era.steps) do T.ok(s.ok, "era step " .. i .. ": " .. tostring(s.detail)) end
    local forever = run({ toc = REC_FOREVER, level = 5, mocks = { GetTrainerServiceInfo = { recording = "class:GetTrainerServiceInfo(4)" } },
        steps = { call("trainer_row", 4, { "Slow Fall", "unavailable", 135992 }) } })
    T.ok(forever.ok, "forever: " .. tostring(forever.steps[1] and forever.steps[1].detail))
end)

test("a table return replays as a table, each call gets its own copy, and a table argument matches by value", function()
    local function call(entry, args, returns) return { call = { addon = "MockAddon", entry = entry, args = args }, returns = returns } end
    local key = { itemID = 2589, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
    local r = run({ toc = REC_FOREVER, level = 5, mocks = {
        ["C_MerchantFrame.GetItemInfo"] = { args = { 1 }, returns = { { name = "Coarse Thread", price = 10, stackCount = 1, isUsable = true } } },
        ["C_AuctionHouse.GetCommoditySearchResultInfo"] = { args = { 2589, 1 }, returns = { { itemID = 2589, unitPrice = 15, owners = {} } } },
        ["C_AuctionHouse.GetItemSearchResultInfo"] = { args = { key, 1 }, returns = { { itemKey = key, buyoutAmount = 300, owners = {} } } },
        ["C_AuctionHouse.GetBrowseResults"] = { returns = { { { minPrice = 1 }, { minPrice = 2 } } } } }, steps = {
        call("vendor_info", { 1 }, { "Coarse Thread", 10, 1 }), call("vendor_info", { 1 }, { "Coarse Thread", 10, 1 }),
        call("commodity_price", { 2589, 1 }, { 15, 0 }),
        call("item_result", { { itemID = 2589, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, 1 }, { 300, 2589 }),
        call("item_result", { { itemID = 2589, itemLevel = 7, itemSuffix = 0, battlePetSpeciesID = 0 }, 1 }, {}),
        call("browse_count", {}, { 2 }) } })
    for i, s in ipairs(r.steps) do T.ok(s.ok, "step " .. i .. ": " .. tostring(s.detail)) end
end)

test("the committed Forever vendor and auction entries (measured 2026-11-27) replay as tables", function()
    local function call(entry, args, returns) return { call = { addon = "MockAddon", entry = entry, args = args }, returns = returns } end
    local r = run({ toc = REC_FOREVER, level = 5, mocks = {
        ["C_MerchantFrame.GetItemInfo"] = { recording = "C_MerchantFrame.GetItemInfo(1)" },
        ["C_AuctionHouse.GetCommoditySearchResultInfo"] = { { recording = "C_AuctionHouse.GetCommoditySearchResultInfo(2589,1)" }, { recording = "C_AuctionHouse.GetCommoditySearchResultInfo(2589,2)" } },
        ["C_AuctionHouse.GetBrowseResults"] = { recording = "C_AuctionHouse.GetBrowseResults()" } }, steps = {
        call("vendor_info", { 1 }, { "Coarse Thread", 10, 1 }), call("commodity_price", { 2589, 2 }, { 27, 0 }), call("browse_count", {}, { 20 }) } })
    for i, s in ipairs(r.steps) do T.ok(s.ok, "step " .. i .. ": " .. tostring(s.detail)) end
end)

test("a Forever gear-vendor row with a price replays from the recording (#242)", function()
    local r = run({ toc = REC_FOREVER, level = 5, mocks = { ["C_MerchantFrame.GetItemInfo"] = { recording = "gear:C_MerchantFrame.GetItemInfo(2)" } },
        steps = { { call = { addon = "MockAddon", entry = "vendor_info", args = { 2 } }, returns = { "Bastard Sword", 104, 1 } } } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
end)

test("every read-only window call can be mocked, and no call that buys, learns or bids can", function()
    local R = dofile("tools/entry_runner.lua")
    for _, n in ipairs({ "GetMerchantNumItems", "GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantItemID", "GetNumTrainerServices", "GetTrainerServiceInfo",
        "GetTrainerServiceCost", "GetTrainerServiceSkillReq", "GetTrainerServiceLevelReq", "IsTradeskillTrainer", "GetTrainerServiceTypeFilter",
        "GetNumAuctionItems", "GetAuctionItemInfo", "GetAuctionItemLink", "C_MerchantFrame.GetItemInfo", "C_AuctionHouse.GetBrowseResults",
        "C_AuctionHouse.GetItemSearchResultInfo", "C_AuctionHouse.GetCommoditySearchResultInfo", "C_AuctionHouse.GetItemKeyInfo" }) do T.ok(R.MOCKABLE[n], n) end
    for _, n in ipairs({ "BuyMerchantItem", "BuyTrainerService", "PlaceAuctionBid", "PickupMerchantItem", "StartAuction", "C_AuctionHouse.PlaceBid",
        "C_AuctionHouse.StartCommoditiesPurchase", "C_AuctionHouse.PostItem", "C_AuctionHouse.SendBrowseQuery", "C_MerchantFrame.SellAllJunkItems" }) do T.ok(not R.MOCKABLE[n], n) end
end)

-- #214: from level 5 any function the client's surface lists can be mocked, except Lua's own and the fake client's model.
test("a surface function the closed list does not name mocks at level 5, and fails the load below it", function()
    local spec = function(level) return { toc = REC_ERA, level = level, mocks = { GetSpellInfo = { args = { 133 }, returns = { "Fireball" } }, UnitLevel = { returns = { 60 } } },
        steps = { { call = { addon = "MockAddon", entry = "spell_name", args = { 133 } }, returns = { "Fireball" } },
                  { call = { addon = "MockAddon", entry = "unit_level", args = { "target" } }, returns = { 60 } } } } end
    local r5 = run(spec(5))
    T.ok(r5.ok, tostring(r5.steps[1] and r5.steps[1].detail))
    local r4 = run(spec(4))
    T.ok(not r4.ok and tostring(r4.steps[1].detail):find("mock GetSpellInfo is not on the allow list", 1, true), tostring(r4.steps[1] and r4.steps[1].detail))
end)

test("Lua's own functions and the fake client's model cannot be mocked at level 5", function()
    for _, n in ipairs({ "loadstring", "pcall", "string.format", "strsub", "tinsert", "InCombatLockdown", "hooksecurefunc", "CreateFrame", "issecurevariable", "C_Timer.After", "RunScript" }) do
        local r = run({ toc = REC_ERA, level = 5, mocks = { [n] = { returns = { 1 } } }, steps = { recCall("spell_name", 133, { nil }) } })
        T.ok(not r.ok and tostring(r.steps[1].detail):find("mock " .. n .. " is not on the allow list", 1, true), n .. ": " .. tostring(r.steps[1] and r.steps[1].detail))
    end
    local R = dofile("tools/entry_runner.lua")
    local H = select(5, dofile("tests/harness.lua")())
    T.ok(R.mockable("date", {}, H) and R.mockable("Mixin", {}, H), "the game's Lua helpers can be mocked")
    T.ok(not R.mockable("GetSpellInfo", nil, H), "below level 5 only the closed list")
end)

test("a level 5 mock of a function the client lacks still fails as missing", function()
    local r = run({ toc = REC_FOREVER, level = 5, mocks = { GetSpellInfo = { returns = { "x" } } }, steps = { recCall("spell_name", 133, { "x" }) } })
    T.ok(not r.ok and tostring(r.steps[1].detail):find("mock GetSpellInfo: the forever client has no such function", 1, true), tostring(r.steps[1] and r.steps[1].detail))
end)

test("the addon's recordings folder adds calls and wins over the bundled file", function()
    local dir = "tests/fixtures/MockAddon/recordings"
    local r = run({ toc = REC_ERA, level = 5, recordings = dir, mocks = { GetSpellInfo = { recording = "GetSpellInfo(133)" }, GetItemInfo = { recording = "GetItemInfo(6948)" } },
        steps = { recCall("spell_name", 133, { "Fireball" }), recCall("info_old", 6948, { "Hearthstone (the addon's)" }) } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail) .. " / " .. tostring(r.steps[2] and r.steps[2].detail))
    local function loadError(spec) local x = run(spec); return (not x.ok) and tostring(x.steps[1].detail) or "ran" end
    local missing = loadError({ toc = REC_ERA, level = 5, mocks = { GetSpellInfo = { recording = "GetSpellInfo(133)" } }, steps = { recCall("spell_name", 133, { "Fireball" }) } })
    T.ok(missing:find("no recording GetSpellInfo(133) for the era client (tools/recordings/era.json)", 1, true), missing)
    local both = loadError({ toc = REC_ERA, level = 5, recordings = dir, mocks = { GetSpellInfo = { recording = "GetSpellInfo(999)" } }, steps = { recCall("spell_name", 133, { "Fireball" }) } })
    T.ok(both:find("(tools/recordings/era.json or " .. dir .. "/era.json)", 1, true), both)
    local empty = run({ toc = REC_FOREVER, level = 5, recordings = dir, mocks = { ["C_Item.GetItemInfo"] = { recording = "C_Item.GetItemInfo(6948)" } }, steps = { recCall("info_first", 6948, { "Hearthstone" }) } })
    T.ok(empty.ok, "a folder without the client's file adds nothing: " .. tostring(empty.steps[1] and empty.steps[1].detail))
    local bad = loadError({ toc = REC_ERA, level = 5, recordings = "tests/fixtures/recordings-bad", mocks = { GetItemInfo = { recording = "GetItemInfo(6948)" } }, steps = { recCall("info_old", 6948, { "Hearthstone" }) } })
    T.ok(bad:find("tests/fixtures/recordings-bad/era.json has format 2", 1, true), bad)
    local low = loadError({ toc = REC_ERA, level = 4, recordings = dir, steps = { recCall("info_old", 6948, { "Real Item" }) } })
    T.ok(low:find("recordings needs offline level 5", 1, true), low)
end)

-- #273's first slice: offline hook steps run the developer's Lua with a small ctx API.
local HOOK_TOC, HOOKS = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/hooks/offline_hooks.lua"

test("level 9 reports a missing simulator argument even when the addon ignores it", function()
    local state, chosen = nil, {}
    local result = Runner.run({ toc = HOOK_TOC, level = 9, steps = { { hook = "bag" } } }, {
        loaded = function(_, st) state = st end,
        chosenDefaults = chosen,
        hooks = { bag = function(ctx)
            state.fireEvent("BAG_UPDATE", 0)
            T.eq(ctx.ns.count, 1)
            T.eq(chosen["eventPayloads.BAG_UPDATE"], nil)
            state.fireEvent("BAG_UPDATE")
            T.eq(ctx.ns.count, 2)
        end },
    })
    T.ok(result.steps[1].ok, result.steps[1].detail)
    T.eq(chosen["eventPayloads.BAG_UPDATE"], true)
end)
local function hk(name, extra) local s = { hook = name }; for k, v in pairs(extra or {}) do s[k] = v end; return s end
test("hook steps reach the addon's namespace, fire events and are judged like calls", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, mocks = { GetItemInfo = { returns = { "x" } } }, steps = {
        hk("count", { returns = { 0 } }),
        { event = { name = "BAG_UPDATE", args = { 0 } } },
        hk("count", { returns = { 1 } }),
        hk("fire_twice", { returns = { 2 } }),
        hk("count", { returns = { 3 } }),
        hk("info", { args = { "x" }, returns = { "era", 5, "x" } }),
        hk("mocked", { returns = { 2 } }),
        hk("boom", { throws = "bad thing" }),
        hk("same_ok"),
        hk("count", { returns = { 9 } }),
    } })
    same(names(r), { true, true, true, true, true, true, true, true, true, false })
    T.ok(r.steps[10].detail:find("returned [3], expected [9]", 1, true), r.steps[10].detail)
    T.eq(r.steps[1].kind, "hook")
end)

test("a hook that raises fails its step with the text, ctx.eq and ctx.same name the difference, and ctx.fire counts frames", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("rows"), hk("deep"), hk("boom"), hk("no_frame", { returns = { 0 } }) } })
    same(names(r), { false, false, false, true })
    T.ok(r.steps[1].detail:find("rows: expected 3, got 2", 1, true), r.steps[1].detail)
    T.ok(r.steps[2].detail:find("t.a.b: expected 2, got 1", 1, true), r.steps[2].detail)
    T.ok(r.steps[3].detail:find("threw bad thing", 1, true), r.steps[3].detail)
    T.ok(r.steps[4].detail:find("returned [0]", 1, true), "ctx.fire returns 0 when no frame registered the event")
end)

test("ctx.combat and ctx.advance drive the fake client's combat and clock", function()
    local r = run({ toc = HOOK_TOC, level = 6, hooks = HOOKS, steps = { hk("combat_timer", { returns = { true, 1 } }) } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
end)

test("a hook sees Lua's full library while the addon's code does not", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("libs", { returns = { "table", "nil" } }) } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
end)

test("ctx.ns follows a reload to the new load's namespace", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("mark"), hk("has_mark", { returns = { true } }), { reload = true }, hk("has_mark", { returns = { false } }) } })
    same(names(r), { true, true, true, true })
end)

test("a bad hooks file, an unknown name or a level below 5 fails the load before the addon runs", function()
    local function loadError(spec) local x = run(spec); return (not x.ok) and tostring(x.steps[1].detail) or "ran" end
    local steps = { hk("count") }
    T.ok(loadError({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("nope") } }):find("hook nope is not in " .. HOOKS, 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/hooks/missing.lua", steps = steps }):find("cannot be loaded", 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/hooks/raises.lua", steps = steps }):find("raised broken hooks file", 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/hooks/not_table.lua", steps = steps }):find("returned number, not a table", 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 5, steps = steps }):find("a hook step needs a hooks file", 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 4, hooks = HOOKS, steps = steps }):find("hooks needs offline level 5", 1, true))
    T.ok(loadError({ toc = HOOK_TOC, level = 4, steps = steps }):find("a hook step needs offline level 5", 1, true))
    local g = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, groups = { { steps = { hk("count", { returns = { 0 } }) } }, { steps = { hk("nope") } } } })
    T.ok(not g.ok and tostring(g.steps[1].detail):find("hook nope is not in", 1, true), "a name in a group is checked too")
end)

test("addon code a hook runs through ctx.fire and ctx.advance does not see the hidden globals", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("handler_libs", { returns = { "nil" } }), hk("timer_libs", { returns = { "nil" } }) } })
    same(names(r), { true, true })
end)

test("a hook gets every hidden global, require, dofile and loadfile included", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("all_libs", { returns = { "table", "table", "function", "function", "function", "table", "table" } }) } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
end)

test("a hook's own nil reads are not in the addon's nil-read report", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/MockAddon/hooks_inside.lua", steps = { hk("nil_read") } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    for _, n in ipairs(r.nilReads) do T.ok(n ~= "HookOnlyMissingGlobal", "a read in the hooks file is not the addon's") end
end)

test("ctx.fire checks the event against the client as an event step does", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("bad_event"), hk("short_event") } })
    same(names(r), { false, false })
    T.ok(r.steps[1].detail:find("the client has no event NOT_A_REAL_EVENT", 1, true), r.steps[1].detail)
    T.ok(r.steps[2].detail:find("ctx.fire gives 0", 1, true), r.steps[2].detail)
end)

test("a hook step keeps the addon's own value of a hidden name", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("ffi_mine", { returns = { true } }), hk("noop"), hk("ffi_mine", { returns = { true } }) } })
    same(names(r), { true, true, true })
end)

test("ctx.same compares a table that refers back to itself", function()
    local r = run({ toc = HOOK_TOC, level = 5, hooks = HOOKS, steps = { hk("cyclic") } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
end)

test("ctx.same tracks cyclic pairs by identity before crediting scenario checks", function()
    local checks = {}
    local function compare(ctx)
        local mt = { __eq = function() return true end }
        local actual = { value = 1 }
        actual.next = actual
        local first = setmetatable({ value = 1 }, mt)
        local second = setmetatable({ value = 2 }, mt)
        first.next, second.next = second, first
        ctx.raises(function() ctx.same(actual, first, "mismatch") end, "mismatch.next.value: expected 2, got 1")
        setmetatable(second, nil)
        second.value = 1
        ctx.same(actual, first, "equivalent")
    end
    local r = Runner.run({ toc = HOOK_TOC, level = 9, steps = { hk("compare") } },
        { hooks = { compare = compare }, checks = checks })
    T.ok(r.ok, r.steps[1].detail)
    T.same(checks, { "equivalent" })
end)

test("the hooks file does not run when the load is refused for another reason", function()
    local probe = {}
    _G.HookProbe = probe
    T.finally(function() _G.HookProbe = nil end)
    local r = run({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/hooks/marks.lua", mocks = { loadstring = { returns = { 1 } } }, steps = { hk("noop") } })
    T.ok(not r.ok and tostring(r.steps[1].detail):find("not on the allow list", 1, true), tostring(r.steps[1] and r.steps[1].detail))
    T.eq(probe.ran, nil, "the hooks file did not run")
    run({ toc = HOOK_TOC, level = 5, hooks = "tests/fixtures/hooks/marks.lua", steps = { hk("noop") } })
    T.eq(probe.ran, true, "it runs for a load that goes ahead")
end)

test("a recording that does not fit fails the load step and says why", function()
    local steps = { recCall("info_first", 6948, { "Hearthstone" }) }
    local function loadError(r) return (not r.ok) and tostring(r.steps[1].detail) or "ran" end
    T.ok(loadError(run({ toc = REC_FOREVER, level = 5, mocks = { GetItemInfo = { recording = "GetItemInfo(6948)" } }, steps = steps })):find("no recording GetItemInfo(6948) for the forever client", 1, true), "Forever has no such recording")
    T.ok(loadError(run({ toc = REC_ERA, level = 5, mocks = { ["C_Item.GetItemInfo"] = { recording = "GetItemInfo(6948)" } }, steps = steps })):find("is for another function", 1, true))
    T.ok(loadError(run({ toc = REC_ERA, level = 4, mocks = { GetItemInfo = { recording = "GetItemInfo(6948)" } }, steps = steps })):find("needs offline level 5", 1, true), "below level 5")
    T.ok(loadError(run({ toc = REC_ERA, level = 5, mocks = { GetItemInfo = { recording = "GetItemInfo(1)" } }, steps = steps })):find("no recording GetItemInfo(1) for the era client", 1, true), "an unknown label")
    T.ok(loadError(run({ toc = REC_ERA, level = 5, mocks = { GetItemInfo = { recording = "GetItemInfo(6948)", returns = { "x" } } }, steps = steps })):find("cannot be combined", 1, true), "a recording with returns")
    T.ok(run({ toc = REC_ERA, level = 5, mocks = { GetItemInfo = { returns = { "x" } } }, steps = { recCall("info_old", 1, { "x" }) } }).ok, "a plain mock still runs")
end)

test("the committed recordings name no character, realm or personal value", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    for _, client in ipairs({ "era", "forever" }) do
        local f = assert(io.open("tools/recordings/" .. client .. ".json")); local text = f:read("*a"); f:close()
        local rec = assert(jns.Json.Decode(text))
        T.eq(rec.format, 1); T.eq(rec.client, client); T.ok(next(rec.calls))
        T.ok(rec.rev == nil or (rec.rev >= 2 and rec.rev <= 5), "rev is absent in a file from before the window tags, or 2 to 5")
        for label, call in pairs(rec.calls) do
            T.ok(call.window == nil or call.window == "merchant" or call.window == "trainer" or call.window == "auction", label .. " has an unknown window tag")
            if call.api == "GetAuctionItemInfo" then
                for i = 12, 15 do T.ok(type(call.returns[i]) ~= "string" or call.returns[i] == "", label .. " names a bidder or a seller at return " .. i) end -- a nil is stored as false
            end
            T.ok(not label:find("player", 1, true), label .. " is a call on the player")
            for _, personal in ipairs({ "GetMoney", "GetItemCount", "UnitName", "GetRealmName", "GetTime", "GetServerTime" }) do
                T.ok(call.api ~= personal or (personal == "GetMoney" and call.window and label:find("^%l+:")), call.api .. " is personal") -- a balance is kept only beside a window scene
            end
        end
        T.ok(not text:find("|Hitem:6948::::::::10:", 1, true) and not text:find("|Hitem:%d+:[^|]*:%d+:%d+:", 1), "an item link carries no level or specialization")
    end
end)

test("levels 1 and 2 leave the stub CreateFrame and the CheckThat a prepare set after the run", function()
    _G.CreateFrame = nil
    local mine = {}
    run({ toc = TOC, steps = {} }, function() _G.CheckThat = mine end)
    T.eq(type(_G.CreateFrame), "function"); T.eq(_G.CheckThat, mine)
    run({ toc = TOC, mocks = { loadstring = {} }, steps = {} }, function() _G.CheckThat = mine end)
    T.eq(type(_G.CreateFrame), "function", "also when the load is refused"); T.eq(_G.CheckThat, mine)
end)

test("level 3: steps after a reload still say they ran with mocks", function()
    local r = run({ toc = LIFE, level = 3, mocks = { GetItemInfo = { returns = { "X" } } },
        steps = { call("item", nil, { "X" }), { reload = true }, call("item", nil, { "X" }) } })
    T.ok(r.ok); for _, s in ipairs(r.steps) do T.eq(s.mocked, true, s.kind .. " " .. s.step) end
end)

test("level 3: a block with steps and groups, or empty groups, fails the load step", function()
    local r = run({ toc = LIFE, level = 3, steps = { call("db", nil, { "x" }) }, groups = { { steps = {} } } })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("steps or groups, not both", 1, true), r.steps[1].detail)
    r = run({ toc = LIFE, level = 3, groups = {} })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("groups is empty", 1, true), r.steps[1].detail)
end)

test("level 3 puts the global table back after the run", function()
    _G.MockLifeLoose, _G.MockLifeDB = nil, nil
    run({ toc = LIFE, level = 3, steps = { { reload = true } } })
    T.eq(rawget(_G, "MockLifeLoose"), nil); T.eq(rawget(_G, "MockLifeDB"), nil)
end)

test("snapshot restore removes added globals and library keys and puts old values back", function()
    local H = select(5, dofile("tests/harness.lua")())
    _G.SnapKeep = 1
    local restore = H.snapshot()
    _G.SnapAdded, _G.SnapKeep, string.snapAdded = true, 2, true
    restore()
    T.eq(rawget(_G, "SnapAdded"), nil); T.eq(_G.SnapKeep, 1); T.eq(string.snapAdded, nil)
    _G.SnapKeep = nil
end)

test("snapshot restore empties a LibStub that was loaded before the snapshot", function()
    local H = select(5, dofile("tests/harness.lua")())
    local had = rawget(_G, "LibStub")
    T.finally(function() _G.LibStub = had end)
    _G.LibStub = nil
    assert(loadfile("CheckThat/Libs/LibStub/LibStub.lua"))()
    local stub = _G.LibStub
    local before = stub:NewLibrary("SnapOld", 1); before.v = 1
    local restore = H.snapshot()
    stub:NewLibrary("SnapOld", 2).v = 2
    stub:NewLibrary("SnapLib", 1).x = true
    T.ok(stub:GetLibrary("SnapLib", true), "the library registered")
    restore()
    T.eq(stub:GetLibrary("SnapLib", true), nil, "the registry is back to what it was")
    T.ok(stub:NewLibrary("SnapLib", 1), "a second load can register the same name")
    T.eq(stub:GetLibrary("SnapOld", true), before, "a library from before stays registered")
    T.eq(before.v, 1, "and holds what it held; an upgrade in place is undone")
    T.eq(select(2, stub:GetLibrary("SnapOld", true)), 1, "at its old minor")
end)

local CLOCK = "tests/fixtures/MockAddon/Clock.toc"
local function c(entry, args, returns) return { call = { addon = "MockAddon", entry = entry, args = args }, returns = returns } end
local function allOk(r) for _, s in ipairs(r.steps) do T.ok(s.ok, ("%s %s %d: %s"):format(tostring(s.group), s.kind, s.step, tostring(s.detail))) end; T.ok(r.ok) end

test("the event lists name every event the runner fires, with the same number of values", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fired = { ADDON_LOADED = 2, PLAYER_LOGIN = 0, PLAYER_ENTERING_WORLD = 2, PLAYER_LEAVING_WORLD = 0, PLAYER_LOGOUT = 0, ADDONS_UNLOADING = 1 }
    for client, interface in pairs({ era = 11509, forever = 16001 }) do
        local f = assert(io.open("tools/events/" .. client .. ".json")); local m = assert(jns.Json.Decode(f:read("*a"))); f:close()
        T.eq(m.format, 1); T.eq(m.client, client); T.eq(m.interface, interface)
        for ev, n in pairs(fired) do T.eq(m.events[ev] and m.events[ev].payload, n, client .. " " .. ev) end
    end
end)

test("level 4: a 2-second timer fires after wait 2 and not before", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("after", { 2 }, { true }), { wait = 1.5 }, c("fired", nil, { "no" }),
        { wait = 0.5 }, c("fired", nil, { 3 }) } }))
end)

test("level 4: GetTime and time() follow the clock", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("now", nil, { 1, 1764028800 }), { wait = 10 }, c("now", nil, { 11, 1764028810 }) } }))
end)

test("level 4: a ticker runs its iterations and a cancelled timer never runs", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("ticker", { 1, 3 }, { true }), c("cancelled_timer", { 1 }, { true }),
        { wait = 10 }, c("ticks", nil, { 3 }), c("fired", nil, { "no" }) } }))
end)

test("level 4: timers run by due time, then in the order they were made, and a timer made inside the wait runs", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("order", nil, { true }), { wait = 2 }, c("seen", nil, { "a,a2,b,c" }) } }))
end)

test("level 4: a timer that throws fails the wait step", function()
    local r = run({ toc = CLOCK, level = 4, steps = { c("boom_later", nil, { true }), { wait = 1 } } })
    T.eq(r.steps[2].ok, false); T.ok(r.steps[2].detail:find("late boom", 1, true), r.steps[2].detail)
end)

test("level 4: the clock goes on across a reload, its timers do not, and a group starts again", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("after", { 5 }, { true }), { wait = 2 }, { reload = true }, c("now", nil, { 3, 1764028802 }),
        { wait = 10 }, c("fired", nil, { "no" }) } }))
    allOk(run({ toc = CLOCK, level = 4, groups = { { steps = { { wait = 4 } } }, { steps = { c("now", nil, { 1, 1764028800 }) } } } }))
end)

test("level 4: RegisterEvent refuses an event the client does not have", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("register", { "MERCHANT_SHOW" }, { true }),
        c("register", { "NOT_AN_EVENT" }, { false, 'Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event "NOT_AN_EVENT"' }) } }))
end)

-- gap H6, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): the text names the function twice; a name in lower case registers; a number or "" is unknown
test("level 4: RegisterEvent reads an event name in any case and raises the game's text for a number or an empty name", function()
    allOk(run({ toc = CLOCK, level = 4, steps = { c("register", { "merchant_show" }, { true }),
        c("register", { 5 }, { false, 'Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event "5"' }),
        c("register", { "" }, { false, 'Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event ""' }) } }))
end)

test("level 4: an event step the client lacks, or with the wrong number of values, fails before load", function()
    _G.MockAddonRan = nil
    local r = run({ toc = CLOCK, level = 4, steps = { { event = { name = "NOT_AN_EVENT" } } } })
    T.eq(r.ok, false); T.eq(r.steps[1].step, 0); T.ok(r.steps[1].detail:find("the client has no event NOT_AN_EVENT", 1, true), r.steps[1].detail)
    r = run({ toc = CLOCK, level = 4, steps = { { event = { name = "BAG_UPDATE" } } } })
    T.ok(r.steps[1].detail:find("BAG_UPDATE carries 1 value(s), 1 of them always, and the step gives 0", 1, true), r.steps[1].detail)
    r = run({ toc = CLOCK, level = 4, steps = { { event = { name = "BAG_UPDATE", args = { 0 } } }, c("seen", nil, { "BAG_UPDATE 0" }) } })
    allOk(r)
end)

test("level 4: a timer that keeps making 0-second timers fails the wait instead of hanging", function()
    local r = run({ toc = CLOCK, level = 4, steps = { c("poll_forever", nil, { true }), { wait = 1 } } })
    T.eq(r.steps[2].ok, false); T.ok(r.steps[2].detail:find("keeps making 0-second timers", 1, true), r.steps[2].detail)
end)

test("level 4: a unit event reaches the frame only for the units it registered", function()
    local r = run({ toc = CLOCK, level = 4, steps = { c("unit", { "player" }, { true }),
        { event = { name = "UNIT_HEALTH", args = { "target" } } }, { event = { name = "UNIT_HEALTH", args = { "player" } } } } })
    T.ok(r.steps[2].detail:find("no frame registered UNIT_HEALTH", 1, true), r.steps[2].detail)
    T.eq(r.steps[3].detail, "fired at 1 frame(s)")
end)

test("level 4: time{...} converts a date, and NewTicker refuses iterations that are not a number", function()
    local ostime = os.time({ year = 2026, month = 1, day = 2, hour = 12 })
    allOk(run({ toc = CLOCK, level = 4, steps = { c("time_of", nil, { true }), c("bad_ticker", nil, { false, true }) } },
        function() _G.os_time_probe = ostime end))
end)

test("level 4: a run that fails before load puts the global table back", function()
    _G.time = nil
    run({ toc = CLOCK, level = 4, steps = { { event = { name = "NOPE" } } } })
    T.eq(rawget(_G, "time"), nil)
end)

test("level 5: the client's real surface, picked by the TOC's interface", function()
    allOk(run({ toc = CLOCK, level = 5, steps = { c("typo", nil, { true, "71313" }), c("has", { "GetItemInfo" }, { "function" }) } }))
    allOk(run({ toc = CLOCK, level = 4, steps = { c("typo", nil, { false, "63000" }) } }))
    local r = run({ toc = HIDDEN_TOC, level = 5, steps = {} })
    T.ok(r.ok); T.eq(r.interface, 16001)
end)

test("level 5: a mock of a function the client lacks fails the load", function()
    local r = run({ toc = HIDDEN_TOC, level = 5, mocks = { GetItemInfo = { returns = { "x" } } }, steps = {} })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("mock GetItemInfo: the forever client has no such function", 1, true), r.steps[1].detail)
    r = run({ toc = HIDDEN_TOC, level = 5, mocks = { ["C_Item.GetItemInfo"] = { returns = { "x" } } }, steps = {} })
    T.ok(r.ok, r.steps[1] and r.steps[1].detail)
    r = run({ toc = TOC, level = 5, mocks = { GetItemInfo = { returns = { "x" } } }, steps = { { call = { addon = "MockAddon", entry = "captured_name", args = { 1 } }, returns = { "x" } } } })
    T.ok(r.ok, r.steps[1].detail)
end)

test("levels 1 to 3 keep GetTime at 1 and timers queued, check no event list, and refuse a wait step", function()
    local r = run({ toc = CLOCK, level = 3, steps = { c("after", { 0 }, { true }), c("fired", nil, { "no" }), c("register", { "NOT_AN_EVENT" }, { true }),
        { event = { name = "NOT_AN_EVENT" } } } })
    T.ok(r.steps[1].ok and r.steps[2].ok and r.steps[3].ok, r.steps[2].detail .. " / " .. r.steps[3].detail)
    T.eq(r.steps[4].detail, "fired at 1 frame(s)", "below level 4 any event name registers and fires")
    T.eq(GetTime(), 1)
    for lv = 1, 3 do
        r = run({ toc = CLOCK, level = lv, steps = { { wait = 1 } } })
        T.eq(r.ok, false); T.ok(r.steps[1].detail:find("a wait step needs offline level 4", 1, true), r.steps[1].detail)
    end
end)

-- ct test (#273): tools/addon_test.lua hands a test function in as opts.hooks; ctx.reload, ctx.ok and ctx.raises serve tests and hooks.
local TESTED = "tests/fixtures/TestedAddon/TestedAddon_Vanilla.toc"
local function tested(fn, extra)
    local spec = { toc = TESTED, level = 9, steps = { { hook = "t" } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return (Runner.run(spec, { hooks = { t = fn }, hooksFile = "tests/fixtures/TestedAddon/tests/test_core.lua" }))
end
test("ctx.reload keeps the saved variables, gives a new load and moves ctx.ns to it", function()
    local seen = {}
    local r = tested(function(ctx)
        local old = ctx.ns
        seen.before = old.runs
        ctx.reload()
        seen.after, seen.moved = ctx.ns.runs, ctx.ns ~= old
    end, { savedVariables = { TestedAddonDB = { runs = 1 } } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { before = 2, after = 3, moved = true })
end)

test("a frame the test holds across ctx.reload keeps its widget state", function()
    local seen = {}
    local r = tested(function(ctx)
        local f = CreateFrame("Frame")
        local child = CreateFrame("Frame", nil, f)
        f:SetSize(37, 41); f:SetAlpha(0.5)
        f.mine = "own"
        local function fields() local n = 0; for _ in pairs(f) do n = n + 1 end; return n end
        local before = fields()
        ctx.reload()
        ctx.reload()
        seen.added = fields() - before
        seen.w, seen.h, seen.a, seen.child, seen.own = f:GetWidth(), f:GetHeight(), f:GetAlpha(), child:GetParent() == f, f.mine
        f:SetWidth(12)
        seen.set = f:GetWidth()
    end)
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { w = 37, h = 41, a = 128 / 255, child = true, own = "own", added = 0, set = 12 })
end)

test("ctx.reload raises with the handler's error when the logout fails", function()
    local r = tested(function(ctx)
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_LOGOUT")
        f:SetScript("OnEvent", function() error("logout broke") end)
        ctx.reload()
    end)
    T.eq(r.ok, false)
    T.ok(r.steps[1].detail:find("the reload failed: PLAYER_LOGOUT handler threw", 1, true), r.steps[1].detail)
    T.ok(r.steps[1].detail:find("logout broke", 1, true), r.steps[1].detail)
end)

test("ctx.ok and ctx.raises fail with what was wrong, and ctx.raises returns the error", function()
    local function detail(fn) local r = tested(fn); return r.ok, r.steps[1].detail end
    local ok1, d1 = detail(function(ctx) ctx.ok(nil, "the flag") end)
    T.eq(ok1, false); T.ok(d1:find("the flag: expected a true value, got nil", 1, true), d1)
    local ok2, d2 = detail(function(ctx) ctx.raises(function() end, nil, "sell") end)
    T.eq(ok2, false); T.ok(d2:find("sell: expected an error, the call returned", 1, true), d2)
    local ok3, d3 = detail(function(ctx) ctx.raises(function() error("out of range") end, "in combat", "sell") end)
    T.eq(ok3, false); T.ok(d3:find('sell: expected an error containing "in combat"', 1, true), d3)
    local got
    local ok4 = detail(function(ctx) ctx.combat(true); got = ctx.raises(ctx.ns.Sell, "in combat"); ctx.ok(ctx.ns.count == 0) end)
    T.eq(ok4, true); T.ok(tostring(got):find("in combat", 1, true), tostring(got))
end)

-- #309: ctx.mock replaces a mock's answers while the test runs.
test("ctx.mock changes a mock's answers from the next call, for a capture too, and across a reload", function()
    local seen = {}
    local r = tested(function(ctx)
        local captured = GetMoney -- a capture of the mock in place keeps working and sees the new answers
        seen.before = ctx.ns.Money()
        ctx.mock("GetMoney", { returns = { 990000 } })
        seen.after, seen.captured = ctx.ns.Money(), captured()
        seen.calls = ctx.mockCalls("GetMoney")
        ctx.mock("GetMoney", { { args = { "x" }, returns = { 1 } }, { returns = { 2 } } })
        seen.list = { GetMoney("x"), GetMoney() }
        ctx.reload()
        seen.reloaded, seen.calls2 = ctx.ns.Money(), ctx.mockCalls("GetMoney")
    end, { mocks = { GetMoney = { returns = { 5 } } } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { before = 5, after = 990000, captured = 990000, calls = 3, list = { 1, 2 }, reloaded = 2, calls2 = 6 })
end)

test("named table mocks support startup and runtime Kiosk reads and preserve attribution", function()
    local api = "Kiosk.ShouldDeleteAllCharacters"
    local trace, answers, measurements = { wanted = { [api] = true }, rows = {}, seen = {} }, {}, {}
    local readInTest = assert(loadstring([[
        local answer = Kiosk.ShouldDeleteAllCharacters()
        return answer
    ]], "@tests/fixtures/MockAddon/tests/kiosk-fixture.lua"))
    local r = Runner.run({ toc = REC_FOREVER, level = 9, mocks = { [api] = { returns = { false } } },
        steps = { { hook = "t" } } }, {
        testDir = "tests/fixtures/MockAddon/tests", gapTrace = trace, mockAnswers = answers, measuredCalls = measurements,
        loaded = function(ns)
            ns.readKiosk = assert(loadstring([[
                local read = Kiosk.ShouldDeleteAllCharacters
                return function()
                    local answer = read()
                    return answer
                end
            ]], "@tests/fixtures/MockAddon/kiosk-fixture.lua"))()
        end,
        hooks = { t = function(ctx)
            ctx.eq(ctx.ns.readKiosk(), false)
            ctx.mock(api, { returns = { true } })
            ctx.eq(ctx.ns.readKiosk(), true)
            ctx.eq(readInTest(), true) -- test-only call must not count as addon use
            ctx.eq(ctx.mockCalls(api), 3)
        end },
    })
    T.ok(r.ok, tostring(r.steps[1].detail))
    T.same(answers, { [api] = { matched = 2 } })
    T.same(measurements, {})
    local byOwner = {}
    for _, row in ipairs(trace.rows) do byOwner[row.owner] = row.mock end
    T.same(byOwner, { addon = "matched", test = "matched" })

    r = tested(function(ctx)
        ctx.mock(api, { returns = { true } })
        ctx.eq(Kiosk.ShouldDeleteAllCharacters(), true)
    end, { toc = REC_FOREVER })
    T.ok(r.ok, tostring(r.steps[1].detail))
end)

test("named table mocks reject missing members, other clients and protected roots", function()
    local api = "Kiosk.ShouldDeleteAllCharacters"
    for _, case in ipairs({
        { REC_ERA, 9, api, "the era client has no such function" },
        { REC_FOREVER, 9, "Kiosk.MissingMethod", "the forever client has no such function" },
        { REC_FOREVER, 9, "Kiosk.ShutdownSession", "the forever client has no such function" },
        { REC_FOREVER, 9, "Kiosk..ShouldDeleteAllCharacters", "the forever client has no such function" },
        { REC_FOREVER, 9, "table.freeze", "not on the allow list" },
        { REC_FOREVER, 9, "C_Timer.After", "not on the allow list" },
    }) do
        local toc, level, name, reason = unpack(case)
        local r = run({ toc = toc, level = level, mocks = { [name] = { returns = {} } }, steps = {} })
        T.eq(r.ok, false)
        T.ok(r.steps[1].detail:find(reason, 1, true), r.steps[1].detail)
        r = tested(function(ctx)
            ctx.raises(function() ctx.mock(name, { returns = {} }) end, reason)
        end, { toc = toc, level = level })
        T.ok(r.ok, tostring(r.steps[1].detail))
    end
end)

test("ctx.mock mocks a name not mocked before and reads a recording", function()
    local seen = {}
    local r = tested(function(ctx)
        ctx.mock("GetMoney", { returns = { 7 } })
        seen.money = ctx.ns.Money()
        ctx.mock("GetItemInfo", { { recording = "GetItemInfo(6948)" } })
        seen.item = GetItemInfo(6948)
    end)
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { money = 7, item = "Hearthstone" })
end)

test("the uncached item gate goes over a mock ctx.mock sets", function()
    local seen = {}
    local r = tested(function(ctx)
        ctx.mock("GetItemInfo", { returns = { "Hearthstone" } })
        seen.first = GetItemInfo(6948) or "none"
        ctx.advance(0)
        seen.after = GetItemInfo(6948)
    end, { uncachedItems = { 6948 } })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { first = "none", after = "Hearthstone" })
end)

test("ctx.mock raises for a name off the allow list, one the client lacks, and a bad shape", function()
    local errs = {}
    local r = tested(function(ctx)
        errs.unlisted = ctx.raises(function() ctx.mock("CreateFrame", { returns = {} }) end)
        errs.absent = ctx.raises(function() ctx.mock("NoSuchGameCall", { returns = { 1 } }) end)
        errs.shape = ctx.raises(function() ctx.mock("GetMoney", 5) end)
        errs.key = ctx.raises(function() ctx.mock("GetMoney", { retruns = { 1 } }) end)
        errs.mixed = ctx.raises(function() ctx.mock("GetItemInfo", { recording = "GetItemInfo(6948)", returns = { 1 } }) end)
        errs.norec = ctx.raises(function() ctx.mock("GetItemInfo", { recording = "GetItemInfo(1)" }) end)
        errs.name = ctx.raises(function() ctx.mock(nil, {}) end)
    end)
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    local function has(k, text) T.ok(tostring(errs[k]):find(text, 1, true), k .. ": " .. tostring(errs[k])) end
    has("unlisted", "ctx.mock: mock CreateFrame is not on the allow list")
    has("absent", "ctx.mock: mock NoSuchGameCall: the era client has no such function")
    has("shape", "ctx.mock: the answers of GetMoney are a table")
    has("key", "unknown key retruns")
    has("mixed", "a recording cannot be combined with args or returns")
    has("norec", "no recording GetItemInfo(1) for the era client")
    has("name", "the first value is the function's name")
end)

test("a hooks table from ct test needs the named function, and a plan block still needs its hooks file", function()
    local r = Runner.run({ toc = TESTED, level = 9, steps = { { hook = "nope" } } }, { hooks = { t = function() end }, hooksFile = "x/test_a.lua" })
    T.eq(r.ok, false); T.ok(r.steps[1].detail:find("hook nope is not in x/test_a.lua", 1, true), r.steps[1].detail)
    local p = run({ toc = TESTED, level = 9, steps = { { hook = "t" } } })
    T.eq(p.ok, false); T.ok(p.steps[1].detail:find("a hook step needs a hooks file", 1, true), p.steps[1].detail)
end)

test("ctx.reload runs the logout as addon code and gives the test its library back", function()
    local seen = {}
    local r = tested(function(ctx)
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_LOGOUT")
        f:SetScript("OnEvent", function() seen.logoutIo = io == nil end)
        ctx.reload()
        seen.io, seen.req = io ~= nil, require ~= nil
    end)
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { logoutIo = true, io = true, req = true })
end)

test("ctx.fire from a handler fires, and ctx.reload from a handler says where it runs", function()
    local seen = {}
    local r = tested(function(ctx)
        local f = CreateFrame("Frame")
        f:RegisterEvent("BAG_UPDATE")
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        f:SetScript("OnEvent", function(_, ev)
            if ev == "PLAYER_TARGET_CHANGED" then seen.nested = ctx.fire("BAG_UPDATE", 0)
            else seen.ok, seen.err = pcall(ctx.reload) end
        end)
        ctx.fire("PLAYER_TARGET_CHANGED")
    end)
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    T.eq(seen.nested, 2, "the addon's frame and the test's frame")
    T.eq(seen.ok, false)
    T.ok(tostring(seen.err):find("ctx.reload runs from the test or hook itself", 1, true), tostring(seen.err))
end)

test("ct test's interface and addon name win over the TOC's first number and the folder", function()
    local seen = {}
    local r = Runner.run({ toc = "tests/fixtures/TestedAddon/TestedAddon.toc", level = 9, steps = { { hook = "t" } } },
        { hooks = { t = function(ctx) seen.client = ctx.client; seen.build = select(4, GetBuildInfo()) end }, interface = 16001, addonName = "Named" })
    T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail))
    same(seen, { client = "forever", build = 16001 })
end)

test("an absolute path is kept on any system, and a relative one is under the root", function()
    T.eq(Runner.pathJoin("r", "/a/b.toc"), "/a/b.toc")
    T.eq(Runner.pathJoin("r", "C:\\a\\b.toc"), "C:\\a\\b.toc")
    T.eq(Runner.pathJoin("r", "C:/a/b.toc"), "C:/a/b.toc")
    T.eq(Runner.pathJoin("r", "\\\\srv\\a.toc"), "\\\\srv\\a.toc")
    T.eq(Runner.pathJoin("r", "a/b.toc"), "r/a/b.toc")
end)

-- #285: ct test gets CheckThat's own API (opts.checkThat); offline blocks keep the older fake.
local function withCT(fn, order, extra)
    local spec = { toc = TESTED, level = 9, steps = { { hook = "t" } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return (Runner.run(spec, { hooks = { t = fn }, hooksFile = "tests/fixtures/TestedAddon/tests/test_core.lua", checkThat = order or "early" }))
end
local function passes(r) T.ok(r.ok, tostring(r.steps[1] and r.steps[1].detail)) end
local function fails(r, text) T.eq(r.ok, false); T.ok(tostring(r.steps[1].detail):find(text, 1, true), tostring(r.steps[1].detail)) end

test("an offline block keeps the older fake CheckThat, and ctx.run says it needs ct test", function()
    local seen = {}
    local r = tested(function(ctx)
        seen.api, seen.onRun = ctx.ns.ct.api, CheckThat.OnRun
        CheckThat.Report("TestedAddon", "k", 1)
        seen.reports = ctx.reports()
        seen.ok, seen.err = pcall(ctx.run, "start")
    end)
    passes(r)
    T.eq(seen.api, "too old"); T.eq(seen.onRun, nil)
    same(seen.reports, { "[TestedAddon] k=1" })
    T.eq(seen.ok, false); T.ok(tostring(seen.err):find("ctx.run needs CheckThat's own API", 1, true), tostring(seen.err))
end)

test("ct test's CheckThat is the game's table: API 4, Commands' checks, Report only in a run", function()
    local seen = {}
    passes(withCT(function(ctx)
        seen.api, seen.proto = CheckThat.API_VERSION, CheckThat.PROTOTYPE
        seen.cmd, seen.denied = CheckThat.Commands("TestedAddon", { "/tested" }), CheckThat.Commands("TestedAddon", { "/run" })
        seen.outside = CheckThat.Report("TestedAddon", "k", 1)
        ctx.run("start")
        seen.inside, seen.bad = CheckThat.Report("TestedAddon", "k", 2), CheckThat.Report("TestedAddon", "k", {})
        seen.reports = ctx.reports()
    end))
    same(seen, { api = 5, cmd = true, denied = false, outside = false, inside = true, bad = false, reports = { "[TestedAddon] mode=test", "[TestedAddon] k=2" } })
end)

test("ctx.run replaces an open run, checks its values and raises the callback's error", function()
    local seen = {}
    passes(withCT(function(ctx)
        ctx.run("start", { plan = "A" })
        ctx.run("start", { plan = "B", runId = "r2" })
        seen.active = CheckThat.ActiveRun("TestedAddon")
        ctx.run("end", { reason = "deleted" })
        seen.events = { unpack(ctx.ns.ct.events) }
        seen.noRun = select(2, pcall(ctx.run, "end"))
        ctx.run("start", { plan = "C" })
        seen.reason = select(2, pcall(ctx.run, "end", { reason = "lost" }))
        ctx.run("end")
        seen.event = select(2, pcall(ctx.run, "stop"))
        seen.broken = select(2, pcall(ctx.run, "start", { plan = "Broken" }))
        pcall(ctx.run, "end") -- the Broken plan's callback raises at its end too
        ctx.run("start", { plan = "Other", addon = "OtherAddon" })
        seen.other, seen.count = CheckThat.ActiveRun("TestedAddon"), #ctx.ns.ct.events
    end))
    same(seen.events, { "start:A", "end:replaced", "start:B", "end:deleted" })
    T.eq(seen.count, 8, "C's start and end, Broken's start and end, none for another addon's run")
    T.eq(seen.active, "B")
    T.ok(tostring(seen.noRun):find("no run is open", 1, true), tostring(seen.noRun))
    T.ok(tostring(seen.reason):find("ended, replaced or deleted, got lost", 1, true), tostring(seen.reason))
    T.ok(tostring(seen.event):find('"start" or "end", got stop', 1, true), tostring(seen.event))
    T.ok(tostring(seen.broken):find("the addon's OnRun function raised", 1, true) and tostring(seen.broken):find("callback broke", 1, true), tostring(seen.broken))
    T.eq(seen.other, nil, "a plan for another addon")
end)

test("ctx.entry runs as addon code and is refused in combat", function()
    local seen = {}
    passes(withCT(function(ctx)
        CheckThat.Entry("TestedAddon", "io", function() return io == nil end)
        seen.addonCode = ctx.entry("io")
        ctx.combat(true)
        seen.err = select(2, pcall(ctx.entry, "count"))
    end))
    T.eq(seen.addonCode, true)
    T.ok(tostring(seen.err):find("entry count is refused in combat", 1, true), tostring(seen.err))
end)

test("late: CheckThat's global comes after the addon's ADDON_LOADED, with its own ADDON_LOADED next", function()
    local order = {}
    local function probe(H, st)
        local create = CreateFrame
        local ev = create("Frame")
        ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("VARIABLES_LOADED")
        ev:SetScript("OnEvent", function(_, e, a, b) order[#order + 1] = ("%s:%s:%s:%s"):format(e, tostring(a), tostring(b), tostring(CheckThat ~= nil)) end)
    end
    local r = Runner.run({ toc = TESTED, level = 9, steps = { { hook = "t" } } },
        { hooks = { t = function(ctx) order.api = ctx.ns.ct.api end }, hooksFile = "x/t.lua", checkThat = "late", prepare = probe })
    passes(r)
    -- CheckThat sets its global in its own ADDON_LOADED handler; a frame from before it gets that event first and sees no global yet.
    -- The second value: CheckThat has Bindings.xml.
    same(order, { "ADDON_LOADED:TestedAddon:false:false", "ADDON_LOADED:CheckThat:true:false", "VARIABLES_LOADED:nil:nil:true", api = 5 })
    local m = Runner.run({ toc = TESTED, level = 9, steps = { { hook = "t" } } },
        { hooks = { t = function(ctx) order.missing = { ctx.ns.ct.api, CheckThat } end }, hooksFile = "x/t.lua", checkThat = "missing" })
    passes(m)
    same(order.missing, { "none" })
end)

test("ctx.entry in an offline block reaches the older fake's entries, and is nil for an unknown name", function()
    local seen = {}
    passes(tested(function(ctx)
        CheckThat.Entry("TestedAddon", "two", function() return 2 end)
        CheckThat.Entry("TestedAddon", "bad", function() error("bad entry") end)
        seen.two, seen.none = ctx.entry("two"), ctx.entry("nope")
        seen.err = select(2, pcall(ctx.entry, "bad"))
    end))
    T.eq(seen.two, 2); T.eq(seen.none, nil)
    T.ok(tostring(seen.err):find("entry bad threw", 1, true) and tostring(seen.err):find("bad entry", 1, true), tostring(seen.err))
end)

test("ctx.entry and an OnRun function run under the script-time budget", function()
    local seen = {}
    passes(withCT(function(ctx)
        CheckThat.Entry("TestedAddon", "loop", function() while true do end end)
        seen.entry = select(2, pcall(ctx.entry, "loop"))
        CheckThat.OnRun("TestedAddon", function() while true do end end)
        seen.run = select(2, pcall(ctx.run, "start"))
    end))
    T.ok(tostring(seen.entry):find("script ran too long", 1, true), tostring(seen.entry))
    T.ok(tostring(seen.run):find("script ran too long", 1, true), tostring(seen.run))
end)

test("ctx.run gives the info defaults, checks info, and only opens a run with CheckThat missing", function()
    local got = {}
    passes(withCT(function(ctx)
        CheckThat.OnRun("TestedAddon", function(event, info) got[#got + 1] = { event, info.plan, info.digest, info.runId, info.reason } end)
        ctx.run("start"); ctx.run("end")
        got.notTable = select(2, pcall(ctx.run, "start", "Bags"))
    end))
    same(got[1], { "start", "Test plan", "00000000", "ct-test-1" })
    same(got[2], { "end", "Test plan", "00000000", "ct-test-1", "ended" })
    T.ok(tostring(got.notTable):find("ctx.run: info is a table", 1, true), tostring(got.notTable))
    local m = {}
    passes(withCT(function(ctx) ctx.run("start"); m.ok = select(1, pcall(ctx.run, "end")); m.ct = CheckThat end, "missing"))
    same(m, { ok = true })
end)

test("a tight loop in a handler a hook fires is stopped by the budget, though the runner hides jit from addon code", function()
    local seen
    passes(tested(function(ctx)
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        f:SetScript("OnEvent", function() local i = 0; while true do i = i + 1 end end)
        seen = select(2, pcall(ctx.fire, "PLAYER_TARGET_CHANGED"))
    end))
    T.ok(tostring(seen):find("script ran too long", 1, true), tostring(seen))
end)

test("ctx.reports is a copy for this load, and an OnRun error when the addon registers fails ctx.reload", function()
    local seen = {}
    passes(withCT(function(ctx)
        ctx.run("start")
        local r = ctx.reports(); r[1] = "changed"
        seen.before = ctx.reports()
        ctx.reload()
        seen.after = ctx.reports()
        ctx.run("end")
        pcall(ctx.run, "start", { plan = "Broken" })
        seen.err = select(2, pcall(ctx.reload))
    end))
    same(seen.before, { "[TestedAddon] mode=test" })
    same(seen.after, { "[TestedAddon] mode=test" }, "the new load's own fact, from start again")
    T.ok(tostring(seen.err):find("raised at the reload", 1, true) and tostring(seen.err):find("callback broke", 1, true), tostring(seen.err))
end)

test("late: a run open across a reload starts again once the addon finds CheckThat", function()
    local seen = {}
    passes(withCT(function(ctx)
        ctx.run("start", { plan = "Bags" })
        ctx.reload()
        seen.events, seen.active, seen.mode = { unpack(ctx.ns.ct.events) }, ctx.ns.ct.active, ctx.ns.testMode
    end, "late"))
    same(seen, { events = { "start:Bags" }, active = "Bags", mode = true })
end)

test("CheckThat is not in the nil-read report when ct test chose to load it late or not at all", function()
    for _, order in ipairs({ "late", "missing" }) do
        local r = withCT(function() end, order)
        passes(r)
        for _, n in ipairs(r.nilReads) do T.ok(n ~= "CheckThat", order) end
    end
end)


-- Offline level 7: the fake client's widgets, event registration, OnUpdate, combat events, addon metadata and clocks follow the game.
-- Each test runs one hook (a function of this file) at level 7 and, where a behavior changed, at level 6 to show the old answer stays.
local function hookAt(level, fn, toc, opts)
    local o = { hooks = { t = fn } }
    for k, v in pairs(opts or {}) do o[k] = v end
    local r = Runner.run({ toc = toc or HOOK_TOC, level = level, steps = { { hook = "t" } } }, o)
    T.ok(r.steps[1] and r.steps[1].kind == "hook", "the hook ran: " .. tostring(r.steps[1] and r.steps[1].detail))
    return r.steps[1].ok, r.steps[1].detail, r.interactions
end
local function returned(level, fn, toc, opts)
    local ok, detail = hookAt(level, fn, toc, opts)
    T.ok(ok, tostring(detail))
    return detail
end

test("level 7: widget getters answer with the right types, and level 6 keeps the stub frame", function()
    local function getters()
        local p = CreateFrame("Frame", "CTL7Parent")
        local f = CreateFrame("CheckButton", "CTL7Check", p)
        f:SetAttribute("type", "macro")
        local h = function() end
        f:SetScript("OnShow", h)
        f:SetAlpha(0.5); f:SetScale(2); f:SetID(3); f:SetChecked(true)
        local s = CreateFrame("Slider"); s:SetValue(4)
        local fs = f:CreateFontString("CTL7Text")
        return type(f:GetName()), f:GetName(), f:GetParent() == p, f:GetAttribute("type"), f:GetScript("OnShow") == h, f:GetAlpha(), f:GetScale(),
            f:GetID(), f:GetChecked(), s:GetValue(), CreateFrame("Frame"):GetName(), f:IsProtected(), fs:GetParent() == f, fs:GetName(),
            CreateFrame("Frame", nil, nil, "SecureFrameTemplate"):IsProtected()
    end
    T.eq(returned(7, getters), "returned [string, CTL7Check, true, macro, true, 0.5, 2, 3, true, 4, nil, false, true, CTL7Text, true, true]")
    T.ok(returned(6, getters):find("^returned %[table, table: "), "level 6: GetName gives the stub frame")
end)

test("level 9: SetAlpha clamps to 0 to 1 and keeps a step of 1/255 (measured, gap W1); level 8 keeps the value given", function()
    local function alphas()
        local f = CreateFrame("Frame")
        local got = {}
        for _, a in ipairs({ -1, 2, 0.5, 0, 1 }) do f:SetAlpha(a); got[#got + 1] = f:GetAlpha() end
        return unpack(got)
    end
    T.eq(returned(9, alphas), "returned [0, 1, 0.50196078431373, 0, 1]")
    T.eq(returned(8, alphas), "returned [0, 1, 0.5, 0, 1]")
end)

test("level 7: SetAlpha keeps 0 to 1, a hidden parent hides a child, and defaults are numbers", function()
    T.eq(returned(7, function()
        local p = CreateFrame("Frame"); local c = CreateFrame("Frame", nil, p)
        p:Hide(); c:SetAlpha(3)
        local d = CreateFrame("Frame")
        return c:IsShown(), c:IsVisible(), c:GetAlpha(), d:GetAlpha(), d:GetScale(), d:GetID(), CreateFrame("CheckButton"):GetChecked(), CreateFrame("StatusBar"):GetValue()
    end), "returned [true, false, 1, 1, 1, 0, false, 0]")
end)

test("level 7: UnregisterAllEvents, RegisterAllEvents and IsEventRegistered follow the game, and level 6 keeps the old registration", function()
    local function events(ctx)
        local n = 0
        local f = CreateFrame("Frame")
        f:SetScript("OnEvent", function() n = n + 1 end)
        f:RegisterEvent("PLAYER_MONEY")
        f:RegisterUnitEvent("UNIT_HEALTH", "player", "target")
        local a1, a2, a3 = f:IsEventRegistered("UNIT_HEALTH")
        local b = f:IsEventRegistered("BAG_UPDATE")
        f:UnregisterAllEvents()
        ctx.fire("PLAYER_MONEY")
        local c = f:IsEventRegistered("PLAYER_MONEY")
        local nAll = select("#", f:RegisterAllEvents()) -- returns nothing (measured)
        ctx.fire("PLAYER_MONEY")
        f:UnregisterEvent("PLAYER_MONEY") -- does not stop an all-events frame
        ctx.fire("PLAYER_MONEY")
        -- measured (CTProbe v11, Era 1.15.9 and Forever 1.60.1): IsEventRegistered answers false for an event the frame gets only
        -- through RegisterAllEvents, and for a name that is no event, without an error
        return a1, a2, a3, b, c, n, nAll, f:IsEventRegistered("BAG_UPDATE"), f:IsEventRegistered("PLAYER_LOGIN"), f:IsEventRegistered("CTPROBE_NOT_AN_EVENT")
    end
    T.eq(returned(7, events), "returned [true, player, target, false, false, 2, 0, false, false, false]")
    T.eq(returned(7, events, "tests/fixtures/MockAddon/MockAddon_Camelot.toc"), "returned [true, player, target, false, false, 2, 0, false, false, false]")
    local function old(ctx)
        local n = 0
        local f = CreateFrame("Frame")
        f:SetScript("OnEvent", function() n = n + 1 end)
        f:RegisterEvent("PLAYER_MONEY")
        f:UnregisterAllEvents()
        ctx.fire("PLAYER_MONEY")
        return n
    end
    T.eq(returned(6, old), "returned [1]", "level 6: UnregisterAllEvents is the stub, so the event still arrives")
end)

test("each way to register gets the event in the order of the frames, also at level 9 where only the frames that listen are looked at", function()
    local level
    local function events(ctx)
        local order, made = {}, nil
        local function frame(name) local f = CreateFrame("Frame"); f:SetScript("OnEvent", function() order[#order + 1] = name end); return f end
        local all, unit, late, plain, silent, gone = frame("all"), frame("unit"), frame("late"), frame("plain"), frame("silent"), frame("gone")
        if level == 9 then -- the callbacks came with level 9
            CreateFrame("Frame"):RegisterEventCallback("UNIT_HEALTH", function() order[#order + 1] = "callback" end)
            CreateFrame("Frame"):RegisterUnitEventCallback("UNIT_HEALTH", function() order[#order + 1] = "unitcallback" end, "player")
        end
        gone:RegisterEvent("UNIT_HEALTH"); gone:UnregisterAllEvents()
        plain:SetScript("OnEvent", function()
            order[#order + 1] = "plain"
            if not made then made = frame("made"); made:RegisterEvent("UNIT_HEALTH") end
        end)
        plain:RegisterEvent("unit_health") -- any case
        unit:RegisterUnitEvent("UNIT_HEALTH", "player")
        all:RegisterAllEvents()
        silent:RegisterEvent("PLAYER_MONEY")
        late:RegisterEvent("UNIT_HEALTH")
        ctx.fire("UNIT_HEALTH", "player")
        order[#order + 1] = "|"
        late:UnregisterEvent("UNIT_HEALTH")
        ctx.fire("UNIT_HEALTH", "target")
        return table.concat(order, " ")
    end
    for _, toc in ipairs({ "tests/fixtures/MockAddon/MockAddon_Vanilla.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }) do
        for l = 8, 9 do
            level = l
            local first, second = l == 9 and " callback unitcallback" or "", l == 9 and " callback" or ""
            T.eq(returned(l, events, toc), ("returned [all unit late plain%s made | all plain%s made]"):format(first, second), toc .. " " .. l)
        end
    end
end)

test("level 7: HookScript OnEvent hooks run after the handler, a hook with no handler is the handler, and SetScript clears the hooks", function()
    local function hooks(ctx)
        local order = {}
        local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_MONEY")
        f:SetScript("OnEvent", function(_, ev) order[#order + 1] = "handler " .. ev end)
        local ok = f:HookScript("OnEvent", function(_, ev) order[#order + 1] = "hook " .. ev end)
        local g = CreateFrame("Frame"); g:RegisterEvent("PLAYER_MONEY")
        g:HookScript("OnEvent", function() order[#order + 1] = "only hook" end)
        ctx.fire("PLAYER_MONEY")
        f:SetScript("OnEvent", function() order[#order + 1] = "new" end)
        ctx.fire("PLAYER_MONEY")
        return ok == true, table.concat(order, ",")
    end
    T.eq(returned(7, hooks), "returned [true, handler PLAYER_MONEY,hook PLAYER_MONEY,only hook,new,only hook]")
    T.eq(returned(6, hooks), "returned [false, handler PLAYER_MONEY,new]", "level 6: hooks on OnEvent never ran")
end)

test("level 7: OnUpdate runs for visible frames once a frame of 1/32 second, after the timers due in that frame", function()
    local function updates(ctx)
        local calls, total, atTimer, now = 0, 0, nil, nil
        local f = CreateFrame("Frame")
        f:SetScript("OnUpdate", function(self, elapsed) calls = calls + 1; total = total + elapsed; now = GetTime() end)
        local hidden = CreateFrame("Frame"); hidden:Hide()
        hidden:SetScript("OnUpdate", function() error("a hidden frame ran OnUpdate") end)
        CreateFrame("Frame", nil, hidden):SetScript("OnUpdate", function() error("the child of a hidden frame ran OnUpdate") end)
        local timerAt
        C_Timer.After(0.51, function() atTimer = calls; timerAt = GetTime() end) -- inside the 17th frame, which ends at 1.53125
        ctx.advance(1)
        local c1, t1, n1 = calls, total, now
        f:Hide(); ctx.advance(1)
        f:Show(); ctx.advance(0.05) -- one whole frame and a short one
        return c1, t1, n1, atTimer, timerAt, calls
    end
    T.eq(returned(7, updates), "returned [32, 1, 2, 16, 1.51, 34]")
    T.eq(returned(6, updates), "returned [0, 0, nil, 0, 1.51, 0]", "level 6: OnUpdate never ran")
    local ok, detail = hookAt(7, function(ctx)
        CreateFrame("Frame"):SetScript("OnUpdate", function() error("update broke", 0) end)
        ctx.advance(0.1)
    end)
    T.eq(ok, false); T.ok(detail:find("a timer callback threw update broke", 1, true), detail)
end)

test("level 7: ctx.combat fires PLAYER_REGEN_DISABLED before the lockdown and PLAYER_REGEN_ENABLED after it, and level 6 fires nothing", function()
    local function combat(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_DISABLED"); f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(_, ev) seen[#seen + 1] = ev .. "=" .. tostring(InCombatLockdown()) end)
        ctx.combat(true); ctx.combat(true)
        local inside = InCombatLockdown()
        ctx.combat(false); ctx.combat(false)
        return table.concat(seen, ","), inside, InCombatLockdown()
    end
    T.eq(returned(7, combat), "returned [PLAYER_REGEN_DISABLED=false,PLAYER_REGEN_ENABLED=false, true, false]")
    T.eq(returned(6, combat), "returned [, true, false]")
    local ok, detail = hookAt(7, function(ctx)
        local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent", function() error("combat broke", 0) end)
        ctx.raises(function() ctx.combat(true) end, "PLAYER_REGEN_DISABLED handler threw combat broke")
        return InCombatLockdown()
    end)
    T.ok(ok, detail); T.eq(detail, "returned [true]", "the state changed though the handler raised")
end)

local META_TOC = "tests/fixtures/MockAddon/Meta.toc"
test("level 7: C_AddOns answers from the addon's TOC and knows when it and CheckThat are loaded", function()
    local function meta(ctx)
        local A = C_AddOns
        local bad = { n = select("#", A.GetAddOnMetadata("NoSuchAddon", "Title")), A.GetAddOnMetadata("NoSuchAddon", "Title") } -- one nil, no error (measured)
        return A.GetAddOnMetadata("MockAddon", "Title"), A.GetAddOnMetadata("mockaddon", "VERSION"), A.GetAddOnMetadata("MockAddon", "x-website"),
            A.GetAddOnMetadata("MockAddon", "Interface"), A.GetAddOnMetadata("MockAddon", "Author"), A.GetAddOnMetadata("CheckThat", "Title"),
            table.concat({ tostring(ctx.ns.atFile[1]), tostring(ctx.ns.atFile[2]), tostring(ctx.ns.atLoaded[1]), tostring(ctx.ns.atLoaded[2]) }, "/"),
            table.concat({ A.IsAddOnLoaded("CheckThat") and "ct" or "no", A.IsAddOnLoaded("NoSuchAddon") and "x" or "none" }, "/"), bad.n .. "/" .. tostring(bad[1]),
            -- measured: keys ignore case, and Interface reads nil though the TOC has the line
            A.GetAddOnMetadata("MockAddon", "TITLE"), A.GetAddOnMetadata("MockAddon", "X-WEBSITE"), A.GetAddOnMetadata("MockAddon", "IconTexture")
    end
    T.eq(returned(7, meta, META_TOC), "returned [MockAddon meta, 1.2.3, https://example.invalid/meta, nil, Fixture, CheckThat, true/false/true/true, ct/none, 1/nil, "
        .. "MockAddon meta, https://example.invalid/meta, nil]")
    local function late(ctx) return table.concat({ tostring(ctx.ns.checkThatAtFile[1]), tostring(ctx.ns.checkThatAtLogin[1]) }, "/") end
    T.eq(returned(7, late, META_TOC, { checkThat = "late" }), "returned [false/true]")
    T.eq(returned(7, function(ctx)
        return (C_AddOns.IsAddOnLoaded("CheckThat")), (pcall(C_AddOns.GetAddOnMetadata, "CheckThat", "Title")), C_AddOns.GetAddOnMetadata("CheckThat", "Title")
    end, META_TOC, { checkThat = "missing" }), "returned [false, true, nil]")
    T.eq(returned(6, function(ctx) return C_AddOns.GetAddOnMetadata("MockAddon", "Title"), #ctx.ns.atFile end, META_TOC), "returned [nil, 0]", "level 6: the stub answers nothing")
end)

test("level 7: a wait of 0 seconds runs the timers due now, as at level 6", function()
    local function zero(ctx)
        local n = 0
        C_Timer.After(0, function() n = n + 1 end)
        local ran = ctx.advance(0)
        return ran, n
    end
    T.eq(returned(7, zero), "returned [1, 1]")
    T.eq(returned(6, zero), "returned [1, 1]")
end)

test("level 7: the client's measured game data (census 2026-11-28); level 6 has none of it", function()
    local function data() return WOW_PROJECT_ID, type(SOUNDKIT), type(Minimap), Enum.ItemQuality and Enum.ItemQuality.Epic end
    T.eq(returned(7, data), "returned [2, table, table, 4]")
    T.eq(returned(6, data), "returned [nil, nil, nil, nil]")
end)

test("level 7: GetTimePreciseSec, debugprofilestop and date follow the virtual clock", function()
    local function clocks(ctx)
        local p0, d0 = GetTimePreciseSec(), debugprofilestop()
        ctx.advance(2.5)
        local p1 = GetTimePreciseSec()
        debugprofilestart(); ctx.advance(0.25)
        return p0, p1, d0, debugprofilestop(), date("%Y-%m-%d %H:%M:%S"), date("!%H:%M", 3600), date("*t").year
    end
    T.eq(returned(7, clocks), "returned [0, 2.5, 0, 250, 2025-11-25 00:00:02, 01:00, 2025]")
    T.ok(returned(6, function(ctx) local a = GetTimePreciseSec(); ctx.advance(100); return GetTimePreciseSec() - a < 50 end) == "returned [true]",
        "level 6: GetTimePreciseSec reads the host's clock")
end)

test("the strict levels hide the debug library from addon code, and a hook still has it", function()
    local r = run({ toc = HIDDEN_TOC, level = 5, steps = { { call = { addon = "MockAddon", entry = "guard_debug" }, returns = { true } } } })
    T.ok(r.ok, tostring(r.steps[1].detail))
    r = run({ toc = HIDDEN_TOC, level = 4, steps = { { call = { addon = "MockAddon", entry = "guard_debug" }, returns = { false } } } })
    T.ok(r.ok, "below level 5 debug stays: " .. tostring(r.steps[1].detail))
    T.eq(type(debug), "table", "the host's debug is back after the run")
    T.eq(returned(7, function(ctx)
        local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_MONEY")
        local seen
        f:SetScript("OnEvent", function() seen = type(debug) end)
        ctx.fire("PLAYER_MONEY")
        return type(debug), seen
    end), "returned [table, nil]")
end)


-- Level 7, group B (#287, #302, #303, #304, #305, #306): the game's dialogs, chat, drivers, item data, tooltip text and characters.
local CAMELOT_TOC, LIFE_TOC = "tests/fixtures/MockAddon/MockAddon_Camelot.toc", "tests/fixtures/MockAddon/Life.toc"
-- One hook step with more of the spec (uncachedItems, character, savedVariables, mocks).
local function hookWith(spec, fn)
    local s = { toc = HOOK_TOC, level = 7, steps = { { hook = "t" } } }
    for k, v in pairs(spec) do s[k] = v end
    local r = Runner.run(s, { hooks = { t = fn } })
    return r.steps[1].ok, tostring(r.steps[1].detail), r
end

test("level 9: a shown StaticPopup is on the DIALOG strata with one anchor, 320 wide, and has an item frame (measured, gap W16)", function()
    T.eq(returned(9, function()
        StaticPopupDialogs.CT_W16 = { text = "Hello %s", button1 = "OK", button2 = "No" }
        local d = StaticPopup_Show("CT_W16", "one")
        return d:GetFrameStrata(), d:GetNumPoints(), d:GetWidth(), type(d:GetItemFrame()), d:GetItemFrame():GetObjectType()
    end), "returned [DIALOG, 1, 320, table, Frame]")
end)

test("level 7: StaticPopup_Show gives a dialog frame, its buttons run OnAccept and OnCancel, and level 6 keeps the stub", function()
    local function popup(ctx)
        local log = {}
        StaticPopupDialogs.CT_ASK = { text = "Sell %s for %d?", button1 = "Yes", button2 = "No",
            OnShow = function(self, data) log[#log + 1] = "show " .. tostring(data) end,
            OnAccept = function(self, data, data2) log[#log + 1] = "accept " .. tostring(data) .. " " .. tostring(data2) end,
            OnCancel = function(self, data, reason) log[#log + 1] = "cancel " .. tostring(data) .. " " .. tostring(reason) end,
            OnHide = function(self, data) log[#log + 1] = "hide " .. tostring(data) end }
        local d = StaticPopup_Show("CT_ASK", "Linen", 5, "d1")
        if not d then return "nil" end
        d.data2 = "two"
        local first = table.concat({ d:GetName(), d.which, d.data, d.Text:GetText(), tostring(d:IsShown()), tostring(StaticPopup1Button1:IsShown()),
            tostring(StaticPopup1Button3:IsShown()), tostring(StaticPopup_FindVisible("CT_ASK") == d), tostring((StaticPopup_Visible("CT_ASK"))) }, ",")
        StaticPopup1Button1:Click()
        local after = tostring(d:IsShown())
        StaticPopup_Show("CT_ASK", "Wool", 1, "d2")
        StaticPopup1Button2:Click()
        StaticPopupDialogs.CT_KEEP = { text = "", button1 = "Keep", OnAccept = function() return true end }
        local k = StaticPopup_Show("CT_KEEP", "plain text")
        StaticPopup1Button1:Click()
        local raised = select(2, pcall(StaticPopup_Show, "CT_NOPE"))
        return first, after, table.concat(log, "|"), k:GetName() .. "=" .. k.Text:GetText() .. "=" .. tostring(k:IsShown()), tostring(raised):match("Dialog CT_NOPE does not exist") ~= nil
    end
    T.eq(returned(7, popup), "returned [StaticPopup1,CT_ASK,d1,Sell Linen for 5?,true,true,false,true,StaticPopup1, false, "
        .. "show d1|accept d1 two|hide d1|show d2|cancel d2 clicked|hide d2, StaticPopup1=plain text=true, true]")
    T.eq(returned(6, popup), "returned [nil]", "level 6: StaticPopup_Show stores the dialog and returns nil")
end)

test("level 7: exclusive, reuse, four slots, Hide, Escape and a timeout on the virtual clock, also in combat", function()
    local function rules(ctx)
        local log = {}
        local function dlg(extra)
            local t = { text = "x", button1 = "OK", OnCancel = function(self, data, reason) log[#log + 1] = tostring(data) .. ":" .. tostring(reason) end }
            for k, v in pairs(extra or {}) do t[k] = v end
            return t
        end
        StaticPopupDialogs.CT_EX1 = dlg({ exclusive = true })
        StaticPopupDialogs.CT_EX2 = dlg({ exclusive = true })
        StaticPopupDialogs.CT_MULTI = dlg({ multiple = true, hideOnEscape = true })
        StaticPopupDialogs.CT_TIMED = dlg({ timeout = 2 })
        StaticPopup_Show("CT_EX1", nil, nil, "a")
        StaticPopup_Show("CT_EX2", nil, nil, "b") -- cancels the shown exclusive one
        local again = StaticPopup_Show("CT_EX2", nil, nil, "c") -- exclusive cancels it first, so the first frame is free again
        local m1, m2 = StaticPopup_Show("CT_MULTI", nil, nil, 1), StaticPopup_Show("CT_MULTI", nil, nil, 2)
        local full = StaticPopup_Show("CT_TIMED", nil, nil, "t") -- the fourth frame
        local none = StaticPopup_Show("CT_EX1", nil, nil, "e") -- cancels CT_EX2 (exclusive), then takes its frame
        StaticPopupDialogs.CT_FIFTH = dlg()
        StaticPopup_Show("CT_FIFTH", nil, nil, "f") -- no frame left: OnCancel(nil, data), nil
        local fifth = StaticPopup_FindVisible("CT_FIFTH")
        StaticPopup_Hide("CT_MULTI", 2)
        local hid = tostring(m2:IsShown()) .. "/" .. tostring(m1:IsShown()) .. "/" .. tostring(StaticPopup_FindVisible("CT_MULTI", 1) == m1)
        local esc = StaticPopup_EscapePressed()
        ctx.combat(true)
        ctx.advance(1); local before = tostring(full:IsShown())
        ctx.advance(1.5)
        return table.concat(log, ","), again:GetName(), none and none:GetName(), tostring(fifth), hid, esc, before, tostring(full:IsShown())
    end
    T.eq(returned(7, rules), "returned [a:override,b:override,c:override,f:nil,1:clicked,t:timeout, StaticPopup1, StaticPopup1, nil, false/true/true, 1, true, false]")
end)

test("level 7: Escape runs a dialog's OnEscape on Forever and its OnCancel on Era", function()
    local function esc(ctx)
        local seen
        StaticPopupDialogs.CT_ESC = { text = "x", hideOnEscape = true,
            OnEscape = function(_, _, why) seen = "escape " .. why end, OnCancel = function(_, _, why) seen = "cancel " .. why end }
        StaticPopup_Show("CT_ESC")
        StaticPopup_EscapePressed()
        return seen
    end
    T.eq(returned(7, esc), "returned [cancel clicked]")
    T.eq(returned(7, esc, CAMELOT_TOC), "returned [escape clicked]")
end)

test("level 7: print and AddMessage reach ctx.said, ctx.slash runs a command, SendChatMessage is recorded, filters run; level 6 has none", function()
    local function chat(ctx)
        local hooked = {}
        hooksecurefunc(DEFAULT_CHAT_FRAME, "AddMessage", function(_, text) hooked[#hooked + 1] = text end)
        print("a", 1, nil)
        DEFAULT_CHAT_FRAME:AddMessage("|cffff0000red|r", 1, 0, 0)
        local got
        SLASH_CTMOCK1, SLASH_CTMOCK2 = "/ctmock", "/ctm"
        SlashCmdList.CTMOCK = function(msg, box) got = msg .. "|" .. tostring(box == ChatFrame1EditBox) end
        ctx.slash("/CTM   hello there  ")
        local unknown = select(2, pcall(ctx.slash, "/nobody here"))
        SendChatMessage("hi", "SAY")
        C_ChatInfo.SendChatMessage("psst", "WHISPER", nil, "Friend")
        local drop = function(_, _, msg) return msg == "spam" end
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", drop)
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", drop) -- the same function once
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg, ...) if msg == "old" then return false, "new", ... end end)
        local args = {}
        for i = 1, ctx.client == "forever" and 17 or 16 do args[i] = "" end
        args[15] = false -- arg16 set skips the message (ChatFrameOverrides)
        ctx.fire("CHAT_MSG_SYSTEM", "spam", unpack(args))
        ctx.fire("CHAT_MSG_SYSTEM", "old", unpack(args))
        ctx.fire("CHAT_MSG_SYSTEM", "plain", unpack(args))
        local sent = ctx.sent()
        return table.concat(ctx.said(), ","), table.concat(hooked, ","), got, tostring(unknown):match("no addon owns /nobody") ~= nil,
            sent[1].message .. ":" .. sent[1].chatType, sent[2].target, DEFAULT_CHAT_FRAME == ChatFrame1
    end
    T.eq(returned(7, chat), "returned [a 1 nil,|cffff0000red|r,new,plain, a 1 nil,|cffff0000red|r,new,plain, hello there|true, true, hi:SAY, Friend, true]")
    T.eq(returned(7, chat, CAMELOT_TOC), "returned [a 1 nil,|cffff0000red|r,new,plain, a 1 nil,|cffff0000red|r,new,plain, hello there|true, true, hi:SAY, Friend, true]")
    T.eq(returned(6, function(ctx)
        return select(2, pcall(ctx.said)):match("needs offline level 7") ~= nil, rawget(_G, "ChatFrame1") == nil
    end), "returned [true, true]", "level 6: no ChatFrame1 and no ctx.said")
end)

test("level 7: SetAttribute runs OnAttributeChanged, and state and attribute drivers follow combat and modifiers on the manager's frames", function()
    local function drivers(ctx)
        local log = {}
        local f = CreateFrame("Frame", "CTDriven", UIParent, "SecureHandlerStateTemplate")
        f:SetScript("OnAttributeChanged", function(_, name, value) log[#log + 1] = name .. "=" .. tostring(value) end)
        f:SetAttribute("Foo", 1); f:SetAttribute("foo", 1)
        local foo = f:GetAttribute("FOO")
        -- Measured (CTProbe v11, Era 1.15.9 and Forever 1.60.1): the drivers change after the event, in the same frame, so in the same
        -- ctx.combat or ctx.modifier call; the handler still sees the old state, the driver sees the lockdown.
        local mods, order = {}, {}
        local m = CreateFrame("Frame"); m:RegisterEvent("MODIFIER_STATE_CHANGED")
        m:SetScript("OnEvent", function(_, _, key, down, extra) mods[#mods + 1] = key .. down .. ":" .. tostring(f:GetAttribute("mode")) .. ":" .. tostring(extra) end)
        local c = CreateFrame("Frame"); c:RegisterEvent("PLAYER_REGEN_DISABLED"); c:RegisterEvent("PLAYER_REGEN_ENABLED")
        c:SetScript("OnEvent", function(_, ev) order[#order + 1] = ev .. ":" .. tostring(f:IsShown()) end)
        RegisterStateDriver(f, "visibility", "[combat] hide; show")
        RegisterAttributeDriver(f, "mode", "[mod:shift/ctrl] 1; [stealth] stealth; 2")
        RegisterStateDriver(f, "page", "[nocombat,nomod] calm; busy")
        RegisterStateDriver(f, "side", "[mod:rshift] right; [mod:lshift] left; none")
        local hidAt
        f:HookScript("OnHide", function() hidAt = InCombatLockdown() end)
        local at0 = table.concat({ tostring(f:IsShown()), tostring(f:GetAttribute("mode")), type(f:GetAttribute("mode")), f:GetAttribute("state-page") }, "/")
        ctx.combat(true)
        local inCombat = tostring(f:IsShown()) .. "/" .. f:GetAttribute("state-page") .. "/" .. tostring(f:GetAttribute("statehidden")) .. "/" .. tostring(hidAt)
        ctx.combat(false)
        local sameFrame = tostring(f:IsShown()) .. "/" .. table.concat(order, ",")
        ctx.modifier("shift", true); ctx.modifier("shift", true)
        local shiftNow = IsShiftKeyDown()
        local shifted = tostring(f:GetAttribute("mode")) .. "/" .. f:GetAttribute("state-side")
        ctx.modifier("shift", false)
        f:Hide() -- a script hides it; the visibility driver shows it again within 0.2 seconds
        ctx.advance(0.25)
        local reshown = tostring(f:IsShown())
        UnregisterStateDriver(f, "page")
        ctx.combat(true); ctx.advance(1 / 32)
        local kept = f:GetAttribute("state-page")
        return #log, foo, at0, sameFrame, inCombat, shiftNow, shifted, table.concat(mods, ","), reshown, kept, SecureCmdOptionParse("[unknown] a; b")
    end
    local want = "^returned %[%d+, 1, true/2/number/calm, true/PLAYER_REGEN_DISABLED:true,PLAYER_REGEN_ENABLED:false, false/busy/true/true, true, 1/left, "
        .. "LSHIFT1:2:nil,LSHIFT0:1:nil, true, calm, b%]$"
    local got = returned(7, drivers)
    T.ok(got:find(want), got)
    got = returned(7, drivers, CAMELOT_TOC)
    T.ok(got:find(want), got)
    T.eq(returned(6, function(ctx)
        local f = CreateFrame("Frame")
        local changed = 0
        f:SetScript("OnAttributeChanged", function() changed = changed + 1 end)
        f:SetAttribute("x", 1)
        RegisterStateDriver(f, "visibility", "[combat] hide; show")
        ctx.combat(true)
        return changed, f:IsShown()
    end), "returned [0, false]", "level 6: no OnAttributeChanged, and the driver hides the frame at once")
end)

test("level 7: OnAttributeChanged gets the lower-case name on every SetAttribute, and a protected frame still refuses it in combat", function()
    T.eq(returned(7, function(ctx)
        local f = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
        local names = {}
        f:SetScript("OnAttributeChanged", function(_, name) names[#names + 1] = name end)
        f:SetAttribute("Type", "macro"); f:SetAttribute("type", "macro")
        ctx.combat(true)
        local ok = pcall(f.SetAttribute, f, "type", "spell")
        return table.concat(names, ","), ok, f:GetAttribute("TYPE")
    end), "returned [type,type, false, macro]")
end)

test("level 7: an uncached item answers nothing until the next advance, then its events fire and Item:ContinueOnItemLoad calls back", function()
    local ok, detail = hookWith({ uncachedItems = { 6948 }, mocks = { GetItemInfo = { returns = { "Hearthstone", "|Hitem:6948|h[Hearthstone]|h" } } } }, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("GET_ITEM_INFO_RECEIVED"); f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, ev, id, success) seen[#seen + 1] = ev .. ":" .. id .. ":" .. tostring(success) end)
        local first = tostring((GetItemInfo(6948))) .. "/" .. tostring(C_Item.IsItemDataCachedByID(6948))
        local item = Item:CreateFromItemID(6948)
        local calls = {}
        item:ContinueOnItemLoad(function(...) calls[#calls + 1] = select("#", ...) end)
        local cancel = Item:CreateFromItemID(6948):ContinueWithCancelOnItemLoad(function() calls[#calls + 1] = "cancelled ran" end)
        local cancelled = cancel()
        local sync = #calls
        local other = Item:CreateFromItemID(25)
        other:ContinueOnItemLoad(function() calls[#calls + 1] = "cached" end) -- has data: still not at once
        local before = #calls
        ctx.advance(0)
        local after = table.concat({ tostring((GetItemInfo(6948))), tostring(item:IsItemDataCached()), tostring(item:GetItemName()), tostring(cancel()) }, "/")
        local raised = select(2, pcall(item.ContinueOnItemLoad, item, "not a function"))
        return first, cancelled, sync, before, table.concat(seen, ","), table.concat(calls, ","), after, tostring(raised):match("Usage") ~= nil, ctx.mockCalls("GetItemInfo")
    end)
    T.ok(ok, detail)
    T.eq(detail, "returned [nil/false, true, 0, 0, GET_ITEM_INFO_RECEIVED:6948:true,ITEM_DATA_LOAD_RESULT:6948:true,ITEM_DATA_LOAD_RESULT:25:true, 0,cached, Hearthstone/true/Hearthstone/false, true, 2]")
    -- Forever: the callback gets (id, success), and C_Item.GetItemInfo is gated as well
    ok, detail = hookWith({ toc = CAMELOT_TOC, uncachedItems = { 6948 }, mocks = { ["C_Item.GetItemInfo"] = { returns = { "Hearthstone" } } } }, function(ctx)
        local got
        Item:CreateFromItemID(6948):ContinueOnItemLoad(function(...) got = table.concat({ tostring((...)), tostring(select(2, ...)) }, ",") end)
        local first = tostring((C_Item.GetItemInfo(6948)))
        ctx.advance(0)
        return first, got, (C_Item.GetItemInfo(6948))
    end)
    T.ok(ok, detail); T.eq(detail, "returned [nil, 6948,true, Hearthstone]")
end)

test("level 7: item data that came in stays across a reload, and uncachedItems needs level 7 and a list of ids", function()
    local ok, detail = hookWith({ uncachedItems = { 7, 8 }, mocks = { GetItemInfo = { returns = { "Seven" } } } }, function(ctx)
        GetItemInfo(7); ctx.advance(0); ctx.reload()
        return (GetItemInfo(7)), (GetItemInfo(8))
    end)
    T.ok(ok, detail); T.eq(detail, "returned [Seven, nil]", "7 came in before the reload; 8 still has no data")
    local r = Runner.run({ toc = HOOK_TOC, level = 6, uncachedItems = { 7 }, steps = {} })
    T.ok(not r.ok and r.steps[1].detail:find("uncachedItems needs offline level 7", 1, true), tostring(r.steps[1].detail))
    r = Runner.run({ toc = HOOK_TOC, level = 7, uncachedItems = { "7" }, steps = {} })
    T.ok(not r.ok and r.steps[1].detail:find("uncachedItems is a list of item ids", 1, true), tostring(r.steps[1].detail))
end)

test("level 7: tooltip lines fill TextLeftN and TextRightN, ClearLines hides them, GetItem answers, OnTooltipCleared runs", function()
    local function tip(ctx)
        local cleared = 0
        GameTooltip:HookScript("OnTooltipCleared", function() cleared = cleared + 1 end)
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetText("Title", 1, 1, 1)
        GameTooltip:AddLine("plain")
        GameTooltip:AddDoubleLine("L", "R", 0, 1, 0, 1, 0, 0)
        GameTooltip:Show()
        local r, g, b = GameTooltipTextLeft2:GetTextColor()
        local rr = select(1, GameTooltipTextRight3:GetTextColor())
        local lines = table.concat({ GameTooltip:NumLines(), GameTooltipTextLeft1:GetText(), GameTooltipTextLeft2:GetText(), GameTooltipTextLeft3:GetText(),
            GameTooltipTextRight3:GetText(), tostring(GameTooltipTextRight2:GetText()), tostring(GameTooltipTextRight2:IsShown()), r .. "," .. g .. "," .. b, rr,
            tostring(GameTooltip.TextLeft1 == GameTooltipTextLeft1) }, "/")
        GameTooltip:ClearLines()
        local cl = table.concat({ GameTooltip:NumLines(), tostring(GameTooltipTextLeft1:IsShown()), tostring(GameTooltipTextLeft1:GetText()) }, "/")
        GameTooltip:SetItemByID(6948)
        local name, link = GameTooltip:GetItem()
        GameTooltip:Hide()
        local gone = tostring((GameTooltip:GetItem())) .. "/" .. GameTooltip:NumLines()
        local scan = CreateFrame("GameTooltip", "CTScanTip", UIParent, "GameTooltipTemplate")
        scan:SetOwner(UIParent, "ANCHOR_NONE")
        for i = 1, 10 do scan:AddLine("line " .. i) end
        return lines, cl, name, link, gone, CTScanTipTextLeft10:GetText(), cleared
    end
    local mocks = { GetItemInfo = { returns = { "Hearthstone", "|Hitem:6948|h[Hearthstone]|h" } } }
    local ok, detail = hookWith({ mocks = mocks }, tip)
    T.ok(ok, detail)
    -- ClearLines clears the text, and OnTooltipCleared runs for ClearLines and Hide, which clear lines (measured); not for SetOwner and
    -- SetText on an empty tooltip, nor for SetItemByID after ClearLines
    T.eq(detail, "returned [3/Title/plain/L/R/nil/false/1,0.81960791349411,0/1/true, 0/false/nil, Hearthstone, |Hitem:6948|h[Hearthstone]|h, nil/0, line 10, 2]")
    T.eq(returned(7, function()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); GameTooltip:AddLine("plain")
        return rawget(_G, "GameTooltipTextLeft3") == nil, GameTooltipTextLeft2 ~= nil, (select(2, GameTooltipTextLeft1:GetTextColor()))
    end, CAMELOT_TOC), "returned [true, true, 0.82352942228317]",
        "Forever's template has two pairs; the third comes with a third line")
    T.eq(returned(6, function()
        local n = 0
        GameTooltip:SetScript("OnTooltipCleared", function() n = n + 1 end)
        GameTooltip:SetText("x"); GameTooltip:ClearLines()
        return n, rawget(_G, "GameTooltipTextLeft1") == nil
    end), "returned [0, true]", "level 6: no text regions and no OnTooltipCleared")
end)

test("level 7: a second character on reload gets its own per-character saved variables and shares the account ones", function()
    local seen = {}
    local ok, detail = hookWith({ toc = LIFE_TOC, savedVariables = { MockLifeDB = { from = "account" }, MockLifeChar = { who = "main", logins = 0 } },
        perCharacter = { ["Alt-Realm"] = { MockLifeChar = { who = "alt", logins = 0 } } } }, function(ctx)
        seen[#seen + 1] = table.concat({ UnitName("player"), GetRealmName(), MockLifeChar.who, MockLifeDB.from }, "/")
        MockLifeDB.from = "changed"
        ctx.reload({ character = { name = "Alt" } })
        seen[#seen + 1] = table.concat({ UnitName("player"), GetRealmName(), MockLifeChar.who, MockLifeDB.from, MockLifeDB.logout }, "/")
        MockLifeChar.who = "alt2"
        ctx.reload({ character = { name = "Third", realm = "Other Realm" } })
        seen[#seen + 1] = table.concat({ UnitName("player"), GetRealmName(), GetNormalizedRealmName(), tostring(MockLifeChar.who), MockLifeChar.logins }, "/")
        ctx.reload({ character = { name = "Alt", realm = "Realm" } })
        seen[#seen + 1] = MockLifeChar.who
        ctx.reload({ character = { name = "Tester", realm = "Realm" } })
        seen[#seen + 1] = MockLifeChar.who
    end)
    T.ok(ok, detail)
    same(seen, { "Tester/Realm/main/account", "Alt/Realm/alt/changed/1", "Third/Other Realm/OtherRealm/nil/1", "alt2", "main" })
    ok, detail = hookWith({ toc = LIFE_TOC, character = { name = "Main", realm = "Far Away" } }, function() return UnitName("player"), GetRealmName(), (UnitFullName("player")) end)
    T.ok(ok, detail); T.eq(detail, "returned [Main, Far Away, Main]")
    local r = Runner.run({ toc = LIFE_TOC, level = 7, perCharacter = { ["Alt-Realm"] = { MockLifeDB = {} } }, steps = {} })
    T.ok(r.steps[1].detail:find("perCharacter names MockLifeDB, which the TOC does not declare as SavedVariablesPerCharacter", 1, true), r.steps[1].detail)
    r = Runner.run({ toc = LIFE_TOC, level = 6, character = { name = "Main" }, steps = {} })
    T.ok(r.steps[1].detail:find("character needs offline level 7", 1, true), r.steps[1].detail)
    T.ok(select(2, hookAt(6, function(ctx) ctx.reload({ character = { name = "Alt" } }) end, LIFE_TOC)):find("needs offline level 7", 1, true))
end)


test("level 7: ChatFrame1 is not counted as the addon's frame, and its registration is real", function()
    local function args(ctx) local a = {}; for i = 1, ctx.client == "forever" and 17 or 16 do a[i] = "" end; a[15] = false; return a end
    local function chat(ctx)
        local a = args(ctx)
        local n0 = ctx.fire("CHAT_MSG_WHISPER", "hi", unpack(a))
        local f = CreateFrame("Frame"); f:RegisterEvent("CHAT_MSG_WHISPER"); f:SetScript("OnEvent", function() end)
        local n1 = ctx.fire("CHAT_MSG_WHISPER", "again", unpack(a))
        local reg = ChatFrame1:IsEventRegistered("CHAT_MSG_SYSTEM")
        ChatFrame1:UnregisterEvent("CHAT_MSG_SYSTEM")
        ctx.fire("CHAT_MSG_SYSTEM", "unheard", unpack(a))
        local after = ChatFrame1:IsEventRegistered("CHAT_MSG_SYSTEM")
        ChatFrame1:UnregisterAllEvents()
        ctx.fire("CHAT_MSG_WHISPER", "gone", unpack(a))
        return n0, n1, reg, after, table.concat(ctx.said(), ","), ChatFrame1:IsEventRegistered("CHAT_MSG_ADDON")
    end
    T.eq(returned(7, chat), "returned [0, 1, true, false,  whispers: hi, whispers: again, false]", "a whisper with no sender (#310)")
    T.eq(returned(7, chat, CAMELOT_TOC), "returned [0, 1, true, false,  whispers: hi, whispers: again, false]")
    local a = {}; for i = 1, 16 do a[i] = "" end; a[15] = false
    local r = Runner.run({ toc = HOOK_TOC, level = 7, steps = { { event = { name = "CHAT_MSG_WHISPER", args = { "hi", unpack(a) } } } } })
    T.ok(not r.ok and r.steps[1].detail:find("no frame registered CHAT_MSG_WHISPER", 1, true), tostring(r.steps[1].detail))
end)

test("level 7: a dialog has GameDialogMixin's getters, Forever's GetExtraButton too", function()
    local function getters()
        StaticPopupDialogs.CT_GET = { text = "x", button1 = "OK" }
        local d = StaticPopup_Show("CT_GET")
        d:GetEditBox():SetText("typed")
        local text = d:GetEditBoxText()
        d:Hide()
        return d:GetButton1() == StaticPopup1Button1, d:GetButton4() == StaticPopup1Button4, d:GetButtons()[2] == StaticPopup1Button2,
            d:GetButton(5), d:GetEditBox() == StaticPopup1EditBox, text, d:GetEditBoxText(), d:GetTextFontString() == d.Text,
            rawget(d, "GetExtraButton") and d:GetExtraButton() == StaticPopup1ExtraButton
    end
    T.eq(returned(7, getters), "returned [true, true, true, nil, true, typed, , true, nil]")
    T.eq(returned(7, getters, CAMELOT_TOC), "returned [true, true, true, nil, true, typed, , true, true]")
end)

test("level 7: ContinueOnItemLoad on an item with no id raises the client's Usage error", function()
    local function bad()
        local e1 = select(2, pcall(function() Item:CreateFromItemLink("garbage"):ContinueOnItemLoad(function() end) end))
        local e2 = select(2, pcall(function() Item:CreateFromItemID(5):ContinueWithCancelOnItemLoad(7) end))
        return tostring(e1):match("Usage: .*"), tostring(e2):match("Usage: .*")
    end
    T.eq(returned(7, bad), "returned [Usage: NonEmptyItem:ContinueOnLoad(callbackFunction), Usage: NonEmptyItem:ContinueOnLoad(callbackFunction)]")
    T.eq(returned(7, bad, CAMELOT_TOC), "returned [Usage: NonEmptyItem:ContinueOnItemLoad(callbackFunction) invalid itemLink: <garbage>, "
        .. "Usage: NonEmptyItem:ContinueWithCancelOnItemLoad(callbackFunction): invalid callbackFunction]")
end)

test("level 7: item data asked for inside an advance comes in before the clock moves, in the frame that asked", function()
    local ok, detail = hookWith({ uncachedItems = { 6948 }, mocks = { GetItemInfo = { returns = { "Hearthstone" } } } }, function(ctx)
        local got, eventAt
        local f = CreateFrame("Frame"); f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        f:SetScript("OnEvent", function() eventAt = GetTime() end)
        C_Timer.After(0.1, function() got = tostring((GetItemInfo(6948))) end)
        C_Timer.After(0.5, function() got = got .. "/" .. tostring((GetItemInfo(6948))) end)
        ctx.advance(1)
        return got, eventAt
    end)
    -- the timer at 1.1 asked; the event reads GetTime 1.1 too (measured: 1 to 3 ms later, GetTime unchanged)
    T.ok(ok, detail); T.eq(detail, "returned [nil/Hearthstone, 1.1]")
    ok, detail = hookWith({ uncachedItems = { 6948 }, mocks = { GetItemInfo = { returns = { "Hearthstone" } } } }, function(ctx)
        local askedAt, eventAt, updates, seenIn
        local f = CreateFrame("Frame"); f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        f:SetScript("OnEvent", function() eventAt = GetTime(); seenIn = updates end)
        f:SetScript("OnUpdate", function()
            updates = (updates or 0) + 1
            if updates == 3 then askedAt = GetTime(); GetItemInfo(6948) end
        end)
        ctx.advance(0.25)
        return askedAt == eventAt, seenIn
    end)
    T.ok(ok, detail); T.eq(detail, "returned [true, 3]", "an OnUpdate that asked: the event comes before the next frame, at the same GetTime")
end)


-- Measured with CTProbe v11 on Era 1.15.9 and Forever 1.60.1 (#298): the answers below are the game's.
test("level 7: a scanning tooltip clears, shows and reads its text as CTProbe v11 measured", function()
    local function scan(ctx)
        local tip = CreateFrame("GameTooltip", "CTProbeScanTip", nil, "GameTooltipTemplate")
        local cleared, steps = 0, {}
        local function regions(side) local n = 0; while rawget(_G, "CTProbeScanTipText" .. side .. (n + 1)) do n = n + 1 end; return n end
        local before = regions("Left") .. "/" .. regions("Right")
        tip:HookScript("OnTooltipCleared", function() cleared = cleared + 1 end)
        local L1, L2, R2, R3 = CTProbeScanTipTextLeft1, CTProbeScanTipTextLeft2, CTProbeScanTipTextRight2, CTProbeScanTipTextRight3
        local defaultColor = table.concat({ L1:GetTextColor() }, ",")
        local function step(fn, ...)
            local was = cleared
            fn(tip, ...)
            steps[#steps + 1] = (cleared - was) .. (tip:IsShown() and "s" or "h")
        end
        step(tip.SetOwner, WorldFrame, "ANCHOR_NONE"); step(tip.SetText, "one"); step(tip.AddLine, "two")
        local addColor = table.concat({ L2:GetTextColor() }, ",")
        local right2 = tostring(R2:GetText()) .. "/" .. tostring(R2:IsShown())
        step(tip.AddDoubleLine, "left", "right"); step(tip.ClearLines)
        local afterClear = tostring(L1:GetText())
        step(tip.AddLine, "a"); step(tip.AddLine, "b"); step(tip.AddLine, "c")
        R3 = CTProbeScanTipTextRight3
        local right3 = tostring(R3:GetText()) .. "/" .. tostring(R3:IsShown())
        step(tip.Show); step(tip.Hide)
        local afterHide = tostring(L1:GetText())
        step(tip.SetOwner, WorldFrame, "ANCHOR_NONE"); step(tip.SetText, "three"); step(tip.SetOwner, WorldFrame, "ANCHOR_NONE")
        step(tip.SetHyperlink, "item:6948"); step(tip.SetItemByID, 6948)
        tip:ClearLines(); tip:Hide(); tip:SetOwner(WorldFrame, "ANCHOR_NONE")
        local stale = tip:GetItem()
        step(tip.SetHyperlink, "|cffffffff|Hitem:6948::::::::::::::::|h[CTProbe Renamed]|h|r")
        local renamed = tip:GetItem()
        step(tip.Hide)
        return before, defaultColor, addColor, right2, afterClear, right3, afterHide, tostring(stale), renamed, table.concat(steps, " ")
    end
    -- the measured steps: OnTooltipCleared count and IsShown after SetOwner, SetText, AddLine, AddDoubleLine, ClearLines, three
    -- AddLine, Show, Hide, SetOwner, SetText, SetOwner with lines, SetHyperlink, SetItemByID, SetHyperlink (renamed link), Hide
    local steps = "0h 0s 0s 0s 1s 0s 0s 0s 0s 1h 0h 0s 1s 0s 1s 0s 1h"
    local link = "|Hitem:6948|h[Hearthstone]|h"
    local ok, detail = hookWith({ mocks = { GetItemInfo = { returns = { "Hearthstone", link } } } }, scan)
    T.ok(ok, detail)
    T.eq(detail, "returned [8/8, 1,1,1,1, 1,0.81960791349411,0,1, nil/false, nil, nil/false, nil, nil, Hearthstone, " .. steps .. "]")
    ok, detail = hookWith({ toc = CAMELOT_TOC, mocks = { ["C_Item.GetItemInfo"] = { returns = { "Hearthstone", link } } } }, scan)
    T.ok(ok, detail)
    T.eq(detail, "returned [2/2, 1,1,1,1, 1,0.82352942228317,0,1, nil/false, nil, nil/false, nil, nil, Hearthstone, " .. steps .. "]")
end)

test("level 7: Click runs OnClick on a hidden button and on one with a hidden parent, as on a visible one", function()
    local function clicks()
        local out = {}
        local function try(setup)
            local parent = CreateFrame("Frame")
            local b = CreateFrame("Button", nil, parent)
            local got = "no"
            b:SetScript("OnClick", function(_, button, down) got = tostring(button) .. ":" .. tostring(down) end)
            setup(parent, b)
            b:Click()
            out[#out + 1] = got .. ":" .. tostring(b:IsShown()) .. ":" .. tostring(b:IsVisible())
        end
        try(function() end); try(function(_, b) b:Hide() end); try(function(p) p:Hide() end)
        return table.concat(out, ",")
    end
    local want = "returned [LeftButton:false:true:true,LeftButton:false:false:false,LeftButton:false:true:false]"
    T.eq(returned(7, clicks), want)
    T.eq(returned(7, clicks, CAMELOT_TOC), want)
end)

test("level 7: a new frame's defaults and a new font string's text and colour", function()
    local function defaults()
        local out = {}
        for _, kind in ipairs({ "Frame", "Button", "CheckButton", "Slider", "StatusBar" }) do
            local f = CreateFrame(kind)
            out[#out + 1] = table.concat({ f:GetAlpha(), f:GetScale(), f:GetID(), tostring(f:IsShown()), tostring(f.GetChecked and f:GetChecked()),
                tostring(f.GetValue and f:GetValue()) }, "/")
        end
        local fs = CreateFrame("Frame"):CreateFontString()
        return table.concat(out, ","), tostring(fs:GetText()), table.concat({ fs:GetTextColor() }, ",")
    end
    -- GetChecked and GetValue are nil where the widget type lacks them
    local want = "returned [1/1/0/true/nil/nil,1/1/0/true/nil/nil,1/1/0/true/false/nil,1/1/0/true/nil/0,1/1/0/true/nil/0, nil, 1,1,1,1]"
    T.eq(returned(7, defaults), want)
    T.eq(returned(7, defaults, CAMELOT_TOC), want)
end)

test("level 7: each way of asking for item data fires the event the game fires, and ContinueOnItemLoad calls back first", function()
    local function ask(ctx, how, id)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("GET_ITEM_INFO_RECEIVED"); f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, ev, got, success, extra) if got == id then seen[#seen + 1] = ev .. ":" .. tostring(success) .. ":" .. tostring(extra) end end)
        local info = rawget(_G, "GetItemInfo") or C_Item.GetItemInfo
        if how == "info" then info(id)
        elseif how == "request" then C_Item.RequestLoadItemDataByID(id)
        else Item:CreateFromItemID(id):ContinueOnItemLoad(function() seen[#seen + 1] = "callback" end) end
        ctx.advance(0)
        f:UnregisterAllEvents()
        return how .. "=" .. table.concat(seen, ",")
    end
    local function ways(ctx)
        return ask(ctx, "info", 7), ask(ctx, "info", 7), ask(ctx, "request", 8), ask(ctx, "request", 8), ask(ctx, "continue", 9)
    end
    local want = "returned [info=GET_ITEM_INFO_RECEIVED:true:nil, info=, request=ITEM_DATA_LOAD_RESULT:true:nil, request=ITEM_DATA_LOAD_RESULT:true:nil, "
        .. "continue=callback,ITEM_DATA_LOAD_RESULT:true:nil]"
    local ok, detail = hookWith({ uncachedItems = { 7, 8, 9 }, mocks = { GetItemInfo = { returns = { "Thing" } } } }, ways)
    T.ok(ok, detail); T.eq(detail, want, "Era: the second info call has data, so nothing fires")
    ok, detail = hookWith({ toc = CAMELOT_TOC, uncachedItems = { 7, 8, 9 }, mocks = { ["C_Item.GetItemInfo"] = { returns = { "Thing" } } } }, ways)
    T.ok(ok, detail); T.eq(detail, want, "Forever")
end)

test("level 7: ChatFrame1 adds the line Blizzard's chat handler builds: the sender's link, the flag, the channel (#310)", function()
    local function chat(ctx)
        local function fire(ev, text, sender, a)
            local args = { sender, "", "", "", "", 0, 0, "", 0, 7, nil, 0, false, false, false, false }
            for i, v in pairs(a or {}) do args[i] = v end
            ctx.fire(ev, text, unpack(args, 1, ctx.client == "forever" and 17 or 16))
        end
        fire("CHAT_MSG_SAY", "hello", "Bob-Realm") -- the player's realm is Realm
        fire("CHAT_MSG_WHISPER", "psst 100%", "Ann-Far", { [5] = "AFK" })
        fire("CHAT_MSG_GUILD", "gg", "Cy-Far")
        fire("CHAT_MSG_SYSTEM", "You are now away.", "")
        fire("CHAT_MSG_CHANNEL", "wts", "Dee-Realm", { [3] = "2. Trade - City", [7] = 2 })
        fire("CHAT_MSG_EMOTE", "waves", "Bob-Realm")
        fire("CHAT_MSG_WHISPER", "gm here", "Gm", { [5] = "GM" })
        fire("CHAT_MSG_YELL", "a     b", "Bob-Realm")
        return table.concat(ctx.said(), "\n")
    end
    local want = table.concat({
        "returned [|Hplayer:Bob-Realm:7:SAY:|h[Bob]|h says: hello",
        "<AFK>|Hplayer:Ann-Far:7:WHISPER:ANN-FAR|h[Ann-Far]|h whispers: psst 100%",
        "|Hchannel:GUILD|h[Guild]|h |Hplayer:Cy-Far:7:GUILD:|h[Cy]|h: gg",
        "You are now away.",
        "|Hchannel:channel:2|h[2. Trade - City]|h |Hplayer:Dee-Realm:7:CHANNEL:2|h[Dee]|h: wts",
        "|Hplayer:Bob-Realm:7:EMOTE:|hBob|h waves",
        "|Hplayer:Bob-Realm:7:YELL:|h[Bob]|h yells: a    b]" }, "\n")
    T.eq(returned(7, chat), want)
    T.eq(returned(7, chat, CAMELOT_TOC), (want:gsub("<AFK>", "<Away>")), "Forever's CHAT_FLAG_AFK is <Away>")
end)

test("level 7: a failed item load reaches ContinueOnItemLoad: Era drops the callback, Forever calls it with false (#310)", function()
    local function load(ctx)
        local got = {}
        local f = CreateFrame("Frame"); f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, _, id, ok) got[#got + 1] = "frame:" .. id .. ":" .. tostring(ok) end)
        Item:CreateFromItemID(6948):ContinueOnItemLoad(function(...) got[#got + 1] = "cb:" .. select("#", ...) .. ":" .. tostring(select(2, ...)) end)
        ctx.fire("ITEM_DATA_LOAD_RESULT", 6948, false) -- the server has no such item (wiki: Event ITEM_DATA_LOAD_RESULT)
        return table.concat(got, ",")
    end
    local ok, detail = hookWith({ uncachedItems = { 6948 } }, load)
    T.ok(ok, detail); T.eq(detail, "returned [frame:6948:false]", "Era: Item.lua drops the callbacks of a failed load")
    ok, detail = hookWith({ toc = CAMELOT_TOC, uncachedItems = { 6948 } }, load)
    T.ok(ok, detail); T.eq(detail, "returned [cb:2:false,frame:6948:false]", "Forever: the callback gets (id, false) before the addon's frame")
end)

test("level 7: the ctrl and alt forms and the right-side forms of [mod] follow the left key ctx.modifier presses (#310)", function()
    local function mods(ctx)
        local out = {}
        local function read() return SecureCmdOptionParse("[mod:rctrl] rc; [mod:lctrl] lc; [mod:ralt] ra; [mod:alt] a; [mod:rshift] rs; [mod] m; none") end
        out[#out + 1] = read()
        ctx.modifier("ctrl", true); out[#out + 1] = read() .. "/" .. tostring(IsLeftControlKeyDown()) .. "/" .. tostring(IsRightControlKeyDown())
        ctx.modifier("ctrl", false); ctx.modifier("alt", true); out[#out + 1] = read() .. "/" .. tostring(IsLeftAltKeyDown())
        ctx.modifier("alt", false); ctx.modifier("shift", true); out[#out + 1] = read() .. "/" .. tostring(IsRightShiftKeyDown())
        return table.concat(out, ",")
    end
    T.eq(returned(7, mods), "returned [none,lc/true/false,a/true,m/false]")
    T.eq(returned(7, mods, CAMELOT_TOC), "returned [none,lc/true/false,a/true,m/false]")
end)

test("level 7: OnTooltipCleared runs when SetText or SetHyperlink replaces lines, not for ClearLines on an empty tooltip (#310)", function()
    local function tip(ctx)
        local n, steps = 0, {}
        GameTooltip:HookScript("OnTooltipCleared", function() n = n + 1 end)
        local function step(fn, ...) local was = n; fn(GameTooltip, ...); steps[#steps + 1] = n - was end
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        step(GameTooltip.ClearLines) -- empty: nothing to clear
        GameTooltip:AddLine("a"); step(GameTooltip.SetText, "b")
        step(GameTooltip.SetHyperlink, "item:6948")
        -- an item with no item info: GetItem answers the link's own text (unmeasured, chosen)
        GameTooltip:SetHyperlink("|cffffffff|Hitem:6948::::::::::::::::|h[Hearthstone]|h|r")
        local name, link = GameTooltip:GetItem()
        return table.concat(steps, " "), name, link
    end
    local ok, detail = hookWith({ uncachedItems = { 6948 } }, tip)
    T.ok(ok, detail); T.eq(detail, "returned [0 1 1, Hearthstone, |cffffffff|Hitem:6948::::::::::::::::|h[Hearthstone]|h|r]")
end)

test("level 7: ChatFrame1 registers the measured CHAT_MSG_ events of each client and gets a chat event before the addon's frame", function()
    local function chat(ctx)
        local n = 0
        for _, ev in ipairs(ctx.ns.chatEvents or {}) do if ChatFrame1:IsEventRegistered(ev) then n = n + 1 end end
        local first
        local f = CreateFrame("Frame"); f:RegisterEvent("CHAT_MSG_SAY"); f:SetScript("OnEvent", function() first = first or "addon" end)
        ChatFrame1:HookScript("OnEvent", function() first = first or "ChatFrame1" end)
        local a = {}; for i = 1, ctx.client == "forever" and 17 or 16 do a[i] = "" end; a[15] = false
        ctx.fire("CHAT_MSG_SAY", "hi", unpack(a))
        return first, ChatFrame1:IsEventRegistered("CHAT_MSG_ADDON"), ChatFrame1:IsEventRegistered("CHAT_MSG_LOOT"), ChatFrame1:IsEventRegistered("CHAT_MSG_GUILD")
    end
    T.eq(returned(7, chat), "returned [ChatFrame1, false, false, true]", "Era: no CHAT_MSG_LOOT with the default chat tabs")
    T.eq(returned(7, chat, CAMELOT_TOC), "returned [ChatFrame1, false, true, true]", "Forever: CHAT_MSG_LOOT")
    -- the measured counts, from each client's event list
    local Json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", Json)
    for client, want in pairs({ era = 48, forever = 57 }) do
        local fh = assert(io.open("tools/events/" .. client .. ".json")); local m = Json.Json.Decode(fh:read("*a")); fh:close()
        local n = 0
        for ev in pairs(m.events) do if H.isChatEvent(ev, client) then n = n + 1 end end
        T.eq(n, want, client .. ": ChatFrame1's CHAT_MSG_ events")
    end
end)

test("level 7: colours: GenerateHexColor ignores alpha, and RAID_CLASS_COLORS and GetClassColor answer as each client does", function()
    local function colours()
        local c = CreateColor(1, 0, 0.8, 0.2)
        local w = RAID_CLASS_COLORS.WARRIOR
        return c:GenerateHexColor(), c:GenerateHexColorMarkup(), c:GenerateHexColorNoAlpha(), select(4, GetClassColor("WARRIOR")), w.colorStr,
            type(w.GenerateHexColor), type(w.GetRGB), type(w.WrapTextInColorCode), getmetatable(w) == nil
    end
    T.eq(returned(7, colours), "returned [ffff00cc, |cffff00cc, FF00CC, ffc79c6e, ffc79c6e, function, function, function, true]")
    T.eq(returned(7, colours, CAMELOT_TOC), "returned [ffff00cc, |cffff00cc, FF00CC, ffc69b6d, ffc69b6d, function, function, function, true]")
end)

test("programmatic clicks run all three callbacks only at level 9 on both clients", function()
    local function click()
        local button, order = CreateFrame("Button"), {}
        for _, event in ipairs({ "PreClick", "OnClick", "PostClick" }) do
            button:SetScript(event, function() order[#order + 1] = event end)
        end
        button:Click()
        return table.concat(order, "/")
    end
    for _, toc in ipairs({ TOC, CAMELOT_TOC }) do
        T.eq(returned(8, click, toc), "returned [OnClick]")
        T.eq(returned(9, click, toc), "returned [PreClick/OnClick/PostClick]")
    end
end)

for _, toc in ipairs({ TOC, CAMELOT_TOC }) do
    local label = "drag capture: " .. toc .. " "
    test(label .. "transfer survives hiding the source and sends stop scripts and hooks to the delegate", function()
        T.eq(returned(9, function(ctx)
            local source, delegate, log = CreateFrame("Frame"), CreateFrame("Frame"), {}
            source:EnableMouse(true)
            source:RegisterForDrag("RightButton")
            local idle = source:InterceptStartDrag(delegate)
            source:SetScript("OnDragStart", function(self, button)
                log[#log + 1] = button
                log[#log + 1] = tostring(self:InterceptStartDrag(delegate))
                self:Hide()
                self:AbortDrag()
            end)
            source:SetScript("OnDragStop", function() error("source still owns drag") end)
            delegate:SetScript("OnDragStart", function() error("delegate dispatched start again") end)
            delegate:SetScript("OnDragStop", function(self)
                log[#log + 1] = self == delegate and "stop" or "wrong owner"
                self:AbortDrag()
            end)
            delegate:HookScript("OnDragStop", function() log[#log + 1] = "hook" end)
            ctx.drag(source, 0, 0, "LeftButton")
            ctx.drag(source, 0, 0, "RightButton")
            return idle, table.concat(log, "/"), delegate:InterceptStartDrag(source)
        end, toc), "returned [false, RightButton/true/stop/hook, false]")
    end)
    test(label .. "abort releases capture once and skips the movement delta", function()
        T.eq(returned(9, function(ctx)
            local frame, stops = CreateFrame("Frame"), 0
            frame:EnableMouse(true)
            frame:RegisterForDrag("LeftButton")
            frame:SetMovable(true)
            frame:SetPoint("CENTER", UIParent, "CENTER", 2, 3)
            frame:SetScript("OnDragStart", function(self)
                self:StartMoving()
                self:AbortDrag()
                self:AbortDrag()
            end)
            frame:SetScript("OnDragStop", function(self)
                stops = stops + 1
                self:StopMovingOrSizing()
            end)
            ctx.drag(frame, 10, 20)
            frame:AbortDrag()
            local _, _, _, x, y = frame:GetPoint(1)
            return stops, x, y, frame:IsDragging()
        end, toc), "returned [1, 2, 3, false]")
    end)
    test(label .. "lost capture cannot transfer and a throwing start leaves no active owner", function()
        T.eq(returned(9, function(ctx)
            local source, delegate, lost, transferred = CreateFrame("Frame"), CreateFrame("Frame")
            source:EnableMouse(true)
            source:RegisterForDrag("LeftButton")
            source:SetScript("OnDragStart", function(self)
                self:Hide()
                lost = self:InterceptStartDrag(delegate)
            end)
            ctx.drag(source)
            source:Show()
            source:SetScript("OnDragStart", function(self)
                transferred = self:InterceptStartDrag(delegate)
                error("broken drag")
            end)
            local ok, err = pcall(ctx.drag, source)
            return lost, transferred, ok, err:find("broken drag", 1, true) ~= nil, delegate:InterceptStartDrag(source)
        end, toc), "returned [false, true, false, true, false]")
    end)
end

test("ct.API 6: ctx behavioral primitives enforce widget contracts and assertClean catches real failures", function()
    local function flow(ctx)
        local log = {}
        local btn = CreateFrame("Button", "CTBehBtn", UIParent)
        btn:SetSize(80, 24)
        btn:SetPoint("CENTER", UIParent, "CENTER", 10, 20)
        btn:SetMovable(true)
        btn:RegisterForDrag("LeftButton")
        btn:EnableMouseWheel(true)
        btn:EnableKeyboard(true)
        btn:SetScript("OnMouseDown", function(_, b) log[#log + 1] = "down:" .. b end)
        btn:SetScript("OnMouseUp", function(_, b) log[#log + 1] = "up:" .. b end)
        btn:SetScript("PreClick", function(_, b) log[#log + 1] = "pre:" .. b end)
        btn:SetScript("OnClick", function(_, b) log[#log + 1] = "click:" .. b end)
        btn:SetScript("PostClick", function(_, b) log[#log + 1] = "post:" .. b end)
        btn:SetScript("OnEnter", function(self)
            log[#log + 1] = "enter1"
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Action Title")
            GameTooltip:AddDoubleLine("Left", "Right")
        end)
        btn:SetScript("OnLeave", function()
            log[#log + 1] = "leave1"
            GameTooltip:Hide()
        end)
        btn:SetScript("OnDragStart", function(self) log[#log + 1] = "dragstart"; self:StartMoving() end)
        btn:SetScript("OnDragStop", function(self) log[#log + 1] = "dragstop"; self:StopMovingOrSizing() end)
        btn:SetScript("OnMouseWheel", function(_, d) log[#log + 1] = "wheel:" .. d end)
        btn:SetScript("OnKeyDown", function(_, k) log[#log + 1] = "keydown:" .. k end)
        btn:SetScript("OnKeyUp", function(_, k) log[#log + 1] = "keyup:" .. k end)
        -- Negative: unregistered RightButton does NOT fire OnClick
        ctx.click("CTBehBtn", "RightButton")
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ctx.click("CTBehBtn", "RightButton")
        -- Hover transition fires OnLeave on btn before OnEnter on btn2
        local btn2 = CreateFrame("Button", "CTBehBtn2", UIParent)
        btn2:SetScript("OnEnter", function() log[#log + 1] = "enter2" end)
        btn2:SetScript("OnLeave", function() log[#log + 1] = "leave2" end)
        ctx.moveCursor(btn)
        ctx.hover(btn)
        local lines = ctx.tooltipLines()
        ctx.hover(btn2)
        local hiddenLines = ctx.tooltipLines()
        ctx.leave()
        -- Drag with StartMoving moves the frame; drag without StartMoving does not
        ctx.drag(btn, 5, -10)
        local _, _, _, x, y = btn:GetPoint(1)
        local staticF = CreateFrame("Frame", "CTBehStatic", UIParent)
        staticF:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        staticF:EnableMouse(true); staticF:RegisterForDrag("LeftButton")
        ctx.drag(staticF, 50, 50)
        local _, _, _, sx, sy = staticF:GetPoint(1)
        ctx.scroll(btn, -1)
        ctx.key(btn, "ESCAPE")
        -- Incremental UTF-8 typing fires OnChar and OnTextChanged per character
        local eb = CreateFrame("EditBox", "CTBehEdit", UIParent)
        local snaps, entered = {}, nil
        eb:SetScript("OnChar", function(self, ch) snaps[#snaps + 1] = ch .. "=" .. self:GetText() end)
        eb:SetScript("OnEnterPressed", function(self) entered = self:GetText() end)
        ctx.type(eb, "aé", true)
        ctx.assertClean()
        -- Negative: assertClean catches CallErrorHandler (st.handled) and table taint
        pcall(CallErrorHandler, "deliberate-err")
        local errCaught = not pcall(ctx.assertClean)
        return table.concat(log, ","), #lines, #hiddenLines, x, y, sx, sy, table.concat(snaps, "|"), entered, errCaught
    end
    local passed, detail, interactions = hookAt(9, flow)
    T.ok(passed, detail)
    T.eq(interactions, 11, "explicit input calls, without the automatic leave between hovers")
    T.eq(detail, "returned [down:RightButton,up:RightButton,down:RightButton,up:RightButton,pre:RightButton,click:RightButton,post:RightButton,enter1,leave1,enter2,leave2,dragstart,dragstop,wheel:-1,keydown:ESCAPE,keyup:ESCAPE, 2, 0, 15, 10, 0, 0, a=a|é=aé, aé, true]")
end)

finish()
