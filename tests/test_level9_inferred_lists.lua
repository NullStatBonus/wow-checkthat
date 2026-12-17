local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("scenario count follows only the supplied scenario choice catalog on each client", function()
    for _, client in ipairs({W.ERA, W.FOREVER}) do
        W.withState(9, function(ctx, st)
            local chosen = {}
            st.onChosen = function(name, method)
                if name == "GetNumScenarios" then chosen[#chosen + 1] = {name, method} end
            end
            T.eq(select("#", GetNumScenarios()), 0)
            ctx.character({lfg = {dungeons = {[91] = {}, [92] = {}, [93] = {}},
                scenarioChoiceOrder = {93, 91}, randomScenarios = {92}}})
            T.eq(GetNumScenarios(), 2)
            T.eq(GetNumRandomScenarios(), 1)
            T.eq(select("#", GetNumScenarios(nil)), 0)
            ctx.character({lfg = {scenarioChoiceOrder = {}}})
            T.eq(GetNumScenarios(), 0)
            T.same(chosen, {{"GetNumScenarios", "inferred"}, {"GetNumScenarios", "inferred"}})
        end, client)
    end
end)

test("Forever treasure picker counts explicit rows and preserves supplied positional results", function()
    W.withState(9, function(ctx, st)
        local chosen = {}
        st.onChosen = function(name, method)
            if name == "GetNumTreasurePickerItems" or name == "GetTreasurePickerItemInfo" then chosen[#chosen + 1] = {name, method} end
        end
        T.eq(select("#", GetNumTreasurePickerItems()), 0)
        ctx.character({quests = {treasurePicker = {questID = 71, items = {
            {n = 1, 35}, {n = 4, 49, [3] = false},
        }}}})
        T.eq(GetNumTreasurePickerItems(), 2)
        T.eq(GetTreasurePickerItemInfo(1, 71), 35)
        T.eq(select("#", GetTreasurePickerItemInfo(2)), 4)
        local a, b, c, d = GetTreasurePickerItemInfo(2)
        T.eq(a, 49)
        T.eq(b, nil)
        T.eq(c, false)
        T.eq(d, nil)
        T.eq(select("#", GetTreasurePickerItemInfo(1, 72)), 0)
        T.eq(select("#", GetTreasurePickerItemInfo(3)), 0)
        T.same(chosen, {{"GetNumTreasurePickerItems", "inferred"}, {"GetTreasurePickerItemInfo", "inferred"},
            {"GetTreasurePickerItemInfo", "inferred"}, {"GetTreasurePickerItemInfo", "inferred"}})
        T.raises(function()
            ctx.character({quests = {treasurePicker = {questID = 71, items = {{n = 1, [2] = 72}}}}})
        end, "tuple")
        T.eq(GetNumTreasurePickerItems(), 2)
    end, W.FOREVER)
end)

test("Forever task POIs fill only explicitly ordered eligible IDs on the chosen map", function()
    W.withState(9, function(ctx, st)
        local chosen = {}
        st.onChosen = function(name, method)
            if name == "GetTaskPOIs" then chosen[#chosen + 1] = {name, method} end
        end
        local output = {}
        GetTaskPOIs(output)
        T.same(output, {})
        ctx.character({quests = {
            taskPOIOrder = {[1411] = {73, 72, 76, 71, 74, 75}},
            {id = 71, title = "First task", isTask = true, mapID = 1411, x = .2, y = .3},
            {id = 72, title = "Ordinary quest", mapID = 1411, x = .2, y = .3},
            {id = 73, title = "Second task", isTask = true, mapID = 1411, x = .3, y = .4},
            {id = 74, title = "Different map", isTask = true, mapID = 1412, x = .2, y = .3},
            {id = 75, title = "Expired", isTask = true, mapID = 1411, x = .3, y = .4, timeLeft = 0},
            {id = 76, title = "No position", isTask = true, mapID = 1411},
        }})
        C_QuestLog.SetMapForQuestPOIs(1411)
        T.eq(select("#", GetTaskPOIs(output)), 0)
        T.same(output, {73, 71})
        T.eq(select("#", GetTaskPOIs()), 0)
        C_QuestLog.SetMapForQuestPOIs(1412)
        local other = {}
        GetTaskPOIs(other)
        T.same(other, {})
        T.same(chosen, {{"GetTaskPOIs", "inferred"}})
    end, W.FOREVER)
end)

test("Era leaves the Forever picker and task POI globals absent", function()
    W.withState(9, function()
        T.eq(GetNumTreasurePickerItems, nil)
        T.eq(GetTreasurePickerItemInfo, nil)
        T.eq(GetTaskPOIs, nil)
    end, W.ERA)
end)

finish()
