local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("pet battle chat requires a supported active battle", function(ctx)
    local lines = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_PET_BATTLE_COMBAT_LOG")
    frame:RegisterEvent("CHAT_MSG_PET_BATTLE_INFO")
    frame:SetScript("OnEvent", function(_, event, ...)
        lines[#lines + 1] = { event, select("#", ...), (...), (select(11, ...)) }
    end)
    local function receive(kind, lineID)
        ctx.state({ incomingChat = { distribution = kind, text = "Pet battle update", lineID = lineID } })
    end
    if select(4, GetBuildInfo()) == 16001 then
        receive("PET_BATTLE_COMBAT_LOG", 1)
        T.same(lines, {})
        ctx.state({ petBattle = { [1] = { active = 1, {} }, [2] = { active = 1, {} } } })
        receive("PET_BATTLE_COMBAT_LOG", 1)
        receive("PET_BATTLE_INFO", 2)
        T.same(lines, {
            { "CHAT_MSG_PET_BATTLE_COMBAT_LOG", 18, "Pet battle update", 1 },
            { "CHAT_MSG_PET_BATTLE_INFO", 18, "Pet battle update", 2 },
        })
    else
        T.raises(function() receive("PET_BATTLE_COMBAT_LOG", 1) end, "supported distribution")
        T.same(lines, {})
    end
end, "returned []", nil, true)

W.both("linked guild Discord chat preserves its structured sender payload", function(ctx)
    local forever = select(4, GetBuildInfo()) == 16001
    local lines = {}
    if forever then
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("CHAT_MSG_GUILD_DISCORD")
        frame:RegisterEvent("CHAT_MSG_GUILD")
        frame:SetScript("OnEvent", function(_, event, ...)
            lines[#lines + 1] = { event, select("#", ...), (...), select(18, ...) }
        end)
    end
    local row = { distribution = "GUILD_DISCORD", text = "Ready", name = "Scout", guid = "Player-1-4", lineID = 4,
        discordInfo = { userID = "999", globalName = "Scout", fromDiscord = true, hasAttachment = true } }
    if not forever then
        T.raises(function() ctx.state({ incomingChat = row }) end, "supported distribution")
        return
    end
    ctx.state({ incomingChat = row })
    T.same(lines, {})
    ctx.character({ guild = { name = "Order" },
        discord = { enabled = true, linkedChannelName = "general", linkedServerName = "Order" } })
    ctx.state({ incomingChat = row })
    ctx.character({ guild = { name = "Order", discordStreamSeparate = true } })
    row.lineID = 5
    ctx.state({ incomingChat = row })
    T.same(lines, {
        { "CHAT_MSG_GUILD", 18, "Ready", row.discordInfo },
        { "CHAT_MSG_GUILD_DISCORD", 18, "Ready", row.discordInfo },
    })
    row.discordInfo.userID = ""
    row.lineID = 6
    T.raises(function() ctx.state({ incomingChat = row }) end, "incomingChat.discordInfo")
end, "returned []", nil, true)

W.finish()
