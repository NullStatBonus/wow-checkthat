local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever distinguishes idle numeric defaults from supplied zero values", function()
    local queries = {
        GetPreviousArenaSeason = function() return GetPreviousArenaSeason() end,
        ["C_SeasonInfo.GetCurrentDisplaySeasonID"] = function() return C_SeasonInfo.GetCurrentDisplaySeasonID() end,
        GetUnitEmpowerMinHoldTime = function() return GetUnitEmpowerMinHoldTime("player") end,
    }
    for name, query in pairs(queries) do
        local detail, run = W.ok(9, function(ctx)
            ctx.character({ player = { seasonDisplayID = 0 }, pvp = { previousArenaSeason = 0 },
                casting = { player = { name = "Cast", channel = true, duration = 2,
                    empower = { stages = { 1 }, minHoldTime = 0 } } } })
            return query()
        end, W.FOREVER)
        T.eq(detail, "returned [0]")
        local _, idle = W.ok(9, query, W.FOREVER)
        local function defaulted(result)
            for _, entry in ipairs(result.emptyCalls or {}) do
                if entry.name == name then return entry.defaulted end
            end
        end
        T.eq(defaulted(idle), true, name)
        T.eq(defaulted(run), nil, name)
    end
end)

test("Forever arena, display and reward seasons are independent", function()
    W.ok(9, function(ctx)
        local pvp, season = C_PvP, C_SeasonInfo
        assert(GetPreviousArenaSeason() == 0 and season.GetCurrentDisplaySeasonID() == 0)
        ctx.character({ player = { seasonDisplayExpansion = 1, seasonDisplayID = 12 },
            pvp = { season = 5, previousArenaSeason = 4, seasonSecondsLeft = 7 } })
        assert(GetCurrentArenaSeason() == 5 and GetPreviousArenaSeason() == 4)
        assert(season.GetCurrentDisplaySeasonExpansion() == 1 and season.GetCurrentDisplaySeasonID() == 12)
        assert(season.GetTimeUntilCurrentPVPSeasonEnd() == 7)
        assert(pvp.GetUIDisplaySeason() == 0 and pvp.GetSeasonBestInfo() == 0)
        ctx.character({ pvp = { season = 5, seasonRewards = { tierID = 21, nextTierID = 25,
            display = 3, achievementID = 1234, blitz = { [71] = { rating = 1000 } },
            soloShuffle = { [72] = { rating = 1200 } } } } })
        assert(GetCurrentArenaSeason() == 5 and GetPreviousArenaSeason() == 0)
        local best, nextTier = pvp.GetSeasonBestInfo()
        assert(best == 21 and nextTier == 25)
        assert(pvp.GetUIDisplaySeason() == 3 and pvp.GetPVPSeasonRewardAchievementID() == 1234)
        local blitz = pvp.GetPersonalRatedBGBlitzSpecStats()
        blitz[71].rating = 2000
        assert(pvp.GetPersonalRatedBGBlitzSpecStats()[71].rating == 1000)
        assert(pvp.GetPersonalRatedSoloShuffleSpecStats()[72].rating == 1200)
        ctx.character({ pvp = { season = { tierID = 45, nextTierID = 50 } } })
        best, nextTier = pvp.GetSeasonBestInfo()
        assert(best == 45 and nextTier == 50 and GetCurrentArenaSeason() == 0)
        ctx.character({ pvp = false })
        assert(pvp.GetUIDisplaySeason() == 0 and GetPreviousArenaSeason() == 0)
    end, W.FOREVER)
end)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("war game confirmations preserve the server payload " .. client, function()
        W.ok(9, function(ctx)
            local sent, replies = 0, {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("WARGAME_INVITE_SENT")
            f:RegisterEvent("WARGAME_REQUEST_RESPONSE")
            f:SetScript("OnEvent", function(_, event, ...)
                if event == "WARGAME_INVITE_SENT" then
                    assert(select("#", ...) == 0)
                    sent = sent + 1
                else
                    local guid, name, accepted = ...
                    assert(select("#", ...) == 3 and guid == "Player-1-00000020")
                    replies[#replies + 1] = { name = name, accepted = accepted }
                end
            end)
            ctx.character({ pvp = { warGameInviteSent = 1 } })
            assert(sent == 1 and #replies == 0)
            ctx.character({ pvp = { warGameInviteSent = 1,
                warGameReply = { guid = "Player-1-00000020", accepted = false } } })
            assert(sent == 1 and #replies == 1 and replies[1].name == nil and replies[1].accepted == false)
            ctx.character({ pvp = { warGameInviteSent = 2,
                warGameReply = { guid = "Player-1-00000020", name = "Rival", accepted = true } } })
            assert(sent == 2 and #replies == 2 and replies[2].name == "Rival" and replies[2].accepted)
            ctx.character({ pvp = false })
            assert(sent == 2 and #replies == 2)
        end, client)
    end)
end

W.finish()
