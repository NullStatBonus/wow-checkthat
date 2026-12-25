-- Level 9 keeps its answers while levels 10 and 11 grow (#1129). The lists in tests/fixtures/Level9Golden/ hold a count and a mark for each
-- group below, for each client, after login. "plain" is a run without Blizzard's UI code, "stock" one with it (make test-uisource).
--   I <provider> <table>   the names the fake client installs
--   G <letter>             the globals, with their type, and the value of a text, number or boolean
--   M <table or letter>    the same for the fields of each global table and frame, the fields inside Enum and Constants, and the main scripts
--   W <type>               the methods of each widget type
--   E, V, T <letter>       the events, the CVars with their value, and the templates with the size and the fields of a frame made from each
--   R <name>               what one scenario of tools/level_gaps.lua does
-- A change that belongs to a higher level only must not change a line. Each run writes every name to
-- build/level9-<client>-<mode>.txt. Run the test in a checkout of main as well and compare the two files. The lists cannot show a widget method that no
-- client has, or new behavior of a function without a scenario. After an intended level 9 change, write each list again:
--   CT_GOLDEN_WRITE=1 luajit tests/test_level9_golden.lua
--   CT_GOLDEN_WRITE=1 CT_UI_SOURCE_ALLOW_TESTS=1 CT_UI_SOURCE_ERA=... CT_UI_SOURCE_FOREVER=... luajit tests/test_level9_golden.lua
local HOST = {}
for name in pairs(_G) do HOST[name] = true end -- what LuaJIT and this computer put there
local write, MODE, WHICH, LEAK = io.write, arg and arg[1], arg and arg[2], arg and arg[3]
local _, test, T, finish, H = dofile("tests/harness.lua")()
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }

-- One change of each kind that a higher level could make, and the group it must change.
local LEAKS = {
    provider = { "I leak C_Map", function(st) st.installedFrom["C_Map.OnlyAtLevel10"] = "leak" end },
    global = { "G O", function() _G.OnlyAtLevel10 = 10 end },
    namespace = { "M C_Map", function() C_Map.OnlyAtLevel10 = function() end end },
    value = { "M Enum", function() local _, inner = next(Enum); inner.OnlyAtLevel10 = 10 end },
    script = { "M P", function() PlayerFrame:SetScript("OnUpdate", function() end) end },
    field = { "M U", function() UIParent.OnlyAtLevel10 = true end },
    method = { "W Frame", function() local index = getmetatable(CreateFrame("Frame")).__index
        getmetatable(CreateFrame("Frame")).__index = function(t, k) if k ~= "GetName" then return type(index) == "function" and index(t, k) or type(index) == "table" and index[k] or nil end end end },
    event = { "E O", function(_, events) events.ONLY_AT_LEVEL_10 = {} end },
    cvar = { "V A", function() C_CVar.SetCVar("autoLootDefault", "1") end },
    template = { "T U", function() local create = CreateFrame
        _G.CreateFrame = function(...) local f = create(...); if select(4, ...) == "UIPanelButtonTemplate" then f:SetWidth(1234) end; return f end end },
}

