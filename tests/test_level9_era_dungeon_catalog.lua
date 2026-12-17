local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era explicit dungeon details share reward, encounter and pool IDs without queue access", function()
    W.ok(9, function(ctx)
        local events = W.watch("LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE")
        local row = {
            rewards = { items = { {}, { link = "item:9" } } },
            shortages = { {}, { items = { { link = "item:7" } } } },
            encounters = { { name = "First", texture = 11, killed = true }, { name = "Last" } },
            pool = { 42, 21 },
        }
        ctx.character({ lfg = { catalogDetails = true, random = { 80 }, bestChoice = 80,
            dungeons = { [80] = row, [42] = {}, [21] = {} } } })
        row.pool[1] = 99
        local id = GetLFGRandomDungeonInfo(1)
        T.eq(GetRandomDungeonBestChoice(), id)
        T.eq(GetNumDungeonForRandomSlot(id), 2)
        T.eq(GetDungeonForRandomSlot(id, 1), 42)
        T.eq(GetDungeonForRandomSlot(id, 2), 21)
        T.eq(GetDungeonForRandomSlot(id, 3), nil)
        T.eq(GetLFGDungeonRewardLink(id, 2), "item:9")
        T.eq(GetLFGDungeonShortageRewardLink(id, 2, 1), "item:7")
        T.eq(GetLFGDungeonShortageRewardLink(id, 1, 1), nil)
        T.same({ GetLFGDungeonNumEncounters(id) }, { 2, 1 })
        T.same({ GetLFGDungeonEncounterInfo(id, 1) }, { "First", 11, true })
        T.eq(select(3, GetLFGDungeonEncounterInfo(id, 2)), false)
        T.eq(GetLFGDungeonEncounterInfo(id, 3), nil)
        T.eq(GetLFGDungeonNumEncounters(99), nil)
        T.eq(C_LFGInfo.IsLFDEnabled(), false)
        T.eq(C_LFGInfo.IsLFREnabled(), false)
        T.same(GetLFGQueuedList(1), {})
        T.same(events, {})
    end, W.ERA)
end)

test("Era configured caps distinguish the currency quantity and the bar dungeon ID", function()
    W.ok(9, function(ctx)
        local cap = { currencyID = 7, currencyQuantity = 2, specificQuantity = 3, specificLimit = 9,
            overallQuantity = 6, overallLimit = 18, periodPurseQuantity = 0, periodPurseLimit = 0,
            purseQuantity = 5, purseLimit = 11, isWeekly = false }
        ctx.character({ lfg = { catalogDetails = true, dungeons = { [21] = { rewardCap = cap } } } })
        T.same({ GetLFGDungeonRewardCapBarInfo(21) }, { 7, 21, 3, 9, 6, 18, 0, 0, 5, 11 })
        T.same({ GetLFGDungeonRewardCapInfo(21) }, { 7, 2, 3, 9, 6, 18, 0, 0, 5, 11, false })
        T.eq(GetLFGDungeonRewardCapInfo(22), nil)
        ctx.character({ lfg = false })
        T.eq(GetLFGDungeonRewardCapBarInfo(21), nil)
    end, W.ERA)
end)

test("Era invalid catalog details cannot replace a valid snapshot", function()
    W.ok(9, function(ctx)
        ctx.character({ lfg = { catalogDetails = true, bestChoice = 11, dungeons = { [11] = {} } } })
        for _, row in ipairs({ { pool = { 22 } }, { encounters = { true } }, { encounters = { { killed = 1 } } },
            { shortages = { { items = { 1 } } } }, { rewards = { items = { { link = 1 } } } } }) do
            T.raises(function() ctx.character({ lfg = { catalogDetails = true, dungeons = { [11] = row } } }) end, "dungeon")
        end
        T.raises(function() ctx.character({ lfg = { catalogDetails = 1 } }) end, "catalogDetails")
        T.raises(function() ctx.character({ lfg = { catalogDetails = true, bestChoice = 33 } }) end, "bestChoice")
        T.eq(GetRandomDungeonBestChoice(), 11)
    end, W.ERA)
end)

test("Era catalog calls report unresolved names until explicitly enabled", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = H.clientSurface("era", "."), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("era") })
    local seen = {}
    st.onEmpty = function(name) seen[#seen + 1] = name end
    local fixture = { dungeons = { [11] = { pool = { 11 } } } }
    st.character.set({ lfg = fixture })
    T.eq(GetNumDungeonForRandomSlot(11), nil)
    fixture.catalogDetails = true
    st.character.set({ lfg = fixture })
    T.eq(GetNumDungeonForRandomSlot(11), 1)
    fixture.catalogDetails = false
    st.character.set({ lfg = fixture })
    T.eq(GetDungeonForRandomSlot(11, 1), nil)
    T.same(seen, { "GetNumDungeonForRandomSlot", "GetDungeonForRandomSlot" })
end)

W.finish()
