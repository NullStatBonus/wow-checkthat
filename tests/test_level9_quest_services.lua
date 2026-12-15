local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("Quest log sorts explicit ranks and retains selection on " .. client, function()
        T.eq(W.ok(9, function(ctx)
            ctx.character({ quests = {
                { title = "World", header = true, sortRank = 3, collapsed = true },
                { id = 11, title = "Hidden", sortRank = 1 },
                { title = "Local", header = true, sortRank = 1 },
                { id = 21, title = "Second", sortRank = 2 },
                { id = 22, title = "First", sortRank = 1 },
                { id = 23, title = "First tie", sortRank = 1 },
                { title = "Unranked", header = true },
                { id = 31, title = "Other" },
            } })
            local title, index, selected, abandon
            if GetQuestLogTitle then
                title, index = GetQuestLogTitle, GetQuestLogIndexByID
                SelectQuestLogEntry(3)
                SetAbandonQuest()
                selected, abandon = GetQuestLogSelection, GetAbandonQuestName
            else
                title, index = C_QuestLog.GetTitleForLogIndex, C_QuestLog.GetLogIndexForQuestID
                C_QuestLog.SetSelectedQuest(21)
                C_QuestLog.SetAbandonQuest()
                selected = function() return index(C_QuestLog.GetSelectedQuest()) end
                abandon = function() return C_QuestLog.GetTitleForQuestID(C_QuestLog.GetAbandonQuest()) end
            end
            SortQuestSortTypes()
            local afterCategories = W.J(title(1), title(2),
                title(5), selected())
            SortQuests()
            return W.J(afterCategories, title(2), title(3),
                title(4), title(6), GetQuestSortIndex(4),
                selected(), abandon(), (index(11) or 0))
        end, client), "returned [Local|Second|World|2|First|First tie|Second|Unranked|1|4|Second|0]")
    end)
end

W.finish()
