local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J = W.J

test("Forever treasure picker cache flush is an explicit zero-argument notification", function()
    T.eq(W.ok(9, function(ctx)
        local received = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("TREASURE_PICKER_CACHE_FLUSH")
        frame:SetScript("OnEvent", function(_, _, ...)
            received[#received + 1] = select("#", ...)
        end)
        ctx.character({quests={treasurePickerCacheFlush=true}})
        ctx.character({quests={}})
        ctx.character({quests={treasurePickerCacheFlush=false}})
        ctx.character({quests={treasurePickerCacheFlush=true}})
        return J(#received, received[1], received[2])
    end, W.FOREVER), "returned [2|0|0]")
end)

W.finish()
