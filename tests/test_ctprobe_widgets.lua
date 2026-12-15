local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, clock = { frameStep = 1 / 32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    fire("PLAYER_LOGIN")
    return st, ns.gaps
end

test("widget collection paces the approved readers and saves their real results", function()
    local st, G = session()
    local calls, times = {}, {}
    for id, reader in pairs(G.readers) do
        local original = reader.fn
        if original then
            reader.fn = function(...)
                calls[#calls + 1] = id
                times[#times + 1] = GetTime()
                return original(...)
            end
        end
    end
    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(0.75)
    T.same(calls, { "W7" })
    st.setCombat(true)
    st.advance(2)
    T.same(calls, { "W7" })
    st.setCombat(false)
    st.advance(12)
    T.same(calls, { "W7", "W11", "W10", "W9" })
    for i = 2, #times do T.ok(times[i] - times[i - 1] >= 1) end

    local db = G.db()
    T.eq(#db.W7.v.samples, 12)
    T.ok(db.W11.v.editBox and db.W11.v.buttonPanel)
    T.ok(db.W10.v.layouts)
    T.eq(db.W9.v.duration, 0.5)
    T.eq(db.W21, nil, "SOLO Settings reader stays separate")
    T.eq(CTProbeDB.collect, nil)
    T.eq(CTProbeDB.inventory, nil)
    T.ok(CP.has("widgets: readings saved"))

    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(12)
    T.eq(#calls, 4, "saved readings are skipped")
end)

test("stopping widget collection discards an in-flight reader's result", function()
    local st, G = session()
    for _, id in ipairs({ "W7", "W11", "W10" }) do G.put(id, { saved = true, layouts = { sample = true } }) end
    local started = false
    local original = G.readers.W9.fn
    G.readers.W9.fn = function(...)
        started = true
        return original(...)
    end
    SlashCmdList.CTPROBE("gaps widgets")
    T.ok(started)
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(12)
    T.eq(G.db().W9, nil)
    T.eq(G.db().W7.v.saved, true)
end)

test("W9 stops an animation when the loop callback never arrives", function()
    local st, G = session()
    local frame, group
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(...)
        local f = create(...)
        local createGroup = f.CreateAnimationGroup
        f.CreateAnimationGroup = function(self)
            frame, group = self, createGroup(self)
            local setScript = group.SetScript
            group.SetScript = function(g, event, fn)
                if event ~= "OnLoop" then setScript(g, event, fn) end
            end
            return group
        end
        return f
    end)
    local result
    G.readers.W9.fn(function(value) result = value end)
    st.advance(2)
    T.ok(group:IsPlaying())
    T.eq(result, nil)
    st.advance(5)
    T.eq(result.looping, "REPEAT")
    T.eq(group:IsPlaying(), false)
    T.eq(frame:IsShown(), false)
    for _, row in ipairs(result.events) do T.ok(row.ev ~= "OnStop") end
end)

test("empty layout snapshots stay open for retry", function()
    local st, G = session()
    G.put("W7", { saved = true })
    G.put("W11", { saved = true })
    G.readers.W10.fn = function(done) done({ layouts = {}, noLayouts = true }) end
    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(3)
    T.eq(G.db().W10, nil)
    T.eq(G.db().W9, nil)
end)
finish()
