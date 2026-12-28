-- The game's run, offline: every case gets the answer that Expected.lua holds, also when it runs a second time (#1108).
local ct = ...
local AREAS = { "layout", "points", "scroll", "visible", "values" }
local function report(ctx, key)
    local got
    for _, line in ipairs(ctx.reports()) do got = line:match("^%[CTSample%] " .. key .. "=(.*)") or got end
    return got
end
for _, area in ipairs(AREAS) do
    ct.test("the simulator gives the answers of Expected.lua: " .. area, { level = 10, predicts = { area } }, function(ctx)
        ctx.run("start", { plan = "Sample" })
        ctx.entry("sample", area)
        for _ = 1, 50 do ctx.advance(0.1) end
        ctx.eq(report(ctx, area), "(" .. ctx.ns.expected[area].n .. " compared 0 different 0 errors 0 unstable)")
    end)
end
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
ct.test("the collection measures every text and ends without an error", { level = 10 }, function(ctx)
    ctx.run("start", { plan = "Sample" })
    ctx.entry("collect")
    for _ = 1, 400 do ctx.advance(0.05); if report(ctx, "collect") then break end end
    local out = CTSampleDB.text
    ctx.eq(out.error, nil)
    ctx.ok((report(ctx, "collect") or "no answer"):find("^%(%d+ jobs 0 errors%)$"), report(ctx, "collect") or "no answer")
    ctx.eq(#out.texts, 2000)
    ctx.ok(out.letters["FRIZQT__ 12 "] and out.pairs["SKURRI 126"], "letters and pairs")
end)
