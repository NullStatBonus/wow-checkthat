-- The flows of one player on the shared offline server (#1138): sell, buy back, repair, train and bank space (tools/server-rules).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"

-- Blizzard's own windows close the vendor when the mailbox opens or the player dies, so a few states exist only without them.
local BLIZZARD = H.uiSourceDir("era") or H.uiSourceDir("forever")
local EVENTS = { "CHAT_MSG_LOOT", "PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "MERCHANT_UPDATE", "UI_ERROR_MESSAGE",
    "UPDATE_INVENTORY_DURABILITY", "TRAINER_UPDATE", "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TABS_CHANGED",
    "MAIL_SUCCESS", "MAIL_FAILED", "MAIL_SEND_SUCCESS", "LOOT_SLOT_CLEARED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_FINISHED",
    "TAXIMAP_CLOSED", "PLAYER_CONTROL_LOST", "GOSSIP_CLOSED", "MERCHANT_SHOW" }
local function shop(extra)
    local c = { money = 100, merchant = { name = "Test vendor", canRepair = true, items = {} },
        bags = { [0] = { size = 2, slots = { { id = 42, name = "Test pelt", count = 3, sellPrice = 5 }, { id = 43, name = "Test token", count = 1, sellPrice = 0 } } } } }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
-- One test on both clients. fn gets ctx and the list of events heard since the last call of heard().
local function both(name, server, fn, clients)
    for _, client in ipairs(clients or { "era", "forever" }) do
        test("shared server: " .. client .. " " .. name, function()
            local ok, err
            local spec = { toc = client == "era" and ERA or FOREVER, level = 9, server = server, steps = { { hook = "t" } } }
            local r = Runner.run(spec, { hooks = { t = function(ctx)
                local got = {}
                local function listen()
                    local f = CreateFrame("Frame")
                    for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end -- some exist on one client only
                    f:SetScript("OnEvent", function(_, e, a, b) got[#got + 1] = e == "UI_ERROR_MESSAGE" and e .. ":" .. tostring(b) or e end)
                end
                local function heard() local list = table.concat(got, " "); got = {}; return list end
                ok, err = pcall(fn, ctx, heard, listen)
                return true
            end } })
            if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
            if not ok then error(err, 0) end
        end)
    end
end
-- The game's order differs by client (tests/fake_orders.lua). No recording gives the place of MERCHANT_UPDATE on Era: the journal does not listen to it.
local function order(era, forever) return WOW_PROJECT_ID == WOW_PROJECT_CLASSIC and era or forever end
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end

local use = function(bag, slot) C_Container.UseContainerItem(bag, slot) end

both("sell: the item goes and the money comes with the reply", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    use(0, 1); ctx.advance(0.6)
    T.eq(row(ctx).result, "sold"); T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 3)
    ctx.settle()
    T.eq(GetMoney(), 115); T.eq(C_Item.GetItemCount(42), 0); T.eq(GetNumBuybackItems(), 1)
    T.eq(heard(), order("PLAYER_MONEY BAG_UPDATE BAG_UPDATE BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED MERCHANT_UPDATE", "PLAYER_MONEY MERCHANT_UPDATE BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED"))
end)

both("sell: the same item twice, and an item without value", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    use(0, 1); use(0, 1); use(0, 2); ctx.settle()
    T.eq(row(ctx, 2).result, "item-gone"); T.eq(row(ctx, 3).result, "no-value")
    T.eq(GetMoney(), 115); T.eq(C_Item.GetItemCount(43), 1)
    local text = heard()
    if not text:find(ERR_ITEM_NOT_FOUND, 1, true) or not text:find(ERR_VENDOR_NOT_INTERESTED, 1, true) then error(text, 0) end
end)

both("sell: a lost reply keeps the money, and money on its way can pay", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = { name = "Test vendor", items = { { id = 44, price = 110 } } } }))
    ctx.server.plan("sell", { drop = true })
    use(0, 1); BuyMerchantItem(1); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 5); T.eq(C_Item.GetItemCount(42), 0); T.eq(C_Item.GetItemCount(44), 1)
end)

both("buy back: the item returns for its price, once", { delay = 1 }, function(ctx)
    ctx.character(shop()); use(0, 1); ctx.settle()
    BuybackItem(1); BuybackItem(1); ctx.settle()
    T.eq(row(ctx, 2).result, "bought"); T.eq(row(ctx, 3).result, "empty-slot")
    T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 3); T.eq(GetNumBuybackItems(), 0)
end)

both("buy back: no room and no money keep the item on the list", true, function(ctx)
    ctx.character(shop({ money = 0, merchant = { name = "Test vendor", items = {}, buyback = { { item = { id = 60, name = "Old", count = 1 }, price = 10 } } } }))
    BuybackItem(1); ctx.settle(); T.eq(row(ctx).result, "not-enough-money")
    ctx.character({ money = 50 }); BuybackItem(1); ctx.settle(); T.eq(row(ctx).result, "cannot-store")
    T.eq(GetMoney(), 50); T.eq(GetNumBuybackItems(), 1)
end)

local GEAR = { [1] = { id = 1, durability = 5, maxDurability = 10, repairCost = 8 }, [5] = { id = 5, durability = 9, maxDurability = 10, repairCost = 20 } }
both("repair: one payment, and nothing is left for a second", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop({ equipment = GEAR })); listen()
    RepairAllItems(); RepairAllItems(); ctx.settle()
    T.eq(row(ctx, 1).result, "repaired"); T.eq(row(ctx, 2).result, "nothing-to-repair"); T.eq(GetMoney(), 40)
    T.eq((GetInventoryItemDurability(1)), 10)
    T.eq(heard(), order("PLAYER_MONEY" .. (" UPDATE_INVENTORY_DURABILITY"):rep(3) .. " MERCHANT_UPDATE",
        ("UPDATE_INVENTORY_DURABILITY "):rep(7) .. "PLAYER_MONEY MERCHANT_UPDATE" .. (" UPDATE_INVENTORY_DURABILITY"):rep(10)))
