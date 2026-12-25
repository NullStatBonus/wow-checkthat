-- The shadow of the game's fonts as measured on both clients (docs/contracts.md, "One recorded session").
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function shadow(font)
    local x, y = font:GetShadowOffset()
    local out = { x, y, font:GetShadowColor() }
    for i, v in ipairs(out) do out[i] = math.floor(v * 100 + 0.5) / 100 end
    return out
end

W.both("game fonts answer their measured shadow", function()
    T.same(shadow(GameFontNormal), { 1, -1, 0, 0, 0, 1 })
    T.same(shadow(QuestTitleFont), { 1, -1, 0.49, 0.35, 0.05, 1 })
    T.same(shadow(GameTooltipText), { 0, 0, 0, 0, 0, 0 })
end, "returned []")

W.both("a change to a game font wins over its measured shadow", function()
    GameFontNormal:SetShadowOffset(3, -2)
    GameFontNormal:SetShadowColor(1, 0, 0, 0.5)
    T.same(shadow(GameFontNormal), { 3, -2, 1, 0, 0, 0.5 })
end, "returned []", nil, true)

W.both("a copy of a game font has its shadow", function()
    local copy = CreateFont("CTShadowCopy")
    copy:CopyFontObject("QuestTitleFont")
    T.same(shadow(copy), { 1, -1, 0.49, 0.35, 0.05, 1 })
    T.eq(copy.stockShadow, false)
end, "returned []")

W.finish()
