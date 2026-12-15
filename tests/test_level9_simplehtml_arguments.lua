local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("SimpleHTML formatting methods require a text type", function()
    local html = CreateFrame("SimpleHTML")
    local font = CreateFont("CTSimpleHTMLTestFont")
    local setters = {
        Font = { "Fonts\\FRIZQT__.TTF", 14, "" },
        ShadowColor = { 1, 0, 1, 0 },
        ShadowOffset = { 2, -3 },
        Spacing = { 4 },
        IndentedWordWrap = { true },
        FontObject = { "CTSimpleHTMLTestFont" },
        JustifyH = { "RIGHT" },
        JustifyV = { "TOP" },
        TextColor = { 0.1, 0.2, 0.3, 0.4 },
    }
    for property, args in pairs(setters) do
        local get, set = html["Get" .. property], html["Set" .. property]
        assert(not pcall(get, html), property .. " getter accepted no text type")
        assert(not pcall(set, html, unpack(args)), property .. " setter accepted no text type")
        assert(pcall(set, html, "P", unpack(args)), property .. " setter rejected a paragraph text type")
        assert(pcall(get, html, "P"), property .. " getter rejected a paragraph text type")
    end
    assert(not pcall(html.SetFont, html, "P", "Fonts\\FRIZQT__.TTF", 12))
    T.eq(select("#", html:SetFont("P", unpack(setters.Font))), 0)
    T.same({ html:GetFont("P") }, setters.Font)
    T.same({ html:GetShadowColor("P") }, setters.ShadowColor)
    T.same({ html:GetShadowOffset("P") }, setters.ShadowOffset)
    html:SetSpacing("H1", 7)
    T.eq(html:GetSpacing("P"), 4)
    T.eq(html:GetSpacing("H1"), 7)
    T.eq(html:GetIndentedWordWrap("P"), true)
    html:SetJustifyH("H1", "LEFT")
    assert(html:GetJustifyH("P") == "RIGHT")
    assert(html:GetJustifyH("H1") == "LEFT")
    assert(html:GetJustifyV("P") == "TOP")
    assert(html:GetFontObject("P") == font)
    html:SetTextColor("P", 1, 0, 1, 0)
    html:SetTextColor("H1", 0, 1, 0)
    T.same({ html:GetTextColor("P") }, { 1, 0, 1, 0 })
    T.same({ html:GetTextColor("H1") }, { 0, 1, 0, 1 })
    local label = CreateFrame("Frame"):CreateFontString()
    label:SetJustifyH("RIGHT")
    assert(label:GetJustifyH() == "RIGHT")
    return true
end, "returned [true]")

W.finish()
