local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever archaeology signals newly completed work before refreshing the artifact page", function()
    T.eq(W.ok(9, function(ctx)
        local branch = { id = 12, current = { name = "Old", spellID = 41 }, artifacts = {
            { name = "Old", spellID = 41, completionCount = 1 },
            { name = "Other", spellID = 42, completionCount = 1 },
        } }
        local fixture = { races = { branch }, historyAvailable = true }
        ctx.state({ archaeology = fixture })
        SetSelectedArtifact(1)
        local events = W.watch("RESEARCH_ARTIFACT_COMPLETE", "RESEARCH_ARTIFACT_UPDATE")
        branch.artifacts[2].completionCount = 2
        ctx.state({ archaeology = fixture })
        branch.artifacts[1].completionCount = 2
        branch.current = { name = "New", spellID = 43 }
        ctx.state({ archaeology = fixture })
        ctx.state({ archaeology = fixture })
        local count = select(10, GetArtifactInfoByRace(1, 1))
        return W.J(count, GetSelectedArtifactInfo(), table.concat(events, ","))
    end, W.FOREVER), "returned [2|New|RESEARCH_ARTIFACT_UPDATE,RESEARCH_ARTIFACT_COMPLETE|Old,RESEARCH_ARTIFACT_UPDATE,RESEARCH_ARTIFACT_UPDATE]")
end)

test("Forever loading artifact history does not imply a completion", function()
    W.ok(9, function(ctx)
        local branch = { id = 12, current = { name = "Existing", spellID = 41 } }
        local fixture = { races = { branch } }
        ctx.state({ archaeology = fixture })
        SetSelectedArtifact(1)
        local events = W.watch("RESEARCH_ARTIFACT_COMPLETE")
        fixture.historyAvailable = true
        branch.artifacts = { { name = "Existing", spellID = 41, completionCount = 4 } }
        ctx.state({ archaeology = fixture })
        assert(#events == 0, "history load counted as a solve")
        fixture.historyAvailable = false
        branch.artifacts[1].completionCount = 5
        ctx.state({ archaeology = fixture })
        assert(#events == 0, "unavailable history counted as a solve")
    end, W.FOREVER)
end)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " flex raid indices use the flex catalog and preserve level bounds", function()
        W.ok(9, function(ctx)
            ctx.character({ lfg = { flexRaids = { 9, 31 }, randomScenarios = { 9 },
                dungeons = { [9] = { name = "First" }, [31] = { name = "Keep", typeID = 2, subtypeID = 3, minLevel = 10, maxLevel = 20 } } } })
            T.same({ GetFlexRaidDungeonInfo(2) }, { 31, "Keep", 2, 3, 10, 20 })
            T.eq(select("#", GetFlexRaidDungeonInfo(1)), 6)
            T.eq(select("#", GetFlexRaidDungeonInfo(31)), 0)
            T.same(GetLFGQueuedList(1), {})
        end, client)
    end)

    test(client .. " class trial query records intent without granting an upgrade", function()
        W.ok(9, function(ctx)
            ctx.state({ characterServices = { promotional = false } })
            T.eq(select("#", C_SharedCharacterServices.QueryClassTrialBoostResult()), 0)
            T.eq(ctx.state().characterServices.trialBoostResultRequested, true)
            T.eq(C_SharedCharacterServices.HasFreePromotionalUpgrade(), false)
            ctx.state({ characterServices = false })
            T.eq(ctx.state().characterServices.trialBoostResultRequested, nil)
        end, client)
    end)
end

test("Era suppressed products and arena points are independent of choice and quest counts", function()
    W.ok(9, function(ctx)
        ctx.state({ account = { suppressedProducts = 3, productChoices = { { id = 5 } } } })
        T.eq(C_ProductChoice.GetNumSuppressed(), 3)
        T.same(C_ProductChoice.GetChoices(), { 5 })
        T.raises(function() ctx.state({ account = { suppressedProducts = -1 } }) end, "suppressedProducts")
        T.eq(C_ProductChoice.GetNumSuppressed(), 3)
        ctx.character({ questgiver = { available = { { id = 7, title = "Trial", rewardArenaPoints = 20 },
            { id = 8, title = "Second", rewardArenaPoints = 0 } } } })
        SelectAvailableQuest(1)
        T.eq(GetRewardArenaPoints(), 20)
        SelectAvailableQuest(2)
        T.eq(GetRewardArenaPoints(), 0)
        ctx.character({ questgiver = false })
        T.eq(select("#", GetRewardArenaPoints()), 0)
    end, W.ERA)
end)

test("Era countdown queries record timer type without starting a countdown", function()
    W.ok(9, function(ctx)
        local seen = W.watch("START_TIMER", "START_PLAYER_COUNTDOWN")
        T.eq(select("#", QueryWorldCountdownTimer(2)), 0)
        T.eq(ctx.state().worldCountdownRequest, 2)
        QueryWorldCountdownTimer(-1)
        T.eq(ctx.state().worldCountdownRequest, 2)
        QueryWorldCountdownTimer(1)
        T.eq(ctx.state().worldCountdownRequest, 1)
        ctx.advance(0)
        T.same(seen, {})
        T.eq(GetSpellsForCharacterUpgradeTier, nil)
    end, W.ERA)
end)

test("Forever upgrade tiers return independent spell lists and reject invalid replacements", function()
    W.ok(9, function(ctx)
        local tier = { unlockAll = false, spells = { 13, 71 }, name = "Trial", talentTier = 0 }
        local function set() ctx.state({ characterServices = { upgradeTiers = { [2] = tier } } }) end
        set()
        local all, spells, name, talent = GetSpellsForCharacterUpgradeTier(2)
        T.same({ all, spells, name, talent }, { false, { 13, 71 }, "Trial", 0 })
        spells[1] = 42
        tier.spells[1] = -1
        T.raises(set, "upgradeTiers")
        T.eq(select(2, GetSpellsForCharacterUpgradeTier(2))[1], 13)
        T.eq(select("#", GetSpellsForCharacterUpgradeTier(1)), 0)
        T.eq(QueryWorldCountdownTimer, nil)
        T.eq(GetRewardArenaPoints, nil)
    end, W.FOREVER)
end)

W.finish()
