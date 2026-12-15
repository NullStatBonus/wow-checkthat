local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever reads an isolated credits display snapshot", function()
    T.eq(W.ok(9, function(ctx)
        local initiallyEmpty = #GetCreditsDisplayInfo()
        ctx.character({ player = { creditsDisplayInfo = {
            { isDefault = false, creditsFileID = 20, keyArt = "ClassicArt", background = "ClassicBg", name = "Classic", logo = 100 },
            { isDefault = true, creditsFileID = 21, keyArt = "ForeverArt", background = "ForeverBg", name = "Forever", logo = 101, soundKit = 22 },
        } } })
        local credits = GetCreditsDisplayInfo()
        local first, second = credits[1], credits[2]
        local result = W.J(initiallyEmpty, #credits,
            first.isDefault, first.creditsFileID, first.keyArt, first.background, first.name, first.logo, first.soundKit,
            second.isDefault, second.creditsFileID, second.keyArt, second.background, second.name, second.logo, second.soundKit)
        second.name = "Changed"
        return W.J(result, GetCreditsDisplayInfo()[2].name)
    end, W.FOREVER), "returned [0|2|false|20|ClassicArt|ClassicBg|Classic|100|nil|true|21|ForeverArt|ForeverBg|Forever|101|22|Forever]")
end)

test("Era does not expose the Forever credits display query", function()
    T.eq(W.ok(9, function()
        return type(GetCreditsDisplayInfo)
    end, W.ERA), "returned [nil]")
end)

test("Credits fixtures reject incomplete rows and sparse lists", function()
    W.charError({ player = { creditsDisplayInfo = { { isDefault = true } } } }, "invalid player.creditsDisplayInfo row")
    W.charError({ player = { creditsDisplayInfo = {
        [2] = { isDefault = true, creditsFileID = 1, keyArt = "Art", background = "Bg", name = "Credits", logo = 2 },
    } } }, "player.creditsDisplayInfo needs a dense list")
end)

W.finish()
