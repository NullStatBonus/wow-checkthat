local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era keyring buttons use explicit inventory slots and read the current bag contents", function()
    T.eq(W.ok(9, function(ctx)
        local ring = Enum.BagIndex.Keyring
        local bag = { size = 4, slots = { [2] = 7146 }, inventorySlots = { [2] = 91, [3] = 92 } }
        ctx.character({ bags = { [ring] = bag } })
        local id = KeyRingButtonIDToInvSlotID(2)
        local before = W.J(id, GetInventoryItemID("player", id), KeyRingButtonIDToInvSlotID(1),
            GetInventoryItemID("player", KeyRingButtonIDToInvSlotID(3)))
        bag.inventorySlots[3] = 91
        T.raises(function() ctx.character({ bags = { [ring] = bag } }) end, "inventorySlots")
        ctx.character({ bags = false })
        return W.J(before, KeyRingButtonIDToInvSlotID(2), GetInventoryItemID("player", id))
    end, W.ERA), "returned [91|7146|nil|nil|nil|nil]")
end)

test("Era stock texture setup resolves the supplied kit ID", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ textures = { kits = { [7] = "Kit" } } })
        local name = GetUITextureKitInfo(7)
        T.raises(function() ctx.state({ textures = { kits = { [7] = false } } }) end, "textures.kits")
        if H.uiSourceDir("era") then
            local icon = CreateFrame("Frame"):CreateTexture()
            SetupTextureKits(7, { Icon = icon }, { Icon = "%s-Icon" })
            T.eq(icon:GetAtlas(), "Kit-Icon")
        end
        ctx.state({ textures = false })
        return W.J(name, GetUITextureKitInfo(7))
    end, W.ERA), "returned [Kit|nil]")
    T.eq(W.ok(9, function() return W.J(type(GetUITextureKitInfo), type(KeyRingButtonIDToInvSlotID)) end, W.FOREVER),
        "returned [nil|nil]")
end)

W.finish()
