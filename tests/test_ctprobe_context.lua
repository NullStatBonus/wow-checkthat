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

for _, client in ipairs({ "era", "forever" }) do
    test("passive event evidence retains counts and types only on " .. client, function()
        local _, _, ns = CP.probe(H, T, { client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local function record(event, ...)
            local captured
            ns.contextEvidence(client == "era", function(key, row) captured = { key, row } end, event, ...)
            return captured
        end

        local secret = {}
        H.stub(_G, "issecretvalue", function(value) return value == secret end)
        H.stub(_G, "GetNumQuestChoices", function() return 2 end)
        H.stub(_G, "GetQuestItemInfo", function(kind, index)
            T.eq(kind, "choice")
            T.eq(index, 1)
            return "item name", nil, secret, nil
        end)
        T.same(record("QUEST_COMPLETE", "event text"), { "questChoice", { count = 2, signature = "4:string,nil,secret,nil" } })
        H.stub(_G, "GetQuestItemInfo", false)
        T.same(record("QUEST_COMPLETE"), { "questChoice", { count = 2 } })
        H.stub(_G, "GetNumQuestChoices", function() return secret end)
        T.eq(record("QUEST_COMPLETE"), nil)
        H.stub(_G, "GetNumQuestChoices", function() return math.huge end)
        T.eq(record("QUEST_COMPLETE"), nil)

        local countCalls, rewardCalls = 0, 0
        local count = 1
        H.stub(_G, "GetAchievementNumRewards", function(id)
            countCalls = countCalls + 1
            T.eq(id, 42)
            return count
        end)
        H.stub(_G, "GetAchievementReward", function(id, index)
            rewardCalls = rewardCalls + 1
            T.eq(id, 42)
            T.eq(index, 1)
            return "reward name", nil
        end)
        T.eq(record("ACHIEVEMENT_EARNED", secret), nil)
        T.eq(record("ACHIEVEMENT_EARNED", -42), nil)
        T.eq(record("ACHIEVEMENT_EARNED", 1.5), nil)
        T.eq(countCalls, 0)
        T.same(record("ACHIEVEMENT_EARNED", 42), { "achievementReward", { count = 1, signature = "2:string,nil" } })
        count = 0
        T.same(record("ACHIEVEMENT_EARNED", 42), { "achievementReward", { count = 0 } })
        count = 1
        H.stub(_G, "GetAchievementReward", function() error("private payload") end)
        T.same(record("ACHIEVEMENT_EARNED", 42), { "achievementReward", { count = 1 } })
        T.eq(countCalls, 3)
        T.eq(rewardCalls, 1)

        for _, event in ipairs({ "TRADE_SHOW", "PLAYER_TRADE_CURRENCY", "TRADE_CURRENCY_CHANGED", "TRADE_CLOSED" }) do
            if client == "era" then
                T.eq(record(event, "name", nil, secret), nil)
            else
                T.same(record(event), { event, { signature = "0:" } })
                T.same(record(event, "name", nil, secret), { event, { signature = "3:string,nil,secret" } })
            end
        end
        T.eq(record("TRADE_ACCEPT_UPDATE", true), nil)
    end)
end
finish()
