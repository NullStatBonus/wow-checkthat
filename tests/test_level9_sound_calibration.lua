local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local partialSample = W.calibration("tools/clients/measured-gaps.json")
local readers = W.probeReaders("System")

local function clientState(name)
    T.finally(H.snapshot())
    -- Resolve the probe's tick path against the shipped CheckThat media.
    return H.stubClient({ client = assert(H.clientSurface(name, ".")), addonsRoot = ".",
        clock = { frameStep = 1 / 32 }, widgets = true, gameData = true, level8 = true, level9 = true })
end

for _, client in ipairs(W.BOTH) do
    local name = client[1]
    test("level 9: replay " .. name .. " CTProbe sound file channels", function()
        local st = clientState(name)
        T.same(readers()("P7"), sample(st, "P7"), name .. " file channels")
    end)
    test("level 9: " .. name .. " sound kit replay refuses the immediate repeat", function()
        local st = clientState(name)
        local actual
        readers()("C8", function(row) actual = row end)
        st.advance(5)
        local captured = partialSample(st, "C8")
        -- Older probes did not isolate same-channel repeats.
        if captured.controls then
            T.eq(captured.controls.interrupted, nil, "C8 needs both delayed pairs")
            for _, key in ipairs({ "default", "sfx" }) do
                local pair = captured.controls[key]
                T.ok(pair.elapsed >= 1.9, "C8 pair must follow a delay")
                actual.controls[key].elapsed = nil
                pair.elapsed = nil
            end
        else
            actual.controls = nil
        end
        T.same(captured.kitNoChannel, { n = 0, v = { "nil", "nil" } })
        T.same(actual, captured, name .. " sound calls")
    end)
    -- The session of #1086: the same kit twice, by seconds between the calls and by channel.
    test("level 9: " .. name .. " refuses a repeated checkbox sound for a moment on every channel", function()
        local st = clientState(name)
        local function second(from, to, wait)
            st.advance(2)
            T.eq(PlaySound(856, from), true)
            if wait > 0 then st.advance(wait) end
            return select("#", PlaySound(856, to))
        end
        for _, pair in ipairs({ {}, { "SFX", "SFX" }, { "Master", "Master" }, { "SFX" }, { nil, "SFX" }, { "SFX", "Master" } }) do
            T.eq(second(pair[1], pair[2], 0), 0)
        end
        T.eq(second("SFX", "SFX", 0.05), 0)
        for _, wait in ipairs({ 0.2, 0.5, 1 }) do T.eq(second("SFX", "SFX", wait), 2) end
    end)
end
W.finish()
