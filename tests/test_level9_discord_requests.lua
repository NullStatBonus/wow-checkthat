local _, test, T, finish, H = dofile("tests/harness.lua")()

local function start(client)
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
end

test("Forever Discord authorization records only an enabled sign-in request", function()
    local st = start("forever")
    st.fireEvent = function(event) error("unexpected event " .. event) end
    for _, fixture in ipairs({ {}, { enabled = false }, { enabled = true, authorized = true } }) do
        st.character.set({ discord = fixture })
        T.eq(select("#", C_Discord.Authorize()), 0)
        T.same(st.character.get().discord, fixture)
    end

    st.character.set({ discord = { enabled = true, authorized = false } })
    T.eq(select("#", C_Discord.Authorize()), 0)
    T.same(st.character.get().discord, { enabled = true, authorized = false, authorizationRequested = true })
    T.eq(C_Discord.IsUserOAuthed(), false)
    T.eq(C_Discord.GetDiscordUserID(), nil)
    T.eq(C_Discord.IsGuildChannelLinked(), false)
end)

test("Forever Discord lobby refresh records guild management requests before authorization", function()
    local st = start("forever")
    st.fireEvent = function(event) error("unexpected event " .. event) end
    st.character.set({ discord = { enabled = true } })
    T.eq(select("#", C_Discord.UpdateGuildLobby()), 0)
    T.same(st.character.get().discord, { enabled = true })

    for _, fixture in ipairs({
        { discord = { enabled = true }, guild = { name = "Guild" } },
        { discord = { enabled = false }, guild = { name = "Guild", isOfficer = true } },
        { discord = { enabled = true, authorized = false }, guild = { name = "Guild", isOfficer = true }, allowed = true },
        { discord = { enabled = true, authorized = true }, guild = { name = "Guild", rankIndex = 0 }, allowed = true },
    }) do
        st.character.set({ discord = fixture.discord, guild = fixture.guild })
        T.eq(select("#", C_Discord.UpdateGuildLobby()), 0)
        if fixture.allowed then fixture.discord.guildLobbyUpdateRequested = true end
        T.same(st.character.get().discord, fixture.discord)
    end
end)

test("Forever Discord refresh preserves authorization and records only an eligible request", function()
    local st = start("forever")
    st.fireEvent = function(event) error("unexpected event " .. event) end
    for _, fixture in ipairs({ { enabled = false, authorized = true }, { enabled = true, authorized = false } }) do
        st.character.set({ discord = fixture })
        C_Discord.RefreshAuth()
        T.same(st.character.get().discord, fixture)
    end
    st.character.set({ discord = { enabled = true, authorized = true, userID = 42 } })
    C_Discord.RefreshAuth(1)
    T.eq(st.character.get().discord.authRefreshRequested, nil)
    T.eq(select("#", C_Discord.RefreshAuth()), 0)
    T.same(st.character.get().discord, { enabled = true, authorized = true, userID = 42, authRefreshRequested = true })
    T.eq(st.character.forReload().discord.authRefreshRequested, nil)
    T.eq(C_Discord.IsUserOAuthed(), true)
end)

test("Era leaves Discord requests unavailable", function()
    start("era")
    T.eq(C_Discord, nil)
end)

finish()
