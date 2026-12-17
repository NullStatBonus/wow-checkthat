local ns, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")
local dir = "tools/ctprobe/"
local function authorFiles()
    return { dir .. "CTProbe/Recorder.lua", dir .. "CTProbe/FreezeWrites.lua", dir .. "author/CTProbe/CTProbe.lua" }
end

CP.files = authorFiles
for _, client in ipairs({"era", "forever"}) do
    test("the author probe waits for a command and leaves research data alone on " .. client, function()
        local old = { collect = { running = true }, measure = { items = { ["123"] = true } }, armed = true }
        local st, fire = CP.probe(H, T, { client = client, db = old, clock = { frameStep = 1 / 32 }, widgets = true, level9 = true, gameData = true })
        fire("PLAYER_LOGIN")
        for _, cmd in ipairs({"collect", "inventory", "evidence on", "gaps", "tablecheck", "clear"}) do
            SlashCmdList.CTPROBE(cmd)
        end
        st.advance(0.1)
        T.same(CTProbeDB, { collect = { running = true }, measure = { items = { ["123"] = true } } })
        SlashCmdList.CTPROBE("record GetLocale()")
        T.ok(CTProbeDB.fixtures["GetLocale()"].picked)
        SlashCmdList.CTPROBE("record arm merchant")
        T.ok(CTProbeDB.armed)
        SlashCmdList.CTPROBE("behavior")
        st.advance(0.1)
        local m = CTProbeDB.measure
        T.ok(m.behavior.complete)
        T.ok(m.timers.afterInAfter and m.timers.afterInOnUpdate)
        T.ok(m.items["123"])
        T.ok(CTProbeDB.collect.running)
        T.eq(CTProbeDB.log, nil)
    end)
end

finish()
