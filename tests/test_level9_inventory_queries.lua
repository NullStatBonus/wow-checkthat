local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Warband binding follows the item bind type", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = {
            { id = 990020, bindType = Enum.ItemBind.ToBnetAccount },
            { id = 990021, bindType = Enum.ItemBind.ToBnetAccountUntilEquipped },
            { id = 990022, bindType = Enum.ItemBind.OnEquip },
        } } } })
        local query = C_Item.IsItemBindToAccount
        return W.J(query(990020), query(C_Container.GetContainerItemLink(0, 1)),
            query("item:990021"), query(990022))
    end, W.FOREVER), "returned [true|true|false|false]")
end)

test("Era equipped inventory gems follow the selected item", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ equipment = { [7] = { id = 990020, link = "item:990020:0:990021:990023" },
            [10] = { id = 990024, gems = { { id = 990025 }, 990026 } } } })
        local linkGems = W.J(GetInventoryItemGems(7))
        local fixtureGems = W.J(GetInventoryItemGems(10))
        ctx.character({ equipment = { [7] = { id = 990027, link = "item:990027:0:990028" } } })
        return W.J(linkGems, fixtureGems, GetInventoryItemGems(7))
    end, W.ERA), "returned [990021|990023|990025|990026|990028]")
end)

test("Era companion cooldown follows the selected companion and checks its fixture", function()
    T.eq(W.ok(9, function(ctx)
        local companion = { creatureID = 42, name = "Pinto", spellID = 43, icon = "pinto",
            active = false, cooldown = { start = 2.5, duration = 12 } }
        local player = { companions = { MOUNT = { companion } } }
        ctx.character({ player = player })
        local before = W.J(GetCompanionCooldown("MOUNT", 1))
        companion.cooldown.duration = "bad"
        local allowed = pcall(ctx.character, { player = player })
        return W.J(before, allowed, GetCompanionCooldown("MOUNT", 1))
    end, W.ERA), "returned [2.5|12|1|false|2.5|12|1]")
end)

test("the census gates inventory and companion queries by client", function()
    T.eq(W.ok(9, function()
        return type(C_Item.IsItemBindToAccount)
    end, W.ERA), "returned [nil]")
    T.eq(W.ok(9, function()
        return W.J(type(GetInventoryItemGems), type(GetCompanionCooldown))
    end, W.FOREVER), "returned [nil|nil]")
end)

W.finish()
