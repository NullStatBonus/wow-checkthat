-- When the text region of an edit box shows its text, as measured on both clients (docs/contracts.md, "One recorded session").
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function box(width)
    local b = CreateFrame("EditBox", nil, UIParent, "InputBoxTemplate")
    b:SetAutoFocus(false)
    b:SetPoint("CENTER")
    if width then b:SetSize(width, 20) end
    for _, r in ipairs({ b:GetRegions() }) do
        if r:GetObjectType() == "FontString" then return b, r end
    end
end

W.both("the text region of an edit box shows new text in the next frame", function(st)
    local b, region = box(120)
    b:SetText("before")
    T.eq(b:GetText(), "before"); T.eq(region:GetText(), nil)
    st.advance(0.05)
    T.eq(region:GetText(), "before")
    b:SetText("A")
    T.eq(b:GetText(), "A"); T.eq(region:GetText(), "before")
    st.advance(0.05)
    T.eq(region:GetText(), "A")
end, "returned []")

W.both("the text region of an edit box without a size stays empty", function(st)
    local b, region = box()
    b:SetText("A")
    st.advance(0.5)
    T.eq(b:GetText(), "A"); T.eq(region:GetText(), nil)
    b:SetSize(120, 20)
    st.advance(0.05)
    T.eq(region:GetText(), "A")
end, "returned []")

W.finish()
