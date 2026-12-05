-- Maintainer tool (#367): the return types of the widget methods from Blizzard's generated API documentation, for offline
-- level 8's typed getters (tests/harness.lua). Reads every *Documentation.lua with Type "ScriptObject" in a
-- Blizzard_APIDocumentationGenerated folder of wow-ui-source (one branch per client: classic_era, forever) and writes
-- tools/clients/widget-returns.json:
--   { "format": 1, "source": {client: "<branch> <build>"}, "clients": { client: { Method: [ [type, nilable], ... ] } } }
-- A method two types document with different returns keeps the first one read (Simple* files first, then by name).
--   luajit tools/widget_returns.lua era=<dir> forever=<dir> [-o tools/clients/widget-returns.json]
-- The documentation files are data: each runs with only the two names it uses (APIDocumentation, Enum) and no library.
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)

local function read(dir)
    local methods = {}
    local p = assert(io.popen("ls '" .. dir:gsub("'", "'\\''") .. "'"))
    local files = {}
    for f in p:lines() do if f:match("Documentation%.lua$") then files[#files + 1] = f end end
    p:close()
    -- The widget files (Simple*) first, so a widget's GetPoint wins over a curve object's.
    table.sort(files, function(a, b)
        local sa, sb = a:match("^Simple") ~= nil, b:match("^Simple") ~= nil
        if sa ~= sb then return sa end
        return a < b
    end)
    for _, f in ipairs(files) do
        local tables = {}
        local enum = setmetatable({}, { __index = function(t, k) local v = setmetatable({}, getmetatable(t)); rawset(t, k, v); return v end })
        local env = { APIDocumentation = { AddDocumentationTable = function(_, t) tables[#tables + 1] = t end }, Enum = enum }
        local chunk = loadfile(dir .. "/" .. f)
        if chunk then
            setfenv(chunk, env)
            pcall(chunk)
        end
        for _, t in ipairs(tables) do
            if t.Type == "ScriptObject" then
                for _, fn in ipairs(t.Functions or {}) do
                    if fn.Name and methods[fn.Name] == nil then
                        local r = {}
                        for _, ret in ipairs(fn.Returns or {}) do r[#r + 1] = { tostring(ret.Type), ret.Nilable and true or false } end
                        methods[fn.Name] = r
                    end
                end
            end
        end
    end
    return methods
end

local out, src, path = { format = 1, source = {}, clients = {} }, {}, here .. "/tools/clients/widget-returns.json"
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/widget_returns.lua era=<dir> forever=<dir> [-o file]")
        out.clients[client] = read(dir)
        out.source[client] = dir:match("wow%-ui%-source[/\\]?([^/\\]*)") or client
        i = i + 1
    end
end
local f = assert(io.open(path, "w"))
f:write(jns.Json.Encode(out), "\n")
f:close()
local n = 0
for _, m in pairs(out.clients) do for _ in pairs(m) do n = n + 1 end end
print(("widget returns: %d methods -> %s"):format(n, path))
