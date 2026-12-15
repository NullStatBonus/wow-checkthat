local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- CTProbe v14 W3 (tools/ctprobe/gaps.json): After in After advanced from frame 1 to 2
-- on both clients. Forever's After in OnUpdate advanced from frame 0 to 1.
-- Compare the callbacks' frame distance, independent of when the initial timer was armed.
local function timerFrameDistance(ctx, schedule)
    local frame = 0
    local ticker = CreateFrame("Frame")
    ticker:SetScript("OnUpdate", function() frame = frame + 1 end)
    local distance
    schedule(function()
        local first = frame
        C_Timer.After(0, function() distance = frame - first end)
    end)
    ctx.advance(3 * H.FRAME_STEP)
    return distance
end

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " CTProbe W3 After inside After waits one frame", function()
        W.final(function(ctx)
            T.eq(timerFrameDistance(ctx, function(callback) C_Timer.After(0, callback) end), 1)
        end, client[2])
    end)
end

test("Forever CTProbe W3 After inside OnUpdate waits one frame", function()
    W.final(function(ctx)
        T.eq(timerFrameDistance(ctx, function(callback)
            local once = CreateFrame("Frame")
            once:SetScript("OnUpdate", function(self)
                self:SetScript("OnUpdate", nil)
                callback()
            end)
        end), 1)
    end, W.FOREVER)
end)

finish()
