local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " legacy talent requests keep ID order and leave learned ranks to the next snapshot", function()
        W.withState(9, function(ctx)
            local fixture = { tabs = { { talents = { { id = 11, rank = 1 }, { id = 22 }, { id = 33 } } } },
                unspent = 2, legacyActions = { learnResult = false } }
            ctx.character({ talents = fixture })
            local events = W.watch("PLAYER_TALENT_UPDATE", "CURSOR_CHANGED")
            T.eq(select("#", PickupTalent(11)), 0)
            T.eq(select("#", RemoveTalent(11)), 0)
            T.eq(LearnTalents(33, 22), false)
            T.same(ctx.character().talents.legacyActions.requests, {
                { "PickupTalent", 11 }, { "RemoveTalent", 11 }, { "LearnTalents", 33, 22 } })
            T.eq(fixture.legacyActions.requests, nil)
            T.same(events, {})
            fixture.legacyActions.learnResult = true
            ctx.character({ talents = fixture })
            events = W.watch("PLAYER_TALENT_UPDATE", "CURSOR_CHANGED")
            T.eq(LearnTalents(22, 33), true)
            T.eq(ctx.character().talents.unspent, 2)
            T.eq(ctx.character().talents.tabs[1].talents[1].rank, 1)
            T.same(ctx.character().talents.legacyActions.requests, { { "LearnTalents", 22, 33 } })
            T.same(events, {})
        end, client)
    end)

    test(client .. " missing or malformed legacy talent calls stay unresolved", function()
        W.withState(9, function(ctx, st)
            local seen, original = {}, st.onEmpty
            st.onEmpty = function(name) seen[#seen + 1] = name end
            PickupTalent(10)
            RemoveTalent(10)
            LearnTalents(10)
            ctx.character({ talents = { legacyActions = { learnResult = true } } })
            LearnTalents(10, nil, 12)
            LearnTalents()
            PickupTalent(1, 2)
            RemoveTalent(0)
            st.onEmpty = original
            T.same(seen, { "PickupTalent", "RemoveTalent", "LearnTalents", "LearnTalents", "LearnTalents",
                "PickupTalent", "RemoveTalent" })
            T.eq(ctx.character().talents.legacyActions.requests, nil)
            T.raises(function() ctx.character({ talents = { legacyActions = { learnResult = 1 } } }) end, "legacyActions")
        end, client)
    end)
end

test("Forever legacy PvP removal records one previously selected ID", function()
    W.withState(9, function(ctx, st)
        ctx.character({ talents = { legacyActions = {}, unspentPvp = 2 } })
        RemovePvpTalent(0)
        RemovePvpTalent(23, 24)
        RemovePvpTalent(42)
        T.same(ctx.character().talents.legacyActions.requests, { { "RemovePvpTalent", 42 } })
        T.eq(ctx.character().talents.unspentPvp, 2)
        T.eq(st.character.forReload().talents.legacyActions.requests, nil)
    end, W.FOREVER)
    W.withState(9, function() T.eq(RemovePvpTalent, nil) end, W.ERA)
end)

test("Forever legacy PvP batches record ordered IDs without selecting slots", function()
    W.withState(9, function(ctx, st)
        local missing, requests = {}, {}
        st.onEmpty = function(name) missing[#missing + 1] = name end
        st.onRequest = function(name) requests[#requests + 1] = name end
        LearnPvpTalents(33, 22)
        ctx.character({ talents = { legacyActions = { learnResult = true }, unspentPvp = 2 } })
        LearnPvpTalents()
        LearnPvpTalents(11, nil, 33)
        LearnPvpTalents(22, 0)
        T.eq(ctx.character().talents.legacyActions.requests, nil)
        local events = W.watch("PLAYER_PVP_TALENT_UPDATE", "PLAYER_TALENT_UPDATE")
        T.eq(select("#", LearnPvpTalents(33, 22)), 0)
        LearnPvpTalents(11)
        T.same(ctx.character().talents.legacyActions.requests,
            { { "LearnPvpTalents", 33, 22 }, { "LearnPvpTalents", 11 } })
        T.eq(ctx.character().talents.unspentPvp, 2)
        T.same(events, {})
        T.eq(st.character.forReload().talents.legacyActions.requests, nil)
        T.eq(#missing, 4)
        T.eq(requests[#requests], "LearnPvpTalents")
    end, W.FOREVER)
    W.withState(9, function() T.eq(LearnPvpTalents, nil) end, W.ERA)
end)

W.finish()