end)
both("repair: Era repairs what the money allows", true, function(ctx)
    ctx.character(shop({ money = 30, equipment = GEAR })); RepairAllItems(); ctx.settle()
    T.eq((GetInventoryItemDurability(1)), 5); T.eq((GetInventoryItemDurability(5)), 10); T.eq(GetMoney(), 10)
end, { "era" })
both("repair: Forever repairs all or nothing", true, function(ctx, heard, listen)
    ctx.character(shop({ money = 30, equipment = GEAR })); listen(); RepairAllItems(); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq((GetInventoryItemDurability(5)), 9); T.eq(GetMoney(), 30); T.eq(heard(), "")
end, { "forever" })

local function school(cost) return { trainer = { open = true, services = { { name = "Fire", category = "available", cost = cost }, { name = "Ice", category = "unavailable", cost = 1 } } } } end
both("train: learned once and paid once", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop(school(60))); listen()
    BuyTrainerService(1); BuyTrainerService(1); BuyTrainerService(2); ctx.settle()
    T.eq(row(ctx, 1).result, "learned"); T.eq(row(ctx, 2).result, "not-available"); T.eq(row(ctx, 3).result, "not-available")
    T.eq(GetMoney(), 40); T.eq(heard(), "TRAINER_UPDATE TRAINER_UPDATE PLAYER_MONEY TRAINER_UPDATE") -- on both clients
end)
both("train: too little money", true, function(ctx, heard, listen)
    ctx.character(shop(school(160))); listen(); BuyTrainerService(1); ctx.settle()
    T.eq(GetMoney(), 100); T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_NOT_ENOUGH_MONEY)
end)

both("bank space: Era sells a slot at a time", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); ctx.state({ bank = { open = true, purchasedSlots = 1, maxSlots = 3, slotCosts = { [2] = 40, [3] = 90 } } }); listen()
    PurchaseSlot(); ctx.server.plan("bankslot", { delay = 1.2 }); PurchaseSlot(); ctx.advance(1.1); ctx.settle()
    T.eq((GetNumBankSlots()), 2); T.eq(GetMoney(), 60)
    T.eq(heard(), "PLAYER_MONEY PLAYERBANKBAGSLOTS_CHANGED UI_ERROR_MESSAGE:" .. ERR_BANKSLOT_INSUFFICIENT_FUNDS)
    ctx.character({ money = 500 }); PurchaseSlot(); PurchaseSlot(); ctx.settle()
    T.eq((GetNumBankSlots()), 3); T.eq(GetMoney(), 410); T.eq(row(ctx).result, "all-owned")
end, { "era" })
both("bank space: Forever sells the next tab, and a failure is silent", { delay = 1 }, function(ctx, heard, listen)
    local kind = Enum.BankType.Character
    ctx.character(shop()); ctx.state({ bank = { open = true, [kind] = { canUse = true, canView = true, canPurchase = true, tabs = {}, offers = { { tabCost = 40, size = 4, tab = { ID = 6 } } } } } }); listen()
    C_Bank.PurchaseBankTab(kind); C_Bank.PurchaseBankTab(kind); ctx.settle()
    T.eq(C_Bank.FetchNumPurchasedBankTabs(kind), 1); T.eq(GetMoney(), 60); T.eq(row(ctx).result, "no-next-tab")
    T.eq(heard(), "PLAYER_MONEY BANK_TABS_CHANGED")
end, { "forever" })

local function post(letter, extra) local c = shop(extra); c.merchant = false; c.mail = { open = true, letter }; return c end
both("mail: an attachment with a price is taken and paid once", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(post({ cod = 30, items = { { id = 60, name = "Gift" } } }, { bags = { [0] = { size = 4, slots = {} } } })); listen()
    TakeInboxItem(1, 1); TakeInboxItem(1, 1); T.eq(C_Mail.IsCommandPending(), true); ctx.settle()
    T.eq(row(ctx, 1).result, "taken"); T.eq(row(ctx, 2).result, "no-such-mail"); T.eq(C_Mail.IsCommandPending(), false)
    T.eq(GetMoney(), 70); T.eq(C_Item.GetItemCount(60), 1)
    local refused = " UI_ERROR_MESSAGE:" .. ERR_MAIL_DATABASE_ERROR .. " MAIL_FAILED"
    -- Forever: the second answer comes before the bags of the first one, which follow after 157 ms.
    T.eq(heard(), order("PLAYER_MONEY BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED MAIL_SUCCESS CHAT_MSG_LOOT" .. refused,
        "PLAYER_MONEY MAIL_SUCCESS CHAT_MSG_LOOT" .. refused .. " BAG_UPDATE BAG_UPDATE BAG_UPDATE_DELAYED"))
end)
both("mail: full bags and too little money leave the letter as it was", true, function(ctx)
    ctx.character(post({ cod = 30, items = { { id = 60 } } })); TakeInboxItem(1, 1); ctx.settle()
    T.eq(row(ctx).result, "cannot-store"); T.eq(GetMoney(), 100)
    ctx.character({ money = 10 }); TakeInboxItem(1, 1); ctx.settle(); T.eq(row(ctx).result, "not-enough-money")
    T.eq(C_Item.GetItemCount(60), 0)
end)
both("mail: money comes once, also when the mailbox closes first", { delay = 1 }, function(ctx)
    ctx.character(post({ money = 25 })); TakeInboxMoney(1); TakeInboxMoney(1); CloseMail(); ctx.settle()
    T.eq(GetMoney(), 125); ctx.reload(); T.eq(GetMoney(), 125)
end)
both("mail: a letter is deleted once, and one with a price stays", { delay = 1 }, function(ctx)
    ctx.character(post({ subject = "A", canDelete = true })); DeleteInboxItem(1); DeleteInboxItem(1); ctx.settle()
    T.eq(row(ctx, 1).result, "deleted"); T.eq(row(ctx, 2).result, "no-such-mail"); T.eq((GetInboxNumItems()), 0)
    ctx.character({ mail = { open = true, { cod = 5, canDelete = true } } }); DeleteInboxItem(1); ctx.settle()
    T.eq(row(ctx).result, "cod-mail"); T.eq((GetInboxNumItems()), 1)
end)
both("mail: a sent letter costs its postage and money once", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop({ merchant = false, mail = { open = true, draft = { price = 30, money = 20 } } })); listen()
    ctx.server.plan("mailsend", { drop = true })
    SendMail("Friend", "Hi", ""); SendMail("Friend", "Hi", ""); ctx.settle()
    T.eq(#ctx.server.log(), 1); T.eq(GetMoney(), 100); ctx.reload(); T.eq(GetMoney(), 50)
end)
both("mail: a refused letter stays and costs nothing", true, function(ctx, heard, listen)
    ctx.character(shop({ mail = { open = true, draft = { price = 30 } } })); listen()
    ctx.server.plan("mailsend", { fail = "recipient-not-found" }); SendMail("Nobody", "Hi", ""); ctx.settle()
    T.eq(GetMoney(), 100); T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_MAIL_TARGET_NOT_FOUND .. " MAIL_FAILED")
    SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(GetMoney(), 70); T.eq(heard(), order("MAIL_SEND_SUCCESS PLAYER_MONEY", "MAIL_SEND_SUCCESS MAIL_SUCCESS PLAYER_MONEY"))
