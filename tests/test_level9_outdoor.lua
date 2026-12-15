local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, watch, J = W.ok, W.watch, W.J

test("quest snapshots report removed quest IDs with the client payload", function()
    for _, client in ipairs({ { W.ERA, "91" }, { W.FOREVER, "91|false" } }) do
        T.eq(ok(9, function(ctx)
            local keep = { id = 90, title = "Keep" }
            local removed = { id = 91, title = "Remove" }
            ctx.character({ quests = { { header = true, title = "Zone" }, keep, removed } })
            local events = watch("QUEST_REMOVED")
            ctx.character({ quests = { keep } })
            ctx.character({ quests = { keep } })
            return table.concat(events, ",")
        end, client[1]), "returned [QUEST_REMOVED|" .. client[2] .. "]")
    end
end)

test("Forever returns the input index of an explicitly selected unique map vignette", function()
    T.eq(ok(9, function(ctx)
        local v = {
            { vignetteGUID = "A", vignetteID = 7, isUnique = true },
            { vignetteGUID = "B", vignetteID = 7, isUnique = true },
            { vignetteGUID = "C", vignetteID = 8, isUnique = true },
            { vignetteGUID = "D", vignetteID = 9 },
        }
        ctx.character({ location = { vignettes = v, bestUniqueVignettes = { [7] = "B" } } })
        local find = C_VignetteInfo.FindBestUniqueVignette
        return J(find({"A", "B"}), find({"B", "A"}), find({"A"}), find({"missing", "C"}), find({"D"}), find({}))
    end, W.FOREVER), "returned [2|1|nil|2|nil|nil]")
end)

test("Forever quest removal retains the replay flag for the snapshot and abandon paths", function()
    T.eq(ok(9, function(ctx)
        local replay = { id = 92, title = "Replay", isReplayQuest = true }
        ctx.character({ quests = { replay } })
        local events = watch("QUEST_REMOVED")
        ctx.character({ quests = {} })
        ctx.character({ quests = { replay } })
        C_QuestLog.SetSelectedQuest(92)
        C_QuestLog.SetAbandonQuest()
        C_QuestLog.AbandonQuest()
        ctx.advance(0)
        return table.concat(events, ",")
    end, W.FOREVER), "returned [QUEST_REMOVED|92|true,QUEST_REMOVED|92|true]")
end)

test("Forever vignette updates expose new world map data once per change", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = {} })
        local v = { { vignetteGUID = "A", vignetteID = 7, isUnique = true },
            { vignetteGUID = "B", vignetteID = 7, isUnique = true } }
        local events = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("VIGNETTES_UPDATED")
        f:SetScript("OnEvent", function()
            events[#events + 1] = J(#C_VignetteInfo.GetVignettes(), C_VignetteInfo.FindBestUniqueVignette({ "A", "B" }))
        end)
        local function replace(best)
            ctx.character({ location = { vignettes = v, bestUniqueVignettes = best } })
        end
        replace()
        replace({ [7] = "B" })
        local valid = pcall(replace, { [8] = "B" })
        replace({ [7] = "B" })
        ctx.character({ location = {} })
        return J(table.concat(events, ","), valid)
    end, W.FOREVER), "returned [2|nil,2|2,0|nil|false]")
end)

test("scenario progress reports criteria, new steps and one completion", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local scenario = { scenarioID = 12, currentStage = 1, stepID = 9, numStages = 2,
                steps = { [9] = { criteria = { { criteriaID = 70, quantity = 0 } } },
                    [15] = { isBonusStep = true, criteria = { { criteriaID = 71, quantity = 0 } } } } }
            local function change() ctx.state({ scenario = scenario }) end
            change()
            local detail = watch("SCENARIO_CRITERIA_UPDATE", "SCENARIO_COMPLETED")
            local newSteps = 0
            local f = CreateFrame("Frame")
            f:RegisterEvent("SCENARIO_UPDATE")
            f:SetScript("OnEvent", function(_, _, newStep) if newStep then newSteps = newSteps + 1 end end)
            scenario.steps[9].criteria[1].quantity = 1
            scenario.steps[15].criteria[1].quantity = 2
            change()
            change()
            scenario.currentStage, scenario.stepID = 2, 10
            change()
            scenario.isComplete, scenario.rewardQuestID, scenario.xp, scenario.money = true, 120, 10, 20
            change()
            change()
            ctx.state({ scenario = false })
            return J(table.concat(detail, ","), newSteps)
        end, client), "returned [SCENARIO_CRITERIA_UPDATE|70,SCENARIO_CRITERIA_UPDATE|71,SCENARIO_COMPLETED|120|10|20|1]")
    end
end)

test("Forever scenario notifications tolerate opaque legacy records and ignore repeated flat progress", function()
    T.eq(ok(9, function(ctx)
        local scenario = { name = "Legacy", criteria = { { criteriaID = 8, quantity = 0 } }, steps = { [9] = true } }
        local function change() ctx.state({ scenario = scenario }) end
        change()
        local events = watch("SCENARIO_CRITERIA_UPDATE")
        scenario.criteria[1].quantity = 1
        change()
        change()
        scenario.criteria[2] = true
        change()
        return J(table.concat(events, ","), C_ScenarioInfo.GetCriteriaInfo(1).quantity)
    end, W.FOREVER), "returned [SCENARIO_CRITERIA_UPDATE|8|1]")
end)

test("weapon slots report one change per equipment snapshot on both clients", function()
    for _, toc in ipairs({W.ERA, W.FOREVER}) do
        T.eq(ok(9, function(ctx)
            local events = watch("WEAPON_SLOT_CHANGED")
            ctx.character({ equipment = { [1] = 1 } })
            ctx.character({ equipment = { [16] = 2, [17] = 3 } })
            ctx.character({ equipment = { [16] = {id=2, durability=4}, [17] = 3 } })
            ctx.character({ equipment = { [16] = 4, [17] = 3 } })
            ctx.character({ equipment = {} })
            return table.concat(events, ",")
        end, toc), "returned [WEAPON_SLOT_CHANGED,WEAPON_SLOT_CHANGED,WEAPON_SLOT_CHANGED]")
    end
end)

test("Forever tracks minimap visibility by vignette GUID across reordering", function()
    T.eq(ok(9, function(ctx)
        local a, b = {vignetteGUID="A", onMinimap=false}, {vignetteGUID="B", onMinimap=true}
        ctx.character({ location = { vignettes = {a,b} } })
        local events = watch("VIGNETTE_MINIMAP_UPDATED")
        ctx.character({ location = { vignettes = {b,a} } })
        a.onMinimap, b.onMinimap = true, false
        ctx.character({ location = { vignettes = {b,a} } })
        ctx.character({ location = { vignettes = {a} } })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [VIGNETTE_MINIMAP_UPDATED|B|false,VIGNETTE_MINIMAP_UPDATED|A|true]")
end)

W.finish()
