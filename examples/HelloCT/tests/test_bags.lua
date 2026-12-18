-- A ct test file: run it with  ct test HelloCT
-- The word ct.test below is what makes ct test pick this file up.
local ct = ...

ct.test("a bag update is counted", { scenario = "bags", predicts = { "hello.bags" } }, function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(HelloCTDB.bags, 1, "bag updates")
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(HelloCTDB.bags, 2, "bag updates after a second one")
end)

ct.test("/hello reports the count to CheckThat during a run", { scenario = "report", predicts = { "hello.version", "hello.bags" } }, function(ctx)
    ctx.run("start", { plan = "Hello" })
    ctx.fire("BAG_UPDATE", 0)
    ctx.slash("/hello reset")
    ctx.eq(#ctx.reports(), 2, "reset facts")
    ctx.fire("BAG_UPDATE", 0)
    ctx.slash("/hello")
    ctx.same(ctx.reports(), { "[HelloCT] version=100", "[HelloCT] bags=0", "[HelloCT] version=100", "[HelloCT] bags=1" }, "facts")
end)
