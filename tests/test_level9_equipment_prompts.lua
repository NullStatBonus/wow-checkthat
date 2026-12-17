local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("equipment warnings keep the item pending until accepted", function(ctx)
    ctx.character({ bags = { [0] = { slots = {
        { id = 9101, equipLoc = "INVTYPE_CHEST", purchase = { money = 5, refundSeconds = 60 } },
        { id = 9102, equipLoc = "INVTYPE_CHEST", bound = true, tradeable = true },
    } } }, equipment = {} })
    local events = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("EQUIP_BIND_REFUNDABLE_CONFIRM")
    frame:RegisterEvent("EQUIP_BIND_TRADEABLE_CONFIRM")
    frame:SetScript("OnEvent", function(_, event, slot, ...)
        assert(slot == 5)
        local location = ...
        if ConvertItemToBindToAccount then
            local bag, index = location:GetBagAndSlot()
            assert(bag == 0 and index == #events + 1)
        else
            assert(select("#", ...) == 0)
        end
        events[#events+1] = event
    end)
    C_Item.EquipItemByName(9101, 5)
    ctx.advance(0)
    assert(not GetInventoryItemID("player", 5))
    CancelPendingEquip(5)
    EquipPendingItem(5)
    assert(C_Item.CanBeRefunded(ItemLocation:CreateFromBagAndSlot(0, 1)))
    C_Item.EquipItemByName(9102, 5)
    ctx.advance(0)
    assert(not GetInventoryItemID("player", 5))
    EquipPendingItem(5)
    assert(GetInventoryItemID("player", 5) == 9102 and ctx.character().equipment[5].tradeable == false)
    frame:UnregisterAllEvents()
    return table.concat(events, ",")
end, "returned [EQUIP_BIND_REFUNDABLE_CONFIRM,EQUIP_BIND_TRADEABLE_CONFIRM]")

W.both("server inventory overflow is an explicit notice", function(ctx)
    local events = W.watch("BAG_OVERFLOW_WITH_FULL_INVENTORY")
    ctx.character({ itemNotifications = { overflow = true } })
    ctx.character({ itemNotifications = { overflow = false } })
    return table.concat(events, ",")
end, "returned [BAG_OVERFLOW_WITH_FULL_INVENTORY]")

W.both("only a live refund window requires acceptance", function(ctx)
    ctx.character({ bags = { [0] = { slots = {
        { id = 9103, equipLoc = "INVTYPE_CHEST", purchase = { money = 5, refundSeconds = 60 } },
        { id = 9104, equipLoc = "INVTYPE_CHEST", purchase = { money = 5, refundSeconds = 0 } },
    } } }, equipment = {} })
    local seen = W.watch("EQUIP_BIND_REFUNDABLE_CONFIRM")
    C_Item.EquipItemByName(9103, 5)
    ctx.advance(0)
    assert(#seen == 1)
    EquipPendingItem(5)
    local item = ctx.character().equipment[5]
    assert(item.id == 9103 and item.bound and not item.purchase)
    C_Item.EquipItemByName(9104, 5)
    ctx.advance(0)
    return W.J(#seen, (GetInventoryItemID("player", 5)))
end, "returned [1|9104]")

W.finish()
