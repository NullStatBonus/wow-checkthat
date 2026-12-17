local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " guild registrar records a completed charter submission request", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local petition = { petitionType = "guild", isOriginator = true, title = "Order", filled = true,
            signatures = { "Signer" } }
        local function request() return st.capi.get().petition.turnInRequest end

        st.capi.set({ petition = petition })
        TurnInGuildCharter()
        T.eq(request(), nil)

        st.character.set({ interaction = { type = Enum.PlayerInteractionType.Registrar } })
        petition.filled = false
        st.capi.set({ petition = petition })
        TurnInGuildCharter()
        T.eq(request(), nil)
        petition.filled, petition.isOriginator = true, false
        st.capi.set({ petition = petition })
        TurnInGuildCharter()
        T.eq(request(), nil)

        petition.isOriginator = true
        st.capi.set({ petition = petition })
        local events = {}
        st.fireEvent = function(...) events[#events + 1] = { ... } end
        TurnInGuildCharter()
        T.same(request(), { title = "Order" })
        T.eq(GetNumPetitionNames(), 1)
        T.eq(IsInGuild(), false)
        T.same(events, {})
    end)
end

finish()
