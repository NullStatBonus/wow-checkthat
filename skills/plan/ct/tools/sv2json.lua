-- luajit tools/sv2json.lua FILE.lua  -> JSON of every global the SavedVariables file defines.
local path = arg[1]
local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
local ns = {}
assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", ns)

local env = {}
local chunk, err = loadfile(path, "t") -- text only: a bytecode chunk does not load
if not chunk then io.stderr:write(err, "\n"); os.exit(1) end
setfenv(chunk, env)
local ok, e = pcall(chunk)
if not ok then io.stderr:write(tostring(e), "\n"); os.exit(1) end

local function norm(v, depth)
    if type(v) ~= "table" then
        if type(v) == "function" or type(v) == "userdata" then return nil end
        return v
    end
    if depth > 30 then return nil end
    -- Children first: a table is an array only when the keys that survive are exactly 1..N.
    local kept, n = {}, 0
    for k, x in pairs(v) do
        local y = norm(x, depth + 1)
        if y ~= nil then kept[k] = y; n = n + 1 end
    end
    local isArr = true
    for i = 1, n do if kept[i] == nil then isArr = false; break end end
    if isArr then return kept end
    -- Two keys with one tostring ([1] and ["1"]): a string key beats a number, a number beats a boolean, the greater number wins.
    local out, winner, rank = {}, {}, {}
    for k, y in pairs(kept) do
        local t = type(k)
        local r = (t == "string" and 2) or (t == "number" and 1) or (t == "boolean" and 0) or nil
        if r then
            local s = tostring(k)
            if winner[s] == nil or r > rank[s] or (r == 1 and rank[s] == 1 and k > winner[s]) then
                winner[s], rank[s], out[s] = k, r, y
            end
        end
    end
    return out
end

local out = {}
for k, v in pairs(env) do out[k] = norm(v, 0) end
local s, jerr = ns.Json.Encode(out)
if not s then io.stderr:write(jerr, "\n"); os.exit(1) end
io.write(s, "\n")
