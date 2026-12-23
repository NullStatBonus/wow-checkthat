-- Reads stock windows that the player opens, so the fake client can be compared with the game (issues 1040 to 1045).
-- PRIVACY: it keeps numbers, booleans, frame names and frame types. It reads no text, unit, chat line, item, account or server value.
-- PASSIVE: this file is the only one that touches Blizzard's frames. It calls only the getters below, each through call(). It never
-- opens, closes, moves or changes a frame, sets no script or hook on one, and reads only the fixed paths in Windows_<Client>.lua.
local _, ns = ...
local secretTest = rawget(_G, "issecretvalue")

local function secret(v) return secretTest ~= nil and secretTest(v) == true end

-- The method on a frame that may be read, or nil. A forbidden frame is never read further.
local function method(frame, name)
    local ok, fn = pcall(function() return frame[name] end)
    if ok and type(fn) == "function" then return fn end
end
local function forbidden(frame)
    local fn = method(frame, "IsForbidden")
    if not fn then return false end
    local ok, value = pcall(fn, frame)
    if not ok or secret(value) then return true end
    return value == true
end
local function pack(ok, ...) return ok, select("#", ...), { ... } end
-- The getter's returns as a list, secrets replaced by "secret"; nil when the frame lacks it or it raised.
local function call(frame, name, ...)
    local fn = method(frame, name)
    if not fn then return end
    local ok, n, values = pack(pcall(fn, frame, ...))
    if not ok then return end
    for i = 1, n do
        if secret(values[i]) then values[i] = "secret" end
    end
    return values, n
end
local function one(frame, name)
    local values = call(frame, name)
    if values then return values[1] end
end

-- A frame by its fixed path. Returns the frame, or nil and "missing" or "forbidden".
function ns.resolve(path)
    local t
    for part in path:gmatch("[^%.]+") do
        local ok, child = pcall(function() return (t or _G)[part] end)
        if not ok or type(child) ~= "table" then return nil, "missing" end
        if forbidden(child) then return nil, "forbidden" end
        t = child
    end
    return t
end

-- "shown" or "visible" of a top frame, false when it is missing or secret.
function ns.shown(path)
    local frame = ns.resolve(path)
    return frame ~= nil and one(frame, "IsShown") == true
end
function ns.visible(path)
    local frame = ns.resolve(path)
    return frame ~= nil and one(frame, "IsVisible") == true
end

-- The login reading of one frame: true, false, "secret", "missing" or "forbidden".
function ns.loginState(name)
    local frame, why = ns.resolve(name)
    if not frame then return why end
    local value = one(frame, "IsShown")
    if value == nil then return "missing" end
    return value
end

local function number(v)
    if type(v) == "number" then return math.floor(v * 100 + 0.5) / 100 end
    return v -- nil or "secret"
end
local function numbers(values, n)
    if not values or n == 0 then return end
    local out = {}
    for i = 1, n do out[i] = number(values[i]) end
    return out
end

-- The name of an anchor's target: its path in this window when it is one of the listed frames, else its own name.
local function relativeName(rel, known)
    if rel == nil then return "nil" end
    if type(rel) ~= "table" then return "secret" end
    if known[rel] then return known[rel] end
    if forbidden(rel) then return "(forbidden)" end
    local name = one(rel, "GetName")
    return type(name) == "string" and name or "(unnamed)"
end

function ns.read(path, known)
    local frame, why = ns.resolve(path)
    if not frame then return { [why] = true } end
    local r = {
        type = one(frame, "GetObjectType"), shown = one(frame, "IsShown"), visible = one(frame, "IsVisible"),
        size = numbers(call(frame, "GetSize")), rect = numbers(call(frame, "GetRect")),
        strata = one(frame, "GetFrameStrata"), level = number(one(frame, "GetFrameLevel")),
        scale = number(one(frame, "GetEffectiveScale")), id = number(one(frame, "GetID")),
        enabled = one(frame, "IsEnabled"), checked = one(frame, "GetChecked"),
    }
    local count = one(frame, "GetNumPoints")
    if type(count) == "number" then
        r.points = {}
        for i = 1, math.min(count, 8) do
            local v = call(frame, "GetPoint", i)
            if v then
                local rel = v[2]
                r.points[i] = { tostring(v[1]), relativeName(rel, known), tostring(v[3]), number(v[4]) or 0, number(v[5]) or 0 }
            end
        end
    end
    return r
end
