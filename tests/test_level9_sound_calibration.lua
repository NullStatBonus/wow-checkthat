local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local partialSample = W.calibration("tools/clients/measured-gaps.json")
local readers = W.probeReaders("System")

local function clientState(name)
    T.finally(H.snapshot())
    -- Resolve the probe's tick path against the shipped CheckThat media.
    return H.stubClient({ client = assert(H.clientSurface(name, ".")), addonsRoot = ".",
        widgets = true, gameData = true, level8 = true, level9 = true })
end

for _, client in ipairs(W.BOTH) do
    local name = client[1]
    test("level 9: replay " .. name .. " CTProbe sound file channels", function()
        local st = clientState(name)
        T.same(readers()("P7"), sample(st, "P7"), name .. " file channels")
    end)
    test("level 9: " .. name .. " sound kit replay differs on the immediate channel-less repeat", function()
        local st = clientState(name)
        local actual, captured = readers()("C8"), partialSample(st, "C8")
        -- CTProbe repeats the same kit immediately. Channel and repeat effects are unresolved.
        T.same(actual.kitNoChannel, { n = 2, v = { true, "number" } })
        T.same(captured.kitNoChannel, { n = 0, v = { "nil", "nil" } })
        actual.kitNoChannel, captured.kitNoChannel = nil, nil
        T.same(actual, captured, name .. " sound calls")
    end)
end
W.finish()
