-- The game's run, offline: every case gets the answer that Expected.lua holds, also when it runs a second time (#1108).
local ct = ...
ct.test("the simulator gives the answers of Expected.lua", { level = 10, predicts = { "layout" } }, function(ctx)
    ctx.run("start", { plan = "Sample" })
    ctx.entry("sample", "layout")
    for _ = 1, 150 do ctx.advance(0.1) end
    local got
    for _, line in ipairs(ctx.reports()) do got = line:match("^%[CTSample%] layout=(.*)") or got end
    ctx.eq(got, "(" .. ctx.ns.expected.layout.n .. " compared 0 different 0 errors 0 unstable)")
end)
ct.test("a wrong answer is counted and kept with its text", { level = 10 }, function(ctx)
    ctx.run("start", { plan = "Sample" })
    local want = ctx.ns.expected.layout
    want.n = 60
    want.hashes = want.hashes:sub(1, 6 * 16) .. "zzzzzz" .. want.hashes:sub(6 * 17 + 1)
    ctx.entry("sample", "layout")
    for _ = 1, 10 do ctx.advance(0.1) end
    local out = CTSampleDB.layout
    ctx.eq(out.count, 1)
    ctx.eq(out.different[17], (ctx.ns.answer("layout", ctx.ns.cases("layout", want.seed, 17)[17])))
    ctx.eq(out.compared, 60)
    ctx.eq(out.finished, true)
end)
ct.test("an error is counted, also when the simulator had the same one", { level = 10 }, function(ctx)
    ctx.run("start", { plan = "Sample" })
    ctx.ns.expected.layout = { seed = 5, n = 10, hashes = ("error "):rep(10) }
    ctx.ns.areas.layout.run = function() error("no", 0) end
    ctx.entry("sample", "layout")
    ctx.advance(0.1); ctx.advance(0.1)
    ctx.eq(CTSampleDB.layout.errors, 10)
    ctx.eq(CTSampleDB.layout.count, 10)
end)
