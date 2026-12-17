local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ "era", "forever" }) do
    test("war game commands record a request without starting a match on " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local function request() return st.character.get().pvp.warGameRequest end
        st.character.set({ pvp = {} })
        StartWarGameByName("")
        T.eq(request(), nil)
        StartWarGameByName("Rival Nagrand 0")
        T.same(request(), { args = "Rival Nagrand 0" })
        StartSpectatorWarGame("Rival", 123, "2", nil, false)
        T.same(request(), { target1 = "Rival", target2 = 123, bracket = "2", tournamentRules = false })
        if client == "forever" then
            StartSoloShuffleWarGameByName("Rival Nagrand")
            T.same(request(), { args = "Rival Nagrand", soloShuffle = true })
            StartSpectatorSoloShuffleWarGame("Rival", 123, "Nagrand", true)
            T.same(request(), { target1 = "Rival", target2 = 123, map = "Nagrand", tournamentRules = true,
                soloShuffle = true })
        end
        T.eq(st.character.get().pvp.match, nil)
    end)
end

test("Era world PvP popup sends only eligible queue requests", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("era") })
    local function request() return st.character.get().pvp.worldQueueRequest end
    st.character.set({ pvp = { worldQueueNames = { queue = "Outdoor Battle" } } })
    JoinWorldPVPQueue(true, false)
    JoinWorldPVPQueue(false, true)
    T.eq(request(), nil)
    JoinWorldPVPQueue(false, false)
    T.same(request(), { isEntry = false, asGroup = false, mapName = "Outdoor Battle" })
    st.character.set({ pvp = { worldQueueNames = { entry = "Outdoor Battle" } },
        group = { player = { leader = true }, members = { { name = "Ally" } } } })
    JoinWorldPVPQueue(true, true)
    T.same(request(), { isEntry = true, asGroup = true, mapName = "Outdoor Battle" })
    T.eq(st.character.get().pvp.worldQueues, nil)
end)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("PvP requests deliver only explicit current responses " .. client, function()
        W.ok(9, function(ctx)
            local rewards, options = 0, 0
            local f = CreateFrame("Frame")
            f:RegisterEvent("PVP_REWARDS_UPDATE")
            f:RegisterEvent("PVP_TYPES_ENABLED")
            f:SetScript("OnEvent", function(_, event, ...)
                if event == "PVP_REWARDS_UPDATE" then
                    assert(select("#", ...) == 0)
                    rewards = rewards + 1
                else
                    local war, rated, arenas, shuffle, blitz = ...
                    assert(select("#", ...) == 5 and war == false and rated == true and arenas == true
                        and shuffle == false and blitz == true)
                    options = options + 1
                end
            end)
            RequestPVPRewards()
            RequestPVPOptionsEnabled()
            ctx.advance(0)
            assert(rewards == 0 and options == 0)
            local response = { rewardsAvailable = true, options = { wargameBattlegrounds = false,
                ratedBattlegrounds = true, ratedArenas = true, ratedSoloShuffle = false, ratedBGBlitz = true } }
            ctx.character({ pvp = response })
            RequestPVPRewards()
            RequestPVPOptionsEnabled()
            assert(rewards == 0 and options == 0)
            ctx.advance(0)
            assert(rewards == 1 and options == 1)
            RequestPVPRewards()
            RequestPVPOptionsEnabled()
            ctx.character({ pvp = false })
            ctx.advance(0)
            assert(rewards == 1 and options == 1)
        end, client)
    end)

    test("arena season event sees the updated season " .. client, function()
        W.ok(9, function(ctx)
            local changes, observed = 0, nil
            local f = CreateFrame("Frame")
            f:RegisterEvent("ARENA_SEASON_WORLD_STATE")
            f:SetScript("OnEvent", function(_, _, ...)
                assert(select("#", ...) == 0)
                changes, observed = changes + 1, GetCurrentArenaSeason()
            end)
            ctx.character({ pvp = { season = 5 } })
            assert(changes == 1 and observed == 5)
            ctx.character({ pvp = { season = 5, previousArenaSeason = 4 } })
            assert(changes == 1)
            ctx.character({ pvp = { season = 0 } })
            assert(changes == 2 and observed == 0)
        end, client)
    end)
end

W.finish()
