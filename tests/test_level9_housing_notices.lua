local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " housing item notices require an enabled fixture and do not persist", function()
        W.ok(9, function(ctx)
            local f = CreateFrame("Frame")
            local events = {}
            f:RegisterEvent("NEW_HOUSING_ITEM_ACQUIRED")
            f:SetScript("OnEvent", function(_, _, ...)
                events[#events + 1] = { n = select("#", ...), ... }
            end)
            local decor = Enum.HousingItemToastType.Decor
            local item = { itemType = decor, itemName = "Chair" }
            local housing = { acquiredItem = item }
            ctx.state({ housing = housing })
            T.eq(#events, 0)
            housing.enabled = true
            ctx.state({ housing = housing })
            T.eq(ctx.state().housing.acquiredItem, nil)
            T.eq(item.itemName, "Chair")
            item.icon = 42
            ctx.state({ housing = housing })
            for _, bad in ipairs({ false, {}, { itemType = 999, itemName = "Chair" },
                { itemType = decor, itemName = "" }, { itemType = decor, itemName = "Chair", icon = -1 } }) do
                T.raises(function() ctx.state({ housing = { enabled = true, acquiredItem = bad } }) end, "acquiredItem")
            end
            ctx.state({ housing = false })
            T.same(events, { { n = 3, decor, "Chair" }, { n = 3, decor, "Chair", 42 } })
            T.eq(C_Housing.IsHousingServiceEnabled(), false)
        end, client)
    end)
end

W.finish()
