local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local names = { "SetMoveEnabled", "SetTurnEnabled", "Stuck", "PortGraveyard" }

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client.." addon calls to secure-only actions fail clean checks outside combat", function()
        W.withState(9, function(ctx, st)
            ctx.assertClean({ allowTaint = true }) -- Separate startup taint tracked in #866.
            local before = W.J(UnitIsDeadOrGhost("player"), GetUnitSpeed("player"), GetRealZoneText())
            for i, name in ipairs(names) do
                T.eq(select("#", _G[name]()), 0)
                T.eq(st.blockedActions[i].action, name)
            end
            T.eq(#st.blockedActions, 4)
            T.eq(W.J(UnitIsDeadOrGhost("player"), GetUnitSpeed("player"), GetRealZoneText()), before)
            T.raises(function() ctx.assertClean({ allowTaint = true }) end, "4 blocked protected action(s), first: SetMoveEnabled")
        end, client)
    end)

    test(client.." simulated stock actions stay unresolved until the caller becomes insecure", function()
        W.withState(9, function(ctx, st)
            local defaults, original = {}, st.onDefault
            st.onDefault = function(name) defaults[#defaults + 1] = name end
            local call = assert(loadstring("local name = ...; _G[name]()", "@Interface/AddOns/Blizzard_Fixture/Protected.lua"))
            for _, name in ipairs(names) do call(name) end
            T.same(defaults, names)
            T.eq(#(st.blockedActions or {}), 0)
            forceinsecure()
            call("PortGraveyard")
            T.same(defaults, names)
            T.raises(ctx.assertClean, "blocked protected action(s), first: PortGraveyard")
            st.onDefault = original
        end, client)
    end)
end

test("a protected call during addon loading remains visible to the next clean check", function()
    local folder = W.tmpTree({
        ["Probe.toc"] = "## Interface: 11509\nProbe.lua\n",
        ["Probe.lua"] = "PortGraveyard()",
    })
    T.finally(function()
        os.remove(folder .. "/Probe.lua")
        os.remove(folder .. "/Probe.toc")
        os.remove(folder)
    end)
    W.withState(9, function(ctx)
        T.raises(ctx.assertClean, "1 blocked protected action(s), first: PortGraveyard")
    end, folder .. "/Probe.toc")
end)

W.finish()
