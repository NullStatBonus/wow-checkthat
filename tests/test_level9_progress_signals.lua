local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Azerite progress delivers native XP and power payloads on both clients", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ equipment = { [2] = 158075, [3] = 158355 } })
            local updates = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("AZERITE_ITEM_EXPERIENCE_CHANGED")
            frame:RegisterEvent("AZERITE_ITEM_POWER_LEVEL_CHANGED")
            frame:SetScript("OnEvent", function(_, event, ...)
                local count = select("#", ...)
                local loc, before, after, unlocked, itemID = ...
                if type(loc) ~= "table" then updates[#updates + 1] = W.J(event, count); return end
                local key = W.J(event, count, loc:GetEquipmentSlot(), before, after)
                if unlocked then
                    key = W.J(key, #unlocked, unlocked[1].unlockedItem:GetEquipmentSlot(), unlocked[1].tierIndex, itemID)
                end
                updates[#updates + 1] = key
            end)
            local state = { location = { equipmentSlotIndex = 2 }, xp = 30, level = 9, totalLevelXP = 40 }
            ctx.state({ azerite = state })
            state.totalLevelXP = 50
            ctx.state({ azerite = state })
            state.xp = 34
            ctx.state({ azerite = state })
            state.xp, state.level = 2, 10
            state.unlockedEmpoweredItemsInfo = { { unlockedItem = { equipmentSlotIndex = 3 }, tierIndex = 2 } }
            ctx.state({ azerite = state })
            ctx.state({ azerite = state })
            return table.concat(updates, ",")
        end, toc), "returned [AZERITE_ITEM_EXPERIENCE_CHANGED|3|2|30|34,AZERITE_ITEM_EXPERIENCE_CHANGED|3|2|34|2,"
            .. "AZERITE_ITEM_POWER_LEVEL_CHANGED|5|2|9|10|1|3|2|158075]")
    end
end)

test("inactive and replaced Azerite items set a new baseline without progress events", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local updates = W.watch("AZERITE_ITEM_EXPERIENCE_CHANGED", "AZERITE_ITEM_POWER_LEVEL_CHANGED")
            local function azerite(xp, enabled)
                ctx.state({ azerite = { location = { bagID = 0, slotIndex = 1 }, xp = xp, level = xp, enabled = enabled } })
            end
            local function equip()
                ctx.character({ bags = { [0] = { slots = { 158075 } } } })
            end
            azerite(1)
            azerite(2)
            equip()
            azerite(3)
            equip()
            azerite(4)
            azerite(5, false)
            azerite(6)
            ctx.state({ azerite = { bagID = 0, slotIndex = 1 } })
            ctx.state({ azerite = false })
            azerite(7)
            return #updates
        end, toc), "returned [0]")
    end
end)

test("Azerite power updates carry a bag location and an empty unlock list when needed", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { 158075 } } } })
            ctx.state({ azerite = { bagID = 0, slotIndex = 1, level = 9 } })
            local result
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("AZERITE_ITEM_POWER_LEVEL_CHANGED")
            frame:SetScript("OnEvent", function(_, _, loc, old, new, unlocks, itemID)
                local bag, slot = loc:GetBagAndSlot()
                result = W.J(bag, slot, old, new, #unlocks, itemID)
            end)
            ctx.state({ azerite = { bagID = 0, slotIndex = 1, level = 10 } })
            return result
        end, toc), "returned [0|1|9|10|0|158075]")
    end
end)

W.finish()
