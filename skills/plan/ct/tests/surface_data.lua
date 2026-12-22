-- Only the runner supplies the private directory. No persistent or downloaded data.
local supported, buffer = pcall(require, "string.buffer")
local clients = { "era", "forever" }
local M = {}

function M.prepare(dir, selected)
    local _, _, T, _, H = dofile("tests/harness.lua")()
    for _, client in ipairs(selected or clients) do
        local s = assert(H.clientSurface(client))
        s.widgetsByLower = nil -- Serialization loses shared references. Rebuild the index in each worker.
        local data = buffer.encode(s)
        T.same(buffer.decode(data), s, client)
        local f = assert(io.open(dir .. "/" .. client .. ".bin", "wb"))
        assert(f:write(data))
        assert(f:close())
    end
end

function M.install(dir, root, selected)
    local entries = {}
    for _, client in ipairs(selected or clients) do
        local f = assert(io.open(dir .. "/" .. client .. ".bin", "rb"))
        local s = buffer.decode(assert(f:read("*a")))
        f:close()
        assert(s.client == client)
        s.widgetsByLower = {}
        for name, methods in pairs(s.widgets) do s.widgetsByLower[name:lower()] = methods end
        entries[(root or ".") .. "\0" .. client] = s
    end
    package.loaded["checkthat.clientSurface"] = { entries = entries, decodes = #(selected or clients) }
end

-- ct.py runs this script once before starting a large batch of addon tests.
if ... then
    if not supported then os.exit(77) end
    M.prepare(arg[1], { select(2, ...) })
end
return M
