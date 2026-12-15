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

W.both("housing changes publish service and market state before listeners query them", function(ctx)
    local events, frame = {}, CreateFrame("Frame")
    frame:RegisterEvent("HOUSING_SERVICES_AVAILABILITY_UPDATED")
    frame:RegisterEvent("HOUSING_MARKET_AVAILABILITY_UPDATED")
    frame:RegisterEvent("HOUSE_EDITOR_AVAILABILITY_CHANGED")
    frame:SetScript("OnEvent", function(_, name, ...)
        T.eq(select("#", ...), 0)
        events[#events+1] = W.J(name, C_Housing.IsHousingServiceEnabled(), C_Housing.IsHousingMarketEnabled())
    end)
    local h = { enabled = false }
    ctx.state({ housing = h })
    h.enabled, h.inside, h.editorReady, h.market = true, true, true, false
    ctx.state({ housing = h })
    ctx.state({ housing = h })
    h.editorReady, h.market = false, true
    ctx.state({ housing = h })
    ctx.state({ housing = false })
    return table.concat(events, ",")
end, "returned [HOUSING_SERVICES_AVAILABILITY_UPDATED|true|false,HOUSING_MARKET_AVAILABILITY_UPDATED|true|true,"
    .. "HOUSE_EDITOR_AVAILABILITY_CHANGED|true|true,HOUSING_SERVICES_AVAILABILITY_UPDATED|false|false]")

W.both("housing catalog changes preserve category IDs and storage variant identity", function(ctx)
    local seen = W.watch("HOUSING_CATALOG_CATEGORY_UPDATED", "HOUSING_CATALOG_SUBCATEGORY_UPDATED")
    local frame, ids = CreateFrame("Frame"), {}
    frame:RegisterEvent("HOUSING_STORAGE_ENTRY_UPDATED")
    frame:SetScript("OnEvent", function(_, _, id)
        ids[#ids+1] = W.J(id.entryType, id.recordID, id.variantIdentifier,
            C_HousingCatalog.GetCatalogEntryInfo(id).totalNumStored)
    end)
    local lamp = { recordID = 9, variants = { { variantIdentifier = 7, numStored = 1 } } }
    local catalog = { categories = { [4] = { name = "Lights" } }, subcategories = {}, entries = { lamp } }
    local h = { enabled = true, catalog = catalog }
    ctx.state({ housing = h })
    catalog.categories[4].name = "Lighting"
    catalog.subcategories[6] = { name = "Lamps", parentCategoryID = 4 }
    ctx.state({ housing = h })
    ctx.state({ housing = h })
    local key = { recordID = 9, entryType = Enum.HousingCatalogEntryType.Decor, variantIdentifier = 7 }
    C_HousingCatalog.DestroyEntry(key, true)
    C_HousingCatalog.DestroyEntry(key, true)
    ctx.advance(0)
    T.same(ids, { W.J(key.entryType, 9, 7, 0) })
    return table.concat(seen, ",")
end, "returned [HOUSING_CATALOG_CATEGORY_UPDATED|4,HOUSING_CATALOG_SUBCATEGORY_UPDATED|6]")

test("Forever blueprint status refresh follows availability changes", function()
    T.eq(W.ok(9, function(ctx)
        local h = { enabled = true, blueprints = { availability = Enum.HousingResult.PermissionDenied } }
        ctx.state({ housing = h })
        local seen = W.watch("HOUSING_BLUEPRINTS_AVAILABILITY_CHANGED")
        ctx.state({ housing = h })
        h.blueprints = {}
        ctx.state({ housing = h })
        ctx.state({ housing = h })
        return W.J(C_HousingBlueprint.GetFeatureAvailability() == Enum.HousingResult.Success, table.concat(seen, ","))
    end, W.FOREVER), "returned [true|HOUSING_BLUEPRINTS_AVAILABILITY_CHANGED]")
end)

W.finish()
