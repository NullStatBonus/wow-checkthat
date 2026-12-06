-- Coverage probe (#394): builds the newest offline fake client for one client and says how it answers each name the corpus
-- scan ranked. Run by tools/coverage.py:
--
--   luajit tools/coverage_probe.lua <era|forever> <names file>
--
-- The names file has one "category<TAB>name" line per name; the output one "category<TAB>name<TAB>class<TAB>source" line.
-- Classes: modeled (the fake client keeps state or behaves), measured (census, harvest or recordings), defaulted (a chosen or
-- typed default), stub (answers nothing, or a chainable stub), missing (the fake client has no such name).
local client, namesPath = arg[1], arg[2]
local H = select(5, dofile("tests/harness.lua")())
local surface = assert(H.clientSurface(client, "."))
local addons = { { name = "CoverageProbe", fields = { title = "CoverageProbe", version = "1" }, state = function() return true, true end } }
local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true, taint = true, addons = addons, uiSource = H.uiSourceDir(client),
    clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
local from = st.installedFrom or {}
local SOURCE_CLASS = { ["fake_defaults.lua"] = "defaulted", ["fake_blizzard.lua"] = "modeled", ["fake_final.lua"] = "modeled", ["character-state"] = "modeled", harvest = "measured", ["fake_defaults.lua (behavior)"] = "modeled", ["fake_encoding.lua"] = "modeled", ["fake_typed.lua"] = "defaulted", ["fake_typed.lua (nothing)"] = "defaulted", ["blizzard-ui"] = "modeled",
    census = "measured", ["item-database"] = "measured", ["events-list"] = "measured", ["capi-state"] = "modeled", ["census-data"] = "modeled", ["measured-values"] = "measured", ["fake_recorded.lua"] = "measured",
    addons = "modeled" } -- level 7: an addon's own code answers it
-- A source ending in "(nothing)" is a function the fake client answers with nothing on purpose; it counts as defaulted whatever its file.
local function sourceClass(src)
    if type(src) == "string" and src:sub(-9) == "(nothing)" then return "defaulted" end
    return SOURCE_CLASS[src]   -- nil for a tag nobody classified: the callers say "unknown", never "modeled"
end
local function recorded()
    local f = io.open("tools/recordings/" .. client .. ".json", "r")
    if not f then return {} end
    local text = f:read("*a"); f:close()
    local out = {}
    for call in text:gmatch('"([%w_%.]+)%(') do out[call] = true end
    return out
end
local rec = recorded()

local lookup
local function fnClass(path)
    local src = from[path]
    if src then return sourceClass(src) or "unknown", src == "blizzard-ui" and "Blizzard UI Lua" or src end
    local stub = st.generated[path]
    if stub and lookup(path) == stub then
        if rec[path] then return "measured", "recordings" end
        return "stub", "census name"
    end
    return "modeled", "harness"
end
function lookup(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part]
    end
    return v
end

-- Script handlers the fake client runs by itself (the others run only when a test calls them).
local FIRED = { OnEvent = true, OnUpdate = true, OnShow = true, OnHide = true, OnLoad = true, OnClick = true, OnAttributeChanged = true,
    OnSizeChanged = false }
local LIFECYCLE = { ADDON_LOADED = true, VARIABLES_LOADED = true, PLAYER_LOGIN = true, PLAYER_ENTERING_WORLD = true, SPELLS_CHANGED = true }
local templates = surface.templates8 or surface.templates or {}

local classify = {}
function classify.api(name) if rawget(_G, name) == nil then return "missing", "" end; return fnClass(name) end
function classify.cApi(name)
    if lookup(name) == nil then return "missing", "" end
    return fnClass(name)
end
-- A hooksecurefunc target needs the global function to exist; what it answers does not matter to the hook.
function classify.hooks(name)
    if type(rawget(_G, name)) == "function" then return "modeled", "exists for hooksecurefunc" end
    return "missing", ""
end
function classify.widgetMethods(name) return H.memberClass(st.frames, name), "widget" end
function classify.frames(name)
    local raw = rawget(_G, name)
    if raw ~= nil then
        if from[name] then return sourceClass(from[name]) or "unknown", from[name] end
        return "modeled", "harness"
    end
    if lookup(name) ~= nil then return "measured", "census frame" end
    return "missing", ""
end
-- Tables the fake client models as addons use them (an addon adds its own entries; the harness runs them).
local MODELED_TABLES = { SlashCmdList = true, StaticPopupDialogs = true, UISpecialFrames = true }
function classify.tables(name)
    if MODELED_TABLES[name] then return "modeled", "harness" end
    if from[name] then return sourceClass(from[name]) or "unknown", from[name] end
    local v = rawget(_G, name)
    if type(v) ~= "table" then return v == nil and "missing" or "measured", "" end
    local stubs, fns, real = 0, 0, 0
    for k, f in pairs(v) do
        if type(f) == "function" then
            fns = fns + 1
            if st.generated[name .. "." .. k] == f then stubs = stubs + 1 end
            if from[name .. "." .. k] == "blizzard-ui" then real = real + 1 end
        end
    end
    if real > 0 and stubs == 0 then return "modeled", "Blizzard UI Lua" end
    if fns > 0 and stubs == fns then return "stub", "census table, methods answer nothing" end
    if stubs > 0 then return "measured", "census table, some methods answer nothing" end
    return "measured", "census table"
end
local function present(name) return lookup(name) ~= nil and "measured" or "missing", "census" end
classify.values, classify.strings = present, present
function classify.enums(name) return (type(_G.Enum) == "table" and _G.Enum[name] ~= nil) and "measured" or "missing", "census" end
function classify.templates(name)
    if templates[name] then return "modeled", "templates.json" end
local overlay = st.frames and st.frames.templates8 and st.frames.templates8[name]
if overlay then return "modeled", overlay.intrinsic and "UI source (intrinsic)" or "UI source XML" end
    if surface.game and surface.game.templateNames and surface.game.templateNames[name] then return "stub", "name only" end
    return "missing", ""
end
function classify.scripts(name) return FIRED[name] and "modeled" or "stub", FIRED[name] and "fired by the fake client" or "a test runs it" end
function classify.events(name) return LIFECYCLE[name] and "modeled" or "measured", LIFECYCLE[name] and "load sequence" or "a test fires it" end
local LUA = {
    ["format positional %n$"] = function() return pcall(string.format, "%2$s %1$s", "a", "b") end,
    debugstack = function() return type(rawget(_G, "debugstack")) == "function" end,
    ["getfenv/setfenv"] = function() return type(getfenv) == "function" end,
    loadstring = function() return type(loadstring) == "function" end,
    securecall = function() return type(rawget(_G, "securecall")) == "function" end,
    hooksecurefunc = function() return type(rawget(_G, "hooksecurefunc")) == "function" end,
    coroutine = function() return type(coroutine) == "table" end,
    ["goto"] = function() return false end, -- a keyword the client's Lua 5.1 rejects (tools/lua51_check.lua): the runner fails a plan that uses it
}
function classify.lua(name)
    local probe = LUA[name]
    if not probe then return "unknown", "" end
    return probe() and "modeled" or "missing", "Lua"
end

for line in io.lines(namesPath) do
    local cat, name = line:match("^([^\t]+)\t(.+)$")
    if cat then
        local fn = classify[cat]
        local class, source = "unknown", ""
        if fn then
            local ok, a, b = pcall(fn, name)
            if ok then class, source = a, b or "" else class, source = "error", tostring(a):gsub("[\t\n]", " ") end
        end
        io.write(cat, "\t", name, "\t", class, "\t", source, "\n")
    end
end
