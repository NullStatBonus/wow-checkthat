local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local forever, era = W.FOREVER, W.ERA

W.both("club errors require enabled clubs and a fresh result", function(ctx)
    local events = W.watch("CLUB_ERROR")
    local row = { action = Enum.ClubActionType.ErrorClubActionRedeemTicket,
        error = Enum.ClubErrorType.ErrorCommunitiesUnknownTicket, clubType = Enum.ClubType.BattleNet }
    ctx.character({ social = { clubError = row } })
    T.eq(#events, 0)
    ctx.character({ social = { clubsEnabled = true } })
    ctx.character({ social = { clubsEnabled = true, clubError = row } })
    T.eq(pcall(ctx.character, { social = { clubsEnabled = true, clubError = { action = row.action } } }), false)
    ctx.character({ social = { clubsEnabled = true, clubError = row } })
    T.same(events, { table.concat({ "CLUB_ERROR", row.action, row.error, row.clubType }, "|") })
    return #events
end, "returned [1]")

W.both("voice error snapshots dispatch only an explicit fresh failure", function(ctx)
    local events = W.watch("VOICE_CHAT_ERROR")
    local voice = { enabled = true, error = { platformCode = -24, statusCode = Enum.VoiceChatStatusCode.ProxyConnectionTimeOut } }
    ctx.state({ voice = voice })
    T.eq(pcall(ctx.state, { voice = { error = { platformCode = "invalid", statusCode = voice.error.statusCode } } }), false)
    ctx.state({ voice = voice })
    T.same(events, { "VOICE_CHAT_ERROR|-24|" .. voice.error.statusCode })
    return #events
end, "returned [1]")

test("voice provider snapshots refresh Forever channels only on a provider change", function()
    for _, toc in ipairs({ era, forever }) do
        T.eq(W.ok(9, function(ctx)
            ctx.state({ voice = { enabled = true, providerID = 0 } })
            local frame = CreateFrame("Frame")
            local supported = pcall(frame.RegisterEvent, frame, "VOICE_CHAT_VOICE_PROVIDER_CHANGED")
            local events = supported and W.watch("VOICE_CHAT_VOICE_PROVIDER_CHANGED", "VOICE_CHAT_ACTIVE_VOICE_PROVIDER_CHANGED")
                or {}
            ctx.state({ voice = { enabled = true, providerID = 1 } })
            ctx.state({ voice = { enabled = true, providerID = 1 } })
            return tostring(supported) .. "|" .. table.concat(events, ",")
        end, toc), toc == forever and "returned [true|VOICE_CHAT_VOICE_PROVIDER_CHANGED|1]" or "returned [false|]")
    end
end)

W.both("mute list updates refresh the roster only when membership changes", function(ctx)
    local events = W.watch("MUTELIST_UPDATE", "IGNORELIST_UPDATE")
    local row = { Scout = true }
    ctx.character({ social = { muteList = row } })
    T.eq(pcall(ctx.character, { social = { muteList = { "Scout" } } }), false)
    ctx.character({ social = { muteList = row } })
    ctx.character({ social = {} })
    return table.concat(events, ",")
end, "returned [MUTELIST_UPDATE,MUTELIST_UPDATE]")

W.finish()
