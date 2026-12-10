-- Entry points that sibling addons register through CheckThat.Entry. A step with a "call" field (an auto step, or one the player
-- judges) names one by addon and entry with literal arguments. The call runs when the step's attempt opens, outside combat, in pcall, and
-- its outcome is one fact line: "[addon] entry.<name>=<result>". Data only: the plan names a function the addon's
-- author chose to expose; it never carries code.
local _, ns = ...
local Entries = { NAME = 32, ENTRY = 42, ARGS = 8, TEXT = 100 } -- the fact key is "entry." plus the name, and a key holds 48
ns.Entries = Entries

Entries.COMBAT = "refused: in combat" -- the outcome of a call in combat; App calls again when combat ends (#225)
local registry = {} -- addon -> name -> fn
local inCombat = function() return false end

-- combat() says whether the player is in combat (true when unknown).
function Entries.Bind(combat)
    inCombat = combat or inCombat
end

local function note(msg) if ns.Log then ns.Log.Record("entries", msg) end end

function Entries.ValidName(addon, name)
    return type(addon) == "string" and #addon >= 1 and #addon <= Entries.NAME and not addon:find("[^%w_%-]")
        and type(name) == "string" and #name >= 1 and #name <= Entries.ENTRY and not name:find("[^%w_%.%-]")
end

-- Allowed at any time: a run survives /reload, so a run can already be open. An addon may register before or after
-- CheckThat loads: the game loads addons alphabetically unless TOC directives change it (docs/contracts.md, "Load order").
-- An entry only runs when a plan step names it. Returns true when the entry is stored.
function Entries.Register(addon, name, fn)
    if not Entries.ValidName(addon, name) or type(fn) ~= "function" then
        note("refused an entry: the name or function is not valid"); return false
    end
    registry[addon] = registry[addon] or {}
    registry[addon][name] = fn
    note(("registered %s.%s"):format(addon, name))
    return true
end

-- True while the player is in combat, or when the game cannot say.
function Entries.InCombat() return inCombat() and true or false end

function Entries.Has(addon, name) return registry[addon] ~= nil and registry[addon][name] ~= nil end

local function show(v)
    local t = type(v)
    if t == "string" then return (v:gsub("%c", " ")) end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    return "<" .. t .. ">"
end

local function cut(s) return #s > Entries.TEXT and s:sub(1, Entries.TEXT - 3) .. "..." or s end

-- True when call is {addon, entry, args}: valid names and a dense list of at most 8 texts, numbers or booleans.
function Entries.ValidCall(call)
    if type(call) ~= "table" or not Entries.ValidName(call.addon, call.entry) then return false end
    local args = call.args
    if args == nil then return true end
    if type(args) ~= "table" or #args > Entries.ARGS then return false end
    local n = 0
    for k, v in pairs(args) do
        n = n + 1
        local t = type(v)
        if type(k) ~= "number" or (t ~= "string" and t ~= "number" and t ~= "boolean") then return false end
    end
    return n == #args
end

-- Runs one call ({addon, entry, args}) and returns the text for its fact line.
function Entries.Outcome(call)
    if not Entries.ValidCall(call) then return "invalid call" end
    local fn = registry[call.addon] and registry[call.addon][call.entry]
    if not fn then return "not registered" end
    if inCombat() then return Entries.COMBAT end
    local args = call.args or {}
    local function pack(...) return { n = select("#", ...), ... } end
    local r = pack(pcall(fn, unpack(args, 1, #args)))
    if not r[1] then return cut("threw: " .. show(r[2])) end
    if r.n == 1 then return "(none)" end
    local parts = {}
    for i = 2, r.n do parts[#parts + 1] = show(r[i]) end
    return cut(table.concat(parts, ","))
end

Entries.SUITE_MAX = 20
Entries.SNAP_MAX = 64
Entries.SNAP_KEYS = 64
Entries.SNAP_DEPTH = 4
local snapshots = {} -- ephemeral in-memory store: addon -> key -> bounded table (never saved to runs)
local snapCount = 0

local function copyBounded(v, depth)
    local t = type(v)
    if t == "string" then return cut(show(v)) end
    if t == "number" or t == "boolean" then return v end
    if t ~= "table" or depth >= Entries.SNAP_DEPTH then return nil end
    local out, n = {}, 0
    for k, x in pairs(v) do
        if type(k) == "string" or type(k) == "number" then
            local cv = copyBounded(x, depth + 1)
            if cv ~= nil then
                n = n + 1
                if n > Entries.SNAP_KEYS then break end
                out[k] = cv
            end
        end
    end
    return out
end

-- Store a bounded ephemeral snapshot for addon/key in memory (API_VERSION 5, #479). Never persisted into CheckThatDB.runs.
function Entries.SetSnapshot(addon, key, tbl)
    if not Entries.ValidName(addon, key) or type(tbl) ~= "table" then return false end
    snapshots[addon] = snapshots[addon] or {}
    if snapshots[addon][key] == nil then
        if snapCount >= Entries.SNAP_MAX then return false end
        snapCount = snapCount + 1
    end
    snapshots[addon][key] = copyBounded(tbl, 0)
    note(("snapshot %s.%s"):format(addon, key))
    return true
end

function Entries.GetSnapshot(addon, key, path)
    local root = snapshots[addon] and snapshots[addon][key]
    if root == nil then return nil end
    if type(path) ~= "string" or path == "" then return root end
    local cur = root
    for seg in path:gmatch("[^.]+") do
        if type(cur) ~= "table" then return nil end
        cur = cur[seg] ~= nil and cur[seg] or cur[tonumber(seg) or seg]
    end
    return cur
end

function Entries.ClearSnapshots()
    snapshots, snapCount = {}, 0
end

-- True when suite is a dense list of 1..SUITE_MAX valid calls (each may name an optional teardown entry in the same addon).
function Entries.ValidSuite(suite)
    if type(suite) ~= "table" or #suite < 1 or #suite > Entries.SUITE_MAX then return false end
    local n = 0
    for k, item in pairs(suite) do
        n = n + 1
        if type(k) ~= "number" or not Entries.ValidCall(item) then return false end
        if item.teardown ~= nil and not Entries.ValidName(item.addon, item.teardown) then return false end
    end
    return n == #suite
end

-- Frame-budgeted, combat-aware suite runner (#479). Runs up to budget entries per tick; pauses cleanly on combat.
function Entries.RunSuite(suite, state, budget)
    state = state or { idx = 1, results = {}, paused = false, done = false }
    if state.done then return state end
    local limit = budget or 4
    local ran = 0
    state.paused = false
    while state.idx <= #suite and ran < limit do
        if inCombat() then
            state.paused = true
            return state
        end
        local item = suite[state.idx]
        local outcome = Entries.Run(item)
        state.results[state.idx] = outcome
        if item.teardown and not inCombat() then
            local tfn = registry[item.addon] and registry[item.addon][item.teardown]
            if type(tfn) == "function" then pcall(tfn) end
        end
        state.idx = state.idx + 1
        ran = ran + 1
    end
    if state.idx > #suite then state.done = true end
    return state
end

-- Calls the entry and reports the outcome as a fact. Returns the text.
function Entries.Run(call)
    local text = Entries.Outcome(call)
    local recorded, why = true, nil
    if ns.Facts and Entries.ValidCall(call) then recorded, why = ns.Facts.Report(call.addon, "entry." .. call.entry, text) end
    note(("called %s.%s: %s%s"):format(tostring(call.addon), tostring(call.entry), text, recorded and "" or (" (fact not recorded: %s)"):format(tostring(why))))
    return text
end

-- CheckThat's own entry, so the self-test plan can check the whole path in the game with no other addon.
Entries.Register("CheckThat", "selftest.add", function(a, b) return a + b end)
