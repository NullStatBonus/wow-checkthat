local ct = ...
ct.test("same level Raise and Lower", function(ctx)
    local clicks, phase = {}, 0
    local function button(name, parent, x, y, color)
        local f = CreateFrame("Button", name, parent)
        f:SetSize(parent == UIParent and 260 or 60, parent == UIParent and 140 or 40)
        f:SetPoint("CENTER", parent, "CENTER", x, y)
        f:EnableMouse(true)
        -- The higher sublevel is created first, so creation order cannot stand in for draw order.
        local top = f:CreateTexture(nil, "ARTWORK", nil, 1)
        top:SetAllPoints(f)
        top:SetColorTexture(unpack(color))
        local bottom = f:CreateTexture(nil, "ARTWORK", nil, 0)
        bottom:SetAllPoints(f)
        bottom:SetColorTexture(0, 0, 0, 1)
        f:SetScript("OnClick", function() clicks[#clicks + 1] = name end)
        return f
    end
    local a = button("LayerProbeA", UIParent, 0, 0, { 1, 0, 0, 1 })
    local b = button("LayerProbeB", UIParent, 0, 0, { 0, 1, 0, 1 })
    a:SetFrameStrata("DIALOG")
    b:SetFrameStrata("DIALOG")
    local ac = button("LayerProbeChildA", a, 80, 0, { 1, 1, 0, 1 })
    local bc = button("LayerProbeChildB", b, 80, 0, { 0, 0, 1, 1 })
    local level = button("LayerProbeLevel", b, -80, 0, { 1, 0, 1, 1 })
    level:SetFrameLevel(a:GetFrameLevel() + 5)
    local strata = button("LayerProbeStrata", b, 0, 45, { 1, 1, 1, 1 })
    strata:SetFrameStrata("FULLSCREEN_DIALOG")
    strata:SetFrameLevel(a:GetFrameLevel())
    a:SetScript("OnClick", function()
        clicks[#clicks + 1] = "LayerProbeA"
        a:Lower()
        phase = 2
    end)
    b:SetScript("OnClick", function()
        clicks[#clicks + 1] = "LayerProbeB"
        if phase == 0 then a:Raise(); phase = 1 end
    end)
    local function focus(target)
        ctx.moveCursor(target)
        ctx.ok(target:IsMouseMotionFocus(), target:GetName() .. " has cursor focus")
    end
    local function snapshot(parent, child, label)
        ctx.eq(a:GetFrameLevel(), 1, "parent level remains one")
        ctx.eq(a:GetFrameLevel(), b:GetFrameLevel(), "equal parent levels")
        ctx.eq(ac:GetFrameLevel(), bc:GetFrameLevel(), "equal child levels")
        focus(parent)
        focus(child)
        focus(level)
        focus(strata)
        return ctx.capture and ctx.capture(label)
    end
    if snapshot(b, bc, "initial") then
        ctx.eq(phase, 2, "live stack returned to B")
        ctx.same(clicks, {
            "LayerProbeChildB", "LayerProbeLevel", "LayerProbeStrata", "LayerProbeB",
            "LayerProbeChildA", "LayerProbeLevel", "LayerProbeStrata", "LayerProbeA",
            "LayerProbeChildB", "LayerProbeLevel", "LayerProbeStrata", "LayerProbeB",
        }, "browser dispatch follows stack and precedence")
    else
        snapshot(b, bc, "untouched")
        a:Raise()
        snapshot(a, ac, "raised")
        a:Lower()
        snapshot(b, bc, "lowered")
    end
end)

ct.test("fallback button artwork and label", function(ctx)
    local f = CreateFrame("BUTTON", "FallbackPaintButton", UIParent)
    f:SetSize(180, 36)
    f:SetPoint("CENTER")
    f:SetText("Fallback label")
    f:EnableMouse(true)
    local background = f:CreateTexture("FallbackPaintBackground", "BACKGROUND")
    background:SetAllPoints(f)
    background:SetTexture("Interface\\CheckThatFixture\\MissingBackground")
    local highlight = f:CreateTexture("FallbackPaintHighlight", "HIGHLIGHT")
    highlight:SetAllPoints(f)
    highlight:SetTexture("Interface\\CheckThatFixture\\MissingHighlight")
    f:SetHighlightTexture(highlight)
    ctx.capture("fallback.idle")
    ctx.hover(f)
    ctx.capture("fallback.hovered")
    ctx.leave(f)
    ctx.capture("fallback.leave")
end)
