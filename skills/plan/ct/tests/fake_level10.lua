-- Level 9 without Blizzard's UI code (#1129): notes each function and window that addon or test code uses and that is proven to act differently
-- with that code (tools/clients/level10-needs.json, written by tools/level_gaps.py). It changes no answer. return function(st, needs, here):
-- the names used so far, name -> true, are in st.needsLevel10. here: the folder of the fake client.
local getinfo = debug.getinfo -- the client hides debug once addon code runs
return function(st, needs, here)
    local used, made = {}, {}
    st.needsLevel10 = used
    st.hookWrappers = st.hookWrappers or setmetatable({}, { __mode = "k" })
    here = here:gsub("\\", "/")
    local tools = here:gsub("[^/]*$", "") .. "tools"
    -- Our own copies call each other, and CheckThat is loaded beside the addon. Only a call from the addon or the test counts. pcall and
    -- the wrapper of hooksecurefunc stand between the caller and the function, so look past them.
    local function ours()
        local level = 4
        local info = getinfo(level, "Sf")
        while info and (info.what == "C" or st.hookWrappers[info.func]) do
            level = level + 1
            info = getinfo(level, "Sf")
        end
        local folder, file = (info and info.source or ""):gsub("\\", "/"):match("^@(.*)/([^/]*)$")
        return (folder == here and not file:find("^test_")) or folder == tools or folder and folder:find("/CheckThat/Core$") ~= nil and file == "Adapter.lua"
    end
    -- The fake client runs a frame's scripts, so a function set as a script counts for the frame that holds it.
    local function script(fn, frame)
        local scripts, hooks = type(frame) == "table" and rawget(frame, "scripts"), type(frame) == "table" and rawget(frame, "hooks")
        for _, set in next, type(scripts) == "table" and scripts or {} do if set == fn then return true end end
        for _, list in next, type(hooks) == "table" and hooks or {} do
            for _, set in next, type(list) == "table" and list or {} do if set == fn then return true end end
        end
    end
    local function note(name, fn, frame) if not used[name] and (not ours() or script(fn, frame)) then used[name] = true end end
    -- SettingsPanel and its mixin hold one function, so they get one wrapper and stay equal.
    local function wrap(holder, key, name)
        local before = type(holder) == "table" and rawget(holder, key)
        if type(before) ~= "function" then return end
        if not (made[name] and made[name].before == before) then
            made[name] = { before = before, wrapper = function(...)
                note(name, made[name].wrapper, (...))
                return before(...)
            end }
        end
        rawset(holder, key, made[name].wrapper)
    end
    for name in pairs(needs) do
        if name == "window GameMenuFrame" then
            local setup = st.setupGameMenuFrame -- the fake client makes the menu when something first reads it
            st.setupGameMenuFrame = function(menu)
                st.frames.popupShown = st.frames.popupShown or {}
                st.frames.popupShown[menu] = function(_, open) if open then used[name] = true end end
                if setup then return setup(menu) end
            end
        elseif name == "window SettingsPanel" then
            wrap(rawget(_G, "SettingsPanelMixin"), "Close", name)
            wrap(rawget(_G, "SettingsPanel"), "Close", name)
        elseif st.installedFrom[name] ~= "blizzard-ui" then
            local space, key = name:match("^([^.]+)%.(.+)$")
            wrap(space and rawget(_G, space) or not space and _G, key or name, name)
        end
    end
end
