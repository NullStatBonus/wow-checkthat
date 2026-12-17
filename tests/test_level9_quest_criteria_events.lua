local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("quest criteria reports keep the tree ID and counts separate from quest log rows", function(ctx)
    local seen = W.watch("QUEST_LOG_CRITERIA_UPDATE")
    local report = { specificTreeID = 34, description = "Find herbs", numFulfilled = 0, numRequired = 5 }
    local quest = { id = 77, title = "Supplies", criteriaUpdate = report }
    ctx.character({ quests = { quest } })
    local saved = ctx.character().quests
    assert(saved[1].criteriaUpdate == nil)
    ctx.character({ quests = saved })
    report.numFulfilled = 3
    ctx.character({ quests = { { title = "Area", header = true }, quest } })
    report.specificTreeID = false
    T.raises(function() ctx.character({ quests = { quest } }) end, "quest.criteriaUpdate")
    return table.concat(seen, ",")
end, "returned [QUEST_LOG_CRITERIA_UPDATE|77|34|Find herbs|0|5,QUEST_LOG_CRITERIA_UPDATE|77|34|Find herbs|3|5]")

W.finish()
