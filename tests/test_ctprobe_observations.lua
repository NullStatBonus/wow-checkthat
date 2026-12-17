local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session(client, db)
    local _, fire = CP.probe(H, T, {client = client, widgets = true, db = db, noEvents = {PVP_MATCH_COMPLETE = true}})
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(...)
        local frame = create(...)
        frame.IsEventRegistered = function(self, event) return self.events[event] == true end
        return frame
    end)
    local era = client == "era"
    H.stub(_G, "GetBuildInfo", function()
        return era and "1.15.9" or "1.60.1", era and "71313" or "71427", "", era and 11509 or 16001
    end)
    H.stub(_G, "GetInstanceInfo", function() return "private", "none" end)
    H.stub(_G, "GetBattlegroundPoints", function() return 0, 0 end)
    H.stub(_G, "GetBattlefieldWinner", function() return nil end)
    H.stub(_G, "GetNumQuestChoices", function() return 1 end)
    H.stub(_G, "GetQuestItemInfo", function() return "name", 43, nil end)
    return SlashCmdList.CTPROBE, fire
end

for _, client in ipairs({"era", "forever"}) do
    test("workflow evidence shares the event window without overwriting its schema on " .. client, function()
        local key = client == "era" and "1.15.9.71313" or "1.60.1.71427"
        local cmd, fire = session(client)
        fire("QUEST_COMPLETE")
        cmd("evidence")
        T.eq(CTProbeDB.observations, nil)
        cmd("evidence on")
        T.ok(CP.has("evidence: on"))
        local window = CTProbeDB.observations[key]
        T.same(window.samples.scoreIdle.horde, {n=2,0,0})
        T.eq(window.registered.PVP_MATCH_COMPLETE, false)
        cmd("evidence on")
        fire("QUEST_COMPLETE")
        fire("TRADE_SHOW", "private")
        local event = client == "era" and "ACCOUNT_MONEY" or "PLAYERBANKBAGSLOTS_CHANGED"
        fire(event)
        local passive = CTProbeDB.eventTypeSessions[key]
        T.eq(passive.samples[event]["0:"], 1)
        T.eq(passive.registered.QUEST_COMPLETE, nil)
        T.same(window.samples.questChoice, {count=1, signature="3:string,number,nil"})
        T.eq(window.samples.TRADE_SHOW and window.samples.TRADE_SHOW.signature, client == "forever" and "1:string" or nil)
        cmd("evidence off")
        T.ok(CP.has("evidence: off"))
        fire(event)
        fire("QUEST_COMPLETE")
        T.eq(passive.samples[event]["0:"], 1)
        T.eq(window.seen.QUEST_COMPLETE, 1)
        T.ok(not CP.has("private"))
        local _, again = session(client, CTProbeDB)
        again("QUEST_COMPLETE")
        T.eq(window.seen.QUEST_COMPLETE, 1)
        T.eq(CTProbeDB.observations[key], window)
    end)
end

test("workflow evidence skips combat and bounds retry attempts without losing a positive sample", function()
    local cmd, fire = session("era")
    local combat, calls = true, 0
    H.stub(_G, "InCombatLockdown", function() return combat end)
    H.stub(_G, "GetNumQuestChoices", function() calls = calls + 1; return calls == 2 and 3 or 0 end)
    cmd("evidence on")
    T.eq(CTProbeDB.observations, nil)
    combat = false
    cmd("evidence on")
    combat = true
    fire("QUEST_COMPLETE")
    T.eq(calls, 0)
    combat = false
    for _ = 1, 50 do fire("QUEST_COMPLETE") end
    T.ok(calls > 1 and calls <= 8)
    local w = CTProbeDB.observations["1.15.9.71313"]
    T.eq(w.samples.questChoice.count, 3)
    T.ok(w.skipped > 0)
    cmd("eventtypes off")
    cmd("evidence")
    T.ok(CP.has("evidence: off"))
end)

test("a malformed prior window cannot be overwritten or arm a listener", function()
    local db = {observations = "older data"}
    local cmd = session("era", db)
    cmd("evidence on")
    T.eq(db.observations, "older data")
    T.eq(db.eventTypeSessions, nil)
end)
finish()
