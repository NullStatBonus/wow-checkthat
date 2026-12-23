local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("player gear IDs match measured return counts only in worn slots at level 9", function()
    local function read(ctx)
        ctx.character({ equipment = { [18] = 8182 } })
        for slot = 1, 19 do
            if slot ~= 18 then assert(select("#", GetInventoryItemID("player", slot)) == 0) end
        end
        return W.J(select("#", GetInventoryItemID("target", 18)), select("#", GetInventoryItemID("player", 20)),
            GetInventoryItemID("player", 18))
    end
    T.eq(W.ok(9, read, W.ERA), "returned [1|1|8182|0]")
    T.eq(W.ok(9, read, W.FOREVER), "returned [1|1|8182]")
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(8, function() return select("#", GetInventoryItemID("player", 18)) end, client), "returned [0]")
    end
end)

local function record()
    local rows = {}
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    f:SetScript("OnEvent", function(_, _, slot, empty)
        rows[#rows + 1] = W.J(slot, empty, (GetInventoryItemID("player", slot)))
    end)
    return rows
end

W.both("equipment snapshots report only changed slots", function(ctx)
    local ring = { id = 991008, link = "item:991008", equipLoc = "INVTYPE_FINGER" }
    ctx.character({ equipment = { [11] = ring } })
    local rows = record()
    ctx.character({ equipment = { [11] = ring, [12] = { id = 991007 } } })
    ctx.character({ equipment = { [11] = ring } })
    return table.concat(rows, "#")
end, "returned [12|false|991007#12|true|nil]", nil, true)

W.both("equipment cursor moves report post-change empty flags", function(ctx)
    ctx.character({ bags = { [0] = { slots = {} } },
        equipment = { [11] = { id = 991008, link = "item:991008", equipLoc = "INVTYPE_FINGER" } } })
    local rows = record()
    PickupInventoryItem(11)
    EquipCursorItem(12)
    ctx.advance(0)
    PickupInventoryItem(12)
    C_Container.PickupContainerItem(0, 2)
    ctx.advance(0)
    return table.concat(rows, "#")
end, "returned [11|true|nil#12|false|991008#12|true|nil]", nil, true)

-- CTProbe values, Era 71313 and Forever 71427. Keep the latter's 17 empty
-- observations independent of the longer populated templates from 71309.
for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " empty bag slots return no item results", function()
        W.ok(9, function(ctx)
            ctx.character({ bags = { [1] = { size = 2, slots = {} }, [4] = { size = 1, slots = {} } } })
            local c = C_Container
            for _, slot in ipairs({ {1, 1}, {1, 2}, {4, 1} }) do
                T.eq(select("#", c.GetContainerItemID(unpack(slot))), 0, "item ID")
                T.eq(select("#", c.GetContainerItemInfo(unpack(slot))), 0, "item info")
            end
            ctx.character({ bags = { [1] = { size = 2, slots = { 2589 } } } })
            T.same({ c.GetContainerItemID(1, 1) }, { 2589 })
            T.eq(c.GetContainerItemInfo(1, 1).itemID, 2589)
        end, toc)
    end)
    test(toc .. " empty player equipment returns no link", function()
        W.ok(9, function(ctx)
            ctx.character({ equipment = {} })
            for _, slot in ipairs({ 9, 11 }) do
                T.eq(select("#", GetInventoryItemLink("player", slot)), 0)
                T.eq(select("#", GetInventoryItemID("player", slot)), 0)
            end
            T.eq(select("#", GetInventoryItemDurability(9)), 0)
            ctx.character({ equipment = { [9] = { id = 123, link = "item:123" } } })
            T.same({ GetInventoryItemLink("player", 9) }, { "item:123" })
            T.eq(select("#", GetInventoryItemLink("target", 9)), 1)
            T.eq(select("#", GetInventoryItemLink("player", 20)), 1)
        end, toc)
    end)
end

test("Forever unlearned spells return no slot or bank", function()
    W.ok(9, function(ctx)
        local find = C_SpellBook.FindSpellBookSlotForSpell
        ctx.character({ spellbook = { tabs = {} } })
        for _, id in ipairs({ 133, 1459 }) do
            T.eq(select("#", find(id)), 0)
            T.eq(select("#", find(id, "player")), 0)
            T.eq(select("#", find(id, "target")), 0)
        end
        ctx.character({ spellbook = { tabs = { { spells = { { id = 133, name = "Fireball" } } } } } })
        T.same({ find(133) }, { 1, Enum.SpellBookSpellBank.Player })
    end, W.FOREVER)
end)

test("Forever invalid inventory slot names return no values for all captured readings", function()
    W.withMeasured(nil)
    local rows = H.measuredValues("forever").GetInventorySlotInfo
    W.withMeasured("tests/fixtures/measured-values-none.json")
    W.final(function(_, st)
        local current, archived = 0, 0
        for key, row in pairs(rows) do
            if row.n == 0 then
                if row.build == st.surface.build then
                    current = current + 1
                else
                    T.eq(row.build, "1.60.1.71427")
                    T.eq(st.surface.build, "1.60.1.71619")
                    archived = archived + 1
                end
                local args = {}
                for word in key:gmatch("[^,]+") do args[#args + 1] = tonumber(word) or word end
                T.eq(select("#", GetInventorySlotInfo(unpack(args))), 0, key)
            end
        end
        T.ok(current + archived >= 42)
        T.eq(select("#", GetInventorySlotInfo("UnknownSlot")), 0)
        T.eq(select("#", GetInventorySlotInfo(99)), 0)
        T.eq(GetInventorySlotInfo("HeadSlot"), 1)
        T.eq(select("#", GetInventorySlotInfo("HEADSLOT")), 3)
    end, W.FOREVER)
    W.ok(9, function()
        T.raises(function() GetInventorySlotInfo("player") end, "unknown slot")
    end, W.ERA)
end)

W.finish()
