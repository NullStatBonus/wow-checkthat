local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever records initialization of an explicit item interaction", function()
    T.eq(W.withState(9, function(ctx, st)
        local state = st.capi.get()
        local api = C_ItemInteraction
        api.InitializeFrame()
        local idle = state.itemInteractionInitializeRequested == nil
        ctx.state({ itemInteraction = { info = { titleText = "Convert" } } })
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.ItemInteraction },
            bags = { [0] = { slots = { 90 } } } })
        local item = ItemLocation:CreateFromBagAndSlot(0, 1)
        api.SetPendingItem(item)
        api.InitializeFrame()
        local seen = W.watch("ITEM_INTERACTION_ITEM_SELECTION_UPDATED")
        api.ClearPendingItem()
        ctx.advance(0)
        return W.J(idle, state.itemInteractionInitializeRequested, #seen, C_Item.GetItemID(item))
    end, W.FOREVER), "returned [true|true|1|90]")
end)

test("Forever scrap requests preserve the bag item and pending slot", function()
    T.eq(W.withState(9, function(ctx, st)
        local state, api = st.capi.get(), C_ScrappingMachineUI
        api.ScrapItems()
        local idle = state.scrappingMachineRequest == nil
        ctx.state({ scrappingMachine = { name = "Recycler", spellID = 42 } })
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.ScrappingMachine },
            bags = { [0] = { slots = { { id = 90, scrappable = true } } } } })
        C_Container.PickupContainerItem(0, 1)
        api.DropPendingScrapItemFromCursor(0)
        ctx.advance(0)
        local seen = W.watch("SCRAPPING_MACHINE_ITEM_REMOVED", "UNIT_SPELLCAST_START")
        api.ScrapItems()
        local scrap = state.scrappingMachineRequest
        api.RemoveCurrentScrappingItem()
        ctx.advance(0)
        return W.J(idle, scrap, state.scrappingMachineRequest, api.HasScrappableItems(), #seen,
            C_Container.GetContainerItemID(0, 1))
    end, W.FOREVER), "returned [true|scrap|removeCurrent|true|0|90]")
end)

finish()
