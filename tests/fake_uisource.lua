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
-- Path fragments of the files whose names are never installed: Blizzard's scroll, input-icon, help-tip and tooltip widgets. Their mixins run an OnLoad
-- when a frame of a census template is made, the template data lacks the children their code reaches (a scroll bar's steppers and track), and
-- a real OnLoad fails where a stub did not. Measured: installing them failed 8 of 101 re-test addon loads. They wait for the XML of the source.
M.EXCLUDE = { "/Scroll/", "/InputIcons/", "HelpTip", "Tooltip" }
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
    "Blizzard_GamepadSharedUtility", "Blizzard_WeeklyRewardsUtil", "Blizzard_MapCanvasSecureUtil" }
-- TOC game types each client loads (AllowLoadGameType / ExcludeLoadGameType): classic for Classic Era, mainline and camelot for Forever.
M.GAME_TYPES = { era = { classic = true }, forever = { mainline = true, camelot = true } }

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
function M.tocFiles(text, gameTypes)
    local files = {}
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%S") then
            local path = line:gsub("%s*%[.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
            local allowed, excluded = nil, false
            for name, arg in line:gmatch("%[(%a+)%s+([^%]]*)%]") do
                if name == "AllowLoadGameType" then
                    allowed = false
                    for t in pairs(tagList(arg)) do if gameTypes[t] then allowed = true end end
                elseif name == "ExcludeLoadGameType" then
                    for t in pairs(tagList(arg)) do if gameTypes[t] then excluded = true end end
                end
            end
            if path and path:lower():match("%.lua$") and allowed ~= false and not excluded and not path:find("%[") then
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

function M.index(folder, client)
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local index = { files = {}, byName = {}, text = {} }
    for _, addon in ipairs(M.ADDONS) do
        local toc = readFile(folder .. "/" .. addon .. "/" .. addon .. ".toc")
        if toc then
            for _, rel in ipairs(M.tocFiles(toc, gameTypes)) do
                local path = folder .. "/" .. addon .. "/" .. rel
                local text = readFile(path)
                if text then
                    local id = addon .. "/" .. rel
                    index.files[#index.files + 1] = id
                    index.text[id] = { text = text, path = path }
                    M.scan(text, id, index.byName)
                end
            end
        end
    end
    return index
end

-- Runs every indexed file in the sandbox. Returns the sandbox table E (what the files defined) and { loaded = {...}, skipped = { id = error } }.
function M.sandbox(index, st)
    local loading, journal = true, nil
    loadingNow = true
    local E = {}
    local proxy = setmetatable({}, { __index = function(_, k) local v = rawget(E, k); if v == nil then v = _G[k] end return v end,
        __newindex = function(_, k, v) E[k] = v end })
    -- Load-time answers for what the game's engine gives a file as it loads (chosen, not measured; docs/contracts.md): a function the
    -- census only stubs answers an inert value (a table that is empty to ipairs, callable, and a valid table key), so a file that
    -- builds a table from it goes on; a missing Enum member is a number. At run time the fake client answers as it does.
    local isStub = {}
    for _, fn in pairs(st.generated or {}) do isStub[fn] = true end
    local views = {}
    local function view(tbl)
        local v = views[tbl]
        if not v then
            v = setmetatable({}, { __index = function(_, k)
                local x = tbl[k]
                if type(x) == "function" and isStub[x] then return inertCall end
                return x
            end, __newindex = tbl })
            views[tbl] = v
        end
        return v
    end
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
        GetCurrentEnvironment = function() return {} end, -- the game returns the global table; a scratch one keeps what a file stores in it out of the fake client
    }
    setmetatable(E, {
        __index = function(_, k)
            if k == "_G" then return proxy end
            local e = engine[k]
            if e ~= nil and (rawget(_G, k) == nil or isStub[rawget(_G, k)]) then return e end
            local v = _G[k]
            if loading then
                if type(v) == "table" and type(k) == "string" and k:match("^C_") then return view(v) end
                if type(v) == "function" and isStub[v] then return inertCall end
                if k == "Enum" then
                    enumView = enumView or setmetatable({}, { __index = function(t, name)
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
                ok, err = pcall(chunk, id:match("^[^/]+"), {}) -- the game passes the addon name and a private table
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
function M.load(st, folder, client)
    local root = addonsFolder(folder)
    if not root then st.uiSource = { folder = folder, error = "no Interface/AddOns/Blizzard_SharedXMLBase in this folder", installed = {} }; return {} end
    local index = M.index(root, client)
    local E, report = M.sandbox(index, st)
    local installed = {}
    local function take(path, value)
        st.generated[path] = nil
        st.installedFrom[path] = "blizzard-ui"
        installed[#installed + 1] = path
        if os.getenv("UIS_TRACE") then local inner = value; value = function(...) local r = { xpcall(inner, function(e) ioerr:write("TRACE ", path, ": ", tostring(e), " isv=", tostring(st.uiSource.env.issecretvalue), " ", tostring(st.uiSource.env.issecretvalue(0)), "\n", dbgtb("", 2), "\n"); return e end, ...) }; if not r[1] then error(r[2], 0) end; return unpack(r, 2) end end
        return value
    end
    -- A line like "GetCVar = C_CVar.GetCVar" copies whatever that name holds while the file loads, here a census stub: not a definition.
    local isStub = {}
    for _, fn in pairs(st.generated) do isStub[fn] = true end
    local names = {}
    for name in pairs(index.byName) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local value, target = rawget(E, name), rawget(_G, name)
        local files = index.byName[name]
        if M.excluded(files[#files]) then value = nil end -- the last file to define a name wins, as in the game
        if type(value) == "function" and (isStub[value] or value == inertCall) then -- an alias of a stub: no definition
        elseif type(value) == "function" and type(target) == "function" and st.generated[name] == target then
            rawset(_G, name, take(name, value))
        elseif type(value) == "table" and type(target) == "table" and value ~= target then
            for member, fn in pairs(value) do
                if type(member) ~= "string" or fn == inertCall then goto continue end
                -- A mixin gathers its methods from the mixins it builds on (ScrollBarMixin takes CallbackRegistryMixin's): the table is
                -- completed with every member the census table lacks, or a real OnLoad finds no RegisterCallback.
                if type(fn) == "function" and not isStub[fn] and rawget(target, member) == nil then rawset(target, member, fn); goto continue end
                -- An object Blizzard made and set up (EventRegistry: callbackTables, executingEvents) hands its state to the census table.
                if type(fn) ~= "function" and fn ~= nil and (rawget(target, member) == nil or (type(fn) == "table" and type(rawget(target, member)) == "table")) then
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
    st.uiSource = { env = E, folder = folder, client = client, files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
    return installed
end

return M
