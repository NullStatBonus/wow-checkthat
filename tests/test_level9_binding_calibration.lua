local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function returns(...)
    return { n = select("#", ...), v = { ... } }
end

for _, client in ipairs(W.BOTH) do
    test("level 9 C6 " .. client[1] .. ": binding text and return count match the capture", function()
        W.final(function(_, st)
            local observed = sample(st, "C6")
            T.ok(next(observed), "C6 must contain binding text cases")
            local actual = {}
            for label in pairs(observed) do
                local key = label == "(empty)" and "" or label
                actual[label] = {
                    plain = returns(GetBindingText(key)),
                    prefix = returns(GetBindingText(key, "KEY_")),
                    abbreviated = returns(GetBindingText(key, "KEY_", true)),
                }
            end
            T.same(actual, observed)
        end, client[2])
    end)
end

W.finish()
