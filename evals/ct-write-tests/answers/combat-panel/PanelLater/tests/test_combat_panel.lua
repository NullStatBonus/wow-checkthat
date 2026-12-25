local ct = ...

ct.test("open: /panel opens the panel", function(ctx)
    ctx.slash("/panel")
    ctx.eq(PanelLaterFrame:IsShown(), true, "panel open")
end)

ct.test("combat: /panel in combat waits for combat to end", function(ctx)
    ctx.combat(true)
    ctx.slash("/panel")
    ctx.eq(PanelLaterFrame:IsShown(), false, "closed in combat")
    ctx.combat(false)
    ctx.eq(PanelLaterFrame:IsShown(), true, "open after combat")
end)

ct.test("after: a fight without /panel opens nothing", function(ctx)
    ctx.combat(true)
    ctx.combat(false)
    ctx.eq(PanelLaterFrame:IsShown(), false, "still closed")
end)
