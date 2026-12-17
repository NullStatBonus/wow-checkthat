local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era captures chosen legacy search requests without enabling finder services", function()
    T.eq(W.final(function(ctx, st)
        local missed, chosen = {}, {}
        st.onDefault = function(name) missed[#missed+1] = name end
        st.onChosen = function(name) chosen[#chosen+1] = name end
        local events = W.watch("UPDATE_LFG_LIST", "LFG_UPDATE")
        local browse = { typeID = 2, dungeonID = 64 }
        ctx.character({ lfg = { legacySearch = { browse = browse } } })
        SearchLFGJoin(2, 64)
        T.eq(ctx.character().legacySearchRequests, nil)
        browse.traceRequests = true
        ctx.character({ lfg = { legacySearch = { browse = browse } } })
        SearchLFGJoin(2, 65)
        SearchLFGJoin(2, 64, nil)
        SearchLFGSort({})
        SearchLFGLeave(1)
        RefreshLFGList(nil)
        SetLFGComment(false)
        T.eq(ctx.character().legacySearchRequests, nil)
        T.same(missed, { "SearchLFGJoin", "SearchLFGJoin", "SearchLFGJoin", "SearchLFGSort",
            "SearchLFGLeave", "RefreshLFGList", "SetLFGComment" })
        local n = select("#", SearchLFGJoin(2, 64))
        SearchLFGSort("name")
        RefreshLFGList()
        SetLFGComment("Ready")
        SearchLFGLeave()
        T.same(chosen, { "SearchLFGJoin", "SearchLFGSort", "RefreshLFGList", "SetLFGComment", "SearchLFGLeave" })
        T.same(ctx.character().legacySearchRequests, { {"SearchLFGJoin", 2, 64}, {"SearchLFGSort", "name"},
            {"RefreshLFGList"}, {"SetLFGComment", "Ready"}, {"SearchLFGLeave"} })
        T.eq(SearchLFGGetJoinedID(), nil)
        T.same(events, {})
        T.eq(st.character.forReload().legacySearchRequests, nil)
        ctx.character({ reset = true })
        return W.J(n, ctx.character().legacySearchRequests == nil, C_LFGInfo.IsLFREnabled(), C_LFGInfo.IsLFDEnabled())
    end, W.ERA), "returned [0|true|false|false]")
end)

for _, toc in ipairs({W.ERA, W.FOREVER}) do
    test("legacy request tracing requires an Era boolean on " .. toc, function()
        T.eq(W.final(function(ctx)
            local browse = { typeID = 2, dungeonID = 64, traceRequests = toc == W.ERA and 1 or true }
            T.raises(function() ctx.character({lfg={legacySearch={browse=browse}}}) end, "traceRequests")
            return W.J(ctx.character().legacySearchRequests == nil)
        end, toc), "returned [true]")
    end)
end

W.finish()
