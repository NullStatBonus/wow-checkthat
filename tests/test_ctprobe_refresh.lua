local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, _, ns = CP.probe(H, T, { client = "forever", widgets = true, clock = { frameStep = 1/32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    ns.itemScope = { build = "1.60.1.71346", ranges = "1-16,31-31", count = 17 }
    return st, ns, ns.gaps
end

local function item(id)
    return "Item", "link", 1, 1, 0, "t", "s", 1, "", 134414, id, 1, 0, 0, 0, 0, false
end

test("item refresh reads only pinned IDs, pauses for combat and publishes atomically", function()
    local st, ns, G = session()
    local calls, combat = {}, false
    H.stub(_G, "InCombatLockdown", function() return combat end)
    H.stub(C_Item, "GetItemInfo", function(id) calls[#calls+1] = id; return item(id) end)
    CTProbeDB.harvest = { items = { [90] = "unrelated" } }
    SlashCmdList.CTPROBE("gaps items")
    T.eq(#calls, 8)
    SlashCmdList.CTPROBE("gaps")
    T.ok(CP.has("8 of 17 items checked"))
    T.eq(#calls, 8)
    T.eq(G.db().I6, nil)
    SlashCmdList.CTPROBE("gaps items")
    SlashCmdList.CTPROBE("collect")
    T.eq(CTProbeDB.collect, nil)
    combat = true
    st.advance(1)
    T.ok(CP.has("8 of 17 items checked. Paused for combat"))
    T.eq(#calls, 8)
    combat = false
    st.advance(3)
    T.eq(#calls, 17)
    T.eq(calls[17], 31)
    local row = G.db().I6.v
    T.eq(row.complete, true)
    T.eq(ns.unpackRow(row.items[31]).p, 31)
    T.eq(row.items[90], nil)
    T.eq(CTProbeDB.itemRefresh, nil)
    SlashCmdList.CTPROBE("gaps items")
    T.eq(#calls, 17)
end)

test("71427 uses reference IDs but never resumes a 71346 reading", function()
    local st, ns, G = session()
    local build, calls = "71346", 0
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", build, "", 16001 end)
    H.stub(C_Item, "GetItemInfo", function(id) calls = calls + 1; return item(id) end)
    SlashCmdList.CTPROBE("gaps items")
    SlashCmdList.CTPROBE("gaps stop")
    T.eq(calls, 8)
    build = "71427"
    SlashCmdList.CTPROBE("gaps items")
    st.advance(3)
    T.eq(calls, 25)
    T.ok(G.db().I6.v.complete)
    T.eq(ns.itemScope.build, "1.60.1.71346")
    build = "71346"
    T.eq(G.db().I6, nil)
end)

test("missing item answers stop the scan and resume only missing IDs", function()
    local st, ns, G = session()
    local ready, calls, requests = false, {}, 0
    H.stub(C_Item, "GetItemInfo", function(id)
        calls[id] = (calls[id] or 0) + 1
        if ready or id ~= 4 then return item(id) end
    end)
    H.stub(C_Item, "RequestLoadItemDataByID", function() requests = requests + 1 end)
    SlashCmdList.CTPROBE("gaps items")
    SlashCmdList.CTPROBE("gaps status")
    T.ok(CP.has("7 of 17 items checked. Waiting for item 4"))
    st.advance(12)
    T.eq(requests, 1)
    T.eq(G.db().I6, nil)
    T.ok(CTProbeDB.itemRefresh.items[3])
    T.ok((calls[4] or 0) <= 5)
    ready = true
    SlashCmdList.CTPROBE("gaps items")
    st.advance(5)
    T.eq(calls[3], 1)
    T.eq(ns.unpackRow(G.db().I6.v.items[4]).p, 4)
end)

test("refresh rejects other builds, malformed scopes and concurrent scans", function()
    local _, ns, G = session()
    local count = 0
    H.stub(C_Item, "GetItemInfo", function() count = count + 1 end)
    ns.itemScope.build = "older"
    SlashCmdList.CTPROBE("gaps items")
    T.ok(CP.has("different build"))
    ns.itemScope.build = G.build()
    CTProbeDB.collect = { running = true }
    SlashCmdList.CTPROBE("gaps items")
    CTProbeDB.collect = nil
    ns.harvestingItems = true
    SlashCmdList.CTPROBE("gaps items")
    ns.harvestingItems = nil
    ns.itemScope.ranges = "1-16,16-16"
    SlashCmdList.CTPROBE("gaps items")
    T.eq(count, 0)
    T.eq(CTProbeDB.itemRefresh, nil)
end)

test("manual S4 uses only the shallow reader and retains prior data on failure", function()
    local _, _, G = session()
    local value = { treeIDs = { 7 } }
    H.stub(G, "treeNodesOnly", function(done) done(value) end)
    SlashCmdList.CTPROBE("gaps nodes")
    T.eq(G.db().S4.v, value)
    H.stub(G, "treeNodesOnly", function(done) done(nil, "missing list") end)
    SlashCmdList.CTPROBE("gaps nodes")
    T.eq(G.db().S4.v, value)
    T.ok(CP.has("missing list"))
end)
test("resume uses only current scoped packed rows after a reload", function()
    local st, ns, G = session()
    CTProbeDB.itemRefresh = { build = G.build(), items = { [1] = '{"p":99}', [2] = false, [900] = '{"p":9}' } }
    H.stub(C_Item, "GetItemInfo", item)
    SlashCmdList.CTPROBE("gaps items")
    SlashCmdList.CTPROBE("gaps status")
    T.ok(CP.has("9 of 17 items checked"))
    st.advance(2)
    local rows = G.db().I6.v.items
    T.eq(ns.unpackRow(rows[1]).p, 99)
    T.eq(ns.unpackRow(rows[2]).p, 2)
    T.eq(rows[900], nil)
end)

test("a paused scan keeps completed rows and cancels outstanding timers", function()
    local st, _, G = session()
    local calls = 0
    H.stub(C_Item, "GetItemInfo", function(id) calls = calls + 1; return item(id) end)
    SlashCmdList.CTPROBE("gaps items")
    SlashCmdList.CTPROBE("gaps stop")
    T.ok(CP.has("8 of 17 items checked. Paused."))
    st.advance(1)
    T.eq(calls, 8)
    T.eq(G.db().I6, nil)
    SlashCmdList.CTPROBE("gaps items")
    st.advance(1)
    T.eq(calls, 17)
    T.eq(G.db().I6.v.complete, true)
end)

test("the full pinned item list completes without reads outside its scope", function()
    local st, _, ns = CP.probe(H, T, { client = "forever", widgets = true, clock = { frameStep = 1/32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    local seen, calls = {}, 0
    H.stub(C_Item, "GetItemInfo", function(id)
        calls = calls + 1
        seen[id] = true
        return item(id)
    end)
    SlashCmdList.CTPROBE("gaps items")
    st.advance(16)
    T.ok(CP.has("of 20294 items checked"), "progress without typing a command")
    st.advance(184)
    T.eq(calls, 20294)
    T.eq(ns.gaps.db().I6.v.complete, true)
    for first, last in ns.itemScope.ranges:gmatch("(%d+)%-(%d+)") do
        for id = tonumber(first), tonumber(last) do T.ok(seen[id]) end
    end
end)
finish()
