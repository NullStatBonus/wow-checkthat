local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    local function start()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end

    test(client .. " petition offer records an eligible targeted signer", function()
        local st = start()
        local guid = "Player-12-00000034"
        local petition = {
            petitionType = "guild", isOriginator = true, title = "Order",
            signatures = {}, maxSignatures = 2, offerTargetGUID = guid,
        }
        st.capi.set({ petition = petition })
        local function request() return st.capi.get().petition.offerRequest end
        OfferPetition()
        T.eq(request(), nil)
        st.character.set({ target = { name = "Signer", guid = guid, player = true, reaction = 5 } })
        OfferPetition()
        T.same(request(), { targetGUID = guid, title = "Order" })
        T.eq(GetNumPetitionNames(), 0)

        petition.signatures = { "Signer" }
        st.capi.set({ petition = petition })
        OfferPetition()
        T.eq(request(), nil)
        petition.signatures = { "First", "Second" }
        st.capi.set({ petition = petition })
        OfferPetition()
        T.eq(request(), nil)
        petition.signatures, petition.isOriginator = {}, false
        st.capi.set({ petition = petition })
        OfferPetition()
        T.eq(request(), nil)
    end)

    test(client .. " registrar interaction emits legacy open and close notifications", function()
        local st = start()
        local kind = Enum.PlayerInteractionType.Registrar
        local interaction = { type = kind, guildCharterCost = 1000 }
        T.same(st.character.set({ interaction = interaction }), {
            { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kind, n = 2 },
            { "GUILD_REGISTRAR_SHOW", n = 1 },
        })
        T.eq(GetGuildCharterCost(), 1000)
        T.same(st.character.set({ interaction = interaction }), {})
        local events = {}
        st.fireEvent = function(...) events[#events + 1] = { ... } end
        local close = client == "era" and ClosePetitionRegistrar or CloseGuildRegistrar
        close()
        close()
        T.same(events, { { "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind }, { "GUILD_REGISTRAR_CLOSED" } })
        T.eq(GetGuildCharterCost(), 0)
    end)
end

finish()
