local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever archaeology traces solve requests for the selected ready project", function()
    W.ok(9, function(ctx)
        local rune = 52843
        local fixture = { races = { { id = 12, itemID = rune, currencyAmount = 4,
            current = { name = "Current", spellID = 90001, cost = 16, sockets = 1, fragmentsPerKeystone = 12 },
            artifacts = { { name = "Complete", spellID = 90002, cost = 4 } },
        } } }
        ctx.character({ bags = { [0] = { slots = { { id = rune, count = 1 } } } } })
        ctx.state({ archaeology = fixture, artifactSolveRequests = {} })
        local events = 0
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("RESEARCH_ARTIFACT_COMPLETE")
        frame:SetScript("OnEvent", function() events = events + 1 end)
        SolveArtifact()
        SetSelectedArtifact(1, 1)
        SolveArtifact()
        SetSelectedArtifact(1)
        SolveArtifact()
        assert(#ctx.state().artifactSolveRequests == 0)
        assert(SocketItemToArtifact())
        SolveArtifact(1)
        assert(#ctx.state().artifactSolveRequests == 0, "only the no-argument solve request is modeled")
        SolveArtifact()
        local requests = ctx.state().artifactSolveRequests
        assert(#requests == 1 and requests[1].branchID == 12 and requests[1].spellID == 90001)
        local base, bonus, cost = GetArtifactProgress()
        assert(base == 4 and bonus == 12 and cost == 16 and CanSolveArtifact())
        assert(ItemAddedToArtifact(1) and C_Item.GetItemCount(rune) == 1 and events == 0)
        ctx.state({ artifactSolveRequests = false })
        SolveArtifact()
        assert(ctx.state().artifactSolveRequests == nil)
    end, W.FOREVER)
end)

W.finish()
