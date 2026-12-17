local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("AtlasNames", "System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " M17 recorded atlas lookups and invalid inputs", function()
        W.withRealData()
        W.final(function(ctx, st)
            ctx.state({ textures = { atlases = { ["ctprobe-no-such-atlas"] = false } } })
            local expected = sample(st, "M17")
            local actual = readers()("M17")
            T.same(actual, expected)
            T.eq(C_Texture.GetAtlasExists("CTPROBE-NO-SUCH-ATLAS"), false)
            for _, atlas in ipairs(C_Texture.GetAtlasElements()) do
                T.ok(atlas ~= "ctprobe-no-such-atlas")
            end
            for key in pairs(expected.atlases) do
                T.eq(C_Texture.GetAtlasInfo(key:lower()).elementName, key)
            end
        end, toc)
    end)
end
W.finish()
