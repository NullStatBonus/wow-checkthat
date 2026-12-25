local ct = ...

local function dings(ctx)
    local n = 0
    for _, line in ipairs(ctx.said()) do
        if line == "ChimeBox: ding" then n = n + 1 end
    end
    return n
end

ct.test("click: a click turns the chime off", function(ctx)
    ctx.slash("/chime")
    ctx.click("ChimeBoxSound")
    ctx.fire("READY_CHECK", "Leader", 30)
    ctx.eq(dings(ctx), 0, "no chime when off")
end)

ct.test("reload: the choice stays", function(ctx)
    ctx.slash("/chime")
    ctx.click("ChimeBoxSound")
    ctx.reload()
    ctx.eq(ChimeBoxSound:GetChecked(), false, "box stays unchecked")
end)

ct.test("chime: a ready check chimes by default", function(ctx)
    ctx.fire("READY_CHECK", "Leader", 30)
    ctx.eq(dings(ctx), 1, "one chime")
end)
