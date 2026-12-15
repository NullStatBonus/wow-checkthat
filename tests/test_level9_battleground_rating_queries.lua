local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    test("Rated battleground metadata comes from an explicit fixture on " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        st.character.set({ pvp = {} })
        T.eq(GetRatedBattleGroundInfo(), nil)
        st.character.set({ pvp = { ratedBattleground = { name = "Rated Basin", teamSize = 10 } } })
        T.raises(function()
            st.character.set({ pvp = { ratedBattleground = { name = "Rated Basin", teamSize = 0 } } })
        end, "pvp.ratedBattleground")
        T.same({ GetRatedBattleGroundInfo() }, { "Rated Basin", 10 })
    end)

    test("PvP information requests trace only the requested query on " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local function pvp() return st.character.get().pvp end
        local updates = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("PVP_RATED_STATS_UPDATE")
        f:RegisterEvent("PVPQUEUE_ANYWHERE_SHOW")
        f:SetScript("OnEvent", function() updates = updates + 1 end)

        st.character.set({ pvp = { battlemasterIndex = 1, battlegrounds = {
            { name = "First", instances = { 91 } }, { name = "Second" },
        } } })
        RequestBattlegroundInstanceInfo("2")
        RequestBattlegroundInstanceInfo(2.5)
        RequestBattlegroundInstanceInfo(3)
        T.eq(pvp().battlegroundInstanceRequest, nil)
        RequestBattlegroundInstanceInfo(2)
        T.eq(pvp().battlegroundInstanceRequest, 2)
        T.eq(pvp().battlemasterIndex, 1)
        T.same(pvp().battlegrounds[1].instances, { 91 })
        RequestRandomBattlegroundInstanceInfo()
        T.eq(pvp().randomBattlegroundInstanceRequested, true)
        RequestRatedInfo()
        T.eq(pvp().ratedInfoRequested, true)
        T.eq(GetPersonalRatedInfo(4), nil)
        T.eq(updates, 0)
    end)
end

finish()
