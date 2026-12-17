local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("cautionary whisper notices follow their chat lines and hold delivery for confirmation", function(ctx)
    local events = W.watch("CAUTIONARY_CHAT_MESSAGE")
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("CAUTIONARY_CHAT_MESSAGE")
    eventFrame:SetScript("OnEvent", function(_, _, id)
        T.eq(C_ChatInfo.GetChatLineText(id), "Please wait")
    end)
    local row = { distribution = "WHISPER_INFORM", text = "Please wait",
        name = "Scout", guid = "Player-1-2", lineID = 61, confirmNumber = 3 }
    ctx.state({ incomingChat = row })
    row.lineID = 62
    T.ok(not pcall(ctx.state, { incomingChat = row }))
    T.eq(C_ChatInfo.IsValidChatLine(62), false)
    C_ChatInfo.SendCautionaryChatMessage(3)
    C_ChatInfo.SendCautionaryChatMessage(3)
    T.eq(#ctx.state().chat.sent, 1)
    T.eq(ctx.state().chat.sent[1].text, "Please wait")
    row.confirmNumber = 4
    ctx.state({ incomingChat = row })
    C_ChatInfo.DropCautionaryChatMessage(4)
    C_ChatInfo.SendCautionaryChatMessage(4)
    T.eq(#ctx.state().chat.sent, 1)
    return table.concat(events, ",")
end, "returned [CAUTIONARY_CHAT_MESSAGE|61|3,CAUTIONARY_CHAT_MESSAGE|62|4]")

W.both("quest boss emotes and clear requests are independent of chat lines", function(ctx)
    local events = W.watch("QUEST_BOSS_EMOTE", "CLEAR_BOSS_EMOTES")
    local warning = { distribution = "QUEST_BOSS_EMOTE", text = "Look out, %s!",
        playerName = "Scout", displayTime = 5, enableBossEmoteWarningSound = false }
    ctx.state({ incomingChat = warning })
    warning.displayTime = math.huge
    T.ok(not pcall(ctx.state, { incomingChat = warning }))
    ctx.state({ incomingChat = { distribution = "CLEAR_BOSS_EMOTES" } })
    return table.concat(events, ",")
end, "returned [QUEST_BOSS_EMOTE|Look out, %s!|Scout|5|false,CLEAR_BOSS_EMOTES]")

W.both("guild decline availability changes emit the matching zero-payload notification", function(ctx)
    ctx.character({ player = { guildInviteDeclineEnabled = true } })
    local events = W.watch("ENABLE_DECLINE_GUILD_INVITE", "DISABLE_DECLINE_GUILD_INVITE")
    ctx.character({ player = { guildInviteDeclineEnabled = false } })
    ctx.character({ player = { guildInviteDeclineEnabled = false } })
    T.ok(not pcall(ctx.character, { player = { guildInviteDeclineEnabled = 0 } }))
    ctx.character({ player = { guildInviteDeclineEnabled = true } })
    return table.concat(events, ",")
end, "returned [DISABLE_DECLINE_GUILD_INVITE,ENABLE_DECLINE_GUILD_INVITE]")

W.finish()
