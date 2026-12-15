local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("toy acquisition reports new IDs once in stable order", function(ctx)
    local events = W.watch("NEW_TOY_ADDED")
    local function own(toys) ctx.character({ player = { toys = toys } }) end
    own({ [4] = true })
    own({ [7] = true, [2] = true, [4] = true })
    T.eq(PlayerHasToy(7), true)
    own({ [7] = true })
    own({ [7] = true })
    T.same(events, { "NEW_TOY_ADDED|2", "NEW_TOY_ADDED|7" })
end, "returned []", nil, true)

W.both("custom set changes exclude invalid and unchanged writes", function(ctx)
    local events = W.watch("TRANSMOG_CUSTOM_SETS_CHANGED")
    local t = C_TransmogCollection
    local id = t.NewCustomSet("A", 1, {})
    t.RenameCustomSet(id, " ")
    t.RenameCustomSet(id, "A")
    t.ModifyCustomSet(id, {})
    ctx.advance(0)
    T.eq(#events, 1)
    t.RenameCustomSet(id, "B")
    T.eq(t.GetCustomSetInfo(id), "B")
    t.ModifyCustomSet(id, { [1] = { appearanceID = 8 } })
    t.DeleteCustomSet(id)
    t.DeleteCustomSet(id)
    ctx.advance(0)
    T.eq(#events, 4)
end, "returned []", nil, true)

W.both("appearance changes refresh the collection once per snapshot", function(ctx)
    local events = W.watch("TRANSMOG_COLLECTION_UPDATED", "TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED")
    local sources = {}
    local function update() ctx.state({ transmog = { sources = sources } }) end
    update()
    sources[5] = { isCollected = true, visualID = 7, isCosmetic = true }
    sources[3] = { isCollected = true, visualID = 7 }
    update()
    update()
    sources[3].isCollected = false
    update()
    if select(4, GetBuildInfo()) == 16001 then
        T.eq(table.remove(events, 1), "TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED|5")
    end
    T.same(events, { "TRANSMOG_COLLECTION_UPDATED", "TRANSMOG_COLLECTION_UPDATED" })
end, "returned []", nil, true)

W.both("research site changes refresh once across maps", function(ctx)
    local events = W.watch("RESEARCH_ARTIFACT_DIG_SITE_UPDATED")
    local maps = { [1] = { digSites = {} }, [2] = { digSites = {} } }
    local function update() ctx.character({ location = { maps = maps } }) end
    update()
    maps[1].digSites[1] = { researchSiteID = 7 }
    maps[2].digSites[1] = { researchSiteID = 8 }
    update()
    T.eq(C_ResearchInfo.GetDigSitesForMap(1)[1].researchSiteID, 7)
    update()
    maps[1].digSites = {}
    update()
    T.same(events, { "RESEARCH_ARTIFACT_DIG_SITE_UPDATED", "RESEARCH_ARTIFACT_DIG_SITE_UPDATED" })
end, "returned []", nil, true)

W.finish()
