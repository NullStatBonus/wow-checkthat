local ct = ...
-- Set only by the local calibration comparison. Keep the standard fixtures
-- independent of the user's display and always read plain numbers.
local display = os.getenv("CT_VISUAL_CALIBRATION_SCREEN")
local override
if display then
    local w, h, scale = display:match("^(%d+),(%d+),([%d.]+)$")
    assert(w and tonumber(scale) and tonumber(scale) > 0, "invalid calibration screen")
    override = { width = tonumber(w), height = tonumber(h), uiScale = tonumber(scale) }
end
ct.test("visual calibration panel", function(ctx)
    -- Both captures used the same monitor with different UI scales.
    local forever = ct.interface == 16001
    local screen = { width = 5120, height = 1440, uiScale = forever and 0.64 or 0.9 }
    screen = override or screen
    ctx.character({ screen = screen })
    if screen.uiScale then SetupFullscreenScale() end
    ctx.ok(not ctx.ns.panel:IsShown(), "panel starts hidden")
    ctx.slash("/ctvisualcal")
    local batch = VisualCalibrationDB
    ctx.ok(ctx.ns.panel:IsShown(), "command opens the panel")
    ctx.same(batch.physical, { screen.width, screen.height }, "physical viewport")
    ctx.ok(batch.build and batch.interface == ct.interface and batch.scale > 0, "build and scale recorded")
    ctx.eq(batch.locale, GetLocale(), "locale recorded")
    ctx.ok(math.abs(batch.panel.rect[3] - 520) < 0.001 and math.abs(batch.panel.rect[4] - 402) < 0.001, "panel size")
    if override then
        ctx.ok(math.abs(batch.scale - screen.uiScale) < 0.001, "requested UI scale")
    else
        ctx.ok(math.abs(batch.viewport[1] - (forever and 4266.667 or 3034.074)) < 0.001 and
            math.abs(batch.viewport[2] - (forever and 1200 or 853.333)) < 0.001, "native logical viewport")
        ctx.ok(math.abs(batch.scale - screen.uiScale) < 0.001, "native effective scale")
    end
    ctx.ok(batch.clip.width > 0 and batch.clip.font[1], "font and glyph width")
    ctx.eq(batch.scroll.offset, 8, "scroll offset")
    ctx.ok(batch.scroll.contentHeight > batch.scroll.rect[4], "scroll viewport clips content")
    ctx.ok(batch.tab.unavailable or batch.tab.rect[3] > 0, "tab geometry or explicit absence")
    if not override and (batch.build == (forever and "71542" or "71313") or forever and batch.build == "71619") then
        local pixels = batch.physical[2] / batch.viewport[2]
        ctx.ok(math.abs(batch.clip.width * pixels - (forever and 148 or 209)) <= (forever and 1.01 or 3.01),
            "clipped label width within measured tolerance")
        if not batch.tab.unavailable and VisualCalibrationTab:GetScript("OnShow") then
            ctx.eq(select(2, VisualCalibrationTab.Text:GetFont()), 10, "stock tab uses the small font")
            ctx.ok(math.abs(batch.tab.rect[3] * pixels - (forever and 94 or 253.625)) <= (forever and 1.01 or 2.01),
                "tab width within measured tolerance")
        end
    end
    ctx.ok(batch.stack.cover.strata ~= batch.stack.base.strata, "different strata after reparenting")
    local b = batch.buttons
    ctx.same(b["level-low"].rect, b["level-high"].rect, "overlap geometry")
    ctx.ok(b["level-high"].level > b["level-low"].level, "different stacking levels")
    ctx.eq(b["passive-high"].mouse, false, "visible cover ignores mouse")
    ctx.eq(b["alpha-high"].alpha, 0, "alpha-zero cover")
    ctx.same(b["inset-high"].insets, { 36, 0, 0, 0 }, "inset geometry")
    ctx.ok(batch.clip.text[3] > batch.clip.rect[3], "clipped text bounds")
    ctx.eq(batch.atlas.name, "128-RedButton-ArrowDown", "atlas identity")
    local function report(line) io.write(line, "\n") end
    report(("build=%s interface=%d scale=%.6f physical=%s viewport=%s screen=%s"):format(
        batch.build, batch.interface, batch.scale, table.concat(batch.physical, ","),
        table.concat(batch.viewport, ","), table.concat(batch.screen, ",")))
    report("panel=" .. table.concat(batch.panel.rect, ","))
    for _, id in ipairs({ "plain", "level-low", "level-high", "passive-low", "passive-high",
                          "alpha-low", "alpha-high", "inset-low", "inset-high" }) do
        local v = b[id]
        report(("%s rect=%s scale=%.6f level=%d strata=%s alpha=%.6f mouse=%s insets=%s"):format(
            id, table.concat(v.rect, ","), v.scale, v.level, v.strata, v.alpha, tostring(v.mouse),
            table.concat(v.insets, ",")))
    end
    report("clip=" .. table.concat(batch.clip.rect, ",") .. " text=" .. table.concat(batch.clip.text, ","))
    report(("locale=%s font=%s width=%s scroll=%s tab=%s"):format(batch.locale,
        batch.clip.font[1], batch.clip.width, batch.scroll.offset, batch.tab.template or "unavailable"))
    report("stack=" .. batch.stack.base.strata .. "/" .. batch.stack.cover.strata)
    if batch.tab.rect then report("tabWidth=" .. batch.tab.rect[3]) end
    report("atlas=" .. batch.atlas.name .. " rect=" .. table.concat(batch.atlas.rect, ",")
        .. " texCoord=" .. table.concat(batch.atlas.texCoord, ","))
    local handled = ctx.capture and ctx.capture("ready")
    if not handled then
        -- Direct modeled dispatch checks the recorder. No native hit routing claim.
        ctx.click(ctx.ns.buttons.plain)
        ctx.click(ctx.ns.buttons["level-high"])
        ctx.click(ctx.ns.buttons["passive-low"])
        ctx.click(ctx.ns.buttons["alpha-high"])
        ctx.click(ctx.ns.buttons["inset-low"])
        ctx.click(ctx.ns.buttons["inset-high"])
        local ids = {}
        for i, click in ipairs(batch.clicks) do ids[i] = click.id end
        ctx.same(ids, { "plain", "level-high", "passive-low", "alpha-high", "inset-low", "inset-high" }, "deterministic click IDs")
    end
    if override and handled then
        local ids = {}
        for i, click in ipairs(batch.clicks) do ids[i] = click.id end
        report("receivers=" .. table.concat(ids, ","))
    end
    if ctx.capture then ctx.capture("recorded") end
end)
