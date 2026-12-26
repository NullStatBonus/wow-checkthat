local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era quest POI refresh exposes the selected map's live pins", function()
    W.ok(9, function(ctx)
        ctx.character({ quests = {
            { id = 7, title = "First", mapID = 1411, x = .4, y = .6 },
            { id = 8, title = "Second", mapID = 1412, x = .3, y = .5 },
        } })
        local first
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("QUEST_POI_UPDATE")
        frame:SetScript("OnEvent", function(_, _, ...)
            local map = C_QuestLog.GetMapForQuestPOIs()
            local pins = C_QuestLog.GetQuestsOnMap(map)
            first = { map, pins[1].questID, select("#", ...) }
        end)
        C_QuestLog.SetMapForQuestPOIs(1411)
        QuestPOIUpdateIcons()
        T.same(first, { 1411, 7, 0 })
        C_QuestLog.SetMapForQuestPOIs(1412)
        QuestPOIUpdateIcons()
        T.same(first, { 1412, 8, 0 })
    end, W.ERA)
end)

-- Level 10 ends such a chain, because Blizzard's quest map asks from the event (tests/test_level10_windows.lua). Level 9 keeps its answer.
test("a level 9 quest POI refresh inside its own event starts another one", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        W.ok(9, function()
            local count = 0
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("QUEST_POI_UPDATE")
            frame:SetScript("OnEvent", function()
                count = count + 1
                if count < 3 then QuestPOIUpdateIcons() end
            end)
            QuestPOIUpdateIcons()
            T.eq(count, 3)
        end, client)
    end
end)

finish()
