local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J = W.J

W.both("model spell visual requests record the documented one-shot default", function()
    local first, second = CreateFrame("PlayerModel"), CreateFrame("DressUpModel")
    local n = select("#", first:ApplySpellVisualKit(123))
    second:ApplySpellVisualKit(456, true)
    local a, b = first.calls.ApplySpellVisualKit, second.calls.ApplySpellVisualKit
    return J(n, a.n, a[1], a[2], b.n, b[1], b[2])
end, "returned [0|2|123|false|2|456|true]")

W.finish()
