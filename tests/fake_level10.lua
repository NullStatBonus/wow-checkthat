-- Level 9 without Blizzard's UI code (#1129): notes each function and window that addon or test code uses and that is proven to act differently
-- with that code (tools/clients/level10-needs.json, written by tools/level_gaps.py). It changes no answer. return function(st, needs): the names
-- used so far, name -> true, are in st.needsLevel10.
local getinfo = debug.getinfo -- the client hides debug once addon code runs
return function(st, needs)
    local used = {}
    st.needsLevel10 = used
    -- Our own copies call each other, and CheckThat is loaded beside the addon. Only a call from the addon or the test counts.
    local function note(name)
        local caller = getinfo(3, "S")
        local path = caller and caller.source:gsub("\\", "/") or ""
        local file = path:match("[^/]+$") or ""
        if not (file:find("^fake_") or file == "harness.lua" or file == "entry_runner.lua" or path:find("/CheckThat/Core/Adapter.lua", 1, true)) then used[name] = true end
    end
    local function wrap(holder, key, name, when)
        local before = type(holder) == "table" and rawget(holder, key)
        if type(before) ~= "function" then return end
        holder[key] = function(...)
            if not when or when(...) then note(name) end
            return before(...)
        end
    end
    for name in pairs(needs) do
        if name == "window GameMenuFrame" then
            wrap(_G, "ShowUIPanel", name, function(frame) return frame ~= nil and frame == rawget(_G, "GameMenuFrame") end)
            wrap(_G, "ToggleGameMenu", name)
        elseif name == "window SettingsPanel" then
            wrap(rawget(_G, "SettingsPanel"), "Close", name)
        elseif st.installedFrom[name] ~= "blizzard-ui" then
            local space, key = name:match("^([^.]+)%.(.+)$")
            wrap(space and rawget(_G, space) or not space and _G, key or name, name)
        end
    end
end
