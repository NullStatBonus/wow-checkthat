-- Offline level 9: the measured half of the fake client's answers. return function(st, data) -> paths installed.
-- data is the "functions" entry of tools/clients/measured-values.json for the client (ct.py values, CTProbe /ctp values):
-- { ["Name"] or ["Namespace.Name"] = { [template] = { n = count, v = { ["1"] = value, ... } } } }. A template is the argument list of
-- the call the tester's client answered ("" for none, "player", "player,1", "133,target"; a GUID argument is "guid:player").
--
-- Which answers it replaces: a function that is still the stub made from the census names, one that tests/fake_typed.lua answered
-- with a typed default, and one that tests/fake_defaults.lua answered with a chosen value, except the families of STATE below. Another
-- answer wins: a model (tests/fake_blizzard.lua, tests/fake_encoding.lua, the harness: bags, quests, the clock, the addon list), the
-- census's measured returns, and an answer the addons claimed. A mock replaces any of them after this runs.
--
-- What a call answers: the record of the template that equals the arguments; else the nearest template of the same function, by
-- argument count first (it must differ by at most one) and then by equal or like arguments (party2 is like party1), more returns
-- first, then the key; else the answer the function had before. A table is copied for every call. A string the probe redacted is "x"
-- repeated for its length. The call does not reach st.onDefault: a measured answer is not a default.

-- Families whose answers are a state model of the idle character, whatever answered them (typed, chosen): the tester's state would contradict them.
local STATE = { "Quest", "Container", "Bag", "Backpack", "Inventory", "Equip", "Money", "Skill", "Merchant", "Loot", "Trade", "Group", "Party", "Raid", "Guild" }
-- Families whose chosen answers (tests/fake_defaults.lua) are a model of the idle character's machine, clock, saved settings, addons and
-- harvested game data. A unit function that file answers is the idle character itself (its GUID, level, class, health); a typed default for
-- another unit function (UnitArmor) is replaced.
local MODEL = { "AddOn", "CVar", "Binding", "Spell", "Map", "Item", "Time", "Calendar", "Framerate", "Screen", "Tick", "Clock", "Talent", "Instance", "Zone",
    "Mirror", "Atlas", "File" }
local function isState(path, from)
    local last = path:match("([^%.]+)$")
    if from == "fake_defaults.lua" and last:find("^Unit") then return true end
    for _, w in ipairs(STATE) do if last:find(w, 1, true) then return true end end
    if from == "fake_defaults.lua" then for _, w in ipairs(MODEL) do if last:find(w, 1, true) then return true end end end
    return false
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    if n == 2 and v.redacted == true and type(v.len) == "number" then return ("x"):rep(v.len) end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function split(key)
    local out = {}
    if key ~= "" then for part in (key .. ","):gmatch("([^,]*),") do out[#out + 1] = part end end
    return out
end

local function keyParts(...)
    local out = {}
    for i = 1, select("#", ...) do
        local a = select(i, ...)
        if type(a) == "number" then out[i] = a % 1 == 0 and ("%d"):format(a) or tostring(a)
        elseif type(a) == "string" then out[i] = a:find("^%a+%-%d+%-[%x%-]+$") and "guid:player" or a
        else out[i] = "?" end
    end
    return out
end

local function strip(s) return (s:gsub("%d+$", "")) end

-- The record that answers the arguments: the exact template, else the nearest.
local function pick(templates, parts)
    local exact = templates[table.concat(parts, ",")]
    if exact then return exact end
    local best, bestDistance, bestN, bestKey
    for key, rec in pairs(templates) do
        local tp = split(key)
        local gap = math.abs(#tp - #parts)
        if gap <= 1 then
            local distance = gap * 100
            for i = 1, math.min(#tp, #parts) do
                if tp[i] == parts[i] then distance = distance + 0
                elseif strip(tp[i]) == strip(parts[i]) and not tp[i]:find("^%d+$") then distance = distance + 1
                elseif tp[i]:find("^%d+$") == parts[i]:find("^%d+$") then distance = distance + 2
                else distance = distance + 3 end
            end
            local n = rec.n or 0
            if not best or distance < bestDistance or (distance == bestDistance and (n > bestN or (n == bestN and key < bestKey))) then
                best, bestDistance, bestN, bestKey = rec, distance, n, key
            end
        end
    end
    return best
end

local REPLACES = { ["fake_typed.lua"] = true, ["fake_typed.lua (nothing)"] = true, ["fake_defaults.lua"] = true }

return function(st, data)
    local installed = {}
    for path, templates in pairs(data or {}) do
        local ns, member = path:match("^([^.]+)%.(.+)$")
        local holder = ns and rawget(_G, ns) or _G
        local key = ns and member or path
        local current = type(holder) == "table" and rawget(holder, key) or nil
        local from = st.installedFrom and st.installedFrom[path]
        local g = st.generated and st.generated[path]
        local isStub = from == nil and g ~= nil and g ~= true and current == g
        if type(current) == "function" and type(templates) == "table" and (isStub or REPLACES[from]) and not isState(path, from) then
            local before = current
            local prepared = {}
            for k, rec in pairs(templates) do
                local vals, n = {}, tonumber(rec.n) or 0
                for pos, x in pairs(rec.v or {}) do if tonumber(pos) then vals[tonumber(pos)] = x end end
                prepared[k] = { n = n, vals = vals }
            end
            rawset(holder, key, function(...)
                local rec = pick(prepared, keyParts(...))
                if not rec then return before(...) end
                local out = {}
                for i = 1, rec.n do out[i] = copy(rec.vals[i]) end
                return unpack(out, 1, rec.n)
            end)
            st.installedFrom[path] = "measured-values"
            installed[#installed + 1] = path
        end
    end
    return installed
end
