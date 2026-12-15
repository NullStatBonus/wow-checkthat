local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local both, watch = W.both, W.watch

both("channel invitations notify only for new channel and inviter pairs", function(ctx)
    local channels = watch("CHANNEL_INVITE_REQUEST")
    local invite = { channel = "Example", inviter = "Scout" }
    ctx.character({ channels = { invites = { invite } } })
    invite.channel = "example"
    ctx.character({ channels = { invites = { invite } } })
    invite.inviter = "Guide"
    ctx.character({ channels = { invites = { invite } } })
    DeclineChannelInvite("example")
    ctx.character({ channels = { invites = { invite } } })
    return table.concat(channels, ",")
end, "returned [CHANNEL_INVITE_REQUEST|Example|Scout,CHANNEL_INVITE_REQUEST|example|Guide,CHANNEL_INVITE_REQUEST|example|Guide]")

both("Battle.net server snapshots notify when pending invitations disappear", function(ctx)
    ctx.character({ social = { connected = true, invites = { { inviteID = 7, bnetAccountID = 45 } } } })
    local invites = watch("BN_FRIEND_INVITE_REMOVED", "BN_FRIEND_INVITE_ADDED", "BN_FRIEND_INVITE_LIST_INITIALIZED")
    local replacement = { { inviteID = 8, bnetAccountID = 46 } }
    ctx.character({ social = { connected = true, invites = replacement } })
    ctx.character({ social = { connected = true, invites = replacement } })
    ctx.character({ social = { connected = true } })
    ctx.character({ social = { connected = true, invites = replacement } })
    ctx.character({ social = { connected = true, invites = {} } })
    return table.concat(invites, ",")
end, "returned [BN_FRIEND_INVITE_REMOVED,BN_FRIEND_INVITE_ADDED|46,BN_FRIEND_INVITE_LIST_INITIALIZED|1,BN_FRIEND_INVITE_REMOVED]")

both("guild snapshots refresh the current guild message when it changes", function(ctx)
    local events = watch("GUILD_MOTD")
    ctx.character({ guild = { name = "Example", motd = "Initial" } })
    ctx.character({ guild = { name = "Example", motd = "Meeting" } })
    ctx.character({ guild = { name = "Example", motd = "Meeting" } })
    ctx.character({ guild = { name = "Example", motd = "" } })
    ctx.character({ guild = { name = "Other", motd = "Other message" } })
    return table.concat(events, ",")
end, "returned [GUILD_MOTD|Meeting,GUILD_MOTD|]")

both("voice callbacks report changes within the existing channel and member", function(ctx)
    local events = watch("VOICE_CHAT_CHANNEL_MUTE_STATE_CHANGED", "VOICE_CHAT_CHANNEL_VOLUME_CHANGED",
        "VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED", "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED",
        "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED",
        "VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED")
    local member = { memberID = 7 }
    local channel = { channelID = 71, channelType = 2, isActive = true, volume = 60, members = { member } }
    local voice = { voice = { enabled = true, loggedIn = true, channels = { channel } } }
    ctx.state(voice)
    channel.isMuted, channel.volume = true, 40
    member.guid, member.isMutedForAll, member.isMutedForMe = "Player-1-00000001", true, true
    member.isSilenced, member.volume = true, 50
    ctx.state(voice)
    ctx.state(voice)
    channel.isMuted, member.isMutedForAll = false, false
    ctx.state(voice)
    T.eq(C_VoiceChat.GetMemberGUID(7, 71), member.guid)
    T.eq(C_VoiceChat.IsMemberMutedForAll(7, 71), false)
    return table.concat(events, ",")
end, "returned [VOICE_CHAT_CHANNEL_MUTE_STATE_CHANGED|71|true,VOICE_CHAT_CHANNEL_VOLUME_CHANGED|71|40,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED|7|71,VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED|7|71|true,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED|7|71|true,VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED|7|71|true,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED|7|71|50,VOICE_CHAT_CHANNEL_MUTE_STATE_CHANGED|71|false,"
    .. "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED|7|71|false]")

