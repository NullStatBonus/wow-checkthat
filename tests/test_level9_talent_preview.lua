local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era pet talent preview uses its own ranks, points and event", function()
    W.ok(9, function(ctx)
        ctx.character({ talents = { unspent = 4, tabs = { {}, { talents = { { rank = 0 } } } } }, pet = { name = "Wolf", talents = {
            unspent = 2, tabs = { { name = "Ferocity", talents = {
                { id = 122, rank = 0 }, { id = 123, rank = 0, maxRank = 2 },
            } } },
        } } })
        local frame, observed, learned = CreateFrame("Frame"), {}, 0
        frame:RegisterEvent("PREVIEW_TALENT_POINTS_CHANGED")
        frame:RegisterEvent("PREVIEW_PET_TALENT_POINTS_CHANGED")
        frame:RegisterEvent("PET_TALENT_UPDATE")
        frame:SetScript("OnEvent", function(_, event, ...)
            if event == "PET_TALENT_UPDATE" then learned = learned + 1
            else observed[#observed + 1] = table.concat({ event, ... }, ":") end
        end)
        assert(GetUnspentTalentPoints(false, true, 1) == 2)
        assert(GetUnspentTalentPoints(false, true, 2) == 0)
        AddPreviewTalentPoints(1, 2, 2, true, 2)
        assert(#observed == 0)
        AddPreviewTalentPoints(1, 2, 2, true, 1)
        assert(GetGroupPreviewTalentPointsSpent(true, 1) == 2)
        assert(GetPreviewTalentPointsSpent(1, true, 1) == 2)
        assert(GetGroupPreviewTalentPointsSpent(false, 1) == 0)
        assert(observed[1] == "PREVIEW_PET_TALENT_POINTS_CHANGED:2:1:1:2")
        AddPreviewTalentPoints(1, 2, -1, true, 1)
        assert(observed[2] == "PREVIEW_PET_TALENT_POINTS_CHANGED:2:1:1:1")
        ResetGroupPreviewTalentPoints(true, 1)
        assert(GetGroupPreviewTalentPointsSpent(true, 1) == 0)
        AddPreviewTalentPoints(1, 2, 1, true, 1)
        LearnPreviewTalents(true)
        assert(GetUnspentTalentPoints(false, true) == 1)
        assert(select(5, GetTalentInfo(1, 2, false, true)) == 1)
        LearnTalent(1, 2, true, 1)
        assert(GetUnspentTalentPoints(false, true) == 0)
        assert(select(5, GetTalentInfo(1, 2, false, true)) == 2)
        local talent = C_SpecializationInfo.GetTalentInfo({
            specializationIndex = 1, talentIndex = 2, isPet = true, groupIndex = 1,
        })
        assert(talent.talentID == 123 and talent.rank == 2)
        assert(GetUnspentTalentPoints() == 4 and learned == 2)
        AddPreviewTalentPoints(2, 1, 1, false, 1)
        assert(observed[4] == "PREVIEW_TALENT_POINTS_CHANGED:1:2:1:1" and #observed == 4)
        frame:UnregisterAllEvents()
    end, W.ERA)
end)

test("Era primary tree preview and learned selection stay separate", function()
    W.ok(9, function(ctx)
        ctx.character({ talents = { unspent = 2, tabs = {
            { name = "First", talents = { { rank = 1 } } }, { name = "Second", talents = { { maxRank = 2 } } },
        } } })
        local frame, choices = CreateFrame("Frame"), {}
        frame:RegisterEvent("PREVIEW_TALENT_PRIMARY_TREE_CHANGED")
        frame:SetScript("OnEvent", function(_, _, index) choices[#choices + 1] = index end)
        assert(GetPrimaryTalentTree() == 1)
        SetPreviewPrimaryTalentTree(2, 2)
        assert(#choices == 0)
        SetPreviewPrimaryTalentTree(2, 1)
        assert(GetPreviewPrimaryTalentTree(false, false, 1) == 2 and GetPrimaryTalentTree() == 1)
        assert(choices[1] == 2)
        ResetGroupPreviewTalentPoints(false, 1)
        assert(GetPreviewPrimaryTalentTree(false, false, 1) == 1)
        SetPrimaryTalentTree(2)
        assert(GetPrimaryTalentTree() == 2 and GetPreviewPrimaryTalentTree() == 2)
        SetPreviewPrimaryTalentTree(1, 1)
        LearnPreviewTalents(false)
        assert(GetPrimaryTalentTree() == 1 and GetUnspentTalentPoints() == 2)
        assert(GetPreviewPrimaryTalentTree(true, false, 1) == nil)
        frame:UnregisterAllEvents()
    end, W.ERA)
end)

W.finish()
