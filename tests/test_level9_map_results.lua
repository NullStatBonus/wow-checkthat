local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    local name, toc = unpack(client)
    test(name .. " map groups agree with current CTProbe return counts", function()
        W.withRealData()
        local groups = H.measuredValues(name)["C_Map.GetMapGroupID"]
        W.final(function(ctx, st)
            local checked = 0
            for key, sample in pairs(groups) do
                if sample.build == st.surface.build and tonumber(key) then
                    T.eq(select("#", C_Map.GetMapGroupID(tonumber(key))), sample.n, key)
                    checked = checked + 1
                end
            end
            T.ok(checked >= (name == "era" and 52 or 57))
            ctx.state({ mapGroups = { [1411] = 42 } })
            T.eq(C_Map.GetMapGroupID(1411), 42)
        end, toc)
    end)

    test(name .. " unknown maps return nothing but known leaves return an empty child list", function()
        W.ok(9, function()
            T.eq(select("#", C_Map.GetMapChildrenInfo(1)), 0, "children")
            T.eq(select("#", C_Map.GetMapInfo(1)), 0, "map")
            T.eq(select("#", C_Map.GetMapRectOnMap(1414, 1)), 0, "rectangle")
            T.same(C_Map.GetMapChildrenInfo(1453), {})
            T.ok(#C_Map.GetMapChildrenInfo(1414) > 0)
            T.eq(C_Map.GetMapInfo(1414).mapID, 1414)
            T.eq(select("#", C_Map.GetMapRectOnMap(1454, 1414)), 4)
        end, toc)
        W.ok(8, function()
            T.eq(select("#", C_Map.GetMapInfo(1)), 1)
            T.eq(select("#", C_Map.GetMapRectOnMap(1414, 1)), 1)
            T.same(C_Map.GetMapChildrenInfo(1), {})
        end, toc)
    end)
end
W.finish()