end)

both("loot: taken once, also when the window closes first", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 4, slots = {} } }, loot = { { id = 50, name = "Test shell", count = 1 }, { money = 7 } } }))
    LootSlot(1); LootSlot(1); LootSlot(2); ctx.advance(0.6); CloseLoot(); ctx.settle()
    T.eq(row(ctx, 1).result, "taken"); T.eq(row(ctx, 2).result, "already-taken")
    T.eq(C_Item.GetItemCount(50), 1); T.eq(GetMoney(), 107)
end)
both("loot: full bags leave it on the corpse", true, function(ctx)
    ctx.character(shop({ loot = { { id = 50, name = "Test shell", count = 1 } } })); LootSlot(1); ctx.settle()
    T.eq(row(ctx).result, "cannot-store"); T.eq(LootSlotHasItem(1), true)
end)

local function quest(more) local q = { id = 900, title = "Test errand", rewardMoney = 40, rewards = { { id = 61, count = 1 } } }; for k, v in pairs(more or {}) do q[k] = v end; return q end
both("quest: accepted once, and a full log refuses", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop({ questgiver = { available = { quest() } } })); SelectAvailableQuest(1); listen()
    AcceptQuest(); AcceptQuest(); ctx.settle()
    local full = {}
    for i = 1, C_QuestLog.GetMaxNumQuestsCanAccept() do full[i] = { id = i, title = "Old " .. i } end
    T.eq(row(ctx, 1).result, "accepted"); T.eq(row(ctx, 2).result, "already-on")
    T.eq(select(2, heard():gsub("QUEST_ACCEPTED", "")), 1)
    ctx.character(shop({ quests = full, questgiver = { available = { quest() } } })); SelectAvailableQuest(1)
    AcceptQuest(); ctx.settle(); T.eq(row(ctx).result, "log-full")
end)
both("quest: a finished quest is not taken again, a repeatable one is", true, function(ctx)
    for _, repeatable in ipairs({ false, true }) do
        ctx.character(shop({ quests = { completed = { [900] = true } }, questgiver = { available = { quest({ repeatable = repeatable }) } } })); SelectAvailableQuest(1)
        AcceptQuest(); ctx.settle(); T.eq(row(ctx).result, repeatable and "accepted" or "already-on")
    end
end)
both("quest: the reward comes once, also after a lost reply", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 4, slots = {} } }, quests = { quest() }, questgiver = { active = { quest() } } })); SelectActiveQuest(1)
    ctx.server.plan("questreward", { drop = true })
    GetQuestReward(); GetQuestReward(); ctx.settle(); T.eq(row(ctx, 2).result, "not-on-quest")
    T.eq(GetMoney(), 140) -- the second answer brought the true state
    ctx.reload(); T.eq(GetMoney(), 140); T.eq(C_Item.GetItemCount(61), 1); T.eq(C_QuestLog.IsQuestFlaggedCompleted(900), true)
end)
both("quest: full bags keep the turn-in open", true, function(ctx)
    ctx.character(shop({ quests = { quest() }, questgiver = { active = { quest() } } })); SelectActiveQuest(1); GetQuestReward(); ctx.settle()
    T.eq(row(ctx).result, "cannot-store"); T.eq(GetMoney(), 100); T.eq(C_QuestLog.IsQuestFlaggedCompleted(900), false)
end)

both("gossip: a choice opens the vendor with the reply", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop({ merchant = false, gossip = { options = { { gossipOptionID = 5, name = "Shop", opens = { merchant = { name = "V", items = { { id = 1, price = 1 } } } } } } } })); listen()
    T.eq(C_GossipInfo.GetOptions()[1].opens, nil)
    C_GossipInfo.SelectOption(5); T.eq(GetMerchantNumItems(), 0); ctx.settle()
    T.eq(row(ctx).result, "chosen"); T.eq(GetMerchantNumItems(), 1); T.eq(heard(), "GOSSIP_CLOSED MERCHANT_SHOW")
    C_GossipInfo.SelectOption(5); ctx.settle(); T.eq(row(ctx).result, "bad-choice")
