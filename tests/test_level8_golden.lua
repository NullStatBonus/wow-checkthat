-- Level 8 keeps the answers of branch main: a golden list of what the level 8 fake client installs, for both clients. Every level 9
-- change is gated on st.level9, so a level 8 run installs the same names. An ungated definition adds a name here and fails.
--   what: the sorted st.installed paths (I) and the global functions that are not generated stubs (F), measured at the end of the load.
--   The fixtures are generated FROM main: in a checkout of main, CT_GOLDEN_WRITE=1 luajit tests/test_level8_golden.lua writes them.
local WHICH = arg and arg[1] == "snapshot" and arg[2] -- child mode: print this client's lines and stop (one process per client, so no leftovers)
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"
local DIR = "tests/fixtures/Level8Golden/"

local function snapshot(toc)
    local lines
    local r = Runner.run({ toc = toc, level = 8, steps = { { hook = "t" } } }, { hooks = { t = function() end }, loaded = function(_, st)
        lines = {}
        for _, p in ipairs(st.installed) do lines[#lines + 1] = "I " .. p end
        for k, v in pairs(_G) do
            -- a name st.generated knows is a stub, or a stub a later module replaced (st.generated holds true on main, the stub itself later)
            if type(k) == "string" and type(v) == "function" and st.generated[k] == nil then lines[#lines + 1] = "F " .. k end
        end
        table.sort(lines)
    end })
    assert(lines, "the load did not reach opts.loaded: " .. tostring(r.error or r.loadError))
    return lines
end

local CLIENTS = { era = ERA, forever = FOREVER }
if WHICH then
    for _, l in ipairs(snapshot(CLIENTS[WHICH])) do print(l) end
    os.exit(0)
end

local function check(client)
    local p = assert(io.popen("luajit tests/test_level8_golden.lua snapshot " .. client .. " 2>&1"))
    local lines = {}
    for l in p:lines() do if l:match("^[IF] ") then lines[#lines + 1] = l end end
    p:close()
    local path = DIR .. client .. ".txt"
    if os.getenv("CT_GOLDEN_WRITE") then
        local f = assert(io.open(path, "w")); f:write(table.concat(lines, "\n"), "\n"); f:close()
        return
    end
    local want, wanted, have = {}, {}, {}
    for l in assert(io.open(path, "r")):lines() do want[#want + 1] = l; wanted[l] = true end
    local extra, missing = {}, {}
    for _, l in ipairs(lines) do have[l] = true; if not wanted[l] then extra[#extra + 1] = l end end
    for _, l in ipairs(want) do if not have[l] then missing[#missing + 1] = l end end
    T.eq(table.concat(extra, ", "), "", client .. ": level 8 installs a name main did not (is a level 9 definition ungated?)")
    T.eq(table.concat(missing, ", "), "", client .. ": level 8 lost a name main installs")
end

test("level 8 installs the same names as main on Era", function() check("era") end)
test("level 8 installs the same names as main on Forever", function() check("forever") end)
finish()
