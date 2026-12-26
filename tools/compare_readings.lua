-- Ask our models what the game answered (#1132). Run by tools/compare_readings.py:
--
--   luajit tools/compare_readings.lua <era|forever> [readings.json [plain]]
--
-- The fake client starts without the stored readings, so no model can answer with the reading it is compared with. The character of
-- tools/testers.lua stands in for the tester's ("plain" leaves it out). Each line is "name<TAB>arguments<TAB>build<TAB>result<TAB>detail<TAB>model or default". Results:
--   same      equal values, and the reading holds more than an empty, zero or false value
--   empty     equal values, all of them empty, zero or false
--   type      equal except for text that the probe saved only by its length
--   count     another number of returned values
--   value     another value or type
--   error     our function raises, or the client has none
local client, path, plain = arg[1], arg[2] or "tools/clients/measured-values.json", arg[3] == "plain"
local loadfile, write = loadfile, io.write
package.loaded["checkthat.measuredValuesFile"] = "no such file"
package.loaded["checkthat.recordedBundled"] = false
local json = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
local file = assert(io.open(path, "rb"))
local readings = assert(json.Json.Decode(file:read("*a"))).clients[client].functions
file:close()
local testers = assert(loadfile("tools/testers.lua"))()
local tester = testers[client]
local H = select(5, dofile("tests/harness.lua")())
local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true, level8 = true, level9 = true, taint = true,
    addons = { { name = "Readings", fields = { title = "Readings", version = "1" }, state = function() return true, true end } },
    clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
if tester.character and not plain then assert(st.character.set(tester.character)) end
if tester.state and not plain then assert(st.capi.set(tester.state)) end

local function lookup(name)
    local value = _G
    for part in name:gmatch("[^%.]+") do
        if type(value) ~= "table" then return nil end
        value = value[part]
    end
    return value
end
local empty
function empty(v)
    if type(v) ~= "table" then return v == nil or v == false or v == 0 or v == "" end
    for _, value in pairs(v) do if not empty(value) then return false end end
    return true
end
-- "same" or "type", or nil and what differs. The probe saves private text as { redacted, len } and the player's GUID as a fixed text.
local function compare(ours, game, where)
    if issecretvalue and issecretvalue(ours) then ours = { secret = true } end -- as the probe saves a hidden value
    local got = type(ours)
    if type(game) == "table" and game.redacted then
        if got == "string" and (not game.len or #ours == game.len) or not game.len and ours ~= nil then return "type" end -- without a length even the type is private
    elseif game == "Player-0-00000000" then
        if got == "string" and ours:find("^%a+%-") then return "type" end
    elseif type(game) == "number" and got == "number" then
        if math.abs(ours - game) <= math.abs(game) * 2 ^ -22 then return "same" end
    elseif type(game) == "table" and got == "table" then
        local result = "same"
        local seen = {}
        for key, value in pairs(game) do
            local mine = ours[key] ~= nil and key or tonumber(key) or key
            seen[mine] = true
            local inner, why = compare(ours[mine], value, where .. "." .. tostring(key))
            if not inner then return nil, why end
            if inner == "type" then result = "type" end
        end
        for key, value in pairs(ours) do
            if not seen[key] and type(value) ~= "function" then return nil, where .. "." .. tostring(key) .. ": ours has it, the game does not" end
        end
        return result
    elseif ours == game then return "same" end
    local function text(v) return type(v) == "table" and (v.redacted and "text of " .. (v.len or "?") .. " bytes" or "table") or tostring(v) end
    return nil, ("%s: ours %s, game %s"):format(where, text(ours), text(game))
end
local function pack(...) return { n = select("#", ...), ... } end
local function arguments(key)
    local args, n = {}, 0
    if key ~= "" then
        for part in (key .. ","):gmatch("([^,]*),") do
            n = n + 1
            local unit = part:match("^guid:(.+)$")
            if unit then args[n] = UnitGUID(unit) elseif part:match("^%d+$") then args[n] = tonumber(part) else args[n] = part end
        end
    end
    return args, n
end
local function result(fn, key, game)
    if type(fn) ~= "function" then return "error", "no function" end
    local args, n = arguments(key)
    local ours = pack(pcall(fn, unpack(args, 1, n)))
    if not ours[1] then return "error", tostring(ours[2]) end
    if ours.n - 1 ~= game.n then
        local first = ours[2]
        return "count", ("ours %d (%s), game %d"):format(ours.n - 1, type(first) == "table" and "table" or tostring(first), game.n)
    end
    local kind, full = "same", false
    for i = 1, game.n do
        local value = game.v[tostring(i)]
        local one, why = compare(ours[i + 1], value, tostring(i))
        if not one then return "value", why end
        if one == "type" then kind = "type" end
        if not empty(value) then full = true end
    end
    return kind == "same" and not full and "empty" or kind, ""
end

-- The probe called these in its own way (VALUE_WRAP in tools/ctprobe/CTProbe/CTProbe.lua).
local WRAP = {
    ["C_DateAndTime.GetSecondsUntilDailyReset"] = function() local left = C_DateAndTime.GetSecondsUntilDailyReset(); return left, GetServerTime() end,
    ["SecondsFormatterMixin.Format"] = function(seconds, abbreviation, longest)
        local f = CreateFromMixins(SecondsFormatterMixin)
        f:Init(0, abbreviation)
        if longest and f.SetMaxInterval then f:SetMaxInterval(longest) end
        return f:Format(seconds, abbreviation)
    end,
}

local names = {}
for name in pairs(readings) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local keys = {}
    for key in pairs(readings[name]) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local game = readings[name][key]
        local kind, detail = result(WRAP[name] or lookup(name), key, game)
        -- A placeholder is a default that a stored reading replaces, or an empty stub. Every other source answers an addon's test too.
        local from = tostring(st.installedFrom[name])
        local default = from == "nil" or from:find("^fake_typed") or from:find("(nothing)", 1, true) or from == "census"
        local model = (st.answerRules[name] or not default) and "model" or "default"
        write(name, "\t", key, "\t", tostring(game.build), "\t", kind, "\t", (detail:gsub("%s+", " ")), "\t", model, "\n")
    end
end
write("@copied\t", (testers.copied:gsub("%s+", " ")), "\n")