end)
both("gossip: a choice of an older menu does nothing on Forever and picks from the new one on Era", { delay = 1 }, function(ctx)
    local function menu(name) return { gossip = { options = { { gossipOptionID = 5, name = name } } } } end
    ctx.character(menu("Old")); C_GossipInfo.SelectOption(5); ctx.character(menu("New")); ctx.settle()
    T.eq(row(ctx).result, GetMaxPlayerLevel and WOW_PROJECT_ID == WOW_PROJECT_CLASSIC and "chosen" or "bad-choice")
end)
both("gossip: a choice with a price takes it on Forever", true, function(ctx)
    ctx.character(shop({ money = 20, gossip = { options = { { gossipOptionID = 5, name = "Pay", cost = 30 }, { gossipOptionID = 6, name = "Pay less", cost = 15 } } } }))
    C_GossipInfo.SelectOption(6); ctx.settle(); T.eq(GetMoney(), 5)
    C_GossipInfo.SelectOption(5); ctx.settle(); T.eq(row(ctx).result, "not-enough-money"); T.eq(GetMoney(), 5)
end, { "forever" })

both("flight: paid once, and too little money stays on the ground", { delay = 1 }, function(ctx, heard, listen)
    local function map(cost) return { mapID = 1, taxiMapID = 1, maps = { [1] = { taxiNodes = { { slotIndex = 1, type = "CURRENT", name = "A" }, { slotIndex = 2, type = "REACHABLE", name = "B", cost = cost } } } } } end
    ctx.character(shop({ location = map(60) })); listen()
    TakeTaxiNode(2); TakeTaxiNode(2); ctx.settle()
    T.eq(row(ctx, 1).result, "flying"); T.eq(row(ctx, 2).result, "flight-master-unreachable"); T.eq(GetMoney(), 40); T.eq(UnitOnTaxi("player"), true)
    T.eq(heard():match(order("^PLAYER_MONEY TAXIMAP_CLOSED PLAYER_CONTROL_LOST", "^PLAYER_CONTROL_LOST PLAYER_MONEY TAXIMAP_CLOSED")) ~= nil, true)
    ctx.character(shop({ location = map(600) })); TakeTaxiNode(2); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq(UnitOnTaxi("player"), false)
end)

-- Between the server's decision and the reply the player keeps playing. Nothing of an accepted request is lost, doubled or free.
local ROOM = { [0] = { size = 6, slots = {} } }
both("race: money on the cursor", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = ROOM, merchant = { name = "V", canRepair = true, items = { { id = 44, price = 90 } } } }))
    BuyMerchantItem(1); ctx.advance(0.6); PickupPlayerMoney(80); ctx.settle(); T.eq(GetCursorMoney(), 0)
    T.eq(GetMoney(), 10); T.eq(C_Item.GetItemCount(44), 1)
    ctx.character(shop(school(60))); BuyTrainerService(1); ctx.advance(0.6); PickupPlayerMoney(80); ctx.settle(); T.eq(GetMoney(), 40)
    ctx.character(shop({ equipment = { [5] = GEAR[5] } })); RepairAllItems(); ctx.advance(0.6); PickupPlayerMoney(90); ctx.settle()
    T.eq(GetMoney(), 80); T.eq((GetInventoryItemDurability(5)), 10)
end)
both("race: the token of the price is on the cursor", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 3, slots = { { id = 43, name = "Token", count = 1 } } } },
        merchant = { name = "V", items = { { id = 44, price = 0, costs = { { id = 43, count = 1 } } } } } }))
    BuyMerchantItem(1); ctx.advance(0.6); C_Container.PickupContainerItem(0, 1); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(C_Item.GetItemCount(44), 1); T.eq(C_Item.GetItemCount(43), 0); T.eq(GetCursorInfo(), nil)
end)
both("race: a sold stack is split, or goes into a letter", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 3, slots = { { id = 42, count = 3, maxStack = 10, sellPrice = 5 } } } } }))
    use(0, 1); ctx.advance(0.6); C_Container.SplitContainerItem(0, 1, 1); C_Container.PickupContainerItem(0, 2); ctx.settle()
    T.eq(GetMoney(), 115); T.eq(C_Item.GetItemCount(42), 0); T.eq(select(4, GetBuybackItemInfo(1)), 3)
    if BLIZZARD then return end
    ctx.character(shop({ mail = { open = true, draft = { price = 30 } } }))
    use(0, 1); ctx.advance(0.6); SetSendMailShowing(true); C_Container.PickupContainerItem(0, 1); ClickSendMailItemButton(1); T.eq(HasSendMailItem(1), true); ctx.settle()
    ClearSendMail(); T.eq(GetMoney(), 115); T.eq(HasSendMailItem(1), false); T.eq(C_Item.GetItemCount(42), 0)
end)
both("race: a sold item is put on, and repaired gear is taken off", { delay = 1 }, function(ctx)
    local axe = { id = 70, name = "Axe", count = 1, sellPrice = 9, equipLoc = "INVTYPE_WEAPONMAINHAND", equipSlot = 16 }
    ctx.character(shop({ bags = { [0] = { size = 3, slots = { axe } } } }))
    use(0, 1); ctx.advance(0.6); C_Container.PickupContainerItem(0, 1); PickupInventoryItem(16); ctx.settle()
    T.eq(GetMoney(), 109); T.eq(GetInventoryItemID("player", 16), nil); T.eq(C_Item.GetItemCount(70), 0)
    ctx.character(shop({ bags = ROOM, equipment = { [5] = GEAR[5] } })); RepairAllItems(); ctx.advance(0.6)
    PickupInventoryItem(5); C_Container.PickupContainerItem(0, 1); ctx.settle()
    T.eq(GetMoney(), 80); T.eq((C_Container.GetContainerItemDurability(0, 1)), 10)
end)
both("race: the windows close before the server looks", { delay = 1 }, function(ctx)
    ctx.character(shop({ loot = { { money = 7 } } })); LootSlot(1); CloseLoot(); ctx.settle(); T.eq(GetMoney(), 107)
    ctx.character(shop()); use(0, 1); ctx.settle(); BuybackItem(1); CloseMerchant(); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 3)
