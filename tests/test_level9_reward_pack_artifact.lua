local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever reward packs distinguish artifact power from an absent reward", function()
    W.ok(9, function(ctx)
        ctx.character({ pvp = { rewardPacks = {
            [81] = { artifactPower = 125, money = 25 }, [82] = { artifactPower = 0 }, [83] = { money = 50 },
        } } })
        T.eq(GetRewardPackArtifactPower(81), 125)
        T.eq(GetRewardPackArtifactPower(82), 0)
        T.eq(GetRewardPackArtifactPower(83), nil)
        T.eq(GetRewardPackArtifactPower(84), nil)
        T.raises(function()
            ctx.character({ pvp = { rewardPacks = { [81] = { artifactPower = -1 } } } })
        end, "reward pack artifactPower")
        T.eq(GetRewardPackArtifactPower(81), 125)
        ctx.character({ pvp = false })
        T.eq(GetRewardPackArtifactPower(81), nil)
    end, W.FOREVER)
    W.ok(9, function() T.eq(GetRewardPackArtifactPower, nil) end, W.ERA)
end)

W.finish()
