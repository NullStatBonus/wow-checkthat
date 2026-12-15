local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Runeforge records eligible craft and upgrade requests without changing items", function()
    W.withState(9, function(ctx, st)
        local state, api = st.capi.get(), C_LegendaryCrafting
        local kind = Enum.PlayerInteractionType.LegendaryCrafting
        ctx.state({ runeforge = { modifiers = { 101, 102 }, powers = {
            [11] = { state = Enum.RuneforgePowerState.Available },
        } } })
        ctx.character({ bags = { [0] = { slots = {
            { id = 90, runeforge = { validBase = true } },
            { id = 91, runeforge = { legendary = true, upgrades = { [92] = {} } } },
            { id = 92 },
        } } } })
        local base = ItemLocation:CreateFromBagAndSlot(0, 1)
        local legendary = ItemLocation:CreateFromBagAndSlot(0, 2)
        local upgrade = ItemLocation:CreateFromBagAndSlot(0, 3)
        local desc = api.MakeRuneforgeCraftDescription(base, 11, { 101, 102 })
        api.CraftRuneforgeLegendary(desc)
        T.eq(state.runeforgeRequest, nil)
        ctx.character({ interaction = { type = kind, runeforgeIsUpgrade = false } })
        api.UpgradeRuneforgeLegendary(legendary, upgrade)
        T.eq(state.runeforgeRequest, nil)
        api.CraftRuneforgeLegendary(desc)
        desc.modifiers[1] = 999
        T.same(state.runeforgeRequest, { kind = "craft", baseGUID = C_Item.GetItemGUID(base),
            runeforgePowerID = 11, modifiers = { 101, 102 } })
        api.CraftRuneforgeLegendary(desc)
        T.eq(state.runeforgeRequest.modifiers[1], 101)
        ctx.character({ interaction = { type = kind, runeforgeIsUpgrade = true } })
        api.UpgradeRuneforgeLegendary(legendary, upgrade)
        T.same(state.runeforgeRequest, { kind = "upgrade", baseGUID = C_Item.GetItemGUID(legendary),
            upgradeGUID = C_Item.GetItemGUID(upgrade) })
        T.eq(C_Item.GetItemID(base), 90)
        T.eq(C_Item.GetItemID(legendary), 91)
        T.eq(C_Item.GetItemID(upgrade), 92)
    end, W.FOREVER)
end)

test("Era Reforge records only a configured option or restore request", function()
    W.withState(9, function(ctx, st)
        local state, api = st.capi.get(), C_Reforge
        ctx.character({ bags = { [0] = { slots = { { id = 90, reforge = { index = 18, options = {
            { reforgeID = 19, srcStatName = "Haste", srcStat = 10, srcStatReduction = 12,
                dstStatName = "Crit", dstStat = 11, dstStatAddition = 12 },
        } } } } } } })
        api.ReforgeItem(19)
        T.eq(state.reforgeRequest, nil)
        C_Container.PickupContainerItem(0, 1)
        api.SetReforgeFromCursorItem()
        api.ReforgeItem(13)
        T.eq(state.reforgeRequest, nil)
        api.ReforgeItem(19)
        local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 1))
        T.same(state.reforgeRequest, { optionID = 19, itemGUID = guid })
        api.ReforgeItem(-1)
        T.same(state.reforgeRequest, { optionID = -1, itemGUID = guid })
        T.eq(api.GetReforgeItemInfo(), 18)
        T.eq(C_Container.GetContainerItemID(0, 1), 90)
    end, W.ERA)
end)

finish()
