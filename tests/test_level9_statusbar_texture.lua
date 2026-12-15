local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " fresh status bar needs a fill texture before setting color", function()
        W.final(function()
            local bar = CreateFrame("StatusBar", nil, UIParent)
            T.eq(bar:GetStatusBarTexture(), nil)
            T.eq(select("#", bar:GetStatusBarTexture()), 1)
            bar:SetStatusBarColor(0, 0, 1, 1)
            T.same({ bar:GetStatusBarColor() }, { 1, 1, 1, 1 })
            T.eq(bar:GetStatusBarTexture(), nil)
            bar:SetStatusBarTexture(1234)
            T.eq(bar:GetStatusBarTexture():GetTexture(), 1234)
            T.same({ bar:GetStatusBarColor() }, { 1, 1, 1, 1 })
            bar:SetStatusBarColor(0, 1, 0, 1)
            T.same({ bar:GetStatusBarColor() }, { 0, 1, 0, 1 })
        end, client[2])
    end)
end

W.finish()
