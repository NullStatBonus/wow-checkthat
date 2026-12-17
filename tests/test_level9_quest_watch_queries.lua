local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era quest watch changes display order without moving quest log rows", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ location = { mapID = 1411 }, quests = {
            { id = 10, title = "Far", watched = true, mapID = 1412 },
            { id = 11, title = "Near", watched = true, mapID = 1411 },
            { id = 12, title = "Unwatched", mapID = 1411 },
            { id = 13, title = "Other", watched = true, mapID = 1412 },
        } })
        assert(SortQuestWatches() == true)
        assert(GetQuestIndexForWatch(1) == 2 and GetQuestIndexForWatch(2) == 1)
        assert(not SortQuestWatches())
        ShiftQuestWatches(1, 3)
        assert(GetQuestIndexForWatch(1) == 4 and GetQuestIndexForWatch(2) == 1 and GetQuestIndexForWatch(3) == 2)
        RemoveQuestWatch(1)
        assert(GetQuestIndexForWatch(1) == 4 and GetQuestIndexForWatch(2) == 2)
        assert(SortQuestWatches() == true)
        ShiftQuestWatches(1, 5)
        assert(GetQuestWatchIndex(2) == 1 and GetQuestWatchIndex(3) == nil)
        assert(GetQuestLogTitle(1) == "Far")
        assert(not SortQuestWatches())
        return true
    end, W.ERA), "returned [true]")
end)

test("Era quest watch sorts fixture distances and keeps manual order through log removal", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ location = { mapID = 1411 }, quests = {
            { id = 20, title = "Earlier row" },
            { id = 21, title = "Farther", watched = true, mapID = 1411, distanceSq = 400 },
            { id = 22, title = "Near", watched = true, mapID = 1411, distanceSq = 100 },
            { id = 23, title = "Same distance", watched = true, mapID = 1411, distanceSq = 100 },
        } })
        assert(SortQuestWatches() == true)
        assert(GetQuestIndexForWatch(1) == 3 and GetQuestIndexForWatch(2) == 4 and GetQuestIndexForWatch(3) == 2)
        ShiftQuestWatches(1, 3)
        SelectQuestLogEntry(1)
        SetAbandonQuest()
        AbandonQuest()
        assert(GetQuestIndexForWatch(1) == 1 and GetQuestIndexForWatch(2) == 3 and GetQuestIndexForWatch(3) == 2)
        ShiftQuestWatches(2, 3)
        assert(GetQuestIndexForWatch(2) == 2 and GetQuestIndexForWatch(3) == 3)
        return true
    end, W.ERA), "returned [true]")
end)

test("Era quest offer opens only a visible quest row with an explicit offer popup", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = {
            { header = true, collapsed = true, title = "Hidden" },
            { id = 40, title = "Hidden quest" },
            { header = true, title = "Visible" },
            { id = 41, title = "A quest", autoAccept = true, fromAreaTrigger = true },
        } })
        local events = W.watch("QUEST_DETAIL")
        AddAutoQuestPopUp(40, "OFFER")
        AddAutoQuestPopUp(41, "COMPLETE")
        ShowQuestOffer(1)
        ShowQuestOffer(3)
        assert(#events == 0)
        RemoveAutoQuestPopUp(41)
        AddAutoQuestPopUp(41, "OFFER")
        ShowQuestOffer(41)
        assert(#events == 0)
        ShowQuestOffer(3)
        assert(#events == 1 and GetQuestID() == 41 and GetTitleText() == "A quest")
        assert(GetNumAutoQuestPopUps() == 2 and GetNumQuestLogEntries() == 3)
        return true
    end, W.ERA), "returned [true]")
end)

W.both("quest special items return charges and completion visibility by visible row", function(ctx)
    ctx.character({ quests = {
        { header = true, collapsed = true, title = "Hidden" },
        { id = 10, title = "Hidden item", specialItem = 81 },
        { header = true, title = "Visible" },
        { id = 11, title = "Visible item", specialItem = {
            id = 82, texture = 123, count = 2, charges = 0, showItemWhenComplete = true,
        } },
        { id = 12, title = "Older fixture", specialItem = { id = 83, count = 3 } },
        { id = 13, title = "No item" },
    } })
    local link, texture, charges, show = GetQuestLogSpecialItemInfo(3)
    assert(type(link) == "string" and texture == 123 and charges == 0 and show == true)
    assert(select(3, GetQuestLogSpecialItemInfo(4)) == 3)
    assert(select("#", GetQuestLogSpecialItemInfo(2)) == 0)
    assert(select("#", GetQuestLogSpecialItemInfo(5)) == 0)
    local ok, why = pcall(ctx.character, { quests = {
        { title = "Invalid", specialItem = { id = 84, charges = -1 } },
    } })
    assert(not ok and why:find("quest.specialItem.charges", 1, true))
    return true
end, "returned [true]")

W.finish()
