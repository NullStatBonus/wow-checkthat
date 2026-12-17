local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, watch, J = W.ok, W.watch, W.J

test("Forever archaeology distinguishes race indices and research branch IDs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ professions = { archaeology = { name = "Archaeology" } } })
        local races = { { id = 12, name = "Fossil", texture = 42, itemID = 0, currencyAmount = 25,
            current = { name = "Fossil", cost = 30 } } }
        ctx.state({ archaeology = { races = races } })
        races[1].name = "Changed"
        return J(GetArchaeologyInfo(), GetNumArchaeologyRaces(), GetArchaeologyRaceInfo(12),
            GetArchaeologyRaceInfoByID(12), GetArchaeologyRaceInfo(1))
    end, W.FOREVER), "returned [Archaeology|1|nil|Fossil|Fossil|42|0|25|30]")
    T.eq(ok(9, function()
        return J(type(GetArchaeologyInfo), type(GetArchaeologyRaceInfo), type(GetSelectedArtifactInfo))
    end, W.ERA), "returned [nil|nil|nil]")
end)

test("Forever archaeology selects the current project or a completed artifact", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ archaeology = { historyAvailable = true, races = {
            { id = 12, currencyAmount = 25,
                current = { name = "Current", cost = 30, bonus = 5, sockets = 1, socketed = { true } },
                artifacts = { { name = "Finished", description = "Old", spellID = 50, firstCompletionTime = 7,
                    completionCount = 2 } } },
        } } })
        local events = watch("ARCHAEOLOGY_CLOSED")
        SetSelectedArtifact(1)
        local current = J(GetSelectedArtifactInfo())
        local progress = J(GetArtifactProgress())
        local ready = J(CanSolveArtifact(), ItemAddedToArtifact(1), ItemAddedToArtifact(2))
        SetSelectedArtifact(1, 1)
        local finished = J(GetNumArtifactsByRace(1), IsArtifactCompletionHistoryAvailable(), GetArtifactInfoByRace(1, 1))
        local history = J(GetSelectedArtifactInfo())
        local saved = J(CanSolveArtifact(), GetArtifactProgress())
        CloseResearch()
        return J(current, progress, ready, finished, history, saved, GetSelectedArtifactInfo(), table.concat(events, ","))
    end, W.FOREVER), "returned [Current|nil|0|nil|nil|1|nil|nil|25|5|30|true|true|false|1|true|Finished|Old|0|nil|nil|0|nil|50|7|2|Finished|Old|0|nil|nil|0|nil|50|false|nil|0|0|nil|ARCHAEOLOGY_CLOSED]")
end)

test("Forever archaeology snapshots invalidate selection and report the replacement", function()
    T.eq(ok(9, function(ctx)
        local events = watch("RESEARCH_ARTIFACT_UPDATE")
        ctx.state({ archaeology = { races = { { id = 12, current = { name = "New" } } } } })
        SetSelectedArtifact(1)
        local invalid = pcall(ctx.state, { archaeology = { races = { { id = 12, current = true } } } })
        local selected = GetSelectedArtifactInfo()
        ctx.state({ archaeology = false })
        return J(invalid, selected, GetSelectedArtifactInfo(), GetNumArchaeologyRaces(), table.concat(events, ","))
    end, W.FOREVER), "returned [false|New|nil|0|RESEARCH_ARTIFACT_UPDATE,RESEARCH_ARTIFACT_UPDATE]")
end)

finish()
