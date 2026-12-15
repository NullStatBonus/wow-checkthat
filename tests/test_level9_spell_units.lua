local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("level 9 profession info keeps specialization and skill line fields", function(ctx)
    ctx.character({ professions = {
        prof1 = { name = "Engineering", specializationIndex = 2, specializationOffset = 8, skillLineName = "Artisan" },
        prof2 = { name = "Mining" },
    } })
    assert(W.J(select(9, GetProfessionInfo(1))) == "2|8|Artisan")
    assert(W.J(select(9, GetProfessionInfo(2))) == "0|0")
    assert(select("#", GetProfessionInfo(3)) == 0)
    assert(not pcall(ctx.character, { professions = { prof1 = { specializationOffset = -1 } } }))
    assert(W.J(select(9, GetProfessionInfo(1))) == "2|8|Artisan")
end, "returned []")

W.both("level 9 unit visibility follows the observed unit instead of token existence", function(ctx)
    ctx.character({ target = { name = "Hidden", visible = false }, mouseover = { name = "Observed" } })
    assert(UnitExists("target") and UnitIsVisible("target") == false)
    assert(UnitIsVisible("mouseover") == true and UnitIsVisible("focus") == false)
    ctx.character({ target = { name = "Hidden", visible = true } })
    assert(UnitIsVisible("target") == true)
    assert(not pcall(ctx.character, { target = { name = "Invalid", visible = 1 } }))
    assert(UnitIsVisible("target") == true)
end, "returned []")

W.both("level 9 talent snapshots can notify an involuntary player or pet reset", function(ctx)
    local events = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TALENTS_INVOLUNTARILY_RESET")
    frame:SetScript("OnEvent", function(_, _, ...)
        local pet = ...
        assert(select("#", ...) == 1 and type(pet) == "boolean")
        events[#events + 1] = pet
    end)
    ctx.character({ talents = { tabs = {}, unspent = 2 } })
    assert(#events == 0)
    ctx.character({ talents = { tabs = {}, unspent = 3, involuntaryReset = "player" } })
    ctx.character({ talents = { tabs = {}, unspent = 3, involuntaryReset = "pet" } })
    assert(#events == 2 and events[1] == false and events[2] == true)
    ctx.character({ talents = { tabs = {}, unspent = 3 } })
    assert(#events == 2)
    assert(not pcall(ctx.character, { talents = { involuntaryReset = true } }))
    assert(#events == 2)
end, "returned []")

W.finish()
