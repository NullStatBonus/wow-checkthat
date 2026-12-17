local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " W22 open map scale and frame fields", function()
        W.final(function(_, st)
            local map = WorldMapFrame
            map:Show()
            sample(st, "W22", function(scene)
                local row = scene.open
                T.eq(map:GetObjectType(), row.objType)
                T.eq(map.ScrollContainer ~= nil, row.hasScrollContainer)
                T.eq(map.questLogWidth, row.numbers.questLogWidth)
                T.eq(type(map.overlayFrames), type(row.overlayFrames) == "number" and "table" or row.overlayFrames)
                T.eq(select("#", map:GetCanvasScale()), row.canvasScale.n)
                local scale, expected = map:GetCanvasScale(), row.canvasScale.v[1]
                -- Forever captures differ by 6.09e-8. Bound relative error by float epsilon.
                if client[1] == "forever" then
                    T.ok(math.abs(scale - expected) <= expected * 2^-23, "canvas scale drift")
                else
                    T.eq(scale, expected)
                end
            end)
        end, client[2])
    end)
end
W.finish()
