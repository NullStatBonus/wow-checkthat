local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("chat connection reports explicit changes independently of Battle.net", function(ctx)
    local events = W.watch("CHAT_SERVER_DISCONNECTED", "CHAT_SERVER_RECONNECTED", "BN_DISCONNECTED")
    local function server(connected, initial)
        ctx.state({ chat = { connected = connected, isInitialMessage = initial } })
    end
    server(true)
    server(false, true)
    server(false, true)
    server(true)
    server(false, false)
    ctx.state({ chat = false })
    T.same(events, { "CHAT_SERVER_DISCONNECTED|true", "CHAT_SERVER_RECONNECTED", "CHAT_SERVER_DISCONNECTED|false" })
    T.raises(function() server(1) end, "chat.connected")
    T.raises(function() server(false, 0) end, "isInitialMessage")
end, "returned []", nil, true)

W.both("regional chat changes use service availability on Forever", function(ctx)
    local function disabled(value) ctx.state({ social = { regionalDisabled = value } }) end
    if select(4, GetBuildInfo()) == 11509 then
        disabled(true)
        T.eq(C_SocialRestrictions.CanSendChat(), false)
        return
    end
    local events = W.watch("CHAT_REGIONAL_STATUS_CHANGED")
    disabled(false)
    disabled(true)
    T.eq(C_SocialRestrictions.CanSendChat(), false)
    disabled(true)
    disabled(false)
    T.eq(C_SocialRestrictions.CanSendChat(), true)
    T.same(events, { "CHAT_REGIONAL_STATUS_CHANGED|false", "CHAT_REGIONAL_STATUS_CHANGED|true" })
end, "returned []", nil, true)

W.both("connected broadcast loads once and a full block list stays unchanged", function(ctx)
    local social = { connected = true, self = { bnetAccountID = 11 }, bnet = { { bnetAccountID = 23 } } }
    local function publish() ctx.character({ social = social }) end
    publish()
    local events = W.watch("BN_CUSTOM_MESSAGE_LOADED", "BN_BLOCK_FAILED_TOO_MANY", "BN_BLOCK_LIST_UPDATED")
    social.self.customMessage = "Ready"
    publish()
    publish()
    T.eq(select(4, BNGetInfo()), "Ready")
    for _, kind in ipairs({ "RID", "CID" }) do
        social.blockLimitReached = kind
        publish()
        BNSetBlocked(23, true)
        T.eq(BNIsBlocked(23), false)
    end
    social.blockLimitReached = "other"
    T.raises(publish, "blockLimitReached")
    social.blockLimitReached = nil
    publish()
    BNSetBlocked(23, true)
    T.eq(BNIsBlocked(23), true)
    T.same(events, { "BN_CUSTOM_MESSAGE_LOADED", "BN_BLOCK_FAILED_TOO_MANY|RID",
        "BN_BLOCK_FAILED_TOO_MANY|CID", "BN_BLOCK_LIST_UPDATED" })
end, "returned []", nil, true)

W.finish()
