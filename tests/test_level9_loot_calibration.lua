local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I9 loot window events and visible slots", function()
        W.final(function(ctx, st)
            local expected, build = sample(st, "I9")
            local read, actual = readers(), {}
            if #expected.order == 1 and (build == "1.60.1.71309" or build == "1.15.9.71313") then
                -- The historical export kept only the close row. Use its separate opening
                -- observations to check the same sequence as a fresh capture.
                local ready, opened = expected.ready, expected.opened
                T.same(expected.order, {{ event = "LOOT_CLOSED", args = {}, numLoot = { n = 1, v = { 0 } } }})
                expected = { ready = ready, opened = opened, order = {
                    { event = "LOOT_READY", args = ready.args, numLoot = ready.num },
                    { event = "LOOT_OPENED", args = opened.args, numLoot = opened.num },
                    expected.order[1],
                } }
            end
            local loot = {}
            for i, row in ipairs(expected.ready.slots) do
                local v = row.info.v
                loot[i] = { id = 90000 + i, texture = v["1"], name = v["2"], count = v["3"], quality = v["5"] }
            end
            SetCVar("autoLootDefault", expected.ready.args[1] and "1" or "0")
            local frame = CreateFrame("Frame")
            for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED" }) do
                frame:RegisterEvent(event)
            end
            frame:SetScript("OnEvent", function(_, event, ...)
                local key, row = read("I9", event, ...)
                if key == "order" then
                    actual.order = row
                elseif key then
                    for _, slot in ipairs(row.slots) do
                        local sparse = {}
                        for i, value in pairs(slot.info.v) do sparse[tostring(i)] = value end
                        slot.info.v = sparse
                    end
                    actual[key] = row
                end
            end)
            ctx.character({ loot = loot })
            for _, row in ipairs(expected.order) do
                if row.event == "LOOT_SLOT_CLEARED" then LootSlot(row.args[1]) end
            end
            CloseLoot()
            T.same(actual, expected, name .. " I9")
        end, toc)
    end)

    test(name .. " I3 repair quote and durability at merchant show", function()
        W.final(function(ctx, st)
            local expected, read, actual = sample(st, "I3"), readers(), {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("MERCHANT_SHOW")
            frame:SetScript("OnEvent", function(_, event)
                local key, row = read("I3", event)
                local slots = {}
                for slot, pair in pairs(row.slots) do slots[tostring(slot)] = pair end
                row.slots = slots
                actual[key] = row
            end)
            if name == "forever" then T.ok(expected.norepair) end
            for _, key in ipairs({ "norepair", "repair" }) do
                local row = expected[key]
                if row then
                    local gear = {}
                    for slot, pair in pairs(row.slots) do
                        gear[tonumber(slot)] = { id = 90000 + tonumber(slot), durability = pair[1], maxDurability = pair[2] }
                    end
                    local merchant = { canRepair = key == "repair" }
                    if merchant.canRepair and row.damaged > 0 then merchant.repairAllCost = row.cost.v[1] end
                    ctx.character({ equipment = gear, merchant = merchant })
                    ctx.character({ merchant = false })
                end
            end
            T.same(actual, expected, name .. " I3")
        end, toc)
    end)
    test(name .. " repair quotes apply once and expire when equipment changes", function()
        W.final(function(ctx, st)
            local gear = { [1] = { id = 12640, durability = 15, maxDurability = 18 } }
            local vendor = { canRepair = true, repairAllCost = 7 }
            local chosen = {}
            st.onChosen = function(path) chosen[#chosen + 1] = path end
            ctx.character({ money = 6, equipment = gear, merchant = vendor })
            RepairAllItems()
            T.eq(GetRepairAllCost(), 7)
            T.eq(GetMoney(), 6)
            ctx.character({ money = 9 })
            RepairAllItems()
            T.eq(GetMoney(), 2)
            T.same({ GetRepairAllCost() }, { 0, false })
            T.eq(GetInventoryItemDurability(1), 18)
            T.same(chosen, {})
            ctx.character({ equipment = gear, merchant = vendor })
            ctx.character({ equipment = { [2] = { id = 100, durability = 1, maxDurability = 3 } } })
            chosen = {} -- Blizzard's merchant frame reads the quote too when the equipment changes.
            T.eq(GetRepairAllCost(), 20)
            T.same(chosen, { "GetRepairAllCost" })
        end, toc)
    end)
end

test("Forever one cleared slot remains counted during LOOT_CLOSED only", function()
    W.final(function(ctx)
        local frame, counts = CreateFrame("Frame"), {}
        frame:RegisterEvent("LOOT_CLOSED")
        frame:SetScript("OnEvent", function()
            counts[#counts + 1] = GetNumLootItems()
            CloseLoot()
        end)
        ctx.character({ loot = { { id = 90001, count = 1 } } })
        LootSlot(1)
        CloseLoot()
        T.eq(GetNumLootItems(), 0)
        ctx.character({ loot = { { id = 90002, count = 1 } } })
        CloseLoot()
        T.same(counts, { 1, 0 })
    end, W.FOREVER)
end)

test("Forever damaged equipment at a vendor without repairs returns only zero", function()
    W.final(function(ctx, st)
        local chosen = {}
        st.onChosen = function(api) chosen[api] = true end
        ctx.character({ equipment = { [1] = { id = 12640, durability = 15, maxDurability = 18 } },
            merchant = { canRepair = false } })
        T.same({ GetRepairAllCost() }, { 0 })
        T.eq(chosen.GetRepairAllCost, nil)
    end, W.FOREVER)
end)

test("repair quotes reject invalid copper amounts", function()
    W.charError({ merchant = { canRepair = false, repairAllCost = 7 } }, "repairAllCost")
    for _, cost in ipairs({ -1, 1.5, "7", true, math.huge }) do
        W.charError({ merchant = { canRepair = true, repairAllCost = cost } }, "repairAllCost")
    end
end)
W.finish()
