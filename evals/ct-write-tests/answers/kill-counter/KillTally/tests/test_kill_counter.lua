local ct = ...

ct.test("count: a kill adds one to the total", function(ctx)
    ctx.fire("PLAYER_XP_UPDATE", "player")
    ctx.eq(KillTallyDB.total, 1, "one kill")
    ctx.fire("PLAYER_XP_UPDATE", "party1")
    ctx.eq(KillTallyDB.total, 1, "another unit does not count")
end)

ct.test("reset: /tally reset sets the total to 0", function(ctx)
    ctx.fire("PLAYER_XP_UPDATE", "player")
    ctx.slash("/tally reset")
    ctx.eq(ctx.said()[#ctx.said()], "KillTally: 0", "chat line")
end)

ct.test("reload: the total is kept after a reload", function(ctx)
    ctx.fire("PLAYER_XP_UPDATE", "player")
    ctx.reload()
    ctx.slash("/tally")
    ctx.eq(ctx.said()[#ctx.said()], "KillTally: 1", "chat line after reload")
end)
