-- Prepare one verified snapshot per probe group in the runner's private temp directory.
local dir = assert(arg[1])
local _, _, T = dofile("tests/harness.lua")()
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
local f = assert(io.open("tools/clients/measured-gaps.json", "rb"))
local clients = assert(ns.Json.Decode(f:read("*a"))).clients
f:close()

local groups = {}
for name, client in pairs(clients) do
    for id, rows in pairs(client.gaps) do
        assert(id:match("^[A-Z]+%d+$"), "invalid probe group")
        groups[id] = groups[id] or {}
        groups[id][name] = { build = client.build, gaps = { [id] = rows } }
    end
end
for id, group in pairs(groups) do
    local json = assert(ns.Json.Encode(group))
    -- The canonical encoder limits numeric precision. Never round an observation silently.
    T.same(assert(ns.Json.Decode(json)), group, id)
    local out = assert(io.open(dir .. "/" .. id .. ".json", "wb"))
    assert(out:write(json))
    assert(out:close())
end
