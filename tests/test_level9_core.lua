-- Offline level 9: typed defaults, the core fixes (#387-#390), census child keys, and the Blizzard tables (map canvas, curves, scroll views, menus, anchors, spells, tooltips) with the idle character.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local both = W.both

test("level 9: a scroll box full update does not report its own size to its script", function()
    ok(9, function()
        local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        box:SetPoint("CENTER")
        box:SetSize(100, 100)
        local view = CreateScrollBoxListLinearView()
        view:SetElementExtent(10)
        view:SetElementInitializer("Button", function() end)
        ScrollUtil.InitScrollBoxListWithScrollBar(box, CreateFrame("EventFrame", nil, UIParent, "MinimalScrollBar"), view)
        box:SetDataProvider(CreateDataProvider({ 1, 2 }))
        box:GetHeight()
        local reports = 0
        box:SetScript("OnSizeChanged", function() reports = reports + 1 end)
        box:SetHeight(200)
        box:FullUpdate(true)
        T.eq(reports, 0)
    end, FOREVER)
end)

test("level 9: the item classes of the auction categories have subclass names", function()
    ok(9, function()
        T.eq((C_Item.GetItemSubClassInfo(1, 0)), "Bag")
        T.eq((C_Item.GetItemSubClassInfo(9, 0)), "Book")
        T.eq((C_Item.GetItemSubClassInfo(11, 3)), "Ammo Pouch")
    end, FOREVER)
end)

test("Era auction deposits use the sale item and the requested stack count", function()
    ok(9, function(ctx)
        T.eq(GetAuctionDeposit(0, 0, 0), 0)
        ctx.state({ auctions = {
            sell = { itemID = 81, count = 5 },
            deposits = { [81] = { 2, 4, 8 }, [82] = { 20 } },
        } })
        T.eq(GetAuctionDeposit(1, 10, 30), 10)
        T.eq(GetAuctionDeposit(2, 10, 30, 3, 2), 24)
        T.eq(GetAuctionDeposit(3, 10, 30, 3, 0), 0)
    end, ERA)
end)

test("Era auction sell slot uses the cursor and updates the deposit", function()
    ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = {
            [1] = { id = 81, name = "Cloth", count = 5, texture = 44, quality = 2 },
            [2] = { id = 82, bound = true },
        } } } })
        ctx.state({ auctions = { open = true, depositRate = 25, deposits = { [81] = { 2, 4, 8 } } } })
        local events = W.watch("NEW_AUCTION_UPDATE")
        T.eq(GetAuctionHouseDepositRate(), 25)
        T.eq(CalculateAuctionDeposit(1), 0)
        C_Container.PickupContainerItem(0, 1)
        ClickAuctionSellItemButton(nil, "LeftButton")
        T.eq(CursorHasItem(), false)
        T.same({ GetAuctionSellItemInfo() }, { "Cloth", 44, 5, 2, [6] = 0, [7] = 0, [8] = 5, [9] = 5, [10] = 81 })
        T.eq(CalculateAuctionDeposit(2), 20)
        ClickAuctionSellItemButton(nil, "LeftButton")
        T.eq(CursorHasItem(), true)
        T.eq(GetAuctionSellItemInfo(), nil)
        T.eq(select(3, GetAuctionSellItemInfo()), 0)
        ClearCursor()
        C_Container.PickupContainerItem(0, 2)
        ClickAuctionSellItemButton(nil, "LeftButton")
        T.eq(CursorHasItem(), true)
        T.same(events, { "NEW_AUCTION_UPDATE", "NEW_AUCTION_UPDATE" })
    end, ERA)
end)

test("Era auction bid attempts resolve the displayed row without spending money", function()
    ok(9, function(ctx)
        ctx.character({ money = 200 })
        ctx.state({ auctions = { open = true, rows = {
            { name = "Ore", itemID = 1 }, { name = "Cloth", itemID = 2, buyoutPrice = 55 },
        }, bidder = { { name = "Silk", itemID = 3, bidAmount = 11 } } } })
        ctx.advance(0) -- Blizzard's auction frame asks for the bidder list when the house opens.
        local events = W.watch("AUCTION_BIDDER_LIST_UPDATE", "PLAYER_MONEY", "AUCTION_ITEM_LIST_UPDATE")
        QueryAuctionItems("Cloth")
        PlaceAuctionBid("list", 1, 55)
        T.eq(ctx.state().auctions.bidRequest, nil)
        -- An unstaged row still has the numbers the stock list reads.
        T.same({ GetAuctionItemInfo("bidder", 1) }, { "Silk", [3] = 1, [4] = 1, [8] = 0, [9] = 0, [10] = 0, [11] = 11, [17] = 3 })
        T.eq(GetAuctionItemTimeLeft("bidder", 1), 4)
        ctx.advance(0)
        SetSelectedAuctionItem("list", 1)
        T.eq(select("#", PlaceAuctionBid("list", GetSelectedAuctionItem("list"), 55)), 0)
        T.same(ctx.state().auctions.bidRequest, { kind = "list", index = 1, itemID = 2, amount = 55 })
        PlaceAuctionBid("bidder", 1, 15)
        local expected = { kind = "bidder", index = 1, itemID = 3, amount = 15 }
        T.same(ctx.state().auctions.bidRequest, expected)
        PlaceAuctionBid("owner", 1, 50)
        PlaceAuctionBid("list", 2, 50)
        PlaceAuctionBid("list", 1, 3.5)
        PlaceAuctionBid("list", 1, -1)
        T.same(ctx.state().auctions.bidRequest, expected)
        ctx.advance(0)
        T.eq(GetMoney(), 200)
        T.eq(GetAuctionItemInfo("list", 1), "Cloth")
        T.eq(select(11, GetAuctionItemInfo("bidder", 1)), 11)
        T.same(events, { "AUCTION_ITEM_LIST_UPDATE" })
        CloseAuctionHouse()
        PlaceAuctionBid("list", 1, 55)
        T.eq(ctx.state().auctions.bidRequest, nil)
    end, ERA)
end)

test("Era guarded legacy auction hook sees the request without creating a sale", function()
    ok(9, function(ctx)
        ctx.character({ money = 100, bags = { [0] = { slots = {
            [1] = { id = 81, name = "Cloth", count = 6 },
        } } } })
        ctx.state({ auctions = { open = true, deposits = { [81] = { 2 } } } })
        C_Container.PickupContainerItem(0, 1)
        ClickAuctionSellItemButton(nil, "LeftButton")
        local calls = {}
        for _, name in ipairs({ "StartAuction", "PostAuction" }) do
            if _G[name] then
                hooksecurefunc(name, function(...) calls[#calls + 1] = { name, ... } end)
            end
        end
        T.eq(select("#", StartAuction(10, 30, 1, 2, 3)), 0)
        ctx.advance(0)
        T.same(calls, { { "StartAuction", 10, 30, 1, 2, 3 } })
        T.eq(GetNumAuctionItems("owner"), 0)
        T.eq(GetMoney(), 100)
        T.eq(PostAuction(10, 30, 1, 2, 3), true)
        T.eq(calls[2][1], "PostAuction")
        ctx.advance(0)
        T.eq(GetNumAuctionItems("owner"), 1)
        T.eq(GetAuctionItemTimeLeft("owner", 1), 2)
        T.eq(select(11, GetAuctionItemInfo("owner", 1)), 0)
    end, ERA)
end)

test("Era auction cancellation stops remaining stacks without spending their deposit", function()
    ok(9, function(ctx)
        ctx.character({ money = 100, bags = { [0] = { slots = {
            [1] = { id = 81, name = "Cloth", count = 6 },
        } } } })
        ctx.state({ auctions = { open = true, deposits = { [81] = { 2 } } } })
        local events = W.watch("AUCTION_MULTISELL_START", "AUCTION_MULTISELL_UPDATE", "AUCTION_MULTISELL_FAILURE")
        C_Container.PickupContainerItem(0, 1)
        ClickAuctionSellItemButton(nil, "LeftButton")
        T.eq(PostAuction(10, 9, 1, 2, 3), false)
        T.eq(PostAuction(10, 30, 1, 2, 3), true)
        T.eq(GetMoney(), 100)
        ctx.advance(0)
        T.eq(GetMoney(), 96)
        T.eq(GetNumAuctionItems("owner"), 1)
        T.eq(select(3, GetAuctionItemInfo("owner", 1)), 2)
        CancelSell()
        CancelSell()
        ctx.advance(0)
        T.eq(GetMoney(), 96)
        T.eq(C_Container.GetContainerItemInfo(0, 1).stackCount, 4)
        T.eq(GetNumAuctionItems("owner"), 1)
        T.same(events, { "AUCTION_MULTISELL_START|3", "AUCTION_MULTISELL_UPDATE|1|3", "AUCTION_MULTISELL_FAILURE" })

        ctx.state({ auctions = { open = true, confirmPost = true, deposits = { [81] = { 2 } } } })
        C_Container.PickupContainerItem(0, 1)
        ClickAuctionSellItemButton(nil, "LeftButton")
        local warnings = W.watch("AUCTION_HOUSE_POST_WARNING")
        T.eq(PostAuction(10, 0, 1, 4, 1), false)
        T.eq(PostAuction(10, 0, 1, 2, 1, true), false)
        ctx.advance(0)
        T.eq(GetMoney(), 96)
        T.eq(PostAuction(10, 0, 1, 4, 1), false)
        T.eq(PostAuction(10, 0, 1, 4, 1, true), true)
        ctx.advance(0)
        T.same(warnings, { "AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_WARNING" })
        T.eq(GetMoney(), 88)
        T.eq(C_Container.GetContainerItemInfo(0, 1), nil)
        T.eq(GetAuctionSellItemInfo(), nil)
        T.eq(GetNumAuctionItems("owner"), 1)
    end, ERA)
end)

test("Era auction subclasses return ordered IDs as separate values", function()
    ok(9, function(ctx)
        ctx.state({ auctions = { subClasses = { [2] = { 0, 7, 15 }, [4] = { 1 } } } })
        T.same({ GetAuctionItemSubClasses(2) }, { 0, 7, 15 })
        T.eq(select("#", GetAuctionItemSubClasses(4)), 1)
        T.eq(select("#", GetAuctionItemSubClasses(80)), 0)
    end, ERA)
end)

test("Era auction cancellation uses the visible owner row and closes once", function()
    ok(9, function(ctx)
        ctx.character({ money = 25 })
        ctx.state({ auctions = { open = true, owner = {
            { name = "Sold", saleStatus = 1 }, { name = "Cloth", bidAmount = 100, bidderFullName = "Bidder" },
        } } })
        local events = W.watch("AUCTION_OWNED_LIST_UPDATE", "AUCTION_HOUSE_CLOSED", "PLAYER_MONEY", "AUCTION_ITEM_LIST_UPDATE")
        GetOwnerAuctionItems() -- A later request in the same frame brings its own sort.
        SortAuctionSetSort("owner", "name", false)
        GetOwnerAuctionItems()
        ctx.advance(0)
        SetSelectedAuctionItem("owner", 1)
        T.eq(CanCancelAuction(1), true)
        T.eq(CanCancelAuction(2), false)
        T.eq(CanCancelAuction(0), false)
        CancelAuction(2)
        CancelAuction(1)
        CancelAuction(1)
        ctx.advance(0)
        T.eq(GetMoney(), 20)
        T.eq(GetSelectedAuctionItem("owner"), 0)
        T.eq(GetAuctionItemInfo("owner", 1), "Sold")
        QueryAuctionItems("")
        CloseAuctionHouse()
        CloseAuctionHouse()
        ctx.advance(0)
        T.eq(ctx.state().auctions.open, false)
        T.same(events, { "AUCTION_OWNED_LIST_UPDATE", "PLAYER_MONEY", "AUCTION_OWNED_LIST_UPDATE", "AUCTION_HOUSE_CLOSED" })
    end, ERA)
end)

test("Era legacy auction sorting toggles per column within the selected list", function()
    ok(9, function(ctx)
        ctx.state({ auctions = { rows = {
            { name = "Cloth", minBid = 20 }, { name = "Cloth scrap", minBid = 10 }, { name = "Dust", minBid = 1 },
        } } })
        QueryAuctionItems("Cloth")
        ctx.advance(0)
        SortAuctionItems("list", "bid")
        ctx.advance(0)
        local reversed = IsAuctionSortReversed("list", "bid")
        T.eq(GetAuctionItemInfo("list", 1), reversed and "Cloth" or "Cloth scrap")
        SortAuctionItems("list", "bid")
        ctx.advance(0)
        T.eq(GetAuctionItemInfo("list", 1), reversed and "Cloth scrap" or "Cloth")
        T.eq(GetNumAuctionItems("list"), 2)
        SortAuctionItems("list", "name")
        T.eq(IsAuctionSortReversed("list", "bid"), not reversed)
        T.eq(IsAuctionSortReversed("bidder", "bid"), false)
    end, ERA)
end)

for _, client in ipairs({ "era", "forever" }) do
    local function utilityClient(inspect)
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client), inspectUISource = inspect })
    end
    test("cast updates preserve the active bar and emit changes once on " .. client, function()
        local st = utilityClient()
        local time = 10
        H.stub(_G, "GetTime", function() return time end)
        local function set(cast)
            return st.character.set({ casting = { player = cast } })
        end
        local cast = { name = "Test", spellID = 42, castID = "Cast-1", duration = 2, castBarID = 9 }
        T.same(set(cast), { { "UNIT_SPELLCAST_START", "player", "Cast-1", 42, 9, n = 5 } })
        time = 11
        cast.duration, cast.delay, cast.notInterruptible = 3, 1000, true
        T.same(set(cast), { { "UNIT_SPELLCAST_DELAYED", "player", "Cast-1", 42, 9, n = 5 },
            { "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "player", n = 2 } })
        T.eq(select(4, UnitCastingInfo("player")), 10000)
        T.eq(select(11, UnitCastingInfo("player")), 1000)
        T.same(set(cast), {})
        cast.notInterruptible = false
        T.same(set(cast), { { "UNIT_SPELLCAST_INTERRUPTIBLE", "player", n = 2 } })
        cast.castID, cast.channel, cast.castBarID = "Cast-2", true, nil
        T.same(set(cast), { { "UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-2", 42, n = 4 } })
        cast.duration = 4
        T.same(set(cast), { { "UNIT_SPELLCAST_CHANNEL_UPDATE", "player", "Cast-2", 42, n = 4 } })
        cast.castID = "Cast-3"
        T.eq(set(cast)[1][1], "UNIT_SPELLCAST_CHANNEL_START")
        time = 15
        T.eq(set(cast)[1][1], "UNIT_SPELLCAST_CHANNEL_START")
        cast.castID, cast.channel = nil, nil
        T.eq(set(cast)[1][1], "UNIT_SPELLCAST_START")
        T.eq(set(cast)[1][1], "UNIT_SPELLCAST_START")
    end)

    test("channel stop forwards cast identity and stop fields on " .. client, function()
        local st = utilityClient()
        local event = "UNIT_SPELLCAST_CHANNEL_STOP"
        local fired
        H.stub(st, "fireEvent", function(...)
            fired = { n = select("#", ...), ... }
        end)
        local cast = { name = "Drain Life", spellID = 689, castID = "Cast-3-0-0-0-689-0000000001",
            duration = 5, channel = true }
        local expected = { event, "player", cast.castID, cast.spellID, n = 5 }
        local function checkStops()
            st.character.set({ casting = { player = cast } })
            T.same(st.character.set({ casting = false }), { expected })
            st.character.set({ casting = { player = cast } })
            T.eq(SpellStopCasting(), true)
            T.same(fired, expected)
            T.eq(UnitChannelInfo("player"), nil)
        end
        checkStops()
        cast.castBarID = 22
        expected[6], expected.n = cast.castBarID, 6
        checkStops()
        cast.interruptedBy = "Creature-0-0-0-0-123-0000000001"
        expected[5] = cast.interruptedBy
        checkStops()
    end)
    test("raid profile copy restores only the saved profile on " .. client, function()
        local st = utilityClient()
        st.character.set({ raidProfiles = {
            { name = "A", options = { displayPowerBar = false, frameWidth = 72 } },
            { name = "B", options = { frameWidth = 80 } },
        } })
        T.eq(RaidProfileHasUnsavedChanges(), false)
        RestoreRaidProfileFromCopy()
        SetRaidProfileSavedPosition("A", false, "TOP", 0, "BOTTOM", -4, "LEFT", 6)
        T.eq(select("#", SaveRaidProfileCopy("A")), 0)
        T.eq(RaidProfileHasUnsavedChanges(), false)
        SetRaidProfileOption("B", "frameWidth", 100)
        SetRaidProfileOption("A", "displayPowerBar", false)
        T.eq(RaidProfileHasUnsavedChanges(), false)
        SetRaidProfileOption("A", "displayPowerBar", true)
        T.eq(RaidProfileHasUnsavedChanges(), true)
        SetRaidProfileOption("A", "displayPowerBar", false)
        T.eq(RaidProfileHasUnsavedChanges(), false)
        SetRaidProfileSavedPosition("A", false, "TOP", 0, "BOTTOM", -4)
        T.eq(RaidProfileHasUnsavedChanges(), true)
        SetRaidProfileOption("A", "frameWidth", nil)
        SetRaidProfileOption("A", "keepGroupsTogether", true)
        T.eq(select("#", RestoreRaidProfileFromCopy()), 0)
        T.eq(RaidProfileHasUnsavedChanges(), false)
        T.same(GetRaidProfileFlattenedOptions("A"), { displayPowerBar = false, frameWidth = 72 })
        T.same({ GetRaidProfileSavedPosition("A") }, { false, "TOP", 0, "BOTTOM", -4, "LEFT", 6 })
        T.eq(GetRaidProfileOption("B", "frameWidth"), 100)
        SetRaidProfileOption("A", "frameWidth", 90)
        T.eq(RaidProfileHasUnsavedChanges(), true)
        SaveRaidProfileCopy("B")
        T.eq(RaidProfileHasUnsavedChanges(), false)
        SetRaidProfileOption("B", "frameWidth", 110)
        RestoreRaidProfileFromCopy()
        T.eq(GetRaidProfileOption("A", "frameWidth"), 90)
        T.eq(GetRaidProfileOption("B", "frameWidth"), 100)
        DeleteRaidProfile("B")
        CreateNewRaidProfile("B")
        RestoreRaidProfileFromCopy()
        T.eq(GetRaidProfileOption("B", "frameWidth"), nil)
        T.eq(RaidProfileHasUnsavedChanges(), false)
    end)
    test("battlefield scoreboard faction tabs share row indices on " .. client, function()
        local st = utilityClient()
        st.character.set({ pvp = { scores = {
            { name = "Oak", guid = "Player-1-00000001", faction = 1, stats = { { pvpStatValue = 12 } } },
            { name = "Ash", guid = "Player-1-00000002", faction = 0, stats = { { pvpStatValue = 8 } } },
            { name = "Elm", guid = "Player-1-00000003", faction = 1, stats = { { pvpStatValue = 6 } } },
        } } })
        T.eq(GetNumBattlefieldScores(), 3)
        local countOnUpdate
        H.stub(st, "fireEvent", function(event)
            if event == "UPDATE_BATTLEFIELD_SCORE" then countOnUpdate = GetNumBattlefieldScores() end
        end)
        SetBattlefieldScoreFaction(0)
        T.eq(GetNumBattlefieldScores(), 1)
        if client == "era" then T.eq(countOnUpdate, 1) end
        T.eq(GetBattlefieldScore(1), "Ash")
        T.eq(GetBattlefieldStatData(1, 1), 8)
        T.eq(GetBattlefieldScore(2), client == "era" and 0 or nil)
        if client == "forever" then
            T.eq(C_PvP.GetScoreInfo(1).name, "Ash")
            T.eq(C_PvP.GetScoreInfo(2), nil)
            T.eq(C_PvP.GetScoreInfoByPlayerGuid("Player-1-00000001").name, "Oak")
        end
        SetBattlefieldScoreFaction(1)
        T.eq(GetNumBattlefieldScores(), 2)
        T.eq(GetBattlefieldScore(2), "Elm")
        if client == "era" then SetBattlefieldScoreFaction(nil) else SetBattlefieldScoreFaction(-1) end
        T.eq(GetNumBattlefieldScores(), 3)
        T.eq(GetBattlefieldScore(2), "Ash")
        SetBattlefieldScoreFaction(0)
        st.character.set({ pvp = { scores = { { name = "Pine", faction = 1 } } } })
        T.eq(GetBattlefieldScore(1), "Pine")
    end)
    if client == "forever" then
        test("Forever scoreboard sorts shared rows and preserves faction views", function()
            local st = utilityClient()
            st.character.set({ pvp = { scores = {
                { name = "Oak", faction = 1, damageDone = 14, stats = { { pvpStatValue = 3 } } },
                { name = "Ash", faction = 0, damageDone = 9, stats = { { pvpStatValue = 7 } } },
                { name = "Elm", faction = 1, damageDone = 2, stats = { { pvpStatValue = 11 } } },
            } } })
            local firstOnUpdate
            H.stub(st, "fireEvent", function(event)
                if event == "UPDATE_BATTLEFIELD_SCORE" then firstOnUpdate = GetBattlefieldScore(1) end
            end)
            SetBattlefieldScoreFaction(1)
            SortBattlefieldScoreData("stat1")
            T.eq(firstOnUpdate, "Elm")
            T.eq(C_PvP.GetScoreInfo(1).name, "Elm")
            T.eq(GetBattlefieldStatData(1, 1), 11)
            SetBattlefieldScoreFaction(-1)
            T.eq(GetBattlefieldScore(2), "Ash")
            SortBattlefieldScoreData("damage")
            T.eq(GetBattlefieldScore(1), "Oak")
            SortBattlefieldScoreData("name")
            T.eq(GetBattlefieldScore(1), "Ash")
            st.character.set({ pvp = { scores = { { name = "Willow" }, { name = "Beech" } } } })
            T.eq(GetBattlefieldScore(1), "Willow")
        end)
    else
        test("Era honor availability and dueler info follow PvP fixture", function()
            local st = utilityClient()
            T.eq(HonorSystemEnabled(), true)
            T.eq(GetDuelerInfo(), nil)
            st.character.set({ pvp = { honor = { enabled = false } } })
            st.capi.set({ duel = { name = "Rival", guid = "Player-1-00000001", level = -1 } })
            T.eq(HonorSystemEnabled(), false)
            local guid, level = GetDuelerInfo()
            T.eq(guid, "Player-1-00000001")
            T.eq(level, -1)
            CancelDuel()
            st.character.set({ pvp = {} })
            T.eq(HonorSystemEnabled(), true)
            T.eq(GetDuelerInfo(), nil)
        end)
    end
    test("battlefield port changes only the selected queue slot on " .. client, function()
        local st = utilityClient()
        st.character.set({ pvp = { queueLimit = 4, queues = {
            { status = "queued", mapName = "First" },
            { status = "confirm", mapName = "Second", portSeconds = 15 },
            { status = "confirm", mapName = "Expired", portSeconds = 0 },
            { status = "confirm", mapName = "Fourth", portSeconds = 15 },
        } } })
        local changes = {}
        H.stub(st, "fireEvent", function(event, index)
            if event == "UPDATE_BATTLEFIELD_STATUS" then changes[#changes + 1] = index end
        end)
        T.eq(AcceptBattlefieldPort(1, true), false)
        T.eq(AcceptBattlefieldPort(3, true), false)
        T.eq(AcceptBattlefieldPort(2, 1), true)
        T.eq(GetBattlefieldStatus(2), "active")
        T.eq(GetBattlefieldPortExpiration(2), 0)
        T.eq(AcceptBattlefieldPort(2, false), false)
        T.eq(AcceptBattlefieldPort(1), true)
        T.eq(AcceptBattlefieldPort(4, false), true)
        T.eq(GetBattlefieldStatus(1), "none")
        T.eq(GetBattlefieldStatus(3), "confirm")
        T.eq(GetBattlefieldStatus(4), "none")
        T.same(changes, { 2, 1, 4 })
    end)
    test("battlefield instance queries use the battlemaster catalog row on " .. client, function()
        local st = utilityClient()
        if client == "era" then T.eq(GetNumBattlefields(), 0) end
        T.raises(function() st.character.set({pvp={battlemasterIndex=2,battlegrounds={}}}) end,"battlemasterIndex")
        T.raises(function() st.character.set({pvp={battlegrounds={{instances={-1}}}}}) end,"instances")
        T.eq(CanJoinBattlefieldAsGroup(), false)
        st.character.set({ pvp = { battlemasterIndex = 2, battlegrounds = {
            { name = "First", instances = { 17 } },
            { name = "Second", groupsAllowed = true, instances = { 21, 32 } },
        } } })
        if C_PvP.SetSelectedBattlefieldByIndex then C_PvP.SetSelectedBattlefieldByIndex(1) end
        if client == "era" then
            T.eq(GetNumBattlefields(), 2)
            T.eq(GetBattlefieldInstanceInfo(2), 32)
            T.eq(GetBattlefieldInstanceInfo(3), nil)
        end
        T.eq(CanJoinBattlefieldAsGroup(), true)
    end)
    test("PvP reports use the roster and world PvP parties cannot leave via PartyUtil on " .. client, function()
        local st = utilityClient()
        T.eq(IsPartyWorldPVP(), false)
        local member = { name = "Ash", guid = "Player-2-00000011" }
        T.raises(function() st.character.set({ group = { worldPVP = 1, members = {} } }) end, "group.worldPVP")
        st.character.set({ group = { category = LE_PARTY_CATEGORY_INSTANCE, members = { member } }, pvp = {} })
        T.ok(PartyUtil.CanLeaveInstance())
        ReportPlayerIsPVPAFK("party1")
        T.eq(st.character.get().pvp.afkReports, nil)
        st.character.set({ group = { category = LE_PARTY_CATEGORY_INSTANCE, worldPVP = true, members = { member } } })
        T.eq(IsPartyWorldPVP(), true)
        T.eq(PartyUtil.CanLeaveInstance(), false)
        st.character.set({ instance = { type = "pvp" } })
        ReportPlayerIsPVPAFK("player")
        ReportPlayerIsPVPAFK("party2")
        T.eq(select("#", ReportPlayerIsPVPAFK("party1")), 0)
        T.same(st.character.get().pvp.afkReports, { member.guid })
        T.eq(PlayerIsPVPInactive("party1"), false)
        if client == "forever" then
            st.character.set({ instance = false, player = { worldPVP = true }, pvp = {} })
            ReportPlayerIsPVPAFK("party1")
            T.same(st.character.get().pvp.afkReports, { member.guid })
        end
    end)
    if client == "forever" then
        test("PvP rank frame season data uses the current season and a live countdown", function()
            local st = utilityClient()
            local clock = 100
            H.stub(_G, "GetTime", function() return clock end)
            T.eq(GetCurrentArenaSeason(), 0)
            T.eq(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd(), 0)
            T.raises(function() st.character.set({ pvp = { season = -1 } }) end, "pvp.season")
            T.raises(function() st.character.set({ pvp = { seasonSecondsLeft = -1 } }) end, "pvp.seasonSecondsLeft")
            st.character.set({ pvp = { season = 3, seasonSecondsLeft = 10 } })
            T.eq(GetCurrentArenaSeason(), 3)
            T.eq(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd(), 10)
            clock = 104
            T.eq(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd(), 6)
            clock = 112
            T.eq(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd(), 0)
            st.character.set({ pvp = { season = 4 } })
            T.eq(GetCurrentArenaSeason(), 4)
            T.eq(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd(), 0)
        end)
    end
    test("string extensions: concat and gfind on " .. client, function()
        utilityClient()
        T.eq(string.concat("a", 2, "b"), "a2b")
        T.eq(string.gfind, string.gmatch)
    end)
    test("account GUIDs resolve Battle.net IDs and local identity on " .. client, function()
        local st = utilityClient()
        local player = UnitGUID("player")
        local ownAccount, friendAccount = "BNetAccount-0-17", "BNetAccount-0-29"
        local alt, friend = "Player-2-00000011", "Player-2-0000001D"
        st.character.set({ social = {
            self = { guid = ownAccount, bnetAccountID = 17, games = { { playerGuid = alt } } },
            bnet = { { guid = friendAccount, bnetAccountID = 29, games = { { playerGuid = friend } } } },
        } })
        T.ok(player)
        T.eq(C_AccountInfo.IsGUIDBattleNetAccountType(ownAccount), true)
        T.eq(C_AccountInfo.IsGUIDBattleNetAccountType(friendAccount), true)
        T.eq(C_AccountInfo.IsGUIDBattleNetAccountType(friend), false)
        T.eq(C_AccountInfo.GetIDFromBattleNetAccountGUID(ownAccount), 17)
        T.eq(C_AccountInfo.GetIDFromBattleNetAccountGUID(friendAccount), 29)
        T.eq(C_AccountInfo.GetIDFromBattleNetAccountGUID(friend), nil)
        T.eq(C_AccountInfo.IsGUIDRelatedToLocalAccount(player), true)
        T.eq(C_AccountInfo.IsGUIDRelatedToLocalAccount(ownAccount), true)
        T.eq(C_AccountInfo.IsGUIDRelatedToLocalAccount(alt), true)
        T.eq(C_AccountInfo.IsGUIDRelatedToLocalAccount(friendAccount), false)
        T.eq(C_AccountInfo.IsGUIDRelatedToLocalAccount(friend), false)
    end)
    test("finder roles: status follows dungeon slots and battleground checks on "..client, function()
        local st = utilityClient()
        T.eq(GetLFGRoleUpdate(), false)
        st.character.set({lfg={dungeons={[42]={typeID=2,subtypeID=3}},
            roleCheck={slots={42},members={{},{}},category=1,id=7}}})
        T.same({GetLFGRoleUpdate()}, {true,1,2,1,7,false})
        T.same({GetLFGRoleUpdateSlot(1)}, {42,2,3})
        T.eq(GetLFGRoleUpdateSlot(2), nil)
        T.eq(GetLFGRoleUpdateBattlegroundInfo(), nil)
        st.character.set({lfg={roleCheck={battlegroundName="Basin"}}})
        T.eq(select(6,GetLFGRoleUpdate()), true)
        T.eq(GetLFGRoleUpdateBattlegroundInfo(), "Basin")
        T.eq(GetLFGRoleUpdateSlot(1), nil)
    end)
    test("finder roles: invalid checks preserve the prior selection on "..client, function()
        local st = utilityClient()
        st.character.set({lfg={dungeons={[11]={}},roleCheck={slots={11}}}})
        T.raises(function() st.character.set({lfg={roleCheck=7}}) end,"lfg.roleCheck needs a record")
        T.eq(GetLFGRoleUpdateSlot(1),11)
    end)
    test("finder roles: party restrictions and malformed lock data on "..client, function()
        local st = utilityClient()
        st.character.set({group={members={{name="Ann", lfgLocks={{lfgID=11,reason=7}}}}},
            lfg={dungeons={[11]={minPlayers=2},[12]={}},locks={{lfgID=12,reason=7},{lfgID=12,reason=4,hideEntry=true}}}})
        T.same({IsLFGDungeonJoinable(11)}, {false,true,false,2})
        T.same({IsLFGDungeonJoinable(12)}, {false,false,true})
        st.character.set({group=false})
        T.eq(GetLFDLockPlayerCount(),1)
        T.eq(IsLFGDungeonJoinable(11),true)
        T.raises(function() st.character.set({lfg={dungeons={[11]={roleLocks={[4]={{reason_id=7}}}}}}}) end,"roleLocks")
        T.raises(function() st.character.set({lfg={dungeons={[11]={roleLocks={{{reason_id="bad"}}}}}}}) end,"roleLocks")
        T.raises(function() st.character.set({lfg={dungeons={[11]={roleLocks={{reason_id=7}}}}}}) end,"roleLocks")
        T.raises(function() st.character.set({group={members={{name="Ann",lfgLocks={[2]={lfgID=11,reason=7}}}}}}) end,"lfgLocks")
        T.raises(function() st.character.set({group={members={{name="Ann",lfgLocks={{reason=7}}}}}}) end,"lfgLocks")
    end)
    if client == "forever" then
        test("finder roles: queue choices update independently of available roles", function()
            local st = utilityClient()
            st.character.set({lfg={roles={tank=true,damage=true},queueRoles={leader=true,tank=true}}})
            T.same({GetLFGRoles()}, {true,true,false,false})
            local seen = {}
            st.fireEvent = function(event)
                if event == "LFG_ROLE_UPDATE" then seen[#seen+1] = {GetLFGRoles()} end
            end
            SetLFGRoles(false,false,false,true)
            SetLFGRoles(false,false,false,true)
            SetLFGRoles("invalid",false,true,false)
            T.same({GetLFGRoles()}, {false,false,false,true})
            T.same(seen, {{false,false,false,true}})
            T.same({C_LFGList.GetAvailableRoles()}, {true,false,true})
        end)
        test("string extensions: Forever trims a byte set from one end", function()
            utilityClient()
            T.eq(string.ltrim(" \r\n\tx "), "x ")
            T.eq((" x\t\n\r "):rtrim(), " x")
            T.eq(string.ltrim("-%-x%", "%-"), "x%")
            T.eq(string.rtrim("-x%--", "%-"), "-x")
            T.eq(string.ltrim("  "), "")
            T.eq(string.rtrim(" x ", ""), " x ")
        end)
        test("string extensions: Forever searches literal substrings and checks both ends", function()
            utilityClient()
            T.eq(("a.b"):contains("."), true)
            T.eq(string.contains("abc", "."), false)
            T.eq(string.startswith("abc", "ab"), true)
            T.eq(string.startswith("abc", "bc"), false)
            T.eq(string.endswith("abc", "bc"), true)
            T.eq(string.endswith("abc", "ab"), false)
            T.eq(string.endswith("abc", ""), true)
        end)
    end
    test("macro metadata: body by name and index "..client,function()
        local st=utilityClient()
        st.character.set({macros={{name="Shared",body="/say hello"},{name="Own",body="#showtooltip\n/use 13",character=true}}})
        T.eq(GetMacroBody(1),"/say hello")
        T.eq(GetMacroBody("Own"),"#showtooltip\n/use 13")
        T.eq(GetMacroBody(121),GetMacroBody("Own"))
        T.eq(select("#",GetMacroBody(2)),0)
    end)
    test("macro metadata: cursor distinguishes macros and money "..client,function()
        local st=utilityClient()
        st.character.set({macros={{name="Shared",body="/say hello"}},money=100})
        PickupMacro(1)
        T.eq(CursorHasMacro(),true)
        T.eq(CursorHasMoney(),false)
        ClearCursor()
        PickupPlayerMoney(10)
        T.eq(CursorHasMacro(),false)
        T.eq(CursorHasMoney(),true)
        DropCursorMoney()
        T.eq(CursorHasMoney(),false)
    end)
    test("merchant cursor engine: toggle and close "..client,function()
        local st=utilityClient()
        st.character.set({merchant={canRepair=false}})
        ShowRepairCursor()
        T.ok(not InRepairMode())
        st.character.set({merchant={canRepair=true}})
        T.ok(not InRepairMode())
        ShowRepairCursor()
        T.ok(InRepairMode())
        SetCursor("BUY_CURSOR")
        T.ok(InRepairMode())
        HideRepairCursor()
        T.ok(not InRepairMode())
        ShowRepairCursor()
        CloseMerchant()
        T.ok(not InRepairMode())
    end)
    test("quest details: giver, currencies and portraits "..client,function()
        local st=utilityClient()
        st.character.set({questgiver={available={{id=77,title="Return",trivial=true,legendary=true,
            portraitGiver=3,portraitGiverText="Go",portraitGiverName="Guide",portraitGiverMount=4,portraitGiverModelSceneID=5,
            portraitTurnIn=6,portraitTurnInText="Done",portraitTurnInName="Guard",backgroundMaterial="Stone",pvp=true,
            requiredCurrencies={9},rewardCurrencies={{currencyID=41,name="Badge",texture=24,totalRewardAmount=5,quality=2}}}},
            active={{id=77,title="Return",legendary=true}}}})
        T.eq(IsAvailableQuestTrivial(1),true)
        if client=="era" then T.eq(IsActiveQuestLegendary(1),true) end
        SelectAvailableQuest(1)
        T.same({GetQuestPortraitGiver()},{3,"Go","Guide",4,5})
        T.same({GetQuestPortraitTurnIn()},{6,"Done","Guard"})
        T.eq(GetQuestBackgroundMaterial(),"Stone")
        T.eq(QuestFlagsPVP(),true)
        T.eq(GetQuestCurrencyID("required",1),9)
        T.eq(GetQuestCurrencyID("reward",1),41)
        if client=="era" then T.same({GetQuestCurrencyInfo("reward",1)},{"Badge",24,5,2}) end
        CloseQuest()
        T.eq(GetQuestCurrencyID("reward",1),nil)
        T.eq(GetQuestPortraitGiver(),nil)
        T.eq(QuestFlagsPVP(),false)
    end)
    test("quest details: log, map and tasks "..client,function()
        local st=utilityClient()
        st.character.set({quests={{header=true,title="Zone"},{id=11,title="Find",mapID=4,x=.3,y=.4,
            factionGroup=2,party={party1=true},expiresAt=GetTime()+60,itemDrops={{text="Key"}},
            objectives={{text="Find key",type="item",done=true}}},
            {id=12,title="Task",mapID=4,x=.5,y=.6,isTask=true,progress=35,isThreat=true},
            {id=13,title="Past",mapID=4,isTask=true,isThreat=true,expiresAt=GetTime()-1}}})
        C_QuestLog.SetMapForQuestPOIs(4)
        if client=="forever" then
            local event
            H.stub(st,"fireEvent",function(name) event=name end)
            ShowQuestOffer(11)
            T.eq(event,"QUEST_DETAIL")
            T.eq(GetQuestID(),11)
            CloseQuest()
            ShowQuestOffer(99)
            T.eq(GetQuestID(),0)
        end
        T.eq(GetNumQuestItemDrops(2),1)
        T.eq(GetNumQuestItemDrops(1),0)
        T.same({GetQuestPOILeaderBoard(1,2)},{"Find key","item",true})
        T.eq(GetQuestFactionGroup(11),2)
        T.eq(QuestMapUpdateAllQuests(),1)
        T.eq(C_TaskQuest.GetQuestZoneID(12),4)
        T.eq(C_TaskQuest.GetQuestProgressBarInfo(12),35)
        T.same(C_TaskQuest.GetThreatQuests(),{12})
        T.eq(C_TaskQuest.DoesMapShowTaskQuestObjectives(4),true)
        T.eq(C_TaskQuest.DoesMapShowTaskQuestObjectives(3),false)
        if client=="era" then
            T.eq(GetQuestIndexForTimer(1),2)
            T.eq(IsUnitOnQuestByQuestID(11,"party1"),true)
            T.eq(IsUnitOnQuestByQuestID(11,"party2"),false)
            T.eq(CanAbandonQuest(11),true)
            T.eq(CanAbandonQuest(30),false)
        end
        st.character.set({quests=false})
        T.same(C_TaskQuest.GetThreatQuests(),{})
        T.eq(QuestMapUpdateAllQuests(),0)
        T.eq(C_TaskQuest.GetQuestZoneID(12),nil)
    end)
    if client=="forever" then
        test("quest offer: reopening an auto-accepted area quest can be acknowledged",function()
            local st=utilityClient()
            st.character.set({quests={{id=42,title="An area quest",autoAccept=true,fromAreaTrigger=true}}})
            local events={}
            H.stub(st,"fireEvent",function(event) events[#events+1]=event end)
            ShowQuestOffer(42)
            T.same(events,{"QUEST_DETAIL"})
            T.eq(GetQuestID(),42)
            T.eq(QuestGetAutoAccept(),true)
            T.eq(QuestIsFromAreaTrigger(),false)
            AcknowledgeAutoAcceptQuest()
            T.eq(GetQuestID(),0)
            T.eq(#st.character.state().quests,1)
            T.same(events,{"QUEST_DETAIL","QUEST_FINISHED"})
            AcknowledgeAutoAcceptQuest()
            T.same(events,{"QUEST_DETAIL","QUEST_FINISHED"})
        end)
    end
    test("quest offer: reads current rewards "..client,function()
        local st=utilityClient()
        local required={currencyID=9,name="Seal",texture=24,quality=2,requiredAmount=3}
        local reward={currencyID=41,name="Badge",texture=25,quality=1,totalRewardAmount=5}
        local reputation={factionID=12,rewardAmount=100}
        st.character.set({
            quests={{id=77,title="Return",suggestedGroup=4,hideRequiredItems=true,
                criteriaSpell={id=133,name="Spark",texture=45,finished=true},
                rewardSkill={name="Cooking",icon=19,points=2},rewardArtifactXP=42,artifactCategory=7,
                requiredCurrencies={required,8},reputationRewards={reputation},
                choices={118,{lootType=1}},choiceCurrencies={[2]=reward},rewardCurrencies={reward}}},
            questgiver={active={{id=77,title="Return"}}},
        })
        SelectActiveQuest(1)
        T.same({GetCriteriaSpell()},{133,"Spark",45,true})
        if client=="forever" then
            T.eq(GetSuggestedGroupSize(),4)
            T.same({GetRewardSkillPoints()},{"Cooking",19,2})
            T.same({GetRewardArtifactXP()},{42,7})
            T.eq(GetQuestItemInfoLootType("choice",1),0)
            T.eq(GetQuestItemInfoLootType("choice",2),1)
            T.eq(GetQuestItemInfoLootType("choice",3),nil)
            T.eq(C_QuestOffer.GetHideRequiredItems(),true)
            T.same(C_QuestOffer.GetQuestRequiredCurrencyInfo(1),required)
            T.eq(C_QuestOffer.GetQuestRequiredCurrencyInfo(2),nil)
            T.eq(GetQuestCurrencyID("required",2),8)
            T.same(C_QuestOffer.GetQuestRewardCurrencyInfo("choice",2),reward)
            T.same(C_QuestOffer.GetQuestRewardCurrencyInfo("reward",1),reward)
            T.eq(C_QuestOffer.GetQuestRewardCurrencyInfo("unrecognized",1),nil)
            local rows=C_QuestOffer.GetQuestOfferMajorFactionReputationRewards()
            T.same(rows,{reputation})
            rows[1].rewardAmount=2
            T.same(C_QuestOffer.GetQuestOfferMajorFactionReputationRewards(),{reputation})
        end
        CloseQuest()
        T.eq(GetCriteriaSpell(),nil)
        if client=="forever" then
            T.eq(GetSuggestedGroupSize(),0)
            T.eq(GetRewardArtifactXP(),0)
            T.eq(C_QuestOffer.GetHideRequiredItems(),false)
            T.eq(C_QuestOffer.GetQuestOfferMajorFactionReputationRewards(),nil)
        end
    end)
    local function utilityTest(name,fn)
        test(name.." "..client,function()
            local source
            local st=utilityClient(H.uiSourceDir(client) and function(_,env) source=env end)
            st.onUIFailure=function(path) error(path) end
            fn(function(owner,key,value)
                H.stub(_G[owner],key,value)
                local target=source and (owner=="_G" and source or source[owner])
                if target and target~=_G[owner] then H.stub(target,key,value) end
            end)
        end)
    end
    utilityTest("widget actions: button cooldown and spell",function(stub)
        local b=Mixin(CreateFrame("Button"),UIWidgetTemplateTooltipFrameMixin,UIWidgetBaseButtonTemplateMixin)
        b.Icon=b:CreateTexture()
        b.cooldown=CreateFrame("Cooldown",nil,b)
        local cast,updates,tip=nil,0
        stub("_G","CastSpellByID",function(...) cast={...} end)
        stub("_G","ActionButton_UpdateCooldown",function(self) updates=updates+1; self.cooldown:Show() end)
        stub("_G","EmbeddedItemTooltip",{SetOwner=function() end,Show=function() end,SetSpellByID=function(_,...) tip={...} end})
        T.eq(b:GetIconAtlasName({}),"common-icon-checkmark")
        b:Setup({},{spellID=45,tooltip="",icon=Enum.UIWidgetButtonIconType.RedX,
            enabledState=Enum.UIWidgetButtonEnabledState.Enabled,
            cooldownType=Enum.UIWidgetSpellButtonCooldownType.ShowCooldownAndDisableOnCooldown})
        T.eq(b.Icon:GetAtlas(),"common-icon-redx")
        T.eq(b:IsEnabled(),false)
        b:OnEnter()
        T.same(tip,{45,false,true})
        T.eq(b.UpdateTooltip,b.OnEnter)
        b:OnEvent("SPELL_UPDATE_COOLDOWN",46,47)
        T.eq(updates,1)
        b:OnEvent("SPELL_UPDATE_COOLDOWN",46,45)
        T.eq(updates,2)
        b.cooldown:GetScript("OnCooldownDone")()
        T.eq(b:IsEnabled(),true)
        T.eq(b.cooldown:GetScript("OnCooldownDone"),nil)
        b:OnClick()
        T.same(cast,{45,nil,true})
        b:Hide()
        b:OnHide()
        T.eq(b.registered,false)
        b:Show()
        b:OnShow()
        T.eq(b.registered,true)
    end)
    utilityTest("widget actions: spell layout and pool reset",function(stub)
        local f=Mixin(CreateFrame("Frame",nil,CreateFrame("Frame")),UIWidgetBaseSpellTemplateMixin)
        for key in ("Icon Border AmountBorder DebuffBorder IconMask CircleMask EarnedCheck"):gmatch("%S+") do f[key]=f:CreateTexture() end
        f.Text=f:CreateFontString()
        f.StackCount=f:CreateFontString(nil, nil, "GameFontNormal")
        stub("C_Spell","GetSpellInfo",function() return {iconID=432,name="Test"} end)
        stub("ColorManager","GetAtlasDataForSpellDisplayColor",function() return {} end)
        f:Setup({},{spellID=42,stackDisplay=3,tooltip="",iconDisplayType=Enum.SpellDisplayIconDisplayType.Circular,
            iconSizeType=Enum.WidgetIconSizeType.Medium,borderColor=Enum.SpellDisplayBorderColor.Red,
            tint=Enum.SpellDisplayTint.Red,enabledState=Enum.WidgetEnabledState.Disabled},80)
        T.eq(f.Icon:GetTexture(),432)
        T.eq(f.Icon:GetWidth(),30)
        T.eq(f.Text:GetWidth(),50)
        T.eq(f.CircleMask:IsShown(),true)
        T.eq(f.IconMask:IsShown(),false)
        T.eq(tonumber(f.StackCount:GetText()),3)
        f:OnEvent("PLAYER_EQUIPED_SPELLS_CHANGED")
        f:OnUpdate(.25)
        T.eq(f:ShouldContinueOnUpdate(),true)
        f:OnUpdate(.75)
        T.eq(f:GetScript("OnUpdate"),nil)
        local released,cancelled
        f.effectController={CancelEffect=function() cancelled=true end}
        UIWidgetBaseSpellPoolOnReset({EnumerateActive=function() return pairs({[f]=true}) end,Release=function(_,v) released=v end})
        T.eq(released,f)
        T.eq(cancelled,true)
        T.eq(f.effectController,nil)
    end)
    utilityTest("widget actions: loot icons and tooltip fallback",function(stub)
        local parent=CreateFrame("Frame")
        parent.attachedUnit="target"
        local f=Mixin(CreateFrame("Frame",nil,parent),UIWidgetBaseSpellTemplateMixin)
        local info={inventoryType=Enum.InventoryType.IndexNonEquipType}
        stub("_G","C_WorldLootObject",{IsWorldLootObject=function() return true end,GetWorldLootObjectInfo=function() return info end})
        local owners,id,amount=0
        f.DesaturateHierarchy=function(_,value) amount=value end
        f.spellID=81
        f.SetTooltipOwner=function() owners=owners+1 end
        stub("_G","EmbeddedItemTooltip",{SetWorldLootObject=function() return false end,Show=function() end,
            SetSpellByID=function(_,spellID) id=spellID end})
        f:OnEnter()
        T.eq(owners,2)
        T.eq(id,81)
        f:OnEvent("WORLD_LOOT_OBJECT_INFO_UPDATED")
        T.eq(f.TypeIcon:GetAtlas(),"plunderstorm-icon-item")
        local old=f.TypeIcon
        info.inventoryType=Enum.InventoryType.IndexEquipablespellUtilityType
        info.atMaxQuality=true
        f:UpdateTypeIcon()
        T.eq(old:IsShown(),false)
        T.eq(f.TypeIcon:GetAtlas(),"plunderstorm-icon-fullyupgraded")
        T.eq(amount,1)
        T.eq(f:IsEventRegistered("PLAYER_EQUIPED_SPELLS_CHANGED"),true)
        parent.attachedUnit=nil
        f:UpdateTypeIcon()
        T.eq(f.TypeIcon:IsShown(),false)
        T.eq(f:IsEventRegistered("PLAYER_EQUIPED_SPELLS_CHANGED"),false)
    end)
    utilityTest("widget rows: item layout and cancellation",function(stub)
        local f=Mixin(CreateFrame("Frame"),UIWidgetTemplateItemDisplayMixin)
        local item=Mixin(CreateFrame("Button",nil,f),UIWidgetBaseItemTemplateMixin)
        f.Item=item
        for _,key in ipairs({"Icon","IconBorder","IconOverlay","IconOverlay2","EarnedCheck","NameFrame"}) do item[key]=item:CreateTexture() end
        for _,key in ipairs({"ItemName","InfoText","Count"}) do
            item[key]=item:CreateFontString(nil, nil, "GameFontNormal")
            item[key].Setup=item[key].SetText
        end
        stub("C_Item","GetItemInfo",function() return "Ore",nil,2,nil,nil,nil,nil,nil,nil,892 end)
        stub("_G","SetItemButtonQuality",function(_,q,id) T.eq(q,2); T.eq(id,81) end)
        stub("ColorManager","GetColorDataForItemQuality",function() return {r=.5,g=1,b=0} end)
        local dirty,cancel=0,0
        stub("ContinuableContainer","Create",function() return {AddContinuable=function() end,
            ContinueOnLoad=function(_,fn) fn() end,Cancel=function() cancel=cancel+1 end} end)
        local info={itemID=81,tooltipEnabled=true,iconSizeType=Enum.WidgetIconSizeType.Medium,
            textDisplayStyle=Enum.ItemDisplayTextDisplayStyle.PlayerChoiceReward,showAsEarned=true}
        local container={MarkDirtyLayout=function() dirty=dirty+1 end}
        f:Setup({itemInfo=info,widgetSizeSetting=90},container)
        T.eq(dirty,1)
        T.eq(f:GetWidth(),132)
        T.eq(item.ItemName:GetText(),"Ore")
        T.eq(item.ItemName:GetTextColor(),128/255)
        T.eq(item.EarnedCheck:GetWidth(),15)
        item:SetMouse(false)
        T.eq(item:IsMouseMotionEnabled(),true)
        local id
        stub("_G","EmbeddedItemTooltip",{SetItemByID=function(_,v) id=v end,Show=function() end})
        item.SetTooltipOwner=function() end
        item:OnEnter()
        T.eq(id,81)
        info.textDisplayStyle=Enum.ItemDisplayTextDisplayStyle.WorldQuestReward
        item.Tooltip=CreateFrame("GameTooltip")
        item.Tooltip:SetSize(120,40)
        item.Tooltip.SetItemByID=function(_,v) id=v end
        id=nil
        f:Setup({itemInfo=info,widgetSizeSetting=90},container)
        T.eq(id,81)
        T.eq(f:GetWidth(),160)
        T.eq(cancel,1)
        f:OnReset()
        T.eq(cancel,2)
        T.eq(item.Tooltip:IsShown(),false)
        T.eq(item.Tooltip:GetScript("OnTooltipCleared"),nil)
    end)
    utilityTest("widget rows: spell loot pips and cursor",function(stub)
        local f=Mixin(CreateFrame("Frame"),UIWidgetTemplateSpellDisplayMixin)
        local s=Mixin(CreateFrame("Frame",nil,f),UIWidgetTemplateSpellDisplaySpellMixin)
        f.Spell,f.RarityPipBackground=s,f:CreateTexture()
        local click,cursor,event
        stub("_G","C_WorldLootObject",{IsWorldLootObject=function(unit) return unit=="target" end,
            IsWorldLootObjectInRange=function() return false end,OnWorldLootObjectClick=function(_,v) click=v end})
        stub("_G","SetCursor",function(v) cursor=v end)
        stub("_G","ResetCursor",function() cursor=nil end)
        stub("EventRegistry","TriggerEvent",function(_,v) event=v end)
        local info={spellInfo={spellID=0,iconDisplayType=Enum.SpellDisplayIconDisplayType.Buff,borderColor=Enum.SpellDisplayBorderColor.Blue}}
        s.Setup=function(_,_,v) s.id=v.spellID end
        s.OnReset=function() s.id=nil end
        s.SetOverrideNormalFontColor=function(_,c) s.color=c end
        s:SetSize(32,24)
        f:OnLoad()
        f:Setup(info,{attachedUnit="target"})
        T.eq(event,"WorldLootObject.ObjectShown")
        T.eq(f:GetHeight(),26)
        T.eq(f.rarityPipPool:GetNumActive(),3)
        f:OnMouseDown("RightButton")
        T.eq(click,false)
        f:SetFontStringColor(17)
        T.eq(s.color,17)
        f.widgetID=23
        stub("C_UIWidgetManager","SetProcessingUnit",function(u) T.eq(u,"target") end)
        stub("C_UIWidgetManager","GetSpellDisplayVisualizationInfo",function() return info end)
        info.spellInfo.spellID=71
        f:OnUpdate()
        T.eq(s.id,71)
        T.eq(f.hadSpellID,true)
        for _,key in ipairs({"OnEnter","OnLeave","OnUpdate","ShouldContinueOnUpdate"}) do
            stub("UIWidgetBaseSpellTemplateMixin",key,function() return false end)
        end
        s.IsMouseOver=function() return true end
        s:OnEnter()
        T.eq(cursor,"BUY_ERROR_CURSOR")
        T.eq(s:GetScript("OnUpdate"),s.OnUpdate)
        cursor=nil
        s:OnUpdate(.1)
        T.eq(cursor,"BUY_ERROR_CURSOR")
        T.eq(s:ShouldContinueOnUpdate(),true)
        s:OnLeave()
        T.eq(cursor,nil)
        T.eq(s:GetScript("OnUpdate"),nil)
        f:OnReset()
        T.eq(event,"WorldLootObject.ObjectHidden")
        T.eq(s.id,nil)
        T.eq(f:GetScript("OnMouseDown"),nil)
    end)
    utilityTest("widget rows: indexed textures and flash",function(stub)
        local f=Mixin(CreateFrame("Frame"),UIWidgetTemplateTextureAndTextMixin)
        f.Text,f.Background,f.Foreground=f:CreateFontString(),f:CreateTexture(),f:CreateTexture()
        local flashes,dirty=0,0
        f.Flash={Play=function() flashes=flashes+1 end}
        f.MarkDirty=function() dirty=dirty+1 end
        stub("_G","SetupTextureKitOnFrame",function(kit,tex,fmt) tex:SetAtlas(fmt:format(kit)) end)
        stub("C_Texture","GetAtlasInfo",function(v) return v=="bg_2" end)
        f:OnLoad()
        local w={text="Score 32",tooltip="Tip",frameTextureKit="bg",textureKit="fg",
            textFormatType=Enum.UIWidgetTextFormatType.LeadingZeroesWithSixDigits,updateAnimType=Enum.UIWidgetUpdateAnimType.Flash}
        f:Setup(w,{})
        f:Setup(w,{})
        T.eq(f.Text:GetText(),"Score |cff8080800000|r32")
        T.eq(flashes,1)
        T.eq(dirty,4)
        local cancelled=false
        stub("ScriptAnimationUtil","StartScriptAnimationGeneric",function(widget,tick,duration)
            T.eq(duration,1)
            tick(widget,.5,duration)
            return function() cancelled=true end
        end)
        w.text,w.textFormatType,w.updateAnimType="04 / 15",nil,Enum.UIWidgetUpdateAnimType.FlashAndAnimateNumber
        f:Setup(w,{})
        T.eq(f.previousText,"4 / 15")
        UIWidgetBaseTextureAndTextTemplateMixin.Setup(f,{},"42","Tip","bg","fg",nil,2)
        T.eq(cancelled,true)
        T.eq(f.Background:GetAtlas(),"bg_2")
        T.eq(f.Foreground:GetAtlas(),"fg")
        T.eq(f.layoutIndex,2)
    end)
    utilityTest("widget rows: empty sizing and gem timers",function(stub)
        local f=Mixin(CreateFrame("Frame"),UIWidgetTemplateTextureAndTextRowMixin)
        f:OnLoad()
        local entry,anim=CreateFrame("Frame"),CreateFrame("Frame")
        entry.Setup=function(_,_,v) entry.text=v end
        local played,reset,effects=0,0,0
        anim.Play=function() played=played+1 end
        anim.Reset=function() reset=reset+1 end
        f.entryPool={Acquire=function() return entry end,ReleaseAll=function() entry:Hide() end,
            EnumerateActive=function() return pairs({[entry]=true}) end}
        f.animationPools={ReleaseAll=function() end,GetOrCreatePool=function() return {Acquire=function() return anim end} end}
        f.Layout=function() end
        f.ApplyEffectToFrame=function() effects=effects+1 end
        local timer
        stub("C_Timer","NewTimer",function(delay,fn)
            timer={delay=delay,run=fn,Cancel=function(t) t.cancelled=true end}
            return timer
        end)
        local w={entries={},widgetSizeSetting=0}
        f:Setup(w,{})
        T.eq(f.spacing,10)
        T.eq(entry:GetAlpha(),0)
        T.eq(entry.text,"")
        w.frameTextureKit="jailerstower-score-gem-icon"
        w.entries={{text="gem"}}
        f:Setup(w,{})
        T.eq(timer.delay,.5)
        timer.run()
        T.eq(played,1)
        T.eq(timer.delay,.25)
        timer.run()
        T.eq(entry:GetAlpha(),1)
        T.eq(effects,1)
        f:ApplyEffects(w)
        T.eq(effects,1)
        f:PlayAnimations(w,{entry})
        f:OnReset()
        T.eq(timer.cancelled,true)
        T.eq(reset,3)
        T.eq(entry.animationFrame,nil)
        T.eq(entry:IsShown(),false)
    end)
    if client=="forever" and H.uiSourceDir(client) then
        test("soft cursor source: circle and rectangle clamp around their centers",function()
            local st=utilityClient()
            for _,path in ipairs({"SoftCursor_CreateCircleBounds","SoftCursor_CreateRectBounds",
                "SoftCursorBoundsMixin.GetCenter","SoftCursorCircleBoundsMixin.ClampPointInBounds",
                "SoftCursorRectBoundsMixin.ClampPointInBounds"}) do
                T.eq(st.installedFrom[path],"blizzard-ui",path)
            end
            local circle=SoftCursor_CreateCircleBounds(20,30,5)
            T.same({circle:GetCenter()},{20,30})
            T.same({circle:ClampPointInBounds(21,29)},{21,29})
            T.same({circle:ClampPointInBounds(26,22)},{23,26})
            local rect=SoftCursor_CreateRectBounds(20,30,8,12)
            T.same({rect:ClampPointInBounds(0,50)},{16,36})
            T.same({rect:ClampPointInBounds(50,0)},{24,24})
        end)
        test("soft cursor source: stick movement clamps and display changes recenter",function()
            local st=utilityClient()
            T.eq(st.installedFrom["SoftCursorMixin.OnUpdate"],"blizzard-ui")
            local cursor=SoftCursor
            T.ok(cursor:IsEventRegistered("UI_SCALE_CHANGED"))
            T.eq(cursor:IsShown(),false)
            cursor:SetSize(100,100)
            local x=100
            cursor:SetBounds(function() return SoftCursor_CreateRectBounds(x,80,60,40) end)
            cursor:SetActive(true)
            T.ok(cursor.IntroAnim:IsPlaying())
            T.same({cursor:GetPosition()},{100,80})
            T.eq(cursor:GetScript("OnGamePadStick")(cursor,"Left",1,1),true)
            T.eq(cursor:IsMoving(),false)
            T.eq(cursor:GetScript("OnGamePadStick")(cursor,"Right",1,-.25),false)
            T.eq(cursor:IsMoving(),true)
            cursor:GetScript("OnUpdate")(cursor,.2)
            T.same({cursor:GetPosition()},{130,70})
            x=200
            cursor:GetScript("OnEvent")(cursor,"UI_SCALE_CHANGED")
            T.same({cursor:GetPosition()},{200,80})
            cursor:SetActive(false)
            cursor:GetScript("OnUpdate")(cursor,.2)
            T.same({cursor:GetPosition()},{200,80})
        end)
        test("interaction watchers source: interact key and missing binding",function()
            local st=utilityClient()
            T.eq(st.installedFrom["Class_InteractKeyWatcher.__instanceDict.GetHelptip"],"blizzard-ui")
            T.eq(st.installedFrom["Class_InteractKeyNoKeybindWatcher.__instanceDict.GetHelptip"],"blizzard-ui")
            local watcher=Class_InteractKeyWatcher:new()
            function watcher:GetBindingKeyText() return self.key end
            T.eq(watcher:GetHelptip(),nil)
            H.stub(_G,"INTERACT_KEY_TUTORIAL","%s %d")
            H.stub(_G,"GetCVar",function(key)
                T.eq(key,"softTargetInteractionTutorialTotalInteractions")
                return "1"
            end)
            watcher.key="F"
            T.eq(watcher:GetHelptip().text,"F 1")
            local tip=Class_InteractKeyNoKeybindWatcher:new():GetHelptip()
            T.eq(tip.cvar,"interactKeyWarningTutorial")
            T.eq(tip.system,"TutorialInteractKeySetBinding")
        end)
        test("interaction watchers source: Dracthyr quests and empowered spell controls",function()
            local st=utilityClient()
            for _,name in ipairs({"EvokerEssenceWatcher","EvokerEmpoweredSpellWatcher","EvokerLowHealthWatcher"}) do
                T.eq(st.installedFrom["Class_"..name..".__instanceDict.OnInitialize"],"blizzard-ui",name)
            end
            T.eq(Class_EvokerEssenceWatcher:new().questID,64864)
            T.eq(Class_EvokerLowHealthWatcher:new().spellID,361469)
            local mode=1
            H.stub(Settings,"GetSetting",function(key)
                T.eq(key,"empowerTapControls")
                return {GetValue=function() return mode end}
            end)
            H.stub(_G,"TUTORIAL_DRACTHYR_EMPOWERED_TAP","tap")
            H.stub(_G,"TUTORIAL_DRACTHYR_EMPOWERED_HOLD","hold")
            local watcher=Class_EvokerEmpoweredSpellWatcher:new()
            T.eq(watcher:Name(),"EvokerEmpoweredAbilityWatcher")
            T.eq(watcher.helpTipInfo.text,"tap")
            mode=0
            watcher:UpdateHelpTipString()
            T.eq(watcher.helpTipInfo.text,"hold")
        end)
        test("tutorial helper source: class changes and creature identifiers",function()
            local st=utilityClient()
            T.eq(st.installedFrom["TutorialHelper.FilterByClass"],"blizzard-ui")
            local h=TutorialHelper
            st.character.set({player={class="ROGUE"}})
            T.eq(h:FilterByClass({ROGUE=17}),17)
            T.eq(h:IsMeleeClass(),true)
            st.character.set({player={class="MAGE"}})
            T.eq(h:FilterByClass({ROGUE=17}),nil)
            T.eq(h:FilterByClass(12),12)
            T.eq(h:IsMeleeClass(),false)
            T.eq(h:GetCreatureIDFromGUID("Creature-0-1-2-3-456-00000001"),456)
            T.eq(h:GetCreatureIDFromGUID("Player-1-00000001"),nil)
        end)
    end
    local function selection(name,fn)
        if H.uiSourceDir(client) then utilityTest("talent selection: "..name,fn) end
    end
    selection("currency order, limit, widgets and subtree events",function(stub)
        local f=CreateFrame("Frame")
        function f:GetTreeCurrencyTextByIndex(i,w,h) T.eq(w,12); T.eq(h,w); return tostring(i) end
        function f:GetConfigID() return 8 end
        function f:GetTalentTreeID() return 5 end
        function f:GetSubTreeInfo() return 2,"Tree","Info" end
        local b=Mixin(CreateFrame("Frame"),TalentFrameCurrencyDisplayMixin)
        b.Text,b.iconSize=b:CreateFontString(nil, nil, "GameFontNormal"),12
        function b:UnregisterAllEventMethods() self.event=nil end
        function b:AddDynamicEventMethod(_,event,fn) self.event,self.handler=event,fn end
        function b:MarkDirty() self.dirty=true end
        stub("C_Traits","GetTraitSystemWidgetSetID",function(id) return id+1 end)
        local widget
        stub("_G","GameTooltip_AddWidgetSet",function(_,id) widget=id end)
        local order=""
        stub("CallbackRegistrantMixin","OnShow",function() order=order.."C" end)
        stub("BaseLayoutMixin","OnShow",function() order=order.."L" end)
        b:OnShow()
        TalentSubTreeHeaderMixin.OnShow(b)
        TalentFrameTreeSelectorHorizontalMixin.OnShow(b)
        T.eq(order,"CLLCLC")
        b:SetTalentFrame(f)
        T.eq(b.event,"TreeCurrencyInfoUpdated")
        b:handler()
        T.eq(b.Text:GetText(),"10 9 8 7 6 5 4 3 2 1")
        T.eq(b.dirty,true)
        b:OnEnter()
        T.eq(widget,9)
        b.talentFrame=nil
        b:handler()
        T.eq(b.uiWidgetSetID,nil)
        T.eq(b.Text:GetText() or "","")
        Mixin(b,TalentSubTreeHeaderMixin)
        b.Info=b:CreateFontString(nil, nil, "GameFontNormal")
        b:OnLoad()
        T.eq(b.event,"TalentFrameBase.ButtonsUpdated")
        b:SetTalentFrame(f)
        TalentFrameHeaderMixin.SetHeaderText(b,"Old")
        b:handler(7)
        T.eq(b.Text:GetText(),"Old")
        b:handler(5)
        T.eq(b.Text:GetText(),"Tree")
        T.eq(b.Info:GetText(),"Info")
    end)
    selection("search hover and expanded choices",function(stub)
        local b=Mixin(CreateFrame("Frame"),TalentButtonSearchIconMixin)
        b.Mouseover,b.mouseoverSize=CreateFrame("Frame"),17
        b.Icon,b.OverlayIcon=b:CreateTexture(),b:CreateTexture()
        b:OnLoad()
        T.eq(b.Mouseover:GetWidth(),17)
        b:SetMatchType(SpellSearchUtil.MatchType.ExactMatch)
        T.eq(b.Icon:GetAtlas(),"talents-search-exactmatch")
        T.eq(b.OverlayIcon:GetAtlas(),b.Icon:GetAtlas())
        local line
        stub("_G","GameTooltip_AddNormalLine",function(_,text) line=text end)
        b.tooltipText="Match"
        b.Mouseover:GetScript("OnEnter")()
        T.eq(line,"Match")
        b.Mouseover:GetScript("OnLeave")()
        T.eq(GameTooltip:IsShown(),false)
        b:SetMouseoverEnabled(false)
        T.eq(b.Mouseover:IsShown(),false)
        b:SetMatchType(nil)
        T.eq(b:IsShown(),false)
        T.eq(b.tooltipText,nil)
        local d=CreateFromMixins(TalentButtonSelectExpandedDisplayMixin)
        d.SelectionFrame={}
        function d.SelectionFrame:SetTalentFrame(f) self.frame=f end
        function d.SelectionFrame:SetSelectionOptions(_,options) self.options=options end
        function d:InitAnimations(states) self.states=states end
        function d:ResetActiveVisuals() self.states=nil end
        function d:ShowSelections() self.count=(self.count or 0)+1 end
        d:Init({GetButtonAnimationStates=function() return 7 end})
        T.eq(d.states,7)
        T.eq(d.SelectionFrame.frame,d.talentFrame)
        for _,id in ipairs({1,1,2}) do d.talentSelections={id}; d:ApplyVisualState() end
        T.eq(d.count,2)
        d:OnRelease()
        T.eq(d.previousSelectionOptions,nil)
        T.same(d.SelectionFrame.options,{})
        T.eq(d.states,nil)
    end)
    selection("tree buttons, stars and positioning",function(stub)
        local f=Mixin(CreateFrame("Frame"),TalentFrameTreeSelectorMixin)
        f.buttonTemplate="TalentTreeSelectableButtonTemplate"
        function f:AddDynamicEventMethod(group,_,fn) self.changed=fn end
        f:OnLoad()
        local selected
        f:SetTreeSelectedCallback(function(id) selected=id end)
        local create=CreateFrame
        stub("_G","CreateFrame",function(kind,name,parent)
            local b=Mixin(create(kind,name,parent),SelectableButtonMixin,TalentTreeSelectableButtonMixin)
            function b:Update() self.updated=true end
            return b
        end)
        f:SetTreeIDs({8,9},9)
        local a,b=unpack(f.treeButtons)
        T.eq(b.selected,true)
        f:changed(b,2)
        T.eq(selected,9)
        f:SetTreeIDs({7},7)
        T.eq(a:GetTreeID(),7)
        T.eq(b:IsShown(),false)
        Mixin(f,TalentFrameStarGridMixin)
        function f:Layout() self.laidOut=true end
        f:OnLoad()
        f:SetStars(1,2)
        local stars={}
        for star in f.starPool:EnumerateActive() do stars[star.layoutIndex]=star:GetAtlas() end
        T.same(stars,{"auctionhouse-icon-favorite","auctionhouse-icon-favorite-off"})
        f:SetStars(0,1)
        T.eq(f.starPool:GetNumActive(),1)
        T.eq(f.laidOut,true)
        f.ButtonsParent,f.buttonSpacing,f.isVertical=f,4,true
        function f:GetButtonsInDefaultOrder() return self.treeButtons end
        TalentFrameListMixin.UpdateAllTalentButtonPositions(f)
        T.eq(select(5,b:GetPoint()),-4)
        f.buttonsMethod=f.GetButtonsInDefaultOrder
        local grid
        stub("AnchorUtil","GridLayout",function(buttons,anchor,layout) grid=layout end)
        TalentFrameGridMixin.UpdateAllTalentButtonPositions(f)
        T.eq(grid.stride,5)
    end)
    selection("cards, armor and rank",function(stub)
        local b=CreateFrame("Button")
        function b:GetDefinitionInfo() return {overrideName="Name",overrideDescription="Desc"} end
        local c=Mixin(CreateFrame("Frame"),TalentCardMixin,TalentNameCardMixin)
        c.Name,c.Description=c:CreateFontString(nil, nil, "GameFontNormal"),c:CreateFontString(nil, nil, "GameFontNormal")
        c:Attach(b)
        T.eq(c.Name:GetText(),"Name")
        T.eq(select(4,c:GetPoint()),6)
        TalentDescriptionCardMixin.Update(c)
        T.eq(c.Description:GetText(),"Desc")
        c:OnRelease()
        T.eq(c.talentButton,nil)
        function b:GetName() return "Red" end
        TalentRedButtonMixin.UpdateNonStateVisuals(b)
        T.eq(b:GetText(),"Red")
        Mixin(b,TalentArmorSetMixin)
        b.ModelScene,b.Border=CreateFrame("Frame"),b:CreateTexture()
        b.OverlayContainer={LockedOverlay=b:CreateTexture(),LockedIcon=b:CreateTexture()}
        b:OnLoad()
        b:ApplyVisualState(TalentButtonUtil.BaseVisualState.Locked)
        T.eq(b.Border:GetAtlas(),"transmog-wardrobe-border-collected")
        b:ApplyVisualState(TalentButtonUtil.BaseVisualState.Maxed)
        T.eq(b.OverlayContainer.LockedIcon:IsShown(),false)
        local ids={}
        function b:GetTalentFrame() return self end
        function b:GetItemModifiedAppearanceIDs() return ids end
        b:UpdateNonStateVisuals()
        T.eq(b.ModelScene:IsShown(),false)
        local scene,seen=b.ModelScene,{}
        function scene:SetFromModelSceneID(id,force) T.eq(id,420); T.eq(force,false) end
        function scene:GetActiveCamera() return self end
        function scene:SetMinZoomDistance(v) T.eq(v,2.4) end
        scene.SetMaxZoomDistance,scene.SetZoomDistance=scene.SetMinZoomDistance,scene.SetMinZoomDistance
        function scene:SetTarget(_,_,z) T.eq(z,1.4) end
        function scene:GetPlayerActor(_,alt,race) T.eq(alt,false); T.eq(race,"dracthyr"); return self end
        function scene:TryOn(id) seen[#seen+1]=id end
        stub("_G","UnitRace",function() return "Race","Dracthyr" end)
        stub("Enum","UIModelSceneFlags",{SheatheWeapon=1,Autodress=2,HideWeapon=4})
        stub("C_ModelInfo","GetModelSceneInfoByID",function() return nil,nil,nil,5 end)
        stub("_G","SetupPlayerForModelScene",function(_,_,_,sheathe,dress,hide,native)
            T.same({sheathe,dress,hide,native},{true,false,true,false})
        end)
        ids={11,12}
        b:UpdateModelScene()
        ids={11,12}
        b:UpdateModelScene()
        T.same(seen,{11,12})
        T.eq(scene:IsShown(),true)
        function b:ResetActiveVisuals() self.reset=true end
        b.previousTransmogSetID=4
        b:OnRelease()
        T.eq(b.previousTransmogSetID,nil)
        T.eq(b.reset,true)
        if client=="forever" then
            b.Text,b.Background=c.Name,b.Border
            TalentRankDisplayMixin.SetValues(b,1,2,false,true)
            T.eq(b.Background:GetAtlas(),"orderhalltalents-rankborder-green")
        end
    end)
    selection("capstone pip retains the original normal border",function()
        local b={artSet={normal="normal",selectable="selectable"}}
        function b:SetBorderAtlas(atlas) self.atlas=atlas end
        b.StateBorder={SetAtlas=function(_,atlas) b.atlas=atlas end}
        TalentButtonCapstonePipMixin.UpdateStateBorder(b,TalentButtonUtil.BaseVisualState.Normal)
        T.eq(b.atlas,"normal")
    end)
    local function talentDisplay(name,fn) utilityTest("talent display: "..name,fn) end
    talentDisplay("circle template resolves border art",function()
        local b=CreateFrame("Button",nil,UIParent,"TalentButtonCircleTemplate")
        T.eq(b.artSet.normal,"talents-node-circle-yellow")
        b:UpdateStateBorder(TalentButtonUtil.BaseVisualState.Selectable)
        T.eq(b.StateBorder:GetAtlas(),"talents-node-circle-green")
    end)
    talentDisplay("subtree selection, currency and offsets",function(stub)
        local u=TalentFrameUtil
        local tree={traitCurrencyID=9,posX=6,posY=8,isActive=true,subTreeSelectionNodeIDs={4,5}}
        local node={activeEntry={entryID=2},entryIDs={1,2},isVisible=true,isAvailable=true,subTreeID=3,posX=9,posY=5}
        local f={}
        function f:GetTreeInfo() return {} end
        function f:GetAndCacheEntryInfo(id) if id==2 then return {subTreeID=3} end end
        function f:GetAndCacheSubTreeInfo(id) if id==3 then return tree end end
        function f:GetAndCacheNodeInfo(id) return id==5 and node or {isVisible=true} end
        function f:GetTreeCurrencyInfo(id) if id==9 then return {quantity=11,spent=4} end end
        T.eq(u.GetActiveSubTreeFromSubTreeSelectionNode(f,node),3)
        T.same(u.GetSubTreesIDsFromSubTreeSelectionNode(f,node),{3})
        T.eq(u.GetFirstActiveSubTree(f,{2,3}),tree)
        T.eq(u.GetFirstAvailableSubTreeSelectionNode(f,{2,3}),node)
        T.same({u.GetNormalizedSubTreeNodePosition(f,node)},{3,-3})
        T.eq(u.GetSubTreeCurrencyAvailable(f,3),11)
        T.eq(u.GetSubTreeCurrencySpent(f,3),4)
        T.eq(u.GetSubTreeCurrencySpent(f,7),0)
        stub("C_Traits","GetTraitCurrencyInfo",function(id) return nil,nil,6,id==9 and 88 or nil end)
        stub("C_CurrencyInfo","GetCurrencyInfo",function(id) return {iconFileID=id+10} end)
        local icon=u.GenerateTreeCurrencyDisplayCallback(30)
        T.eq(icon(tree,nil,40),CreateSimpleTextureMarkup(88,30,40))
        T.eq(icon({},18),CreateSimpleTextureMarkup(16,18,24))
    end)
    talentDisplay("animation conditions, pooling and reset",function()
        local state=TalentButtonAnimUtil.TalentButtonAnimState
        local f={count=0}
        function f:GetButtonAnimationStates() return {{state.Increased,"Plus"},{state.Increased,"Plus"}} end
        function f:AcquireAnimation(kind,template,parent)
            self.count=self.count+1
            local a=Mixin(CreateFrame("Frame"),TalentDisplayAnimationMixin)
            a.anchorPoint,a.relativePoint="CENTER","CENTER"
            a.Anim={Play=function(s) s.play=true end,Stop=function(s) s.play=false end,IsPlaying=function(s) return s.play end}
            a:Init(parent,template,kind)
            self.last=a
            return a
        end
        function f:ReleaseAnimation(template,a) self.released=template end
        local b=Mixin(CreateFrame("Frame"),TalentDisplayMixin)
        b:SetFrameLevel(80)
        b:InitAnimations()
        b.talentFrame=f
        T.same(b.currAnimStates,{state.None,state.Increased,state.Infinite})
        function b:HasIncreasedRanks() return self.increased end
        function b:IsLocked() return self.locked end
        function b:IsGated() return false end
        b.entryInfo={type=Enum.TraitNodeEntryType.SpendInfinite}
        T.eq(b:AnimStateActive(state.Infinite),true)
        b.locked,b.increased=true,true
        T.eq(b:AnimStateActive(state.Infinite),false)
        b:UpdateAnimations()
        T.eq(f.count,1)
        T.eq(b:HasActiveAnimations(true),true)
        T.eq(b:AnimStateActive(state.None),true)
        T.eq(f.last:GetFrameLevel(),55)
        f.last:SetFrameLevelCallback(function() return 19 end)
        b:UpdateAnimations()
        T.eq(f.last:GetFrameLevel(),19)
        b.increased=false
        b:UpdateAnimations()
        T.eq(f.released,"Plus")
        T.eq(f.last:IsPlaying(),false)
        T.eq(b:HasActiveAnimations(),false)
        local c=CreateFromMixins(TalentDisplayAnimationStateControllerMixin)
        c:InitAnimations()
        c:AddAnimation(state.Increased,f.last)
        T.eq(c.currAnimsForAnimStates[state.Increased].Plus,f.last)
        b:AddAnimation(state.Increased,f.last)
        TalentButtonAnimUtil.TalentButtonAnimationReset(nil,f.last,true)
        T.eq(f.last.template,"Plus")
        TalentButtonAnimUtil.TalentButtonAnimationReset(nil,f.last,false)
        T.eq(f.last.template,nil)
        T.eq(b.currAnimsForAnimStates[state.Increased],nil)
    end)
    talentDisplay("commit, confirmation and purchase feedback",function(stub)
        local f=CreateFromMixins(TalentFrameBaseMixin,AutoCommitTraitFrameMixin)
        T.eq(f:GetFrameLevelForButton({posY=2100}),490)
        T.eq(AutoCommitTraitUtil.GetEdgeTemplateType(Enum.TraitEdgeVisualStyle.Straight),"TalentEdgeArrowTemplate")
        local popup,ready,commit,button=nil,true,true,{}
        function f:GetConfigID() return 12 end
        function f:IsCommitInProgress() return false end
        function f:CommitConfig() return commit end
        function f:ReportConfigCommitError() self.reported=true end
        function f:MarkTreeDirty() self.dirty=true end
        function f:GetTalentButtonByNodeID() return button end
        function f:InvokeTalentButtonMethodByNodeID(method,id) self.sound={method,id} end
        function f:GetNodeCost() return {} end
        function f:GetCostStrings() return {} end
        function button:PlayPurchaseCompleteEffect(_,ids) self.ids=ids end
        function button:IsMaxed() return true end
        function button:GetNodeInfo() return {type=Enum.TraitNodeType.Selection,flags=Enum.TraitNodeFlag.ShowExpandedSelection} end
        local child={GetEntryID=function() return 8 end,PlayPurchaseCompleteEffect=button.PlayPurchaseCompleteEffect}
        button.SelectionFrame={selectionFrameArray={child}}
        f.purchaseConfirmationString="Spend?"
        stub("C_Traits","CanEditConfig",function() return false,"locked" end)
        stub("C_Traits","IsReadyForCommit",function() return ready end)
        stub("C_Traits","GetTraitSystemFlags",function() return Enum.TraitSystemFlag.ShowSpendConfirmation end)
        stub("C_Traits","GetNodeInfo",function() return {type=Enum.TraitNodeType.SubTreeSelection} end)
        stub("C_Traits","PurchaseRank",function(config,id) return config==12 and id==4 end)
        stub("C_Traits","SetSelection",function() return true end)
        stub("_G","StaticPopup_IsCustomGenericConfirmationShown",function() return false end)
        stub("_G","StaticPopup_ShowCustomGenericConfirmation",function(data) popup=data end)
        stub("_G","UIErrorsFrame",{AddExternalErrorMessage=function() f.errorShown=true end})
        T.same({f:IsLocked()},{true,"locked"})
        f:PurchaseRank(4)
        T.eq(popup.text,"Spend?")
        T.eq(button.ids,nil)
        popup.callback()
        T.same(button.ids,{150,142,143})
        T.same(f.sound,{"PlaySelectSound",4})
        f:SetSelection(5,8)
        T.same(child.ids,button.ids)
        function button:IsMaxed() return false end
        function f:GetCostStrings() return {"3 points"} end
        function f:GetPurchaseConfirmationFormatString() return "Use %s?" end
        f:SetSelection(6,8)
        T.eq(popup.text,"Use 3 points?")
        T.eq(popup.referenceKey,f)
        T.same(f.sound,{"PlaySelectSound",5})
        popup.callback()
        T.same(f.sound,{"PlaySelectSound",6})
        f.suppressSubTreeConfirmation=true
        T.eq(f:ShouldShowConfirmation(5),false)
        f:SetSelection(5,nil)
        T.same(f.sound,{"PlayDeselectSound",5})
        commit=false
        T.eq(f:AttemptConfigOperation(function() return true end),false)
        T.eq(f.errorShown,true)
        T.eq(f.dirty,true)
        ready=false
        T.eq(f:CheckAndReportCommitOperation(),false)
        T.eq(f.reported,true)
    end)
    local function mapQuest(name,fn)
        test("map quests: "..name.." "..client,function()
            local source
            local st=utilityClient(H.uiSourceDir(client) and function(_,env) source=env end)
            local function stub(key,fn)
                H.stub(_G,key,fn)
                if source then H.stub(source,key,fn) end
            end
            st.onUIFailure=function(path) error(path) end
            local map={callbacks={},removed={}}
            function map:GetMapID() return 42 end
            function map:RegisterCallback(key,fn) self.callbacks[key]=fn end
            function map:UnregisterCallback(key) self.callbacks[key]=nil end
            function map:AddDataProviderEvent() end
            function map:RemoveDataProviderEvent() end
            function map:UnregisterEvent() end
            function map:RemoveAllPinsByTemplate(name) self.removed[name]=true end
            function map:DenormalizeHorizontalSize(n) return 200*n end
            function map:DenormalizeVerticalSize(n) return 100*n end
            function map:SetPinPosition(pin,x,y) self.last={pin,x,y} end
            fn(map,stub,st)
        end)
    end
    mapQuest("quest callbacks and filters",function(map,stub,st)
        local p=CreateFromMixins(QuestDataProviderMixin)
        T.eq(p:GetPinTemplate(),"QuestPinTemplate")
        p:OnAdded(map)
        p:OnCanvasSizeChanged()
        T.eq(p.poiQuantizer.numCellsWide,150)
        local count=0
        function p:RefreshAllData() count=count+1 end
        if client=="forever" then p:OnShow() end
        p:SignalEvent("QUEST_LOG_UPDATE")
        T.eq(count,1)
        stub("QuestUtils_IsQuestWorldQuest",function() return true end)
        T.eq(p:ShouldShowQuest(8,Enum.UIMapType.Zone,false),false)
        if client=="era" then
            map.callbacks.SetFocusedQuestID(p,8)
            T.eq(p.focusedQuestID,8)
            map.callbacks.ClearFocusedQuestID(p)
            T.eq(p.focusedQuestID,nil)
            -- Era clears the owning map before looking up the callback registry.
            T.raises(function() p:OnRemoved(map) end,st.installedFrom["QuestDataProviderMixin.OnRemoved"]=="blizzard-ui"
                and "QuestDataProviderMixin.OnRemoved" or "nil")
            T.eq(p:GetMap(),nil)
            T.ok(map.callbacks.SetFocusedQuestID)
        else
            map.callbacks.SetBounty(p,1,2,3)
            map.callbacks.SetBounty(p,1,4,5)
            T.same({p:GetBountyInfo()},{1,2,3})
            p:SignalEvent("CVAR_UPDATE","questHelper")
            T.eq(count,2)
            p:SignalEvent("CVAR_UPDATE","questPOI")
            function p:PingPin(...) self.args={...} end
            EventRegistry:TriggerEvent("MapCanvas.PingQuestID",8)
            T.same(p.args,{"questID",8,"PIN_FRAME_LEVEL_QUEST_PING",2})
            p:OnHide()
        end
        T.eq(count,3)
        if client=="forever" then T.eq(map.callbacks.SetFocusedQuestID,nil) end
    end)
    mapQuest("quest refresh and grid collisions",function(map,stub)
        local p=CreateFromMixins(QuestDataProviderMixin)
        p:OnAdded(map)
        local grid=p.poiQuantizer.grid
        T.eq(grid:IsInRange(0,1),false)
        if not H.uiSourceDir(client) then
            T.raises(function() grid:GetCell(0,1) end,"index of out of range")
        end
        grid:SetCell(2,3,true)
        T.eq(grid.cells[152],true)
        stub("GetCVarBool",function() return true end)
        H.stub(C_Map,"GetMapInfo",function() return {mapType=Enum.UIMapType.Zone} end)
        local function quests() return {{questID=1,x=.01,y=.01},{questID=2,x=.01,y=.01}} end
        if client=="era" then H.stub(C_QuestLog,"GetQuestsOnMap",quests)
        else
            stub("GetQuestsOnMapCached",quests)
            stub("QuestMapFrame_GetFocusedQuestID",function() end)
            H.stub(C_SuperTrack,"GetSuperTrackedQuestID",function() end)
        end
        local pins={}
        function p:ShouldShowQuest() return true end
        function p:AddQuest(id,x,y)
            local pin={normalizedX=x,normalizedY=y,SetPosition=MapCanvasPinMixin.SetPosition,owningMap=map,GetMap=MapCanvasPinMixin.GetMap}
            pins[id]=pin
            return pin
        end
        p:RefreshAllData()
        T.eq(map.removed.QuestPinTemplate,true)
        T.eq(pins[1].normalizedX,.5/75)
        T.eq(pins[2].normalizedY,1.5/75)
        T.eq(grid.cells[152],nil)
        p.poiQuantizer:ClearAndQuantize({pins[1]})
        T.eq(pins[1].quantizedX,nil)
    end)
    mapQuest("quest icons and waypoint styles",function(map,stub)
        local p=CreateFromMixins(QuestDataProviderMixin)
        p:OnAdded(map)
        local pin=Mixin(CreateFrame("Frame"),QuestPinMixin)
        pin.owningMap=map
        function map:AcquirePin(key) T.eq(key,"QuestPinTemplate"); return pin end
        if client=="era" then
            for _,key in ipairs({"Texture","PushedTexture","Number","Highlight"}) do pin[key]=pin:CreateTexture() end
            stub("IsQuestComplete",function(id) return id==3 end)
            p.usedQuestNumbers,p.pinsMissingNumbers={[1]=true},{}
            pin:OnLoad()
            T.eq(pin.startScale,.4125)
            T.eq(p:AddQuest(2,.3,.4,5),pin)
            T.eq(pin.style,"numeric")
            p:AssignMissingNumbersToPins()
            T.eq(pin.Number:GetTexCoord(),.125)
            T.eq(next(p.usedQuestNumbers),nil)
            p:AddQuest(3,.6,.7,6)
            T.eq(pin.style,"normal")
            T.eq(pin.Number:IsShown(),false)
            pin:OnMouseDown()
            T.eq(pin.Texture:IsShown(),false)
            pin:OnMouseUp()
            T.eq(pin.Texture:IsShown(),true)
        else
            pin.Display=pin:CreateTexture()
            function pin:SetQuestID(id) self.questID=id end
            function pin:SetSelected(value) self.selected=value end
            function pin:SetStyle(value) self.style=value end
            function pin:UpdateButtonStyle() self.updated=true end
            function pin:EvaluateManagedHighlight() self.evaluated=true end
            function pin:SetDefaultMapPinScale() self.defaultScale=true end
            H.stub(C_SuperTrack,"GetSuperTrackedQuestID",function() return 3 end)
            stub("MapPinHighlight_CheckHighlightPin",function(kind) T.eq(kind,MapPinHighlightType.None) end)
            pin:OnLoad()
            T.eq(pin.defaultScale,true)
            T.eq(pin:IsEnabled(),true)
            T.eq(p:AddQuest(3,.6,.7,6,true),pin)
            T.eq(pin.selected,true)
            T.eq(pin.style,POIButtonUtil.Style.Waypoint)
            T.eq(pin.updated and pin.evaluated,true)
            T.eq(pin.pinFrameLevelType,"PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST")
            pin.LinkGlow=pin:CreateTexture()
            function pin:GetQuestID() return self.questID end
            function map:EnumeratePinsByTemplate()
                return function(_,previous) if not previous then return pin end end
            end
            p:OnHighlightedQuestPOIChange(3)
            T.eq(pin.LinkGlow:IsShown(),false)
        end
        T.eq(pin.questID,3)
        T.eq(pin.normalizedX,.6)
    end)
    mapQuest("dig site selection and drawing",function(map)
        local p=CreateFromMixins(DigSiteDataProviderMixin)
        p:OnAdded(map)
        T.eq(p.cvar,"digSites")
        H.stub(_G,"GetCVarBool",function(key) return key=="digSites" end)
        H.stub(C_Map,"GetMapInfo",function() return {mapType=Enum.UIMapType.Zone} end)
        H.stub(C_ResearchInfo,"GetDigSitesForMap",function() return {{poiBlobID=19,name="Site"}} end)
        local pin={owningMap=map,SetMapID=function(self,id) self.mapID=id end}
        function map:AcquirePin(name,info) self.template=name; self.info=info; return pin end
        p:RefreshAllData()
        T.eq(map.removed.DigSitePinTemplate,true)
        if client=="forever" then
            T.eq(map.template,"DigSitePinTemplate")
            T.same({DigSitePinMixin.GetSuperTrackData({poiInfo={researchSiteID=9}})},{Enum.SuperTrackingMapPinType.DigSite,9})
            T.same({DigSitePinMixin:GetSuperTrackMarkerOffset()},{-2,2})
            return
        end
        T.eq(map.template,"DigSiteBlobPinTemplate")
        T.eq(pin.mapID,42)
        Mixin(pin,DigSiteBlobPinMixin)
        for _,key in ipairs({"FillTexture","BorderTexture","FillAlpha","BorderAlpha","BorderScalar"}) do
            pin["Set"..key]=function(self,value) self[key]=value end
        end
        pin:OnLoad()
        T.eq(pin.FillAlpha,128)
        T.eq(pin.BorderScalar,.5)
        T.eq(pin.pinFrameLevelType,"PIN_FRAME_LEVEL_DIG_SITE")
        function pin:SetSize(w,h) self.size={w,h} end
        function pin:DrawNone() self.cleared=(self.cleared or 0)+1 end
        function pin:DrawBlob(...) self.blob={...} end
        pin:OnAcquired(map.info)
        T.same(pin.size,{200,100})
        T.eq(pin.name,"Site")
        pin:OnCanvasSizeChanged()
        pin:OnCanvasScaleChanged()
        T.eq(pin.blob,nil)
        pin:OnUpdate()
        pin:OnUpdate()
        T.same(pin.blob,{19,true})
        T.eq(pin.cleared,1)
        p:OnShow()
        H.stub(C_Map,"GetMapInfo",function() return {mapType=Enum.UIMapType.World} end)
        p:SignalEvent("RESEARCH_ARTIFACT_DIG_SITE_UPDATED")
        T.eq(map.template,"DigSitePinTemplate")
        p:OnHide()
        T.eq(p.registeredEvents.RESEARCH_ARTIFACT_DIG_SITE_UPDATED,nil)
    end)
    if client=="era" then
        mapQuest("ping animations and missing locations",function(map)
            local pin=Mixin(CreateFrame("Frame"),WorldQuestPingPinMixin)
            pin.owningMap=map
            pin.DriverAnimation=pin:CreateAnimationGroup()
            pin.ScaleAnimation=pin:CreateAnimationGroup()
            H.stub(C_TaskQuest,"GetQuestLocation",function(id,m) if id==6 and m==42 then return .4,.8 end end)
            pin:OnLoad()
            pin:Play(6)
            T.eq(pin:IsAttachedToQuest(6),true)
            T.eq(pin.ScaleAnimation:IsPlaying(),true)
            T.eq(pin.normalizedY,.8)
            WorldQuestPinPingDriverAnimationMixin.OnFinished(pin.DriverAnimation)
            T.eq(pin.ScaleAnimation:IsPlaying(),false)
            T.eq(pin:IsShown(),false)
            pin:Play(6)
            pin:Play(7)
            T.eq(pin.DriverAnimation:IsPlaying(),false)
            T.eq(pin.questID,nil)
        end)
    end
    if client=="forever" then
        local function talents(name,fn)
            test("talent tutorials: "..name,function()
                local st=utilityClient()
                H.clock(st)
                st.onUIFailure=function(path) error(path) end
                local f={TalentsFrame={LoadSystem={}},SpecFrame={}}
                function f:IsShown() return self.shown end
                f.TalentsFrame.IsShown=f.IsShown
                function f:SetOpenToSpecTab(v) self.spec=v end
                function f.SpecFrame:ShowTutorialHelp(v) self.help=v end
                function f:GetTalentsTabButton() return "tab" end
                H.stub(_G,"PlayerSpellsFrame",f)
                H.stub(_G,"PlayerSpellsMicroButton",{})
                H.stub(_G,"TalentMicroButton",{})
                H.stub(_G,"MicroButtonPulse",function(btn) f.pulse=btn end)
                H.stub(_G,"MicroButtonPulseStop",function() f.pulse=nil end)
                H.stub(TutorialPointerFrame,"Show",function(_,_,_,target) f.target=target; return 1 end)
                H.stub(TutorialPointerFrame,"Hide",function() f.target=nil end)
                H.stub(C_ClassTalents,"HasUnspentTalentPoints",function() return f.points end)
                H.stub(C_ClassTalents,"GetHeroTalentSpecsForClassSpec",function() return {},f.unlock end)
                H.stub(C_SpecializationInfo,"CanPlayerUseTalentSpecUI",function() return f.ready end)
                H.stub(PlayerUtil,"CanUseClassTalents",function() return true end)
                H.stub(_G,"IsPlayerInitialSpec",function() return not f.changed end)
                fn(st,f,TutorialManager)
            end)
        end
        talents("Camelot overrides disable automatic talent tips and Dracthyr skips spec registration",function(st,f,m)
            if H.uiSourceDir("forever") then T.ok(st.uiSource and not st.uiSource.error) end
            T.eq(st.installedFrom["Class_TalentPoints.__instanceDict.OnAdded"],"fake_tutorialtalents.lua")
            T.ok(H.emptyBody(Class_TalentPoints.__instanceDict.OnInitialize))
            T.ok(H.emptyBody(Class_ChangeSpec.__instanceDict.CleanUpCallbacks))
            T.eq(rawget(Class_ChangeSpec_NPE.__instanceDict,"OnComplete"),nil)
            H.stub(_G,"UnitRace",function() return "Dracthyr","Dracthyr" end)
            T.eq(IsTalentTutorialEnabled(),false)
            T.eq(IsStarterTalentTutorialEnabled(),false)
            T.eq(GetTalentMicroButton(),TalentMicroButton)
            AddSpecAndTalentTutorials()
            T.eq(m:GetWatcher("StarterTalentWatcher"),nil)
            T.eq(m:GetTutorial("TalentPoints"),nil)
            T.eq(m:GetTutorial("ChangeSpec"),nil)
        end)
        talents("spec unlock queues help and specialization ends it",function(st,f,m)
            H.stub(Kiosk,"IsEnabled",function() return true end)
            AddSpecAndTalentTutorials()
            T.eq(m:GetTutorial("ChangeSpec"),nil)
            H.stub(Kiosk,"IsEnabled",function() return false end)
            AddSpecAndTalentTutorials()
            local t=m:GetTutorial("ChangeSpec")
            T.ok(t and instanceOf(Class_TutorialBase,t) and not t:CanBegin())
            T.eq(m:GetWatcher("StarterTalentWatcher"),nil)
            T.eq(m:GetTutorial("TalentPoints"),nil)
            Dispatcher:OnEvent("PLAYER_TALENT_UPDATE")
            T.eq(t.IsActive,false)
            f.ready=true
            Dispatcher:OnEvent("PLAYER_LEVEL_CHANGED")
            T.eq(TutorialQueue.currentTutorial,t)
            st.advance(.11)
            T.eq(f.target,TalentMicroButton)
            T.eq(f.pulse,TalentMicroButton)
            f.shown=true
            EventRegistry:TriggerEvent("PlayerSpellsFrame.OpenFrame")
            T.ok(f.spec and f.SpecFrame.help and not f.target)
            Dispatcher:OnEvent("PLAYER_SPECIALIZATION_CHANGED")
            T.ok(t.IsActive)
            f.changed=true
            Dispatcher:OnEvent("PLAYER_SPECIALIZATION_CHANGED")
            T.ok(t.IsComplete and not f.spec and not f.pulse and not m:GetTutorial(t:Name()))
            T.ok(GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_SPEC_CHANGES))
        end)
        talents("quest specialization only ends for matching removal",function(st,f,m)
            H.stub(C_QuestLog,"GetLogIndexForQuestID",function() return 1 end)
            H.stub(C_QuestLog,"ReadyForTurnIn",function() return false end)
            H.stub(C_QuestLog,"IsQuestFlaggedCompleted",function() return false end)
            H.stub(C_QuestLog,"GetQuestObjectives",function() return {{finished=false}} end)
            H.stub(QuestUtil,"IsQuestActiveButNotComplete",function(id) return id==42 end)
            local t=m:AddTutorial(Class_ChangeSpec_NPE:new(),nil,42)
            T.ok(instanceOf(Class_ChangeSpec,t) and t.IsActive)
            Dispatcher:OnEvent("QUEST_REMOVED",41)
            T.ok(t.IsActive)
            Dispatcher:OnEvent("QUEST_REMOVED",42)
            T.ok(t.IsComplete and not Dispatcher.Events.QUEST_REMOVED)
        end)
        talents("quest delay, tab changes and spending points release queue",function(st,f,m)
            local t=m:AddTutorial(Class_TalentPoints:new(),nil,true)
            T.ok(not t:CanBegin() and Dispatcher.Events.ACTIVE_COMBAT_CONFIG_CHANGED)
            Dispatcher:OnEvent("QUEST_TURNED_IN",42)
            f.points=true
            st.advance(.9)
            T.eq(t.IsActive,false)
            st.advance(.2)
            st.advance(.11)
            T.ok(t.IsActive and not Dispatcher.Events.QUEST_TURNED_IN)
            T.eq(f.target,PlayerSpellsMicroButton)
            f.shown=true
            EventRegistry:TriggerEvent("PlayerSpellsFrame.OpenFrame")
            T.eq(f.target,"tab")
            f.TalentsFrame.shown=true
            EventRegistry:TriggerEvent("PlayerSpellsFrame.TabSet")
            st.advance(.11)
            T.eq(f.target,nil)
            f.points=false
            EventRegistry:TriggerEvent("PlayerSpellsFrame.CloseFrame")
            T.ok(t.IsComplete and not f.pulse and not TutorialQueue.currentTutorial)
            T.ok(GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_TALENT_CHANGES))
        end)
        talents("hero unlock retires pending points",function(st,f,m)
            local t=m:AddTutorial(Class_TalentPoints:new())
            f.unlock=UnitLevel("player")
            Dispatcher:OnEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
            T.eq(m:GetTutorial(t:Name()),nil)
            T.eq(Dispatcher.Events.PLAYER_TALENT_UPDATE,nil)
            T.ok(GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_TALENT_CHANGES))
        end)
        talents("starter help cancels on close and retires on selection",function(st,f,m)
            local d={}
            function d:RegisterCallback(key,cb,owner) self[key]=function(...) cb(owner,...) end end
            function d:UnregisterCallback(key) self[key]=nil end
            f.TalentsFrame.LoadSystem.Dropdown=d
            f.shown,f.points,f.TalentsFrame.shown=true,true,true
            H.stub(HelpTip,"Hide",function() d.tip=nil end)
            H.stub(HelpTip,"Show",function(_,parent,info) T.eq(parent,d); d.tip=info.text end)
            H.stub(HelpTip,"SetHelpTipsEnabled",function(_,key,v) T.eq(key,"NPEv2"); d.enabled=v end)
            local w=m:AddWatcher(Class_StarterTalentWatcher_NPE:new(),true)
            EventRegistry:TriggerEvent("PlayerSpellsFrame.TalentTab.Show")
            st.advance(.11)
            st.advance(29)
            T.eq(d.tip,nil)
            EventRegistry:TriggerEvent("PlayerSpellsFrame.CloseFrame")
            st.advance(2)
            T.ok(w.IsActive and not d.tip)
            w:EvaluateTalentFrame()
            st.advance(31)
            T.eq(d.tip,NPEV2_TALENTS_STARTER_BUILD)
            T.eq(d.enabled,true)
            d:OnMenuOpen()
            d[DropdownButtonMixin.Event.OnMenuClose]()
            T.eq(d.enabled,false)
            EventRegistry:TriggerEvent("PlayerSpellsFrame.TalentTab.StarterBuild",true)
            T.ok(w.IsComplete and not m:GetWatcher(w:Name()))
            T.ok(GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_TALENT_STARTER_HELP))
        end)
        local function tutorial(name,fn)
            test("tutorial base: "..name,function()
                local st=utilityClient()
                st.onUIFailure=function(path) error(path) end
                fn(Class_TutorialBase)
            end)
        end
        tutorial("subclasses share the client root and respect begin limits",function(base)
            local child=class("Lesson",base)
            local feature={OnInitialize=function(self) self.ready=true end}
            child:include(feature)
            function child:OnBegin(value) self.value=value end
            local t=child()
            T.ok(t.ready and includes(feature,child) and subclassOf(base,child))
            T.ok(instanceOf(Object,t) and instanceOf(base,t))
            T.eq(tostring(t),"instance of class Lesson")
            T.eq(t:Name(),"Lesson")
            T.eq(t:Status(),"Lesson")
            t:SetMaxCount(2)
            base:GlobalDisable()
            t:Begin(1)
            base:GlobalEnable()
            t:Disable()
            t:Begin(2)
            T.eq(t._Count,0)
            t:Enable()
            t:Begin(3)
            t:Begin(4)
            T.eq(t.value,3)
            t:ForceBegin(5)
            t:Disable()
            t:Enable()
            t:Begin(6)
            T.eq(t.value,5)
            T.eq(t.IsActive,false)
        end)
        tutorial("parent shutdown interrupts children and releases deferred completion",function(base)
            local parent,other=base(),base()
            local child=base(parent)
            function child:OnSuppressed(v) self.reason=v end
            function child:OnInterrupt(by) self.by=by end
            local calls={}
            function other:OnUnsuppressed() table.insert(calls,"resume") end
            function other:OnComplete() table.insert(calls,"complete") end
            function other:OnShutdown() table.insert(calls,"stop") end
            parent:Suppresses({},other)
            T.eq(#parent._suppresses,1)
            other:Begin()
            parent:Begin()
            child:Begin()
            parent:SuppressChildren("pause")
            T.eq(child.reason,"pause")
            parent:UnsuppressChildren()
            T.eq(child.IsSuppressed,false)
            other:Complete()
            T.ok(other.IsSuppressedComplete and other.IsActive)
            parent:Complete()
            T.eq(child.by,parent)
            T.same(calls,{"resume","complete","stop"})
            T.ok(other.IsComplete and not other.IsActive)
        end)
        tutorial("exclusive starts, delayed callbacks and level changes",function(base)
            local a,b=base(),base()
            local frame=CreateFrame("Frame")
            frame:Show()
            base:MakeExclusive(a,b)
            a:DelayWhileFrameVisible(frame)
            function a:OnBegin(value) self.value=value end
            a:Begin(1)
            b:Begin()
            frame:Hide()
            T.eq(a.value,nil)
            frame:Show()
            a:Begin(2)
            T.ok(a.IsActive and not b.IsActive)
            T.eq(a.value,nil)
            frame:Hide()
            T.eq(a.value,2)
            local level=UnitLevel("player")
            a:SetMaxLevel(level)
            Dispatcher:OnEvent("PLAYER_LEVEL_UP",level+1)
            T.eq(a.IsActive,false)
            T.eq(Dispatcher.Events.PLAYER_LEVEL_UP,nil)
            a:SetMaxLevel(level-1)
            a:Begin()
            T.eq(a.IsActive,false)
            a:SetExclusiveClass("MAGE")
            T.eq(a.playerClass,select(2,UnitClass("player")))
        end)
        tutorial("completion during begin runs both shutdown paths",function(base)
            local t=base()
            local calls,logs={},{}
            H.stub(_G,"print",function(message) table.insert(logs,message) end)
            DebugTutorials(true)
            function t:OnBegin()
                self:Suppress()
                self.AllowCompleteWhileSuppressed=true
                self:Complete("done")
            end
            function t:OnComplete(value) table.insert(calls,value) end
            function t:OnShutdown() table.insert(calls,"stop") end
            function t:OnInterrupt() table.insert(calls,"interrupt") end
            t:Begin()
            T.eq(logs[1],"|cFF00FFFFTutorialBase|r - Begin ()")
            T.same(calls,{"done","stop","stop"})
            t:Interrupt()
            t:Interrupt(nil,true)
            T.same(calls,{"done","stop","stop","interrupt","stop"})
        end)
        tutorial("screen and pointer handles close on shutdown",function(base)
            local calls={}
            local function record(_,v) table.insert(calls,v); return v end
            H.stub(_G,"TutorialMainFrame_Frame",{ShowTutorial=record,HideTutorial=record})
            H.stub(TutorialPointerFrame,"Show",record)
            H.stub(TutorialPointerFrame,"Hide",record)
            local a=base()
            a:Begin()
            a:ShowScreenTutorial("title")
            T.eq(a:AddPointerTutorial("one"),"one")
            a:ShowPointerTutorial("two")
            a:HidePointerTutorial("two")
            a:Complete()
            T.same(calls,{"title","one","one","two","two","title","one","two"})
            T.eq(a._screenTutorial,nil)
            for key,frame in pairs({Walk="Walk",DoubleKey="DoubleKey",SingleKey="SingleKey",MouseKeyboard="KeyboardMouseFrame"}) do
                H.stub(_G,"Tutorial"..frame.."_Frame",{ShowTutorial=function() return key end,HideTutorial=function() end})
                a["Show"..key.."Tutorial"](a)
                T.eq(a._screenTutorial,key)
                a["Hide"..key.."Tutorial"](a)
                T.eq(a._screenTutorial,nil)
            end
        end)
        local function layoutCheck(name,fn)
            test("viewer layout: "..name,function()
                local source
                local st=utilityClient(function(_,env) source=env end)
                st.onUIFailure=function(path) error(path) end
                local function spec() return "A" end
                H.stub(CooldownViewerUtil,"GetCurrentClassAndSpecTag",spec)
                if source and source.CooldownViewerUtil~=CooldownViewerUtil then
                    H.stub(source.CooldownViewerUtil,"GetCurrentClassAndSpecTag",spec)
                end
                H.stub(C_EditMode,"IsValidLayoutName",function(name) return name~="!" end)
                local m=CreateFromMixins(CooldownViewerLayoutManagerMixin)
                local serializer={IsLoaded=function() return true end,WriteData=function(s) s.saved=true end}
                m:Init({},serializer)
                fn(m,Enum.CooldownLayoutStatus,Enum.CDMLayoutMode,serializer)
            end)
        end
        layoutCheck("IDs, spec history and capacity",function(m,s)
            T.ok(m:IsLoaded())
            T.ok(m:IsUsingDefaultLayout())
            local a,status=m:AddLayout("One","A",7)
            T.eq(status,s.Success)
            local b=m:AddLayout("One","B",7)
            T.eq(CooldownManagerLayout_GetID(b),8)
            T.eq(m:GetLayoutByName("One","B"),b)
            T.eq(m:SetActiveLayout(b),false)
            m:SetPreviouslyActiveLayoutByName("One","A")
            m:SwitchToBestLayoutForSpec()
            T.eq(m:GetActiveLayout(),a)
            T.eq(m:SetActiveLayoutByID(7),false)
            m:UseDefaultLayout()
            T.ok(m:IsPreviouslyActiveLayoutForSpecDefault("A"))
            T.eq(m:GetBestLayoutForSpec(),nil)
            m:SetShouldCheckAddLayoutStatus(true)
            T.eq(m:GetAddLayoutStatus("!"),s.InvalidLayoutName)
            T.eq(m:GetCooldownOrderChangeStatus(1,0,{3}),s.InvalidOrderChange)
            local copy=m:ImportLayout("Two",a)
            T.eq(copy.layoutID,9)
            T.eq(a.layoutName,"One")
            m:RenameLayout(9,"Three")
            T.eq(m:GetLayoutName(copy),"Three")
            m:AddLayout("Four","A")
            m:AddLayout("Five","A")
            T.ok(m:AreLayoutsFullyMaxed())
            local layout,blocked=m:AddLayout("Six","A")
            T.eq(layout,nil)
            T.eq(blocked,s.MaxLayoutsReached)
            T.eq(m:GetCooldownCategoryChangeStatus(),s.AttemptToModifyDefaultLayoutWouldCreateTooManyLayouts)
            m:SetActiveLayout(a)
            T.eq(m:GetCooldownOrderChangeStatus(1,1,{3}),s.Success)
            m:ResetCurrentToDefaults()
            T.eq(m:GetPreviouslyActiveLayoutIDForSpec("A"),nil)
            T.eq(m:GetLayoutCountOfType(Enum.CooldownLayoutType.Character),4)
        end)
        layoutCheck("copy on write, saves and restore points",function(m,s,mode,serializer)
            T.eq(m:GetActiveLayout(mode.AccessOnly),nil)
            local order={1,3}
            m:WriteCooldownOrderToActiveLayout(order,mode.AllowCreate)
            local a=m:GetActiveLayout()
            T.ok(CooldownManagerLayout_IsDefaultLayout(a))
            T.eq(CooldownManagerLayout_GetNameExplicit(a),nil)
            order[1]=2
            T.eq(CooldownManagerLayout_GetOrderedCooldownIDs(a)[1],1)
            m:WriteGroupBuffVisualAlertsToActiveLayout({3},mode.AccessOnly)
            m:WriteHiddenGroupBuffsToActiveLayout({4},mode.AccessOnly)
            T.eq(CooldownManagerLayout_GetGroupBuffVisualAlerts(a)[1],3)
            T.eq(CooldownManagerLayout_GetHiddenGroupBuffs(a)[1],4)
            local saved,verbose=m:SaveLayouts()
            T.ok(saved and verbose and serializer.saved)
            m:CreateRestorePoint()
            m:WriteCooldownOrderToLayout(a,{1,3})
            T.eq(m:HasActiveChanges(),false)
            m:WriteCooldownOrderToLayout(a,order)
            T.ok(m:CanUseRestorePoint())
            m:ResetToRestorePoint()
            T.same(m:GetActiveLayout().orderedCooldownIDs,{1,3})
            m:DestroyRestorePoint()
            T.eq(m:CanUseRestorePoint(),false)
        end)
        layoutCheck("read-only blocks, categories and alert identity",function(m,s,mode)
            local a=m:GetActiveLayout(mode.AllowCreate)
            local n,status=m:GetNumAlerts(1,mode.AccessOnly)
            T.eq(n,0)
            T.eq(status,s.Success)
            T.eq(a.cooldownInfo,nil)
            m:WriteCooldownCategoryToLayout(a,"4",{1})
            local info={cooldownID=1}
            m:DeserializeCooldownInfo(info)
            T.eq(info.category,4)
            local function alert(id)
                return CooldownViewerAlert_Create(Enum.CooldownViewerAlertType.Sound,Enum.CooldownViewerAlertEventType.Available,id)
            end
            local first=alert(1)
            m:WriteCooldownAlertsToLayout(a,{[1]={first}})
            T.eq(m:AddAlert(1,alert(1)),Enum.CooldownViewerAddAlertStatus.AlertAlreadyExists)
            T.eq(m:FindExactAlert(1,alert(1)),nil)
            m:UpdateAlert(1,first,alert(2))
            T.eq(m:FindExistingAlert(1,alert(2)),first)
            T.eq(m:AddAlert(1,alert(3)),s.Success)
            m:AddAlert(1,alert(4))
            T.eq(m:GetAddAlertStatus(1),s.TooManyAlerts)
            m:RemoveAlert(1,alert(2))
            T.eq(m:GetNumAlerts(1),2)
            m:RemoveAllAlerts(1)
            T.same(m:GetAlerts(1),{})
            m:RemoveCooldownInfoDataBlock(info)
            T.eq(m:GetCooldownInfoDataBlock(info),nil)
        end)
        layoutCheck("nested locks defer data events only",function(m)
            local pending,data=0,0
            H.stub(EventRegistry,"TriggerEvent",function(_,event,owner,value)
                if event=="CooldownViewerSettings.OnPendingChanges" then
                    T.eq(owner,m)
                    T.ok(value)
                    pending=pending+1
                elseif event=="CooldownViewerSettings.OnDataChanged" then
                    data=data+1
                    m:CheckDisableNotifications()
                    m:NotifyListeners()
                    m:EnableNotifications()
                end
            end)
            m:LockNotifications()
            m:LockNotifications()
            m:SetHasPendingChanges(true,false)
            m:SetHasPendingChanges(true,true)
            m:UnlockNotifications()
            T.eq(pending,1)
            T.eq(data,0)
            m:UnlockNotifications()
            T.eq(data,1)
            m:LockNotifications()
            m:UnlockNotifications(true)
            T.eq(data,2)
        end)
        layoutCheck("default categories remove overrides and stale cooldowns",function(m,s)
            local exists=true
            H.stub(C_CooldownViewer,"GetCooldownViewerCooldownInfo",function() if exists then return {} end end)
            function m.dataProvider:IsDefaultValue(id,key,value) return value==0 end
            local info={cooldownID=7}
            T.eq(m:WriteCooldownInfo_Category(info,"3"),s.Success)
            T.eq(m:GetCooldownInfoDataBlock(info).category,3)
            m:WriteCooldownInfo_Category(info,0)
            T.eq(info.category,0)
            T.eq(m:GetCooldownInfoDataBlock(info),nil)
            m:WriteCooldownInfo_KeyValue(info,"category",4)
            exists=false
            m:WriteCooldownInfo_Category(info,8)
            T.eq(m:GetCooldownInfoDataBlock(info),nil)
            T.eq(info.category,4)
        end)
        layoutCheck("serialization uses one ID and marks user input",function(m,_,_,serializer)
            local clipboard
            H.stub(_G,"CopyToClipboard",function(text) clipboard=text end)
            function serializer:SerializeLayouts(id) return "layout"..id end
            function serializer:DeserializeLayouts(text,user) return text,user end
            T.eq(m:CopyLayoutToClipboard(nil),false)
            T.ok(m:CopyLayoutToClipboard(m:AddLayout("A","A")))
            T.eq(clipboard,"layout1")
            T.eq(m:CreateLayoutsFromSerializedData(""),nil)
            local text,user=m:CreateLayoutsFromSerializedData(clipboard)
            T.eq(text,clipboard)
            T.eq(user,true)
        end)
        local function viewerCheck(name,fn)
            test("viewer controls: "..name,function()
                local st=utilityClient()
                st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
                fn()
            end)
        end
        viewerCheck("charges take priority over spells, then auras replace the timer",function()
            local c=CreateFromMixins(CooldownViewerEssentialItemMixin)
            local now=GetTime()
            c:ClearVisualDataSource()
            c.cachedSpellChargeInfo={cooldownStartTime=now+1,cooldownDuration=5,currentCharges=1,maxCharges=2,chargeModRate=2}
            c:CheckCacheCooldownValuesFromCharges(now)
            T.eq(c:HasVisualDataSource_Charges(),true)
            T.eq(c.chargeGainedAlertTimes[2],now+6)
            T.eq(c.cooldownShowSwipe,false)
            function c:GetSpellCooldownInfo() error("charges already visible") end
            c:CheckCacheCooldownValuesFromSpellCooldown(now)
            function c:RefreshTotemData() end
            function c:CanUseAuraForDisplay() return true end
            function c:CheckSetPandemicAlertTriggerTime(aura,t) self.endTime=aura.expirationTime end
            c.auraDataCached={expirationTime=now+9,duration=10,timeMod=1}
            c:CheckCacheCooldownValuesFromAura(now)
            T.eq(c.endTime,now+9)
            T.eq(c.cooldownStartTime,now-1)
            T.eq(c.cooldownUseAuraDisplayTime,true)
            T.eq(c.cooldownShowDrawEdge,false)
            c:ClearVisualDataSource()
            c.cachedSpellChargeInfo.currentCharges=0
            c:CheckCacheCooldownValuesFromCharges(now)
            T.eq(c:HasVisualDataSource_Charges(),false)
        end)
        viewerCheck("global recovery, suppressed categories and range events",function()
            local c=CreateFromMixins(CooldownViewerUtilityItemMixin)
            c.cooldownInfo={spellID=90}
            T.eq(c:ShouldDisplaySpellCooldown({activeCategory=1141}),false)
            local info={isOnGCD=true,startTime=4,duration=1,isEnabled=true}
            function c:GetSpellCooldownInfo() return info,90 end
            c:CheckCacheCooldownValuesFromSpellCooldown(4)
            T.eq(c.isOnActualCooldown,false)
            info.isOnGCD,info.duration=false,7
            c:CheckCacheCooldownValuesFromSpellCooldown(4)
            T.eq(c.allowOnCooldownAlert,true)
            T.eq(c.availableAlertTriggerTime,11)
            c.rangeCheckSpellID=90
            function c:RefreshIconColor() self.updated=true end
            c:OnSpellRangeCheckUpdateEvent(92,false,true)
            T.eq(c.updated,nil)
            c:OnSpellRangeCheckUpdateEvent(90,false,true)
            T.eq(c.spellOutOfRange,true)
            c:OnSpellRangeCheckUpdateEvent(90,false,false)
            T.eq(c.spellOutOfRange,false)
            T.eq(c:NeedSpellUseUpdate(92,90),true)
        end)
        viewerCheck("buff timers prefer totems and preserve permanent auras",function()
            local f=CreateFromMixins(CooldownViewerBuffIconItemMixin)
            f.auraDataCached={expirationTime=0,duration=0,timeMod=1,applications=2}
            T.eq(f:IsExpired(),false)
            T.eq(f:GetApplicationsText(),2)
            function f:GetTotemData() return {expirationTime=GetTime(),duration=8,modRate=2} end
            T.eq(f:IsExpired(),true)
            T.same({f:GetCooldownValues()},{GetTime(),8,2,false})
            f.GetTotemData,f.auraDataCached,f.editModeIndex=CooldownViewerBuffItemMixin.GetTotemData,nil,3
            T.same({f:GetCooldownValues()},{GetTime()+3,15,1,true})
            T.eq(f:GetApplicationsText(),"")
        end)
        viewerCheck("bar content and expiration update child regions",function()
            local f=Mixin(CreateFrame("Frame"),CooldownViewerBuffBarItemMixin)
            f.Icon,f.Bar=CreateFrame("Frame"),CreateFrame("StatusBar")
            f.Bar.Pip,f.Bar.Name,f.Bar.Duration=f.Bar:CreateTexture(),f.Bar:CreateFontString(),f.Bar:CreateFontString()
            f:SetBarContent(Enum.CooldownViewerBarContent.NameOnly)
            T.eq(f.Icon:IsShown(),false)
            f:SetBarContent(Enum.CooldownViewerBarContent.IconOnly)
            T.eq(f.Bar.Name:IsShown(),false)
            f:SetTimerShown(false)
            f.editModeIndex=2
            f:RefreshCooldownInfo()
            T.eq(f.Bar:GetValue(),6)
            T.eq(f.Bar.Pip:IsShown(),true)
            f.editModeIndex=nil
            f:SetTimerShown(true)
            f:RefreshCooldownInfo()
            T.eq(f.Bar.Duration:GetText(),"")
            T.eq(f.Bar.Pip:IsShown(),false)
        end)
        viewerCheck("tooltip prefers aura then spell and cancels pending loads",function()
            local f=CreateFromMixins(CooldownViewerItemMixin)
            local tip={}
            H.stub(_G,"GetAppropriateTooltip",function() return tip end)
            function tip:SetUnitAuraByAuraInstanceID(unit,id,flags) self.aura={unit,id,flags} end
            function tip:SetSpellByID(id,pet) self.spell={id,pet} end
            function f:UsesDynamicAppearance() return true end
            f.auraInstanceID,f.auraDataUnit=12,"target"
            f.cooldownInfo={spellID=42,linkedSpellIDs={}}
            T.eq(f:RefreshTooltipInternal(),tip)
            T.same(tip.aura,{"target",12,"INCLUDE_NAME_PLATE_ONLY"})
            f.auraInstanceID=nil
            f:RefreshTooltipInternal()
            T.same(tip.spell,{42,false})
            local spells,loaded=f:BuildEquipSlotSpellContainer()
            T.same(spells,{})
            T.eq(loaded,true)
            local pending={Cancel=function(self) self.done=true end}
            f.continuableSpellContainer=pending
            f:RequestSpellDataLoad({})
            T.eq(pending.done,true)
            T.eq(f.continuableSpellContainer,nil)
        end)
        viewerCheck("equipment skips global recovery and edit mode can replace item timers",function()
            local c=CreateFromMixins(CooldownViewerCooldownItemMixin)
            c.cooldownInfo={equipSlot=13}
            c:ClearVisualDataSource()
            T.eq(c:ShouldDisplaySpellCooldown({isOnGCD=true}),false)
            H.stub(_G,"GetInventoryItemCooldown",function(unit,slot)
                T.eq(unit,"player")
                T.eq(slot,13)
                return GetTime(),30,1,false
            end)
            c:CheckCacheCooldownValuesFromEquippedItem(GetTime())
            T.eq(c:HasVisualDataSource_Item(),true)
            T.eq(c.cooldownDesaturated,true)
            c.editModeIndex=4
            c:CheckCacheCooldownValuesFromEditMode()
            T.eq(c.cooldownPaused,true)
            T.eq(c.cooldownDuration,20)
            T.eq(c.cooldownStartTime,GetTime()-8)
            c:ClearVisualDataSource()
            c.editModeIndex,c.cooldownInfo=nil,nil
            function c:RefreshTotemData() end
            function c:CanUseAuraForDisplay() return false end
            c:CacheCooldownValues()
            T.eq(c.cooldownEnabled,false)
            T.eq(c.cooldownDuration,0)
            T.eq(c.cooldownPaused,false)
        end)
        viewerCheck("charge increases trigger alerts and overlay events filter spell IDs",function()
            local c=CreateFromMixins(CooldownViewerCooldownItemMixin)
            c.cooldownInfo={spellID=90}
            c.ChargeCount=CreateFrame("Frame")
            c.ChargeCount.Current=c.ChargeCount:CreateFontString(nil, nil, "GameFontNormal")
            local count=1
            function c:GetSpellChargeInfo() return {currentCharges=count,maxCharges=2} end
            c:RefreshSpellChargeInfo()
            T.eq(c.chargeGainedAlertTimes,nil)
            count=2
            c:RefreshSpellChargeInfo()
            T.eq(c.chargeGainedAlertTimes[2],GetTime())
            T.eq(tonumber(c.ChargeCount.Current:GetText()),2)
            local state={}
            function c:RefreshOverlayGlow(show) state[#state+1]=show end
            c:OnSpellActivationOverlayGlowShowEvent(89)
            T.eq(#state,0)
            c:OnSpellActivationOverlayGlowShowEvent(90)
            T.eq(state[1],true)
            c:OnSpellActivationOverlayGlowHideEvent(90)
            T.eq(state[2],false)
        end)
        local function coolCheck(name,fn)
            test("cool controls: "..name,function()
                local st=utilityClient()
                st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
                fn()
            end)
        end
        coolCheck("layout reuses equal counts and fills edit slots",function()
            local v=Mixin(CreateFrame("Frame"),CooldownViewerMixin)
            local active,items={},{}
            local ids={17}
            v.cooldownViewerCategory,v.iconLimit,v.iconPadding,v.iconScale=2,4,5,1.5
            v.orientationSetting,v.iconDirection=Enum.CooldownViewerOrientation.Horizontal,Enum.CooldownViewerIconDirection.Right
            v.isEditing=true
            function v:GetCooldownIDs() return ids end
            function v:GetLayoutChildren() return items end
            function v:Layout() self.laidOut=true end
            v.itemFramePool={
                EnumerateActive=function() return pairs(active) end,
                GetNumActive=function() return #items end,
                ReleaseAll=function() active,items={},{} end,
                Acquire=function()
                    local f=CreateFrame("Frame")
                    for _,key in ipairs({"ViewerFrame","TimerShown","TooltipsShown","HideWhenInactive","IsEditing","EditModeData","BarContent","BarWidth"}) do
                        f["Set"..key]=function(self,value) self[key]=value end
                    end
                    function f:SetCooldownID(id,force) self.id,self.force=id,force end
                    function f:ClearCooldownID() self.id=nil end
                    function f:ClearEditModeData() self.EditModeData=nil end
                    active[f],items[#items+1]=true,f
                    return f
                end,
            }
            v:OnCooldownDataChanged()
            T.eq(#items,2)
            T.ok(v.laidOut)
            T.eq(v:GetItemFrames(),items)
            T.eq(v.stride,4)
            T.eq(v.childXPadding,1)
            T.ok(v.layoutFramesGoingRight)
            local first=items[1]
            T.eq(first.ViewerFrame,v)
            T.eq(first:GetScale(),1.5)
            T.eq(first.id,17)
            T.eq(items[2].EditModeData,12)
            ids={21,22}
            v:OnCooldownDataChanged()
            T.eq(first.id,21)
            T.ok(first.force)
            v:SetTimerShown(false)
            v:SetTooltipsShown(true)
            v:SetHideWhenInactive(true)
            T.eq(first.TimerShown,false)
            T.ok(items[2].TooltipsShown and first.HideWhenInactive and v:GetHideWhenInactive())
            for _,m in ipairs({BuffIconCooldownViewerMixin,CooldownViewerBuffMixin,CooldownViewerCooldownMixin,
                EssentialCooldownViewerMixin,UtilityCooldownViewerMixin}) do
                m.SetBarContent(v,1)
                m.SetBarWidthScale(v,2)
                T.eq(v.barContent,nil)
                T.eq(v.barWidthScale,nil)
            end
            Mixin(v,BuffBarCooldownViewerMixin)
            v.baseBarWidth=220
            v:SetBarWidthScale(1.5)
            v:SetBarContent(3)
            v:OnAcquireItemFrame(first)
            T.eq(first.BarWidth,330)
            T.eq(items[2].BarContent,3)
            T.eq(v:GetAdditionalPaddingOffset(),-2)
            T.eq(v:GetStride({1,2,3}),3)
            T.eq(v:GetPandemicStateFrameTemplate(),"CooldownPandemicBarFXTemplate")
            first.Bar=CreateFrame("Frame")
            local fx=CreateFrame("Frame")
            v.pandemicIconPool={Acquire=function() return fx end,Release=function(_,frame) frame:Hide() end}
            T.eq(v:SetupPandemicStateFrameForItem(first),fx)
            T.eq(fx:GetFrameLevel(),first.Bar:GetFrameLevel()+1)
            v:HidePandemicStateFrame(fx)
            T.eq(fx:IsShown(),false)
        end)
        coolCheck("aura alert order, target and update subscriptions",function()
            local v=Mixin(CreateFrame("Frame"),EssentialCooldownViewerMixin)
            local f,log={},{}
            v.itemFramePool={EnumerateActive=function() return pairs({[f]=true}) end}
            v.itemFramesNeedingOnUpdateMap,v.itemFramesNeedingTargetUpdateMap,v.auraInstanceIDToItemFramesMap={},{},{}
            for _,name in ipairs({"TriggerAuraRemovedAlert","OnUnitAuraRemovedEvent","OnUnitAuraUpdatedEvent","OnUnitAuraAddedEvent",
                "TriggerAuraAppliedAlert","OnNewTarget","RefreshData","OnSpellUpdateCooldownEvent","OnUpdate"}) do
                f[name]=function() log[#log+1]=name end
            end
            v:RegisterAuraInstanceIDItemFrame(4,f)
            v:RegisterAuraInstanceIDItemFrame(4,f)
            v:OnEvent("UNIT_AURA","player",{removedAuraInstanceIDs={4},updatedAuraInstanceIDs={4},addedAuras={{auraInstanceID=4}}})
            v:UnregisterAuraInstanceIDItemFrame(4,f)
            T.eq(v.auraInstanceIDToItemFramesMap[4],nil)
            v:RegisterItemFrameForTargetUpdate(f)
            v:OnEvent("PLAYER_TARGET_CHANGED")
            v:OnEvent("PLAYER_TARGET_CHANGED")
            v:UnregisterItemFrameForTargetUpdate(f)
            v:OnEvent("SPELL_UPDATE_COOLDOWN",42)
            v:RegisterItemFrameForOnUpdate(f)
            v:GetScript("OnUpdate")(v,0.1)
            v:UnregisterItemFrameForOnUpdate(f)
            T.eq(v:GetScript("OnUpdate"),nil)
            T.same(log,{"TriggerAuraRemovedAlert","OnUnitAuraRemovedEvent","OnUnitAuraUpdatedEvent","OnUnitAuraAddedEvent",
                "TriggerAuraAppliedAlert","OnNewTarget","RefreshData","OnSpellUpdateCooldownEvent","OnUpdate"})
        end)
        coolCheck("editing and event lifetime",function()
            local v=Mixin(CreateFrame("Frame"),CooldownViewerCooldownMixin)
            v.Selection=CreateFrame("Frame",nil,v)
            local layouts,refreshes=0,0
            function v:RefreshLayout() layouts=layouts+1 end
            function v:RefreshData() refreshes=refreshes+1 end
            v:OnLoad()
            T.eq(v.iconLimit,1)
            v:Hide()
            refreshes=0
            v:SetIsEditing(true)
            v:SetIsEditing(true)
            T.ok(v:IsEditing() and v:IsShown())
            T.eq(refreshes,1)
            T.eq(layouts,1)
            v:OnShow()
            T.ok(v:IsEventRegistered("UNIT_AURA"))
            T.ok(v:IsEventRegistered("SPELL_RANGE_CHECK_UPDATE"))
            v:OnHide()
            T.eq(v:IsEventRegistered("UNIT_AURA"),false)
            T.eq(v:IsEventRegistered("SPELL_RANGE_CHECK_UPDATE"),false)
        end)
    end
    local function barCheck(name,fn)
        test("bar controls: "..client.." "..name,function()
            local st=utilityClient()
            st.onUIFailure=function(path,err) error(path.." "..tostring(err)) end
            fn()
        end)
    end
    barCheck("grid reasons, spacers, flyouts and dividers",function()
        local bar=Mixin(CreateFrame("Frame","CTTestBar"),ActionBarMixin)
        bar.numButtons,bar.commandNamePrefix,bar.isHorizontal=4,"CT",true
        bar.numRows,bar.showGridEventName,bar.hideGridEventName=1,"ACTIONBAR_SHOWGRID","ACTIONBAR_HIDEGRID"
        local function button(self)
            return self.index==1
        end
        local create=CreateFrame
        H.stub(_G,"CreateFrame",function(kind,...)
            local b=create(kind,...)
            if kind=="CheckButton" then
                b.HasAction=button
                function b:GetShowGrid() return self.grid end
                function b:SetShowGrid(show) self.grid=show end
            end
            return b
        end)
        function bar:UpdateGridLayout() self.laidOut=true end
        bar:ActionBar_OnLoad()
        T.ok(bar.laidOut)
        T.ok(bar:IsEventRegistered(bar.showGridEventName))
        local b=bar.actionButtons[2]
        T.eq(b.commandName,"CTBUTTON2")
        T.eq(b:GetParent(),b.container)
        T.eq(b:IsShown(),false)
        T.eq(#bar.shownButtonContainers,4)
        bar.noSpacers=true
        bar.actionButtons[3]:SetAttribute("statehidden",true)
        H.stub(_G,"GetCursorInfo",function() return "spell" end)
        H.stub(QuickKeybindFrame,"IsShown",function() return false end)
        if client=="forever" then
            H.stub(InputUtil,"IsGamepadUIEnabled",function() return true end)
            bar:ActionBar_OnEvent(bar.showGridEventName)
            T.eq(bar:GetShowAllButtons(),false)
            H.stub(InputUtil,"IsGamepadUIEnabled",function() return false end)
        end
        bar.UpdateDividers=MainActionBarMixin.UpdateDividers
        bar.enableDividers=true
        bar:ActionBar_OnEvent(bar.showGridEventName)
        T.eq(bar:GetFrameStrata(),"TOOLTIP")
        T.eq(#bar.shownButtonContainers,3)
        T.eq(bar.HorizontalDividersPool:GetNumActive(),1)
        bar:SetShowGrid(true,ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION)
        bar:ActionBar_OnEvent(bar.hideGridEventName)
        T.ok(bar:GetShowAllButtons())
        T.eq(bar:GetFrameStrata(),"MEDIUM")
        H.stub(QuickKeybindFrame,"IsShown",function() return true end)
        bar:SetShowGrid(false,ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION)
        T.ok(bar:GetShowAllButtons())
        H.stub(QuickKeybindFrame,"IsShown",function() return false end)
        bar:SetShowGrid(false,ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION)
        T.eq(bar:GetShowAllButtons(),false)
        T.eq(bar.HorizontalDividersPool:GetNumActive(),0)
        function bar:GetCenter() return 0,GetScreenHeight() end
        T.eq(bar:GetSpellFlyoutDirection(),"DOWN")
        bar.isHorizontal=false
        bar:UpdateSpellFlyoutDirection()
        T.eq(bar:GetSpellFlyoutDirection(),"RIGHT")
    end)
    barCheck("multi bar grids, arrow atlases and input mode",function()
        local bars={MultiBarBottomLeft,MultiBarBottomRight,MultiBarRight,MultiBarLeft,MultiBar5,MultiBar6,MultiBar7}
        for _,b in ipairs(bars) do H.stub(b,"SetShowGrid",function(self,show,reason) self.grid=show and reason end) end
        MultiActionBar_ShowAllGrids(2)
        for _,b in ipairs(bars) do T.eq(b.grid,2) end
        MultiActionBar_HideAllGrids(2)
        for _,b in ipairs(bars) do T.eq(b.grid,false) end
        local arrow=CreateFromMixins(MainActionBarSwappableButtonMixin)
        for _,state in ipairs({"Normal","Pushed","Disabled","Highlight"}) do
            arrow["Get"..state.."Texture"]=function() return {defaultAtlas=state,alternateAtlas=state.."Alt"} end
            arrow["Set"..state.."Atlas"]=function(self,a) self[state]=a end
        end
        arrow:SwapToAlternateAtlas()
        T.eq(arrow.Normal,"NormalAlt")
        arrow:SwapToDefaultAtlas()
        T.eq(arrow.Disabled,"Disabled")
        if client=="forever" then
            local hidden
            H.stub(MainActionBar,"UpdateEndCaps",function(_,hide) hidden=hide end)
            MainActionBar_InitializeGamepad()
            T.ok(hidden)
            T.eq(MicroMenu:IsShown(),false)
            MainActionBar_InitializeMKB()
            T.ok(BagsBar:IsShown())
            MainActionBar_UnInitializeMKB()
            T.eq(BagsBar:IsShown(),false)
        end
    end)
    barCheck("paging, attachment, scale and art",function()
        local bar=Mixin(CreateFrame("Frame",nil,UIParent),MainActionBarMixin)
        H.stub(_G,"MainActionBar",bar)
        local page=CreateFrame("Frame")
        bar.EndCaps,bar.ActionBarPageNumber,bar.BorderArt=CreateFrame("Frame"),page,CreateFrame("Frame")
        page.Text=page:CreateFontString(nil, nil, "GameFontNormal")
        bar:OnLoad()
        T.eq(bar.state,"player")
        T.eq(not not bar:IsEventRegistered("PLAYER_ENTERING_WORLD"),client=="forever")
        bar:SetYOffset(17)
        T.eq(bar:GetYOffset(),17)
        bar:SetPoint("TOP",UIParent,"TOP",5,6)
        bar:AttachToFrame(page)
        T.eq(bar:IsInDefaultPosition(),false)
        bar:DetachFromFrame(UIParent)
        T.eq(bar:GetParent(),page)
        bar:DetachFromFrame(page)
        T.eq(bar:GetPoint(),"TOP")
        bar:EditModeSetScale(2)
        T.eq(bar.BorderArt:GetScale(),2)
        T.eq(page:GetScale(),1)
        bar:EditModeSetScale(.5)
        T.eq(bar.EndCaps:GetScale(),.5)
        T.eq(bar:GetEndCapsFrameLevel(),bar.EndCaps:GetFrameLevel())
        local current=1
        H.stub(C_ActionBar,"GetActionBarPage",function() return current end)
        H.stub(C_ActionBar,"SetActionBarPage",function(n) current=n end)
        H.stub(QuickKeybindFrame,"IsShown",function() return false end)
        MainActionBarDownButtonMixin:OnClick()
        T.eq(current,6)
        bar:OnEvent("ACTIONBAR_PAGE_CHANGED")
        T.eq(page.Text:GetText(),6)
        MainActionBarUpButtonMixin:OnClick()
        T.eq(current,1)
        ActionBar_PageUp()
        T.eq(current,2)
        ActionBar_PageDown()
        T.eq(current,1)
        bar.EndCaps.LeftEndCap,bar.EndCaps.RightEndCap=CreateFrame("Frame"),CreateFrame("Frame")
        for _,cap in ipairs({bar.EndCaps.LeftEndCap,bar.EndCaps.RightEndCap}) do cap.Texture=cap:CreateTexture() end
        function bar:IsInDefaultPosition() return true end
        function bar:IsSystemSettingDefault() return true end
        function bar:GetSettingValue() return 1 end
        page.UpButton={SwapToDefaultAtlas=function(self) self.default=true end,SwapToAlternateAtlas=function(self) self.default=false end}
        page.DownButton=page.UpButton
        H.stub(_G,"UnitFactionGroup",function() return "Horde" end)
        H.stub(MicroMenu,"ResetMicroMenuPosition",function() end)
        bar:OnShow()
        T.eq(bar.EndCaps:IsShown(),client=="forever")
        if client=="era" then
            T.ok(page.UpButton.default)
            function bar:IsInDefaultPosition() return false end
            bar:OnEvent("NEUTRAL_FACTION_SELECT_RESULT")
            T.eq(page.UpButton.default,false)
        end
        bar:OnHide()
        T.eq(bar.EndCaps:IsShown(),false)
    end)
    barCheck("visibility separates external and combat state",function()
        local bar=Mixin(CreateFrame("Frame"),ActionBarMixin,EditModeActionBarMixin)
        H.stub(EditModeManagerFrame,"IsEditModeActive",function() return false end)
        H.stub(EditModeManagerFrame,"UpdateActionBarLayout",function(_,b) T.eq(b,bar) end)
        function bar:ActionBar_OnLoad() end
        function bar:OnSystemLoad() self:SetupVisibilityFunctionOverrides() end
        function bar:ShouldBreakSnappedFramesOnHide() return false end
        bar:EditModeActionBar_OnLoad()
        bar.visibility="InCombat"
        H.stub(_G,"UnitAffectingCombat",function() return false end)
        bar:EditModeActionBar_OnEvent("PLAYER_REGEN_ENABLED")
        T.ok(bar:IsShown())
        T.eq(bar:IsShownBase(),false)
        bar.showAllButtons=2
        bar:UpdateVisibility()
        T.ok(bar:IsShownBase())
        bar:SetShown(false)
        T.eq(bar:IsShown(),false)
        bar:SetShown(true)
        T.ok(bar:IsShownBase())
        function bar:IsInitialized() return true end
        T.ok(bar:ShouldUpdateGrid())
        T.ok(bar.gridInitialized)
    end)
    barCheck("possess slots and taxi cancellation",function()
        local bar=Mixin(CreateFrame("Frame"),PossessActionBarMixin)
        function bar:SetShowGrid(show,reason) self.grid=show and reason end
        bar:PossessActionBar_OnLoad()
        T.eq(bar.grid,ACTION_BUTTON_SHOW_GRID_REASON_CVAR)
        bar.actionButtons={}
        for i=1,2 do
            local b=Mixin(CreateFrame("CheckButton"),PossessButtonMixin)
            b:SetID(i)
            b.index,b.icon,b.cooldown=i,b:CreateTexture(),CreateFrame("Cooldown")
            b:OnLoad()
            bar.actionButtons[i]=b
        end
        local cancel=bar.actionButtons[2]
        function bar:UpdateShownButtons() self.updated=true end
        H.stub(_G,"GetPossessInfo",function(i) return 100+i,200+i,i==2 end)
        H.stub(_G,"UnitHasVehicleUI",function() return false end)
        H.stub(C_ActionBar,"IsPossessBarVisible",function() return true end)
        bar:Hide()
        bar:Update()
        T.ok(bar.updated and bar:IsShown())
        T.eq(cancel.icon:GetTexture(),102)
        T.eq(cancel.cooldown:IsShown(),false)
        T.ok(cancel:HasAction())
        if client=="forever" then T.eq(cancel:GetActionButtonInfo().id,202) end
        local landed
        H.stub(_G,"UnitOnTaxi",function() return true end)
        H.stub(_G,"TaxiRequestEarlyLanding",function() landed=true end)
        cancel:OnClick()
        T.ok(landed and cancel:GetChecked())
        T.eq(cancel:IsEnabled(),false)
        bar.BackgroundArtTextures={cancel.icon}
        bar:SetBackgroundArtShown(false)
        T.eq(cancel.icon:IsShown(),false)
    end)
    test("key controls: "..client.." press, overlap, release and mouse input",function()
        local st=utilityClient()
        st.onUIFailure=function(path) error(path) end
        T.eq(KeyCommand.RUN_ON_UP,true)
        local keys={}
        st.character.state().input={keys=keys}
        st.mods={shift=true,ctrl=true,alt=true,meta=true}
        T.eq(GetBindingFullInput("LeftButton"),"ALT-CTRL-SHIFT-META-BUTTON1")
        T.eq(GetBindingFullInput("Button31"),"ALT-CTRL-SHIFT-META-BUTTON31")
        st.mods={shift=true}
        SetBinding("SHIFT-BUTTON2","JUMP")
        T.eq(GetBindingFromInput("RightButton"),"JUMP")
        local count=0
        local up=KeyCommand_Create(function() count=count+1 end,KeyCommand.RUN_ON_UP,KeyCommand_CreateKey("SHIFT"))
        local down=KeyCommand_Create(function() count=count+10 end,KeyCommand.RUN_ON_DOWN,KeyCommand_CreateKey("SHIFT","K"))
        local function update() KeyCommand_Update({up,down}) end
        update()
        keys.K=true
        update()
        update()
        T.eq(count,10)
        T.eq(up:CanFireCommand(),false)
        st.mods.shift=false
        update()
        T.eq(count,10)
        keys.K=false
        st.mods.shift=true
        update()
        st.mods.shift=false
        update()
        T.eq(count,11)
        T.eq(pcall(down.SetCommand,down,"x"),false)
        T.eq(KeyCommand_Update({{Update=function() return true end}}),true)
    end)
    if H.uiSourceDir(client) then
        test("settings overrides source: raid highlight combinations "..client,function()
            local st=utilityClient()
            T.eq(st.installedFrom["CombatOverrides.CreateRaidSelfHighlightSetting"],"blizzard-ui")
            local cat=Settings.RegisterVerticalLayoutCategory("Combat Test")
            local setting=CombatOverrides.CreateRaidSelfHighlightSetting(cat)
            local icon=client=="era" and 2 or 4
            for value=icon*2-1,0,-1 do
                setting:SetValue(value)
                T.eq(setting:GetValue(),value)
                T.eq(GetCVarBool("findYourselfAnywhere"),value>0)
                T.eq(GetCVarBool("findYourselfModeIcon"),value>=icon)
                T.eq(GetCVarBool("findYourselfModeCircle"),value%2==1)
                if client=="forever" then T.eq(GetCVarBool("findYourselfModeOutline"),value%4>=2) end
            end
        end)
        test("settings overrides source: camera and nameplates "..client,function()
            local st=utilityClient()
            T.eq(st.installedFrom["ControlsOverrides.AdjustCameraSettings"],"blizzard-ui")
            T.eq(st.installedFrom["NameplatesOverrides.ShowHighlightImportantCastsOption"],"blizzard-ui")
            local cat,layout=Settings.RegisterVerticalLayoutCategory("Camera Test")
            ControlsOverrides.AdjustCameraSettings(cat)
            local rows=layout:GetInitializers()
            for i,key in ipairs({"cameraDistanceMaxZoomFactor","cameraTerrainTilt","cameraBobbing","cameraPivot"}) do
                T.eq(rows[i]:GetSetting():GetVariable(),key)
            end
            local zoom=rows[1]:GetOptions()
            T.same({zoom.minValue,zoom.maxValue,zoom.steps},{1,2,10})
            T.eq(NameplatesOverrides.ShowHighlightImportantCastsOption(),client=="forever")
            T.eq(NameplatesOverrides.ShowClassColorSetting(),true)
            if client=="era" then
                NameplatesOverrides.AdjustNameplateSettings(cat)
                T.eq(rows[5]:GetSetting():GetVariable(),"nameplateMaxDistance")
                local distance=rows[5]:GetOptions()
                T.same({distance.minValue,distance.maxValue,distance.steps},{20,41,21})
            else
                T.eq(NameplatesOverrides.ShowRealmOption(),false)
                T.eq(#NameplatesOverrides.GetNameplateStyleOptions(),4)
            end
        end)
        test("settings overrides source: colorblind options "..client,function()
            local st=utilityClient()
            local cat,layout=Settings.RegisterVerticalLayoutCategory("Color Test")
            T.eq(st.installedFrom["ColorblindOverrides.CreateSettings"],"blizzard-ui")
            ColorblindOverrides.CreateSettings(cat,layout)
            T.eq(layout:GetInitializers()[1]:GetFrameTemplate(),
                client=="era" and "ColorblindSelectorTemplate" or "ItemQualityColorOverrides")
            if client=="forever" then
                T.eq(st.installedFrom["ColorblindOverrides.ShouldShowItemQuality"],"blizzard-ui")
                T.eq(ColorblindOverrides.ShouldShowItemQuality(Enum.ItemQuality.Epic),true)
                T.eq(ColorblindOverrides.ShouldShowItemQuality(Enum.ItemQuality.Artifact),false)
                T.eq(ColorblindOverrides.ShouldShowItemQuality(Enum.ItemQuality.Heirloom),false)
            end
        end)
        if client=="forever" then
            test("settings overrides source: message filters forever",function()
                local st=utilityClient()
                local cat=Settings.RegisterVerticalLayoutCategory("Social Test")
                T.eq(st.installedFrom["SocialOverrides.CreateCensorMessagesSetting"],"blizzard-ui")
                SocialOverrides.CreateCensorMessagesSetting(cat)
                local setting=Settings.GetSetting("PROXY_CENSOR_MESSAGES")
                local flags=Enum.ExcludedCensorSources
                for i,mask in ipairs({0,flags.Friends,bit.bor(flags.Friends,flags.Guild),255}) do
                    setting:SetValue(i)
                    T.eq(tonumber(C_CVar.GetCVar("excludedCensorSources")),mask)
                    T.eq(setting:GetValue(),i)
                end
            end)
        end
    end
    test("key controls: "..client.." category gates and settings buttons",function()
        local env
        utilityClient(H.uiSourceDir(client) and function(_,e) env=e end)
        local n,proxies,items=0,{},{}
        KeybindingsOverrides.AddBindingCategories(function(_,proxy)
            n=n+1
            proxies[n]=proxy
        end)
        T.eq(n,client=="era" and 14 or 19)
        T.eq(proxies[4],"PROXY_SHOW_ACTIONBAR_2")
        KeybindingsOverrides.RunSettingsCallback(function()
            KeybindingsOverrides.CreateBindingButtonSettings({AddInitializer=function(_,i) table.insert(items,i) end})
        end)
        T.eq(#items,client=="era" and 1 or 2)
        if client=="forever" then
            T.eq(KeybindingsOverrides.HasHousingCategory(),false)
            T.eq(items[1],Settings.ClickCastInitializer)
            T.eq(items[2],Settings.QuickKeybindInitializer)
        else
            local loaded
            H.stub(env or _G,"UIParentLoadAddOn",function(name) loaded=name end)
            KeyBindingFrame_LoadUI()
            T.eq(loaded,"Blizzard_BindingUI")
        end
    end)
    test("key controls: "..client.." search, select, highlight and release pooled buttons",function()
        local st=utilityClient()
        st.onUIFailure=function(path) error(path) end
        st.character.set({bindings={list={{command="BONUSACTIONBUTTON1",key1="F1",key2="SPACE"}}}})
        local entry=CreateKeybindingEntryInitializer(1,true)
        T.eq(entry:GetBindingText(1,1),"F1")
        T.eq(entry:MatchesSearchTags({"SPAC"}),3)
        T.eq(entry:MatchesSearchTags({"ZZZZ"}),nil)
        local f=CreateFrame("EventFrame",nil,UIParent,"SettingsKeybindingSectionTemplate")
        local i=CreateKeybindingSectionInitializer("Test",{{1,"BONUSACTIONBUTTON1"}},nil,true)
        f.GetElementData=function() return i end
        if not f.bindingsPool then f:OnLoad() end
        f:Init(i)
        local row=f.Controls[1]
        T.eq(row.Button1:GetText(),"F1")
        row:OnShow()
        T.ok(row:IsEventRegistered("UPDATE_BINDINGS"))
        row:OnHide()
        T.eq(row:IsEventRegistered("UPDATE_BINDINGS"),false)
        row.Button2:Click("LeftButton")
        T.eq(row.initializer.selectedIndex,2)
        T.ok(row.Button2.SelectedHighlight:IsShown())
        EventRegistry:TriggerEvent("Settings.UpdateKeybinds")
        T.eq(row.initializer.selectedIndex,nil)
        T.eq(row.Button2.SelectedHighlight:IsShown(),false)
        row:OnEnter()
        T.ok(row.highlightFrame and row.highlightFrame==PetActionButton1)
        row:OnLeave()
        T.eq(row.highlightFrame,nil)
        row:OnHighlightBinding(true)
        T.ok(row.Highlight:IsShown())
        EventRegistry:TriggerEvent("Settings.ReparentBindingsToInputBlocker",UIParent)
        T.eq(row.Button1:GetParent(),UIParent)
        EventRegistry:TriggerEvent("Settings.UnparentBindingsToInputBlocker",UIParent)
        T.eq(row.Button1:GetParent(),row)
        row.Button1:Click("RightButton")
        T.eq(GetBindingAction("F1"),"")
        f:Release(i)
        EventRegistry:TriggerEvent("Settings.ReparentBindingsToInputBlocker",UIParent)
        T.eq(row.Button1:GetParent(),row)
    end)
    test("spell search controls: "..client.." sources, active and one-time filters",function()
        local env
        utilityClient(H.uiSourceDir(client) and function(_,e) env=e end).onUIFailure=function(path) error(path) end
        env=env or _G
        local s,f=SpellSearchUtil.SourceType,SpellSearchUtil.FilterType
        local row={slotIndex=4,spellBank=0,spellBookItemInfo={name="Mist",iconID=7,spellID=4,itemType=Enum.SpellBookItemType.Spell}}
        local slots=CreateAndInitFromMixin(SpellBookItemSearchSourceMixin,function() return {row} end)
        T.eq(slots:GetSourceType(),s.SpellBookItem)
        T.eq(slots:GetSourceDataEntry(4,1),nil)
        T.eq(slots:GetSourceDataEntry(4,0),row)
        local function rows() return {[2]="A"} end
        local traits=CreateAndInitFromMixin(TraitSearchSourceMixin,rows,tostring,tostring)
        T.eq(traits:GetSourceDataEntry(2),"A")
        T.eq(traits:GetEntryDefinitionInfo(3),"3")
        T.eq(traits:GetEntrySubTreeInfo(7),"7")
        T.eq(CreateAndInitFromMixin(PvPTalentsSearchSourceMixin,rows):GetSourceDataEntry(2),"A")
        T.eq(pcall(SpellSearchSourceMixin.Init,{}),false)
        local c=CreateAndInitFromMixin(SpellSearchControllerMixin,{[s.SpellBookItem]=slots})
        c:Init({})
        T.ok(c:IsInitialized())
        T.eq(c:GetSearchSourceByType(s.SpellBookItem),slots)
        T.ok(c:IsFilterEnabled(f.ActionBar))
        c:ActivateSearchFilter(f.Name,"Mist")
        T.eq(c:GetMatchTypeForSourceTypeEntry(s.SpellBookItem,4,0),SpellSearchUtil.MatchType.ExactMatch)
        H.stub(env,"AssistedCombatManager",{IsRotationSpell=function(_,id) return id==4 end})
        local filter=c.searchFilters[f.AssistedCombat]
        T.ok(filter:GetIsEnabled())
        T.eq(filter:DerivedGetMatchTypeForSpellBookItem(row).matchType,SpellSearchUtil.MatchType.AssistedCombat)
        local results=c:RunFilterOnce(f.AssistedCombat,nil)
        T.ok(results)
        T.eq(#results,1)
        T.eq(results[1].matchType,SpellSearchUtil.MatchType.AssistedCombat)
        T.eq(c:GetActiveSearchFilterType(),f.Name)
        T.eq(#c:GetActiveSearchResults(),1)
        row.spellBookItemInfo.name="Rain"
        c:UpdateActiveSearchResults()
        T.eq(#c:GetActiveSearchResults(),0)
        c:SetFilterDisabled(f.Name,true)
        T.eq(c:GetActiveSearchFilter(),nil)
        T.eq(c:RunFilterOnce(f.Name,nil,"Rain"),nil)
        c:SetFilterDisabled(f.Name,false)
        c:ActivateSearchFilter(f.Name,"Rain")
        c:SetFilterDisabled(f.Text,true,true)
        T.eq(c:GetActiveSearchResults(),nil)
        T.eq(SpellSearchActionBarFilterMixin:GetResultSorter(),rawget(_G,"ActionBarResultSorter"))
    end)
    test("spell search controls: "..client.." preview overflow, highlighting and submission",function()
        local env
        utilityClient(H.uiSourceDir(client) and function(_,e) env=e end).onUIFailure=function(path) error(path) end
        env=env or _G
        local parent=CreateFrame("Frame")
        local preview=Mixin(CreateFrame("Frame",nil,parent),SpellSearchPreviewContainerMixin)
        local box=Mixin(CreateFrame("EditBox",nil,parent),SpellSearchBoxMixin)
        local scroll={frames={}}
        function scroll:SetView(view) self.view=view end
        function scroll:GetView() return {GetExtent=function() return 20 end} end
        function scroll:HasDataProvider() return self.data~=nil end
        function scroll:SetDataProvider(data) self.data=data end
        function scroll:GetDataProviderSize() return self.data:GetSize() end
        function scroll:ForEachFrame(fn) for _,frame in ipairs(self.frames) do fn(frame) end end
        function scroll:Flush() self.data=nil end
        function scroll:Show() self.visible=true end
        function scroll:Hide() self.visible=false end
        preview.ScrollBox,preview.maximumEntries=scroll,2
        preview.OverflowCount=CreateFrame("Frame",nil,preview)
        preview.OverflowCount.Text=preview.OverflowCount:CreateFontString(nil, nil, "GameFontNormal")
        preview.OverflowCount:SetHeight(6)
        preview:OnLoad()
        H.stub(env,"TALENT_FRAME_SEARCH_PREVIEW_OVERFLOW_FORMAT","+%d")
        preview:SetPreviewResults({{name="A",icon=1,resultID=3,resultType=4},{name="B"},{name="C"}})
        T.eq(scroll:GetDataProviderSize(),2)
        T.eq(preview.OverflowCount.Text:GetText(),"+1")
        T.eq(preview:GetHeight(),26)
        local button=Mixin(CreateFrame("Button",nil,preview),SpellSearchPreviewResultMixin)
        button.Name,button.Icon,button.HighlightTexture=button:CreateFontString(nil, nil, "GameFontNormal"),button:CreateTexture(),button:CreateTexture()
        button:Init(scroll.data:Find(1))
        scroll.frames={button}
        T.eq(button:GetResultID(),3)
        T.eq(button:GetResultType(),4)
        T.eq(button.Name:GetText(),"A")
        function parent:GetSearchPreviewContainer() return preview end
        function parent:SetFullResultSearch(text) self.full=text end
        function parent:HidePreviewResultSearch() self.hidden=true end
        function parent:SetPreviewResultSearch(text) self.query=text end
        function parent:OnPreviewSearchResultClicked(info) self.selected=info end
        H.stub(env,"MIN_CHARACTER_SEARCH",3)
        box:SetSearchText("Mi")
        T.eq(box:EvaluateSearchText(),nil)
        box:SetSearchText("Mist")
        box:UpdatePreviewResults(box:EvaluateSearchText())
        T.eq(parent.query,"Mist")
        button:OnEnter()
        T.ok(button.HighlightTexture:IsShown())
        box:OnKeyDown("UP")
        T.eq(preview.highlightedIndex,2)
        box:OnKeyDown("DOWN")
        T.eq(preview.highlightedIndex,1)
        -- Selection returns false after the frame callback, so Enter also submits the text.
        box:OnEnterPressed()
        T.eq(parent.selected,button:GetResultInfo())
        T.eq(parent.full,"Mist")
        T.ok(parent.hidden)
        preview:AddSuggestedResult("Hidden",nil,function() return false end)
        preview:ClearResults()
        T.eq(preview:SelectHighlightedResult(),false)
        T.eq(preview:IsShown(),false)
        local suggestion=CreateFrame("Button",nil,preview)
        suggestion.Text,suggestion.HighlightTexture=suggestion:CreateFontString(nil, nil, "GameFontNormal"),suggestion:CreateTexture()
        suggestion:SetHeight(10)
        local pool=preview.suggestedResultButtonsPool
        function pool:Acquire() return suggestion end
        function pool:GetNumActive() return 1 end
        function pool:EnumerateActive() return next,{[suggestion]=true} end
        local selected
        preview:AddSuggestedResult("Show",function() selected=true end)
        preview:UpdateResultsDisplay()
        T.eq(suggestion.Text:GetText(),"Show")
        preview:OnSuggestedResultButtonEnter(suggestion)
        parent.full=nil
        box:OnEnterPressed()
        T.ok(selected)
        T.eq(parent.full,nil)
        if client=="forever" then
            local manager={}
            function manager:SuspendFrame() self.suspended=true end
            function manager:UnsuspendFrame() self.suspended=false end
            function manager:DismissOnUnfocus(frame) self.dismiss=frame end
            function manager:FrameShown(frame) self.active=frame end
            function manager:FrameHidden(frame) self.active=nil end
            function manager:GetActiveFrame() return self.active end
            H.stub(env,"InputUtil",{IsGamepadUIEnabled=function() return true end})
            H.stub(env,"GamepadMode",{FrameControlsManager=manager})
            H.stub(env,"SearchBoxTemplate_OnEditFocusLost",function() end)
            H.stub(env,"SearchBoxTemplate_OnEditFocusGained",function() end)
            function scroll:ScrollToBegin() self.first=true end
            preview:OnShow()
            T.ok(scroll.first)
            T.ok(preview:HasGamepadFocus())
            box:OnFocusLost()
            T.ok(manager.suspended)
            preview:OnHide()
            T.eq(manager.suspended,false)
            box:OnFocusGained()
            T.eq(manager.active,box)
            box:OnFocusLost()
            T.eq(manager.active,nil)
            local events={}
            H.stub(env,"EventRegistry",{TriggerEvent=function(_,name,frame) events[name]=frame end})
            box:FocusGamepad()
            box:UnfocusGamepad()
            preview:FocusGamepad()
            preview:UnfocusGamepad()
            T.eq(events["SpellSearchBox.FocusedGained"],box)
            T.eq(events["SpellSearchBox.FocusedLost"],box)
            T.eq(events["SpellSearchPreview.FocusedGained"],preview)
            T.eq(events["SpellSearchPreview.FocusedLost"],preview)
        end
    end)
    test("settings navigation: "..client.." category groups, selection and search",function()
        local source
        local st=utilityClient(function(_,env) source=env end)
        st.onUIFailure=function(path) error(path) end
        local box={}
        function box:SetDataProvider(provider) self.provider=provider end
        function box:HasDataProvider() return self.provider~=nil end
        function box:EnumerateDataProviderEntireRange() return self.provider:Enumerate() end
        function box:FindFrame(item) return item.frame end
        function box:ScrollToElementData(item) self.selected=item end
        function box:FindElementDataByPredicate(fn)
            for _,item in self.provider:Enumerate() do if fn(item) then return item end end
        end
        H.stub(ScrollUtil,"InitScrollBoxListWithScrollBar",function(_,_,view) box.view=view end)
        H.stub(ScrollUtil,"AddManagedScrollBarVisibilityBehavior",function() end)
        if source then H.stub(source,"ScrollUtil",ScrollUtil) end
        H.stub(ScrollUtil,"AddSelectionBehavior",function()
            return {RegisterCallback=function() end,SelectElementData=function(_,item) box.selected=item end}
        end)
        local list=Mixin({ScrollBox=box},SettingsCategoryListMixin)
        list:OnLoad()
        local game,addon=Settings.CreateCategory("Game"),Settings.CreateCategory("Zulu")
        local child=addon:CreateSubcategory("Child")
        list:AddCategory(game,"General")
        list:AddCategory(addon,nil,true)
        list:AddCategory(Settings.CreateCategory("Alpha"),nil,true)
        list:AddCategory(child,nil,true)
        T.eq(#list:GetAllCategories(),3)
        T.eq(list.elementList[1].data.label,"General")
        T.eq(list:GetCategory(child:GetID()),child)
        T.eq(list:GetCategory(-1),nil)
        T.raises(function() list:SetCategorySet(3) end)
        local header={Title=CreateFrame("Frame"):CreateFontString(nil, nil, "GameFontNormal"),DefaultsButton=CreateFrame("Button"),
            TutorialButton=CreateFrame("Button")}
        header.TutorialButton.Ring=CreateFrame("Frame")
        local rows=Mixin({Header=header,ScrollBox=box},SettingsListMixin)
        local p=Mixin({CategoryList=list,Container={SettingsList=rows},SearchBox=CreateFrame("EditBox"),
            OutputText=CreateFrame("Frame"):CreateFontString(),ApplyButton=CreateFrame("Button"),modified={},
            tabsGroup={SelectAtIndex=function(self,n) self.index=n end},categoryLayouts={}},SettingsPanelMixin)
        p.categoryLayouts[game],p.categoryLayouts[child]=CreateVerticalLayout(),CreateVerticalLayout()
        function p:Open() self.open=true end
        function p:DisplayLayout(layout) self.view=layout end
        function p:FocusContainer() self.focus=true end
        function p:UnfocusContainer() self.focus=nil end
        function box:ScrollToElementDataByPredicate(fn) self.match=fn({data={name="Item"}}) end
        p:SelectFirstCategory()
        T.eq(header.Title:GetText(),"Game")
        T.eq(p:OpenToCategory(-1),false)
        local clicked=0
        child:SetCategoryTutorialInfo("Help",function() clicked=clicked+1 end)
        T.ok(p:OpenToCategory(child:GetID(),"Item"))
        T.ok(box.match and p.open and child:IsExpanded() and addon:IsExpanded())
        T.eq(not not p.focus,client=="forever")
        T.eq(list:GetCurrentCategory(),child)
        T.eq(p.tabsGroup.index,2)
        T.eq(list.elementList[1].data.category:GetName(),"Alpha")
        local item=list:FindCategoryElementData(child)
        T.eq(item.data.indent,10)
        T.eq(box.selected,item)
        T.eq(item.frameTemplate,"SettingsCategoryListButtonTemplate")
        T.eq(item.data.categoryIndex,client=="forever" and 3 or nil)
        T.eq(header.Title:GetText(),"Child")
        p.activeCategoryTutorial=true
        p:SelectCategory(child)
        T.eq(clicked,0)
        p:SelectCategory(child,true)
        T.eq(clicked,1)
        p.activeCategoryTutorial=nil
        p:OnSearchTextChanged()
        local row={parentInitializer={}}
        function p:FindInitializersMatchingSearchText() return {row,row} end
        p.SearchBox:SetText("abc")
        p:OnSearchTextChanged()
        T.eq(#p.view:GetInitializers(),2)
        T.eq(p.view:GetInitializers()[1],row.parentInitializer)
        T.ok(not header.DefaultsButton:IsShown())
        p.SearchBox:SetText("")
        p:OnSearchTextChanged()
        T.ok(header.DefaultsButton:IsShown())
        T.eq(header.Title:GetText(),"Child")
    end)
    test("settings navigation: "..client.." category controls and discard",function()
        local source
        local st=utilityClient(function(_,env) source=env end)
        st.onUIFailure=function(path) error(path) end
        local function stub(key,value)
            H.stub(_G,key,value)
            if source then H.stub(source,key,value) end
        end
        local cat=Settings.CreateCategory("Menu")
        local frame=Mixin(CreateFrame("Button"),SettingsCategoryListButtonMixin)
        frame.Toggle=CreateFrame("Button")
        frame.Label=frame:CreateFontString()
        frame.Texture=frame:CreateTexture()
        function frame:GetElementData() return {data={category=cat}} end
        frame:OnLoad()
        frame.Toggle:Click()
        T.ok(cat:IsExpanded())
        frame.Toggle:Click()
        T.eq(cat:IsExpanded(),false)
        frame:SetSelected(true)
        T.eq(frame.Texture:GetAtlas(),"Options_List_Active")
        frame:SetSelected(false)
        T.ok(not frame.Texture:IsShown())
        frame.over=true
        frame:UpdateStateInternal(false)
        T.eq(frame.Texture:GetAtlas(),"Options_List_Hover")
        local h=Mixin({Label=frame.Label,Background=frame.Texture},SettingsCategoryListHeaderMixin)
        h:Init({data={label="Game",headerIndex=2}})
        T.eq(h.Label:GetText(),"Game")
        T.eq(h.Background:GetAtlas(),"Options_CategoryHeader_2")
        local clicked
        stub("SettingsPanel",{SelectCategory=function(_,c,force) clicked=force and c end})
        local link=Mixin({Title=frame.Label,MouseoverOverlay=frame.Texture},SettingsListSearchCategoryMixin)
        local data=Settings.CreateElementInitializer("SettingsListSearchCategoryTemplate",{category=cat})
        function link:GetElementData() return data end
        link:Init(data)
        T.eq(link.Title:GetText(),"Menu")
        link:OnLeave()
        T.ok(not link.MouseoverOverlay:IsShown())
        link:OnEnter()
        T.ok(link.MouseoverOverlay:IsShown())
        link:OnClick()
        T.eq(clicked,cat)
        local rows=Mixin({ScrollBox={InputBlocker=CreateFrame("Frame")}},SettingsListMixin)
        local p=Mixin({Container={SettingsList=rows},SearchBox=CreateFrame("EditBox"),InputBlocker=CreateFrame("Frame"),
            OutputText=frame.Label,ApplyButton=CreateFrame("Button"),modified={}},SettingsPanelMixin)
        stub("GetBindingName",function(action) return action end)
        stub("GetBindingText",function(key) return key end)
        stub("SETTINGS_BIND_KEY_TO_COMMAND_OR_CANCEL","%s %s")
        stub("PRIMARY_KEY_UNBOUND_ERROR","primary %s")
        stub("KEY_UNBOUND_ERROR","secondary %s")
        stub("KEY_BOUND","ok")
        stub("KEYBINDINGFRAME_MOUSEWHEEL_ERROR","failed")
        p:OnKeybindStartedListening("Jump")
        T.eq(p.OutputText:GetText(),"Jump ESCAPE")
        T.ok(p.InputBlocker:IsShown() and rows:GetInputBlocker():IsShown())
        p:OnKeybindUnbindFailed(nil,"Jump",1)
        T.eq(p.OutputText:GetText(),"primary Jump")
        p:OnKeybindUnbindFailed(nil,"Jump",2)
        T.eq(p.OutputText:GetText(),"secondary Jump")
        p:OnKeybindRebindFailed()
        T.eq(p.OutputText:GetText(),"failed")
        p:OnKeybindRebindSuccess()
        T.eq(p.OutputText:GetText(),"ok")
        p:OnKeybindStoppedListening()
        T.ok(not p.InputBlocker:IsShown() and not rows:GetInputBlocker():IsShown())
        local stopped
        stub("KeybindListener",{StopListening=function() stopped=true end})
        function p:TransitionBackOpeningPanel() self.closed=true end
        local flags=Settings.CommitFlag
        local function setting(flag,ignore)
            local s={[flag]=true,[flags.IgnoreApply]=ignore}
            function s:HasCommitFlag(f) return self[f] end
            function s:Revert() self.reverted=true; p.modified[self]=nil end
            p.modified[s]=true
            return s
        end
        local a,b,c=setting(flags.Revertable),setting(flags.Apply),setting(flags.Apply,true)
        p:ExitWithoutCommit()
        T.ok(a.reverted and b.reverted and not c.reverted)
        T.ok(stopped and p.closed and not next(p.modified))
        stub("C_Glue",{IsOnGlueScreen=function() return true end})
        stub("InputUtil",{IsGamepadUIEnabled=function() return false end})
        local modal
        stub("GlueParent_AddModalFrame",function(f) modal=f end)
        stub("GlueParent_RemoveModalFrame",function(f) if modal==f then modal=nil end end)
        stub("GlueParent_CloseSecondaryScreen",function() p.dismissed=true end)
        p.GameTab,p.AddOnsTab=CreateFrame("Button"),CreateFrame("Button")
        p.CategoryList={allCategories={},RefreshNewFeatures=function(l) l.refreshed=true end}
        p.NineSlice={Text=frame.Label}
        function p:SetFrameStrata(s) self.strata=s end
        function p:SelectFirstCategory(force) self.forced=force end
        function p:CallRefreshOnCanvases() self.refreshed=true end
        p:OnShow()
        T.ok(p.forced and p.refreshed and p.CategoryList.refreshed)
        T.ok(not p.GameTab:IsShown() and not p.AddOnsTab:IsShown())
        T.eq(modal,p)
        p:OnHide()
        T.ok(not modal and p.dismissed)
    end)
    local function audio(title,fn)
        test("audio alerts: "..client.." "..title,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=1}})
            st.onUIFailure=function(path) error(path) end
            st.capi.set({voice={combat={enabled=true},requests={}}})
            local m=Mixin(CreateFrame("Frame"),CombatAudioAlertManagerMixin)
            m:OnLoad()
            fn(m,st,function() return st.capi.get().voice.requests end)
        end)
    end
    audio("initialization, cast filters and specialization changes",function(m,st)
        T.ok(m:IsEventRegistered("PLAYER_ENTERING_WORLD"))
        T.eq(m:IsEventRegistered("PLAYER_LOGOUT"),client=="forever")
        SetCVar("CAATargetCastMode",1)
        m:OnEvent("PLAYER_ENTERING_WORLD")
        T.ok(m.initDone)
        T.ok(m:IsWatchingUnitCastState("target",Enum.CombatAudioAlertCastState.OnCastStart))
        T.ok(m:IsEventRegistered("UNIT_SPELLCAST_START"))
        C_CombatAudioAlert.SetSpecSetting(Enum.CombatAudioAlertSpecSetting.Resource1Percent,2)
        m:OnEvent("PLAYER_SPECIALIZATION_CHANGED")
        T.ok(m:IsEventRegistered("UNIT_POWER_UPDATE"))
        local id,token=UnitPowerType("player")
        T.eq(m.watchedPowerTokens[token],id)
        m.GetPlayerPowerPercent=function() return 63 end
        m:OnEvent("UNIT_POWER_UPDATE","player",token)
        T.eq(m.lastPlayerPowerAnnouncePercent[id],63)
        SetCVar("CAATargetCastMode",0)
        if st.uiSource then st.uiSource.env.CVarCallbackRegistry:OnEvent("CVAR_UPDATE","CAATargetCastMode","0") end
        m:RefreshEvents()
        T.eq(m:IsEventRegistered("UNIT_SPELLCAST_START"),false)
    end)
    audio("channel timing, target changes and targeting notifications",function(m,st,requests)
        local function stub(key,fn)
            H.stub(_G,key,fn)
            if st.uiSource then H.stub(st.uiSource.env,key,fn) end
        end
        m:RefreshThrottles(true)
        m.unitCastStartUnitsLookup={player=true}
        SetCVar("CAAPlayerCastMode",1)
        SetCVar("CAAPlayerCastMinTime",1)
        stub("UnitChannelInfo",function() return "Bolt",nil,nil,100,1100 end)
        m:OnEvent("UNIT_SPELLCAST_CHANNEL_START","player","id",10)
        T.eq(requests()[1].text,m:GetUnitFormattedCastString("player","Bolt"))
        stub("UnitExists",function() return true end)
        m.ShouldSayTargetHealthOnTargetUpdate=function() return true end
        m.IsSayTargetNameEnabled=function() return false end
        m.GetUnitHealthPercent=function() return 43 end
        m.GetCurrentHealthText=function() return "43" end
        m.GetUnitHealthInfo=function() return {text="43"} end
        m:OnEvent("PLAYER_TARGET_CHANGED")
        T.eq(requests()[2].text,"43")
        T.eq(m.lastUnitHealthAnnouncePercent.target,43)
        C_CombatAudioAlert.SetSpecSetting(Enum.CombatAudioAlertSpecSetting.SayIfTargeted,Enum.CombatAudioAlertSayIfTargetedType.Aggro)
        stub("UnitCanAttack",function() return true end)
        stub("UnitIsUnit",function() return true end)
        m:OnEvent("UNIT_TARGET","player")
        m:OnEvent("UNIT_TARGET","player")
        T.eq(#requests(),3)
        T.eq(requests()[3].text,CAA_AGGRO_TEXT)
    end)
    if client=="forever" then
        audio("sound preview waits for speech and uses category volume",function(m,st,requests)
            local params
            H.stub(C_Sound,"PlaySoundWithOptions",function(v) params=v end)
            C_CombatAudioAlert.SetCategoryVolume(Enum.CombatAudioAlertCategory.General,60)
            T.eq(CooldownViewerUtil.GetSoundTypeText(-1),nil)
            T.eq(CooldownViewerUtil.GetSoundTypeSoundKit(-1),nil)
            T.eq(m:CAAValueToCooldownViewerSound(105),5)
            m:PlayTTSCombatStateSound(5)
            T.eq(requests()[1].text,CDMSND_ANIMALS_GOAT)
            T.eq(m.queuedSounds[1],5)
            T.eq(params,nil)
            m:OnEvent("VOICE_CHAT_TTS_PLAYBACK_FINISHED",1)
            T.eq(m.queuedSounds[1],nil)
            T.same(params,{soundKitID=316715,uiSoundSubType="Voice",volumeOverride=.6})
        end)
    end
    audio("same percentage timers, reset and last queued health",function(m,st,requests)
        local t=Enum.CombatAudioAlertThrottle
        C_CombatAudioAlert.SetThrottle(t.PlayerHealthSamePercent,1)
        C_CombatAudioAlert.SetThrottle(t.PlayerHealth,1)
        m:RefreshThrottles(true)
        T.eq(m:GetUnitHeathSamePercentTextInfo("target").throttleType,t.TargetHealthSamePercent)
        T.ok(m:CheckShouldAnnouncePercent("player",80))
        T.eq(m:CheckShouldAnnouncePercent("player",80),false)
        st.advance(1.1)
        T.ok(m:CheckShouldAnnouncePercent("player",80))
        m:ResetLastHealthAnnouncePercent("player",70)
        T.eq(m:CheckShouldAnnouncePercent("player",70),false)
        m.unitHealthUnitsLookup={player=true}
        m.GetUnitHealthThreshold=function() return 10 end
        m.ShouldConsiderUnitHealth=function() return true end
        for _,hp in ipairs({65,52,41}) do
            m.GetUnitHealthPercent=function() return hp end
            m:OnEvent("UNIT_HEALTH","player")
        end
        T.eq(m.lastUnitHealthPercent.player,41)
        T.eq(#requests(),1)
        st.advance(1.1)
        T.eq(#requests(),2)
        T.eq(requests()[2].text,CombatAudioAlertUtil.GetUnitFormattedString("player",Enum.CombatAudioAlertType.Health,nil,50))
    end)
    audio("samples, combat, interrupts, debuffs and target death",function(m,st,requests)
        m:RefreshThrottles(true)
        m:PlaySample()
        T.eq(requests()[1].text,CAA_SAMPLE_TEXT)
        SetCVar("CAASayCombatStart",1)
        m:OnEvent("PLAYER_IN_COMBAT_CHANGED",true)
        T.eq(requests()[2].text,CAA_COMBAT_START_TEXT)
        SetCVar("CAAInterruptCastSuccess",1)
        for i=1,2 do m:OnEvent("UNIT_SPELLCAST_INTERRUPTED","target","id") end
        T.eq(m.lastInterruptedCast,"id")
        T.eq(#requests(),3)
        SetCVar("CAADebuffSelfAlert",1)
        m:OnEvent("UNIT_AURA","player",{addedAuras={{isHarmful=true,dispelName="Magic",canActivePlayerDispel=true}}})
        T.eq(requests()[4].text,CAA_DEBUFF_SELF_ALERT_FORMAT:format("Magic"))
        m.ShouldSayTargetHealthOnTargetUpdate=function() return true end
        m.GetCurrentHealthText=function() return "dead" end
        m.GetUnitHealthInfo=function() return {text="dead"} end
        m:OnEvent("PLAYER_TARGET_DIED")
        T.eq(requests()[5].text,"dead")
    end)
    do
        local source
        local function stub(key,value)
            H.stub(_G,key,value)
            if source then H.stub(source,key,value) end
        end
        local function check(title,fn)
            test("dropdown control gaps: "..client.." "..title,function()
                local st=utilityClient(function(_,env) source=env end)
                st.onUIFailure=function(path) error("dropdown failed: "..path) end
                DropDownList1:SetID(1)
                fn(DropDownList1,DropDownList1Button1)
            end)
        end
        check("row display and click callbacks",function(list,b)
            UIDropDownMenu_DisableButton(1,1)
            T.eq(b:IsEnabled(),false)
            UIDropDownMenu_EnableButton(1,1)
            T.ok(b:IsEnabled())
            UIDropDownMenu_SetButtonText(1,1,"Row","|cff123456")
            T.eq(b:GetText(),"|cff123456Row|r")
            DropDownList1Button1NormalText:SetText("Label")
            T.eq(UIDropDownMenuButton_GetName(b),"Label")
            local font
            H.stub(b,"SetDisabledFontObject",function(_,v) font=v end)
            UIDropDownMenu_SetButtonNotClickable(1,1)
            T.eq(font,GameFontHighlightSmallLeft)
            UIDropDownMenu_SetButtonClickable(1,1)
            T.eq(font,GameFontDisableSmallLeft)
            local checked=function(self) return self==b end
            local args
            b.keepShownOnClick,b.checked,b.noClickSound=true,checked,true
            b.arg1,b.arg2,b.func=1,2,function(...) args={...} end
            UIDropDownMenuButton_OnClick(b,"RightButton")
            T.eq(b.checked,checked)
            T.eq(UIDropDownMenuButton_GetChecked(b),false)
            T.ok(DropDownList1Button1UnCheck:IsShown())
            T.eq(args[1],b)
            T.eq(args[2],1)
            T.eq(args[3],2)
            T.eq(args[4],false)
            T.eq(args[5],client=="forever" and "RightButton" or nil)
            b.checked=false
            UIDropDownMenuButton_OnClick(b)
            T.ok(b.checked and UIDropDownMenuButton_GetChecked(b))
            list:Show()
            b.keepShownOnClick=false
            UIDropDownMenuButton_OnClick(b)
            T.eq(list:IsShown(),false)
        end)
        check("menu enabled state and text width",function()
            local f=CreateFrame("Frame","CTControlMenu",UIParent,"UIDropDownMenuTemplate")
            f.Text:SetWidth(84)
            UIDropDownMenu_SetButtonWidth(f,"TEXT")
            T.eq(f.Button:GetWidth(),84)
            T.eq(f.noResize,1)
            UIDropDownMenu_SetDropDownEnabled(f,false,"Locked")
            T.eq(UIDropDownMenu_IsEnabled(f),false)
            T.eq(f.Button:IsEnabled(),false)
            if client=="forever" then
                T.ok(f.Button:GetScript("OnEnter"))
                local width
                stub("UIDropDownMenu_SetWidth",function(_,w) width=w end)
                UIDropDownMenu_MatchTextWidth(f,100,100)
                T.eq(width,100)
            end
            UIDropDownMenu_SetDropDownEnabled(f,true)
            T.ok(f.Button:IsEnabled() and UIDropDownMenu_IsEnabled(f))
        end)
        check("size refresh and custom entries",function(list,b)
            local icon=DropDownList1Button1Icon
            UIDropDownMenu_SetIconImage(icon,42,{tSizeX=64})
            T.eq(icon:GetHeight(),16)
            b:Show()
            b.iconOnly,b.hasArrow,b.notCheckable,b.padding=true,true,true,3
            list.numButtons=1
            T.eq(UIDropDownMenu_GetMaxButtonWidth(list),47)
            b.iconOnly=false
            local text=DropDownList1Button1NormalText
            text:SetText("Row")
            text:SetWidth(24)
            b.classicChecks,b.icon=true,42
            T.eq(UIDropDownMenu_GetButtonWidth(b),client=="era" and 61 or 57)
            local entry=CreateFrame("Frame")
            entry.SetOwningButton=function(self,v) self.owner=v end
            entry.GetPreferredEntryWidth=function() return 125 end
            UIDropDownMenu_CheckAddCustomFrame(list,b,{customFrame=entry})
            T.eq(entry.owner,b)
            T.eq(list.customFrames[1],entry)
            b:Hide()
            icon.tFitDropDownSizeX,list.shouldRefresh=true,true
            UIDropDownMenu_OnUpdate(list,0)
            T.eq(list:GetWidth(),150)
            T.eq(icon:GetWidth(),120)
            T.eq(list.shouldRefresh,false)
            local hidden
            list.onHide=function(level) hidden=level end
            UIDropDownMenu_OnHide(list)
            T.eq(hidden,2)
            T.eq(list.customFrames,nil)
            T.eq(entry:IsShown(),false)
        end)
        check("hover and dismissal",function(list,b)
            list:Show()
            b.Icon,b.Highlight,b.NewFeature=DropDownList1Button1Icon,b:CreateTexture(),CreateFrame("Frame")
            b.mouseOverIcon,b.icon=11,12
            UIDropDownMenuButton_OnEnter(b)
            T.eq(b.Icon:GetTexture(),11)
            UIDropDownMenuButton_OnLeave(b)
            T.eq(b.Icon:GetTexture(),12)
            T.eq(b.Highlight:IsShown(),false)
            local overlay=CreateFrame("Button",nil,b)
            UIDropDownMenuButtonInvisibleButton_OnEnter(overlay)
            T.eq(list.isCounting,nil)
            UIDropDownMenuButtonInvisibleButton_OnLeave(overlay)
            if client=="era" then
                T.eq(list.showTimer,2)
                UIDropDownMenu_OnUpdate(list,3)
                T.ok(list:IsShown())
                UIDropDownMenu_OnUpdate(list,0)
            else
                T.eq(list.showTimer,nil)
                b.iconTooltipText="Info"
                H.stub(b.Icon,"IsMouseMotionFocus",function() return true end)
                T.ok(UIDropDownMenuButton_ShouldShowIconTooltip(b))
                UIDropDownMenuButtonIcon_OnEnter(b.Icon)
                T.ok(b.Highlight:IsShown())
                UIDropDownMenuButtonIcon_OnLeave(b.Icon)
                T.eq(b.Highlight:IsShown(),false)
                list.maxWidth=80
                UIDropDownMenu_OnShow(list)
                T.eq(b:GetWidth(),80)
                UIDropDownMenu_HandleGlobalMouseEvent("LeftButton","GLOBAL_MOUSE_DOWN")
            end
            T.eq(list:IsShown(),false)
        end)
        check("delegate, spacer, refresh order and color picker",function(list)
            local info,level,picked
            stub("UIDropDownMenu_AddButton",function(i,l) info,level=i,l end)
            UIDropDownMenu_AddSpace(2)
            T.ok(info.isTitle and info.isUninteractable and info.notCheckable)
            T.eq(level,2)
            local delegate=CreateFrame("Frame")
            delegate:SetAttribute("createframes-level",3)
            delegate:SetAttribute("createframes-index",8)
            stub("UIDropDownMenu_CreateFrames",function(l,i) level,info=l,i end)
            UIDropDownMenuDelegate_OnAttributeChanged(delegate,"createframes",true)
            T.eq(level,3)
            T.eq(info,8)
            local calls={}
            stub("UIDropDownMenu_Refresh",function(_,value,l) calls[#calls+1]={l,value} end)
            stub("UIDROPDOWNMENU_MENU_LEVEL",2)
            DropDownList2:Show()
            UIDropDownMenu_RefreshAll(list,true)
            T.same(calls,{{2},{1,true}})
            HideDropDownMenu(2)
            T.eq(DropDownList2:IsShown(),false)
            H.stub(ColorPickerFrame,"SetupColorPickerAndShow",function(_,button) picked=button end)
            UIDropDownMenuButton_OpenColorPicker(nil,list)
            T.eq(picked,list)
        end)
    end
    do
        local source
        local function stub(key,fn)
            H.stub(_G,key,fn)
            if source then H.stub(source,key,fn) end
        end
        local function check(name,fn)
            test("chat dock gaps: "..client.." "..name,function()
                local st=utilityClient(function(_,env) source=env end)
                st.onUIFailure=function(path) error("chat dock failed: "..path) end
                fn()
            end)
        end
        check("tab width, insertion and scroll alignment",function()
            local dock=CreateFrame("Frame")
            local scroll=CreateFrame("ScrollFrame",nil,dock)
            local over=CreateFrame("Button",nil,dock)
            dock.scrollFrame,dock.overflowButton,dock.insertHighlight=scroll,over,CreateFrame("Frame")
            over.width=20
            over:Hide()
            scroll:SetWidth(150)
            local size,overflow,width=FCFDock_CalculateTabSize(dock,2)
            T.eq(size,client=="era" and 75 or 62.5)
            T.eq(overflow,false)
            T.eq(width,client=="forever" and 125 or nil)
            T.eq(FCFDock_CalculateTabSize(dock,1),90)
            scroll:SetWidth(120)
            scroll.dynTabSize,scroll.numDynFrames,scroll.selectedDynIndex=60,4,4
            local x=0
            scroll.GetHorizontalScroll=function() return x end
            scroll.SetHorizontalScroll=function(_,v) x=v end
            stub("FCFDockOverflowButton_UpdatePulseState",function(b) return b==over end)
            T.eq(FCFDock_ScrollToSelectedTab(dock),true)
            scroll:GetScript("OnUpdate")(scroll,.05)
            T.eq(x,60)
            scroll:GetScript("OnUpdate")(scroll,.1)
            T.eq(x,120)
            scroll:GetScript("OnUpdate")(scroll,.1)
            T.eq(scroll:GetScript("OnUpdate"),nil)
            dock.primary=ChatFrame1
            dock.DOCKED_CHAT_FRAMES={ChatFrame1,ChatFrame2,ChatFrame3,ChatFrame4,ChatFrame5}
            ChatFrame1.isStaticDocked=true
            for i=2,5 do
                local t=_G["ChatFrame"..i.."Tab"]
                _G["ChatFrame"..i].isStaticDocked=false
                t.GetLeft,t.GetRight=function() return i*60 end,function() return i*60+60 end
            end
            T.eq(FCFDock_GetInsertIndex(dock,ChatFrame2,280,0),5)
            FCFDock_PlaceInsertHighlight(dock,ChatFrame2,280,0)
            T.eq(select(2,dock.insertHighlight:GetPoint()),ChatFrame4Tab)
            FCFDock_HideInsertHighlight(dock)
            T.eq(dock.insertHighlight:IsShown(),false)
            FCFDock_OnPrimarySizeChanged(dock)
            T.eq(dock.leftTab,3)
            stub("FCFDock_UpdateTabs",function(d) return d==dock end)
            dock:GetScript("OnUpdate")(dock)
            T.eq(dock.leftTab,nil)
            T.eq(dock:GetScript("OnUpdate"),nil)
        end)
        check("dock membership, selection and redocking",function()
            local dock=CreateFrame("Frame")
            dock.DOCKED_CHAT_FRAMES={}
            dock.overflowButton={list=CreateFrame("Frame")}
            dock.insertHighlight=CreateFrame("Frame")
            stub("FCFDock_UpdateTabs",function(d) d.isDirty=false end)
            stub("FCFTab_UpdateColors",function() end)
            stub("PanelTemplates_TabResize",function() end)
            for _,f in ipairs({ChatFrame1,ChatFrame2,ChatFrame4}) do
                f.isDocked=nil
                f.buttonFrame=CreateFrame("Frame")
                f.minimizeButton=CreateFrame("Button")
                f.buttonFrame.minimizeButton=f.minimizeButton
                f.HasGamepadFocus=function() return false end
            end
            FCFDock_SetPrimary(dock,ChatFrame1)
            T.eq(dock.selected,ChatFrame1)
            FCFDock_AddChatFrame(dock,ChatFrame2)
            FCFDock_AddChatFrame(dock,ChatFrame4,2)
            FCFDock_AddChatFrame(dock,ChatFrame4)
            T.eq(#FCFDock_GetChatFrames(dock),3)
            T.eq(FCFDock_GetChatFrames(dock)[2],ChatFrame4)
            T.eq(FCFDock_GetNewTabAnchor(dock),ChatFrame2Tab)
            T.ok(FCFDock_HasDockedChatFrame(dock,ChatFrame4))
            T.eq(ChatFrame4.minimizeButton:IsShown(),false)
            dock.selected=ChatFrame4
            FCFDock_RemoveChatFrame(dock,ChatFrame4)
            T.eq(dock.selected,ChatFrame1)
            T.eq(ChatFrame4.isDocked,nil)
            T.eq(ChatFrame4.minimizeButton:IsShown(),true)
            ChatFrame2:ClearAllPoints()
            FCFDock_ForceReanchoring(dock)
            T.eq(select(2,ChatFrame2:GetPoint()),ChatFrame1)
        end)
        check("visibility, resize and interaction",function()
            local f=ChatFrame4
            f.isDocked,f.isLocked=false,false
            f.ScrollBar,f.ResizeButton,f.ScrollToBottomButton=CreateFrame("Frame"),CreateFrame("Button"),CreateFrame("Button")
            FCF_HideOnFadeFinished(f)
            T.eq(FCF_IsValidChatFrame(f),nil)
            FCF_CheckShowChatFrame(f)
            T.eq(FCF_IsValidChatFrame(f),1)
            stub("FCF_GetCurrentChatFrame",function() return f end)
            FCF_ToggleLock()
            T.eq(f.isLocked,true)
            FCF_ToggleLock()
            FCF_SetExpandedUninteractable(f,true)
            T.eq(f.ResizeButton:IsShown(),false)
            FCF_ToggleUninteractable()
            T.eq(f.ResizeButton:IsShown(),true)
            T.eq(f.ScrollBar:GetPoint(2),client=="era" and "BOTTOM" or "BOTTOMLEFT")
            f.ScrollToBottomButton:Hide()
            FCF_UpdateScrollbarAnchors(f)
            T.eq(select(2,f.ScrollBar:GetPoint(2)),f.ResizeButton)
            f.buttonFrame=CreateFrame("Frame")
            f.GetLeft,f.GetRight=function() return 5 end,function() return 100 end
            f.buttonSide=nil
            T.eq(FCF_UpdateButtonSide(f),1)
            T.eq(f.buttonSide,"left")
            T.eq(FCF_UpdateButtonSide(f),nil)
            FCF_SetTabPosition(f,7)
            T.eq(select(4,ChatFrame4Tab:GetPoint()),9)
        end)
        check("color preview, opacity and cancellation",function()
            local f=ChatFrame4
            stub("FCF_GetCurrentChatFrame",function() return f end)
            stub("FCF_GetCurrentChatFrameID",function() return 4 end)
            stub("CHAT_FRAME_TEXTURES",{"Background"})
            H.stub(ColorPickerFrame,"GetColorRGB",function() return 1,.5,0 end)
            H.stub(ColorPickerFrame,"GetColorAlpha",function() return .25 end)
            FCF_SetChatWindowBackGroundColor()
            FCF_SetChatWindowOpacity()
            T.eq(f.oldAlpha,client=="era" and .75 or .25)
            T.eq(ChatFrame4Background:GetVertexColor(),1)
            FCF_CancelWindowColorSettings({r=0,g=0,b=1,a=.75})
            T.eq(ChatFrame4Background:GetVertexColor(),0)
            T.eq(ChatFrame4Background:GetAlpha(),client=="era" and 64/255 or 191/255)
        end)
        check("saved positions and dock order",function()
            local f=ChatFrame4
            stub("GetChatWindowSavedDimensions",function() return 304,150 end)
            stub("GetChatWindowSavedPosition",function() return "TOPLEFT",.25,-.5 end)
            FCF_RestorePositionAndDimensions(f)
            T.eq(f:GetWidth(),304)
            T.eq(f:GetHeight(),150)
            T.eq(select(4,f:GetPoint()),GetScreenWidth()*.25)
            T.eq(select(5,f:GetPoint()),GetScreenHeight()*-.5)
            ChatFrame4Tab:SetWidth(40)
            ChatFrame2Tab:SetWidth(80)
            T.eq(FCF_TabCompare(f,ChatFrame2),true)
            local slots={}
            stub("SetChatWindowDocked",function(id,slot) slots[id]=slot end)
            GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES={ChatFrame1,f,ChatFrame2}
            FCF_SaveDock()
            T.eq(slots[4],2)
            T.eq(slots[2],3)
            stub("FCF_GetCurrentChatFrame",function() return f end)
            f.isLocked=false
            stub("FCF_SetLocked",function(frame,v) frame.isLocked=v end)
            FCF_ToggleLockOnDockedFrame()
            T.eq(f.isLocked,true)
            T.eq(ChatFrame2.isLocked,true)
        end)
        check("copy preserves docked lock state",function()
            local f=ChatFrame4
            local font
            stub("FCF_GetChatWindowInfo",function() return "Test",17,0,.5,1,.6,true,false,nil,true end)
            stub("CHAT_FRAME_TEXTURES",{"Background"})
            stub("FCF_SetChatWindowFontSize",function(_,frame,size) if frame==f then font=size end end)
            f.isDocked,f.isLocked=1,true
            f.ResizeButton=CreateFrame("Button")
            f.ScrollBar=nil
            FCF_CopyChatSettings(f,ChatFrame1)
            T.eq(f.isLocked,true)
            T.eq(f.oldAlpha,.6)
            T.eq(font,17)
            T.eq(f.isUninteractable,true)
            f.isDocked=nil
            FCF_CopyChatSettings(f,ChatFrame1)
            T.eq(f.isLocked,false)
        end)
        check("popup and message routing",function()
            local key,id
            stub("StaticPopup_Show",function(k,_,_,data) key,id=k,data end)
            stub("FCF_GetCurrentChatFrameID",function() return 4 end)
            FCF_RenameChatWindow_Popup()
            T.eq(key,"NAME_CHAT")
            T.eq(id,4)
            FCF_NewChatWindow()
            T.eq(id,nil)
            FCF_ResetAllWindows()
            T.eq(key,"RESET_CHAT")
            FCF_RedockAllWindows()
            T.eq(key,"CONFIRM_REDOCK_CHAT")
            local filter
            stub("ChatHistory_GetAllAccessIDsByChanSender",function(v) return {v,42} end)
            FCF_RemoveAllMessagesFromChanSender({RemoveMessagesByPredicate=function(_,fn) filter=fn end},17)
            T.eq(filter("",0,0,0,0,17,12),false)
            T.eq(filter("",0,0,0,0,12,42),true)
        end)
    end
    test("guild registrar: " .. client .. " quote, purchase, and close", function()
        local st = utilityClient()
        local types = Enum.PlayerInteractionType
        local closeRegistrar = client == "era" and ClosePetitionRegistrar or CloseGuildRegistrar
        local manager = C_PlayerInteractionManager
        st.character.set({ money = 1500, bags = { [0] = { size = 1, slots = { 6948 } } },
            interaction = { type = types.Registrar, guildCharterCost = 1100 } })
        T.eq(GetGuildCharterCost(), 1100)
        BuyGuildCharter("Order")
        T.eq(GetMoney(), 1500)
        st.character.set({ bags = { [0] = { size = 1 } }, money = 1000 })
        BuyGuildCharter("Order")
        T.eq(C_Container.GetContainerItemID(0, 1), nil)
        T.eq(GetMoney(), 1000)
        st.character.set({ money = 1500 })
        BuyGuildCharter("   ")
        T.eq(GetMoney(), 1500)
        if H.uiSourceDir(client) then
            ShowUIPanel(GuildRegistrarFrame)
            T.ok(GuildRegistrarFrame:IsShown())
            GuildRegistrar_ShowPurchaseFrame()
            T.eq(GuildRegistrarMoneyFrame.staticMoney, 1100)
            GuildRegistrarFrameEditBox:SetText("Order")
            GuildRegistrar_PurchaseCharter(true)
            T.eq(GuildRegistrarFrame:IsShown(), false)
        else
            BuyGuildCharter("Order")
        end
        T.eq(GetMoney(), 400)
        T.eq(C_Container.GetContainerItemID(0, 1), 5863)
        T.eq(st.character.state().bags[0].slots[1].guildCharterName, "Order")
        st.character.set({ money = 1500, bags = { [0] = { size = 2, slots = { 5863 } } },
            interaction = { type = types.Registrar, guildCharterCost = 1100 } })
        BuyGuildCharter("Another Order")
        T.eq(GetMoney(), 1500)
        T.eq(C_Container.GetContainerItemID(0, 2), nil)
        local hides = 0
        st.fireEvent = function(event, ...)
            if event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and ... == types.Registrar then
                hides = hides + 1
            end
        end
        closeRegistrar()
        closeRegistrar()
        T.eq(hides, 1)
        T.eq(manager.IsInteractingWithNpcOfType(types.Registrar), false)
        T.eq(GetGuildCharterCost(), 0)
        st.character.set({ interaction = { type = types.GuildBanker } })
        closeRegistrar()
        T.eq(manager.IsInteractingWithNpcOfType(types.GuildBanker), true)
    end)
    test("tabard creation: " .. client .. " price, save events, and close", function()
        local st = utilityClient()
        local kinds = Enum.PlayerInteractionType
        local guild = kinds.GuildTabardVendor
        local model = CreateFrame("TabardModel")
        local function set(canSave, pending)
            return st.character.set({ interaction = { type = guild, tabardCost = 100000,
                tabardCanSave = canSave, tabardSavePending = pending } })
        end
        T.eq(GetTabardCreationCost(), 0)
        T.eq(model:CanSaveTabardNow(), false)
        T.same(set(false), { { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", guild, n = 2 } })
        T.eq(GetTabardCreationCost(), 100000)
        T.eq(model:IsGuildTabard(), true)
        T.eq(TabardModel:IsGuildTabard(), true)
        T.same(set(true), { { "TABARD_CANSAVE_CHANGED", n = 1 } })
        T.eq(model:CanSaveTabardNow(), true)
        T.eq(TabardModel:CanSaveTabardNow(), true)
        T.same(set(true), {})
        local events = {}
        st.fireEvent = function(event, ...)
            events[#events + 1] = { event, ... }
        end
        model:Save()
        model:Save()
        T.same(events, { { "TABARD_SAVE_PENDING" } })
        T.eq(model:CanSaveTabardNow(), false)
        T.same(set(true), { { "TABARD_CANSAVE_CHANGED", n = 1 } })
        T.same(set(true, true), { { "TABARD_SAVE_PENDING", n = 1 } })
        CloseTabardCreation()
        CloseTabardCreation()
        T.same(events, { { "TABARD_SAVE_PENDING" }, { "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", guild } })
        T.eq(GetTabardCreationCost(), 0)
        T.eq(C_PlayerInteractionManager.IsInteractingWithNpcOfType(guild), false)
        st.character.set({ interaction = { type = kinds.Registrar } })
        CloseTabardCreation()
        T.eq(C_PlayerInteractionManager.IsInteractingWithNpcOfType(kinds.Registrar), true)
        st.character.set({ interaction = { type = kinds.PersonalTabardVendor, tabardCanSave = true } })
        T.eq(model:IsGuildTabard(), false)
        T.eq(model:CanSaveTabardNow(), true)
        CloseTabardCreation()
        T.eq(C_PlayerInteractionManager.IsInteractingWithNpcOfType(kinds.PersonalTabardVendor), false)
    end)
    if client=="era" then
        local label="guild status gaps: "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("guild status failed: "..path) end
            H.clock(st)
            C_CVar.SetCVar("useClassicGuildUI","1")
            st.character.set({guild={name="Example",motd="Welcome",rankIndex=0,
                ranks={"Leader","Officer","Recruit"},members={
                    {name="Scout",guid="S",rankIndex=2,rank="Recruit",level=30,class="MAGE",zone="Duskwood",online=true,status=1,note="Hello"},
                    {name="Ranger",guid="R",rankIndex=1,rank="Officer",level=40,class="HUNTER",online=true,status=2},
                    {name="Sage",guid="T",rankIndex=2,level=55,class="PRIEST",online=false,lastOnline={0,0,2,6}},
                }}})
            return st.character.state().guild
        end
        test(label.."switching an open Friends pane shows the guild roster",function()
            start()
            ToggleFriendsFrame(FRIEND_TAB_FRIENDS)
            T.ok(FriendsFrame:IsShown())
            ToggleGuildFrame()
            T.eq(FriendsFrame.selectedTab,FRIEND_TAB_GUILD)
            T.ok(GuildFrame:IsShown())
            T.eq(GuildFrameButton1Name:GetText(),"Scout")
            ToggleFriendsFrame(FRIEND_TAB_FRIENDS)
            T.eq(GuildFrame:IsShown(),false)
            T.ok(FriendsListFrame:IsShown())
            ToggleGuildFrame()
            T.ok(GuildFrame:IsShown())
            ToggleGuildFrame()
            T.eq(FriendsFrame:IsShown(),false)
        end)
        test(label.."guild control save refreshes the roster and bottom rank count",function()
            local guild=start()
            SetGuildRosterShowOffline(true)
            local popup=GuildControlPopupFrame
            popup:Show()
            GuildControlPopupFrameDropdownButton_ClickedRank(2)
            GuildControlPopupFrameEditBox:SetFocus() -- enables Accept (FriendsFrame.xml OnEditFocusGained)
            GuildControlPopupFrameEditBox:SetText("Deputy")
            GuildControlPopupAcceptButton:Click()
            T.eq(GuildControlGetRankName(2),"Deputy")
            T.eq(FriendsFrame.playersInBotRank,2)
            T.eq(FriendsFrame.selectedTab,FRIEND_TAB_GUILD)
            T.ok(FriendsFrame:IsShown())
            T.eq(GuildFrameNotesText:GetText(),guild.motd)
            T.eq(GuildFrameButton1Name:GetText(),"Scout")
            T.eq(GuildFrameButton1Zone:GetText(),"Duskwood")
            T.eq(GuildFrameButton4:IsShown(),false)
            T.eq(GuildControlPopupAcceptButton:IsEnabled(),false)
        end)
        test(label.."toggle views, show offline and update recycled rows",function()
            local guild=start()
            SetGuildRosterShowOffline(false)
            GuildStatus_Update()
            T.eq(FriendsFrame.playersInBotRank,1)
            T.eq(GuildFrameButton3Name:GetText(),nil)
            T.eq(GuildFrameButton3:IsShown(),false)
            GuildFrameGuildListToggleButton:Click()
            T.eq(GuildPlayerStatusFrame:IsShown(),false)
            T.ok(GuildStatusFrame:IsShown())
            T.eq(GuildFrameGuildStatusButton1Online:GetText(),CHAT_FLAG_AFK)
            T.eq(GuildFrameGuildStatusButton2Online:GetText(),CHAT_FLAG_DND)
            T.eq(GuildFrameGuildStatusButton1Note:GetWidth(),85)
            SetGuildRosterShowOffline(true)
            GuildStatus_Update()
            T.eq(GuildFrameGuildStatusButton3Online:GetText(),format(GetText("LASTONLINE_DAYS",nil,2),2))
            guild.members[3].lastOnline={1,2,3,4}
            T.eq(GuildFrame_GetLastOnline(3),format(GetText("LASTONLINE_YEARS",nil,1),1))
            for i=4,15 do guild.members[i]={name="Member"..i,rankIndex=1,online=true} end
            GuildStatus_Update()
            T.eq(GuildFrameGuildStatusButton1Note:GetWidth(),70)
            T.ok(GuildListScrollFrame:IsShown())
            GuildListScrollFrame:GetScript("OnVerticalScroll")(GuildListScrollFrame,FRIENDS_FRAME_GUILD_HEIGHT*2)
            T.eq(GuildFrameGuildStatusButton1.guildIndex,3)
            T.eq(GuildFrameGuildStatusButton1Name:GetText(),"Sage")
        end)
        test(label.."member selection gates note editing and promotion",function()
            local guild=start()
            GuildStatus_Update()
            GuildFrameButton1:Click()
            T.eq(GetGuildRosterSelection(),1)
            T.eq(GuildFrame.selectedName,"Scout")
            T.ok(GuildMemberDetailFrame:IsShown())
            T.eq(PersonalNoteText:GetText(),"Hello")
            T.eq(GuildMemberDetailFrame:GetHeight(),GUILD_DETAIL_OFFICER_HEIGHT)
            T.ok(GuildFramePromoteButton:IsEnabled())
            T.eq(GuildFrameDemoteButton:IsEnabled(),false)
            T.eq(GuildMemberNoteBackground:GetStaticPopupDialog(),"SET_GUILDPLAYERNOTE")
            T.eq(GuildMemberOfficerNoteBackground:GetStaticPopupDialog(),"SET_GUILDOFFICERNOTE")
            guild.rankIndex=1
            guild.canViewOfficerNote=false
            GuildStatus_Update()
            T.eq(GuildMemberDetailFrame:GetHeight(),GUILD_DETAIL_NORM_HEIGHT)
            T.eq(GuildMemberOfficerNoteBackground:IsShown(),false)
            T.eq(GuildFramePromoteButton:IsShown(),false)
            T.eq(GuildMemberRemoveButton:IsEnabled(),false)
            GuildFrameButton1:Click()
            T.eq(GetGuildRosterSelection(),0)
            T.eq(GuildMemberDetailFrame:IsShown(),false)
        end)
        test(label.."guild tab visibility and popup exclusivity",function()
            start()
            GuildStatus_Update()
            T.eq(FriendsFrame_UpdateGuildTabVisibility(),true)
            C_CVar.SetCVar("useClassicGuildUI","0")
            T.eq(FriendsFrame_UpdateGuildTabVisibility(),false)
            T.eq(PanelTemplates_GetSelectedTab(FriendsFrame),FRIEND_TAB_FRIENDS)
            GuildFramePopup_Show(GuildInfoFrame)
            T.eq(GuildInfoFrame:IsShown(),true)
            GuildFramePopup_Show(GuildMemberDetailFrame)
            T.eq(GuildInfoFrame:IsShown(),false)
            T.ok(GuildMemberDetailFrame:IsShown())
            GuildFramePopup_HideAll()
            T.eq(GuildMemberDetailFrame:IsShown(),false)
        end)
        test(label.."event log ignores partial lines and keeps newest first",function()
            local guild=start()
            guild.events={{type="join",player1="Early",year=0,month=0,day=1,hour=1},
                {type="remove",player1="Latest",year=0,month=0,day=0,hour=3}}
            local width=1000
            H.stub(GuildEventMessage,"GetFieldSize",function() return width end)
            GuildEventLog_Update()
            local text=GuildEventMessage:GetText()
            local last=text:find("Latest",1,true)
            local first=text:find("Early",1,true)
            T.ok(last and first and last<first)
            width=#text-1
            GuildEventLog_Update()
            T.ok(GuildEventMessage:GetText():find("Latest",1,true))
            T.ok(not GuildEventMessage:GetText():find("Early",1,true))
        end)
    end
    do
        local label="guild news gaps: "..client.." "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("guild news failed: "..path) end
            local state=st.character.state()
            state.guild={motd="Raid Friday",infoText="Welcome",rankIndex=2,canEditMOTD=true}
            return state.guild
        end
        test(label.."guild details refresh permissions and challenge rows",function()
            local guild=start()
            local info=CreateFrame("Frame",nil,UIParent,"CommunitiesGuildInfoFrameTemplate")
            info.MOTDScrollFrame.MOTD=info:CreateFontString(nil, nil, "GameFontNormal")
            local child=CreateFrame("Frame",nil,info.DetailsFrame)
            child.Details=child:CreateFontString(nil, nil, "GameFontNormal")
            info.DetailsFrame:SetScrollChild(child)
            T.eq(info.EditMOTDButton:GetFontString(), info.EditMOTDButton.Text)
            T.eq(info.EditDetailsButton:GetFontString(), info.EditDetailsButton.Text)
            CommunitiesGuildInfoFrame_OnLoad(info)
            T.ok(info:IsEventRegistered("GUILD_MOTD"))
            CommunitiesGuildInfoFrame_OnShow(info)
            T.ok(info.EditMOTDButton:IsShown())
            T.eq(info.EditDetailsButton:IsShown(),false)
            T.eq(info.MOTDScrollFrame.MOTD:GetText(),"Raid Friday")
            T.eq(child.Details:GetText(),"Welcome")
            CommunitiesGuildInfoFrame_OnEvent(info,"GUILD_MOTD","New")
            T.eq(info.MOTDScrollFrame.MOTD:GetText(),"New")
            guild.canEditGuildInfo=true
            CommunitiesGuildInfoFrame_OnEvent(info,"GUILD_RANKS_UPDATE")
            T.ok(info.EditDetailsButton:IsShown())
            guild.challenges={{id=1,current=2,max=2},{id=2,current=1,max=5},
                {id=3,current=1,max=6},{id=4,current=1,max=7}}
            CommunitiesGuildInfoFrame_OnEvent(info,"GUILD_CHALLENGE_UPDATED")
            T.eq(info.Challenges[1].count:IsShown(),false)
            T.eq(info.Challenges[1].check:IsShown(),true)
            T.eq(info.Challenges[2].orderIndex,client=="era" and 2 or 4)
            T.eq(info.Challenges[2].count:GetText(),GUILD_CHALLENGE_PROGRESS_FORMAT:format(1,client=="era" and 5 or 7))
            guild.challenges={}
            CommunitiesGuildInfoFrame_UpdateChallenges(info)
            T.eq(info.BG:IsShown(),false)
            T.eq(info.Header1Label:GetText(),GUILD_MOTD_LABEL)
        end)
        test(label.."message then seven calendar events then filtered news",function()
            local guild=start()
            guild.news={{newsType=1},{newsType=2},{newsType=2}}
            guild.newsFilters={[1]=false}
            local f=CreateFrame("Frame",nil,UIParent,"CommunitiesGuildNewsFrameTemplate")
            local provider
            H.stub(C_Calendar,"GetNumGuildEvents",function() return 9 end)
            function f.ScrollBox:SetDataProvider(data,retain)
                provider=data
                T.eq(retain,ScrollBoxConstants.RetainScrollPosition)
            end
            CommunitiesGuildNewsFrame_OnShow(f)
            T.ok(f:IsEventRegistered("CALENDAR_UPDATE_GUILD_EVENTS"))
            CommunitiesGuildNewsFrame_OnEvent(f,"GUILD_NEWS_UPDATE")
            T.eq(provider:GetSize(),10)
            T.same(provider:Find(1),{motd="Raid Friday"})
            T.same(provider:Find(8),{event=true,index=7})
            T.same(provider:Find(9),{news=true,index=1})
            T.eq(f.ScrollBox:GetHeight(),306)
            guild.canReplaceMaster=true
            guild.motd=""
            CommunitiesGuildNews_Update(f)
            T.eq(provider:GetSize(),9)
            T.eq(f.ScrollBox:GetHeight(),290)
            T.ok(f.GMImpeachButton:IsShown())
            CommunitiesGuildNewsFrame_OnHide(f)
            T.eq(f:IsEventRegistered("GUILD_NEWS_UPDATE"),false)
        end)
        test(label.."filters honor feature availability and persist checkbox state",function()
            local guild=start()
            guild.newsFilters={[1]=false,[2]=true}
            local f=CreateFrame("Frame")
            f:SetHeight(230)
            f.GuildNewsFilterButtons={}
            for i,key in ipairs({"GuildAchievement","Achievement","DungeonEncounter","EpicItemLooted"}) do
                local b=CreateFrame("CheckButton",nil,f)
                b:SetID(i)
                b:SetHeight(24)
                b.Text=b:CreateFontString(nil, nil, "GameFontNormal")
                f[key],f.GuildNewsFilterButtons[i]=b,b
            end
            H.stub(C_AchievementInfo,"AreGuildAchievementsEnabled",function() return false end)
            H.stub(_G,"CanShowAchievementUI",function() return true end)
            CommunitiesGuildNewsFiltersFrame_OnLoad(f)
            T.eq(f.Achievement.Text:GetText(),GUILD_NEWS_FILTER2)
            CommunitiesGuildNewsFiltersFrame_OnShow(f)
            T.eq(f.GuildAchievement:IsShown(),false)
            T.eq(f.Achievement:GetChecked(),true)
            T.eq(f.DungeonEncounter:IsShown(),false)
            T.eq(f:GetHeight(),client=="era" and 230 or 110)
            f.Achievement:SetChecked(false)
            CommunitiesGuildNewsFilter_OnClick(f.Achievement)
            T.eq(guild.newsFilters[2],false)
            guild.encounterNewsEnabled=true
            CommunitiesGuildNewsFiltersFrame_HideInvalidFilters(f)
            T.eq(f.DungeonEncounter:IsShown(),client=="forever")
        end)
        test(label.."encounter hover and recycled event row",function()
            start()
            local f=CreateFrame("Frame")
            f.BossModel=CreateFrame("PlayerModel",nil,f)
            f.BossModel.BossName=f:CreateFontString(nil, nil, "GameFontNormal")
            f.BossModel.TextFrame={BossLocationText=f:CreateFontString(nil, nil, "GameFontNormal")}
            local parent=CreateFrame("Frame",nil,CreateFrame("Frame",nil,f))
            local b=CreateFrame("Button",nil,parent,"CommunitiesGuildNewsButtonTemplate")
            b.newsType=NEWS_DUNGEON_ENCOUNTER
            b.newsInfo={data={1,100},whatText="Encounter"}
            CommunitiesGuildNewsButton_OnEnter(b)
            T.eq(f.BossModel.BossName:GetText(),"Encounter")
            T.eq(b.activeButton,b)
            CommunitiesGuildNewsButton_OnLeave(b)
            T.eq(f.BossModel:IsShown(),false)
            T.eq(b.activeButton,nil)
            local today=date("*t")
            H.stub(C_Calendar,"GetGuildEventInfo",function()
                return {monthDay=today.day,month=today.month,weekday=today.wday,hour=10,minute=15,title="Gather",texture=100}
            end)
            b:Init({event=true,index=3})
            T.eq(b.newsInfo,nil)
            T.eq(b.index,3)
            T.eq(b.newsType,NEWS_GUILD_EVENT)
            T.ok(b.isEvent)
            T.ok(b.text:GetText():find("Gather",1,true))
        end)
        test(label.."log entries newest first with missing names",function()
            local guild=start()
            guild.events={{type="join",player1="First",year=0,month=0,day=1,hour=0},
                {type="remove",player1="Last",year=0,month=0,day=0,hour=2}}
            local f=CreateFrame("Frame")
            local html=CreateFrame("SimpleHTML")
            f.Container={ScrollFrame={Child={HTMLFrame=html}}}
            CommunitiesGuildLogFrame_OnLoad(f)
            T.ok(f:IsEventRegistered("GUILD_EVENT_LOG_UPDATE"))
            CommunitiesGuildLogFrame_Update(f)
            local text=html:GetTextData()[1].text
            local a=text:find(GUILDEVENT_TYPE_REMOVE:format("Last",UNKNOWN),1,true)
            local b=text:find(GUILDEVENT_TYPE_JOIN:format("First"),1,true)
            T.ok(a and b and a<b)
        end)
        test(label.."stock guild tab drives the news list and clears registrations",function()
            local guild=start()
            guild.news={}
            local f=CommunitiesFrame
            f:Show()
            f:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO)
            local details=f.GuildDetailsFrame
            T.eq(details.Info.MOTDScrollFrame.MOTD:GetTextData()[1].text,"Raid Friday")
            T.ok(details.News:IsEventRegistered("GUILD_NEWS_UPDATE"))
            details.News:GetScript("OnEvent")(details.News,"GUILD_NEWS_UPDATE")
            T.eq(details.News.ScrollBox:GetDataProvider():GetSize(),1)
            local row=details.News.ScrollBox:FindFrameByPredicate(function(_,data) return data.motd~=nil end)
            T.ok(row and row:GetScript("OnClick") and row:GetScript("OnEnter"))
            T.eq(row.newsType,NEWS_MOTD)
            T.eq(#CommunitiesGuildNewsFiltersFrame.GuildNewsFilterButtons,7)
            details.News.SetFiltersButton:Click()
            T.ok(CommunitiesGuildNewsFiltersFrame:IsShown())
            f.GuildLogButton:Click()
            T.eq(CommunitiesGuildNewsFiltersFrame:IsShown(),false)
            T.ok(CommunitiesGuildLogFrame:IsShown())
            f:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER)
            T.eq(details.News:IsEventRegistered("GUILD_NEWS_UPDATE"),false)
            f:Hide()
        end)
    end
    do
        local label="club language gaps: "..client.." "
        test(label.."locale queries separate active text, pending text and OS locales",function()
            local st=utilityClient()
            st.capi.set({locale={active="deDE",os="enGB",available={
                {localeId=1,localeName="deDE"},{localeId=2,localeName="frFR",restricted=true},
                {localeId=3,localeName="enUS"},
            }}})
            SetCVar("textLocale","enUS")
            T.eq(GetLocale(),"deDE")
            T.eq(GetCVar("textLocale"),"enUS")
            T.eq(GetOSLocale(),"enGB")
            T.same({GetAvailableLocales()},{"deDE","enUS"})
            T.same({GetAvailableLocales(true)},{"deDE","frFR","enUS"})
            if client=="forever" then T.eq(C_Intl.GetCurrentLocale(),"de_DE") end
            T.eq(IsEuropeanNumbers(),true)
            T.eq(BreakUpLargeNumbers(12.5),"12,5")
            T.eq(BreakUpLargeNumbers(1234),client=="era" and "1234" or "1.234")
            T.raises(function() SetEuropeanNumbers("false") end,"requires a boolean")
            T.eq(IsEuropeanNumbers(),true)
            SetEuropeanNumbers(false)
            T.eq(IsEuropeanNumbers(),false)
            T.eq(BreakUpLargeNumbers(12.5),"12.5")
            SetEuropeanNumbers(true)
            T.eq(IsEuropeanNumbers(),true)
            st.capi.set({locale=false})
            T.eq(GetLocale(),"enUS")
            T.eq(GetOSLocale(),"enUS")
            T.eq(IsEuropeanNumbers(),false)
        end)
        test(label.."realm and alternative chat language follow character state",function()
            local st=utilityClient()
            local notices=0
            local player={realmID=31,nativeRealmID=12,selectedRealmName="Far Away",
                languages={{name="Orcish",id=1},{name="Taur-ahe",id=3}},
                defaultLanguageID=1,alternativeDefaultLanguageID=3}
            local function set(value)
                for _, event in ipairs(st.character.set({player=value})) do
                    if event[1]=="ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED" then
                        T.eq(event.n,1)
                        notices=notices+1
                    end
                end
            end
            set(player)
            T.eq(GetRealmID(),31)
            T.eq(GetNativeRealmID(),12)
            T.eq(SelectedRealmName(),"Far Away")
            T.eq(GetAlternativeDefaultLanguage(),"Taur-ahe")
            set(player)
            T.eq(notices,1)
            set({})
            T.eq(notices,2)
            T.eq(GetAlternativeDefaultLanguage(),nil)
            T.eq(GetNativeRealmID(),GetRealmID())
            T.eq(SelectedRealmName(),GetRealmName())
        end)
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("club language failed: "..path) end
            local first={localeName="enUS",localeId=11}
            local second={localeName="deDE",localeId=22}
            local third={localeName="frFR",localeId=33}
            st.capi.set({locale={available={first,second,{localeName="frFR",localeId=33,restricted=true}}}})
            SetCVar("textLocale","deDE")
            return st.character.state(),first,second,third
        end
        test(label.."locale rows are detached and malformed entries preserve the previous list",function()
            local st=utilityClient()
            T.same(GetAvailableLocaleInfo(),{})
            st.capi.set({locale={available={{localeName="itIT",localeId=9}}}})
            GetAvailableLocaleInfo()[1].localeName="changed"
            T.raises(function() st.capi.set({locale={available={{localeId=2}}}}) end,"locale.available")
            T.eq(GetAvailableLocaleInfo(true)[1].localeName,"itIT")
            st.capi.set({locale=false})
            T.same(GetAvailableLocaleInfo(),{})
        end)
        test(label.."locale fallback and atlas names",function()
            local _,first,second=start()
            T.same(CommunitiesGetCurrentLocale(),second)
            SetCVar("textLocale","frFR")
            T.same(CommunitiesGetCurrentLocale(),first)
            H.stub(_G,"GetAvailableLocaleInfo",function() return {} end)
            T.eq(CommunitiesGetCurrentLocale(),nil)
            T.eq(LocaleUtil.GetLanguageAtlas("frFR"),"Lang-Regions-frFR")
            T.eq(LocaleUtil.GetLanguageRestartAtlas("deDE"),"lang-alert-deDE")
            if client=="forever" then
                T.eq(LocaleUtil.GetLocaleDisplayName("xxYY"),"XXYY")
                H.stub(_G,"LFG_LIST_LANGUAGE_XXYY","Fallback")
                T.eq(LocaleUtil.GetLocaleDisplayName("xxYY"),"Fallback")
                H.stub(_G,"LOCALE_DISPLAY_NAME_XXYY","Preferred")
                T.eq(LocaleUtil.GetLocaleDisplayName("xxYY"),"Preferred")
            end
        end)
        test(label.."dropdown uses all locales and updates recruitment selection",function()
            local state,first,second,third=start()
            local parent=CreateFrame("Frame")
            parent.LookingForDropdown=CreateFrame("DropdownButton",nil,parent)
            local d=CreateFrame("DropdownButton",nil,parent,"CommunitiesLanguageDropdown")
            d:SetupMenu()
            T.ok(d:IsLocale(second.localeId))
            T.eq(state.social.finder.locale,22)
            local root=d:GetMenuDescription()
            local entries={}
            for _,item in root:EnumerateElementDescriptions() do entries[#entries+1]=item end
            T.eq(#entries,3)
            T.same(entries[3]:GetData(),third)
            T.ok(entries[2]:IsSelected())
            entries[3]:Pick(1)
            T.ok(d:IsLocale(third.localeId))
            T.eq(state.social.finder.locale,33)
            d.selectionFunc({{data=third}})
            T.eq(d.Language:GetAtlas(),"Lang-Regions-frFR")
            T.eq(d.Text:IsShown(),false)
            d.selectionFunc({})
            T.eq(d.Language:IsShown(),false)
            T.eq(d.Text:IsShown(),true)
            d:SetupMenu(first.localeId)
            T.ok(d:IsLocale(11))
            d:Disable()
            d:OnButtonStateChanged()
            local r,g,b=d.Language:GetVertexColor()
            T.same({r,g,b},W.widgetColor(DISABLED_FONT_COLOR:GetRGB()))
            d:Enable()
            d:OnButtonStateChanged()
            T.same({d.Language:GetVertexColor()},{1,1,1,1})
        end)
        test(label.."radio initializer hides the name and attaches an icon",function()
            local _,first=start()
            local description={}
            function description:AddInitializer(fn) self.init=fn end
            CommunitiesAddLanguageInitializer(description,first)
            local b=CreateFrame("Button")
            b.leftTexture1,b.fontString=b:CreateTexture(),b:CreateFontString()
            function b:AttachTexture() self.added=self:CreateTexture() return self.added end
            description.init(b)
            T.eq(b.fontString:IsShown(),false)
            T.eq(b.added:GetAtlas(),"Lang-Regions-enUS")
            local point,target,relative,x,y=b.added:GetPoint()
            T.eq(point,"LEFT") T.eq(target,b.leftTexture1) T.eq(relative,"RIGHT") T.eq(x,8) T.eq(y,-2)
        end)
    end
    do
        local label="communities frame gaps: "..client.." "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("communities frame failed: "..path) end
            local frame=Mixin(CreateFrame("Frame"),CommunitiesFrameMixin)
            frame.selectedStreamForClub,frame.privilegesForClub={},{}
            frame.ChatEditBox=CreateFrame("EditBox")
            return frame
        end
        test(label.."reported name takes precedence over a guild posting",function()
            local f=start()
            local flags=Enum.ClubFinderClubPostingStatusFlags
            local active={flags.ForceDescriptionChange,flags.ForceNameChange}
            H.stub(C_Club,"GetClubInfo",function() return {clubType=Enum.ClubType.Guild} end)
            H.stub(C_ClubFinder,"GetStatusOfPostingFromClubId",function() return active end)
            H.stub(C_ClubFinder,"IsEnabled",function() return true end)
            H.stub(C_ClubFinder,"IsPostingBanned",function() return false end)
            H.stub(C_ClubFinder,"GetRecruitingClubInfoFromClubID",function() return {} end)
            H.stub(_G,"IsGuildLeader",function() return true end)
            f.GuildNameChangeFrame,f.GuildPostingChangeFrame=CreateFrame("Frame"),CreateFrame("Frame")
            f.ReportFrames={f.GuildNameChangeFrame,f.GuildPostingChangeFrame}
            T.eq(f:GetDisplayableReportFrame(7),f.GuildNameChangeFrame)
            active[2]=nil
            T.eq(f:GetDisplayableReportFrame(7),f.GuildPostingChangeFrame)
            f:HideAllReportFramesExcept(f.GuildPostingChangeFrame)
            T.eq(f.GuildNameChangeFrame:IsShown(),false)
            T.eq(f.GuildPostingChangeFrame:IsShown(),true)
        end)
        test(label.."tutorial order respects pending applicants and available permissions",function()
            local f=start()
            f.selectedClubId=7
            f.CommunitiesList=CreateFrame("Frame")
            f.CommunitiesList:Hide()
            f.displayMode=COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER
            H.stub(C_Club,"GetClubInfo",function() return {clubType=Enum.ClubType.Guild} end)
            H.stub(C_ClubFinder,"IsEnabled",function() return true end)
            H.stub(C_ClubFinder,"ReturnClubApplicantList",function() return {{playerGUID="test"}} end)
            H.stub(_G,"GetCVarBitfield",function() return false end)
            local calls={}
            function f:ShowClubFinderApplicantListTutorialForLeader() calls[#calls+1]="list" end
            function f:ShowClubFinderApplicantListBreadcrumbForLeader() calls[#calls+1]="tab" end
            f:CheckForTutorials()
            f:SetPrivilegesForClub(7,{canSendInvitation=true})
            f:CheckForTutorials()
            f.displayMode=COMMUNITIES_FRAME_DISPLAY_MODES.CHAT
            f:CheckForTutorials()
            T.same(calls,{"list","tab"})
        end)
        test(label.."tabs choose a mode and minimized layout restores the default",function()
            local f=start()
            function f:SetDisplayMode(mode) self.displayMode=mode end
            function f:ValidateDisplayMode() end
            local tab=Mixin(CreateFrame("CheckButton",nil,f),CommunitiesChatTabMixin)
            tab.displayMode=COMMUNITIES_FRAME_DISPLAY_MODES.CHAT
            tab:OnClick()
            T.eq(tab:GetChecked(),true)
            T.eq(f.displayMode,tab.displayMode)
            f.accountMuted=true
            tab:OnClick()
            T.eq(tab:GetChecked(),false)
            for _,name in ipairs({"CommunitiesList","CommunitiesListDropdown","MemberList","Chat","StreamDropdown",
                "VoiceChatHeadset","PortraitOverlay","PortraitContainer","NineSlice","TitleContainer"}) do
                f[name]=CreateFrame("Frame",nil,f)
            end
            f.Chat.MessageFrame,f.Chat.ScrollBar,f.Chat.InsetFrame=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
            for _,name in ipairs({"portrait","PortraitFrame","TopLeftCorner","TopBorder","LeftBorder"}) do
                f[name]=f:CreateTexture()
            end
            function f:SetBorder(value) self.border=value end
            function f:SetPortraitShown(value) self.portrait:SetShown(value) end
            f.defaultMode=COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER
            local b=CreateFrame("Button",nil,f)
            function b:SetOnMaximizedCallback(fn) self.max=fn end
            function b:SetOnMinimizedCallback(fn) self.min=fn end
            function b:SetMinimizedCVar(key) self.key=key end
            CommunitiesFrameMaximizeMinimizeButton_OnLoad(b)
            T.eq(b.key,"miniCommunitiesFrame")
            b:min()
            T.eq(f:GetWidth(),322)
            T.eq(f:GetDisplayMode(),COMMUNITIES_FRAME_DISPLAY_MODES.MINIMIZED)
            b:max()
            T.eq(f:GetDisplayMode(),f.defaultMode)
            T.eq(f:GetWidth(),814)
        end)
        test(label.."stock controls load, toggle tabs and release subscriptions",function()
            start()
            local f=CommunitiesFrame
            T.eq(f:IsShown(),false)
            T.eq(f.GuildMemberListDropdown:GetWidth(),180)
            T.eq(f.StreamDropdown:GetWidth(),115)
            T.eq(f.CommunitiesList:GetParent(),f)
            f:Show()
            T.ok(f:IsEventRegistered("CLUB_UPDATED"))
            f:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER)
            T.ok(f.RosterTab:GetChecked())
            T.eq(f.ChatTab:GetChecked(),false)
            f:Hide()
            T.eq(f:IsEventRegistered("CLUB_UPDATED"),false)
        end)
        test(label.."applicant notifications and invite capacity",function()
            local f=start()
            local info={clubId=7,memberCount=10,clubType=Enum.ClubType.Character}
            local applicants={{playerGUID="one"}}
            H.stub(C_Club,"GetClubInfo",function() return info end)
            H.stub(C_Club,"GetClubCapacity",function() return 10 end)
            H.stub(C_Club,"GetMemberInfoForSelf",function() return {role=Enum.ClubRoleIdentifier.Owner} end)
            H.stub(C_ClubFinder,"ReturnClubApplicantList",function() return applicants end)
            H.stub(C_ClubFinder,"IsEnabled",function() return true end)
            f.selectedClubId=7
            f.InviteButton,f.AddToChatButton=CreateFrame("Button"),CreateFrame("Button")
            f.RosterTab={NotificationOverlay=CreateFrame("Frame")}
            f.CommunitiesControlFrame={Update=function() end}
            f.GuildMemberListDropdown,f.CommunityMemberListDropdown=CreateFrame("Frame"),CreateFrame("Frame")
            function f.GuildMemberListDropdown:UpdateNotificationFlash(state) self.flash=state end
            f.CommunityMemberListDropdown.UpdateNotificationFlash=f.GuildMemberListDropdown.UpdateNotificationFlash
            f:OnEvent("ADDON_LOADED","Blizzard_Communities")
            f:SetPrivilegesForClub(7,{canSendInvitation=true})
            f:UpdateCommunitiesButtons()
            T.eq(f.InviteButton.disabledTooltip,CLUB_INVITER_FAIL_COMMUNITY_CAPACITY)
            T.eq(f.CommunityMemberListDropdown.flash,true)
            f:UpdateSeenApplicants()
            T.eq(f:HasNewClubApplications(7),false)
            info.memberCount=9
            f:UpdateCommunitiesButtons()
            T.eq(f.InviteButton:IsEnabled(),true)
            T.eq(f.RosterTab.NotificationOverlay:IsShown(),false)
            applicants[2]={playerGUID="two"}
            T.ok(f:HasNewClubApplications(7))
        end)
        test(label.."selection and per-club privileges",function()
            local f=start()
            local clubs={[1]={clubId=1,clubType=Enum.ClubType.Guild},[2]={clubId=2,clubType=Enum.ClubType.Character}}
            H.stub(C_Club,"GetClubInfo",function(id) return clubs[id] end)
            H.stub(C_Club,"GetClubPrivileges",function(id) return f:GetPrivilegesForClub(id) end)
            H.stub(C_Club,"GetMemberInfoForSelf",function() return {role=Enum.ClubRoleIdentifier.Leader} end)
            H.stub(C_ClubFinder,"IsEnabled",function() return true end)
            local updates,changes=0,0
            function f:OnClubSelected() changes=changes+1 end
            function f:TriggerEvent(event,id)
                T.eq(event,CommunitiesFrameMixin.Event.SelectedClubInfoUpdated)
                T.eq(id,2) updates=updates+1
            end
            f:SelectClub(1)
            T.ok(f:IsGuildSelected())
            T.eq(f:HasPrivilegesForClub(1),false)
            T.same(f:GetPrivilegesForClub(1),{})
            f:SetPrivilegesForClub(2,{canSendInvitation=true})
            f:SelectClub(2)
            f:SelectClub(2)
            f:SelectClub(2,true)
            T.eq(f:GetSelectedClubInfo(),clubs[2])
            T.ok(f:HasCommunityFinderPermissions(2,clubs[2]))
            T.ok(f:HasInvitationPrivilegesForSelectedClub())
            T.ok(f:IsCharacterCommunitySelected())
            T.eq(updates,1) T.eq(changes,2)
            f:SelectClub(nil)
            T.eq(f.ChatEditBox:IsEnabled(),false)
            T.eq(f:HasInvitationPrivilegesForSelectedClub(),false)
        end)
        test(label.."stream focus changes only for the active club",function()
            local f=start()
            local calls={}
            local function log(name,id) calls[#calls+1]=name..(id or "-") end
            local streams={{streamId=4},{streamId=6}}
            H.stub(C_Club,"GetStreams",function() return streams end)
            H.stub(C_Club,"FocusStream",function(_,id) log("focus",id) return true end)
            H.stub(C_Club,"UnfocusStream",function(_,id) log("blur",id) end)
            H.stub(C_Club,"IsSubscribedToStream",function(_,id) return id==4 end)
            f.selectedClubId=1
            f.Chat={RequestInitialMessages=function(_,_,id) log("messages",id) end}
            f.StreamDropdown={SetupMenu=function() end,UpdateUnreadNotification=function() end}
            f.VoiceChatHeadset={Button={SetCommunityInfo=function(_,_,stream) log("voice",stream.streamId) end}}
            function f:TriggerEvent(event,id) T.eq(event,CommunitiesFrameMixin.Event.StreamSelected) log("event",id) end
            function f:UpdateCommunitiesButtons() log("buttons") end
            f:SelectStream(2,6)
            T.eq(f:GetSelectedStreamForClub(2),streams[2])
            f:SelectStream(1,4)
            f:SelectStream(1,4)
            T.eq(f:GetSelectedStreamId(),4)
            f:SelectStream(1,6)
            f:SelectStream(1,nil)
            T.eq(f:GetSelectedStreamId(),nil)
            f:SetFocusedStream(nil,nil)
            T.same(calls,{"buttons-","focus4","messages4","event4","voice4","buttons-",
                "blur4","focus6","event6","voice6","buttons-","event-","buttons-","blur6"})
        end)
        test(label.."subpanels and dialogs close each other",function()
            local f=start()
            local a,b=CreateFrame("Frame"),CreateFrame("Frame")
            b:Hide()
            f:RegisterDialogShown(a)
            f:RegisterDialogShown(a)
            T.eq(a:IsShown(),true)
            f:ToggleSubPanel(b)
            T.eq(a:IsShown(),false)
            T.eq(f.activeSubPanel,b)
            T.eq(b:IsShown(),true)
            f:RegisterDialogShown(a)
            T.eq(b:IsShown(),false)
            T.eq(f.activeSubPanel,nil)
        end)
        test(label.."disabled chat switches to roster and blocks minimize",function()
            local f=start()
            local modes=COMMUNITIES_FRAME_DISPLAY_MODES
            f.displayMode=modes.CHAT
            f.MaximizeMinimizeFrame={MinimizeButton=CreateFrame("Button")}
            function f:SetDisplayMode(mode) self.displayMode=mode end
            f:UpdateMaximizeMinimizeButton()
            T.eq(f.MaximizeMinimizeFrame.MinimizeButton:IsEnabled(),true)
            f.accountChatDisabled=true
            f:OnChatDisabledChanged(true)
            T.eq(f:GetDisplayMode(),modes.ROSTER)
            f:UpdateMaximizeMinimizeButton()
            T.eq(f.MaximizeMinimizeFrame.MinimizeButton:IsEnabled(),false)
            f.displayMode=modes.COMMUNITY_APPLICANT_LIST
            T.ok(f:IsShowingApplicantList())
        end)
        test(label.."guild officers see roster controls only on Forever",function()
            local f=start()
            local bar=Mixin(CreateFrame("Frame",nil,f),CommunitiesControlFrameMixin)
            for _,key in ipairs({"CommunitiesSettingsButton","GuildRecruitmentButton","GuildControlButton"}) do
                bar[key]=CreateFrame("Button",nil,bar)
            end
            local info={clubType=Enum.ClubType.Guild}
            H.stub(C_Club,"GetClubInfo",function() return info end)
            H.stub(C_Club,"GetMemberInfoForSelf",function() return {role=Enum.ClubRoleIdentifier.Member} end)
            H.stub(_G,"IsGuildLeader",function() return false end)
            H.stub(C_GuildInfo,"IsGuildOfficer",function() return true end)
            f.selectedClubId,f.displayMode=1,COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER
            bar:OnShow()
            T.eq(bar.GuildControlButton:IsShown(),client=="forever")
            T.eq(bar.CommunitiesSettingsButton:IsShown(),false)
            f.displayMode=COMMUNITIES_FRAME_DISPLAY_MODES.CHAT
            f.InviteButton=CreateFrame("Button")
            info.clubType=Enum.ClubType.Character
            bar:Update()
            T.ok(bar.CommunitiesSettingsButton:IsShown())
            T.eq(bar.CommunitiesSettingsButton:IsEnabled(),false)
            f:SetPrivilegesForClub(1,{canSetName=true})
            bar:Update()
            T.eq(bar.CommunitiesSettingsButton:IsEnabled(),true)
        end)
    end
    if client=="forever" then
        local label="social bnet gaps: "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("social bnet failed: "..path) end
            local state=st.character.state()
            state.social={connected=true,featuresEnabled=true,self={}}
            return state.social
        end
        test(label.."account helpers preserve empty and split tag components",function()
            local social=start()
            T.eq(BNet_GetBattleTagSelf(),"")
            T.eq(BNet_GetBroadcastTextSelf(),"")
            T.eq(BNet_GetBattleTagComponents(nil),nil)
            T.same(BNet_GetBattleTagComponents("Sample"),{prefix="Sample",tagSplitSymbol="#"})
            social.self.battleTag="Sample#0042"
            social.self.customMessage="Ready"
            T.same(BNet_GetBattleTagComponents(BNet_GetBattleTagSelf()),{prefix="Sample",tagSplitSymbol="#",suffix="0042"})
            T.eq(BNet_GetBroadcastTextSelf(),"Ready")
        end)
        test(label.."broadcast ignores friend updates and submits only changed text",function()
            local social=start()
            social.self.customMessage="Old"
            local panel=Mixin(CreateFrame("Frame"),SocialUIBattleNetBroadcastFrameMixin)
            local edit=Mixin(CreateFrame("EditBox",nil,panel),SocialUIBattleNetBroadcastEditBoxMixin)
            panel.EditBox,edit.PromptText=edit,edit:CreateFontString()
            panel.UpdateButton,panel.CancelButton=CreateFrame("Button"),CreateFrame("Button")
            local sent,closed,layouts={},0,0
            local setMessage=C_BattleNet.SetCustomMessage
            H.stub(C_BattleNet,"SetCustomMessage",function(text)
                sent[#sent+1]=text
                return setMessage(text)
            end)
            function panel:SocialUIRequestHideSideWindow(which)
                T.eq(which,SocialUISideWindowType.BattleNetBroadcastFrame)
                closed=closed+1
            end
            function panel:Layout() layouts=layouts+1 end
            panel:OnLoad()
            panel:OnShow()
            T.eq(edit:GetText(),"Old")
            T.eq(layouts,1)
            T.ok(panel:IsEventRegistered("BN_CUSTOM_MESSAGE_LOADED"))
            edit:SetText("Draft")
            panel:OnEvent("BN_CUSTOM_MESSAGE_CHANGED",17)
            T.eq(edit:GetText(),"Draft")
            edit:GetScript("OnEnterPressed")()
            T.same(sent,{"Draft"})
            T.eq(social.self.customMessage,"Draft")
            social.self.customMessage="Old"
            panel:OnEvent("BN_CUSTOM_MESSAGE_CHANGED")
            T.eq(edit:GetText(),"Old")
            panel.UpdateButton:GetScript("OnClick")()
            panel.CancelButton:GetScript("OnClick")()
            T.eq(closed,3) T.eq(#sent,1)
            edit:SetText("") edit:OnTextChanged() T.ok(edit.PromptText:IsShown())
            edit:SetText("x") edit:OnTextChanged() T.eq(edit.PromptText:IsShown(),false)
            edit:OnEscapePressed()
            T.eq(edit:HasFocus(),false)
            panel:OnHide()
            T.eq(panel:IsEventRegistered("BN_CUSTOM_MESSAGE_CHANGED"),false)
        end)
        test(label.."tag visibility, truncation and disconnected controls",function()
            local social=start()
            social.connected=false
            social.self.battleTag="Test#123"
            local bar=Mixin(CreateFrame("Frame"),SocialUIBattleNetControlsContainerMixin)
            local tag=Mixin(CreateFrame("Frame",nil,bar),SocialUIPersonalBattleTagDisplayMixin)
            tag.DisplayText=tag:CreateFontString(nil, nil, "GameFontNormal")
            tag.CopyBattleTagToClipboardButton=CreateFrame("Button")
            tag.BattleNetUnavailableNoticeButton=CreateFrame("Button")
            tag:SetWidth(120)
            tag.CopyBattleTagToClipboardButton:SetWidth(18)
            tag.BattleNetUnavailableNoticeButton:SetWidth(20)
            bar.OnlineStatusDropdown=CreateFrame("Frame")
            bar.OnlineStatusDropdown.Text=bar:CreateFontString()
            bar.OnlineStatusDropdown.Arrow=bar:CreateTexture()
            bar.PersonalBattleTagDisplay=tag
            bar.BattleNetBackground=bar:CreateTexture()
            bar.BattleNetMenuButton=Mixin(CreateFrame("Button"),SocialUIBattleNetMenuButtonMixin)
            local hidden,width=nil,46
            function bar.BattleNetMenuButton:SocialUIRequestHideSideWindow(which) hidden=which end
            function bar.BattleNetBackground:GetCenter() return 100,20 end
            function tag:GetLeft() return 60 end
            function tag.DisplayText:GetUnboundedStringWidth() return width end
            bar:OnLoad()
            T.eq(bar.OnlineStatusDropdown.Text:GetNumPoints(),2)
            bar:OnShow()
            T.eq(hidden,SocialUISideWindowType.BattleNetBroadcastFrame)
            T.eq(tag.DisplayText:GetPoint(),"CENTER")
            T.eq(tag.DisplayText:GetWidth(),46)
            T.eq(tag.CopyBattleTagToClipboardButton:IsShown(),false)
            social.connected,width=true,180
            bar:OnEvent("BN_CONNECTED")
            T.eq(tag.battleTag,"Test#123")
            T.eq(tag.DisplayText:GetPoint(),"LEFT")
            T.eq(tag.DisplayText:GetWidth(),86)
            T.eq(tag.BattleNetUnavailableNoticeButton:IsShown(),false)
            social.featuresEnabled=false
            bar:OnEvent("BN_INFO_CHANGED")
            T.eq(tag:IsShown(),false)
            T.eq(bar.BattleNetMenuButton:IsShown(),true)
            bar:OnHide()
            T.eq(bar:IsEventRegistered("BN_CONNECTED"),false)
        end)
        test(label.."presence radio responders and ignore list",function()
            local social=start()
            social.self.isAFK=true
            local status=Mixin(CreateFrame("Frame"),SocialUIOnlineStatusDropdownMixin)
            local presence=Enum.SocialUIPresenceType
            local rows,updates={},{}
            local root={}
            function root:SetTag(tag) self.tag=tag end
            function root:CreateButton(text,fn,data)
                local r={click=fn,data=data}
                function r:SetIsSelected(f) self.selected=f end
                function r:SetResponder(f) self.respond=f end
                function r:AddInitializer(f) self.init=f end
                rows[#rows+1]=r
                return r
            end
            function status:SetSelectionTranslator(fn) self.translate=fn end
            function status:SetupMenu(fn) fn(self,root) end
            local setAFK,setOffline=C_BattleNet.SetAFK,C_BattleNet.SetAppearOffline
            H.stub(C_BattleNet,"SetAFK",function(value) updates[#updates+1]=presence.Away return setAFK(value) end)
            H.stub(C_BattleNet,"SetAppearOffline",function(value) updates[#updates+1]=presence.AppearOffline return setOffline(value) end)
            status.presenceIconSizeForDropdown=16
            status:OnShow()
            T.eq(#rows,4)
            T.eq(root.tag,"MENU_SOCIAL_UI_BATTLE_NET_PRESENCE")
            T.ok(rows[2].selected(presence.Away))
            rows[2].respond(presence.Away)
            rows[4].respond(presence.AppearOffline)
            T.same(updates,{presence.AppearOffline})
            T.eq(social.self.appearOffline,true)
            status:OnHide()
            T.eq(status:IsEventRegistered("BN_INFO_CHANGED"),false)
            local menu=Mixin(CreateFrame("Button"),SocialUIBattleNetMenuButtonMixin)
            local toggled
            menu.SetupMenu=status.SetupMenu
            function menu:SocialUIRequestToggleSideWindow(id) toggled=id end
            menu:OnShow()
            T.eq(root.tag,"MENU_SOCIAL_UI_BATTLE_NET_BAR")
            rows[5].click()
            T.eq(toggled,SocialUISideWindowType.IgnoreListFrame)
            H.stub(C_Glue,"IsOnGlueScreen",function() return true end)
            T.eq(menu:HasAnyAvailableMenuOptions(),false)
        end)
        test(label.."copy button and unavailable notice",function()
            local social=start()
            social.self.battleTag="Sample#0000"
            local copy=Mixin(CreateFrame("Button"),SocialUICopyBattleTagToClipboardButtonMixin)
            local copied,message,toggled
            H.stub(_G,"CopyToClipboard",function(text) copied=text end)
            H.stub(ChatFrameUtil,"AddSystemMessage",function(text) message=text end)
            H.stub(DEFAULT_CHAT_FRAME,"AddMessage",function(_,text) message=text end)
            copy:OnClick()
            T.eq(copied,"Sample#0000")
            T.eq(message,SOCIAL_UI_PERSONAL_BATTLE_TAG_COPIED_NOTICE)
            local notice=Mixin(CreateFrame("Button"),SocialUIBattleNetUnavailableNoticeButtonMixin)
            function notice:SocialUIRequestToggleSideWindow(id) toggled=id end
            notice:OnClick()
            T.eq(toggled,SocialUISideWindowType.BattleNetUnavailableNoticeFrame)
            local window=Mixin(CreateFrame("Frame"),SocialUIBattleNetUnavailableNoticeFrameMixin)
            function window:Layout() self.laidOut=true end
            window:OnShow()
            T.eq(window.laidOut,true)
            window:OnHide()
        end)
    end
    if client=="forever" then
        local label="quick join gaps: "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("quick join failed: "..path) end
            return st
        end
        test(label.."entries retain unavailable slots and replace them by ID",function()
            start()
            local queues={{clientID=21,queueData={queueType="lfglist",lfgListID=7}}}
            H.stub(C_SocialQueue,"GetAllGroups",function() return {"g"} end)
            H.stub(C_SocialQueue,"GetGroupQueues",function() return queues end)
            H.stub(C_SocialQueue,"GetGroupMembers",function() return {} end)
            H.stub(C_SocialQueue,"GetGroupInfo",function() return #queues>0,#queues end)
            local entries=CreateAndInitFromMixin(QuickJoinEntriesMixin)
            local entry=entries:GetEntry("g")
            T.eq(entry,entries:GetEntries()[1])
            T.eq(entries:GetEntryGUIDByLFGListID(21),"g")
            T.ok(entry:CanJoin())
            queues={}
            entries:UpdateEntry("g")
            T.eq(entry:GetActiveLFGListInfo(),nil)
            T.eq(entry.displayedQueues[1].isZombie,true)
            T.eq(entry:CanJoin(),false)
            entries:UpdateEntry("new")
            T.eq(entries:GetEntry("new"),nil)
            queues={{clientID=22,queueData={queueType="pvp"}}}
            entries:UpdateEntry("g")
            T.eq(#entry.displayedQueues,1)
            T.eq(entry.displayedQueues[1].clientID,22)
            T.eq(entry.displayedQueues[1].isZombie,false)
            entries:UpdateEntry("new")
            T.eq(#entries:GetEntries(),2)
        end)
        test(label.."social selection toggles rows and routes join clicks",function()
            start()
            local panel=Mixin(CreateFrame("Frame"),QuickJoinSocialViewMixin)
            panel.ActionButton=CreateFrame("Button",nil,panel)
            panel:InitializeActionButton()
            T.eq(panel:GetJoinButton(),panel.ActionButton)
            local joined,menu
            local row=Mixin(CreateFrame("Button"),QuickJoinButtonMixin)
            row.Selected,row.Highlight=row:CreateTexture(),row:CreateTexture()
            row.Members={{playerLink="player:first"},{playerLink="player:two.3"}}
            local entry=CreateFromMixins(QuickJoinEntryMixin)
            entry.guid,entry.canJoin="g",true
            entry.ApplyToFrame=function() end
            function entry:AttemptJoin() joined=self.guid end
            panel.entries=CreateFromMixins(QuickJoinEntriesMixin)
            panel.entries.entries,panel.entries.entriesByGUID={entry},{g=entry}
            panel.ScrollBox={}
            function panel.ScrollBox:SetDataProvider(provider) T.eq(provider:GetSize(),1) end
            function panel.ScrollBox:FindFrameByPredicate(fn) if fn(row,entry) then return row end end
            function panel:OpenContextMenu(_,member) menu=member end
            row:Init(entry,panel)
            row:OnClick("LeftButton")
            T.eq(panel:GetSelectedGroup(),"g")
            T.eq(row.Selected:IsShown(),true)
            T.eq(panel.ActionButton:IsEnabled(),true)
            panel.ActionButton:PerformClickAction()
            T.eq(joined,"g")
            row:OnHyperlinkClick("two.3","","RightButton")
            T.eq(menu,row.Members[2])
            entry.canJoin=false
            function entry:Update() end
            panel:OnEvent("SOCIAL_QUEUE_UPDATE","g")
            T.eq(panel:GetSelectedGroup(),nil)
            T.eq(row.Selected:IsShown(),false)
            T.eq(panel.ActionButton:IsEnabled(),false)
        end)
        test(label.."join requests carry roles and close on cancel",function()
            local st=start()
            st.character.set({social={quickJoinSupported=true,quickJoinEnabled=true,groups={
                {groupGUID="g",canJoin=true,needHealer=true,requestSuccessful=true,queues={{clientID=21}}},
                {groupGUID="h",canJoin=true},
            }}})
            local dialog=Mixin(CreateFrame("Frame"),QuickJoinRoleSelectionMixin)
            dialog.QueueWarningText=dialog:CreateFontString()
            local blocked,errors
            function dialog:SetDisabledRoles(...) blocked={...} end
            function dialog:GetSelectedRoles() return false,true,false end
            H.stub(UIErrorsFrame,"AddMessage",function(_,text) errors=text end)
            dialog:ShowForGroup("g")
            T.same(blocked,{QUICK_JOIN_ROLE_NOT_NEEDED,false,QUICK_JOIN_ROLE_NOT_NEEDED})
            T.eq(dialog:GetHeight(),160)
            dialog:OnAccept()
            T.same(st.character.get().social.groups[1].lastJoinRequest,{applyAsTank=false,applyAsHealer=true,applyAsDamage=false})
            T.eq(errors,nil)
            T.eq(dialog:IsShown(),false)
            dialog:ShowForGroup("h")
            dialog:OnCancel()
            T.eq(dialog:IsShown(),false)
            T.eq(st.character.get().social.groups[2].lastJoinRequest,nil)
            dialog:ShowForGroup("h")
            dialog:OnAccept()
            T.eq(errors,QUICK_JOIN_FAILED)
            T.eq(dialog:IsShown(),false)
            T.eq(C_SocialQueue.RequestToJoin("missing"),false)
            T.eq(C_SocialQueue.RequestToJoin("g"),true)
            T.same(st.character.get().social.groups[1].lastJoinRequest,{applyAsTank=false,applyAsHealer=false,applyAsDamage=false})
        end)
        test(label.."raid role display reads the social snapshot",function()
            local st=start()
            T.eq(ShouldDisplayRaidRolesInSocialFrame(),false)
            st.character.set({social={displayRaidRoles=true}})
            T.eq(ShouldDisplayRaidRolesInSocialFrame(),true)
            st.character.set({social=false})
            T.eq(ShouldDisplayRaidRolesInSocialFrame(),false)
        end)
        test("social frame story tooltip reads the social snapshot",function()
            local st=start()
            T.eq(ShouldDisplayStoryModeTooltipInSocialFrame(),false)
            st.character.set({social={displayStoryModeTooltip=true}})
            T.eq(ShouldDisplayStoryModeTooltipInSocialFrame(),true)
            T.eq(ShouldDisplayRaidRolesInSocialFrame(),false)
            st.character.set({social=false})
            T.eq(ShouldDisplayStoryModeTooltipInSocialFrame(),false)
        end)
        test(label.."toast groups rank eligible queues and remember displayed IDs",function()
            start()
            local queues={{clientID=8,eligible=false},{clientID=2,eligible=true,queueData={queueType="pvp"}},
                {clientID=3,eligible=true,queueData={queueType="pvp"}}}
            local members={{guid="test"}}
            H.stub(C_SocialQueue,"GetGroupQueues",function() return queues end)
            H.stub(C_SocialQueue,"GetGroupMembers",function() return members end)
            H.stub(C_SocialQueue,"GetGroupInfo",function() return true,#queues end)
            local group=CreateAndInitFromMixin(QuickJoinToastGroupMixin,"g")
            T.eq(group:ShouldSuppressToast(),false)
            local fresh=group:GetNewQueues()
            T.eq(fresh[1].clientID,2) T.eq(fresh[2].clientID,3) T.eq(fresh[3].clientID,8)
            T.ok(group:GetPriority()>0)
            group:MarkAllAsDisplayed()
            T.eq(#group:GetNewQueues(),0)
            T.eq(group:GetPriority(),0)
            members={}
            queues={}
            group:Update()
            T.eq(group:ShouldSuppressToast(),true)
            queues={{clientID=2,eligible=true,queueData={queueType="pvp"}}}
            T.eq(#group:GetNewQueues(),1)
        end)
        test(label.."queue lines cap at six and disable stale entries",function()
            start()
            local data=CreateFromMixins(QuickJoinEntryMixin)
            data.displayedMembers,data.displayedQueues,data.zombieQueueIndices={},{},{[2]=1}
            data.canJoin=true
            for i=1,8 do data.displayedQueues[i]={cachedQueueName="Q"..i,queueData={queueType="pvp"}} end
            local row=CreateFrame("Button")
            row.MemberName,row.QueueName,row.Icon=row:CreateFontString(nil, nil, "GameFontNormal"),row:CreateFontString(nil, nil, "GameFontNormal"),row:CreateTexture()
            row.Members,row.Queues={row.MemberName},{row.QueueName}
            row.MemberName:SetPoint("TOPLEFT",row,"TOPLEFT",2,0)
            data:ApplyToFrame(row)
            T.eq(row:GetHeight(),6*TextSizeManager:GetScaledValue(16)+25+2*TextSizeManager:GetScaledValue(10))
            T.eq(#row.Queues,6)
            T.eq(row.Queues[6]:GetText(),"|cffcccccc+3|r")
            T.eq(row.Queues[2]:GetText(),DISABLED_FONT_COLOR_CODE.."Q2"..PLAYER_LIST_DELIMITER..FONT_COLOR_CODE_CLOSE)
            data.displayedQueues={}
            data:ApplyToFrame(row)
            T.eq(row.Queues[1]:IsShown(),false)
            T.eq(row.Queues[6]:IsShown(),false)
        end)
        test(label.."toast display caches queues and marks them after animation",function()
            local st=start()
            local config=C_SocialQueue.GetConfig()
            T.eq(config.THROTTLE_PRIORITY_SPIKE,QUICK_JOIN_CONFIG.THROTTLE_PRIORITY_SPIKE)
            config.THROTTLE_PRIORITY_SPIKE=99
            T.eq(C_SocialQueue.GetConfig().THROTTLE_PRIORITY_SPIKE,20)
            local toast=Mixin(CreateFrame("Button"),QuickJoinToastMixin)
            toast.Toast=CreateFrame("Frame",nil,toast)
            toast.Toast.Text=toast.Toast:CreateFontString(nil, nil, "GameFontNormal")
            toast.Toast:SetWidth(100)
            toast.QueueButton,toast.FlashingLayer=toast:CreateTexture(),toast:CreateTexture()
            toast.ToastActiveAnim,toast.FriendToToastAnim=toast:CreateAnimationGroup(),toast:CreateAnimationGroup()
            toast.throttle=CreateAndInitFromMixin(QuickJoinToastThrottleMixin)
            local queues={{queueData={queueType="pvp"}}}
            local marked
            st.character.set({social={groups={{groupGUID="g",queues=queues}}}})
            local group={guid="g",GetNewQueues=function() return queues end,MarkAllAsDisplayed=function() marked=true end}
            function toast:GetCurrentText(update)
                if update then self:SetCachedQueueData(group:GetNewQueues()) end
                return "Test"
            end
            toast:ShowToast(group,25)
            T.eq(toast:CachedQueueData(),queues)
            T.eq(toast.QueueButton:GetAtlas(),"quickjoin-button-quickjoin-up")
            T.eq(st.character.get().social.groups[1].lastToastPriority,25)
            T.eq(marked,nil)
            toast:FriendToToastFinished()
            T.eq(marked,true)
            toast:OnHide()
            T.eq(toast:HasCachedQueueData(),false)
        end)
        test(label.."toast threshold decay and scheduling",function()
            start()
            local toast=CreateFromMixins(QuickJoinToastMixin)
            local throttle=CreateAndInitFromMixin(QuickJoinToastThrottleMixin)
            toast.throttle=throttle
            throttle:OnToastShown()
            local now=GetTime()
            T.eq(throttle:GetThresholdAtTime(now+30),10)
            T.eq(throttle:GetThresholdAtTime(now+80),0)
            T.eq(throttle:GetTimeOfThreshold(5),now+45)
            local a,b=CreateFromMixins(QuickJoinToastGroupMixin),CreateFromMixins(QuickJoinToastGroupMixin)
            a.priority,b.priority=30,5
            a:DelayUntil(now+2)
            toast.groups,toast.groupsAwaitingDisplay={a=a,b=b},{a=true,b=true}
            T.eq(toast:GetHighestPriorityGroup(),b)
            T.eq(toast:GetNextToastTime(),now+2)
            T.eq(toast:ShouldDisplayGroup(b),false)
            H.stub(C_Timer,"NewTimer",function(delay,callback)
                T.eq(delay,1)
                return {Cancel=function(self) self.cancelled=true end}
            end)
            toast:SetTimerFor(now+1)
            local timer=toast.updateTimer
            toast:SetTimerFor(now+2)
            T.eq(toast.updateTimer,timer)
            toast:SetTimerFor(nil)
            T.eq(toast.updateTimer,nil)
            T.ok(timer.cancelled)
        end)
    end
    do
        local label="micro menu gaps: "..client.." "
        local era=client=="era"
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("micro menu failed: "..path) end
            return Mixin(CreateFrame("Frame"),MicroMenuMixin)
        end
        test(label.."client order and gated buttons",function()
            local menu=start()
            local infos=menu:GenerateButtonInfos()
            T.eq(#infos,era and 9 or 14)
            T.eq(infos[1].button,CharacterMicroButton)
            T.eq(infos[2].button,era and SpellbookMicroButton or ProfessionMicroButton)
            T.eq(infos[#infos].button,era and HelpMicroButton or MainMenuMicroButton)
            if not era then
                T.eq(infos[6].gameRule,Enum.GameRule.QuestLogMicrobuttonDisabled)
                T.eq(infos[11].callback,GameRulesUtil.EJIsDisabled)
            end
            local a,b,c=CreateFrame("Button"),CreateFrame("Button"),CreateFrame("Button")
            local added,dirty=0,0
            function menu:GenerateButtonInfos()
                return { MicroMenuUtil.GenerateButtonGameRuleInfo(a,23),
                    MicroMenuUtil.GenerateButtonCallbackInfo(b,function() return true end),
                    MicroMenuUtil.GenerateButtonInfo(c,24,function() return false end) }
            end
            H.stub(C_GameRules,"IsGameRuleActive",function(id) return id==23 end)
            H.stub(C_GameRules,"GetGameRuleAsFloat",function() return 0 end)
            function c:PostAddButtonCallback() T.eq(self:GetParent(),menu) added=self.layoutIndex end
            function menu:MarkDirty() dirty=dirty+1 end
            menu:OnLoad()
            T.eq(added,1) T.eq(dirty,1) T.eq(menu.stride,1) T.eq(menu.normalScale,1)
        end)
        test(label.."scale and temporary positioning",function()
            local menu=start()
            local calls=0
            if era then
                T.eq(PVPMicroButton.minLevel,SHOW_PVP_LEVEL)
                T.eq(LFGMicroButton.minLevel,SHOW_LFD_LEVEL)
            end
            H.stub(C_GameRules,"GetGameRuleAsFloat",function() return 2 end)
            H.stub(EditModeManagerFrame,"UpdateSystem",function(_,frame,force)
                T.eq(frame,MicroMenuContainer) T.eq(force,true) calls=calls+1
            end)
            menu.numButtons=9
            menu.Layout=function() calls=calls+1 end
            menu:SetNormalScale(1.2)
            T.eq(menu:GetScale(),2.4)
            menu:OverrideMicroMenuPosition(UIParent,"TOP",UIParent,"TOP",4,-7,true)
            T.eq(menu:GetScale(),1.7) T.eq(menu.stride,4.5) T.eq(menu:GetPoint(),"TOP")
            menu:ResetMicroMenuPosition()
            T.eq(menu:GetParent(),MicroMenuContainer) T.eq(menu:GetScale(),2.4)
            T.eq(menu.stride,9) T.eq(calls,2)
        end)
        test(label.."layout accounts for hidden menu and Era queue",function()
            start()
            local container=Mixin(CreateFrame("Frame"),MicroMenuContainerMixin)
            container:OnLoad()
            T.ok(container:IsEventRegistered(era and "PLAYER_LEVEL_UP" or "PLAYER_LEVEL_CHANGED"))
            T.ok(container:IsEventRegistered("TRIAL_STATUS_UPDATE"))
            MicroMenu:SetParent(container)
            MicroMenu:SetSize(50,20) MicroMenu:SetScale(2) MicroMenu:Hide()
            MicroMenu.isHorizontal=true
            H.stub(MicroMenu,"Layout",function() end)
            if era then
                H.stub(_G,"QueueStatusButton",CreateFrame("Button"))
                QueueStatusButton:SetSize(24,30) QueueStatusButton:SetScale(1.5)
                QueueStatusButton:ClearAllPoints()
                QueueStatusButton:SetPoint("TOP",container,"TOP",-4,-6)
                function container:GetCenter() return 0,0 end
                T.eq(container:GetPosition(),MicroMenuPositionEnum.BottomLeft)
            end
            container:Layout()
            T.eq(container:GetWidth(),era and 142 or 100)
            T.eq(container:GetHeight(),era and 45 or 40)
            MicroMenu.isHorizontal=false
            container:Layout()
            T.eq(container:GetWidth(),100)
            T.eq(container:GetHeight(),era and 94 or 40)
            MicroMenu:SetParent(UIParent) MicroMenu:SetWidth(12)
            container:Layout()
            T.eq(container:GetWidth(),100)
        end)
        test(label.."reverse edges and ticket anchor",function()
            local menu=start()
            local a,b=CreateFrame("Button",nil,menu),CreateFrame("Button",nil,menu)
            T.eq(menu:GetEdgeButton(true,true),nil)
            a.layoutIndex,b.layoutIndex=5,1
            function a:GetCenter() return 0,100 end
            function b:GetCenter() return 10,20 end
            menu.isHorizontal=true
            T.eq(menu:GetEdgeButton(true,true),b)
            menu.isHorizontal=false
            T.eq(menu:GetEdgeButton(true,true),a)
            menu:SetParent(MicroMenuContainer)
            local pos=(MicroMenuPositionEnum or FrameUtilQuadrantEnum).TopRight
            menu:AnchorToMenuContainer(pos)
            T.eq(menu:GetPoint(),"TOPRIGHT")
            HelpOpenWebTicketButton:ClearAllPoints()
            menu:UpdateHelpTicketButtonAnchor(pos)
            local _,relative,_,_,y=HelpOpenWebTicketButton:GetPoint()
            T.eq(relative,b) T.eq(y,-25)
        end)
        test(label.."stock container dispatch and menu controls",function()
            start()
            MicroMenuContainer:OnLoad()
            T.ok(MicroMenuContainer:IsEventRegistered("TRIAL_STATUS_UPDATE"))
            MicroMenu:OnLoad()
            T.ok(MicroMenu.numButtons>1)
            T.eq(MicroMenu.stride,MicroMenu.numButtons)
            T.eq(SpellbookMicroButton:GetParent(),MicroMenu)
            T.eq(SpellbookMicroButton.layoutIndex+1,TalentMicroButton.layoutIndex)
            MicroMenuContainer:Layout()
            T.eq(MicroMenu:GetPoint(),"BOTTOMRIGHT")
        end)
        if era then
            test(label.."visible talent alert prevents lower priority alerts",function()
                start()
                local alert=TalentMicroButtonAlert
                alert:Hide()
                T.eq(MainMenuMicroButton_ShowAlert(alert,"Test"),true)
                T.eq(alert.Text:GetText(),"Test")
                T.eq(MainMenuMicroButton_ShowAlert(CreateFrame("Frame"),"Other"),false)
                MainMenuMicroButton_SetAlertsEnabled(false)
                T.eq(alert:IsShown(),false)
                T.eq(MainMenuMicroButton_ShowAlert(alert,"Another"),false)
                MainMenuMicroButton_SetPushed()
                T.eq(MainMenuMicroButton:GetButtonState(),"PUSHED")
            end)
        else
            test(label.."fullscreen mode and alert priority",function()
                start()
                local frame=CreateFrame("Frame")
                MicroMenuBar_SetFullScreenFrame(frame,"Unavailable")
                T.eq(MicroMenu:GetParent(),frame)
                T.eq(SpellbookMicroButton:IsEnabled(),false)
                T.eq(SpellbookMicroButton.disabledTooltip,"Unavailable")
                MicroMenuBar_ClearFullScreenFrame()
                T.eq(MicroMenu:GetParent(),UIParent)
                T.eq(SpellbookMicroButton:IsEnabled(),true)
                MainMenuMicroButton_Init()
                T.eq(MainMenuMicroButton_GetAlertPriority(TalentMicroButton),3)
                T.eq(MainMenuMicroButton_GetAlertPriority(SpellbookMicroButton),4)
                T.eq(MainMenuMicroButton_GetAlertPriority(frame),math.huge)
                MainMenuMicroButton_SetAlertsEnabled(false,"blocked")
                T.eq(MainMenuMicroButton_ShowAlert(TalentMicroButton,"Hidden"),false)
            end)
            test(label.."notifications and pulse locks",function()
                start()
                local b=Mixin(CreateFrame("Button"),MainMenuBarMicroButtonMixin)
                b.NotificationOverlay=CreateFrame("Frame")
                b.FlashBorder,b.FlashContent=b:CreateTexture(),b:CreateTexture()
                b:MainMenuBarMicroButton_OnLoad()
                local events={}
                function b:TriggerEvent(event,button)
                    T.eq(button,b)
                    events[#events+1]=event
                end
                b:MainMenuBarMicroButton_OnLoad()
                b:SetHasNotification(true)
                T.eq(b:HasNotification(),true)
                b:SetHasNotification(false)
                T.eq(b:HasNotification(),false)
                MicroButtonPulse(b,3)
                T.eq(b:IsPulsing(),true)
                MainMenuMicroButton_SetAlertsEnabled(false,"test")
                T.eq(b:IsPulsing(),false)
                MicroButtonPulse(b)
                T.eq(b:IsPulsing(),false)
                T.same(events,{"OnNewNotification","OnDismissedNotification","OnBeginPulse","OnEndPulse"})
            end)
            test(label.."pressed background and disabled tooltip",function()
                start()
                local b=Mixin(CreateFrame("Button"),MainMenuBarMicroButtonMixin)
                b.Background,b.PushedBackground=b:CreateTexture(),b:CreateTexture()
                b.textureName="Guild"
                b:SetHighlightTexture(b:CreateTexture())
                function b:IsMouseMotionFocus() return true end
                T.eq(b:ShouldShowTooltip(),true)
                b:OnMouseDown()
                T.eq(b:GetButtonState(),"PUSHED")
                T.eq(b.Background:IsShown(),false)
                T.eq(b:GetHighlightTexture():GetAlpha(),128/255)
                b:SetNormal()
                T.eq(b.PushedBackground:IsShown(),false)
                b:Disable()
                T.eq(b:ShouldShowTooltip(),false)
                b.minLevel=10
                T.eq(b:ShouldShowTooltip(),true)
            end)
        end
    end
    do
        local label="quick keys gaps: "..client.." "
        local function start()
            local st=utilityClient()
            st.onUIFailure=function(path) error("quick keybind failed: "..path) end
            return QuickKeybindFrame,KeybindListener
        end
        test(label.."stock highlights, active callback and close target",function()
            local q=start()
            local enabled,disabled=0,0
            EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled",function() enabled=enabled+1 end)
            EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled",function() disabled=disabled+1 end)
            T.eq(KeybindFrames_InQuickKeybindMode(),false)
            LoadBindings(Enum.BindingSet.Character)
            q:Show()
            T.ok(KeybindFrames_InQuickKeybindMode())
            T.eq(enabled,client=="era" and 0 or 1)
            T.ok(q.UseCharacterBindingsButton:GetChecked())
            for _,b in ipairs({ActionButton1,PetActionButton1,StanceButton1,MultiBarRightButton2}) do
                T.ok(b.QuickKeybindHighlightTexture:IsShown())
                T.eq(b.QuickKeybindHighlightTexture:GetAtlas(),"UI-HUD-ActionBar-IconFrame-Mouseover")
            end
            if client=="forever" then T.ok(CharacterMicroButton.QuickKeybindHighlightTexture:IsShown()) end
            local opened=0
            H.stub(SettingsPanel,"Open",function() opened=opened+1 end)
            H.stub(EditModeManagerFrame,"ShowIfActive",function() return false end)
            q:Hide()
            T.eq(disabled,1)
            T.eq(opened,1)
            T.eq(ActionButton1.QuickKeybindHighlightTexture:IsShown(),false)
            if client=="forever" then T.eq(CharacterMicroButton.QuickKeybindHighlightTexture:IsShown(),false) end
            q:Show()
            H.stub(EditModeManagerFrame,"ShowIfActive",function() return true end)
            q:Hide()
            T.eq(opened,1)
        end)
        test(label.."leaving quick bindings returns to settings unless edits need confirmation",function()
            local q=start()
            SettingsPanel:Open()
            T.ok(SettingsPanel:IsShown())
            local confirm
            H.stub(_G,"StaticPopup_Show",function(key) confirm=key end)
            local pending=true
            H.stub(SettingsPanel,"HasUnappliedSettings",function() return pending end)
            SettingsPanel:Close(true)
            T.eq(confirm,"GAME_SETTINGS_CONFIRM_DISCARD")
            T.ok(SettingsPanel:IsShown())
            pending=false
            if client=="forever" then Settings.QuickKeybindInitializer.data.buttonClick()
            else SettingsPanel:Close(true);q:Show() end
            T.ok(q:IsShown())
            T.eq(SettingsPanel:IsShown(),false)
            q.CancelButton:Click()
            T.ok(SettingsPanel:IsShown())
        end)
        test(label.."hovering forwards key, wheel, escape and preserves other scripts",function()
            local q,l=start()
            q:Show()
            local b=CreateFrame("Button",nil,MultiBarRight,"QuickKeybindButtonTemplate")
            b.commandName="ACTIONBUTTON1"
            local old=function() end
            b:SetScript("OnUpdate",old)
            b:QuickKeybindButtonOnShow()
            b:QuickKeybindButtonOnEnter()
            T.ok(l:IsListening())
            T.eq(q.mouseOverButton,b)
            T.eq(QuickKeybindTooltip:GetOwner(),b)
            T.eq(b.QuickKeybindHighlightTexture:GetAlpha(),1)
            q:OnKeyDown("F9")
            T.eq(GetBindingKey(b.commandName),"F9")
            T.eq(q.OutputText:GetText(),KEY_BOUND)
            b:QuickKeybindButtonOnClick("LeftButton")
            T.eq(GetBindingKey(b.commandName),"F9")
            b:QuickKeybindButtonOnClick("MiddleButton")
            T.eq(GetBindingKey(b.commandName),"BUTTON3")
            b:GetScript("OnMouseWheel")(b,-1)
            T.eq(GetBindingKey(b.commandName),"MOUSEWHEELDOWN")
            q:OnKeyDown("ESCAPE")
            T.eq(GetBindingKey(b.commandName),nil)
            T.ok(l:IsListening())
            b:QuickKeybindButtonOnLeave()
            T.eq(b:GetScript("OnUpdate"),old)
            T.eq(l:IsListening(),false)
            T.eq(QuickKeybindTooltip:IsShown(),false)
            b:SetScript("OnMouseWheel",old)
            b:UpdateMouseWheelHandler()
            T.eq(b:GetScript("OnMouseWheel"),old)
            q:Hide()
            T.eq(b:GetScript("OnMouseWheel"),old)
        end)
        test(label.."commit keeps the alternate slot, cancel rolls back conflicts",function()
            local q,l=start()
            local action="ACTIONBUTTON1"
            SetBinding("F5",action)
            SetBinding("F6",action)
            q:Show()
            q:SetSelected(action)
            q:OnKeyDown("F7")
            T.same({GetBindingKey(action)},{"F7","F6"})
            q.OkayButton:Click()
            T.eq(q:IsShown(),false)
            q:Show()
            q:SetSelected("ACTIONBUTTON2")
            q:OnKeyDown("F7")
            T.eq(q.OutputText:GetText(),(PRIMARY_KEY_UNBOUND_ERROR or KEY_UNBOUND_ERROR):format(BINDING_NAME_ACTIONBUTTON1))
            T.eq(GetBindingAction("F7"),"ACTIONBUTTON2")
            q.CancelButton:Click()
            T.eq(l:IsListening(),false)
            T.eq(q:IsShown(),false)
            T.same({GetBindingKey(action)},{"F7","F6"})
            T.eq(GetBindingKey("ACTIONBUTTON2"),nil)
        end)
        test(label.."failed rebinding restores the old key and signals failure",function()
            local q,l=start()
            local action="ACTIONBUTTON3"
            SetBinding("F8",action)
            local original=SetBinding
            H.stub(_G,"SetBinding",function(key,cmd,ctx)
                if key=="F9" and cmd then return false end
                return original(key,cmd,ctx)
            end)
            q:SetSelected(action)
            T.eq(l:ProcessInput("LCTRL"),false)
            T.ok(l:IsListening())
            T.ok(l:ProcessInput("F9"))
            T.eq(GetBindingKey(action),"F8")
            T.eq(q.OutputText:GetText(),KEYBINDINGFRAME_MOUSEWHEEL_ERROR)
            T.eq(l:IsListening(),false)
            T.eq(l:OnForwardMouseWheel(1),false)
        end)
        test(label.."optional bar effects use the visible right bar and explicit button atlas",function()
            start()
            MultiBarRight:Hide()
            MainActionBarMixin.SetQuickKeybindModeEffectsShown(MainActionBar,true)
            T.eq(MainActionBar.QuickKeybindRightShadow:IsShown(),false)
            T.ok(MainActionBar.QuickKeybindGlowSmall:IsShown())
            MultiBarRight:Show()
            MainActionBarMixin.SetQuickKeybindModeEffectsShown(MainActionBar,true)
            T.ok(MainActionBar.QuickKeybindRightShadow:IsShown())
            MultiActionBar_SetAllQuickKeybindModeEffectsShown(false)
            T.eq(MultiBarLeft.QuickKeybindGlow:IsShown(),false)
            local b=CreateFrame("Button",nil,UIParent,"QuickKeybindButtonTemplate")
            b.quickKeybindHighlightAtlas="Test"
            b:DoModeChange(true)
            T.eq(b.QuickKeybindHighlightTexture:GetAtlas(),"Test")
        end)
    end
    do
        local label="loot control gaps: "..client.." "
        local function setup()
            local st=utilityClient()
            st.onUIFailure=function(path) error("settings callback failed: "..path) end
            local cat=Settings.RegisterVerticalLayoutCategory("Test")
            local auto=Settings.GetSetting("autoLootDefault") or Settings.SetupCVarCheckbox(cat,"autoLootDefault",AUTO_LOOT_DEFAULT_TEXT,"tip")
            local key=Settings.RegisterModifiedClickSetting(cat,"AUTOLOOTTOGGLE",AUTO_LOOT_KEY_TEXT,"SHIFT")
            return auto,key
        end
        if client=="forever" then
            test(label.."modifier and text-to-speech rows share the current dropdown bindings",function()
                utilityClient()
                local footer=SettingsDropdownControlMixin.settingsDropdownControlFooter
                T.ok(AutoLootDropdownControlMixin.settingsDropdownControlFooter==footer)
                T.ok(RTTSMixin.settingsDropdownControlFooter==footer)
                local hits={}
                local function hit(k) return function() hits[#hits+1]=k end end
                local row={Control={IncrementButton={Click=hit("+")},DecrementButton={Click=hit("-")},
                    Dropdown={MouseDown=hit("down"),MouseUp=hit("up")}}}
                H.stub(SmartNavigation,"GetCurrentButton",function() return row end)
                for _,key in ipairs({GAMEPAD_DPAD_RIGHT,GAMEPAD_DPAD_LEFT,GAMEPAD_FACE_BOTTOM,GAMEPAD_FACE_TOP}) do
                    footer.promptedBindingsByKey[key][1]:TriggerBinding(1,true)
                end
                T.same(hits,{"+","-","down","up","down","up"})
            end)
        end
        test(label.."speech sample uses the current control and releases its click handler",function()
            local _,key=setup()
            local i=CreateAutoLootInitializer(key)
            local f=CreateFrame("Frame",nil,UIParent,"RTTSTemplate")
            f.GetElementData=function() return i end
            f:OnLoad()
            local heard={}
            H.stub(C_VoiceChat,"SpeakRemoteTextSample",function(text) heard[#heard+1]=text end)
            f:Init(i)
            T.eq(f.Button:GetText(),TEXT_TO_SPEECH_PLAY_SAMPLE)
            f.Button:Click()
            T.same(heard,{TEXT_TO_SPEECH_SAMPLE_TEXT})
            f:SetButtonState(false)
            T.eq(f.Button:IsEnabled(),false)
            f:Release()
            T.eq(f.Button:GetScript("OnClick"),nil)
            T.ok(f.cbrHandles:IsEmpty())
        end)
        test(label.."initializer keeps the four modifier choices and both labels",function()
            local _,key=setup()
            local i=CreateAutoLootInitializer(key)
            T.eq(i:GetSetting(),key)
            T.eq(i:GetTooltip(),OPTION_TOOLTIP_AUTO_LOOT_KEY)
            T.eq(i.searchTags[#i.searchTags],LOOT_KEY_TEXT:upper())
            local options=i:GetOptions()()
            T.eq(#options,4)
            for n,value in ipairs({"ALT","CTRL","SHIFT","NONE"}) do T.eq(options[n].value,value) end
            T.eq(options[4].tooltip,OPTION_TOOLTIP_AUTO_LOOT_NONE_KEY)
        end)
        test(label.."stock row follows the toggle and releases callbacks",function()
            local auto,key=setup()
            local f=CreateFrame("Frame",nil,UIParent,"AutoLootDropdownControlTemplate")
            local i=CreateAutoLootInitializer(key)
            f.GetElementData=function() return i end
            f:OnLoad()
            f:Init(i)
            T.eq(f:GetSettings()[1],key)
            T.eq(f.Control.Dropdown:GetWidth(),220)
            T.eq(f.Text:GetText(),AUTO_LOOT_KEY_TEXT)
            auto:SetValue(true)
            T.eq(f.Text:GetText(),LOOT_KEY_TEXT)
            T.eq(key:GetValue(),"SHIFT")
            f:Release()
            T.ok(f.cbrHandles:IsEmpty())
            auto:SetValue(false)
            T.eq(f.Text:GetText(),LOOT_KEY_TEXT)
        end)
        test(label.."modify predicate and intercept stay independent of row visibility",function()
            local _,key=setup()
            local f=Mixin(CreateFrame("Frame"),AutoLootDropdownControlMixin)
            local i=Settings.CreateSettingInitializer("AutoLootDropdownControlTemplate",{setting=key})
            f.GetElementData=function() return i end
            f.data=i.data
            f.Text=f:CreateFontString()
            f.Control=CreateFrame("Button",nil,f)
            T.eq(f:ShouldInterceptSetting("SHIFT"),false)
            i:SetSettingIntercept(function(v) return v=="ALT" end)
            T.eq(f:ShouldInterceptSetting("ALT"),true)
            T.eq(f:ShouldInterceptSetting("CTRL"),false)
            T.ok(f:EvaluateState())
            i:AddModifyPredicate(function() return false end)
            T.eq(f:EvaluateState(),false)
            T.eq(f.Control:IsEnabled(),false)
            T.ok(f:IsShown())
        end)
    end
    do
        local label="game dialog gaps: "..client.." "
        local function dialog()
            utilityClient()
            local d=Mixin(CreateFrame("Frame"),GameDialogMixin)
            d.which,d.data,d.dialogInfo="TEST_DIALOG",{},{}
            StaticPopupDialogs[d.which]=d.dialogInfo
            local function child(kind)
                local f=CreateFrame(kind or "Frame",nil,d)
                f.SetDesiredWidth=function(self,w) self.desired=w end
                f.GetScaledDesiredWidth=function(self) return self.desired*2 end
                f.SetOwningDialog=function(self,owner) self.owner=owner end
                return f
            end
            for name in string.gmatch("ButtonContainer CoverFrame MoneyInputFrame MoneyFrame Dropdown Separator ProgressBarBorder ProgressBarFill ProgressBarSpacer Spinner DarkOverlay ItemFrame GamepadSequence ExtraFrame","%S+") do
                d[name]=child()
            end
            Mixin(d.CoverFrame,GameDialogCoverFrameMixin)
            Mixin(d.ItemFrame,StaticPopupItemFrameMixin)
            d.ButtonContainer.Buttons={}
            for i=1,5 do
                local b=child("Button")
                b:SetID(i)
                b.PulseAnim=b:CreateAnimationGroup()
                b.GetTextWidth=function() return i*70 end
                if i==5 then d.ExtraButton=b else d.ButtonContainer.Buttons[i]=b end
            end
            d.Text,d.SubText,d.ConfirmText=child("Button"),child("Button"),child("Button")
            d.CloseButton,d.AlertIcon=child("Button"),d:CreateTexture()
            d.EditBox=child("EditBox")
            d.EditBox.Instructions=d:CreateFontString(nil, nil, "GameFontNormal")
            d.EditBox.SetSecureText=function(e,v) e.secure=v end
            for _,k in ipairs({"HeightPadding","WidthPadding","MinimumWidth","FixedHeight"}) do
                d["Set"..k]=function(self,v) self[k]=v end
                d["Get"..k]=function(self) return self[k] end
            end
            d.Layout=function(self) self.layouts=(self.layouts or 0)+1 end
            return d,d.dialogInfo
        end
        test(label.."load registers size and click handlers, hide clears text and money anchors",function()
            local d,i=dialog()
            d.reserved=true
            d.BG={Top=d:CreateTexture(),Bottom=d:CreateTexture()}
            local clicked,opened,closed
            d.GamepadSequence.SetSequence=function(self,v) self.sequence=v end
            d.GamepadSequence.RegisterOnSequenceComplete=function(self,fn) self.complete=fn end
            H.stub(_G,"StaticPopup_OnClick",function(owner,id) T.eq(owner,d); clicked=id end)
            d:OnLoad()
            T.ok(d:IsEventRegistered("DISPLAY_SIZE_CHANGED"))
            T.eq(d.Text.owner,d)
            T.eq(d.EditBox.owner,d)
            d.ExtraButton:GetScript("OnClick")(d.ExtraButton,"LeftButton",false)
            T.eq(clicked,5)
            if client=="forever" then
                d:GetButton1():Disable()
                d.GamepadSequence.complete()
                T.ok(d:GetButton1():IsEnabled())
            end
            i.OnShow=function(_,data) opened=data end
            i.OnHide=function(_,data) closed=data end
            d:OnShow()
            T.eq(opened,d.data)
            d.MoneyFrame:SetPoint("TOP")
            d:GetEditBox():SetText("old")
            d:OnHide()
            T.eq(closed,d.data)
            T.eq(d.MoneyFrame:GetNumPoints(),0)
            T.eq(d:GetEditBoxText(),"")
        end)
        test(label.."init filters buttons, anchors visible controls and handles escape",function()
            local d,i=dialog()
            i.button1,i.button2,i.button3="Yes","No","Later"
            i.DisplayButton2=function(owner,data) T.eq(owner,d); T.eq(data,d.data); return false end
            i.text,i.fullScreenCover,i.hideOnEscape="Hi %s",true,true
            i.extraButton,i.progressBar,i.acceptDelay="More",true,2
            d:Init(d.which,"friend",nil,d.data)
            T.eq(d:GetText(),"Hi friend")
            T.eq(d:GetTextFontString().text_arg1,"friend")
            T.eq(d:GetButtons()[3],d:GetButton3())
            T.eq(d:GetExtraFrame(),d.ExtraFrame)
            T.eq(d.numButtons,2)
            T.ok(not d:GetButton1():IsEnabled() and not d:GetButton2():IsShown())
            T.eq(select(2,d:GetButton3():GetPoint()),d:GetButton1())
            T.eq(select(5,d.ButtonContainer:GetPoint()),-35)
            T.eq(select(5,d.ProgressBarSpacer:GetPoint()),8)
            T.eq(d:GetHeightPadding(),21)
            T.eq(d.ExtraButton.desired,390)
            T.ok(d.CoverFrame:IsShown() and not d.Spinner:IsShown())
            d.CoverFrame:OnKeyDown("ENTER")
            T.ok(d:IsShown())
            d.CoverFrame:OnKeyDown("ESCAPE")
            T.ok(not d:IsShown())
        end)
        test(label.."button widths, forced height and scaled layout",function()
            local d,i=dialog()
            d:SetWidth(350)
            T.eq(d:GetInitialWidth({editBoxWidth=300}),client=="era" and 390 or 360)
            i.button1,i.button2,i.button3,i.button4="A","B","C","D"
            i.height,i.normalSizedSubText=195,true
            d:SetupButtons(i)
            T.eq(d:GetButton4():GetText(),"D")
            T.eq(d:GetInitialWidth(i),client=="era" and 574 or 320)
            d.GetLeft=function() return 30 end
            d.ButtonContainer.GetLeft=function() return 42 end
            d:OnEvent("DISPLAY_SIZE_CHANGED")
            T.eq(d.layouts,3)
            T.eq(d:GetMinimumWidth(),client=="era" and 1148 or 640)
            T.eq(d:GetWidthPadding(),8)
            T.eq(d:GetFixedHeight(),195)
            T.eq(d.SubText.desired,270)
            T.eq(d:GetButton4().desired,300)
            T.eq(d:GetButton1().desired,140)
            d:SetupStartDelay({StartDelay=function() return 0 end})
            T.ok(d:GetButton1():IsEnabled())
            d:Hide()
            d:OnEvent("DISPLAY_SIZE_CHANGED")
            T.eq(d.layouts,3)
        end)
        test(label.."edit fields, inserted visibility, text scripts and close callback",function()
            local d,i=dialog()
            local f=CreateFrame("Frame")
            f:Hide()
            d:SetupInsertedFrame(f)
            T.eq(f:GetParent(),d)
            T.eq(f:IsShown(),client=="forever")
            d:SetupEditBox({hasEditBox=true,editBoxInstructions="type",editBoxWidth=90,editBoxSecureText=true,
                            autoCompleteSource=5,autoCompleteArgs={9}})
            d:GetEditBox():SetText("entry")
            T.eq(d:GetEditBoxText(),"entry")
            T.eq(d.EditBox.Instructions:GetText(),"type")
            T.eq(d.EditBox.desired,90)
            T.ok(d.EditBox.secure and d.EditBox.hasAutoComplete)
            T.eq(d.EditBox.autoCompleteParams[1],9)
            i.text,i.textOnEnterScript="",function() end
            d:SetupText(d.which,"hello")
            T.eq(d:GetText(),"hello")
            T.eq(d.Text:GetScript("OnEnter"),i.textOnEnterScript)
            d:ClearTextScripts()
            T.eq(d.Text:GetScript("OnEnter"),nil)
            d:SetupText("DEATH","test")
            T.eq(d:GetText()," ")
            local closed
            i.OnCloseClicked=function(owner,data) T.ok(owner:IsShown()); closed=data end
            d:OnCloseButtonClicked()
            T.eq(closed,d.data)
            T.ok(not d:IsShown())
        end)
        test(label.."item lookup retries only matching IDs, then preserves hover overrides",function()
            local d=dialog()
            local f=d:GetItemFrame()
            f:OnLoad()
            T.ok(f:IsEventRegistered("GET_ITEM_INFO_RECEIVED"))
            local ready,displayed,hovered
            H.stub(C_Item,"GetItemInfo",function() if ready then return "Ring",nil,2,nil,nil,nil,nil,nil,nil,72 end end)
            H.stub(C_Item,"GetItemInfoInstant",function() return 123,nil,nil,nil,71 end)
            f.DisplayInfo=function(_,_,name) displayed=name end
            d.data.link,d.data.useLinkForItemInfo="item:123",true
            d.data.itemFrameOnEnter=function(owner) hovered=owner end
            d:SetupItemFrame({hasItemFrame=true},d.data)
            T.eq(f.itemID,123)
            T.eq(d.data.texture,71)
            ready=true
            f:OnEvent("GET_ITEM_INFO_RECEIVED",124)
            T.eq(f.itemID,123)
            f:OnEvent("GET_ITEM_INFO_RECEIVED",123)
            T.eq(f.itemID,nil)
            T.eq(displayed,"Ring")
            T.eq(d.data.texture,72)
            f:OnEnter()
            T.eq(hovered,f)
        end)
        if client=="forever" then
            test(label.."confirmation separates keyboard and gamepad input",function()
                local d,i=dialog()
                local gamepad=false
                H.stub(InputUtil,"IsMKBUIEnabled",function() return not gamepad end)
                H.stub(InputUtil,"IsGamepadUIEnabled",function() return gamepad end)
                H.stub(_G,"DIALOG_CONFIRMATION_PROMPT_MKB","Enter %s")
                H.stub(_G,"DIALOG_CONFIRMATION_PROMPT_GAMEPAD","Press")
                i.confirmationString="OK"
                d:SetupConfirmation(i)
                T.eq(d.ConfirmText:GetText(),"Enter OK")
                T.ok(i.requiresConfirmation and i.hasConfirmationEditBox)
                d:SetupEditBox(i)
                T.ok(d.EditBox:IsShown())
                i.hasEditBox=true
                T.raises(function() d:SetupEditBox(i) end,"assertion failed")
                gamepad=true
                d:SetupConfirmation(i)
                T.ok(d.GamepadSequence:IsShown() and not i.hasConfirmationEditBox)
                T.eq(d.ConfirmText:GetText(),"Press")
                T.eq(d:GetExtraButton(),d.ExtraButton)
            end)
        end
    end
    do
        local label="channel controls gaps: "..client.." "
        local function channels()
            utilityClient()
            local frame=Mixin(CreateFrame("Frame"),ChannelFrameMixin)
            frame.ChannelList=Mixin(CreateFrame("ScrollFrame",nil,frame),ChannelListMixin)
            frame.ChannelRoster=Mixin(CreateFrame("Frame",nil,frame),ChannelRosterMixin)
            local l,r=frame.ChannelList,frame.ChannelRoster
            local function pool(...)
                local rows={...}
                return {EnumerateActive=function()
                    local i=0
                    return function() i=i+1; return rows[i] end
                end}
            end
            local function channel(id,name,text,voice)
                local b=Mixin(CreateFrame("Button"),ChannelButtonBaseMixin)
                b:SetChannelID(id)
                b:SetChannelName(name)
                b:SetHeight(20)
                function b:ChannelSupportsText() return text end
                function b:ChannelSupportsVoice() return voice~=nil end
                function b:GetVoiceChannelID() return voice end
                function b:SetIsSelectedChannel(value) self.chosen=value end
                function b:Update() self.updated=true end
                return b
            end
            local a,b,c=channel(1,"Local",true),channel(2,"Group",false,4),channel(3,"Club",true,5)
            c.clubId,c.streamId=14,28
            l.buttons={a,b,c}
            l.textChannelButtonPool,l.voiceChannelButtonPool,l.communityChannelButtonPool=pool(a),pool(b),pool(c)
            function frame:MarkDirty(key) self.dirty=key end
            function r:ResetScrollPosition() self.resets=(self.resets or 0)+1 end
            H.stub(_G,"SetSelectedDisplayChannel",function(id) frame.last=id end)
            return frame,l,r,a,b,c
        end
        test(label.."stock selection exposes the live channel list and roster",function()
            utilityClient()
            local frame=ChannelFrame
            T.eq(frame:GetList()==frame.ChannelList,true)
            T.eq(frame:GetRoster()==frame.ChannelRoster,true)
            T.eq(frame:GetRoster():GetChannelFrame()==frame,true)
            T.eq(frame:GetList():GetChannelFrame()==frame,true)
            T.eq(frame:GetList():GetSelectedChannelButton(),nil)
            if client=="forever" then
                local row=CreateFromMixins(ChannelRosterButtonMixin)
                row:SetMemberIsOwner(true)
                T.eq(row:GetMemberChannelRank(),"owner")
                frame.ChannelList.selectedChannelButton={GetChannelRuleset=function() return Enum.ChatChannelRuleset.Mentor end}
                H.stub(ChatFrameUtil,"GetMentorChannelStatus",function(status) return status end)
                T.eq(row:GetMemberChannelRank(),"newcomer")
                row:SetMemberIsModerator(true)
                T.eq(row:GetMemberChannelRank(),"mentor")
            end
        end)
        test(label.."dirty pass refreshes selected components in order and clears pending work",function()
            local f,l,r=channels()
            local pending={list=true,rows=true,tip=true,footer=true}
            local order={}
            f.DirtyFlags={UpdateChannelList="list",UpdateRoster="rows",CheckShowTutorial="tip",RefreshFooter="footer",
                IsDirty=function(_,key) if key then return pending[key] end; return next(pending)~=nil end,
                MarkClean=function() pending={} end}
            function l:Update() order[#order+1]="list" end
            function r:Update() order[#order+1]="rows" end
            function f:FocusInitialElement() order[#order+1]="focus" end
            function f:CheckShowTutorial() order[#order+1]="tip" end
            f.footer={Refresh=function() order[#order+1]="footer" end}
            f:OnUpdate()
            f:OnUpdate()
            T.eq(table.concat(order,","),client=="era" and "list,rows,tip" or "list,focus,rows,focus,tip,footer")
        end)
        test(label.."selection skips disabled rows and prefers the next eligible channel",function()
            local f,l,r,a,b,c=channels()
            T.eq(f:GetList(),l)
            T.eq(f:GetRoster(),r)
            T.eq(l:GetButtonForCommunityStream(14,28),c)
            T.eq(l:GetButtonForTextChannelID(3),nil)
            T.eq(l:GetButtonForAnyVoiceChannel(),b)
            T.eq(l:GetButtonForVoiceChannelID(5),c)
            T.ok(l:HasChannel("Group"))
            l:SelectChannelByName("Local")
            l:SelectChannelByID(1)
            T.eq(r.resets,1)
            T.eq(f.last,1)
            b:Disable()
            T.eq(l:GetFirstAvailableChannelButton(1),c)
            f:OnChannelLeft(77,"Local")
            T.eq(l:GetSelectedChannelButton(),c)
            T.eq(f.last,3)
            T.eq(a.chosen,false)
            T.eq(c.chosen,true)
            T.eq(r.resets,3)
            T.eq(l:GetClosestNeighboringChannelButton(c),a)
            l:SetSelectedChannel(b)
            T.eq(f.last,3)
            T.same({l:GetSelectedChannelIDAndSupportsText()},{2,false})
            l:SelectChannelByID(99)
            T.eq(l:GetSelectedChannelButton(),nil)
            T.eq(f.dirty,"UpdateRoster")
        end)
        test(label.."layout measures headers and separates collapsed groups",function()
            local f,l,r,a,b=channels()
            l.collapsedStates={}
            l:SetCollapsed(9,true)
            l.Child=CreateFrame("Frame",nil,l)
            l:SetScrollChild(l.Child)
            l.ScrollBar=CreateFrame("Frame",nil,l)
            f.LeftInset=CreateFrame("Frame",nil,f)
            function r:UpdateRosterWidth() self.resized=true end
            function a:IsHeader() return true end
            l:ResetChannelButtonAnchors()
            l:AnchorChannelButton(a)
            l:AnchorChannelButton(b)
            T.eq(l:GetHeightFromActiveButtons(),42)
            l:SetHeight(41)
            l:UpdateScrollBar()
            T.ok(l:IsScrolling() and l.ScrollBar:IsShown())
            T.eq(l.Child:GetHeight(),42)
            if client=="era" then T.ok(r.resized)
            else T.eq(select(4,f.LeftInset:GetPoint(1)),20) end
            l:SetHeight(42)
            l:UpdateScrollBar()
            T.eq(l:IsScrolling(),false)
            local seen={}
            function l:AddTextChannelButton(...) seen={...} end
            H.stub(_G,"GetChannelDisplayInfo",function() return "Local",false,nil,1,2,true,9,Enum.ChatChannelType.PrivateParty end)
            if client=="forever" then
                H.stub(C_VoiceChat,"GetActiveVoiceProviderID",function() return Enum.VoiceProviderID.Discord end)
            end
            l:AddChatSystemButton(11)
            T.eq(#seen,0)
            l:SetCollapsed(9,false)
            l:AddChatSystemButton(11)
            T.eq(seen[8],client=="era" and Enum.ChatChannelType.PrivateParty or Enum.ChatChannelType.DiscordParty)
        end)
        test(label.."voice removal honors text channels and active state tracks only the selection",function()
            local f,l,r,a,b,c=channels()
            l:SetSelectedChannel(b)
            f.dirty=nil
            f:SetVoiceChannelActiveState(5,true)
            T.eq(f.dirty,nil)
            T.eq(l:GetButtonForActiveVoiceChannel(),c)
            f:SetVoiceChannelActiveState(4,true)
            T.eq(f.dirty,"UpdateRoster")
            T.eq(l:GetButtonForActiveVoiceChannel(),b)
            f:OnVoiceChannelDisplayNameChanged(4,"Team")
            T.eq(l:GetButtonForName("Team"),b)
            function b:ChannelSupportsText() return true end
            f:OnVoiceChannelRemoved(4)
            T.eq(not not b:IsRemoved(),client=="era")
            if client=="forever" then T.eq(f.dirty,"RefreshFooter") end
            f:OnClubStreamRemoved(14,28)
            T.eq(f.dirty,"UpdateChannelList")
            l:SetSelectedChannel(c)
            f.dirty=nil
            f:UpdateCommunityChannelIfSelected(13)
            T.eq(f.dirty,nil)
            f:UpdateCommunityChannelIfSelected(14)
            T.eq(f.dirty,"UpdateRoster")
        end)
        test(label.."roster identity is independent from voice flags and recycled IDs",function()
            utilityClient()
            local row=CreateFromMixins(ChannelRosterButtonMixin)
            row:SetMemberName("One")
            row:SetMemberID(12)
            row:SetMemberIsOwner(true)
            row:SetIsConnected(false)
            row:SetVoiceMemberID(4)
            row:SetVoiceChannelID(7)
            row:SetVoiceActive(false)
            row:SetVoiceEnabled(true)
            row:SetVoiceMuted(true)
            H.stub(C_VoiceChat,"IsMemberLocalPlayer",function(id,channel) return id==4 and channel==7 end)
            T.ok(row:IsLocalPlayer())
            row:SetMemberPlayerLocationFromGuid("Player-1-00000002")
            local first=row:GetMemberPlayerLocation()
            T.eq(row:IsLocalPlayer(),false)
            row:SetMemberPlayerLocationFromGuid(UnitGUID("player"))
            T.eq(row:GetMemberPlayerLocation(),first)
            T.ok(row:IsLocalPlayer())
            row:ClearVoiceInfo()
            T.eq(row:IsVoiceEnabled(),false)
            T.eq(row:IsVoiceMuted(),nil)
            T.eq(row:IsVoiceActive(),nil)
            T.eq(row:GetVoiceChannelID(),nil)
            T.eq(row:GetMemberName(),"One")
            row:OnHide()
            T.eq(row:GetMemberID(),nil)
            T.eq(row:GetMemberName(),nil)
            T.ok(row:IsMemberLeadership())
            T.eq(row:IsConnected(),false)
            row:SetMemberPlayerLocationFromGuid(nil)
            T.eq(row:IsLocalPlayer(),nil)
        end)
        test(label.."rank width and context menu follow the current roster owner",function()
            local f,l,r,a=channels()
            l:SetSelectedChannel(a)
            H.stub(_G,"ChannelFrame",f)
            local row=Mixin(CreateFrame("Button"),ChannelRosterButtonMixin)
            row.Name=row:CreateFontString(nil, nil, "GameFontNormal")
            row.Rank=row:CreateTexture()
            row.SelfMuteButton=CreateFrame("Button",nil,row)
            row.MemberMuteButton=CreateFrame("Button",nil,row)
            row:SetMemberIsOwner(true)
            row:SetMemberIsModerator(true)
            row:UpdateRankVisibleState()
            row:UpdateNameSize()
            T.ok(row.Rank:IsShown())
            T.eq(row.Name:GetWidth(),98)
            row.SelfMuteButton:Hide()
            row:UpdateNameSize()
            T.eq(row.Name:GetWidth(),113)
            row:SetMemberName("Helper")
            row:SetIsConnected(false)
            row:UpdateName()
            T.eq(row.Name:GetText(),"Helper")
            local result
            H.stub(_G,"UnitPopup_OpenMenu",function(kind,data) result={kind,data} end)
            row:OnClick("LeftButton")
            T.eq(result,nil)
            row:OnClick("RightButton")
            T.eq(result[1],"CHAT_ROSTER")
            T.eq(result[2].channelName,"Local")
            T.ok(result[2].isOffline and result[2].owner and result[2].moderator)
            if client=="forever" then T.eq(result[2].ownerFrame,row) end
        end)
        test(label.."member state updates require both channel and member match",function()
            local f,l,r,a,b=channels()
            l:SetSelectedChannel(b)
            local row=CreateFromMixins(ChannelRosterButtonMixin)
            row:SetVoiceMemberID(7)
            function row:Update() self.updates=(self.updates or 0)+1 end
            r.ScrollFrame={buttons={row}}
            r.ScrollBox={FindFrameByPredicate=function(_,fn) if fn(row) then return row end end}
            H.stub(_G,"HybridScrollFrame_GetButtons",function(scroll) return scroll.buttons end)
            r:OnVoiceChannelMemberActiveStateChanged(7,5,true)
            r:OnVoiceChannelMemberActiveStateChanged(8,4,true)
            T.eq(row.updates,nil)
            r:OnVoiceChannelMemberActiveStateChanged(7,4,true)
            T.eq(row.updates,1)
            T.eq(row:IsVoiceActive(),true)
            T.eq(r:GetChannelCountText(4,"CHANNEL_CATEGORY_GROUP"),"(4)")
            T.eq(r:GetChannelCountText(4,"CHANNEL_CATEGORY_CUSTOM"),"")
            T.eq(r:GetChannelNameText(0,"Group"),"")
        end)
    end
    if client=="forever" then
        local function viewerItem()
            local st=utilityClient()
            local item=CreateFromMixins(CooldownViewerItemMixin)
            item.cooldownInfo={spellID=51,linkedSpellIDs={52,53}}
            item.cooldownID=11
            item.refreshes=0
            function item:RefreshData() self.refreshes=self.refreshes+1 end
            function item:SetShown(value) self.shown=value end
            return item,st
        end
        test("viewer item gaps: category and aura precedence survives icon and name refresh",function()
            local item,st=viewerItem()
            item.cooldownInfo={spellCategoryID=1711}
            T.eq(item:GetSpellCategoryTooltipItemID(),5512)
            T.eq(item:GetItemLocation(),nil)
            st.character.set({bags={[0]={size=8,slots={[2]={id=5512}}}}})
            T.eq(item:GetItemLocation(),nil)
            item:ClearCachedItemLocation()
            T.eq(C_Item.GetItemID(item:GetItemLocation()),5512)
            item.cooldownInfo.lastItemIDForCategory=700
            T.eq(item:GetSpellCategoryTooltipItemID(),700)
            item.cooldownInfo.spellCategoryID=4
            T.eq(item:GetSpellCategoryTooltipItemID(),nil)
            item.Icon=UIParent:CreateTexture()
            item:OnSpellUpdateIconEvent()
            T.eq(item.Icon:GetTexture(),"Interface/ICONS/INV_POTION_114")
            item.cooldownInfo={spellID=51}
            item:SetAuraInstanceInfo({auraInstanceID=3,spellId=51,name="Applied",icon=152},"player")
            item:RefreshSpellTexture()
            T.eq(item.Icon:GetTexture(),152)
            T.eq(item:GetNameText(),"Applied")
            item:SetTotemData({name="Totem"})
            T.eq(item:GetNameText(),"Totem")
            item:ClearTotemData()
            item:ClearAuraInstanceInfo()
            H.stub(C_Spell,"GetSpellTexture",function(id) return id,12,13 end)
            H.stub(C_Spell,"GetSpellName",function(id) return "Spell"..id end)
            T.eq(item:GetSpellTexture(),13)
            T.eq(item:GetNameText(),"Spell51")
            T.eq(item:BuildFilterString(),"Spell51")
        end)
        test("viewer item gaps: visual data tracks independent sources and clears across reuse",function()
            local item=viewerItem()
            item:ClearVisualDataSource()
            T.eq(item:IsUsingVisualDataSource_Any(),false)
            item:AddVisualDataSource_Item()
            item:AddVisualDataSource_EditMode()
            T.ok(item:HasVisualDataSource_Item())
            T.eq(item:IsUsingVisualDataSource_Spell(),false)
            T.ok(item:IsUsingVisualDataSource_Any())
            for _,kind in ipairs({"Charges","Cooldown","Aura"}) do
                item:ClearVisualDataSource()
                item["AddVisualDataSource_"..kind](item)
                T.ok(item:IsUsingVisualDataSource_Spell())
                T.eq(item:HasVisualDataSource_Charges(),kind=="Charges")
                T.eq(item:HasVisualDataSource_Item(),false)
                T.eq(item.wasSetFromEditMode,false)
            end
        end)
        test("viewer item gaps: only matching aura, category, override and bag changes refresh",function()
            local item=viewerItem()
            item:OnCooldownViewerSpellOverrideUpdatedEvent(99,54)
            item:OnUnitAuraAddedEvent({addedAuras={{sourceUnit="target",spellId=52}}})
            item:OnBagUpdateCooldownEvent()
            T.eq(item.refreshes,0)
            item:OnCooldownViewerSpellOverrideUpdatedEvent(51,54)
            T.eq(item:GetSpellID(),54)
            item:OnUnitAuraAddedEvent({addedAuras={{sourceUnit="player",spellId=52},{sourceUnit="player",spellId=53}}})
            T.eq(item:GetLinkedSpell(),52)
            T.eq(item.refreshes,2)
            item:SetAuraInstanceInfo({spellId=52,auraInstanceID=101},"target")
            item:OnUnitAuraRemovedEvent()
            T.eq(item:GetAuraSpellInstanceID(),nil)
            T.eq(item:GetLinkedSpell(),nil)
            item:OnSpellUpdateCooldownEvent(51,51)
            T.eq(item.refreshes,4)
            function item:RefreshCooldownOnly() self.partial=true end
            item:OnSpellUpdateCooldownEvent(82,83,nil,Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY)
            T.ok(item.partial)
            item.cooldownInfo.equipSlot=13
            item:OnBagUpdateCooldownEvent()
            T.eq(item.refreshes,5)
        end)
        test("viewer item gaps: scan player first, prefer linked active effects and invalidate per frame",function()
            local item=viewerItem()
            local rows={player={{spellId=52,expirationTime=0,auraInstanceID=1},{spellId=51,expirationTime=0,auraInstanceID=2}},
                target={{spellId=53,expirationTime=0,auraInstanceID=3}}}
            local calls=0
            H.stub(_G,"UnitExists",function() return true end)
            H.stub(_G,"UnitIsFriend",function(_,unit) return unit=="player" end)
            H.stub(C_UnitAuras,"GetUnitAuras",function(unit,filter)
                T.eq(filter,unit=="player" and "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" or "HARMFUL|PLAYER")
                calls=calls+1
                return rows[unit]
            end)
            item:RefreshAuraInstance()
            T.eq(item:GetAuraSpellInstanceID(),1)
            T.eq(item:GetAuraDataUnit(),"player")
            rows.player={}
            item:RefreshAuraInstance()
            T.eq(calls,1)
            CooldownViewer_MarkAuraCacheDirty()
            item:RefreshAuraInstance()
            T.eq(item:GetAuraSpellInstanceID(),3)
            T.eq(item:GetAuraDataUnit(),"target")
            rows.target={{spellId=51,expirationTime=9}}
            T.eq(item:GetUnitRelatedAuraInfo("target",10),nil)
            rows.target={}
            CooldownViewer_MarkAuraCacheDirty()
            item:RefreshAuraInstance()
            T.eq(item:GetAuraSpellInstanceID(),nil)
            T.eq(item:GetAuraDataUnit(),nil)
        end)
        test("viewer item gaps: totem cache chooses longest expiration and refreshes preferred slot",function()
            local item,st=viewerItem()
            st.character.set({player={totemSlots=3,totems={
                {name="One",start=4,duration=5,modRate=1,spellID=51},
                {name="Two",start=4,duration=10,modRate=1.5,spellID=51},
                {name="Three",start=4,duration=15,modRate=1,spellID=90}}}})
            local _,_,_,_,_,rate,id=GetTotemInfo(2)
            T.eq(rate,1.5)
            T.eq(id,51)
            local count,read=0,GetTotemInfo
            H.stub(_G,"GetTotemInfo",function(slot)
                count=count+1
                return read(slot)
            end)
            local rows=item:GetCurrentPlayerTotemCache()
            T.eq(rows[1],nil)
            T.eq(rows[2].expirationTime,14)
            item:OnPlayerTotemUpdateEvent(2,51)
            item:RefreshTotemData()
            T.eq(item:GetTotemSlot(),2)
            T.eq(count,3)
            item:OnPlayerTotemUpdateEvent(3,0)
            item:OnPlayerTotemUpdateEvent(2,0)
            T.eq(item.refreshes,2)
            CooldownViewer_MarkTotemCacheDirty()
            item:GetCurrentPlayerTotemCache()
            T.eq(count,6)
        end)
        test("viewer item gaps: alert fields support grouping, validation and playback order",function()
            local item=viewerItem()
            local events,status=Enum.CooldownViewerAlertEventType,Enum.CooldownViewerAddAlertStatus
            local a=CooldownViewerAlert_Create(Enum.CooldownViewerAlertType.Sound,events.Available,997)
            local b=CooldownViewerAlert_Assign({},a)
            T.eq(CooldownViewerAlert_GetAlertStatus(a),status.Success)
            T.ok(CooldownViewerAlert_Matches(a,b))
            CooldownViewerAlert_SetType(b,9999)
            T.eq(CooldownViewerAlert_GetAlertStatus(b),status.InvalidAlertType)
            CooldownViewerAlert_SetType(b,Enum.CooldownViewerAlertType.Visual)
            CooldownViewerAlert_SetEvent(b,9999)
            T.eq(CooldownViewerAlert_GetAlertStatus(b),status.InvalidEventType)
            CooldownViewerAlert_SetEvent(b,events.Available)
            CooldownViewerAlert_SetPayload(b,998)
            T.eq(CooldownViewerAlert_GetType(b),Enum.CooldownViewerAlertType.Visual)
            T.eq(CooldownViewerAlert_GetPayload(b),998)
            local played={}
            H.stub(_G,"CooldownViewerSettings",{GetLayoutManager=function()
                return {GetAlerts=function(_,id) T.eq(id,11) return {a,b} end}
            end})
            H.stub(_G,"CooldownViewerAlert_PlayAlert",function(owner,name,alert,channel)
                T.eq(owner,item)
                T.eq(name,"Example")
                T.eq(channel,"Gameplay SFX")
                played[#played+1]=alert[3]
            end)
            function item:GetNameText() return "Example" end
            item:RefreshAlerts()
            T.ok(item:NeedsOnUpdateRegistration())
            item.availableAlertTriggerTime,item.allowAvailableAlert=6,true
            item:OnUpdate(0,6)
            item:OnUpdate(0,7)
            T.same(played,{997,998})
            T.eq(item.refreshes,1)
            item:ResetCooldownData()
            T.eq(item:NeedsOnUpdateRegistration(),nil)
        end)
        test("viewer item gaps: pandemic window triggers once, ends inclusively and clears on target change",function()
            local item=viewerItem()
            local icon={Show=function(self) self.visible=true end}
            local viewer={}
            function viewer:SetupPandemicStateFrameForItem(owner) T.eq(owner,item) return icon end
            function viewer:HidePandemicStateFrame(frame) frame.visible=false end
            function viewer:RegisterItemFrameForOnUpdate(owner) self.registered=owner end
            function viewer:UnregisterItemFrameForOnUpdate() self.registered=nil end
            item:SetViewerFrame(viewer)
            local events={}
            function item:TriggerAlertEvent(event) events[#events+1]=event end
            function item:CanTriggerAlertType() return true end
            H.stub(C_UnitAuras,"GetRefreshCarryOverDuration",function() return 4 end)
            T.eq(item:CheckSetPandemicAlertTriggerTime({auraInstanceID=6,expirationTime=20},8),true)
            T.eq(item:GetPandemicAlertTriggerTime(),16)
            T.eq(viewer.registered,item)
            item:AddChargeGainedAlertTime(1,17)
            item:OnUpdate(0,16)
            T.ok(icon.visible)
            item:SetPandemicAlertTriggerTime(17,16,20)
            item:OnUpdate(0,17)
            item:TriggerAuraAppliedAlert()
            item:TriggerAuraRemovedAlert()
            local t=Enum.CooldownViewerAlertEventType
            T.same(events,{t.PandemicTime,t.ChargeGained,t.OnAuraApplied,t.OnAuraRemoved})
            item:CheckPandemicTimeDisplay(20)
            T.ok(icon.visible)
            item:SetLinkedSpell(52)
            item:OnNewTarget()
            T.eq(icon.visible,false)
            T.eq(viewer.registered,nil)
            T.eq(item:GetLinkedSpell(),nil)
            T.eq(item:IsActive(),false)
        end)
    end
    if client == "era" then
        test("container refresh gaps: era reverse slot IDs, filtered items and empty slots", function()
            utilityClient()
            OpenBackpack()
            local f, item = ContainerFrame1, ContainerFrame1Item1
            T.eq(item:GetID(), f.size)
            local info = {iconFileID=55, stackCount=3, itemID=88, isLocked=true, isReadable=true, isFiltered=true}
            H.stub(C_Container, "GetContainerItemInfo", function(bag, slot)
                if bag == 0 and slot == f.size then return info end
            end)
            ContainerFrame_UpdateAll()
            T.eq(item.hasItem, 1)
            T.eq(tonumber(item.Count:GetText()), 3)
            T.ok(item.readable and item.searchOverlay:IsShown())
            T.ok(not item.JunkIcon:IsShown() and not item.BattlepayItemTexture:IsShown())
            T.eq(item.isExtended, false)
            T.eq(ContainerFrame1Item2.hasItem, nil)
            f:Hide()
            info = nil
            ContainerFrame_UpdateAll()
            T.eq(item.hasItem, 1)
            ContainerFrame_Update(f)
            T.eq(item.hasItem, nil)
            T.ok(not item.searchOverlay:IsShown() and not ContainerFrame1Item1Cooldown:IsShown())
            ContainerFrameItemButton_SetForceExtended(item, true)
            T.ok(item.isExtended and item.ExtendedOverlay:IsShown() and not item:IsMouseEnabled())
            ContainerFrameItemButton_SetForceExtended(item, false)
            T.ok(not item.isExtended and not item.ExtendedOverlay:IsShown() and item:IsMouseEnabled())
        end)
    else
        test("container refresh gaps: forever lookup separates combined bag slots and skips closed frames", function()
            local st = utilityClient()
            st.character.state().bags[1] = {size = 6, slots = {}}
            OpenBag(1)
            local row, owner = ContainerFrameUtil_GetItemButtonAndContainer(1, 2)
            T.ok(owner == ContainerFrameUtil_GetShownFrameForID(1))
            T.eq(row:GetBagID(), 1)
            T.eq(row:GetID(), 2)
            T.eq(ContainerFrameUtil_GetItemButtonAndContainer(1, 7), nil)
            H.stub(C_Container, "GetContainerItemInfo", function(bag, slot)
                if bag == 1 and slot == 2 then return {iconFileID=55, stackCount=3, isReadable=true, isFiltered=true} end
            end)
            ContainerFrame_UpdateAll()
            T.eq(row.hasItem, 1)
            T.eq(row.matchesSearch, false)
            T.ok(row.readable and row:IsShown())
            T.eq(tonumber(row.Count:GetText()), 3)
            local updates = 0
            H.stub(owner, "Update", function() updates = updates + 1 end)
            ContainerFrame_UpdateAll()
            T.eq(updates, 1)
            CloseBag(1)
            ContainerFrame_UpdateAll()
            T.eq(updates, 1)
            T.eq(ContainerFrameUtil_GetItemButtonAndContainer(1, 2), nil)
            OpenBag(1)
            EventRegistry:TriggerEvent("USE_COMBINED_BAGS_CHANGED", true)
            local a, combined = ContainerFrameUtil_GetItemButtonAndContainer(1, 2)
            local b, backpack = ContainerFrameUtil_GetItemButtonAndContainer(0, 2)
            T.eq(combined, ContainerFrameCombinedBags)
            T.eq(backpack, combined)
            T.ok(a ~= b and a:GetBagID() == 1 and b:GetBagID() == 0)
        end)
    end
    local function sceneControls()
        utilityClient()
        local scene=Mixin(CreateFrame("ModelScene"),ModelSceneMixin)
        local camera=CameraRegistry:CreateCameraByType("OrbitCamera")
        camera:SetOwningScene(scene)
        camera:OnAdded()
        scene.activeCamera=camera
        local f=CreateFrame("Frame",nil,UIParent,"ModelSceneControlFrameTemplate")
        f:SetModelScene(scene)
        return f,scene,camera
    end
    test("scene controls gaps: " .. client .. " button initialization, anchoring and zoom availability",function()
        local f,scene,camera=sceneControls()
        T.eq(f.zoomOutButton.zoomAmount,-1)
        T.eq(f.rotateLeftButton.rotationIncrement,.05)
        T.eq(f.zoomInButton.Icon:GetAtlas(),"common-icon-zoomin")
        T.eq(f.resetButton.Icon:GetAtlas(),"common-icon-undo")
        f:Show()
        T.same({f:GetSize()},{132,32})
        local left=f.rotateLeftButton
        local point,relative,anchor,x,y=left:GetPoint()
        T.eq(relative,f.zoomOutButton)
        T.same({point,anchor,x,y},{"LEFT","RIGHT",-6,0})
        camera:SetMaxZoomDistance(camera:GetMinZoomDistance())
        f:UpdateLayout()
        T.ok(not f.zoomInButton:IsShown() and not f.zoomOutButton:IsShown())
        T.eq(f:GetWidth(),80)
        f:SetZoomIncrement(2)
        f:SetRotateIncrement(.2)
        f.enableReset=false
        f:OnLoad()
        f:UpdateLayout()
        T.eq(f:GetWidth(),54)
        T.eq(f.zoomOutButton.zoomAmount,-2)
        T.eq(left.rotationIncrement,.2)
        T.ok(not f.resetButton:IsShown())
        f:SetModelScene(nil)
        T.eq(left.modelScene,nil)
        T.eq(f.zoomInButton.modelScene,nil)
    end)
    test("scene controls gaps: " .. client .. " click, press, release and reset reach the scene",function()
        local f,scene,camera=sceneControls()
        local sounds={}
        H.stub(_G,"PlaySound",function(id) sounds[#sounds+1]=id end)
        f:Show()
        f.zoomInButton:OnClick()
        T.ok(math.abs(camera:GetZoomPercent()-.4)<1e-6)
        f.zoomOutButton:OnClick()
        T.eq(camera:GetZoomPercent(),.5)
        local right=f.rotateRightButton
        right:OnMouseDown()
        T.eq(f.buttonDown,right)
        T.eq(scene.yawDirection,"right")
        T.eq(scene.increment,.05)
        right:OnMouseUp()
        T.eq(f.buttonDown,nil)
        T.eq(scene.yawDirection,nil)
        if client=="forever" then
            local yaw=camera:GetYaw()
            f.rotateLeftButton:OnSmartNavClick()
            T.eq(camera:GetYaw(),yaw+.25)
            right:RotateStep()
            T.eq(camera:GetYaw(),yaw)
        end
        local reset
        scene.Reset=function(owner) reset=owner end
        f.resetButton:OnClick()
        T.eq(reset,scene)
        T.eq(#sounds,4)
        T.eq(sounds[4],SOUNDKIT.IG_INVENTORY_ROTATE_CHARACTER)
    end)
    test("scene controls gaps: " .. client .. " hover alpha and tooltip preference",function()
        local f=sceneControls()
        f:OnEnter()
        T.eq(f:GetAlpha(),1)
        f:OnLeave()
        T.eq(f:GetAlpha(),128/255)
        H.stub(_G,"GetAppropriateTooltip",function() return GameTooltip end)
        local title,body
        H.stub(_G,"GameTooltip_SetTitle",function(_,text) title=text end)
        H.stub(_G,"GameTooltip_AddBodyLine",function(_,text) body=text end)
        local z=f.zoomInButton
        z.tooltip,z.tooltipText="Near","Wheel"
        SetCVar("UberTooltips",1)
        z:OnEnter()
        T.ok(GameTooltip:IsShown())
        T.eq(title,"Near")
        T.eq(body,"Wheel")
        z:OnLeave()
        T.ok(not GameTooltip:IsShown())
        T.eq(f:GetAlpha(),128/255)
        SetCVar("UberTooltips",0)
        z:OnEnter()
        T.ok(not GameTooltip:IsShown())
        T.eq(f:GetAlpha(),1)
    end)
    if client=="era" then
        test("bank slot purchase uses the configured next price and only changes an open bank", function()
            ok(9, function(ctx)
                ctx.character({ money = 70 })
                ctx.state({ bank = { open = true, purchasedSlots = 1, maxSlots = 3, slotCosts = { [2] = 40, [3] = 50 } } })
                local events = W.watch("BANKFRAME_CLOSED", "PLAYERBANKBAGSLOTS_CHANGED", "PLAYER_MONEY")
                T.eq(GetFirstBagBankSlotIndex(), 28)
                T.eq(GetBankSlotCost(GetNumBankSlots()), 40)
                PurchaseSlot()
                PurchaseSlot()
                T.eq(GetMoney(), 30)
                T.eq(GetNumBankSlots(), 2)
                T.eq(GetBankSlotCost(GetNumBankSlots()), 50)
                CloseBankFrame()
                CloseBankFrame()
                ctx.advance(0)
                T.same(events, { "PLAYER_MONEY", "PLAYERBANKBAGSLOTS_CHANGED", "BANKFRAME_CLOSED" })
                ctx.character({ money = 100 })
                PurchaseSlot()
                T.eq(GetMoney(), 100)
                T.eq(GetNumBankSlots(), 2)
                ctx.state({ bank = { open = true, purchasedSlots = 2, maxSlots = 3 } })
                T.eq(GetBankSlotCost(GetNumBankSlots()), 0)
                PurchaseSlot()
                T.eq(GetNumBankSlots(), 2)
                ctx.state({ bank = { open = true, purchasedSlots = 2, maxSlots = 2, slotCosts = { [3] = 50 } } })
                PurchaseSlot()
                T.eq(GetNumBankSlots(), 2)
                T.eq(GetMoney(), 100)
            end, ERA)
        end)
        test("bank button gaps: era item refresh updates texture, lock, filtering and cooldown",function()
            utilityClient()
            local frame=CreateFrame("Frame")
            frame:SetID(-1)
            local b=CreateFrame("Button","CTBankSlot",frame,"BankItemButtonGenericTemplate")
            b:SetID(2)
            local texture,locked=123,true
            H.stub(_G,"BankButtonIDToInvSlotID",function(id) return id+40 end)
            H.stub(_G,"GetInventoryItemTexture",function(_,id) if id==42 then return texture end end)
            H.stub(_G,"GetInventoryItemCount",function() return 7 end)
            H.stub(_G,"IsInventoryItemLocked",function(id) return id==42 and locked end)
            H.stub(C_Container,"GetContainerItemInfo",function(bag,id)
                if texture and bag==-1 and id==2 then return {itemID=11,quality=2,isFiltered=true} end
            end)
            H.stub(C_Container,"GetContainerItemCooldown",function() return 3,10,0 end)
            BankFrameItemButton_Update(b)
            T.eq(b.hasItem,1)
            T.eq(b.icon:GetTexture(),123)
            T.eq(tonumber(b.Count:GetText()),7)
            T.ok(b.searchOverlay:IsShown() and b.icon:IsDesaturated())
            T.eq((b.icon:GetVertexColor()),.4)
            texture,locked=nil,false
            BankFrameItemButton_Update(b)
            T.ok(not b.hasItem and not b.icon:IsShown() and not b.searchOverlay:IsShown())
            T.ok(not b.icon:IsDesaturated() and not b.IconQuestTexture:IsShown())
        end)
        test("bank button gaps: era unpurchased bank bags retain disabled state",function()
            utilityClient()
            local b=CreateFrame("Button","CTBankBag",BankFrame,"BankItemButtonBagTemplate")
            b:SetID(6)
            H.stub(_G,"BankButtonIDToInvSlotID",function(id,bag) return bag and id+60 end)
            H.stub(_G,"GetInventoryItemTexture",function() end)
            H.stub(_G,"GetInventorySlotInfo",function(name) if name=="Bag6" then return 66,777 end end)
            H.stub(_G,"GetInventoryItemCooldown",function() return 0,0,0 end)
            H.stub(_G,"IsInventoryItemLocked",function() return false end)
            H.stub(_G,"GetNumBankSlots",function() return 1 end)
            b.icon:SetDesaturated(true)
            BankFrameItemButton_Update(b)
            T.eq(b.icon:GetTexture(),777)
            T.ok(b.icon:IsShown() and b.icon:IsDesaturated() and not b.hasItem)
            H.stub(_G,"GetNumBankSlots",function() return 2 end)
            BankFrameItemButton_UpdateLocked(b)
            T.ok(not b.icon:IsDesaturated())
        end)
        test("bank button gaps: era keyring visibility and bag column scaling",function()
            utilityClient()
            H.stub(_G,"IsKeyRingEnabled",function() return true end)
            SetCVar("showKeyring",1)
            KeyRingButton:Hide()
            MainMenuBar_UpdateKeyRing()
            T.ok(KeyRingButton:IsShown())
            T.eq((select(4,MainMenuBarPerformanceBarFrame:GetPointByName("BOTTOMRIGHT"))),-235)
            H.stub(EditModeUtil,"GetRightActionBarWidth",function() return 24 end)
            H.stub(_G,"GetScreenHeight",function() return 500 end)
            H.stub(_G,"GetScreenWidth",function() return 800 end)
            H.stub(BankFrame,"IsShown",function() return false end)
            ContainerFrame1.bags={"ContainerFrame1","ContainerFrame2","ContainerFrame3"}
            for i=1,3 do _G["ContainerFrame"..i]:SetHeight(200) end
            UpdateContainerFrameAnchors()
            T.eq((select(4,ContainerFrame1:GetPointByName("BOTTOMRIGHT"))),-20)
            T.eq((select(3,ContainerFrame2:GetPointByName("BOTTOMRIGHT"))),"TOPRIGHT")
            T.eq((select(4,ContainerFrame3:GetPointByName("BOTTOMRIGHT"))),-212)
            H.stub(BankFrame,"IsShown",function() return true end)
            H.stub(BankFrame,"GetRight",function() return 750 end)
            UpdateContainerFrameAnchors()
            T.eq(ContainerFrame3:GetScale(),.75)
        end)
    else
        test("bank button gaps: forever bank item identity, quest state and empty refresh",function()
            utilityClient()
            local b=CreateFrame("ItemButton",nil,UIParent,"BankItemButtonTemplate")
            local data={iconFileID=42,quality=1,stackCount=6,itemID=8,isLocked=true,isFiltered=true}
            H.stub(C_Container,"GetContainerItemInfo",function(bag,id) if bag==13 and id==2 then return data end end)
            H.stub(C_Container,"GetContainerItemQuestInfo",function() return data and {questID=3,isActive=false} or {} end)
            H.stub(C_Container,"GetContainerItemCooldown",function() return 0,0,0 end)
            b:Init(Enum.BankType.Account,13,2)
            T.eq(b:GetBankTabID(),13)
            T.same({b:GetItemLocation():GetBagAndSlot()},{13,2})
            T.eq(b.Background:GetAtlas(),"warband-bank-slot")
            T.eq(b.icon:GetTexture(),42)
            T.ok(b.icon:IsShown() and b.icon:IsDesaturated() and b.IconQuestTexture:IsShown())
            T.eq(tonumber(b.Count:GetText()),6)
            data=nil
            b:Refresh()
            T.ok(not b.icon:IsShown() and not b.IconQuestTexture:IsShown())
        end)
        test("bank button gaps: forever tab selection, filtered overlay and dirty redraw",function()
            utilityClient()
            local p=Mixin(CreateFrame("Frame"),BankPanelMixin)
            H.stub(_G,"BankPanel",p)
            local calls={}
            p.TriggerEvent=function(_,event,id) calls[#calls+1]={event,id} end
            p.purchasedBankTabData={{ID=15,icon=33,name="Gear"},{ID=16,icon=40}}
            p:SelectFirstAvailableTab()
            p:SelectTab(15)
            T.same(calls,{{"NewBankTabSelected",15}})
            T.eq(p:GetSelectedTabData().name,"Gear")
            H.stub(C_Container,"IsContainerFiltered",function(id) return id==15 end)
            local t=CreateFrame("Button",nil,p,"BankPanelTabTemplate")
            t:Init(p:GetSelectedTabData())
            T.ok(t.SelectedTexture:IsShown() and t.SearchOverlay:IsShown())
            t:SetEnabledState(false)
            T.ok(t.Icon:IsDesaturated() and not t.SelectedTexture:IsShown())
            local row={Refresh=function() calls[#calls+1]="redraw" end}
            p.itemButtonPool={GetNumActive=function() return 1 end,EnumerateActive=function() return next,{[row]=true} end}
            p:MarkDirty()
            p:MarkDirty()
            p:GetScript("OnUpdate")(p)
            T.eq(calls[2],"redraw")
            T.eq(p:GetScript("OnUpdate"),nil)
        end)
        test("bank button gaps: forever combined bag identity and extended slots",function()
            utilityClient()
            local frame=CreateFrame("Frame")
            frame:SetID(4)
            frame.IsCombinedBagContainer=function() return true end
            local b=CreateFrame("ItemButton",nil,frame,"ContainerFrameItemButtonTemplate")
            H.stub(C_Container,"GetContainerNumSlots",function() return 10 end)
            b:Initialize(frame,0,12)
            T.same({b:GetSlotAndBagID()},{12,0})
            T.ok(b:IsCombined() and b:ShouldUseBagIconForEmptySlot())
            T.ok(b:IsExtended() and b.extendedFrame:IsShown() and not b:IsMouseEnabled())
            b:Initialize(frame,1,6)
            T.ok(not b:IsExtended() and not b.extendedFrame:IsShown() and b:IsMouseEnabled())
            b:SetReadable(true)
            T.ok(b:IsReadable())
            b:SetHasItem(true)
            T.eq(b:HasItem(),1)
            b:UpdateCooldown(false)
            T.ok(not b:HasItem() and not b.Cooldown:IsShown())
        end)
    end
    if client=="forever" then
        test("prompted binding gaps: forever icon selector footer order and ownership",function()
            utilityClient()
            local popup=Mixin(CreateFrame("Frame"),IconSelectorPopupFrameTemplateMixin)
            local ok=0
            popup.ConfirmIcon=function() ok=ok+1 end
            popup:SetupGamepad()
            local footer=popup.iconSelectorFooter
            T.ok(footer and footer.inputLegend)
            T.eq(#footer.promptedBindingsActive,3)
            T.eq(footer.inputLegend:GetParent(),popup)
            T.ok(not footer.inputLegend:IsShown())
            local confirm=footer.promptedBindingsActive[2]
            T.eq(confirm:GetKeyForIndex(1),GAMEPAD_FACE_TOP)
            T.eq(confirm.promptFrame:GetPromptTextControl().FontString:GetText(),FRAME_ACTION_CONFIRM)
            footer:ShowAndActivateBindings()
            T.ok(footer.inputLegend:IsShown() and GamepadMode.IsBindingGroupActive(footer.bindings))
            local old=footer.bindings
            old.functions[2].func(true)
            old.functions[2].func(false)
            T.eq(ok,1)
            EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
            T.ok(footer.bindings~=old and not GamepadMode.IsBindingGroupActive(old))
            footer:HideAndDeactivateBindings()
            T.ok(not footer.inputLegend:IsShown() and not GamepadMode.IsBindingGroupActive(footer.bindings))
            local hidden=footer.bindings
            EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
            T.eq(footer.bindings,hidden)
        end)
        test("prompted binding gaps: forever context priority, display fallback and hidden callbacks",function()
            utilityClient()
            local g=GamepadSharedUtility
            local f=g.CreatePromptedBindingFooter(CreateFrame("Frame"),"Priorities")
            local enabled=false
            local calls={}
            local first=g.CreatePromptedBinding(GAMEPAD_FACE_BOTTOM,function() calls[#calls+1]="first" end,"A")
            first:AddButtonContext("item")
            first:AddCondition(function() return enabled end)
            first:SetLabelFunction(function() return "Pick" end)
            local second=g.CreatePromptedBinding(GAMEPAD_FACE_BOTTOM,function() calls[#calls+1]="second" end,"B")
            second:AddButtonContext("other")
            second:SetVisibilityType(PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE)
            f:AddPromptedBindings({first,second})
            local hidden=f:AddFunctionBinding(GAMEPAD_FACE_LEFT,function() calls[#calls+1]="hidden" end)
            f:Finalize()
            T.eq(f.promptedBindingsActive[1],first)
            T.ok(first:ShouldShowFooterBinding() and not first:IsFooterConditionMet())
            T.ok(first.promptFrame.ControlDescText:GetAlpha()<.51)
            T.ok(not hidden:ShouldShowFooterBinding())
            f:ShowAndActivateBindings()
            first:TriggerBinding(1,true)
            T.eq(#calls,0)
            local button=CreateFrame("Button")
            button.buttonContext="other"
            H.stub(SmartNavigation,"currentButton",button)
            SmartNavigation:TriggerEvent("SelectedButtonUpdated")
            T.eq(f.promptedBindingsActive[1],second)
            T.eq(first.promptFrame,second.promptFrame)
            T.eq(second.promptFrame.ControlDescText.FontString:GetText(),"B")
            second:TriggerBinding(1,true)
            hidden:TriggerBinding(1,true)
            button.buttonContext,enabled="item",true
            SmartNavigation:TriggerEvent("SelectedButtonEnabledStateChanged")
            T.eq(f.promptedBindingsActive[1],first)
            T.eq(first.promptFrame.ControlDescText.FontString:GetText(),"Pick")
            first:TriggerBinding(1,true)
            T.same(calls,{"second","hidden","first"})
            f:HideAndDeactivateBindings()
        end)
        test("prompted binding gaps: forever tap, held release and overbound cancellation",function()
            utilityClient()
            local events,timer={}
            local function add(v) return function() events[#events+1]=v end end
            H.stub(C_Timer,"NewTimer",function(t,fn)
                T.eq(t,.4)
                timer={run=fn,Cancel=function(self) self.cancelled=true end}
                return timer
            end)
            local p=GamepadSharedUtility.CreateTapOrHoldPromptedBinding(GAMEPAD_FACE_TOP,.4,
                add("tap"),add("held"),"Hold",add("down"),add("up"),add("lost"))
            T.ok(p:IsHoldPrompt() and p:IsFooterHoldPrompt())
            p:TriggerBinding(1,true)
            p:TriggerBinding(1,false)
            T.ok(timer.cancelled)
            p:TriggerBinding(1,true)
            timer.run()
            p:TriggerBinding(1,false)
            p:TriggerBinding(1,true)
            p:OnOverbound(1)
            T.ok(timer.cancelled and not p.footerBinding.holdTimer[1])
            T.same(events,{"down","tap","down","held","up","down","lost"})
        end)
        test("prompted binding gaps: forever paired prompts, wrapping, custom frames and suspend lock",function()
            utilityClient()
            local g=GamepadSharedUtility
            local owner=CreateFrame("Frame")
            owner:SetWidth(24)
            local f=g.CreatePromptedBindingFooter(owner,"Pair")
            local seen={}
            local pair=g.CreateDoublePromptedBinding(GAMEPAD_SHOULDER_LEFT,GAMEPAD_SHOULDER_RIGHT,
                function() seen[#seen+1]="L" end,function() seen[#seen+1]="R" end,"Move")
            pair:SetButtonEventsHandled(GAMEPAD_BUTTON_ANY_UP)
            local custom=CreateFrame("Frame")
            local allowed=true
            local row=pair:AddCustomPromptBinding({frame=custom,conditions=function() return allowed end,
                visibilityType=PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE})
            pair:AddCustomPromptFunction(row,{bindingFunctions=function() seen[#seen+1]="custom" end})
            f:AddPromptedBinding(pair)
            f:AddStandardBackPrompt()
            f:SetAlignmentType(PromptedBindingFooterMixin.ALIGNMENT_TYPE.RIGHT)
            f:SetOverflowType(PromptedBindingFooterMixin.OVERFLOW_TYPE.WRAP)
            f:SetAnchorOffsets(3,-5)
            f:UseWideBackground()
            f:Finalize()
            T.ok(not custom:IsShown())
            f:ShowAndActivateBindings()
            T.ok(custom:IsShown())
            T.eq(pair:GetInputIconTemplate().name,"StandardTwoIcon")
            T.eq(pair.promptFrame:GetInputIconControl(2).mappedButtonKey,GAMEPAD_SHOULDER_RIGHT)
            T.eq(pair.promptFrame:GetIconDividerControl(1).mappedButtonKey,GAMEPAD_PROMPT_DIVIDER_SLASH)
            T.eq(f.inputLegend:GetWidth(),24)
            T.eq(f.inputLegend:GetHeight(),79)
            T.eq((f.inputLegend:GetPoint()),"TOPRIGHT")
            T.ok(not f.inputLegend.promptContainerFrame.backgroundBorder:IsShown())
            f.bindings.functions[1].func(true)
            f.bindings.functions[1].func(false)
            f.bindings.functions[2].func(false)
            T.same(seen,{"custom","L","R"})
            allowed=false
            f:Refresh()
            T.ok(not custom:IsShown())
            g.ShowAndLockSuspendFooterOnFrame(owner)
            T.eq(g.IsSuspendFooterLocked(),owner)
            T.ok(g.IsSuspendFooterShown())
            g.SetIgnoreSuspendFooter()
            T.ok(not g.IsSuspendFooterShown())
            g.ClearIgnoreSuspendFooter()
            g.HideAndUnlockSuspendFooter()
            T.ok(not g.IsSuspendFooterLocked())
            f:HideAndDeactivateBindings()
        end)
        test("prompted binding gaps: forever hold starts and stops on the legend icon",function()
            local st=utilityClient()
            H.clock(st)
            local g=GamepadSharedUtility
            local f=g.CreatePromptedBindingFooter(CreateFrame("Frame"),"HoldFixture")
            local b=g.CreateTapOrHoldPromptedBinding(GAMEPAD_FACE_TOP,.3,nil,nil,"Hold")
            f:AddPromptedBinding(b)
            f:Finalize()
            local icon=b.promptFrame:GetInputIconControl(1)
            T.ok(icon.isHoldAction)
            b:TriggerBinding(1,true)
            T.ok(icon.HoldAnim:IsPlaying() and icon.LoadBar:IsShown() and not icon.HoldIndicator:IsShown())
            b:TriggerBinding(1,false)
            T.ok(not icon.HoldAnim:IsPlaying())
            icon:OnHoldAnimStopped()
            T.ok(not icon.LoadBar:IsShown() and icon.HoldIndicator:IsShown())
        end)
        test("prompted binding gaps: forever more-actions owner and callback sequence",function()
            utilityClient()
            local p=GamepadSharedUtility.CreateMoreActionsPromptedBinding(GAMEPAD_FACE_LEFT)
            local owner=CreateFrame("Frame")
            local trace={}
            p:SetMoreActionsMenuOwnerRegion(function() return owner end)
            p:SetMenuOpeningCallback(function() trace[#trace+1]="opening" end)
            p:SetMenuOpenedCallback(function() trace[#trace+1]="opened" end)
            p:SetMenuClosedCallback(function() trace[#trace+1]="closed" end)
            p:AddMoreActionsEntry("Skip",function() end,function() return false end)
            p:AddTwoStateMoreActionsEntry("On","Off",function() end,function() return false end)
            p:AddMoreActionsRedEntry("Red",function() end)
            p:AddMoreActionsSearchEntry("Search",function() end)
            local menu={SetClosedCallback=function(self,fn) self.close=fn end}
            local function entry(_,label) trace[#trace+1]=label end
            H.stub(MenuUtil,"CreateContextMenu",function(target,fn)
                T.eq(target,owner)
                fn(target,{SetTag=entry,CreateButton=entry,CreateRedHighlightButton=entry,CreateSearchEntry=entry})
                return menu
            end)
            p:TriggerBinding(1,true)
            menu.close()
            T.same(trace,{"opening","MORE_CONTEXT_ACTIONS","Off","Red","Search","opened","closed"})
        end)
    end
    test("queue control gaps: "..client.." minimize state, callbacks and client-specific restore",function()
        utilityClient()
        local m=Mixin(CreateFrame("Frame"),MaximizeMinimizeButtonFrameMixin)
        m.MaximizeButton,m.MinimizeButton=CreateFrame("Button",nil,m),CreateFrame("Button",nil,m)
        local calls={}
        m:SetOnMinimizedCallback(function() calls[#calls+1]="min" end)
        m:SetOnMaximizedCallback(function() calls[#calls+1]="max" end)
        m:SetMinimizedCVar("expandBagBar")
        SetCVar("expandBagBar",true)
        m:OnShow()
        T.ok(m.MaximizeButton:IsShown() and not m.MinimizeButton:IsShown())
        m:Maximize()
        T.same(calls,{"min","max"})
        T.ok(not GetCVarBool("expandBagBar") and m.MinimizeButton:IsShown())
        if client=="forever" then
            m:OnLoad()
            T.eq(m:GetWidth(),28)
            m:Minimize(true,true)
            T.ok(m:IsMinimized() and not GetCVarBool("expandBagBar"))
            m:OnShow()
            T.ok(m:IsMinimized())
            m:SkipResetOnShow(true)
            m:OnShow()
            T.eq(#calls,2)
            m:SkipResetOnShow(false)
            m:OnShow()
            T.ok(not m:IsMinimized())
            local b=Mixin(CreateFrame("Button",nil,m),UIPanelCloseButtonDefaultAnchorsMixin)
            b:SetPoint("CENTER")
            b:OnLoad()
            T.eq(b:GetWidth(),28)
            T.eq(b:GetNumPoints(),1)
            local point,_,_,x,y=b:GetPoint()
            T.same({point,x,y},{"TOPRIGHT",0,3})
        end
    end)
    if client=="forever" then
        local function queueFixture()
            local q={leader=true,size=1,mode=Enum.PartyPlaylistEntry.SoloGameMode,mask=15,updates=0}
            local handlers={
                IsPartyLeader=function() return q.leader end,GetPartySize=function() return q.size end,
                IsAloneInWoWLabsParty=function() return q.size==1 end,
                GetPartyPlaylistEntry=function() return q.mode end,
                SetPartyPlaylistEntry=function(id) q.mode=id; return not q.reject end,
                CanEnterMatchmaking=function() return not q.blocked end,
                IsPlayerReady=function() return q.ready end,
                SetPlayerReady=function(ready) q.ready=ready end,
                GetAutoQueueOnLogout=function() return q.auto,q.autoMode end,
                SetAutoQueueOnLogout=function(value) q.auto=value end,
            }
            for key,fn in pairs(handlers) do H.stub(C_WoWLabsMatchmaking,key,fn) end
            H.stub(C_GameRules,"GetCurrentEventRealmQueues",function() return q.mask end)
            H.stub(C_Glue,"IsOnGlueScreen",function() return q.glue or false end)
            local parent=CreateFrame("Frame")
            parent.Update=function() q.updates=q.updates+1 end
            local s=CreateFrame("Frame",nil,parent,"QueueTypeSettingsFrameTemplate")
            s:OnShow()
            return q,s,s.QueueContainer
        end
        test("queue control gaps: forever leader choice, fallback order and event cleanup",function()
            utilityClient()
            local q,s,c=queueFixture()
            local notified=0
            EventRegistry:RegisterCallback("MatchmakingQueueType.PlayerUpdatedPartyList",function() notified=notified+1 end,s)
            T.ok(s:IsEventRegistered("CLIENT_FEATURE_STATUS_CHANGED"))
            T.ok(c.Solo:IsSelected() and s:IsSelectionActive())
            c.Duo:OnClick()
            T.eq(q.mode,1)
            T.eq(c.Duo.Icon:GetAtlas(),c.Duo.queueTypeIconSelected)
            T.eq(notified,1)
            q.size=3
            s:OnEvent("CLIENT_FEATURE_STATUS_CHANGED")
            T.ok(not c.Duo:IsEnabled() and not c.Solo:IsEnabled())
            T.eq(q.mode,3)
            q.mask=Enum.EventRealmQueues.PlunderstormTrio
            s:UpdateButtons()
            T.eq(q.mode,2)
            T.ok(c.Trio:IsSelected())
            s.useLocalPlayIndex=true
            q.mask,q.size=15,1
            s:UpdateButtons()
            c.Solo:OnClick()
            T.eq(s:GetQueueType(),0)
            T.eq(q.mode,2)
            T.eq(notified,3)
            q.leader,q.glue,q.size=false,true,2
            s:UpdateButtons()
            T.ok(not c.Duo:IsShown() and not c.Trio:IsShown() and not s:IsSelectionActive())
            q.leader=true
            s:OnHide()
            T.ok(not s:IsEventRegistered("CLIENT_FEATURE_STATUS_CHANGED"))
            c.Duo:OnClick()
            T.eq(s:GetQueueType(),0)
        end)
        test("queue control gaps: forever delayed ready cancels after party size changes",function()
            utilityClient()
            local q,s,c=queueFixture()
            local r=Mixin(CreateFrame("Button",nil,s),QueueReadyButtonMixin)
            s.GameReadyButton=r
            q.blocked,q.auto,q.autoMode,q.glue=true,true,1,true
            r:OnShow()
            T.ok(not r:IsEnabled())
            r:OnEvent("GLUES_RESUMED")
            T.ok(not q.auto and s.useLocalPlayIndex)
            T.eq(s:GetQueueType(),1)
            q.size,q.blocked=2,false
            r:OnEvent("LOBBY_MATCHMAKER_PARTY_UPDATE")
            T.ok(r:IsEnabled() and not q.ready and not s.useLocalPlayIndex)
            c.Duo:OnClick()
            r:OnClick()
            T.ok(q.ready)
            r:Update()
            T.eq(r:GetText(),CANCEL)
            LeaveQueueButtonMixin.OnClick({})
            T.eq(q.ready,false)
            T.eq(q.updates,2)
            r:OnHide()
            T.ok(not r:IsEventRegistered("GLUES_RESUMED"))
        end)
        test("queue control gaps: forever role counts, decline priority and popup deadline",function()
            local st=utilityClient()
            H.clock(st)
            local p=Mixin(CreateFrame("Frame"),PVPReadyPopupMixin)
            H.stub(_G,"PVPReadyPopup",p)
            p:SetWidth(306)
            p.RolelessButton=Mixin(CreateFrame("Frame",nil,p,"PvpRoleButtonWithCountTemplate"),PvpRolelessButtonMixin)
            p.RolelessButton:OnLoad()
            p:OnLoad()
            local roles={{role="TANK",totalRole=1,totalAccepted=1,totalDeclined=0},
                {role="HEALER",totalRole=0},{role="DAMAGER",totalRole=3,totalAccepted=2,totalDeclined=0}}
            p:OnEvent("PVP_ROLE_POPUP_SHOW",{roles=roles})
            T.eq(p.RolePool:GetNumActive(),2)
            T.eq(p:GetCenterOffsetBasedOffNumRoles(roles),87)
            T.eq(p.lastRole.StatusIcon:GetAtlas(),READY_CHECK_WAITING_TEXTURE)
            T.eq(p.lastRole.Texture:GetAtlas(),GetIconForRole("DAMAGER",false))
            T.eq(p.lastRole.Count:GetText(),PLAYERS_FOUND_OUT_OF_MAX:format(2,3))
            roles[3].totalAccepted=3
            p.lastRole:Setup(roles[3])
            T.eq(p.lastRole.StatusIcon:GetAtlas(),READY_CHECK_READY_TEXTURE)
            roles[3].totalDeclined=1
            p.lastRole:Setup(roles[3])
            T.eq(p.lastRole.StatusIcon:GetAtlas(),READY_CHECK_NOT_READY_TEXTURE)
            p:OnEvent("PVP_ROLE_POPUP_HIDE",{roles={},totalNumPlayers=5,numPlayersAccepted=4,numPlayersDeclined=1})
            T.eq(p.RolePool:GetNumActive(),0)
            T.ok(p.RolelessButton:IsShown() and p.RolelessButton.StatusIcon:IsShown())
            T.ok(p:GetScript("OnUpdate"))
            st.advance(5)
            p:OnUpdate()
            T.ok(p:IsShown())
            st.advance(.1)
            p:OnUpdate()
            T.ok(not p:IsShown() and not p:GetScript("OnUpdate"))
        end)
        test("queue control gaps: forever side tab size, press offset, glow and custom release",function()
            utilityClient()
            local t=CreateFrame("Frame",nil,UIParent,"LargeSideTabButtonTemplate")
            local art=C_Texture.GetAtlasInfo("common-sidetab")
            T.same({t:GetSize()},{art.width,art.height-5})
            local function offsets()
                local _,_,_,x,y=t.Icon:GetPoint()
                return {x,y}
            end
            T.same(offsets(),{-4,0})
            t:OnMouseDown("LeftButton")
            T.same(offsets(),{-3,-1})
            local releases={}
            t:SetCustomOnMouseUpHandler(function(owner,key,inside)
                T.eq(owner,t)
                releases[#releases+1]={key,inside}
            end)
            t:OnMouseUp("LeftButton",false)
            t:OnMouseUp("RightButton",true)
            T.same(offsets(),{-4,0})
            T.same(releases,{{"LeftButton",false},{"RightButton",true}})
            t.activeAtlas,t.inactiveAtlas="common-sidetab-selected","common-sidetab"
            t:SetFillToInterior(true,38)
            t:SetChecked(true)
            T.ok(t.SelectedTexture:IsShown())
            T.eq(t.Icon:GetWidth(),38)
            T.eq(t.Icon:GetAtlas(),"common-sidetab-selected")
            t:SetChecked(false)
            T.ok(not t.SelectedTexture:IsShown())
            t:SetTabGlowAnimationPlaying(true)
            T.ok(t:IsTabGlowAnimationPlaying())
            t:SetTabGlowAnimationPlaying(false)
            T.ok(not t:IsTabGlowAnimationPlaying())
            t.tooltipText="Side tab"
            t:OnEnter()
            T.ok(GetAppropriateTooltip():IsShown())
            t:OnLeave()
            T.ok(not GetAppropriateTooltip():IsShown())
        end)
        test("queue control gaps: forever server queue time, client fallback and hidden stop",function()
            local st=utilityClient()
            H.clock(st)
            local start=0
            H.stub(C_WoWLabsMatchmaking,"GetInQueueTimeStart",function() return start end)
            local m=Mixin(CreateFrame("Frame"),MatchmakingQueueFrameMixin)
            m.TimerTimeText,m.QueueSquadSize=m:CreateFontString(nil, nil, "GameFontNormal"),m:CreateFontString(nil, nil, "GameFontNormal")
            m.QueueTimerSpinner={QueueSizeIcon=m:CreateTexture()}
            m:OnLoad()
            m:ResetTimer()
            st.advance(1)
            T.eq(m.currentTimeInQueue,1)
            T.ok(m.TimerTimeText:GetText())
            start=500
            st.advance(1)
            T.eq(m.currentTimeInQueue,math.floor(GetTime()-.5))
            m:SetWaiting(true)
            T.ok(not m.TimerTimeText:IsShown())
            m:SetSquadSize(Enum.PartyPlaylistEntry.DuoGameMode)
            T.eq(m.QueueSquadSize:GetText(),WOWLABS_FIND_GAME_DUO)
            m:Hide()
            local t=m.currentTimeInQueue
            st.advance(2)
            T.eq(m.currentTimeInQueue,t)
        end)
    end
    local function diminishRows()
        return {
            {category=2,name="Stun",icon=22,rulesets={[2]=true}},
            {category=0,name="Root",rulesets={[2]=true}},
            {category=1,name="Taunt",rulesets={[1]=true}},
        }
    end
    test("diminish tray gaps: "..client.." fixture order, rulesets, input validation and reset",function()
        local st=utilityClient()
        local rows=diminishRows()
        st.capi.set({spellDiminish={supported=true,categories=rows}})
        local c=C_SpellDiminish
        T.ok(c.IsSystemSupported())
        rows[1].name="modified"
        T.eq(#c.GetAllSpellDiminishCategories(),3)
        local pvp=c.GetAllSpellDiminishCategories(Enum.SpellDiminishRuleset.PvP)
        T.same(pvp,{{category=2,name="Stun",icon=22},{category=0,name="Root"}})
        pvp[1].icon=44
        T.eq(c.GetSpellDiminishCategoryInfo(2).icon,22)
        T.eq(c.GetSpellDiminishCategoryInfo(7),nil)
        T.eq(c.ShouldTrackSpellDiminishCategory(1,1),true)
        T.eq(c.ShouldTrackSpellDiminishCategory(1,2),false)
        T.raises(function() st.capi.set({spellDiminish={supported=true,categories={rows[1],rows[1]}}}) end,"duplicate")
        T.eq(c.GetSpellDiminishCategoryInfo(2).name,"Stun")
        st.capi.set({spellDiminish={supported=false}})
        T.eq(c.IsSystemSupported(),false)
        T.eq(c.GetSpellDiminishCategoryInfo(2),nil)
        if client=="era" then T.eq(SpellDiminishStatusTrayMixin,nil) end
        st.capi.set({spellDiminish=false})
        local stop=H.recordEmptyCalls(st,{"@tests/test_level9_core.lua"})
        T.eq(c.IsSystemSupported(),false)
        T.eq(#c.GetAllSpellDiminishCategories(2),0)
        T.eq(c.GetSpellDiminishCategoryInfo(0),nil)
        T.eq(c.ShouldTrackSpellDiminishCategory(0,2),false)
        local calls=stop()
        T.eq(#calls,4)
        for _,row in ipairs(calls) do T.ok(row.defaulted) end
    end)
    if client=="forever" then
        local updated="UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED"
        local function diminish()
            local st=utilityClient()
            H.clock(st)
            local categories=diminishRows()
            st.capi.set({spellDiminish={supported=true,categories=categories}})
            local tray=CreateFrame("Frame",nil,UIParent,"SpellDiminishStatusTrayTemplate")
            tray:SetUnit("arena1")
            return st,tray
        end
        local function update(tray,category,duration,immune,unit)
            tray:GetScript("OnEvent")(tray,updated,unit or "arena1",{category=category,
                startTime=GetTime(), duration=duration, isImmune=immune or false, showCountdown=duration>0})
        end
        test("diminish tray gaps: unit, ruleset and category filters preserve item order",function()
            local _,tray=diminish()
            T.eq(tray.spellDiminishRuleset,Enum.SpellDiminishRuleset.PvP)
            T.ok(tray:IsEventRegistered(updated))
            T.eq(tray:GetWidth(),30)
            T.eq(tray:GetHeight(),30)
            update(tray,2,7,false,"arena2")
            update(tray,1,7)
            update(tray,5,7)
            T.eq(#tray.trayItemOrder,0)
            update(tray,0,7,true)
            update(tray,2,9)
            update(tray,0,8,false)
            T.same(tray.trayItemOrder,{0,2})
            T.eq(tray:GetWidth(),56)
            local root,stun=tray:GetActiveTrayItemForCategory(0),tray:GetActiveTrayItemForCategory(2)
            T.eq(root:GetCategoryName(),"Root")
            T.eq(root.Icon:GetTexture(),"Interface\\Icons\\INV_Misc_QuestionMark")
            T.eq(stun.Icon:GetTexture(),22)
            T.eq(stun.ImmunityIndicator:GetFrameLevel(),stun.Cooldown:GetFrameLevel()+1)
            T.eq(root.ImmunityIndicator:IsShown(),false)
            T.ok(stun.Cooldown:GetReverse())
            T.same({root.Cooldown:GetCooldownTimes()},{1000,8000})
            T.eq(select(2,stun:GetPoint(1)),root)
            tray:Hide()
            T.ok(not tray:IsEventRegistered(updated))
            T.eq(tray.trayItemPool:GetNumActive(),0)
            T.eq(root.Cooldown:GetScript("OnCooldownDone"),nil)
            T.eq(root:GetNumPoints(),0)
        end)
        test("diminish tray gaps: refresh cancels original deadline and reanchors survivors",function()
            local st,tray=diminish()
            update(tray,2,2,true)
            update(tray,0,10)
            local item=tray:GetActiveTrayItemForCategory(2)
            T.ok(item.ImmunityIndicator:IsShown())
            st.advance(1)
            update(tray,2,4)
            st.advance(1.5)
            T.eq(tray:GetActiveTrayItemForCategory(2),item)
            st.advance(2.6)
            T.eq(tray:GetActiveTrayItemForCategory(2),nil)
            T.same(tray.trayItemOrder,{0})
            local root=tray:GetActiveTrayItemForCategory(0)
            T.eq(select(2,root:GetPoint(1)),tray)
            update(tray,2,0,true)
            T.eq(tray:GetActiveTrayItemForCategory(2),item)
            T.same({item.Cooldown:GetCooldownTimes()},{0,0})
            st.advance(8)
            T.same(tray.trayItemOrder,{2})
        end)
        test("diminish tray gaps: preview preserves real categories and clears only preview rows",function()
            local st,tray=diminish()
            update(tray,0,2)
            local real=tray:GetActiveTrayItemForCategory(0)
            tray:SetIsInEditMode(true)
            tray:SetIsInEditMode(true)
            T.same(tray.trayItemOrder,{0,2})
            local preview=tray:GetActiveTrayItemForCategory(2)
            T.ok(preview.isEditModePreview)
            T.eq(preview.Icon:GetTexture(),"Interface\\Icons\\INV_Misc_QuestionMark")
            tray:SetIsInEditMode(false)
            T.eq(tray:GetActiveTrayItemForCategory(0),real)
            T.eq(preview.isEditModePreview,nil)
            T.same(tray.trayItemOrder,{0})
            H.stub(C_CVar,"GetCVarBool",function(key) return key~="spellDiminishPVPEnemiesEnabled" end)
            tray:UpdateShownState()
            T.ok(not tray:IsShown())
            H.stub(EditModeManagerFrame,"IsEditModeActive",function() return true end)
            tray:Show()
            T.ok(tray:IsInEditMode())
            st.advance(3)
            T.same(tray.trayItemOrder,{2,0})
        end)
        test("companion choice gaps: slot access, delayed unseen state and sorted options",function()
            local st=utilityClient()
            H.clock(st)
            local saved,combat,distance=0,false,nil
            H.stub(DelvesCompanionConfigurationFrame,"playerCompanionID",17)
            H.stub(DelvesCompanionConfigurationFrame,"unseenCuriosAcknowledged",false)
            H.stub(C_PartyInfo,"IsDelveInProgress",function() return true end)
            H.stub(_G,"ClosestUnitPosition",function(id) T.eq(id,207283); return nil,nil,distance end)
            H.stub(_G,"UnitAffectingCombat",function() return combat end)
            H.stub(C_DelvesUI,"GetTraitTreeForCompanion",function(id) T.eq(id,17); return 99 end)
            H.stub(C_DelvesUI,"GetCurioNodeForCompanion",function(kind,id)
                T.eq(kind,Enum.CurioType.Utility)
                T.eq(id,17)
                return 55
            end)
            H.stub(C_Traits,"GetConfigIDByTreeID",function() return 42 end)
            local node={type=Enum.TraitNodeType.Selection,entryIDs={3,5},activeEntry={entryID=3},isVisible=true,conditionIDs={7}}
            H.stub(C_Traits,"GetNodeInfo",function() return node end)
            H.stub(C_Traits,"GetEntryInfo",function(_,id) return {definitionID=id,conditionIDs={}} end)
            H.stub(C_Traits,"GetDefinitionInfo",function(id) return {spellID=id,overriddenSpellID=id==3 and 9 or nil} end)
            H.stub(C_Traits,"GetConditionInfo",function() return {tooltipText="Locked until rank 2"} end)
            H.stub(C_Spell,"GetSpellInfo",function(id) return {name=id==9 and "Zeta" or "Alpha",iconID=id+100} end)
            H.stub(C_DelvesUI,"GetUnseenCuriosBySlotType",function() return {5} end)
            H.stub(C_DelvesUI,"SaveSeenCuriosBySlotType",function(kind,ids)
                T.eq(kind,Enum.CompanionConfigSlotTypes.Utility)
                T.same(ids,{3,5})
                saved=saved+1
            end)
            local b=CreateFrame("Button",nil,UIParent,"CompanionConfigSlotTemplate")
            b.type="Utility"
            b:OnShow()
            T.eq(b:GetSelectionNodeID(),55)
            T.eq(b.Label:GetText(),DELVES_CONFIG_SLOT_UTILITY_CURIO)
            T.eq(b:HasSelectionAndInfo().spellID,9)
            T.eq(b.Value:GetText(),"Zeta")
            T.ok(b.NewLabel:IsShown())
            b:CheckToggleAllowed()
            T.eq(b.tooltipError,DELVES_ERR_MUST_USE_SUPPLIES)
            combat=true
            b:CheckToggleAllowed()
            T.eq(b.tooltipError,ERR_NOT_IN_COMBAT)
            combat,distance=false,10
            st.advance(.5)
            T.eq(saved,0)
            local provider=b.OptionsList.ScrollBox:GetDataProvider()
            T.eq(provider:GetSize(),2)
            T.eq(provider:Find(1).name,"Alpha")
            T.ok(provider:Find(1).isUnseen and provider:Find(2).selected)
            T.eq(b.OptionsList:GetHeight(),2*C_XMLUtil.GetTemplateInfo("CompanionConfigListButtonTemplate").height)
            b.OptionsList:Hide()
            b:OnMouseDown()
            T.ok(b.OptionsList:IsShown())
            st.advance(.49)
            T.eq(saved,0)
            st.advance(.02)
            T.eq(saved,1)
            b:OnMouseDown()
            T.ok(not b.OptionsList:IsShown() and not b.NewLabel:IsShown())
            node.isVisible=false
            b:Refresh()
            T.ok(not b:IsEnabled())
            T.eq(b.Value:GetText(),"Locked until rank 2")
            b:OnHide()
            T.ok(not b:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
        end)
        test("companion choice gaps: list commits only ready selections and preserves role art",function()
            utilityClient()
            local b=Mixin(CreateFrame("Button"),CompanionConfigSlotTemplateMixin)
            b.type="Role"
            b.configID=11
            b.selectionNodeInfo={type=Enum.TraitNodeType.SubTreeSelection,entryIDs={19},activeEntry={entryID=19}}
            H.stub(C_Traits,"GetEntryInfo",function() return {subTreeID=2} end)
            H.stub(C_Traits,"GetSubTreeInfo",function() return {name="Healer",description="Restores health",iconElementID="role-heal"} end)
            b:BuildSelectionNodeOptions()
            T.eq(b:HasActiveEntry(),19)
            T.eq(b:HasSelectionAndInfo().atlas,"role-heal")
            local list=CreateFrame("Frame")
            local row=Mixin(CreateFrame("Button",nil,CreateFrame("Frame",nil,CreateFrame("Frame",nil,list))),CompanionConfigListButtonMixin)
            row.data={configID=11,selectionNodeID=5,entryID=19}
            local ready,committed=false,0
            H.stub(_G,"ClosestUnitPosition",function() return nil,nil,5 end)
            H.stub(_G,"UnitAffectingCombat",function() return false end)
            H.stub(C_PartyInfo,"IsDelveInProgress",function() return false end)
            H.stub(C_Traits,"SetSelection",function(...) T.same({...},{11,5,19}); return true end)
            H.stub(C_Traits,"IsReadyForCommit",function() return ready end)
            H.stub(C_Traits,"CommitConfig",function(id) return id==11 end)
            EventRegistry:RegisterCallback("CompanionConfigListButton.Commit",function() committed=committed+1 end,row)
            row:OnClick()
            T.eq(committed,0)
            ready=true
            row:OnClick()
            T.eq(committed,1)
            T.ok(not list:IsShown())
        end)
        test("companion choice gaps: ability sorting, twelve rows per page and cached unlocks",function()
            utilityClient()
            local a=Mixin(CreateFrame("Frame"),DelvesCompanionAbilityListFrameMixin)
            local p=Mixin(CreateFrame("Frame",nil,a),DelvesCompanionAbilityListPagingControlsMixin)
            a.DelvesCompanionAbilityListPagingControls=p
            a.ButtonsParent,a.CompanionAbilityListBackground=CreateFrame("Frame",nil,a),a:CreateTexture()
            a.DelvesCompanionRoleDropdown={options={}}
            p.NextPageButton,p.PrevPageButton=CreateFrame("Button",nil,p),CreateFrame("Button",nil,p)
            p.PageText=p:CreateFontString(nil, nil, "GameFontNormal")
            p:Init()
            a:ClearButtons()
            T.ok(a.buttons and a.buttons.nodeIDs)
            a:SetConfigID(9)
            T.eq(a:GetConfigID(),9)
            H.stub(C_DelvesUI,"GetPlayerCompanionPDEID",function() return 5 end)
            H.stub(_G,"GetCVarTableValue",function() return {[1]=1} end)
            for i=13,1,-1 do
                local b=CreateFrame("Frame",nil,a)
                b.index,b.nodeID=i,i
                b.NewGlow=b:CreateTexture()
                b.NewGlow:Hide()
                table.insert(a.buttons,b)
            end
            a:Refresh(true,true)
            T.eq(a.buttons[1].index,1)
            T.ok(a.buttons[1].NewGlow:IsShown())
            T.eq(p.maxPages,2)
            T.ok(a.buttons[12]:IsShown() and not a.buttons[13]:IsShown())
            T.eq((a.buttons[2]:GetPoint()),"LEFT")
            a:OnMouseWheel(-1)
            T.eq(p.currentPage,2)
            T.ok(not a.buttons[1]:IsShown() and a.buttons[13]:IsShown())
            T.ok(not p.NextPageButton:IsEnabled() and p.PrevPageButton:IsEnabled())
            p.PrevPageButton:GetScript("OnClick")()
            T.eq(p.currentPage,1)
        end)
        test("companion choice gaps: role menu sorts labels, previews and rolls back",function()
            utilityClient()
            local parent=CreateFrame("Frame")
            local d=Mixin(CreateFrame("DropdownButton",nil,parent),DelvesCompanionRoleDropdownMixin)
            H.stub(C_DelvesUI,"GetRoleNodeForCompanion",function() return 80 end)
            H.stub(C_DelvesUI,"GetRoleSubtreeForCompanion",function(kind)
                if kind==Enum.CompanionRoleType.Heal then return 21 end
                if kind==Enum.CompanionRoleType.Tank then return 22 end
            end)
            parent.GetAndCacheNodeInfo=function(_,id) T.eq(id,80); return {entryIDs={2,1}} end
            parent.GetAndCacheEntryInfo=function(_,id) return {subTreeID=id+20} end
            parent.GetAndCacheSubTreeInfo=function(_,id) return {name=id==21 and "Healer" or "Tank",isActive=id==22} end
            local trace,rows={},{}
            parent.SetSelection=function(_,node,id) trace[#trace+1]={node,id} end
            parent.Refresh=function(_,skip) trace[#trace+1]={"refresh",skip} end
            parent.RollbackConfig=function(_,owner,force) trace[#trace+1]={owner==d,force} end
            d.SetupMenu=function(self,init)
                init(self,{SetTag=function(_,tag) T.eq(tag,"MENU_DELVES_ABILITY_LIST") end,
                    CreateRadio=function(_,label,selected,choose,opt)
                        rows[#rows+1]={label=label,selected=selected,choose=choose,opt=opt}
                    end})
            end
            d:Refresh()
            T.eq(rows[1].opt.name,"Healer")
            T.eq(rows[1].opt.iconAtlas,"ui-lfg-roleicon-healer-micro-raid")
            T.ok(rows[2].selected(rows[2].opt))
            rows[2].choose(rows[2].opt)
            rows[1].choose(rows[1].opt)
            T.same(trace,{{80,1},{"refresh",true},{true,true}})
            T.ok(rows[1].selected(rows[1].opt))
        end)
        test("companion choice gaps: split widget ordering and consolidated relayout",function()
            utilityClient()
            local calls={}
            local c={Layout=function() calls[#calls+1]="layout" end}
            H.stub(_G,"DefaultWidgetLayout",function(container,rows,skip,keep)
                local ids={}
                for _,w in ipairs(rows) do ids[#ids+1]=w.widgetID end
                calls[#calls+1]={container.verticalAnchorPoint,ids,skip,keep}
            end)
            local rows={{widgetID=1,orderIndex=7},{widgetID=2,widgetType=Enum.UIWidgetVisualizationType.SpellDisplay},
                {widgetID=3,orderIndex=9},{widgetID=4,orderIndex=9}}
            PlayerChoice_WidgetsLayout(c,rows,false)
            T.same(calls,{{"TOP",{2},true},{"BOTTOM",{4,3,1},true,true},"layout"})
            T.eq(c.heightPadding,20)
            calls={}
            PlayerChoice_WidgetsLayout(c,rows,true)
            T.same(calls,{{"TOP",{1,2,3,4},true},"layout"})
            T.eq(c.heightPadding,nil)
        end)
        test("companion choice gaps: player option setup, widget attachment and aligned heights",function()
            utilityClient().loadPlayerChoiceUI()
            local parent=Mixin(CreateFrame("Frame"),PlayerChoiceFrameMixin)
            H.stub(_G,"PlayerChoiceFrame",parent)
            parent:ResetPlayerChoiceOptionHeightData()
            parent.choiceInfo={objectGUID="unit",keepOpenAfterChoice=true}
            local option=Mixin(CreateFrame("Frame"),PlayerChoiceBaseOptionTemplateMixin)
            local section=Mixin(CreateFrame("Frame"),PlayerChoiceBaseOptionAlignedSectionMixin)
            section:SetHeight(32)
            section.alignedSectionKey="HeaderSection"
            option.AlignedSections={section}
            option.OptionText=CreateFrame("Frame",nil,option,"PlayerChoiceBaseOptionTextTemplate")
            option.OptionText:SetUseHTML(false)
            local widgets=CreateFrame("Frame",nil,option)
            option.WidgetContainer=widgets
            widgets:SetHeight(10)
            local info={description="Options",uiTextureKit="blue",widgetSetID=2}
            local attached,buttons
            widgets.RegisterForWidgetSet=function(_,id,layout,init,unit) attached={id,type(layout),type(init),unit} end
            widgets.UnregisterForWidgetSet=function() attached=nil end
            option.OptionButtonsContainer={Setup=function(_,data,layout,owner) buttons={data==info,layout,owner==option} end}
            option.Layout=function(self) self:SetHeight(100+widgets:GetHeight()) end
            option:OnLoad()
            option:Setup(info,"fallback",{playerChoiceLayout=7,soloOption=true})
            T.eq(option:GetTextureKit(),"blue")
            T.eq(option:GetItemQualityForRarity(Enum.PlayerChoiceRarity.Epic),Enum.ItemQuality.Epic)
            T.eq(option.OptionText.String:GetText(),"Options")
            T.eq(option.OptionText.String:GetWidth(),196)
            T.same(buttons,{true,7,true})
            T.same(attached,{2,"function","function",{unit="unit",isGuid=true}})
            T.eq(parent:GetPlayerChoiceOptionHeightData().HeaderSection,32)
            parent:GetPlayerChoiceOptionHeightData().HeaderSection=40
            option:AlignSections()
            T.eq(section:GetHeight(),40)
            option:SetMinHeight(290)
            T.eq(option:GetHeight(),439)
            option:Reset()
            T.eq(widgets:GetHeight(),1)
            option:OnHide()
            T.eq(attached,nil)
        end)
    end
    test("bank tab gaps: "..client.." XML selector initializes and replaces scroll data",function()
        utilityClient()
        local s=CreateFrame("Frame",nil,UIParent,"ScrollBoxSelectorTemplate")
        s:SetSelectionsArray({21,22,23})
        s:OnShow()
        T.ok(s.initialized)
        T.eq(s.ScrollBox:GetDataProvider():GetSize(),3)
        s:SetSelectionsArray({31})
        T.eq(s.ScrollBox:GetDataProvider():GetSize(),1)
        T.eq(s:GetSelection(1),31)
    end)
    test("bank tab gaps: "..client.." selector callback order, grid selection and setup",function()
        utilityClient()
        local s=Mixin(CreateFrame("Frame"),SelectorMixin,ScrollBoxSelectorMixin)
        local b=Mixin(CreateFrame("Button"),SelectorButtonMixin)
        b.SelectedTexture,b.Icon=b:CreateTexture(),b:CreateTexture()
        local scrolled
        s.ScrollBox={
            EnumerateFrames=function() return ipairs({b}) end,
            ScrollToElementDataIndex=function(_,index,align) scrolled={index,align} end,
            SetDataProvider=function(_,data) s.provider=data end,
        }
        s:SetCustomButtonHeight(26)
        T.eq(s:GetButtonWidth(),26)
        s:SetCustomPadding(1,2,3,4,5,6)
        T.same({s:GetPadding()},{1,2,3,4,5,6})
        s:SetSelectionsArray({101,202})
        s:SetSetupCallback(function(button,_,icon) button:SetIconTexture(icon) end)
        s:RunSetup(b,2)
        T.eq(b:GetIconTexture(),202)
        T.eq(b:GetSelection(),202)
        s.initialized=true
        s:UpdateSelections()
        T.eq(s.provider:GetSize(),2)
        local called
        s:SetSelectedCallback(function(index,icon) called={index,icon,s:GetSelectedIndex()} end)
        s:SetSelectedIndex(1)
        T.ok(not b.SelectedTexture:IsShown())
        b:OnClick()
        T.same(called,{2,202,1})
        T.ok(b.SelectedTexture:IsShown())
        s:ScrollToSelectedIndex()
        T.same(scrolled,{2,ScrollBoxConstants.AlignCenter})
    end)
    if client=="forever" then
        test("bank tab gaps: forever tab lifecycle, right-click order and purchase suppression",function()
            utilityClient()
            local p=Mixin(CreateFrame("Frame"),CallbackRegistrantMixin,BankPanelMixin)
            H.stub(_G,"BankPanel",p)
            p:OnLoad()
            local calls={}
            p.RefreshBankPanel=function() calls[#calls+1]="refresh" end
            p.TabSettingsMenu={TriggerEvent=function(_,event,id) calls[#calls+1]={event,id} end}
            local b=CreateFrame("Button",nil,p,"BankPanelTabTemplate")
            b:Init({ID=12,name="Trade",icon=7})
            b:OnShow()
            T.ok(b:IsEventRegistered("INVENTORY_SEARCH_UPDATE"))
            b:OnClick("RightButton")
            T.same(calls,{{"OpenTabSettingsRequested",12},"refresh"})
            T.eq(p:GetSelectedTabID(),12)
            T.ok(b.SelectedTexture:IsShown())
            b:Init({ID=-1})
            b:OnClick("RightButton")
            T.eq(#calls,3)
            T.eq(calls[3],"refresh")
            b:OnHide()
            T.ok(not b:IsEventRegistered("INVENTORY_SEARCH_UPDATE"))
        end)
        test("bank tab gaps: forever expansion and filter help with purchase tab excluded",function()
            utilityClient()
            local t=Mixin(CreateFrame("Button"),BankPanelTabMixin)
            local lines={}
            H.stub(_G,"GameTooltip_SetTitle",function(_,name) lines[#lines+1]=name end)
            H.stub(_G,"GameTooltip_AddNormalLine",function(_,line,wrap) lines[#lines+1]={line,wrap} end)
            H.stub(_G,"GameTooltip_AddInstructionLine",function(_,line) lines[#lines+1]=line end)
            t.tabData={ID=12,name="Equipment",depositFlags=Enum.BagSlotFlags.ExpansionCurrent+Enum.BagSlotFlags.ClassEquipment}
            t:OnEnter()
            T.same(lines,{"Equipment",{BANK_TAB_EXPANSION_ASSIGNMENT:format(BANK_TAB_EXPANSION_FILTER_CURRENT)},
                {BANK_TAB_DEPOSIT_ASSIGNMENTS:format(BAG_FILTER_EQUIPMENT),true},BANK_TAB_TOOLTIP_CLICK_INSTRUCTION})
            t:OnLeave()
            T.ok(not GameTooltip:IsShown())
            t.tabData.ID=-1
            t:OnEnter()
            T.eq(#lines,4)
        end)
        test("bank tab gaps: forever icon edit, selection and provider release",function()
            utilityClient()
            local p=Mixin(CreateFrame("Frame"),CallbackRegistrantMixin,BankPanelMixin)
            H.stub(_G,"BankPanel",p)
            p:OnLoad()
            p.purchasedBankTabData={{ID=13,name="Trade",icon=QUESTION_MARK_ICON,tabNameEditBoxHeader="Name",depositFlags=0},
                {ID=14,name="Gear",icon=222,tabNameEditBoxHeader="Set",depositFlags=0}}
            local m=CreateFrame("Frame",nil,p,"BankPanelTabSettingsMenuTemplate")
            p.TabSettingsMenu=m
            T.eq(m:GetHeight(),594)
            local box,selector=m.BorderBox,m.IconSelector
            local btn=box.SelectedIconArea.SelectedIconButton
            local provider=m:RefreshIconDataProvider()
            T.ok(provider)
            T.eq(m:RefreshIconDataProvider(),provider)
            local released=0
            provider.GetNumIcons=function() return 2 end
            provider.GetIndexOfIcon=function(_,icon) if icon==222 then return 2 end end
            provider.GetIconByIndex=function(_,i) return 111*i end
            provider.Release=function() released=released+1 end
            m.selectedTabData=p.purchasedBankTabData[1]
            m:OnShow()
            T.eq(m:GetNewTabName(),"Trade")
            T.eq(selector:GetSelectedIndex(),1)
            T.eq(btn:GetIconTexture(),111)
            selector:OnSelection(2)
            T.eq(btn:GetIconTexture(),222)
            T.eq(box.SelectedIconArea.SelectedIconText.SelectedIconDescription:GetText(),ICON_SELECTION_CLICK)
            m.selectedTabData=p.purchasedBankTabData[2]
            m:Update()
            T.eq(m:GetNewTabName(),"Gear")
            T.eq(selector:GetSelectedIndex(),2)
            m:OnHide()
            T.eq(released,1)
            T.eq(m.iconDataProvider,nil)
            T.eq(m:GetSelectedTabData(),nil)
        end)
    end
    test("bag manager gaps: " .. client .. " manual and cursor expansion, visibility and events",function()
        utilityClient()
        local m=MainMenuBarBagManager
        local b=CreateFrame("Button")
        local changed,seen=0,0
        b.SetBarExpanded=function(self,value) self:SetShown(value); seen=seen+1 end
        H.stub(BagsBar,"hideExpandToggle",false)
        m:RegisterBagButton(b)
        m:RegisterBagButton(b)
        local count=0
        for _,item in m:EnumerateBagButtons() do if item==b then count=count+1 end end
        T.eq(count,1)
        EventRegistry:RegisterCallback("MainMenuBarManager.OnExpandChanged",function(_,who)
            T.eq(who,m)
            changed=changed+1
        end,b)
        SetCVar("expandBagBar",false)
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        T.ok(not m:IsBarUserExpanded() and not b:IsShown())
        EventRegistry:TriggerEvent("CURSOR_CHANGED",false,Enum.UICursorType.Item)
        T.ok(b:IsShown() and m:ShouldBarExpand() and not m:IsBarUserExpanded())
        EventRegistry:TriggerEvent("CURSOR_CHANGED",false,Enum.UICursorType.GuildBank)
        T.eq(changed,2)
        EventRegistry:TriggerEvent("CURSOR_CHANGED",true,nil)
        T.ok(not b:IsShown())
        BagsBar.hideExpandToggle=true
        m:ToggleExpandBar()
        T.ok(GetCVarBool("expandBagBar"))
        EventRegistry:TriggerEvent("EXPAND_BAG_BAR_CHANGED",true)
        T.eq(changed,4)
        T.eq(seen,3)
        T.ok(m:IsBarUserExpanded())
        SetCVar("expandBagBar",false)
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        T.ok(m:IsBarUserExpanded())
    end)
    test("bag manager gaps: " .. client .. " static and visible callback registration",function()
        utilityClient()
        local f=Mixin(CreateFrame("Frame"),CallbackRegistrantMixin)
        f:Hide()
        local n=0
        local function hit(self) T.eq(self,f); n=n+1 end
        f:AddStaticEventMethod(EventRegistry,"Test.Static",hit)
        f:AddDynamicEventMethod(EventRegistry,"Test.Dynamic",hit)
        EventRegistry:TriggerEvent("Test.Dynamic")
        EventRegistry:TriggerEvent("Test.Static")
        T.eq(n,1)
        f:OnShow()
        f:OnShow()
        EventRegistry:TriggerEvent("Test.Dynamic")
        T.eq(n,2)
        f:OnHide()
        f:RemoveStaticEventMethod(EventRegistry,"Test.Static",hit)
        EventRegistry:TriggerEvent("Test.Dynamic")
        EventRegistry:TriggerEvent("Test.Static")
        T.eq(n,2)
        f:OnShow()
        f:UnregisterAllEventMethods()
        EventRegistry:TriggerEvent("Test.Dynamic")
        T.eq(n,2)
    end)
    if client=="forever" then
        test("bag manager gaps: forever container autoloot, drag and split routing",function()
            utilityClient()
            local b=CreateFrame("ItemButton",nil,UIParent,"ContainerFrameItemButtonTemplate")
            b:SetBagID(2)
            b:SetID(7)
            local clicks,split={},nil
            H.stub(_G,"IsModifiedClick",function(kind) return kind~="EXPANDITEM" end)
            H.stub(_G,"ContainerFrameItemButton_OnClick",function(_,key) clicks[#clicks+1]=key end)
            H.stub(_G,"HandleModifiedItemClick",function() return false end)
            H.stub(_G,"CursorHasItem",function() return false end)
            H.stub(C_Container,"GetContainerItemInfo",function() return {hasLoot=true,stackCount=9} end)
            H.stub(StackSplitFrame,"OpenStackSplitFrame",function(_,n,owner,point) split={n,owner==b,point} end)
            b:OnClick("RightButton")
            T.eq(clicks[1],"RightButton")
            b:OnReceiveDrag()
            T.same(split,{9,true,"BOTTOMRIGHT"})
            H.stub(C_Container,"SplitContainerItem",function(...) split={...} end)
            b:SplitStack(4)
            T.same(split,{2,7,4})
            local bank=Mixin(CreateFrame("Button"),BankPanelItemButtonMixin)
            bank.bankTabID,bank.containerSlotID,bank.count=8,3,9
            bank:OnClick("LeftButton")
            T.same(split,{9,false,"BOTTOMLEFT"})
            bank:SplitStack(2)
            T.same(split,{8,3,2})
        end)
        test("bag manager gaps: forever container new-item glow and hover cleanup",function()
            utilityClient()
            local b=CreateFrame("ItemButton",nil,UIParent,"ContainerFrameItemButtonTemplate")
            b:SetBagID(1)
            b:SetID(4)
            b:OnLoad()
            T.eq(b.timeSinceUpgradeCheck,0)
            local new,paid,entered=true,false,0
            H.stub(C_NewItems,"IsNewItem",function() return new end)
            H.stub(C_Container,"IsBattlePayItem",function() return paid end)
            H.stub(C_NewItems,"RemoveNewItem",function(bag,slot) T.eq(bag,1); T.eq(slot,4); new=false end)
            b:UpdateNewItem()
            T.ok(b.NewItemTexture:IsShown() and b.flashAnim:IsPlaying())
            T.eq(b.NewItemTexture:GetAtlas(),"bags-glow-white")
            paid=true
            b:UpdateNewItem()
            T.ok(b.BattlepayItemTexture:IsShown() and not b.NewItemTexture:IsShown())
            EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton",function(_,owner) T.eq(owner,b); entered=entered+1 end,b)
            EventRegistry:RegisterCallback("ContainerFrameItemButton.ExitButton",function() entered=entered-1 end,b)
            b:OnEnter()
            T.eq(entered,1)
            T.ok(not new and not b.BattlepayItemTexture:IsShown() and not b.flashAnim:IsPlaying())
            b:OnLeave()
            T.eq(entered,0)
            T.eq(b:CheckForTutorials(false,12),false)
        end)
        test("bag manager gaps: forever cross-tab pagination, wrap and selected bag changes",function()
            utilityClient()
            local p=Mixin(CreateFrame("Frame",nil,CreateFrame("Frame")),CallbackRegistrantMixin,BankPanelMixin)
            H.stub(C_Bank,"ShouldUsePlayerBagsInBank",function() return true end)
            p:OnLoad()
            p.maximumTotalSlotsPerPage=8
            p.currentPage,p.bankType,p.selectedTabID=1,Enum.BankType.Character,6
            p.purchasedBankTabData={{ID=6},{ID=7}}
            H.stub(C_Container,"GetContainerNumSlots",function(id) return id==6 and 5 or 7 end)
            local page
            EventRegistry:RegisterCallback("BankPanelMixin.PageInfoChanged",function(_,n) page=n end,p)
            p:OnPageSelected(5)
            T.eq(page,2)
            T.eq(p.itemButtonPool:GetNumActive(),4)
            T.ok(p:FindItemButtonByBankTabAndContainerSlotID(7,4))
            T.ok(not p:FindItemButtonByBankTabAndContainerSlotID(7,3))
            p:OnPageSwitched(2)
            T.eq(page,1)
            T.eq(p.itemButtonPool:GetNumActive(),8)
            T.ok(p:FindItemButtonByBankTabAndContainerSlotID(7,3))
            p:OnEvent("BAG_UPDATE",7)
            T.ok(p.isDirty)
            H.stub(C_Bank,"ShouldUsePlayerBagsInBank",function() return false end)
            p.isDirty=false
            p:OnEvent("BAG_UPDATE",7)
            T.ok(not p.isDirty)
            p:OnEvent("BAG_UPDATE",6)
            T.ok(p.isDirty)
            p.selectedTabID=-1
            p:GenerateItemSlotsForSelectedTab()
            T.eq(p.itemButtonPool:GetNumActive(),0)
        end)
        test("bag manager gaps: forever panel event routing and cleanup",function()
            utilityClient()
            local p=Mixin(CreateFrame("Frame"),CallbackRegistrantMixin,BankPanelMixin)
            p:Hide()
            p.TabSettingsMenu=CreateFrame("Frame",nil,p)
            p:OnLoad()
            local refresh=0
            p.RefreshBankPanel=function() refresh=refresh+1 end
            p.Reset=function() end
            p:OnShow()
            p:TriggerEvent(BankPanelMixin.Event.BankTabClicked,10)
            T.eq(p.selectedTabID,10)
            T.eq(refresh,1)
            T.ok(p:IsEventRegistered("BAG_UPDATE"))
            p:OnHide()
            p:TriggerEvent(BankPanelMixin.Event.BankTabClicked,9)
            T.eq(p.selectedTabID,nil)
            T.ok(not p:IsEventRegistered("BAG_UPDATE"))
        end)
        test("bag manager gaps: forever deposit checkbox and per-tab expansion flags",function()
            utilityClient()
            local a=Mixin(CreateFrame("Frame"),BankPanelAutoDepositFrameMixin)
            local kind=Enum.BankType.Account
            a.GetActiveBankType=function() return kind end
            a.IncludeReagentsCheckbox=Mixin(CreateFrame("CheckButton",nil,a),BankPanelIncludeReagentsCheckboxMixin)
            a.DepositButton=Mixin(CreateFrame("Button",nil,a),BankPanelItemDepositButtonMixin)
            a.DepositButton.GetActiveBankType=a.GetActiveBankType
            a:SetEnabled(true)
            T.ok(a.IncludeReagentsCheckbox:IsShown())
            T.eq(a.DepositButton:GetText(),ACCOUNT_BANK_DEPOSIT_BUTTON_LABEL)
            kind=Enum.BankType.Character
            a:SetEnabled(true)
            T.ok(not a.IncludeReagentsCheckbox:IsShown())
            local m=Mixin(CreateFrame("Frame"),BankPanelTabSettingsMenuMixin)
            local d=CreateFrame("Frame",nil,m)
            m.DepositSettingsMenu=d
            local b=CreateFrame("CheckButton",nil,d)
            b.settingFlag=2
            local other=CreateFrame("CheckButton",nil,d)
            d.DepositSettingsCheckboxes={b,other}
            local f=Mixin(CreateFrame("DropdownButton",nil,d),BankPanelTabSettingsExpansionFilterDropdownMixin)
            d.ExpansionFilterDropdown=f
            m.selectedTabData={ID=6,depositFlags=2+Enum.BagSlotFlags.ExpansionLegacy}
            m:InitDepositSettingCheckboxes()
            T.ok(b:GetChecked() and not other:IsEnabled())
            f:Refresh()
            T.eq(f:GetFilterValue(),Enum.BagSlotFlags.ExpansionLegacy)
            f:SetFilterValue(Enum.BagSlotFlags.ExpansionCurrent)
            T.eq(m:GetNewTabDepositFlags(),2+Enum.BagSlotFlags.ExpansionCurrent)
        end)
        test("bag manager gaps: forever bank prompts and transfer visibility",function()
            utilityClient()
            local lock=Mixin(CreateFrame("Frame"),BankPanelLockPromptMixin)
            lock.GetActiveBankType=function() return Enum.BankType.Account end
            lock.PromptText=lock:CreateFontString(nil, nil, "GameFontNormal")
            H.stub(C_Bank,"FetchBankLockedReason",function() return Enum.BankLockedReason.BankDisabled end)
            lock:OnLoad()
            lock:OnShow()
            T.eq(lock.PromptText:GetWidth(),650)
            T.eq(lock.PromptText:GetText(),BANK_LOCKED_REASON_BANK_DISABLED)
            local m=Mixin(CreateFrame("Frame"),BankPanelMoneyFrameMixin)
            m.DepositButton=Mixin(CreateFrame("Button",nil,m),BankPanelDepositMoneyButtonMixin)
            m.WithdrawButton=Mixin(CreateFrame("Button",nil,m),BankPanelWithdrawMoneyButtonMixin)
            m.MoneyDisplay={Refresh=function() end}
            for _,button in ipairs({m.DepositButton,m.WithdrawButton}) do
                button.GetActiveBankType=lock.GetActiveBankType
                button.IsActiveBankTypeLocked=function() return false end
            end
            local support=true
            H.stub(C_Bank,"DoesBankTypeSupportMoneyTransfer",function() return support end)
            H.stub(C_Bank,"CanDepositMoney",function() return true end)
            H.stub(C_Bank,"CanWithdrawMoney",function() return false end)
            m:Refresh()
            T.eq(m:GetWidth(),394)
            T.ok(m.DepositButton:IsEnabled() and not m.WithdrawButton:IsEnabled())
            support=false
            m:Refresh()
            T.eq(m:GetWidth(),180)
        end)
    end
    test("compositor gaps: " .. client .. " nested attachments, defaults, pooling and detach",function()
        utilityClient()
        local root=CreateFrame("Frame")
        root:SetFrameStrata("HIGH")
        local mt=getmetatable(root)
        local c=CreateCompositor(root)
        T.eq(c:GetBase(),root)
        local b=root:AttachFrame("Button")
        T.eq(b:GetObjectType(),"Button")
        T.eq(b:GetParent(),root)
        T.eq(b:GetFrameStrata(),"HIGH")
        T.eq(b:GetWidth(),1)
        local text=b:AttachFontString()
        T.eq(text:GetWidth(),150)
        T.eq(text:GetJustifyH(),"LEFT")
        local tex=b:AttachTexture()
        tex:SetPoint("CENTER")
        tex:SetAlpha(.25)
        tex.discard=true
        root.discard=true
        T.eq(#c.attachments,3)
        c:Clear()
        T.ok(not b:IsShown() and not tex:IsShown())
        T.eq(#c.attachments,0)
        T.ok(root.discard)
        local again=root:AttachTexture()
        T.eq(again,tex)
        T.eq(again:GetParent(),root)
        T.eq(again:GetNumPoints(),0)
        T.eq(again:GetAlpha(),1)
        T.ok(not again.discard)
        c:Detach()
        T.eq(getmetatable(root),mt)
        T.ok(not root.discard and not root.AttachTexture and not again:IsShown())
    end)
    test("compositor gaps: " .. client .. " templates, restrictions and ticker replacement",function()
        utilityClient()
        local root=CreateFrame("Frame")
        local c=CreateFromMixins(CompositorMixin)
        c:Init(root)
        local b=root:AttachTemplate("UIPanelButtonTemplate")
        T.eq(b:GetObjectType(),"Button")
        T.ok(not b.AttachFontString)
        local warnings={}
        H.stub(_G,"assertsafe",function(ok,msg) if not ok then warnings[#warnings+1]=msg end end)
        root:CreateTexture()
        T.eq(#warnings,2)
        local text=root:AttachFontString()
        text:SetFont("test",12)
        T.eq(#warnings,4)
        local cancel=0
        H.stub(C_Timer,"NewTicker",function(n,cb)
            T.eq(n,2)
            T.eq(type(cb),"function")
            return {Cancel=function() cancel=cancel+1 end}
        end)
        root:NewTicker(2,function() end)
        root:NewTicker(2,function() end)
        T.eq(cancel,1)
        c:Clear()
        T.eq(cancel,2)
        T.ok(not b:IsShown())
        c:Detach()
        T.eq(cancel,2)
    end)
    test("compositor gaps: " .. client .. " pooled frames discard scripts and texture atlases",function()
        utilityClient()
        local root=CreateFrame("Frame")
        local c=CreateCompositor(root)
        local b,t=root:AttachFrame("Button"),root:AttachTexture()
        local hits=0
        b:SetScript("OnShow",function() hits=hits+1 end)
        b:HookScript("OnShow",function() hits=hits+1 end)
        t:SetAtlas("common-dropdown-bg")
        c:Clear()
        T.eq(root:AttachFrame("Button"),b)
        T.eq(root:AttachTexture(),t)
        T.eq(hits,0)
        T.eq(t:GetAtlas(),nil)
        c:Detach()
    end)
    test("compositor gaps: " .. client .. " an attached frame runs its OnUpdate, also after it was pooled",function()
        T.finally(H.snapshot())
        local st=H.stubClient({client=client,widgets=true,gameData=true,level8=true,level9=true,clock={frameStep=1},uiSource=H.uiSourceDir(client)})
        local root=CreateFrame("Frame")
        local c=CreateCompositor(root)
        for round=1,2 do
            local b,ran=root:AttachFrame("Button"),0
            b:Show()
            b:SetScript("OnUpdate",function() ran=ran+1 end)
            st.advance(1)
            T.ok(ran>0,"round "..round)
            c:Clear()
        end
        c:Detach()
    end)
    test("compositor gaps: " .. client .. " first menu style insets and generated layers",function()
        utilityClient()
        local frame=CreateFrame("Frame")
        local c=CreateCompositor(frame)
        MenuStyle1Mixin.Generate(frame)
        local t=c.attachments[1]
        if client=="forever" then
            T.eq(t:GetAtlas(),"common-dropdown-bg")
            T.eq(MenuStyle1Mixin:GetInset().bottom,15)
            T.eq(MenuStyle1Mixin:GetChildExtentPadding().width,20)
            T.ok(math.abs(t:GetAlpha()-.925)<.005)
        else
            T.eq(t:GetAtlas(),"common-dropdown-classic-bg")
            T.eq(#c.attachments,2)
        end
        c:Detach()
    end)
    test("compositor gaps: " .. client .. " dropdown state and size atlases",function()
        utilityClient()
        local b=CreateFrame("DropdownButton",nil,nil,"WowStyle1DropdownTemplate")
        local atlas=client=="era" and "common-dropdown-classic-a-buttonDown" or "common-dropdown-a-button"
        b:OnLoad()
        T.eq(b.Arrow:GetAtlas(),atlas)
        T.eq(b.selectionTranslator({text="Choice"}),"Choice")
        b.down,b.over=true,true
        b:OnButtonStateChanged()
        T.eq(b.Arrow:GetAtlas(),atlas.."-pressedhover")
        b:Disable()
        b:OnButtonStateChanged()
        T.eq(b.Arrow:GetAtlas(),atlas.."-disabled")
        if client=="era" then
            b:OnSizeChanged(100,26)
            T.eq(b.Background:GetAtlas(),"common-dropdown-classic-textholder-small")
            b:OnSizeChanged(101,26)
            T.eq(b.Background:GetAtlas(),"common-dropdown-classic-textholder")
        end
    end)
    test("friend button gaps: " .. client .. " channel visibility controls sound",function()
        utilityClient()
        ChannelFrame:Hide()
        -- Initialize the panel that ChannelFrame hides before tracing user sounds.
        T.eq(CommunitiesFrame:IsShown(),false)
        local seen={}
        H.stub(_G,"PlaySound",function(id)
            T.eq(id,SOUNDKIT.IG_CHAT_EMOTE_BUTTON)
            seen[#seen+1]=ChannelFrame:IsShown()
        end)
        ToggleChannelFrame()
        T.ok(ChannelFrame:IsShown())
        ToggleChannelFrame()
        T.ok(not ChannelFrame:IsShown())
        H.stub(ChannelFrame,"Toggle",function() end)
        ToggleChannelFrame()
        T.same(seen,client=="era" and {false,true,false} or {true,false})
    end)
    if client=="era" then
        test("friend button gaps: era Who header and broadcast edit reset",function()
            utilityClient()
            local h=CreateFrame("Button","TestWhoHeader")
            local mid=h:CreateTexture("TestWhoHeaderMiddle")
            WhoFrameColumn_SetWidth(h,80)
            T.eq(h:GetWidth(),80)
            T.eq(mid:GetWidth(),71)
            local b=CreateFrame("EditBox")
            b.icon,b.clear=b:CreateTexture(),CreateFrame("Button",nil,b)
            H.stub(_G,"BNGetInfo",function() return nil,nil,nil,"Ready" end)
            FriendsFrameBroadcastInput_UpdateDisplay(b)
            T.eq(b:GetText(),"Ready")
            T.ok(b.clear:IsShown())
            T.eq(b.icon:GetAlpha(),1)
            FriendsFrameBroadcastInput_UpdateDisplay(b,"")
            T.eq(b:GetText(),"")
            T.ok(not b.clear:IsShown() and b.icon:GetAlpha()<.36)
        end)
        test("friend button gaps: era target, duplicate and account dialog routes",function()
            utilityClient()
            local added,dialog,friend
            H.stub(_G,"GetUnitName",function() return "Fixture" end)
            H.stub(_G,"UnitIsPlayer",function() return true end)
            H.stub(_G,"UnitCanCooperate",function() return true end)
            H.stub(C_FriendList,"GetFriendInfo",function() return friend end)
            H.stub(C_FriendList,"AddFriend",function(name) added=name end)
            H.stub(_G,"StaticPopup_Show",function(key) dialog=key end)
            H.stub(_G,"BNGetInfo",function() end)
            FriendsFrameAddFriendButton_OnClick()
            T.eq(added,"Fixture")
            friend=true
            FriendsFrameAddFriendButton_OnClick()
            T.eq(dialog,"ADD_FRIEND")
            H.stub(_G,"BNGetInfo",function() return 1,"Tag" end)
            H.stub(_G,"BNFeaturesEnabledAndConnected",function() return true end)
            H.stub(_G,"GetCVarBool",function() return true end)
            H.stub(_G,"AddFriendEntryFrame_Collapse",function(clear) T.ok(clear) end)
            H.stub(_G,"StaticPopupSpecial_Show",function(f) T.eq(f,AddFriendFrame) end)
            H.stub(_G,"AddFriendFrame_ShowEntry",function() dialog="entry" end)
            FriendsFrameAddFriendButton_OnClick()
            T.eq(dialog,"entry")
            T.eq(AddFriendFrame.editFocus,AddFriendNameEditBox)
        end)
        test("friend button gaps: era reused online, account and offline rows",function()
            utilityClient()
            H.stub(_G,"BNGetNumFriends",function() return 1,1 end)
            H.stub(_G,"BNGetNumFriendInvites",function() return 0 end)
            H.stub(C_FriendList,"GetNumFriends",function() return 2 end)
            H.stub(C_FriendList,"GetNumOnlineFriends",function() return 1 end)
            H.stub(C_FriendList,"GetFriendInfoByIndex",function(i)
                return {name="Test"..i,connected=i==1,area="Zone",level=9,className="Mage",afk=true}
            end)
            H.stub(_G,"BNGetFriendInfo",function() return 1,"Tag",nil,nil,nil,2,"App",true end)
            H.stub(C_BattleNet,"GetGameAccountInfoByID",function() return {richPresence="Busy"} end)
            H.stub(_G,"FriendsFrame_GetInviteRestriction",function() return 13 end)
            H.stub(C_RecruitAFriend,"GetSummonFriendCooldown",function() return 0,0 end)
            local b=CreateFrame("Button")
            b.background,b.status,b.gameIcon=b:CreateTexture(),b:CreateTexture(),b:CreateTexture()
            b.name,b.info=b:CreateFontString(nil, nil, "GameFontNormal"),b:CreateFontString(nil, nil, "GameFontNormal")
            b.summonButton,b.travelPassButton=CreateFrame("Button","TestFriendSummon",b),CreateFrame("Button",nil,b)
            b.summonButton:SetNormalTexture(1)
            b.summonButton:SetPushedTexture(2)
            CreateFrame("Cooldown","TestFriendSummonCooldown",b.summonButton)
            b.index=1
            T.eq(FriendsFrame_UpdateFriendButton(b),34)
            T.ok(b.name:GetText():find("Test1",1,true))
            T.eq(b.info:GetText(),"Zone")
            T.eq(b.status:GetTexture(),FRIENDS_TEXTURE_AFK)
            b.index=2
            FriendsFrame_UpdateFriendButton(b)
            T.eq(b.info:GetText(),"Busy")
            T.ok(b.travelPassButton:IsShown() and b.travelPassButton:IsEnabled())
            b.index=4
            FriendsFrame_UpdateFriendButton(b)
            T.eq(b.name:GetText(),"Test2")
            T.ok(not b.travelPassButton:IsShown() and not b.gameIcon:IsShown())
        end)
        test("friend button gaps: era invite pools, collapse and last online thresholds",function()
            utilityClient()
            local collapsed=false
            H.stub(_G,"BNGetNumFriendInvites",function() return 1 end)
            H.stub(_G,"BNGetFriendInviteInfo",function() return 321,"TestInvite" end)
            H.stub(_G,"GetCVarBool",function() return collapsed end)
            local b=CreateFrame("Button")
            b.travelPassButton=CreateFrame("Button",nil,b)
            local scroll=FriendsFrameFriendsScrollFrame
            b.index=1
            T.eq(FriendsFrame_UpdateFriendButton(b),31)
            T.ok(scroll.PendingInvitesHeaderButton.DownArrow:IsShown())
            b.index=2
            T.eq(FriendsFrame_UpdateFriendButton(b),34)
            local row=scroll.invitePool:GetNextActive()
            T.eq(row.inviteID,321)
            T.eq(row.Name:GetText(),"TestInvite")
            collapsed=true
            b.index=1
            FriendsFrame_UpdateFriendButton(b)
            T.ok(scroll.PendingInvitesHeaderButton.RightArrow:IsShown())
            T.eq(FriendsFrame_GetLastOnline(59,true),LASTONLINE_SECS)
            T.eq(FriendsFrame_GetLastOnline(60,true),LASTONLINE_MINUTES:format(1))
            T.eq(FriendsFrame_GetLastOnline(360*86400,true),LASTONLINE_YEARS:format(1))
        end)
    end
    test("animated bar gaps: " .. client .. " deferred changes, tile reuse and animation progress",function()
        utilityClient()
        local b=CreateFrame("StatusBar",nil,UIParent,"AnimatedStatusBarTemplate")
        T.ok(b.pendingReset and b:GetScript("OnUpdate"))
        b:SetWidth(100)
        b:SetAnimatedTextureColors(.2,.4,.6)
        T.eq((b.BarGain:GetVertexColor()),.2)
        b:SetAnimatedValues(10,0,100,1)
        b:OnUpdate(0)
        T.eq(b:GetValue(),10)
        local defer=true
        b:SetDeferAnimationCallback(function() return defer end)
        b:SetAnimatedValues(20,0,100,1)
        b:SetAnimatedValues(60,0,100,1)
        b:OnUpdate(1)
        T.ok(not b:IsAnimating())
        T.eq(b:GetTargetValue(),60)
        defer=false
        b:OnUpdate(.2)
        T.ok(b:IsAnimating())
        local gain=select(5,b.Anim:GetAnimations())
        T.eq(gain:GetDuration(),.4)
        T.eq(b.numUsedTileTemplates,2)
        local tile=b.tileTemplates[1]
        T.eq((select(4,tile:GetPoint())),10)
        local value
        b:SetOnAnimatedValueChangedCallback(function(_,n) value=n end)
        b:SetMatchBarValueToAnimation(true)
        H.stub(gain,"GetProgress",function() return .25 end)
        gain:GetScript("OnUpdate")(gain,.1)
        T.eq(b:GetContinuousAnimatedValue(),22.5)
        T.eq(b:GetValue(),22)
        T.eq(value,22)
        b.Anim:Finish()
        T.eq(b:GetValue(),60)
        b:SetAnimatedValues(20,0,100,1)
        b:OnUpdate(.2)
        T.eq(b:GetValue(),20)
        T.ok(not b:IsAnimating())
        b:SetAnimatedValues(30,0,100,1)
        b:OnUpdate(.2)
        T.eq(b.tileTemplates[1],tile)
        T.eq(b.numUsedTileTemplates,1)
        T.ok(not b.tileTemplates[2]:IsShown())
    end)
    test("animated bar gaps: " .. client .. " multi-level wrap and backwards level reset",function()
        utilityClient()
        local b=CreateFrame("StatusBar",nil,UIParent,"AnimatedStatusBarTemplate")
        T.ok(b.pendingReset)
        b:SetWidth(100)
        b:SetMatchLevelOnFirstWrap(false)
        b:SetAnimatedValues(50,0,100,3)
        b:OnUpdate(0)
        b:SetAnimatedValues(20,0,100,5)
        b:OnUpdate(.2)
        b.Anim:Finish()
        T.eq(b.level,4)
        T.eq(b:GetValue(),0)
        b:OnUpdate(.2)
        b.Anim:Finish()
        T.eq(b.level,5)
        b:OnUpdate(.2)
        b.Anim:Finish()
        T.eq(b:GetValue(),20)
        b:SetAnimatedValues(12,0,30,2)
        b:OnUpdate(.2)
        T.eq(b.level,2)
        T.eq(b:GetValue(),12)
        T.ok(not b:IsAnimating())
    end)
    test("animated bar gaps: " .. client .. " gradual gain, subscriptions, rollover and hidden reset",function()
        utilityClient()
        local time=0
        H.stub(_G,"GetTime",function() return time end)
        local b=CreateFrame("StatusBar",nil,UIParent,"GradualAnimatedStatusBarTemplate")
        b:SetWidth(125)
        local clean,finished=0,0
        b:SubscribeToOnClean(b,function() clean=clean+1 end)
        b:SubscribeToOnFinishedAnimating(b,function() finished=finished+1 end)
        b:SetAnimatedValues(25,0,100,1,3)
        b:OnUpdate(0)
        T.eq(clean,1)
        b:SetAnimatedValues(75,0,100,1,3)
        b:OnUpdate(.2)
        T.ok(b:IsAnimating() and not b:IsDirty())
        time=.25
        b:OnUpdate(.25)
        T.eq(b:GetAnimatedValue(),50)
        time=.5
        b:OnUpdate(.25)
        b:OnUpdate(0)
        T.ok(b.GainFlareAnimationTexture:IsShown())
        b.GainFlareAnimation:Finish()
        T.eq(finished,1)
        T.ok(not b.GainFlareAnimationTexture:IsShown())
        b:SetAnimationTextures("next-flare","next-level",true)
        b:SetAnimatedValues(10,0,100,2,3)
        b:OnUpdate(.2)
        time=1
        b:OnUpdate(.5)
        b:OnUpdate(0)
        T.eq(b.level,2)
        T.eq(b:GetValue(),0)
        T.ok(b.LevelUpTexture:IsShown())
        b.LevelUpRolloverAnimation:Finish()
        T.eq(finished,2)
        T.eq(b.LevelUpTexture:GetAtlas(),"next-level")
        b:UnsubscribeFromOnFinishedAnimating(b)
        b:UnsubscribeFromOnClean(b)
        b:Hide()
        b:SetAnimatedValues(100,0,100,3,3)
        T.ok(b:IsAtMaxLevel() and not b:IsDirty())
        T.eq(b:GetValue(),100)
        T.eq(clean,3)
        T.eq(finished,2)
    end)
    test("animated bar gaps: " .. client .. " template clock advances intermediate and final values",function()
        utilityClient()
        local clock=0
        H.stub(_G,"GetTime",function() return clock end)
        local b=CreateFrame("StatusBar",nil,UIParent,"AnimatedStatusBarTemplate")
        b:SetWidth(100)
        b:SetMatchBarValueToAnimation(true)
        local tick=b:GetScript("OnUpdate")
        b:SetAnimatedValues(0,0,100,1)
        tick(b,0)
        b:SetAnimatedValues(50,0,100,1)
        tick(b,.2)
        clock=.2
        tick(b,.2)
        T.eq(b:GetValue(),25)
        clock=3
        tick(b,2.8)
        T.eq(b:GetValue(),50)
        T.ok(not b:IsAnimating())
    end)
    test("animated bar gaps: " .. client .. " manager propagates text locks and waits for clean bars",function()
        utilityClient()
        local manager=Mixin(CreateFrame("Frame"),StatusTrackingManagerMixin)
        local container=Mixin(CreateFrame("Frame",nil,manager),StatusTrackingBarContainerMixin)
        manager.barContainers={container}
        container.FadeInAnimation=container:CreateAnimationGroup()
        container.FadeOutAnimation=container:CreateAnimationGroup()
        container.MaxLevelFadeOutAnimation=container:CreateAnimationGroup()
        local b=CreateFrame("StatusBar",nil,container,"GradualAnimatedStatusBarTemplate")
        local count,done=0,0
        container.bars={{StatusBar=b,UpdateTextVisibility=function() count=count+1 end}}
        container.shownBarIndex=1
        manager:SetTextLocked(true)
        manager:SetTextLocked(true)
        T.eq(count,1)
        T.ok(manager:IsTextLocked())
        b:SetAnimatedValues(10,0,50,1,2)
        T.ok(container:IsAnimating())
        container:SubscribeToOnFinishedAnimating(manager,function() done=done+1 end)
        b:OnUpdate(0)
        T.eq(done,1)
        container:UnsubscribeFromOnFinishedAnimating(manager)
        container:CheckIfStillAnimating()
        T.eq(done,1)
    end)
    test("animated bar gaps: " .. client .. " tracking bar dispatch and text visibility",function()
        utilityClient()
        local t=Mixin(CreateFrame("Frame"),StatusTrackingBarMixin)
        t.OverlayFrame=CreateFrame("Frame",nil,t)
        t.OverlayFrame.Text=t.OverlayFrame:CreateFontString(nil, nil, "GameFontNormal")
        t.StatusBar=CreateFrame("StatusBar",nil,t,"GradualAnimatedStatusBarTemplate")
        t:SetBarValues(20,0,50)
        T.eq(t.StatusBar:GetValue(),20)
        t.supportsAnimation=true
        t:SetBarValues(30,0,50,1,2)
        T.eq(t.StatusBar:GetTargetValue(),30)
        t:SetBarText("Progress")
        T.eq(t.OverlayFrame.Text:GetText(),"Progress")
        SetCVar("xpBarText",0)
        H.stub(StatusTrackingBarManager,"IsTextLocked",function() return false end)
        t:ShowText()
        T.ok(t.OverlayFrame.Text:IsShown())
        t:HideText()
        T.ok(not t.OverlayFrame.Text:IsShown())
        if client=="era" then
            for i=0,3 do t.StatusBar["WatchBarTexture"..i]=t.StatusBar:CreateTexture() end
            MainMenuTrackingBar_Configure(t,true)
            T.eq(t.StatusBar:GetHeight(),8)
            T.eq((select(5,t:GetPoint())),-3)
            T.ok(t.StatusBar.WatchBarTexture0:IsShown())
            MainMenuTrackingBar_Configure(t,false)
            T.eq(t.StatusBar:GetHeight(),13)
            T.ok(not t.StatusBar.WatchBarTexture3:IsShown())
        end
    end)
    test("settings panel gaps: " .. client .. " public pending changes commit in order and time out",function()
        utilityClient()
        local panel=SettingsPanel
        panel:Show()
        local cat=Settings.RegisterVerticalLayoutCategory("Display")
        Settings.RegisterAddOnCategory(cat)
        local log,timer,delay,cancelled={},nil,nil,false
        H.stub(_G,"StaticPopup_Show",function(which,_,_,duration) delay=duration end)
        H.stub(_G,"StaticPopup_Hide",function() end)
        H.stub(C_Timer,"NewTimer",function(_,fn)
            timer=fn
            return {Cancel=function() cancelled=true end}
        end)
        local function setting(key,order)
            local value=1
            local s=Settings.RegisterProxySetting(cat,key,"number",key,1,function() return value end,function(v)
                log[#log+1]={key,v,not not Settings.IsCommitInProgress()}
                value=v
            end)
            s:SetCommitOrder(order)
            s:SetCommitFlags(Settings.CommitFlag.Apply)
            return s
        end
        local a,b=setting("CT_TEST_A",2),setting("CT_TEST_B",1)
        T.eq(panel:GetSetting("CT_TEST_A"),a)
        a:AddCommitFlag(Settings.CommitFlag.Revertable)
        a:SetValue(5)
        T.ok(panel:HasUnappliedSettings() and panel.ApplyButton:IsShown())
        b:SetValue(7)
        panel:CommitSettings(false)
        T.same(log,{{"CT_TEST_B",7,true},{"CT_TEST_A",5,true}})
        T.eq(delay,8)
        T.ok(not panel:HasUnappliedSettings() and not panel.ApplyButton:IsShown())
        timer()
        T.ok(cancelled)
        T.eq(a:GetValue(),1)
        T.eq(b:GetValue(),7)
        T.eq(#log,3)
        panel:Hide()
    end)
    test("settings panel gaps: " .. client .. " canvas traversal and category defaults",function()
        utilityClient()
        local panel=SettingsPanel
        local frame=CreateFrame("Frame")
        local cat,layout=SettingsInbound.RegisterCanvasLayoutCategory(frame,"Canvas")
        SettingsInbound.RegisterCategory(cat,nil,true)
        local other=SettingsInbound.RegisterVerticalLayoutSubcategory(cat,"Second")
        local db={a=3,b=7}
        local first=SettingsInbound.CreateAddOnSetting(cat,"First","CT_FIRST","a",db,"number",1)
        SettingsInbound.CreateAddOnSetting(other,"Second","CT_SECOND","b",db,"number",2)
        T.eq(panel:GetLayout(cat),layout)
        T.eq(panel:GetSetting("CT_FIRST"),first)
        local events={}
        frame.OnRefresh=function() events[#events+1]="refresh" end
        frame.OnCommit=function() events[#events+1]="commit" end
        frame.OnDefault=function() events[#events+1]=panel:CheckIsSettingDefaults() end
        panel:SetCurrentCategory(cat)
        panel:DisplayLayout(layout)
        T.eq(panel:GetCurrentLayout(),layout)
        T.eq(frame:GetParent(),panel:GetSettingsCanvas())
        panel:CommitCanvases()
        panel:SetCurrentCategorySettingsToDefaults()
        T.same(events,{"refresh","commit",true})
        T.same(db,{a=1,b=7})
        T.eq(panel:CheckIsSettingDefaults(),false)
        panel:ClearCurrentCategoryCanvas()
        T.ok(not frame:IsShown())
        panel:SetCurrentCategory(other)
        T.ok(cat:IsExpanded())
    end)
    test("settings panel gaps: " .. client .. " search scores and excludes hidden or mirrored rows",function()
        utilityClient()
        local cat,layout=Settings.RegisterVerticalLayoutCategory("Search")
        Settings.RegisterAddOnCategory(cat)
        local function row(text)
            local init=Settings.CreateElementInitializer("TestRow",{name=text})
            init:AddSearchTags(text)
            layout:AddInitializer(init)
            return init
        end
        local short=row("Camera")
        local exact=row("Camera Zoom")
        row("Hidden Camera"):AddShownPredicate(function() return false end)
        row("Zoom"):SetSearchIgnoredInLayout(layout)
        local found=SettingsPanel:FindInitializersMatchingSearchText("camera zoom")
        T.eq(#found,3)
        T.eq(found[1]:GetData().category,cat)
        T.eq(found[2],exact)
        T.eq(found[3],short)
    end)
    test("settings model gaps: " .. client .. " proxy commits, live callbacks and registration",function()
        utilityClient()
        local current,default,label=4,8,"Scale"
        local p=CreateAndInitFromMixin(ProxySettingMixin,function() return label end,"CT_DIRECT_PROXY",nil,
            function() return default end,function() return current end,function(v) current=v end)
        T.eq(p:GetVariableType(),"number")
        T.eq(Settings.GetSetting("CT_DIRECT_PROXY"),nil)
        label="Zoom"
        T.eq(p:GetName(),"Zoom")
        local seen={}
        p:SetValueChangedCallback(function(setting,value) if setting==p then seen[#seen+1]=value end end)
        p:SetCommitFlags(Settings.CommitFlag.Apply)
        p:SetCommitOrder(3)
        T.eq(p:GetCommitOrder(),3)
        p:SetIgnoreApplyOverride(true)
        p:UpdateIgnoreApplyFlag()
        T.ok(p:HasCommitFlag(Settings.CommitFlag.IgnoreApply))
        p:SetValue(5)
        T.ok(p:IsModified())
        T.eq(p:GetValue(),5)
        T.eq(current,4)
        p:LockPendingValue()
        T.eq(p:Revert(),false)
        p:Commit()
        T.eq(current,5)
        p:SetLocked(true)
        p:SetValue(6,true)
        T.eq(current,5)
        p:SetLocked(false)
        default=9
        T.ok(p:SetValueToDefault())
        T.same(seen,{5,5,9})
        T.raises(function() p:SetValue(false,true) end,"requires 'number'")
        local cat=Settings.CreateCategory("Proxy")
        SettingsInbound.RegisterSetting(cat,p)
        T.eq(Settings.GetSetting("CT_DIRECT_PROXY"),p)
        Settings.SetValue("CT_DIRECT_PROXY",7,true)
        T.eq(current,7)
        T.raises(function() SettingsInbound.RegisterSetting(cat,p) end,"previously registered")
    end)
    test("settings model gaps: " .. client .. " category tree, tutorial and layouts",function()
        utilityClient()
        local parent=CreateAndInitFromMixin(SettingsCategoryMixin,"Parent")
        T.eq(parent:GetName(),"Parent")
        parent:SetOrder(21)
        parent:SetCategorySet(2)
        parent:SetExpanded(true)
        parent:SetShouldSortAlphabetically(false)
        T.eq(parent:GetOrder(),21)
        T.ok(parent:IsExpanded() and not parent:ShouldSortAlphabetically())
        local child=parent:CreateSubcategory("Child")
        T.ok(parent:HasSubcategories() and child:HasParentCategory())
        T.eq(child:GetParentCategory(),parent)
        T.eq(child:GetCategorySet(),2)
        T.ok(parent:GetID()~=child:GetID())
        local root,layout=SettingsInbound.RegisterVerticalLayoutCategory("Root")
        SettingsInbound.RegisterCategory(root,nil,true)
        local frame=CreateFrame("Frame")
        local sub,canvas=SettingsInbound.RegisterCanvasLayoutSubcategory(root,frame,"Canvas")
        T.eq(canvas:GetFrame(),frame)
        T.eq(sub:GetParentCategory(),root)
        T.eq(sub:GetCategorySet(),2)
        SettingsInbound.AssignTutorialToCategory(root,"How",function() return 17 end)
        T.eq(root:GetCategoryTutorialInfo().callback(),17)
        SettingsInbound.AssignLayoutToCategory(sub,layout)
        local row=SettingsInbound.CreateElementInitializer("CT_Test",{name="First"})
        SettingsInbound.RegisterInitializer(sub,row)
        T.eq(layout:GetInitializers()[1],row)
        SettingsInbound.SetCurrentLayout(layout)
        local nested=SettingsInbound.CreateElementInitializer("CT_Test",{name="Second"})
        nested:SetParentInitializer(row)
        T.ok(nested:IsParentInitializerInLayout())
        T.raises(function() SettingsInbound.RegisterInitializer(sub,function() end) end,"Function values")
    end)
    test("settings model gaps: " .. client .. " inbound proxy, saved values, tags and panel notifications",function()
        utilityClient()
        local cat,layout=SettingsInbound.RegisterVerticalLayoutCategory("Inbound")
        T.ok(cat and layout)
        local db={enabled=false}
        local s=SettingsInbound.CreateAddOnSetting(cat,"Enabled","CT_SAVED_DIRECT","enabled",db,"boolean",true)
        T.eq(s:GetValue(),false)
        local v=1
        local p=SettingsInbound.CreateProxySetting(cat,"Volume","CT_VOLUME_DIRECT","number",2,function() return v end,function(n) v=n end)
        local row=SettingsInbound.CreateSettingInitializer("CT_Opt",{setting=p})
        T.same(row.searchTags,{"VOLUME"})
        local panel=SettingsInbound.CreatePanelInitializer("CT_List",{settings={p,s}})
        T.same(panel.searchTags,{"VOLUME","ENABLED"})
        local seen={}
        H.stub(SettingsPanel,"OnSettingValueChanged",function(_,setting,value) seen[#seen+1]={setting:GetVariable(),value} end)
        Settings.SetValue("CT_SAVED_DIRECT",true)
        Settings.SetValue("CT_VOLUME_DIRECT",3)
        T.ok(db.enabled and v==3)
        T.same(seen,{{"CT_SAVED_DIRECT",true},{"CT_VOLUME_DIRECT",3}})
        local repaired
        local list={RepairDisplay=function(_,active) repaired=active end}
        H.stub(SettingsPanel,"GetSettingsList",function() return list end)
        SettingsInbound.SetCurrentLayout(layout)
        SettingsInbound.RepairDisplay()
        T.eq(repaired,layout)
    end)
    test("plate health gaps: " .. client .. " live health text, simplification and name visibility",function()
        utilityClient()
        local k,flags=NamePlateConstants.INFO_DISPLAY_CVAR,Enum.NamePlateInfoDisplay
        SetCVarBitfield(k,flags.CurrentHealthPercent,true)
        SetCVarBitfield(k,flags.CurrentHealthValue,false)
        local plate=CreateFrame("Button",nil,CreateFrame("Frame"),"NamePlateUnitFrameTemplate")
        local b=plate.HealthBarsContainer.healthBar
        T.ok(b.disableMaxValue and b.capNumericDisplay and not b.controlsShownState)
        T.eq(b.unitNameFontString,plate.name)
        b:SetMinMaxValues(0,200)
        b:SetValue(75)
        b:UpdateTextDisplay()
        T.eq(b.Text:GetText(),"38%")
        SetCVarBitfield(k,flags.CurrentHealthValue,true)
        EventRegistry:TriggerEvent("CVAR_UPDATE",k)
        T.ok(b.showNumeric and b.showPercentage and b.forceShow)
        T.eq(b.LeftText:GetText(),"38%")
        T.eq(tonumber(b.RightText:GetText()),75)
        b:SetIsSimplified(true)
        T.ok(not b.forceShow and not b:ShouldTextBeShown())
        b:SetIsTarget(true)
        T.ok(b.forceShow)
        plate.name:Hide()
        T.ok(not b.forceShow)
        plate.name:Show()
        T.ok(b.forceShow)
    end)
    test("plate health gaps: " .. client .. " border precedence and object lifecycle",function()
        utilityClient()
        H.stub(_G,"NAMEPLATE_BORDER_TARGET_COLOR",{r=.1,g=.2,b=.3})
        H.stub(_G,"NAMEPLATE_BORDER_FOCUS_TARGET_COLOR",{r=.4,g=.5,b=.6})
        H.stub(_G,"UnitIsGameObject",function(unit) return unit=="object" end)
        local b=CreateFrame("Button",nil,CreateFrame("Frame"),"NamePlateUnitFrameTemplate").HealthBarsContainer.healthBar
        b:SetIsFocus(true)
        T.ok(b.selectedBorder:IsShown() and not b.deselectedOverlay:IsShown())
        T.eq((b.selectedBorder:GetVertexColor()),.4)
        b:SetIsTarget(true)
        T.eq((b.selectedBorder:GetVertexColor()),26/255)
        b:SetIsTarget(false)
        T.eq((b.selectedBorder:GetVertexColor()),.4)
        b:SetIsFocus(false)
        T.ok(not b.selectedBorder:IsShown() and b.deselectedOverlay:IsShown())
        b:SetShouldUseSelectedBorder(false)
        b:UpdateSelectionBorder()
        T.ok(not b.selectedBorder:IsShown() and not b.deselectedOverlay:IsShown())
        b:SetUnit("object")
        T.ok(b:IsGameObject() and not b:IsShown())
        b:SetUnit(nil)
        T.ok(b:IsShown() and not b:IsGameObject())
        b:SetIsPlayer(true)
        T.ok(b:IsPlayer())
        b:SetShowOnlyName(true)
        T.ok(not b:IsShown())
        b:SetShowOnlyName(false)
        b:SetWidgetsOnlyMode(true)
        T.ok(not b:IsShown())
    end)
    local function plateAura(id,source,harmful)
        return {auraInstanceID=id,spellId=id+100,sourceUnit=source,isHarmful=harmful,isHelpful=not harmful,
            isStealable=false,nameplateShowPersonal=true,applications=3,duration=61,expirationTime=101,icon=50+id}
    end
    local function plateAuras()
        utilityClient()
        local f=CreateFrame("Button",nil,CreateFrame("Frame"),"NamePlateUnitFrameTemplate").AurasFrame
        local k=NamePlateConstants
        SetCVar(k.AURA_SCALE_CVAR,1)
        for _,index in pairs(Enum.NamePlateEnemyNpcAuraDisplay) do
            SetCVarBitfield(k.ENEMY_NPC_AURA_DISPLAY_CVAR,index,true)
        end
        H.stub(C_UnitAuras,"GetUnitAuras",function() return {} end)
        H.stub(C_Spell,"IsSpellImportant",function(id) return id==110 end)
        H.stub(C_Spell,"IsSpellCrowdControl",function(id) return id==109 end)
        H.stub(C_UnitAuras,"IsAuraFilteredOutByInstanceID",function(_,id) return id==8 end)
        f:SetUnit("player")
        return f,k
    end
    test("plate aura gaps: " .. client .. " item stacks, duration and tooltip ownership",function()
        utilityClient()
        local item=CreateFrame("Frame",nil,UIParent,"NameplateAuraItemTemplate")
        T.eq(item:GetWidth(),NamePlateConstants.AURA_ITEM_HEIGHT)
        local cd,hide
        item.Cooldown.SetCooldown=function(_,start,duration) cd={start,duration} end
        item.Cooldown.SetHideCountdownNumbers=function(_,value) hide=value end
        local a=plateAura(4,"player",true)
        item:SetAura(a)
        T.eq(item.spellID,104)
        T.eq(item.Icon:GetTexture(),54)
        T.eq(tonumber(item.CountFrame.Count:GetText()),3)
        T.same(cd,{40,61})
        T.eq(hide,true)
        a.applications,a.duration=1,60
        item:SetAura(a)
        T.ok(not item.CountFrame.Count:IsShown() and not hide)
        if client=="era" then
            item:SetUnit("target")
            local seen
            H.stub(_G,"GetAppropriateTooltip",function() return GameTooltip end)
            H.stub(GameTooltip,"SetUnitAuraByAuraInstanceID",function(_,unit,id) seen={unit,id} end)
            item:OnEnter()
            T.same(seen,{"target",4})
            T.ok(GameTooltip:IsShown())
            item:OnLeave()
            T.ok(not GameTooltip:IsShown())
            H.stub(GameTooltip,"SetSpellByID",function(_,id,pet) seen={id,pet} end)
            H.stub(GameTooltip,"IsOwned",function(_,owner) return owner==item end)
            item.auraInstanceID=nil
            item:UpdateTooltip()
            T.same(seen,{104,false})
        end
    end)
    test("plate aura gaps: " .. client .. " incremental filtering, source rules and recycling",function()
        local f=plateAuras()
        -- The idle character has no pet. Supply one for the client-specific source rule.
        H.stub(_G,"UnitIsUnit",function(a,b) return a==b end)
        T.eq(f.debuffFilterString,"HARMFUL|INCLUDE_NAME_PLATE_ONLY")
        T.eq(f.auraItemScale,1)
        local auras={}
        for id,source in ipairs({"player","pet","target"}) do auras[id]=plateAura(id,source,true) end
        auras[4]=plateAura(4,"target",true)
        auras[4].nameplateShowAll=true
        for _,id in ipairs({8,9,10,11}) do auras[#auras+1]=plateAura(id,"player",id<10) end
        f:RefreshAuras({addedAuras=auras})
        T.eq(f.debuffList:Size(),client=="era" and 4 or 3)
        T.eq(f.buffList:Size(),1)
        T.eq(f.crowdControlList:Size(),client=="era" and 1 or 2)
        T.eq(f.auraItemFramePool:GetNumActive(),client=="era" and 3 or 5)
        local updated=plateAura(1,"player",true)
        updated.applications=5
        H.stub(C_UnitAuras,"GetAuraDataByAuraInstanceID",function() return updated end)
        f:RefreshAuras({updatedAuraInstanceIDs={1},removedAuraInstanceIDs={9,10}})
        T.eq(f.debuffList[1],updated)
        T.eq(f.buffList:Size(),0)
        T.eq(f:RemoveAura(10),false)
        T.eq(f:UpdateAura(10),false)
        f:SetActive(false)
        f:RefreshAuras({removedAuraInstanceIDs={1}})
        T.eq(f.debuffList[1],updated)
        f:SetActive(true)
        f:RefreshAuras({isFullUpdate=true})
        T.eq(f.auraItemFramePool:GetNumActive(),0)
    end)
    test("plate aura gaps: " .. client .. " priority order, item limit and explicit preview",function()
        local f=plateAuras()
        local buffs={}
        for _,id in ipairs({2,1,10}) do
            local a=plateAura(id,"player",false)
            a.isStealable=true
            buffs[#buffs+1]=a
        end
        H.stub(C_UnitAuras,"GetUnitAuras",function(_,filter)
            return filter==f.buffFilterString and buffs or {}
        end)
        f:RefreshAuras()
        T.eq(f.buffList:Size(),3)
        T.eq(f.buffList:GetTop().spellId,110)
        local spells={}
        for row in f.auraItemFramePool:EnumerateActive() do
            T.eq(row:GetParent(),f.BuffListFrame)
            spells[row.layoutIndex]=row.spellID
        end
        T.same(spells,{110,101})
        f.explicitAuraList=f.buffList
        f.LossOfControlFrame:Show()
        f:SetExplicitValues({})
        T.eq(f.LossOfControlFrame.AuraItemFrame.spellID,110)
        T.eq(f.auraItemFramePool:GetNumActive(),7)
    end)
    test("plate aura gaps: " .. client .. " scale, display flags, loss of control and cleanup",function()
        local f,k=plateAuras()
        T.ok(f:IsEventRegistered("LOSS_OF_CONTROL_UPDATE"))
        f:UpdateScale({aura=1.25})
        T.eq(f.auraItemScale,1.25)
        SetCVar(k.AURA_SCALE_CVAR,.8)
        EventRegistry:TriggerEvent("CVAR_UPDATE",k.AURA_SCALE_CVAR,"0.8")
        T.eq(f.DebuffListFrame.stride,10)
        f:SetShowOnlyName(true)
        T.ok(not f:IsShown())
        f:SetShowOnlyName(false)
        f:SetWidgetsOnlyMode(true)
        T.ok(not f:IsShown())
        f:SetWidgetsOnlyMode(false)
        f:SetIsSimplified(true)
        T.ok(not f:IsShown())
        f:SetIsSimplified(false)
        f:SetIsFriend(true)
        T.ok(f:IsShown() and not f.BuffListFrame:IsShown())
        SetCVarBitfield(k.FRIENDLY_PLAYER_AURA_DISPLAY_CVAR,Enum.NamePlateFriendlyPlayerAuraDisplay.LossOfControl,true)
        f:SetIsPlayer(true)
        local loss={auraInstanceID=5}
        H.stub(C_LossOfControl,"GetActiveLossOfControlDataByUnit",function() return loss end)
        H.stub(C_UnitAuras,"GetAuraDataByAuraInstanceID",function(_,id) return plateAura(id,"target",true) end)
        f:OnEvent("LOSS_OF_CONTROL_ADDED")
        local item=f.LossOfControlFrame.AuraItemFrame
        T.eq(item.spellID,105)
        T.ok(item:IsShown())
        loss=nil
        f:OnEvent("LOSS_OF_CONTROL_UPDATE")
        T.ok(not item:IsShown())
        f:SetUnit(nil)
        T.ok(not f:IsShown() and not f:IsEventRegistered("LOSS_OF_CONTROL_ADDED"))
        SetCVar(k.AURA_SCALE_CVAR,1.3)
        EventRegistry:TriggerEvent("CVAR_UPDATE",k.AURA_SCALE_CVAR,"1.3")
        T.eq(f.DebuffListFrame.stride,10)
    end)
    test("event button gaps: " .. client .. " payloads, sound order and disabled releases",function()
        utilityClient()
        local button=Mixin(CreateFrame("Button"),EventButtonMixin)
        button:OnLoad_Intrinsic()
        T.ok(button.callbackTables)
        local log={}
        H.stub(_G,"PlaySound",function(id) log[#log+1]=id end)
        button.mouseDownSoundKitID,button.mouseUpSoundKitID,button.clickSoundKitID=11,12,13
        for _,event in ipairs({"OnEnter","OnMouseDown","OnMouseUp","OnClick","OnLeave","OnSizeChanged"}) do
            button:RegisterCallback(event,function(_,...) log[#log+1]={event,...} end,button)
        end
        local function cycle()
            button:OnEnter_Intrinsic(true)
            button:OnMouseDown_Intrinsic("RightButton",true)
            button:OnMouseUp_Intrinsic("RightButton",false)
            button:OnClick_Intrinsic("RightButton",true)
            button:OnLeave_Intrinsic(false)
            button:OnSizeChanged_Intrinsic(24,18)
        end
        cycle()
        T.same(log,{{"OnEnter"},{"OnMouseDown","RightButton"},11,{"OnMouseUp","RightButton",false},12,
            {"OnClick","RightButton",true},13,{"OnLeave"},{"OnSizeChanged",24,18}})
        log={}
        button:Disable()
        cycle()
        T.same(log,{{"OnMouseUp","RightButton",false},{"OnLeave"},{"OnSizeChanged",24,18}})
        button:Enable()
        button:RegisterCallback("OnClick",function(owner) owner:Disable() end,button)
        button:OnClick_Intrinsic("LeftButton",false)
        T.ok(not button:IsEnabled())
        T.eq(#log,3)
    end)
    test("event button gaps: " .. client .. " dropdown toggle registers both phases and handles only left down",function()
        utilityClient()
        local button=Mixin(CreateFrame("Button"),DropDownToggleButtonMixin)
        local phases
        button.RegisterForMouse=function(_,...) phases={...} end
        button:OnLoad_Intrinsic()
        T.same(phases,{"LeftButtonDown","LeftButtonUp"})
        T.eq(button:HandlesGlobalMouseEvent("LeftButton","GLOBAL_MOUSE_DOWN"),true)
        T.eq(button:HandlesGlobalMouseEvent("LeftButton","GLOBAL_MOUSE_UP"),false)
        T.eq(button:HandlesGlobalMouseEvent("RightButton","GLOBAL_MOUSE_DOWN"),false)
    end)
    test("scroll bar gaps: " .. client .. " vertical layout, allowed state and clamping",function()
        utilityClient()
        local b=CreateFrame("EventFrame",nil,UIParent,"MinimalScrollBar")
        b.Track:SetHeight(100)
        b:Init(.25,.1)
        local thumb=b:GetThumb()
        T.eq(thumb:GetHeight(),25)
        T.eq(b:GetTrack():GetFrameLevel(),b:GetFrameLevel()+2)
        T.ok(not b.Back:IsEnabled() and b.Forward:IsEnabled())
        local changes={}
        b:RegisterCallback("OnAllowScrollChanged",function(_,value) changes[#changes+1]=value end)
        b:SetScrollPercentage(.4,true)
        T.eq(select(5,thumb:GetPoint()),-30)
        b:SetScrollAllowed(false)
        b:SetScrollAllowed(false)
        T.same(changes,{false})
        T.ok(not thumb:IsEnabled())
        b:SetHideTrackIfThumbExceedsTrack(true)
        b.Track:SetHeight(10)
        b:Update()
        T.ok(not b.Track:IsShown() and not thumb:IsShown())
        b:SetHideIfUnscrollable(true)
        b:SetVisibleExtentPercentage(2)
        T.ok(not b:IsShown())
    end)
    test("scroll bar gaps: " .. client .. " stepper repeat, leave and thumb drag",function()
        utilityClient()
        local b=CreateFrame("EventFrame",nil,UIParent,"MinimalScrollBar")
        b.Track:SetHeight(100)
        b:Init(.25,.125)
        local f=b.Forward
        T.eq(f.direction,ScrollControllerMixin.Directions.Increase)
        f:TriggerEvent("OnMouseDown","LeftButton")
        T.eq(b:GetScrollPercentage(),.125)
        f:TriggerEvent("OnLeave",f)
        b:GetScript("OnUpdate")(b,1)
        T.eq(b:GetScrollPercentage(),.125)
        f:TriggerEvent("OnEnter",f)
        b:GetScript("OnUpdate")(b,1)
        T.eq(b:GetScrollPercentage(),.25)
        f:TriggerEvent("OnMouseUp","LeftButton")
        T.eq(b:GetScript("OnUpdate"),nil)
        local y=80
        b.SelectCursorComponent=function() return y end
        b:EnableInternalPriority()
        b:GetThumb():TriggerEvent("OnMouseDown","LeftButton")
        b:ScrollToEnd(true)
        T.eq(b:GetScrollPercentage(),.25)
        y=42.5
        b:GetScript("OnUpdate")(b,.01)
        T.eq(b:GetScrollPercentage(),.75)
        b:GetThumb():TriggerEvent("OnMouseUp","LeftButton")
        T.eq(b:GetScript("OnUpdate"),nil)
    end)
    test("scroll bar gaps: " .. client .. " trim horizontal paging and atlases",function()
        utilityClient()
        local b=CreateFrame("EventFrame",nil,UIParent,"WowTrimHorizontalScrollBar")
        T.eq(b.Back.direction,ScrollControllerMixin.Directions.Decrease)
        b.Track:SetWidth(200)
        b:Init(.5,.1)
        T.ok(b:IsHorizontal())
        b:SetScrollPercentage(.5,true)
        local thumb=b:GetThumb()
        T.eq((select(4,thumb:GetPointByName(b.thumbAnchor))),(200-thumb:GetWidth())*.5)
        b.Back.over=true
        b.Back:OnButtonStateChanged()
        T.ok(b.Back.Overlay:IsShown())
        T.eq(b.Back.Texture:GetAtlas(),b.Back.upTexture)
        thumb.GetLeft=function() return 50 end
        thumb.GetRight=function() return 150 end
        b.SelectCursorComponent=function() return 999 end
        b:OnTrackMouseDown(b.Track,"LeftButton")
        T.eq(b:GetScrollPercentage(),1)
        b.Track:GetScript("OnMouseUp")(b.Track,"LeftButton")
        T.eq(b:GetScript("OnUpdate"),nil)
    end)
    test("map filter gaps: " .. client .. " menu callbacks notify and reset defaults", function()
        utilityClient()
        local menu = CreateFromMixins(WowDropdownFilterBehaviorMixin)
        menu.ResetButton = CreateFrame("Button")
        menu:OnLoad()
        local default, value = true
        menu:SetDefaultCallback(function() default=true end)
        menu:SetIsDefaultCallback(function() return default end)
        menu:SetUpdateCallback(function(v) value=v end)
        menu:OnShow()
        T.ok(not menu.ResetButton:IsShown())
        default = false
        menu:OnMenuResponse(nil,"selection")
        T.eq(value,"selection")
        T.ok(menu.ResetButton:IsShown())
        menu:Reset()
        T.ok(not menu.ResetButton:IsShown() and not default)
        menu:OnMenuAssigned()
        T.ok(menu.ResetButton:IsShown())
        menu.ResetButton:Click()
        T.ok(default and not menu.ResetButton:IsShown())
    end)
    test("map filter gaps: " .. client .. " tracking menu drives settings and refreshes map",function()
        utilityClient()
        local parent,refreshes = CreateFrame("Frame"),0
        function parent:RefreshAllDataProviders() refreshes = refreshes+1 end
        function parent:GetMapID() return nil end
        function parent:ShouldCombineMapAndQuestMenu() return false end
        H.stub(_G,"GetProfessions",function() return 1,nil,3,4 end)
        local f = CreateFrame("DropdownButton",nil,parent,"WorldMapTrackingOptionsButtonTemplate")
        if client=="forever" then f:OnLoad() end
        SetCVar("questPOI","0")
        f:OnShow()
        local root = f:GetMenuDescription()
        T.eq(root:GetTag(),"MENU_WORLD_MAP_TRACKING")
        local function find(menu,data)
            for _,desc in menu:EnumerateElementDescriptions() do
                if desc:GetData()==data and desc:IsCheckbox() then return desc end
            end
        end
        if client=="era" then
            local show=find(root,"questPOI")
            T.ok(not show:IsSelected())
            show:Pick(1)
            T.ok(GetCVarBool("questPOI"))
            T.eq(refreshes,1)
            T.ok(find(root,"digSites"))
            T.eq(find(root,"worldQuestFilterGold"),nil)
            function parent:GetMapID() return 99 end
            H.stub(MapUtil,"MapHasEmissaries",function(id) return id==99 end)
            f:GenerateMenu()
            root = f:GetMenuDescription()
            T.ok(find(root,"primaryProfessionsFilter") and find(root,"secondaryProfessionsFilter"))
            find(root,"worldQuestFilterGold"):Pick(1)
            f:OnSelection("tamers",true)
            T.ok(GetCVarBool("showTamers"))
            T.eq(refreshes,3)
            f:OnMouseDown()
            T.ok(f.IconOverlay:IsShown())
            f:OnMouseUp()
            T.ok(not f.IconOverlay:IsShown())
        else
            local options = f:GetWorldMapFilters()
            T.eq(options.showDungeonEntrancesOnMap,nil)
            T.ok(not f:CanShowRefreshAccountCompletedQuestFilterTutorial())
            T.eq(options.showQuestLevel:GetText(),SHOW_QUEST_LEVELS)
            T.eq(options.showQuestDifficultyColor:GetTooltipText(),QUEST_DIFFICULTY_FILTER_DESCRIPTION)
            local show = find(root,options.questPOI)
            T.ok(show and not show:IsSelected())
            show:Pick(1)
            T.ok(GetCVarBool("questPOI") and show:IsSelected())
            options.questPOI:Set(not options.questPOI:GetDefault())
            f:OnMenuResponse(nil,show)
            T.ok(f.ResetButton:IsShown())
            f.ResetButton:Click()
            T.ok(options.questPOI:IsDefault())
            function parent:GetMapID() return 1550 end
            function parent:ShouldCombineMapAndQuestMenu() return true end
            f:GenerateMenu()
            root = f:GetMenuDescription()
            local world = find(root,options.questPOIWQ)
            T.ok(world and find(world,options.primaryProfessionsFilter) and find(world,options.secondaryProfessionsFilter))
            local before = GetCVarBool("showQuestObjectivesInLog")
            find(root,nil):Pick(1)
            T.eq(GetCVarBool("showQuestObjectivesInLog"),not before)
            f:OnMouseDown()
            T.eq(f.Icon:GetAtlas(),f.mouseDownAtlas)
            f:OnMouseUp()
            T.eq(f.Icon:GetAtlas(),f.mouseUpAtlas)
            f:Refresh()
            T.eq(refreshes,1)
        end
    end)
    if client=="forever" then
        test("map filter gaps: forever live menu click sends one response and shows a tooltip",function()
            utilityClient()
            local parent = CreateFrame("Frame")
            function parent:GetMapID() return nil end
            function parent:ShouldCombineMapAndQuestMenu() return false end
            local f = CreateFrame("DropdownButton",nil,parent,"WorldMapTrackingOptionsButtonTemplate")
            f:OnLoad()
            local assigned,updates,changed = 0,0
            local onAssigned = f.OnMenuAssigned
            function f:OnMenuAssigned()
                assigned = assigned+1
                onAssigned(self)
            end
            f:SetUpdateCallback(function(desc) updates,changed=updates+1,desc end)
            f:OnShow()
            T.eq(assigned,1)
            local root = f:OpenMenu()
            T.eq(assigned,2)
            local menu = Menu.GetManager():GetOpenMenu()
            local row = menu.rows[2]
            local desc = row.description
            T.ok(desc:GetData()==f:GetWorldMapFilter("questPOI"))
            row:GetScript("OnEnter")(row)
            T.ok(GameTooltip:IsShown() and GameTooltip:GetOwner()==row)
            row:GetScript("OnLeave")(row)
            T.ok(not GameTooltip:IsShown())
            local selected = desc:IsSelected()
            row:Click()
            T.eq(desc:IsSelected(),not selected)
            T.eq(updates,1)
            T.ok(changed==desc and f:GetMenuDescription()==root)
            f:CloseMenu()
            local tracking = f:GetWorldMapFilter("trivialQuests")
            local called
            H.stub(Settings,"GetSetting",function(key) return key=="PROXY_TRIVIAL_QUEST_FILTERING" end)
            H.stub(Settings,"SetValue",function(_,value) called=value end)
            tracking:Set(false)
            T.eq(called,false)
        end)
        test("map filter gaps: forever counts unchecked filters and hides an empty tooltip",function()
            utilityClient()
            local parent = CreateFrame("Frame")
            parent.worldMapFilters = {
                {Get=function() return false end,GetText=function() return "Hidden" end},
                {Get=function() return true end,GetText=function() return "Shown" end},
            }
            Mixin(parent,WorldMapTrackingOptionsButtonMixin)
            local c = CreateFrame("Frame",nil,parent)
            Mixin(c,WorldMapTrackingOptionsFilterCounterMixin)
            c.Count = c:CreateFontString(nil, nil, "GameFontNormal")
            c:FullRefresh()
            T.eq(tonumber(c.Count:GetText()),1)
            T.same(c.activeFilters,{"Hidden"})
            c:OnEnter()
            T.ok(GameTooltip:IsShown() and GameTooltip:GetOwner()==c)
            c:OnLeave()
            T.ok(not GameTooltip:IsShown())
            parent.worldMapFilters={}
            c:FullRefresh()
            T.ok(not c:IsShown() and not c.Count:IsShown())
            c:TryShowTooltip()
            T.ok(not GameTooltip:IsShown())
        end)
    end
    test("quest frame gaps: " .. client .. " events switch panels and refresh only the active rewards", function()
        utilityClient()
        local f, rewards, progress, greetings = QuestFrame, 0, 0, 0
        H.stub(_G,"QuestInfo_ShowRewards",function() rewards = rewards+1 end)
        H.stub(_G,"QuestFrameProgressItems_Update",function() progress = progress+1 end)
        H.stub(_G,"QuestFrameGreetingPanel_OnShow",function() greetings = greetings+1 end)
        QuestFrame_OnLoad(f)
        T.ok(f:IsEventRegistered("QUEST_GREETING") and f:IsEventRegistered("LEARNED_SPELL_IN_SKILL_LINE"))
        if client=="era" then T.same({f:GetSize()},{384,512}) end
        local function event(name,...) f:GetScript("OnEvent")(f,name,...) end
        T.ok(not f:IsShown())
        event("QUEST_ITEM_UPDATE")
        event("PORTRAITS_UPDATED")
        T.ok(not f:IsShown() and rewards==0)
        event("QUEST_GREETING")
        T.ok(f:IsShown() and QuestFrameGreetingPanel:IsShown())
        event("QUEST_LOG_UPDATE")
        T.eq(greetings,2)
        event("QUEST_DETAIL",0)
        T.ok(QuestFrameDetailPanel:IsShown() and not QuestFrameGreetingPanel:IsShown())
        event("QUEST_LOG_UPDATE")
        T.eq(greetings,2)
        event("QUEST_ITEM_UPDATE")
        T.eq(rewards,1)
        event("QUEST_PROGRESS")
        T.ok(QuestFrameProgressPanel:IsShown() and not QuestFrameDetailPanel:IsShown())
        event("QUEST_ITEM_UPDATE")
        T.eq(progress,1)
        QuestFrameCompleteQuestButton:Disable()
        event("QUEST_COMPLETE")
        T.ok(QuestFrameCompleteQuestButton:IsEnabled() and QuestFrameRewardPanel:IsShown())
        event("QUEST_ITEM_UPDATE")
        T.eq(rewards,2)
        event("QUEST_FINISHED")
        T.ok(not f:IsShown())
        event("UNIT_PORTRAIT_UPDATE","questnpc")
        T.ok(not f:IsShown())
    end)
    test("quest frame gaps: " .. client .. " item and area offers close without opening details", function()
        utilityClient()
        local closed, sound, offers = 0,0,{}
        H.stub(_G,"GetQuestID",function() return 37 end)
        H.stub(_G,"CloseQuest",function() closed=closed+1 end)
        H.stub(_G,"PlayAutoAcceptQuestSound",function() sound=sound+1 end)
        if client=="forever" then
            H.stub(QuestObjectiveTracker,"AddAutoQuestPopUp",function(_,id,kind,item)
                offers[#offers+1] = {id,kind,item}
                return item~=nil
            end)
        end
        QuestFrame_OnEvent(QuestFrame,"QUEST_DETAIL",51)
        T.eq(closed,1)
        T.eq(sound,1)
        T.ok(not QuestFrameDetailPanel:IsShown())
        if client=="era" then
            T.eq(QUEST_FRAME_AUTO_ACCEPT_QUEST_ID,37)
            T.eq(QUEST_FRAME_AUTO_ACCEPT_QUEST_START_ITEM_ID,51)
            QuestFrame_OnEvent(QuestFrame,"QUEST_DETAIL",0)
            T.eq(QUEST_FRAME_AUTO_ACCEPT_QUEST_ID,0)
        else
            H.stub(_G,"QuestGetAutoAccept",function() return true end)
            H.stub(_G,"QuestIsFromAreaTrigger",function() return true end)
            QuestFrame_OnEvent(QuestFrame,"QUEST_DETAIL")
            T.same(offers,{{37,"OFFER",51},{37,"OFFER"}})
            T.eq(sound,1)
            H.stub(_G,"QuestIsFromAdventureMap",function() return true end)
            QuestFrame_OnEvent(QuestFrame,"QUEST_DETAIL",62)
            T.eq(closed,2)
            T.eq(#offers,2)
            SplashFrame:Show()
            QuestFrame_OnEvent(QuestFrame,"QUEST_PROGRESS")
            T.ok(not QuestFrameProgressPanel:IsShown())
            T.eq(closed,3)
        end
    end)
    test("quest frame gaps: " .. client .. " material colors, contrast and spacer", function()
        utilityClient()
        local label = UIParent:CreateFontString()
        H.stub(_G,"GetQuestBackgroundMaterial",function() return nil end)
        T.eq((QuestFrame_GetMaterial()),"Parchment")
        H.stub(_G,"GetQuestBackgroundMaterial",function() return "Stone" end)
        T.eq((QuestFrame_GetMaterial()),"Stone")
        local function rgb(r,g,b) return {r,g,b} end
        QuestFrame_SetTextColor(label,"Stone")
        T.same(rgb(label:GetTextColor()),W.widgetColor(MATERIAL_TEXT_COLOR_TABLE.Stone:GetRGB()))
        QuestFrame_SetTitleTextColor(label,"Stone")
        T.same(rgb(label:GetTextColor()),W.widgetColor(MATERIAL_TITLETEXT_COLOR_TABLE.Stone:GetRGB()))
        if client=="era" then
            local spacer = CreateFrame("Frame")
            QuestFrame_SetAsLastShown(label,spacer)
            T.ok(select(2,spacer:GetPoint())==label)
            QuestFrame_SetAsLastShown(label)
            T.ok(select(2,QuestLogSpacerFrame:GetPoint())==label)
        else
            T.eq(QuestTextContrast.GetTextureKitBackgroundAtlas(nil),"QuestBG-Parchment")
            SetCVar("QuestTextContrast","4")
            T.same({QuestFrame_GetMaterial()},{"Parchment",false})
            T.eq(QuestTextContrast.GetDefaultBackgroundAtlas(),"QuestBG-Parchment-Accessibility4")
            T.eq(QuestTextContrast.GetDefaultDetailsBackgroundAtlas(),"QuestDetailsBackgrounds-Accessibility_Dark")
            QuestFrame_SetMaterial(QuestFrameGreetingPanel,"Parchment")
            T.eq(QuestFrameGreetingPanel.Bg:GetAtlas(),"QuestBG-Parchment-Accessibility4")
            QuestFrame_SetTextColor(label,"Parchment")
            T.same(rgb(label:GetTextColor()),W.widgetColor(MATERIAL_TEXT_COLOR_TABLE.Stone:GetRGB()))
        end
    end)
    if client=="era" then
        test("quest frame gaps: era offset title clicks, watches, chat links and headers",function()
            local state = utilityClient().character.state()
            state.quests = {{id=11,title="A"},{id=12,title="B",objectives={{text="Visit"}}}}
            local row = CreateFrame("Button")
            row:SetID(1)
            row:SetText("  B")
            QuestLogListScrollFrame.offset = 1
            local shift,chat,inserted = false,false
            H.stub(_G,"IsShiftKeyDown",function() return shift end)
            H.stub(_G,"IsModifiedClick",function(key) return key=="CHATLINK" and chat end)
            H.stub(ChatFrameUtil,"GetActiveWindow",function() return true end)
            H.stub(ChatFrameUtil,"InsertLink",function(text) inserted=text end)
            QuestLogTitleButton_OnClick(row,"LeftButton")
            T.eq(GetQuestLogSelection(),2)
            shift = true
            QuestLogListScrollFrame.offset = 1
            QuestLogTitleButton_OnClick(row,"LeftButton")
            T.ok(IsQuestWatched(2))
            T.eq(QUEST_WATCH_LIST[1].id,12)
            QuestLogListScrollFrame.offset = 1
            QuestLogTitleButton_OnClick(row,"LeftButton")
            T.ok(not IsQuestWatched(2) and #QUEST_WATCH_LIST==0)
            chat = true
            row.isHeader = true
            QuestLogTitleButton_OnClick(row,"LeftButton")
            T.eq(inserted,nil)
            row.isHeader = false
            QuestLogTitleButton_OnClick(row,"LeftButton")
            T.eq(inserted,"B")
        end)
    end
    test("mail frame gaps: " .. client .. " opening respects delay, pending commands, failures and cancellation", function()
        local box = utilityClient().character.state().mail
        box.open = true
        box[1] = {cod=99,items={{id=6948}}}
        box[2] = {money=24,items={[2]={id=6948},[4]={id=117}}}
        local calls = {}
        H.stub(_G,"TakeInboxMoney",function(i) calls[#calls+1] = i; box[i].money = 0 end)
        H.stub(_G,"TakeInboxItem",function(i,j) calls[#calls+1] = i*100+j end)
        MailFrame:Show()
        local b = OpenAllMail
        if client == "forever" then T.ok(MailFrame.InboxFrame.OpenAllMail == b) end
        T.eq(b.mailIndex,1)
        b:Click()
        T.ok(not b:IsEnabled() and b:IsEventRegistered("MAIL_INBOX_UPDATE"))
        T.eq(b:GetText(),OPEN_ALL_MAIL_BUTTON_OPENING)
        T.same(calls,{2})
        box.pendingCommands = 1
        b:OnUpdate(.2)
        T.eq(b.timeUntilNextRetrieval,.15)
        box.pendingCommands = 0
        b:OnUpdate(.1)
        T.same(calls,{2})
        b:OnUpdate(.06)
        T.same(calls,{2,204})
        b:OnEvent("MAIL_FAILED",117)
        b:OnUpdate(.2)
        T.same(calls,{2,204,202})
        table.remove(box,1)
        b:OnEvent("MAIL_INBOX_UPDATE")
        T.eq(b.mailIndex,1)
        T.eq(b.attachmentIndex,ATTACHMENTS_MAX)
        if client == "forever" then
            T.ok(box.openingAll and b:IsItemFailed(117))
            b:OnEvent("MAIL_OPEN_ALL_CANCELED")
            T.eq(box.openingAll,false)
        else
            T.ok(b:IsItemBlacklisted(117))
            b:Hide()
        end
        T.ok(b:IsEnabled() and not b:IsEventRegistered("MAIL_FAILED"))
        T.eq(b.timeUntilNextRetrieval,nil)
        T.eq(b:GetText(),OPEN_ALL_MAIL_BUTTON)
        box[1], box[2] = {isGM=true,money=10}, {money=30}
        b:StartOpening()
        T.same(calls,{2,204,202,2})
        T.eq(box[1].money,10)
        b:OnUpdate(.2)
        T.ok(b:IsEnabled())
        box[2].money = 12
        H.stub(C_Container,"CalculateTotalNumberOfFreeBagSlots",function() return 0 end)
        b:StartOpening()
        T.ok(b:IsEnabled())
        T.eq(#calls,4)
    end)
    if client == "era" then
        test("mail frame gaps: era inbox page, attachments and open letter", function()
            local box = utilityClient().character.state().mail
            for i=1,8 do box[i] = {subject="Letter "..i, sender="Merchant", stationeryIcon=44, read=true} end
            box[8] = {subject="Delivery",sender="Trader",text="Package",money=9,items={[3]={id=6948,count=2}},
                takeable=true,textCreated=false,canComplain=true,stationeryIcon=50,packageIcon=51}
            InboxFrame.pageNum = 1
            InboxFrame_Update()
            T.eq(MailItem1Subject:GetText(),"Letter 1")
            T.ok(InboxNextPageButton:IsEnabled() and not InboxPrevPageButton:IsEnabled())
            InboxFrame.pageNum, InboxFrame.openMailID = 2, 8
            InboxFrame_Update()
            T.eq(MailItem1Button.index,8)
            T.eq(MailItem1Sender:GetText(),"Trader")
            T.eq(MailItem1ButtonIcon:GetTexture(),51)
            T.ok(MailItem1Button:GetChecked() and not MailItem2Button:IsShown())
            T.ok(not InboxNextPageButton:IsEnabled() and InboxPrevPageButton:IsEnabled())
            OpenMailFrame.updateButtonPositions = true
            OpenMail_Update()
            T.eq(OpenMailSender.Name:GetText(),"Trader")
            T.eq(OpenMailSubject:GetText(),"Delivery")
            T.ok(box[8].read and OpenMailReportSpamButton:IsShown() and OpenMailReplyButton:IsEnabled())
            T.eq(OpenMailFrame.itemButtonCount,3)
            T.eq(OpenMailFrame.money,9)
            T.eq(OpenMailFrame.itemName,GetInboxItem(8,3))
            T.ok(OpenMailLetterButton:IsShown() and OpenMailAttachmentButton3:IsShown())
            T.eq(OpenMailFrame.activeAttachmentRowPositions[1].cursorxstart,2)
            box[8] = {subject="Bill", cod=50, canDelete=true}
            OpenMail_Update()
            T.eq(OpenMailFrame.cod,50)
            T.eq(OpenMailFrame.itemButtonCount,0)
            T.ok(not OpenMailMoneyButton:IsShown() and not OpenMailReplyButton:IsEnabled())
            T.eq(OpenMailDeleteButton:GetText(),DELETE)
            box[8].invoice = {invoiceType="seller",playerName="Trader",itemName="Ore",count=3,
                bid=100,buyout=100,deposit=8,consignment=5}
            OpenMail_Update()
            T.ok(OpenMailInvoiceFrame:IsShown() and OpenMailInvoiceSalePrice:IsShown())
            T.eq(OpenMailTransactionAmountMoneyFrame.staticMoney,103)
            box[8].invoice.invoiceType="buyer"
            OpenMail_Update()
            T.ok(not OpenMailInvoiceSalePrice:IsShown())
            T.eq(OpenMailTransactionAmountMoneyFrame.staticMoney,100)
            box[8].invoice.invoiceType="seller_temp_invoice"
            OpenMail_Update()
            T.ok(OpenMailInvoiceNotYetSent:IsShown() and OpenMailInvoiceMoneyDelay:IsShown())
        end)
        test("mail frame gaps: era item translation, page material and close", function()
            utilityClient()
            local f, text = ItemTextFrame
            ItemTextFrame_OnLoad(f)
            T.ok(f:IsEventRegistered("ITEM_TEXT_READY") and not ItemTextScrollFrameScrollBar:IsShown())
            H.stub(_G,"ItemTextGetItem",function() return "Letter" end)
            H.stub(_G,"ItemTextGetMaterial",function() return "Stone" end)
            H.stub(_G,"ItemTextGetCreator",function() return "Scribe" end)
            H.stub(_G,"ItemTextGetText",function() return "Words" end)
            H.stub(_G,"ItemTextGetPage",function() return 2 end)
            H.stub(_G,"ItemTextHasNextPage",function() return false end)
            H.stub(ItemTextPageText,"SetText",function(_,v) text=v end)
            ItemTextFrame_OnEvent(f,"ITEM_TEXT_BEGIN")
            T.eq(ItemTextTitleText:GetText(),"Letter")
            T.ok(not ItemTextScrollFrame:IsShown())
            ItemTextFrame_OnEvent(f,"ITEM_TEXT_TRANSLATION",4)
            ItemTextFrame_OnUpdate(f,1.25)
            T.eq(ItemTextStatusBar:GetValue(),1.25)
            ItemTextFrame_OnEvent(f,"ITEM_TEXT_READY")
            T.eq(text,"\nWords\n\n"..ITEM_TEXT_FROM.."\nScribe\n")
            T.ok(ItemTextScrollFrame:IsShown() and not ItemTextStatusBar:IsShown())
            T.ok(ItemTextPrevPageButton:IsShown() and not ItemTextNextPageButton:IsShown())
            T.ok(ItemTextMaterialTopLeft:IsShown())
            ItemTextFrame_OnEvent(f,"ITEM_TEXT_CLOSED")
            T.ok(not f:IsShown())
        end)
    end
    test("player frame gaps: " .. client .. " attachment scale and bar visuals", function()
        utilityClient()
        local cast = PlayerCastingBarFrame
        local bottom = client == "era" and PlayerFrameBottomManagedFramesContainer or PlayerBottomManagedFrameContainer
        bottom:SetHeight(24)
        bottom:Show()
        PlayerFrame:SetScale(.75)
        cast:SetScale(.5)
        cast.attachedToPlayerFrame = true
        PlayerFrame_AdjustAttachments()
        local point, parent, to, x, y = cast:GetPoint()
        T.ok(parent == PlayerFrame)
        T.same({point,to,x,y}, {"TOPRIGHT","BOTTOMRIGHT",-48,-24})
        bottom:Hide()
        PlayerFrame_AdjustAttachments()
        T.eq(select(5, cast:GetPoint()), 24)
        cast.attachedToPlayerFrame = false
        bottom:Show()
        PlayerFrame_AdjustAttachments()
        T.eq(select(5, cast:GetPoint()), 24)
        if client == "era" then
            T.ok(PlayerFrame_GetHealthBar() == PlayerFrame.HealthBar)
            T.ok(PlayerFrame_GetManaBar() == PlayerFrame.ManaBar)
            return
        end
        local main = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
        local health, mana = PlayerFrame_GetHealthBar(), PlayerFrame_GetManaBar()
        T.ok(PlayerFrame_GetHealthBarContainer() == main.HealthBarsContainer)
        T.ok(health == main.HealthBarsContainer.HealthBar and mana == main.ManaBarArea.ManaBar)
        T.ok(PlayerFrame_GetTempMaxHealthLossBar() == main.HealthBarsContainer.PlayerFrameTempMaxHealthLoss)
        PlayerFrame_UpdateHealthBarVisuals()
        T.same({main.HealthBarsContainer:GetSize()}, {124,15})
        T.eq(health:GetHeight(), 20)
        T.eq(select(5, health:GetPoint()), 3)
        T.eq(main.HealthBarsContainer.HealthBarMask:GetAtlas(), "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask")
        PlayerFrame_UpdateStatusTextureVisuals()
        T.eq(main.StatusTexture:GetAtlas(), "UI-HUD-UnitFrame-Player-PortraitOn-Status")
        PlayerFrame_UpdateManaBarVisuals()
        PlayerFrame_UpdateFlashTextureVisuals()
        T.same({mana:GetSize()}, {124,10})
        T.eq(mana.ManaBarMask:GetAtlas(), "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask")
        local flash = PlayerFrame.PlayerFrameContainer.FrameFlash
        T.eq(flash:GetAtlas(), "UI-HUD-UnitFrame-Player-PortraitOn-InCombat")
        PlayerFrame.activeAlternatePowerBar = CreateFrame("StatusBar")
        T.ok(PlayerFrame_GetAlternatePowerBar() == PlayerFrame.activeAlternatePowerBar)
        PlayerFrame_UpdateManaBarVisuals()
        PlayerFrame_UpdateFlashTextureVisuals()
        T.eq(mana.ManaBarMask:GetAtlas(), "Unit_BarMask")
        T.eq(flash:GetAtlas(), "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource-InCombat")
    end)
    test("player frame gaps: " .. client .. " PvP indicator, faction and timer reset", function()
        utilityClient()
        local pvp, ffa = true, false
        H.stub(_G, "UnitIsPVP", function() return pvp end)
        H.stub(_G, "UnitFactionGroup", function() return "Alliance", "Alliance" end)
        H.stub(_G, "UnitIsPVPFreeForAll", function() return ffa end)
        if client == "era" then
            H.stub(_G, "IsPVPTimerRunning", function() return true end)
            H.stub(_G, "GetPVPTimer", function() return 99 end)
            PlayerFrame_UpdatePVPTimer()
        else
            PlayerPVPTimerText:Show()
            PlayerPVPTimerText.timeLeft = 99
        end
        local info = PlayerFrame_UpdatePvPStatus()
        T.eq(PlayerPVPTimerText.timeLeft, 99)
        if client == "era" then
            T.ok(PlayerPVPIcon:IsShown() and PlayerPVPIconHitArea:IsShown())
            T.eq(PlayerPVPIconHitArea.tooltipTitle, "Alliance")
        else
            T.ok(info.showPvPIcon and PlayerFrame_GetPvPIndicatorElements().pvpIcon:IsShown())
            T.ok(not PlayerFrame_CanPlayPVPUpdateSound())
        end
        ffa = true
        PlayerFrame_UpdatePvPStatus()
        if client == "era" then T.eq(PlayerPVPIconHitArea.tooltipTitle, PVPFFA) end
        T.ok(not PlayerPVPTimerText:IsShown())
        T.eq(PlayerPVPTimerText.timeLeft, nil)
        pvp, ffa = false, false
        PlayerFrame_UpdatePvPStatus()
        if client == "era" then T.ok(not PlayerPVPIcon:IsShown() and not PlayerPVPIconHitArea:IsShown())
        else T.ok(PlayerFrame_CanPlayPVPUpdateSound()) end
    end)
    test("player frame gaps: " .. client .. " fractional counter and expired buff timers", function()
        utilityClient()
        local bar = CreateFrame("Frame", "CTPowerCounter", UIParent, "UnitPowerBarAltCounterTemplate")
        bar.unit, bar.isCounter = "player", true
        H.stub(_G, "GetUnitPowerBarInfo", function() return {fractionalCounter=true} end)
        H.stub(_G, "UnitPowerMax", function() return 45 end)
        H.stub(_G, "GetUnitPowerBarTextureInfo", function(_, index) return index, 1, 1, 1 end)
        CounterBar_SetUp(bar)
        T.eq(bar.maxValue, 45)
        T.ok(bar:IsEventRegistered("UNIT_POWER_UPDATE") and bar:IsEventRegistered("UNIT_MAXPOWER"))
        T.eq(bar.startIndex, 4)
        T.eq(bar:GetWidth(), 80)
        T.eq(CounterBar_GetDigit(0), 11)
        T.eq(CounterBar_GetDigit(0,true), 0)
        T.same({CounterBar_GetNumberCoord(10)}, {.25,.375,.5,1})
        T.ok(bar.digit5:IsShown() and not bar.digit6:IsShown())
        CounterBar_UpdateCount(bar, 12, true)
        T.eq(bar.count, 12)
        bar:SetScript("OnUpdate", PlayerBuffTimer_OnUpdate)
        bar.timerExpiration = GetTime() + 10.75
        PlayerBuffTimer_OnUpdate(bar, .01)
        T.eq(bar.count, 10)
        T.ok(not bar.animUp and bar.digit4.numberMask:IsShown())
        T.ok(bar:GetScript("OnUpdate") ~= PlayerBuffTimer_OnUpdate)
        CounterBar_OnUpdate(bar, .25)
        CounterBar_OnUpdate(bar, .01)
        T.ok(bar:GetScript("OnUpdate") == PlayerBuffTimer_OnUpdate)
        T.ok(not bar.digit4.numberMask:IsShown())
        CounterBar_UpdateCount(bar, 14)
        T.ok(bar.animUp and bar.digit4.numberMask:IsShown())
        CounterBar_OnUpdate(bar, .1)
        CounterBar_OnUpdate(bar, .1)
        T.eq(bar.digit4.numberMask:GetHeight(), 16)
        CounterBar_OnUpdate(bar, .1)
        local current, forced
        H.stub(_G, "UnitPowerBarAlt_SetPower", function(_, value, force) current, forced = value, force end)
        bar.isCounter = false
        PlayerBuffTimer_OnUpdate(bar, 2)
        T.eq(current, 10.75)
        T.eq(forced, true)
        bar.timerExpiration = GetTime() - 1
        PlayerBuffTimer_OnUpdate(bar, .01)
        T.eq(current, 0)
        T.eq(bar:GetScript("OnUpdate"), nil)
    end)
    test("continuable gaps: " .. client .. " immediate, reentrant and protected completion", function()
        utilityClient()
        local group, calls = ContinuableContainer:Create(), {}
        T.raises(function() group:ContinueOnLoad(42) end, "Usage: ContinuableContainer:ContinueOnLoad(callbackFunction)")
        local sync = { IsDataEvictable = function() return false end }
        local method = client == "era" and "ContinueWithCancelOnItemLoad" or "ContinueWithCancelOnRecordLoad"
        sync[method] = function(_, callback)
            callback(123, true)
            return function() calls[#calls+1] = "unexpected cancel" end
        end
        local immediate = group:ContinueOnLoad(function()
            calls[#calls+1] = "first"
            group:AddContinuable(sync)
            group:ContinueOnLoad(function() calls[#calls+1] = "nested" end)
        end)
        if client == "era" then T.eq(immediate, nil) else T.eq(immediate, true) end
        T.same(calls, {"first", "nested"})
        T.ok(not group:AreAnyLoadsOutstanding())
        local check = group.CheckIfSatisfied or group.CheckIfSatisifed
        T.eq(select("#", check(group)), client == "era" and 0 or 1)
        group:Cancel()
        local saved = geterrorhandler()
        T.finally(function() seterrorhandler(saved) end)
        local caught
        seterrorhandler(function(err) caught = err end)
        group:ContinueOnLoad(function() error("continuation failure") end)
        T.ok(caught and caught:find("continuation failure", 1, true))
        T.eq(group.callbackFunction, nil)
    end)
    test("continuable gaps: " .. client .. " queued item loads, cancellation and failed records", function()
        local st = utilityClient()
        local group, cancelled, calls = ContinuableContainer:Create(), ContinuableContainer:Create(), {}
        local first, second = Item:CreateFromItemID(1006948), Item:CreateFromItemID(1006949)
        if client == "era" then
            T.eq(group.AddContinuables, nil)
            group:AddContinuable(first)
            group:AddContinuable(second)
        else
            group:AddContinuables({first=first,second=second})
        end
        T.eq(group:GetNumOutstandingLoads(), 2)
        local immediate = group:ContinueOnLoad(function() calls[#calls+1] = "done" end)
        if client == "era" then T.eq(immediate, nil) else T.eq(immediate, false) end
        cancelled:AddContinuable(first)
        cancelled:ContinueOnLoad(function() calls[#calls+1] = "unexpected" end)
        cancelled:Cancel()
        cancelled:Cancel()
        T.eq(cancelled:GetNumOutstandingLoads(), client == "era" and 1 or 0)
        T.eq(#calls, 0)
        st.deliverItems()
        T.same(calls, {"done"})
        T.eq(group:GetNumOutstandingLoads(), 0)
        group:AddContinuable(first)
        group:ContinueOnLoad(function() calls[#calls+1] = "failed" end)
        st.itemLoadResult(1006948, false)
        T.eq(group:AreAnyLoadsOutstanding(), client == "era")
        T.eq(#calls, client == "era" and 1 or 2)
    end)
    test("continuable gaps: " .. client .. " evicted records recheck before completion", function()
        utilityClient()
        local group, waiting, cached, finished = ContinuableContainer:Create(), {}, false, 0
        local evictable = { IsDataEvictable = function() return true end, GetItemID = function() return 33 end }
        evictable[client == "era" and "IsItemDataCached" or "IsRecordDataCached"] = function() return cached end
        local method = client == "era" and "ContinueWithCancelOnItemLoad" or "ContinueWithCancelOnRecordLoad"
        evictable[method] = function(_, callback)
            waiting[#waiting+1] = callback
            return function() end
        end
        group:AddContinuable(evictable)
        group:ContinueOnLoad(function() finished = finished + 1 end)
        if client == "era" then
            -- Classic retries via an undefined global, after incrementing its count.
            T.raises(function() waiting[1](33, true) end, "continuable")
        else
            waiting[1](33, true)
            T.eq(#waiting, 2)
        end
        T.eq(finished, 0)
        T.eq(group:GetNumOutstandingLoads(), 1)
        if client == "forever" then
            cached = true
            waiting[2](33, true)
            T.eq(finished, 1)
            T.eq(group.evictableObjects, nil)
        end
    end)
    test("dropdown gaps: " .. client .. " initializes menu appearance and resets the active lists", function()
        utilityClient()
        local f = CreateFrame("Frame", "CTMenuMode", UIParent, "UIDropDownMenuTemplate")
        local init = function() end
        UIDropDownMenu_SetInitializeFunction(f, init)
        T.eq(f.initialize, init)
        UIDropDownMenu_SetDisplayMode(f, "MENU")
        T.ok(not f.Left:IsShown() and not f.Middle:IsShown() and not f.Right:IsShown())
        T.eq(f.Button:GetNumPoints(), 2)
        T.eq(select(4, f.Button:GetPoint(1)), -9)
        T.eq(select(4, f.Button:GetPoint(2)), 6)
        UIDropDownMenu_SetDisplayMode(f, nil)
        T.eq(f.displayMode, "MENU")
        UIDropDownMenu_SetDropdownButtonEnabled(f.Button, false)
        T.ok(not f.Button:IsEnabled())
        UIDropDownMenu_SetDropdownButtonEnabled(f.Button, true)
        T.ok(f.Button:IsEnabled())
        DropDownList1:Show()
        DropDownList1.numButtons = 4
        UIDropDownMenu_InitializeHelper(f)
        T.eq(f:GetHeight(), 32)
        T.eq(UIDropDownMenu_GetCurrentDropDown(), f)
        T.eq(DropDownList1.numButtons, 0)
        T.ok(not DropDownList1:IsShown())
    end)
    test("dropdown gaps: " .. client .. " anchor precedence, active menu and cursor offsets", function()
        utilityClient()
        local f = CreateFrame("Frame", "CTMenuAnchor", UIParent, "UIDropDownMenuTemplate")
        local target = CreateFrame("Frame")
        UIDropDownMenu_Initialize(f, function() UIDropDownMenu_AddButton({text="Row"}) end)
        UIDropDownMenu_SetAnchor(f, 12, -3, "BOTTOM", target, "TOP")
        UIDropDownMenu_SetFrameStrata(f, "DIALOG")
        T.eq(ToggleDropDownMenu(1, nil, f, UIParent, 8, 9), true)
        local p, rel, rp, x, y = DropDownList1:GetPoint()
        T.ok(rel == target)
        T.same({p,rp,x,y}, {"BOTTOM","TOP",12,-3})
        T.eq(DropDownList1:GetFrameStrata(), "DIALOG")
        H.stub(_G, "UIDROPDOWNMENU_INIT_MENU", target)
        T.ok(UIDropDownMenu_GetCurrentDropDown() == f)
        T.eq(ToggleDropDownMenu(1, nil, f), false)
        T.ok(not DropDownList1:IsShown() and UIDropDownMenu_GetCurrentDropDown() == target)
        H.stub(_G, "GetCursorPosition", function() return 100, 200 end)
        ToggleDropDownMenu(1, nil, f, "cursor", 1, 2)
        p, rel, rp, x, y = DropDownList1:GetPoint()
        T.same({p,rp,x,y}, {"TOPLEFT","BOTTOMLEFT",100/DropDownList1:GetScale()+1,200/DropDownList1:GetScale()+2})
        CloseDropDownMenus()
        T.ok(not DropDownList1:IsShown())
    end)
    test("dropdown gaps: " .. client .. " live rows resolve selection, recheck and clear", function()
        utilityClient()
        local f = CreateFrame("Frame", "CTMenuSelect", UIParent, "UIDropDownMenuTemplate")
        local clicked
        UIDropDownMenu_Initialize(f, function()
            UIDropDownMenu_AddButton({text="One"})
            UIDropDownMenu_AddButton({text="Two",value="b",keepShownOnClick=true,
                func=function(_, _, _, checked) clicked = checked end})
        end)
        T.eq(UIDropDownMenu_GetValue(1), "One")
        T.eq(DropDownList1Button2:GetID(), 2)
        UIDropDownMenu_SetSelectedValue(f, "b")
        T.eq(UIDropDownMenu_GetSelectedID(f), 2)
        T.eq(UIDropDownMenu_GetText(f), "Two")
        T.ok(DropDownList1Button2Check:IsShown() and not DropDownList1Button1Check:IsShown())
        UIDropDownMenu_SetSelectedName(f, "One")
        T.eq(UIDropDownMenu_GetSelectedID(f), 1)
        UIDropDownMenu_SetSelectedID(f, 2, true)
        T.eq(UIDropDownMenu_GetText(f), "b")
        ToggleDropDownMenu(1, nil, f)
        T.ok(DropDownList1Button2Check:IsShown())
        CloseDropDownMenus()
        UIDropDownMenu_ClearAll(f)
        T.eq(UIDropDownMenu_GetSelectedID(f), nil)
        T.eq(UIDropDownMenu_GetText(f), "")
        T.ok(not DropDownList1Button2Check:IsShown())
        ToggleDropDownMenu(1, nil, f)
        DropDownList1Button2:Click()
        T.ok(clicked and DropDownList1:IsShown())
        UIDropDownMenu_InitializeHelper(f)
        UIDropDownMenu_AddButton({text="New"})
        T.eq(DropDownList1.numButtons, 1)
        T.eq(DropDownList1Button1:GetText(), "New")
    end)
    test("item button gaps: " .. client .. " selection source and filtered frame ownership", function()
        utilityClient()
        local u, frame, events = ItemButtonUtil, {}, {}
        if client == "era" then
            T.eq(u.MarkItemSelectionFromBag, nil)
            T.raises(function() u.OpenAndFilterBags(frame) end, "OpenAllBagsMatchingContext")
            T.raises(u.OpenAndFilterCharacterFrame, "ShowCharacterFrameIfMatchesContext")
        else
            T.eq(u.IsItemSelectionSourceTrackingEnabled(), true)
            T.eq(u.ShouldOpenBagsForEnchantSelection(), false)
            T.eq(u.ShouldOpenCharacterFrameForEnchantSelection(), false)
            u.MarkItemSelectionFromBag()
            T.eq(u.GetPendingItemSelectionSource(), 1)
            T.ok(u.ShouldOpenCharacterFrameForEnchantSelection())
            u.MarkItemSelectionFromActionBarItem()
            T.eq(u.ShouldOpenCharacterFrameForEnchantSelection(), false)
            T.eq(u.ConsumePendingItemSelectionSource(), 2)
            T.eq(u.ConsumePendingItemSelectionSource(), nil)
            u.MarkItemSelectionFromBag()
            u.ClearPendingItemSelectionSource()
            T.eq(u.GetPendingItemSelectionSource(), nil)
        end
        local function record(value) events[#events+1] = value end
        local event = u.Event.ItemContextChanged
        u.RegisterCallback(event, function(owner, arg) record(owner == frame and (arg or "context")) end, frame)
        H.stub(_G, "OpenAllBagsMatchingContext", function(owner) record(owner == frame and "open"); return 2 end)
        H.stub(_G, "CloseAllBags", function(owner, force) record(owner == frame and force and "close") end)
        H.stub(_G, "ShowCharacterFrameIfMatchesContext", function() record("character") end)
        u.OpenAndFilterBags(frame)
        T.eq(frame.closeBagsOnHide, true)
        u.CloseFilteredBags(frame)
        T.eq(frame.closeBagsOnHide, nil)
        u.CloseFilteredBags(frame)
        u.OpenAndFilterCharacterFrame()
        u.TriggerEvent(event, "direct")
        u.UnregisterCallback(event, frame)
        u.TriggerEvent(event, "ignored")
        T.same(events, {"context", "open", "context", "close", "context", "context", "character", "direct"})
    end)
    test("item button gaps: " .. client .. " context priority and bag and equipment matches", function()
        utilityClient()
        local u = ItemButtonUtil
        local c, r = u.ItemContextEnum, u.ItemContextMatchResult
        T.eq(u.HasItemContext(), false)
        T.eq(u.GetItemContextMatchResultForItem({}), r.DoesNotApply)
        H.stub(C_Spell, "TargetSpellIsEnchanting", function() return true end)
        T.eq(u.GetItemContext(), c.Enchanting)
        H.stub(_G, "ScrappingMachineFrame", CreateFrame("Frame"))
        T.eq(u.GetItemContext(), c.Scrapping)
        T.ok(u.HasItemContext())
        H.stub(C_Item, "DoesItemExist", function(loc) return loc:IsBagAndSlot() or loc:IsEquipmentSlot() end)
        H.stub(C_Item, "CanScrapItem", function(loc)
            if loc:IsEquipmentSlot() then return loc:GetEquipmentSlot() == 18 end
            local bag, slot = loc:GetBagAndSlot()
            return bag == 1 and slot == 3
        end)
        H.stub(_G, "ContainerFrame_GetContainerNumSlots", function() return 3 end)
        T.eq(u.GetItemContextMatchResultForItem(ItemLocation:CreateEmpty()), r.DoesNotApply)
        T.eq(u.GetItemContextMatchResultForContainer(1), r.Match)
        T.eq(u.GetItemContextMatchResultForContainer(0), r.Mismatch)
        T.eq(u.GetItemContextMatchResultForPaperDollFrame(), r.Match)
        ScrappingMachineFrame:Hide()
        H.stub(_G, "BankPanel", CreateFrame("Frame"))
        T.eq(u.GetItemContext(), c.BankDepositing)
        H.stub(_G, "BankFrame", { GetActiveBankType = function() return 4 end })
        H.stub(_G, "C_Bank", { IsItemAllowedInBankType = function(bank) return bank == 4 end })
        T.eq(u.GetItemContextMatchResultForContainer(0), client == "era" and r.Match or r.DoesNotApply)
        if client == "forever" then
            BankPanel:Hide()
            H.stub(C_Spell, "TargetSpellIsEnchanting", function() return false end)
            H.stub(C_Spell, "GetTargetSpellID", function() return 6991 end)
            T.eq(u.GetItemContext(), c.FeedPet)
            H.stub(C_Item, "GetItemID", function() return 55 end)
            H.stub(C_PetInfo, "CanPetEatItem", function(id) return id == 55 end)
            T.eq(u.GetItemContextMatchResultForContainer(1), r.Match)
        end
    end)
    test("item button gaps: " .. client .. " item predicates route locations, IDs and recipes", function()
        utilityClient()
        local u, loc = ItemButtonUtil, ItemLocation:CreateFromBagAndSlot(1, 3)
        local c, r, active, valid = u.ItemContextEnum, u.ItemContextMatchResult
        local function accepts(item) return valid and item == loc end
        H.stub(C_Item, "DoesItemExist", function() return true end)
        H.stub(C_Item, "GetItemID", function() return valid and 184359 or 42 end)
        H.stub(C_Item, "IsItemConduit", function() return false end)
        H.stub(C_Item, "IsItemKeystoneByID", function(id) return id == 184359 end)
        H.stub(C_Item, "GetItemGUID", function() return "item-guid" end)
        for _, key in ipairs({"IsItemCorrupted", "IsItemConvertibleAndValidForPlayer", "DoesItemMatchBonusTreeReplacement",
            "DoesItemMatchTrackJump", "DoesItemMatchTargetEnchantingSpell", "DoesItemMatchSpellItemCondition"}) do
            H.stub(C_Item, key, accepts)
        end
        H.stub(_G, "C_ChallengeMode", { CanUseKeystoneInCurrentMap = accepts })
        H.stub(_G, "C_ItemUpgrade", { CanUpgradeItem = accepts })
        H.stub(_G, "C_LegendaryCrafting", { IsRuneforgeLegendary = accepts, IsValidRuneforgeBaseItem = accepts,
            IsRuneforgeLegendaryMaxLevel = function() return false end })
        H.stub(_G, "RuneforgeUtil", { IsUpgradeableRuneforgeLegendary = accepts })
        H.stub(_G, "RuneforgeFrame", { IsShown = function() return true end, GetItemContext = function() return active end,
            IsUpgradeItemValidForRuneforgeLegendary = function(_, item) return accepts(item) end })
        H.stub(_G, "ProfessionsFrame", { CraftingPage = { IsVisible = function() return false end },
            GetCurrentRecraftingRecipeID = function() return 77 end })
        H.stub(_G, "C_TradeSkillUI", {
            IsOriginalCraftRecipeLearned = function(guid) return guid == "item-guid" end,
            DoesRecraftingRecipeAcceptItem = function(item, recipe) return recipe == 77 and accepts(item) end,
        })
        H.stub(_G, "C_Bank", { IsItemAllowedInBankType = function(bank, item) return bank == Enum.BankType.Guild and accepts(item) end })
        local contexts = {"CleanseCorruption", "PickRuneforgeBaseItem", "ReplaceBonusTree", "SelectRuneforgeItem",
            "SelectRuneforgeUpgradeItem", "Soulbinds", "MythicKeystone", "UpgradableItem", "RunecarverScrapping",
            "ItemConversion", "ItemRecrafting", "JumpUpgradeTrack", "Enchanting"}
        if client == "forever" then
            contexts[#contexts+1] = "CheckItemCondition"
            contexts[#contexts+1] = "GuildBankDepositing"
        end
        for _, name in ipairs(contexts) do
            active, valid = c[name], true
            T.eq(u.GetItemContextMatchResultForItem(loc), r.Match, name)
            valid = false
            T.eq(u.GetItemContextMatchResultForItem(loc), r.Mismatch, name)
        end
    end)
    test("hybrid scroll gaps: " .. client .. " reuses rows and updates offsets and limits", function()
        utilityClient()
        local f = CreateFrame("ScrollFrame", "CTHybridScroll", UIParent)
        f:SetSize(100, 45)
        f.scrollChild, f.scrollBar = CreateFrame("Frame", nil, f), CreateFrame("Slider", nil, f)
        local bar = f.scrollBar
        f.scrollUp, f.scrollDown = CreateFrame("Button", nil, bar), CreateFrame("Button", nil, bar)
        bar.thumbTexture = bar:CreateTexture()
        local create = CreateFrame
        H.stub(_G, "CreateFrame", function(kind, name, parent, template)
            local row = create(kind, name, parent, template)
            if parent == f.scrollChild then row:SetHeight(20) end
            return row
        end)
        HybridScrollFrame_CreateButtons(f, "UIPanelButtonTemplate", 1, 2, nil, nil, 0, -2)
        local rows = HybridScrollFrame_GetButtons(f)
        T.eq(#rows, 4)
        T.eq(rows[1]:GetName(), "CTHybridScrollButton1")
        T.eq(select(2, rows[2]:GetPoint()), rows[1])
        T.eq(f.buttonHeight, 22)
        T.eq(f.scrollChild:GetHeight(), 80)
        T.eq(bar:GetValueStep(), 20)
        f:SetHeight(60)
        HybridScrollFrame_CreateButtons(f, "UIPanelButtonTemplate", 0, 0)
        T.eq(f.buttons, rows)
        T.eq(HybridScrollFrame_GetButtonIndex(f, rows[3]), 3)
        HybridScrollFrame_Update(f, 160, 80)
        T.eq(f.range, 100)
        T.ok(not f.scrollUp:IsEnabled() and f.scrollDown:IsEnabled())
        HybridScrollFrame_OnMouseWheel(f, -1)
        T.eq(bar:GetValue(), 20)
        local updates = 0
        f.update = function() updates = updates + 1 end
        HybridScrollFrame_OnValueChanged(bar, 25)
        HybridScrollFrame_SetOffset(f, 26)
        T.eq(updates, 1)
        T.eq(f.offset, 1.3)
        f.dynamic = function(n) return 3, n - 43 end
        HybridScrollFrame_SetOffset(f, 49)
        T.eq(f.offset, 3)
        HybridScrollFrame_SetDoNotHideScrollBar(f, true)
        HybridScrollFrame_Update(f, 40, 40)
        T.eq(f.range, -20)
        T.ok(bar:IsShown() and not bar:IsEnabled() and not bar.thumbTexture:IsShown())
        HybridScrollFrame_SetDoNotHideScrollBar(f, false)
        T.ok(not bar:IsShown())
        rows[1]:SetHeight(0)
        T.raises(function() HybridScrollFrame_CreateButtons(f, "UIPanelButtonTemplate") end, "positive row height")
    end)
    test("hybrid scroll gaps: " .. client .. " wheel steps and range clamping drive controls", function()
        utilityClient()
        local f = CreateFrame("ScrollFrame", "CTScrollRange", UIParent, "UIPanelScrollFrameTemplate")
        local bar = f.ScrollBar
        bar:SetHeight(40)
        ScrollFrame_OnScrollRangeChanged(f, 0, 90.8)
        T.eq(select(2, bar:GetMinMaxValues()), 90)
        ScrollFrameTemplate_OnMouseWheel(f, -3)
        T.eq(bar:GetValue(), 20)
        bar.scrollStep = 3
        ScrollFrameTemplate_OnMouseWheel(f, 1, bar)
        T.eq(bar:GetValue(), 17)
        ScrollFrame_OnScrollRangeChanged(f, 0, 12)
        T.eq(bar:GetValue(), 12)
        T.ok(not bar.ScrollDownButton:IsEnabled())
        f.scrollBarHideable = true
        ScrollFrame_OnScrollRangeChanged(f, 0, .9)
        T.ok(not bar:IsShown() and not bar.ThumbTexture:IsShown() and not bar.ScrollUpButton:IsShown())
    end)
    test("hybrid scroll gaps: " .. client .. " sequence wraps unequal widths and honors padding", function()
        utilityClient()
        local v = CreateScrollBoxListSequenceView(1, 2, 3, 4, 5, 6)
        T.ok(v:HasBiaxalLayout())
        T.eq(v:GetHorizontalSpacing(), 5)
        T.eq(v:GetExtentSpacing(), 6)
        T.eq(v.SetHorizontal, nil)
        v:SetElementSize(20, 15)
        T.same({ v:GetIdenticalElementSize() }, {20, 15})
        local box = { GetWidth = function() return 87 end, GetLeftPadding = function() return 3 end,
            GetRightPadding = function() return 4 end }
        v.GetScrollBox = function() return box end
        v.GetDataProviderSize = function() return 4 end
        v.GetElementSize = function(_, i) return ({40, 35, 0, 10})[i], 20 end
        T.eq(v:GetVisibleWidth(box), 80)
        T.eq(v:CalculateNumElementsInRow(1), 2)
        T.eq(v:CalculateNumElementsInRow(3), 1)
        local target = CreateFrame("Frame")
        local rows = {CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")}
        v.GetScrollTarget = function() return target end
        v.GetDataRange = function() return 1, 3 end
        v.GetFrames = function() return rows end
        v:Layout(box)
        T.eq(select(4, rows[2]:GetPoint()), 45)
        T.eq(select(5, rows[3]:GetPoint()), -26)
        T.eq(rows[3]:GetWidth(), 80)
        v:SetPadding(0, 0, 0, 0, 6, 9)
        T.eq(v:CalculateNumElementsInRow(1), 1)
        if not H.uiSourceDir(client) then
            local view = CreateScrollBoxListSequenceView(0, 0, 0, 0, 5, 6)
            local frame = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
            frame:SetWidth(80)
            ScrollUtil.InitScrollBoxListWithScrollBar(frame, CreateFrame("Frame"), view)
            local calls = 0
            view:SetElementSizeCalculator(function(_, data)
                calls = calls + 1
                return data.w, data.h
            end)
            local provider = CreateDataProvider({{w=45,h=15}, {w=30,h=20}})
            frame:SetDataProvider(provider)
            provider:Insert({w=20,h=10})
            T.eq(view:CalculateNumElementsInRow(1), 2)
            T.eq(select(5, view:GetFrames()[3]:GetPoint()), -26)
            T.eq(calls, 5)
        end
    end)
    local function compactClient()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local f = CreateFrame("Button", nil, UIParent, "CompactUnitFrameTemplate")
        f.optionTable = { displayName = true, useClassColors = true, pvpUseClassColors = false }
        return st, f
    end
    test("compact gaps: " .. client .. " rebind refreshes health, secure attributes and visible unit events", function()
        local st, f = compactClient()
        f.readyCheckStatus, f.isTanking, f.healthBar.healthBackground = "ready", true, {}
        CompactUnitFrame_SetUnit(f, "player")
        T.eq(f.unit, "player")
        T.eq(f.displayedUnit, "player")
        T.eq(f:GetAttribute("unit"), "player")
        T.eq(f:GetAttribute("*type1"), "target")
        T.eq(f:GetAttribute("*type2"), "menu")
        T.eq(f.readyCheckStatus, nil)
        T.eq(f.isTanking, nil)
        T.eq(f.healthBar:GetValue(), UnitHealth("player"))
        T.ok(f:IsEventRegistered("UNIT_HEALTH"))
        T.ok(f:GetScript("OnEvent"))
        f:GetScript("OnEvent")(f, "UNIT_HEALTH", "target")
        T.ok(not f.healthDirty)
        f:GetScript("OnEvent")(f, "UNIT_HEALTH", "player")
        T.ok(f.healthDirty and f.healPredictionDirty)
        f:GetScript("OnUpdate")(f, .01)
        T.eq(f.healthDirty, false)
        f.readyCheckStatus = "ready"
        CompactUnitFrame_SetUnit(f, "player")
        T.eq(f.readyCheckStatus, "ready")
        f:Hide()
        CompactUnitFrame_UpdateUnitEvents(f)
        T.eq(f:IsEventRegistered("UNIT_IN_RANGE_UPDATE"), false)
        f:Show()
        f.displayedUnit = "pet"
        local units
        H.stub(f, "RegisterUnitEvent", function(_, event, unit, other)
            if event == "UNIT_IN_RANGE_UPDATE" then units = { unit, other } end
        end)
        CompactUnitFrame_UpdateUnitEvents(f)
        T.same(units, { "player", "pet" })
        f.groupType = CompactRaidGroupTypeEnum.Arena
        SetCVar("nameplateShowCastBars", 0)
        CompactUnitFrame_SetUnit(f, "player")
        T.eq(f:GetAttribute("*type2"), "focus")
        T.eq(f.readyCheckStatus, nil)
        CompactUnitFrame_SetUnit(f, nil)
        T.eq(f:GetScript("OnEvent"), nil)
        T.eq(f:GetScript("OnUpdate"), nil)
        T.eq(f:IsShown(), false)
    end)
    test("compact gaps: " .. client .. " naming, threat, selection, tap and level colors", function()
        local st, f = compactClient()
        local s = st.character.state()
        s.target = { name = "Ash", realm = "Hill", guid = "Player-1-42", level = 10, tapDenied = true }
        f.unit, f.displayedUnit = "target", "target"
        f.optionTable.greyOutWhenTapDenied = true
        T.eq(CompactUnitFrame_GetOptionUseClassColors(f), true)
        f.groupType = CompactRaidGroupTypeEnum.Arena
        T.eq(CompactUnitFrame_GetOptionUseClassColors(f), false)
        T.ok(CompactUnitFrame_IsTapDenied(f))
        T.eq(CompactUnitFrame_IsOnThreatListWithPlayer("target"), false)
        s.player.threatDetail = { status = 0 }
        T.eq(CompactUnitFrame_IsOnThreatListWithPlayer("target"), true)
        f.optionTable.updateNameUsesGetUnitName, f.hideRealmName = true, true
        CompactUnitFrame_UpdateName(f)
        T.eq(f.name:GetText(), client == "era" and "Ash-Hill" or "Ash Hill")
        T.eq(f.name:GetVertexColor(), 128/255)
        f.optionTable.displayName = false
        CompactUnitFrame_UpdateName(f)
        T.eq(f.name:IsShown(), false)
        f.optionTable.displaySelectionHighlight = true
        CompactUnitFrame_UpdateSelectionHighlight(f)
        T.ok(f.selectionHighlight:IsShown())
        EditModeManagerFrame.editModeActive = true
        CompactUnitFrame_UpdateSelectionHighlight(f)
        T.eq(f.selectionHighlight:IsShown(), false)
        EditModeManagerFrame.editModeActive = nil
        f.displayedUnit = "player"
        CompactUnitFrame_UpdateSelectionHighlight(f)
        T.eq(f.selectionHighlight:IsShown(), false)
        s.target.player = true
        st.capi.set({ gameRules = { PlayerNameplateDifficultyIcon = true } })
        local level = CreateFrame("Frame")
        f.PlayerLevelDiffFrame = level
        level.playerLevelDiffIcon, level.playerLevelDiffText = level:CreateTexture(), level:CreateFontString(nil, nil, "GameFontNormal")
        level.highLevelTexture = level:CreateTexture()
        function level:ShouldDisplay() return true end
        function level:GetDifficultyColor() return FAIR_DIFFICULTY_COLOR end
        CompactUnitFrame_UpdatePlayerLevelDiff(f)
        T.ok(level.playerLevelDiffText:GetText():find("10", 1, true))
        T.eq(select(4, level.playerLevelDiffText:GetPoint()), client == "era" and -1 or 0)
    end)
    if client == "forever" then
        test("compact gaps: Forever config scales status, power and aura controls", function()
            local _, f = compactClient()
            local config = CompactUnitFrameUtil.GenerateNewConfig({ frameWidth = 144, frameHeight = 72,
                auraSize = 13, buffAuraScale = 3, debuffAuraScale = .1, displayOnlyHealerPowerBars = true })
            T.eq(config.maxBuffs, 6)
            f.unit = "player"
            CompactUnitFrameUtil.ApplyConfig(f, config)
            T.eq(f:GetWidth(), 144)
            T.eq(f.powerBarUsedHeight, 0)
            T.eq(f.readyCheckIcon:GetWidth(), 40)
            T.eq(f.centerStatusIcon:GetWidth(), 44)
            T.eq(f.buffAuraSize, 26)
            T.eq(f.debuffAuraSize, 6.5)
            T.eq(f.updateAllSetupFuncArg, config)
            config.displayOnlyHealerPowerBars = false
            f.updateAllSetupFunc(f, config)
            T.eq(f.powerBarUsedHeight, 8)
            T.eq(f.optionTable, config.optionTable)
        end)
    end

    test("packed CVar gaps: " .. client .. " six-bit boundaries, interior padding and trailing trim", function()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local empty="closedInfoFrames"
        SetCVar(empty,"")
        T.eq(C_CVar.SetCVarBitfield(empty,0,true),false)
        T.eq(C_CVar.SetCVarBitfield(empty,129,false),true)
        T.eq(GetCVar(empty),"")
        T.eq(C_CVar.SetCVarBitfield(empty,129,true),true)
        T.eq(C_CVar.GetCVarBitfield(empty,129),true)
        T.eq(C_CVar.GetCVarBitfield(empty,128),false)
        T.eq(C_CVar.SetCVarBitfield(empty,2,true),true)
        T.eq(C_CVar.GetCVarBitfield(empty,129),true)
        local account="closedInfoFramesAccountWide"
        SetCVar(account,"")
        T.eq(C_CVar.GetCVarBitfield(account,2),false)
        T.eq(SetCVarBitfield(account,32,true),true)
        T.eq(C_CVar.GetCVarBitfield(account,32),true)
        T.eq(GetCVarBitfield(account,2),false)
        T.eq(GetCVarBitfield(empty,32),false)
        T.eq(SetCVarBitfield(account,32,false),true)
        T.eq(GetCVarBitfield(account,32),false)
        T.eq(GetCVarBitfield(empty,2),true)
        local key = NamePlateConstants.SIMPLIFIED_TYPES_CVAR
        SetCVar(key, string.char(2))
        T.eq(C_CVar.GetCVarBitfield(key, 1), false)
        T.eq(C_CVar.GetCVarBitfield(key, 0), false)
        T.eq(C_CVar.SetCVarBitfield(key, 6, true), true)
        T.eq(GetCVar(key), string.char(2, 96))
        T.eq(SetCVarBitfield(key, 7, true), true)
        T.eq(GetCVar(key), string.char(2, 96, 65))
        T.eq(GetCVarBitfield(key, 6), true)
        T.eq(C_CVar.GetCVarBitfield(key, 7), true)
        T.eq(C_CVar.GetCVarBitfield(key, 8), false)
        T.eq(C_CVar.SetCVarBitfield(key, 19, true), true)
        T.eq(C_CVar.SetCVarBitfield(key, 7, false), true)
        T.eq(GetCVar(key), string.char(2, 96, 64, 64, 65))
        T.eq(C_CVar.SetCVarBitfield(key, 19, false), true)
        T.eq(GetCVar(key), string.char(2, 96))
        T.eq(C_CVar.SetCVarBitfield(key, 6, false), true)
        T.eq(C_CVar.SetCVarBitfield(key, 0, true), false)
        T.eq(C_CVar.SetCVarBitfield(key, 1e9, true), false)
        T.eq(GetCVar(key), string.char(2))
        SetCVar("closedInfoFrames", "5")
        T.ok(SetCVarBitfield("closedInfoFrames", 2, true))
        T.eq(GetCVar("closedInfoFrames"), "7")
    end)

    test("nameplate gaps: " .. client .. " unit changes, live CVars, recycled frames and explicit flags", function()
        T.eq(ok(9, function(ctx)
            local root = CreateFrame("Frame")
            function root:SetHitTestPoints(points) self.points = points end
            function root:ClearAllHitTestPoints() self.points = nil end
            local f = CreateFrame("Button", nil, root, "NamePlateUnitFrameTemplate")
            f:SetNamePlateFrame(root)
            assert(f:GetNamePlateFrame() == root and f.healthBar == f.HealthBarsContainer.healthBar, "XML links")
            f.unit, f.optionTable = "player", { displayName = true }
            local k = NamePlateConstants
            SetCVar(k.SHOW_ONLY_NAME_FOR_FRIENDLY_PLAYER_UNITS_CVAR, 0)
            SetCVar(k.USE_CLASS_COLOR_FOR_FRIENDLY_PLAYER_UNIT_NAMES_CVAR, 0)
            SetCVar(k.FORCE_SHOW_UNIT_NAME_CVAR, 0)
            SetCVar(k.SIMPLIFIED_TYPES_CVAR, string.char(2))
            f:OnUnitSet()
            assert(f:IsPlayer() and f:IsFriend() and not f:IsShowOnlyName(), "friendly player")
            assert(not f:IsSimplified() and f:ShouldShowName() and not f.forceShowUnitName, "name rules")
            assert(f:IsEventRegistered("UNIT_FACTION") and f:IsEventRegistered("PLAYER_TARGET_CHANGED"), "subscriptions")
            SetCVar(k.SHOW_ONLY_NAME_FOR_FRIENDLY_PLAYER_UNITS_CVAR, 1)
            SetCVar(k.USE_CLASS_COLOR_FOR_FRIENDLY_PLAYER_UNIT_NAMES_CVAR, 1)
            SetCVar(k.FORCE_SHOW_UNIT_NAME_CVAR, 1)
            assert(f:IsShowOnlyName() and f.colorNameWithClassColor and f.forceShowUnitName, "CVar update")
            SetCVarBitfield(k.SIMPLIFIED_TYPES_CVAR, Enum.NamePlateSimplifiedType.Minion, true)
            f:SetExplicitValues({ isFriend = false, isPlayer = false, isMinion = true, isMinusMob = false, threatSituation = 1 })
            assert(not f:IsFriend() and not f:IsPlayer() and not f:IsShowOnlyName(), "explicit false")
            assert(f:IsSimplified() and f:IsMinion() and not f:IsMinusMob() and f.explicitThreatSituation == 1, "simplification")
            f:OnEvent("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "player", true)
            assert(f.behindCameraIcon:IsShown(), "behind camera")
            f:OnEvent("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "player", false)
            assert(not f.behindCameraIcon:IsShown(), "in view")
            f.widgetsOnlyMode = true
            assert(not f:ShouldShowName(), "widgets only")
            f:OnUnitCleared()
            assert(not f:IsEventRegistered("UNIT_FACTION") and f.isPlayer == nil and f.isBehindCamera == nil, "clear")
            SetCVar(k.FORCE_SHOW_UNIT_NAME_CVAR, 0)
            return f.forceShowUnitName == nil
        end, client == "era" and ERA or FOREVER), "returned [true]")
    end)

    test("nameplate gaps: " .. client .. " anchor geometry, threat and cast flags, focus and raid icons", function()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local root = CreateFrame("Frame")
        function root:SetHitTestPoints(points) self.points = points end
        function root:ClearAllHitTestPoints() self.points = nil end
        local f = CreateFrame("Button", nil, root, "NamePlateUnitFrameTemplate")
        f:SetNamePlateFrame(root)
        local k, opts = NamePlateConstants, NamePlateSetupOptions
        SetCVar(k.SIZE_CVAR, Enum.NamePlateSize.Large)
        T.eq(f:GetScaleData().aggroHighlight, 1.25)
        f:UpdateScale()
        T.eq(f.aggroHighlightBase:GetScale(), 1.25)
        local cast = f.CastBarsContainer.castBar
        function cast:SetNameTextShown(value) self.wantsName = value end
        function cast:SetIconShown(value) self.wantsIcon = value end
        SetCVarBitfield(k.CAST_BAR_DISPLAY_CVAR, Enum.NamePlateCastBarDisplay.SpellName, true)
        SetCVarBitfield(k.CAST_BAR_DISPLAY_CVAR, Enum.NamePlateCastBarDisplay.SpellIcon, false)
        f:UpdateCastBarDisplay()
        T.eq(cast.wantsName, true)
        T.eq(cast.wantsIcon, false)
        f.optionTable, f.unit = { displayName = true }, "player"
        SetCVarBitfield(k.THREAT_DISPLAY_CVAR, Enum.NamePlateThreatDisplay.Flash, true)
        f:UpdateThreatDisplay()
        T.eq(f.displayAggroFlash, true)
        f.isFriend = true
        f:UpdateThreatDisplay()
        T.eq(f.displayAggroFlash, false)
        f.aggroHighlight:Show()
        f:UpdateAggroHighlight()
        T.ok(f.aggroHighlightBase:IsShown() and f.aggroHighlightShown)
        f.isPlayer, f.isFriend = true, false
        T.eq(f:GetRaidTargetIndex(), nil)
        f:UpdateIsTarget()
        f:UpdateIsFocus()
        T.eq(f:IsTarget(), false)
        T.eq(f:IsFocus(), false)
        f:ApplyFrameOptions(opts, f.optionTable)
        T.eq(cast:GetHeight(), opts.castBarHeight)
        local height = opts.healthBarHeight
        if client == "era" then height = PixelUtil.GetNearestPixelSize(height, f.HealthBarsContainer:GetEffectiveScale()) end
        T.eq(f.HealthBarsContainer:GetHeight(), height)
        T.eq(root.points[2].offsetY, -opts.healthBarHeight / 2)
        if client == "forever" then
            f.showOnlyName = true
            f:UpdateHitTestArea(opts)
            T.eq(root.points, nil)
            f.PlayerLevelDiffFrame:Hide()
            f:UpdateControlAnchors(3)
            T.eq(select(4, f.AurasFrame.CrowdControlListFrame:GetPoint()), 8)
        end
    end)

    test("group loot gaps: " .. client .. " bonus prompt uses currency, timer and specialization state", function()
        T.eq(ok(9, function(ctx)
            local b, c = BonusRollFrame, GroupLootContainer
            ctx.character({ currencies = { list = {
                { id = BONUS_ROLL_REQUIRED_CURRENCY, name = "Tokens", count = 8, icon = 55 },
                { id = 74, name = "Empty", count = 0, icon = 56 },
            } } })
            BonusRollFrame_StartBonusRoll(31, "Unavailable", 6, 74, 1)
            assert(not b:IsShown() and b.spellID ~= 31, "empty balance")
            BonusRollFrame_StartBonusRoll(32, "Roll", 12, 0, 3, 4, 0, 8, 10)
            assert(b:IsShown() and b.state == "prompt" and c.rollFrames[1] == b, "visible prompt")
            assert(b.remaining == 12 and b.endTime == time() + 12 and b.PromptFrame.Timer:GetValue() == 12, "timer")
            assert(b.PromptFrame.RollButton:IsEnabled() and not b.RollingFrame:IsShown(), "roll state")
            assert(not b.SpecIcon:IsShown() and not b.SpecRing:IsShown(), "no specialization")
            assert(b.CurrentCountFrame.Text:GetText() == BONUS_ROLL_CURRENT_COUNT:format(8, 55), "balance")
            if GroupLootContainer_AddRoll then
                assert(b.CurrentCountFrame.currencyID == BONUS_ROLL_REQUIRED_CURRENCY and b.difficultyID == 4, "journal")
                assert(b.PromptFrame.EncounterJournalLinkButton.treasureContextLevel == 10, "treasure")
                assert(b.PromptFrame.Icon:GetAtlas() == "BonusLoot-Chest", "generic icon")
                assert(b.PromptFrame.InfoFrame.Cost:GetText() == BONUS_ROLL_COST:format(3, 55), "dynamic cost")
                BonusRollFrame_StartBonusRoll(32, "Repeat", 16, 0, 3)
                assert(b.remaining == 12 and c.maxIndex == 1, "duplicate")
                BonusRollFrame_CloseBonusRoll()
                BonusRollFrame_StartBonusRoll(33, "Delayed", 12, 0, 1, 4, 1006948)
                BonusRollFrame_CloseBonusRoll()
                BonusRollFrame_StartBonusRoll(34, "Current", 12, 0, 1, 4, 6948)
                ctx.advance(0)
                local icon = select(10, C_Item.GetItemInfo(6948))
                assert(icon and b.PromptFrame.Icon:GetTexture() == icon, "stale reward icon")
            else
                assert(b.currencyID == BONUS_ROLL_REQUIRED_CURRENCY, "currency")
                assert(b.PromptFrame.InfoFrame.Cost:GetText() == BONUS_ROLL_COST:format(1, 55), "fixed cost")
            end
            BonusRollFrame_CloseBonusRoll()
            return b:IsShown(), c:IsShown(), c.maxIndex
        end, client == "era" and ERA or FOREVER), "returned [false, false, 0]")
    end)

    test("group loot gaps: " .. client .. " sparse rolls reuse slots and process the waiting queue", function()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local c = GroupLootContainer
        local add = GroupLootContainer_AddRoll or GroupLootFrame_OpenNewFrame
        for id = 1, 5 do add(id, 1000 + id) end
        T.eq(c.maxIndex, 4)
        T.eq(c:GetHeight(), 400)
        T.eq(select(5, GroupLootFrame4:GetPoint()), 350)
        GroupLootContainer_RemoveFrame(c, GroupLootFrame2)
        if client == "forever" then
            T.eq(c.rollFrames[2].rollID, 5)
            T.eq(#c.waitingRolls, 0)
            add(6, 5000)
            T.eq(#c.waitingRolls, 1)
            GroupLootContainer_RemoveFrame(c, GroupLootFrame2, true)
            T.eq(#c.waitingRolls, 1)
        end
        T.eq(c.rollFrames[2], nil)
        T.eq(c.maxIndex, 4)
        GroupLootContainer_RemoveFrame(c, GroupLootFrame4, true)
        T.eq(c.maxIndex, 3)
        T.eq(c:GetHeight(), 300)
        local other = CreateFrame("Frame")
        GroupLootContainer_RemoveFrame(c, other)
        T.eq(other:IsShown(), false)
        T.eq(c.maxIndex, 3)
        T.ok(GroupLootContainer_ReplaceFrame(c, GroupLootFrame3, other))
        T.eq(c.rollFrames[3], other)
        T.eq(GroupLootFrame3:IsShown(), false)
    end)

    test("shared utils: " .. client .. " currency thresholds, party eligibility and character names", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local s, currency = st.character.state(), CurrencyContainerUtil
        s.currencies.list = { { id = 99, name = "Token", icon = 7, count = 21,
            containers = { [5] = { name = "Bag", icon = 4, displayAmount = 1, quality = 3 } } } }
        T.same({ currency.GetCurrencyContainerInfo(99, 4, "Coin", 8, 2) }, { "Coin", 8, 4, 2 })
        T.same({ currency.GetCurrencyContainerInfoForAlert(99, 5, "Coin", 8, 2) }, { "Bag", 4, 1, 3 })
        T.same({ currency.GetCurrencyContainerInfoForAlert(99, 3, "Coin", 8, 2) }, { "Coin", 8, 3, 2 })
        T.eq(PartyUtil.CanLeaveInstance(), false)
        s.group = { type = "party", category = LE_PARTY_CATEGORY_INSTANCE, members = {
            { name = "Ash", level = 21 }, { name = "Pine", level = 13 } } }
        T.eq(PartyUtil.GetMinLevel(), 13)
        T.ok(PartyUtil.CanLeaveInstance())
        s.group.category = LE_PARTY_CATEGORY_HOME
        T.eq(PartyUtil.CanLeaveInstance(), false)
        T.eq(PartyUtil.GetPhasedReasonString(Enum.PhaseReason.Phasing, "party1"), PARTY_PHASED_MESSAGE)
        T.eq(PartyUtil.GetPhasedReasonString(999, "party1"), nil)
        if client == "forever" then
            T.eq(PartyUtil.GetPhasedReasonString(Enum.PhaseReason.RuleSet, "party1"), PARTY_PLAYER_SHARDED_INCOMPATIBLE_RULESET)
            T.eq(NameUtil.GetFullNameWithoutRealm("Ash", "Hill"), "Ash Hill")
            T.eq(NameUtil.GetFullNameWithoutRealm("Ash", ""), "Ash")
            T.same({ NameUtil.SplitPlayerNameIntoParts("Ash Hill") }, { "Ash", "Hill" })
            T.eq(NameUtil.FormatUnitNameForDisplay("party1"), "Ash")
            T.eq(NameUtil.GetUnitFirstName("party1"), "Ash")
            T.ok(NameUtil.IsPlayerMe(UnitNameUnmodified("player")))
            T.eq(NameUtil.IsPlayerMe("Nobody", "Else"), false)
            local name, surname = UnitNameUnmodified("player")
            T.eq(NameUtil.GetUnmodifiedUnitFullName("player"), surname and name .. " " .. surname or name)
        end
    end)

    test("shared utils: " .. client .. " export streams pack low bits first and retain padding", function()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local out = ExportUtil.MakeExportDataStream()
        out:AddValue(3, 5)
        out:AddValue(6, 63)
        T.eq(out:GetExportString(), "9H")
        T.same(ExportUtil.ConvertFromBase64("+?//"), { 62, 63, 63 })
        local input = ExportUtil.MakeImportDataStream("9H")
        T.eq(input:GetNumberOfBits(), 12)
        T.eq(input:ExtractValue(3), 5)
        T.eq(input:ExtractValue(6), 63)
        T.eq(input:ExtractValue(3), 0)
        T.eq(input:ExtractValue(1), nil)
        out:Init()
        T.eq(out:GetExportString(), "")
        out:AddValue(2, 4)
        T.raises(function() out:GetExportString() end, "higher value than storable")
    end)

    test("scenario alerts: " .. client .. " rewards, frame reuse, quest matching and client art", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        st.onUIFailure = function(path) error("client callback failed: "..path) end
        local player = st.character.state().player
        player.level = 5
        local function sound() return st.activeSounds[#st.activeSounds].kit end
        local function show(q, ...)
            T.ok(q:ShowAlert(...))
            for f in q.alertFramePool:EnumerateActive() do return f end
        end

        local inv = InvasionAlertSystem
        local empty = CreateFrame("Frame", nil, UIParent, "ScenarioLegionInvasionAlertFrameTemplate")
        ScenarioLegionInvasionAlertFrame_SetUp(empty, 1, "Empty", false, 0, 0)
        T.eq(empty.numUsedRewardFrames, nil)
        local f = show(inv, 10, "Zone", true, 9, 31)
        T.eq(f.ZoneName:GetText(), "Zone")
        T.ok(f.BonusStar:IsShown())
        T.eq(f.RewardFrames[1].money, 31)
        T.eq(f.RewardFrames[2].xp, 9)
        T.eq(inv:ApplyCoalesceData(11, "item:12", 12), false)
        T.ok(inv:ApplyCoalesceData(10, "item:12", 12))
        T.eq(f.RewardFrames[3].itemLink, "item:12")
        T.eq(select(4, f.RewardFrames[1]:GetPoint()), -13)
        T.eq(select(2, f.RewardFrames[3]:GetPoint()), f.RewardFrames[2])
        -- Invasion accepts an empty reward link, while world quests reject it.
        T.ok(inv:ApplyCoalesceData(10, nil, 13))
        T.eq(f.numUsedRewardFrames, 4)
        player.level = 60
        inv.setUpFunction(f, 11, "Next", false, 7, 0)
        T.eq(f.numUsedRewardFrames, 0)
        T.eq(f.RewardFrames[1]:IsShown(), false)
        T.eq(f.BonusStar:IsShown(), false)

        local world = WorldQuestCompleteAlertSystem
        local data = { questID = 31, taskName = "Goal", icon = 21, money = 3, xp = 6,
            currencyRewards = { 15, 16 }, displayAsObjective = true }
        world:QueueCoalesceData(31, "item:32", 32)
        f = show(world, data)
        T.eq(f.QuestName:GetText(), "Goal")
        T.eq(f.QuestTexture:GetTexture(), 21)
        if client == "forever" then T.eq(f.ToastText:GetText(), TOAST_OBJECTIVE_COMPLETE) end
        T.eq(f.numUsedRewardFrames, 4)
        T.eq(f.RewardFrames[3].currencyIndex, 2)
        T.eq(f.RewardFrames[4].itemLink, "item:32")
        T.eq(world:ApplyCoalesceData(31, nil, 17), false)
        T.eq(world:ApplyCoalesceData(10, "item:33", 33), false)
        player.level, data.money, data.currencyRewards = 5, 0, nil
        world.setUpFunction(f, data)
        T.eq(f.numUsedRewardFrames, 1)
        T.eq(f.RewardFrames[1].xp, 6)
        T.eq(f.RewardFrames[1].money, nil)

        local reward = { texturePath = 77, rewardID = 15 }
        data = { subtypeID = LFG_SUBTYPEID_RAID, moneyAmount = 2, experienceGained = 1,
            numRewards = 1, rewards = { reward }, name = "Keep", iconTextureFile = 42, hasBonusStep = true }
        f = show(ScenarioAlertSystem, data)
        T.eq(f.dungeonName:GetText(), "Keep")
        T.eq(f.BonusStar:IsShown(), false)
        T.eq(f.numUsedRewardFrames, 2)
        T.eq(f.RewardFrames[1].rewardID, 0)
        T.eq(f.RewardFrames[2].reward, reward)
        T.eq(f.RewardFrames[2].texture:GetTexture(), 77)
        T.eq(sound(), SOUNDKIT.UI_SCENARIO_ENDING)

        f = show(DungeonCompletionAlertSystem, data)
        T.ok(f.raidArt:IsShown())
        T.eq(f.rewardData, data)
        T.eq(select(5, f.dungeonTexture:GetPoint()), client == "era" and 18 or 15)
        data.subtypeID = LFG_SUBTYPEID_HEROIC
        DungeonCompletionAlertSystem.setUpFunction(f, data)
        T.eq(f.raidArt:IsShown(), false)
        T.ok((client == "era" and f.dungeonArt4 or f.dungeonArt):IsShown())
        T.ok(f.heroicIcon:IsShown())
        T.eq(select(4, f.instanceName:GetPoint()), 33)
        T.eq(sound(), SOUNDKIT.LFG_REWARDS)

        f = show(DigsiteCompleteAlertSystem, "Fossil", 23)
        T.eq(f.DigsiteType:GetText(), "Fossil")
        T.eq(f.DigsiteTypeTexture:GetTexture(), 23)
        T.eq(sound(), SOUNDKIT.UI_DIG_SITE_COMPLETION_TOAST)
    end)

    test("tooltip gaps: " .. client .. " tooltip lines, backdrop, dropdowns, money and key bindings", function()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })

        -- Double lines default to wrapping. Explicit false and offsets survive.
        local tip = {}
        function tip:AddDoubleLine(...) self.args = { ... } end
        local left, right = CreateColor(.2, .3, .4), CreateColor(.5, .6, .7)
        GameTooltip_AddColoredDoubleLine(tip, "L", "R", left, right)
        T.same(tip.args, { "L", "R", .2, .3, .4, .5, .6, .7, true })
        GameTooltip_AddColoredDoubleLine(tip, "L", "R", left, right, false, 8)
        T.same(tip.args, { "L", "R", .2, .3, .4, .5, .6, .7, false, 8 })

        -- Embedded tooltips still get overlays and padding.
        tip = GameTooltip
        local center, padding
        H.stub(tip.NineSlice, "SetCenterColor", function(_, ...) center = { ... } end)
        H.stub(tip, "SetPadding", function(_, ...) padding = { ... } end)
        SharedTooltip_SetBackdropStyle(tip, { overlayAtlasTop = "TestAtlas", overlayAtlasTopScale = 2,
            overlayAtlasTopYOffset = 9, padding = { left = 1, top = 2, right = 3, bottom = 4 } }, true)
        T.eq(tip.NineSlice:IsShown(), false)
        T.eq(tip.TopOverlay:GetAtlas(), "TestAtlas")
        T.eq(tip.TopOverlay:GetScale(), 2)
        T.eq(select(5, tip.TopOverlay:GetPoint()), 9)
        T.same(padding, { 3, 4, 1, 2 })
        local r, g, b = TOOLTIP_DEFAULT_BACKGROUND_COLOR:GetRGB()
        T.same(center, { r, g, b, 1 })
        SharedTooltip_SetBackdropStyle(tip)
        T.ok(tip.NineSlice:IsShown())
        T.eq(tip.TopOverlay:IsShown(), false)
        T.eq(tip.BottomOverlay:IsShown(), false)

        -- Separators occupy their requested level and cannot be selected.
        local frame = CreateFrame("Frame")
        UIDropDownMenu_Initialize(frame, function() UIDropDownMenu_AddSeparator(2) end)
        local row = frame.dropDownButtons[2][1]
        T.ok(row.isUninteractable and row.iconOnly and row.notCheckable and row.isTitle)
        T.eq(row.tSizeY, 8)
        T.eq(row.iconInfo.tSizeY, 8)
        T.ok(row.iconInfo.tFitDropDownSizeX)
        T.eq(DropDownList2Button1:IsEnabled(), false)

        -- Only Forever accepts custom offsets.
        local f = CreateFrame("Frame")
        f.Text, f.Right, f.Middle = f:CreateFontString(), f:CreateTexture(), f:CreateTexture()
        UIDropDownMenu_JustifyText(f, "RIGHT", 0, -3)
        local side, target, _, x, y = f.Text:GetPoint()
        T.eq(side, "RIGHT")
        T.eq(target, f.Right)
        T.eq(x, client == "era" and -43 or 0)
        T.eq(y, client == "era" and 2 or -3)
        UIDropDownMenu_JustifyText(f, "CENTER")
        T.eq(f.Text:GetJustifyH(), "CENTER")
        T.eq(select(2, f.Text:GetPoint()), f.Middle)
        UIDropDownMenu_JustifyText(f, "INVALID")
        T.eq(f.Text:GetNumPoints(), 0)

        local money = {}
        MoneyFrame_SetMaxDisplayWidth(money, 0)
        T.eq(money.maxDisplayWidth, 0)
        MoneyFrame_SetMaxDisplayWidth(money, nil)
        T.eq(money.maxDisplayWidth, nil)

        H.stub(_G, "GetBindingKey", function(action) if action == "OPEN" then return "C", "V" end end)
        T.eq(MicroButtonTooltipText("Open", "NONE"), "Open")
        T.eq(MicroButtonTooltipText("Open", "OPEN"), "Open " .. NORMAL_FONT_COLOR_CODE .. "(C)" .. FONT_COLOR_CODE_CLOSE)
        T.eq(GetBindingKeyForAction("NONE", true, true), "(" .. NOT_BOUND .. ")")
        T.eq(FormatBindingKeyIntoText("Open", "OPEN", "%s = %s", "[%s]"), "Open = [C]")
    end)
end

local function combatDisplayClient()
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
end
test("player event gaps: resurrection, guild handoff and recovery use the last loaded handlers", function()
    local st = combatDisplayClient()
    local e, seen, hidden = GameEvent, {}, {}
    H.stub(_G, "StaticPopup_Show", function(key, value) seen[#seen + 1] = { key, value } end)
    H.stub(_G, "StaticPopup_Hide", function(key) hidden[key] = true end)
    H.stub(_G, "StaticPopup_Visible", function(key) return key == "HARDCORE_DEATH" end)
    H.stub(_G, "GetReleaseTimeRemaining", function() return -1 end)
    H.stub(_G, "ResurrectGetOfferer", function() return "Guide" end)
    H.stub(_G, "ResurrectHasSickness", function() return false end)
    H.stub(_G, "ResurrectHasTimer", function() return true end)
    e.HandlePlayerDead()
    T.eq(#seen, 0)
    T.eq(e.HandleResurrectRequest(nil, nil, "Guide"), false)
    T.same(seen[1], { "RESURRECT_NO_SICKNESS", "Guide" })
    st.capi.set({ gameRules = { HardcoreRuleset = true } })
    T.eq(e.HandleResurrectRequest(nil, nil, "Guide"), true)
    e.HandlePlayerDead()
    T.same(seen[2], { "HARDCORE_DEATH" })
    e.HandleSelfResSpellChanged()
    T.same(seen[3], { "HARDCORE_DEATH" })
    H.stub(_G, "IsGuildLeader", function() return true end)
    H.stub(_G, "GetGuildInfo", function() return "Test Guild" end)
    H.stub(_G, "UnitIsDead", function() return true end)
    e.HandlePlayerGuildUpdate()
    T.same(seen[4], { "HARDCORE_DEATH_GUILD_HANDOFF", "Test Guild" })
    e.HandlePlayerAlive()
    T.ok(hidden.DEATH and hidden.HARDCORE_DEATH and hidden.HARDCORE_DEATH_GUILD_HANDOFF and hidden.RESURRECT)
    e.HandlePlayerUnghost()
    T.ok(hidden.SKINNED and hidden.SKINNED_REPOP)
    T.eq(GhostFrame:IsShown(), false)
    local message
    H.stub(UIErrorsFrame, "AddMessage", function(_, text) message = text end)
    e.HandlePlayerSkinned()
    T.eq(message, DEATH_CORPSE_SKINNED)
end)

test("player event gaps: world entry restores prompts, bonus rolls and LFG state", function()
    local st = combatDisplayClient()
    st.character.state().lootRolls = { [21] = { item = 6948, duration = 9100, timeLeft = 3400 } }
    local types, seen, roll, available = Enum.ConfirmationPromptUIType, {}
    H.stub(_G, "StaticPopup_Show", function(key, text, duration, id)
        seen[#seen + 1] = { key, text, duration, id }
    end)
    H.stub(_G, "GetSpellConfirmationPromptsInfo", function()
        return { {}, { spellID = 1, confirmType = types.StaticTextAlert, text = "Alert", duration = 3 },
            { spellID = 2, confirmType = types.SimpleWarning, text = "Warn", duration = 7 },
            { spellID = 3, confirmType = types.BonusRoll, text = "Roll", duration = 5, currencyID = 9,
                currencyCost = 2, difficultyID = 8, displayItemID = 10, itemContext = 11, treasureContextLevel = 12 } }
    end)
    H.stub(_G, "BonusRollFrame_StartBonusRoll", function(...) roll = { ... } end)
    H.stub(_G, "SetLookingForGroupUIAvailable", function(flag) available = flag end)
    T.eq(GameEvent.HandlePlayerEnteringWorld(nil, "PLAYER_ENTERING_WORLD", true, false), true)
    T.same(seen[1], { "SPELL_CONFIRMATION_PROMPT_ALERT", "Alert", 3, 1 })
    T.same(seen[2], { "SPELL_CONFIRMATION_WARNING", "Warn", nil, 2 })
    T.same(roll, { 3, "Roll", 5, 9, 2, 8, 10, 11, 12 })
    T.eq(available, C_LFGInfo.IsGroupFinderEnabled())
    T.eq(GroupLootFrame1.rollID, 21)
    T.eq(GroupLootFrame1.rollTime, 9100)
    T.eq(GetLootRollTimeLeft(21), 3400)
    T.eq(C_Loot.GetLootRollDuration(22), nil)
    st.character.state().lootRolls[21].duration = nil
    T.eq(C_Loot.GetLootRollDuration(21), 3400)
end)

test("loot history: Era assigns one eligible recipient when the player is master looter", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("era") })
    local history, completion = C_LootHistory, 0
    st.fireEvent = function(name)
        if name == "LOOT_HISTORY_ROLL_COMPLETE" then
            T.eq(select(5, history.GetItem(1)), 2)
            completion = completion + 1
        end
        return 0
    end
    st.capi.set({ lootHistory = { { isMasterLoot = true, players = {
        { name = "Oak", eligible = false }, { name = "Ash" }, { name = "Lee" },
    } }, { players = { { name = "Ash" } } } } })
    st.character.set({ group = { lootMethod = "Masterlooter", lootMaster = "Ash",
        members = { { name = "Ash" }, { name = "Oak" }, { name = "Lee" } } } })
    T.eq(history.CanMasterLoot(1, 2), false)
    history.GiveMasterLoot(1, 2)
    T.eq(select(4, history.GetItem(1)), false)
    C_PartyInfo.SetLootMethod(Enum.LootMethod.Masterlooter, "player")
    T.eq(history.CanMasterLoot(1, 1), false)
    T.eq(history.CanMasterLoot(1, 2), true)
    T.eq(history.CanMasterLoot(1, 4), false)
    T.eq(history.CanMasterLoot(2, 1), false)
    history.GiveMasterLoot(1, 1)
    T.eq(select(4, history.GetItem(1)), false)
    history.GiveMasterLoot(1, 2)
    T.eq(completion, 1)
    T.eq(select(4, history.GetItem(1)), true)
    T.eq(select(5, history.GetItem(1)), 2)
    T.eq(select(5, history.GetPlayerInfo(1, 2)), true)
    T.eq(history.CanMasterLoot(1, 3), false)
    history.GiveMasterLoot(1, 3)
    T.eq(select(5, history.GetItem(1)), 2)
    T.eq(completion, 1)
end)

test("player event gaps: feature loaders, profession first use and scripted animations", function()
    combatDisplayClient()
    local seen, e = {}, GameEvent
    for _, name in ipairs({ "ShowPerksProgramFrame", "ShowRuneforgeFrame", "ShowRemixArtifactFrame",
        "ShowPendingPlayerChoiceResponseUI", "CheckActiveStoreForFree", "BoostTutorial_LoadUI", "ShowProfessionEquipmentHelpTip" }) do
        H.stub(_G, name, function(arg) seen[#seen + 1] = { name, arg } end)
    end
    H.stub(_G, "IsBoostTutorialScenario", function() return true end)
    H.stub(ScriptedAnimationEffectsUtil, "ReloadDB", function() seen[#seen + 1] = { "reload" } end)
    e.HandlePerksProgramOpen()
    e.HandleRuneforgeLegendaryCraftingOpened(nil, nil, true)
    e.HandleRemixArtifactUpdate()
    e.HandlePlayerChoiceUpdate()
    e.HandleProductDistributionsUpdated(nil, "PRODUCT_DISTRIBUTIONS_UPDATED")
    e.HandleScenarioUpdate()
    e.HandleScriptedAnimationsUpdate()
    SetCVar("professionToolSlotsExampleShown", 0)
    SetCVar("professionAccessorySlotsExampleShown", 0)
    e.HandleProfessionEquipmentChanged(nil, nil, 98, true)
    e.HandleProfessionEquipmentChanged(nil, nil, 99, true)
    e.HandleProfessionEquipmentChanged(nil, nil, 100, false)
    T.same(seen, { { "ShowPerksProgramFrame" }, { "ShowRuneforgeFrame", true }, { "ShowRemixArtifactFrame" },
        { "ShowPendingPlayerChoiceResponseUI" }, { "CheckActiveStoreForFree", "PRODUCT_DISTRIBUTIONS_UPDATED" },
        { "BoostTutorial_LoadUI" }, { "reload" }, { "ShowProfessionEquipmentHelpTip", 98 }, { "ShowProfessionEquipmentHelpTip", 100 } })
end)

test("player event gaps: raid welcome and report result channels distinguish successes and errors", function()
    combatDisplayClient()
    local system, external
    H.stub(ChatFrameUtil, "AddSystemMessage", function(message) system = message end)
    H.stub(UIErrorsFrame, "AddExternalErrorMessage", function(_, message) external = message end)
    GameEvent.HandleReportPlayerResult(nil, nil, Enum.SendReportResult.Success)
    T.eq(external, ERR_REPORT_SUBMITTED_SUCCESSFULLY)
    T.eq(system, COMPLAINT_ADDED)
    GameEvent.HandleReportPlayerResult(nil, nil, 999)
    T.eq(system, ERR_REPORT_SUBMISSION_FAILED)
    GameEvent.HandleRaidInstanceWelcome(nil, nil, "Keep", 0, 1, 0)
    T.eq(system, RAID_INSTANCE_WELCOME_EXTENDED:format("Keep"))
    GameEvent.HandleRaidInstanceWelcome(nil, nil, "Keep", 300, 1, 1)
    T.eq(system, RAID_INSTANCE_WELCOME_LOCKED_EXTENDED:format("Keep", SecondsToTime(300, nil, 1)))
end)

test("player event gaps: taxi, soft targeting, pet battle queue and quest dialogs", function()
    local st = combatDisplayClient()
    local e, count, dialog, quest = GameEvent, 0
    H.stub(_G, "UnitOnTaxi", function() return true end)
    T.eq(e.HandlePlayerControlLost(), true)
    SetCVar("softTargettingInteractKeySound", 1)
    e.HandlePlayerSoftInteractChanged(nil, nil, nil, "target")
    T.eq(st.activeSounds[#st.activeSounds].kit, SOUNDKIT.UI_SOFT_TARGET_INTERACT_AVAILABLE)
    count = #st.activeSounds
    e.HandlePlayerSoftInteractChanged(nil, nil, "target", "target")
    T.eq(#st.activeSounds, count)
    e.HandlePlayerSoftInteractChanged(nil, nil, "target", nil)
    T.eq(st.activeSounds[#st.activeSounds].kit, SOUNDKIT.UI_SOFT_TARGET_INTERACT_NOT_AVAILABLE)
    PetBattleQueueReadyFrame:Hide()
    e.HandlePetBattleQueueProposeMatch()
    T.ok(PetBattleQueueReadyFrame:IsShown())
    e.HandlePetBattleQueueProposalResult()
    T.eq(PetBattleQueueReadyFrame:IsShown(), false)
    H.stub(_G, "StaticPopup_Show", function(key, _, text) dialog, quest = key, text end)
    H.stub(C_QuestLog, "GetNumQuestLogEntries", function() return 1, MAX_QUESTS end)
    e.HandleQuestAcceptConfirm(nil, nil, "Guide", "Walk")
    T.eq(dialog, "QUEST_ACCEPT_LOG_FULL")
    T.eq(quest, "Walk")
    H.stub(C_QuestLog, "GetNumQuestLogEntries", function() return 1, MAX_QUESTS - 1 end)
    e.HandleQuestAcceptConfirm(nil, nil, "Guide", "Walk")
    T.eq(dialog, "QUEST_ACCEPT")
    local button = CreateFrame("Button")
    button:Disable()
    H.stub(_G, "CTQuestPopup", { GetButton1 = function() return button end })
    H.stub(_G, "StaticPopup_Visible", function(key) if key == "QUEST_ACCEPT_LOG_FULL" then return "CTQuestPopup" end end)
    e.HandleQuestLogUpdate()
    T.ok(button:IsEnabled())
end)

test("shared utils: gamepad target modifiers delay feedback and cancel on a chord", function()
    T.eq(ok(9, function(ctx)
        local m, flags, owner = GamepadMode, GamepadTargetingState, {}
        SetCVar("GamepadHudModifierUsesToggle", 0)
        SetCVar("GamepadSwapTargetModifiers", 0)
        SetCVar("GamepadTargetingModifierVisualDelay", .2)
        m.RegisterTargetModifierStateChanged(function(self, state) self.target = state end, owner)
        m.RegisterTargetModifierVisualStateChanged(function(self, state) self.visual = state end, owner)
        m.RegisterTargetModifierStateCancelled(function(self, state) self.cancelled = state end, owner)
        m.RegisterInputModifierStateChangeCallback(function(self, down) self.hud = down end, owner)
        m.RegisterCrossBarModifierStateChanged(function(self, mod, down) self.cross = down and mod end, owner)
        m.OnCrossBarModifierChanged("SHIFT", true)
        assert(owner.cross == "SHIFT", "crossbar")
        m.UnregisterCrossBarModifierStateChanged(owner)
        m.OnCrossBarModifierChanged("CTRL", true)
        assert(owner.cross == "SHIFT", "unsubscribe")
        m.OnLeftTargetModifierChanged(true)
        assert(owner.target == flags.FRIENDLY and m.IsTargetingModifierDown(), "friendly")
        assert(not m.HasTargetingModifierVisualState(), "visual delay")
        ctx.advance(.3)
        assert(owner.visual == flags.FRIENDLY and m.GetTargetingModifierVisualState() == flags.FRIENDLY, "timer")
        m.OnRightTargetModifierChanged(true)
        assert(owner.cancelled == flags.FRIENDLY and owner.hud and not m.IsTargetingModifierDown(), "chord")
        m.ResetModifiers()
        assert(not m.IsHUDBindingModifierDown(), "reset")
        SetCVar("GamepadHudModifierUsesToggle", 1)
        SetCVar("GamepadSwapTargetModifiers", 1)
        m.OnLeftTargetModifierChanged(true)
        m.OnLeftTargetModifierChanged(false)
        assert(owner.visual == flags.HOSTILE and m.IsTargetingModifierDown(flags.HOSTILE), "toggle")
        SetCVar("GamepadSwapTargetModifiers", 0)
        return m.GetHudModifierUsesToggle(), m.HasTargetingModifierVisualState()
    end, FOREVER), "returned [false, false]")
end)

test("shared utils: gamepad binding groups block modifiers and retain key precedence", function()
    combatDisplayClient()
    local m = GamepadMode
    local group = m.CreateBindingGroup("Test")
    group:AddButtonBinding({ "PAD1", "PAD2" }, "TestButton")
    group:AddFunctionBinding("PAD1", function() end)
    T.same(group.buttons[1].keys, { "PAD2" })
    T.eq(group.buttons[1].mouseButton, "LeftButton")
    group:BlockKeys("PAD3")
    T.eq(group.buttons[3].keys[1], GAMEPAD_MOD_LEFT .. "-PAD3")
    m.CacheBindingGroup(group)
    T.eq(m.IsBindingGroupActive(group), false)
    m.ActivateBindingGroup(group)
    T.ok(m.IsBindingGroupActive(group))
    m.SetHUDBindingModifier(true)
    T.eq(m.IsHUDBindingModifierDown(), false)
    m.SetOverrideAllowLeftRightModifiers(true)
    T.ok(m.GetOverrideAllowLeftRightModifiers())
    m.SetHUDBindingModifier(true)
    T.ok(m.IsHUDBindingModifierDown())
    m.DeactivateBindingGroup(group)
    T.eq(m.IsBindingGroupActive(group), false)
    m.UncacheBindingGroup(group)
    m.SetOverrideAllowLeftRightModifiers(false)
    m.ResetModifiers()
    m.SetTargetModifier(GamepadTargetingState.FRIENDLY, true)
    T.ok(m.IsTargetingModifierDown())
end)

test("shared utils: gamepad icon alignment and disabled state", function()
    combatDisplayClient()
    local m, button = GamepadMode, CreateFrame("Button")
    button:SetHeight(30)
    button:SetFontString(button:CreateFontString())
    local icon = m.AddGamepadIconToButton(button, "PAD1")
    T.eq(icon:GetHeight(), 24)
    T.eq(select(4, button:GetFontString():GetPoint()), 13.5)
    button:Disable()
    button:GetScript("OnDisable")(button)
    T.eq(icon:IsShown(), false)
    button:Enable()
    button:GetScript("OnEnable")(button)
    T.ok(icon:IsShown())
    m.SetGamepadIconShown(icon, false, { hideFontOffset = 3 })
    T.eq(select(4, button:GetFontString():GetPoint()), 3)
end)

test("shared utils: gamepad hold button copies keys and hooks completion", function()
    T.eq(ok(9, function(ctx)
        local finished, keys = false, { "PAD1", "PAD2" }
        local hold = GamepadMode.CreateHoldButtonWithTextFromTemplate("CTHold", UIParent, function() finished = true end, "Open", .4, keys)
        keys[1] = "PAD3"
        assert(hold.iconNames[1] == "PAD1" and hold.holdTime == .4, "hold configuration")
        hold:TimerFinished()
        return finished
    end, FOREVER), "returned [true]")
end)

local function spellPanel()
    combatDisplayClient()
    local f, book = CreateFrame("Frame"), {}
    f:Hide()
    f.SpellBookFrame = book
    function f:SetInspectUnit(unit) self.inspectUnit = unit end
    function f:IsInspecting() return self.inspectUnit ~= nil end
    function f:ClearInspectUnit() self.inspectUnit = nil end
    function f:SetInspectString(str, level) self.link, self.level = str, level end
    function f:SetMinimizedOnNextShow(value) self.minimized = value end
    function f:ShouldOpenToSpecTab() return self.tutorial end
    function f:IsFrameTabActive(tab) return self.tab == tab end
    function f:TrySetTab(tab) if tab == self.blocked then return false end; self.tab = tab; return true end
    function book:TrySetCategory(c) if c == 9 then return false end; self.category = c; return true end
    function book:IsCategoryActive(c) return self.category == c end
    function book:GoToSpell(...) self.spell = { ... }; return true, 7 end
    H.stub(_G, "PlayerSpellsFrame", f)
    return PlayerSpellsUtil, f, book
end
test("combat display gaps: talent panel toggles preserve tab fallback, inspection and loadout", function()
    local p, f = spellPanel()
    p.OpenToClassTalentsTab("party1")
    T.ok(f:IsShown() and f.tab == 2 and f.inspectUnit == "party1")
    p.ToggleClassTalentFrame()
    T.eq(f:IsShown(), false)
    p.OpenToClassSpecializationsTab()
    T.ok(f:IsShown() and f.tab == 1 and not f.inspectUnit)
    f:Hide()
    f.blocked = 2
    p.ToggleClassTalentOrSpecFrame()
    T.ok(f:IsShown() and f.tab == 1)
    f:Hide()
    f.blocked, f.tutorial = nil, true
    TogglePlayerSpellsFrame()
    T.eq(f.tab, 1)
    p.InspectLoadout("62:42:ABC")
    T.eq(f.link, "ABC")
    T.eq(f.level, 42)
    T.eq(f.tab, 2)
    p.SetPlayerSpellsFrameMinimizedOnNextShow(true)
    T.ok(f.minimized)
    H.stub(_G, "DISALLOW_FRAME_TOGGLING", true)
    T.eq(p.TogglePlayerSpellsFrame(), false)
    T.ok(f:IsShown())
end)
test("combat display gaps: spellbook handles category rejection, navigation and lazy panel loading", function()
    local p, f, book = spellPanel()
    f.inspectUnit = "target"
    p.OpenToSpellBookTab()
    T.ok(f:IsShown() and f.tab == 3 and not f.inspectUnit)
    p:OpenToSpellBookTabAtCategory(2)
    p.ToggleSpellBookFrame(2)
    T.eq(f:IsShown(), false)
    p.ToggleSpellBookFrame(9)
    T.eq(f:IsShown(), false)
    p.ToggleSpellBookFrame(1)
    T.eq(book.category, 1)
    T.ok(f:IsShown())
    T.same({ p.OpenToSpellBookTabAtSpell(133, true, false, "Test") }, { true, 7 })
    T.same(book.spell, { 133, true, false, "Test" })
    f:Hide()
    f.blocked = 3
    H.stub(_G, "PlayerSpellsFrame", nil)
    H.stub(_G, "PlayerSpellsFrame_LoadUI", function() _G.PlayerSpellsFrame = f end)
    T.eq(p.OpenToSpellBookTabAtSpell(77), nil)
    T.eq(PlayerSpellsFrame, f)
    T.eq(book.spell[1], 133)
    T.eq(f:IsShown(), false)
end)
test("combat display gaps: action spell changes cancel prior loads and notify once", function()
    combatDisplayClient()
    local m, pending, events = AssistedCombatManager, {}, {}
    H.stub(Spell, "CreateFromSpellID", function(_, id)
        return {
            ContinueWithCancelOnSpellLoad = function(_, fn)
                pending[id] = fn
                return function() pending[id] = nil end
            end,
            GetSpellDescription = function() return "spell " .. id end,
        }
    end)
    EventRegistry:RegisterCallback("AssistedCombatManager.OnSetActionSpell", function(_, id) events[#events + 1] = id or false end)
    m:SetActionSpell(13)
    m:SetActionSpell(13)
    m:SetActionSpell(17)
    T.ok(m:HasActionSpell() and not pending[13])
    T.eq(m:GetActionSpellID(), 17)
    T.eq(m:GetActionSpellDescription(), nil)
    pending[17]()
    T.eq(m:GetActionSpellDescription(), "spell 17")
    m:SetActionSpell(nil)
    T.eq(m:GetActionSpellDescription(), nil)
    T.same(events, { 13, 17, false })
end)
test("combat display gaps: rotation changes, macro candidates and tooltip choices reflect live settings", function()
    local state = combatDisplayClient().character.state()
    local m, notices = AssistedCombatManager, 0
    EventRegistry:RegisterCallback("AssistedCombatManager.RotationSpellsUpdated", function() notices = notices + 1 end)
    state.player.assistedCombat = { rotation = { 81, 82 }, actionSpell = 99 }
    state.actionbars = { { type = "spell", id = 81 }, { type = "spell", id = 82, subType = "assistedcombat", assisted = true },
        { type = "macro", id = 81, subType = "spell" }, { type = "macro", id = 10, subType = "item" } }
    m:OnSpellsChanged()
    m:OnSpellsChanged()
    T.eq(notices, 1)
    T.eq(m:GetActionButtonSpellForAssistedHighlight({ action = 1 }), 81)
    T.eq(m:GetActionButtonSpellForAssistedHighlight({ action = 2 }), nil)
    T.eq(m:GetActionButtonSpellForAssistedHighlight({ action = 3 }), 81)
    T.eq(m:GetActionButtonSpellForAssistedHighlight({ action = 4 }), 0)
    m:SetCanHighlightSpellbookSpells(false)
    T.eq(m:ShouldHighlightSpellbookSpell(81), false)
    m:SetCanHighlightSpellbookSpells(true)
    T.eq(m:ShouldHighlightSpellbookSpell(81), true)
    T.eq(m:IsHighlightableSpellbookSpell(77), false)
    SetCVar("assistedCombatReduceHighlights", 0)
    T.eq(m:ShouldDowngradeSpellAlertForButton({ action = 1 }), false)
    SetCVar("assistedCombatReduceHighlights", 1)
    T.eq(m:ShouldDowngradeSpellAlertForButton({ action = 3 }), true)
    local line
    local tip = { AddLine = function(_, text) line = text end }
    T.eq(m:AddSpellTooltipLine(tip, 81), true)
    T.eq(line, ASSISTED_COMBAT_ROTATION_SPELL_INCLUDED)
    T.eq(m:AddSpellTooltipLine(tip, 71), false)
    state.player.assistedCombat.rotation = { 82 }
    m:OnSpellsChanged()
    T.eq(notices, 2)
    T.eq(m:IsRotationSpell(81), false)
end)
test("combat display gaps: recommendation timing and stance fallback honor live button changes", function()
    local state = combatDisplayClient().character.state()
    local m, b, form = AssistedCombatManager, CreateFrame("Button"), CreateFrame("Button")
    b.action, form.spellID = 1, 81
    StanceBar.numForms, StanceBar.actionButtons = 1, { form }
    ActionBarButtonEventsFrame.frames = { b }
    state.player.assistedCombat = { rotation = { 81, 82 } }
    state.player.nextCast, state.actionbars = 81, { { type = "spell", id = 81 } }
    SetCVar("assistedCombatHighlight", 1)
    SetCVar("assistedCombatIconUpdateRate", 2)
    m:OnSpellsChanged()
    m:ProcessCVars()
    T.eq(m:GetUpdateRate(), 1)
    T.ok(m:IsAssistedHighlightActive())
    m:OnUpdate(.1)
    T.ok(m:IsRecommendedAssistedHighlightButton(b))
    T.eq(m:IsRecommendedAssistedHighlightButton(form), false)
    state.actionbars[1].id = 82
    EventRegistry:TriggerEvent("ActionButton.OnActionChanged", b)
    T.eq(m:IsRecommendedAssistedHighlightButton(b), false)
    m:ForceUpdateAtEndOfFrame()
    m:OnUpdate(.1)
    T.ok(m:IsRecommendedAssistedHighlightButton(form))
    T.eq(form.AssistedCombatHighlightFrame.Flipbook:GetWidth(), 48)
    state.player.nextCast = 82
    m:OnUpdate(.5)
    T.eq(m:IsRecommendedAssistedHighlightButton(b), false)
    H.stub(_G, "UnitAffectingCombat", function() return true end)
    m:OnPlayerRegenChanged()
    m:OnUpdate(.1)
    T.ok(m:IsRecommendedAssistedHighlightButton(b) and not m:IsRecommendedAssistedHighlightButton(form))
    T.ok(b.AssistedCombatHighlightFrame.Flipbook.Anim:IsPlaying())
    SetCVar("assistedCombatHighlight", 0)
    m:ProcessCVars()
    T.eq(m.assistedHighlightCandidateActionButtons, nil)
    T.eq(m.updateFrame:GetScript("OnUpdate"), nil)
    T.eq(b.AssistedCombatHighlightFrame:IsShown(), false)
end)
test("combat display gaps: spell changes and CVar updates drive the registered manager", function()
    T.eq(ok(9, function(ctx)
        local m, b = AssistedCombatManager, CreateFrame("Button")
        b.action = 1
        ActionBarButtonEventsFrame.frames = { b }
        ctx.character({ player = { assistedCombat = { rotation = { 81 } }, nextCast = 81 }, actionbars = { { type = "spell", id = 81 } } })
        ctx.fire("SPELLS_CHANGED")
        assert(m:IsRotationSpell(81))
        SetCVar("assistedCombatHighlight", 1)
        ctx.advance(.1)
        assert(m:IsRecommendedAssistedHighlightButton(b))
        SetCVar("assistedCombatHighlight", 0)
        return m:IsAssistedHighlightActive(), b.AssistedCombatHighlightFrame:IsShown()
    end, FOREVER), "returned [false, false]")
end)

test("combat display gaps: resource visibility follows combat and edit mode", function()
    T.eq(ok(9, function(ctx)
        local f, mode = PersonalResourceDisplayFrame, Enum.PersonalResourceDisplayVisibleSetting
        assert(f:GetVisibleSetting() == mode.Always, "visible setting")
        SetCVar("nameplateShowSelf", 1)
        assert(f:IsShown(), "cvar")
        f:SetVisibleSetting(mode.InCombat)
        assert(not f:IsShown(), "combat only")
        ctx.combat(true)
        assert(f:IsShown() and f:IsEventRegistered("UNIT_HEALTH"), "combat")
        SetCVar("nameplateShowSelf", 0)
        assert(not f:IsShown() and not f:IsEventRegistered("UNIT_HEALTH"), "hidden")
        EventRegistry:TriggerEvent("EditMode.RefreshPersonalResourceDisplay", true)
        assert(f:IsShown(), "edit mode")
        EventRegistry:TriggerEvent("EditMode.RefreshPersonalResourceDisplay", false)
        return f:IsShown()
    end, FOREVER), "returned [false]")
end)

test("combat display gaps: resource bars resize and reanchor around hidden bars", function()
    combatDisplayClient()
    local f = PersonalResourceDisplayFrame
    T.eq(f:GetBarWidth(), 100)
    f:Setup()
    f:SetBarWidth(75)
    f:SetSize(120)
    T.eq(f:GetScale(), 1.2)
    T.eq(f.PowerBar:GetWidth(), 150)
    f:SetHealthBarHeight(21)
    f:SetPowerBarHeight(12)
    f:SetBarPadding(2)
    T.eq(f:GetHeight(), 39)
    f:SetHideHealth(true)
    T.eq(select(2, f.PowerBar:GetPoint()), f)
    T.eq(f:GetHeight(), 15)
    f.classID = Constants.UICharacterClasses.Rogue
    f:SetupClassBar()
    T.eq(f:GetClassFrameInfo().template, "RogueComboPointBarTemplate")
    T.ok(f:HasClassInfo())
    f:UpdateAdditionalBarAnchors()
    T.eq(f:GetHeight(), 43)
    f:SetHidePower(true)
    T.eq(f:GetHeight(), 25)
    f:SetHideClassInfo(true)
    f:UpdateFrameHeight()
    T.eq(f:GetHeight(), 15)
    local hidden
    EventRegistry:RegisterCallback("PersonalResourceDisplay.HideClassInfoOnPlayerFrameChanged", function(_, value)
        hidden = value
    end, f)
    f:SetHideClassInfoOnPlayerFrame(true)
    T.eq(hidden, true)
end)

test("combat display gaps: health prediction caps heals and distinguishes overflow glows", function()
    combatDisplayClient()
    local f = PersonalResourceDisplayFrame
    H.stub(_G, "UnitHealth", function() return 70 end)
    H.stub(_G, "UnitHealthMax", function() return 100 end)
    H.stub(_G, "UnitGetIncomingHeals", function(_, source) return source and 15 or 50 end)
    H.stub(_G, "UnitGetTotalAbsorbs", function() return 8 end)
    H.stub(_G, "UnitGetTotalHealAbsorbs", function() return 0 end)
    f:Setup()
    local h = f.healthbar
    h:SetWidth(200)
    f:OnEvent("UNIT_MAXHEALTH")
    T.eq(h:GetValue(), 70)
    T.eq(h.myHealPrediction:GetWidth(), 30)
    T.eq(h.otherHealPrediction:GetWidth(), 30)
    T.ok(h.overAbsorbGlow:IsShown())
    T.eq(h.totalAbsorb:IsShown(), false)
    H.stub(_G, "UnitGetTotalHealAbsorbs", function() return 90 end)
    f:OnEvent("UNIT_HEAL_ABSORB_AMOUNT_CHANGED")
    T.ok(h.overHealAbsorbGlow:IsShown())
    T.eq(h.myHealAbsorb:GetWidth(), 40)
    T.eq(h.totalAbsorb:GetWidth(), 16)
    f:SetShowClassColor(true)
    T.eq(f:GetDesiredHealthColor(), RAID_CLASS_COLORS.WARRIOR)
    f:SetShowBarText(true)
    T.ok(h.forceShow)
end)

test("combat display gaps: power prediction filters spell costs and tracks feedback thresholds", function()
    combatDisplayClient()
    local f, power = PersonalResourceDisplayFrame, 80
    H.stub(_G, "UnitPower", function() return power end)
    H.stub(_G, "UnitPowerMax", function() return 100 end)
    f:Setup()
    local bar = f.PowerBar
    T.eq(bar:GetValue(), 80)
    H.stub(_G, "UnitCastingInfo", function() return "Spell", nil, nil, nil, nil, nil, nil, nil, 123 end)
    H.stub(C_Spell, "GetSpellPowerCost", function(id)
        if id == 123 then return { { type = 0, cost = 99 }, { type = 1, cost = 20 } } end
    end)
    f:OnEvent("UNIT_SPELLCAST_START")
    T.eq(bar:GetValue(), 60)
    T.eq(bar.ManaCostPredictionBar:GetWidth(), 40)
    local delta
    bar.FeedbackFrame.StartFeedbackAnim = function(_, old, new) delta = new - old end
    f:OnUpdate()
    T.eq(delta, -20)
    f:OnEvent("UNIT_SPELLCAST_FAILED")
    T.eq(bar.ManaCostPredictionBar:IsShown(), false)
    power = 65
    f:OnEvent("UNIT_POWER_FREQUENT", "player", "MANA")
    T.eq(bar:GetValue(), 80)
    f:OnEvent("UNIT_POWER_FREQUENT", "player", "RAGE")
    T.eq(bar:GetValue(), 65)
    f:OnUpdate()
    T.eq(delta, -20)
end)

local function unitClient()
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
end
test("unit gaps: role precedence uses raw overrides and collapses an empty icon", function()
    local st = unitClient()
    local u, frame = UnitFrameUtil, CreateFrame("Frame")
    frame.unit, frame.roleIcon = "player", frame:CreateTexture()
    frame.roleIcon:SetSize(20, 16)
    frame.optionTable = { iconSize = 17, displayRoleIcon = true, displayVehicleRoleIcon = true, displayRaidRoleIcon = true,
        textureMap = setmetatable({ VEHICLE = 33, MAINASSIST = 22 }, { __index = function() error("read inherited textures") end }) }
    H.stub(_G, "UnitGroupRolesAssigned", function() return "HEALER" end)
    H.stub(_G, "UnitInRaid", function() return 2 end)
    H.stub(_G, "GetRaidRosterInfo", function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, "MAINASSIST" end)
    local info = u.GetUnitRoleIconDisplayInfo("player", frame.optionTable)
    T.eq(info.roleIconTexture, 22)
    T.eq(info.iconWidth, 17)
    H.stub(_G, "UnitInVehicle", function() return true end)
    H.stub(_G, "UnitHasVehicleUI", function() return true end)
    u.UpdateUnitFrameRoleIcon(frame)
    T.eq(frame.roleIcon:GetTexture(), 33)
    T.eq(frame.roleIcon:GetWidth(), 16)
    frame.optionTable = { displayRoleIcon = true }
    T.eq(u.GetUnitRoleIconDisplayInfo("player", frame.optionTable).roleIconTexture, GetMicroIconForRole("HEALER"))
    frame.optionTable = {}
    u.UpdateUnitFrameRoleIcon(frame)
    T.eq(frame.roleIcon:IsShown(), false)
    T.eq(frame.roleIcon:GetWidth(), 1)
    T.eq(frame.roleIcon:GetHeight(), 16)
    if H.uiSourceDir("forever") then T.eq(st.installedFrom["UnitFrameUtil.UpdateUnitFrameRoleIcon"], "blizzard-ui") end
end)
test("unit gaps: Camelot PvP hides prestige art and handles mercenary and free-for-all states", function()
    local st = unitClient()
    local u, parent = UnitFrameUtil, CreateFrame("Frame")
    local icons = { pvpIcon = parent:CreateTexture(), prestigeBadge = parent:CreateTexture(), prestigePortrait = parent:CreateTexture() }
    H.stub(_G, "UnitFactionGroup", function() return "Horde" end)
    H.stub(_G, "UnitIsPVP", function() return true end)
    H.stub(_G, "UnitIsMercenary", function() return true end)
    H.stub(_G, "UnitIsPVPFreeForAll", function() return false end)
    H.stub(C_PvP, "GetHonorRewardInfo", function() return { badgeFileDataID = 432 } end)
    local info = u.GetUnitPvPIndicatorDisplayInfo("target", true)
    T.eq(info.pvpIconAtlas, "UI-HUD-UnitFrame-SmallCircle-Alliance")
    T.eq(info.showPrestigeBadge, false)
    u.UpdateUnitPvPIndicator(icons, "target", false, { pvpIconHorde = 52 })
    T.eq(icons.pvpIcon:GetTexture(), 52)
    T.ok(icons.pvpIcon:IsShown() and not icons.prestigeBadge:IsShown() and not icons.prestigePortrait:IsShown())
    H.stub(_G, "UnitIsPVPFreeForAll", function() return true end)
    T.ok(u.GetUnitPvPIndicatorDisplayInfo("target").isFreeForAll)
    u.UpdateUnitPvPIndicator(icons, "target", true, nil, { pvpIcon = false })
    T.eq(icons.pvpIcon:GetAtlas(), "UI-HUD-UnitFrame-Player-PVP-FFAIcon")
    st.capi.set({ gameRules = { UnitFramePvPContextualDisabled = true } })
    u.UpdateUnitPvPIndicator(icons, "target")
    T.eq(icons.pvpIcon:IsShown(), false)
end)
test("unit gaps: arena spec labels, class colors, role art and absent opponent reset", function()
    unitClient()
    local u, parent = UnitFrameUtil, CreateFrame("Frame")
    local icons = { specNameText = parent:CreateFontString(nil, nil, "GameFontNormal"), classNameText = parent:CreateFontString(nil, nil, "GameFontNormal"),
        roleIcon = parent:CreateTexture(), specPortrait = parent:CreateTexture(), barTexture = parent:CreateTexture() }
    H.stub(_G, "GetArenaOpponentSpec", function(index) if index == 1 then return 71, 3 end end)
    H.stub(_G, "GetSpecializationInfoByID", function(id, sex)
        return id, "Arms" .. sex, "", 132355, "DAMAGER", "WARRIOR", "Warrior"
    end)
    H.stub(C_Secrets, "HasSecretRestrictions", function() return false end) -- a test compares the plain text
    SetCVar("pvpFramesDisplayClassColor", true)
    local data = u.GetArenaOpponentSpecDisplayInfo(1)
    T.eq(data.role, nil)
    T.eq(data.specName, "Arms3")
    T.eq(data.barColorG, RAID_CLASS_COLORS.WARRIOR.g)
    T.eq(data.usesDefaultRoleIconTexture, true)
    T.eq(u.UpdateArenaOpponentSpecDisplay(icons, 1), true)
    T.eq(icons.roleIcon:GetWidth(), 12)
    T.eq(icons.specPortrait:GetTexture(), 132355)
    T.eq(icons.specNameText:GetText(), "Arms3")
    T.eq(icons.classNameText:GetText(), "Warrior")
    T.eq(icons.roleIcon:GetTexCoord(), 20 / 64)
    T.eq(u.UpdateArenaOpponentSpecDisplay(icons, 1, { DAMAGER = 999 }), true)
    T.eq(icons.roleIcon:GetTexture(), 999)
    T.eq(icons.roleIcon:GetTexCoord(), 0)
    u.UpdateArenaOpponentSpecDisplayName(icons.specNameText, 1, "Override")
    T.eq(icons.specNameText:GetText(), "Override")
    u.UpdateArenaOpponentSpecDisplayName(icons.specNameText, 1, "")
    T.eq(icons.specNameText:GetText(), "Arms3")
    T.eq(u.UpdateArenaOpponentSpecDisplay(icons, 2), false)
    T.eq(icons.specNameText:GetText(), "")
    T.eq(icons.roleIcon:IsShown(), false)
    T.eq(icons.roleIcon:GetWidth(), 1)
end)
test("unit gaps: identity and arena restrictions wrap all display data", function()
    local st = unitClient()
    st.character.state().secrets = { identity = true }
    local u, parent = UnitFrameUtil, CreateFrame("Frame")
    local role = u.GetUnitRoleIconDisplayInfo("target")
    local pvp = u.GetUnitPvPIndicatorDisplayInfo("target")
    local arena = u.GetArenaOpponentSpecDisplayInfo(1)
    T.ok(issecretvalue(role.iconWidth) and issecretvalue(pvp.isFreeForAll) and issecretvalue(arena.hasSpec))
    for _, info in ipairs({ role, pvp, arena }) do for _, v in pairs(info) do T.ok(issecretvalue(v)) end end
    local name = parent:CreateFontString(nil, nil, "GameFontNormal")
    u.UpdateArenaOpponentSpecDisplayName(name, 1, "Hidden")
    T.ok(issecretvalue(name:GetText()))
    T.ok(issecretvalue(u.UpdateArenaOpponentSpecDisplay({}, 1)))
end)
test("unit gaps: movement fades use delta time, predicates, replacement and active-only restoration", function()
    T.eq(ok(9, function(ctx)
        local f, fade, allow = CreateFrame("Frame"), PlayerMovementFrameFader, true
        ctx.character({ player = { moving = true } })
        fade.AddFrame(f, 0, .8, 5, function() return allow end)
        ctx.advance(1 / 32)
        assert(math.abs(f:GetAlpha() - .8125) < 1 / 255)
        allow = false
        ctx.advance(.2)
        assert(math.abs(f:GetAlpha() - .8) < .02)
        fade.AddFrame(f, .2, .8)
        ctx.advance(.2)
        assert(f:GetAlpha() > .2 and f:GetAlpha() < .5)
        fade.RemoveFrame(f)
        assert(f:GetAlpha() == .8)
        fade.AddDeferredFrame(f, .3, .6)
        fade.RemoveFrame(f)
        ctx.fire("PLAYER_STARTED_MOVING")
        ctx.advance(.2)
        return f:GetAlpha()
    end, FOREVER), "returned [0.8]")
end)
test("unit gaps: deferred fades wait for movement, gliding or impulse events", function()
    T.eq(ok(9, function(ctx)
        local f, fade = CreateFrame("Frame"), PlayerMovementFrameFader
        ctx.character({ player = { moving = true } })
        for _, event in ipairs({ "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "PLAYER_IS_GLIDING_CHANGED", "PLAYER_IMPULSE_APPLIED" }) do
            fade.AddDeferredFrame(f)
            ctx.advance(.2)
            assert(f:GetAlpha() == 1)
            if event == "PLAYER_IS_GLIDING_CHANGED" then ctx.fire(event, true) else ctx.fire(event) end
            ctx.advance(.2)
            assert(f:GetAlpha() > .5 and f:GetAlpha() < .7)
            fade.RemoveFrame(f)
        end
        return f:GetAlpha()
    end, FOREVER), "returned [1]")
end)

for _, client in ipairs({ "era", "forever" }) do
    local era = client == "era"
    local function rulesClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("rules gaps: " .. client .. " cast bars, addon counts and overlay strategy use current rules", function()
        local st = rulesClient()
        local rules = GameRulesUtil
        SetCVar("showTargetCastbar", "0")
        SetCVar("nameplateShowCastBars", "0")
        -- Client checks the target CVar string directly, but reads nameplates as a boolean.
        T.eq(rules.ShouldShowTargetCastBar(), true)
        T.eq(rules.ShouldShowNamePlateCastBar(), false)
        T.eq(rules.ShouldShowPlayerCastBar(), true)
        T.eq(rules.GetActionButtonTypeOverlayStrategy(), 0)
        H.stub(C_AddOns, "GetNumAddOns", function() return 2 end)
        H.stub(_G, "IsTestBuild", function() return false end)
        T.eq(rules.ShouldShowAddOns(), true)
        SetCVar("nameplateShowCastBars", "1")
        T.eq(rules.ShouldShowNamePlateCastBar(), true)
        st.capi.set({ gameRules = { PlayerCastBarDisabled = true, TargetCastBarDisabled = true, NameplateCastBarDisabled = true,
            ActionButtonTypeOverlayStrategy = 2, UserAddonsDisabled = true } })
        T.eq(rules.ShouldShowPlayerCastBar(), false)
        T.eq(rules.ShouldShowTargetCastBar(), false)
        T.eq(rules.ShouldShowNamePlateCastBar(), false)
        T.eq(rules.GetActionButtonTypeOverlayStrategy(), 2)
        T.eq(rules.ShouldShowAddOns(), false)
        H.stub(_G, "IsTestBuild", function() return true end)
        T.eq(rules.ShouldShowAddOns(), true)
        H.stub(C_AddOns, "GetNumAddOns", function() return 0 end)
        T.eq(rules.ShouldShowAddOns(), false)
    end)
    test("rules gaps: " .. client .. " mode-specific queue labels, account store and standard fallback", function()
        local st = rulesClient()
        local r, mode = GameRulesUtil, Enum.GameMode
        local key = r.QueueStatusModeKey
        T.eq(r.GetQueueStatusInfo(key.TeleportInText), TELEPORT_TO_DUNGEON)
        T.eq(r.AllowBelowMinimumActionBarIcons(), false)
        T.eq(r.GetActiveAccountStore(), nil)
        st.capi.set({ gameRules = { activeMode = mode.Plunderstorm } })
        T.eq(r.GetActiveAccountStore(), Constants.AccountStoreConsts.PlunderstormStoreFrontID)
        T.eq(r.AllowBelowMinimumActionBarIcons(), true)
        T.eq(r.GetQueueStatusInfo(key.LeaveText), INSTANCE_PARTY_LEAVE)
        st.capi.set({ gameRules = { activeMode = mode.WoWHack } })
        T.eq(r.GetActiveAccountStore(), Constants.AccountStoreConsts.WowhackStoreFrontID)
        T.eq(r.GetQueueStatusInfo(key.OverrideLFGNumEncounters), 0)
        T.eq(r.GetQueueStatusInfo(key.OverrideLFGLabelText), "")
        T.eq(r.GetOverrideLFGCategoryName(5), QUEUE_STATUS_WOWHACK_TITLE)
        r.GetQueueStatusModeInfo()[key.TitleOrCategoryCallback] = function(id) return "group" .. id end
        T.eq(r.GetOverrideLFGCategoryName(5), "group5")
    end)
    test("rules gaps: " .. client .. " callbacks run once in order on each game mode update", function()
        T.eq(ok(9, function(ctx)
            local events = {}
            GameRulesUtil.RegisterSystemCallback(function() events[#events + 1] = "A" end)
            GameRulesUtil.RegisterSystemCallback(function() events[#events + 1] = "B" end)
            ctx.fire("ACTIVE_GAME_MODE_UPDATED", Enum.GameMode.Plunderstorm)
            ctx.fire("ACTIVE_GAME_MODE_UPDATED", Enum.GameMode.Standard)
            return table.concat(events)
        end, era and ERA or FOREVER), "returned [ABAB]")
    end)
    test("rules gaps: " .. client .. " journal availability follows relevant tabs and timing", function()
        local st = rulesClient()
        local r = GameRulesUtil
        H.stub(C_PlayerInfo, "IsTradingPostAvailable", function() return false end)
        H.stub(C_PlayerInfo, "IsTutorialsTabAvailable", function() return true end)
        H.stub(_G, "PlayerIsTimerunning", function() return true end)
        T.eq(r.EJIsDisabled(), false)
        T.eq(r.EJShouldShowSuggestedContent(), false)
        T.eq(r.EJShouldShowTutorials(), true)
        st.capi.set({ gameRules = { EjJourneysDisabled = true, EjDungeonsDisabled = true, EjRaidsDisabled = true, EjItemSetsDisabled = true } })
        T.eq(r.EJIsDisabled(), true)
        H.stub(C_PlayerInfo, "IsTradingPostAvailable", function() return true end)
        T.eq(r.EJIsDisabled(), false)
        st.capi.set({ gameRules = { EncounterJournalDisabled = true } })
        T.eq(r.EJIsDisabled(), true)
    end)
    test("rules gaps: " .. client .. " effective level cap and splash gates react to trial and mode", function()
        local st = rulesClient()
        local r = GameRulesUtil
        H.stub(_G, "PlayerIsTimerunning", function() return true end)
        H.stub(_G, "GetMaxLevelForLatestExpansion", function() return 80 end)
        H.stub(_G, "GetMaxLevelForPlayerExpansion", function() return 60 end)
        H.stub(_G, "GetMaxPlayerLevel", function() return 70 end)
        H.stub(_G, "IsTrialAccount", function() return false end)
        T.eq(r.GetEffectiveMaxLevelForPlayer(), 70)
        H.stub(_G, "IsTrialAccount", function() return true end)
        T.eq(r.GetEffectiveMaxLevelForPlayer(), 60)
        H.stub(_G, "UnitLevel", function() return 61 end)
        if not era then T.eq(r.IsPlayerAtEffectiveMaxLevel(), true) end
        H.stub(_G, "IsXPUserDisabled", function() return false end)
        T.eq(r.CanShowExperienceBar(), false)
        H.stub(_G, "UnitLevel", function() return 59 end)
        T.eq(r.CanShowExperienceBar(), true)
        H.stub(_G, "C_SplashScreen", { CanViewSplashScreen = function() return true end })
        H.stub(_G, "IsCharacterNewlyBoosted", function() return false end)
        T.eq(r.ShouldShowSplashScreen(), true)
        st.capi.set({ gameRules = { ExperienceBarDisabled = true, activeMode = Enum.GameMode.Plunderstorm } })
        T.eq(r.CanShowExperienceBar(), false)
        T.eq(r.ShouldShowSplashScreen(), false)
    end)
    test("rules gaps: " .. client .. " class, GUID and native form reflect live player info", function()
        rulesClient()
        local p = PlayerUtil
        local name, file, id = UnitClass("player")
        T.eq(p.GetClassID(), id)
        T.eq(p.GetClassName(), name)
        T.eq(p.GetClassInfo().classFile, file)
        T.eq(p.GetClassFile(), file)
        T.eq(p.GetClassColor().r, C_ClassColor.GetClassColor(file).r)
        T.eq(GetPlayerGuid(), UnitGUID("player"))
        T.ok(IsPlayerGuid(GetPlayerGuid()) and not IsPlayerGuid("Other"))
        H.stub(_G, "GetPlayerInfoByGUID", function() return nil, nil, nil, nil, nil, "Sample", "TestRealm" end)
        T.eq(ConcatinateServerNameToPlayerName("Test"), "Sample-TestRealm")
        T.eq(p.ShouldUseNativeFormInModelScene(), true)
        H.stub(_G, "UnitRace", function() return "Worgen", "Worgen" end)
        H.stub(C_UnitAuras, "WantsAlteredForm", function() return false end)
        T.eq(p.ShouldUseNativeFormInModelScene(), false)
        H.stub(C_UnitAuras, "WantsAlteredForm", function() return true end)
        T.eq(p.ShouldUseNativeFormInModelScene(), true)
    end)
    test("rules gaps: " .. client .. " specialization return arity, sex lookup and tank role fallback", function()
        rulesClient()
        local p, spec = PlayerUtil, C_SpecializationInfo
        H.stub(spec, "GetSpecialization", function() return 2 end)
        H.stub(spec, "GetSpecializationInfo", function(i) return i + 60, "Arcane", "Text", 42 end)
        H.stub(_G, "GetSpecializationInfoByID", function(id, sex) return id, "Name" .. sex, "Text", id + 10 end)
        H.stub(_G, "UnitSex", function() return 3 end)
        T.eq(p.GetCurrentSpecID(), 62)
        T.eq(select("#", p.GetCurrentSpecID()), era and 4 or 1)
        T.eq(p.GetSpecName(), "Name3")
        T.eq(p.GetSpecNameBySpecID(62, 2), "Name2")
        T.eq(p.GetSpecIconBySpecID(62), 72)
        H.stub(spec, "CanPlayerUseTalentUI", function() return true end)
        H.stub(_G, "GetNumSpecializations", function() return 1 end)
        T.eq(p.CanUseClassTalents(), false)
        H.stub(_G, "GetNumSpecializations", function() return 2 end)
        T.eq(p.CanUseClassTalents(), true)
        H.stub(_G, "UnitGroupRolesAssigned", function() return "NONE" end)
        H.stub(_G, "GetSpecializationSystem", function() return Enum.SpecializationSystem.ChrSpecialization end)
        H.stub(_G, "GetSpecializationRole", function(index) return index == 2 and "TANK" end)
        T.eq(p.IsPlayerEffectivelyTank(), true)
        H.stub(_G, "UnitGroupRolesAssigned", function() return "HEALER" end)
        T.eq(p.IsPlayerEffectivelyTank(), false)
        H.stub(_G, "UnitHasEffectivelyTankAura", function() return true end)
        T.eq(p.IsPlayerEffectivelyTank(), not era)
        H.stub(spec, "GetSpecialization", function() return nil end)
        T.eq(p.GetCurrentSpecID(), nil)
        T.eq(p.GetSpecName(), "")
    end)
    if not era then
        test("rules gaps: Forever distinguishes active season from player timerunning", function()
            rulesClient()
            local r, constants = GameRulesUtil, Constants.TimerunningConsts
            H.stub(_G, "PlayerIsTimerunning", function() return true end)
            H.stub(_G, "PlayerGetTimerunningSeasonID", function() return constants.TIMERUNNING_SEASON_PANDARIA end)
            H.stub(C_TimerunningUI, "GetActiveTimerunningSeasonID", function() return constants.TIMERUNNING_SEASON_NONE end)
            T.eq(r.ScenariosEnabled(), true)
            T.eq(r.IsTimerunningSeasonActive(), false)
            T.eq(r.ShouldOrderHallBeActive(), false)
            T.eq(r.ShouldShowMythicPlusRating(), false)
            T.eq(r.ShouldShowExpansionLandingPageButton(), false)
            T.eq(r.ShouldShowFollowerDungeonOptionInLFG(), false)
            H.stub(C_TimerunningUI, "GetActiveTimerunningSeasonID", function() return constants.TIMERUNNING_SEASON_PANDARIA end)
            T.eq(r.IsTimerunningSeasonActive(), true)
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    local function settingsClient()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        return Settings, Settings.RegisterVerticalLayoutCategory("Settings gaps")
    end
    test("settings gaps: " .. client .. " typed accessors read current CVars and defaults and map positive mask bits", function()
        local s = settingsClient()
        local get, set, default = s.CreateCVarAccessorClosures("autoLootDefault", "boolean")
        set(true)
        T.eq(get(), true)
        T.eq(default(), false)
        SetCVar("autoLootDefault", 0)
        T.eq(get(), false)
        T.raises(function() set(1) end, "requires 'boolean' type")
        SetCVar("CT_TestsMask", 5)
        T.eq(s.GetCVarMask("CT_TestsMask", { None = 0, A = 1, B = 2, C = 3 }), 5)
        T.eq(s.GetCVarMask("CT_TestsMask", { 1, 2, 3 }, 0), 10)
    end)
    test("settings gaps: " .. client .. " checkbox tracks CVar writes, inverted reads and addon load watchers", function()
        local s, cat, layout = settingsClient()
        SetCVar("autoLootDefault", false)
        local state, row = s.SetupCVarCheckbox(cat, "autoLootDefault", "Loot", "Auto")
        T.eq(s.GetSetting("autoLootDefault"), state)
        T.eq(layout:GetInitializers()[1], row)
        T.eq(row:GetSetting(), state)
        local calls = 0
        local function loaded() calls = calls + 1 end
        if client == "era" then
            H.stub(C_AddOns, "LoadAddOn", function(name) if name == "CT_Watched" then loaded() end; return true end)
        end
        local target = client == "era" and "CT_Watched" or loaded
        s.LoadAddOnCVarWatcher("autoLootDefault", target)
        state:SetValue(false)
        T.eq(calls, 0)
        state:SetValue(true)
        T.eq(calls, 1)
        T.eq(GetCVar("autoLootDefault"), "1")
        s.LoadAddOnCVarWatcher("autoLootDefault", target)
        T.eq(calls, 2)
        state:NegateBoolean()
        T.eq(state:GetValue(), false)
        T.eq(state:GetDefaultValue(), true)
        state:SetValue(true)
        T.eq(GetCVar("autoLootDefault"), "0")
        T.eq(state:ConvertValueInternal("1"), true)
    end)
    test("settings gaps: " .. client .. " numeric, dropdown and color controls retain their initializer and store", function()
        local s, cat, layout = settingsClient()
        local opts = s.CreateSliderOptions(0, 1, .1)
        SetCVar("CT_Slider", .3)
        local slider, a = s.SetupCVarSlider(cat, "CT_Slider", opts, "Slider", "tip")
        T.eq(slider:GetValue(), .3)
        slider:SetValue(.5)
        T.eq(GetCVar("CT_Slider"), "0.5")
        T.eq(a:GetOptions(), opts)
        local function options() return {} end
        local choice, b = s.SetupCVarDropdown(cat, "CT_Choice", "string", options, "Choice", "tip")
        choice:SetValue("blue")
        T.eq(GetCVar("CT_Choice"), "blue")
        T.eq(b:GetOptions(), options)
        local swatch, c = s.SetupCVarColorSwatch(cat, "CT_Swatch", "Color", "tip")
        swatch:SetValue("ff0000")
        T.eq(GetCVar("CT_Swatch"), "ff0000")
        T.eq(c:GetSetting(), swatch)
        T.eq(c:GetTooltip(), "tip")
        T.eq(#layout:GetInitializers(), 3)
    end)
    test("settings gaps: " .. client .. " modified click controls retain options and save flag", function()
        local s, cat = settingsClient()
        local modifier, row = s.SetupModifiedClickDropdown(cat, "CHATLINK", "SHIFT", "Link", { "a", "b", "c", "d" }, "tip", true)
        T.eq(s.GetSetting("CHATLINK"), modifier)
        T.ok(modifier:HasCommitFlag(s.CommitFlag.SaveBindings))
        T.eq(modifier:GetDefaultValue(), "SHIFT")
        modifier:SetValue("ALT")
        T.eq(GetModifiedClick("CHATLINK"), "ALT")
        SetModifiedClick("CHATLINK", "CTRL")
        T.eq(modifier:GetValue(), "CTRL")
        local options = row:GetOptions()()
        T.eq(#options, 3)
        T.eq(options[2].value, "CTRL")
        T.eq(options[2].tooltip, "b")
        T.eq(s.CreateModifiedClickOptions({})()[4].value, "NONE")
    end)
    test("settings gaps: " .. client .. " late proxy callback unregisters after first event, existing returns immediate value", function()
        local s, cat = settingsClient()
        local value, calls = false, {}
        local function receive(v) calls[#calls + 1] = v end
        s.CallWhenRegistered("CT_ProxyWait", receive, {})
        local proxy = s.RegisterProxySetting(cat, "CT_ProxyWait", "boolean", "Wait", false, function() return value end, function(v) value = v end)
        proxy:SetValue(true)
        proxy:SetValue(false)
        s.CallWhenRegistered("CT_ProxyWait", receive)
        T.same(calls, { proxy, false })
    end)
    test("settings gaps: " .. client .. " dropdown options change proxy values and respect mask offsets", function()
        local s, cat = settingsClient()
        local value, custom = 1
        local setting = s.RegisterProxySetting(cat, "CT_Mask", "number", "Mask", 1, function() return value end, function(v) value = v end)
        local function choices()
            return { { label = "One", text = "Radio", value = 1, controlType = s.ControlType.Radio },
                { label = "Bit", text = "Box", value = 3, enumValueOffset = 2, controlType = s.ControlType.Checkbox } }
        end
        local root = MenuUtil.CreateRootMenuDescription()
        local insert = s.CreateDropdownOptionInserter(setting, choices, { customOptionHandler = function(r) custom = r end })
        insert(setting, root)
        T.eq(custom, client == "forever" and root or nil)
        local radio, box = root.elements[1], root.elements[2]
        T.ok(radio:IsSelected() and not box:IsSelected())
        T.eq(MenuUtil.GetElementText(radio), "Radio")
        box.setSelected(box.data)
        T.eq(value, 3)
        T.ok(box:IsSelected() and not radio:IsSelected())
        radio.setSelected(radio.data)
        T.eq(value, 1)
    end)
    test("settings gaps: " .. client .. " dropdown retries lazy reads and installs menu and hover handlers", function()
        local s = settingsClient()
        local reads, inserted, scripts = 0, nil, {}
        local setting = { GetName = function() return "Name" end, GetValue = function() reads = reads + 1; if reads == 2 then return false end end }
        local drop = { SetDefaultText = function(d, t) d.label = t end, SetupMenu = function(d, menu) d.menu = menu end,
            SetTooltipFunc = function(d, fn) d.tip = fn end, SetDefaultTooltipAnchors = function(d) d.anchored = true end,
            SetScript = function(_, k, fn) scripts[k] = fn end }
        local root = { SetGridMode = function(r, mode) r.mode = mode end }
        local tip = function() end
        s.InitDropdown(drop, setting, function(current, r) if current == setting then inserted = r end end, tip)
        T.eq(reads, 2)
        T.eq(drop.label, CUSTOM)
        T.ok(drop.anchored and drop.tip == tip and scripts.OnEnter and scripts.OnLeave)
        drop:menu(root)
        T.eq(inserted, root)
        T.eq(root.mode, MenuConstants.VerticalGridDirection)
    end)
    test("settings gaps: " .. client .. " bindings and option tooltips read current state", function()
        local s, cat = settingsClient()
        local describe = s.WrapTooltipWithBinding("Action", "CT_TEST_ACTION")
        T.eq(describe(), "Action")
        SetBinding("F1", "CT_TEST_ACTION")
        T.ok(describe():find("F1", 1, true))
        local cfg = s.RegisterAddOnSetting(cat, "CT_Bound", "x", {}, "number", "Choice", 2)
        local lines = {}
        SettingsTooltip.AddLine = function(_, line) lines[#lines + 1] = line end
        local opts = { { label = "First", value = 1, disabled = "Unavailable" },
            { label = "Second", value = 2, recommend = true, tooltip = "Details", warning = "Caution" } }
        s.CreateOptionsInitTooltip(cfg, "Heading", describe, opts)()
        local text = table.concat(lines, "\n")
        for _, label in ipairs({ "Heading", "F1", "First", "Unavailable", "Second", "Details", "Caution", VIDEO_OPTIONS_RECOMMENDED }) do
            T.ok(text:find(label, 1, true), label)
        end
        if client == "forever" then
            local n = #lines
            s.CreateOptionsInitTooltip(cfg, "Hidden", nil, opts, { noTooltip = true })()
            T.eq(#lines, n)
        end
    end)
    test("settings gaps: " .. client .. " panel tracks category, group order and commit state", function()
        local s, cat = settingsClient()
        s.SetKeybindingsCategory(cat)
        T.eq(SettingsPanel.keybindingsCategory, cat)
        SettingsPanel.isCommitInProgress = true
        T.eq(s.IsCommitInProgress(), true)
        SettingsPanel.isCommitInProgress = false
        T.eq(s.IsCommitInProgress(), false)
        s.GetOrCreateSettingsGroup("CT_Group", 5)
        local group = SettingsPanel:GetOrCreateGroup("CT_Group")
        T.eq(group.order, 5)
        s.GetOrCreateSettingsGroup("CT_Group", 8)
        T.eq(SettingsPanel:GetOrCreateGroup("CT_Group"), group)
        T.eq(group.order, 8)
    end)
    test("settings gaps: " .. client .. " binding set selection saves and loads in client order", function()
        local s, cat = settingsClient()
        local order = {}
        H.stub(_G, "LoadBindings", function(v) order[#order + 1] = "L" .. v end)
        H.stub(_G, "SaveBindings", function(v) order[#order + 1] = "S" .. v end)
        s.SelectAccountBindings()
        s.SelectCharacterBindings()
        s.SafeLoadBindings(1)
        H.stub(C_Glue, "IsOnGlueScreen", function() return true end)
        s.SafeLoadBindings(2)
        T.same(order, { "L1", "S1", "S1", "L2", "S2", "L1" })
        local requested
        H.stub(_G, "StaticPopup_Show", function(which) requested = which end)
        local checkbox = CreateFrame("CheckButton")
        checkbox:SetChecked(false)
        T.eq(s.TryChangeBindingSet(checkbox), true)
        T.ok(checkbox:GetChecked())
        T.eq(requested, "CONFIRM_DELETING_CHARACTER_SPECIFIC_BINDINGS")
        local cfg = s.RegisterAddOnSetting(cat, "PROXY_CHARACTER_SPECIFIC_BINDINGS", "on", {}, "boolean", "Bindings", false)
        T.eq(s.TryChangeBindingSet(checkbox), false)
        T.eq(cfg:GetValue(), true)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    local function utilityClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("utility gaps: " .. client .. " callback containers isolate owners, release once and accept reuse", function()
        utilityClient()
        local a, b = EventUtil.CreateCallbackHandleContainer(), EventUtil.CreateCallbackHandleContainer()
        T.ok(a:IsEmpty() and b:IsEmpty())
        local x, y = { count = 0 }, { count = 0 }
        local function add(owner, amount) owner.count = owner.count + amount end
        a:RegisterCallback(EventRegistry, "CT.Test", add, x)
        b:RegisterCallback(EventRegistry, "CT.Test", add, y)
        local log = {}
        for i = 1, 2 do a:AddHandle({ Unregister = function() log[#log + 1] = i end }) end
        T.eq(a:IsEmpty(), false)
        EventRegistry:TriggerEvent("CT.Test", 3)
        a:Unregister()
        a:Unregister()
        T.ok(a:IsEmpty() and not b:IsEmpty())
        EventRegistry:TriggerEvent("CT.Test", 5)
        a:RegisterCallback(EventRegistry, "CT.Test", add, x)
        EventRegistry:TriggerEvent("CT.Test", 7)
        T.same(log, { 1, 2 })
        T.eq(x.count, 10)
        T.eq(y.count, 15)
    end)
    test("utility gaps: " .. client .. " settings handles detach from actual value changes", function()
        utilityClient()
        local category = Settings.RegisterVerticalLayoutCategory("Handles")
        local state, owner = { enabled = false }, {}
        local setting = Settings.RegisterAddOnSetting(category, "CT_Handles", "enabled", state, "boolean", "Enabled", false)
        local group = Settings.CreateCallbackHandleContainer()
        group:SetOnValueChangedCallback("CT_Handles", function(o, current, value)
            o.current, o.value = current, value
        end, owner)
        T.eq(group:IsEmpty(), false)
        setting:SetValue(true)
        group:Unregister()
        setting:SetValue(false)
        T.eq(owner.current, setting)
        T.eq(owner.value, true)
        T.eq(state.enabled, false)
        T.ok(group:IsEmpty())
    end)
    test("utility gaps: " .. client .. " Nydus links accept short headers and stop at first valid terminator", function()
        utilityClient()
        T.eq(LinkUtil.ExtractNydusLink("prefix |HurlIndex:24|h text |HurlIndex:26|h"), "urlIndex:24")
        T.eq(LinkUtil.ExtractNydusLink("|Hitem:123:0|h[name]|h"), "item:123:0")
        T.eq(LinkUtil.ExtractNydusLink("|H|h"), "")
        T.eq(LinkUtil.ExtractNydusLink("|Hbroken|t|h"), nil)
    end)
    if client == "forever" then
        test("utility gaps: Forever map points share 2D vectors and flatten 3D positions by value", function()
            utilityClient()
            local a = UiMapPoint.CreateFromCoordinates(12, .25, .75)
            T.eq(a.uiMapID, 12)
            T.eq(a.z, nil)
            T.same({ a.position:GetXY() }, { .25, .75 })
            local b = UiMapPoint.CreateFromVector2D(99, a.position, 0)
            T.ok(rawequal(b.position, a.position))
            T.eq(b.z, 0)
            local v = CreateVector3D(.1, .2, -5)
            local c = UiMapPoint.CreateFromVector3D(22, v)
            v.x, v.z = 0, 0
            T.same({ c.position:GetXY() }, { .1, .2 })
            T.eq(c.uiMapID, 22)
            T.eq(c.position.z, nil)
            T.eq(c.z, -5)
        end)
    end
end

for _, client in ipairs({ "era", "forever" }) do
    local function dumpClient()
        T.finally(H.snapshot())
        local source = H.uiSourceDir(client)
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = source })
        local lines, chat = {}, {}
        DEFAULT_CHAT_FRAME.AddMessage = function(_, msg) chat[#chat + 1] = msg end
        DevTools_AddMessageHandler(function(msg) lines[#lines + 1] = msg end)
        return lines, chat, st.installedFrom.DevTools_Dump, source
    end
    test("dump helper: " .. client .. " emits escaped, bounded values to chat and callbacks", function()
        local lines, chat, provider, source = dumpClient()
        DevTools_Dump(false)
        DevTools_Dump(nil)
        DevTools_Dump({})
        DevTools_Dump({ ["a key"] = "a|b" })
        DevTools_Dump(string.rep("a", 203))
        T.same(lines, { "false", "nil", "empty result", '|cff88ccff["a key"]|r="a||b"', '"' .. string.rep("a", 200) .. '"...+3' })
        T.same(chat, lines)
        T.eq(provider, source and "blizzard-ui" or "fake_blizzard.lua")
    end)
    test("dump helper: " .. client .. " context tracks references, restores paths and returns custom results", function()
        local lines, chat = dumpClient()
        local ctx = DevTools_CreateDumpContext("root")
        local paths = {}
        function ctx:Write(line) paths[#paths + 1] = self.key .. ":" .. line end
        function ctx:Result() return #paths, self.depth end
        local value = { sub = {} }
        value.sub[1] = value
        local count, depth = DevTools_RunDump(value, ctx)
        T.eq(count, 3)
        T.eq(depth, 0)
        T.eq(ctx.key, "root")
        T.eq(ctx:GetTableName(value.sub), "root.sub")
        T.same(paths, { "root.sub:|cff88ccffsub|r={", "root.sub[1]:|cff88ccff  [1]|r=|cffffcc00root|r", "root.sub:}" })
        T.eq(DevTools_RunDump({}, ctx), 3)
        T.eq(#lines + #chat, 0)
    end)
    test("dump helper: " .. client .. " stops at depth and entry limits without invoking functions", function()
        local lines = dumpClient()
        local values = {}
        for i = 1, 32 do values[i] = i end
        DevTools_Dump(values)
        T.eq(#lines, 31)
        T.eq(lines[31], "|cffff0000<skipped 2>|r")
        local deep = {}
        for i = 1, 10 do deep = { deep } end
        DevTools_Dump(deep)
        T.ok(lines[41]:find("<table (too deep)>", 1, true))
        local ran = false
        DevTools_Dump(function() ran = true end)
        T.eq(lines[#lines], "|cff88ff88<function>|r")
        T.eq(ran, false)
    end)
    test("dump helper: " .. client .. " opaque tables remain unread and unnamed", function()
        local lines = dumpClient()
        local hidden = { field = "unread" }
        H.stub(_G, "canaccesstable", function(t) return t ~= hidden end)
        local ctx = DevTools_CreateDumpContext()
        DevTools_RunDump(hidden, ctx)
        DevTools_RunDump({ child = hidden }, ctx)
        T.same(lines, { "|cff88ff88<secret table>|r", "|cff88ccffchild|r=|cff88ff88<secret table>|r" })
        T.eq(ctx:GetTableName(hidden), nil)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    local era = client == "era"
    local function bagClient()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        st.character.state().bags[1] = { size = 8, slots = {} }
        return st.character.state().bags
    end
    test("bag panel: " .. client .. " equipped bags use visible frame IDs and client-specific open results", function()
        bagClient()
        ToggleBag(2)
        T.eq(IsBagOpen(2) or false, false)
        ToggleBag(1)
        T.eq(IsBagOpen(1), era and 1 or true)
        local bag = era and ContainerFrame1 or ContainerFrame2
        T.eq(bag:GetID(), 1)
        T.eq(bag.size, 8)
        ToggleBag(0)
        T.eq(GetBackpackFrame(), era and ContainerFrame2 or ContainerFrame1)
        ToggleBag(0)
        T.eq(not not IsBagOpen(1), era)
        if era then ToggleBag(1) end
        if era then T.eq(IsBagOpen(1), nil) else T.eq(IsBagOpen(1), false) end
    end)
    test("bag panel: " .. client .. " partial opens, frame ownership and hidden UI", function()
        bagClient()
        UIParent:Hide()
        ToggleAllBags()
        T.eq(ContainerFrame1:IsShown(), false)
        UIParent:Show()
        OpenBag(1)
        OpenAllBags()
        T.eq(not not IsBagOpen(0), false)
        ToggleAllBags()
        T.eq(not not IsBagOpen(0), true)
        T.eq(not not IsBagOpen(1), true)
        ToggleAllBags()
        T.eq(not not IsBagOpen(1), false)
        T.eq(not not IsBagOpen(0), false)
        OpenAllBags(BankFrame)
        CloseAllBags(GameMenuFrame)
        T.eq(not not IsBagOpen(1), true)
        CloseAllBags(BankFrame)
        T.eq(not not IsBagOpen(1), false)
    end)
    test("bag panel: " .. client .. " option and game rule gates protect existing bag state", function()
        bagClient()
        if era then GameMenuFrame:Show()
        else H.stub(C_GameRules, "IsGameRuleActive", function(rule) return rule == Enum.GameRule.BagsUIDisabled end) end
        ToggleBag(1)
        T.eq(not not IsBagOpen(1), false)
    end)
    if era then
        test("bag panel: era bank bags join the second toggle and extended backpack resizes", function()
            local bags = bagClient()
            bags[5] = { size = 6, slots = {} }
            BankFrame:Show()
            ToggleAllBags()
            T.eq(IsBagOpen(5), nil)
            ToggleAllBags()
            T.eq(IsBagOpen(5), 3)
            ToggleAllBags()
            T.eq(IsBagOpen(5), nil)
            ContainerFrame_SetBackpackForceExtended(true)
            T.eq(GetBackpackFrame().size, C_Container.GetContainerNumSlots(0) + 4)
            ContainerFrame_SetBackpackForceExtended(false)
            T.eq(GetBackpackFrame().size, C_Container.GetContainerNumSlots(0))
        end)
    end
end

test("bag panel: forever combined bags exclude reagent storage", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    st.character.state().bags[5] = { size = 12, slots = {} }
    ContainerFrameSettingsManager:SetUsingCombinedBags(true)
    ToggleBag(1)
    T.eq(ContainerFrameCombinedBags:IsShown(), true)
    T.eq(AreAllStandardHeldBagsOpen(), true)
    T.eq(AreAllBagsOpen(), false)
    OpenBag(5)
    T.eq(ContainerFrame6:IsShown(), true)
    T.eq(AreAllBagsOpen(), true)
    T.eq(CloseBag(1), true)
    T.eq(IsBagOpen(0), false)
    T.eq(IsBagOpen(5), true)
    T.eq(CloseAllBags(), true)
    T.eq(CloseAllBags(), false)
end)

for _, client in ipairs({ "era", "forever" }) do
    local function chatClient()
        T.finally(H.snapshot())
        local source = H.uiSourceDir(client)
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = source })
        return st.installedFrom, source and "blizzard-ui" or "fake_blizzard.lua"
    end
    test("chat windows UI: " .. client .. " labels preserve frame identity and whisper privacy", function()
        local from, provider = chatClient()
        local f, tab = ChatFrame4, ChatFrame4Tab
        f.minFrame = CreateFrame("Button")
        GENERAL_CHAT_DOCK.isDirty = false
        FCF_SetWindowName(f, "Trade")
        T.eq(f.name, "Trade")
        T.eq(f:GetName(), "ChatFrame4")
        T.eq(GetChatWindowInfo(4), "Trade")
        T.eq(tab:GetText(), "Trade")
        T.eq(f.minFrame:GetText(), "Trade")
        T.eq(GENERAL_CHAT_DOCK.isDirty, true)
        FCF_SetWindowName(f, "", true)
        T.eq(tab:GetText(), CHAT_NAME_TEMPLATE:format(4))
        T.eq(GetChatWindowInfo(4), "Trade")
        for _, kind in ipairs({ "WHISPER", "BN_WHISPER" }) do
            f.chatType, f.chatTarget, tab.sizePadding = kind, "Guest", 5
            FCF_SetWindowName(f, "Guest")
            T.eq(GetChatWindowInfo(4), "Trade")
            T.eq(tab:GetText(), "Guest")
            if client == "forever" then
                T.eq(tab:GetWidth(), 90)
                T.eq(tab.textWidth, 65)
            end
            T.eq(tab.Text:GetWidth(), tab.textWidth)
        end
        for i, label in ipairs({ GENERAL, COMBAT_LOG, VOICE }) do
            SetChatWindowName(i, "Previous")
            FCF_SetWindowName(_G["ChatFrame" .. i], nil, true)
            T.eq(GetChatWindowInfo(i), label)
        end
        T.eq(from.FCF_SetWindowName, provider)
        T.eq(from.FCFDock_SetDirty, provider)
    end)
    test("chat windows UI: " .. client .. " font changes preserve file and flags and mirror only the default", function()
        local from, provider = chatClient()
        local gm, community = UIParent:CreateFontString(), UIParent:CreateFontString()
        GMChatFrame, CommunitiesFrame = gm, { Chat = { MessageFrame = community } }
        DEFAULT_CHAT_FRAME:SetFont("Main.ttf", 12, "OUTLINE")
        FCF_SetChatWindowFontSize(nil, DEFAULT_CHAT_FRAME, 17)
        for _, f in ipairs({ DEFAULT_CHAT_FRAME, gm, community }) do
            T.same({ f:GetFont() }, { "Main.ttf", 17, "OUTLINE" })
        end
        T.eq(select(2, GetChatWindowInfo(1)), 17)
        CURRENT_CHAT_FRAME_ID = 4
        ChatFrame4:SetFont("Other.ttf", 13, "")
        FCF_SetChatWindowFontSize({ value = 19 })
        T.same({ ChatFrame4:GetFont() }, { "Other.ttf", 19, "" })
        T.eq(select(2, GetChatWindowInfo(4)), 19)
        T.eq(select(2, community:GetFont()), 17)
        T.eq(select(2, gm:GetFont()), 17)
        T.eq(from.FCF_SetChatWindowFontSize, provider)
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("settings layout: " .. toc .. " categories retain controls and forward navigation", function()
        T.eq(ok(9, function(ctx)
            local c, layout = Settings.RegisterVerticalLayoutCategory("Controls")
            local sub, child = Settings.RegisterVerticalLayoutSubcategory(c, "Child")
            Settings.RegisterAddOnCategory(c)
            local flag = Settings.RegisterAddOnSetting(c, "CTFlag", "flag", {}, "boolean", "Flag", false)
            local num = Settings.RegisterAddOnSetting(sub, "CTCount", "n", {}, "number", "Count", 1)
            local check = Settings.CreateCheckbox(c, flag, "enable")
            local options = Settings.CreateSliderOptions(1, 5, 1)
            local slider = Settings.CreateSlider(sub, num, options, "adjust")
            local drop = Settings.CreateDropdown(sub, num, function() return {} end, "pick")
            assert(layout:GetInitializers()[1] == check and check:GetTooltip() == "enable")
            assert(check:GetSetting() == flag and check:GetFrameTemplate() == "SettingsCheckboxControlTemplate")
            assert(Settings.GetCategory(c:GetID()) == c and sub:GetParentCategory() == c)
            assert(child:GetInitializers()[2] == drop and slider:GetOptions() == options)
            assert(drop:GetFrameTemplate() == "SettingsDropdownControlTemplate" and drop:GetTooltip() == "pick")
            local n = select("#", Settings.OpenToCategory(sub:GetID(), "Count"))
            local state = ctx.state().settingsPanel
            return W.J(n, state.category == sub:GetID(), state.element, sub:IsExpanded(), #child:GetInitializers())
        end, toc), "returned [0|true|Count|true|2]")
    end)
    test("settings layout: " .. toc .. " predicates evaluate live and mirrored controls ignore search", function()
        T.eq(ok(9, function()
            local c, layout = Settings.RegisterVerticalLayoutCategory("Visibility")
            local s = Settings.RegisterAddOnSetting(c, "CTVisible", "visible", {}, "boolean", "Visible", false)
            local options = { checked = true }
            local p = Settings.CreateCheckboxWithOptions(c, s, options, "tip")
            local data = { name = "Dependent" }
            local i = Settings.CreatePanelInitializer("Panel", data)
            local show = false
            i:AddShownPredicate(function() return show end)
            i:SetParentInitializer(p, function() return s:GetValue() end)
            assert(not i:ShouldShow() and not i:EvaluateModifyPredicates() and not i:IsParentInitializerInLayout())
            Settings.RegisterAddOnCategory(c)
            Settings.OpenToCategory(c:GetID())
            s:SetValue(true)
            show = true
            layout:AddMirroredInitializer(i)
            assert(i:GetParentInitializer() == p and i:IsParentInitializerInLayout() and i:GetIndent() == 15)
            assert(i:GetData() == data and p:GetOptions() == options and i:IsSearchIgnoredInLayout(layout))
            return W.J(i:ShouldShow(), i:EvaluateModifyPredicates(), layout:IsEmpty())
        end, toc), "returned [true|true|false]")
    end)
    test("settings layout: " .. toc .. " custom layouts accept controls and category tutorials", function()
        T.eq(ok(9, function()
            local c = Settings.CreateCategory("Custom")
            local layout = CreateVerticalLayout()
            Settings.AssignLayoutToCategory(c, layout)
            Settings.RegisterCategory(c, "Game")
            local other = Settings.RegisterVerticalLayoutCategory("Extra")
            Settings.RegisterAddOnCategory(other)
            local callback = function() end
            Settings.AssignTutorialToCategory(c, "Learn", callback)
            assert(c:GetCategoryTutorialInfo().callback == callback)
            local s = Settings.RegisterAddOnSetting(c, "CTCustom", "color", {}, "string", "Color", "ff0000")
            local opts = {}
            local swatch = Settings.CreateColorSwatch(c, s, "choose", opts)
            local header = Settings.CreateElementInitializer("Header", { name = "Title" })
            Settings.RegisterInitializer(c, header)
            assert(swatch:GetOptions() == opts and swatch:GetTooltip() == "choose" and layout:GetInitializers()[2] == header)
            assert(c:GetCategorySet() == Settings.CategorySet.Game and other:GetCategorySet() == Settings.CategorySet.AddOns)
            return W.J(c:GetCategorySet(), other:GetCategorySet(), swatch:GetFrameTemplate(), swatch.isSettingElement)
        end, toc), toc == ERA and "returned [1|2|SettingsColorSwatchControlTemplate|nil]" or "returned [1|2|SettingsColorSwatchControlTemplate|true]")
    end)
    test("settings layout: " .. toc .. " canvas layouts keep separate frame anchors", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            local c, layout = Settings.RegisterCanvasLayoutCategory(f, "Main")
            local sub, other = Settings.RegisterCanvasLayoutSubcategory(c, CreateFrame("Frame"), "Other")
            layout:AddAnchorPoint("TOP", 3, -9)
            local a = layout:GetAnchorPoints()[1]
            return W.J(layout:GetFrame() == f, layout:IsVerticalLayout(), a.p, a.x, a.y, #other:GetAnchorPoints(), sub:GetParentCategory() == c)
        end, toc), "returned [true|false|TOP|3|-9|0|true]")
    end)
end

test("ui effects: Forever global cursor wrappers call InputUtil", function()
    T.eq(ok(9, function()
        local calls = 0
        local original = InputUtil.CursorUpdate
        InputUtil.CursorUpdate = function() calls = calls + 1 end
        local f = CreateFrame("Frame")
        GameTooltip:SetOwner(f, "ANCHOR_NONE")
        CursorOnUpdate(f)
        CursorUpdate(f)
        InputUtil.CursorUpdate = original
        return calls
    end, FOREVER), "returned [2]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("ui effects: " .. toc .. " inspect cursor follows ownership and modified click", function()
        T.eq(ok(9, function(ctx)
            local f, other = CreateFrame("Frame"), CreateFrame("Frame")
            GameTooltip:SetOwner(f, "ANCHOR_NONE")
            f.hasItem = true
            ctx.modifier("ctrl", true)
            CursorOnUpdate(f)
            local inspect = ctx.character().cursorShape
            CursorOnUpdate(other)
            local untouched = ctx.character().cursorShape
            ctx.modifier("ctrl", false)
            CursorOnUpdate(f)
            local cleared = ctx.character().cursorShape
            ShowInspectCursor()
            local explicit = ctx.character().cursorShape
            CursorUpdate(other)
            return W.J(inspect, untouched, cleared, explicit, ctx.character().cursorShape)
        end, toc), "returned [INSPECT_CURSOR|INSPECT_CURSOR|nil|INSPECT_CURSOR|nil]")
    end)
    test("ui effects: " .. toc .. " legacy emotes forward success, target, failure and cancellation", function()
        T.eq(ok(9, function(ctx)
            local sent = DoEmote("wave", "Guest", true)
            local r = ctx.state().chat.emote or {}
            local invalid = DoEmote("UNKNOWN_EMOTE")
            local cancelled = DoEmote(nil)
            local empty = ctx.state().chat.emote == nil
            DoEmote("WAVE")
            CancelEmote()
            return W.J(sent, r.token, r.target, r.suppressMoveError, invalid, cancelled, empty, ctx.state().chat.emote == nil)
        end, toc), "returned [true|WAVE|Guest|true|false|false|true|true]")
    end)
    test("ui effects: " .. toc .. " edit cursor waits for layout and scrolls in half pages", function()
        T.eq(ok(9, function()
            local frame = CreateFrame("ScrollFrame", nil, UIParent)
            local e = CreateFrame("EditBox", nil, frame)
            frame:SetScrollChild(e)
            ScrollingEdit_OnCursorChanged(e, 0, -78, 1, 10)
            ScrollingEdit_OnUpdate(e, 0)
            local pending = e.handleCursorChange
            frame:SetSize(120, 40)
            e:SetSize(120, 120)
            frame:UpdateScrollChildRect() -- as the next frame does
            ScrollingEdit_OnUpdate(e, 0)
            local down = frame:GetVerticalScroll()
            ScrollingEdit_OnCursorChanged(e, 0, -25, 1, 10)
            ScrollingEdit_OnUpdate(e, 0, frame)
            return W.J(pending, down, e.handleCursorChange, frame:GetVerticalScroll(), e.cursorOffset, e.cursorHeight)
        end, toc), "returned [true|60|false|20|-25|10]")
    end)
    test("ui effects: " .. toc .. " color settings use the client label", function()
        T.eq(ok(9, function() return Settings.GetColorblindSettingsLabel() end, toc),
            toc == ERA and "returned [Colorblind Mode]" or "returned [Colors]")
    end)
end

test("the runner knows level 9", function() T.ok(Runner.LEVEL >= 9) end)

test("panel helpers: confirmations route clicks, resize shown dialogs only and preserve inserted frames", function()
    local function f()
        local hits, inserted = {}, CreateFrame("Frame")
        local function ask(key)
            StaticPopup_ShowCustomGenericConfirmation({ text = "Sell %s?", text_arg1 = key, referenceKey = key, acceptText = "Sell", cancelText = "Keep",
                callback = function() hits[#hits + 1] = "yes" .. key end, cancelCallback = function() hits[#hits + 1] = "no" .. key end }, inserted)
        end
        ask("A"); ask("B")
        local _, a = StaticPopup_Visible("GENERIC_CONFIRMATION")
        local name, label, same = a:GetText(), a:GetButton1():GetText(), a.insertedFrame == inserted
        local visible = StaticPopup_IsCustomGenericConfirmationShown("B")
        StaticPopup1.Resize = function(_, which) hits[#hits + 1] = which end
        StaticPopup3.Resize = function() hits[#hits + 1] = "hidden" end
        StaticPopup_ResizeShownDialogs()
        a:GetButton1():Click()
        StaticPopup_EscapePressed()
        return name, label, same, visible, StaticPopup_IsCustomGenericConfirmationShown("A"), table.concat(hits, "/")
    end
    for _, c in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, c), "returned [Sell A?, Sell, true, true, false, GENERIC_CONFIRMATION/yesA/noB]")
    end
end)

test("panel helpers: whitespace, escape and special popup exclusivity", function()
    local function f()
        local reason
        StaticPopupDialogs.EDIT = { text = "Name", button1 = "OK", exclusive = true, hasEditBox = true,
            OnCancel = function(_, _, why) reason = why end }
        local d = StaticPopup_Show("EDIT")
        local edit = d:GetEditBox()
        edit:SetText("   "); StaticPopup_StandardNonEmptyTextHandler(edit)
        local blank = d:GetButton1():IsEnabled()
        edit:SetText(" A "); StaticPopup_StandardNonEmptyTextHandler(edit)
        local filled = d:GetButton1():IsEnabled()
        StaticPopupSpecial_Hide(d)
        local kept = d:IsShown()
        StaticPopup_StandardEditBoxOnEscapePressed(edit)
        local escaped = not d:IsShown() and reason == nil
        StaticPopup_Show("EDIT")
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        a.exclusive, b.exclusive = true, true
        a:Hide(); b:Hide()
        StaticPopupSpecial_Show(a); StaticPopupSpecial_Show(b)
        local opened = b:IsShown() and b.special and not a:IsShown()
        StaticPopupSpecial_Hide(b)
        return blank, filled, kept, escaped, reason, opened, b:IsShown(), b:GetFrameStrata()
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [false, true, true, true, override, true, false, DIALOG]") end
end)

test("panel helpers: Forever loaders honor failures, dispatch arguments and tutorial gates", function()
    T.eq(ok(9, function()
        local seen, allowed, stats = {}, false, nil
        local old, toggle = C_AddOns.LoadAddOn, AchievementFrame_ToggleAchievementFrame
        C_AddOns.LoadAddOn = function(name) seen[#seen + 1] = name; return allowed, "MISSING" end
        AchievementFrame_ToggleAchievementFrame = function(value) stats = value end
        ToggleAchievementFrame(false)
        local failed = stats == nil
        allowed = true
        ToggleAchievementFrame(true)
        local loaded = DebugTools_LoadUI() and PlayerSpellsFrame_LoadUI() and IslandsPartyPose_LoadUI() and WarfrontsPartyPose_LoadUI()
        local tut, manager = GetTutorialsEnabled, TutorialManager
        GetTutorialsEnabled = function() return true end
        TutorialManager = { CanBootstrapNPE = function() return false end }
        NPE_LoadUI()
        TutorialManager.CanBootstrapNPE = function() return true end
        NPE_LoadUI()
        GetTutorialsEnabled, TutorialManager = tut, manager
        C_AddOns.LoadAddOn, AchievementFrame_ToggleAchievementFrame = old, toggle
        return failed, stats, loaded, table.concat(seen, "/")
    end, FOREVER), "returned [true, true, true, Blizzard_AchievementUI/Blizzard_AchievementUI/Blizzard_DebugTools/Blizzard_PlayerSpells/Blizzard_IslandsPartyPoseUI/Blizzard_WarfrontsPartyPoseUI/Blizzard_NewPlayerExperience]")
end)

test("panel helpers: Forever toggles switch tabs, preserve blocked panels and honor disabled finder style", function()
    T.eq(ok(9, function()
        local old, journal, clock, book = C_AddOns.LoadAddOn, CollectionsJournal, StopwatchFrame, ProfessionsBookFrame
        C_AddOns.LoadAddOn = function() return true end
        CollectionsJournal, StopwatchFrame, ProfessionsBookFrame = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
        CollectionsJournal:Hide(); StopwatchFrame:Hide(); ProfessionsBookFrame:Hide()
        ToggleCollectionsJournal(1); ToggleCollectionsJournal(2)
        local shown = CollectionsJournal:IsShown() and CollectionsJournal.selectedTab == 2
        ToggleCollectionsJournal(2)
        Stopwatch_Toggle(); ToggleProfessionsBook()
        local closed, toggled = not CollectionsJournal:IsShown(), StopwatchFrame:IsShown() and ProfessionsBookFrame:IsShown()
        ToggleProfessionsBook(); Stopwatch_Toggle()
        local hidden = not StopwatchFrame:IsShown() and not ProfessionsBookFrame:IsShown()
        local get, toggle = C_LFGList.GetPremadeGroupFinderStyle, PVEFrame_ToggleFrame
        local arg = ""
        PVEFrame_ToggleFrame = function(panel, index) arg = arg .. panel .. index end
        C_LFGList.GetPremadeGroupFinderStyle = function() return Enum.PremadeGroupFinderStyle.Disabled end
        ToggleGroupFinderFrame("wrong", 0)
        C_LFGList.GetPremadeGroupFinderStyle = function() return Enum.PremadeGroupFinderStyle.Mainline end
        ToggleGroupFinderFrame("group", 3)
        C_LFGList.GetPremadeGroupFinderStyle, PVEFrame_ToggleFrame = get, toggle
        C_AddOns.LoadAddOn, CollectionsJournal, StopwatchFrame, ProfessionsBookFrame = old, journal, clock, book
        return shown, closed, toggled, hidden, arg
    end, FOREVER), "returned [true, true, true, true, group3]")
end)

test("panel helpers: Forever raid controls, help context, quick join and Legacy Challenges", function()
    T.eq(ok(9, function()
        local old, help, friends = CompactRaidFrameManager, HelpFrame, ToggleFriendsFrame
        local manager = CreateFrame("Frame")
        manager.displayFrame, manager.toggleButtonForward = CreateFrame("Frame"), CreateFrame("Frame")
        CompactRaidFrameManager = manager
        CompactRaidFrameManager_Toggle()
        local hidden = manager.collapsed and not manager.displayFrame:IsShown() and manager.toggleButtonForward:IsShown()
        CompactRaidFrameManager_Toggle()
        local shown = not manager.collapsed and manager.displayFrame:IsShown() and not manager.toggleButtonForward:IsShown()
        local context, tab
        HelpFrame = CreateFrame("Frame"); HelpFrame:Hide()
        HelpFrame.ShowFrame = function(self, _, value) context = value; self:Show() end
        ToggleHelpFrame("tickets"); ToggleHelpFrame()
        local closed = not HelpFrame:IsShown()
        ToggleFriendsFrame = function(index) tab = index end
        ToggleQuickJoinPanel()
        CompactRaidFrameManager, HelpFrame, ToggleFriendsFrame = old, help, friends
        local load, get, toggle, rules = AchievementFrame_LoadUI, C_MajorFactions.GetCurrentRenownLevel, ToggleLegacyChallenges, C_GameRules.IsGameRuleActive
        local level, opened, blocked = 0, 0, false
        AchievementFrame_LoadUI = function() return true end
        C_MajorFactions.GetCurrentRenownLevel = function() return level end
        C_GameRules.IsGameRuleActive = function() return blocked end
        ToggleLegacyChallenges = function() opened = opened + 1 end
        ToggleAchievementFrame(); level = 1; ToggleAchievementFrame(); blocked = true; ToggleAchievementFrame()
        AchievementFrame_LoadUI, C_MajorFactions.GetCurrentRenownLevel, ToggleLegacyChallenges, C_GameRules.IsGameRuleActive = load, get, toggle, rules
        return hidden, shown, context, closed, tab, opened
    end, FOREVER), "returned [true, true, tickets, true, 3, 1]")
end)

test("panel helpers: Forever opens weekly rewards only after a successful load", function()
    T.eq(ok(9, function(ctx)
        local load, show, oldFrame = C_AddOns.LoadAddOn, ShowUIPanel, WeeklyRewardsFrame
        local panel = CreateFrame("Frame")
        panel:Hide()
        local succeeds, opened, addon, forced = false, 0
        C_AddOns.LoadAddOn = function(name)
            addon = name
            if succeeds then WeeklyRewardsFrame = panel end
            return succeeds
        end
        ShowUIPanel = function(frame, force)
            if frame == panel then opened, forced = opened + 1, force end
        end
        WeeklyRewards_ShowUI()
        local failedDidNotOpen = opened == 0
        succeeds = true
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.WeeklyRewards } })
        C_AddOns.LoadAddOn, ShowUIPanel, WeeklyRewardsFrame = load, show, oldFrame
        return failedDidNotOpen, addon, opened, forced
    end, FOREVER), "returned [true, Blizzard_WeeklyRewards, 1, true]")
end)

test("panel helpers: class colors follow chat groups and level 8 keeps the empty popup helper", function()
    for _, c in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local old = ChatTypeGroup
            ChatTypeGroup = { GROUP = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" } }
            ToggleChatColorNamesByClassGroup(true, "GROUP")
            ToggleChatColorNamesByClassGroup(false, "PARTY")
            ChatTypeGroup = old
            local colors = ctx.character().player.chatColorByClass
            return colors.PARTY, colors.PARTY_LEADER
        end, c), "returned [false, true]")
        T.eq(ok(8, function() local f = CreateFrame("Frame"); f:Hide(); StaticPopupSpecial_Show(f); return f:IsShown() end, c), "returned [false]")
    end
end)

test("UI helpers: settings preserve callbacks, template, search tags and client-specific events", function()
    local function f()
        local clicked = false
        local function click() clicked = true end
        local function game() return "info" end
        local init = CreateSettingsButtonInitializer("Open", "Map", click, "Tip", true, 12, game, "MAP")
        local data = init:GetData()
        data.buttonClick()
        local other = CreateSettingsButtonInitializer("Hide", "Me", click, nil, false)
        local h = CreateSettingsListSectionHeaderInitializer("Title", "Help", 13)
        local missing = pcall(CreateSettingsButtonInitializer, "No Flag", "A", click)
        return init.frameTemplate, clicked, data.gameDataFunc(), data.newTagID, data.gameDataEvent, table.concat(init.searchTags, "/"),
            other.searchTags == nil, h.frameTemplate, h:GetData().newTagID, missing
    end
    T.eq(ok(9, f, ERA), "returned [SettingButtonControlTemplate, true, info, 12, nil, OPEN/MAP, true, SettingsListSectionHeaderTemplate, 13, false]")
    T.eq(ok(9, f, FOREVER), "returned [SettingButtonControlTemplate, true, info, 12, MAP, OPEN/MAP, true, SettingsListSectionHeaderTemplate, 13, false]")
end)

test("UI helpers: minimap label uses zone and PvP state and zoom controls honor bounds", function()
    local function f(ctx)
        ctx.character({ location = { zone = "West", minimapZone = "Bridge" } })
        ctx.state({ zonePvP = { type = "sanctuary" } })
        Minimap_Update()
        local text, r, g, b = MinimapZoneText:GetText(), MinimapZoneText:GetTextColor()
        local changes, payload = {}, 0
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("MINIMAP_UPDATE_ZOOM")
        listener:SetScript("OnEvent", function(_, _, ...)
            changes[#changes + 1] = Minimap:GetZoom()
            payload = payload + select("#", ...)
        end)
        Minimap:SetZoom(4)
        Minimap:SetZoom(4)
        Minimap_ZoomIn(); Minimap_ZoomIn()
        local high = Minimap:GetZoom()
        Minimap_ZoomOut()
        local moved = Minimap:GetZoom()
        Minimap:SetZoom(0); Minimap_ZoomOut()
        return text, r, g, b, high, moved, Minimap:GetZoom(), table.concat(changes, "/"), payload
    end
    for _, c in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, c), "returned [Bridge, 0.41176470588235, 0.8, 0.94117647058824, 5, 4, 0, 4/5/4/0, 0]")
    end
end)

test("external event URL: explicit minimap state drives native calls and Forever events", function()
    local function f(ctx)
        local api = C_ExternalEventURL
        local idle = not api.HasURL() and not api.IsNew() and (not api.CanShow or not api.CanShow())
        local changes, results = 0, {}
        if api.CanShow then
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("EXTERNAL_EVENT_URL_CHANGED")
            listener:RegisterEvent("EXTERNAL_EVENT_LAUNCH_URL_RESULT")
            listener:SetScript("OnEvent", function(_, event, result)
                if event == "EXTERNAL_EVENT_URL_CHANGED" then
                    changes = changes + 1
                else
                    results[#results + 1] = tostring(result)
                end
            end)
        end
        local function set(event)
            ctx.character({ location = { minimap = { externalEvent = event } } })
        end
        api.LaunchURL()
        set({ canShow = true, hasURL = true, isNew = true, launchResult = false })
        local shown = not api.CanShow or api.CanShow()
        local available, new = api.HasURL(), api.IsNew()
        local noReturn = select("#", api.LaunchURL()) == 0
        local requested = ctx.character().location.minimap.externalEvent.launchRequested
        set({ canShow = true, hasURL = true, isNew = true, launchResult = true })
        api.LaunchURL()
        set({ canShow = true, hasURL = true })
        api.LaunchURL()
        local seen = not api.IsNew()
        local valid = pcall(set, { hasURL = "yes" })
        ctx.character({ location = false })
        api.LaunchURL()
        return idle, shown, available, new, noReturn, requested, seen, valid, api.HasURL(), changes, table.concat(results, "/")
    end
    T.eq(ok(9, f, ERA), "returned [true, true, true, true, true, true, true, false, false, 0, ]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, true, true, false, false, 3, false/true]")
end)

test("UI helpers: inline links anchor, hide and distinguish currency clicks from item references", function()
    local function f()
        local owner = CreateFrame("Frame")
        local tip = GameTooltip
        owner.tooltipFrame, owner.hasIconHyperlinks = tip, true
        local font = owner:CreateFontString()
        InlineHyperlinkFrame_OnEnter(owner, "item:25", "Item", font, 4, 7, 11, 15)
        local p, rel, rp, x, y = tip:GetPoint()
        local owned = tip:IsOwned(owner)
        InlineHyperlinkFrame_OnLeave(owner)
        local old, click, ref = C_CurrencyInfo.GetCurrencyLink, HandleModifiedItemClick, SetItemRef
        local legacy, hits = GetCurrencyLink, {}
        C_CurrencyInfo.GetCurrencyLink = function(id) return "fixed" .. id end
        GetCurrencyLink = C_CurrencyInfo.GetCurrencyLink
        HandleModifiedItemClick = function(link) hits[#hits + 1] = link end
        SetItemRef = function(link, _, button) hits[#hits + 1] = link .. button end
        InlineHyperlinkFrame_OnClick(owner, "currency:91", "Coin", "RightButton")
        InlineHyperlinkFrame_OnClick(owner, "item:25", "Item", "LeftButton")
        C_CurrencyInfo.GetCurrencyLink, GetCurrencyLink, HandleModifiedItemClick, SetItemRef = old, legacy, click, ref
        return p, rel == font, rp, x, y, owned, tip:IsShown(), table.concat(hits, "/")
    end
    for _, c in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, c), "returned [BOTTOMLEFT, true, TOPLEFT, 15, 7, true, false, fixed91/item:25LeftButton]")
    end
end)

test("UI helpers: stopwatch advances once, pauses, counts down, and clears its update", function()
    T.eq(ok(9, function(ctx)
        StopwatchTicker:Show()
        Stopwatch_Clear(); Stopwatch_Play(); Stopwatch_Play()
        ctx.advance(2)
        local a = math.floor(StopwatchTicker.timer + .5)
        Stopwatch_Pause(); ctx.advance(1)
        local b = math.floor(StopwatchTicker.timer + .5)
        Stopwatch_StartCountdown(0, 0, 2); Stopwatch_Play()
        ctx.advance(1)
        local c = math.floor(StopwatchTicker.timer + .5)
        ctx.advance(2)
        return a, b, c, StopwatchTicker.timer, Stopwatch_IsPlaying(), StopwatchTicker.reverse, StopwatchTicker:GetScript("OnUpdate") == nil
    end, FOREVER), "returned [2, 2, 1, 0, false, false, true]")
end)

test("UI helpers: Era clock, alarm tooltip and visible micro buttons", function()
    T.eq(ok(9, function()
        SetCVar("timeMgrUseMilitaryTime", false)
        local a, b = GameTime_GetFormattedTime(0, 9, true), GameTime_GetFormattedTime(12, 5, true)
        SetCVar("timeMgrUseMilitaryTime", true)
        local c = GameTime_GetFormattedTime(18, 2, true)
        TimeManagerClockButton.alarmFiring = true
        SetCVar("timeMgrAlarmMessage", "Check Mail")
        TimeManagerClockButton_UpdateTooltip()
        local first = GameTooltipTextLeft1:GetText()
        GameMenuFrame:Show(); UpdateMicroButtons()
        local state = MainMenuMicroButton:GetButtonState()
        MainMenuMicroButton_SetNormal()
        return a == TIME_TWELVEHOURAM:format(12, 9), b == TIME_TWELVEHOURPM:format(12, 5), c == TIMEMANAGER_TICKER_24HOUR:format(18, 2),
            first, state, MainMenuMicroButton:GetButtonState()
    end, ERA), "returned [true, true, true, Check Mail, PUSHED, NORMAL]")
end)

test("UI helpers: Forever micro button suppression keeps the store and enabled menu", function()
    T.eq(ok(9, function()
        local old, stop, main, character = MICRO_BUTTONS_DISABLED, StoreMicroButton, MainMenuMicroButton, CharacterMicroButton
        local hits = {}
        StoreMicroButton = { UpdateMicroButton = function() hits[#hits + 1] = "shop" end }
        MainMenuMicroButton = { IsEnabled = function() return true end, UpdateMicroButton = function() hits[#hits + 1] = "menu" end }
        CharacterMicroButton = { UpdateMicroButton = function() hits[#hits + 1] = "char" end }
        MICRO_BUTTONS_DISABLED = true; UpdateMicroButtons()
        MICRO_BUTTONS_DISABLED, StoreMicroButton, MainMenuMicroButton, CharacterMicroButton = old, stop, main, character
        return table.concat(hits, "/")
    end, FOREVER), "returned [shop/menu]")
end)

test("UI state: autocomplete respects the owner, exact matches, custom callbacks and disabled input", function()
    local function f()
        local a, b = CreateFrame("EditBox"), CreateFrame("EditBox")
        local args
        AutoCompleteEditBox_SetAutoCompleteSource(a, function(text, max, pos, exact, extra)
            args = text .. max .. pos .. tostring(exact) .. extra
            return { { name = "Alex" } }
        end, "!")
        a:SetText("Al"); a:SetCursorPosition(2)
        a.command, a.addSpaceToAutoComplete = "/w", true
        AutoCompleteEditBox_OnTextChanged(a, true)
        local before = args
        local wrong, right = AutoCompleteEditBox_OnEnterPressed(b), AutoCompleteEditBox_OnEnterPressed(a)
        local text = a:GetText()
        a:SetText("Alex"); AutoCompleteEditBox_OnTextChanged(a, true)
        local exact = AutoCompleteEditBox_OnEnterPressed(a)
        a:SetText("Al"); a:SetCursorPosition(2)
        AutoCompleteEditBox_SetCustomAutoCompleteFunction(a, function() return true end)
        AutoCompleteEditBox_OnTextChanged(a, true)
        AutoCompleteEditBox_OnEnterPressed(a)
        a.disallowAutoComplete = true
        AutoCompleteEditBox_OnTextChanged(a, true)
        return before, wrong, right, text, exact, a:GetText(), AutoCompleteBox:IsShown()
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [Al62true!, false, true, /w Alex , false, Al, false]") end
end)

test("UI state: addon list keeps early children, categories and orphaned search matches", function()
    local function f()
        local old, api = AddonList, C_AddOns
        local rows = { { "Extra", "Child", "Base" }, { "Base", "Base", "Base", "Tools" }, { "Solo", "Solo" } }
        C_AddOns = { GetNumAddOns = function() return #rows end, GetAddOnName = function(i) return rows[i][1] end,
            GetAddOnTitle = function(i) return rows[i][2] end, GetAddOnSecurity = function() return "INSECURE" end,
            GetAddOnMetadata = function(i, field) return rows[i][field == "Group" and 3 or 4] end }
        local filter, provider = ""
        AddonList = { SearchBox = { GetText = function() return filter end }, ScrollBox = { SetDataProvider = function(_, p) provider = p end },
            OkayButton = CreateFrame("Button") }
        AddonList_Update()
        local root = provider:GetChildrenNodes()
        local group = root[1]:GetNodes()[1]
        local category, first, second = root[1]:GetData().category, group:GetData().addonIndex, group:GetNodes()[1]:GetData().addonIndex
        filter = "CHILD"; AddonList_Update()
        AddonList, C_AddOns = old, api
        return category, first, second, provider:GetSize(false), provider:Find(1, false):GetData().addonIndex
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [Tools, 2, 1, 1, 1]") end
end)

test("UI state: support tickets distinguish a pending survey, a response and a closed case", function()
    local function f()
        local frame = CreateFrame("Frame")
        TicketStatusFrame_OnEvent(frame, "UPDATE_WEB_TICKET", true, 1, LE_TICKET_STATUS_SURVEY, 9)
        local survey = frame:IsShown() and frame.haveWebSurvey and frame.caseIndex == 9
        TicketStatusFrame_OnEvent(frame, "UPDATE_WEB_TICKET", true, 1, LE_TICKET_STATUS_RESPONSE, 7)
        local response = frame.haveResponse and not frame.haveWebSurvey and frame.caseIndex == 7
        TicketStatusFrame_OnEvent(frame, "UPDATE_WEB_TICKET", false)
        return survey, response, frame.hasWebTicket, frame:IsShown()
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [true, true, false, false]") end
end)

test("UI state: Era trade selection follows visible rows and available reagents", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Craft", rank = 12, max = 75, recipes = {
            { header = true, name = "Misc", expanded = false }, { name = "Boots", reagents = { { id = 25, count = 2 } } } } } })
        local old, nameText, create = TradeSkillFrame, TradeSkillSkillName, TradeSkillCreateButton
        TradeSkillFrame, TradeSkillSkillName, TradeSkillCreateButton = CreateFrame("Frame"), UIParent:CreateFontString(nil, nil, "GameFontNormal"), CreateFrame("Button")
        TradeSkillFrame_SetSelection(1)
        local rows = GetNumTradeSkills()
        TradeSkillFrame_SetSelection(2)
        local name, empty = TradeSkillSkillName:GetText(), TradeSkillCreateButton:IsEnabled()
        ctx.character({ bags = { [0] = { slots = { { id = 25, count = 2 } } } } })
        TradeSkillFrame_SetSelection(2)
        local enabled, selected = TradeSkillCreateButton:IsEnabled(), TradeSkillFrame.selectedSkill
        TradeSkillFrame, TradeSkillSkillName, TradeSkillCreateButton = old, nameText, create
        return rows, name, empty, enabled, GetTradeSkillSelectionIndex(), selected
    end, ERA), "returned [2, Boots, false, true, 2, 2]")
end)

test("UI state: narration waits for playback completion and skips disabled chat", function()
    local function f(ctx)
        ctx.state({ voice = { voices = { { voiceID = 17 } }, rate = 2, volume = 72, chatTypes = { SAY = true } } })
        local frame = CreateFrame("Frame")
        SetCVar("textToSpeech", false)
        TextToSpeechFrame_MessageEventHandler(frame, "CHAT_MSG_SAY", "Skip", "Other")
        SetCVar("textToSpeech", true)
        TextToSpeechFrame_MessageEventHandler(frame, "CHAT_MSG_SAY", "First", "Other")
        TextToSpeech_Speak("Second", { voiceID = 17 })
        local count = #ctx.state().voice.requests
        TextToSpeechFrame_OnEvent(frame, "VOICE_CHAT_TTS_PLAYBACK_FINISHED")
        local sent = ctx.state().voice.requests
        return count, #sent, sent[1].text, sent[2].text, sent[2].voiceID, sent[2].rate, sent[2].volume
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [1, 2, First, Second, 17, 2, 72]") end
end)

test("UI state: Forever pet tooltip follows active opponents and switches XP and speed indicators", function()
    T.eq(ok(9, function(ctx)
        local owner = Enum.BattlePetOwner
        ctx.state({ petBattle = { [owner.Ally] = { active = 1, { name = "A", speed = 12, power = 20, level = 10 } },
            [owner.Enemy] = { active = 2, { speed = 50 }, { name = "B", speed = 10, level = 25, power = 30 } } } })
        local tip, anchor = CreateFrame("Frame"), CreateFrame("Frame")
        tip.SpeedAdvantage, tip.XPBar, tip.AttackAmount = CreateFrame("Frame"), CreateFrame("Frame"), tip:CreateFontString(nil, nil, "GameFontNormal")
        PetBattleUnitTooltip_Attach(tip, "TOP", anchor, "BOTTOM", 2, 3)
        PetBattleUnitTooltip_UpdateForUnit(tip, owner.Ally, 1)
        local faster, hp = tip.SpeedAdvantage:IsShown() and tip.XPBar:IsShown(), tip.AttackAmount:GetText()
        PetBattleUnitTooltip_UpdateForUnit(tip, owner.Enemy, 2)
        return tip:GetParent() == anchor, tip:GetFrameStrata(), faster, hp, tip.SpeedAdvantage:IsShown(), tip.XPBar:IsShown(), tip.petIndex
    end, FOREVER), "returned [true, TOOLTIP, true, 20, false, false, 2]")
end)

test("UI state: Forever landing page guards duplicate opens, friends refresh and Discord controls clear", function()
    T.eq(ok(9, function(ctx)
        local old, mission = GarrisonLandingPage, GarrisonMissionFrame
        local page = CreateFrame("Frame")
        page:Hide()
        local n = 0
        page.FollowerList = { Initialize = function() n = n + 1 end }
        GarrisonLandingPage, GarrisonMissionFrame = page, {}
        local kind = Enum.GarrisonType.Type_7_0_Garrison
        ctx.state({ garrison = { landingPageType = kind } })
        ShowGarrisonLandingPage(0); ShowGarrisonLandingPage(); ShowGarrisonLandingPage(kind)
        GarrisonLandingPage, GarrisonMissionFrame = old, mission
        ctx.character({ social = { friends = { { name = "Guest", connected = false } } } })
        local btn = CreateFrame("Button")
        btn.name, btn.info = btn:CreateFontString(nil, nil, "GameFontNormal"), btn:CreateFontString(nil, nil, "GameFontNormal")
        FriendsFrame_UpdateFriendButton(btn, { id = 1, buttonType = FRIENDS_BUTTON_TYPE_WOW })
        local guild = CreateFrame("Frame")
        guild.channelButton = CreateFrame("Button")
        guild.channelButton:Show()
        GuildControlUI_Discord_Update(guild)
        return n, page:IsShown(), page.garrTypeID == kind, btn.name:GetText(), guild.channelButton:IsShown(), ShouldRestedXpBarDisplayWhenOverflowing()
    end, FOREVER), "returned [1, true, true, Guest, false, true]")
end)

-- #385: typed defaults
test("level 9: a documented count answers 0, level 8 answers nothing", function()
    local function f() return C_Container.GetContainerNumSlots(1) end
    T.eq(ok(9, f), "returned [0]")
    T.eq(ok(8, f), "returned []")
end)

test("level 9: an idle character has a 20-slot backpack (measured, gap I1) and no skill lines (#396)", function()
    T.eq(ok(9, function() return C_Container.GetContainerNumSlots(0), GetNumSkillLines and GetNumSkillLines() end), "returned [20, 0]")
end)

test("level 9: a typed default is in the answered-nothing report, marked defaulted", function()
    -- (the backpack count is modeled now, feat/l9-charstate: it answers from the character state, so another typed default stands in)
    local _, r = ok(9, function() return GetBattlefieldMapIconScale() end, ERA)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "GetBattlefieldMapIconScale" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

-- ScrollingMessageFrame's FontableFrameMixin methods (#393 follow-up)
test("level 9: a ScrollingMessageFrame keeps a font, level 8 has no SetFont", function()
    local function f()
        local m = CreateFrame("ScrollingMessageFrame")
        if not m.SetFont then return "none" end
        m:SetFont("Fonts\\ARIALN.TTF", 14, "")
        local _, size = m:GetFont()
        return size
    end
    T.eq(ok(9, f), "returned [14]")
    T.eq(ok(8, f), "returned [none]")
end)

-- ==== core fixes: #387 #388 #389 #390 ====

-- #387 (a crash fix: no gate)
test("IsVisible with a function as parent ends the walk and does not raise", function()
    local function f()
        local fr = CreateFrame("Frame")
        fr:SetParent(function() end)
        return fr:IsVisible()
    end
    T.eq(ok(9, f), "returned [true]")
    T.eq(ok(8, f), "returned [true]")
end)

-- #388: the game runs a timer made in a frame no earlier than the next frame (measured: CTProbe v14 measure.timers, Era 1.15.9 and Forever 1.60.1; gap W3)
test("standalone timer callbacks preserve the caller's taint after errors", function()
    local st = { level9 = true, frames = {}, taintedExec = false }
    local keep = _G.C_Timer
    T.finally(function() _G.C_Timer = keep end)
    H.clock(st, { frameStep = H.FRAME_STEP })
    C_Timer.After(0, function() st.taintedExec = true; error("timer failed") end)
    local ran, err = st.advance(H.FRAME_STEP)
    T.eq(ran, 1)
    T.ok(tostring(err):find("timer failed", 1, true))
    T.eq(st.taintedExec, false)
end)

test("level 9: H.clock keeps a timer made in a callback for the next frame", function()
    for _, l9 in ipairs({ true, false }) do
        local st = { level9 = l9, frames = {} }
        local keep = _G.C_Timer
        H.clock(st, { frameStep = H.FRAME_STEP })
        local log = {}
        C_Timer.After(0, function() log[#log + 1] = "a:" .. st.now; C_Timer.After(0, function() log[#log + 1] = "b:" .. st.now end) end)
        C_Timer.After(0, function() log[#log + 1] = "c" end)
        st.advance(0)
        local firstWait = table.concat(log, ",")
        st.advance(H.FRAME_STEP)
        _G.C_Timer = keep
        if l9 then
            T.eq(firstWait, "a:1,c", "level 9: b waits for the next frame")
            T.eq(table.concat(log, ","), "a:1,c,b:1")
        else
            T.eq(firstWait, "a:1,c,b:1", "level 8: b runs in the same frame")
        end
    end
end)

test("level 9: a timer that keeps making 0-second timers polls once a frame and the wait ends", function()
    local st = { level9 = true, frames = {} }
    local keep = _G.C_Timer
    H.clock(st, { frameStep = H.FRAME_STEP })
    local n = 0
    local function poll() n = n + 1; if n < 5 then C_Timer.After(0, poll) end end
    C_Timer.After(0, poll)
    local ran = st.advance(1)
    _G.C_Timer = keep
    T.eq(n, 5); T.eq(ran, 5)
end)

-- #389 (fixes: no gate; levels 8 and 9 alike)
test("string.format and format take positional arguments in the game's order", function()
    local function f()
        return string.format("%2$s of %1$d", 3, "x"), ("%1$s %1$s"):format("r"), format("%2$s%%%1$s", "a", "b"),
            string.format("%d-%s", 1, "p"), select("#", pcall(string.format, "%3$s", 1, 2))
    end
    T.eq(ok(9, f), "returned [x of 3, r r, b%a, 1-p, 2]")
    T.raises(function() H.gameFormat("%3$s", 1, 2) end, "bad argument #4 to '?' (string expected, got no value)")
end)
-- gap H6, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): an unknown event raises the text with the function name twice (once for RegisterUnitEvent),
-- UnregisterEvent raises for it too, a lower-case name registers, no name raises the usage text.
test("RegisterEvent, RegisterUnitEvent and UnregisterEvent raise the game's text for an unknown event", function()
    local f = function()
        local fr = CreateFrame("Frame")
        local function e(fn, ...) local ok, err = pcall(fn, fr, ...); return ok and "ok" or err end
        fr:RegisterEvent("player_login")
        return e(fr.RegisterEvent, "NOT_AN_EVENT"), e(fr.RegisterUnitEvent, "NOT_AN_EVENT", "player"), e(fr.UnregisterEvent, "NOT_AN_EVENT"),
            e(fr.RegisterEvent, nil), e(fr.RegisterEvent, 5), fr:IsEventRegistered("PLAYER_LOGIN"), fr:IsEventRegistered("player_login"), fr:IsEventRegistered("NOT_AN_EVENT")
    end
    T.eq(ok(9, f), "returned [Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event \"NOT_AN_EVENT\", "
        .. "Frame:RegisterUnitEvent(): Attempt to register unknown event \"NOT_AN_EVENT\", "
        .. "Frame:UnregisterEvent(): Frame:UnregisterEvent(): Attempt to unregister unknown event \"NOT_AN_EVENT\", "
        .. "bad argument #2 to '?' (Usage: local registered = self:RegisterEvent(eventName)), "
        .. "Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event \"5\", true, true, false, nil]")
end)
-- gap M5: the game's bit library answers unsigned 32-bit numbers and has no bit.tohex (Era 1.15.9.71313 and Forever 1.60.1.71309).
test("the bit library keeps the dividend sign for bit.mod", function()
    for _, client in ipairs({ERA, FOREVER}) do
        T.eq(ok(9, function()
            return bit.mod(7, 3), bit.mod(-7, 3), bit.mod(7, -3), bit.mod(-7, -3), bit.mod(6, 3)
        end, client), "returned [1, -1, 1, -1, 0]")
    end
end)
test("the bit library answers unsigned numbers and has no tohex, as the game's does", function()
    local f = function() return bit.bnot(0), bit.lshift(1, 31), bit.bxor(-1, 1), bit.band(0xFFFFFFFF, 0x1F), bit.band(2 ^ 32 + 1, 3), tostring(bit.tohex) end
    T.eq(ok(9, f), "returned [4294967295, 2147483648, 4294967294, 31, 1, nil]")
end)
-- gap M6: string.format as CTProbe measured it (Era 1.15.9.71313, Forever 1.60.1.71309): %s is strict, a number spec reads 0 for a missing or
-- non-numeric argument, a numbered spec counts as a spec, "%0$s" is text, an unknown or unfinished spec raises.
test("string.format reads strings strictly and numbers leniently, as the game does", function()
    local function f()
        local function e(...) local ok, err = pcall(string.format, ...); return ok and "ok" or err end
        return string.format("%1$s %s", "a", "b"), string.format("%0$s", "a"), string.format("%d|%d", "x"), string.format("%5.1f", "2.55"),
            e("%s", nil), e("%s", true), e("%s", {}), e("%s %s", "a"), e("%2$s", "a"), e("%y", 1), e("%"), e("%*d", 5, 1), e("%d", 2 ^ 31), string.format("%s", 12)
    end
    T.eq(ok(9, f), "returned [a b, %0$s, 0|0,   2.5, bad argument #2 to '?' (string expected, got nil), bad argument #2 to '?' (string expected, got boolean), "
        .. "bad argument #2 to '?' (string expected, got table), bad argument #3 to '?' (string expected, got no value), "
        .. "bad argument #3 to '?' (string expected, got no value), invalid option in `format', invalid option in `format', invalid option in `format', "
        .. "integer overflow attempting to store 2147483648, 12]")
end)
test("level 8: string.format keeps the host's own rule, so a positional format raises as on main (review-core)", function()
    local function f()
        local ok1 = pcall(string.format, "%2$s of %1$d", 3, "x")
        local ok2 = pcall(format, "%1$s", "a")
        return ok1, ok2, string.format("%d-%s", 1, "p"), rawequal(string.format, format)
    end
    T.eq(ok(8, f), "returned [false, false, 1-p, true]")
    T.eq(ok(9, f), "returned [true, true, 1-p, true]")
end)

test("debugstack gives the game's Interface/AddOns/<Folder>/<file> path for the addon's file", function()
    local f = function() return L9StackLine, L9StackFormat end
    local d = ok(9, f, FX .. "L9Stack/L9Stack_Vanilla.toc")
    T.ok(d:find("[Interface/AddOns/L9Stack/Stack.lua]:1:", 1, true), d)
    T.ok(d:find("b a", 1, true), d)
end)

-- gap M9: the text CTProbe v14 measured (Era 1.15.9 and Forever 1.60.1): the main chunk reads "in main chunk", a function with no name
-- reads <file:line>, and a read of one line then none (debugstack(1, 1, 0)) ends in "..." with no newline after it.
test("debugstack reads in main chunk for the chunk and ends a cut text without a newline", function()
    local chunk = loadstring("local f = ...; local s = f(1, 5, 5); return s", "@/x/AddOns/L9Stack/chunk.lua")
    H.addonRoots["/x/AddOns/L9Stack"] = "L9Stack"
    T.finally(function() H.addonRoots["/x/AddOns/L9Stack"] = nil end)
    local text = chunk(H.debugstack)
    T.ok(text:find("[Interface/AddOns/L9Stack/chunk.lua]:1: in main chunk\n", 1, true), text)
    local one = (function() return H.debugstack(1, 1, 0) end)()
    T.ok(one:sub(-4) == "\n..." or one:sub(-3) == "...", one)
    T.ok(not one:find("%.%.%.\n"), one)
end)
test("level 8: debugstack keeps the traceback text of main, with no [Interface/AddOns/...] line (review-core)", function()
    local f = function() return debugstack(1, 6, 0) end
    local d9, d8 = ok(9, f), ok(8, f)
    T.ok(d9:find("%[[^%]]*%]:%d+: in function"), d9)
    T.ok(d8:find("in function", 1, true), d8)
    T.ok(not d8:find("[Interface/AddOns", 1, true) and not d8:find("%[[^%]]*%]:%d+: in function"), d8)
end)

test("debugstack cuts to count1 first lines, a ... line, and count2 last lines", function()
    local function deep(n) if n == 0 then return H.debugstack(1, 2, 1) end return (deep(n - 1)) end
    local lines = {}
    for l in deep(6):gmatch("[^\n]+") do lines[#lines + 1] = l end
    T.eq(#lines, 4); T.eq(lines[3], "...")
end)

-- #390
test("level 9: a virtual Font in addon XML is a named font object that inherits, level 8 makes none", function()
    local f = function() return type(L9BaseFont), type(L9ChildFont), L9BaseFont ~= nil and L9BaseFont.GetFont ~= nil end
    T.eq(ok(9, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [table, table, true]")
    T.eq(ok(8, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [nil, nil, false]")
end)

-- gap W5: measured (CTProbe v14 measure.chatFrame, Era 1.15.9 and Forever 1.60.1): ChatFrame1 is a plain Frame with AddMessage, SetFont and SetFontObject.
test("level 9: ChatFrame1 is a Frame with AddMessage, SetFont and SetFontObject on both clients", function()
    local f = function() return ChatFrame1:GetObjectType(), type(ChatFrame1.AddMessage), type(ChatFrame1.SetFont), type(ChatFrame1.SetFontObject) end
    T.eq(ok(9, f, ERA), "returned [Frame, function, function, function]")
    T.eq(ok(9, f, FOREVER), "returned [Frame, function, function, function]")
end)

-- gap W2: a virtual <Font> global reads as measured (CTProbe v14 measure.virtualFont, Era 1.15.9 and Forever 1.60.1): a table whose
-- GetFont() is Fonts\\FRIZQT__.TTF, 12, "" and whose GetObjectType() is "Font".
test("level 9: a virtual Font global reports the measured type, font and object type", function()
    local f = function() local p, h, fl = L9BaseFont:GetFont(); return type(L9BaseFont), p, h, fl, L9BaseFont:GetObjectType() end
    T.eq(ok(9, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [table, Fonts\\FRIZQT__.TTF, 12, , Font]")
end)

-- ===== #391: census child keys are frames, more templates, a warning for an unknown template (branch feat/l9-templates) =====

test("#391 level 9: a key the census lists and a key below it are frames, level 8 answers a function below", function()
    local function f() return type(SettingsPanel.Container), type(SettingsPanel.Container.SettingsList) end
    T.eq(ok(9, f, FOREVER), "returned [table, table]")
    T.eq(ok(8, f, FOREVER), "returned [table, function]")
    T.eq(ok(9, function() return type(SettingsPanel.Container.SettingsList.ScrollBox.ScrollTarget) end, FOREVER), "returned [table]")
end)

test("#391 level 9: a child frame is still callable and a method name stays a method", function()
    T.eq(ok(9, function()
        local c = SettingsPanel.Container
        c.SettingsList:SetShown(true)
        return type(c.Layout), type(c.SetPoint), type(c:MarkDirty()), type(c.SettingsList.Header)
    end, FOREVER), "returned [table, function, table, table]")
end)

test("#391 level 9: a key is the frame Blizzard names by its parent, with the measured kind", function()
    local detail = ok(9, function()
        local k = BankPanel.MoneyDisplay
        return k:GetObjectType(), rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame)
    end, FOREVER)
    T.ok(detail:find("true]", 1, true), detail)
    T.eq(ok(8, function() return rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame) end, FOREVER), "returned [false]")
end)

test("#391 level 9: ChatConfigCheckButtonTemplate makes its Text, SecureHandlerStateTemplate its scripts; level 8 makes neither", function()
    local function f()
        local b = CreateFrame("CheckButton", "CTL9Check", UIParent, "ChatConfigCheckButtonTemplate")
        local s = CreateFrame("Frame", "CTL9State", UIParent, "SecureHandlerStateTemplate")
        return type(_G.CTL9CheckText), type(s:GetScript("OnAttributeChanged")), b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [table, function, CheckButton]")
    T.eq(ok(8, f), "returned [nil, nil, CheckButton]")
    T.eq(ok(9, f, FOREVER), "returned [table, function, CheckButton]")
end)

test("#391: a template nothing knows is one warning per name, at level 8 and 9; a known template gives none", function()
    local function f()
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "BackdropTemplate, CTOtherMissing")
        CreateFrame("CheckButton", nil, UIParent, "ChatConfigCheckButtonTemplate")
    end
    for _, level in ipairs({ 8, 9 }) do
        local _, r = ok(level, f)
        local n, text = 0, ""
        for _, w in ipairs(r.warnings) do if w:find("template", 1, true) then n = n + 1; text = text .. w .. "\n" end end
        if level == 8 then T.eq(n, 0, "level 8 keeps main's report: no unknown-template warning"); goto continue end
        T.eq(n, 2, text)
        T.ok(text:find("CTNoSuchTemplate", 1, true) and text:find("CTOtherMissing", 1, true) and not text:find("ChatConfig", 1, true), text)
        ::continue::
    end
    local _, r7 = ok(7, function() CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate") end)
    for _, w in ipairs(r7.warnings) do T.ok(not w:find("CTNoSuchTemplate", 1, true), w) end
end)

test("#391: templates.json keeps its level 8 set: a new entry carries since 9", function()
    local s = H.clientSurface("era")
    T.ok(s.templates8.ChatConfigCheckButtonTemplate.since == 9)
    local old = 0
    for _, d in pairs(s.templates8) do if not d.since then old = old + 1 end end
    T.eq(old, 521)
end)

test("global callback delivery: callback changes apply without skipping other listeners", function()
    local result = ok(9, function(ctx)
        local calls = ""
        local function later() calls = calls .. "L" end
        local function removed() calls = calls .. "X" end
        local function first(owner, slot)
            assert(owner == nil)
            calls = calls .. slot
            UnregisterEventCallback("BAG_UPDATE", first)
            UnregisterEventCallback("BAG_UPDATE", removed)
            RegisterEventCallback("BAG_UPDATE", later)
        end
        local cancelled = C_FunctionContainers.CreateCallback(removed)
        RegisterEventCallback("BAG_UPDATE", first)
        RegisterEventCallback("BAG_UPDATE", removed)
        RegisterEventCallback("BAG_UPDATE", cancelled)
        cancelled:Cancel()
        RegisterEventCallback("BAG_UPDATE", function() calls = calls .. "A" end)
        ctx.fire("BAG_UPDATE", 1)
        ctx.fire("BAG_UPDATE", 2)
        return calls
    end)
    T.eq(result, "returned [1AAL]")
end)

test("frame callback delivery: UnregisterEvent clears the callback for that event", function()
    local function run(ctx)
        local frame, total = CreateFrame("Frame"), 0
        local registered = frame:RegisterEventCallback("BAG_UPDATE", function(self, slot, ...)
            assert(self == frame and select("#", ...) == 0)
            total = total + slot
        end)
        ctx.fire("BAG_UPDATE", 1)
        frame:UnregisterEvent("BAG_UPDATE")
        ctx.fire("BAG_UPDATE", 2)
        frame:RegisterEvent("BAG_UPDATE")
        ctx.fire("BAG_UPDATE", 4)
        return registered, total
    end
    for _, client in ipairs({ERA, FOREVER}) do T.eq(ok(9, run, client), "returned [true, 1]") end
end)

test("frame callback delivery: unit filters accept either unit until UnregisterAllEvents", function()
    local function run(ctx)
        local frame, trace = CreateFrame("Frame"), ""
        local registered = frame:RegisterUnitEventCallback("UNIT_POWER_UPDATE", function(self, unit, power, ...)
            assert(self == frame and power == "MANA" and select("#", ...) == 0)
            trace = trace .. unit
        end, "player", "target")
        ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
        ctx.fire("UNIT_POWER_UPDATE", "pet", "MANA")
        ctx.fire("UNIT_POWER_UPDATE", "target", "MANA")
        frame:UnregisterAllEvents()
        ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
        frame:RegisterEvent("UNIT_POWER_UPDATE")
        ctx.fire("UNIT_POWER_UPDATE", "target", "MANA")
        return registered, trace
    end
    for _, client in ipairs({ERA, FOREVER}) do T.eq(ok(9, run, client), "returned [true, playertarget]") end
end)

both("level 9: chat window updates expose the new settings without payloads", function(ctx)
    local seen, frame = {}, CreateFrame("Frame")
    frame:RegisterEvent("UPDATE_CHAT_WINDOWS")
    frame:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
    frame:SetScript("OnEvent", function(_, event, ...)
        local name, size, _, _, _, _, _, _, docked = GetChatWindowInfo(4)
        seen[#seen + 1] = { event, select("#", ...), name, size, docked, GetChatWindowMessages(4) }
    end)
    SetChatWindowName(4, "Guild")
    SetChatWindowShown(4, true)
    AddChatWindowMessages(4, "GUILD")
    RedockChatWindows()
    ctx.advance(0)
    ResetChatWindows(16)
    ctx.advance(0)
    T.same(seen, {
        { "UPDATE_FLOATING_CHAT_WINDOWS", 0, "Guild", 14, 3, "GUILD" },
        { "UPDATE_CHAT_WINDOWS", 0, "", 16 },
    })
end, "returned []", nil, nil, true)

both("level 9: boss roster events follow slot identity and expose the updated units", function(ctx)
    local seen, f = {}, CreateFrame("Frame")
    f:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    f:SetScript("OnEvent", function(_, _, ...)
        seen[#seen + 1] = { select("#", ...), UnitExists("boss1"), UnitExists("boss5") }
    end)
    local boss = { name = "Keeper", guid = "Creature-0-0-0-0-42-0000000001", health = 80, target = "player" }
    local function roster(slots) ctx.character({ encounters = { bosses = slots } }) end
    roster({ [5] = boss })
    T.eq(UnitGUID("boss5"), boss.guid)
    T.eq(UnitTokenFromGUID(boss.guid), "boss5")
    T.ok(UnitIsUnit("boss5target", "player"))
    if UnitIsBossMob then T.ok(UnitIsBossMob("boss5")) end
    T.eq(UnitExists("boss05"), false)
    boss.health = 40
    roster({ [5] = boss })
    T.eq(UnitHealth("boss5"), 40)
    T.eq(pcall(roster, { [6] = boss }), false)
    T.eq(pcall(roster, { boss, boss }), false)
    T.eq(pcall(roster, { { name = "No identity" } }), false)
    T.eq(UnitHealth("boss5"), 40)
    roster({ boss })
    ctx.character({ encounters = false })
    roster({ boss })
    ctx.character({ reset = true })
    T.same(seen, { { 0, false, true }, { 0, true, false }, { 0, false, false },
        { 0, true, false }, { 0, false, false } })
    return #seen
end, "returned [5]")

both("level 9: encounter transitions update the flag before dispatching the documented payloads", function(ctx)
    local seen = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("ENCOUNTER_START")
    frame:RegisterEvent("ENCOUNTER_END")
    frame:SetScript("OnEvent", function(_, name, ...)
        seen[#seen + 1] = { name, C_InstanceEncounter.IsEncounterInProgress(), select("#", ...), ... }
    end)
    ctx.state({ flags = { encounterSuppressingRelease = true } })
    local encounter = { encounterID = 42, encounterName = "Keeper", difficultyID = 3, groupSize = 10 }
    ctx.character({ encounters = { lifecycle = encounter } })
    ctx.character({ encounters = { lifecycle = encounter } })
    encounter.success = 0
    local valid, err = pcall(ctx.character, { encounters = { lifecycle = encounter } })
    T.eq(valid, false)
    T.ok(tostring(err):find("encounterUnitStatus", 1, true))
    T.eq(C_InstanceEncounter.IsEncounterInProgress(), true)
    encounter.encounterUnitStatus = { { creatureID = 300, creatureName = "Keeper", remainingHealthPercent = 40 } }
    ctx.character({ encounters = { lifecycle = encounter } })
    encounter.encounterUnitStatus[1].remainingHealthPercent = 0
    T.same(seen, {
        { "ENCOUNTER_START", true, 4, 42, "Keeper", 3, 10 },
        { "ENCOUNTER_END", false, 6, 42, "Keeper", 3, 10, 0, {
            { creatureID = 300, creatureName = "Keeper", remainingHealthPercent = 40 },
        } },
    })
    T.eq(C_InstanceEncounter.IsEncounterSuppressingRelease(), true)
    encounter.success, encounter.encounterUnitStatus = nil, nil
    ctx.character({ encounters = { lifecycle = encounter } })
    ctx.character({ reset = true })
    T.eq(C_InstanceEncounter.IsEncounterInProgress(), false)
    T.eq(#seen, 3)
    ctx.character({ encounters = { lifecycle = encounter } })
    encounter.success, encounter.encounterUnitStatus = 1, {}
    ctx.character({ encounters = { lifecycle = encounter } })
    T.same(seen[5], { "ENCOUNTER_END", false, 6, 42, "Keeper", 3, 10, 1, {} })
    ctx.character({ encounters = false })
    ctx.state({ flags = { encounterInProgress = true } })
    T.eq(C_InstanceEncounter.IsEncounterInProgress(), true)
    return #seen
end, "returned [5]")

-- === #386, #392 and the Blizzard tables (branch feat/l9-blizzard-state) ===

-- #386: Blizzard_MapCanvas (MapCanvasMixin:AddDataProvider, RemoveDataProvider, AcquirePin; MapCanvas_DataProviderBase.lua)
test("level 9: map providers receive registered frame events until explicit unregister or removal", function()
    local function run(ctx)
        local a, b = CreateFromMixins(MapCanvasDataProviderMixin), CreateFromMixins(MapCanvasDataProviderMixin)
        for _, p in ipairs({a, b}) do
            p.total = 0
            function p:OnEvent(event, slot) if event == "BAG_UPDATE" then self.total = self.total + slot end end
            WorldMapFrame:AddDataProvider(p)
            p:RegisterEvent("BAG_UPDATE")
            p:RegisterEvent("BAG_UPDATE")
        end
        ctx.fire("BAG_UPDATE", 1)
        a:UnregisterEvent("BAG_UPDATE")
        ctx.fire("BAG_UPDATE", 2)
        a:RegisterEvent("BAG_UPDATE")
        WorldMapFrame:RemoveDataProvider(a)
        -- Both client sources unregister the frame directly in OnRemoved, even for a shared event.
        ctx.fire("BAG_UPDATE", 4)
        local removed = b.total
        WorldMapFrame:AddDataProvider(a)
        a:RegisterEvent("BAG_UPDATE")
        ctx.fire("BAG_UPDATE", 8)
        return a.total, removed, b.total
    end
    for _, client in ipairs({ERA, FOREVER}) do T.eq(ok(9, run, client), "returned [9, 3, 11]") end
end)

test("level 9: map providers refresh before show and Forever routes UI actions separately", function()
    local function run(ctx)
        local p, trace = CreateFromMixins(MapCanvasDataProviderMixin), ""
        WorldMapFrame:Hide()
        WorldMapFrame:AddDataProvider(p)
        function p:RefreshAllData(show) trace = trace .. (show and "S" or "R") end
        function p:OnShow() trace = trace .. "+" end
        function p:OnHide() trace = trace .. "-" end
        function p:OnEvent() trace = trace .. "!" end
        WorldMapFrame:Show()
        if Enum.UIActionType and Enum.UIActionType.UpdateMapSystem then
            ctx.fire("HANDLE_UI_ACTION", Enum.UIActionType.UpdateMapSystem)
        end
        WorldMapFrame:Hide()
        return trace
    end
    T.eq(ok(9, run, ERA), "returned [S+-]")
    T.eq(ok(9, run, FOREVER), "returned [R+R-]")
end)

local function providers()
    local p = CreateFromMixins(MapCanvasDataProviderMixin)
    p.refreshed = 0
    function p:RefreshAllData() self.refreshed = self.refreshed + 1 end
    local before = p:GetMap()
    WorldMapFrame:AddDataProvider(p)
    local added = p:GetMap() == WorldMapFrame
    p:RegisterEvent("PLAYER_ENTERING_WORLD")
    local count = WorldMapFrame.dataProviderEventsCount.PLAYER_ENTERING_WORLD
    WorldMapFrame:SetMapID(1453)
    local mapId, refreshed = WorldMapFrame:GetMapID(), p.refreshed
    WorldMapFrame:RemoveDataProvider(p)
    return tostring(before), added, count, mapId, refreshed, tostring(p:GetMap()), p.registeredEvents == nil
end
both("level 9: WorldMapFrame:AddDataProvider gives the provider its map, and RemoveDataProvider takes it away", providers,
    "returned [nil, true, 1, 1453, 1, nil, true]")
test("level 8: AddDataProvider does not give the provider a map", function()
    T.eq((ok(8, function()
        local p = CreateFromMixins(MapCanvasDataProviderMixin)
        WorldMapFrame:AddDataProvider(p)
        return tostring((p:GetMap()))
    end)), "returned [nil]")
end)
both("level 9: WorldMapFrame pins come from a pool by template, with the pin mixin's map and position", function()
    local pins = {}
    local pin = WorldMapFrame:AcquirePin("BackdropTemplate")
    Mixin(pin, MapCanvasPinMixin)
    pin:SetPosition(0.25, 0.5)
    local x, y = pin:GetPosition()
    local n1, owner = WorldMapFrame:GetNumActivePinsByTemplate("BackdropTemplate"), pin:GetMap() == WorldMapFrame
    for p in WorldMapFrame:EnumeratePinsByTemplate("BackdropTemplate") do pins[#pins + 1] = p end
    WorldMapFrame:RemoveAllPinsByTemplate("BackdropTemplate")
    return n1, owner, x, y, #pins, WorldMapFrame:GetNumActivePinsByTemplate("BackdropTemplate"), tostring(pin.owningMap)
end, "returned [1, true, 0.25, 0.5, 1, 0, nil]")

test("formatter curves: step intervals switch at the threshold and round the last visible unit", function()
    T.eq(ok(9, function()
        local f, curve = C_StringUtil.CreateSecondsFormatter(), C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, 0)
        curve:AddPoint(91, 1)
        curve:AddPoint(5401, 2)
        curve:AddPoint(129601, 3)
        f:SetRounding(Enum.SecondsFormatterRounding.Truncate)
        f:SetCanRoundUpLastUnit(true)
        f:SetMaxIntervalCurve(curve)
        f:SetDesiredUnitCount(1)
        return W.J(curve:Evaluate(91), f:EvaluateMaxInterval(90), f:Format(90.9), f:Format(91), f:Format(5400),
            f:Format(5401), f:Format(129600), f:Format(129601))
    end, FOREVER), "returned [1|0|90s|2m|90m|2h|36h|2d]")
end)

test("formatter curves: minimum band and unit counts follow independent curves", function()
    T.eq(ok(9, function()
        local f, curve = C_StringUtil.CreateSecondsFormatter(), C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, 1)
        curve:AddPoint(3600, 2)
        f:SetDesiredUnitCountCurve(curve)
        local short, long = f:Format(125), f:Format(3700)
        f:SetMinIntervalCurve(curve)
        local truncated = f:Format(3700)
        f:SetCanRoundUpLastUnit(true)
        return W.J(short, long, truncated, f:Format(3700), f:EvaluateMinInterval(3600), f:EvaluateDesiredUnitCount(3599))
    end, FOREVER), "returned [2m|1h 1m|1h|2h|2|1]")
end)

-- #392: wiki ScriptObject CurveObject / ColorCurveObject
both("level 9: C_CurveUtil.CreateCurve answers a curve that evaluates its points", function()
    local c = C_CurveUtil.CreateCurve()
    c:AddPoint(1, 10); c:AddPoint(0, 0)
    local mid, below, above = c:Evaluate(0.5), c:Evaluate(-1), c:Evaluate(2)
    local count, pt = c:GetPointCount(), c:GetPoint(1)
    local copy = c:Copy(); c:ClearPoints()
    return mid, below, above, count, pt.x, copy:GetPointCount(), c:GetPointCount(), c:HasSecretValues(), c:GetType()
end, "returned [5, 0, 10, 2, 1, 2, 0, false, 0]")
both("level 9: C_CurveUtil.CreateColorCurve evaluates to a color", function()
    local c = C_CurveUtil.CreateColorCurve()
    c:AddPoint(0, CreateColor(1, 0, 0, 1)); c:AddPoint(1, CreateColor(0, 1, 0, 1))
    local color = c:Evaluate(0.5)
    local r, g, b, a = c:EvaluateUnpacked(1)
    return color.r, color.g, r, g, b, a
end, "returned [0.5, 0.5, 0, 1, 0, 1]")
test("level 8: C_CurveUtil.CreateCurve answers nothing", function()
    T.eq((ok(8, function() return select("#", C_CurveUtil.CreateCurve()) end)), "returned [0]")
end)
-- Blizzard_SharedXML/Shared/Scroll/ScrollBoxTreeView.lua, ScrollBoxView.lua, ScrollTemplates.xml
both("level 9: a tree list view keeps its indent, padding and pan extent beside the linear one", function()
    local v = CreateScrollBoxListTreeListView(12, 1, 2, 3, 4, 5)
    local d = CreateScrollBoxListTreeListView()
    v:SetPanExtent(20)
    local lin = CreateScrollBoxLinearView(0, 1, 0, 0, 0)
    lin:SetPanExtent(7)
    return v:GetElementIndent(), v:GetPadding().bottom, v:GetPanExtent(), d:GetElementIndent(), lin:GetPanExtent(), CreateScrollBoxListLinearView():GetPanExtent()
end, "returned [12, 2, 25, 10, 7, 0]")
test("level 9: a tree list view and SetPanExtent exist only at level 9", function()
    T.eq((ok(8, function() return select("#", CreateScrollBoxListTreeListView()), type(CreateScrollBoxListLinearView().SetPanExtent) end)),
        "returned [0, nil]")
end)
both("level 9: ScrollingEditBoxTemplate makes the EditBox inside its ScrollBox", function()
    local f = CreateFrame("Frame", nil, UIParent, "ScrollingEditBoxTemplate")
    local box = f.ScrollBox and f.ScrollBox.EditBox
    return box and box:GetObjectType(), box and box.scrollable, f.ScrollBox and f.ScrollBox.ScrollTarget ~= nil
end, "returned [EditBox, true, true]", "returned [nil, nil, true]")

-- Backdrop.lua
both("level 9: BackdropTemplateMixin keeps the backdrop and its colors as Backdrop.lua answers them", function()
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    local none = f:GetBackdrop()
    f:SetBackdropColor(0, 0, 0, 1)
    local ignored = f:GetBackdropColor()
    local info = { bgFile = "bg", edgeSize = 8, insets = { left = 1 } }
    f:SetBackdrop(info)
    local r, g, b, a = f:GetBackdropColor()
    f:SetBackdropColor(0.1, 0.2, 0.3, 0.4)
    f:SetBackdropBorderColor(0.5, 0.6, 0.7)
    local got = f:GetBackdrop()
    local c1, c2, c3, c4 = f:GetBackdropColor()
    local _, _, _, ba = f:GetBackdropBorderColor()
    local same = f:HasBackdropInfo(info)
    f:SetBackdrop(nil)
    return tostring(none), tostring(ignored), r, a, c1, c4, ba, got.edgeFile == "" and got.edgeSize == 8 and got.insets.left == 1 and got.insets.top == 0 and got.tileEdge, same, tostring(f:GetBackdrop())
end, "returned [nil, nil, 1, 1, 0.10196078431373, 0.4, 1, true, true, nil]")

-- MenuUtil.lua, Menu.lua
test("level 9: hiding a tooltip clears comparison and bar state before reuse", function()
    local function run()
        local tip, other = GameTooltip, CreateFrame("Frame")
        tip:Show()
        other:Show()
        tip.shoppingTooltips = { other }
        local status, progress = 0, 0
        tip.statusBarPool = { ReleaseAll = function() status = status + 1 end }
        tip.progressBarPool = { ReleaseAll = function() progress = progress + 1 end }
        if TooltipDataProcessor then
            local hidden, loot
            EventRegistry:RegisterCallback("Tooltip.OnHidden", function(_, t) hidden = t == tip end, tip)
            EventRegistry:RegisterCallback("WorldLootObjectTooltip.Hidden", function(_, k, t) if t == tip then loot = k end end, tip)
            tip.infoList = { { tooltipData = { worldLootObjectInventoryType = 13 } } }
            tip.processingInfo = tip.infoList[1]
            tip:SetPadding(2, 3, 4, 5)
            tip.waitingForData = true
            TooltipComparisonManager.tooltip = tip
            tip:Hide()
            return status, progress, other:IsShown(), hidden, loot, tip.waitingForData, tip.infoList == nil,
                tip.processingInfo == nil, TooltipComparisonManager.tooltip == nil, tip:GetPadding()
        end
        tip.comparing, tip.overrideComparisonAnchorFrame = true, other
        tip:Hide()
        return status, progress, other:IsShown(), tip.needsReset, tip.comparing, tip.overrideComparisonAnchorFrame == nil
    end
    T.eq(ok(9, run, FOREVER), "returned [2, 1, false, true, 13, false, true, true, true, 0, 0, 0, 0]")
    T.eq(ok(9, run, ERA), "returned [1, 1, false, true, false, true]")
end)

both("level 9: MenuUtil.CreateContextMenu builds a description that records its elements", function()
    local owner = CreateFrame("Frame")
    local sel = false
    local menu = MenuUtil.CreateContextMenu(owner, function(o, root)
        root:CreateTitle("Title")
        local b = root:CreateButton("Do it", function() end, "data")
        b:CreateButton("Sub")
        root:CreateDivider()
        root:CreateCheckbox("Check", function() return true end, function() sel = true end)
        root:CreateRadio("Radio", function() return false end, function() end)
    end)
    local texts, n = {}, 0
    MenuUtil.TraverseMenu(menu.description, function(d) n = n + 1; texts[#texts + 1] = tostring(MenuUtil.GetElementText(d)) end)
    return menu.owner == owner, n, table.concat(texts, ","), #MenuUtil.GetSelections(menu.description)
end, "returned [true, 6, Title,Do it,Sub,nil,Check,Radio, 1]")
both("level 9: Menu.ModifyMenu callbacks run when a tagged menu is populated", function()
    local seen
    Menu.ModifyMenu("MENU_TEST", function(owner, description) seen = description:CreateButton("Added") end)
    local root = MenuUtil.CreateRootMenuDescription()
    root.tag = "MENU_TEST"
    Menu.PopulateDescription(function(o, d) d:CreateButton("First") end, nil, root)
    local _, second = root:EnumerateElementDescriptions()
    return #root.elements, seen == root.elements[2], MenuUtil.GetElementText(root.elements[1]), (root:SetTag("x"))
end, "returned [2, true, First, nil]")

-- AnchorUtil.lua
both("level 9: AnchorUtil anchors and grid layouts place frames as AnchorUtil.lua does", function()
    local a = CreateAnchor("TOPLEFT", UIParent, nil, 5, 6)
    local p1, rel, p2, x, y = a:Get()
    local frames = {}
    for i = 1, 3 do -- plain tables: the fake frames keep no anchors
        local f = {}
        function f:ClearAllPoints() self.pts = {} end
        function f:SetPoint(...) self.pts[#self.pts + 1] = { ... } end
        function f:GetPoint(n) return unpack(self.pts[n]) end
        function f:GetWidth() return 10 end
        function f:GetHeight() return 10 end
        frames[i] = f
    end
    local layout = AnchorUtil.CreateGridLayout(GridLayoutMixin.Direction.TopLeftToBottomRight, 2, 1, 1)
    AnchorUtil.GridLayout(frames, a, layout)
    local pt, _, _, px, py = frames[2]:GetPoint(1)
    local pt3, _, _, px3, py3 = frames[3]:GetPoint(1)
    local copy = AnchorUtil.CreateAnchorFromPoint(frames[2], 1)
    return p1, rel == UIParent, p2, x, y, pt, px, py, px3, py3, copy.x
end, "returned [TOPLEFT, true, TOPLEFT, 5, 6, TOPLEFT, 16, 6, 5, -5, 16]")

-- Spell.lua
both("level 9: Spell:CreateFromSpellID gives the harvested name and calls back at once", function()
    local spell = Spell:CreateFromSpellID(133)
    local called, name = false, nil
    spell:ContinueOnSpellLoad(function() called = true; name = spell:GetSpellName() end)
    local empty = Spell:CreateFromSpellID(999999999)
    local err = select(2, pcall(empty.ContinueOnSpellLoad, empty, function() end))
    return spell:GetSpellID(), called, name, spell:IsSpellEmpty(), empty:IsSpellEmpty(), tostring(err):find("Usage: NonEmptySpell") ~= nil
end, "returned [133, true, Fireball, false, true, true]")
test("level 8: Spell:CreateFromSpellID answers nothing", function()
    T.eq((ok(8, function() return select("#", Spell:CreateFromSpellID(133)) end)), "returned [0]")
end)
-- PanelTemplates (SharedUIPanelTemplates.lua) hides a tab's tooltip when GameTooltip:IsOwned(tab)
both("level 9: GameTooltip:IsOwned is true for the owner until the tooltip hides", function()
    local a, b = CreateFrame("Frame"), CreateFrame("Frame")
    local before = GameTooltip:IsOwned(a)
    GameTooltip:SetOwner(a, "ANCHOR_RIGHT")
    local owned, other, none = GameTooltip:IsOwned(a), GameTooltip:IsOwned(b), GameTooltip:IsOwned()
    GameTooltip:SetText("x")
    local shown = GameTooltip:IsOwned(a)
    GameTooltip:Hide()
    return before, owned, other, none, shown, GameTooltip:IsOwned(a)
end, "returned [false, true, false, false, true, false]")
test("level 8: GameTooltip:IsOwned keeps its old answer, a stub widget", function()
    T.eq((ok(8, function() local f = CreateFrame("Frame"); GameTooltip:SetOwner(f); return type(GameTooltip:IsOwned(f)) end)), "returned [table]")
end)
-- === end of #386, #392 and the Blizzard tables ===

-- === idle character (feat/l9-idle) ===
-- Answers of the idle character for the most-used functions the coverage report listed as stubs (tests/fake_defaults.lua).
-- Level 8 keeps its stubs, which answer nothing.
for _, suffix in ipairs({ "Vanilla", "Camelot" }) do
    test("addon queries: " .. suffix .. " local tables require opt-in and belong to one load", function()
        local version = suffix == "Vanilla" and "11509" or "16001"
        local toc = "## Interface: " .. version .. "\n## AllowAddOnTableAccess: 1\n"
        local path = "Reader/Reader_" .. suffix .. ".toc"
        local dir = W.tmpTree({
            [path] = toc .. "## Notes: Fixture notes\n## Dependencies: Shared, Hidden, Blizzard_Test\nReader.lua\n",
            ["Reader/Reader.lua"] = "local _, t = ...; t.ready = true",
            ["Shared/Shared.toc"] = toc .. "Shared.lua\n",
            ["Shared/Shared.lua"] = "local _, t = ...; t.answer = 42; t.early = C_AddOns.GetAddOnLocalTable('Reader') ~= nil",
            ["Later/Later.toc"] = toc .. "## LoadOnDemand: 1\n## DefaultState: disabled\nLater.lua\n",
            ["Later/Later.lua"] = "local _, t = ...; t.loaded = true",
            ["Hidden/Hidden.toc"] = "## Interface: " .. version .. "\nHidden.lua\n",
            ["Hidden/Hidden.lua"] = "local _, t = ...; t.answer = 24",
            ["Blizzard_Test/Blizzard_Test.toc"] = toc .. "Private.lua\n",
            ["Blizzard_Test/Private.lua"] = "local _, t = ...; t.answer = 3",
        })
        T.eq(ok(9, function(ctx)
            local a = C_AddOns
            local old = a.GetAddOnLocalTable(1)
            assert(not a.GetAddOnLocalTable("Shared").early, "dependency saw an addon before its first chunk")
            assert(a.GetAddOnLocalTable("Later") == nil and not a.IsAddOnDefaultEnabled("Later"))
            a.EnableAddOn("Later")
            assert(a.LoadAddOn("Later") and a.GetAddOnLocalTable("Later").loaded)
            ctx.state({ flags = { scriptsDisallowedForBeta = true } })
            assert(a.GetScriptsDisallowedForBeta())
            local before = W.J(old == ctx.ns, a.GetAddOnLocalTable("SHARED").answer, a.GetAddOnLocalTable("Hidden") == nil,
                a.GetAddOnLocalTable("Blizzard_Test") == nil, a.GetAddOnNotes("reader"), a.GetAddOnInterfaceVersion(1))
            ctx.reload()
            return W.J(before, C_AddOns.GetAddOnLocalTable("Reader") ~= old, C_AddOns.GetAddOnLocalTable(1).ready)
        end, dir .. "/" .. path), "returned [true|42|true|true|Fixture notes|" .. version .. "|true|true]")
    end)
    test("addon queries: " .. suffix .. " version checks and bulk enablement save and cancel independently", function()
        T.eq(ok(9, function(ctx)
            local a = C_AddOns
            local before = W.J(a.IsAddOnDefaultEnabled(1), a.IsAddonVersionCheckEnabled())
            a.DisableAllAddOns()
            a.EnableAddOn("L8Child")
            a.SetAddonVersionCheck(false)
            a.SaveAddOns()
            a.EnableAllAddOns()
            a.SetAddonVersionCheck(true)
            local enabled = a.GetAddOnEnableState("L8Parent")
            a.ResetAddOns()
            local saved = W.J(a.GetAddOnEnableState(1), a.GetAddOnEnableState("L8Parent"), a.IsAddonVersionCheckEnabled())
            ctx.reload()
            local reloaded = W.J(C_AddOns.GetAddOnEnableState("L8Parent"), C_AddOns.IsAddonVersionCheckEnabled())
            C_AddOns.ResetDisabledAddOns()
            return W.J(before, enabled, saved, reloaded, C_AddOns.GetAddOnEnableState("L8Parent"))
        end, "tests/fixtures/Level8/L8Child/L8Child_" .. suffix .. ".toc"), "returned [true|true|2|2|0|false|0|false|2]")
    end)
end

test("addon queries: required and absent optional dependencies use TOC order without leaking metadata", function()
    for _, suffix in ipairs({ "Vanilla", "Camelot" }) do
        T.eq(ok(9, function()
            local a = C_AddOns
            local before = W.J(a.GetAddOnDependencies("l8CHILD"), a.GetAddOnOptionalDependencies(1),
                a.GetAddOnMetadata("L8Child", "Dependencies"), select("#", a.GetAddOnDependencies("L8Parent")))
            a.DisableAddOn("L8Parent")
            local blocked = W.J(a.IsAddOnLoadable(1))
            local own = W.J(a.IsAddOnLoadable("L8Parent"))
            a.EnableAddOn("L8Parent")
            return W.J(before, blocked, own, a.IsAddOnLoadable("L8Child"))
        end, "tests/fixtures/Level8/L8Child/L8Child_" .. suffix .. ".toc"), "returned [L8Parent|L8NotInstalled|nil|0|false|DEP_DISABLED|false|DISABLED|true|]")
    end
end)

test("addon queries: a dependency error belongs to the failing addon", function()
    T.eq(ok(9, function()
        local a = C_AddOns
        return W.J(a.DoesAddOnHaveLoadError("L8Broken"), a.DoesAddOnHaveLoadError(1),
            a.GetAddOnOptionalDependencies("L8WithBroken"), a.IsAddOnLoadable("NoSuchAddon"))
    end, "tests/fixtures/Level8/L8WithBroken/L8WithBroken_Vanilla.toc"), "returned [true|false|L8Broken|false|MISSING]")
end)

test("addon queries: inspecting dormant TOCs does not load chunks or advance the addon list", function()
    T.eq(ok(9, function()
        local a = C_AddOns
        local n = a.GetNumAddOns()
        local before = W.J(a.GetAddOnDependencies("L9Lod"), a.IsAddOnLoadOnDemand("L9Lod"), a.IsAddOnLoadable("L9Lod", nil, true),
            a.GetNumAddOns() == n, rawget(_G, "L9_LOD_LOADED") == nil, a.IsAddOnLoadable("L9Plain", nil, true))
        a.DisableAddOn("L9LodDep")
        local blocked = W.J(a.DoesAddOnExist("L9Lod" .. string.char(0)), a.IsAddOnLoadable("L9Lod"), a.LoadAddOn("L9Lod"))
        a.EnableAddOn("L9LodDep")
        local loaded = a.LoadAddOn("L9Lod")
        local failed = W.J(a.LoadAddOn("L9BadLod"))
        return W.J(before, blocked, loaded, a.GetAddOnDependencies("L9Lod"), failed, a.DoesAddOnHaveLoadError("L9BadLod"),
            a.DoesAddOnHaveLoadError("L9Lod"), a.IsAddOnLoadable("../L9Lod"))
    end, FX .. "L9Plain/L9Plain_Vanilla.toc"), "returned [L9LodDep|true|true|true|true|false|NOT_DEMAND_LOADED|false|false|false|DEP_DISABLED|true|L9LodDep|false|CORRUPT|true|false|false|MISSING]")
end)

test("addon queries: profiler values distinguish scopes, ranking and CPU reset", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local fn = function() end
            ctx.character({ player = { addonCPU = { Alpha = 14 }, functionCPU = { [fn] = { ms = 4, calls = 3 } },
                profiler = { overall = { [1] = 16 }, application = { [1] = 23 }, addons = {
                    Alpha = { [1] = 7 }, Beta = { [1] = 9 }, Gamma = { [2] = 19 } } } } })
            local p = C_AddOnProfiler
            local top = p.GetTopKAddOnsForMetric(1, 1)
            local before = W.J(#top, top[1].addOnName, top[1].metricValue, p.GetAddOnMetric("Alpha", 1),
                p.GetOverallMetric(1), p.GetApplicationMetric(1), GetAddOnCPUUsage("Alpha"), GetFunctionCPUUsage(fn))
            ResetCPUUsage()
            return W.J(before, GetAddOnCPUUsage("Alpha"), GetFunctionCPUUsage(fn))
        end, toc), "returned [1|Beta|9|7|16|23|14|4|3|0|0|0]")
    end
end)

test("CPU profiling reports event totals and current frame handlers", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        ok(9, function(ctx)
            local parent = CreateFrame("Frame")
            local child = CreateFrame("Frame", nil, parent)
            local parentHandler = function() end
            local childHandler = function() end
            local updateHandler = function() end
            parent:SetScript("OnEvent", parentHandler)
            parent:SetScript("OnUpdate", updateHandler)
            child:SetScript("OnShow", childHandler)
            ctx.character({ player = { eventCPU = { ms = 15, calls = 8 }, functionCPU = {
                [parentHandler] = { ms = 3, calls = 2 },
                [childHandler] = { ms = 6, calls = 4 },
                [updateHandler] = { ms = 90, calls = 60 },
            } } })
            T.same({ GetEventCPUUsage() }, { 15, 8 })
            T.same({ GetFrameCPUUsage(parent) }, { 3, 2 })
            T.same({ GetFrameCPUUsage(parent, true) }, { 9, 6 })
            child:SetScript("OnShow", nil)
            T.same({ GetFrameCPUUsage(parent, true) }, { 3, 2 })
            ResetCPUUsage()
            T.same({ GetEventCPUUsage() }, { 0, 0 })
            T.same({ GetFrameCPUUsage(parent, true) }, { 0, 0 })
        end, toc)
    end
end)

test("level 9: C_AddOns.LoadAddOn loads an installed addon and answers MISSING for the rest", function()
    local f = function() return C_AddOns.LoadAddOn("CheckThat"), select("#", C_AddOns.LoadAddOn("Blizzard_Nothing")), select(2, C_AddOns.LoadAddOn("Blizzard_Nothing")) end
    T.eq(ok(9, f), "returned [true, 2, MISSING]")
    T.eq(ok(8, function() return select("#", C_AddOns.LoadAddOn("CheckThat")) end), "returned [0]")
end)

test("level 9: nothing is on cooldown", function()
    local function f()
        local info = C_Spell.GetSpellCooldown(133)
        return table.concat({ GetSpellCooldown(133) }, ","), info.startTime, info.duration, tostring(info.isEnabled), info.modRate,
            W.J(GetActionCooldown(1)), select("#", GetSpellCooldown())
    end
    T.eq(ok(9, f, ERA), "returned [0,0,1,1, 0, 0, true, 1, 0|0|false|1, 0]") -- gap S1: an empty action slot is not enabled (measured)
    T.eq(ok(8, function() return select("#", GetSpellCooldown(133)) end, ERA), "returned [0]")
end)

test("level 9: the experience bar starts empty and the next level has a size", function()
    T.eq(ok(9, function() return UnitXP("player"), UnitXPMax("player") > 0, UnitXPMax("target") end, ERA), "returned [0, true, 0]")
    T.eq(ok(8, function() return select("#", UnitXP("player")) end, ERA), "returned [0]")
end)

test("level 9: the spellbook has one empty General tab", function()
    local function f()
        local name, _, offset, num = GetSpellTabInfo(1)
        return GetNumSpellTabs(), name, offset, num, GetSpellTabInfo(2), select("#", GetSpellBookItemName(1, "spell"))
    end
    T.eq(ok(9, f, ERA), "returned [1, General, 0, 0, nil, 0]")
    T.eq(ok(8, function() return select("#", GetNumSpellTabs()) end, ERA), "returned [0]")
end)

test("level 9: Era has three talent trees with no points", function()
    local function f()
        local out = {}
        for i = 1, GetNumTalentTabs() do local _, name, _, _, points = GetTalentTabInfo(i); out[#out + 1] = name .. points end
        return table.concat(out, ","), (GetTalentTabInfo(4))
    end
    T.eq(ok(9, f, ERA), "returned [Arms0,Fury0,Protection0, 0]")
    T.eq(ok(8, function() return select("#", GetTalentTabInfo(1)) end, ERA), "returned [0]")
    local r = Runner.run({
        toc = ERA, level = 9,
        state = { player = { class = "MAGE", level = 60 } },
        steps = { { hook = "t" } },
    }, { hooks = { t = function()
        local out = {}
        for i = 1, GetNumTalentTabs() do local _, name, _, icon = GetTalentTabInfo(i); out[#out + 1] = name .. ":" .. tostring(icon) end
        return table.concat(out, ",")
    end } })
    local last = r.steps[#r.steps]
    T.ok(last and last.ok, tostring(last and last.detail))
    T.eq(last.detail, "returned [Arcane:135932,Fire:135810,Frost:135846]")
end)

test("level 9: a key binding an addon sets stays until it clears it", function()
    local function f()
        local btn = CreateFrame("Button", "IdleBtn")
        local before = GetBindingAction("F")
        local r1 = SetBinding("shift-ctrl-f", "TOGGLEWORLDMAP")
        local r2 = SetBindingClick("G", "IdleBtn")
        local act, key = GetBindingAction("CTRL-SHIFT-F"), GetBindingKey("TOGGLEWORLDMAP")
        local click, byClick = GetBindingAction("G"), GetBindingKey("CLICK IdleBtn:LeftButton")
        SetBinding("CTRL-SHIFT-F")
        SetOverrideBindingClick(btn, true, "H", "IdleBtn", "RightButton")
        local plain, over = GetBindingAction("H"), GetBindingAction("H", true)
        ClearOverrideBindings(btn)
        local cleared = GetBindingAction("H", true)
        SaveBindings(GetCurrentBindingSet())
        SetBinding("G")
        local gone = GetBindingAction("G")
        LoadBindings(1)
        return before == "", r1, r2, act, key, click, byClick, GetBindingAction("CTRL-SHIFT-F") == "", plain == "", over, cleared == "", gone == "", GetBindingAction("G"), GetCurrentBindingSet()
    end
    T.eq(ok(9, f, ERA), "returned [true, true, true, TOGGLEWORLDMAP, CTRL-SHIFT-F, CLICK IdleBtn:LeftButton, G, true, true, CLICK IdleBtn:RightButton, true, true, CLICK IdleBtn:LeftButton, 1]")
    T.eq(ok(8, function() return select("#", GetBindingKey("X")), select("#", GetCurrentBindingSet()) end, ERA), "returned [0, 0]")
end)

test("level 9: an empty action slot, no season and no guild answer nothing", function()
    local function f() return GetActionInfo(1), C_Seasons.GetActiveSeason(), GetGuildInfo("player"), select("#", GetGuildInfo("player")) end
    T.eq(ok(9, f, ERA), "returned [nil, nil, nil, 1]")
    T.eq(ok(8, function() return select("#", GetActionInfo(1)), select("#", C_Seasons.GetActiveSeason()), select("#", GetGuildInfo("player")) end, ERA), "returned [0, 0, 0]")
end)
-- === end of idle character ===

for _,client in ipairs({"era","forever"}) do
    local label="raid container gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        st.character.set({group={type="raid",members={
            {name="Blade",guid="B",subgroup=2,role="TANK",raidRole="MAINTANK"},
            {name="Ash",guid="A",subgroup=1,role="HEALER"}}}})
        local f=CompactRaidFrameContainer
        f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0)
        return f,st
    end
    test(label.."stock roster events gate layout and honor display options",function()
        local f=start()
        T.eq(#f.units,MAX_RAID_MEMBERS)
        T.ok(f:IsEventRegistered("GROUP_ROSTER_UPDATE") and f:IsEventRegistered("UNIT_PET"))
        T.eq(f:IsEventRegistered("LFG_UPDATE"),client=="forever")
        T.eq(f:ReadyToUpdate(),false)
        local layouts=0
        f.LayoutFrames=function() layouts=layouts+1 end
        f:SetGroupMode("flush")
        f:SetFlowSortFunction(CRFSort_Group)
        T.eq(layouts,0)
        f:SetFlowFilterFunction(UnitExists)
        T.eq(layouts,1)
        f:GetScript("OnEvent")(f,"UNIT_PET","target")
        f:GetScript("OnEvent")(f,"UNIT_PET","raid2")
        T.eq(layouts,2)
        f:SetDisplayPets(false)
        f:SetDisplayPets(false)
        f:GetScript("OnEvent")(f,"UNIT_PET","player")
        T.eq(layouts,3)
        f:SetPvpDisplayPets(true)
        f:SetPvpDisplayPets(true)
        T.eq(layouts,4)
        f:SetGroupMode("discrete")
        T.eq(f:ReadyToUpdate(),false)
        f:SetGroupFilterFunction(function() return true end)
        T.eq(layouts,5)
        f:GetScript("OnEvent")(f,"GROUP_ROSTER_UPDATE")
        T.eq(layouts,6)
    end)
    test(label.."flush layouts preserve GUIDs across roster changes and reuse released frames",function()
        local f,st=start()
        f:SetDisplayMainTankAndAssist(false)
        f:SetDisplayPets(false)
        f:SetGroupMode("flush")
        f:SetFlowSortFunction(CRFSort_Group)
        f:SetFlowFilterFunction(UnitExists)
        T.eq(#f.flowFrames,3)
        local first,ash,blade=unpack(f.flowFrames)
        T.eq(first.unit,"raid1")
        T.eq(ash.unit,"raid3")
        T.eq(blade.unit,"raid2")
        T.eq(blade:GetAttribute("unit"),"raid2")
        T.ok(blade.inUse and blade:IsEventRegistered("GROUP_ROSTER_UPDATE"))
        f:SetBorderShown(true)
        local w,h=FlowContainer_GetUsedBounds(f)
        T.ok(w>0 and h>0 and f.borderFrame:IsShown())
        T.eq(f.borderFrame:GetWidth(),w+11)
        T.eq(f.borderFrame:GetHeight(),h+13)
        st.character.set({group={type="raid",members={{name="Ash",guid="A",subgroup=1}}}})
        f:TryUpdate()
        T.eq(f.flowFrames[2],ash)
        T.eq(ash.unit,"raid2")
        T.eq(blade.unit,nil)
        T.eq(CompactRaidFrameReservation_GetReservation(f.frameReservations.raid,"B"),false)
        st.character.set({group={type="raid",members={{name="Ash",guid="A"},{name="Oak",guid="O"}}}})
        f:TryUpdate()
        T.eq(f.flowFrames[3],blade)
        T.eq(blade.unit,"raid3")
        local count=0
        f:ApplyToFrames("normal",function(_,amount) count=count+amount end,2)
        T.eq(count,6)
        if client=="forever" then
            T.ok(f.pendingSizeRefresh)
            local _,err=st.advance(.01)
            T.eq(err,nil)
            T.eq(f.pendingSizeRefresh,nil)
            local left,right,top,bottom=f:GetBounds()
            T.eq(f:GetWidth(),right-left)
            T.eq(f:GetHeight(),bottom-top)
        end
    end)
    test(label.."discrete roster groups use subgroup membership and update without container borders",function()
        local f=start()
        f:SetDisplayMainTankAndAssist(false)
        f:SetDisplayPets(false)
        f:SetGroupMode("discrete")
        f:SetGroupFilterFunction(function(i) return i==2 end)
        T.eq(#f.flowFrames,1)
        local group=f.flowFrames[1]
        T.eq(group:GetID(),2)
        T.eq(group:GetParent(),f)
        T.eq(group.memberUnitFrames[1].unit,"raid2")
        T.eq(group.memberUnitFrames[2].unit,nil)
        f:SetBorderShown(true)
        T.ok(not f.borderFrame:IsShown())
        local groups,units=0,0
        f:ApplyMultipleToFrames("normal",function() units=units+1 end,"group",function() groups=groups+1 end)
        T.eq(groups,1)
        T.eq(units,MEMBERS_PER_RAID_GROUP)
        f:SetGroupFilterFunction(function(i) return i==1 end)
        T.ok(not group:IsShown())
        T.eq(f.flowFrames[1].memberUnitFrames[2].unit,"raid3")
        local shown=f.flowFrames[1]
        H.stub(EditModeManagerFrame,"ShouldRaidFrameUseHorizontalRaidGroups",function() return true end)
        H.stub(EditModeManagerFrame,"ShouldRaidFrameDisplayBorder",function() return true end)
        CompactRaidGroup_UpdateBorder(shown)
        T.eq(shown:GetWidth(),shown.memberUnitFrames[1]:GetWidth()+shown.memberUnitFrames[2]:GetWidth()+4)
        T.eq(shown.memberUnitFrames[2]:GetPoint(),"LEFT")
        T.ok(shown.borderFrame:IsShown())
        shown:GetScript("OnEvent")(shown,"GROUP_ROSTER_UPDATE")
        T.eq(shown.memberUnitFrames[1].unit,"raid1")
    end)
    test(label.."edit mode substitutes party units and pet frames release independently",function()
        local f,st=start()
        st.character.set({group={type="party",player={role="HEALER"},members={{name="Blade",role="TANK"}}},
            pet={name="Paws",level=10}})
        H.stub(EditModeManagerFrame,"GetNumRaidMembersForcedShown",function() return 2 end)
        T.ok(CRFSort_Role("party1","player"))
        f:SetDisplayMainTankAndAssist(false)
        f:SetGroupMode("flush")
        f:SetFlowSortFunction(CRFSort_Group)
        f:SetFlowFilterFunction(function() return false end)
        T.eq(#f.flowFrames,3)
        T.eq(f.flowFrames[1].frameType,"raidFake")
        T.eq(f.flowFrames[1].unit,"player")
        T.eq(f.flowFrames[2].unit,"party1")
        local pet=f.flowFrames[3]
        T.eq(pet.frameType,"pet")
        T.eq(pet.unit,"pet")
        f:SetDisplayPets(false)
        T.eq(#f.flowFrames,2)
        T.eq(pet.unit,nil)
        f:SetDisplayPets(true)
        T.eq(f.flowFrames[3],pet)
        T.eq(pet.unit,"pet")
    end)
    test(label.."flagged target chains are atomic and role-free matchmaking suppresses them on Forever",function()
        local f=start()
        f:SetGroupMode("flush")
        f:SetFlowFilterFunction(function() return false end)
        f:SetFlowSortFunction(CRFSort_Alphabetical)
        T.eq(f.flowFrames[1],"beginatomic")
        T.eq(f.flowFrames[2].unit,"raid2")
        T.eq(f.flowFrames[3].unit,"raid2target")
        T.eq(f.flowFrames[4].unit,"raid2targettarget")
        T.ok(f.flowFrames[4].onUpdateFrame:GetScript("OnUpdate"))
        T.eq(f.flowFrames[5],"endatomic")
        T.eq(f.flowFrames[6],"linebreak")
        if client=="forever" then
            H.stub(C_LFGInfo,"IsInMatchmadeRaidWithoutRoleRequirements",function() return true end)
            f:GetScript("OnEvent")(f,"LFG_UPDATE")
            T.eq(#f.flowFrames,0)
        end
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="unit position gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        st.character.set({group={type="raid",members={{name="Blade",guid="B",subgroup=2},{name="Ash",guid="A",subgroup=1}}}})
        return CreateFrame("UnitPositionFrame",nil,UIParent,"UnitPositionFrameTemplate")
    end
    test(label.."full roster rebuild, private appearance fields and periodic color changes",function()
        local f=start()
        T.ok(f:NeedsFullUpdate() and f:NeedsPeriodicUpdate())
        local pins,colors,clears,finalized={},{},0,0
        function f:ClearUnits() clears=clears+1; pins={} end
        function f:FinalizeUnits() finalized=finalized+1 end
        function f:AddUnit(unit,...) pins[unit]={...} end
        function f:SetUnitColor(unit,...) colors[unit]={...} end
        f:UpdatePlayerPins()
        T.eq(pins.player~=nil,client=="forever")
        for _,kind in ipairs({"player","party","raid"}) do
            f:SetShouldShowUnits(kind,true)
            f:SetUseClassColor(kind,false)
        end
        f:SetPinSize("party",21)
        f:SetPinSubLevel("party",4)
        f.unitAppearanceData.party={size=99}
        f:UpdatePlayerPins()
        T.same(pins.raid3,{client=="era" and "Interface\\WorldMap\\WorldMapPartyIcon" or "WhiteDotCircle-RaidBlips",21,21,1,1,1,1,4,false})
        T.eq(pins.raid2[2],40)
        T.eq(pins.player[9],true)
        T.eq(pins.raid1,nil)
        f:SetPinSize("party","bad")
        T.eq(f:NeedsFullUpdate(),false)
        H.stub(_G,"PlayerIsPVPInactive",function(unit) return unit=="raid3" end)
        f:UpdatePeriodic(GetTime()+5)
        T.same(colors.raid3,{.5,.2,.8,1})
        T.eq(clears,2)
        T.eq(finalized,2)
        f:GetScript("OnEvent")(f,"GROUP_ROSTER_UPDATE")
        T.ok(f:NeedsFullUpdate())
    end)
    test(label.."inactive results expire at deadline and ignore absent units",function()
        start()
        local calls=0
        H.stub(_G,"PlayerIsPVPInactive",function() calls=calls+1; return calls==1 end)
        SetPVPAFKQueryDelaySeconds(3)
        T.eq(GetIsPVPInactive("raid40",0),false)
        T.ok(GetIsPVPInactive("raid2",10))
        T.same({CheckColorOverrideForPVPInactive("raid2",12,1,1,1)},{.5,.2,.8})
        T.same({CheckColorOverrideForPVPInactive("raid2",13,1,1,1)},{1,1,1})
        T.eq(calls,2)
    end)
    test(label.."mouseover exclusions, ownership and event cleanup",function()
        local f=start()
        f:Hide(); f:Show()
        T.ok(f:IsEventRegistered("GROUP_ROSTER_UPDATE"))
        if client=="era" then T.ok(f:IsEventRegistered("COMMENTATOR_PLAYER_UPDATE")) end
        local units={"raid2","raid3"}
        function f:GetMouseOverUnits() return unpack(units) end
        local tip={writes=0}
        function tip:GetOwner() return self.owner end
        function tip:SetOwner(owner) self.owner=owner end
        function tip:SetText(text) self.text=text; self.writes=self.writes+1 end
        function tip:ClearLines() self.text=nil end
        function tip:Hide() self.hidden=true end
        f:SetMouseOverUnitExcluded("raid2",true)
        f:UpdateTooltips(tip)
        T.same(f:GetCurrentMouseOverUnits(),{raid2=true,raid3=true})
        T.ok(tip.text:find("Ash") and not tip.text:find("Blade"))
        units={"raid3","raid2"}
        f:UpdateTooltips(tip)
        T.eq(tip.writes,1)
        f:SetMouseOverUnitExcluded("raid2",false)
        T.eq(f:IsMouseOverUnitExcluded("raid2"),nil)
        units={}
        f:UpdateTooltips(tip)
        T.ok(tip.hidden)
        f:Hide()
        T.eq(f:IsEventRegistered("GROUP_ROSTER_UPDATE"),false)
        T.same(f:GetCurrentMouseOverUnits(),{})
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="widget container gaps: "..client.." "
    local function start(template)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        H.clock(st)
        return CreateFrame("Frame",nil,UIParent,template or "UIWidgetContainerNoResizeTemplate"),st
    end
    test(label.."set changes and GUID registration reset events, scenes and timers",function()
        local f,st=start()
        f:Hide()
        f:RegisterForWidgetSet(22)
        T.eq(f:IsRegisteredForWidgetSet(),false)
        st.capi.set({uiWidgets={sets={[22]={layoutDirection=0,verticalPadding=6},[23]={layoutDirection=0,verticalPadding=1}}}})
        f:RegisterForWidgetSet(22,nil,nil,{unit="Player-1",isGuid=true})
        T.ok(f:IsShown() and f:IsRegisteredForWidgetSet(22) and f:IsEventRegistered("UPDATE_UI_WIDGET"))
        T.eq(f.verticalAnchorYOffset,6)
        T.ok(f.attachedUnitIsGuid and UIWidgetManager.registeredWidgetContainers[f])
        f:SetModelScenesShown(false)
        T.ok(not f.FrontModelScene:IsShown() and not f.BackModelScene:IsShown())
        f:RegisterForWidgetSet(22,nil,nil,"target")
        T.eq(f.attachedUnit,"Player-1")
        f:RegisterTimerWidget(5,{widgetType=1})
        f:RegisterTimerWidget(5,{widgetType=1})
        T.eq(f.numTimers,1)
        local ticker=f.ticker
        f:RegisterForWidgetSet(23,nil,nil,"target")
        T.ok(ticker:IsCancelled())
        T.eq(f.attachedUnit,"target")
        T.eq(f.attachedUnitIsGuid,false)
        f:UnregisterForWidgetSet()
        T.eq(f.attachedUnit,nil)
        T.ok(not f:IsShown() and not f:IsEventRegistered("UPDATE_ALL_UI_WIDGETS"))
        T.eq(UIWidgetManager.registeredWidgetContainers[f],nil)
    end)
    test(label.."stock status bar shows live values and suppresses hidden entries",function()
        local f,st=start()
        local kind=Enum.UIWidgetVisualizationType.StatusBar
        local bar={widgetID=12,widgetType=kind,widgetSetID=22,visualization={orderIndex=1,widgetSizeSetting=0,
            layoutDirection=Enum.UIWidgetLayoutDirection.Vertical,text="Progress",textFontType=Enum.UIWidgetFontType.Normal,
            textSizeType=Enum.UIWidgetTextSizeType.Standard14Pt,barMin=0,barMax=100,barValue=35,
            barValueTextType=Enum.StatusBarValueTextType.ValueOverMaxNormalized,fillMinOpacity=Enum.WidgetOpacityType.Zero,
            fillMaxOpacity=Enum.WidgetOpacityType.OneHundred,colorTint=Enum.StatusBarColorTintValue.Green}}
        local hidden={widgetID=13,widgetType=Enum.UIWidgetVisualizationType.CaptureBar,widgetSetID=22,
            visualization={shownState=Enum.WidgetShownState.Hidden}}
        st.capi.set({uiWidgets={bar,hidden}})
        T.ok(UIWidgetManager:GetWidgetTypeInfo(hidden.widgetType))
        f:RegisterForWidgetSet(22,nil,function(w) w.Bar:SetStatusBarTexture("test") end)
        T.eq(f:GetNumWidgetsShowing(),1)
        local w=f.widgetFrames[12]
        T.eq(w.Label:GetText(),"Progress")
        T.eq(w.Bar:GetValue(),35)
        bar.visualization.barValue=62
        st.capi.set({uiWidgets=bar})
        f:OnEvent("UPDATE_UI_WIDGET",bar)
        T.eq(w.Bar:GetValue(),62)
        f:UnregisterForWidgetSet()
    end)
    test(label.."unit-specific visualization, order ties, timed refresh and pooled removal",function()
        local f,st=start()
        local kind=Enum.UIWidgetVisualizationType.StatusBar
        local function row(id,order)
            return {widgetID=id,widgetSetID=22,widgetType=kind,visualization={orderIndex=99},
                unitVisualizations={target={widgetTag="goal",orderIndex=order,hasTimer=id==5}}}
        end
        local rows={row(7,2),row(6,1),row(5,1)}
        st.capi.set({uiWidgets=rows})
        local template={frameType="FRAME",frameTemplate="UIWidgetTemplateStatusBar"}
        UIWidgetManager:RegisterWidgetVisTypeTemplate(kind,template,error)
        local order,acquired,effects,resets={},0,0,0
        local function layout(_,sorted)
            order={}
            for i,w in ipairs(sorted) do order[i]=w.widgetID end
        end
        local function init(w)
            w.setupCalls=0
            function w:Setup(data) self.setupCalls=self.setupCalls+1; self.orderIndex=data.orderIndex end
            function w:ApplyEffects() effects=effects+1 end
            function w:OnAcquired() acquired=acquired+1 end
            function w:OnReset() resets=resets+1 end
            function w:AnimOut() f:RemoveWidget(self.widgetID) end
        end
        f:RegisterForWidgetSet(22,layout,init,"target")
        T.same(order,{5,6,7})
        T.ok(f:HasAnyWidgetsShowing())
        T.eq(f:GetNumWidgetsShowing(),3)
        local tags={}
        for _,widget in UIWidgetManager:EnumerateWidgetsByWidgetTag("goal") do tags[widget.widgetID]=true end
        T.same(tags,{[5]=true,[6]=true,[7]=true})
        local timed=f.widgetFrames[5]
        f:OnEvent("UPDATE_UI_WIDGET",{widgetID=5,widgetType=kind,widgetSetID=22,unit="focus"})
        T.eq(timed.setupCalls,1)
        st.advance(1)
        T.eq(timed.setupCalls,2)
        T.eq(acquired,3)
        T.eq(effects,3)
        st.capi.set({uiWidgets={rows[1]}})
        f:OnEvent("UPDATE_ALL_UI_WIDGETS")
        T.same(order,{7})
        T.eq(resets,2)
        T.eq(f.ticker,nil)
        T.eq(timed:GetParent(),nil)
        f:UnregisterForWidgetSet()
        T.eq(resets,3)
        T.eq(UIWidgetManager.processingUnit,nil)
    end)
    test(label.."resize dispatch and default layout restore horizontal children",function()
        local f,st=start("UIWidgetContainerTemplate")
        st.capi.set({uiWidgets={sets={[2]={layoutDirection=Enum.UIWidgetSetLayoutDirection.Vertical,verticalPadding=3}}}})
        f:RegisterForWidgetSet(2)
        f:MarkDirtyLayout()
        T.ok(f:NeedsOnUpdate())
        f:GetScript("OnUpdate")(f,0)
        T.eq(f:NeedsOnUpdate(),false)
        local d=Enum.UIWidgetLayoutDirection
        local widgets={}
        for i,dir in ipairs({d.Horizontal,d.Horizontal,d.HorizontalForceNewRow,d.Vertical,d.Overlap}) do
            local w=CreateFrame("Frame",nil,f)
            w.layoutDirection=dir
            w:SetSize(20,10)
            widgets[i]=w
        end
        DefaultWidgetLayout(f,widgets,true)
        local row=widgets[1]:GetParent()
        T.ok(row~=f and row==widgets[2]:GetParent() and row~=widgets[3]:GetParent())
        local point,relative,other,x=widgets[2]:GetPoint(1)
        T.same({point,other,x},{"LEFT","RIGHT",2})
        T.eq(relative,widgets[1])
        T.eq(select(2,widgets[4]:GetPoint(1)),widgets[3]:GetParent())
        T.eq(select(3,widgets[5]:GetPoint(1)),"TOP")
        DefaultWidgetLayout(f,{},true)
        T.eq(widgets[1]:GetParent(),f)
        T.eq(#row.childWidgets,0)
        f:UnregisterForWidgetSet()
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="party member gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        st.character.set({group={type="party",members={{name="Ash",guid="A",role="HEALER"}}}})
        local f=CreateFrame("Button",nil,UIParent,"PartyMemberFrameTemplate")
        f.layoutIndex=1
        return f,st
    end
    test(label.."party setup links units, registers events and restores player art",function()
        local f=start()
        f:Setup()
        T.ok(f.initialized and f:IsShown())
        T.eq(f:GetUnit(),"party1")
        T.eq(f.PetFrame.unit,"partypet1")
        T.eq(f.ManaBar.unit,"party1")
        T.ok(f:IsEventRegistered("UNIT_AURA"))
        T.eq(f:IsEventRegistered("UNIT_ENTERED_VEHICLE"),client=="forever")
        f:ToVehicleArt("Natural")
        T.eq(f:GetUnit(),"party1")
        T.eq(f.ManaBar.unit,"partypet1")
        T.eq(f.PetFrame.unit,"party1")
        f:UpdateMember()
        T.eq(f.state,"player")
        T.eq(f.ManaBar.unit,"party1")
        if client=="forever" then
            f:OnEvent("GROUP_ROSTER_UPDATE")
            T.eq(f.PartyMemberOverlay.RoleIcon:GetAtlas(),"roleicon-tiny-healer")
            T.eq(f.HealthBarContainer:GetWidth(),70)
            f:ToCharacterStyleArt()
            T.eq(f.HealthBarContainer:GetWidth(),71)
            T.eq(select(4,f.Name:GetPoint(1)),48)
            T.eq(f.ManaBar:GetWidth(),70)
        end
    end)
    test(label.."portrait pulses at twenty percent and handles death and disconnect",function()
        local f=start()
        f:Setup()
        local bar=client=="era" and f.HealthBar or f.HealthBarContainer.HealthBar
        bar:SetMinMaxValues(0,100)
        bar:SetValue(20)
        T.eq(f.unitHPPercent,.2)
        T.eq(select(2,f.Portrait:GetVertexColor()),0)
        f:OnUpdate(.25)
        T.eq(f.Portrait:GetAlpha(),191/255)
        f:OnUpdate(.3)
        T.eq(f.statusSign,1)
        H.stub(_G,"UnitIsDead",function(unit) return unit=="party1" end)
        bar:SetValue(0)
        T.eq(f.Portrait:GetVertexColor(),89/255)
        H.stub(_G,"UnitIsConnected",function() return false end)
        f:UpdateOnlineStatus()
        T.eq(bar:GetValue(),client=="era" and 100 or 0)
        T.ok(f.PartyMemberOverlay.Disconnect:IsShown() and not f.PetFrame:IsShown())
    end)
    test(label.."other party and voice icons track phase events",function()
        local f=start()
        f.unit="party1"
        local voice=CreateFrame("Button",nil,UIParent)
        H.stub(_G,"UnitInOtherParty",function() return true end)
        f:UpdateNotPresentIcon()
        f:VoiceActivityNotificationCreatedCallback(voice)
        T.eq(voice:GetParent(),f)
        T.eq(f:GetAlpha(),.6)
        T.eq(select(2,voice:GetPoint(1)),f.NotPresentIcon)
        H.stub(_G,"UnitInOtherParty",function() return false end)
        f:OnEvent("UNIT_OTHER_PARTY_CHANGED","party2")
        T.eq(f:GetAlpha(),.6)
        f:OnEvent("UNIT_OTHER_PARTY_CHANGED","party1")
        T.eq(f:GetAlpha(),1)
        T.eq(select(2,voice:GetPoint(1)),f)
    end)
    test(label.."aura deltas release debuff buttons and clear the tooltip",function()
        local f=start()
        f:Setup()
        f.showBuffs=false
        f:UpdateAuras({addedAuras={{auraInstanceID=42,spellId=41,name="Test",isBossAura=true,isHarmful=true,icon=42,applications=3}}})
        T.ok(f.debuffs[42])
        T.eq(f.AuraFramePool:GetNumActive(),1)
        PartyMemberBuffTooltip:UpdateTooltip(f)
        T.eq(PartyMemberBuffTooltip:GetID(),1)
        T.ok(PartyMemberBuffTooltip:IsShown())
        f:UpdateAuras({removedAuraInstanceIDs={42}})
        T.eq(f.AuraFramePool:GetNumActive(),0)
        PartyMemberBuffTooltip:UpdateTooltip(f)
        T.eq(PartyMemberBuffTooltip:IsShown(),false)
    end)
    test(label.."stock party pool hides vacant slots and responds to roster loss",function()
        local _,st=start()
        local party=PartyFrame
        T.ok(party:ShouldShow())
        party:OnShow()
        T.eq(party.PartyMemberFramePool:GetNumActive(),MAX_PARTY_MEMBERS)
        T.ok(party.MemberFrame1:IsShown() and not party.MemberFrame2:IsShown())
        if client=="forever" then T.eq(party:GetPartyMemberFrame(1),party.MemberFrame1) end
        st.character.set({group=false})
        party:UpdatePartyFrames()
        T.ok(not party.MemberFrame1:IsShown())
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="popup edit gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
    end
    test(label.."stock owner, callback data, instructions and repeated secure text clears",function()
        start()
        T.eq(StaticPopup1EditBox:GetOwningDialog(),StaticPopup1)
        T.eq(StaticPopup1EditBox:GetOwningDialogInfo(),nil)
        T.eq(StaticPopup1:GetButton1():GetOwningDialog(),nil)
        local data,events={},{}
        local function record(event)
            return function(box,arg)
                T.eq(arg,data)
                events[#events+1]=event..box:GetText()
            end
        end
        local info={text="Name",button1="OK",hasEditBox=true,editBoxInstructions="Name here",editBoxSecureText=true,
            editBoxWidth=170,maxLetters=12,countInvisibleLetters=true,EditBoxOnTextChanged=record("change:"),
            EditBoxOnEnterPressed=record("enter:"),EditBoxOnEscapePressed=record("escape:")}
        StaticPopupDialogs.TEST_EDIT=info
        local d=StaticPopup_Show("TEST_EDIT",nil,nil,data)
        local e=d:GetEditBox()
        T.eq(e:GetOwningDialog(),d)
        T.eq(e:GetOwningDialogInfo(),info)
        T.eq(d.Text:GetOwningDialogData(),data)
        T.eq(e.Instructions:GetText(),"Name here")
        T.eq(e:GetMaxLetters(),12)
        T.eq(e:GetWidth(),170)
        T.ok(e:IsSecureText() and e.Instructions:IsShown())
        e:SetText("Ash")
        e:GetScript("OnEnterPressed")(e)
        e:GetScript("OnEscapePressed")(e)
        T.same(events,{"change:Ash","enter:Ash","escape:Ash"})
        T.ok(not e.Instructions:IsShown())
        e:SetAttribute("other",true)
        T.eq(e:GetText(),"Ash")
        e:ClearText()
        T.ok(e.Instructions:IsShown() and not e:IsSecureText())
        e:SetText("Again")
        e:SetSecureText(true)
        d:Hide()
        T.eq(e:GetText(),"")
        T.eq(e:GetAttribute("clear-editbox"),true)
        T.eq(e:IsSecureText(),false)
        local data2={}
        local nextDialog=StaticPopup_Show("TEST_EDIT",nil,nil,data2)
        T.eq(nextDialog,d)
        T.eq(e:GetOwningDialogData(),data2)
        e:SetOwningDialog(nil)
        T.eq(e:GetOwningDialogInfo(),nil)
        T.eq(e:GetOwningDialogData(),nil)
    end)
    test(label.."autocomplete consumes text and enter before definition callbacks",function()
        start()
        local count=0
        local function hit() count=count+1 end
        StaticPopupDialogs.TEST_AUTO={text="Type",hasEditBox=true,button1="OK",autoCompleteSource=function() end,
            autoCompleteArgs={7},EditBoxOnTextChanged=hit,EditBoxOnEnterPressed=hit}
        local e=StaticPopup_Show("TEST_AUTO"):GetEditBox()
        T.ok(e.hasAutoComplete)
        T.eq(e.autoCompleteParams[1],7)
        H.stub(_G,"AutoCompleteEditBox_OnTextChanged",function(box,userInput) T.eq(box,e); return userInput end)
        H.stub(_G,"AutoCompleteEditBox_OnEnterPressed",function() return true end)
        e:GetScript("OnTextChanged")(e,true)
        e:GetScript("OnEnterPressed")(e)
        T.eq(count,0)
        e:SetText("ok")
        T.eq(count,1)
        T.ok(not e.Instructions:IsShown())
    end)
    test(label.."standalone nested money field finds its containing dialog",function()
        start()
        local called
        StaticPopupDialogs.TEST_NESTED={text="Gold",button1="OK",EditBoxOnEnterPressed=function(_,data) called=data end}
        local d=StaticPopup_Show("TEST_NESTED",nil,nil,12)
        local parent=CreateFrame("Frame",nil,d)
        if client=="forever" then parent=CreateFrame("Frame",nil,parent) end
        local input=CreateFrame("EditBox",nil,parent)
        StaticPopupEditBoxMixin.OnEnterPressed(input)
        T.eq(called,12)
    end)
    if client=="forever" then
        test(label.."confirmation uses keyboard matching, cancel and narration",function()
            start()
            H.stub(InputUtil,"IsMKBUIEnabled",function() return true end)
            local accepted=0
            StaticPopupDialogs.TEST_CONFIRM={text="Confirm",subText="Erase record",button1="OK",confirmationString="YES",
                OnShow=function() end,OnAccept=function() accepted=accepted+1 end}
            local d=StaticPopup_Show("TEST_CONFIRM")
            local e=d:GetEditBox()
            T.eq(e:IsShown(),true)
            T.eq(e:HasFocus(),true)
            e:SetText("n")
            T.ok(not d:GetButton1():IsEnabled())
            e:GetScript("OnEscapePressed")(e)
            T.ok(not d:IsShown())
            d=StaticPopup_Show("TEST_CONFIRM")
            e=d:GetEditBox()
            e:SetText("yes")
            T.ok(d:GetButton1():IsEnabled())
            e:GetScript("OnEnterPressed")(e)
            T.eq(accepted,1)
            local m=StaticPopupDialogNarrationMixin
            T.ok(m.NarrationShouldIgnoreFocus(d))
            T.eq(m.NarrationGetContext(d),NARRATION_REGION_TYPE_DIALOG)
            T.eq(m.NarrationGetDescription(d),"Erase record")
            d.SubText:SetText("")
            T.eq(m.NarrationGetDescription(d),nil)
            local special=CreateFrame("Frame",nil,UIParent)
            StaticPopupSpecial_Show(special)
            UIPanelStaticPopupSpecialCloseButton_OnClick(CreateFrame("Button",nil,special))
            T.ok(not special:IsShown())
        end)
    else
        test(label.."death popup follows hardcore game rule",function()
            start()
            H.stub(C_GameRules,"IsHardcoreActive",function() return false end)
            T.eq(GetDeathStaticPopup(),"DEATH")
            H.stub(C_GameRules,"IsHardcoreActive",function() return true end)
            T.eq(GetDeathStaticPopup(),"HARDCORE_DEATH")
        end)
    end
end

for _,client in ipairs({"era","forever"}) do
    local label="accessibility gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."spinner contrast toggles a single proportional shadow",function()
        start()
        local atlas=C_Texture.GetAtlasInfo
        H.stub(C_Texture,"GetAtlasInfo",function(key)
            if key=="Spinner_Ring" then return {width=142} end
            if key=="Spinner_Shadow" then return {width=201} end
            return atlas(key)
        end)
        local f=CreateFrame("Frame",nil,UIParent,"SpinnerTemplate")
        f:UpdateTheme(false)
        local shadow=f.Shadow
        T.ok(shadow and shadow:IsShown())
        T.eq(shadow:GetAtlas(),"Spinner_Shadow")
        T.ok(math.abs(shadow:GetWidth()-201)<1e-6)
        f:Hide()
        T.eq(f:GetScript("OnSizeChanged"),nil)
        f.shadowAlpha=.8
        f:Show()
        T.eq(shadow:GetAlpha(),.8)
        f:SetSize(71,142)
        f:GetScript("OnSizeChanged")(f,71,142)
        T.ok(math.abs(shadow:GetWidth()-100.5)<1e-6)
        f:SetDesaturated(true)
        T.ok(f.Ring:IsDesaturated() and f.Sparks:IsDesaturated() and shadow:IsDesaturated())
        f:UpdateTheme(true)
        T.ok(not shadow:IsShown())
        f:UpdateTheme(false)
        T.eq(f.Shadow,shadow)
        local other=CreateFrame("Frame",nil,UIParent,"SpinnerWithShadowTemplate")
        T.ok(other.Shadow:IsShown())
    end)
    test(label.."registered templates honor scale weights, height opt-in and width limits",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent,"UserScaledFrameTemplate")
        T.eq(TextSizeManager.registeredObjects[f],f)
        f.baseWidth,f.maxWidth,f.baseHeight=100,115,20
        f.useScaleWeight,f.scaleWeight=true,.5
        TextSizeManager:UpdateRegisteredObjects(1.5)
        T.eq(f:GetWidth(),client=="era" and 125 or 115)
        T.eq(f:GetHeight(),30)
        f.useScaleWeightForHeight=true
        f:SetDesiredWidth(60)
        T.eq(f:GetDesiredWidth(),60)
        T.eq(f:GetWidth(),60*TextSizeManager:GetWeightedScale(TextSizeManager:GetScale(),f))
        T.eq(f:GetScaledDesiredHeight(1.5),25)
        T.eq(f:GetScaledDesiredDimension("width",nil,1.5),nil)
        f.desiredWidth=40
        f:UpdateWidth()
        T.eq(f:GetWidth(),40*TextSizeManager:GetWeightedScale(TextSizeManager:GetScale(),f))
    end)
    test(label.."preview callbacks read the latest setting and control visibility",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent)
        Mixin(f,AccessibilitySettingsPreviewMixin)
        f:Hide()
        f:SetScript("OnShow",f.OnShow)
        local initializer,value={},1
        f:SetValueAccessor(function() return value end)
        function f:UpdatePreview(v) self.seen=v end
        f:RegisterWithSettingInitializer(initializer)
        initializer.OnShow()
        T.eq(f.seen,1)
        initializer.OnHide()
        T.ok(not f:IsShown())
        value=1.4
        initializer.OnShow()
        T.eq(f.seen,1.4)
    end)
    test(label.."theme lifecycle follows client contrast support",function()
        local st=start()
        local f=CreateFrame("UIThemeContainerFrame",nil,UIParent)
        f:Hide(); f:Show()
        if client=="era" then
            T.ok(st.clientHooks["UIThemeContainerMixin.UpdateTheme"])
            T.ok(not f:IsEventRegistered("CVAR_UPDATE"))
            return
        end
        T.ok(f:IsEventRegistered("CVAR_UPDATE") and f:IsEventRegistered("VARIABLES_LOADED"))
        local a,b=f:CreateFontString(),f:CreateFontString()
        local child={calls=0,UpdateTheme=function(self,dark) self.dark=dark; self.calls=self.calls+1 end}
        local texture=f:CreateTexture()
        f:RegisterFontStrings(a,b)
        f:RegisterFontString(a)
        f:RegisterFrames(child)
        f:RegisterFrame(child)
        f:RegisterBackgroundTexture(texture)
        local handler=f:GetScript("OnEvent")
        handler(f,"CVAR_UPDATE","unrelated","4")
        T.eq(child.calls,0)
        handler(f,"CVAR_UPDATE","questTextContrast","4")
        T.ok(child.dark)
        T.eq(child.calls,1)
        T.eq(a:GetTextColor(),W.widgetColor(STONE_MATERIAL_TEXT_COLOR:GetRGB())[1])
        T.eq(texture:GetAtlas(),QuestTextContrast.GetDefaultBackgroundAtlas())
        handler(f,"VARIABLES_LOADED")
        T.eq(child.dark,QuestTextContrast.UseLightText(f:GetCVarValue()))
        f:UpdateTheme(0)
        T.eq(b:GetTextColor(),W.widgetColor(PARCHMENT_MATERIAL_TEXT_COLOR:GetRGB())[1])
        f:Hide()
        T.ok(not f:IsEventRegistered("CVAR_UPDATE") and not f:IsEventRegistered("VARIABLES_LOADED"))
    end)
    if client=="forever" then
        test(label.."fit button sizes both insets and recursive height counts contributing font regions",function()
            start()
            local b=CreateFrame("Button",nil,UIParent,"SocialUIActionButtonTemplate")
            b.Text.GetUnboundedStringWidth=function() return 180 end
            b:SetText("Join")
            b:OnTextScaleUpdated(1.5,b)
            T.eq(b.Text:GetText(),"Join")
            T.eq(b:GetDesiredWidth(),150)
            T.eq(b:GetWidth(),225)
            T.eq(select(4,b.Text:GetPoint(1)),22.5)
            T.eq(select(4,b.Text:GetPoint(2)),-22.5)
            local f=CreateFrame("Frame",nil,UIParent,"UserScaledFrameByHeightTemplate")
            local child=CreateFrame("Frame",nil,f)
            f.additionalHeight,child.additionalHeight=5,3
            for _,frame in ipairs({f,child}) do
                local text=frame:CreateFontString()
                text.heightContributing=true
                text:SetFontHeight(16)
                frame:CreateFontString():SetFontHeight(44)
            end
            TextSizeManager:UpdateRegisteredObjects(1)
            T.eq(f:GetHeight(),40)
        end)
        test(label.."font preview and screen flash setting use registered values and tags",function()
            start()
            SettingsPanel:Show()
            local panel=SettingsPanel.AccessibilityFontPreview
            local fonts=TextSizeManager:GetFonts()
            H.stub(fonts,"UserScaledFontHeader",{baseHeight=16})
            H.stub(fonts,"UserScaledFontBody",{baseHeight=12})
            panel:SetValueAccessor(function() return 1.5 end)
            local init={}
            panel:RegisterWithSettingInitializer(init)
            init.OnShow()
            T.eq(panel.TitleText:GetFontHeight(),24)
            T.eq(panel.BodyText:GetFontHeight(),18)
            init.OnHide()
            local cat,layout=Settings.RegisterVerticalLayoutCategory("Accessibility Test")
            AccessibilityOverrides.CreatePhotosensitivitySetting(cat)
            local tags=layout:GetInitializers()[1].searchTags
            T.eq(tags[#tags-1],ALTERNATE_SCREEN_EFFECTS_SEARCH_TAG:upper())
            T.eq(tags[#tags],MOTION_SICKNESS_CHECKBOX:upper())
        end)
    end
end

do
    local label="stable model gaps: forever "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        st.capi.set({stable={atMaster=true,[2]={petNumber=8,name="Wolf",specialization=STABLE_PET_SPEC_FEROCITY,
            displayID=42,uiModelSceneID=1}},modelInfo={scenes={{modelSceneType=1,modelCameraIDs={1},modelActorsIDs={1}}},
            actors={{modelActorID=1,position={x=1,y=1,z=1},yaw=0,pitch=0,roll=0,scriptTag="pet"}},
            cameras={{cameraType="OrbitCamera",target={x=1,y=2,z=3},zoomedTargetOffset={x=0,y=0,z=2},
                yaw=0,pitch=0,roll=0,zoomedYawOffset=0,zoomedPitchOffset=0,zoomedRollOffset=0,
                minZoomDistance=4,maxZoomDistance=12,zoomDistance=8,flags=0}}}})
        T.eq(st.installedFrom["StablePetModelSceneMixin.AcquireActor"],st.installedFrom["PanningModelSceneMixin.AcquireActor"])
        T.eq(st.inheritedFrom["StablePetModelSceneMixin.AcquireActor"],"PanningModelSceneMixin.AcquireActor")
        T.eq(st.inheritedFrom["StablePetModelSceneMixin.OnMouseDown"],nil)
        return PetStableFrame.modelScene,C_StableInfo.GetStablePetInfo(2)
    end
    test(label.."stock controls use a panning scene and wait for model load",function()
        local s,pet=start()
        T.eq(s:GetObjectType(),"ModelScene")
        T.eq(s.ControlFrame.modelScene,s)
        T.eq(s.TransitionToModelSceneID,PanningModelSceneMixin.TransitionToModelSceneID)
        s:SetPet(pet)
        T.eq(s:GetModelSceneID(),1)
        T.eq(s:GetNumActiveActors(),1)
        T.ok(s:HasActiveCamera())
        local actor=s:GetActorByTag("pet")
        T.ok(not actor:IsShown())
        T.eq(actor:GetDisplayInfo(),42)
        actor:OnModelLoaded()
        T.ok(actor:IsShown())
        T.eq(s.Background:GetAtlas(),"hunter-stable-bg-art_ferocity")
        pet.displayID,pet.specialization=48,STABLE_PET_SPEC_TENACITY
        s:SetPet(pet)
        T.eq(s:GetActorByTag("pet"),actor)
        T.eq(actor:GetDisplayInfo(),48)
        T.ok(not actor:IsShown())
        T.eq(s.Background:GetAtlas(),"hunter-stable-bg-art_tenacity")
        s:ClearScene()
        T.eq(s:GetNumActiveActors(),0)
        T.ok(not s:HasActiveCamera())
    end)
    test(label.."invalid scenes and unlisted specialties leave the current backdrop intact",function()
        local s=start()
        s:SetPet(nil)
        T.eq(s.Background:GetAtlas(),"ui-stables-pet-model-bg")
        local pet={uiModelSceneID=99,displayID=15,specialization=STABLE_PET_SPEC_CUNNING}
        s.PetInfo={SetPet=function(self,data) self.last=data end}
        s:SetPet(pet)
        T.eq(s.PetInfo.last,pet)
        T.eq(s:GetNumActiveActors(),0)
        s:UpdateBackgroundForPet({})
        T.eq(s.Background:GetAtlas(),"hunter-stable-bg-art_cunning")
    end)
    test(label.."right click clears only pet cursors and preserves mouse button state",function()
        local s=start()
        C_StableInfo.PickupStablePet(2)
        s:GetScript("OnMouseDown")(s,"LeftButton")
        T.eq(GetCursorInfo(),"pet")
        T.ok(s:IsLeftMouseButtonDown())
        s:GetScript("OnMouseDown")(s,"RightButton")
        T.eq(GetCursorInfo(),nil)
        T.ok(s:IsRightMouseButtonDown())
        s:GetScript("OnMouseUp")(s,"RightButton")
        T.eq(s:IsRightMouseButtonDown(),false)
        H.stub(_G,"GetCursorInfo",function() return "item",42 end)
        H.stub(_G,"ClearCursor",function() error("cleared an item cursor") end)
        s:OnMouseDown("RightButton")
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="edit system controls: "..client.." "
    local function start(kind)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        local f=CreateFrame("Frame",nil,UIParent,"EditMode"..kind.."SystemTemplate")
        f.systemNameString="Test"
        f:SetSize(180,90)
        f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",100,-100)
        f.systemInfo={settings={}}
        f.dirtySettings,f.settingMap={},{}
        local function set(key,value)
            f.settingMap[key]={value=value}
            f.dirtySettings[key]=true
        end
        return f,set,st
    end
    test(label.."action bar grid batches orientation and row changes and skips cached layouts",function()
        local f,set=start("ActionBar")
        local k=Enum.EditModeActionBarSetting
        f.ShouldUpdateGrid,f.CacheGridSettings=ActionBarMixin.ShouldUpdateGrid,ActionBarMixin.CacheGridSettings
        f.minButtonPadding=2
        f.shownButtonContainers={}
        for i=1,4 do
            local c=CreateFrame("Frame",nil,f)
            c:SetSize(20,20)
            f.shownButtonContainers[i]=c
        end
        local layouts,flyouts,dividers=0,0,0
        function f:Layout() layouts=layouts+1 end
        function f:UpdateSpellFlyoutDirection() flyouts=flyouts+1 end
        function f:UpdateDividers() dividers=dividers+1 end
        set(k.Orientation,Enum.ActionBarOrientation.Vertical)
        set(k.NumRows,2)
        set(k.IconPadding,1)
        f:UpdateSystemSetting(k.Orientation,true)
        f:UpdateSystemSetting(k.NumRows,true)
        f:UpdateSystemSetting(k.IconPadding,true)
        T.ok(f:UseSettingAltName(k.NumRows) and f.Selection.isVertical)
        T.eq(layouts,0)
        T.ok(f.gridLayoutDirty and f.dividersDirty and f.barArtDirty)
        f:RefreshGridLayout()
        f:RefreshDividers()
        f:RefreshBarArt()
        T.same({layouts,flyouts,dividers},{1,1,1})
        T.eq(f.shownButtonContainers[1]:GetPoint(1),"TOPLEFT")
        T.eq(f.oldGridSettings.numLaidOutObjects,4)
        f:UpdateGridLayout()
        T.eq(layouts,1)
        f:OnAnyEditModeSystemAnchorChanged()
        T.eq(flyouts,2)
        T.ok(not f:AnySettingsDirty())
    end)
    test(label.."action bar art, scaling and visibility follow settings",function()
        local f,set=start("ActionBar")
        local k=Enum.EditModeActionBarSetting
        local c=CreateFrame("Frame",nil,f)
        f.actionButtons={{container=c,UpdateButtonArt=function(self) self.updated=true end}}
        f.BorderArt,f.ActionBarPageNumber=f:CreateTexture(),f:CreateFontString()
        if client=="era" then f.dynamicEndCaps=true else f.manageEndCaps=true end
        f.dynamicBackgroundArt=true
        function f:ShouldShowBackgroundArt() return not self.hideBarArt end
        function f:SetBackgroundArtShown(show) self.backgroundShown=show end
        function f:UpdateEndCaps(hidden) self.hiddenCaps=hidden end
        function f:UpdateVisibility() self.lastVisibility=self.visibility end
        function f:SetShowGrid(show,reason) self.grid=show; self.reason=reason end
        function f:Layout() self.laidOut=true end
        local function update(key,value) set(key,value); f:UpdateSystemSetting(key,true) end
        update(k.IconSize,125)
        update(k.VisibleSetting,Enum.ActionBarVisibleSetting.InCombat)
        update(k.HideBarScrolling,1)
        update(k.AlwaysShowButtons,1)
        update(k.HideBarArt,1)
        f:RefreshBarArt()
        T.eq(c:GetScale(),1.25)
        T.eq(f.lastVisibility,"InCombat")
        T.eq(f.reason,ACTION_BUTTON_SHOW_GRID_REASON_CVAR)
        T.ok(f.grid and f.actionButtons[1].updated and f.hiddenCaps and f.laidOut)
        T.eq(f.backgroundShown,false)
        T.ok(not f.BorderArt:IsShown() and not f.ActionBarPageNumber:IsShown())
    end)
    test(label.."party controls switch between portrait and compact sizing",function()
        local f,set,st=start("UnitFrame")
        local k,idx=Enum.EditModeUnitFrameSetting,Enum.EditModeUnitFrameSystemIndices
        f.systemIndex=idx.Party
        set(k.FrameSize,125)
        set(k.FrameHeight,50)
        set(k.ShowPartyFrameBackground,1)
        set(k.Opacity,60)
        set(k.UseRaidStylePartyFrames,0)
        T.ok(f:ShouldShowSetting(k.ShowPartyFrameBackground) and not f:ShouldShowSetting(k.FrameHeight))
        f:UpdateSystemSetting(k.FrameSize,true)
        T.eq(f:GetScale(),1.25)
        f:UpdateSystemSetting(k.Opacity,true)
        T.eq(f:GetAlpha(),1)
        set(k.UseRaidStylePartyFrames,1)
        set(k.FrameSize,140)
        set(k.Opacity,60)
        f:UpdateSystemSetting(k.FrameSize,true)
        f:UpdateSystemSetting(k.Opacity,true)
        T.eq(f:GetAlpha(),.6)
        T.eq(f:GetScale(),client=="era" and 1 or 1.4)
        T.eq(f:ShouldShowSetting(k.FrameSize),client=="forever")
        T.ok(not f:ShouldShowSetting(k.ShowPartyFrameBackground) and f:ShouldShowSetting(k.FrameHeight))
        f:UpdateSelectionVerticalState()
        T.ok(f.Selection.isVertical)
        f.systemIndex=idx.Arena
        T.ok(not f:ShouldShowSetting(k.Opacity))
        T.ok(st.clientHooks["EditModeUnitFrameSystemMixin.UpdateSystemSettingShowCastTime"])
    end)
    test(label.."raid flow changes orientation and combined group row limits",function()
        local f,set=start("UnitFrame")
        local k,group=Enum.EditModeUnitFrameSetting,Enum.RaidGroupDisplayType
        f.systemIndex=Enum.EditModeUnitFrameSystemIndices.Raid
        set(k.RaidGroupDisplayType,group.CombineGroupsVertical)
        set(k.RowSize,8)
        set(k.DisplayBorder,1)
        set(k.SortPlayersBy,Enum.SortPlayersBy.Alphabetical)
        T.ok(f:UseCombinedGroups() and f:UseSettingAltName(k.RowSize))
        T.ok(f:ShouldShowSetting(k.SortPlayersBy) and not f:ShouldShowSetting(k.DisplayBorder))
        f:UpdateSystemSetting(k.RowSize,true)
        local box=CompactRaidFrameContainer
        T.eq(box.flowOrientation,"vertical")
        T.eq(box.flowMaxPerLine,8)
        local filters=0
        H.stub(_G,"CompactRaidFrameManager_UpdateFilterInfo",function() filters=filters+1 end)
        set(k.RaidGroupDisplayType,group.SeparateGroupsHorizontal)
        f:UpdateSystemSetting(k.RaidGroupDisplayType,true)
        T.eq(filters,1)
        T.eq(box.flowOrientation,"horizontal")
        T.eq(box.flowMaxPerLine,5)
        T.ok(f:ShouldShowSetting(k.DisplayBorder) and not f:ShouldShowSetting(k.RowSize))
        f.systemIndex=Enum.EditModeUnitFrameSystemIndices.Pet
        f:AnchorSelectionFrame()
        T.eq(select(4,f.Selection:GetPoint(1)),4)
        T.eq(select(5,f.Selection:GetPoint(2)),6)
        T.ok(f:ShouldResetSettingsDialogAnchors(f))
    end)
end

for _, client in ipairs({"era", "forever"}) do
    local label = "combat config gaps: " .. client .. " "
    local function start()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true,
            gameData=true, level8=true, level9=true, uiSource=H.uiSourceDir(client)})
        st.onUIFailure = function(path) error(path) end
        CURRENT_CHAT_FRAME_ID = 4
        T.ok(ChatConfigFrame)
        local selected = {settings={}, filters={{eventList={}}, {destFlags={}}}}
        H.stub(_G, "CHATCONFIG_SELECTED_FILTER", selected)
        H.stub(Blizzard_CombatLog_Filters, "filters", {selected})
        ChatConfigCombatSettingsFilters.selectedFilter = 1
        return selected.filters[1], selected.filters[2], selected.settings
    end
    test(label .. "source and destination controls honor custom unit filters", function()
        local first, second = start()
        T.eq(COMBAT_CONFIG_MESSAGESOURCES_BY[1].text(), COMBATLOG_FILTER_STRING_ME)
        ChatConfig_UpdateCheckboxes(CombatConfigMessageSourcesDoneBy)
        local pet = CombatConfigMessageSourcesDoneByCheckbox2Check
        T.ok(pet:GetChecked())
        pet:Click()
        T.eq(first.sourceFlags[COMBATLOG_FILTER_MY_PET], false)
        COMBAT_CONFIG_MESSAGESOURCES_TO[7].func(nil, true)
        T.ok(second.destFlags[COMBATLOG_FILTER_UNKNOWN_UNITS])
        T.ok(COMBAT_CONFIG_MESSAGESOURCES_TO[7].checked())
        first.sourceFlags["Player-1"] = false
        ChatConfig_UpdateCheckboxes(CombatConfigMessageSourcesDoneBy)
        T.eq(CombatConfigMessageSourcesDoneByCheckbox1CheckText:GetText(), COMBATLOG_FILTER_STRING_CUSTOM_UNIT)
        T.eq(CombatConfigMessageSourcesDoneByCheckbox1Check:IsEnabled(), false)
        T.eq(CombatConfigMessageSourcesDoneByCheckbox2:IsShown(), false)
        COMBAT_CONFIG_MESSAGESOURCES_TO[3].func(nil, false)
        T.eq(first.destFlags[COMBATLOG_FILTER_FRIENDLY_UNITS], false)
        first.destFlags["Player-2"] = true
        T.ok(COMBAT_CONFIG_MESSAGESOURCES_TO[1].disabled())
        T.ok(COMBAT_CONFIG_MESSAGESOURCES_TO[4].hidden())
        -- With only a destination GUID, the client reads the first filter
        -- but continues writing the second.
        first.sourceFlags = nil
        COMBAT_CONFIG_MESSAGESOURCES_TO[3].func(nil, true)
        T.eq(COMBAT_CONFIG_MESSAGESOURCES_TO[3].checked(), false)
        T.ok(second.destFlags[COMBATLOG_FILTER_FRIENDLY_UNITS])
    end)
    test(label .. "tier toggles retain checked and unchecked subtypes", function()
        local first = start()
        local events = first.eventList
        events.SWING_DAMAGE = true
        ChatConfig_UpdateTieredCheckboxFrame(CombatConfigMessageTypesLeft)
        local group = CombatConfigMessageTypesLeftCheckbox1
        T.ok(group:GetChecked())
        group:Click()
        T.eq(events.SWING_DAMAGE, GRAY_CHECKED)
        T.eq(events.SWING_MISSED, UNCHECKED_DISABLED)
        T.ok(CombatConfigMessageTypesLeftCheckbox1_1:GetChecked())
        T.eq(CombatConfigMessageTypesLeftCheckbox1_2:IsEnabled(), false)
        group:Click()
        T.eq(events.SWING_DAMAGE, true)
        T.eq(events.SWING_MISSED, UNCHECKED_ENABLED)
        T.eq(HasMessageType("SWING_MISSED"), false)
        local miss = CombatConfigMessageTypesLeftCheckbox1_2
        miss:Click()
        T.eq(events.SWING_MISSED, true)
    end)
    test(label .. "aura sharing, spell and client-specific event groups", function()
        local first, _, settings = start()
        local events = first.eventList
        local auras = COMBAT_CONFIG_MESSAGETYPES_LEFT[3].subTypes
        auras[1].func(nil, true)
        auras[1].func(nil, false)
        T.ok(settings.hideBuffs and events.SPELL_AURA_APPLIED)
        auras[2].func(nil, false)
        T.eq(events.SPELL_AURA_APPLIED, false)
        T.ok(events.SPELL_AURA_REFRESH)
        local spells = COMBAT_CONFIG_MESSAGETYPES_RIGHT[1].subTypes
        spells[4].func(nil, true)
        T.ok(events.SPELL_PERIODIC_ENERGIZE)
        T.ok(spells[5].checked())
        spells[5].func(nil, false)
        T.eq(events.SPELL_ENERGIZE, false)
        T.eq(events.SPELL_DRAIN, nil)
        COMBAT_CONFIG_MESSAGETYPES_RIGHT[1].func(nil, true)
        T.eq(events.SPELL_DRAIN, UNCHECKED_ENABLED)
        T.eq(events.SPELL_LEECH, UNCHECKED_ENABLED)
        spells[7].func(nil, true)
        T.ok(events.SPELL_INSTAKILL)
        if client == "era" then
            T.ok(events.SPELL_DURABILITY_DAMAGE_ALL)
            COMBAT_CONFIG_MESSAGETYPES_MISC[5].func(nil, true)
            T.ok(events.UNIT_LOYALTY)
        else
            spells[13].func(nil, true)
            T.ok(events.SPELL_EMPOWER_INTERRUPT)
        end
        COMBAT_CONFIG_MESSAGETYPES_MISC[client == "era" and 4 or 3].func(nil, true)
        T.ok(events.UNIT_DIED and events.UNIT_DISSIPATES)
    end)
end

for _, client in ipairs({"era", "forever"}) do
    test("private aura settings gaps: " .. client .. " defaults, overrides and reset", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true,
            gameData=true, level8=true, level9=true, uiSource=H.uiSourceDir(client)})
        st.onUIFailure = function(path) error(path) end
        for _, name in ipairs({"PrivateAuraAnchorSettingsContainerMixin", "BasePrivateAuraBehaviorMixin",
                "CompactUnitIndividualPrivateAuraAnchorMixin", "ContainerPrivateAuraBehaviorMixin"}) do
            local a = CreateFromMixins(assert(_G[name]))
            local function check(key, field, default, value)
                local get, set = a["Get"..key], a["Set"..key]
                T.eq(get(a), default, name .. ".Get" .. key)
                set(a, value)
                T.eq(a[field], value)
                T.eq(get(a), value)
                set(a, nil)
                T.eq(get(a), default)
            end
            check("AuraOrganizationType", "auraOrganizationType", Enum.RaidAuraOrganizationType.Legacy, 3)
            check("PowerBarUsedHeight", "powerBarUsedHeight", 0, 8)
            if client == "era" then
                check("BorderScale", "borderScale", nil, 1.5)
                check("AuraSize", "auraSize", 11, 0)
                check("CenterDefensiveAuraSize", "centerDefensiveAuraSize", 22, 25)
            else
                check("BuffBorderScale", "buffBorderScale", nil, 1.5)
                check("DebuffBorderScale", "debuffBorderScale", nil, 2)
                check("BuffAuraSize", "buffAuraSize", 11, 0)
                check("DebuffAuraSize", "debuffAuraSize", 11, 14)
                check("BigDefensiveAuraSize", "bigDefensiveAuraSize", 22, 25)
            end
        end
    end)
end

local function visualTest(name, fn)
    test("visual alert gaps: forever " .. name, function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface("forever",".")), widgets=true,
            gameData=true, level8=true, level9=true, uiSource=H.uiSourceDir("forever")})
        st.onUIFailure = function(path) error(path) end
        fn(st)
    end)
end

visualTest("targets sort by priority then creation ID and relevel on removal", function()
    local target = Mixin(CreateFrame("Frame"), VisualAlertTargetMixin)
    T.eq(target:GetReferenceSize(), 32)
    T.eq(target:GetVisualAlertAnchorScale(), 1)
    T.eq(target:GetAlertTargetFrame(), target)
    T.eq(target:GetAlertContainer(), nil)
    target:RemoveAlert({})
    target:SetFrameLevel(20)
    local function attach(priority)
        local alert = Mixin(CreateFrame("Frame"), VisualAlertMixin)
        alert.alertPriority = priority
        alert:SetAlertTarget(target)
        T.eq(alert:GetAlertTargetFrame(), target)
        T.eq(alert:GetParent(), target)
        T.eq(alert:GetAnchorScale(), 1)
        return alert
    end
    local a, b, c = attach(), attach(), attach(-1)
    local list = target:GetAlertContainer()
    T.eq(list, target:GetOrCreateAlertContainer())
    T.eq(list[1], c)
    T.eq(list[2], a)
    T.eq(list[3], b)
    T.eq(b:GetFrameLevel(), 23)
    local id = c:GetAlertID()
    c:ClearAlertTarget()
    T.eq(c:GetAlertTarget(), nil)
    T.eq(c.alertID, nil)
    T.ok(c:GetAlertID() > id)
    T.eq(a:GetFrameLevel(), 21)
    T.eq(#list, 2)
end)

visualTest("toast manager gates display, pause and close", function()
    local m = CreateFromMixins(EventToastManagerFrameMixin)
    local refresh, first, played = 0
    function m:UpdateOnUpdateRegistration() refresh = refresh + 1 end
    function m:DisplayToast(v) first = v end
    m:OnEvent("DISPLAY_EVENT_TOASTS")
    T.eq(first, true)
    local t = Mixin(CreateFrame("Frame"), EventToastAnimationsMixin)
    m.currentDisplayingToast = t
    T.eq(m:IsCurrentlyToasting(), t)
    first = false
    m:OnEvent("DISPLAY_EVENT_TOASTS")
    T.eq(first, false)
    t.hideAnim = {Stop=function() played=false end, Play=function() played=true end,
        anim1={SetStartDelay=function(self,d) self.delay=d end, GetStartDelay=function(self) return self.delay end}}
    t.showAnim = {Finish=function(self) self.finished=true end}
    function t:GetParent() return m end
    m:SetPaused(true)
    T.eq(m:ShouldPause(), true)
    t:SetAlpha(0)
    m:PauseAnimations()
    T.eq(played, nil)
    t:SetAlpha(0.5)
    m:PauseAnimations()
    T.ok(m:AnimationsPaused() and m:AreAnimationsPaused() and t.showAnim.finished)
    T.eq(t:GetAlpha(), 1)
    t:SetSuppressAnimOut(true)
    m:ResumeAnimations()
    T.eq(played, false)
    m:CloseActiveToasts()
    T.eq(played, true)
    T.eq(t.hideAnim.anim1.delay, 0)
    T.eq(t:ShouldSuppressAnimOut(), false)
    T.ok(t.hideAutomatically and m:NeedsOnUpdate())
    T.eq(refresh, 1)
end)

visualTest("alert templates anchor, tint and release on expiry", function()
    for _, key in ipairs({"Flash","MarchingAnts"}) do
        local a = Mixin(CreateFrame("Frame"), VisualAlertBaseMixin, _G["VisualAlert"..key.."BaseMixin"])
        local region = a:CreateTexture()
        a[key == "Flash" and "Glow" or "Flipbook"] = region
        a.vertexColor = CreateColor(0.5, 1, 0, 1)
        a:OnLoad()
        T.eq(region:GetVertexColor(), 128/255)
        local t = Mixin(CreateFrame("Frame"), VisualAlertTargetMixin)
        function t:GetVisualAlertAnchorScale() return 2 end
        a:SetAlertTarget(t)
        T.eq(select(4,a:GetPoint(1)), -16)
        T.eq(select(5,a:GetPoint(2)), -18)
        a:SetManualRelease(true)
        T.eq(a:GetScript("OnUpdate"), nil)
        a.playTime, a.durationSeconds = 0, 1
        a.alertManager = {ReleaseAlert=function(_, frame) frame:ClearAlertTarget() end}
        a:OnUpdate(0.5)
        T.eq(a:GetAlertTarget(), t)
        a:OnUpdate(0.5)
        T.eq(a:GetAlertTarget(), nil)
        T.eq(a:GetScript("OnUpdate"), a.OnUpdate)
    end
end)

visualTest("toast frames pool, anchor widgets and advance on completion", function()
    local m = Mixin(CreateFrame("Frame"), EventToastManagerMixin)
    local shown, released
    m.eventToastPools = {
        GetOrCreatePool=function(_, kind, parent, template)
            T.eq(kind, "Frame")
            T.eq(parent, m)
            T.eq(template, "Example")
            return {Acquire=function() return shown end}
        end,
        ReleaseAll=function() released=true end,
    }
    shown = Mixin(CreateFrame("Frame",nil,m), EventToastManagerNormalMixin)
    T.eq(m:GetToastFrame({frameType="Frame",template="Example"}), shown)
    local widget = CreateFrame("Frame",nil,shown)
    shown.WidgetContainer = widget
    function widget:UnregisterForWidgetSet() self.id=nil end
    function widget:RegisterForWidgetSet(id) self.id=id end
    function m:SetAnimationState(hidden) self.hidden=hidden end
    function m:DisplayNextToast() self.next=true end
    function shown:MarkDirty() self.dirty=true end
    shown.hideParentAnim=true
    shown:Setup({uiWidgetSetID=42})
    T.ok(m.hidden and shown.dirty)
    T.eq(widget.id,42)
    shown:AnchorWidgetFrame(shown)
    T.eq(select(5, widget:GetPoint()), -10)
    shown:OnAnimFinished()
    T.eq(widget.id,nil)
    T.ok(m.next)
    m:ReleaseToasts()
    T.ok(released)
end)

visualTest("banner timing, tint, repeat and reset", function()
    local function group()
        local function step()
            return {
                SetStartDelay=function(self,v) self.start=v end,
                SetEndDelay=function(self,v) self.finish=v end,
                SetDuration=function(self,v) self.duration=v end,
            }
        end
        return {anim1=step(), anim2=step(),
            Play=function(self) self.playing=true end,
            Stop=function(self) self.playing=false end}
    end
    local m = Mixin(CreateFrame("Frame"), EventToastManagerFrameMixin)
    function m:UpdateOnUpdateRegistration() self.updated=true end
    m:UpdateAnchor(7,-50)
    T.eq(select(4,m:GetPoint(1)), 7)
    T.eq(select(5,m:GetPoint(2)), -50)
    for _, key in ipairs({"GLine","GLine2","BlackBG"}) do
        m[key] = m:CreateTexture()
        m[key].grow = group()
    end
    m:SetColorTint({r=0.25,g=0.5,b=1})
    T.eq(m.GLine2:GetVertexColor(), 64/255)
    m:SetColorTint()
    T.eq(m.GLine:GetVertexColor(), 1)
    m:EnableBlackBGAnimation(true)
    m:SetAnimationState(false)
    local t = Mixin(CreateFrame("Frame",nil,m), EventToastAnimationsMixin)
    t.TitleTextMouseOverFrame, t.SubTitleMouseOverFrame = CreateFrame("Frame"), CreateFrame("Frame")
    t:OnLoad()
    t.showAnim, t.hideAnim = group(), group()
    t:PlayBanner()
    T.ok(t.showAnim.playing and m.GLine.grow.playing and m.BlackBG.grow.playing)
    T.eq(m.GLine:GetAtlas(), "levelup-bar-gold")
    T.eq(m.BlackBG:GetAlpha(), 0.6)
    T.eq(m.GLine2.grow.anim1.start, 1.8)
    T.eq(t.showAnim.anim2.start, 1.8)
    T.eq(t.hideAnim.anim1.start, 1.8)
    T.eq(t.hideAnim.anim2.duration, 0.5)
    t:SetAnimInEndDelay(3)
    T.eq(t.showAnim.anim1.finish, 0)
    T.eq(t.showAnim.anim2.finish, 3)
    m:Reset()
    T.ok(m.updated and m.hideAutomatically)
    T.eq(m.BlackBG.grow.playing, false)
    T.eq(m.GLine:IsShown(), false)
    t:SetupSideDisplayToast(false)
    t:SetSkipParentAnim(true)
    t:AnimIn()
    T.eq(t:GetAlpha(), 0)
    T.eq(t.fixedWidth, 230)
    T.eq(t.showAnim.anim1.start, 0.25)
    T.eq(m.GLine.grow.playing, false)
    t:StopBanner()
    T.eq(t:GetAlpha(), 1)
    m.fastHide = group()
    t:OnAnimatedIn()
    T.ok(m.fastHide.playing)
    m.fadeOut = group()
    t.TitleTextMouseOverFrame:GetScript("OnMouseDown")(t.TitleTextMouseOverFrame, "LeftButton")
    T.ok(m.fadeOut.playing)
    m:StopToasting()
    T.eq(m:IsShown(), false)
end)

visualTest("dismissal flags, chat links and weekly reward", function(st)
    local m = Mixin(CreateFrame("Frame"), EventToastManagerFrameMixin)
    local info = {flags=Enum.EventToastFlags.DisableRightClickDismiss}
    m.currentDisplayingToast = {toastInfo=info}
    function m:CloseActiveToasts() self.closed=true end
    m:OnMouseDown("RightButton")
    T.eq(m.closed,nil)
    info.flags=0
    m:OnMouseDown("LeftButton")
    T.eq(m.closed,nil)
    m:OnMouseDown("RightButton")
    T.ok(m.closed)
    T.eq(m:IsShown(),false)
    local chat = {AddMessage=function(self,...) self.msg={...} end}
    m:DisplayToastLink(chat,"")
    T.eq(chat.msg,nil)
    m:DisplayToastLink(chat,"link")
    T.eq(chat.msg[1],"link")
    -- The UI source loader initializes its own chat colors and IDs.
    if st.installedFrom["EventToastManagerFrameMixin.DisplayToastLink"] == "fake_visualalerts.lua" then
        local c = ChatTypeInfo.SYSTEM
        T.same(chat.msg,{"link",c.r,c.g,c.b,c.id})
    end
    local t = Mixin(CreateFrame("Frame",nil,m), EventToastWeeklyRewardUpgradeToastMixin)
    t.Contents = {Title=t:CreateFontString(),SubTitle=t:CreateFontString()}
    function t:AnimIn() self.started=true end
    t:Hide()
    t:ShowToast()
    T.ok(t:IsShown() and t.started and m.shouldAnim)
    T.eq(t.Contents.Title:GetAlpha(),0)
    T.eq(t.Contents.SubTitle:GetAlpha(),0)
end)

local function padBarTest(name,fn)
    test("pad bar gaps: "..name,function()
        T.finally(H.snapshot())
        local dir,source=H.uiSourceDir("forever")
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,
            gameData=true,level8=true,level9=true,uiSource=dir,
            inspectUISource=dir and function(_,env) source=env end})
        st.onUIFailure=function(path) error(path) end
        source=source or _G
        H.stub(source,"GamepadActionBarStyleUtil",{
            ApplyCollapsedActionBarStyle=function(b,n) b.appliedStyle=n b.large=false end,
            ApplyExpandedActionBarStyle=function(b,n) b.large=n end})
        H.stub(source,"InputUtil",{IsGamepadUIEnabled=function() return true end})
        local owner={page=1,showEmptyBars=true,showButtonIcons=true,shouldExpand=true,showHighlight=true}
        function owner:GetParent() return self end
        function owner:GetCurrentPage() return self.page end
        function owner:IsAnyOverrideBarOverridingActionBar() return self.blocked end
        function owner:ShouldUseCompactLayout() return self.compact end
        function owner:GetActiveBar() return self.active end
        local bar=Mixin(CreateFrame("Frame"),GamepadActionBarMixin)
        bar.Left,bar.Right={},{}
        bar.crossbarBackgroundAtlas,bar.identifierIconAtlas="cross","id"
        for _,key in ipairs({"BackgroundFocus","LeftButtonFrame","RightButtonFrame","IdentifierIcon"}) do
            bar[key]=bar:CreateTexture()
        end
        local n=Constants.GamepadActionBarConstants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP
        for i=1,n do
            for _,side in ipairs({bar.Left,bar.Right}) do
                local b=CreateFrame("Button",nil,bar)
                side["ActionButton"..i]=b
                b.ButtonIcon,b.HotKey,b.PermaboundOverlay=b:CreateTexture(),b:CreateFontString(),b:CreateTexture()
                function b:SetButtonIndexOnActionBar(index) self.index=index end
                function b:SetActionBarParent(parent) self.bar=parent end
                function b:HasAction() return self.action end
                function b:GetGamepadPageUnitSlotID() return self.index end
                function b:UpdatePageableGamepadButtonAction(page) self.page=page end
                function b:DesaturateHierarchy(v) self.saturation=v end
                for _,key in ipairs({"UpdateUsable","UpdateState","UpdateFlash","DisableGameplayFeedback","UpdateEmptySlotBackgroundTexture"}) do
                    b[key]=function() b[key.."Count"]=(b[key.."Count"] or 0)+1 end
                end
            end
        end
        bar:OnLoad()
        bar:SetPagingUnitOwner(owner)
        fn(bar,owner,n,source)
    end)
end

padBarTest("load, feedback and focus",function(bar,owner,n,source)
    local b=bar.Right.ActionButton1
    T.eq(bar:GetActionButtonUsingButtonName("slot"..(n+1)),b)
    T.eq(bar:GetActionButtonByIndex(1),bar.Left.ActionButton1)
    T.eq(b.index,n+1)
    T.eq(b.bar,bar)
    T.eq(b:GetAttribute("showgrid"),1)
    b.HotKey:Show()
    T.eq(b.HotKey:IsShown(),false)
    T.eq(b.ButtonIcon:GetWidth(),20)
    T.eq(bar.IdentifierIcon:GetAtlas(),"id")
    T.eq(bar.RightButtonFrame:GetAtlas(),"cross")
    b.PermaboundOverlay:Hide()
    T.same({bar:GetPermaboundState()},{true,false})
    bar:OnEvent("PLAYER_SOFT_ENEMY_CHANGED")
    bar.isGamepadPossessBar=true
    bar:OnEvent("PLAYER_SOFT_ENEMY_CHANGED")
    T.eq(b.UpdateUsableCount,1)
    H.stub(source,"SharedActionButton_RefreshSpellHighlight",function(btn,value) btn.highlight=value end)
    bar:RefreshSpellHighlights()
    bar:SetActionButtonsSaturation(.5)
    bar:UpdateActionButtonsStateAndFlash()
    bar:DisableActionButtonGameplayFeedback()
    bar:UpdateButtonsEmptySlotBackgroundTexture()
    for _,button in ipairs(bar.actionButtons) do
        T.eq(button.highlight,false)
        T.eq(button.saturation,.5)
        T.eq(button.UpdateStateCount,1)
        T.eq(button.UpdateFlashCount,1)
        T.eq(button.DisableGameplayFeedbackCount,1)
        T.eq(button.UpdateEmptySlotBackgroundTextureCount,1)
    end
    bar:SetActionBarShowSetting("show")
    bar:SetShowCheckedStateOnExpand(true)
    T.eq(bar.actionBarShowSetting,"show")
    T.ok(bar.showCheckedStateOnOnExpand)
    bar:HideHighlight()
    bar:ShowHighlight()
    T.eq(b.ButtonIcon:IsShown(),false)
    bar:SetIsActionBarUsableFunc(function() return true end)
    bar:ShowHighlight()
    T.ok(b.ButtonIcon:IsShown() and bar.BackgroundFocus:IsShown())
    T.eq(bar.large,0)
    T.eq(bar:GetFrameLevel(),5)
    b:SetButtonState("PUSHED")
    bar:HideHighlight()
    T.eq(bar:GetFrameLevel(),4)
    T.eq(bar.large,false)
    T.eq(b:GetButtonState(),"NORMAL")
end)

padBarTest("page storage, hardcoded slots and visibility",function(bar,owner,_,source)
    T.ok(bar:IsBarEmpty())
    T.raises(function() bar:IsBarEmptyOnPage(1) end,source==_G and "paging" or "GamepadActionBarMixin.IsBarEmptyOnPage")
    local hard,slot=false,nil
    H.stub(source,"GamepadActionBarBindingUtil",{
        IsStandardGamepadPageNum=function(p) return p==1 end,
        IsBindablePageUnitSlotID=function(i) return i~=hard end,
        GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID=function(p,i) return p*10+i end})
    H.stub(source,"GetActionInfo",function(i) if i==slot then return "spell",23 end end)
    bar:MarkBarAsPageable()
    T.ok(bar:IsBarEmptyOnPage(1))
    slot=12
    T.eq(bar:IsBarEmptyOnPage(1),false)
    hard=1
    T.ok(bar:IsBarEmptyOnPage(2))
    T.eq(bar:IsBarEmpty(),false)
    local lines={}
    H.stub(source,"print",function(s) lines[#lines+1]=s end)
    bar:DebugPrintActionBarButtonInfoForPage(1)
    T.eq(lines[1],"PageUnitSlotID = 1, Hardcoded Action")
    T.eq(lines[2],"PageUnitSlotID = 2, StorageID = 12, spell, 23, nil")
    bar:UpdateDisplayedActionsToPageUnitCurrentPage()
    T.eq(bar.Right.ActionButton1.page,1)
    local function visible(v) bar:RefreshActionBarVisibility() T.eq(bar:IsShown(),v) end
    owner.showEmptyBars=false
    visible(true)
    hard=false
    visible(false)
    bar.Right.ActionButton1.action=true
    visible(true)
    owner.compact=true
    visible(false)
    owner.active=bar
    visible(true)
    owner.blocked=true
    visible(false)
    owner.blocked=false
    owner.page=Constants.GamepadActionBarConstants.GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX
    visible(false)
end)

padBarTest("override changes pages, restores icon and restarts sequences",function(bar,owner,_,source)
    local function seq(playing)
        return {IsPlaying=function(s) return s.playing end,playing=playing,
            Stop=function(s) s.playing=false end,Start=function(s) s.playing=true end,
            Reinitialize=function(s) s.ready=true end}
    end
    local old,new,collapse=seq(true),seq(false),seq(false)
    bar:SetExpandSequence(old)
    bar:SetExpandSequence(new)
    bar:SetCollapseSequence(collapse)
    T.ok(new.playing and not old.playing and not collapse.playing)
    local position="1"
    H.stub(source,"GetCVar",function(k) if k=="position" then return position end end)
    function owner:ActionBarModKeyDownStateCheck() self.checks=(self.checks or 0)+1 end
    function owner:RefreshPageTrackerSpecialPageSlotVisibility() self.refreshed=true end
    function owner:HandleSpecialPageActiveStateChange() self.changed=true end
    local o=Mixin(CreateFrame("Frame"),GamepadOverrideBarMixin)
    o.overrideCVar,o.overrideCVarChangedEvent="position","CVAR_UPDATE"
    function o:InitActionButtons() self.actionButtons={} end
    o:OnLoad()
    o:SetPagingUnitOwner(owner)
    local anchor=CreateFrame("Frame")
    anchor.Bar=bar
    o:SetOverrideMapping(1,function(u) T.eq(u,owner) return anchor end,1)
    o:SetOverrideMapping(2,function() return anchor end,2)
    o:ApplyInitialOverridePositioning()
    T.eq(o:GetActionBarLinkedWithOverrideBar(),bar)
    o:RefreshActionBarVisibility()
    T.eq(o:IsShown(),false)
    local icon=CreateFrame("Frame",nil,bar)
    icon:SetPoint("LEFT",bar,"LEFT",3,4)
    bar.modifierIcon=icon
    o:ActivateOrDeactivateOverrideBar(true)
    T.ok(o:IsOverrideBarActive() and o:IsBarActivelyOverridingActionBar(bar))
    T.eq(icon:GetParent(),o)
    T.eq(bar:IsShown(),false)
    position="2"
    o:OnEvent("CVAR_UPDATE","1","2")
    T.eq(icon:GetParent(),bar)
    T.ok(new.ready and collapse.ready and bar:IsShown())
    o:RefreshActionBarVisibility()
    T.eq(o:IsShown(),false)
    owner.page=2
    o:PageChangeHandler(1)
    T.ok(o:IsShown())
    o:ActivateOrDeactivateOverrideBar(false)
    T.eq(icon:GetParent(),bar)
    T.eq(owner.checks,4)
    T.ok(owner.refreshed and owner.changed)
end)

for _,client in ipairs({"era","forever"}) do
    local function check(name,fn)
        test("setting input gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error("settings input source failed "..path) end
            local cat=Settings.RegisterVerticalLayoutCategory("Test")
            local toggle=Settings.RegisterAddOnSetting(cat,"CT_INPUT","active",{},"boolean","Active",false)
            local amount=Settings.RegisterAddOnSetting(cat,"CT_AMOUNT","amount",{},"number","Amount",2)
            fn(toggle,amount,cat)
        end)
    end
    local function row(template,i)
        local r=CreateFrame("Frame",nil,UIParent,template)
        r.GetElementData=function() return i end
        if template=="SettingsListSectionHeaderTemplate" then
            -- The fake FontString has no native SetTextToFit implementation.
            if H.uiSourceDir(client) then r.Title.SetTextToFit=r.Title.SetText end
        elseif not r.cbrHandles then r:OnLoad() end
        r:Init(i)
        return r
    end
    local function init(template,setting,options)
        return Settings.CreateSettingInitializer(template,Settings.CreateSettingInitializerData(setting,options,"Hint"))
    end
    check("checkbox intercept and disabled alternative",function(toggle)
        local template="SettingsCheckboxControlTemplate"
        local i=init(template,toggle,function() return {{value=false,disabled=true}} end)
        local r=row(template,i)
        i.GetSettingIntercept=function() return function(v) return v end end
        r.Checkbox:Click()
        T.eq(r.Checkbox:GetChecked(),false)
        T.eq(toggle:GetValue(),false)
        toggle:SetValue(true)
        T.ok(r.Checkbox:GetChecked())
        r:EvaluateState()
        T.eq(r.Checkbox:IsEnabled(),false)
        r:Release()
        T.ok(r.cbrHandles:IsEmpty())
        T.eq(r.Checkbox:GetScript("OnClick"),nil)
    end)
    check("slider and combined setting callbacks",function(toggle,amount)
        local options=Settings.CreateSliderOptions(0,10,1)
        local template="SettingsSliderControlTemplate"
        local slider=row(template,init(template,amount,options))
        local r=row("SettingsCheckboxSliderControlTemplate",
            CreateSettingsCheckboxSliderInitializer(toggle,"Enabled","Enable",amount,options,"Amount","Slide"))
        T.eq(r:GetSettings()[2],amount)
        local function enabled(c) return (c.IsSliderEnabled or c.IsEnabled)(c) end
        T.eq(enabled(r.SliderWithSteppers),false)
        if client=="forever" then
            H.stub(SmartNavigation,"GetCurrentButton",function() return r end)
            local keys=r.bindingGroup.promptedBindingsByKey
            keys[GAMEPAD_DPAD_RIGHT][1]:TriggerBinding(1,true)
            T.eq(amount:GetValue(),2)
        end
        toggle:SetValue(true)
        T.ok(enabled(r.SliderWithSteppers))
        if client=="forever" then T.eq(r:NarrationGetDescription(),"Slide") end
        r.SliderWithSteppers:OnStepperClicked(true)
        T.eq(amount:GetValue(),3)
        T.eq(slider.SliderWithSteppers.Slider:GetValue(),3)
        slider:OnSliderValueChanged(7)
        T.eq(r.SliderWithSteppers.Slider:GetValue(),7)
        r:Release()
        slider:Release()
        T.ok(r.cbrHandles:IsEmpty() and slider.cbrHandles:IsEmpty())
    end)
    check("button label, alignment and click requirements",function(toggle)
        local n=0
        local function click() n=n+1 end
        local i=CreateSettingsButtonInitializer("Open",function() return "Map" end,click,"Hint",false)
        i.data.buttonAlignment="RIGHT"
        local r=row("SettingButtonControlTemplate",i)
        T.eq(r.Button:GetText(),"Map")
        T.eq(r.Button:GetPoint(),client=="era" and "LEFT" or "RIGHT")
        r.Button:Click()
        r:Release()
        T.eq(r.Button:GetScript("OnClick"),nil)
        local template="SettingsCheckboxWithButtonControlTemplate"
        i=init(template,toggle)
        i.data.buttonText,i.data.OnButtonClick,i.data.clickRequiresSet="Apply",click,true
        r=row(template,i)
        T.eq(r.Button:IsEnabled(),false)
        r:OnCheckboxValueChanged(true)
        T.ok(r.Button:IsEnabled())
        r.Button:Click()
        T.eq(n,2)
        r:Release()
        T.eq(r.Button:GetScript("OnClick"),nil)
    end)
    check("swatch click, cancel and inverted requirement",function(toggle,_,cat)
        local template="SettingsColorSwatchControlTemplate"
        local color=Settings.RegisterAddOnSetting(cat,"CT_COLOR","color",{},"string","Color","ffff0000")
        local r=row(template,init(template,color))
        local info
        H.stub(ColorPickerFrame,"SetupColorPickerAndShow",function(_,v) info=v end)
        H.stub(ColorPickerFrame,"GetColorRGB",function() return 0,1,0 end)
        H.stub(ColorPickerFrame,"GetPreviousValues",function() return 1,0,0 end)
        r.ColorSwatch:Click()
        T.eq(info.r,1)
        info.swatchFunc()
        T.eq(color:GetValue(),"ff00ff00")
        info.cancelFunc()
        T.eq(color:GetValue(),"ffff0000")
        r:Release()
        T.eq(r.ColorSwatch:GetScript("OnClick"),nil)
        local i=CreateSettingsCheckboxWithColorSwatchInitializer(toggle,"Hint",function() end,true,true)
        r=row("SettingsCheckboxWithColorSwatchControlTemplate",i)
        T.ok(r.ColorSwatch:IsEnabled())
        r:OnCheckboxValueChanged(true)
        T.eq(r.ColorSwatch:IsEnabled(),false)
        r:Release()
        T.eq(r.ColorSwatch:GetScript("OnClick"),nil)
    end)
    check("section header follows text updates on Forever",function()
        local title="A"
        local i=CreateSettingsListSectionHeaderInitializer("Title","Help")
        i.customNameUpdateFunc=function() return title end
        local r=row("SettingsListSectionHeaderTemplate",i)
        T.eq(r.Title:GetText(),client=="era" and "Title" or "A")
        if client=="forever" then
            title="B"
            r:OnEvent("SETTINGS_HEADER_TEXT_UPDATE")
            T.eq(r:NarrationGetName(),"B")
        end
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="item dialogs: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return StaticPopupDialogs
    end
    test(label.."item use, backpack and power choices act only on confirmation",function()
        local rows=start()
        local calls={}
        H.stub(C_Item,"ConfirmOnUse",function() calls.use=true end)
        H.stub(_G,"LoadURLIndex",function(index) calls.index=index end)
        H.stub(_G,"ContainerFrame_SetBackpackForceExtended",function(value) calls.extended=value end)
        rows.CONFIM_BEFORE_USE.OnAccept()
        rows.BACKPACK_INCREASE_SIZE.OnAccept()
        T.eq(calls.use,true)
        T.eq(calls.index,41)
        if client=="era" then
            H.stub(ContainerFrame1,"forceExtended",true)
            rows.BACKPACK_INCREASE_SIZE.OnHide()
            T.ok(calls.extended==false or ContainerFrame1.forceExtended==false)
        end
        for _,key in ipairs({"CONFIRM_AZERITE_EMPOWERED_BIND","CONFIRM_AZERITE_EMPOWERED_SELECT_POWER"}) do
            local selected
            rows[key].OnAccept(nil,{SelectPower=function(...) selected=select("#",...) end})
            T.eq(selected,0)
        end
        local cost,location
        H.stub(_G,"MoneyFrame_Update",function(_,amount) cost=amount end)
        H.stub(_G,"C_AzeriteEmpoweredItem",{ConfirmAzeriteEmpoweredItemRespec=function(loc) location=loc end})
        local r=rows.CONFIRM_AZERITE_EMPOWERED_RESPEC
        local data={respecCost=347,empoweredItemLocation={}}
        r.OnShow(StaticPopup1,data)
        T.eq(cost,347)
        T.eq(location,nil)
        r.OnAccept(nil,data)
        T.eq(location,data.empoweredItemLocation)
        if client=="era" then return end
        r=rows.CONFIRM_AZERITE_EMPOWERED_RESPEC_EXPENSIVE
        local d=StaticPopup1
        local box=d:GetEditBox()
        H.stub(_G,"CONFIRM_AZERITE_EMPOWERED_RESPEC_STRING","Reforge")
        H.stub(d:GetButton1(),"Click",function() r.OnAccept(d,data) end)
        location=nil
        r.OnShow(d,data)
        r.EditBoxOnEnterPressed(box,data)
        T.eq(location,nil)
        box:SetText("Reforge")
        r.EditBoxOnTextChanged(box,data)
        r.EditBoxOnEnterPressed(box,data)
        T.eq(location,data.empoweredItemLocation)
        r.OnHide(d,data)
        T.eq(box:GetText(),"")
    end)
    test(label.."upgrade actions follow the client and delayed purchase uses the live count",function()
        local rows=start()
        local result
        H.stub(_G,"ItemUpgradeFrame",{Update=function() result="update" end,
            UpdateUpgradeItemInfo=function() result="refresh" end,OnConfirm=function() result="confirm" end})
        H.stub(_G,"C_ItemUpgrade",{UpgradeItem=function(count) result=count end})
        local r=rows.CONFIRM_UPGRADE_ITEM
        r.OnAccept()
        T.eq(result,client=="era" and 1 or "confirm")
        r.OnCancel()
        T.eq(result,client=="era" and "update" or "refresh")
        if client=="era" then return end
        H.stub(_G,"CONFIRM_UPGRADE_ITEM","cost %s")
        H.stub(_G,"CONFIRM_UPGRADE_ITEM_BIND","bind %s")
        local d={SetText=function(_,text) result=text end}
        r.OnShow(d,{costString="7"})
        T.eq(result,"bind 7")
        r.OnShow(d,{costString="8",isItemBound=true})
        T.eq(result,"cost 8")
        r=rows.CONFIRM_PURCHASE_ITEM_DELAYED
        H.stub(_G,"BuyMerchantItem",function(i,n) result={i,n} end)
        r.OnShow(d,{confirmationText="Buy?"})
        T.eq(result,"Buy?")
        H.stub(_G,"MerchantFrame",{itemIndex=4,count=6})
        r.OnAccept()
        T.same(result,{4,6})
        H.stub(_G,"AttachGlyphToSpell",function(id) result=id end)
        d.SetFormattedText=function(_,_,...) result={...} end
        for _,key in ipairs({"CONFIRM_GLYPH_PLACEMENT","CONFIRM_GLYPH_REMOVAL"}) do
            local data={id=321,name="a",currentName="b"}
            rows[key].OnShow(d,data)
            T.same(result,key=="CONFIRM_GLYPH_PLACEMENT" and {"a","b"} or {"a"})
            rows[key].OnAccept(d,data)
            T.eq(result,321)
        end
        H.stub(_G,"C_ItemSocketInfo",{CompleteSocketing=function() result="socket" end})
        H.stub(C_Item,"ReplaceTradeskillEnchant",function() result="replace" end)
        rows.BIND_SOCKET.OnAccept()
        T.eq(result,"socket")
        rows.REPLACE_TRADESKILL_ENCHANT.OnAccept()
        T.eq(result,"replace")
    end)
    if client=="forever" then
        test(label.."gamepad deletion, conversion and item tooltip respect cursor and ownership",function()
            local rows=start()
            local result,gamepad,hidden
            H.stub(C_Item,"DeleteItem",function(id) result=id end)
            H.stub(_G,"DeleteCursorItem",function() result="cursor" end)
            H.stub(_G,"ClearCursor",function() result="clear" end)
            H.stub(_G,"CursorHasItem",function() return false end)
            H.stub(InputUtil,"IsGamepadUIEnabled",function() return gamepad end)
            H.stub(_G,"C_Cursor",{GetCursorItem=function() end})
            H.stub(_G,"ConvertItemToBindToAccount",function() result="convert" end)
            H.stub(_G,"ClearPendingBindConversionItem",function() result="cancel" end)
            local d=StaticPopup1
            H.stub(d,"Hide",function() hidden=true end)
            local convert=rows.CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM
            for _,r in ipairs({rows.DELETE_GOOD_ITEM_GAMEPAD,rows.DELETE_GOOD_QUEST_ITEM_GAMEPAD,convert}) do
                gamepad,hidden=true,false
                r.OnUpdate(d)
                T.eq(hidden,false)
                gamepad=false
                r.OnUpdate(d)
                T.eq(hidden,true)
                if r~=convert then
                    d:GetButton1():Enable()
                    r.OnShow(d)
                    T.ok(not d:GetButton1():IsEnabled())
                    r.OnAccept(d,{itemGUID="G"})
                    T.eq(result,"G")
                    r.OnAccept(d)
                    T.eq(result,"cursor")
                    r.OnCancel(d)
                    T.eq(result,"clear")
                    d:GetEditBox():SetText("old")
                    r.OnHide(d)
                    T.eq(d:GetEditBox():GetText(),"")
                end
            end
            convert.OnAccept()
            T.eq(result,"convert")
            convert.OnCancel()
            T.eq(result,"cancel")
            result=nil
            convert.OnHide()
            T.eq(result,"cancel")
            local point
            H.stub(GameTooltip,"SetPoint",function(_,...) point={...} end)
            H.stub(GameTooltip,"SetHyperlink",function(_,link) result=link end)
            H.stub(GameTooltip,"Hide",function() result="hide" end)
            for _,r in ipairs({rows.DELETE_GOOD_ITEM,rows.DELETE_GOOD_ITEM_GAMEPAD}) do
                r.OnHyperlinkEnter(d,"item:2","",d.Text,2,35)
                T.eq(result,"item:2")
                T.eq(point[4],2)
                T.eq(point[5],5)
                r.OnHyperlinkLeave(d)
                T.eq(result,"hide")
                result=nil
                r.OnHyperlinkClick(d)
                T.eq(result,"hide")
            end
        end)
        test(label.."bank deposits recheck cursor identity and money callbacks use the selected bank",function()
            local rows=start()
            local result
            local function record(...) result={...} end
            H.stub(_G,"C_Bank",{CanUseBank=function() return true end,
                WithdrawMoney=function(...) record("withdraw",...) end,
                DepositMoney=function(...) record("deposit",...) end,
                PurchaseBankTab=record,FetchNextPurchasableBankTabData=function() return {tabCost=9} end,
                AutoDepositItemsIntoBank=record})
            H.stub(_G,"MoneyFrame_Update",function(_,cost) result=cost end)
            local data={bankType=4}
            local d=StaticPopup_Show("CONFIRM_BUY_BANK_TAB",nil,nil,data)
            T.eq(result,9)
            rows.CONFIRM_BUY_BANK_TAB.OnAccept(d,data)
            T.same(result,{4})
            d:Hide()
            for _,action in ipairs({"deposit","withdraw"}) do
                local key="BANK_MONEY_"..action:upper()
                d=StaticPopup_Show(key,nil,nil,data)
                d.MoneyInputFrame.copper:SetText("19")
                rows[key].OnAccept(d,data)
                T.same(result,{action,4,19})
                d:Hide()
                T.eq(d.MoneyInputFrame.copper:GetText(),"")
                d=StaticPopup_Show(key,nil,nil,data)
                d.MoneyInputFrame.silver:SetText("2")
                rows[key].EditBoxOnEnterPressed(d.MoneyInputFrame.gold,data)
                T.same(result,{action,4,200})
                T.ok(not d:IsShown())
            end
            local bank=Enum.BankType.Account
            H.stub(_G,"BankFrame",{GetActiveBankType=function() return bank end})
            H.stub(_G,"C_Cursor",{GetCursorItem=function() return {} end})
            H.stub(C_Item,"GetItemGUID",function() return "G" end)
            H.stub(C_Container,"PickupContainerItem",record)
            H.stub(C_Container,"UseContainerItem",record)
            H.stub(_G,"ClearCursor",function() result="cancel" end)
            local loc={GetBagAndSlot=function() return 2,7 end}
            local item={GetItemGUID=function() return "old" end,GetItemLocation=function() return loc end}
            local r=rows.ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM
            r.OnCancel()
            r.OnAccept(d,{itemToDeposit=item,targetItemLocation=loc})
            T.eq(result,"cancel")
            item.GetItemGUID=function() return "G" end
            r.OnAccept(d,{itemToDeposit=item,targetItemLocation=loc})
            T.same(result,{2,7})
            r.OnAccept(d,{itemToDeposit=item})
            T.same(result,{2,7,nil,bank,false})
            rows.ACCOUNT_BANK_DEPOSIT_ALL_NO_REFUND_CONFIRM.OnAccept()
            T.same(result,{bank})
        end)
    end
end

if H.uiSourceDir("forever") then
    test("tutorial display source: main frame and key bindings",function()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.onUIFailure=function(path) error(path) end
        for _,method in ipairs({"TutorialMainFrameMixin.ShowTutorial","TutorialSingleKeyMixin.SetKeyText",
            "TutorialDoubleKeyMixin.SetKeyText"}) do
            T.eq(st.installedFrom[method],"blizzard-ui",method)
        end
        local main=TutorialMainFrameMixin
        T.eq(main.States.Hidden,"hidden")
        T.eq(main.FramePositions.Default,160)
        local frame=Mixin(CreateFrame("Frame"),main)
        frame:CINEMATIC_START()
        T.eq(frame:IsShown(),false)
        frame:CINEMATIC_STOP()
        T.eq(frame:IsShown(),true)
        local function key()
            local box=CreateFrame("Frame")
            box.KeyBind=box:CreateFontString(nil, nil, "GameFontNormal")
            return box
        end
        local first,second=key(),key()
        local container={KeyBind=first,KeyBind1=first,KeyBind2=second,Separator=frame:CreateFontString(nil, nil, "GameFontNormal"),
            Text=frame:CreateFontString(nil, nil, "GameFontNormal"),MarkDirty=function() end}
        local function display(mixin,content)
            local panel=Mixin(CreateFrame("Frame"),mixin)
            panel.ContainerFrame=container
            panel.State=main.States.Hidden
            panel.NextID=1
            function panel:_AnimateIn() end
            T.eq(panel:ShowTutorial(content),1)
            T.eq(container.Text:GetText(),content.text)
            return panel
        end
        local single=display(TutorialSingleKeyMixin,{keyText="Shift",text="Hold"})
        single:SetKeyText("")
        T.eq(first.KeyBind:GetText(),"Shift")
        T.eq(first:GetWidth(),first.KeyBind:GetStringWidth()+31)
        display(TutorialDoubleKeyMixin,{keyText1="A",keyText2="W",separator="or",text="Move"})
        T.eq(first.KeyBind:GetText(),"A")
        T.eq(container.Separator:GetText(),"or")
        T.eq(second.KeyBind:GetText(),"W")
        T.eq(second:GetWidth(),second.KeyBind:GetStringWidth()+31)
    end)

    test("choice templates source: variant artwork and background reuse",function()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
        st.loadPlayerChoiceUI()
        st.onUIFailure=function(path) error(path) end
        local frame=CreateFrame("Frame")
        for _,key in ipairs({"CircleBorder","RarityGlow","ArtworkGlow1","ArtworkGlow2","SwirlBG","GlowBG"}) do
            frame[key]=frame:CreateTexture()
        end
        function frame:GetAtlasDataForRarity()
            return {postfixData={circleBorder="-edge",portraitBackgroundCypher="-rare",
                portraitBackgroundGlow1="-first",portraitBackgroundGlow2="-second",portraitBackgroundTorghast="-swirl"}}
        end
        local function regions(kind,index)
            local name="PlayerChoice"..kind.."OptionTemplateMixin"
            T.eq(st.installedFrom[name..".GetTextureKitRegionTable"],"blizzard-ui")
            frame.layoutIndex=index
            return _G[name].GetTextureKitRegionTable(frame)
        end
        local cypher=regions("Cypher",1)
        local power=regions("GenericPowerChoice",2)
        local tower=regions("Torghast",4)
        T.eq(cypher.RarityGlow,"UI-Frame-%s-Portrait-FX-Back-rare")
        T.eq(power.ArtworkGlow2,"UI-Frame-%s-second")
        T.eq(tower.SwirlBG,"UI-Frame-%s-Portrait-swirl")
        T.eq(tower.GlowBG,tower.SwirlBG)
        T.eq(tower.Background,cypher.Background)
        T.eq(power.Background,"UI-Frame-%s-CardParchment-Style2")
        T.eq(tower.RarityGlow,nil)
    end)

    test("choice templates source: power selection and covenant preview",function()
        T.finally(H.snapshot())
        local source
        local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir("forever"),inspectUISource=function(_,env) source=env end})
        st.loadPlayerChoiceUI()
        st.onUIFailure=function(path) error(path) end
        T.eq(st.installedFrom["PlayerChoicePowerChoiceTemplateMixin.OnSelected"],"blizzard-ui")
        T.eq(st.installedFrom["PlayerChoiceCovenantChoiceOptionTemplateMixin.SetupButtons"],"blizzard-ui")
        local power=Mixin({},PlayerChoicePowerChoiceTemplateMixin)
        local selected
        source.PlayerChoiceFrame={FadeOutAllOptions=function() selected=power.selected end}
        power:OnSelected()
        T.eq(selected,true)

        local accept,preview={},{showCheckmark=true,hideButtonShowText=true}
        local info={buttons={accept,preview}}
        local option=Mixin({optionInfo=info},PlayerChoiceCovenantChoiceOptionTemplateMixin)
        local button,container
        option.PreviewButton={Setup=function(_,...) button={...} end}
        option.OptionButtonsContainer={Setup=function(_,...) container={...} end}
        option:SetupButtons()
        T.eq(#info.buttons,1)
        T.eq(info.buttons[1],accept)
        T.eq(button[1],preview)
        T.eq(button[2],info)
        T.eq(button[3],nil)
        T.same(preview,{showCheckmark=false,hideButtonShowText=false})
        T.eq(container[1],info)
        T.eq(container[2],false)
        T.eq(container[3],option)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("vehicle entry and exit events: " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local function vehicleEvents(player)
            local events = {}
            for _, event in ipairs(st.character.set({ player = player })) do
                if event[1] == "UNIT_ENTERED_VEHICLE" or event[1] == "UNIT_EXITED_VEHICLE" then
                    events[#events + 1] = event
                end
            end
            return events
        end
        local entry = { showVehicleFrame = true, vehicleGUID = "Vehicle-0-0-0-0-123-0",
            mayChooseExit = false, hasPitch = true }
        local rider = { vehicle = true, controllingVehicle = false, vehicleEntry = entry, seats = {},
            vehicleIndicator = { id = 57, texture = 123, positions = {} } }
        T.same(vehicleEvents(rider), {
            { "UNIT_ENTERED_VEHICLE", "player", true, false, 57, entry.vehicleGUID, false, true, n = 8 },
        })
        T.same(vehicleEvents(rider), {})
        T.same(vehicleEvents({}), { { "UNIT_EXITED_VEHICLE", "player", n = 2 } })
        T.same(vehicleEvents({ vehicle = true }), {})
        local exited = {}
        st.fireEvent = function(event, unit)
            if event == "UNIT_EXITED_VEHICLE" then exited[#exited + 1] = { unit, UnitInVehicle(unit) } end
        end
        VehicleExit()
        T.same(exited, { { "player", false } })
        T.same(vehicleEvents({}), {})
        rider.vehicleIndicator = nil
        rider.controllingVehicle = nil
        rider.name = "Driver"
        rider.seats = { { occupantName = "Driver", controlType = "Root" } }
        entry.vehicleUIIndicatorID = 0
        T.same(vehicleEvents(rider), {
            { "UNIT_ENTERED_VEHICLE", "player", true, true, 0, entry.vehicleGUID, false, true, n = 8 },
        })
        entry.hasPitch = nil
        T.raises(function() vehicleEvents(rider) end, "player.vehicleEntry.hasPitch needs a boolean")
        T.eq(UnitInVehicle("player"), true)
    end)
end

W.finish()
