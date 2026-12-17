-- Maintainer tool (#374): the virtual frame templates of Blizzard's UI XML, for offline level 8 (tests/harness.lua builds a
-- frame from its templates: mixins, key values, child frames and regions by parentKey, and the OnLoad method). Reads every .xml
-- under <branch>/Interface/AddOns of a wow-ui-source checkout (classic_era for era, forever for forever) and writes
-- tools/clients/templates.json: { "format": 1, "clients": { client: { TemplateName: definition } } } with definitions as
-- tests/fake_xml.lua makes them, less inline script bodies (Blizzard's code does not run offline; a handler by method or function
-- name is kept). A file under a Classic folder is read for Era only, under Mainline or Camelot for Forever only.
-- #391 (offline level 9): it writes every template the census names (tools/clients/<client>.json "templateNames") and the templates
-- those inherit, and an element with an intrinsic or other custom tag (ContainedAlertFrame, AuraButton) counts as a widget. A
-- template the file already holds keeps its entry as it is, so level 8 answers the same; a new one carries "since": 9 and the
-- harness skips it below level 9. Run it again against a newer checkout and only the names new to the file change.
--   luajit tools/templates_from_source.lua era=<checkout> forever=<checkout> [-o tools/clients/templates.json]
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local jns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
local X = dofile(here .. "/tests/fake_xml.lua")
-- An <Animations><AnimationGroup parentKey="flashAnim"> is a child of its frame; a template that has one gets the new definition
-- under "v9" (only level 9 reads it), so level 8 keeps its entry.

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
    -- a keyValue with a keyType but no type has a hole at 3: JSON needs the default type there (kvValue: anything else is a string)
    for _, kv in ipairs(d.keyValues or {}) do if kv[4] and kv[3] == nil then kv[3] = "string" end end
    d.secureMixin, d.virtual = nil, nil
    if not d.hidden then d.hidden = nil end
    if not d.intrinsic then d.intrinsic = nil end
    if d.font and next(d.font) == nil then d.font = nil end
    return d
end

local SINCE = 9
-- A tag a file declares virtual or intrinsic (<ContainedAlertFrame virtual="true">) is a widget for this tool.
local NOT_WIDGET = { Anchor = true, Anchors = true, Size = true, Frames = true, Layers = true, Layer = true, Scripts = true, KeyValues = true,
    KeyValue = true, Animations = true, Include = true, Script = true, Ui = true, UI = true }
