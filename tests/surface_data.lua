-- Only tests/run.lua selects this module and supplies its private directory.
local buffer = require("string.buffer")
local clients = { "era", "forever" }
local M = {}

function M.prepare(dir)
    local _, _, T, _, H = dofile("tests/harness.lua")()
    for _, client in ipairs(clients) do
        local s = assert(H.clientSurface(client))
        s.widgetsByLower = nil -- Serialization loses shared references. Rebuild the index in each worker.
        local data = buffer.encode(s)
        T.same(buffer.decode(data), s, client)
        local f = assert(io.open(dir .. "/" .. client .. ".bin", "wb"))
        assert(f:write(data))
        assert(f:close())
    end
end

function M.install(dir)
    local entries = {}
    for _, client in ipairs(clients) do
        local f = assert(io.open(dir .. "/" .. client .. ".bin", "rb"))
        local s = buffer.decode(assert(f:read("*a")))
        f:close()
        assert(s.client == client)
        s.widgetsByLower = {}
        for name, methods in pairs(s.widgets) do s.widgetsByLower[name:lower()] = methods end
        entries[".\0" .. client] = s
    end
    package.loaded["checkthat.clientSurface"] = { entries = entries, decodes = #clients }
end

return M
