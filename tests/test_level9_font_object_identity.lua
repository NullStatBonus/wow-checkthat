local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("native text widgets return Font objects", function()
    local host = CreateFrame("Frame", nil, UIParent)
    local text = host:CreateFontString()
    T.eq(text:GetFontObject(), nil)
    local custom = CreateFont("CTTestFontIdentity")
    for _, widget in ipairs({ text, CreateFrame("EditBox", nil, UIParent), CreateFrame("MessageFrame", nil, UIParent) }) do
        if widget ~= text then
            local default = widget:GetFontObject()
            T.eq(default:GetObjectType(), "Font")
            T.ok(rawequal(widget:GetFontObject(), default))
        end
        widget:SetFontObject("GameFontNormal")
        T.eq(widget:GetFontObject():GetObjectType(), "Font")
        T.ok(rawequal(widget:GetFontObject(), GameFontNormal))
        widget:SetFontObject("CTTestFontIdentity")
        T.ok(rawequal(widget:GetFontObject(), custom))
        widget:SetFontObject(GameFontNormal)
        T.ok(rawequal(widget:GetFontObject(), GameFontNormal))
    end
end, "returned []")

W.finish()