local STANDARD = {} -- the widget types the XML reader knows without the source (tests/fake_xml.lua)
for w in pairs(X.WIDGETS) do STANDARD[w] = true end
local INTRINSIC = {} -- an intrinsic's name -> the tag it derives from
local function addCustomTags(text)
    for tag, name in text:gmatch('<(%w+)%s+name="([%w_]+)"[^>]-intrinsic="true"') do if NOT_WIDGET[tag] == nil and name ~= tag and not STANDARD[name] then INTRINSIC[name] = tag end end
    for tag in text:gmatch('<([%w_]+)[^>]-virtual="true"') do if not NOT_WIDGET[tag] then X.WIDGETS[tag] = true end end
    for tag in text:gmatch('<([%w_]+)[^>]-intrinsic="true"') do if not NOT_WIDGET[tag] then X.WIDGETS[tag] = true end end
    -- An intrinsic is named by its name attribute, not its tag (<Button name="DropDownToggleButton" intrinsic="true">), and
    -- is a widget type derived from that tag (Blizzard_SharedXML/DropDownToggleButton.xml); a child of that type is a widget (#408).
    for name in text:gmatch('<[%w_]+[^>]-name="([%w_]+)"[^>]-intrinsic="true"') do if not NOT_WIDGET[name] then X.WIDGETS[name] = true end end
    for name in text:gmatch('<[%w_]+[^>]-intrinsic="true"[^>]-name="([%w_]+)"') do if not NOT_WIDGET[name] then X.WIDGETS[name] = true end end
end

-- A frame of an intrinsic type is made as the widget type it derives from (an EventEditBox is an EditBox, a DropDownToggleButton
-- a Button), so it has that type's methods; the intrinsic's own name stays in "intrinsicType".
local function baseTypes(def)
    local base = INTRINSIC[def.type]
    while base and INTRINSIC[base] do base = INTRINSIC[base] end
    if base then def.intrinsicType, def.type = def.type, base end
    for _, c in ipairs(def.children or {}) do baseTypes(c) end
end

local function names(def, into)
    for n in tostring(def.inherits or ""):gmatch("[^,%s]+") do into[n] = true end
    for _, c in ipairs(def.children or {}) do names(c, into) end
end

local function readCensus(client)
    local f = io.open(here .. "/tools/clients/" .. client .. ".json", "r")
    if not f then return nil end
    local m = jns.Json.Decode(f:read("*a")); f:close()
    return m and m.templateNames
end

local function read(checkout, client, previous)
    local skip = client == "era" and { "/Mainline/", "/Camelot/" } or { "/Classic/", "/Vanilla/" }
    local p = assert(io.popen("find '" .. checkout:gsub("'", "'\\''") .. "/Interface/AddOns' -name '*.xml' | LC_ALL=C sort"))
    local files, glue = {}, {}
    for path in p:lines() do
        -- Only the wrath/cata/mists TOC loads this file. Vanilla uses Blizzard_GroupFinder_VanillaStyle.
        local ok = not (client == "era" and path:match("/Blizzard_GroupFinder/Classic/LFGList%.xml$"))
        for _, s in ipairs(skip) do if path:find(s, 1, true) then ok = false end end
        if ok then
            local f = io.open(path, "r")
            local text = f and f:read("*a"); if f then f:close() end
            if text then
                addCustomTags(text)
                -- Character selection can reuse names from in-game templates.
                local group = path:find("/Blizzard_GlueXML/", 1, true) and glue or files
                group[#group + 1] = text
            end
        end
    end
    p:close()
    for _, text in ipairs(glue) do files[#files + 1] = text end
    local all = {}
    for _, text in ipairs(files) do
        for _, item in ipairs(X.items(X.parse(text), nil, true, true)) do
            local d = item.def
            if item.kind == "widget" and d.name and (d.virtual or d.intrinsic and d.name == "ItemButton") and not all[d.name] then
                all[d.name] = strip(d)
                baseTypes(d)
            end
        end
    end
    -- the census's names and what they inherit
    local want, census = {}, readCensus(client)
    for n in pairs(census or {}) do want[n] = true end
    want.ItemButton = true -- intrinsic type measured by W11, outside the virtual template census
    local grew = true
    while grew do
        grew = false
        local more = {}
        for n in pairs(want) do if all[n] then names(all[n], more) end end
        for n in pairs(more) do if not want[n] and all[n] then want[n] = true; grew = true end end
    end
    local out = {}
    for n, d in pairs(previous or {}) do out[n] = d end
    for n in pairs(want) do
        if all[n] and (out[n] == nil or out[n].since) then all[n].since = SINCE; out[n] = all[n] end
    end
    -- A template level 8 already holds keeps its entry; where the source now has children it lacks (an intrinsic child such as
    -- DropDownToggleButton), the new definition goes under "v9", which only level 9 reads (tests/harness.lua).
    for n, d in pairs(out) do
        if not d.since and all[n] then
            local old = d.v9; d.v9 = nil
            local a, b = jns.Json.Encode(d), jns.Json.Encode(all[n])
            if a ~= b then all[n].since = nil; d.v9 = all[n] else d.v9 = old and nil end
        end
    end
    return out
end

local out, path = { format = 1, clients = {} }, here .. "/tools/clients/templates.json"
local old
local function previousFor(client)
    if old == nil then
        local f = io.open(path, "r")
        local m = f and jns.Json.Decode(f:read("*a")); if f then f:close() end
        old = m and m.clients or false
    end
    return old and old[client]
end
local i = 1
while arg[i] do
    if arg[i] == "-o" then path = arg[i + 1]; i = i + 2
    else
        local client, dir = arg[i]:match("^(%w+)=(.+)$")
        assert(client, "usage: luajit tools/templates_from_source.lua era=<checkout> forever=<checkout> [-o file]")
        out.clients[client] = read(dir, client, previousFor(client))
        i = i + 1
    end
end
local f = assert(io.open(path, "w"))
local enc, encErr = jns.Json.Encode(out)
assert(enc, encErr)
f:write(enc, "\n")
f:close()
for c, t in pairs(out.clients) do local n = 0; for _ in pairs(t) do n = n + 1 end; print(("templates: %s %d"):format(c, n)) end
