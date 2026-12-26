-- The flows of one player on the shared offline server (#1138): sell, buy back, repair, train and bank space (tools/server-rules).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"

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
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end

local use = function(bag, slot) C_Container.UseContainerItem(bag, slot) end

both("sell: the item goes and the money comes with the reply", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(shop()); listen()
    use(0, 1); ctx.advance(0.6)
    T.eq(row(ctx).result, "sold"); T.eq(GetMoney(), 100); T.eq(C_Item.GetItemCount(42), 3)
    ctx.settle()
    T.eq(GetMoney(), 115); T.eq(C_Item.GetItemCount(42), 0); T.eq(GetNumBuybackItems(), 1)
    T.eq(heard(), "PLAYER_MONEY BAG_UPDATE BAG_UPDATE_DELAYED MERCHANT_UPDATE")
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
    T.eq(heard(), "PLAYER_MONEY UPDATE_INVENTORY_DURABILITY MERCHANT_UPDATE")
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
    T.eq(GetMoney(), 40); T.eq(heard(), "PLAYER_MONEY TRAINER_UPDATE")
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

local function post(letter, extra) local c = shop(extra); c.mail = { open = true, letter }; return c end
both("mail: an attachment with a price is taken and paid once", { delay = 1 }, function(ctx, heard, listen)
    ctx.character(post({ cod = 30, items = { { id = 60, name = "Gift" } } }, { bags = { [0] = { size = 4, slots = {} } } })); listen()
    TakeInboxItem(1, 1); TakeInboxItem(1, 1); T.eq(C_Mail.IsCommandPending(), true); ctx.settle()
    T.eq(row(ctx, 1).result, "taken"); T.eq(row(ctx, 2).result, "no-such-mail"); T.eq(C_Mail.IsCommandPending(), false)
    T.eq(GetMoney(), 70); T.eq(C_Item.GetItemCount(60), 1)
    T.eq(heard(), "PLAYER_MONEY BAG_UPDATE BAG_UPDATE_DELAYED MAIL_SUCCESS UI_ERROR_MESSAGE:" .. ERR_MAIL_DATABASE_ERROR .. " MAIL_FAILED")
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
    ctx.character(shop({ mail = { open = true, draft = { price = 30, money = 20 } } })); listen()
    ctx.server.plan("mailsend", { drop = true })
    SendMail("Friend", "Hi", ""); SendMail("Friend", "Hi", ""); ctx.settle()
    T.eq(#ctx.server.log(), 1); T.eq(GetMoney(), 100); ctx.reload(); T.eq(GetMoney(), 50)
end)
both("mail: a refused letter stays and costs nothing", true, function(ctx, heard, listen)
    ctx.character(shop({ mail = { open = true, draft = { price = 30 } } })); listen()
    ctx.server.plan("mailsend", { fail = "recipient-not-found" }); SendMail("Nobody", "Hi", ""); ctx.settle()
    T.eq(GetMoney(), 100); T.eq(heard(), "UI_ERROR_MESSAGE:" .. ERR_MAIL_TARGET_NOT_FOUND .. " MAIL_FAILED")
    SendMail("Friend", "Hi", ""); ctx.settle(); T.eq(GetMoney(), 70); T.eq(heard(), "MAIL_SEND_SUCCESS PLAYER_MONEY")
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
    GetQuestReward(); GetQuestReward(); ctx.settle(); T.eq(row(ctx, 2).result, "not-on-quest"); T.eq(GetMoney(), 100)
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
both("gossip: a choice of an older menu does nothing", { delay = 1 }, function(ctx)
    local function menu(name) return { gossip = { options = { { gossipOptionID = 5, name = name } } } } end
    ctx.character(menu("Old")); C_GossipInfo.SelectOption(5); ctx.character(menu("New")); ctx.settle()
    T.eq(row(ctx).result, "bad-choice")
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
    T.eq(row(ctx, 1).result, "flying"); T.eq(row(ctx, 2).result, "busy"); T.eq(GetMoney(), 40); T.eq(UnitOnTaxi("player"), true)
    T.eq(heard():match("^PLAYER_MONEY TAXIMAP_CLOSED PLAYER_CONTROL_LOST") ~= nil, true)
    ctx.character(shop({ location = map(600) })); TakeTaxiNode(2); ctx.settle()
    T.eq(row(ctx).result, "not-enough-money"); T.eq(UnitOnTaxi("player"), false)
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

W.finish()
