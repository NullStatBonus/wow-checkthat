local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, loggedIn = false, clock = { frameStep = 1/32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    st.loggedIn = true
    fire("PLAYER_LOGIN")
    return st, ns.gaps, fire
end

local function instrument(G)
    local calls = {}
    local startup = G.readers.H12.fn()
    for id, reader in pairs(G.readers) do
        reader.fn = function()
            calls[#calls+1] = id
            return id == "H12" and startup or { ok = true }
        end
    end
    return calls
end

test("baseline reads only approved groups once a second and skips saved answers", function()
    local st, G = session()
    local calls = instrument(G)
    G.put("U3", { saved = 1 })
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(0.9)
    T.eq(#calls, 1)
    SlashCmdList.CTPROBE("collect")
    T.eq(CTProbeDB.collect, nil)
    st.setCombat(true)
    st.advance(3)
    T.eq(#calls, 1)
    st.setCombat(false)
    st.advance(30)
    T.same(calls, { "U7", "U11", "U13", "U14", "S6", "S8", "I15", "I16", "I19", "C4", "C6", "H6",
        "H9", "H12", "M1", "M5", "M6", "M8", "M11", "M12", "M13", "M15", "W1" })
    T.eq(G.db().U3.v.saved, 1)
    T.ok(CP.has("baseline: readings saved"))
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(30)
    T.eq(#calls, 23)
end)

test("baseline rejects post-login H12 snapshots and recovers an invalid saved reading", function()
    local st, G = session()
    local startup = G.readers.H12.fn
    instrument(G)
    local attempts, snapshot = 0, startup()
    snapshot.loggedIn = true
    G.readers.H12.fn = function()
        attempts = attempts + 1
        return snapshot
    end

    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(26)
    T.eq(G.db().H12, nil)
    T.ok(CP.has("baseline: missing H12"))

    G.put("H12", snapshot)
    snapshot = startup()
    snapshot.meta = {}
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(2)
    T.eq(attempts, 2)
    T.eq(G.db().H12.v.loggedIn, true)

    snapshot = startup()
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(2)
    T.eq(attempts, 3)
    T.same(G.db().H12.v, snapshot)

    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(2)
    T.eq(attempts, 3)
    T.same(G.db().H12.v, snapshot)
end)

test("starter rejects other builds and levels and stops before a changed character key", function()
    local st, G = session()
    local calls = instrument(G)
    local level = 2
    H.stub(_G, "UnitLevel", function() return level end)
    SlashCmdList.CTPROBE("gaps starter")
    T.eq(#calls, 0)
    level = 1
    SlashCmdList.CTPROBE("gaps starter")
    T.eq(#calls, 1)
    level = 2
    st.advance(10)
    T.eq(#calls, 1)
    level = 1
    SlashCmdList.CTPROBE("gaps starter")
    st.advance(10)
    T.same(calls, { "U2", "U4", "U12", "S2", "I12" })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71309", "", 16001 end)
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(3)
    T.eq(#calls, 5)
end)

test("errors, waits, asynchronous readers and manual stops never count as completed evidence", function()
    local st, G = session()
    local calls = instrument(G)
    G.readers.U3.fn = function() error("private text") end
    G.readers.U7.fn = function() return G.WAIT end
    G.readers.U11.kind = "async"
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(30)
    T.ok(CP.has("baseline: missing U3 U7 U11"))
    T.ok(not CP.has("private text"))
    T.eq(G.db().U3, nil)
    T.eq(G.db().U7, nil)
    T.eq(G.db().U11, nil)
    local n = #calls
    SlashCmdList.CTPROBE("gaps baseline")
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(30)
    T.eq(#calls, n)
    T.ok(CP.has("paused"))
end)

test("71427 character batch isolates stats, specialization and item flags", function()
    local st, G = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    SlashCmdList.CTPROBE("gaps character")
    st.advance(4)
    T.eq(#G.db().U1.v.stats, 5)
    T.ok(G.db().S3.v.specs)
    T.ok(G.db().I14.v.slots)
    T.eq(G.db().H10, nil)
    T.eq(G.db().H4, nil)
end)

test("Forever plan requires fresh yellow NPC and visible loaded Macros with the stock parent", function()
    local st, fire = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, loggedIn = false, clock = { frameStep = 1/32 } })
    local notify, facts, loaded, kind = nil, {}, false, 3
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    H.stub(_G, "CheckThat", {
        OnRun = function(addon, fn) T.eq(addon, "CTProbe"); notify = fn end,
        Report = function(addon, key, value)
            T.eq(addon, "CTProbe")
            facts[#facts+1] = key .. "=" .. value
            return true
        end,
    })
    st.loggedIn = true
    fire("PLAYER_LOGIN")
    T.ok(notify, "plan registration")
    for k, v in pairs({ UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false,
        UnitIsTapDenied = false, UnitCanAttack = false, UnitIsFriend = true }) do
        H.stub(_G, k, function() return v end)
    end
    H.stub(_G, "UnitReaction", function(unit) return unit == "target" and 4 or 5 end)
    H.stub(_G, "UnitSelectionType", function() return kind end)
    H.stub(_G, "UnitSelectionColor", function() return kind == 2 and 1 or 0, 1, 0, 1 end)
    H.stub(C_AddOns, "IsAddOnLoaded", function(name) T.eq(name, "Blizzard_MacroUI"); return loaded, loaded end)
    H.stub(C_AddOns, "LoadAddOn", function() error("unexpected load") end)
    H.stub(_G, "MacroFrame", CreateFrame("Frame", nil, UIParent))
    MacroFrame:Hide()
    local info = { plan = "Forever selection and Macros", runId = "one" }
    notify("start", { plan = "Other" })
    fire("PLAYER_TARGET_CHANGED")
    T.eq(#facts, 0)
    notify("start", info)
    fire("PLAYER_TARGET_CHANGED")
    T.same(facts, { "clientVersion=71427" })
    kind = 2
    fire("PLAYER_TARGET_CHANGED")
    fire("PLAYER_TARGET_CHANGED")
    T.same(facts, { "clientVersion=71427", "yellowNPC=1" })
    T.same(CTProbeDB.friendlySelection["1.60.1.71427"]["4-2"].targetReaction.v, { 4 })
    loaded = true
    st.advance(0.5)
    MacroFrame:SetParent(CreateFrame("Frame", nil, UIParent))
    MacroFrame:Show()
    st.advance(0.5)
    MacroFrame:SetParent(UIParent)
    loaded = false
    st.advance(0.5)
    T.eq(#facts, 2)
    loaded = true
    st.advance(0.5)
    T.eq(#facts, 2)
    fire("ADDON_LOADED", "Blizzard_MacroUI")
    st.advance(1)
    T.same(facts, { "clientVersion=71427", "yellowNPC=1", "macroPanel=1" })
    local firstMacros, firstYellow = CTProbeDB.foreverPlan.macros, CTProbeDB.foreverPlan.yellow
    notify("end", info)
    notify("start", info)
    T.ok(CTProbeDB.foreverPlan.macros.sawLoad)
    MacroFrame:Hide()
    st.advance(0.5)
    MacroFrame:Show()
    fire("PLAYER_TARGET_CHANGED")
    st.advance(0.5)
    T.eq(CTProbeDB.foreverPlan.macros, firstMacros)
    T.eq(CTProbeDB.foreverPlan.yellow, firstYellow)
    T.eq(#facts, 4)
    notify("end", info)
    fire("PLAYER_TARGET_CHANGED")
    st.advance(1)
    T.eq(#facts, 4)
end)

test("watch keeps both friendly NPC selection outcomes after the first U6 reading", function()
    local _, G, fire = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    local old = { reaction = { n = 1, v = { 5 } } }
    G.put("U6", old, "friendly")
    for k, v in pairs({ UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false,
        UnitIsTapDenied = false, UnitCanAttack = false, UnitIsFriend = true }) do
        H.stub(_G, k, function() return v end)
    end
    local reverse, kind, bad = 4, 2, true
    H.stub(_G, "UnitReaction", function(unit) return unit == "target" and reverse or 5 end)
    H.stub(_G, "UnitSelectionType", function() return kind end)
    H.stub(_G, "UnitSelectionColor", function() return bad and -1 or kind == 2 and 1 or 0, 1, 0, 1 end)
    SlashCmdList.CTPROBE("gaps watch")
    fire("PLAYER_TARGET_CHANGED")
    T.eq(CTProbeDB.friendlySelection, nil)
    bad = false
    fire("PLAYER_TARGET_CHANGED")
    local samples = assert(CTProbeDB.friendlySelection, "missing follow-up")["1.60.1.71427"]
    local yellow = samples["4-2"]
    T.same(yellow.targetReaction.v, { 4 })
    T.same(yellow.color.v, { 1, 1, 0, 1 })
    fire("PLAYER_TARGET_CHANGED")
    T.eq(samples["4-2"], yellow)
    reverse, kind = 5, 3
    fire("PLAYER_TARGET_CHANGED")
    T.same(samples["5-3"].color.v, { 0, 1, 0, 1 })
    reverse = 4
    fire("PLAYER_TARGET_CHANGED")
    T.same(samples["4-3"].selectionType.v, { 3 })
    T.eq(G.db().U6.v.friendly, old)
    T.eq(old.targetReaction, nil)
    SlashCmdList.CTPROBE("gaps play")
    reverse, kind = 5, 2
    fire("PLAYER_TARGET_CHANGED")
    T.eq(samples["5-2"], nil)
end)

test("71427 play listens only for the seven additional scenes and stops on mode change", function()
    local st, G = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    H.stub(_G, "UnitLevel", function() return 10 end)
    SlashCmdList.CTPROBE("gaps play")
    local seen = {}
    for _, readers in pairs(G.sceneEvents) do
        for _, r in ipairs(readers) do seen[r.id] = true end
    end
    T.same(seen, { U8=true, U10=true, I10=true, C7=true, W17=true, W18=true, W22=true })
    T.eq(G.sceneEvents.CHAT_MSG_WHISPER, nil)
    T.ok(G.sceneEvents.CHAT_MSG_CHANNEL)
    T.ok(G.hoverFrame:IsShown())
    G.onScene("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 133)
    T.ok(G.db().U8.v.succeeded)
    SlashCmdList.CTPROBE("gaps watch")
    T.eq(G.hoverFrame:IsShown(), false)
    T.eq(G.sceneEvents.UNIT_AURA, nil)
    T.eq(G.sceneEvents.CHAT_MSG_SAY, nil)
    SlashCmdList.CTPROBE("gaps play")
    T.ok(G.hoverFrame:IsShown())
    SlashCmdList.CTPROBE("gaps off")
    T.eq(G.hoverFrame:IsShown(), false)
    G.sceneRead("W18", "open", {})
    T.eq(G.db().W18, nil)
end)

local function logged(text)
    for _, line in ipairs(CTProbeDB.log) do
        if line:find(text, 1, true) then return true end
    end
end

local function selectionTarget()
    local _, G, fire = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    local t = { forward = 5, reverse = 4, kind = 3, red = 0 }
    for k, v in pairs({ UnitExists = true, UnitIsUnit = false, UnitIsDead = false,
        UnitIsTapDenied = false, UnitCanAttack = false, UnitIsFriend = true }) do
        H.stub(_G, k, function() return v end)
    end
    H.stub(_G, "UnitIsPlayer", function() return t.player or false end)
    H.stub(_G, "UnitReaction", function(unit) return unit == "target" and t.reverse or t.forward end)
    H.stub(_G, "UnitSelectionType", function() return t.kind end)
    H.stub(_G, "UnitSelectionColor", function(_, extended) return extended and t.red or 0, 1, 0, 1 end)
    return G, t, function() fire("PLAYER_TARGET_CHANGED") end
end

test("selection captures current and later NPCs by reaction alone and stops after both", function()
    local G, t, change = selectionTarget()
    local prior = { ["4-2"] = {} }
    CTProbeDB.friendlySelection = { [G.build()] = prior }
    change()
    T.eq(CTProbeDB.selectionCalibration, nil)
    SlashCmdList.CTPROBE("gaps selection")
    local pair = CTProbeDB.selectionCalibration[G.build()]
    T.same(pair["4"].selectionTypeExtended.v, { 3 })
    change()
    T.eq(pair.conflict, nil)
    SlashCmdList.CTPROBE("gaps off")
    t.reverse, t.kind = 5, 7
    change()
    T.eq(pair["5"], nil)
    SlashCmdList.CTPROBE("gaps selection")
    T.same(pair["5"].selectionType.v, { 7 })
    T.eq(G.watching, nil)
    T.ok(logged("selection: both") and logged("/reload"))
    t.kind = 2
    change()
    SlashCmdList.CTPROBE("gaps selection")
    T.eq(pair.conflict, nil)
    T.eq(G.db().U6, nil)
    T.same(prior, { ["4-2"] = {} })
end)

test("selection reports bad returns and flags conflicting repeats without replacing evidence", function()
    local G, t, change = selectionTarget()
    t.player = true
    SlashCmdList.CTPROBE("gaps selection")
    t.player, t.forward = false, 6
    change()
    t.forward, t.reverse = 5, 6
    change()
    t.reverse, t.kind = 4, nil
    change()
    T.ok(logged("selection: invalid"))
    t.kind = 3
    change()
    local pair = CTProbeDB.selectionCalibration[G.build()]
    T.eq(pair.conflict, nil)
    T.same(pair["4"].selectionType.v, { 3 })
    t.red = 1
    change()
    T.eq(pair.conflict, true)
    T.ok(logged("selection: conflict"))
    T.same(pair["4"].colorExtended.v, { 0, 1, 0, 1 })
    t.reverse = 5
    change()
    T.ok(pair["5"])
    T.eq(G.watching, nil)
end)

test("selection requires Forever 71427", function()
    local _, G = session()
    SlashCmdList.CTPROBE("gaps selection")
    T.ok(logged("selection requires Forever"))
    T.eq(G.watching, nil)
    T.eq(CTProbeDB.selectionCalibration, nil)
end)

test("refresh readiness separates character and node checks from the starter", function()
    local _, G = session()
    G.db()
    local main = { U1 = { v = { stats = {1} } }, S3 = { v = { specs = {1} } },
        S4 = { v = { treeIDs = {1} } }, U2 = { v = { defense = {1} } } }
    CTProbeDB.gaps[G.build()]["MAGE-Gnome-10"] = main
    for _, id in ipairs({ "U1", "S3", "S4" }) do T.ok(G.collected({ id = id, cat = "C" }), id) end
    T.eq(G.collected({ id = "U2", cat = "C" }), false)
    main.S3 = { err = "failed" }
    main.S4 = nil
    G.report()
    T.ok(logged("/ctp gaps character"))
    T.ok(logged("/ctp gaps nodes"))
    T.ok(logged("/ctp gaps starter"))
    T.ok(not logged("collect-fresh"))
end)

test("watch samples an already selected friendly NPC without fabricating a target change", function()
    local _, G, fire = session()
    for k, v in pairs({ UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false,
        UnitIsTapDenied = false, UnitCanAttack = false, UnitIsFriend = true }) do
        H.stub(_G, k, function() return v end)
    end
    local reverse = 5
    H.stub(_G, "UnitReaction", function(unit)
        if unit == "player" then return 5 end
        return reverse
    end)
    H.stub(_G, "UnitSelectionType", function() return 3 end)
    H.stub(_G, "UnitSelectionColor", function() return 0, 1, 0, 1 end)
    SlashCmdList.CTPROBE("gaps play")
    T.eq(CTProbeDB.friendlySelection, nil)
    SlashCmdList.CTPROBE("gaps watch")
    T.ok(logged("U6: friendly selection saved"))
    T.same(CTProbeDB.friendlySelection[G.build()]["5-3"].targetReaction.v, { 5 })
    T.eq(G.has("U6"), false)
    local variant, row = G.readers.U6.spec.read()
    T.eq(variant, "friendly", "direct calibration read")
    T.same(row.targetReaction.v, { 5 })
    T.eq(G.has("U6"), false)
    reverse = nil
    fire("PLAYER_TARGET_CHANGED")
    fire("PLAYER_TARGET_CHANGED")
    local _, count = table.concat(CTProbeDB.log, "\n"):gsub("U6: reverse reaction unavailable", "")
    T.eq(count, 1)
    T.eq(CTProbeDB.friendlySelection[G.build()]["5-3"].targetReaction.v[1], 5)
    reverse = 4
    SlashCmdList.CTPROBE("gaps watch")
    T.ok(CTProbeDB.friendlySelection[G.build()]["4-3"])
    H.stub(_G, "UnitIsPlayer", function() error("private target") end)
    fire("PLAYER_TARGET_CHANGED")
    T.ok(logged("U6: target classification failed"))
    G.readers.U6.spec.read = function() error("private target") end
    fire("PLAYER_TARGET_CHANGED")
    T.ok(logged("U6: target reader failed"))
    T.ok(not logged("private target"))
end)

test("chat diagnostics distinguish modes and rejected events without saving text", function()
    local st, G, fire = session()
    local hook
    H.stub(_G, "issecretvalue", function(v) return v == "HiddenBody" end)
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    SlashCmdList.CTPROBE("gaps watch")
    T.ok(logged("watch mode. C7 is off"))
    SlashCmdList.CTPROBE("gaps play")
    T.ok(logged("play mode"))
    fire("CHAT_MSG_SAY", "HiddenBody")
    hook(ChatFrame1, "HiddenBody")
    fire("CHAT_MSG_SYSTEM", "VisibleBody")
    st.advance(0.1)
    T.ok(logged("SAY event text unavailable"))
    T.ok(logged("SYSTEM event had no match and a line was unreadable"))
    fire("CHAT_MSG_CHANNEL", "VisibleBody")
    hook(ChatFrame1, "OtherBody")
    st.advance(0.1)
    T.ok(logged("CHANNEL event did not match"))
    fire("CHAT_MSG_YELL", "VisibleBody")
    for i = 1, 6 do hook(ChatFrame1, "VisibleBody") end
    st.advance(0.1)
    T.ok(logged("YELL event exceeded"))
    T.ok(not logged("HiddenBody") and not logged("VisibleBody") and not logged("OtherBody"))
    T.eq(G.has("C7"), false)
    fire("CHAT_MSG_SYSTEM", "VisibleBody")
    hook(ChatFrame1, "VisibleBody")
    st.advance(0.1)
    T.ok(G.has("C7", "SYSTEM"))
end)

test("play reports chat progress across profiles and pairs separate lines in one frame", function()
    local st, G, fire = session()
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    local hook
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    G.db()
    CTProbeDB.gaps[G.build()]["MAGE-Gnome-10"] = { C7 = { v = { CHANNEL = { shape = "a" }, YELL = { shape = "a" } } } }
    SlashCmdList.CTPROBE("gaps play")
    T.ok(logged("C7: waiting for SAY SYSTEM"))
    hook(ChatFrame1, "|cff66ccffCTProbe|r test")
    hook(ChatFrame1, "[Sender] says: Private")
    fire("CHAT_MSG_SAY", "Private")
    hook(ChatFrame1, "Earlier")
    fire("CHAT_MSG_SAY", "Earlier")
    fire("CHAT_MSG_SYSTEM", "Sender rolls 24 (1-100)")
    hook(ChatFrame1, "Sender rolls 24 (1-100)")
    st.advance(0.1)
    T.eq(G.db().C7.v.SAY.shape, "[a] a: a")
    T.eq(G.db().C7.v.SYSTEM.shape, "a a 9 (9-9)")
    T.ok(logged("C7: saved SAY"))
    T.ok(logged("C7: saved SYSTEM"))
    T.ok(logged("C7: complete"))
    T.ok(not logged("Private") and not logged("Sender"))
end)

test("play never assigns filtered chat or unrelated output to another event", function()
    local st, G, fire = session()
    local hook
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    SlashCmdList.CTPROBE("gaps play")
    for _, first in ipairs({ true, false }) do
        G.db().C7 = nil
        hook(ChatFrame1, "Addon diagnostic")
        fire("CHAT_MSG_SAY", "Filtered")
        if first then hook(ChatFrame1, "[Sender] yells: Visible") end
        fire("CHAT_MSG_YELL", "Visible")
        if not first then hook(ChatFrame1, "[Sender] yells: Visible") end
        st.advance(0.1)
        T.eq(G.has("C7", "SAY"), false)
        T.eq(G.db().C7.v.YELL.shape, "[a] a: a")
    end
    T.ok(not logged("Filtered") and not logged("Visible") and not logged("Sender"))
end)

test("play drops ambiguous, secret and previous-watch lines", function()
    local st, G, fire = session()
    local hook
    H.stub(_G, "issecretvalue", function(v) return v == "Restricted" end)
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    SlashCmdList.CTPROBE("gaps play")
    hook(ChatFrame1, "Restricted")
    fire("CHAT_MSG_SYSTEM", "Restricted")
    fire("CHAT_MSG_SAY", "Same")
    fire("CHAT_MSG_YELL", "Same")
    hook(ChatFrame1, "Same")
    st.advance(0.1)
    T.eq(G.has("C7"), false)
    T.ok(logged("SAY event had multiple possible matches"))
    hook(ChatFrame1, "Old")
    SlashCmdList.CTPROBE("gaps play")
    fire("CHAT_MSG_SYSTEM", "New")
    hook(ChatFrame1, "New")
    st.advance(0.1)
    T.ok(G.has("C7", "SYSTEM"))
    T.ok(not logged("Restricted"))
end)

test("play reports a missing chat line once without recording feedback as evidence", function()
    local st, G, fire = session()
    local hook
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    SlashCmdList.CTPROBE("gaps play")
    for i = 1, 2 do
        fire("CHAT_MSG_SYSTEM", "Private")
        hook(ChatFrame1, "|cff66ccffCTProbe|r feedback")
        st.advance(0.1)
    end
    local _, count = table.concat(CTProbeDB.log, "\n"):gsub("C7: SYSTEM event", "")
    T.eq(count, 1)
    T.eq(G.has("C7", "SYSTEM"), false)
    T.ok(not logged("Private"))
end)

test("play reports reader exceptions once without saving error text or blocking a retry", function()
    local st, G, fire = session()
    local hook
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if t == ChatFrame1 and name == "AddMessage" then hook = fn end
    end)
    SlashCmdList.CTPROBE("gaps play")
    local spec = G.readers.C7.spec
    local read = spec.read
    spec.read = function(_, body) error("private error " .. body) end
    for i = 1, 2 do fire("CHAT_MSG_SAY", "PrivateBody") end
    spec.read = read
    local _, count = table.concat(CTProbeDB.log, "\n"):gsub("C7: SAY event reader failed", "")
    T.eq(count, 1)
    T.ok(not logged("private error") and not logged("PrivateBody"))
    T.eq(G.has("C7"), false)
    fire("CHAT_MSG_SAY", "Retry")
    hook(ChatFrame1, "[Sender] says: Retry")
    st.advance(0.1)
    T.ok(G.has("C7", "SAY"))
end)

test("play reports failed chat setup and retries the hook on the next play command", function()
    local _, G = session()
    local tries = 0
    H.stub(_G, "hooksecurefunc", function(t, name)
        if t == ChatFrame1 and name == "AddMessage" then
            tries = tries + 1
            if tries == 1 then error("Private") end
        end
    end)
    SlashCmdList.CTPROBE("gaps play")
    T.ok(logged("C7: chat hook unavailable"))
    T.ok(not logged("Private"))
    SlashCmdList.CTPROBE("gaps play")
    T.eq(tries, 2)
    T.ok(logged("C7: waiting for"))
    T.eq(G.has("C7"), false)
end)

test("play reports a rejected public event without logging the registration error", function()
    session()
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(...)
        local f = create(...)
        local register = f.RegisterEvent
        f.RegisterEvent = function(self, event)
            if event == "CHAT_MSG_SAY" then error("Private") end
            return register(self, event)
        end
        return f
    end)
    SlashCmdList.CTPROBE("gaps play")
    T.ok(logged("C7: cannot register CHAT_MSG_SAY"))
    T.ok(not logged("Private"))
end)

test("play keeps the first two item moves while waiting for other scenes", function()
    local st, G = session()
    H.stub(_G, "GetCursorInfo", function() return nil end)
    SlashCmdList.CTPROBE("gaps play")
    local function move(slot)
        G.onScene("ITEM_LOCKED", 0, 7)
        G.onScene("ITEM_UNLOCKED", 0, slot)
        G.onScene("CURSOR_CHANGED", true)
        st.advance(6)
    end
    local gap = { id = "I10", cat = "B" }
    move(7)
    T.eq(G.collected(gap), false, "a single pickup leaves I10 pending")
    move(6)
    T.eq(G.collected(gap), true, "both moves saved")
    move(5)
    local item = G.db().I10.v
    T.eq(item.putdownSame, item.pickup1)
    T.eq(item.putdownEmpty, item.pickup2)
    T.eq(#item.pickup2, 3)
    T.eq(item.pickup3, nil)
end)

test("a same-slot unlock before the cursor clears ends the held pickup", function()
    local st, G = session()
    local cursor = "item"
    H.stub(_G, "GetCursorInfo", function() return cursor end)
    SlashCmdList.CTPROBE("gaps play")
    G.onScene("ITEM_LOCKED", 3, 5)
    st.advance(6)
    G.onScene("ITEM_UNLOCKED", 3, 5)
    cursor = nil
    G.onScene("CURSOR_CHANGED", true)
    st.advance(6)
    G.onScene("ITEM_LOCKED", 0, 5)
    G.onScene("ITEM_UNLOCKED", 5, 1)
    local item = G.db().I10.v
    T.ok(item.pickup2)
    T.eq(item.putdownSame, item.pickup1)
    T.eq(item.putdownEmpty, item.pickup2)
    T.eq(#item.pickup1, 3)
end)

test("H10 ignores missing or stale startup evidence before changing the error handler", function()
    local _, G = session()
    local calls = 0
    H.stub(_G, "seterrorhandler", function() calls = calls + 1 end)
    local run = { fileScope = { errorHandler = { fn = "function", ok = true, handler = "function" } } }
    H.stub(_G, "CTEarlyDB", { runs = { run } })
    for _, build in ipairs({ false, "1.60.1 71309 Oct 1 2026 16001", "1.60.1 713460 Oct 1 2026 16001" }) do
        run.build = build or nil
        T.eq(G.readers.H10.fn(), G.WAIT)
    end
    run.build = table.concat({ GetBuildInfo() }, " ")
    run.fileScope = nil
    T.eq(G.readers.H10.fn(), G.WAIT)
    T.eq(calls, 0)
    run.fileScope = { errorHandler = { fn = "function", ok = true, handler = "function" } }
    T.same(G.readers.H10.fn().early, run.fileScope.errorHandler)
    T.ok(calls > 0)
    calls = 0
    H.stub(_G, "geterrorhandler", function() return nil end)
    T.eq(G.readers.H10.fn(), G.WAIT)
    T.eq(calls, 0)
end)

test("watch distinguishes a quest window, a vendor with quests and a quest-only menu", function()
    local _, G = session()
    SlashCmdList.CTPROBE("gaps watch")
    G.onScene("QUEST_GREETING")
    G.onScene("QUEST_DETAIL")
    T.eq(G.db().I13, nil)
    T.ok(CP.has("I13: quest window"))
    local options = { { gossipOptionID = 12, icon = 132060 } }
    H.stub(C_GossipInfo, "GetOptions", function() return options end)
    H.stub(C_GossipInfo, "GetAvailableQuests", function() return { { questID = 1 } } end)
    H.stub(C_GossipInfo, "GetActiveQuests", function() return {} end)
    G.onScene("GOSSIP_SHOW")
    T.ok(CP.has("I13: quests with dialogue choices"))
    T.eq(G.db().I13.v.quests, nil)
    options = nil
    G.onScene("GOSSIP_SHOW")
    T.eq(G.db().I13.v.quests, nil)
    options = {}
    G.onScene("GOSSIP_SHOW")
    T.ok(CP.has("I13: quest-only menu saved"))
    T.eq(G.db().I13.v.quests.available.count, 1)
end)

test("watch listens for selected scenes only and leaves unrelated hooks inactive", function()
    local _, G = session()
    local extra = 0
    G.onScenes(function() extra = extra + 1 end)
    G.readers.U6.spec.read = function() return "player", { observed = true } end
    SlashCmdList.CTPROBE("gaps watch")
    T.eq(extra, 0)
    T.eq(G.sceneEvents.CHAT_MSG_SAY, nil)
    G.onScene("PLAYER_TARGET_CHANGED")
    T.ok(CTProbeDB.gapsStatus.U6_player)
    G.sceneRead("W17", "hover", { ok = true })
    T.eq(G.db().W17, nil)
    G.sceneRead("W6", "FriendsFrame", { ok = true })
    T.eq(G.db().W6, nil)
    G.sceneRead("W6", "ReputationFrame", { ok = true })
    T.ok(CTProbeDB.gapsStatus.W6_ReputationFrame)
    G.readers.U6.spec.read = function() error("failure") end
    G.onScene("PLAYER_TARGET_CHANGED")
    T.ok(G.db().U6.v.player)
    SlashCmdList.CTPROBE("gaps off")
    G.sceneRead("W6", "FriendsFrame", { ok = true })
    T.eq(G.db().W6.v.FriendsFrame, nil)
    SlashCmdList.CTPROBE("gaps on")
    T.eq(extra, 1)
    T.ok(G.sceneEvents.CHAT_MSG_SAY)
    SlashCmdList.CTPROBE("gaps watch")
    T.eq(G.sceneEvents.CHAT_MSG_SAY, nil)
end)
test("reviewed readers run on the real probe without a broad scan", function()
    local st, G = session()
    SlashCmdList.CTPROBE("gaps baseline")
    st.advance(26)
    local n = 0
    for _, row in pairs(G.db()) do T.ok(row.v); n = n + 1 end
    T.eq(n, 24, CTProbeDB.log[#CTProbeDB.log])
    H.stub(_G, "UnitLevel", function() return 1 end)
    SlashCmdList.CTPROBE("gaps starter")
    st.advance(6)
    T.ok(CP.has("starter: readings saved"), CTProbeDB.log[#CTProbeDB.log])
    T.eq(CTProbeDB.collect, nil)
    T.eq(CTProbeDB.inventory, nil)
end)
test("watch saves one complete loot window and ignores later closing events", function()
    local _, G = session()
    local count = 1
    H.stub(_G, "GetNumLootItems", function() return count end)
    SlashCmdList.CTPROBE("gaps watch")
    G.onScene("LOOT_CLOSED")
    G.onScene("LOOT_READY", false)
    G.onScene("LOOT_CLOSED")
    T.eq(G.db().I9, nil)
    G.onScene("LOOT_READY", false)
    G.onScene("LOOT_OPENED", false, false)
    SlashCmdList.CTPROBE("gaps off")
    SlashCmdList.CTPROBE("gaps watch")
    G.onScene("LOOT_CLOSED")
    T.eq(G.db().I9, nil, "a new watch cannot close an old window")
    local ready = { args = {false}, num = { n = 1, v = {1} } }
    local opened = { args = {false, false}, num = ready.num }
    G.put("I9", { ready = ready, opened = opened, order = {
        { event = "LOOT_READY", args = ready.args, numLoot = ready.num },
        { event = "LOOT_OPENED", args = {true, false}, numLoot = opened.num },
        { event = "LOOT_CLOSED" },
    } })
    local previous = G.db().I9.v
    G.onScene("LOOT_READY", false)
    G.onScene("LOOT_SLOT_CHANGED", 1)
    G.onScene("LOOT_OPENED", false, false)
    G.onScene("LOOT_CLOSED")
    T.eq(G.db().I9.v, previous)
    T.eq(previous.order[2].args[1], true, "malformed fresh sequence must not replace a prior row")

    G.onScene("LOOT_READY", false)
    G.onScene("LOOT_OPENED", false, false)
    count = 0
    G.onScene("LOOT_CLOSED")
    G.onScene("LOOT_CLOSED")
    local row = G.db().I9.v
    T.ok(row.ready and row.opened)
    T.eq(#row.order, 3)
    T.eq(row.order[1].event, "LOOT_READY")
    T.same(row.order[2].args, opened.args)
    T.eq(row.order[3].event, "LOOT_CLOSED")
    T.ok(CTProbeDB.gapsStatus.I9_order)

    count = 2
    G.onScene("LOOT_READY", true)
    G.onScene("LOOT_OPENED", true, false)
    G.onScene("LOOT_CLOSED")
    T.same(row.ready.num, ready.num, "a later valid window must preserve the saved sample")
    T.same(row.ready.args, ready.args)
end)

test("slots check only the first backpack slot for a Hearthstone and require an empty action", function()
    local st, G = session()
    local guidCalls, empty, item = 0, false, 2589
    H.stub(C_Container, "GetContainerItemID", function(bag, slot)
        T.eq(bag, 0); T.eq(slot, 1)
        return item
    end)
    H.stub(C_Container, "GetContainerNumSlots", function() return 16 end)
    H.stub(C_Item, "GetItemGUID", function() guidCalls = guidCalls + 1; return "Item-000-abcdef12" end)
    H.stub(C_Item, "GetItemIDByGUID", function(guid) if guid == "Item-000-abcdef12" then return 6948 end end)
    H.stub(_G, "HasAction", function() return not empty end)
    SlashCmdList.CTPROBE("gaps slots")
    st.advance(4)
    T.eq(guidCalls, 0)
    T.eq(G.db().U9, nil)
    T.eq(G.db().S1, nil)
    T.ok(G.db().S11)
    empty, item = true, 6948
    SlashCmdList.CTPROBE("gaps slots")
    st.advance(4)
    T.eq(guidCalls, 1)
    T.eq(G.db().U9.v.guid, nil)
    T.eq(G.db().U9.v.itemIDByGUID.v[1], 6948)
    T.ok(G.db().S1.v.actionNew)
end)

test("cache refresh retries an incomplete item event pair", function()
    local st, G, fire = session()
    local requests = 0
    H.stub(C_Item, "RequestLoadItemDataByID", function(id)
        requests = requests + 1
        fire("ITEM_DATA_LOAD_RESULT", id, false)
        if requests == 2 then fire("GET_ITEM_INFO_RECEIVED", id, false) end
    end)
    SlashCmdList.CTPROBE("gaps cache")
    st.advance(5)
    T.eq(requests, 1)
    T.eq(G.db().I4, nil)
    T.ok(CP.has("cache: missing I4"))
    SlashCmdList.CTPROBE("gaps cache")
    st.advance(6)
    T.eq(requests, 2)
    T.eq(#G.db().I4.v.events, 2)
end)

test("timing refresh records only the requested spell and quest responses", function()
    local st, G, fire = session()
    H.stub(C_Spell, "RequestLoadSpellData", function(id)
        fire("SPELL_DATA_LOAD_RESULT", 1459, true)
        fire("SPELL_DATA_LOAD_RESULT", id, true)
    end)
    H.stub(C_QuestLog, "RequestLoadQuestByID", function(id)
        fire("QUEST_DATA_LOAD_RESULT", 2, true)
        fire("QUEST_DATA_LOAD_RESULT", id, false)
    end)
    SlashCmdList.CTPROBE("gaps timing")
    st.advance(3.5)
    local events = G.db().M16.v.events
    T.eq(#events.SPELL_DATA_LOAD_RESULT, 1)
    T.same(events.SPELL_DATA_LOAD_RESULT[1].args, { 133, true })
    T.eq(#events.QUEST_DATA_LOAD_RESULT, 1)
    T.same(events.QUEST_DATA_LOAD_RESULT[1].args, { 1, false })
end)

test("link refresh requires level ten, paces requests and rejects partial answers", function()
    local st, G = session()
    local level, count, missing = 9, 0, true
    H.stub(_G, "UnitLevel", function() return level end)
    H.stub(C_Item, "RequestLoadItemDataByID", function() count = count + 1 end)
    H.stub(C_Item, "GetItemInfo", function(id)
        if not missing or id ~= 6948 then return "Item", "item:" .. id, 1 end
    end)
    SlashCmdList.CTPROBE("gaps links")
    T.eq(count, 0)
    level = 10
    SlashCmdList.CTPROBE("gaps links")
    T.eq(count, 1)
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(1)
    T.eq(count, 1)
    SlashCmdList.CTPROBE("gaps links")
    st.advance(4)
    T.eq(count, 19)
    T.eq(G.db().I20, nil)
    missing = false
    SlashCmdList.CTPROBE("gaps links")
    st.advance(4)
    T.eq(#G.db().I20.v.samples, 18)
end)

test("isolated settings, audio and popup commands reach only the selected reader", function()
    local st, G = session()
    local calls = {}
    for id, reader in pairs(G.readers) do
        local fn = reader.fn
        if fn then reader.fn = function(...)
            calls[#calls+1] = id
            return fn(...)
        end end
    end
    for _, id in ipairs({ "W21", "P7", "W16" }) do
        SlashCmdList.CTPROBE("gaps read " .. id)
        st.advance(1)
        T.ok(G.db()[id] and G.db()[id].v, id)
    end
    T.same(calls, { "W21", "P7", "W16" })
    T.eq(StaticPopupDialogs.CTPROBE_W16, nil)
end)

test("helper refresh records a handled fault without testing invalid securecall targets", function()
    local st, G = session()
    local saved = geterrorhandler()
    SlashCmdList.CTPROBE("gaps helpers")
    st.advance(2)
    T.eq(geterrorhandler(), saved)
    T.ok(G.db().M7)
    local result = G.db().M7.v
    T.ok(result.secureCallFunctionError.ok)
    T.eq(result.securecallNil, nil)
    T.eq(result.securecallNumber, nil)
    T.eq(result.securecallMissingName, nil)
    G.db().M7 = nil
    H.stub(_G, "seterrorhandler", function() end)
    SlashCmdList.CTPROBE("gaps helpers")
    st.advance(2)
    T.eq(G.db().M7, nil)
end)
finish()
