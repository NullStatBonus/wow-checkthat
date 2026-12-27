-- A frame whose answers are secret for addon code (#1176, ctx.secretAnswers). The names are the ones that Forever's API documentation gives a
-- SecretReturnsForAspect. Era's documentation has none.
local SECRET_ANSWERS = {}
for name in ([[IsShown IsVisible GetFrameLevel GetFrameStrata GetParent GetChildren GetNumChildren GetRegions GetNumRegions GetAlpha
    GetEffectiveAlpha GetScale GetEffectiveScale GetID IsToplevel GetAttribute GetName GetObjectType IsObjectType HasScript IsForbidden IsProtected
    CanChangeProtectedState IsAnchoringRestricted]]):gmatch("%S+") do SECRET_ANSWERS[name] = true end
local getinfo, hostType = debug.getinfo, type
return function(st, client, root, SECRET_VALUES, makeSecret)
    -- Such a value fails when it is read as a table or called. The boxes of makeSecret do not, because the models read them.
    local function fails(what) return function() error("attempt to " .. what .. " a secret value", 2) end end
    local strict = { __metatable = false, __index = fails("index"), __newindex = fails("index"), __call = fails("call"), __tostring = function() return "<secret>" end }
    for name in ("add sub mul div mod pow unm"):gmatch("%a+") do strict["__" .. name] = fails("perform arithmetic on") end
    strict.__lt, strict.__le, strict.__concat, strict.__len = fails("compare"), fails("compare"), fails("concatenate"), fails("get length of")
    -- The simulator and Blizzard's own code read the plain answer, as code without taint does.
    local function trusted(level)
        while true do
            local info = getinfo(level + 1, "S")
            if not info then return false end
            if info.what ~= "C" then
                local file = info.source:gsub("\\", "/")
                return file:find(root .. "/tests/fake_", 2, true) == 2 or file:find(root .. "/tests/harness.lua", 2, true) == 2
                    or file:find(root .. "/tools/", 2, true) == 2 or file:find("/Blizzard_[%w_]+/") ~= nil
            end
            level = level + 1
        end
    end
    function st.secretRow(v) return SECRET_VALUES[v] end
    -- type names the real type of a secret.
    function st.secretType(...)
        if select("#", ...) == 0 then return hostType() end
        local v = ...
        local row = SECRET_VALUES[v]
        if row and not trusted(2) then return hostType(row.value) end
        return hostType(v)
    end
    local function hide(...)
        local values, n = { ... }, select("#", ...)
        for i = 1, n do values[i] = makeSecret(values[i], strict) end
        return unpack(values, 1, n)
    end
    local marks = setmetatable({}, { __mode = "k" })
    function st.secretAnswers(frame, ...)
        if hostType(frame) ~= "table" or hostType(frame.GetObjectType) ~= "function" then error("the first value is a frame", 0) end
        local names = { ... }
        if #names == 0 then for name in pairs(SECRET_ANSWERS) do if hostType(frame[name]) == "function" then names[#names + 1] = name end end end
        if names[1] == false then
            for name, own in pairs(marks[frame] or {}) do rawset(frame, name, own.old) end
            marks[frame] = nil
            return client == "forever"
        end
        for _, name in ipairs(names) do
            if not SECRET_ANSWERS[name] then error(tostring(name) .. " is not a method that can answer with a secret value", 0) end
            if hostType(frame[name]) ~= "function" then error("this frame has no " .. name, 0) end
        end
        if client ~= "forever" then return false end
        marks[frame] = marks[frame] or {}
        for _, name in ipairs(names) do
            if not marks[frame][name] then
                local old, answer = rawget(frame, name), frame[name]
                marks[frame][name] = { old = old }
                rawset(frame, name, function(...)
                    if trusted(2) then return answer(...) end
                    return hide(answer(...))
                end)
            end
        end
        return true
    end
end
