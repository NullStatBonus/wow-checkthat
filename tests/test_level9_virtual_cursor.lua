local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever virtual conduit cursors retain a collection identity without holding an inventory item", function()
    W.ok(9, function(ctx)
        local types = Enum.UICursorType
        ctx.state({ progression = {
            conduits = { [3] = { conduitID = 3, conduitType = 0, conduitRank = 2, conduitItemID = 77 } },
            conduitVirtualIDs = { [12] = 3 },
        } })
        ctx.character({ bags = { [0] = { slots = { 77 } } } })
        C_Container.PickupContainerItem(0, 1)
        local seen = W.watch("CURSOR_CHANGED")
        SetCursorVirtualItem(78, types.ConduitCollectionItem)
        T.eq(CursorHasItem(), true)
        SetCursorVirtualItem("item:77:0", types.ConduitCollectionItem)
        T.eq(CursorHasItem(), false)
        T.eq(GetCursorInfo(), nil)
        T.eq(C_Cursor.GetCursorItem(), nil)
        local conduit = C_Soulbinds.GetConduitCollectionDataAtCursor()
        T.eq(conduit and conduit.conduitID, 3)
        ClearCursor()
        T.eq(C_Soulbinds.GetConduitCollectionDataAtCursor(), nil)
        T.same(seen, { W.J("CURSOR_CHANGED", false, types.ConduitCollectionItem, types.Item, 0),
            W.J("CURSOR_CHANGED", true, types.Default, types.ConduitCollectionItem, 12) })
        T.eq(C_Container.GetContainerItemID(0, 1), 77)
    end, W.FOREVER)
    W.ok(9, function() T.eq(SetCursorVirtualItem, nil) end, W.ERA)
end)

finish()
