local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever bulk loot cancellation clears active rolls before the event", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ lootRolls = { { item = 2589, timeLeft = 1000 }, { item = 2592, timeLeft = 2000 } } })
        local got = W.watch("CANCEL_ALL_LOOT_ROLLS", "CANCEL_LOOT_ROLL", "START_LOOT_ROLL")
        local frame = CreateFrame("Frame")
        local during
        frame:RegisterEvent("CANCEL_ALL_LOOT_ROLLS")
        frame:SetScript("OnEvent", function() during = #GetActiveLootRollIDs() end)
        local before = #GetActiveLootRollIDs()
        ctx.character({ lootNotifications = { cancelAll = true } })
        ctx.character({ money = 20 })
        return W.J(before, during, #GetActiveLootRollIDs(), #got, got[1])
    end, W.FOREVER), "returned [2|0|0|1|CANCEL_ALL_LOOT_ROLLS]")
end)

test("Forever item changes deliver both hyperlinks", function()
    T.eq(W.ok(9, function(ctx)
        local got = W.watch("ITEM_CHANGED")
        ctx.character({ itemNotifications = { changed = { previousHyperlink = "item:2589", newHyperlink = "item:2592" } } })
        ctx.character({ money = 1 })
        return W.J(#got, got[1])
    end, W.FOREVER), "returned [1|ITEM_CHANGED|item:2589|item:2592]")
    W.charError({ itemNotifications = { changed = { previousHyperlink = "item:2589" } } }, "itemNotifications.changed needs Forever")
end)

test("enchant completion delivers both forms of ItemLocation and an optional nil", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local got = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("ENCHANT_SPELL_COMPLETED")
            frame:SetScript("OnEvent", function(_, _, success, location)
                if location and location:IsBagAndSlot() then
                    got[#got + 1] = W.J(success, location:GetBagAndSlot())
                elseif location and location:IsEquipmentSlot() then
                    got[#got + 1] = W.J(success, location:GetEquipmentSlot())
                else
                    got[#got + 1] = W.J(success, location)
                end
            end)
            ctx.character({ itemNotifications = { enchanted = { successful = true, enchantedItem = { bag = 0, slot = 2 } } } })
            ctx.character({ itemNotifications = { enchanted = { successful = true, enchantedItem = { equipmentSlot = 16 } } } })
            ctx.character({ itemNotifications = { enchanted = { successful = false } } })
            ctx.character({ itemNotifications = false })
            local ok = pcall(ctx.character, { itemNotifications = { enchanted = { successful = true, enchantedItem = { bag = 0, slot = 0 } } } })
            return W.J(#got, got[1], got[2], got[3], ok)
        end, toc), "returned [3|true|0|2|true|16|false|nil|false]")
    end
end)

test("Forever bank snapshots notify changes to character and account tab slots", function()
    T.eq(W.ok(9, function(ctx)
        local got = W.watch("PLAYERBANKSLOTS_CHANGED", "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED")
        local character, account = Enum.BagIndex.Characterbanktab, Enum.BagIndex.Accountbanktab
        local bags = { [character] = { slots = { [3] = 2589 } }, [account] = { slots = { [2] = 2592 } } }
        ctx.character({ bags = bags })
        ctx.character({ bags = bags })
        ctx.character({ bags = { [character] = bags[character] } })
        return W.J(#got, got[1], got[2], got[3])
    end, W.FOREVER), "returned [3|PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED|2|PLAYERBANKSLOTS_CHANGED|3|PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED|2]")
end)

W.finish()
