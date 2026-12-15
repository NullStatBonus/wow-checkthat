local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("GetQuestPOIs fills a caller-owned list with quest IDs for the current POI map", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ quests = {
                { id = 71, title = "First", mapID = 1411, x = .25, y = .5 },
                { id = 72, title = "Task", mapID = 1411, x = .5, y = .5, isTask = true },
                { id = 73, title = "Other map", mapID = 1412, x = .5, y = .5 },
                { id = 74, title = "Second", mapID = 1411, x = .75, y = .5 },
                { id = 75, title = "No position", mapID = 1411 },
            } })
            local first, second, empty = {}, {}, {}
            C_QuestLog.SetMapForQuestPOIs(1411)
            GetQuestPOIs(first)
            C_QuestLog.SetMapForQuestPOIs(1412)
            GetQuestPOIs(second)
            C_QuestLog.SetMapForQuestPOIs(1413)
            GetQuestPOIs(empty)
            return W.J(W.J(unpack(first)), W.J(unpack(second)), #empty)
        end, client), "returned [71|74|73|0]")
    end
end)

test("Era visible POI ordinal returns a quest ID and its current quest log index", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = {
            { title = "Zone", header = true },
            { id = 71, title = "Elsewhere", mapID = 1412, x = .25, y = .5 },
            { id = 72, title = "Nearby", mapID = 1411, x = .5, y = .5 },
            { title = "Folded", header = true, collapsed = true },
            { id = 73, title = "Hidden", mapID = 1411, x = .75, y = .5 },
        } })
        C_QuestLog.SetMapForQuestPOIs(1411)
        local nearby = W.J(QuestPOIGetQuestIDByVisibleIndex(1))
        local missing = QuestPOIGetQuestIDByVisibleIndex(2)
        C_QuestLog.SetMapForQuestPOIs(1412)
        return W.J(nearby, missing, W.J(QuestPOIGetQuestIDByVisibleIndex(1)))
    end, W.ERA), "returned [72|3|nil|71|2]")
end)

W.finish()
