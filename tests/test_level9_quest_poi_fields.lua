local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("quest and task map POIs report their documented quest flags", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ quests = {
                { id = 7, title = "Breadcrumb", mapID = 1411, x = 0.4, y = 0.6,
                    poiChildDepth = 2, poiIsQuestStart = true, poiInProgress = false, isMeta = true },
                { id = 8, title = "Ally task", mapID = 1411, x = 0.6, y = 0.4,
                    isTask = true, isCombatAllyQuest = true },
            } })
            local quest = C_QuestLog.GetQuestsOnMap(1411)[1]
            local task = C_TaskQuest.GetQuestsOnMap(1411)[1]
            return W.J(quest.questID, quest.childDepth, quest.isQuestStart, quest.inProgress,
                quest.isMeta, quest.isCombatAllyQuest, task.questID, task.isCombatAllyQuest, task.isMeta, task.inProgress)
        end, client), "returned [7|2|true|false|true|false|8|true|false|true]")
    end
end)

W.finish()
