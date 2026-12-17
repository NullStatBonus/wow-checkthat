local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session(db, loads, counter, enabled)
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, db = db,
        clock = { frameStep = 1/32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    H.stub(_G, "CTProbeGameTypes", { forever = true })
    H.stub(_G, "CTProbeDirectives", { game = true })
    H.stub(_G, "CTProbeDepA", {})
    H.stub(_G, "CTProbeDepB", {})
    H.stub(_G, "CTProbeDepADB", { counter = counter })
    H.stub(_G, "CTProbeQuirks", { real = true })
    H.stub(_G, "CTProbeLoD", nil)
    H.stub(_G, "CTProbeLoDDB", { loads = loads })
    H.stub(_G, "C_AddOns", {
        DoesAddOnExist = function(name)
            return name ~= "CTProbeLoD" or enabled ~= false
        end,
        IsAddOnLoadOnDemand = function(name) return name == "CTProbeLoD" end,
        IsAddOnLoaded = function(name) return name ~= "CTProbeLoD" or CTProbeLoD ~= nil end,
        LoadAddOn = function(name)
            T.eq(name, "CTProbeLoD")
            T.eq(CTProbeLoD, nil)
            CTProbeLoDDB.loads = CTProbeLoDDB.loads + 1
            CTProbeLoD = { order = { "file", "ADDON_LOADED" } }
            return true
        end,
    })
    fire("PLAYER_LOGIN")
    return st, ns.gaps
end

test("companions save startup readings then explicitly collect dependency and LoD after reload", function()
    local st, G = session(nil, 0, 1)
    local h4Calls = 0
    G.readers.H4.fn = function() h4Calls = h4Calls + 1 end
    SlashCmdList.CTPROBE("gaps companions")
    T.eq(CTProbeLoDDB.loads, 1)
    T.ok(G.batch)
    T.eq(G.db().H5, nil)
    st.advance(2)
    T.eq(G.batch, nil)
    T.eq(h4Calls, 0)
    T.ok(CP.has("waiting for reload: H3 H5"))
    T.same(CTProbeDB.gapsStatus, { H1 = true, H2 = true, H7 = true })
    local db, first = CTProbeDB, G.db().H1
    st, G = session(db, 1, 2)
    T.eq(CTProbeLoDDB.loads, 1)
    CTProbeGameTypes.forever = false
    SlashCmdList.CTPROBE("gaps companions")
    st.advance(2)
    T.eq(G.db().H1, first)
    T.eq(G.db().H1.v.types.forever, true)
    T.eq(G.db().H3.v.depACounterNow, 2)
    T.eq(G.db().H5.v.counterNow, 2)
    T.eq(G.db().H5.v.loadedBefore.v[1], false)
    T.same(CTProbeDB.gapsStatus, { H1 = true, H2 = true, H3 = true, H5 = true, H7 = true })
    SlashCmdList.CTPROBE("gaps companions")
    T.eq(CTProbeLoDDB.loads, 2)
    T.ok(CP.has("companions: readings saved"))
end)

test("missing companions and combat block the focused load and leave gaps open", function()
    local st, G = session(nil, 0, 1, false)
    CTProbeDepB = nil
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(CP.has("CTProbeDepB CTProbeLoD"))
    T.eq(next(G.db()), nil)
    T.eq(CTProbeLoD, nil)
    st.setCombat(true)
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(CP.has("leave combat"))
    T.eq(G.batch, nil)
end)

test("failed, preloaded and stopped LoD attempts leave H5 open", function()
    local st, G = session(nil, 1, 2)
    local load = C_AddOns.LoadAddOn
    C_AddOns.LoadAddOn = function() return false, "DISABLED" end
    SlashCmdList.CTPROBE("gaps companions")
    st.advance(2)
    T.ok(CP.has("enable CTProbeLoD for this character"))
    T.ok(not CP.has("missing H5"))
    T.eq(G.batch, nil)
    T.eq(G.db().H5, nil)
    C_AddOns.LoadAddOn = load
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(G.batch)
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(2)
    T.eq(G.db().H5, nil)
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(CP.has("waiting for reload: H5"))
    T.eq(CTProbeLoDDB.loads, 2)
    T.eq(G.db().H5, nil)
end)

test("companions distinguish disabled and unknown failures without exposing loader text", function()
    local _, G = session(nil, 1, 2)
    C_AddOns.LoadAddOn = function() return nil, "private error detail" end
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(CP.has("CTProbeLoD did not load"))
    T.ok(not CP.has("private error detail"))
    T.ok(not CP.has("enable CTProbeLoD"))
    T.eq(G.batch, nil)
    C_AddOns.LoadAddOn = function() return nil, "DISABLED" end
    SlashCmdList.CTPROBE("gaps companions")
    T.ok(CP.has("enable CTProbeLoD for this character"))
    T.eq(G.db().H5, nil)
    T.eq(CTProbeLoDDB.loads, 1)
    T.eq(G.batch, nil)
end)

finish()
