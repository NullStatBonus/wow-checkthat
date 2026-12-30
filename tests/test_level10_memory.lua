-- What a reload and the end of a run leave behind (#1248). A client holds 100 to 200 MB with Blizzard's code, so one that stays in memory
-- after a reload makes a test with many reloads slow, and the next client starts beside the old one.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function count(old)
    if jit then jit.flush() end -- compiled code holds the objects it was made for
    collectgarbage("collect"); collectgarbage("collect")
    local n = 0
    for _ in pairs(old) do n = n + 1 end
    return n
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    for _, level in ipairs({ 9, 10 }) do
        test(("%s level %d: a client can be collected after a reload and after its run"):format(client, level), function()
            if level == 10 and not source then return end
            local old = setmetatable({}, { __mode = "k" })
            W.withState(level, function(ctx)
                for _ = 1, 2 do
                    ctx.reload()
                    old[_G.ChatFrame1] = true
                    hooksecurefunc("ToggleGameMenu", function() end)
                end
                ctx.reload()
                T.eq(count(old), 0, "old clients in memory after a reload")
                old[_G.ChatFrame1] = true
            end, toc, nil, level == 10 and source or nil)
            T.eq(count(old), 0, "clients in memory after the run")
        end)
    end
end
finish()
