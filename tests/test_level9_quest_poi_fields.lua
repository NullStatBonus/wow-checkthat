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

test("Forever island indicator follows the weekly visibility flag independently of quest ID", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = {
            { id = 42, title = "Weekly", mapID = 4, x = .4, y = .7, isMapIndicatorQuest = true },
        } })
        local function visible()
            ClearCachedQuestsForPlayer()
            -- SharedMapPoiTemplates reads type, while QuestPOIMapInfo documents questTagType.
            GetQuestsOnMapCached(4)[1].type = Enum.QuestTagType.Islands
            return #GetTasksOnMapCached(4)
        end
        ctx.state({ progression = { islandsWeeklyQuestID = 42 } })
        local hidden = visible()
        ctx.state({ progression = { islandsWeeklyQuestID = 42, showIslandsWeeklyPOI = true } })
        local invalid = pcall(ctx.state, { progression = { showIslandsWeeklyPOI = 1 } })
        local shown = visible()
        ctx.state({ progression = false })
        return W.J(hidden, invalid, shown, visible())
    end, W.FOREVER), "returned [0|false|1|0]")
    T.eq(W.ok(9, function() return type(ShouldShowIslandsWeeklyPOI) end, W.ERA), "returned [nil]")
end)

W.finish()
