local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    local function start()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end

    test(client .. " tabard file queries use explicit player paths", function()
        local st = start()
        T.eq(select("#", GetTabardInfo()), 0)
        st.character.set({ player = { tabardInfo = {
            backgroundUpper = "Top", backgroundLower = "Bottom", emblemUpper = "Emblem",
        } } })
        T.same({GetTabardInfo()}, {"Top", "Bottom", "Emblem"})
        T.raises(function() st.character.set({player = {tabardInfo = {backgroundUpper = 12}}}) end, "backgroundUpper")
        T.eq(GetTabardInfo(), "Top")
        st.character.set({player = false})
        T.eq(select("#", GetTabardInfo()), 0)
    end)

    test(client .. " tabard preview textures follow the open vendor", function()
        local st = start()
        local era = client == "era"
        local model = CreateFrame("TabardModel")
        local texture = CreateFrame("Frame"):CreateTexture()
        texture:SetTexture("Original")
        model:GetUpperEmblemTexture(texture)
        T.eq(texture:GetTexture(), "Original")
        local preview = {
            upperBackground = era and "Upper background" or 301,
            lowerBackground = era and "Lower background" or 302,
            upperEmblem = "Upper emblem",
            lowerEmblem = era and "Lower emblem" or 303,
            upperBorder = 304, lowerBorder = 305,
        }
        st.character.set({ interaction = {
            type = Enum.PlayerInteractionType.GuildTabardVendor, tabardPreview = preview,
        } })
        T.eq(model:GetUpperBackgroundFileName(), preview.upperBackground)
        T.eq(model:GetLowerBackgroundFileName(), preview.lowerBackground)
        T.eq(model:GetUpperBorderFile(), preview.upperBorder)
        T.eq(model:GetLowerBorderFile(), preview.lowerBorder)
        T.eq(model:GetUpperEmblemFileName(), preview.upperEmblem)
        if era then
            T.eq(model:GetLowerEmblemFileName(), preview.lowerEmblem)
        else
            T.eq(model:GetLowerEmblemFile(), preview.lowerEmblem)
        end
        model:GetUpperEmblemTexture(texture)
        T.eq(texture:GetTexture(), preview.upperEmblem)
        model:GetLowerEmblemTexture(texture)
        T.eq(texture:GetTexture(), preview.lowerEmblem)
        CloseTabardCreation()
        T.eq(model:GetUpperBackgroundFileName(), era and "" or 0)
    end)

    test(client .. " guild tabard changes notify once without a payload", function()
        local st = start()
        local guild = { name = "Guild" }
        st.character.set({ guild = guild })
        guild.tabard = { emblemFileID = 401 }
        local update = { "GUILDTABARD_UPDATE", n = 1 }
        local roster = { "GUILD_ROSTER_UPDATE", false, n = 2 }
        local player = { "PLAYER_GUILD_UPDATE", "player", n = 2 }
        T.same(st.character.set({ guild = guild }), { player, roster, update })
        T.same(st.character.set({ guild = guild }), { player, roster })
        guild.tabard = nil
        T.same(st.character.set({ guild = guild }), { player, roster, update })
    end)

    test(client .. " trade warnings carry documented payloads", function()
        local st = start()
        st.character.set({ trade = {} })
        local trade = { canBecomeBoundForTrade = true }
        T.same(st.character.set({ trade = trade }), { { "TRADE_POTENTIAL_BIND_ENCHANT", true, n = 2 } })
        T.same(st.character.set({ trade = trade }), {})
        trade.canBecomeBoundForTrade = false
        T.same(st.character.set({ trade = trade }), { { "TRADE_POTENTIAL_BIND_ENCHANT", false, n = 2 } })
        trade.playerItems = { [1] = { id = 123, canLoseTransmog = true, link = "|Hitem:123|h[Test]|h" } }
        local update = { { "TRADE_UPDATE", n = 1 } }
        if client == "forever" then update[2] = { "TRADE_POTENTIAL_REMOVE_TRANSMOG", trade.playerItems[1].link, 1, n = 3 } end
        T.same(st.character.set({ trade = trade }), update)
        T.same(st.character.set({ trade = trade }), {})
    end)
end

finish()
