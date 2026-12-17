local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc.." refreshes named font colors from this build's palette", function()
        W.ok(9, function(ctx)
            local frame = CreateFrame("Frame")
            local line = frame:CreateFontString(nil, nil, "GameFontNormal")
            line:SetFormattedText(HUD_EDIT_MODE_NEW_LAYOUT, "Test")
            T.same(ctx.namedTextColors(line), { PURE_GREEN_COLOR = { 0, 1, 0 } })
            local text = "|cnNORMAL_FONT_COLOR:Test|r ||cnPURE_GREEN_COLOR:escaped|r |cnNOT_A_COLOR:x|r |cnIQ3:y|r"
            line:SetText(text)
            local colors = ctx.namedTextColors(line)
            local rgb = colors.NORMAL_FONT_COLOR
            T.eq(math.floor(rgb[2]*255+.5), toc == W.ERA and 209 or 210)
            T.same(colors, { NORMAL_FONT_COLOR = { 1, rgb[2], 0 } })
            rgb[1] = 0
            T.eq(ctx.namedTextColors(line).NORMAL_FONT_COLOR[1], 1)
            -- Simulate a changed backing string before the stock refresh.
            rawset(line, "text", HUD_EDIT_MODE_NEW_LAYOUT)
            ScrollingMessageFrameMixin.OnColorsUpdated({visibleLines={line}, scrollOffset=0,
                historyBuffer={GetEntryAtIndex=function() return true end}})
            T.same(ctx.namedTextColors(line), { PURE_GREEN_COLOR = { 0, 1, 0 } })
            T.eq(line:GetText(), HUD_EDIT_MODE_NEW_LAYOUT)
            T.same({line:GetTextColor()}, {1,1,1,1})
            line:ClearText()
            T.same(ctx.namedTextColors(line), {})
            T.raises(function() ctx.namedTextColors(frame) end, "FontString")
        end, toc)
    end)

    test(toc.." color snapshots refresh spell widgets only for changed keys and resets", function()
        W.ok(9, function(ctx)
            local poor, epic = Enum.ColorOverride.ItemQualityPoor, Enum.ColorOverride.ItemQualityEpic
            local seen = W.watch("COLOR_OVERRIDE_UPDATED", "COLOR_OVERRIDES_RESET")
            local widget, refreshes = CreateFrame("Frame"), 0
            widget.SetIconAndBorderDisplay = function() refreshes = refreshes + 1 end
            widget:SetScript("OnEvent", UIWidgetBaseSpellTemplateMixin.OnEvent)
            widget:RegisterEvent("COLOR_OVERRIDE_UPDATED")
            widget:RegisterEvent("COLOR_OVERRIDES_RESET")
            local colors = { [epic] = { 1, 0, 0 }, [poor] = { 0, 1, 0 } }
            ctx.state({ colorOverrides = colors })
            ctx.state({ colorOverrides = colors })
            colors[epic][1] = .5
            ctx.state({ colorOverrides = colors })
            if C_ColorOverrides then
                T.eq(C_ColorOverrides.GetColorOverrideInfo(epic).overrideColor.r, .5)
            end
            ctx.state({ colorOverrides = { [epic] = colors[epic] } })
            ctx.state({ colorOverrides = false })
            ctx.state({ colorOverrides = false })
            ctx.advance(0)
            T.same(seen, { "COLOR_OVERRIDE_UPDATED|0", "COLOR_OVERRIDE_UPDATED|4", "COLOR_OVERRIDE_UPDATED|4",
                "COLOR_OVERRIDE_UPDATED|0", "COLOR_OVERRIDES_RESET" })
            T.eq(refreshes, 5)
            if toc == W.ERA then T.eq(C_ColorOverrides, nil)
            else T.eq(C_ColorOverrides.GetColorOverrideInfo(epic), nil) end
        end, toc)
    end)
end

test("invalid color snapshots preserve Forever overrides and publish no partial changes", function()
    W.ok(9, function(ctx)
        ctx.state({ colorOverrides = { [0] = { .5, 0, 0 } } })
        ctx.advance(0)
        local seen = W.watch("COLOR_OVERRIDE_UPDATED", "COLOR_OVERRIDES_RESET")
        for _, bad in ipairs({ true, { [8] = { 1, 0, 0 } }, { [0] = { 1, 2, 0 } },
            { [0] = { 1, 0, 0 }, [4] = { 0, 1 } }, { [0] = { 0/0, 0, 0 } } }) do
            T.raises(function() ctx.state({ colorOverrides = bad }) end, "colorOverrides")
        end
        ctx.advance(0)
        T.eq(C_ColorOverrides.GetColorOverrideInfo(0).overrideColor.r, .5)
        T.same(seen, {})
    end, W.FOREVER)
end)

test("Forever refreshes item quality markup on visible history lines", function()
    W.ok(9, function(ctx)
        local frame = CreateFrame("Frame")
        local line, hidden = frame:CreateFontString(nil, nil, "GameFontNormal"), frame:CreateFontString(nil, nil, "GameFontNormal")
        local markup = "|cnIQ3:Rare|r ||cnIQ2:escaped|r |cnIQ99:unknown|r |cnI||Q1:broken|r"
        line:SetText(markup)
        hidden:SetFormattedText("%s", markup)
        local initial = ctx.itemTextColors(line)
        local rgb = C_ColorOverrides.GetColorForQuality(3)
        T.same(initial, { [3] = { rgb.r, rgb.g, rgb.b } })
        local chat = { visibleLines = { line, hidden }, scrollOffset = 2,
            historyBuffer = { GetEntryAtIndex = function(_, i) return i == 3 end } }
        local key = Enum.ColorOverride.ItemQualityRare
        ctx.state({ colorOverrides = { [key] = { .25, .75, .125 } } })
        T.same(ctx.itemTextColors(line), initial)
        ScrollingMessageFrameMixin.OnColorsUpdated(chat)
        local resolved = ctx.itemTextColors(line)
        T.same(resolved, { [3] = { .25, .75, .125 } })
        resolved[3][1] = 1
        T.eq(ctx.itemTextColors(line)[3][1], .25)
        T.same(ctx.itemTextColors(hidden), initial)
        T.eq(line:GetText(), markup)
        T.same({ line:GetTextColor() }, { 1, 1, 1, 1 })
        ctx.state({ colorOverrides = false })
        line:OnColorsUpdated()
        T.same(ctx.itemTextColors(line), initial)
        line:SetText("plain")
        T.same(ctx.itemTextColors(line), {})
        T.raises(function() ctx.itemTextColors(frame) end, "FontString")
    end, W.FOREVER)
end)

test("Era does not infer item color markup from Forever", function()
    W.ok(9, function(ctx)
        local line = CreateFrame("Frame"):CreateFontString(nil, nil, "GameFontNormal")
        line:SetText("|cnIQ3:Rare|r")
        T.raises(function() ctx.itemTextColors(line) end, "Forever")
    end, W.ERA)
end)

W.finish()
