local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I18 breath start, slot info and progress are independent", function()
        W.final(function(ctx, st)
            local row = sample(st, "I18").BREATH
            local args, info = row.args, row.info[2].v
            local read, seen = readers(), {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("MIRROR_TIMER_START")
            f:SetScript("OnEvent", function(_, event, ...)
                T.eq(select("#", ...), 6)
                local timer, data = read("I18", event, ...)
                T.eq(timer, "BREATH")
                seen[#seen + 1] = data
            end)
            local timer = { timer = "BREATH", initial = info[2], maxvalue = info[3], scale = info[4],
                value = row.progress.v[1], startValue = args[2], startScale = args[4], label = "Breath" }
            ctx.character({ mirror = { timer } })
            ctx.character({ mirror = { timer } })
            T.same(seen, { row })
            timer.startValue, timer.startScale = "bad", 0
            T.raises(function() ctx.character({ mirror = { timer } }) end, "startValue")
            timer.startValue, timer.startScale = 0, math.huge
            T.raises(function() ctx.character({ mirror = { timer } }) end, "startScale")
            T.eq(GetMirrorTimerProgress("BREATH"), row.progress.v[1])
        end, toc)
    end)
end
W.finish()
