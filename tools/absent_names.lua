-- Writes tools/clients/absent-names.json: global names that a client never has, for expectedAbsent (docs/contracts.md, Guarded global reads).
-- Usage: luajit tools/absent_names.lua <era checkout> <forever checkout> <output>. Run only on the two trusted checkouts that ui_source.py verified.
-- The file holds names only, never code.
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
local M = assert(loadfile("tests/fake_uisource.lua"))()
local X = assert(loadfile("tests/fake_xml.lua"))()
M.LATE_SET = {} -- the loader reads only the first files of some addons
local ROOTS = { era = arg[1] .. "/Interface/AddOns", forever = arg[2] .. "/Interface/AddOns" }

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
-- What the client can load, on demand or at login: { frames = each named frame, top = the windows among them, windows = { [window] = its number of tabs }, made = the lines that call CreateFrame }.
local function loads(client)
    local root, frames, top, windows, lua = ROOTS[client], {}, {}, {}, {}
    local function xml(path, seen)
        if seen[path] then return end
        seen[path] = true
        local text = read(path)
        local tree = text and X.parse(text)
        if not tree then return end
        local dir = path:match("^(.*)/[^/]*$")
        local function widget(d, parent)
            if d.virtual or d.intrinsic then return end
            local name = d.name and d.name:gsub("$parent", function() return parent or "" end)
            if name and not name:find("%$") then
                frames[name] = true
                if not parent then top[name] = true end
                if parent and (d.inherits or ""):find("Tab") then windows[parent] = (windows[parent] or 0) + 1 end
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
            for _, rel in ipairs(files) do lua[#lua + 1] = read(root .. "/" .. addon .. "/" .. rel) or "" end
            for _, rel in ipairs(xmls) do xml(root .. "/" .. addon .. "/" .. rel, seen) end
        end
    end
    local made = {}
    for line in table.concat(lua, "\n"):gmatch("[^\r\n]+") do
        if line:find("CreateFrame(", 1, true) then made[#made + 1] = line end
        local name = line:match("^%s*([%w_]+)%s*=[^=]") or line:match("^%s*_G%[\"([%w_]+)\"%]%s*=[^=]") or line:match("^%s*_G%.([%w_]+)%s*=[^=]")
        if name then frames[name] = true end -- Lua sets the name
    end
    return { frames = frames, top = top, windows = windows, made = table.concat(made, "\n") }
end

local out = { format = 1, clients = {} }
local got = { era = loads("era"), forever = loads("forever") }
for client, other in pairs({ era = "forever", forever = "era" }) do
    local names, build = census(client)
    local mine, notLoaded, tabs = got[client], {}, {}
    -- Only whole windows: the name of a child can also come from a template.
    for name in pairs(got[other].top) do
        -- A name with a number is often made in a loop.
        if not name:find("%d$") and not mine.frames[name] and not names[name] and not mine.made:find('"' .. name .. '"', 1, true) then notLoaded[#notLoaded + 1] = name end
    end
    table.sort(notLoaded)
    for window, highest in pairs(mine.windows) do -- at least the number of its tabs, which can have other names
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
    out.clients[client] = { build = build, notLoaded = notLoaded, tabs = tabs }
end
local file = assert(io.open(arg[3], "w"))
assert(file:write(assert(ns.Json.Encode(out)), "\n"))
assert(file:close())
