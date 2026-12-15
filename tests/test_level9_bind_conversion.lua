local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever binding confirmation converts the selected item on accept", function()
    T.eq(W.ok(9, function(ctx)
        local bind = Enum.ItemBind.ToBnetAccountUntilEquipped
        ctx.character({ bags = { [0] = { slots = {
            { id = 2589, link = "item:2589:1", bindType = bind },
            { id = 2589, link = "item:2589:2", bindType = bind },
        } } } })
        local first = ItemLocation:CreateFromBagAndSlot(0, 1)
        local second = ItemLocation:CreateFromBagAndSlot(0, 2)
        local events = W.watch("CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM")
        C_Container.PickupContainerItem(0, 1)
        ctx.state({ bindConversion = { bagID = 0, slotIndex = 1 } })
        local popup = StaticPopup_Show("CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM")
        popup:GetButton1():Click()
        return W.J(events[1], #events, C_Item.IsBound(first),
            C_Item.IsBoundToAccountUntilEquip(first), C_Item.IsBoundToAccountUntilEquip(second))
    end, W.FOREVER), "returned [CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM|1|true|false|true]")
end)

test("Forever binding cancellation and replaced items cannot be converted", function()
    T.eq(W.ok(9, function(ctx)
        local bind = Enum.ItemBind.ToBnetAccountUntilEquipped
        local function seed()
            ctx.character({ bags = { [0] = { slots = { { id = 2589, bindType = bind } } } } })
        end
        seed()
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        C_Container.PickupContainerItem(0, 1)
        ctx.state({ bindConversion = { bagID = 0, slotIndex = 1 } })
        StaticPopup_Show("CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM"):GetButton2():Click()
        ConvertItemToBindToAccount()
        local cancelled = C_Item.IsBound(loc)
        ctx.state({ bindConversion = { bagID = 0, slotIndex = 1 } })
        seed()
        StaticPopup_Show("CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM"):GetButton1():Click()
        return W.J(cancelled, C_Item.IsBound(loc), C_Item.IsBoundToAccountUntilEquip(loc))
    end, W.FOREVER), "returned [false|false|true]")
end)

test("Era has no pending binding conversion API", function()
    T.eq(W.ok(9, function()
        return W.J(type(ConvertItemToBindToAccount), type(ClearPendingBindConversionItem))
    end, W.ERA), "returned [nil|nil]")
end)

W.finish()
