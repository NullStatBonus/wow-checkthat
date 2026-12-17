local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("scene data refreshes once after a changed snapshot and excludes unrelated cameras", function(ctx)
    local f, seen = CreateFrame("Frame"), {}
    f:RegisterEvent("UI_MODEL_SCENE_INFO_UPDATED")
    f:SetScript("OnEvent", function(_, _, ...)
        T.eq(select("#", ...), 0)
        local kind = C_ModelInfo.GetModelSceneInfoByID(4)
        local actor = C_ModelInfo.GetModelSceneActorInfoByID(7)
        seen[#seen + 1] = W.J(kind, actor and actor.name)
    end)
    local data = { scenes = { [4] = { modelSceneType = 1, modelActorsIDs = { 7 } } }, actors = { [7] = { name = "A" } } }
    ctx.state({ modelInfo = data })
    data.uiCameras = { [9] = { animID = 1 } }
    ctx.state({ modelInfo = data })
    data.scenes[4].modelSceneType, data.actors[7].name = 2, "B"
    ctx.state({ modelInfo = data })
    data.cameras = { [2] = { zoomDistance = 3 } }
    ctx.state({ modelInfo = data })
    ctx.state({ modelInfo = false })
    ctx.state({ modelInfo = false })
    T.same(seen, { "1|A", "2|B", "2|B", "nil|nil" })
    return true
end, "returned [true]")

W.both("club streams become readable by club ID when pending data arrives", function(ctx)
    local seen, f = {}, CreateFrame("Frame")
    f:RegisterEvent("CLUB_STREAMS_LOADED")
    f:SetScript("OnEvent", function(_, _, id, ...)
        T.eq(select("#", ...), 0)
        seen[#seen + 1] = W.J(id, #C_Club.GetStreams(id))
    end)
    local function clubs(...)
        ctx.character({ social = { clubsEnabled = true, clubs = { ... } } })
    end
    clubs({ clubId = 7, streamsPending = true }, { clubId = 8, streamsPending = true })
    T.eq(#C_Club.GetStreams(7), 0)
    clubs({ clubId = 8, streams = {} }, { clubId = 7, streams = { { streamId = 1 } } })
    clubs({ clubId = 7, streams = {} }, { clubId = 9, streams = {} })
    clubs({ clubId = 9, streamsPending = true })
    clubs({ clubId = 10, streams = {} })
    T.same(seen, { "8|0", "7|1" })
    T.raises(function() clubs({ clubId = 7, streamsPending = 1 }) end, "streamsPending")
    return true
end, "returned [true]")

W.finish()