end)
both("race: the bank closes, and two tabs in one go", { delay = 1 }, function(ctx)
    local kind = Enum.BankType.Character
    local function bank() return { bank = { open = true, [kind] = { canUse = true, canView = true, canPurchase = true, tabs = {},
        offers = { { tabCost = 40, size = 4, tab = { ID = 6 } }, { tabCost = 50, size = 4, tab = { ID = 7 } } } } } } end
    ctx.character(shop()); ctx.state(bank()); C_Bank.PurchaseBankTab(kind); ctx.advance(0.6); C_Bank.CloseBankFrame(); ctx.settle(); T.eq(GetMoney(), 60)
    ctx.character(shop()); ctx.state(bank()); C_Bank.PurchaseBankTab(kind); C_Bank.PurchaseBankTab(kind); ctx.settle()
    T.eq(GetMoney(), 10); T.eq(C_Bank.FetchNumPurchasedBankTabs(kind), 2); ctx.reload(); T.eq(C_Bank.FetchNumPurchasedBankTabs(kind), 2)
end, { "forever" })
both("race: a purchase that no longer fits waits whole", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 2, slots = {} } }, equipment = { [5] = { id = 5, name = "Robe", equipSlot = 5, equipLoc = "INVTYPE_CHEST" } },
        merchant = { name = "V", items = { { id = 44, name = "Arrow", price = 1, quantity = 25, maxStack = 20 } } } }))
    PickupMerchantItem(1); C_Container.PickupContainerItem(0, 1); ctx.advance(0.6); ClearCursor()
    PickupInventoryItem(5); C_Container.PickupContainerItem(0, 2); ctx.settle(); T.eq(row(ctx).result, "bought"); T.eq(C_Item.GetItemCount(44), 0)
    C_Container.PickupContainerItem(0, 2); PickupInventoryItem(5); ctx.settle(); T.eq(C_Item.GetItemCount(44), 25)
end)
both("sell: part of a stack, and a stack that grew", { delay = 1 }, function(ctx)
    ctx.character(shop({ bags = { [0] = { size = 3, slots = { { id = 42, count = 3, maxStack = 10, sellPrice = 5 } } } } }))
    C_Container.SplitContainerItem(0, 1, 1); SellCursorItem(); ctx.settle(); T.eq(GetMoney(), 105); T.eq(C_Item.GetItemCount(42), 2)
    ctx.character(shop({ bags = { [0] = { size = 1, slots = { { id = 42, count = 3, maxStack = 10, sellPrice = 5 } } } },
        merchant = { name = "V", items = { { id = 42, price = 4, maxStack = 10 } } } }))
    BuyMerchantItem(1); use(0, 1); ctx.settle(); T.eq(row(ctx).result, "sold"); T.eq(GetMoney(), 116); T.eq(C_Item.GetItemCount(42), 0)
end)
both("a dead player cannot trade with an NPC", { delay = 1 }, function(ctx)
    if BLIZZARD then return end
    ctx.character(shop({ player = { dead = true } })); use(0, 1); ctx.settle(); T.eq(row(ctx).result, "vendor-unreachable"); T.eq(C_Item.GetItemCount(42), 3)
end)
both("a reload keeps what the trainer and the bank sold", true, function(ctx)
    ctx.character(shop(school(60))); BuyTrainerService(1); ctx.settle(); ctx.reload(); T.eq(select(3, GetTrainerServiceInfo(1)) == "available", false)
end)

both("mail: the form cannot be cleared while the letter is on its way", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = false, mail = { open = true, draft = { price = 30 } } }))
    SetSendMailShowing(true); C_Container.PickupContainerItem(0, 1); ClickSendMailItemButton(1); SendMail("Friend", "Hi", ""); ClearSendMail(); ctx.settle()
    T.eq(row(ctx).result, "sent"); T.eq(GetMoney(), 70); T.eq(C_Item.GetItemCount(42), 0); T.eq(HasSendMailItem(1), false)
