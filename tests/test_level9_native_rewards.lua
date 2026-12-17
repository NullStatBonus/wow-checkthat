local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever research reads active artifact details without changing selection", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ archaeology = { races = { { id = 12,
            current = { name = "Fossil", rarity = 1, sockets = 2, bgTexture = 44, artifactIndex = 3 },
            artifacts = { { name = "Finished" } },
        } } } })
        SetSelectedArtifact(1, 1)
        local active = J(GetActiveArtifactByRace(1, 3))
        local selected = GetSelectedArtifactInfo()
        return J(active, selected, GetActiveArtifactByRace(1, 1))
    end, W.FOREVER), "returned [Fossil|nil|1|nil|nil|2|44|Finished]")
end)

test("Forever legacy archaeology map count uses the configured map's dig sites", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { mapID = 1411, maps = {
            [1411] = { digSites = { { researchSiteID = 9 }, { researchSiteID = 10 } } },
            [1412] = { digSites = { { researchSiteID = 11 } } },
        } } })
        return J(ArchaeologyMapUpdateAll(1411), ArchaeologyMapUpdateAll(1412), ArchaeologyMapUpdateAll(99))
    end, W.FOREVER), "returned [2|1|0]")
end)

test("achievement reward counts use the existing achievement record on both tracks", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ achievements = {
                [12] = { rewardItemID = 42, numRewards = 2 },
                [13] = { rewardItemID = 43 },
                [14] = { name = "No rewards" },
            } })
            return J(GetAchievementNumRewards(12), GetAchievementNumRewards(13), GetAchievementNumRewards(14),
                GetAchievementNumRewards(99), C_AchievementInfo.GetRewardItemID(12))
        end, client), "returned [2|1|0|0|42]")
    end
end)

test("Forever tiered scenario queries return an independent list only inside the configured scenario", function()
    T.eq(ok(9, function(ctx)
        local fixture = { tieredEntrance = true, tieredEntranceSpells = { 11, 12 } }
        ctx.state({ scenario = fixture })
        fixture.tieredEntranceSpells[1] = 99
        local spells = C_ScenarioInfo.GetTieredEntranceActiveSpells()
        spells[2] = 99
        local active = J(C_ScenarioInfo.IsTieredEntranceScenario(), unpack(C_ScenarioInfo.GetTieredEntranceActiveSpells()))
        local invalid = pcall(ctx.state, { scenario = { tieredEntrance = true, tieredEntranceSpells = { "bad" } } })
        ctx.state({ scenario = false })
        return J(active, invalid, C_ScenarioInfo.IsTieredEntranceScenario(), C_ScenarioInfo.GetTieredEntranceActiveSpells())
    end, W.FOREVER), "returned [true|11|12|false|false|nil]")
end)

finish()
