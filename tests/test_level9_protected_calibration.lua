local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function capture(...)
    return { n = select("#", ...), v = { ... } }
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " secure handler frame matches the W19 idle protection observation", function()
        local actual, expected
        W.final(function(_, st)
            expected = assert(sample(st, "W19").protected, "W19 missing IsProtected observation")
            local frame = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
            actual = capture(frame:IsProtected())
        end, toc)
        T.same(actual, expected)
    end)

    test(name .. " plain frame matches the W23 idle protection observations", function()
        local actual, expected
        W.final(function(_, st)
            local getters = sample(st, "W23").types.Frame.getters
            expected = {
                protected = assert(getters.IsProtected, "W23 missing IsProtected observation"),
                canChange = getters.CanChangeProtectedState,
            }
            local frame = CreateFrame("Frame", nil, UIParent)
            actual = { protected = { frame:IsProtected() }, canChange = frame:CanChangeProtectedState() }
        end, toc)
        T.eq(type(expected.canChange), "boolean", "W23 missing CanChangeProtectedState observation")
        T.same(actual, expected)
    end)
end

W.finish()
