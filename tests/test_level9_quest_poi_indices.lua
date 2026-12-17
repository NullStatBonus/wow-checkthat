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

test("Era raw POIs follow GetQuestPOIs even under collapsed headers", function()
    W.withState(9, function(ctx, st)
        T.eq(ClearAutoAcceptQuestSound, nil)
        ctx.character({ quests = {
            { id = 71, title = "Other", mapID = 1412, x = .4, y = .6 },
            { id = 72, title = "Task", mapID = 1411, x = .4, y = .6, isTask = true },
            { title = "Folded", header = true, collapsed = true },
            { id = 73, title = "Hidden", mapID = 1411, x = .4, y = .6 },
        } })
        C_QuestLog.SetMapForQuestPOIs(1411)
        local ids, empty, chosen = {}, 0, nil
        GetQuestPOIs(ids)
        T.same(ids, {73})
        T.eq(QuestPOIGetQuestIDByVisibleIndex(1), nil)
        st.onChosen = function(name) chosen = name end
        st.onEmpty = function(name) if name == "QuestPOIGetQuestIDByIndex" then empty = empty + 1 end end
        T.eq(QuestPOIGetQuestIDByIndex(1), ids[1])
        T.eq(chosen, "QuestPOIGetQuestIDByIndex")
        C_QuestLog.SetMapForQuestPOIs(1412)
        T.eq(QuestPOIGetQuestIDByIndex(1), 71)
        T.eq(select("#", QuestPOIGetQuestIDByIndex(2)), 0)
        T.eq(select("#", QuestPOIGetQuestIDByIndex("1")), 0)
        T.eq(select("#", QuestPOIGetQuestIDByIndex(1, nil)), 0)
        ctx.character({ quests = {} })
        T.eq(select("#", QuestPOIGetQuestIDByIndex(1)), 0)
        T.eq(empty, 4)
    end, W.ERA)
end)

W.finish()
