local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J, watch = W.ok, W.J, W.watch

test("Forever legacy archaeology reads blob IDs from the map most recently updated", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { maps = {
            [20] = { digSites = { { researchSiteID = 1, poiBlobID = 100 }, { researchSiteID = 2, poiBlobID = 200 } } },
            [30] = { digSites = { { researchSiteID = 3, poiBlobID = 300 } } },
        } } })
        local idle = ArcheologyGetVisibleBlobID(1)
        local total = ArchaeologyMapUpdateAll(20)
        local first, second = ArcheologyGetVisibleBlobID(1), ArcheologyGetVisibleBlobID(2)
        ArchaeologyMapUpdateAll(30)
        return J(idle, total, first, second, ArcheologyGetVisibleBlobID(1), ArcheologyGetVisibleBlobID(2))
    end, W.FOREVER), "returned [nil|2|100|200|300]")
end)

test("Forever scrap validation removes stale slots and closes the matching interaction", function()
    T.eq(ok(9, function(ctx)
        local s, b = C_ScrappingMachineUI, C_Container
        local kind = Enum.PlayerInteractionType.ScrappingMachine
        ctx.state({ scrappingMachine = { name = "Recycler", spellID = 42 } })
        ctx.character({ interaction = { type = kind }, bags = { [0] = { slots = { { id = 90, scrappable = true } } } } })
        b.PickupContainerItem(0, 1)
        s.DropPendingScrapItemFromCursor(0)
        ctx.advance(0)
        local events = watch("SCRAPPING_MACHINE_ITEM_REMOVED", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
        ctx.character({ bags = { [0] = { slots = { 91 } } } })
        s.ValidateScrappingList()
        s.ValidateScrappingList()
        ctx.advance(0)
        s.CloseScrappingMachine()
        ctx.advance(0)
        return J(s.GetScrappingMachineName(), s.GetScrapSpellID(), b.GetContainerItemID(0, 1), s.HasScrappableItems(),
            C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind), table.concat(events, ","))
    end, W.FOREVER), "returned [Recycler|42|91|false|false|SCRAPPING_MACHINE_ITEM_REMOVED|0,PLAYER_INTERACTION_MANAGER_FRAME_HIDE|40]")
end)

test("Forever Runeforge uses copied explicit options and the configured candidate item", function()
    T.eq(ok(9, function(ctx)
        local api = C_LegendaryCrafting
        ctx.state({ runeforge = { craftSpellID = 45, currencies = { 12 }, modifiers = { 89 } } })
        ctx.character({ bags = { [0] = { slots = {
            { id = 90, runeforge = { legendary = true, components = { powerID = 18, modifiers = { 91 } },
                preview = { itemGUID = "Item-1", itemLevel = 75, itemName = "Preview" },
                upgrades = { [91] = { { currencyID = 12, amount = 10 } } } } },
            { id = 91 }, { id = 92 },
        } } } })
        local base = ItemLocation:CreateFromBagAndSlot(0, 1)
        local upgrade = ItemLocation:CreateFromBagAndSlot(0, 2)
        local other = ItemLocation:CreateFromBagAndSlot(0, 3)
        api.GetRuneforgeLegendaryCurrencies()[1] = 99
        api.GetRuneforgeLegendaryComponentInfo(base).modifiers[1] = 99
        api.GetRuneforgeLegendaryUpgradeCost(base, upgrade)[1].amount = 99
        return J(api.GetRuneforgeLegendaryCraftSpellID(), api.GetRuneforgeLegendaryCurrencies()[1], api.GetRuneforgeModifiers()[1],
            api.GetRuneforgeLegendaryComponentInfo(base).modifiers[1], api.GetRuneforgeItemPreviewInfo(base).itemName,
            api.IsUpgradeItemValidForRuneforgeLegendary(base, upgrade), api.GetRuneforgeLegendaryUpgradeCost(base, upgrade)[1].amount,
            api.IsUpgradeItemValidForRuneforgeLegendary(base, other), #api.GetRuneforgeLegendaryUpgradeCost(base, other))
    end, W.FOREVER), "returned [45|12|89|91|Preview|true|10|false|0]")
end)

test("Forever failed item interaction reset releases its selection and closes only its panel", function()
    T.eq(ok(9, function(ctx)
        local api = C_ItemInteraction
        local kind = Enum.PlayerInteractionType.ItemInteraction
        ctx.state({ itemInteraction = { info = { titleText = "Convert" } } })
        ctx.character({ interaction = { type = kind }, bags = { [0] = { slots = { 90 } } } })
        local item = ItemLocation:CreateFromBagAndSlot(0, 1)
        api.SetPendingItem(item)
        local count = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("ITEM_INTERACTION_ITEM_SELECTION_UPDATED")
        f:SetScript("OnEvent", function() count = count + 1 end)
        api.Reset()
        api.Reset()
        return J(count, C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind), C_Item.GetItemID(item))
    end, W.FOREVER), "returned [1|false|90]")
end)

finish()
