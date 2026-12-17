local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("War Game eligibility reads the battleground index and explicit size bounds", function(ctx)
    assert(CanInitiateWarGame(1) == nil)
    ctx.character({ pvp = { battlegrounds = {
        { name = "Gulch", battlegroundID = 12, maxPlayers = 30,
            warGameEligibility = { canInitiate = true, minPlayers = 5, maxPlayers = 10 } },
        { name = "Basin", battlegroundID = 13, warGameEligibility = { canInitiate = false } },
        { name = "Valley", battlegroundID = 14 },
    } } })
    local eligible, minSize, maxSize = CanInitiateWarGame(1)
    assert(eligible == true and minSize == 5 and maxSize == 10, "fixture exposes eligibility and size bounds")
    assert(CanInitiateWarGame(2) == false and CanInitiateWarGame(3) == nil)
    assert(CanInitiateWarGame(12) == nil and CanInitiateWarGame("1") == nil and CanInitiateWarGame() == nil)
    T.raises(function()
        ctx.character({ pvp = { battlegrounds = {
            { name = "Gulch", warGameEligibility = { canInitiate = 1 } },
        } } })
    end, "pvp.battlegrounds.warGameEligibility")
    return "eligibility"
end, "returned [eligibility]")

W.finish()
