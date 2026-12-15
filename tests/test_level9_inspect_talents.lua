local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever covenant talent queries use explicit sanctum and response snapshots", function()
    W.ok(9, function(ctx)
        assert(C_CovenantSanctumUI.GetCurrentTalentTreeID() == nil)
        assert(C_CovenantSanctumUI.GetSanctumType() == nil)
        assert(C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(17) == nil)
        ctx.character({ traits = {
            covenantSanctum = { currentTalentTreeID = 91, sanctumType = 0 },
            covenantPreviews = { [17] = { textureKit = "Kit", transmogSetID = 5, mountID = 21,
                covenantName = "Example", covenantZone = "Example Zone", description = "Description",
                covenantCrest = "Crest", fromPlayerChoice = true, covenantSoulbinds = {},
                covenantAbilities = { { spellID = 23, type = 0 } },
                featureInfo = { name = "Feature", description = "Details", texture = 45 } } },
        } })
        assert(C_CovenantSanctumUI.GetCurrentTalentTreeID() == 91)
        assert(C_CovenantSanctumUI.GetSanctumType() == 0)
        local info = C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(17)
        assert(info.covenantAbilities[1].spellID == 23)
        info.covenantAbilities[1].spellID = 99
        assert(C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(17).covenantAbilities[1].spellID == 23)
        assert(C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(18) == nil)
        ctx.character({ traits = {} })
        assert(C_CovenantSanctumUI.GetCurrentTalentTreeID() == nil)
        assert(C_CovenantSanctumUI.GetSanctumType() == nil)
        assert(C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(17) == nil)
    end, W.FOREVER)
end)

test("Era talent tree bonus spell IDs follow player, pet, and inspect selection", function()
    W.ok(9, function(ctx)
        ctx.character({
            talents = { tabs = { { majorBonuses = { 101, 102 }, minorBonuses = { 103 }, earlySpells = { 104 } } } },
            pet = { name = "Companion", specializations = { { majorBonuses = { 201 }, minorBonuses = { 202 } } } },
            target = { name = "Inspectee", class = "WARRIOR",
                specializations = { { majorBonuses = { 301 }, earlySpells = { 302 } } },
                pet = { specializations = { { minorBonuses = { 401 } } } } },
        })
        assert(W.J(GetMajorTalentTreeBonuses(1)) == "101|102")
        assert(W.J(GetMinorTalentTreeBonuses(1)) == "103")
        assert(W.J(GetTalentTreeEarlySpells(1)) == "104")
        assert(W.J(GetMajorTalentTreeBonuses(1, false, true)) == "201")
        assert(W.J(GetMinorTalentTreeBonuses(1, false, true)) == "202")
        assert(select("#", GetMajorTalentTreeBonuses(2)) == 0)
        NotifyInspect("target")
        assert(select("#", GetMajorTalentTreeBonuses(1, true)) == 0)
        ctx.advance(0.01)
        assert(W.J(GetMajorTalentTreeBonuses(1, true)) == "301")
        assert(W.J(GetTalentTreeEarlySpells(1, true)) == "302")
        assert(W.J(GetMinorTalentTreeBonuses(1, true, true)) == "401")
        ClearInspectPlayer()
        assert(select("#", GetTalentTreeEarlySpells(1, true)) == 0)
    end, W.ERA)
end)

test("Era next pet talent level uses the supplied progression", function()
    W.ok(9, function(ctx)
        assert(GetNextPetTalentLevel() == nil)
        ctx.character({ pet = { name = "Companion", level = 21, talentLevels = { 28, 20, 24 } } })
        assert(GetNextPetTalentLevel() == 24)
        assert(GetNextPetTalentLevel(19) == 20)
        assert(GetNextPetTalentLevel(24) == 28)
        assert(GetNextPetTalentLevel(28) == nil)
        assert(GetNextPetTalentLevel("invalid") == nil)
        ctx.character({ pet = false })
        assert(GetNextPetTalentLevel(19) == nil)
    end, W.ERA)
end)

W.finish()
