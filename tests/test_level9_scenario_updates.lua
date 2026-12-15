local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("scenario POI updates track icon additions, edits and removals", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local scenario = { name = "Trial", iconsByMap = { [2444] = {
                { x = .2, y = .4, atlas = "Scenario", description = "Objective" },
            } } }
            local events = W.watch("SCENARIO_POI_UPDATE")
            ctx.state({ scenario = scenario })
            ctx.state({ scenario = scenario })
            scenario.iconsByMap[2444][1].description = "New objective"
            ctx.state({ scenario = scenario })
            local name = C_ScenarioInfo.GetScenarioIconInfo(2444)[1].description
            ctx.state({ scenario = false })
            return W.J(name, table.concat(events, ","))
        end, client), "returned [New objective|SCENARIO_POI_UPDATE,SCENARIO_POI_UPDATE,SCENARIO_POI_UPDATE]")
    end
end)

test("Forever scenario spell updates track changes to the current step", function()
    T.eq(W.ok(9, function(ctx)
        local scenario = { scenarioID = 8, stepID = 3, steps = {
            [3] = { spells = { { spellID = 101 } } },
            [4] = { spells = { { spellID = 102 } } },
        } }
        local events = W.watch("SCENARIO_SPELL_UPDATE")
        ctx.state({ scenario = scenario })
        scenario.steps[4].spells[1].spellID = 103
        ctx.state({ scenario = scenario })
        scenario.steps[3].spells[1].spellID = 104
        ctx.state({ scenario = scenario })
        ctx.state({ scenario = scenario })
        return W.J(C_ScenarioInfo.GetScenarioStepInfo().spells[1].spellID, #events, events[1])
    end, W.FOREVER), "returned [104|1|SCENARIO_SPELL_UPDATE]")
end)

test("Forever archaeology survey fixtures report the native payload and scanning status", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("ARCHAEOLOGY_SURVEY_CAST")
        ctx.state({ archaeology = { races = {}, canScan = true } })
        local inside = CanScanResearchSite()
        ctx.state({ archaeologySurvey = { numFindsCompleted = 2, totalFinds = 6, researchBranchID = 12, successfulFind = 0 } })
        ctx.state({ archaeologySurvey = { numFindsCompleted = 2, totalFinds = 6, researchBranchID = 12, successfulFind = 1 } })
        local invalid = pcall(ctx.state, { archaeologySurvey = {
            numFindsCompleted = 7, totalFinds = 6, researchBranchID = 12, successfulFind = 0,
        } })
        ctx.state({ archaeology = false })
        return W.J(inside, CanScanResearchSite(), invalid, table.concat(events, ","))
    end, W.FOREVER), "returned [true|false|false|ARCHAEOLOGY_SURVEY_CAST|2|6|12|0,ARCHAEOLOGY_SURVEY_CAST|2|6|12|1]")
end)

W.finish()
