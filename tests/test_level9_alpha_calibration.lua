local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("UI")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " W1 alpha clamps and rounding", function()
        W.final(function(_, st)
            local actual, measured = readers()("W1"), sample(st, "W1")
            for _, kind in ipairs({ "frame", "texture", "fontString" }) do
                for i, row in ipairs(measured[kind]) do
                    if row.set == 0.5 then
                        -- Client reports a float. Require the exact byte step in the simulator.
                        local step = 128 / 255
                        T.ok(math.abs(row.got - step) <= 2 ^ -25)
                        row.got = step
                    end
                end
            end
            T.same(actual, measured)
        end, toc)
    end)
end
W.finish()
