local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("font strings ignore named color markup for width and character geometry", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local font = CreateFrame("Frame"):CreateFontString()
            font:SetFont("Fonts\\FRIZQT__.TTF", 10)
            font:SetSize(25, 10)
            font:SetJustifyH("LEFT")
            font:SetText("A|cnERROR_COLOR:B|rC")
            local b = font:CalculateScreenAreaFromCharacterSpan(17, 18)[1]
            return W.J(font:GetUnboundedStringWidth(), font:GetNumLines(), b.left, b.width, font:GetText())
        end, toc), "returned [15|1|5|5|A|cnERROR_COLOR:B|rC]")
    end
end)

test("edit boxes toggle a configured alternate input language and run the language script", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local box, other = CreateFrame("EditBox"), CreateFrame("EditBox")
            local events = {}
            box:SetScript("OnInputLanguageChanged", function(self, language)
                events[#events + 1] = language .. ":" .. self:GetInputLanguage()
            end)
            box:ToggleInputLanguage()
            ctx.character({ input = { alternateLanguage = "KOREAN" } })
            box:ToggleInputLanguage()
            local active = W.J(box:GetInputLanguage(), other:GetInputLanguage())
            box:ToggleInputLanguage()
            return W.J(active, box:GetInputLanguage(), table.concat(events, ","))
        end, toc), "returned [KOREAN|ROMAN|ROMAN|KOREAN:KOREAN,ROMAN:ROMAN]")
    end
end)

W.finish()
