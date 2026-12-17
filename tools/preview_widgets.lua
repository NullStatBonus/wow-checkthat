-- Replay only the trusted CTProbe code. Saved variables stay in the Python reader.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")
local models = {}
for _, client in ipairs({"era", "forever"}) do
    test(client .. " quick widgets", function()
        local st, fire, probe = CP.probe(H, T, { client = client, widgets = true, gameData = true,
            level8 = true, level9 = true, clock = { frameStep = 1 / 32 } })
        fire("PLAYER_LOGIN")
        fire("PLAYER_ENTERING_WORLD", true, false)
        SlashCmdList.CTPROBE("quick")
        models[client] = { build = st.surface.build, row = assert(CTProbeDB.quickWidgets[probe.gaps.build()]) }
    end)
end
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
print(assert(ns.Json.Encode(models)))
finish()
