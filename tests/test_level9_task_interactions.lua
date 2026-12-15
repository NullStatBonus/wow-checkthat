local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("level 9 Forever checks garrison ability results for the exact item on the cursor", function()
    W.ok(9, function(ctx)
        local result = Enum.FollowerAbilityCastResult
        ctx.character({ bags = { [0] = { slots = {
            { id = 101, followerAbilityCastResults = {
                ["0x01"] = { [31] = result.Success, [32] = result.InvalidFollowerType },
            } },
            101,
        } } } })
        assert(ItemCanTargetGarrisonFollowerAbility(0, 0) == false)
        C_Container.PickupContainerItem(0, 1)
        assert(ItemCanTargetGarrisonFollowerAbility(0, 0))
        local accepted, code = ItemCanTargetGarrisonFollowerAbility("0x01", 31)
        assert(accepted and code == result.Success)
        local denied, reason = ItemCanTargetGarrisonFollowerAbility("0x01", 32)
        assert(denied == false and reason == result.InvalidFollowerType)
        assert(ItemCanTargetGarrisonFollowerAbility("0x02", 31) == false)
        assert(ItemCanTargetGarrisonFollowerAbility("0x01", 99) == false)
        assert(GetCursorInfo() == "item" and C_Container.GetContainerItemID(0, 1) == 101)
        ClearCursor()
        C_Container.PickupContainerItem(0, 2)
        assert(ItemCanTargetGarrisonFollowerAbility(0, 0) == false)
        ClearCursor()
        assert(ItemCanTargetGarrisonFollowerAbility("0x01", 31) == false)
    end, W.FOREVER)
end)

test("level 9 Forever validates item follower ability results", function()
    W.ok(9, function(ctx)
        T.raises(function()
            ctx.character({ bags = { [0] = { slots = {
                { id = 101, followerAbilityCastResults = { ["0x01"] = { [31] = "allowed" } } },
            } } } })
        end, "FollowerAbilityCastResult")
    end, W.FOREVER)
end)

W.finish()
