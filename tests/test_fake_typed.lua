-- tests/fake_typed.lua: typed default answers for documented functions (#385).
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local install = dofile("tests/fake_typed.lua")
local json = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)

local RETURNS = {
    ["C_Fake.NumSlots"] = { { "number", false } },
    ["C_Fake.Flag"] = { { "bool", false } },
    ["C_Fake.Name"] = { { "cstring", false } },
    ["C_Fake.Maybe"] = { { "string", true } },
    ["C_Fake.Rows"] = { { "table", false, "struct" } },
    ["C_Fake.Kind"] = { { "ItemQuality", false, "enum" } },
    ["C_Fake.Nothing"] = {},
    ["C_Fake.Mixed"] = { { "string", false }, { "table", false, "struct" }, { "number", false } },
    ["C_Fake.Mocked"] = { { "number", false } },
    ["C_Fake.Modelled"] = { { "number", false } },
    ["C_Fake.Missing"] = { { "number", false } },
    GetCount = { { "number", false } },
}

local function fake(extra)
    local st = { generated = {}, installedFrom = nil }
    local calls = {}
    st.onDefault = function(path, ...) calls[#calls + 1] = { path, ... } end
    local ns = {}
    for _, k in ipairs({ "NumSlots", "Flag", "Name", "Maybe", "Rows", "Kind", "Nothing", "Mixed", "Mocked", "Modelled" }) do
        ns[k] = function() end
        st.generated["C_Fake." .. k] = ns[k] -- the stub itself, as H.applySurface keeps it
    end
    rawset(_G, "C_Fake", ns)
    rawset(_G, "GetCount", function() end); st.generated.GetCount = rawget(_G, "GetCount")
    for k, v in pairs(extra or {}) do st[k] = v end
    T.finally(function() rawset(_G, "C_Fake", nil); rawset(_G, "GetCount", nil); rawset(_G, "GetKeyRingSize", nil); rawset(_G, "LocalizedClassList", nil) end)
    return st, calls
end

test("a stub answers its documented non-nilable number, bool and string", function()
    local st = fake()
    install(st, RETURNS)
    T.eq(C_Fake.NumSlots(), 0)
    T.eq(C_Fake.Flag(), false)
    T.eq(C_Fake.Name(), "")
    T.eq(GetCount(), 0)
end)

test("a nilable return, a table, a structure and an enumeration stay nil; no return is answered with nothing, on purpose", function()
    local st = fake()
    local installed, nothing = install(st, RETURNS)
    T.eq(C_Fake.Maybe(), nil)
    T.eq(C_Fake.Rows(), nil)
    T.eq(C_Fake.Kind(), nil)
    T.eq(select("#", C_Fake.Nothing()), 0)
    for _, p in ipairs(installed) do T.ok(p ~= "C_Fake.Maybe" and p ~= "C_Fake.Rows" and p ~= "C_Fake.Kind") end
    T.ok(nothing["C_Fake.Nothing"], "a documented function with no return is answered with nothing, marked so")
end)

test("a function with several returns keeps their positions", function()
    local st = fake()
    install(st, RETURNS)
    local a, b, c = C_Fake.Mixed()
    T.eq(a, ""); T.eq(b, nil); T.eq(c, 0)
    T.eq(select("#", C_Fake.Mixed()), 3)
end)

test("each defaulted call reaches st.onDefault with its path and arguments", function()
    local st, calls = fake()
    install(st, RETURNS)
    C_Fake.NumSlots(7, "x")
    GetCount()
    T.same(calls, { { "C_Fake.NumSlots", 7, "x" }, { "GetCount" } })
end)

test("a call without st.onDefault just answers", function()
    local st = fake()
    install(st, RETURNS)
    st.onDefault = nil
    T.eq(C_Fake.NumSlots(), 0)
end)

test("a path a mock or an earlier level modelled stays as it was", function()
    local st = fake({ installedFrom = { ["C_Fake.Modelled"] = "level8" } })
    local mock = function() return 42 end
    C_Fake.Mocked = mock; st.generated["C_Fake.Mocked"] = nil
    local modelled = C_Fake.Modelled
    local installed = install(st, RETURNS)
    T.eq(C_Fake.Mocked, mock)
    T.eq(C_Fake.Modelled, modelled)
    T.eq(C_Fake.Missing, nil)
    for _, p in ipairs(installed) do T.ok(p ~= "C_Fake.Mocked" and p ~= "C_Fake.Modelled" and p ~= "C_Fake.Missing") end
end)

test("hand answers: GetKeyRingSize is 0 and LocalizedClassList reads the census names, only where the client has the stub", function()
    local st, calls = fake()
    install(st, RETURNS)
    T.eq(rawget(_G, "GetKeyRingSize"), nil)
    T.eq(rawget(_G, "LocalizedClassList"), nil)
    rawset(_G, "GetKeyRingSize", function() end); rawset(_G, "LocalizedClassList", function() end)
    st.generated.GetKeyRingSize = rawget(_G, "GetKeyRingSize"); st.generated.LocalizedClassList = rawget(_G, "LocalizedClassList")
    rawset(_G, "LOCALIZED_CLASS_NAMES_MALE", { WARRIOR = "Warrior" })
    rawset(_G, "LOCALIZED_CLASS_NAMES_FEMALE", { WARRIOR = "Warrior (f)" })
    T.finally(function() rawset(_G, "LOCALIZED_CLASS_NAMES_MALE", nil); rawset(_G, "LOCALIZED_CLASS_NAMES_FEMALE", nil) end)
    local installed = install(st, RETURNS)
    T.eq(GetKeyRingSize(), 0)
    T.same(LocalizedClassList(), { WARRIOR = "Warrior" })
    T.same(LocalizedClassList(true), { WARRIOR = "Warrior (f)" })
    T.ok(LocalizedClassList() ~= LOCALIZED_CLASS_NAMES_MALE)
    T.eq(calls[#calls][1], "LocalizedClassList")
    local seen = {}
    for _, p in ipairs(installed) do seen[p] = true end
    T.ok(seen.GetKeyRingSize and seen.LocalizedClassList)
    rawset(_G, "LOCALIZED_CLASS_NAMES_MALE", nil); rawset(_G, "LOCALIZED_CLASS_NAMES_FEMALE", nil)
    T.eq(LocalizedClassList(), nil)
end)

test("the generated file: both clients, the documented examples, the shape the consumer reads", function()
    local f = assert(io.open("tools/clients/function-returns.json", "rb"))
    local data = json.Json.Decode(f:read("*a"))
    f:close()
    T.eq(data.format, 1)
    for _, client in ipairs({ "era", "forever" }) do
        T.ok(data.source[client])
        local c = data.clients[client]
        T.same(c["C_Container.GetContainerNumSlots"], { { "number", false } })
        T.same(c["C_PartyInfo.GetAvailableLootMethods"], { { "table", false, "struct" } })
        T.same(c["C_Item.GetItemNameByID"], { { "string", true } })
        for path, spec in pairs(c) do
            T.ok(type(path) == "string" and type(spec) == "table")
            for _, r in ipairs(spec) do T.ok(type(r[1]) == "string" and type(r[2]) == "boolean" and (r[3] == nil or r[3] == "struct" or r[3] == "enum")) end
        end
    end
    T.same(data.clients.forever["C_SkillInfo.GetNumSkillLines"], { { "number", false } })
    T.same(data.args.era.GetSpecializationInfoForClassID, { { "classID", "number", false }, { "index", "luaIndex", false }, { "gender", "UnitSex", true } })
    T.same(data.args.era["C_Container.GetContainerItemInfo"], { { "containerIndex", "BagIndex", false }, { "slotIndex", "luaIndex", false } })
    T.eq(data.args.era.GetKeyRingSize, nil) -- no arguments: not listed
end)

test("a function that takes an index into a list stays a stub; one that does not is answered", function()
    local st = fake()
    local ARGS = {
        ["C_Fake.NumSlots"] = { { "containerIndex", "BagIndex", false } },
        ["C_Fake.Flag"] = { { "n", "luaIndex", false } },
        ["C_Fake.Name"] = { { "slot", "number", false } },
        ["C_Fake.Maybe"] = { { "line", "number", false } },
        ["C_Fake.Kind"] = { { "classID", "number", false }, { "spellID", "number", false } },
        GetCount = { { "slotIndex", "number", false } },
    }
    local all = {}
    for k, v in pairs(RETURNS) do all[k] = v end
    all["C_Fake.Name"] = RETURNS["C_Fake.Name"]
    local installed, nothing = install(st, all, ARGS)
    local seen = {}
    for _, p in ipairs(installed) do seen[p] = true end
    -- A lookup into the idle character's empty lists answers nothing, on purpose, so a loop that reads until nil ends.
    T.ok(nothing["C_Fake.NumSlots"] and nothing["C_Fake.Flag"] and nothing["C_Fake.Name"] and nothing.GetCount)
    T.eq(select("#", C_Fake.NumSlots(1)), 0)
    T.eq(GetCount(1), nil)
    T.ok(seen["C_Fake.Mixed"] and not nothing["C_Fake.Mixed"]) -- no arguments listed: answered as before
    install(fake(), RETURNS, { GetCount = { { "index", "number", true } } })
    T.eq(GetCount(), 0, "an optional index is no lookup")
    T.eq(C_Fake.Mixed(), "")
end)

finish()
