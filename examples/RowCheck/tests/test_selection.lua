local ct = ...

ct.test("last row survives reload", {
    scenario = "row.restore", predicts = { "row.select", "row.reload", "row.saved", "row.restore" },
}, function(ctx)
    ctx.run("start", { plan = "Row selection" })
    ctx.click(ctx.ns.selectLast)
    ctx.eq(RowCheckDB.selected, 12, "last row selected")
    ctx.same(ctx.reports(), { "[RowCheck] version=100", "[RowCheck] selected=12" }, "selection before reload")
    ctx.reload()
    ctx.eq(RowCheckDB.selected, 12, "stored selection")
    ctx.same(ctx.reports(), { "[RowCheck] restored=12" }, "background restore")
    ctx.eq(ctx.ns.scroll:GetVerticalScroll(), 192, "restored offset")
    ctx.eq(ctx.ns.last:GetText(), "Row 12 (selected)", "selection label")
    ctx.entry("position")
    ctx.eq(ctx.ns.selectLast:IsShown(), false, "cannot change selection while judging")
    ctx.same(ctx.reports(), { "[RowCheck] restored=12", "[RowCheck] selected=12", "[RowCheck] offset=192" }, "selection facts")
    ctx.run("end")
    ctx.eq(ctx.ns.panel:IsShown(), false, "view closed")
end)
