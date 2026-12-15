local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({W.ERA, W.FOREVER}) do
    test("inventory alert refresh publishes all changed slots together " .. toc, function()
        T.eq(W.final(function(ctx, st)
            ctx.character({ equipment = {
                [3] = { id = 1, alertStatus = 1, pendingAlertStatus = 0 },
                [16] = { id = 2, pendingAlertStatus = 2 },
                [17] = { id = 3, durability = 0, pendingAlertStatus = 0 },
            } })
            local chosen, missing, seen = 0, 0, {}
            st.onChosen = function(name) if name == "UpdateInventoryAlertStatus" then chosen = chosen + 1 end end
            st.onEmpty = function(name) if name == "UpdateInventoryAlertStatus" then missing = missing + 1 end end
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("UPDATE_INVENTORY_ALERTS")
            frame:SetScript("OnEvent", function(_, _, ...)
                seen[#seen+1] = W.J(select("#", ...), GetInventoryAlertStatus(2), GetInventoryAlertStatus(9), GetInventoryAlertStatus(10))
            end)
            UpdateInventoryAlertStatus(nil)
            local before = GetInventoryAlertStatus(2)
            local n = select("#", UpdateInventoryAlertStatus())
            UpdateInventoryAlertStatus()
            frame:UnregisterAllEvents()
            return W.J(before, n, table.concat(seen, ","), chosen, missing)
        end, toc), "returned [1|0|0|0|2|2|1|2]")
    end)
end

W.both("refresh ignores unchanged alerts and repairs discard pending warnings", function(ctx)
    ctx.character({ money = 200, merchant = { canRepair = true }, equipment = {
        [1] = { id = 12640, durability = 0, maxDurability = 20, pendingAlertStatus = 1 },
    } })
    local got = W.watch("UPDATE_INVENTORY_ALERTS")
    RepairAllItems()
    UpdateInventoryAlertStatus()
    ctx.character({ equipment = { [1] = { id = 12640, pendingAlertStatus = 0 } } })
    UpdateInventoryAlertStatus()
    return W.J(#got, GetInventoryAlertStatus(1), ctx.character().equipment[1].pendingAlertStatus == nil)
end, "returned [1|0|true]")

test("pending alerts require a silhouette slot and a known status", function()
    W.charError({ equipment = { [1] = { id = 1, pendingAlertStatus = 3 } } }, "pendingAlertStatus")
    W.charError({ equipment = { [2] = { id = 2, pendingAlertStatus = 1 } } }, "pendingAlertStatus")
end)

W.finish()
