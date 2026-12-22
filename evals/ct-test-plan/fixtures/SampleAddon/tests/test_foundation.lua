local ct = ...
ct.test("foundation in one session", {
    scenario = "foundation",
    predicts = { "version", "enable", "loaded", "alert", "display", "dismiss", "restore", "errors" },
}, function(ctx)
    ctx.run("start", { plan = "SampleAddon foundation" })
    ctx.eq(ctx.entry("version"), 10200, "version")
    ctx.slash("/sample testsettings on")
    ctx.eq(SampleAddonDB.testing, true, "enabled")
    ctx.reload()
    ctx.eq(ctx.entry("testing"), true, "saved")
    ctx.slash("/sample alert")
    ctx.eq(ctx.ns.banner:IsShown(), true, "visible")
    ctx.eq(ctx.entry("display"), "Sample alert", "text")
    if ctx.capture then ctx.capture("display", { banner = ctx.ns.banner }) end
    ctx.slash("/sample dismiss")
    ctx.eq(ctx.ns.banner:IsShown(), false, "hidden")
    ctx.slash("/sample testsettings off")
    ctx.eq(SampleAddonDB.testing, nil, "restored")
    ctx.eq(ctx.entry("testing"), false, "clean")
    ctx.run("end")
end)
