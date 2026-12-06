-- Maintainer tool (#367): the return types of the widget methods from Blizzard's generated API documentation, for offline
-- level 8's typed getters (tests/harness.lua). Reads every *Documentation.lua with Type "ScriptObject" in a
-- Blizzard_APIDocumentationGenerated folder of wow-ui-source (one branch per client: classic_era, forever) and writes
-- tools/clients/widget-returns.json:
--   { "format": 1, "source": {client: "<branch> <build>"}, "clients": { client: { Method: [ [type, nilable], ... ] } } }
-- A method two types document with different returns keeps the first one read (Simple* files first, then by name).
--   luajit tools/widget_returns.lua era=<dir> forever=<dir> [-o tools/clients/widget-returns.json]
-- The documentation files are data: each runs with only the two names it uses (APIDocumentation, Enum) and no library.
--
-- It also writes the widget state model of offline level 9 (feat/l9-widgetstate), the additive key "state":
--   "state": { client: { Method: [role, slot, defaults?] } }
-- A setter and a getter that share a slot (SetAlpha/GetAlpha, EnableMouse/IsMouseEnabled, Lock/Unlock/IsLocked) and agree on the
-- count and kind of their arguments and returns are paired: the setter keeps its arguments in the slot of its frame and the getter
-- answers them (tests/fake_widgetstate.lua). Roles: "s" a setter keeps its arguments, "g" a getter answers its slot, "en" and "dis"
-- (Enable<X>, Disable<X>) keep true and false in <X>Enabled, "on" and "off" (Lock<X>, Unlock<X>) in <X>Locked, "clr" (Clear<X>) clears
-- slot <X>, "a" an action with no state to read keeps its last arguments. defaults is { "<position>": value } from the Default of
-- the documented argument (a setter's missing argument; a getter's answer when nothing was set). A method that pairs by name but
-- not by shape (SetTexCoord/GetTexCoord) is left out and the harness models it by hand.
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)

local ARGS = {} -- method -> its documented arguments of the client being read
local function kindOf(t)
    t = tostring(t)
    if t == "bool" then return "b" end
    if t == "string" or t == "cstring" or t == "textureAtlas" or t == "FileAsset" or t == "TBFFlags" then return "s" end
    if t == "number" or t == "size" or t == "luaIndex" or t == "normalizedValue" or t == "fileID" or t:match("^Seconds") or t == "SingleColorValue"
        or t == "Duration" or t == "FrameTime" or t == "uiUnit" or t:match("Value$") or t == "uiUnitSize" then return "n" end
    return t
end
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
                        local a = {}
                        for _, arg in ipairs(fn.Arguments or {}) do a[#a + 1] = { tostring(arg.Type), arg.Nilable and true or false, arg.Default } end
                        ARGS[fn.Name] = a
                    end
                end
            end
        end
    end
    return methods
end

-- Getters whose name does not follow Get<X>/Is<X>/Has<X> and the slot of the setter they answer (SetClipsChildren, DoesClipChildren).
local ALIAS = { DoesClipChildren = "ClipsChildren", IsIgnoringParentAlpha = "IgnoreParentAlpha", IsIgnoringParentScale = "IgnoreParentScale",
    IsSetToFinalAlpha = "ToFinalAlpha", CanWordWrap = "WordWrap", CanNonSpaceWrap = "NonSpaceWrap", CanPropagateMouseClicks = "PropagateMouseClicks",
    CanPropagateMouseMotion = "PropagateMouseMotion", IsSnappingToPixelGrid = "SnapToPixelGrid", IsPassThroughButtons = "PassThroughButtons",
    GetPassThroughButtons = "PassThroughButtons" }
-- The role and slot a method name keeps its state in, or nil.
local function roleOf(name, args, rets)
    if ALIAS[name] and #rets > 0 then return "g", ALIAS[name] end
    local x = name:match("^Set(%u.*)$")
    if x then return "s", x end
    x = name:match("^Enable(.*)$")
    if x and (#args == 0 or (#args == 1 and args[1][1] == "bool")) then return "en", x .. "Enabled" end
    x = name:match("^Disable(.*)$")
    if x and #args == 0 then return "dis", x .. "Enabled" end
    x = name:match("^Lock(.*)$")
    if x and #args == 0 then return "on", x .. "Locked" end
    x = name:match("^Unlock(.*)$")
    if x and #args == 0 then return "off", x .. "Locked" end
    x = name:match("^Clear(%u.*)$")
    if x then return "clr", x end
    x = name:match("^Get(%u.*)$") or name:match("^Is(%u.*)$") or name:match("^Has(%u.*)$") or name:match("^Does(%u.*)$")
    if x and #rets > 0 then return "g", x end
    if name:match("^Get%u") or name:match("^Is%u") or name:match("^Has%u") or name:match("^Does%u") or name:match("^Can%u") then return "u", name end
    return "a", name
end
-- Do these arguments and returns hold the same values (count and kind of each)?
local function agree(args, rets)
    if #args ~= #rets or #args == 0 then return false end
    for i = 1, #args do
        local a, r = kindOf(args[i][1]), kindOf(rets[i][1])
        if a ~= r then return false end
    end
    return true
end
local function stateOf(methods)
    local bySlot = { s = {}, g = {} }
    local roles = {}
    for name, rets in pairs(methods) do
        local args = ARGS[name] or {}
        local role, slot = roleOf(name, args, rets)
        roles[name] = { role, slot }
        local kind = (role == "s" or role == "g") and role or ((role == "en" or role == "dis" or role == "on" or role == "off") and "s") or nil
        if kind then bySlot[kind][slot] = bySlot[kind][slot] or {}; table.insert(bySlot[kind][slot], name) end
    end
    local out = {}
    for name, r in pairs(roles) do
        local role, slot = r[1], r[2]
        local args, rets = ARGS[name] or {}, methods[name]
        if role == "s" or role == "g" then
            -- a pair needs a getter and a setter of this slot whose shapes agree
            local ok = false
            local others = bySlot[role == "s" and "g" or "s"][slot] or {}
            for _, o in ipairs(others) do
                local sa, gr
                if role == "s" then sa, gr = args, methods[o] else sa, gr = ARGS[o] or {}, rets end
                if agree(sa, gr) then ok = true end
            end
            if ok then
                local d
                local sargs = role == "s" and args or nil
                if not sargs then for _, o in ipairs(others) do if agree(ARGS[o] or {}, rets) then sargs = ARGS[o] end end end
                for i, a in ipairs(sargs or {}) do if a[3] ~= nil then d = d or {}; d[tostring(i)] = a[3] end end
                out[name] = { role, slot, d }
            elseif role == "s" then
                out[name] = { "s", slot .. "!" } -- keeps its arguments; no getter reads them as they were given
            end
        elseif role == "a" then
            out[name] = { "a", name }
        elseif role == "u" then -- a getter with no setter to answer: the harness models it by hand, or it stays a typed default
        else
            out[name] = { role, slot }
        end
    end
    return out
end

local out, src, path = { format = 1, source = {}, clients = {}, state = {} }, {}, here .. "/tools/clients/widget-returns.json"
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/widget_returns.lua era=<dir> forever=<dir> [-o file]")
        ARGS = {}
        out.clients[client] = read(dir)
        out.state[client] = stateOf(out.clients[client])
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
