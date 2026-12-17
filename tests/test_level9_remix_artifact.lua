local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever artifact details preserve optional tuple positions and isolate the open selection", function()
    W.withState(9, function(ctx)
        local api = C_RemixArtifactUI
        local current = { itemID = 12, specIndex = 2, traitTreeID = 31, artifactAppearanceID = 7,
            appearanceModID = 0, altItemAppearanceID = 41, altOnTop = true,
            art = { textureKit = "bronze", titleName = "Hourglass", uiModelSceneID = 3, spellVisualKitID = 4 } }
        ctx.state({ progression = { remixArtifact = { current = current, slots = { [16] = true, [17] = false },
            appearances = { [7] = { uiCameraID = 8, altHandUICameraID = 9 } } } } })
        current.itemID = 99
        T.eq(api.GetCurrArtifactItemID(), 12)
        T.eq(api.GetCurrItemSpecIndex(), 2)
        T.eq(api.GetCurrTraitTreeID(), 31)
        T.eq(select("#", api.GetArtifactItemInfo()), 7)
        T.same({ api.GetArtifactItemInfo() }, { 12, nil, 7, 0, nil, 41, true })
        T.same({ api.GetAppearanceInfoByID(7) }, { 8, 9 })
        T.eq(select("#", api.GetAppearanceInfoByID(6)), 0)
        local art = api.GetArtifactArtInfo()
        art.titleName = "Changed"
        T.same(api.GetArtifactArtInfo(), current.art)
        T.eq(select("#", api.ClearRemixArtifactItem()), 0)
        T.eq(api.GetCurrArtifactItemID(), nil)
        T.eq(api.GetCurrTraitTreeID(), nil)
        T.eq(api.GetCurrItemSpecIndex(), nil)
        T.eq(select("#", api.GetArtifactItemInfo()), 0)
        T.eq(select("#", api.GetArtifactArtInfo()), 0)
        T.same({ api.GetAppearanceInfoByID(7) }, { 8, 9 })
        T.eq(api.ItemInSlotIsRemixArtifact(16), true)
        T.eq(api.ItemInSlotIsRemixArtifact(17), false)
        T.eq(PlayerIsTimerunning(), false)
    end, W.FOREVER)
end)

test("Forever artifact snapshots validate before replacement and reset to unresolved defaults", function()
    W.withState(9, function(ctx, st)
        local api = C_RemixArtifactUI
        local function set(row) ctx.state({ progression = { remixArtifact = row } }) end
        set({ slots = { [16] = true } })
        for _, bad in ipairs({ { slots = { [16] = 1 } }, { current = { itemID = 1 } },
            { appearances = { [5] = {} } }, { current = "bad" } }) do
            T.raises(function() set(bad) end, "remixArtifact")
            T.eq(api.ItemInSlotIsRemixArtifact(16), true)
        end
        ctx.state({ progression = false })
        local seen, original = {}, st.onDefault
        st.onDefault = function(path) seen[#seen + 1] = path end
        T.eq(select("#", api.ItemInSlotIsRemixArtifact(16)), 0)
        T.same({ api.GetArtifactItemInfo() }, { 0, nil, 0, 0, nil, nil, false })
        T.eq(select("#", api.GetAppearanceInfoByID(7)), 2)
        T.same(seen, { "C_RemixArtifactUI.ItemInSlotIsRemixArtifact", "C_RemixArtifactUI.GetArtifactItemInfo",
            "C_RemixArtifactUI.GetAppearanceInfoByID" })
        st.onDefault = original
    end, W.FOREVER)
end)

test("Era has no Remix artifact namespace", function()
    W.withState(9, function() T.eq(C_RemixArtifactUI, nil) end, W.ERA)
end)

W.finish()
