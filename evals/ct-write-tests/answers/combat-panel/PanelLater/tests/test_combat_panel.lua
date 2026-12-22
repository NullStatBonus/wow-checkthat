local ct = ...

ct.test("/panel opens the panel", function(ctx)
    ctx.slash("/panel")
    ctx.eq(PanelLaterFrame:IsShown(), true, "panel open")
end)

ct.test("/panel in combat waits for combat to end", function(ctx)
    ctx.combat(true)
    ctx.slash("/panel")
    ctx.eq(PanelLaterFrame:IsShown(), false, "closed in combat")
    ctx.combat(false)
    ctx.eq(PanelLaterFrame:IsShown(), true, "open after combat")
end)

ct.test("a fight without /panel opens nothing", function(ctx)
    ctx.combat(true)
    ctx.combat(false)
    ctx.eq(PanelLaterFrame:IsShown(), false, "still closed")
end)
