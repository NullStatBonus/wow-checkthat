local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name = client[1]
    for _, gap in ipairs({
        { "H1", "CTProbeGameType" },
        { "H2", "CTProbeGameType" },
        { "H7", "CTProbeQuirks" },
    }) do
        local id, addon = gap[1], gap[2]
        test("level 9: " .. name .. " companion TOC matches " .. id, function()
            local toc = assert(H.pickToc("tools/ctprobe/" .. addon, addon, name))
            W.final(function(_, st)
                local actual = readers()(id)
                sample(st, id, function(expected)
                    T.same(actual, expected, name .. " " .. id)
                end)
            end, toc)
        end)
    end
end

W.finish()
