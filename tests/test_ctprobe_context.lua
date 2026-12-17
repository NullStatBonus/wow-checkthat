local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

for _, client in ipairs({ "era", "forever" }) do
    test("inventory context captures one safe synchronous snapshot on " .. client, function()
        local st, _, ns = CP.probe(H, T, { client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local frozen, bulk
        H.stub(table, "isfrozen", function(t) return t == frozen end)
        H.stub(table, "freeze", function(t) frozen = t; return t, nil end)
        H.stub(_G, "C_TransmogCollection", {
            IsUsingDefaultFilters = function() return true end,
            AreAllCollectionTypeFiltersChecked = function() return false end,
            AreAllSourceTypeFiltersChecked = function() error("private") end,
            HasAnyAppearance = function() return "private", { name = "private" } end,
            GetNumTransmogSources = function() bulk = true end,
        })
        H.stub(_G, "C_ChatInfo", {
            GetNumActiveChannels = function() return 3 end,
            GetGeneralChannelID = function() return 1 end,
            GetGeneralChannelLocalID = client == "forever" and function() return nil end or nil,
        })
        H.stub(_G, "GetInventoryItemID", function(unit, slot) if unit == "player" and slot == 18 then return 42 end end)
        H.stub(_G, "GetCursorInfo", function() return "item", 999, "private" end)
        st.setCombat(true)
        ns.inventoryContext()
        T.eq(CTProbeDB.inventoryContext, nil)
        st.setCombat(false)
        ns.inventoryContext()
        local c = CTProbeDB.inventoryContext[ns.gaps.build()].calls
        T.same(c["C_TransmogCollection.IsUsingDefaultFilters"], { n = 1, true })
        T.same(c["C_TransmogCollection.AreAllCollectionTypeFiltersChecked"], { n = 1, false })
        T.same(c["C_TransmogCollection.AreAllSourceTypeFiltersChecked"], { error = true })
        T.same(c["C_TransmogCollection.HasAnyAppearance"], { n = 2, "string", "table" })
        T.same(c["C_ChatInfo.GetNumActiveChannels"], { n = 1, 3 })
        T.same(c["C_ChatInfo.GetGeneralChannelID"], { n = 1, 1 })
        T.same(c["C_ChatInfo.GetGeneralChannelLocalID"], client == "forever" and { n = 1, "nil" } or { missing = true })
        T.same(c.rangedItemID, { n = 1, 42 })
        T.same(c.cursorKindType, { n = 1, "string" })
        T.same(c["table.isfrozen.before"], { n = 1, false })
        T.same(c["table.freeze"], { n = 2, "table", "nil" })
        T.same(c.freezeIdentity, { n = 1, true })
        T.same(c["table.isfrozen.after"], { n = 1, true })
        H.stub(table, "freeze", function() return {} end)
        ns.inventoryContext()
        local nextCalls = CTProbeDB.inventoryContext[ns.gaps.build()].calls
        T.same(nextCalls.freezeIdentity, { n = 1, false })
        T.same(nextCalls["table.isfrozen.after"], { n = 1, false })
        T.eq(bulk, nil)
        T.eq(CTProbeDB.inventory, nil)
    end)
end
finish()
