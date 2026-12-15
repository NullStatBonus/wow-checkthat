local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("channel snapshots notify roster count, roster contents, flags, and password requests", function(ctx)
    ctx.character({ channels = { {} } })
    local row = { name = "Example", roster = { { name = "Scout" } } }
    local channels = { row, display = { { name = "Custom", header = true }, "Example" } }
    ctx.character({ channels = channels })
    local events = W.watch("CHANNEL_COUNT_UPDATE", "CHANNEL_ROSTER_UPDATE", "CHANNEL_FLAGS_UPDATED",
        "CHANNEL_PASSWORD_REQUEST", "CHANNEL_LEFT")
    row.count = 7
    ctx.character({ channels = channels })
    row.roster = { { name = "Guard" }, { name = "Scout" } }
    row.moderator = true
    channels.passwordRequests = { "Private" }
    ctx.character({ channels = channels })
    ctx.character({ channels = channels })
    T.eq(GetNumChannelMembers(2), 2)
    T.eq(C_ChatInfo.GetChannelRosterInfo(2, 1), "Guard")
    LeaveChannelByName("Example")
    T.eq(GetChannelName("Example"), 0)
    return table.concat(events, ",")
end, "returned [CHANNEL_COUNT_UPDATE|2|7,CHANNEL_ROSTER_UPDATE|2|2,CHANNEL_FLAGS_UPDATED|2,"
    .. "CHANNEL_PASSWORD_REQUEST|Private,CHANNEL_LEFT|2|Example]")

W.both("channel snapshots report leaves by the former display index", function(ctx)
    local first, second = { name = "First" }, { name = "Second" }
    local display = { { name = "Custom", header = true }, "Second", "First" }
    ctx.character({ channels = { first, second, display = display } })
    local events = W.watch("CHANNEL_LEFT")
    ctx.character({ channels = { second, first, display = display } })
    ctx.character({ channels = { first, display = display } })
    ctx.character({ channels = { first, display = display } })
    return table.concat(events, ",")
end, "returned [CHANNEL_LEFT|2|Second]")

test("Forever social features notify only when the corresponding API status changes", function()
    W.ok(9, function(ctx)
        local social = { featuresEnabled = true, friendTagsEnabled = true, titleFriendCustomNamesEnabled = true }
        ctx.character({ social = social })
        local events = W.watch("LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", "SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED",
            "BATTLE_NET_FRIEND_TAG_ENABLED_STATUS_UPDATED", "BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED")
        social.legacyFriends, social.friendsListEnabled = false, false
        social.friendTagsEnabled, social.titleFriendCustomNamesEnabled = false, false
        ctx.character({ social = social })
        ctx.character({ social = social })
        T.eq(C_BattleNet.IsBattleNetFriendsListEnabled(), false)
        social.friendsListEnabled, social.featuresEnabled = true, false
        ctx.character({ social = social })
        social.featuresEnabled = true
        ctx.character({ social = social })
        T.eq(C_BattleNet.IsBattleNetFriendsListEnabled(), true)
        T.same(events, { "LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", "SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED",
            "BATTLE_NET_FRIEND_TAG_ENABLED_STATUS_UPDATED", "BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED",
            "SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED" })
    end, W.FOREVER)
end)

W.both("Battle.net snapshots identify updated existing friends by their current index", function(ctx)
    local friend = { bnetAccountID = 45, battleTag = "Scout#0001", note = "Initial" }
    local other = { bnetAccountID = 46, battleTag = "Guard#0001" }
    ctx.character({ social = { connected = true, bnet = { friend, other } } })
    local events = W.watch("BN_FRIEND_INFO_CHANGED")
    friend.note = "Updated"
    ctx.character({ social = { connected = true, bnet = { other, friend } } })
    ctx.character({ social = { connected = true, bnet = { other, friend } } })
    ctx.character({ social = { connected = true, bnet = { friend } } })
    T.eq(C_BattleNet.GetFriendAccountInfo(1).note, "Updated")
    return table.concat(events, ",")
end, "returned [BN_FRIEND_INFO_CHANGED|2]")

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " silence requests distinguish local channel and party members", function()
        W.withState(9, function(ctx, st)
            local channels = { { name = "General" }, { name = "Custom", roster = { { name = "Scout" } } },
                display = { "Custom", "General" } }
            ctx.character({ channels = channels, group = { type = "party", members = { { name = "Guard", realm = "East" } } } })
            local seen = W.watch("CHANNEL_ROSTER_UPDATE", "CHANNEL_FLAGS_UPDATED", "GROUP_ROSTER_UPDATE")
            local unknown = {}
            st.onEmpty = function(key) unknown[#unknown+1] = key end
            ChannelSetAllSilent(1, "Scout", true)
            ChannelSetAllSilent("Custom", "Scout", 1)
            ChannelSetAllSilent("Custom", "Guard", true)
            ChannelSetPartyMemberSilent("Scout", false)
            ChannelSetPartyMemberSilent("Guard", false, nil)
            T.eq(ctx.character().silenceRequests, nil)
            T.eq(select("#", ChannelSetAllSilent(2, "Scout", true)), 0)
            ChannelSetPartyMemberSilent("Guard-East", false)
            ChannelSetAllSilent("custom", "Scout", false)
            T.same(ctx.character().silenceRequests, {
                { api = "ChannelSetAllSilent", channel = "Custom", memberName = "Scout", silenceOn = true },
                { api = "ChannelSetPartyMemberSilent", memberName = "Guard-East", silenceOn = false },
                { api = "ChannelSetAllSilent", channel = "Custom", memberName = "Scout", silenceOn = false },
            })
            T.eq(#unknown, 5)
            T.same(ctx.character().channels, channels)
            T.same(seen, {})
            T.eq(st.character.forReload().silenceRequests, nil)
        end, toc)
    end)
end

W.finish()