end)
-- Recorded on Forever 1.60.1.71619 (journal episodes 190 and 234, #1168). The slot of each attachment unlocks before MAIL_SEND_SUCCESS.
local function letter(ctx, slots)
    ctx.character(shop({ merchant = false, bags = { [0] = { size = 4, slots = slots } }, mail = { open = true, draft = { price = 30 } } }))
    SetSendMailShowing(true)
    for slot = 1, #slots do C_Container.PickupContainerItem(0, slot); ClickSendMailItemButton() end
end
local function lockedIn(slot) local i = C_Container.GetContainerItemInfo(0, slot); return i and i.isLocked end
local TWO = function() return { { id = 42, name = "Pelt", count = 3, maxStack = 10 }, { id = 43, name = "Claw", count = 1 } } end
both("mail: an attached item stays in the bag, locked, until the server answers", { delay = 1 }, function(ctx)
    letter(ctx, TWO()); ctx.settle() -- the pick-ups have told their own locks
    local got = {}
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "ITEM_LOCK_CHANGED", "ITEM_UNLOCKED", "MAIL_SEND_SUCCESS", "BAG_UPDATE_DELAYED" }) do f:RegisterEvent(e) end
    f:SetScript("OnEvent", function(_, e, bag, slot) got[#got + 1] = slot and ("%s %d %d"):format(e, bag, slot) or e end)
    T.eq(HasSendMailItem(1) and HasSendMailItem(2), true); T.eq(lockedIn(1), true); T.eq(lockedIn(2), true)
    T.eq(C_Item.IsLocked({ bagID = 0, slotIndex = 1 }), true); T.eq(C_Item.GetItemCount(42), 3)
    C_Container.PickupContainerItem(0, 1); T.eq(CursorHasItem(), false)
    SendMail("Friend", "Hi", ""); ctx.advance(0.6)
    T.eq(row(ctx).state, "handled"); T.eq(lockedIn(1), true); T.eq(C_Item.GetItemCount(42), 3); T.eq(table.concat(got, ", "), "")
    ctx.settle()
    T.eq(table.concat(got, ", ", 1, 5), "ITEM_LOCK_CHANGED 0 1, ITEM_UNLOCKED 0 1, ITEM_LOCK_CHANGED 0 2, ITEM_UNLOCKED 0 2, MAIL_SEND_SUCCESS")
    T.eq(got[#got], "BAG_UPDATE_DELAYED")
    T.eq(C_Item.GetItemCount(42), 0); T.eq(C_Item.GetItemCount(43), 0); T.eq(HasSendMailItem(1), false); T.eq(GetMoney(), 70)
end)
both("mail: a refused letter keeps its locked items in the form", { delay = 1 }, function(ctx)
    letter(ctx, TWO()); ctx.server.plan("mailsend", { fail = "recipient-not-found" }); SendMail("Nobody", "Hi", ""); ctx.settle()
    T.eq(row(ctx).result, "recipient-not-found"); T.eq(HasSendMailItem(1), true); T.eq(lockedIn(1), true); T.eq(C_Item.GetItemCount(42), 3)
    ClickSendMailItemButton(1, true); T.eq(lockedIn(1), false); T.eq(lockedIn(2), true); T.eq(HasSendMailItem(1), false)
    ClearSendMail(); T.eq(lockedIn(2), false); T.eq(C_Item.GetItemCount(43), 1)
end)
both("mail: the lock ends with the mailbox, a reload or a new mailbox of the test", { delay = 1 }, function(ctx)
    letter(ctx, TWO()); CloseMail(); T.eq(lockedIn(1), false); T.eq(lockedIn(2), false); T.eq(HasSendMailItem(1), false)
    letter(ctx, TWO()); ctx.character({ mail = { open = true } }); T.eq(lockedIn(1), false); T.eq(C_Item.GetItemCount(42), 3)
    letter(ctx, TWO()); ctx.reload(); T.eq(lockedIn(1), false); T.eq(C_Item.GetItemCount(42), 3)
end)
-- Another reply can change the stack that lies in the send form, or the form can go while the letter is on its way (#1168).
local function atBoth(ctx, slots, size, merchant)
    ctx.character(shop({ merchant = merchant or { name = "V", items = {} }, bags = { [0] = { size = size or 4, slots = slots } }, mail = { open = true, draft = { price = 30 } } }))
    SetSendMailShowing(true)
end
local function attach(slot) C_Container.PickupContainerItem(0, slot); ClickSendMailItemButton() end
local function pelts(...) local out = {}; for i, n in ipairs({ ... }) do out[i] = { id = 42, name = "Pelt", count = n, maxStack = 10, sellPrice = 5 } end return out end
local function sent(ctx) local box = ctx.character().mail; return box.sent and box.sent[#box.sent] end
local function shows(slot) local i = C_Container.GetContainerItemInfo(0, slot); return i and i.stackCount .. (i.isLocked and " locked" or "") or "empty" end
if not BLIZZARD then -- Blizzard's windows close the vendor when the mailbox opens
both("mail: a sale that takes a part of an attached stack leaves the rest in the letter", { delay = 1 }, function(ctx)
    for _, fail in ipairs({ false, "recipient-not-found" }) do
        atBoth(ctx, pelts(5, 3)); C_Container.SplitContainerItem(0, 2, 1); SellCursorItem(); ctx.advance(0.1); ClearCursor(); attach(2)
        if fail then ctx.server.plan("mailsend", { fail = fail }) end
        SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(shows(1), "5")
        if fail then
            T.eq(row(ctx).result, fail); T.eq(shows(2), "2 locked"); T.eq((select(4, GetSendMailItem(1))), 2); ClearSendMail(); T.eq(shows(2), "2")
        else T.eq(row(ctx).result, "sent"); T.eq(shows(2), "empty"); T.eq(sent(ctx).items[1].count, 2); T.eq(sent(ctx).items[1].locked, nil) end
    end
end)
both("mail: a purchase takes its price from the free stack, not from the attached one", { delay = 1 }, function(ctx)
    atBoth(ctx, pelts(3, 5), 4, { name = "V", items = { { id = 50, name = "Ring", price = 0, extendedCost = true, costs = { { id = 42, count = 2 } } } } })
    attach(1); BuyMerchantItem(1, 1); ctx.settle()
    T.eq(row(ctx).result, "bought"); T.eq(shows(1), "3 locked"); T.eq(shows(2), "3")
    SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(row(ctx).result, "sent"); T.eq(shows(1), "empty")
end)
both("mail: an item that was sold and bought back is not locked", { delay = 1 }, function(ctx)
    atBoth(ctx, pelts(3)); use(0, 1); attach(1); ctx.settle()
    T.eq(row(ctx).result, "sold"); T.eq(HasSendMailItem(1), false)
    BuybackItem(1); ctx.settle(); T.eq(shows(1), "3")
end)
end
both("mail: a letter that is refused after its form went gives the items back", { delay = 1 }, function(ctx)
    for _, leave in ipairs({ CloseMail, function() ctx.character({ mail = { open = true, draft = { price = 30 } } }) end }) do
        letter(ctx, TWO()); ctx.server.plan("mailsend", { fail = "recipient-not-found" }); SendMail("Nobody", "Hi", ""); leave()
        T.eq(lockedIn(1), true); ctx.settle()
        T.eq(row(ctx).result, "recipient-not-found"); T.eq(lockedIn(1), false); T.eq(lockedIn(2), false); T.eq(HasSendMailItem(1), false); T.eq(C_Item.GetItemCount(42), 3)
    end
end)
both("mail: a letter on its way keeps its items when the test sets a new mailbox", { delay = 1 }, function(ctx)
    letter(ctx, TWO()); SendMail("Friend", "Hi", ""); ctx.character({ mail = { open = true } }); ctx.settle()
    T.eq(row(ctx).result, "sent"); T.eq(GetMoney(), 70); T.eq(C_Item.GetItemCount(42), 0); T.eq(sent(ctx).items[1].id, 42)
    letter(ctx, TWO()); ctx.server.plan("mailsend", { fail = "recipient-not-found", drop = true }); SendMail("Friend", "Hi", ""); ctx.character({ mail = { open = true } }); ctx.settle()
    T.eq(lockedIn(1), true); ctx.reload(); T.eq(lockedIn(1), false); T.eq(lockedIn(2), false)
end)
both("mail: new bags of the test keep the form right", { delay = 1 }, function(ctx)
    letter(ctx, TWO()); ctx.character({ bags = { [0] = { size = 4, slots = { TWO()[1] } } } })
    T.eq(lockedIn(1), true); T.eq(HasSendMailItem(1), true); T.eq(HasSendMailItem(2), false)
    SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(row(ctx).result, "sent"); T.eq(C_Item.GetItemCount(42), 0)
end)
both("mail: the slots unlock also when another answer came first", true, function(ctx)
    ctx.character(shop({ merchant = false, bags = { [0] = { size = 4, slots = TWO() } }, mail = { open = true, draft = { price = 30 }, { subject = "Gold", money = 5 } } }))
    SetSendMailShowing(true); attach(1); ctx.settle()
    local n, f = 0, CreateFrame("Frame"); f:RegisterEvent("ITEM_UNLOCKED"); f:SetScript("OnEvent", function() n = n + 1 end)
    ctx.server.plan("mailsend", { delay = 1 }); ctx.server.plan("mailtake", { delay = 0.4 })
    SendMail("Friend", "Hi", ""); ctx.advance(0.55); TakeInboxMoney(1); ctx.advance(0.42)
    T.eq(row(ctx, 2).state, "heard"); T.eq(row(ctx, 1).state, "handled"); ctx.settle()
    T.eq(row(ctx, 1).result, "sent"); T.eq(n, 1); T.eq(shows(1), "empty")
end)
both("mail: a cleared form puts a part of a stack back on the stack that it locked", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = false, bags = { [0] = { size = 1, slots = pelts(3) } }, mail = { open = true, draft = { price = 30 } } })); SetSendMailShowing(true)
    C_Container.SplitContainerItem(0, 1, 1); ClickSendMailItemButton(); attach(1); T.eq(shows(1), "2 locked")
    ClearSendMail(); T.eq(shows(1), "3"); T.eq(HasSendMailItem(1), false); T.eq(HasSendMailItem(2), false)
end)
both("mail: what a handler of the answer types is for the next letter", true, function(ctx)
    ctx.character(shop({ merchant = false, mail = { open = true, draft = { price = 30, money = 20 } } }))
    local f = CreateFrame("Frame"); f:RegisterEvent("MAIL_SEND_SUCCESS"); f:SetScript("OnEvent", function() SetSendMailMoney(90); SendMail("Friend", "Again", "") end)
    SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(GetMoney(), 50); T.eq(#ctx.server.log(), 1)
end)
both("mail: a lost reply blocks the mailbox only until a reload", true, function(ctx)
    ctx.character(post({ money = 10 })); ctx.server.plan("mailtake", { drop = true }); TakeInboxMoney(1); ctx.settle()
    T.eq(C_Mail.IsCommandPending(), true); ctx.reload(); T.eq(GetMoney(), 110); T.eq(C_Mail.IsCommandPending(), false)
end)
both("mail: a paid letter can be deleted, and a high slot is not lost", { delay = 1 }, function(ctx)
    ctx.character(post({ cod = 30, canDelete = true, items = { { id = 60 } } }, { bags = ROOM })); TakeInboxItem(1, 1); DeleteInboxItem(1); ctx.settle()
    T.eq(row(ctx).result, "deleted"); T.eq(GetMoney(), 70); T.eq(C_Item.GetItemCount(60), 1)
    ctx.character(post({ money = 2, items = { [17] = { id = 60 } } }, { bags = ROOM })); AutoLootMailItem(1); ctx.settle()
    T.eq(GetMoney(), 102); T.eq(C_Item.GetItemCount(60), 1)
end)

local era = function() return WOW_PROJECT_ID == WOW_PROJECT_CLASSIC end
local function abandon() if era() then SelectQuestLogEntry(1); SetAbandonQuest(); AbandonQuest() else C_QuestLog.SetSelectedQuest(900); C_QuestLog.SetAbandonQuest(); C_QuestLog.AbandonQuest() end end
local function atGiver(more, extra) local c = shop({ bags = ROOM, quests = { quest(more) }, questgiver = { active = { quest(more) } } }); for k, v in pairs(extra or {}) do c[k] = v end; return c end
both("quest: an abandoned quest pays nothing and can be taken again", { delay = 1 }, function(ctx)
    ctx.character(atGiver(nil, { questgiver = { active = { quest() }, available = { quest() } } })); SelectActiveQuest(1)
    abandon(); GetQuestReward(); ctx.settle(); T.eq(row(ctx, 1).result, "abandoned"); T.eq(row(ctx, 2).result, "not-on-quest"); T.eq(GetMoney(), 100)
    ctx.character(atGiver(nil, { questgiver = { available = { quest() } } })); SelectAvailableQuest(1); abandon(); AcceptQuest(); ctx.settle()
    T.eq(row(ctx).result, "accepted")
end)
both("quest: a turned-in quest is off the log for the next request", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(atGiver()); SelectActiveQuest(1); listen(); GetQuestReward(); abandon(); ctx.settle()
    T.eq(row(ctx).result, "not-on-quest"); T.eq(heard():match(order("^QUEST_TURNED_IN QUEST_FINISHED .-QUEST_REMOVED", "^QUEST_TURNED_IN PLAYER_MONEY .-QUEST_REMOVED")) ~= nil, true)
    ctx.character({ questgiver = { active = { quest() } } }); SelectActiveQuest(1); GetQuestReward(); ctx.settle()
    T.eq(row(ctx).result, "not-on-quest"); T.eq(GetMoney(), 140)
end)
both("quest: the given item goes with the quest", true, function(ctx)
    ctx.character(shop({ bags = ROOM, questgiver = { available = { quest({ startItem = { id = 62 } }) } } })); SelectAvailableQuest(1); AcceptQuest(); ctx.settle()
    T.eq(C_Item.GetItemCount(62), 1); abandon(); ctx.settle(); T.eq(row(ctx).result, "abandoned"); T.eq(C_Item.GetItemCount(62), 0)
end)
both("quest: open objectives, missing items and items handed in", true, function(ctx)
    ctx.character(atGiver({ objectives = { { text = "Boar", have = 0, need = 5 } } })); SelectActiveQuest(1); GetQuestReward(); ctx.settle(); T.eq(row(ctx).result, "not-complete")
    ctx.character(atGiver({ required = { { id = 63, count = 2 } } })); SelectActiveQuest(1); GetQuestReward(); ctx.settle(); T.eq(row(ctx).result, "missing-items")
    ctx.character(atGiver({ required = { { id = 63, count = 2 } } }, { bags = { [0] = { size = 6, slots = { { id = 63, count = 3 } } } } })); SelectActiveQuest(1)
    GetQuestReward(); ctx.settle(); T.eq(row(ctx).result, "rewarded"); T.eq(C_Item.GetItemCount(63), 1)
end)
both("gossip: a choice that opens something counts once", { delay = 1 }, function(ctx)
    ctx.character(shop({ merchant = false, gossip = { options = { { gossipOptionID = 5, name = "Shop", cost = 30, opens = { merchant = { name = "V", items = {} } } } } } }))
    C_GossipInfo.SelectOption(5); C_GossipInfo.SelectOption(5); ctx.settle(); T.eq(row(ctx).result, "bad-choice"); T.eq(GetMoney(), era() and 100 or 70)
    T.raises(function() ctx.character({ gossip = { options = { { name = "Pay", cost = "15" } } } }) end, "a gossip option's cost is copper")
end)
both("gossip: without the server the option keeps its fields", nil, function(ctx)
    ctx.character({ gossip = { options = { { gossipOptionID = 5, name = "Test", coded = true } } } }); T.eq(C_GossipInfo.GetOptions()[1].coded, true)
end)
both("flight: a player who left the flight master pays nothing", { delay = 1 }, function(ctx)
    ctx.character(shop({ location = { mapID = 1, taxiMapID = 1, maps = { [1] = { taxiNodes = { { slotIndex = 1, type = "CURRENT", name = "A" }, { slotIndex = 2, type = "REACHABLE", name = "B", cost = 60 } } } } } }))
    TakeTaxiNode(2); ctx.character({ location = { mapID = 2 } }); ctx.settle(); T.eq(row(ctx).result, "flight-master-unreachable"); T.eq(GetMoney(), 100)
end)

both("each named failure of these flows can be forced and changes nothing", true, function(ctx)
    for kind, act in pairs({ sell = function() use(0, 1) end, repair = function() RepairAllItems() end, train = function() BuyTrainerService(1) end }) do
        for _, name in ipairs(({ sell = { "vendor-unreachable", "vendor-will-not-buy", "item-gone", "no-value" },
            repair = { "vendor-unreachable", "not-enough-money" }, train = { "trainer-unreachable", "not-your-trainer", "not-available", "not-enough-money" } })[kind]) do
            local c = shop(school(10)); c.equipment = GEAR
            ctx.character(c)
            ctx.server.plan(kind, { fail = name }); act(); ctx.settle()
            T.eq(row(ctx).kind .. " " .. row(ctx).result, kind .. " " .. name); T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 3)
        end
    end
end)

both("each failure in the docs can be forced, and no other", true, function(ctx)
    local docs = {}
    for line in io.lines("docs/offline-levels.md") do
        local kinds, failures = line:match("^| (`[%l`, ]+`) |.-|.-| (.-) |$")
        for kind in (kinds or ""):gmatch("`(%l+)`") do docs[kind] = failures end
    end
    ctx.character(shop({ merchant = false }))
    local count = 0
    for kind, names in pairs(docs) do
        local clientHas = pcall(ctx.server.plan, kind, { drop = false })
        if clientHas then
            count = count + 1
            local _, err = pcall(ctx.server.plan, kind, { fail = "x" })
            local has = {}
            for name in err:match("Use one of: (.*)$"):gmatch("[%l%-]+") do
                has[name] = true
                if not names:find("`" .. name .. "`", 1, true) then error(kind .. ": the docs miss " .. name, 0) end
            end
            for name, only in names:gmatch("`([%l%-]+)`( ?%(?%a*)") do -- `busy` (Forever) is on one client
                local here = not only:find("(", 1, true) or only == (era() and " (Era" or " (Forever")
                if here and not has[name] and not (kind == "mailreturn" and name == "cod-mail" or era() and name == "not-enough-money") then error(kind .. ": the docs name " .. name, 0) end
            end
        end
    end
    T.eq(count >= 16, true)
end)

W.finish()
