local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever exposes the legacy PvP talent count and independent failure buffer", function()
    W.ok(9, function(ctx)
        assert(GetNumUnspentPvpTalents() == 0 and #GetFailedPVPTalentIDs() == 0)
        local failures = 0
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("PLAYER_LEARN_PVP_TALENT_FAILED")
        frame:SetScript("OnEvent", function(_, _, ...)
            assert(select("#", ...) == 0)
            failures = failures + 1
            assert(table.concat(GetFailedPVPTalentIDs(), ",") == "871,432")
            assert(GetNumUnspentPvpTalents() == 2)
        end)
        ctx.character({ talents = {
            unspent = 3, unspentPvp = 2, failedLearn = "pvp",
            failedTalentIDs = { 19 }, failedPvpTalentIDs = { 871, 432 },
        } })
        assert(failures == 1 and GetNumUnspentTalents() == 3)
        local ids = GetFailedPVPTalentIDs()
        ids[1] = 99
        local ok, err = pcall(ctx.character, { talents = { failedPvpTalentIDs = { [2] = 27 } } })
        assert(not ok and err:find("talents.failedPvpTalentIDs", 1, true))
        ok, err = pcall(ctx.character, { talents = { unspentPvp = -1 } })
        assert(not ok and err:find("talents.unspentPvp", 1, true))
        ctx.character({ money = 10 })
        assert(table.concat(GetFailedPVPTalentIDs(), ",") == "871,432")
        ClearFailedPVPTalentIDs()
        ClearFailedPVPTalentIDs()
        assert(#GetFailedPVPTalentIDs() == 0 and failures == 1)
        assert(GetFailedTalentIDs()[1] == 19 and GetNumUnspentPvpTalents() == 2)
        frame:UnregisterAllEvents()
    end, W.FOREVER)
end)

test("Era lacks the legacy PvP talent buffer and unspent count APIs", function()
    W.ok(9, function()
        assert(GetFailedPVPTalentIDs == nil and ClearFailedPVPTalentIDs == nil and GetNumUnspentPvpTalents == nil)
    end, W.ERA)
end)

W.finish()