local function snapshot(client, leak)
    local surfaces = { H.clientSurface("era", "."), H.clientSurface("forever", ".") }
    local loaded, events, st, hookError = package.loaded, nil, nil, nil
    local function line(group, ...) write(group, "\t", (table.concat({ ... }, " "):gsub("%c", "?")), "\n") end
    local function letter(name) return name:sub(1, 1):upper() end
    local function plain(v) local kind = type(v); return (kind == "string" or kind == "number" or kind == "boolean") and kind .. " " .. tostring(v) or kind end
    local function fields(t, kinds)
        local out = {}
        for k, v in next, t do if type(k) == "string" or type(k) == "number" then out[#out + 1] = tostring(k) .. ":" .. (kinds and type(v) or plain(v)) end end
        table.sort(out)
        return out
    end
    local function union(...)
        local out = {}
        for i = 1, select("#", ...) do for name in pairs((select(i, ...)) or {}) do out[name] = true end end
        return out
    end
    local function hook()
        for _, list in pairs(loaded["checkthat.runnerEvents"]) do events = list.events end -- this client's, the only one read
        if leak then for _, case in pairs(LEAKS) do case[2](st, events) end end
        for name, from in pairs(st.installedFrom) do line(("I %s %s"):format(tostring(from), tostring(name):match("^(.*)%.[^.]*$") or "_G"), tostring(name)) end
        for name, value in pairs(_G) do
            if type(name) == "string" and not HOST[name] then
                local group = "M " .. ((name:find("^C_") or name == "Enum" or name == "Constants") and name or letter(name))
                line("G " .. letter(name), name, plain(value))
                if type(value) == "table" then -- the stock code fills the hash_ tables in random order, so only their keys count
                    for _, field in ipairs(fields(value, name:find("^hash_"))) do line(group, name, field) end
                    if name == "Enum" or name == "Constants" then
                        for key, inner in pairs(value) do if type(inner) == "table" then line(group, name, key, table.concat(fields(inner), " ")) end end
                    end
                    for _, script in ipairs(type(rawget(value, 0)) == "userdata" and value.GetScript and { "OnEvent", "OnUpdate", "OnShow", "OnHide", "OnClick" } or {}) do
                        local ok, handler = pcall(value.GetScript, value, script)
                        if ok and handler then line(group, name, script) end
                    end
                end
            end
        end
        for kind in pairs(union(surfaces[1].widgets, surfaces[2].widgets)) do
            local ok, object = pcall(CreateFrame, kind)
            if not ok and kind == "FontString" then ok, object = true, CreateFrame("Frame"):CreateFontString() end
            if not ok and kind == "Texture" then ok, object = true, CreateFrame("Frame"):CreateTexture() end
            if not ok and kind == "MaskTexture" then ok, object = true, CreateFrame("Frame"):CreateMaskTexture() end
            if not ok and kind == "Line" then ok, object = true, CreateFrame("Frame"):CreateLine() end
            if not ok and kind == "Font" then ok, object = true, CreateFont("Level9GoldenFont") end
            if not ok and kind:find("Animation") then
                ok, object = true, CreateFrame("Frame"):CreateAnimationGroup()
                if kind ~= "AnimationGroup" then object = object:CreateAnimation(kind) end
            end
            line("W " .. kind, "made", tostring(ok))
            local methods = {}
            for _, surface in ipairs(surfaces) do for _, list in pairs(surface.widgets) do for k, v in pairs(list) do methods[type(k) == "string" and k or v] = true end end end
            for name in pairs(ok and methods or {}) do line("W " .. kind, name, type(object[name])) end
        end
        for name in pairs(events) do line("E " .. letter(name), name, tostring(C_EventUtils.IsEventValid(name))) end
        for name in pairs(union(st.cvars, surfaces[1].cvars, surfaces[2].cvars)) do line("V " .. letter(name), name, tostring(C_CVar.GetCVar(name))) end
        local kinds = {}
        for _, surface in ipairs(surfaces) do for name, kind in pairs(surface.game.templateNames) do kinds[name] = type(kind) == "string" and kind or "Frame" end end
        local names = {}
        for name in pairs(kinds) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            local region = ({ Texture = "CreateTexture", MaskTexture = "CreateMaskTexture", Line = "CreateLine", FontString = "CreateFontString", AnimationGroup = "CreateAnimationGroup" })[kinds[name]]
            local ok, f
            if region then ok, f = pcall(UIParent[region], UIParent, nil, region ~= "CreateAnimationGroup" and "ARTWORK" or name, name)
            else ok, f = pcall(CreateFrame, kinds[name], nil, UIParent, name) end
            if ok and not (f and f.GetSize) then f = { GetSize = function() return 0, 0 end } end
            line("T " .. letter(name), name, kinds[name], ok and ("%.5g %.5g "):format(f:GetSize()) .. table.concat(fields(f), " ") or "fails")
        end
    end
    local r = dofile("tools/entry_runner.lua").run({ toc = TOC[client], level = 9, steps = { { hook = "t" } } },
        { hooks = { t = function() local ok, err = pcall(hook); hookError = not ok and err end }, loaded = function(_, state) st = state end })
    if hookError or r.loadError then line("error", tostring(hookError or r.loadError)) end
    line("done")
end
if MODE == "snapshot" then snapshot(WHICH, LEAK); os.exit(0) end -- a process for each client, so no leftovers

local function mark(text) -- FNV-1a, 32 bits
    local bit, h = require("bit"), 2166136261
    for i = 1, #text do
        h = bit.bxor(h, text:byte(i))
        h = bit.tobit(h + bit.lshift(h, 1) + bit.lshift(h, 4) + bit.lshift(h, 7) + bit.lshift(h, 8) + bit.lshift(h, 24))
    end
    return bit.tohex(h)
end

-- The children use Blizzard's code only when this test does, and no Lua start file of this computer.
local function read(command, stock)
    local p, out = assert(io.popen("LUA_INIT= " .. (stock and "" or "CT_UI_SOURCE_ERA= CT_UI_SOURCE_FOREVER= ") .. command .. " 2>&1")), {}
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function names(client, stock, leak)
    local groups = {}
    for _, line in ipairs(read(("luajit tests/test_level9_golden.lua snapshot %s %s"):format(client, leak or ""), stock)) do
        local group, name = line:match("^(%u .-)\t(.*)$")
        assert(group or line:find("^done"), line)
        if group then groups[group] = groups[group] or {}; table.insert(groups[group], name) else groups.done = {} end
    end
    assert(groups.done, "the snapshot stopped early")
    groups.done = nil
    for _, list in pairs(groups) do table.sort(list) end
    return groups
end

local function marks(groups)
    local out = {}
    for group, list in pairs(groups) do out[group] = #list .. " " .. mark(table.concat(list, "\n")) end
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
        local stock = H.uiSourceDir(client) and true or false
        local mode = client .. (stock and "-stock" or "-plain")
        local path, groups = ("tests/fixtures/Level9Golden/%s.txt"):format(mode), names(client, stock)
        local have = marks(groups)
        for _, line in ipairs(read("luajit tools/level_gaps.lua " .. client, stock)) do
            local name, rest = line:match("^(.-)\t(.*)$")
            assert(name, line)
            groups["R " .. name], have["R " .. name] = { rest }, mark(rest)
        end
        local function save(file, lines) table.sort(lines); local f = assert(io.open(file, "w")); f:write(table.concat(lines, "\n"), "\n"); f:close() end
        if os.getenv("CT_GOLDEN_WRITE") then
            local out = {}
            for key, value in pairs(have) do out[#out + 1] = key .. "\t" .. value end
            return save(path, out)
        end
        local want = {}
        for line in io.lines(path) do local key, value = line:match("^(.-)\t(.*)$"); want[key] = value end
        local all = {}
        for group, list in pairs(groups) do for _, name in ipairs(list) do all[#all + 1] = group .. "\t" .. name end end
        os.execute("mkdir -p build")
        save(("build/level9-%s.txt"):format(mode), all)
        T.eq(differences(want, have), "", ("level 9 changed (build/level9-%s.txt has every name). Gate a change for a higher level, or write the list again (see the top of this file)"):format(mode))
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("each kind of leak from a higher level changes the list on " .. client, function()
        local changed = differences(marks(names(client, false)), marks(names(client, false, "leak")))
        for kind, case in pairs(LEAKS) do T.ok(("\n" .. changed):find("\n" .. case[1] .. ":", 1, true), kind .. " leaks unseen") end
    end)
end
finish()
