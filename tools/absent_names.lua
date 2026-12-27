-- Writes tools/clients/absent-names.json: global names that a client never has, for expectedAbsent (docs/contracts.md, Guarded global reads).
-- Usage: luajit tools/absent_names.lua <era checkout> <forever checkout> <output>. Run only on the two trusted checkouts that ui_source.py verified.
-- The file holds names only, never code.
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
local M = assert(loadfile("tests/fake_uisource.lua"))()
local X = assert(loadfile("tests/fake_xml.lua"))()
local setsGlobals = assert(loadfile("tools/lua_globals.lua"))()
M.LATE_SET = {} -- the loader reads only the first files of some addons
local ROOTS = { era = arg[1] .. "/Interface/AddOns", forever = arg[2] .. "/Interface/AddOns" }

-- The game ignores the case of a file name, and some TOC files rely on that. A disk that keeps case must give the same list.
local onDisk, open = {}, io.open
for _, root in pairs(ROOTS) do
    local p = assert(io.popen('find "' .. root .. '" -type f'))
    for path in p:lines() do onDisk[path:lower()] = path end
    p:close()
end
io.open = function(path, mode) return open(onDisk[path:lower()] or path, mode) end -- fake_uisource.lua reads through it too

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    return text
end
local function census(client)
    local data, names = ns.Json.Decode(assert(read("tools/clients/" .. client .. ".json"))), {}
    for _, key in ipairs({ "functions", "namespaces", "tables", "frames", "values", "strings", "fields", "keyed" }) do
        for k, v in pairs(data[key]) do names[type(k) == "string" and k or v] = true end
    end
    return names, data.build
end
local function addons(root)
    local out, p = {}, assert(io.popen('ls "' .. root .. '"'))
    for name in p:lines() do if name:match("^[%w_]+$") then out[#out + 1] = name end end
    p:close()
    table.sort(out)
    return out
end
-- What the client can load, on demand or at login: { frames = each named frame, top = the windows among them, windows = the names that have tabs, sets = the globals that Lua sets, made = the lines that call CreateFrame }.
local function loads(client)
    local root, frames, top, windows, made, sets, templates, inherits = ROOTS[client], {}, {}, {}, {}, {}, {}, {}
    local function lua(path, addon)
        local text = read(path)
        if not text then io.stderr:write(client, ": the TOC of ", addon, " lists a file that is not there: ", path:sub(#root + 2), "\n") return end
        setsGlobals(assert(loadstring(text:gsub("^\239\187\191", ""), "=" .. path)), sets)
        for line in text:gmatch("[^\r\n]+") do
            if line:find("CreateFrame(", 1, true) then made[#made + 1] = line end
        end
    end
    local function xml(path, seen)
        if seen[path] then return end
        seen[path] = true
        local text = read(path)
        local tree = text and X.parse(text)
        if not tree then return end
        local dir = path:match("^(.*)/[^/]*$")
        local function widget(d, parent)
            if d.virtual and d.name then templates[d.name] = d end
            if d.virtual or d.intrinsic then return end
            local name = d.name and d.name:gsub("$parent", function() return parent or "" end)
            if name and not name:find("%$") then
                frames[name] = true
                if not parent then top[name] = true end
                if parent and (d.inherits or ""):find("Tab") then windows[parent] = true end
                inherits[name] = d.inherits
            end
            for _, c in ipairs(d.children or {}) do widget(c.def or c, name or parent or "") end
        end
        for _, item in ipairs(X.items(tree, false, false, true)) do
            if item.kind == "include" and item.file then xml(dir .. "/" .. item.file:gsub("\\", "/"), seen)
            elseif item.kind == "widget" then widget(item.def) end
        end
    end
    local seen = {}
    for _, addon in ipairs(addons(root)) do
        -- Each TOC that fits: a name counts as loaded when any of them could load it.
        for _, suffix in ipairs({ "", unpack(M.TOC_SUFFIX[client]) }) do
            local toc = read(root .. "/" .. addon .. "/" .. addon .. suffix .. ".toc") or ""
            local files, xmls = M.luaFiles(root, addon, toc, M.GAME_TYPES[client], client, true)
            for _, rel in ipairs(files) do lua(root .. "/" .. addon .. "/" .. rel, addon) end
            for _, rel in ipairs(xmls) do xml(root .. "/" .. addon .. "/" .. rel, seen) end
        end
    end
    -- The numbered tabs that a window gets from its templates. A child without a name passes the name of the window on.
    local function fromTemplates(list, out, seen)
        local function children(d)
            for _, c in ipairs(d.children or {}) do
                c = c.def or c
                local n = tonumber((c.name or ""):match("^$parentTab(%d+)$"))
                if n then out[n] = true
                elseif not c.name then children(c); fromTemplates(c.inherits, out, seen) end
            end
        end
        for name in (list or ""):gmatch("[%w_]+") do
            local t = templates[name]
            if t and not seen[name] then
                seen[name] = true
                children(t)
                fromTemplates(t.inherits, out, seen)
            end
        end
        return out
    end
    for window, list in pairs(inherits) do
        for n in pairs(fromTemplates(list, {}, {})) do frames[window .. "Tab" .. n] = true end
    end
    return { frames = frames, top = top, windows = windows, sets = sets, made = table.concat(made, "\n") }
end

local out = { format = 1, clients = {} }
local got = { era = loads("era"), forever = loads("forever") }
for client, other in pairs({ era = "forever", forever = "era" }) do
    local names, build = census(client)
    local mine, notLoaded, tabs = got[client], {}, {}
    -- Only whole windows: the name of a child can also come from a template.
    for name in pairs(got[other].top) do
        -- A name with a number is often made in a loop.
        if not name:find("%d$") and not mine.frames[name] and not mine.sets[name] and not names[name] and not mine.made:find('"' .. name .. '"', 1, true) then notLoaded[#notLoaded + 1] = name end
    end
    table.sort(notLoaded)
    for window in pairs(mine.windows) do
        local highest = 0 -- also when its tabs have other names
        for name in pairs(mine.frames) do
            local n = name:match("^" .. window .. "Tab(%d+)$")
            if n then highest = math.max(highest, tonumber(n)) end
        end
        for name in pairs(names) do
            local n = name:match("^" .. window .. "Tab(%d+)$")
            if n then highest = math.max(highest, tonumber(n)) end
        end
        if mine.top[window] and not mine.made:find('"' .. window .. 'Tab"', 1, true) then tabs[window] = highest end
    end
    -- What the client's own code can make although the census does not have it: loaded on demand, or false at login.
    local loadable = {}
    for _, set in ipairs({ mine.frames, mine.sets }) do
        for name in pairs(set) do
            if type(name) == "string" and name:match("^[%a_][%w_]*$") and not names[name] then loadable[name] = true end
        end
    end
    local list = {}
    for name in pairs(loadable) do list[#list + 1] = name end
    table.sort(list)
    out.clients[client] = { build = build, notLoaded = notLoaded, tabs = tabs, loadable = list }
end
local file = assert(io.open(arg[3], "w"))
assert(file:write(assert(ns.Json.Encode(out)), "\n"))
assert(file:close())
