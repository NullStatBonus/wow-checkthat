-- Maintainer tool (#399, offline level 9): the fields and nested keys of Blizzard's named frames, for the census frames.
-- Reads every .xml and .lua under <branch>/Interface/AddOns of a wow-ui-source checkout (classic_era for era, forever for
-- forever) and, for each non-virtual named frame the census lists (tools/clients/<client>.json "frames"), writes
-- tools/clients/frame-fields.json: { "format": 1, "clients": { client: { FrameName: node } } } with
--   node = { "t": widget type, "p": parent frame name (top level only), "s": the name of its <ScrollChild> frame, "m": [ mixin names ], "f": { field = value }, "c": { parentKey = node } }, or only the type string for a bare child
-- "c" holds the parentKey children of the XML (and of the templates it inherits), nested as deep as the XML goes (the census lists
-- one level only). "f" holds what the frame's mixins assign on self at the top of OnLoad or Init with a simple constructor, and
-- its KeyValues. A value is a number, a boolean, a string, or an array [ "CreateFramePoolCollection" ] naming a constructor
-- called with no arguments ("{}" is an empty table). A node written once is never changed by a later level: the file is additive.
-- Also writes "parents": { client: { FrameName: parent name, or "" for none } }, the parents CTProbe measured (gap W13,
-- tools/clients/measured-gaps.json). `--parents` rebuilds only that key of the existing file, with no source checkout.
--   luajit tools/frame_fields_from_source.lua era=<checkout> forever=<checkout> [-o tools/clients/frame-fields.json]
--   luajit tools/frame_fields_from_source.lua --parents
-- `--hidden era=<checkout> forever=<checkout>` prints "client name" for each census frame whose XML, templates included, has
-- hidden="true", and writes nothing.
-- `--layout era=<checkout> forever=<checkout>` writes tools/clients/frame-layout.json instead: the <Size> and <Anchors> of the same frames and
-- their parentKey children, { "format": 1, "clients": { client: { FrameName: { "z": [w, h], "a": [ [point, relative, relative point, x, y] ] (default values at the end are left out),
-- "all": setAllPoints, "h": true for a frame that its XML hides and that is a registered panel or was hidden after login in game, "c": { parentKey = node } } } } }. "relative" is a name ("$parent..." too), "=path" for a relativeKey, or "" for the parent.
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local X = dofile(here .. "/tests/fake_xml.lua")

local CTORS = { CreateFramePoolCollection = true, CreateFramePool = true, CreateTexturePool = true, CreateFontStringPool = true,
    CreateObjectPool = true, CreateDataProvider = true, CreateFromMixins = "{}", CreateSecureFramePoolCollection = "CreateFramePoolCollection" }
local MAXDEPTH = 5
local layoutOnly, hiddenOnly = false, false

local function readAll(path)
    local f = io.open(path, "r"); if not f then return nil end
    local t = f:read("*a"); f:close(); return t
end

-- A statement self.key = value on the first indent level of a function body.
local function fieldValue(v)
    v = v:gsub("%s*%-%-.*$", ""):gsub(";%s*$", ""):gsub("%s+$", "")
    if v == "{}" or v == "{ }" then return { "{}" } end
    if v == "true" then return true elseif v == "false" then return false end
    local n = tonumber(v); if n then return n end
    local s = v:match('^"([^"]*)"$') or v:match("^'([^']*)'$"); if s then return s end
    local c = v:match("^(Create[%w]+)%(")
    if c and CTORS[c] then return { CTORS[c] == true and c or CTORS[c] } end
    return nil
end

local function scanLua(text, bodies, parents)
    local cur, mixin, method
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        if cur then
            if line:match("^end") then cur = nil
            else
                local k, v = line:match("^\t([%a_][%w_]*)$") and nil, nil
                local key, rest = line:match("^\tself%.([%a_][%w_]*)%s*=%s*(.-)%s*$")
                if not key then key, rest = line:match("^    self%.([%a_][%w_]*)%s*=%s*(.-)%s*$") end
                if key then
                    local val = fieldValue(rest)
                    if val ~= nil then cur[#cur + 1] = { key, val } end
                end
            end
        else
            local m, sep, name = line:match("^function%s+([%w_]+)([:.])([%w_]+)%(")
            if m and sep == ":" then
                cur = {}; bodies[m] = bodies[m] or {}; bodies[m][name] = cur
            else
                -- a global function an XML <OnLoad function="X"/> names: function QuestFrameGreetingPanel_OnLoad(self) (fix/l9-last)
                local g = line:match("^function%s+([%w_]+)%(self[,)]")
                if g then cur = {}; bodies[g] = bodies[g] or {}; bodies[g].OnLoad = cur end
            end
            local mx, args = line:match("^([%w_]+)%s*=%s*CreateFromMixins%(([^)]*)%)")
            if mx then
                local list = {}
                for p in args:gmatch("[%w_]+") do list[#list + 1] = p end
                parents[mx] = list
            end
        end
    end
end

local function read(checkout, client)
    -- fix/final-regress: Era 1.15 loads the Classic and Vanilla folders (Blizzard_RaidFrame_Classic.toc: Wrath\RaidFrame.xml is for wrath,
    -- cata and mists), so the later expansions' folders are not Era's frames (RaidInfoIDLabel is a FontString there, a Frame in Wrath)
    local skip = client == "era" and { "/Mainline/", "/Camelot/", "/Wrath/", "/Cata/", "/Mists/", "/TBC/" } or { "/Classic/", "/Vanilla/" }
    local p = assert(io.popen("find '" .. checkout:gsub("'", "'\\''") .. "/Interface/AddOns' -name '*.xml' -o -name '*.lua' | sort"))
    local xml, bodies, parents, panels = {}, {}, {}, {}
    -- measured: these frames stay hidden after login; another frame that its XML hides was shown by Blizzard's Lua (CTProbeWindows)
    for _, name in ipairs(jns.Json.Decode(assert(readAll(here .. "/tests/fixtures/CTProbe/login-frames.json"))).clients[client].hidden) do panels[name] = true end
    for path in p:lines() do
        local ok = true
        for _, s in ipairs(skip) do if path:find(s, 1, true) then ok = false end end
        local text = ok and readAll(path)
        if text then
            if path:match("%.xml$") then
                for tag in text:gmatch('<([%w_]+)[^>]-virtual="true"') do X.WIDGETS[tag] = true end
                for tag in text:gmatch('<([%w_]+)[^>]-intrinsic="true"') do X.WIDGETS[tag] = true end
                for name in text:gmatch('<[%w_]+[^>]-name="([%w_]+)"[^>]-intrinsic="true"') do X.WIDGETS[name] = true end
                xml[#xml + 1] = text
            else
                scanLua(text, bodies, parents)
                -- a window that the player opens starts closed; another hidden frame can be shown by Blizzard's Lua at login
                for name in text:gmatch('UIPanelWindows%["([%w_]+)"%]%s*=') do panels[name] = true end
                for name in text:gmatch("RegisterUIPanel%(([%w_]+)") do panels[name] = true end
                for name in (text:match("\nUISpecialFrames%s*=%s*(%b{})") or ""):gmatch('"([%w_]+)"') do panels[name] = true end
            end
        end
    end
    p:close()
    local virtual, named, nested, nestedDefs = {}, {}, {}, {}
    -- a named ScrollFrame inside another frame (ItemTextScrollFrame in ItemTextFrame): only its ScrollChild is recorded
    local function walkNested(d, depth)
        for _, c in ipairs(d.children or {}) do
            if c.type == "ScrollFrame" and c.name and not c.name:find("$", 1, true) and not c.virtual and c.scrollChildName then
                nested[c.name] = nested[c.name] or { t = "ScrollFrame", s = c.scrollChildName }
            end
            -- fix/final-regress (#415): a named frame nested in another frame's XML gets its own node (QuestFrameGreetingPanel in
            -- QuestFrame: its OnLoad function sets titleButtonPool)
            if c.name and not c.name:find("$", 1, true) and not c.virtual and c.type ~= "Texture" and c.type ~= "FontString"
                and not nestedDefs[c.name] then nestedDefs[c.name] = c end
            if depth < 8 then walkNested(c, depth + 1) end
        end
    end
    for _, text in ipairs(xml) do
        for _, item in ipairs(X.items(X.parse(text), nil, layoutOnly)) do
            local d = item.def
            if item.kind == "widget" and d.name and not d.name:find("$", 1, true) then
                if d.virtual then virtual[d.name] = virtual[d.name] or d else named[d.name] = named[d.name] or d end
            end
            if item.kind == "widget" then walkNested(d, 0) end
        end
    end
    local function fieldsOf(mixin, into, seen)
        if seen[mixin] then return end
        seen[mixin] = true
        for _, par in ipairs(parents[mixin] or {}) do fieldsOf(par, into, seen) end
        local b = bodies[mixin]
        if b then for _, m in ipairs({ "Init", "OnLoad" }) do for _, kv in ipairs(b[m] or {}) do into[kv[1]] = kv[2] end end end
    end
    local function collect(d, acc, depth)
        if depth > MAXDEPTH then return end
        for n in tostring(d.inherits or ""):gmatch("[^,%s]+") do if virtual[n] then collect(virtual[n], acc, depth + 1) end end
        for _, m in ipairs(d.mixin or {}) do
            acc.mixins[#acc.mixins + 1] = m
            if not acc.mixSeen[m] then acc.mixSeen[m] = true; acc.mix[#acc.mix + 1] = m end -- fix/final-regress: the mixin= names, in order
        end
        for _, sc in ipairs(d.scripts or {}) do
            if sc.handler == "OnLoad" and sc.func and sc.func ~= "" then acc.mixins[#acc.mixins + 1] = sc.func end
        end
        for _, kv in ipairs(d.keyValues or {}) do
            local v = kv[2]
            if kv[3] == "number" then v = tonumber(v) elseif kv[3] == "boolean" then v = v == "true" end
            if v ~= nil and not kv[4] and type(v) ~= "string" then acc.kv[kv[1]] = v end
        end
        -- <ScrollChild><Frame name="X"/></ScrollChild>: the frame GetScrollChild answers (fix/l9-last)
        if d.scrollChildName and not acc.scroll then acc.scroll = d.scrollChildName end
        for _, c in ipairs(d.children or {}) do
            if c.parentKey and not c.parentArray then
                acc.kids[c.parentKey] = acc.kids[c.parentKey] or {}
                local l = acc.kids[c.parentKey]; l[#l + 1] = c
            end
        end
    end
    -- The size and anchors of a frame: its templates' first, then its own; an anchor replaces the one with the same point.
    local function layoutOf(d, into, depth)
        if depth > MAXDEPTH then return end
        for n in tostring(d.inherits or ""):gmatch("[^,%s]+") do
            if n:match("^EditMode.*SystemTemplate$") then into.edited = true end
            if virtual[n] then layoutOf(virtual[n], into, depth + 1) end
        end
        if d.size then into.z = { d.size[1], d.size[2] } end
        if d.setAllPoints ~= nil then into.all = d.setAllPoints or nil end
        if d.hiddenSet then into.h = d.hidden or nil end
        for _, a in ipairs(d.anchors or {}) do
            if a.point then
                local rel, relPoint = a.relativeKey and "=" .. a.relativeKey or a.relativeTo or "", a.relativePoint or a.point
                if rel == "$parent" or rel == "=$parent" then rel = "" end
                local row = { a.point }
                if a.x ~= 0 or a.y ~= 0 then row = { a.point, rel, relPoint, a.x, a.y }
                elseif rel ~= "" or relPoint ~= a.point then row = { a.point, rel, relPoint } end
                into.a = into.a or {}
                local at = #into.a + 1
                for i, old in ipairs(into.a) do if old[1] == row[1] then at = i end end
                into.a[at] = row
            end
        end
    end
    local function layoutNode(defs, acc, depth, node)
        local n = {}
        for _, d in ipairs(defs) do layoutOf(d, n, 0) end
        if depth > 0 or not panels[defs[1].name] then n.h = nil end
        if n.edited then n.a, n.all, n.edited = nil, nil, nil end -- Edit Mode places this frame, not its XML
        if depth < MAXDEPTH then
            for k, l in pairs(acc.kids) do
                if l[#l].type ~= "AnimationGroup" then
                    local child = node(l, depth + 1)
                    if next(child) then n.c = n.c or {}; n.c[k] = child end
                end
            end
        end
        return n
    end
    local function node(defs, depth)
        local acc = { mixins = {}, kv = {}, kids = {}, mix = {}, mixSeen = {} }
        for _, d in ipairs(defs) do collect(d, acc, 0) end
        if layoutOnly then return layoutNode(defs, acc, depth, node) end
        local n = { t = defs[#defs].intrinsicType and defs[#defs].type or defs[#defs].type, f = {}, c = {} }
        for k, v in pairs(acc.kv) do n.f[k] = v end
        local seen = {}
        for _, m in ipairs(acc.mixins) do fieldsOf(m, n.f, seen) end
        if depth < MAXDEPTH then for k, l in pairs(acc.kids) do n.c[k] = node(l, depth + 1) end end
        if next(n.f) == nil then n.f = nil end
        if next(n.c) == nil then n.c = nil end
        n.s = acc.scroll
        -- "m": the mixin tables the frame's XML (and its templates') name, first to last, which the game puts on the frame at creation
        -- (fix/final-regress; a reader that does not know the key ignores it)
        if #acc.mix > 0 then n.m = acc.mix end
        if not n.f and not n.c and not n.s and not n.m then return n.t end -- a bare child is its type
        return n
    end
    local census = jns.Json.Decode(readAll(here .. "/tools/clients/" .. client .. ".json") or "{}")
    local out = {}
    if hiddenOnly then -- every census frame that its XML hides, panel or not (tools/ctprobe/gen_windows.py)
        for name in pairs(census.frames or {}) do
            local d = named[name] or nestedDefs[name]
            if d and d.type ~= "Texture" and d.type ~= "FontString" then
                local n = {}
                layoutOf(d, n, 0)
                if n.h then out[#out + 1] = name end
            end
        end
        table.sort(out)
        return out
    end
    for name in pairs(census.frames or {}) do
        local d = named[name]
        if d then
            local n = node({ d }, 0)
            if layoutOnly then out[name] = next(n) and n or nil; d = {} end
            -- the parent="..." of a top-level frame: its GetParent
            if d.parent and not tostring(d.parent):find("$", 1, true) then
                if type(n) ~= "table" then n = { t = n } end
                n.p = d.parent
            end
            if type(n) == "table" and not layoutOnly then out[name] = n end
        elseif nestedDefs[name] then
            local n = node({ nestedDefs[name] }, 0)
            out[name] = type(n) == "table" and n or { t = n }
            if layoutOnly then out[name] = next(n) and n or nil
            elseif nested[name] and nested[name].s and not out[name].s then out[name].s = nested[name].s end
        elseif nested[name] and not layoutOnly then out[name] = nested[name]
        end
    end
    return out
end

-- Level 9 (#399, gap W13): the parent CTProbe measured for census frames of each client, as out.parents[client][name]:
-- the parent's name, or "" for a frame with no parent (a root). Only a frame the census lists, and a parent the census lists
-- (or UIParent), count; a "$name" template, an anonymous parent or a parent the census lacks is left to the name-prefix rule.
local function addParents(out)
    local validateScan = dofile(here .. "/tests/frame_parent_scan.lua")
    local gaps = jns.Json.Decode(readAll(here .. "/tools/clients/measured-gaps.json") or "{}")
    out.parents = out.parents or {}
    for _, client in ipairs({ "era", "forever" }) do
        local data = assert(gaps.clients[client])
        local manifest = assert(jns.Json.Decode(readAll(here .. "/tools/clients/" .. client .. ".json")))
        assert(data.build and data.build == manifest.build, client .. " W13 build mismatch")
        local census, map, partial = manifest.frames, {}, {}
        local complete
        for _, char in pairs(data.gaps.W13) do
            local full = char.v.complete == true
            local current = (char.sourceBuild or data.build) == data.build
            if not current then
                local prefix, rev = data.build:match("^(%d+%.%d+%.%d+%.)(%d+)$")
                local old, previous = tostring(char.sourceBuild):match("^(%d+%.%d+%.%d+%.)(%d+)$")
                assert((not full or client == "forever") and prefix and prefix == old
                    and tonumber(previous) < tonumber(rev), client .. " W13 source mismatch")
            end
            if current and full then
                assert(not complete and next(char.v.frames), client .. " ambiguous or empty W13 capture")
                complete = true
            end
            if current and char.v.frames then
                validateScan(char.v, client, data.build, (gaps.format or 1) == 1)
            end
            for name, f in pairs(current and char.v.frames or {}) do
                if census[name] and census[name].kind and not name:find("$", 1, true) then
                    local p = f.root and "" or f.parent
                    if f.root or (type(p) == "string" and p ~= name and (p == "UIParent" or (census[p] and census[p].kind))) then
                        if full then map[name] = p
                        elseif partial[name] == nil then partial[name] = p
                        elseif partial[name] ~= p then partial[name] = false end
                    end
                end
            end
        end
        assert(complete, client .. " missing complete W13 capture")
        -- A partial scan can fill holes only when its usable observations agree.
        for name, parent in pairs(partial) do
            if parent and not map[name] then map[name] = parent end
        end
        out.parents[client] = map
        local n = 0; for _ in pairs(map) do n = n + 1 end
        print(("frame parents: %s %d frames"):format(client, n))
    end
end

local function gitHead(dir)
    local p = io.popen("git -C '" .. dir:gsub("'", "'\\''") .. "' rev-parse HEAD 2>/dev/null")
    if not p then return nil end
    local sha = p:read("*l"); p:close()
    return sha and sha:match("^[0-9a-f]+$") and sha or nil
end

local function auditFile(path)
    local data = assert(jns.Json.Decode(readAll(path) or ""), "cannot read " .. path)
    local totalStale = 0
    for client, nodes in pairs(data.clients or {}) do
        local census = jns.Json.Decode(readAll(here .. "/tools/clients/" .. client .. ".json") or "{}").frames or {}
        local total, stale = 0, {}
        for name in pairs(nodes) do
            total = total + 1
            if not census[name] then stale[#stale + 1] = name end
        end
        table.sort(stale)
        totalStale = totalStale + #stale
        print(("audit %s: %d frame-fields nodes, %d not in census"):format(client, total, #stale))
        for i = 1, math.min(#stale, 10) do print("  stale: " .. stale[i]) end
    end
    os.exit(totalStale > 0 and 1 or 0)
end

local function gitDirty(dir)
    local p = io.popen("git -C '" .. dir:gsub("'", "'\\''") .. "' status --porcelain 2>/dev/null")
    if not p then return false end
    local line = p:read("*l"); p:close()
    return line ~= nil and line ~= ""
end

local out, path = { format = 1, clients = {}, commits = {} }, here .. "/tools/clients/frame-fields.json"
local parentsOnly, doAudit, allowDirty = false, false, false
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    elseif arg[i] == "--parents" then parentsOnly = true; i = i + 1
    elseif arg[i] == "--hidden" then -- prints "client name" for each hidden census frame; writes no file
        hiddenOnly, layoutOnly, allowDirty = true, true, true; i = i + 1
    elseif arg[i] == "--layout" then layoutOnly = true; path = here .. "/tools/clients/frame-layout.json"; i = i + 1
    elseif arg[i] == "--audit" then doAudit = true; i = i + 1
    elseif arg[i] == "--allow-dirty" then allowDirty = true; i = i + 1
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/frame_fields_from_source.lua era=<checkout> forever=<checkout> [-o file] [--allow-dirty] | --parents | --audit")
        if not allowDirty and gitDirty(dir) then
            error(("refusing to regenerate from dirty checkout %s (pass --allow-dirty to override)"):format(dir))
        end
        out.clients[client] = read(dir, client)
        if hiddenOnly then
            for _, name in ipairs(out.clients[client]) do print(client .. " " .. name) end
        end
        local sha = gitHead(dir)
        if sha then out.commits[client] = sha end
        i = i + 1
    end
end
if hiddenOnly then os.exit(0) end
if doAudit then auditFile(path) end
if next(out.commits) == nil then out.commits = nil end
if parentsOnly then -- keep the source-derived nodes, rebuild only the measured parents
    out = assert(jns.Json.Decode(readAll(path) or ""), "no frame-fields.json to add the parents to")
end
if not layoutOnly then addParents(out) end
local f = assert(io.open(path, "w"))
local enc, encErr = jns.Json.Encode(out)
assert(enc, encErr)
f:write(enc, "\n")
f:close()
for c, t in pairs(out.clients) do local n = 0; for _ in pairs(t) do n = n + 1 end; print(("frame fields: %s %d frames"):format(c, n)) end
