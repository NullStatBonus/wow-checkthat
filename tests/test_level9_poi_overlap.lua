local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " records POI overlap requests only when enabled", function()
        W.withState(9, function(ctx, st)
            local missing = {}
            st.onEmpty = function(name) missing[#missing + 1] = name end
            SetPOIIconOverlapDistance(1)
            T.eq(ctx.character().poiOverlapRequests, nil)
            T.raises(function() ctx.character({ quests = { tracePOIOverlap = 1 } }) end, "tracePOIOverlap")
            ctx.character({ quests = {
                tracePOIOverlap = true, { id = 7, title = "Pin", mapID = 1411, x = .4, y = .6 },
            } })
            local events = W.watch("QUEST_POI_UPDATE")
            SetPOIIconOverlapPushDistance("2")
            SetPOIIconOverlapDistance(1, nil)
            SetPOIIconOverlapPushDistance(-1)
            SetPOIIconOverlapDistance(1.5)
            T.same(missing, { "SetPOIIconOverlapDistance", "SetPOIIconOverlapPushDistance",
                "SetPOIIconOverlapDistance", "SetPOIIconOverlapPushDistance", "SetPOIIconOverlapDistance" })
            T.eq(select("#", SetPOIIconOverlapDistance(0)), 0)
            T.eq(select("#", SetPOIIconOverlapPushDistance(2)), 0)
            SetPOIIconOverlapDistance(3)
            T.same(ctx.character().poiOverlapRequests, {
                { api = "SetPOIIconOverlapDistance", index = 0 },
                { api = "SetPOIIconOverlapPushDistance", index = 2 },
                { api = "SetPOIIconOverlapDistance", index = 3 },
            })
            T.eq(ctx.character().quests[1].x, .4)
            T.same(events, {})
            T.eq(st.character.forReload().poiOverlapRequests, nil)
            ctx.character({ reset = true })
            T.eq(ctx.character().poiOverlapRequests, nil)
        end, toc)
    end)
end

W.finish()
