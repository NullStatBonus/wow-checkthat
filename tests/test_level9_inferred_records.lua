local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ "era", "forever" }) do
    local toc = client == "era" and W.ERA or W.FOREVER
    test(client .. " reward results are indexed within one achievement and keep nil positions", function()
        W.withState(9, function(ctx, st)
            local chosen, empty = {}, {}
            st.onChosen = function(name, source) chosen[name] = source end
            st.onEmpty = function(name) empty[name] = true end
            ctx.character({ achievements = { available = true,
                [11] = { rewardResults = { { n = 1, "title" }, { n = 4, [2] = { item = 42 } } } },
                [12] = { numRewards = 2 },
            } })
            T.eq(GetAchievementNumRewards(11), 2)
            T.eq(GetAchievementReward(11, 1), "title")
            local first, second = GetAchievementReward(11, 2)
            T.eq(first, nil)
            T.eq(second.item, 42)
            second.item = 3
            T.eq(select(2, GetAchievementReward(11, 2)).item, 42)
            T.eq(select("#", GetAchievementReward(11, 2)), 4)
            T.eq(chosen.GetAchievementReward, "inferred")
            T.eq(select("#", GetAchievementReward(11, 3)), 0)
            T.eq(select("#", GetAchievementReward(12, 1)), 0)
            T.eq(select("#", GetAchievementReward(11, 1, 2)), 0)
            T.eq(empty.GetAchievementReward, true)
            for _, row in ipairs({ { n = 1, [2] = 4 }, { n = -1 }, { n = 0.5 }, { n = 65 }, {} }) do
                T.raises(function()
                    ctx.character({ achievements = { [11] = { rewardResults = { row } } } })
                end, "rewardResults")
            end
            T.raises(function()
                ctx.character({ achievements = { [11] = { numRewards = 2, rewardResults = {} } } })
            end, "rewardResults")
            T.eq(GetAchievementNumRewards(11), 2)
            ctx.character({ achievements = {} })
            T.eq(select("#", GetAchievementReward(11, 2)), 0)
        end, toc)
    end)

    test(client .. " member rows follow the current role check only", function()
        W.withState(9, function(ctx, st)
            local seen
            st.onChosen = function(name, source) if name == "GetLFGRoleUpdateMember" then seen = source end end
            ctx.character({ lfg = { roleCheck = { members = { {}, { roleResult = { n = 3, "B", false } } } } } })
            T.eq(select(3, GetLFGRoleUpdate()), 2)
            T.eq(select("#", GetLFGRoleUpdateMember(1)), 0)
            T.eq(select("#", GetLFGRoleUpdateMember(2)), 3)
            T.same({ GetLFGRoleUpdateMember(2) }, { "B", false })
            T.eq(seen, "inferred")
            T.eq(select("#", GetLFGRoleUpdateMember(3)), 0)
            ctx.character({ lfg = {} })
            T.eq(select("#", GetLFGRoleUpdateMember(2)), 0)
        end, toc)
    end)
end

test("Forever archaeology icon indices belong to one snapshot", function()
    W.withState(9, function(ctx, st)
        local seen
        st.onChosen = function(name, source) if name == "ArchaeologyGetIconInfo" then seen = source end end
        ctx.state({ archaeology = { races = {}, iconResults = { { n = 2, 9 }, { n = 1, 10 } } } })
        T.eq(ArchaeologyGetIconInfo(2), 10)
        T.eq(select("#", ArchaeologyGetIconInfo(1)), 2)
        T.eq(seen, "inferred")
        T.eq(select("#", ArchaeologyGetIconInfo(0)), 0)
        T.raises(function() ctx.state({ archaeology = { races = {}, iconResults = { {} } } }) end, "iconResults")
        T.eq(ArchaeologyGetIconInfo(1), 9)
        ctx.state({ archaeology = false })
        T.eq(select("#", ArchaeologyGetIconInfo(1)), 0)
    end, W.FOREVER)
    W.ok(9, function() assert(ArchaeologyGetIconInfo == nil) end, W.ERA)
end)

finish()
