-- Run only on the two trusted checkouts verified by ui_source.py. Export data, never Lua.
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
local function read(root, family)
    local dir = root .. "/Interface/AddOns/Blizzard_SharedXML/"
    local env = { pairs = pairs, ipairs = ipairs }
    local function load(relative)
        setfenv(assert(loadfile(dir .. relative)), env)()
    end
    load(family .. "/NineSliceLayouts.lua")
    if family == "Mainline" then load("Camelot/NineSliceLayoutOverrides.lua") end
    return assert(env.NineSliceLayouts)
end
local clients = { era = read(arg[1], "Classic"), forever = read(arg[2], "Mainline") }
local data = assert(ns.Json.Encode({ format = 1, clients = clients }))
local file = assert(io.open(arg[3], "w"))
assert(file:write(data, "\n"))
assert(file:close())
