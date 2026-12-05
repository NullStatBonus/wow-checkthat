-- Maintainer tool (#374): the virtual frame templates of Blizzard's UI XML, for offline level 8 (tests/harness.lua builds a
-- frame from its templates: mixins, key values, child frames and regions by parentKey, and the OnLoad method). Reads every .xml
-- under <branch>/Interface/AddOns of a wow-ui-source checkout (classic_era for era, forever for forever) and writes
-- tools/clients/templates.json: { "format": 1, "clients": { client: { TemplateName: definition } } } with definitions as
-- tests/fake_xml.lua makes them, less inline script bodies (Blizzard's code does not run offline; a handler by method or function
-- name is kept). A file under a Classic folder is read for Era only, under Mainline or Camelot for Forever only.
--   luajit tools/templates_from_source.lua era=<checkout> forever=<checkout> [-o tools/clients/templates.json]
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local X = dofile(here .. "/tests/fake_xml.lua")

local function strip(d)
    local scripts = {}
    for _, s in ipairs(d.scripts or {}) do
        if s.method or s.func then scripts[#scripts + 1] = { handler = s.handler, method = s.method, func = s.func, inherit = s.inherit } end
    end
    d.scripts = scripts
    for _, c in ipairs(d.children or {}) do strip(c) end
    if #d.scripts == 0 then d.scripts = nil end
    if #d.children == 0 then d.children = nil end
    if #d.keyValues == 0 then d.keyValues = nil end
    if #d.mixin == 0 then d.mixin = nil end
    d.secureMixin, d.virtual = nil, nil
    if not d.hidden then d.hidden = nil end
    if not d.intrinsic then d.intrinsic = nil end
    if d.font and next(d.font) == nil then d.font = nil end
    return d
end

local function read(checkout, client)
    local skip = client == "era" and { "/Mainline/", "/Camelot/" } or { "/Classic/", "/Vanilla/" }
    local p = assert(io.popen("find '" .. checkout:gsub("'", "'\\''") .. "/Interface/AddOns' -name '*.xml' | sort"))
    local out = {}
    for path in p:lines() do
        local ok = true
        for _, s in ipairs(skip) do if path:find(s, 1, true) then ok = false end end
        if ok then
            local f = io.open(path, "r")
            local text = f and f:read("*a"); if f then f:close() end
            for _, item in ipairs(text and X.items(X.parse(text)) or {}) do
                local d = item.def
                if item.kind == "widget" and d.virtual and d.name and out[d.name] == nil then out[d.name] = strip(d) end
            end
        end
    end
    p:close()
    return out
end

local out, path = { format = 1, clients = {} }, here .. "/tools/clients/templates.json"
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/templates_from_source.lua era=<checkout> forever=<checkout> [-o file]")
        out.clients[client] = read(dir, client)
        i = i + 1
    end
end
local f = assert(io.open(path, "w"))
f:write(jns.Json.Encode(out), "\n")
f:close()
for c, t in pairs(out.clients) do local n = 0; for _ in pairs(t) do n = n + 1 end; print(("templates: %s %d"):format(c, n)) end