test("Forever shard transfer reads the fixture countdown until the server cancels or completes it", function()
    W.ok(9, function(ctx)
        local events = watch("SHARD_TRANSFER_IMMINENT", "SHARD_TRANSFER_CANCELLED", "SHARD_TRANSFER")
        T.eq(GetEvictionTimeRemaining(), 0)
        local pending = { shardTransfer = { deadline = GetTime() + 10 } }
        ctx.state(pending)
        ctx.state(pending)
        T.eq(GetEvictionTimeRemaining(), 10)
        ctx.advance(4)
        T.eq(GetEvictionTimeRemaining(), 6)
        ctx.state({ shardTransfer = false })
        ctx.state({ shardTransfer = false })
        T.eq(GetEvictionTimeRemaining(), 0)
        ctx.state({ shardTransfer = { deadline = GetTime() + 3 } })
        ctx.advance(5)
        T.eq(GetEvictionTimeRemaining(), 0)
        ctx.state({ shardTransfer = { transferred = true } })
        ctx.state({ shardTransfer = { transferred = true } })
        T.same(events, { "SHARD_TRANSFER_IMMINENT", "SHARD_TRANSFER_CANCELLED", "SHARD_TRANSFER_IMMINENT", "SHARD_TRANSFER" })
    end, W.FOREVER)
end)

both("Battle.net connection events follow established connection changes", function(ctx)
    ctx.character({ social = { connected = false } })
    local events = watch("BN_CONNECTED", "BN_DISCONNECTED")
    ctx.character({ social = { connected = true } })
    T.eq(BNConnected(), true)
    ctx.character({ social = { connected = true } })
    ctx.character({ social = { connected = false, disconnectResult = false } })
    T.eq(BNConnected(), false)
    ctx.character({ social = { connected = false, disconnectResult = false } })
    ctx.character({ social = { connected = true, suppressNotification = true } })
    ctx.character({ social = { connected = false, suppressNotification = true } })
    if select(4, GetBuildInfo()) == 16001 then
        T.same(events, { "BN_CONNECTED|false", "BN_DISCONNECTED|false|false", "BN_CONNECTED|true", "BN_DISCONNECTED|true|true" })
    else
        T.same(events, { "BN_CONNECTED", "BN_DISCONNECTED|false", "BN_CONNECTED", "BN_DISCONNECTED|true" })
    end
end, "returned []")

both("opening and collected appearance notices use the client chat payload", function(ctx)
    local forever = select(4, GetBuildInfo()) == 16001
    local events = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_OPENING")
    if forever then frame:RegisterEvent("CHAT_MSG_COLLECTED_APPEARANCE") end
    frame:SetScript("OnEvent", function(_, event, ...)
        local message, sender = ...
        T.eq(sender, "")
        T.eq(C_ChatInfo.GetChatLineText(select(11, ...)), message)
        events[#events + 1] = event .. "|" .. message .. "|" .. select("#", ...)
    end)
    ctx.state({ incomingChat = { distribution = "OPENING", text = "Opened", lineID = 71 } })
    local receive = { incomingChat = { distribution = "COLLECTED_APPEARANCE", text = "Collected", lineID = 72 } }
    if forever then
        ctx.state(receive)
    else
        T.raises(function() ctx.state(receive) end, "supported distribution")
        T.eq(C_ChatInfo.IsValidChatLine(72), false)
    end
    local expected = forever and { "CHAT_MSG_OPENING|Opened|18", "CHAT_MSG_COLLECTED_APPEARANCE|Collected|18" }
        or { "CHAT_MSG_OPENING|Opened|17" }
    T.same(events, expected)
end, "returned []", nil, true)

test("Forever shard transfer confirmation consumes one pending transfer out of combat", function()
    W.ok(9, function(ctx)
        local events = watch("SHARD_TRANSFER")
        C_PlayerInteractionManager.ShardTransferConfirm()
        ctx.state({ shardTransfer = { deadline = GetTime() + 10 } })
        ctx.combat(true)
        C_PlayerInteractionManager.ShardTransferConfirm()
        T.eq(GetEvictionTimeRemaining(), 10)
        T.same(events, {})
        ctx.combat(false)
        C_PlayerInteractionManager.ShardTransferConfirm()
        C_PlayerInteractionManager.ShardTransferConfirm()
        T.eq(GetEvictionTimeRemaining(), 0)
        ctx.advance(0)
        T.same(events, { "SHARD_TRANSFER" })
    end, W.FOREVER)
end)

W.finish()
