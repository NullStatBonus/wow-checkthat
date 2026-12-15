local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    test(client[1].." resolves cold tooltip lookups once and ignores unrelated item requests", function()
        T.eq(W.ok(9, function(ctx)
            local got = {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("TOOLTIP_DATA_UPDATE")
            listener:SetScript("OnEvent", function(_, _, id)
                got[#got+1] = W.J(id, C_Item.GetItemInfo(6948) ~= nil)
            end)
            C_Item.GetItemInfo(2589)
            ctx.advance(0)
            local initial = #got
            GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
            GameTooltip:SetItemByID(6948)
            GameTooltip:SetHyperlink("item:6948")
            local pending = #got
            ctx.advance(0)
            GameTooltip:SetItemByID(6948)
            ctx.advance(0)
            return W.J(initial, pending, table.concat(got, ","))
        end, client[2], {uncachedItems={2589,6948}}), "returned [0|0|nil|true]")
    end)
end

test("Forever world cursor enters, changes targets and leaves with committed tooltip data", function()
    T.eq(W.ok(9, function(ctx)
        local got = {}
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("WORLD_CURSOR_TOOLTIP_UPDATE")
        listener:SetScript("OnEvent", function(_, _, anchor)
            local data = C_TooltipInfo.GetWorldCursor()
            got[#got+1] = W.J(anchor, data and data.lines[1].leftText)
        end)
        local row = {id=3, name="Chest", anchorType=Enum.WorldCursorAnchorType.Cursor}
        ctx.state({tooltipData={worldCursor=row}})
        ctx.state({tooltipData={worldCursor=row}})
        row.id, row.name, row.anchorType = 4, "Door", Enum.WorldCursorAnchorType.Default
        ctx.state({tooltipData={worldCursor=row}})
        local valid = pcall(ctx.state, {tooltipData={worldCursor={anchorType=99}}})
        ctx.state({tooltipData=false})
        ctx.state({tooltipData=false})
        return W.J(valid, table.concat(got, ","))
    end, W.FOREVER), "returned [false|2|Chest,1|Door,0|nil]")
end)
W.finish()
