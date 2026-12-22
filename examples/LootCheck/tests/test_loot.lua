local ct = ...

ct.test("tracked drop survives reload", {
    level = 9, scenario = "loot.restore", predicts = { "loot.track", "loot.reload", "loot.visible" },
}, function(ctx)
    ctx.run("start", { plan = "Track a drop" })
    ctx.entry("choose")
    local blade = ctx.ns.rows[12]
    local driven = ctx.capture and ctx.capture("loot.track", { LastDrop = blade })
    if not driven then ctx.click(blade) end
    ctx.eq(LootCheckDB.itemID, 8112, "picked the blade")
    ctx.same(ctx.reports(), { "[LootCheck] version=100", "[LootCheck] selected=8112" }, "selection facts")
    ctx.entry("prepareReload")
    ctx.click(ctx.ns.rows[11])
    ctx.eq(LootCheckDB.itemID, 8112, "selection locked for reload")
    ctx.reload()
    ctx.eq(LootCheckDB.itemID, 8112, "saved item ID")
    ctx.same(ctx.reports(), { "[LootCheck] restored=8112" }, "reload fact")
    ctx.entry("position")
    local view, row = ctx.ns.scroll, ctx.ns.rows[12]
    ctx.eq(view:GetVerticalScroll(), 350, "saved row in view")
    ctx.eq(row.title:GetText(), "Emberglass Blade", "restored item name")
    ctx.eq(row.marker:IsVisible(), true, "bookmark restored")
    ctx.same(ctx.reports(), { "[LootCheck] restored=8112", "[LootCheck] selected=8112", "[LootCheck] offset=350" }, "position facts")
    if ctx.capture then ctx.capture("loot.visible", { TrackedName = row.title }) end
    ctx.run("end")
    ctx.eq(ctx.ns.panel:IsShown(), false, "closed after run")
end)

ct.test("replay the scroll bug", { level = 9, scenario = "loot.recovery" }, function(ctx)
    ctx.run("start", { plan = "Track a drop" })
    ctx.click(ctx.ns.rows[12])
    ctx.reload()
    -- Simulate losing only the scroll position. This never ships in the game code.
    ctx.ns.scroll:SetVerticalScroll(0)
    ctx.eq(LootCheckDB.itemID, 8112, "ID still saved")
    local row = ctx.ns.rows[12]
    local _, _, _, _, y = row:GetPoint(1)
    ctx.ok(-y >= ctx.ns.scroll:GetHeight(), "tracked row outside the list")
    if ctx.capture then ctx.capture("bug.saved-but-hidden") end
    ctx.reload()
    ctx.eq(ctx.ns.scroll:GetVerticalScroll(), 350, "recovered after reload")
    if ctx.capture then ctx.capture("bug.recovered") end
    ctx.run("end")
end)

ct.test("every drop can be tracked", { level = 9 }, function(ctx)
    ctx.run("start", { plan = "Track a drop" })
    ctx.click(ctx.ns.first)
    ctx.eq(ctx.ns.scroll:GetVerticalScroll(), 0, "first page")
    for i, row in ipairs(ctx.ns.rows) do
        if i == 6 or i == 11 then ctx.click(ctx.ns.next) end
        ctx.click(row)
        ctx.eq(LootCheckDB.itemID, 8100 + i, "item ID " .. i)
        ctx.eq(ctx.ns.name:GetText(), row.title:GetText(), "item preview " .. i)
        ctx.eq(row.marker:IsShown(), true, "tracked " .. i)
        if i > 1 then ctx.eq(ctx.ns.rows[i-1].marker:IsShown(), false, "previous bookmark") end
    end
    ctx.click(ctx.ns.first)
    ctx.click(ctx.ns.rows[2])
    ctx.reload()
    ctx.eq(ctx.ns.scroll:GetVerticalScroll(), 0, "restored first page")
    ctx.eq(ctx.ns.name:GetText(), "Grimoire of Ash", "restored a different drop")
    ctx.run("end")
end)
