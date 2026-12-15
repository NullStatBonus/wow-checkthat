-- Maintainer tool (#385): the return types of the documented game functions (not widget methods), for offline level 9's typed
-- default answers (tests/fake_typed.lua). Reads every *Documentation.lua of a Blizzard_APIDocumentationGenerated folder of
-- wow-ui-source (one branch per client: classic_era, forever) with Type "System" and writes tools/clients/function-returns.json:
--   { "format": 1, "source": {client: "<branch> <build>"}, "clients": { client: { "C_Container.GetContainerNumSlots": [ [type, nilable(, kind)], ... ] } } }
-- An optional top-level key "args" (added without a new format number; readers that do not know it ignore it):
--   "args": { client: { "C_Container.GetContainerItemInfo": [ [name, type, nilable], ... ] } }
-- Another optional top-level key "arrays" (also added without a new format number): the 1-based indices of the table returns that
-- the documentation gives an InnerType (a list the game always answers, empty or not) and does not mark Nilable:
--   "arrays": { client: { "C_PartyInfo.GetAvailableLootMethods": [1] } }
-- Revision 2 adds forbiddenHooks[client][path] for censused functions with SecureHooksAllowed=false.
-- It lists the arguments, in order, of each function that has any; a function with none is not in it.
-- A function with a namespace is keyed "Namespace.Name", a global one "Name". kind is only there when the type is not a plain value:
-- "struct" for a table, a structure, a mixin or a callback, "enum" for an enumeration. A function the client census does not
-- have (tools/clients/<client>.json: functions, namespaces) is left out. A name two systems document keeps the first one read.
--   luajit tools/function_returns.lua era=<dir> forever=<dir> [-o tools/clients/function-returns.json]
-- The documentation files are data: each runs with only the two names it uses (APIDocumentation, Enum) and no library.
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local function docTables(dir)
    local p = assert(io.popen("ls '" .. dir:gsub("'", "'\\''") .. "'"))
    local files = {}
    for f in p:lines() do if f:match("Documentation%.lua$") then files[#files + 1] = f end end
    p:close()
    table.sort(files)
    local all = {}
    for _, f in ipairs(files) do
        local enum = setmetatable({}, { __index = function(t, k) local v = setmetatable({}, getmetatable(t)); rawset(t, k, v); return v end })
        local env = { APIDocumentation = { AddDocumentationTable = function(_, t) all[#all + 1] = t end }, Enum = enum }
        local chunk = loadfile(dir .. "/" .. f)
        if chunk then
            setfenv(chunk, env)
            pcall(chunk)
        end
    end
    return all
end

-- The names a type can have: what a Structure, an Enumeration or a Callback is called in the documentation.
local function kinds(all)
    local k = {}
    for _, t in ipairs(all) do
        for _, e in ipairs(t.Tables or {}) do
            if e.Name then
                if e.Type == "Enumeration" then k[e.Name] = "enum"
                elseif e.Type == "Structure" or e.Type == "CallbackType" then k[e.Name] = "struct" end
            end
        end
    end
    return k
end

local function census(client)
    local ok, c = pcall(function() return jns.Json.Decode(readFile(here .. "/tools/clients/" .. client .. ".json")) end)
    assert(ok and type(c) == "table", "no census for " .. client)
    return c
end

local function read(dir, cen)
    local all = docTables(dir)
    local kind = kinds(all)
    local have = {}
    for _, name in ipairs(cen.functions or {}) do have[name] = true end
    for space, names in pairs(cen.namespaces or {}) do
        for _, name in ipairs(names) do have[space .. "." .. name] = true end
    end
    local out, args, arrays, forbidden = {}, {}, {}, {}
    for _, t in ipairs(all) do
        if t.Type == "System" then
            for _, fn in ipairs(t.Functions or {}) do
                local key = fn.Name and (t.Namespace and (t.Namespace .. "." .. fn.Name) or fn.Name)
                if key and have[key] and out[key] == nil then
                    if fn.SecureHooksAllowed == false then forbidden[key] = true end
                    local r = {}
                    for ri, ret in ipairs(fn.Returns or {}) do
                        if tostring(ret.Type) == "table" and ret.InnerType and not ret.Nilable then
                            arrays[key] = arrays[key] or {}
                            arrays[key][#arrays[key] + 1] = ri
                        end
                        local ty = tostring(ret.Type)
                        local k = kind[ty]
                        if not k and (ty == "table" or ret.InnerType or ret.Mixin) then k = "struct" end
                        r[#r + 1] = k and { ty, ret.Nilable and true or false, k } or { ty, ret.Nilable and true or false }
                    end
                    out[key] = r
                    local a = {}
                    for _, arg in ipairs(fn.Arguments or {}) do
                        a[#a + 1] = { tostring(arg.Name), tostring(arg.Type), (arg.Nilable or arg.Default ~= nil) and true or false }
                    end
                    if #a > 0 then args[key] = a end
                end
            end
        end
    end
    return out, args, arrays, forbidden
end

local out, path = { format = 1, revision = 2, source = {}, clients = {}, args = {}, arrays = {}, forbiddenHooks = {} }, here .. "/tools/clients/function-returns.json"
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/function_returns.lua era=<dir> forever=<dir> [-o file]")
        out.clients[client], out.args[client], out.arrays[client], out.forbiddenHooks[client] = read(dir .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated", census(client))
        local branch = dir:match("wow%-ui%-source%-([^/\\]*)") or (client == "era" and "classic_era" or client)
        local p = io.popen("git -C '" .. dir:gsub("'", "'\\''") .. "' log -1 --format=%s 2>/dev/null")
        local build = p and p:read("*l") or nil
        if p then p:close() end
        out.source[client] = branch .. " " .. (build ~= "" and build or "unknown")
        i = i + 1
    end
end
local f = assert(io.open(path, "w"))
f:write(jns.Json.Encode(out), "\n")
f:close()
for client, m in pairs(out.clients) do
    local n = 0
    for _ in pairs(m) do n = n + 1 end
    print(("function returns: %s %d functions -> %s"):format(client, n, path))
end
