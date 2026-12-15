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

W.finish()
