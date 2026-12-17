local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever reports the explicit raid finder choice while the finder is enabled", function()
    W.ok(9, function(ctx)
        T.eq((GetBestRFChoice()), nil)
        ctx.character({ lfg = {
            dungeons = { [64] = { name = "Crypt" }, [93] = { name = "Vault" } },
            bestChoice = 64,
            raidChoiceOrder = { -2, 64, 93 },
            bestRaidChoice = 93,
        } })
        T.eq(GetBestRFChoice(), 93)
        H.stub(C_LFGInfo, "IsLFREnabled", function() return false end)
        T.eq((GetBestRFChoice()), nil)
    end, W.FOREVER)
end)

test("Forever rejects an unknown raid finder choice", function()
    W.ok(9, function(ctx)
        T.raises(function()
            ctx.character({ lfg = { bestRaidChoice = 93 } })
        end, "lfg.bestRaidChoice needs a known dungeon")
    end, W.FOREVER)
end)

test("Era does not report a raid finder choice", function()
    W.ok(9, function(ctx)
        ctx.character({ lfg = {
            dungeons = { [93] = { name = "Vault" } },
            bestRaidChoice = 93,
        } })
        T.eq((GetBestRFChoice()), nil)
    end, W.ERA)
end)

W.finish()
