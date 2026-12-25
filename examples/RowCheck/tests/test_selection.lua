local ct = ...

ct.test("last row survives reload", {
    level = 9, scenario = "row.restore", predicts = { "row.select", "row.reload", "row.saved", "row.restore" },
}, function(ctx)
    ctx.run("start", { plan = "Row selection" })
    ctx.eq(ctx.ns.check:IsShown(), true, "manual plans keep the position button")
    local driven = ctx.capture and ctx.capture("row.select", { SelectButton = ctx.ns.selectLast })
    if not driven then ctx.click(ctx.ns.selectLast) end
    ctx.eq(RowCheckDB.selected, 12, "last row selected")
    ctx.same(ctx.reports(), { "[RowCheck] version=100", "[RowCheck] selected=12" }, "selection before reload")
    ctx.reload()
    ctx.eq(RowCheckDB.selected, 12, "stored selection")
    ctx.same(ctx.reports(), { "[RowCheck] restored=12" }, "background restore")
    ctx.eq(ctx.ns.scroll:GetVerticalScroll(), 192, "restored offset")
    ctx.eq(ctx.ns.last:GetText(), "Row 12 (selected)", "selection label")
    ctx.entry("position")
    local scroll, row = ctx.ns.scroll, ctx.ns.last
    local point, parent, relative, x, y = row:GetPoint(1)
    local left = x and x - scroll:GetHorizontalScroll()
    local top = y and -y - scroll:GetVerticalScroll()
    local width, height = row:GetStringWidth(), row:GetHeight()
    ctx.eq(row:IsVisible() and parent == scroll:GetScrollChild() and row:GetParent() == parent
        and point == "TOPLEFT" and relative == "TOPLEFT" and width > 0 and height > 0
        and left and left >= 0 and left + width <= scroll:GetWidth()
        and top and top >= 0 and top + height <= scroll:GetHeight(), true, "selected row inside viewport")
    ctx.eq(ctx.ns.selectLast:IsShown(), false, "cannot change selection while judging")
    ctx.same(ctx.reports(), { "[RowCheck] restored=12", "[RowCheck] selected=12", "[RowCheck] offset=192" }, "selection facts")
    if ctx.capture then ctx.capture("row.restore", { SelectedLabel = ctx.ns.last }) end
    ctx.run("end")
    ctx.eq(ctx.ns.panel:IsShown(), false, "view closed")
end)
