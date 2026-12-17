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

W.finish()
