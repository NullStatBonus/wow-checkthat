-- Offline level 9: Blizzard's own UI Lua for the names the census only stubs (#157).
-- The user names a local folder in .ct.env (CT_UI_SOURCE_ERA, CT_UI_SOURCE_FOREVER): a wow-ui-source checkout for that client or
-- the client's exported interface files, so it holds Interface/AddOns/Blizzard_*. Nothing here is copied into the repository, and
-- without a folder nothing runs: the hand ports of tests/fake_blizzard.lua stay the answer.
--
--   1. index    the utility addons' TOC files give the Lua files in load order (a client's own game types only); a scan of the
--               top-level text says which file defines each global function, mixin table and utility table.
--   2. sandbox  each file runs once in an environment whose reads fall through to the fake client (so Blizzard's own calls hit
--               the fake answers) and whose load-time writes stay in the sandbox. While a file loads, the engine's own functions
--               (CreateSecureDelegate), an inert answer for a census stub and a number for a missing Enum member are there. A frame a
--               file makes is the fake client's own. A file that errors (it needs a global the fake client lacks) is undone and tried
--               again after the others, then skipped.
--   3. install  only names the census has, and only where the fake client still has the census stub: a function replaces the stub,
--               and the real members of a census table replace its stub members. The path is marked "blizzard-ui" (the coverage
--               probe counts it as modeled). Nothing else of the sandbox reaches the fake client.
--
-- H.level8 loads this before tests/fake_blizzard.lua and the other hand ports. It clears st.generated for the names it installs, so
-- a hand port skips them: Blizzard's definition wins where the source has one, the hand port stays where it does not.
-- Utility addons only: no UI panel is built (the panel addons are not read).
local M = {}
M.here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "tests"
-- Path fragments of the files whose names are never installed: Blizzard's scroll, input-icon, help-tip and tooltip widgets. Their mixins run an OnLoad
-- when a frame of a census template is made, the template data lacks the children their code reaches (a scroll bar's steppers and track), and
-- a real OnLoad fails where a stub did not. Measured: installing them failed 8 of 101 re-test addon loads. They wait for the XML of the source.
M.EXCLUDE = { "Blizzard_StaticPopup/" }
function M.excluded(id) for _, p in ipairs(M.EXCLUDE) do if id:find(p, 1, true) then return true end end return false end
local ioerr, dbgtb = io.stderr, debug.traceback
local inert = setmetatable({}, { __index = function(t, k) if type(k) ~= "number" then return t end end, __call = function(t) return t end, __newindex = function() end,
    -- What a stub that answers nothing would give where a value is used: no text, zero, false.
    __tostring = function() return "" end, __concat = function(a, b) return (a == nil or type(a) == "table" and "" or a) .. (b == nil or type(b) == "table" and "" or b) end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end, __div = function() return 0 end,
    __mod = function() return 0 end, __pow = function() return 0 end, __unm = function() return 0 end,
    __lt = function() return false end, __le = function() return false end })
local loadingNow = false -- a function that answered inert while a file loaded answers nothing afterwards, as the stub does
local function inertCall() if loadingNow then return inert end end

-- Non-panel addons: helpers, mixins, colours and utility tables. A panel (Blizzard_AuctionHouseUI and the like) is never read.
M.ADDONS = { "Blizzard_SharedXMLBase", "Blizzard_SharedXML", "Blizzard_SharedXMLGame", "Blizzard_FrameXMLBase", "Blizzard_FrameXMLUtil",
    "Blizzard_Colors", "Blizzard_DebugUtil", "Blizzard_ShakeUtil", "Blizzard_UIParentUtil", "Blizzard_LFGUtil", "Blizzard_TimerunningUtil",
    "Blizzard_StaticPopup", "Blizzard_GamepadSharedUtility", "Blizzard_WeeklyRewardsUtil", "Blizzard_MapCanvasSecureUtil" }
-- TOC game types each client loads (AllowLoadGameType / ExcludeLoadGameType): classic for Classic Era, mainline and camelot for Forever.
M.GAME_TYPES = { era = { classic = true, vanilla = true }, forever = { mainline = true, camelot = true } }

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    return text
end

local function addonsFolder(root)
    for _, sub in ipairs({ "/Interface/AddOns", "/AddOns", "" }) do
        if readFile(root .. sub .. "/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc") then return root .. sub end
    end
end

local function tagList(tag)
    local set = {}
    for word in tag:gmatch("[%w_]+") do set[word:lower()] = true end
    return set
end

-- The Lua files of one TOC in order, for a client's game types. A [Family] or [Game] folder (the game resolves it) is not on disk: skipped.
function M.tocFiles(text, gameTypes, ext, resolve)
    ext = ext or "lua"
    local files = {}
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%S") then
            local path = line:gsub("%s+%[.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
            local allowed, excluded = nil, false
            for name, arg in line:gmatch("%[(%a+)%s+([^%]]*)%]") do
                if name == "AllowLoadGameType" then
                    allowed = false
                    for t in pairs(tagList(arg)) do if gameTypes[t] then allowed = true end end
                elseif name == "ExcludeLoadGameType" then
                    for t in pairs(tagList(arg)) do if gameTypes[t] then excluded = true end end
                end
            end
            if path and resolve and path:find("%[") then path = resolve(path) end -- [Family] and [Game] folders
            if path and (ext == "any" and (path:lower():match("%.lua$") or path:lower():match("%.xml$")) or path:lower():match("%." .. ext .. "$")) and allowed ~= false and not excluded and not path:find("%[") then
                files[#files + 1] = (path:gsub("\\", "/"))
            end
        end
    end
    return files
end

-- Which file defines each top-level name: function Name(, function Name.member( and function Name:method( (a table), Name = ...,
-- Name.member = .... Text scan, nothing runs. index.byName[name] lists "Addon/file.lua" in load order.
function M.scan(text, file, byName)
    local function add(name)
        local list = byName[name]
        if not list then list = {}; byName[name] = list end
        if list[#list] ~= file then list[#list + 1] = file end
    end
    for line in text:gmatch("[^\r\n]+") do
        local fname = line:match("^function%s+([%a_][%w_]*)")
        if fname then add(fname)
        else
            local g = line:match("^([%a_][%w_]*)%s*=[^=]") or line:match("^([%a_][%w_]*)%.[%a_][%w_]*%s*=[^=]")
            if g and g ~= "local" then add(g) end
        end
    end
end

-- The intrinsic frame types the XML of the utility addons declare (<Button name="EventButton" mixin="EventButtonMixin" intrinsic="true">): a
-- template of that name with its mixin and the methods its scripts call, which the harness applies to a frame of that type before the
-- frame's own template (Blizzard_SharedXML/Shared/Frame/EventButton.xml, EventFrame.xml, ...). Returns { [name] = template }.
function M.intrinsics(folder, client)
    local X = M.loadfile(M.here .. "/fake_xml.lua")()
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local out, seen = {}, {}
    local function readXml(path)
        if seen[path] then return end
        seen[path] = true
        local text = readFile(path)
        if not text then return end
        local tree = X.parse(text)
        if not tree then return end
        local dir = path:match("^(.*)/[^/]*$") or "."
        for _, item in ipairs(X.items(tree, false, false, true)) do
            if item.kind == "include" and item.file then readXml(dir .. "/" .. item.file:gsub("\\", "/"))
            elseif item.kind == "widget" and item.def.intrinsic and item.def.name and out[item.def.name] == nil then
                local d = item.def
                local scripts = {}
                for _, s in ipairs(d.scripts or {}) do
                    if s.method or s.func then scripts[#scripts + 1] = { handler = s.handler, method = s.method, func = s.func, inherit = s.inherit } end
                end
                out[d.name] = { name = d.name, type = d.type, mixin = d.mixin, keyValues = #d.keyValues > 0 and d.keyValues or nil,
                    scripts = scripts, intrinsic = true, inherits = d.inherits,
                    -- fix/final-regress: the frames the intrinsic makes with itself (ScrollingMessageFrame's FontStringContainer, which its
                    -- AcquireFontString reads; Blizzard_SharedXML/ScrollingMessageFrame.xml)
                    children = #d.children > 0 and d.children or nil }
            end
        end
    end
    for _, addon in ipairs(M.ADDONS) do
        local toc = readFile(folder .. "/" .. addon .. "/" .. addon .. ".toc")
        if toc then for _, rel in ipairs(M.tocFiles(toc, gameTypes, "xml")) do readXml(folder .. "/" .. addon .. "/" .. rel) end end
    end
    return out
end

-- A client's source folder holds one TOC per addon, or (the Era interface files) one per flavor: Blizzard_SharedXML_Vanilla.toc is the
-- one Classic Era reads (wow-ui-source, classic_era branch), and a family addon (Blizzard_ItemButton) has _Classic.toc. The plain TOC wins where both exist.
-- Those addons load in a late pass (M.load with late set): after the hand ports and before the typed defaults, filling only the names that are
-- still census stubs, so a hand port keeps its answer where the real file needs the XML of a panel the fake client does not build.
M.TOC_SUFFIX = { era = { "_Vanilla", "_Classic" }, forever = { "_Mainline", "_Camelot" } }
-- Panel and widget addons the late pass reads for the census names that only they define (MenuTemplates, SetItemButtonTexture, MoneyFrame_SetType,
-- FCF_OpenNewWindow, AnimateTexCoords, UiMapPoint, HelpPlate). Only their Lua runs, no XML builds a frame, so a function of theirs that needs a
-- frame the fake client lacks answers nothing, as the census stub did (see the pcall in M.load).
M.LATE_ADDONS = { "Blizzard_Menu", "Blizzard_ItemButton", "Blizzard_MoneyFrame", "Blizzard_ChatFrameBase", "Blizzard_UIParent",
    "Blizzard_UIParentPanelManager", "Blizzard_HelpPlate", "Blizzard_ObjectAPI", "Blizzard_ActionBar", "Blizzard_AuraContainer",
    "Blizzard_PersonalResourceDisplay", "Blizzard_EditMode", "Blizzard_UIPanels_Game", "Blizzard_FrameXML", "Blizzard_UnitFrame",
    "Blizzard_RaidWarning", "Blizzard_DeprecatedChatInfo", "Blizzard_CharacterFrame" }
-- Files the late pass does not run: the dropdown button's real mixin checks that its frame has the DropdownButton template's mixin, which a census frame has
-- not, and reports an error for each one; the hand ports and the census stubs stay the answer for it.
M.LATE_SKIP = { ["Blizzard_Menu/DropdownButton.lua"] = true }
M.LATE_SET = {}
for _, name in ipairs(M.LATE_ADDONS) do M.LATE_SET[name] = true end
function M.readToc(folder, addon, client, late)
    local base = folder .. "/" .. addon .. "/" .. addon
    if not late then return readFile(base .. ".toc") end
    local plain = readFile(base .. ".toc")
    if plain then return M.LATE_SET[addon] and plain or nil end
    for _, suffix in ipairs(M.TOC_SUFFIX[client] or {}) do
        local toc = readFile(base .. suffix .. ".toc")
        if toc then return toc end
    end
    return nil
end

-- The Lua files a TOC loads, in order. A TOC lists XML files too, and the XML loads Lua with <Script file> (Blizzard_SharedXML's
-- VectorLib.xml loads Vector3D.lua): those files join the order where the XML stands, as the game reads them.
-- The folders a TOC line names with [Family] (the client's UI family) and [Game] (its game flavor): the game picks the folder, here the first that
-- holds the file (wow-ui-source: Classic/ and Vanilla/ for Classic Era, Mainline/ for Forever).
M.FOLDERS = { era = { Family = { "Classic" }, Game = { "Vanilla" } }, forever = { Family = { "Mainline" }, Game = { "Camelot", "Mainline", "Standard" } } }
function M.luaFiles(folder, addon, toc, gameTypes, client, late)
    local out, seen, xmls = {}, {}, {}
    local X
    local function add(id)
        if not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    local function walk(rel) -- rel: a path under the addon folder, with / separators
        local lower = rel:lower()
        if lower:match("%.lua$") then add(rel)
        elseif lower:match("%.xml$") and not seen["xml:" .. rel] then
            seen["xml:" .. rel] = true
            xmls[#xmls + 1] = rel
            local text = readFile(folder .. "/" .. addon .. "/" .. rel)
            X = X or (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")()
            local tree = text and X.parse(text)
            local sub = rel:match("^(.*/)[^/]*$") or ""
            for _, item in ipairs(tree and X.items(tree, true, false, true) or {}) do
                if item.file and (item.kind == "script" or item.kind == "include") then walk(sub .. item.file:gsub("\\", "/")) end
            end
        end
    end
    local folders = M.FOLDERS[client] or M.FOLDERS.forever
    local function resolve(path)
        local kind = path:match("%[(%a+)%]")
        local list = kind and folders[kind]
        if not list or select(2, path:gsub("%[", "")) > 1 then return nil end
        for _, name in ipairs(list) do
            local try = (path:gsub("%[%a+%]", name):gsub("\\", "/"))
            if readFile(folder .. "/" .. addon .. "/" .. try) then return try end
        end
    end
    for _, rel in ipairs(M.tocFiles(toc, gameTypes, "any", late and resolve or nil)) do walk(rel) end
    return out, xmls
end

-- The virtual templates of Blizzard's XML that the census only names (CustomAuraContainerTemplate, an AuraContainer): { name, type, inherits, mixin, keyValues,
-- virtual }, read from the XML the utility and panel addons' TOCs load. Only names in wanted (a set) are read; one scan for each folder, client and set.
local templateCache = package.loaded["checkthat.uiSourceTemplates"]
if type(templateCache) ~= "table" then
    templateCache = {}
    package.loaded["checkthat.uiSourceTemplates"] = templateCache
end
function M.sourceTemplates(folder, client, wanted)
    local names = {}
    for n in pairs(wanted or {}) do names[#names + 1] = tostring(n) end
    table.sort(names)
    local key = folder .. "|" .. client .. "|" .. table.concat(names, ",")
    if templateCache[key] then return templateCache[key] end
    local found = {}
    templateCache[key] = found
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local X = (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")()
    local addons = {}
    for _, a in ipairs(M.ADDONS) do addons[#addons + 1] = a end
    for _, a in ipairs(M.LATE_ADDONS) do addons[#addons + 1] = a end
    local function scan(children)
        for _, el in ipairs(children or {}) do
            local a = el.attrs or {}
            if a.virtual == "true" and wanted[a.name] and not found[a.name] then
                local kvs = {}
                for _, group in ipairs(el.children or {}) do
                    if group.tag == "KeyValues" then
                        for _, kv in ipairs(group.children or {}) do
                            if kv.tag == "KeyValue" then kvs[#kvs + 1] = { kv.attrs.key, kv.attrs.value, kv.attrs.type, kv.attrs.keyType } end
                        end
                    end
                end
                found[a.name] = { name = a.name, type = el.tag, inherits = a.inherits, mixin = {}, secureMixin = {}, keyValues = kvs, scripts = {}, children = {}, virtual = true,
                    mixinNames = a.mixin }
            end
            scan(el.children)
        end
    end
    for _, addon in ipairs(addons) do
        local toc = M.readToc(folder, addon, client, true) or M.readToc(folder, addon, client, false)
        if toc then
            local _, xmls = M.luaFiles(folder, addon, toc, gameTypes, client, true)
            for _, rel in ipairs(xmls) do
                local text = readFile(folder .. "/" .. addon .. "/" .. rel)
                local tree = text and text:find("virtual", 1, true) and X.parse(text, true)
                if tree then scan(tree) end
            end
        end
    end
    return found
end

function M.index(folder, client, late)
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local index = { files = {}, byName = {}, text = {} }
    local addons = M.ADDONS
    if late then addons = {}; for _, a in ipairs(M.ADDONS) do addons[#addons + 1] = a end; for _, a in ipairs(M.LATE_ADDONS) do addons[#addons + 1] = a end end
    for _, addon in ipairs(addons) do
        local toc = M.readToc(folder, addon, client, late)
        local skip = {}
        if late and not toc then
            -- An addon the first pass read from its plain TOC: the late pass adds the files of [Family] and [Game] folders it could not resolve.
            toc = M.readToc(folder, addon, client, false)
            if toc then for _, rel in ipairs(M.luaFiles(folder, addon, toc, gameTypes, client, false)) do skip[rel] = true end end
        end
        if toc then
            for _, rel in ipairs(M.luaFiles(folder, addon, toc, gameTypes, client, late)) do
              if not skip[rel] then
                local path = folder .. "/" .. addon .. "/" .. rel
                local text = readFile(path)
                local id = addon .. "/" .. rel
                if late and M.LATE_SKIP[id] then text = nil end
                if text and not index.text[id] then
                    index.files[#index.files + 1] = id
                    index.text[id] = { text = text, path = path }
                    M.scan(text, id, index.byName)
                end
              end
            end
        end
    end
    return index
end

-- Runs every indexed file in the sandbox. Returns the sandbox table E (what the files defined) and { loaded = {...}, skipped = { id = error } }.
function M.sandbox(index, st, late)
    local loading, journal = true, nil
    loadingNow = true
    local E = {}
    local proxy = setmetatable({}, { __index = function(_, k) local v = rawget(E, k); if v == nil then v = _G[k] end return v end,
        __newindex = function(_, k, v) E[k] = v end })
    -- Load-time answers for what the game's engine gives a file as it loads (chosen, not measured; docs/contracts.md): a function the (gap H12)
    -- census only stubs answers an inert value (a table that is empty to ipairs, callable, and a valid table key), so a file that
    -- builds a table from it goes on; a missing Enum member is a number. At run time the fake client answers as it does.
    local isStub = {}
    for _, fn in pairs(st.generated or {}) do isStub[fn] = true end
    local views = {}
    -- Calls whose answer while loading is nothing, not an inert value: the file tests the answer (a gamepad state) before it reads a field.
    local NOTHING = { ["C_GamePad.GetDeviceMappedState"] = true }
    local function view(tbl, ns)
        local v = views[tbl]
        if not v then
            v = setmetatable({}, { __index = function(_, k)
                local x = tbl[k]
                if type(x) == "function" and isStub[x] then return NOTHING[ns .. "." .. tostring(k)] and x or inertCall end
                return x
            end, __newindex = tbl })
            views[tbl] = v
        end
        return v
    end
    local function quietFrame(...)
        local f = _G.CreateFrame(...)
        if type(f) == "table" then for _, m in ipairs({ "RegisterEvent", "RegisterUnitEvent", "RegisterAllEvents" }) do rawset(f, m, function() end) end end
        return f
    end
    local quietRegistry = setmetatable({}, { __index = function(_, name)
        local real = _G.EventRegistry
        local v = real[name]
        if type(v) ~= "function" then return v end
        if type(name) == "string" and name:find("^Register") then return function() end end
        return function(_, ...) return v(real, ...) end
    end })
    local enumIds, enumView = 0, nil
    local function enumOf(real)
        return setmetatable({}, { __index = function(t, k)
            local x = real and real[k]
            if x == nil then enumIds = enumIds + 1; x = enumIds; rawset(t, k, x) end
            return x
        end })
    end
    local enumViews = {}
    local engine = {
        -- Wraps a function so secure code can call it (a plain pass-through: no taint is modelled here).
        CreateSecureDelegate = function(fn) return function(...) return fn(...) end end,
        issecretvalue = function() return false end, -- nothing is secret offline; a file keeps this one as its local copy
        GetCurrentEnvironment = function() return {} end, -- the game returns the global table; a scratch one keeps what a file stores in it out of the fake client
    }
    setmetatable(E, {
        __index = function(_, k)
            if k == "_G" then return proxy end
            -- Late pass: a frame a panel file makes at load takes no events, as its XML-built frame would take none here (a handler of a
            -- panel that was never built would run on VARIABLES_LOADED and fail).
            if late and k == "CreateFrame" and type(_G.CreateFrame) == "function" then return quietFrame end
            -- Late pass: a callback a file registers on EventRegistry for a frame event (ColorManager's VARIABLES_LOADED) would run when the fake client fires it.
            if late and k == "EventRegistry" and type(_G.EventRegistry) == "table" then return quietRegistry end
            local e = engine[k]
            if e ~= nil and (rawget(_G, k) == nil or isStub[rawget(_G, k)]) then return e end
            local v = _G[k]
            if loading then
                if type(v) == "table" and type(k) == "string" and k:match("^C_") then return view(v, k) end
                if type(v) == "function" and isStub[v] then return inertCall end
                if k == "Enum" then
                    enumView = enumView or setmetatable({}, { __index = function(t, name)
                        local base = type(name) == "string" and name:match("^(.+)Meta$")
                        if base then -- Enum.XMeta: NumValues, MinValue, MaxValue of Enum.X (what the file has read from it so far, or the real members)
                            local source = t[base]
                            local n = 0
                            local realBase = type(v) == "table" and v[base]
                            for _ in pairs(type(realBase) == "table" and realBase or source) do n = n + 1 end
                            -- The game's MinValue and MaxValue are the smallest and largest member value (Damageclass 0 and 127 for 46 members,
                            -- GameRule 1 and 190 for 139 on Era; measured, gap H12); an enum with no real numeric members counts from 0.
                            local lo, hi
                            if type(realBase) == "table" then
                                for _, x in pairs(realBase) do
                                    if type(x) == "number" then lo = (lo and lo < x) and lo or x; hi = (hi and hi > x) and hi or x end
                                end
                            end
                            local meta = { NumValues = n, MinValue = lo or 0, MaxValue = hi or math.max(n - 1, 0) }
                            return meta
                        end
                        local real = type(v) == "table" and v[name] or nil
                        local m = enumViews[name]
                        if not m then m = real and type(real) == "table" and setmetatable({}, { __index = function(_, x) local y = real[x]; if y == nil then enumIds = enumIds + 1; y = enumIds end return y end }) or enumOf(real); enumViews[name] = m end
                        return m
                    end })
                    return enumView
                end
            end
            return v
        end,
        __newindex = function(t, k, v)
            if loading then
                if journal then journal[#journal + 1] = k end
                rawset(t, k, v)
            else
                rawset(_G, k, v) -- runtime writes to a name the sandbox does not hold go to the fake client
            end
        end })
    local report = { loaded = {}, skipped = {} }
    local addonTables = {}
    local pending = {}
    for _, id in ipairs(index.files) do pending[#pending + 1] = id end
    for _ = 1, 3 do
        local retry = {}
        for _, id in ipairs(pending) do
            local entry = index.text[id]
            local chunk, err = loadstring(entry.text, "@" .. entry.path)
            local ok
            if chunk then
                setfenv(chunk, E)
                journal = {}
                local addonName = id:match("^[^/]+")
                addonTables[addonName] = addonTables[addonName] or {}
                ok, err = pcall(chunk, addonName, addonTables[addonName]) -- the game passes the addon name and one private table all its files share
                if not ok then for i = #journal, 1, -1 do rawset(E, journal[i], nil) end end
                journal = nil
            end
            if ok then report.loaded[#report.loaded + 1] = id; report.skipped[id] = nil
            else retry[#retry + 1] = id; report.skipped[id] = tostring(err) end
        end
        if #retry == 0 or #retry == #pending then break end
        pending = retry
    end
    loading = false
    loadingNow = false
    return E, report
end

-- Installs what the census names. Returns the paths installed.
function M.load(st, folder, client, env, late)
    M.loadfile = env and env.loadfile or loadfile
    local root = addonsFolder(folder)
    if not root then st.uiSource = { folder = folder, error = "no Interface/AddOns/Blizzard_SharedXMLBase in this folder", installed = {} }; return {} end
    local index = M.index(root, client, late)
    if late and env and st.surface and st.surface.game and st.surface.game.templateNames then
        local known = st.surface.templates8 or {}
        local wanted = {}
        for name in pairs(st.surface.game.templateNames) do if known[name] == nil then wanted[name] = true end end
        env.templates9 = env.templates9 or {}
        for name, tmpl in pairs(M.sourceTemplates(root, client, wanted)) do if env.templates9[name] == nil then env.templates9[name] = tmpl end end
    end
    if late and #index.files == 0 then return {} end
    -- Intrinsic frame types become templates level 9 reads (an ItemButton hand port already there stays).
    if env and not late then
        env.templates9 = env.templates9 or {}
        for name, tmpl in pairs(M.intrinsics(root, client)) do if env.templates9[name] == nil then env.templates9[name] = tmpl end end
    end
    local E, report = M.sandbox(index, st, late)
    local installed = {}
    local function take(path, value)
        st.generated[path] = nil
        st.installedFrom[path] = "blizzard-ui"
        installed[#installed + 1] = path
        if late and type(value) == "function" then -- a panel function that needs a frame no XML built answers nothing, as the stub did
            local inner = value
            local function pass(ok, ...) if ok then return ... end end
            value = function(...) return pass(pcall(inner, ...)) end
        end
        if os.getenv("UIS_TRACE") then local inner = value; value = function(...) local r = { xpcall(inner, function(e) ioerr:write("TRACE ", path, ": ", tostring(e), " isv=", tostring(st.uiSource.env.issecretvalue), " ", tostring(st.uiSource.env.issecretvalue(0)), "\n", dbgtb("", 2), "\n"); return e end, ...) }; if not r[1] then error(r[2], 0) end; return unpack(r, 2) end end
        return value
    end
    -- A line like "GetCVar = C_CVar.GetCVar" copies whatever that name holds while the file loads, here a census stub: not a definition.
    local isStub = {}
    for _, fn in pairs(st.generated) do isStub[fn] = true end
    local names = {}
    for name in pairs(index.byName) do names[#names + 1] = name end
    table.sort(names)
    local function containsInert(t, depth, seen)
        if t == inert then return true end
        if type(t) ~= "table" or (depth or 0) > 4 then return false end
        seen = seen or {}
        if seen[t] then return false end
        seen[t] = true
        for _, v in pairs(t) do
            if v == inert or (type(v) == "table" and containsInert(v, (depth or 0) + 1, seen)) then return true end
        end
        return false
    end
    for _, name in ipairs(names) do
        local value, target = rawget(E, name), rawget(_G, name)
        local files = index.byName[name]
        if M.excluded(files[#files]) then value = nil end -- the last file to define a name wins, as in the game
        if type(value) == "function" and (isStub[value] or value == inertCall) then -- an alias of a stub: no definition
        elseif type(value) == "function" and type(target) == "function" and st.generated[name] == target then
            rawset(_G, name, take(name, value))
        elseif type(value) == "table" and type(target) == "table" and value ~= target then
            for member, fn in pairs(value) do
                if type(member) ~= "string" or fn == inertCall or fn == inert then goto continue end
                -- A mixin gathers its methods from the mixins it builds on (ScrollBarMixin takes CallbackRegistryMixin's): the table is
                -- completed with every member the census table lacks, or a real OnLoad finds no RegisterCallback.
                local existing = rawget(target, member)
                if type(fn) == "function" and not isStub[fn] and existing == nil then rawset(target, member, fn); goto continue end
                -- An object Blizzard made and set up (EventRegistry: callbackTables, executingEvents) hands its state to the census table.
                -- Never overwrite a census table entry with a table that holds load-time inert placeholders (e.g., RAID_CLASS_COLORS).
                if type(fn) ~= "function" and fn ~= nil and (existing == nil or (type(fn) == "table" and type(existing) == "table")) and not containsInert(fn) then
                    rawset(target, member, fn); goto continue
                end
                local path = name .. "." .. member
                if type(fn) == "function" and not isStub[fn] and type(target[member]) == "function" and st.generated[path] == target[member] then
                    rawset(target, member, take(path, fn))
                end
                ::continue::
            end
        end
    end
    -- A census frame that has CallbackRegistryMixin (a ScrollBox of a Blizzard panel) is made without the XML OnLoad that sets its callback tables up:
    -- the first use sets them up, as the game's OnLoad has by then.
    local reg = rawget(_G, "CallbackRegistryMixin")
    if not late and type(reg) == "table" and type(reg.OnLoad) == "function" then
        local onLoad, wrapped = reg.OnLoad, {}
        for member, fn in pairs(reg) do
            if type(fn) == "function" and member ~= "OnLoad" and member ~= "GenerateCallbackEvents" then
                wrapped[fn] = function(self, ...)
                    if type(self) == "table" and rawget(self, "callbackTables") == nil then onLoad(self) end
                    return fn(self, ...)
                end
            end
        end
        -- Every installed table (a mixin built on CallbackRegistryMixin holds the same functions) gets the wrapped ones.
        for _, path in ipairs(installed) do
            local ns, member = path:match("^([^%.]+)%.(.+)$")
            local t = ns and rawget(_G, ns)
            if type(t) == "table" and wrapped[rawget(t, member)] then rawset(t, member, wrapped[rawget(t, member)]) end
        end
        for member, fn in pairs(reg) do if wrapped[fn] then reg[member] = wrapped[fn] end end
    end
    if late then
        st.uiSource = st.uiSource or { folder = folder, client = client, installed = {} }
        st.uiSource.late = { files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
        return installed
    end
    st.uiSource = { env = E, folder = folder, client = client, files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
    return installed
end

return M
