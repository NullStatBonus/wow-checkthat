local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era scoreboard column clicks sort the active faction view before one update", function()
    W.ok(9, function(ctx)
        ctx.character({ pvp = { scores = {
            { name = "Oak", faction = 1, honorGained = 2, prematchMMR = 20 },
            { name = "Ash", faction = 0, honorGained = 9, prematchMMR = 30 },
            { name = "Elm", faction = 1, honorGained = 5, prematchMMR = 10 },
        } } })
        SetBattlefieldScoreFaction(1)
        local f, observed = CreateFrame("Frame"), {}
        f:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
        f:SetScript("OnEvent", function() observed[#observed + 1] = GetBattlefieldScore(1) end)
        SortBattlefieldScoreData("cp")
        assert(#observed == 1 and observed[1] == "Elm" and GetNumBattlefieldScores() == 2)
        SortBattlefieldScoreData("preMatchMMR")
        assert(#observed == 2 and observed[2] == "Oak")
        SortBattlefieldScoreData("mmrPre")
        assert(#observed == 2)
        SetBattlefieldScoreFaction(nil)
        assert(GetBattlefieldScore(1) == "Ash")
        SortBattlefieldScoreData("name")
        assert(GetBattlefieldScore(2) == "Elm")
        f:UnregisterAllEvents()
    end, W.ERA)
end)

W.finish()
