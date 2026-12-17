local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Battle.net friend verification shows the supplied name and prepares one send", function()
    W.ok(9, function(ctx)
        local level = Enum.BattleNetFriendLevel
        ctx.character({ social = { connected = true, friendInviteNames = { ["Player-7"] = "Scout#1234", ["Player-8"] = "Guide" } },
            target = { name = "Guide", guid = "Player-8" } })
        local events = W.watch("CONFIRM_BATTLE_NET_FRIEND_INVITE_SHOW")
        local bnet = C_BattleNet
        bnet.BNCheckBattleTagInviteToRecentAlly("Player-7")
        T.eq(ctx.character().social.sentInvites, nil)
        bnet.SendVerifiedBattleNetFriendInvite()
        bnet.SendVerifiedBattleNetFriendInvite()
        bnet.BNCheckTitleFriendInviteToUnit("target")
        bnet.SendVerifiedBattleNetFriendInvite()
        bnet.BNCheckTitleFriendInviteToUnit("missing")
        bnet.SendVerifiedBattleNetFriendInvite()
        T.same(events, {
            "CONFIRM_BATTLE_NET_FRIEND_INVITE_SHOW|Scout#1234|" .. level.BattleTag,
            "CONFIRM_BATTLE_NET_FRIEND_INVITE_SHOW|Guide|" .. level.Title,
        })
        T.same(ctx.character().social.sentInvites, {
            { guid = "Player-7", friendLevel = level.BattleTag },
            { guid = "Player-8", friendLevel = level.Title },
        })
    end, W.FOREVER)
end)

W.both("Battle.net join confirmation reports the game account and selected roles", function(ctx)
    ctx.character({ social = { connected = true, bnet = {
        { bnetAccountID = 8, games = { { gameAccountID = 71, isOnline = true },
            { gameAccountID = 72, isOnline = false } } },
    }, joinConfirmations = {
        [71] = { questSessionActive = true, tank = false, healer = true, dps = false },
        [72] = { questSessionActive = true, tank = true, healer = false, dps = true },
    } } })
    local events = W.watch("BNET_REQUEST_INVITE_CONFIRMATION")
    BNRequestInviteFriend(8)
    BNRequestInviteFriend(72)
    BNRequestInviteFriend(71)
    T.same(events, { "BNET_REQUEST_INVITE_CONFIRMATION|71|true|false|true|false" })
    T.eq(ctx.character().social.gameInvites, nil)
    ConfirmBNRequestInviteFriend(71, false, true, false)
    T.same(ctx.character().social.gameInvites, {
        { gameAccountID = 71, request = true, tank = false, healer = true, dps = false },
    })
end, "returned []")

W.both("Battle.net name tokens remain opaque and preserve the following message", function()
    local name, message = BNTokenFindName("|Kq17|k Hello there")
    T.eq(name, "|Kq17|k")
    T.eq(message, " Hello there")
    local token, rest = BNTokenFindName("|Kq17|k")
    T.eq(token, "|Kq17|k")
    T.eq(rest, "")
end, "returned []")

test("invalid confirmation fixtures preserve existing Battle.net state", function()
    W.ok(9, function(ctx)
        ctx.character({ social = { connected = true, friendInviteNames = { ["Player-7"] = "Scout" } } })
        T.raises(function()
            ctx.character({ social = { joinConfirmations = { [71] = {
                questSessionActive = true, tank = true, healer = false, dps = 1,
            } } } })
        end, "social.joinConfirmations")
        T.raises(function()
            ctx.character({ social = { friendInviteNames = { ["Player-8"] = false } } })
        end, "social.friendInviteNames")
        T.eq(ctx.character().social.friendInviteNames["Player-7"], "Scout")
    end, W.FOREVER)
end)

W.finish()
