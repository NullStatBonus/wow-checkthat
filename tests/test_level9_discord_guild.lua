local _, test, T, finish, H = dofile("tests/harness.lua")()

local function start(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Forever Discord guild control uses explicit server and channel results", function()
    local st = start("forever")
    local api, events = C_Discord, {}
    st.fireEvent = function(name, ...)
        T.eq(select("#", ...), 0)
        events[#events + 1] = name
    end

    local snapshot = { enabled = true, authorized = true, refreshedServers = {
        { name = "Raid guild", linkableChannels = { "raids" } },
        { name = "Empty guild", linkableChannels = {} },
    } }
    st.character.set({ discord = snapshot, guild = { name = "Guild", isOfficer = true } })
    local setting = Enum.DiscordGuildSettings.SeparateStream
    api.UpdateDiscordServers()
    T.eq(api.GetNumDiscordServers(), 2)
    T.same({ api.GetNumDiscordChannels(1) }, { 0, false })
    api.GuildLink(1, 1)
    T.eq(api.IsGuildChannelLinked(), false)
    api.GetServerLinkableChannels(1)
    T.same({ api.GetNumDiscordChannels(1) }, { 1, true })
    api.GetServerLinkableChannels(2)
    T.same({ api.GetNumDiscordChannels(2) }, { 0, true })
    api.GetServerLinkableChannels(9)
    api.GuildLink(1, 1)
    T.same({ api.GetGuildLinkStatus() }, { true, "raids", "Raid guild" })
    api.SetGuildSetting(setting, true)
    T.eq(C_GuildInfo.IsDiscordStreamSeparate(), true)
    T.eq(api.IsGuildSettingSet(setting), true)
    api.SetGuildSetting(setting, true)
    api.SetGuildSetting(99, false)
    api.SetGuildSetting(setting, "false")
    api.UpdateDiscordServers()
    T.same({ api.GetNumDiscordChannels(1) }, { 1, true })
    api.SetGuildSetting(setting, false)
    api.GuildUnlink()
    api.GuildUnlink()
    T.same({ api.GetGuildLinkStatus() }, { false, "", "" })
    T.same(events, { "DISCORD_SERVER_LIST_UPDATE", "DISCORD_SERVER_LIST_UPDATE", "DISCORD_SERVER_LIST_UPDATE",
        "DISCORD_LINK_UPDATE", "DISCORD_GUILD_SETTINGS_UPDATE", "DISCORD_GUILD_SETTINGS_UPDATE", "DISCORD_LINK_UPDATE" })

    for _, denied in ipairs({ { authorized = false }, { enabled = false }, { officer = false } }) do
        st.character.set({
            discord = { enabled = denied.enabled ~= false, authorized = denied.authorized ~= false,
                linkedServerName = "Raid guild", linkedChannelName = "raids", refreshedServers = snapshot.refreshedServers },
            guild = { name = "Guild", isOfficer = denied.officer ~= false },
        })
        api.UpdateDiscordServers()
        api.GuildUnlink()
        api.SetGuildSetting(setting, true)
        T.eq(api.GetNumDiscordServers(), 0)
        T.eq(api.IsGuildChannelLinked(), true)
        T.eq(api.IsGuildSettingSet(setting), false)
    end
    T.eq(#events, 7)
    T.raises(function()
        st.character.set({ discord = { refreshedServers = { { name = "Bad", linkableChannels = { [2] = "raids" } } } } })
    end, "discord server linkableChannels")
    T.eq(api.IsGuildChannelLinked(), true)
end)

test("Era leaves Discord guild control unavailable", function()
    start("era")
    T.eq(C_Discord, nil)
end)

finish()
