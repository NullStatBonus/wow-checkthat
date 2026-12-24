local ct = ...
ct.test("the panel is ready to draw", function(ctx)
    ctx.ok(ctx.ns.panel:IsVisible(), "panel is visible")
    ctx.eq(ctx.ns.plain:GetText(), "Own art")
    if ctx.capture then ctx.capture("paint") end
end)
