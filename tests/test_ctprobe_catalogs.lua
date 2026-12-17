local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, clock = { frameStep = 1/32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    fire("PLAYER_LOGIN")
    return st, ns.gaps
end

test("catalogs serialize current rules, console, map and atlas readers", function()
    local st, G = session()
    local calls = {}
    for id, reader in pairs(G.readers) do
        local fn = reader.fn
        if fn then reader.fn = function(...)
            calls[#calls+1] = id
            return fn(...)
        end end
    end
    SlashCmdList.CTPROBE("gaps catalogs")
    st.advance(18)
    T.same(calls, { "M4", "C3", "M3", "M17" })
    local db = G.db()
    T.ok(db.M4.v.preservesFalse)
    T.ok(db.C3.v.flags)
    T.ok(db.M3.v.byType)
    T.ok(db.M17.v.atlases)
    T.eq(CTProbeDB.inventory, nil)
    T.eq(CTProbeDB.collect, nil)
end)

test("catalog requests stop on cancellation without saving partial results", function()
    local st, G = session()
    G.put("M4", { preservesFalse = true })
    G.put("C3", { flags = {} })
    local calls = 0
    H.stub(C_Map, "CanSetUserWaypointOnMap", function(id)
        if id and id > 0 then calls = calls + 1 end
        return true
    end)
    SlashCmdList.CTPROBE("gaps catalogs")
    T.eq(calls, 20)
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(6)
    T.eq(calls, 20)
    T.eq(G.db().M3, nil)
    T.eq(G.db().M17, nil)
    SlashCmdList.CTPROBE("gaps catalogs")
    st.advance(8)
    T.ok(G.db().M3.v.yesIds)
end)

test("a stale catalog callback cannot publish to a new character or resume the batch", function()
    local st, G = session()
    local callback
    G.readers.M4.fn = function(done) callback = done end
    SlashCmdList.CTPROBE("gaps catalogs")
    T.ok(callback)
    H.stub(G, "charKey", function() return "MAGE-Gnome-33" end)
    callback({ rules = {} })
    st.advance(3)
    T.eq(G.db().M4, nil)
    T.eq(G.db().C3, nil)
    T.eq(G.batch, nil)
end)

test("bindings require a starter and pace the binding list independently", function()
    local st, G = session()
    local calls, level = 0, 10
    H.stub(_G, "UnitLevel", function() return level end)
    H.stub(_G, "GetNumBindings", function() return 45 end)
    H.stub(_G, "GetBinding", function(i)
        calls = calls + 1
        return "ACTIONBUTTON" .. i, "ACTIONBAR"
    end)
    SlashCmdList.CTPROBE("gaps bindings")
    T.eq(calls, 0)
    level = 1
    SlashCmdList.CTPROBE("gaps bindings")
    T.eq(calls, 20)
    st.advance(2)
    T.eq(#G.db().C5.v.rows, 45)
    T.eq(G.db().M4, nil)
end)
finish()
