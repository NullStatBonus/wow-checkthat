local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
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

W.finish()
