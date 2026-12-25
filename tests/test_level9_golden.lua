-- Level 9 keeps its answers while levels 10 and 11 grow (#1129). The lists in tests/fixtures/Level9Golden/ hold, for each client:
--   I <provider> <table>  how many names the fake client installs there, and a mark of the names
--   G <type> <letter>     the same for the globals: functions, tables with the frames, and values
--   R <name>              a mark of what one scenario of tools/level_gaps.lua does
-- "plain" is a run without Blizzard's UI code, "stock" one with it (make test-uisource). A change that belongs to a higher level only
-- must not change a line. After an intended level 9 change, write each list again and check the difference:
--   CT_GOLDEN_WRITE=1 luajit tests/test_level9_golden.lua
--   CT_GOLDEN_WRITE=1 CT_UI_SOURCE_ALLOW_TESTS=1 CT_UI_SOURCE_ERA=... CT_UI_SOURCE_FOREVER=... luajit tests/test_level9_golden.lua
local MODE, WHICH, LEAK = arg and arg[1], arg and arg[2], arg and arg[3]
local _, test, T, finish, H = dofile("tests/harness.lua")()
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }

if MODE == "snapshot" then -- a process for each client, so no leftovers
    local write = io.write
    local r = dofile("tools/entry_runner.lua").run({ toc = TOC[WHICH], level = 9, steps = { { hook = "t" } } }, { hooks = { t = function() end }, loaded = function(_, st)
        if LEAK then st.installedFrom[LEAK] = "fake_final.lua" end
        for name, from in pairs(st.installedFrom) do write("I\t", tostring(name), "\t", tostring(from), "\n") end
        for name, value in pairs(_G) do if type(name) == "string" then write("G\t", name:gsub("%c", "?"), "\t", type(value), "\n") end end
    end })
    if r.loadError or r.error then write("error\t", tostring(r.loadError or r.error), "\n") end
    os.exit(0)
end

local function mark(text) -- FNV-1a, 32 bits
    local bit, h = require("bit"), 2166136261
    for i = 1, #text do
        h = bit.bxor(h, text:byte(i))
        h = bit.tobit(h + bit.lshift(h, 1) + bit.lshift(h, 4) + bit.lshift(h, 7) + bit.lshift(h, 8) + bit.lshift(h, 24))
    end
    return bit.tohex(h)
end

local function read(command)
    local p, out = assert(io.popen(command .. " 2>&1")), {}
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function names(client, leak)
    local groups = {}
    for _, line in ipairs(read(("luajit tests/test_level9_golden.lua snapshot %s %s"):format(client, leak or ""))) do
        local kind, name, from = line:match("^([GI])\t(.-)\t(.*)$")
        assert(kind, line)
        local key = ("%s %s %s"):format(kind, from, kind == "G" and name:sub(1, 1):upper() or name:match("^(.*)%.[^.]*$") or "_G")
        groups[key] = groups[key] or {}
        table.insert(groups[key], name)
    end
    return groups
end

local function lines(client)
    local out = {}
    for key, list in pairs(names(client)) do
        table.sort(list)
        out[key] = #list .. " " .. mark(table.concat(list, "\n"))
    end
    for _, line in ipairs(read("luajit tools/level_gaps.lua " .. client)) do
        local name, rest = line:match("^(.-)\t(.*)$")
        assert(name, line)
        out["R " .. name] = mark(rest)
    end
    return out
end

local function differences(want, have)
    local out = {}
    for key, value in pairs(have) do if want[key] ~= value then out[#out + 1] = ("%s: %s, was %s"):format(key, value, want[key] or "absent") end end
    for key, value in pairs(want) do if have[key] == nil then out[#out + 1] = ("%s: absent, was %s"):format(key, value) end end
    table.sort(out)
    return table.concat(out, "\n")
end

for _, client in ipairs({ "era", "forever" }) do
    test("level 9 keeps its names and answers on " .. client, function()
        local path = ("tests/fixtures/Level9Golden/%s-%s.txt"):format(client, H.uiSourceDir(client) and "stock" or "plain")
        local have = lines(client)
        if os.getenv("CT_GOLDEN_WRITE") then
            local out = {}
            for key, value in pairs(have) do out[#out + 1] = key .. "\t" .. value end
            table.sort(out)
            local f = assert(io.open(path, "w")); f:write(table.concat(out, "\n"), "\n"); f:close()
            return
        end
        local want = {}
        for line in io.lines(path) do local key, value = line:match("^(.-)\t(.*)$"); want[key] = value end
        T.eq(differences(want, have), "", "level 9 changed. Gate a change for a higher level, or write the list again (see the top of this file)")
    end)
end

test("a name of a higher level that leaks into level 9 changes its list", function()
    local before, after = names("era"), names("era", "C_Map.OnlyAtLevel10")
    local key = "I fake_final.lua C_Map"
    T.eq(#(after[key] or {}), #(before[key] or {}) + 1)
    after[key], before[key] = nil, nil
    for other, list in pairs(before) do T.eq(#after[other], #list) end
    T.eq(differences({ a = "1", b = "2", c = "3" }, { a = "1", b = "4", d = "5" }), "b: 4, was 2\nc: absent, was 3\nd: 5, was absent")
end)
finish()
