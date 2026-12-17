-- Builds the event manifest of one game client from Blizzard's UI source (Gethe/wow-ui-source):
--
--   luajit tools/events_manifest.lua SOURCE_DIR CLIENT INTERFACE > tools/events/CLIENT.json
--
-- SOURCE_DIR is a checkout of one wow-ui-source track (classic_era, forever). The manifest lists every event the
-- generated API documentation names, with payload arity, field types and nilability, and
-- every event Blizzard's own code registers that the documentation omits (payload unknown). The offline runner reads
-- it at level 4. Each documentation file is data: it runs with an environment that holds only the collector.
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local src, client, interface = arg[1], arg[2], tonumber(arg[3])
if not (src and client and interface) then io.stderr:write("usage: events_manifest.lua SOURCE_DIR CLIENT INTERFACE\n"); os.exit(2) end
local ns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", ns)

local function lines(cmd)
    local p = assert(io.popen(cmd)); local out = {}
    for l in p:lines() do out[#out + 1] = l end
    p:close(); return out
end
local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local events, documented, declarations, used = {}, 0, {}, {}
local docDir = src .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated"
for _, file in ipairs(lines("ls " .. q(docDir) .. "/*.lua")) do
    local chunk = assert(loadfile(file))
    local tables = {}
    setfenv(chunk, { APIDocumentation = { AddDocumentationTable = function(_, t) tables[#tables + 1] = t end } })
    if pcall(chunk) then
        for _, t in ipairs(tables) do
            for _, decl in ipairs(t.Tables or {}) do
                if decl.Name and (decl.Type == "Structure" or decl.Type == "Enumeration") then
                    declarations[decl.Name] = decl.Type
                end
            end
            for _, e in ipairs(t.Events or {}) do
                if e.LiteralName and not events[e.LiteralName] then
                    local payload, required, types = 0, 0, {}
                    for _, p in ipairs(e.Payload or {}) do
                        payload = payload + 1
                        if p.Type then used[p.Type] = true end
                        types[payload] = (p.Type or "unknown") .. (p.Nilable and "?" or "")
                        if not p.Nilable then required = payload end
                    end
                    events[e.LiteralName] = { payload = payload, required = required, types = types, callback = e.CallbackEvent }
                    documented = documented + 1
                end
            end
        end
    end
end
-- Events Blizzard code registers that the documentation does not name.
local extra = 0
local function registered(n)
    if n and not events[n] then events[n] = { documented = false }; extra = extra + 1 end
end
for _, l in ipairs(lines("grep -rhoE 'Register(Unit)?Event\\(\"[A-Z0-9_]+\"' " .. q(src .. "/Interface") .. " | sort -u")) do
    registered(l:match('"([A-Z0-9_]+)"'))
end
-- Camelot's GameEvent.InitEvents registers these tables through a loop.
-- Other tracks live alongside them in the same checkout.
if client == "forever" then
    for _, track in ipairs({"Shared", "Mainline", "Camelot"}) do
        local file = io.open(src .. "/Interface/AddOns/Blizzard_Game/" .. track .. "/EventRouting.lua")
        if file then
            local code = file:read("*a")
            file:close()
            local handlers = code:match("local%s+eventHandlers%s*=%s*{(.-)\n%s*}")
            if handlers and code:find("GameEvent.RegisterInternalEvents(eventHandlers)", 1, true) then
                for line in handlers:gmatch("[^\n]+") do
                    registered(line:match('^%s*%["([A-Z0-9_]+)"%]%s*='))
                end
            end
        end
    end
end
local version = (io.open(src .. "/version.txt") or io.open("/dev/null")):read("*l") or ""
if version == "" then version = lines("git -C " .. q(src) .. " show HEAD:version.txt 2>/dev/null")[1] or "" end
local major, build = version:match("^(%S+)%s*%((%d+)%)")
local commit = (lines("git -C " .. q(src) .. " rev-parse HEAD 2>/dev/null")[1]) or "unknown"
io.stderr:write(("%d documented events, %d more from Blizzard code\n"):format(documented, extra))
-- One event per line, sorted, so a new build's list diffs cleanly.
local J = ns.Json.Encode
local head = { format = 1, revision = 2, client = client, build = major and (major .. "." .. build) or version, interface = interface,
    source = "Gethe/wow-ui-source " .. commit }
local out = { "{" }
for _, k in ipairs({ "format", "revision", "client", "build", "interface", "source" }) do out[#out + 1] = ("  %s: %s,"):format(J(k), J(head[k])) end
local fieldKinds = {}
for name in pairs(used) do fieldKinds[name] = declarations[name] end
if next(fieldKinds) then out[#out + 1] = '  "fieldKinds": ' .. J(fieldKinds) .. ',' end
out[#out + 1] = '  "events": {'
local names = {}
for n in pairs(events) do names[#names + 1] = n end
table.sort(names)
for i, n in ipairs(names) do
    local e = events[n]
    local v = e.documented == false and '{"documented": false}' or ('{"payload": %d, "required": %d}'):format(e.payload, e.required)
    if e.payload and e.payload > 0 then v = v:sub(1, -2) .. ', "types": ' .. J(e.types) .. '}' end
    if e.callback then v = v:sub(1, -2) .. ', "callback": true}' end
    out[#out + 1] = ("    %s: %s%s"):format(J(n), v, i < #names and "," or "")
end
out[#out + 1] = "  }"
out[#out + 1] = "}"
io.write(table.concat(out, "\n"), "\n")
