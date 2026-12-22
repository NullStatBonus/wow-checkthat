-- Gap #1060. Infinity and not-a-number can make a file the game cannot read, so they have a file of their own.
-- CTProbeSaved notes what came back, before login. Then the values are set again for the next save.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    CTProbeSavedOddValues = { inf = math.huge, minusInf = -math.huge, nan = math.huge - math.huge, after = "text" }
end)
