-- Offline level 9: Blizzard's own UI Lua for the names the census only stubs (#157).
-- The user names a local folder in .ct.env (CT_UI_SOURCE_ERA, CT_UI_SOURCE_FOREVER): a wow-ui-source checkout for that client or
-- the client's exported interface files, so it holds Interface/AddOns/Blizzard_*. Nothing here is copied into the repository, and
-- without a folder nothing runs: the hand ports of tests/fake_blizzard.lua stay the answer.
--
--   1. index    the utility addons' TOC files give the Lua files in load order (a client's own game types only); a scan of the
--               top-level text says which file defines each global function, mixin table and utility table.
--   2. sandbox  each file runs once in an environment whose reads fall through to the fake client (so Blizzard's own calls hit
--               the fake answers) and whose load-time writes stay in the sandbox. A file that errors (it makes a
--               frame, or needs a global the fake client lacks) is undone and tried again after the others, then skipped.
--   3. install  only names the census has, and only where the fake client still has the census stub: a function replaces the stub,
--               and the real members of a census table replace its stub members. The path is marked "blizzard-ui" (the coverage
--               probe counts it as modeled). Nothing else of the sandbox reaches the fake client.
--
-- H.level8 loads this before tests/fake_blizzard.lua and the other hand ports. It clears st.generated for the names it installs, so
-- a hand port skips them: Blizzard's definition wins where the source has one, the hand port stays where it does not.
-- Utility addons only: no UI panel runs, and a file that creates a frame while it loads is skipped.
local M = {}

-- Non-panel addons: helpers, mixins, colours and utility tables. A panel (Blizzard_AuctionHouseUI and the like) is never read.
-- Read into the sandbox so a file finds its helpers; only names defined in M.INSTALL addons reach the fake client. The others
-- (Blizzard_SharedXML's scroll, tooltip and input-icon templates and the like) are widget logic whose mixins need a frame's OnLoad and
-- scripts to run in the game's order, which the fake client does not do for Blizzard templates: half-real, they fail where a stub did not.
M.INSTALL = { Blizzard_SharedXMLBase = true, Blizzard_FrameXMLBase = true, Blizzard_FrameXMLUtil = true, Blizzard_Colors = true,
    Blizzard_DebugUtil = true, Blizzard_ShakeUtil = true }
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
    local E = {}
    local proxy = setmetatable({}, { __index = function(_, k) local v = rawget(E, k); if v == nil then v = _G[k] end return v end,
        __newindex = function(_, k, v) E[k] = v end })
    -- A file that makes a frame while it loads (CallbackRegistry's secure attribute delegate, event listeners) leans on the game's
    -- frame and secure machinery, which a throwaway frame cannot stand in for: the file is skipped and its names keep the hand ports.
    -- At run time CreateFrame is the fake client's own.
    local function blocked() error("a frame is made while the file loads (CreateFrame)", 2) end
    setmetatable(E, {
        __index = function(_, k)
            if k == "_G" then return proxy end
            if loading and k == "CreateFrame" then return blocked end
            return _G[k]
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
        if not M.INSTALL[files[#files]:match("^[^/]+")] then value = nil end -- the last file to define a name wins, as in the game
        if type(value) == "function" and isStub[value] then -- an alias of a stub: no definition
        elseif type(value) == "function" and type(target) == "function" and st.generated[name] == target then
            rawset(_G, name, take(name, value))
        elseif type(value) == "table" and type(target) == "table" and value ~= target then
            for member, fn in pairs(value) do
                local path = name .. "." .. member
                if type(fn) == "function" and not isStub[fn] and type(target[member]) == "function" and st.generated[path] == target[member] then
                    rawset(target, member, take(path, fn))
                end
            end
        end
    end
    st.uiSource = { folder = folder, client = client, files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
    return installed
end

return M
