local _, test, T, finish, H = dofile("tests/harness.lua")()

local function start(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Forever trade currency notifications have no payload and require an open trade", function()
    local st = start("forever")
    local trade = { playerCurrencyChanged = true, targetCurrencyChanged = true }
    T.same(st.character.set({ trade = trade }), {
        { "PLAYER_TRADE_CURRENCY", n = 1 }, { "TRADE_CURRENCY_CHANGED", n = 1 },
    })
    T.raises(function() st.character.set({ trade = { playerCurrencyChanged = 1 } }) end, "playerCurrencyChanged")
    trade.request = "Partner"
    T.same(st.character.set({ trade = trade }), { { "TRADE_REQUEST", "Partner", n = 2 } })
end)

test("Era ignores Forever trade currency notifications", function()
    local st = start("era")
    T.same(st.character.set({ trade = { playerCurrencyChanged = true, targetCurrencyChanged = true } }), {})
end)

test("Forever Discord guild queries follow explicit link data and channel readiness", function()
    local st = start("forever")
    T.eq(C_Discord.IsEnabled(), false)
    local discord = {
        enabled = true, authorized = true,
        linkedChannelName = "raids", linkedServerName = "Guild hall",
        servers = {
            { name = "Pending server" },
            { name = "Empty server", channels = {} },
            { name = "Guild hall", channels = { "general", "raids" } },
        },
    }
    st.character.set({ discord = discord, guild = { name = "Guild hall", discordStreamSeparate = true } })
    T.eq(C_Discord.IsEnabled(), true)
    T.eq(C_Discord.IsUserOAuthed(), true)
    T.eq(C_Discord.IsGuildChannelLinked(), true)
    T.same({ C_Discord.GetGuildLinkStatus() }, { true, "raids", "Guild hall" })
    T.eq(C_Discord.IsGuildSettingSet(Enum.DiscordGuildSettings.SeparateStream), true)
    T.eq(C_Discord.GetNumDiscordServers(), 3)
    T.eq(C_Discord.GetServerName(3), "Guild hall")
    T.same({ C_Discord.GetNumDiscordChannels(1) }, { 0, false })
    T.same({ C_Discord.GetNumDiscordChannels(2) }, { 0, true })
    T.same({ C_Discord.GetNumDiscordChannels(3) }, { 2, true })
    T.eq(C_Discord.GetDiscordChannelName(3, 2), "raids")
    T.same({ C_Discord.GetNumDiscordChannels(4) }, { 0, false })
    T.raises(function()
        st.character.set({ discord = { enabled = true, linkedServerName = "Guild hall" } })
    end, "linkedChannelName")
    T.raises(function()
        st.character.set({ discord = { servers = { [2] = { name = "Missing first server" } } } })
    end, "discord.servers")
    T.raises(function()
        st.character.set({ discord = { servers = { { name = "Sparse", channels = { [2] = "raids" } } } } })
    end, "dense list")
    st.character.set({ discord = false, guild = false })
    T.same({ C_Discord.GetGuildLinkStatus() }, { false, "", "" })
    T.eq(C_Discord.IsGuildChannelLinked(), false)
    T.eq(C_Discord.GetNumDiscordServers(), 0)
end)

test("Era petition registrar queries use the existing petition snapshot", function()
    local st = start("era")
    T.eq(GetPetitionItemPrice(1), nil)
    T.eq(HasFilledPetition(), nil)
    st.capi.areas.petition({
        petitionType = "guild", title = "Test guild", itemPrices = { [1] = 0, [2] = 6400 }, filled = true,
    })
    T.eq(GetPetitionItemPrice(1), 0)
    T.eq(GetPetitionItemPrice(2), 6400)
    T.eq(GetPetitionItemPrice(3), nil)
    T.eq(HasFilledPetition(), true)
    T.eq(select(2, GetPetitionInfo()), "Test guild")
    st.capi.areas.petition({ signatures = { "Signer" }, filled = false })
    T.eq(GetPetitionItemPrice(1), nil)
    T.eq(HasFilledPetition(), false)
end)

test("Forever voice status and identity reads follow explicit guild chat snapshots", function()
    local st = start("forever")
    local api = C_Discord
    T.eq(api.IsVoiceEnabled(), false)
    local row = { enabled = true, voiceEnabled = true, userID = 41, userNames = { [41] = "Guide" },
        displayNameType = Enum.DiscordDisplayNameType.GlobalName, servers = { { name = "Group" } } }
    T.same(st.character.set({ discord = row }), {
        { "DISCORD_STATUS_UPDATE", n = 1 }, { "DISCORD_SERVER_LIST_UPDATE", n = 1 },
    })
    T.same(st.character.set({ discord = row }), {})
    T.eq(api.IsVoiceEnabled(), true)
    T.eq(api.IsUserOAuthed(), false)
    T.eq(api.GetDiscordUserName(api.GetDiscordUserID()), "Guide")
    T.eq(api.GetDisplayNameType(), Enum.DiscordDisplayNameType.GlobalName)
    row.linkedChannelName, row.linkedServerName = "General", "Group"
    T.same(st.character.set({ discord = row }), { { "DISCORD_LINK_UPDATE", n = 1 } })
    for _, bad in ipairs({ { userNames = { [0] = "Name" } }, { voiceEnabled = 1 }, { displayNameType = 7 } }) do
        T.raises(function() st.character.set({ discord = bad }) end, "discord")
    end
    T.eq(api.GetDiscordUserID(), 41)
    st.character.set({ discord = false })
    T.eq(api.GetDiscordUserName(41), nil)
end)

finish()
