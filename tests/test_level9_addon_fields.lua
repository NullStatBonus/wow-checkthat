-- An addon's own field on a frame never changes what the fake client takes the frame for (#1170).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("level 9: an addon field named lines leaves a frame a frame", function()
    for _, client in ipairs(W.BOTH) do W.final(function()
        for _, kind in ipairs({ "Frame", "Button", "EditBox", "Slider" }) do
            for _, value in ipairs({ 3, "three", { "a", "b" } }) do
                local f = CreateFrame(kind, nil, UIParent)
                f.lines = value
                f:Show()
                f:Hide()
                f:SetPoint("CENTER")
                T.ok(rawequal(f.lines, value), kind)
                if kind == "EditBox" then f:SetText("typed"); T.eq(f:GetText(), "typed") end
                if kind == "Button" then f:SetText("label"); T.eq(f:GetText(), "label") end
                T.ok(rawequal(f.lines, value), kind)
                T.eq(f.NumLines, nil)
            end
        end
        local s = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        s.lines = 2
        s:SetText("label")
        T.eq(s:GetText(), "label")
        T.eq(s.lines, 2)
    end, client[2]) end
end)

test("level 9: a tooltip keeps its text apart from an addon field named lines", function()
    for _, client in ipairs(W.BOTH) do W.final(function()
        local tip = CreateFrame("GameTooltip", "FieldTip", UIParent, "GameTooltipTemplate")
        tip:SetOwner(UIParent, "ANCHOR_RIGHT")
        tip:AddLine("before")
        T.eq(tip.lines[1].left, "before") -- a released test may read them here
        tip:ClearLines()
        T.eq(#tip.lines, 0)
        local own = { "mine" }
        tip.lines = own
        tip:SetOwner(UIParent, "ANCHOR_RIGHT")
        tip:AddLine("one")
        tip:AddDoubleLine("two", "right")
        tip:Show()
        T.eq(tip:NumLines(), 2)
        T.eq(FieldTipTextLeft1:GetText(), "one")
        T.eq(FieldTipTextRight2:GetText(), "right")
        tip:ClearLines()
        T.eq(tip:NumLines(), 0)
        T.ok(rawequal(tip.lines, own) and #own == 1 and own[1] == "mine", "the addon's table stays its own")
    end, client[2]) end
end)

W.finish()
