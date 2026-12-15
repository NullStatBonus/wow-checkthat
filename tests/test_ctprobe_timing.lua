local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")
local ids = { "M16", "T1", "T4", "P9" }

local function session(client, build, interface)
    local st, fire, ns = CP.probe(H, T, { client = client or "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, clock = { frameStep = 1 / 32 }, noEvents = { NOT_AN_EVENT = true } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", build or "71346", "", interface or 16001 end)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    return st, ns.gaps, fire
end

local function instrument(G)
    local calls, complete = {}, {}
    for _, id in ipairs(ids) do
        H.stub(G.readers[id], "fn", function(done)
            calls[#calls + 1] = id
            complete[id] = done
        end)
    end
    return calls, complete
end

local function timing()
    SlashCmdList.CTPROBE("gaps timing")
end

test("timing waits for each callback and leaves a full second before the next reader", function()
    local st, G = session()
    local calls, complete = instrument(G)
    timing()
    T.same(calls, { "M16" })
    SlashCmdList.CTPROBE("collect")
    T.eq(CTProbeDB.collect, nil)

    for i, id in ipairs(ids) do
        st.advance(0.5)
        T.eq(#calls, i)
        T.eq(G.db()[id], nil)
        complete[id]({ sequence = i })
        T.eq(G.db()[id].v.sequence, i)
        st.advance(0.96875)
        T.eq(#calls, i)
        st.advance(0.0625)
    end
    T.same(calls, ids)
    T.ok(CP.has("timing: readings saved"))
    timing()
    st.advance(5)
    T.same(calls, ids)
end)

test("timing stops at a failed callback and ignores its duplicate", function()
    local st, G = session()
    local calls, complete = instrument(G)
    G.put("M16", { saved = true })
    timing()
    T.same(calls, { "T1" })
    complete.T1({ err = "private text" })
    complete.T1({ sequence = 2 })
    st.advance(10)
    T.same(calls, { "T1" })
    T.ok(G.db().M16.v.saved)
    T.ok(not G.db().T1 or G.db().T1.v == nil)
    T.ok(not CP.has("private text"))
end)

test("timing stop ignores a callback that is still pending", function()
    local st, G = session()
    local calls, complete = instrument(G)
    timing()
    T.same(calls, { "M16" })
    SlashCmdList.CTPROBE("gaps stop")
    timing()
    T.same(calls, { "M16" })
    complete.M16({ result = true })
    st.advance(10)
    T.same(calls, { "M16" })
    T.eq(G.db().M16, nil)
end)

test("timing does not restart after an unresponsive reader", function()
    local st, G = session()
    local calls, complete = instrument(G)
    timing()
    st.advance(60)
    T.same(calls, { "M16" })
    complete.M16({ result = true })
    timing()
    st.advance(5)
    T.same(calls, { "M16" })
    T.ok(not G.db().M16 or G.db().M16.v == nil)
end)

test("timing requires the reviewed build and interface", function()
    local _, G = session("forever", "71309")
    local calls = instrument(G)
    timing()
    T.same(calls, {})
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16002 end)
    timing()
    T.same(calls, {})
end)

test("timing writes request events, separate tooltip samples and a passive event window", function()
    local st, G, fire = session()
    st.fireEvent = fire
    st.character.set({ bags = { [0] = { slots = { 6948 } } },
        spellbook = { tabs = { { spells = { 133 } } } } })
    timing()
    T.eq(G.db().M16, nil)
    st.advance(2.9375)
    T.eq(G.db().M16, nil)
    st.advance(0.0625)
    local row = G.db().M16.v
    T.same(row.events.SPELL_DATA_LOAD_RESULT[1].args, { 133, true })
    T.same(row.events.QUEST_DATA_LOAD_RESULT[1].args, { 1, true })

    st.advance(3)
    local tooltip = G.db().T1.v
    T.eq(tooltip.ownedAnchor.v[1], "ANCHOR_RIGHT")
    T.eq(tooltip.beforeFade.shown.v[1], true)
    T.eq(CTProbeGapTip:IsShown(), false)
    T.eq(G.db().T4, nil)
    st.advance(4)
    local refresh = G.db().T4.v
    T.eq(refresh.afterSet, 1)
    T.eq(refresh.afterRefresh, 2)
    T.ok(refresh.linesAfterSet > 0)
    T.eq(refresh.linesAfterRefresh, refresh.linesAfterSet)
    T.eq(CTProbeGapTip:IsShown(), false)
    T.eq(CTProbeGapTip:IsOwned(UIParent), false)

    st.advance(1)
    local listener = st.frames[#st.frames]
    T.ok(listener.events.UNIT_POWER_UPDATE)
    fire("UNIT_POWER_UPDATE", "player", "MANA")
    st.advance(9.9375)
    T.eq(G.db().P9, nil)
    st.advance(0.0625)
    local events = G.db().P9.v.events
    T.eq(events.UNIT_POWER_UPDATE.count, 1)
    T.eq(events.NOT_AN_EVENT.registered, false)
    T.eq(next(listener.events), nil)
    T.eq(CTProbeDB.collect, nil)
    T.eq(CTProbeDB.inventory, nil)
end)


test("cache command isolates failed item events from the two uncached tooltip calls", function()
    local st, G, fire = session()
    local requests = {}
    H.stub(C_Item, "RequestLoadItemDataByID", function(id)
        requests[#requests+1] = id
        C_Timer.After(0, function()
            fire("ITEM_DATA_LOAD_RESULT", id, false)
            fire("GET_ITEM_INFO_RECEIVED", id, false)
        end)
    end)
    SlashCmdList.CTPROBE("gaps cache")
    st.advance(3)
    T.same(requests, { 999999999 })
    T.eq(G.db().T2, nil)
    st.advance(4)
    local db = G.db()
    T.ok(db.I4.v.answers.nilId.info.err)
    T.eq(db.I4.v.events[1].event, "ITEM_DATA_LOAD_RESULT")
    T.eq(db.I4.v.events[2].event, "GET_ITEM_INFO_RECEIVED")
    T.ok(db.T2.v.uncachedLink.getItem)
    T.ok(db.T2.v.uncachedItemId.getItem)
    T.eq(db.T2.v.missingBag, nil)
    T.eq(db.T2.v.missingSpell, nil)
    T.eq(db.T2.v.emptyUnit, nil)
    T.eq(CTProbeGapTip:IsShown(), false)
end)
finish()
