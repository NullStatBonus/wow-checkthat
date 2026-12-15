local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Azerite status, rank and forge changes deliver native callbacks", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ equipment = { [2] = 158075 }, bags = { [0] = { slots = { 158075 } } } })
            local events = W.watch("AZERITE_EMPOWERED_ITEM_EQUIPPED_STATUS_CHANGED", "AZERITE_ITEM_ENABLED_STATE_CHANGED",
                "AZERITE_ESSENCE_CHANGED", "AZERITE_ESSENCE_FORGE_OPEN")
            local state = { bagID = 0, slotIndex = 1, enabled = false, essences = { { ID = 7, rank = 1 } } }
            ctx.state({ azerite = state })
            state.location, state.enabled, state.atForge = { equipmentSlotIndex = 2 }, true, true
            state.essences[1].rank = 2
            ctx.state({ azerite = state })
            ctx.state({ azerite = state })
            assert(C_AzeriteItem.IsAzeriteItemEnabled() and C_AzeriteEssence.IsAtForge())
            assert(C_AzeriteEssence.GetEssenceInfo(7).rank == 2)
            ctx.state({ azerite = false })
            return table.concat(events, ",")
        end, toc), "returned [AZERITE_EMPOWERED_ITEM_EQUIPPED_STATUS_CHANGED|true,AZERITE_ITEM_ENABLED_STATE_CHANGED|true,"
            .. "AZERITE_ESSENCE_CHANGED|7|2,AZERITE_ESSENCE_FORGE_OPEN,AZERITE_EMPOWERED_ITEM_EQUIPPED_STATUS_CHANGED|false,"
            .. "AZERITE_ITEM_ENABLED_STATE_CHANGED|false]")
    end
end)

test("Azerite empowered loot notice preserves the item link", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local events = W.watch("AZERITE_EMPOWERED_ITEM_LOOTED")
            local state = { lootedEmpoweredItemLink = "item:158355" }
            ctx.state({ azerite = state })
            ctx.state({ azerite = state })
            ctx.state({ azerite = false })
            ctx.state({ azerite = state })
            return table.concat(events, ",")
        end, toc), "returned [AZERITE_EMPOWERED_ITEM_LOOTED|item:158355,AZERITE_EMPOWERED_ITEM_LOOTED|item:158355]")
    end
end)

test("Dye snapshot changes report category and color IDs", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local events = W.watch("DYE_COLOR_CATEGORY_UPDATED", "DYE_COLOR_UPDATED")
            local state = { categories = { { ID = 1, name = "Cool" } },
                colors = { { ID = 2, dyeColorCategoryID = 1, numOwned = 0 } } }
            ctx.state({ dyes = state })
            state.categories[1].name, state.colors[1].numOwned = "Warm", 2
            ctx.state({ dyes = state })
            assert(C_DyeColor.GetDyeColorCategoryInfo(1).name == "Warm" and C_DyeColor.IsDyeColorOwned(2))
            ctx.state({ dyes = state })
            ctx.state({ dyes = false })
            return table.concat(events, ",")
        end, toc), "returned [DYE_COLOR_CATEGORY_UPDATED|1,DYE_COLOR_UPDATED|2]")
    end
end)

W.finish()
