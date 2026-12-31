-- Offline level 10: builds the game's own login screen from Blizzard's XML, every frame in the order the game loads its files (#1112 to
-- #1121). The captured frames have the right names and parents but never ran their OnLoad, so a player frame showed no health and a chat
-- tab did not switch. Each definition is applied to the captured frame of its name, or makes the frame.
local getinfo, unpack = debug.getinfo, unpack or table.unpack
local jitLib = rawget(_G, "jit")
local function pack(...) return { ... }, select("#", ...) end
-- Functions that need the client's own part (protected frames, saved windows), so the model keeps them.
local MODEL = {}
for name in ("ShowUIPanel HideUIPanel UpdateUIPanelPositions"):gmatch("%S+") do MODEL[name] = true end
-- One parse for each folder and client in a process. The runner loads this file again for each run, so the result lives in package.loaded.
local parsed = package.loaded["checkthat.stockXml"] or {}
package.loaded["checkthat.stockXml"] = parsed
-- Addons of the login whose Lua the client already has from its models or that need none. Only their XML is new.
local MORE = { "Blizzard_ScriptErrorsFrame", "Blizzard_Console", "Blizzard_BNet", "Blizzard_ReportFrame", "Blizzard_ReadyCheck", "Blizzard_DurabilityFrame",
    "Blizzard_ZoneAbility", "Blizzard_QuickJoin", "Blizzard_Statistics", "Blizzard_QuestNavigation" }
-- The XML files of the addons the login loads, each addon after the ones it depends on.
local function files(M, folder, client)
    local root, info, names = folder .. "/Interface/AddOns", {}, {}
    for _, list in ipairs({ M.ADDONS, M.LATE_ADDONS, MORE }) do
        for _, addon in ipairs(list) do
            local toc = not info[addon] and M.LATE_SET[addon] ~= "bootstrap"
                and (M.readToc(root, addon, client, true) or M.readToc(root, addon, client, false))
            if toc and not toc:lower():match("##%s*loadondemand:%s*1") then
                local deps = {}
                for d in (toc:match("##%s*[Dd]ependencies:%s*([^\r\n]*)") or ""):gmatch("[%w_]+") do deps[#deps + 1] = d end
                local _, xmls = M.luaFiles(root, addon, toc, M.GAME_TYPES[client], client, true)
                info[addon] = { deps = deps, xmls = xmls }
                names[#names + 1] = addon
            end
        end
    end
    local out, done = {}, {}
    local function visit(addon)
        if done[addon] or not info[addon] then return end
        done[addon] = true
        for _, d in ipairs(info[addon].deps) do visit(d) end
        for _, rel in ipairs(info[addon].xmls) do out[#out + 1] = addon .. "/" .. rel end
    end
    -- The frames of the other addons ask edit mode for their place, and the player frame asks the buff frame for its own.
    visit("Blizzard_EditMode")
    visit("Blizzard_BuffFrame")
    for _, addon in ipairs(names) do visit(addon) end
    return out
end
-- Element types that only Blizzard's own XML uses, and the engine setters of the map's pins. Nothing reads these settings back in Lua.
local ELEMENTS = { "AuraContainer", "AuraButton", "UnitPositionFrame", "FogOfWarFrame", "RadialProgress", "MapScene", "ModelFFX", "ContainedAlertFrame",
    "UIThemeContainerFrame", "DropDownToggleButton" }
local BLOB = "SetFillTexture SetBorderTexture SetFillAlpha SetBorderAlpha SetBorderScalar SetMapID DrawBlob DrawNone DrawAll UpdateMouseOverTooltip"
local SETTERS = {
    QuestPOIFrame = BLOB, ScenarioPOIFrame = BLOB, ArchaeologyDigSiteFrame = BLOB, FogOfWarFrame = "SetUiMapID",
    UnitPositionFrame = "SetPlayerPingTexture SetPlayerPingScale StartPlayerPing StopPlayerPing SetUiMapID ClearUnits AddUnitInternal FinalizeUnits GetMouseOverUnits",
}
-- What a logged-in client always answers and nobody measured (chosen, gap H12). Only Blizzard's own code gets these: an addon keeps the unknown answer.
local function stockAnswers(st)
    local source = "@" .. st.uiSource.folder .. "/"
    local function answer(owner, name, value)
        local old = owner and rawget(owner, name)
        if type(old) ~= "function" then return end
        owner[name] = function(...)
            local first, n = pack(old(...))
            if first[1] ~= nil and not (type(first[1]) == "table" and next(first[1]) == nil) then return unpack(first, 1, n) end
            for level = 2, 4 do -- a model function can stand between
                local info = getinfo(level, "S")
                if not info then break end
                if info.source:sub(1, #source) == source then return value end
                if not info.source:find("/fake_[%w_]+%.lua$") then break end
            end
            return unpack(first, 1, n)
        end
    end
    answer(_G.C_TTSSettings, "GetSpeechVolume", 100)
    answer(_G.C_TTSSettings, "GetSpeechRate", 0)
    answer(_G, "GetAvailableLocaleInfo", { { localeId = 1, localeName = "enUS" } })
    -- Era's cast bar names who interrupted a cast with a function that the Era client does not have. Nobody read the name on Era.
    if not _G.UnitNameFromGUID then st.uiSource.late.env.UnitNameFromGUID = function() end end
    answer(_G, "GetSendMailPrice", 30) -- one letter without an item
    answer(_G.C_PetBattles, "GetHealth", 0)
    answer(_G.C_PetBattles, "GetMaxHealth", 0)
    answer(_G.C_ActionBar, "GetExtraBarIndex", 19)
    answer(_G.C_ActionBar, "GetMultiCastBarIndex", 12)
    answer(_G.C_GamepadUI, "GetFirstGamepadPetActionStorageSlotIndex", 1)
    -- The art of every zone map is 1002 by 668, in tiles of 256.
    answer(_G.C_Map, "GetMapArtLayers", { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256, minScale = 0.5, maxScale = 1, additionalZoomSteps = 0 } })
end
return function(st, H, folder, load, open, M)
    if not st.uiSource.late then return end -- a folder without the login's addons (the small trees of our own tests): nothing to build
    local X = load("runtime")
    for _, name in ipairs(ELEMENTS) do X.WIDGETS[name] = true end
    st.frames.kindMethods = {}
    for kind, names in pairs(SETTERS) do
        local methods = {}
        for name in names:gmatch("%S+") do methods[name] = function() end end
        st.frames.kindMethods[kind] = methods
    end
    -- Types that Blizzard's XML declares. The census reads the type below them: TextToSpeechButtonFrame is a Button, GossipFrame a Frame.
    st.frames.intrinsicBase = { ContainedAlertFrame = "Button", DropDownToggleButton = "Button", UIThemeContainerFrame = "Frame" }
    stockAnswers(st)
    local key = folder .. "\0" .. st.surface.client
    if not parsed[key] then
        local client = st.surface.client
        local bc = H.binCache and H.binCache()
        local stockStamp = bc and bc.enabled() and bc.stamps["uiSourceFolder:" .. client] == folder and bc.stamps["uiSource:" .. client]
        local cacheKey = stockStamp and ("stockxml_" .. client .. "_" .. stockStamp:sub(1, 12))
        local list = cacheKey and bc.get(cacheKey, stockStamp)
        if type(list) ~= "table" then
            list = {}
            for _, rel in ipairs(files(M, folder, client)) do
                local path = folder .. "/Interface/AddOns/" .. rel
                local f = open(path, "r")
                local tree = f and X.parse(f:read("*a"), true)
                if f then f:close() end
                for _, item in ipairs(tree and X.items(tree, true, true, true, true) or {}) do
                    if item.def then list[#list + 1] = { def = item.def, rel = rel, path = path } end
                end
            end
            if cacheKey then
                if H.precompileXmlScripts then
                    for _, item in ipairs(list) do H.precompileXmlScripts(item.def, item.path) end
                end
                bc.put(cacheKey, stockStamp, list)
            end
        end
        parsed[key] = list
    end
    local names = {}
    for _, item in ipairs(parsed[key]) do
        local def = item.def
        if def.name then names[def.name] = true end
        local known = def.intrinsic and st.frames.templates8[def.name]
        if def.intrinsic and not (known and known.intrinsic) then st.frames.templates8[def.name] = def end
    end
    local function build()
    -- Building 65k polymorphic stock frames overflows LuaJIT's 1000-trace cache 7-13 times per start, wasting CPU and wiping warm harness traces.
    -- Running build() interpreted is both faster and keeps compiled harness/addon traces intact across reloads.
    local jitWasOn = jitLib and jitLib.status and jitLib.status()
    if jitWasOn then jitLib.off() end
    local function finishJit()
        if jitWasOn then jitLib.on() end
    end
    local okBuild, errBuild = xpcall(function()
    -- Each error of Blizzard's code while the windows are built, by its place (#1154).
    st.stockErrors = {}
    local function failed(what, at, err) table.insert(st.stockErrors, { what = what, at = at or "?", err = err }) end
    local heard = st.onUIFailure
    st.onUIFailure = failed
    local E = st.uiSource.late.env
    -- A captured table has Blizzard's functions, but not the data that its file builds beside them. Fill what is missing or empty.
    for name, value in pairs(E) do
        local mine = type(value) == "table" and type(name) == "string" and rawget(_G, name)
        if type(mine) == "table" and mine ~= value and not rawget(mine, "_frames8") then
            for key, data in pairs(value) do
                local old = rawget(mine, key)
                if type(data) == "table" and next(data) ~= nil and (old == nil or type(old) == "table" and next(old) == nil) then rawset(mine, key, data) end
            end
        end
    end
    local take = st.uiSource.late.take
    -- Data that the client recorded stays. A part that the record lacks comes from Blizzard's file.
    local function fill(to, from, seen)
        if seen[from] then return end
        seen[from] = true
        for key, value in pairs(from) do
            local have = rawget(to, key)
            if have == nil then rawset(to, key, value)
            elseif type(have) == "table" and type(value) == "table" and have ~= value and not rawget(have, "_frames8") and not rawget(value, "_frames8") then
                fill(have, value, seen)
            end
        end
    end
    -- The game has one of each global function and table. Blizzard's files keep their own here, so an addon's hook on a function did not hear the calls that
    -- Blizzard's code makes. From now on their reads end at the global one. It runs Blizzard's code, also where level 9 has a model.
    for _, env in ipairs({ E, st.uiSource.env }) do
        for name, value in pairs(env) do
            local global = rawget(_G, name)
            if global == nil and type(value) == "table" then global = _G[name] end -- a recorded frame or table that nothing read yet
            if type(value) == "function" and type(global) == "function" then
                if global ~= value and st.installedFrom[name] ~= "blizzard-ui" and not MODEL[name] then rawset(_G, name, take(name, value)) end
                rawset(env, name, nil)
            elseif type(value) == "table" and type(global) == "table" and value ~= global and not rawget(value, "_frames8") and not rawget(global, "_frames8") then
                for key, member in pairs(value) do
                    local path = name .. "." .. tostring(key)
                    if type(member) == "function" and rawget(global, key) ~= member and st.installedFrom[path] ~= "blizzard-ui" and not MODEL[path] then
                        rawset(global, key, take(path, member))
                    end
                end
                fill(global, value, {})
                rawset(env, name, nil)
            elseif type(value) == "table" and type(global) == "table" and value ~= global and rawget(value, "_frames8") then
                rawset(_G, name, value) -- a frame that a file makes with CreateFrame: the recorded one only stood in for it
                rawset(env, name, nil)
            elseif type(value) ~= "table" and type(value) ~= "function" and type(name) == "string" and (rawget(_G, name) ~= nil or value == false) then
                -- The recording leaves out a flag that is false. Any other value that it lacks belongs to a panel that loads on demand (gap H12).
                if value == false and rawget(_G, name) == nil then rawset(_G, name, false) end
                rawset(env, name, nil) -- a number, text or flag: Blizzard's code and an addon read the same one. The client's recorded value stays
            end
        end
    end
    -- Every account setting has a value in the game. Which ones a new account has is not measured (gap R3): off, and Blizzard's own grid spacing.
    local settings = C_EditMode.GetAccountSettings
    C_EditMode.GetAccountSettings = function()
        local rows, have = settings(), {}
        for _, row in ipairs(rows) do have[row.setting] = true end
        for _, id in pairs(Enum.EditModeAccountSetting) do
            if not have[id] then
                rows[#rows + 1] = { setting = id, value = id == Enum.EditModeAccountSetting.GridSpacing and Constants.EditModeConsts.EditModeDefaultGridSpacing or 0 }
            end
        end
        return rows
    end
    local function deliver(frame, ...)
        local handler = frame and frame:GetScript("OnEvent")
        if handler then handler(frame, ...) end
    end
    local function layouts() deliver(rawget(_G, "EditModeManagerFrame"), "EDIT_MODE_LAYOUTS_UPDATED", C_EditMode.GetLayouts(), true) end
    local icons = _G.InputDeviceIconSetManager -- its file made another frame; this is its answer without a gamepad
    if icons then icons.GetActiveInputDeviceIconSet = function() return "Generic" end end
    -- A captured place is not one that this login gave: the layouts below do that.
    for _, item in ipairs(parsed[key]) do
        local frame = item.def.name and not item.def.virtual and rawget(_G, item.def.name)
        if type(frame) == "table" then
            if type(rawget(frame, "systemInfo")) == "table" then rawset(frame, "systemInfo", nil) end
            if rawget(frame, "isDocked") then rawset(frame, "isDocked", nil) end -- a chat window that is not in the dock's list yet
        end
    end
    st.frames.built10 = setmetatable({}, { __mode = "k" })
    st.frames.recorded10, st.frames.rebuilt10 = {}, {}
    for _, f in ipairs(st.frames) do st.frames.recorded10[f] = true end
    -- Every template first: a frame can use one of an addon that this order builds later.
    -- Blizzard's scripts write globals here. st.clientWrite comes after the login, with the taint record.
    -- The parsed files outlive the client and keep its compiled scripts until the next one, so the scope does not hold the client (#1248).
    local scopeEntry = parsed[key .. "\0scope"]
    if not scopeEntry then
        local held = setmetatable({}, { __mode = "v" })
        local scope = setmetatable({}, { __index = _G, __newindex = function(_, k, v)
            local write = held.st and held.st.clientWrite
            if write then write(k, v) else rawset(_G, k, v) end
        end })
        scopeEntry = { held = held, scope = scope, compiled = false }
        parsed[key .. "\0scope"] = scopeEntry
    end
    scopeEntry.held.st = st
    st.stockScopeHeld = scopeEntry.held
    if not scopeEntry.compiled then
        local scope = scopeEntry.scope
        for _, item in ipairs(parsed[key]) do
            H.compileXmlScripts(item.def, item.path, nil, nil, scope)
            if item.def.virtual then H.xmlWidget(item.def) end
        end
        scopeEntry.compiled = true
    else
        for _, item in ipairs(parsed[key]) do
            if item.def.virtual then H.xmlWidget(item.def) end
        end
    end
    for _, item in ipairs(parsed[key]) do if not item.def.virtual and not item.def.intrinsic then
        local def = item.def
        local at
        -- Its file gives the raid page no parent, and its OnLoad chooses one. The capture has it where a click on a tab put it.
        if def.name == "RaidFrame" and _G.RaidFrame then _G.RaidFrame:SetParent(nil) end
        -- UIParent fills the screen already, and the file's setAllPoints would anchor it to itself.
        if def.name == "UIParent" then def = setmetatable({ setAllPoints = false }, { __index = def }) end
        local ok, err = xpcall(function() H.xmlWidget(def, def.name and rawget(_G, def.name) or nil, function(err, _, place) failed(def.name or item.rel, place, err) end) end, function(e)
            at = select(2, H.errorSite(e, st))
            return e
        end)
        if not ok then failed(def.name or item.rel, at, err) end
        -- In the game this frame's OnLoad runs before the widget files, and each of them then adds its kind. Here the files ran first.
        if def.name == "UIWidgetManager" then
            for kind, info in pairs(st.widgetKinds or {}) do _G.UIWidgetManager:RegisterWidgetVisTypeTemplate(kind, info.templateInfo, info.visInfoDataFunction) end
        end
    end end
    -- The capture has the frame that CompactPartyFrame_Generate makes, so that function returns early. Do its work on the captured one.
    local party = rawget(_G, "CompactPartyFrame")
    if party and not rawget(party, "updateLayoutFunc") then
        H.xmlWidget({ type = "Frame", name = "CompactPartyFrame", parent = "PartyFrame", inherits = "CompactPartyFrameTemplate" }, party,
            function(err, _, place) failed("CompactPartyFrame", place, err) end)
        party.flowSortFunc = E.CRFSort_Group
        party:RegisterEvent("GROUP_ROSTER_UPDATE")
    end
    -- The file that starts the game's event routing on Forever (Blizzard_Game/Camelot/Startup.lua) only calls these. Era's UIParent did it in its OnLoad.
    local routing = rawget(_G, "GameEvent")
    if routing and routing.InitEvents then
        for _, name in ipairs({ "InitEvents", "RegisterHardcoreEvents" }) do
            local ok, err = pcall(routing[name] or function() end)
            if not ok then failed("GameEvent." .. name, nil, err) end
        end
    end
    -- The client makes Forever's world frame itself, so no file gives its place. It covers the screen, as Era's file says for its own (setAllPoints).
    local world = _G.WorldFrame -- not rawget: a recorded frame is made when something reads it
    if world and world:GetNumPoints() == 0 then world:SetAllPoints() end
    if st.eraDeletePrompt and UIParent:IsEventRegistered("DELETE_ITEM_CONFIRM") then st.eraDeletePrompt:UnregisterAllEvents() end -- UIParent asks now
    layouts()
    -- Blizzard's processor keeps its callbacks to itself. The tooltip's own setters, such as SetHyperlink, read the lists of the client (#1188).
    local processor = rawget(_G, "TooltipDataProcessor")
    if processor and st.frames.postCalls then
        for name, key in pairs({ AddTooltipPreCall = "preCalls", AddTooltipPostCall = "postCalls", AddLinePreCall = "linePreCalls", AddLinePostCall = "linePostCalls" }) do
            local add, calls = processor[name], st.frames[key]
            processor[name] = function(kind, fn)
                add(kind, fn)
                if kind and type(fn) == "function" then calls[kind] = calls[kind] or {}; table.insert(calls[kind], fn) end
            end
        end
    end
    -- These chat windows took the place of the ones that ctx.said() listened to.
    for i = 1, 10 do
        local f = rawget(_G, "ChatFrame" .. i)
        local add = f and f.AddMessage
        if add then
            f.AddMessage = function(self, text, ...)
                if text ~= nil then st.said[#st.said + 1] = tostring(text) end
                return add(self, text, ...)
            end
        end
    end
    -- The client sends both events once the saved chat windows are read, before an addon can look.
    for _, event in ipairs({ "UPDATE_CHAT_WINDOWS", "UPDATE_FLOATING_CHAT_WINDOWS" }) do
        for i = 1, 10 do
            deliver(rawget(_G, "ChatFrame" .. i), event)
        end
    end
    -- The handlers above made frames too, in place of recorded ones.
    for _, f in ipairs(st.frames.rebuilt10) do H.dropReplaced(st.frames, f) end
    for _, f in ipairs(st.frames) do
        if not st.frames.recorded10[f] then st.frames.built10[f] = true end -- what the handlers made
    end
    st.frames.recorded10, st.frames.rebuilt10 = nil, nil
    for _, e in ipairs(st.frames.onLoadErrors or {}) do if not e.addon then failed("OnLoad", e.stack, e.message) end end
    st.onUIFailure = heard
    end, debug.traceback)
    finishJit()
    if not okBuild then error(errBuild, 0) end
    end
    return { names = names, build = build }
end
