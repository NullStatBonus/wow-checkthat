local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc.." specific and random scenario catalogs keep independent orders", function()
        W.ok(9, function(ctx)
            local seen = W.watch("LFG_QUEUE_STATUS_UPDATE", "LFG_UPDATE")
            local state = { scenarioChoiceOrder = { 7, 6 }, randomScenarios = { 55, 44 }, bestScenarioChoice = 44,
                dungeons = { [7] = {}, [6] = {}, [55] = { name = "A" },
                    [44] = { name = "B", typeID = 6, subtypeID = 4, minLevel = 10, maxLevel = 20 } } }
            ctx.character({ lfg = state })
            state.randomScenarios[2] = 7
            local out = { stale = true }
            T.eq(GetScenariosChoiceOrder(out), out)
            T.same(out, { 7, 6 })
            out[1] = 99
            T.same(GetScenariosChoiceOrder(), { 7, 6 })
            T.eq(GetNumRandomScenarios(), 2)
            T.eq(GetRandomScenarioBestChoice(), 44)
            T.same({ GetRandomScenarioInfo(2) }, { 44, "B", 6, 4, 10, 20 })
            T.eq(GetRandomScenarioInfo(44), nil)
            ctx.character({ lfg = { scenarioChoiceOrder = {}, randomScenarios = {} } })
            T.same(GetScenariosChoiceOrder(out), {})
            T.eq(GetNumRandomScenarios(), 0)
            T.eq(GetRandomScenarioBestChoice(), nil)
            T.same(GetLFGQueuedList(1), {})
            T.same(seen, {})
        end, toc)
    end)

    test(toc.." flex catalog size is independent of eligibility and raid finder choice", function()
        W.ok(9, function(ctx)
            local fixture = { flexRaids = { 3, 4 }, raids = { 5 }, dungeons = { [3] = {}, [4] = {}, [5] = {} } }
            ctx.character({ lfg = fixture })
            T.eq(GetNumFlexRaidDungeons(), 2)
            T.eq(GetNumRFDungeons(), 1)
            T.eq(GetBestFlexRaidChoice(), nil)
            fixture.bestFlexRaidChoice = 3
            ctx.character({ lfg = fixture })
            T.eq(GetBestFlexRaidChoice(), 3)
            T.eq(GetNumFlexRaidDungeons(), 2)
            T.same(GetLFGQueuedList(1), {})
        end, toc)
    end)

    test(toc.." bad catalog references preserve the previous choices", function()
        W.ok(9, function(ctx)
            ctx.character({ lfg = { dungeons = { [5] = {} }, flexRaids = { 5 }, bestFlexRaidChoice = 5 } })
            for _, invalid in ipairs({
                { flexRaids = { 7 } }, { scenarioChoiceOrder = { [3] = 5 } }, { randomScenarios = { "5" } },
                { bestFlexRaidChoice = 5 }, { randomScenarios = { 5 }, bestScenarioChoice = 6 },
            }) do
                invalid.dungeons = { [5] = {}, [6] = {} }
                T.raises(function() ctx.character({ lfg = invalid }) end, "lfg.")
            end
            T.eq(GetBestFlexRaidChoice(), 5)
        end, toc)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test(client.." reports missing legacy catalogs without wiping caller data", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = H.clientSurface(client, "."), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local names = { "GetScenariosChoiceOrder", "GetNumRandomScenarios", "GetRandomScenarioBestChoice",
            "GetRandomScenarioInfo", "GetNumFlexRaidDungeons", "GetBestFlexRaidChoice" }
        local seen, out = {}, { 42 }
        st.onEmpty = function(name) seen[#seen + 1] = name end
        for _, name in ipairs(names) do
            T.eq(_G[name](name == "GetScenariosChoiceOrder" and out or 1), nil)
        end
        T.same(seen, names)
        T.same(out, { 42 })
    end)
end

W.finish()
