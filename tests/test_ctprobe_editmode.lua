local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true, level8 = true, level9 = true })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    local mode = CreateFrame("Frame")
    H.stub(_G, "EditModeManagerFrame", mode)
    mode:Hide()
    return st, ns.gaps, mode
end

test("I17 reads the player-opened timeline without adding, canceling or changing events", function()
    local st, G, mode = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    CTProbeDB.gapsScenes = true
    G.scenesOn()
    local legacy = 0
    G.idleStage = function() legacy = legacy + 1 end
    local count, reads, writes = 0, 0, 0
    H.stub(C_EncounterTimeline, "AddEditModeEvents", function() writes = writes + 1 end)
    H.stub(C_EncounterTimeline, "CancelEditModeEvents", function() writes = writes + 1 end)
    H.stub(C_EncounterTimeline, "GetEventList", function()
        count = count + 1
        return mode:IsShown() and { 1, 2, 3, 4, 5, 6 } or {}
    end)
    H.stub(C_EncounterTimeline, "GetEventInfo", function(id)
        reads = reads + 1
        return { id = id, source = 2, spellName = "PRIVATE", duration = 10, isApproximate = false, private = "PRIVATE" }
    end)
    H.stub(C_CVar, "GetCVar", function(name)
        T.ok(name == "combatWarningsEnabled" or name == "encounterTimelineEnabled")
        return "0"
    end)
    SlashCmdList.CTPROBE("gaps editmode")
    T.ok(G.batch)
    T.eq(G.db().I17, nil)
    st.advance(0.75)
    mode:Show()
    EventRegistry:TriggerEvent("EditMode.Enter")
    EventRegistry:TriggerEvent("EditMode.Enter")
    st.advance(0.75)
    EventRegistry:TriggerEvent("EditMode.Enter")
    st.advance(2)
    local row = G.db().I17.v
    T.eq(row.readOnly, true)
    T.same(row.closed, { list = { count = 0 }, events = {} })
    T.eq(row.open.list.count, 6)
    T.eq(row.open.cvars.encounterTimelineEnabled.v[1], "0")
    T.same(row.open.events[1], { id = 1, source = 2, duration = 10, isApproximate = false })
    T.eq(writes, 0)
    T.eq(reads, 6)
    T.eq(count, 2)
    T.eq(legacy, 0)
    T.eq(G.batch, nil)
end)

test("I17 stop, timeout and a premature close preserve the saved reading", function()
    local st, G, mode = session()
    G.put("I17", { closed = { old = true } })
    for _, cancel in ipairs({ "stop", "timeout", "close" }) do
        SlashCmdList.CTPROBE("gaps editmode")
        T.ok(G.batch)
        if cancel == "stop" then SlashCmdList.CTPROBE("gaps stop") end
        if cancel == "timeout" then st.advance(61) end
        mode:Show()
        EventRegistry:TriggerEvent("EditMode.Enter")
        mode:Hide()
        st.advance(1)
        T.same(G.db().I17.v, { closed = { old = true } })
        T.eq(G.batch, nil)
    end
end)

test("I17 rejects off-build, combat and unrelated timeline activity", function()
    local _, G = session()
    local build, combat, reads = "71309", false, 0
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", build, "", 16001 end)
    H.stub(_G, "InCombatLockdown", function() return combat end)
    H.stub(C_EncounterTimeline, "GetEventList", function() reads = reads + 1; return { 120 } end)
    H.stub(C_EncounterTimeline, "GetEventInfo", function() error("closed timeline must be empty") end)
    SlashCmdList.CTPROBE("gaps editmode")
    T.eq(reads, 0)
    build, combat = "71346", true
    SlashCmdList.CTPROBE("gaps editmode")
    T.eq(reads, 0)
    combat = false
    SlashCmdList.CTPROBE("gaps editmode")
    T.eq(reads, 1)
    T.eq(G.batch, nil)
    T.eq(G.db().I17, nil)
end)

finish()
