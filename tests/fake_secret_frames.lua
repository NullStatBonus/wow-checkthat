-- A frame whose answers are secret for addon code (#1176, ctx.secretAnswers). The names are the ones that Forever's API documentation gives a
-- SecretReturnsForAspect. Era's documentation has none.
local SECRET_ANSWERS = {}
for name in ([[IsShown IsVisible GetFrameLevel GetFrameStrata GetParent GetChildren GetNumChildren GetRegions GetNumRegions GetAlpha
    GetEffectiveAlpha GetScale GetEffectiveScale GetID IsToplevel GetAttribute GetName GetObjectType IsObjectType HasScript IsForbidden IsProtected
    CanChangeProtectedState IsAnchoringRestricted]]):gmatch("%S+") do SECRET_ANSWERS[name] = true end
local getinfo, hostType = debug.getinfo, type
return function(st, client, root, SECRET_VALUES, makeSecret)
    root = root:gsub("\\", "/")
    -- The simulator and Blizzard's own code read the plain answer, as code without taint does. securecall and pcall pass on what their caller is.
    -- LuaJIT forgets a function that ends in a tail call, so its caller counts instead.
    local pass = {}
    for _, fn in pairs({ st.pathCall or false, st.secureRun or false, _G.securecall or false, _G.securecallfunction or false, _G.securecallmethod or false }) do
        if fn then pass[fn] = true end
    end
    local function trusted(level)
        while true do
            local info = getinfo(level + 1, "Sf")
            if not info then return false end
            if info.what ~= "C" and not pass[info.func] then
                local file, stock = info.source:gsub("\\", "/"), st.uiSource and st.uiSource.folder
                local function under(prefix) return file:sub(2, #prefix + 1) == prefix end
                return under(root .. "/tests/fake_") or under(root .. "/tests/harness.lua") or under(root .. "/tools/")
                    or hostType(stock) == "string" and under((stock:gsub("\\", "/"))) or file:find("/Interface/AddOns/Blizzard_", 1, true) ~= nil
            end
            level = level + 1
        end
    end
    local function hide(...)
        local values, n = { ... }, select("#", ...)
        for i = 1, n do values[i] = makeSecret(values[i]) end
        return unpack(values, 1, n)
    end
    st.secretParts = { row = function(v) return SECRET_VALUES[v] end, hide = hide, trusted = trusted }

    local marks, on = setmetatable({}, { __mode = "k" }), false
    -- The methods are shared by all frames of a type. So one that an addon stored before the mark answers like the others.
    local function wrap(name, answer)
        return function(self, ...)
            local names = marks[self]
            if not (names and names[name]) or trusted(2) then return answer(self, ...) end
            return hide(answer(self, ...))
        end
    end
    local function wrapAll(methods)
        for name in pairs(SECRET_ANSWERS) do
            local answer = methods[name]
            if hostType(answer) == "function" then rawset(methods, name, wrap(name, answer)) end
        end
    end
    -- The option secrets of a test is on: called once, before the addon loads.
    function st.startSecrets()
        if on then return end
        on = true
        for _, methods in ipairs(st.frames.methodTables or {}) do wrapAll(methods) end
        st.frames.newMethods = wrapAll
        -- An addon can neither index nor call a secret. The models look into the boxes, so they still can. A text joined with a secret is a secret.
        local mt = debug.getmetatable(makeSecret(0))
        local function fails(what) return function() if not trusted(2) then error("attempt to " .. what .. " a secret value", 2) end end end
        mt.__index, mt.__newindex, mt.__call = fails("index"), fails("index"), fails("call")
        mt.__concat = function(a, b)
            local x, y = SECRET_VALUES[a], SECRET_VALUES[b]
            a, b = x and x.value or not x and a, y and y.value or not y and b
            for _, v in ipairs({ a, b }) do
                if hostType(v) ~= "string" and hostType(v) ~= "number" then error("attempt to concatenate a secret " .. hostType(v) .. " value", 2) end
            end
            return makeSecret(a .. b)
        end
    end
    function st.secretAnswers(frame, ...)
        if hostType(frame) ~= "table" or hostType(frame.GetObjectType) ~= "function" then error("the first value is a frame", 0) end
        local names = { ... }
        if names[1] == false then marks[frame] = nil; return client == "forever" end
        if #names == 0 then for name in pairs(SECRET_ANSWERS) do if hostType(frame[name]) == "function" then names[#names + 1] = name end end end
        for _, name in ipairs(names) do
            if not SECRET_ANSWERS[name] then error(tostring(name) .. " is not a method that can answer with a secret value", 0) end
            if hostType(frame[name]) ~= "function" then error("this frame has no " .. name, 0) end
        end
        if client ~= "forever" then return false end
        marks[frame] = marks[frame] or {}
        for _, name in ipairs(names) do marks[frame][name] = true end
        return true
    end
end
