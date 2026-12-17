local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ "era", "forever" }) do
    test("Battleground points retain two numeric defaults on " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local defaults = {}
        st.onDefault = function(path, team)
            if path == "GetBattlegroundPoints" then defaults[#defaults + 1] = team end
        end
        local function check(...)
            T.eq(select("#", ...), 2)
            T.same({ ... }, { 0, 0 })
        end
        check(GetBattlegroundPoints(0))
        check(GetBattlegroundPoints(1))
        T.same(defaults, { 0, 1 })
        T.eq(select("#", GetBattlefieldWinner()), 1)
        T.eq(GetBattlefieldWinner(), nil)
    end)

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

local function scoreboard(client)
    W.withState(9, function(_, st)
        local defaults, reads, observed = {}, {}, {}
        st.onDefault = function(path, team)
            if path == "GetBattlegroundPoints" then defaults[#defaults + 1] = team end
        end
        local scores
        st.onChosen = function(name, source)
            if name == "GetBattlegroundPoints" then reads[#reads + 1] = source end
        end
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
        frame:SetScript("OnEvent", function()
            local winner = GetBattlefieldWinner()
            if winner == nil then return end
            local horde = GetBattlegroundPoints(0)
            local alliance = GetBattlegroundPoints(1)
            local winningScore, losingScore = horde, alliance
            if winner == 1 then winningScore, losingScore = alliance, horde end
            if winningScore == 2000 then
                if losingScore == 1990 then observed[#observed + 1] = "close" end
                if losingScore == 0 then observed[#observed + 1] = "shutout" end
            end
        end)
        local function update(state, winner)
            st.character.set({ pvp = { match = { kind = "battleground", state = state, winner = winner, duration = 72, teamPoints = scores } } })
            RequestBattlefieldScoreData()
        end
        local complete = Enum.PvPMatchState.Complete
        update(Enum.PvPMatchState.Engaged)
        T.same(reads, {})

        update(complete, 0)
        T.same(defaults, { 0, 1 })
        T.same(observed, {})

        for winner = 0, 1 do
            scores = { [winner] = 2000, [1 - winner] = 1990, maxPoints = 2000 }
            update(complete, winner)
            scores[1 - winner] = nil
            T.raises(function() update(complete, winner) end, "teamPoints")
            scores[1 - winner] = 0
            update(complete, winner)
        end
        T.same(defaults, { 0, 1 })
        T.eq(#reads, 8)
        for _, source in ipairs(reads) do T.eq(source, "inferred") end
        scores = nil
        update(complete, 1)
        T.same(defaults, { 0, 1, 0, 1 })
        T.same(observed, { "close", "shutout", "close", "shutout" })
        frame:UnregisterAllEvents()
    end, client == "era" and W.ERA or W.FOREVER, nil, H.uiSourceDir(client))
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " scoreboard distinguishes close wins and shutouts with explicit scores", function()
        scoreboard(client)
    end)
end

test("Forever sorts ranked battlegrounds without switching the battlemaster", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = H.clientSurface("forever", "."), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local unresolved = {}
    st.onEmpty = function(name) unresolved[#unresolved + 1] = name end
    st.character.set({ pvp = { battlegrounds = { { name = "Z" }, { name = "A" } } } })
    SortBGList()
    T.same(unresolved, { "SortBGList" })
    T.eq(C_PvP.GetBattlegroundInfo(1).name, "Z")
    local rows = {
        { name = "Unranked", battlegroundID = 7, groupsAllowed = true, isRandom = true },
        { name = "Second", battlegroundID = 9, sortRank = 2 },
        { name = "First", battlegroundID = 8, sortRank = 1 },
        { name = "Tied", battlegroundID = 6, sortRank = 2 },
    }
    st.character.set({ pvp = { battlemasterIndex = 1, battlegrounds = rows } })
    T.eq(C_PvP.GetBattlegroundInfo(1).name, "Unranked")
    for pass = 1, 2 do
        T.eq(select("#", SortBGList()), 0)
        T.eq(GetNumBattlegroundTypes(), 4)
        for i, name in ipairs({ "First", "Second", "Tied", "Unranked" }) do
            T.eq(C_PvP.GetBattlegroundInfo(i).name, name)
        end
        T.eq(C_PvP.GetRandomBGInfo().bgIndex, 4)
        T.eq(CanJoinBattlefieldAsGroup(), true)
        T.eq(st.character.get().pvp.battlemasterIndex, 4)
    end
    T.eq(rows[1].name, "Unranked")
    T.same(unresolved, { "SortBGList" })
    for _, bad in ipairs({ "1", math.huge, 0/0 }) do
        T.raises(function()
            st.character.set({ pvp = { battlegrounds = { { sortRank = bad } } } })
        end, "sortRank")
    end
    T.eq(C_PvP.GetBattlegroundInfo(1).name, "First")
end)

finish()
