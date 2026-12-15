local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era finder preferences round-trip independently of queue availability", function()
    W.ok(9, function(ctx)
        local events = W.watch("LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "LFG_UPDATE_RANDOM_INFO")
        local fixture = { dungeons = { [11] = { groupID = -7 }, [22] = { groupID = -7 }, [33] = { groupID = -9 } },
            choices = { [11] = true }, collapsed = { [-9] = true, [33] = true } }
        ctx.character({ lfg = fixture })
        local out = { stale = true }
        T.eq(GetLFDChoiceEnabledState(out), out)
        T.same(out, { [11] = true })
        out[11] = false
        T.eq(GetLFDChoiceEnabledState()[11], true)
        SetLFGHeaderCollapsed(-7, true)
        T.eq(GetLFDChoiceCollapseState(out), out)
        T.same(out, { [-9] = true, [33] = true, [-7] = true, [11] = true, [22] = true })
        SetLFGDungeonEnabled(22, true)
        SetLFGDungeonEnabled(11, false)
        SetLFGDungeonEnabled(99, true)
        SetLFGHeaderCollapsed(-7, false)
        T.same(GetLFDChoiceEnabledState(), { [11] = false, [22] = true })
        T.same(GetLFDChoiceCollapseState(), { [-9] = true, [33] = true, [-7] = false, [11] = false, [22] = false })
        T.same(fixture.choices, { [11] = true })
        T.same(fixture.collapsed, { [-9] = true, [33] = true })
        T.raises(function() ctx.character({ lfg = { choices = { [11] = "yes" } } }) end, "lfg.choices")
        T.raises(function() ctx.character({ lfg = { collapsed = true } }) end, "lfg.collapsed")
        T.eq(GetLFDChoiceEnabledState()[22], true)
        T.eq(C_LFGInfo.IsLFDEnabled(), false)
        T.eq(C_LFGInfo.IsLFREnabled(), false)
        T.same(GetLFGQueuedList(1), {})
        T.same(events, {})
    end, W.ERA)
end)

test("Era reports missing preferences instead of fabricating local choices", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = H.clientSurface("era", "."), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("era") })
    local calls = {}
    st.onEmpty = function(name) calls[#calls + 1] = name end
    st.onDefault = st.onEmpty
    st.character.set({ lfg = { dungeons = { [11] = { groupID = -7 } } } })
    SetLFGDungeonEnabled(11, true)
    SetLFGHeaderCollapsed(-7, true)
    local out = { stale = true }
    T.eq(GetLFDChoiceEnabledState(out), nil)
    T.eq(GetLFDChoiceCollapseState(out), nil)
    T.same(out, { stale = true })
    T.same(calls, { "SetLFGDungeonEnabled", "SetLFGHeaderCollapsed", "GetLFDChoiceEnabledState", "GetLFDChoiceCollapseState" })
end)

W.finish()
