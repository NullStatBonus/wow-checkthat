-- Each CTProbeFile addon notes its saved values, then replaces them. tools/test_ctprobe_session.py runs this once for each addon.
local ct = ...
ct.test("notes the saved values and writes new ones", function(ctx)
    local name, seen = next(CTProbeFiles)
    ctx.eq(seen.value, "nil"); ctx.eq(seen.atFile, "nil"); ctx.eq(#seen.errors, 0)
    ctx.reload()
    ctx.eq(CTProbeFiles[name].value, "written by the addon")
end)
