local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function monument()
    return { selectedID = 21, trophies = {
        { id = 21, lockCode = MATCH_CONDITION_SUCCESS, name = "First" },
        { id = 50, lockCode = MATCH_CONDITION_WRONG_ACHIEVEMENT, lockReason = 7, name = "Locked" },
        { id = 32, lockCode = MATCH_CONDITION_SUCCESS, name = "Last" },
    } }
end

test("Forever trophy selection uses IDs while the catalog uses indices", function()
    W.withState(9, function(ctx)
        local m, api = monument(), C_Trophy
        m.listResult, m.selectionResult, m.saveResult = true, true, true
        ctx.state({ garrison = { monument = m } })
        local events = W.watch("GARRISON_MONUMENT_LIST_LOADED", "GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED",
            "GARRISON_MONUMENT_REPLACED")
        api.MonumentLoadList()
        api.MonumentLoadSelectedTrophyID()
        T.eq(api.MonumentGetCount(), 3)
        T.same({ api.MonumentGetTrophyInfoByIndex(2) }, { 50, MATCH_CONDITION_WRONG_ACHIEVEMENT, 7, "Locked" })
        T.same({ api.MonumentGetTrophyInfoByIndex(3) }, { 32, MATCH_CONDITION_SUCCESS, nil, "Last" })
        T.eq(select("#", api.MonumentGetTrophyInfoByIndex(32)), 0)
        api.MonumentChangeAppearanceToTrophyID(50)
        T.eq(ctx.state().garrison.monument.previewID, 50)
        api.MonumentSaveSelection(50)
        T.eq(api.MonumentGetSelectedTrophyID(), 21)
        api.MonumentRevertAppearanceToSaved()
        T.eq(ctx.state().garrison.monument.previewID, 21)
        api.MonumentChangeAppearanceToTrophyID(32)
        api.MonumentSaveSelection(32)
        T.eq(api.MonumentGetSelectedTrophyID(), 32)
        T.eq(m.selectedID, 21)
        T.same(events, { "GARRISON_MONUMENT_LIST_LOADED|true", "GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED|true",
            "GARRISON_MONUMENT_REPLACED|true" })
        T.eq(C_AddOns.IsAddOnLoaded("Blizzard_GarrisonUI"), false)
    end, W.FOREVER)
end)

test("Forever trophy failure and missing outcomes never grant a selection", function()
    W.withState(9, function(ctx)
        local m, api = monument(), C_Trophy
        local events = W.watch("GARRISON_MONUMENT_LIST_LOADED", "GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED",
            "GARRISON_MONUMENT_REPLACED")
        ctx.state({ garrison = { monument = m } })
        api.MonumentLoadList()
        api.MonumentLoadSelectedTrophyID()
        api.MonumentSaveSelection(32)
        T.eq(api.MonumentGetSelectedTrophyID(), 21)
        T.same(events, {})
        m.listResult, m.selectionResult, m.saveResult = false, false, false
        ctx.state({ garrison = { monument = m } })
        api.MonumentLoadList()
        api.MonumentLoadSelectedTrophyID()
        api.MonumentSaveSelection(32)
        T.eq(api.MonumentGetSelectedTrophyID(), 21)
        T.same(events, { "GARRISON_MONUMENT_LIST_LOADED|false", "GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED|false",
            "GARRISON_MONUMENT_REPLACED|false" })
        m.trophies[2].id = 21
        T.raises(function() ctx.state({ garrison = { monument = m } }) end, "monument")
        T.eq(api.MonumentGetTrophyInfoByIndex(2), 50)
        ctx.state({ garrison = false })
        T.eq(select("#", api.MonumentGetCount()), 0)
    end, W.FOREVER)
end)

test("Forever replacement listeners see the new trophy and invalid snapshots preserve it", function()
    W.withState(9, function(ctx, st)
        local m, api = monument(), C_Trophy
        m.saveResult = true
        ctx.state({ garrison = { monument = m } })
        local seen
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("GARRISON_MONUMENT_REPLACED")
        frame:SetScript("OnEvent", function() seen = api.MonumentGetSelectedTrophyID() end)
        api.MonumentSaveSelection(32)
        T.eq(seen, 32)
        for _, key in ipairs({ "saveResult", "selectionResult", "listResult", "selectedID", "previewID" }) do
            local bad = monument()
            bad[key] = 99
            T.raises(function() ctx.state({ garrison = { monument = bad } }) end, "monument")
            T.eq(api.MonumentGetSelectedTrophyID(), 32)
        end
        local original, seenDefaults = st.onDefault, {}
        st.onDefault = function(name) seenDefaults[#seenDefaults + 1] = name end
        api.MonumentLoadList()
        ctx.state({ garrison = {} })
        api.MonumentGetCount()
        st.onDefault = original
        T.same(seenDefaults, { "C_Trophy.MonumentLoadList", "C_Trophy.MonumentGetCount" })
    end, W.FOREVER)
end)

test("Era has no trophy namespace", function()
    W.withState(9, function() T.eq(C_Trophy, nil) end, W.ERA)
end)

W.finish()
