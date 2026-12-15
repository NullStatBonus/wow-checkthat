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

both("boss warnings opt in separately from their chat lines", function(ctx)
    local got = watch("RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER")
    local row = { distribution = "RAID_BOSS_EMOTE", text = "Run, %s!", name = "Keeper",
        guid = "Creature-0-0-0-0-123-0000000001", lineID = 101 }
    local function receive() ctx.state({ incomingChat = row }) end
    receive()
    T.eq(#got, 0)
    row.lineID, row.displayTime, row.playerName = 102, 4, "Scout"
    row.enableBossEmoteWarningSound = false
    receive()
    T.eq(C_ChatInfo.GetChatLineText(102), "Run, %s!")
    row.lineID, row.distribution, row.enableBossEmoteWarningSound = 103, "RAID_BOSS_WHISPER", true
    receive()
    row.lineID, row.displayTime = 104, -1
    T.raises(receive, "displayTime")
    row.displayTime, row.distribution = 4, "SAY"
    T.raises(receive, "boss")
    T.eq(C_ChatInfo.GetChatLineText(104), "")
    return table.concat(got, ",")
end, "returned [RAID_BOSS_EMOTE|Run, %s!|Scout|4|false,RAID_BOSS_WHISPER|Run, %s!|Scout|4|true]")

both("incoming informational messages resolve the client game string", function(ctx)
    local id = LE_GAME_ERR_QUEST_ACCEPTED_S
    local got = watch("UI_INFO_MESSAGE")
    ctx.state({ incomingInfo = { id = id, args = { "Errand" } } })
    T.same(got, { W.J("UI_INFO_MESSAGE", id, "Quest accepted: Errand") })
    T.raises(function() ctx.state({ incomingInfo = { id = 9999999 } }) end, "incomingInfo")
    T.eq(#got, 1)
    return #got
end, "returned [1]")

test("Forever binder acceptance consumes only a valid active offer", function()
    W.ok(9, function(ctx)
        local api, kind = C_PlayerInteractionManager, Enum.PlayerInteractionType.Binder
        local bound = watch("HEARTHSTONE_BOUND")
        local player = { bindLocation = "Home", pendingBindLocation = "Inn" }
        ctx.character({ player = player, interaction = { type = kind, valid = false } })
        api.ConfirmationInteraction(kind)
        T.eq(GetBindLocation(), "Home")
        ctx.character({ interaction = { type = kind } })
        api.ClearInteraction(kind)
        api.ReopenInteraction()
        api.ConfirmationInteraction(kind)
        T.eq(#bound, 0)
        ctx.character({ player = player, interaction = { type = kind } })
        api.ConfirmationInteraction(Enum.PlayerInteractionType.Gossip)
        T.eq(#bound, 0)
        api.ConfirmationInteraction(kind)
        api.ConfirmationInteraction(kind)
        T.eq(GetBindLocation(), "Inn")
        T.same(bound, { "HEARTHSTONE_BOUND" })
    end, W.FOREVER)
end)

both("incoming chat keeps line IDs and client payloads for notices and player messages", function(ctx)
    local forever = select(4, GetBuildInfo()) == 16001
    local frame, seen = CreateFrame("Frame"), 0
    frame:SetScript("OnEvent", function(_, event, ...)
        seen = seen + 1
        T.eq(select("#", ...), forever and 18 or 17)
        T.eq(select(11, ...), 800 + seen)
        T.eq(C_ChatInfo.GetChatLineText(800 + seen), event)
        if event:match("^CHAT_MSG_BN_") then T.eq(select(13, ...), 42) end
    end)
    local function receive(kind, row)
        frame:RegisterEvent("CHAT_MSG_" .. kind)
        row.distribution, row.text, row.lineID = kind, "CHAT_MSG_" .. kind, 801 + seen
        ctx.state({ incomingChat = row })
    end
    for kind in ("FILTERED IGNORED PET_INFO RESTRICTED TARGETICONS"):gmatch("%S+") do receive(kind, {}) end
    for kind in ("ACHIEVEMENT VOICE_TEXT"):gmatch("%S+") do receive(kind, { name = "Scout", guid = "Player-1-2" }) end
    for kind in ("BN_INLINE_TOAST_BROADCAST_INFORM BN_WHISPER_PLAYER_OFFLINE"):gmatch("%S+") do
        receive(kind, { name = "Scout", bnSenderID = 42 })
    end
    T.eq(seen, 9)
    local ping = { distribution = "PING", name = "Scout", guid = "Player-1-2", text = "Here", lineID = 810 }
    local loot = { incomingChat = { distribution = "GUILD_ITEM_LOOTED", text = "Loot", lineID = 811 } }
    local offline = { incomingChat = { distribution = "BN_WHISPER_PLAYER_OFFLINE", text = "Offline", name = "Scout", lineID = 812 } }
    T.raises(function() ctx.state(offline) end, "bnSenderID")
    if forever then
        ctx.character({ guild = false })
        ctx.state(loot)
        T.eq(C_ChatInfo.IsValidChatLine(811), false)
        receive("PING", ping)
        ctx.character({ guild = { name = "Guild" } })
        receive("GUILD_ITEM_LOOTED", {})
        T.eq(seen, 11)
    else
        T.raises(function() ctx.state(loot) end, "supported distribution")
        T.raises(function() ctx.state({ incomingChat = ping }) end, "supported distribution")
    end
end, "returned []", nil, true)

both("blocked leaves keep the Forever channel joined", function(ctx)
    local function channels(value)
        ctx.character({ channels = { { name = "General", leavePrevented = value } } })
    end
    if select(4, GetBuildInfo()) ~= 16001 then
        T.raises(function() channels(true) end, "leavePrevented")
        return
    end
    T.raises(function() channels(1) end, "leavePrevented")
    channels(true)
    local events = watch("CHAT_MSG_CHANNEL_LEAVE_PREVENTED", "CHANNEL_LEFT")
    LeaveChannelByName("General")
    T.same(events, { "CHAT_MSG_CHANNEL_LEAVE_PREVENTED|General" })
    T.eq(GetChannelName("General"), 1)
    channels(false)
    LeaveChannelByName("General")
    T.eq(GetChannelName("General"), 0)
end, "returned []", nil, true)

W.finish()
