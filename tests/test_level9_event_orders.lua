-- The recorded orders of server replies (#1130, tests/fake_orders.lua): the events come in each order that the game showed, with its repeats and
-- its waits, and a callback reads the state of its own moment.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local orders = dofile("tests/fake_orders.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }

-- broken changes the loaded orders first: a planted fault, to prove that a check can fail.
local function play(client, fn, broken)
    local ok, err
    local spec = { toc = TOC[client], level = 9, server = { delay = 1 }, steps = { { hook = "t" } } }
    local r = Runner.run(spec, { hooks = { t = function(ctx) ok, err = pcall(fn, ctx); return true end }, eventOrders = broken })
    if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
    return ok, err
end
local function run(client, name, fn)
    test("event orders: " .. client .. " " .. name, function()
        local ok, err = play(client, fn)
        if not ok then error(err, 0) end
    end)
end
-- Calls fn(event, ...) for each of these events.
local function on(events, fn)
    local f = CreateFrame("Frame")
    for event in events:gmatch("[%u_]+") do f:RegisterEvent(event) end
    f:SetScript("OnEvent", function(_, ...) fn(...) end)
end
local function count(id) return C_Item.GetItemCount(id) end
-- The thing of a flow goes into the backpack, or into bag 1 when the recording has a single BAG_UPDATE: only bag 0 has a second one.
local function bags(bag, slots) return bag == 0 and { [0] = { size = 4, slots = slots or {} } } or { [0] = { size = 0, slots = {} }, [1] = { size = 4, slots = slots or {} } } end
local function empty() return bags(0) end
local function quest() return { id = 900, title = "Test hunt", complete = true, rewardMoney = 40, rewardXP = 100, rewards = { { id = 61, name = "Prize" } } } end
local function onLog() return C_QuestLog.IsOnQuest(900) == true end

-- Each flow: the start, the request and what the end must be.
local function graveyard(more)
    local p = { level = 5, health = 100, maxHealth = 100 }
    for k, v in pairs(more or {}) do p[k] = v end
    return { player = p, location = { mapID = 1, x = 0.5, y = 0.5, corpse = p.ghost and { mapID = 1, x = 0.5, y = 0.5, inRange = true } or nil } }
end
local function caster(more, castTime)
    local player = { level = 60, health = 100, maxHealth = 100, class = "MAGE", powerType = 0, power = 50, maxPower = 100, spellCosts = { [9] = { { type = 0, name = "MANA", cost = 30 } }, [8] = { { type = 0, name = "MANA", cost = 10 } } } }
    for k, v in pairs(more or {}) do player[k] = v end
    return { player = player, known = { 8, 9 }, target = { name = "Wolf", reaction = 2, health = 10, maxHealth = 10, hostile = true },
        spellbook = { tabs = { { spells = { { id = 8, name = "Spark", harmful = true, cooldown = 6 }, { id = 9, name = "Bolt", harmful = true, castTime = castTime or 500 } } } } } }
end
local function near(got, want, by) if math.abs(got - want) > by then error(("expected about %s, got %s"):format(want, tostring(got)), 2) end end
local function hunter(more)
    local player = { level = 20, xp = 0, xpMax = 21300, health = 100, maxHealth = 100 }
    for k, v in pairs(more or {}) do player[k] = v end
    return { player = player, reputation = { factions = { { id = 72, name = "Stormwind", standingID = 4, min = 0, max = 3000, value = 2990 } } } }
end
local function standing()
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local f = C_Reputation.GetFactionDataByID(72)
        return f.reaction .. "/" .. f.currentStanding
    end
    local _, _, rank, _, _, value = GetFactionInfoByID(72) -- Era
    return rank .. "/" .. value
end
local TEAM = { group = { members = { { name = "Ann", leader = true }, { name = "Ben" } } } }
local function alone() return not IsInGroup() end
-- An open trade with Ann, in which the player gives 30 copper.
local function trading(ctx)
    InitiateTrade("target"); ctx.settle(); ctx.server.act("Ann", "tradeanswer"); ctx.settle(); C_TradeInfo.SetTradeMoney(30); ctx.settle()
end
local TRADER = { money = 100, target = { name = "Ann", player = true, distance = 2 } }
local FLOWS = {
    -- The partner's accept uses up the plan of the order, so it is planned again.
    tradeaccept = { TRADER, function() AcceptTrade() end, function() return GetMoney() == 70 and UnitName("npc") == nil end,
        before = function(ctx, order) trading(ctx); ctx.server.act("Ann", "tradeaccept"); ctx.settle(); ctx.server.plan("tradeaccept", { order = order }) end },
    tradeclose = { TRADER, function() CloseTrade() end, function() return GetMoney() == 100 and UnitName("npc") == nil end, before = trading },
    groupleave = { TEAM, function() C_PartyInfo.LeaveParty() end, alone },
    groupremove = { TEAM, function(ctx) ctx.server.act("Ann", "groupremove", { name = UnitName("player") }) end, alone, direct = true },
    groupinvite = { { group = false }, function(ctx) ctx.server.act("Ann", "groupinvite") end, alone, direct = true },
    -- The server waits before the arrival: waits is that time.
    summonarrive = { { group = false }, function() C_SummonInfo.ConfirmSummon() end, function() return GetRealZoneText() == "Orgrimmar" end, waits = { far = 2.78, near = 0.52 },
        before = function(ctx, order) ctx.server.happen("summon", { by = "Ann", far = order == "far", location = { zone = "Orgrimmar" } }); ctx.settle() end },
    hit = { caster(nil, 5000), function(ctx) ctx.server.happen("hit", { damage = 10 }) end,
        function() local _, _, _, first, last = UnitCastingInfo("player"); return UnitHealth("player") == 90 and last - first == 5000 and first / 1000 > GetTime() - 2.7 end,
        before = function(ctx) CastSpellByID(9); ctx.advance(1.8) end },
    kill = { hunter({ xpMax = 100 }), function(ctx) ctx.server.happen("kill", { name = "Wolf", level = 20, reputation = { [72] = 25 } }) end,
        function() return UnitLevel("player") == 21 and UnitXP("player") == 45 and standing() == "5/3015" end },
    cast = { caster(), function() CastSpellByID(8) end, function() return UnitPower("player") == 40 end },
    castend = { caster(), function() end, function() return UnitPower("player") == 20 end, before = function(ctx) CastSpellByID(9); ctx.advance(0.5) end },
    interrupt = { caster(nil, 5000), function(ctx) ctx.server.happen("interrupt") end, function() return UnitPower("player") == 50 and not UnitCastingInfo("player") end,
        before = function(ctx) CastSpellByID(9); ctx.advance(1.2) end },
    caststart = { caster(nil, 5000), function() CastSpellByID(9) end, function() return UnitPower("player") == 50 and UnitCastingInfo("player") ~= nil end },
    death = { graveyard(), function(ctx) ctx.server.happen("death") end, function() return UnitIsDead("player") and not UnitIsGhost("player") and UnitHealth("player") == 0 end },
    release = { graveyard({ dead = true, health = 0 }), function() RepopMe() end, function() return UnitIsGhost("player") and UnitHealth("player") == 1 end },
    corpse = { graveyard({ ghost = true, health = 1 }), function() RetrieveCorpse() end, function() return not UnitIsDeadOrGhost("player") and UnitHealth("player") == 50 end },
    buy = { { money = 100, bags = empty(), merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 10 } } } },
        function() BuyMerchantItem(1) end, function() return GetMoney() == 90 and count(42) == 1 end },
    sell = { { money = 100, merchant = { name = "V", items = {} }, bags = bags(0, { { id = 42, name = "Pelt", count = 3, sellPrice = 5 } }) },
        function() C_Container.UseContainerItem(C_Container.GetContainerItemID(0, 1) and 0 or 1, 1) end, function() return GetMoney() == 115 and count(42) == 0 end },
    buyback = { { money = 100, bags = empty(), merchant = { name = "V", items = {}, buyback = { { item = { id = 42, name = "Pelt", count = 1 }, price = 10 } } } },
        function() BuybackItem(1) end, function() return GetMoney() == 90 and count(42) == 1 and GetNumBuybackItems() == 0 end },
    repair = { { money = 100, merchant = { name = "V", canRepair = true, items = {} }, equipment = { [5] = { id = 5, durability = 9, maxDurability = 10, repairCost = 20 } } },
        function() RepairAllItems() end, function() return GetMoney() == 80 and GetInventoryItemDurability(5) == 10 end },
    train = { { money = 100, trainer = { open = true, services = { { name = "Fire", category = "available", cost = 60 } } } },
        function() BuyTrainerService(1) end, function() return GetMoney() == 40 end },
    mailtake = { { money = 100, bags = empty(), mail = { open = true, { items = { { id = 60, name = "Gift" } } } } },
        function() TakeInboxItem(1, 1) end, function() return count(60) == 1 end },
    mailsend = { { money = 100, bags = { [0] = { size = 2, slots = { { id = 42, name = "Pelt", count = 1 } } } }, mail = { open = true, draft = { price = 30 } } },
        function() SetSendMailShowing(true); C_Container.PickupContainerItem(0, 1); ClickSendMailItemButton(1); SendMail("Friend", "Hi", "") end,
        function() return GetMoney() == 70 and count(42) == 0 end },
    questaccept = { { questgiver = { available = { { id = 900, title = "Test hunt" } } } },
        function() SelectAvailableQuest(1); AcceptQuest() end, onLog },
    questreward = { { money = 100, player = { level = 5, xp = 0 }, bags = empty(), quests = { quest() }, questgiver = { active = { quest() } } },
        function() SelectActiveQuest(1); GetQuestReward() end,
        function() return GetMoney() == 140 and count(61) == 1 and UnitXP("player") == 100 and not onLog() and C_QuestLog.IsQuestFlaggedCompleted(900) end },
    loot = { { money = 100, bags = empty(), loot = { { id = 50, name = "Shell", count = 1 } } },
        function() LootSlot(1) end, function() return count(50) == 1 end },
    taxi = { { money = 100, location = { mapID = 1, taxiMapID = 1, maps = { [1] = { taxiNodes = { { slotIndex = 1, type = "CURRENT", name = "A" },
            { slotIndex = 2, type = "REACHABLE", name = "B", cost = 60 } } } } } },
        function() TakeTaxiNode(2) end, function() return GetMoney() == 40 and UnitOnTaxi("player") end },
}
-- A window with one thing left closes, with two it stays open. Money has no item message.
local SHELF = { ["slot-first"] = { { id = 50, name = "Shell", count = 1 }, { id = 51, name = "Claw", count = 1 } }, money = { { money = 7 }, { id = 51, name = "Claw", count = 1 } } }
-- The model takes an attached item out of the bags before the letter is sent (#1168). So those events do not come with the reply.
local ABSENT = { mailsend = { BAG_UPDATE = true, BAG_UPDATE_DELAYED = true } }

for _, client in ipairs({ "era", "forever" }) do
    for kind, list in pairs(orders.orders[client]) do
        for _, o in ipairs(list) do
            run(client, kind .. " " .. o.name .. ": every event, repeat and wait of the recording", function(ctx)
                local flow, want, names = FLOWS[kind], {}, {}
                for times in ((o.asked or ""):gmatch("[%u_*%d]+")) do
                    local event, n = times:match("([%u_]+)%*?(%d*)")
                    for _ = 1, tonumber(n) or 1 do want[#want + 1] = "-1000 " .. event end
                    names[event] = true
                end
                local told = true
                for _, frame in ipairs(orders.parse(o.events)) do
                    for _, step in ipairs(frame) do
                        -- These flows give one thing, so the messages of a second thing do not come.
                        if not step.added then told = step.event == "BAG_UPDATE" or not step.optional end
                        if told and not (ABSENT[kind] or {})[step.event] then
                            names[step.event] = true
                            for _ = 1, step.times do want[#want + 1] = frame.at .. " " .. step.event end
                        end
                    end
                end
                local list = {}
                for event in pairs(names) do list[#list + 1] = event end
                local updates = 0
                for _, frame in ipairs(orders.parse(o.events)) do for _, step in ipairs(frame) do
                    if step.event == "BAG_UPDATE" then updates = updates + 1 end
                end end
                local start = {}
                for k, v in pairs(flow[1]) do start[k] = v end
                if start.bags and updates == 1 and not ABSENT[kind] then start.bags = bags(1, start.bags[0].slots) end
                ctx.character(start)
                if kind == "loot" and SHELF[o.name] then ctx.character({ loot = SHELF[o.name] }) end
                ctx.server.plan(kind, { order = o.name })
                if flow.before then flow.before(ctx, o.name) end
                local got, from, open = {}, 0, false
                on(table.concat(list, " "), function(event)
                    local after = GetTime() - from + (flow.direct and 0.5 or 0) - (flow.waits and flow.waits[o.name] or 0) -- another player's request is on the server at once
                    if open and (after == 0 and not flow.waits or after > 0.999) then got[#got + 1] = ("%d %s"):format(math.floor((after - 1) * 1000 + 0.5), event) end
                end)
                from, open = GetTime(), true
                flow[2](ctx)
                for _ = 1, flow.waits and 5000 or 2000 do ctx.advance(0.001) end
                T.eq(table.concat(got, ", "), table.concat(want, ", "))
                T.eq(o.name == "money" and GetMoney() == 107 or flow[3](), true, "the end state")
                local row
                for _, x in ipairs(ctx.server.log()) do if x.kind == kind then row = x end end
                T.eq(row.order, o.name)
                T.eq(row.orderFrom, orders.sources[o.from].kind .. " " .. orders.sources[o.from].build)
            end)
        end
    end
end

-- What a callback reads. A part of the change that the client did not hear of yet still has its old value.
local function seen(ctx, kind, order, events, read)
    local out, last = {}, nil
    ctx.character(FLOWS[kind][1])
    ctx.server.plan(kind, { order = order })
    on(events, function(event)
        local text = event .. " " .. read()
        if text ~= last then out[#out + 1] = text end -- the repeats read the same
        last = text
    end)
    FLOWS[kind][2](); ctx.settle()
    T.eq(FLOWS[kind][3](), true, "the end state")
    return table.concat(out, ", ")
end
local function purse(id) return function() return GetMoney() .. "/" .. count(id) end end
run("forever", "state: the goods are there before the money goes", function(ctx)
    T.eq(seen(ctx, "buy", "money-late", "BAG_UPDATE PLAYER_MONEY", purse(42)), "BAG_UPDATE 100/1, PLAYER_MONEY 90/1")
end)
run("forever", "state: both have changed when they come in one frame", function(ctx)
    T.eq(seen(ctx, "buy", "goods-first", "BAG_UPDATE PLAYER_MONEY", purse(42)), "BAG_UPDATE 90/1, PLAYER_MONEY 90/1")
end)
run("forever", "state: MAIL_SUCCESS comes before the item is in the bags", function(ctx)
    T.eq(seen(ctx, "mailtake", "bags-late", "MAIL_SUCCESS BAG_UPDATE", purse(60)), "MAIL_SUCCESS 100/0, BAG_UPDATE 100/1")
end)
run("forever", "state: a sent letter still costs nothing at MAIL_SEND_SUCCESS", function(ctx)
    T.eq(seen(ctx, "mailsend", "money-late", "MAIL_SEND_SUCCESS PLAYER_MONEY", GetMoney), "MAIL_SEND_SUCCESS 100, PLAYER_MONEY 70")
end)
run("forever", "state: a cleared loot slot is empty before the item is in the bags", function(ctx)
    T.eq(seen(ctx, "loot", "slot-first", "LOOT_SLOT_CLEARED BAG_UPDATE", function() return tostring(LootSlotHasItem(1)) .. "/" .. count(50) end),
        "LOOT_SLOT_CLEARED false/0, BAG_UPDATE false/1")
end)
local function questState() return ("%s/%d/%d/%d"):format(onLog() and "log" or "off", GetMoney(), UnitXP("player"), count(61)) end
local QUEST = "QUEST_TURNED_IN PLAYER_XP_UPDATE BAG_UPDATE QUEST_REMOVED"
run("forever", "state: a quest stays on the log from QUEST_TURNED_IN to QUEST_REMOVED", function(ctx)
    T.eq(seen(ctx, "questreward", "experience-late", QUEST, questState),
        "QUEST_TURNED_IN log/100/0/0, PLAYER_XP_UPDATE log/140/100/1, BAG_UPDATE log/140/100/1, QUEST_REMOVED off/140/100/1")
end)
run("forever", "state: QUEST_REMOVED before QUEST_TURNED_IN", function(ctx)
    T.eq(seen(ctx, "questreward", "removed-first", QUEST, questState),
        "PLAYER_XP_UPDATE log/140/100/0, QUEST_REMOVED off/140/100/0, BAG_UPDATE off/140/100/1, QUEST_TURNED_IN off/140/100/1, BAG_UPDATE off/140/100/1")
end)
run("era", "state: Era ends a quest in two frames", function(ctx)
    T.eq(seen(ctx, "questreward", "removed-last", QUEST, questState), "QUEST_TURNED_IN log/100/0/0, "
        .. "BAG_UPDATE off/140/100/1, QUEST_REMOVED off/140/100/1, PLAYER_XP_UPDATE off/140/100/1, BAG_UPDATE off/140/100/1")
end)

-- Two different rewards go into two bags of one slot each. Each bag is told once before anything is told again, at the places of the recording.
local function twoBags(ctx)
    local q = quest(); q.rewards = { { id = 61, name = "Prize" }, { id = 62, name = "Token" } }
    ctx.character({ money = 100, player = { level = 5, xp = 0 }, bags = { [0] = { size = 1, slots = {} }, [1] = { size = 1, slots = {} } },
        quests = { q }, questgiver = { active = { q } } })
    ctx.server.plan("questreward", { order = "removed-last" })
    local got = {}
    on("BAG_UPDATE BAG_UPDATE_DELAYED QUEST_REMOVED PLAYER_XP_UPDATE", function(event, bag)
        got[#got + 1] = event == "BAG_UPDATE" and ("BAG_UPDATE(%d) %d/%d"):format(bag, count(61), count(62)) or event
    end)
    SelectActiveQuest(1); GetQuestReward(); ctx.settle()
    T.eq(table.concat(got, ", "), "BAG_UPDATE(0) 1/1, BAG_UPDATE(-2) 1/1, QUEST_REMOVED, PLAYER_XP_UPDATE, BAG_UPDATE(1) 1/1, BAG_UPDATE_DELAYED")
    T.eq(C_Container.GetContainerItemID(0, 1), 61); T.eq(C_Container.GetContainerItemID(1, 1), 62)
end
run("era", "each bag of a turn-in is told once, and the second one at the second place", twoBags)
test("event orders: era the last bag told twice fails the check", function()
    local ok, err = play("era", twoBags, function(M)
        local add = M.add
        M.add = function(client, frames, ...) -- the old fault: the first place tells every bag, a later one the last bag again
            add(client, frames, ...)
            local first, all = nil, frames.told.BAG_UPDATE
            for _, frame in ipairs(frames) do for _, step in ipairs(frame) do
                if step.event == "BAG_UPDATE" and step.sent then
                    step.sent = first and { { event = all[#all] } } or { { event = all[1] }, { event = all[2] }, { event = all[3] } }
                    first = true
                end
            end end
        end
    end)
    T.eq(ok, false); T.eq(tostring(err):find("BAG_UPDATE(1) 1/1, BAG_UPDATE(1) 1/1, QUEST_REMOVED", 1, true) ~= nil, true, tostring(err))
end)
run("forever", "each of four rewards has its messages at the recorded places", function(ctx)
    local q = quest(); q.rewards = {}
    for i = 1, 4 do q.rewards[i] = { id = 60 + i, name = "Prize " .. i } end
    ctx.character({ money = 100, player = { level = 5, xp = 0 }, bags = { [0] = { size = 6, slots = {} } }, quests = { q }, questgiver = { active = { q } } })
    ctx.server.plan("questreward", { order = "removed-just-before" })
    local got, from = {}, nil
    on("ITEM_PUSH CHAT_MSG_LOOT", function(event, text)
        got[#got + 1] = ("%d %s"):format(math.floor((GetTime() - from - 1) * 1000 + 0.5), event == "ITEM_PUSH" and event or text:match("Prize %d") or "?")
    end)
    from = GetTime(); SelectActiveQuest(1); GetQuestReward()
    for _ = 1, 1500 do ctx.advance(0.001) end
    T.eq(table.concat(got, ", "), "28 ITEM_PUSH, 29 Prize 1, 29 ITEM_PUSH, 30 Prize 2, 30 ITEM_PUSH, 30 Prize 3, 30 ITEM_PUSH, 30 Prize 4")
end)
run("era", "one bag that the recording updates twice is told twice", function(ctx)
    ctx.character(FLOWS.questreward[1])
    ctx.server.plan("questreward", { order = "removed-last" })
    local got = {}
    on("BAG_UPDATE QUEST_REMOVED", function(event, bag) got[#got + 1] = event == "BAG_UPDATE" and bag or event end)
    SelectActiveQuest(1); GetQuestReward(); ctx.settle()
    T.eq(table.concat(got, " "), "0 -2 QUEST_REMOVED 0 -2") -- the bag IDs of the recording, episode 25
end)
run("forever", "more bags than the recording had are all told, before BAG_UPDATE_DELAYED", function(ctx)
    ctx.character({ money = 100, merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 1, quantity = 3, maxStack = 1 } } },
        bags = { [0] = { size = 1, slots = {} }, [1] = { size = 1, slots = {} }, [2] = { size = 1, slots = {} } } })
    ctx.server.plan("buy", { order = "goods-first" })
    local got = {}
    on("BAG_UPDATE BAG_UPDATE_DELAYED", function(event, bag) got[#got + 1] = event == "BAG_UPDATE" and bag or event end)
    BuyMerchantItem(1); ctx.settle()
    T.eq(count(42), 3); T.eq(table.concat(got, " "), "0 -1 1 2 BAG_UPDATE_DELAYED")
end)

-- Kills, for a character of level 20: 145 is 20 * 5 + 45. A higher creature gives 5% more for each level, up to 20%. A lower one loses 1/11 for each level.
for _, client in ipairs({ "era", "forever" }) do
    run(client, "the experience of a kill follows the levels", function(ctx)
        for mob, xp in pairs({ [20] = 145, [21] = 152, [24] = 174, [30] = 174, [18] = 119, [16] = 92, [14] = 66, [13] = 0, [5] = 0 }) do
            ctx.character(hunter()); ctx.server.happen("kill", { name = "Wolf", level = mob }); ctx.settle(); T.eq(UnitXP("player"), xp, "a creature of level " .. mob)
        end
        ctx.character(hunter()); ctx.server.happen("kill", { name = "Ogre", level = 20, elite = true }); ctx.settle(); T.eq(UnitXP("player"), 290)
        ctx.character(hunter({ level = 60 })); ctx.server.happen("kill", { name = "Wolf", level = 60 }); ctx.settle(); T.eq(UnitXP("player"), 0)
        ctx.character(hunter({ dead = true, health = 0 })); ctx.server.happen("kill", { name = "Wolf", level = 20, reputation = { [72] = 5 } }); ctx.settle()
        T.eq(UnitXP("player"), 0); T.eq(standing(), "4/2995") -- a dead member still gets the reputation
        ctx.character(hunter()); ctx.character({ rest = { exhaustion = 100 } }); ctx.server.happen("kill", { name = "Wolf", level = 20 }); ctx.settle()
        T.eq(UnitXP("player"), 245); T.eq(GetXPExhaustion(), nil) -- 145, and what was left of the rest
    end)
    run(client, "the reputation of a kill stops at its highest rank, and a kill of others gives nothing", function(ctx)
        ctx.character(hunter()); ctx.server.happen("kill", { name = "Wolf", xp = 5, reputation = { [72] = 25 }, upTo = 4 }); ctx.settle(); T.eq(standing(), "4/2999")
        ctx.server.plan("kill", { fail = "not-credited" }); ctx.server.happen("kill", { name = "Wolf", xp = 5, reputation = { [72] = 25 } }); ctx.settle()
        T.eq(UnitXP("player"), 5); T.eq(standing(), "4/2999")
        T.raises(function() ctx.server.happen("kill", { reputation = { [99] = 1 } }) end, "a kill names a faction that the character does not have: 99")
    end)
end
run("forever", "level, experience and standing change with their own events", function(ctx)
    ctx.character(hunter({ xpMax = 100 })); ctx.server.plan("kill", { order = "level-before-experience" })
    local got, from = {}, GetTime()
    on("CHAT_MSG_COMBAT_XP_GAIN PLAYER_LEVEL_UP PLAYER_LEVEL_CHANGED PLAYER_XP_UPDATE", function(event)
        got[#got + 1] = ("%d %s %d"):format(math.floor((GetTime() - from - 1) * 1000 + 0.5), event, UnitLevel("player"))
    end)
    ctx.server.happen("kill", { name = "Wolf", level = 20 }); for _ = 1, 1500 do ctx.advance(0.001) end
    T.eq(table.concat(got, ", "), "0 CHAT_MSG_COMBAT_XP_GAIN 20, 7 PLAYER_LEVEL_UP 21, 107 PLAYER_LEVEL_CHANGED 21, 108 PLAYER_XP_UPDATE 21, 108 PLAYER_XP_UPDATE 21")
end)

-- Casts.
local CASTS = "UNIT_SPELLCAST_SENT UNIT_SPELLCAST_START UNIT_SPELLCAST_SUCCEEDED UNIT_SPELLCAST_STOP UNIT_SPELLCAST_FAILED UNIT_SPELLCAST_INTERRUPTED UI_ERROR_MESSAGE"
local function heard(read)
    local got, from = {}, GetTime()
    on(CASTS, function(event, a, b)
        got[#got + 1] = ("%d %s%s"):format(math.floor((GetTime() - from) * 1000 + 0.5), event:gsub("UNIT_SPELLCAST_", ""), event == "UI_ERROR_MESSAGE" and ":" .. b or read and " " .. read() or "")
    end)
    return got
end
for _, client in ipairs({ "era", "forever" }) do
    run(client, "an instant cast: power and cooldown change with the reply", function(ctx)
        ctx.character(caster()); local got = heard(function() return UnitPower("player") .. "/" .. (C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(8).duration or select(2, GetSpellCooldown(8))) end)
        CastSpellByID(8); T.eq(#got, 0); T.eq(UnitPower("player"), 50); ctx.settle()
        T.eq(table.concat(got, ", "), "0 SENT 40/6, 0 SUCCEEDED 40/6"); T.eq(ctx.server.log()[1].result, "cast")
        -- The client knows its own cooldown: it refuses at once and asks nothing.
        CastSpellByID(8); T.eq(got[3]:match("FAILED"), "FAILED"); T.eq(got[4]:match("UI_ERROR_MESSAGE:(.*)"), ERR_ABILITY_COOLDOWN); T.eq(#ctx.server.log(), 1)
    end)
    run(client, "a cast with a cast time: the power goes at its end", function(ctx)
        ctx.character(caster()); local got = heard(function() return UnitPower("player") .. (UnitCastingInfo("player") and " casting" or "") end)
        CastSpellByID(9); for _ = 1, 1700 do ctx.advance(0.001) end
        T.eq(table.concat(got, ", "), "1000 SENT 50 casting, 1000 START 50 casting, 1500 SUCCEEDED 20, 1500 STOP 20")
        CastSpellByID(9); T.eq(#got, 6); T.eq(got[6]:match("UI_ERROR_MESSAGE:(.*)"), ERR_OUT_OF_MANA) -- 20 left and it costs 30
    end)
    run(client, "a second press during a cast is refused by the client", function(ctx)
        ctx.character(caster()); CastSpellByID(9); ctx.advance(1.1); local got = heard()
        CastSpellByID(8); T.eq(got[1], "0 FAILED"); T.eq(got[2], "0 UI_ERROR_MESSAGE:" .. SPELL_FAILED_SPELL_IN_PROGRESS); T.eq(#ctx.server.log() , 2)
    end)
    run(client, "two presses before the first reply: the server refuses the second one", function(ctx)
        ctx.character(caster()); CastSpellByID(8); CastSpellByID(8); CastSpellByID(9); CastSpellByID(9); ctx.settle()
        local log = ctx.server.log()
        T.eq(log[1].result .. " " .. log[2].result .. " " .. log[3].result .. " " .. log[4].result, "cast not-ready started cast-in-progress"); T.eq(UnitPower("player"), 10)
    end)
    run(client, "each refusal of the server costs nothing", function(ctx)
        for _, fail in ipairs({ "out-of-range", "line-of-sight", "not-facing", "bad-target", "no-power", "not-ready", "moving", "cast-in-progress", "caster-dead" }) do
            for _, spell in ipairs({ 8, 9 }) do
                ctx.character(caster()); ctx.server.plan(spell == 8 and "cast" or "caststart", { fail = fail })
                local got = heard(); CastSpellByID(spell); ctx.settle()
                T.eq(ctx.server.log()[#ctx.server.log()].result, fail); T.eq(UnitPower("player"), 50); T.eq((UnitCastingInfo("player")), nil); T.eq(#got, 3, fail)
                T.eq(got[1]:match("SENT") and got[2]:match("FAILED") and got[3]:match("UI_ERROR"), "UI_ERROR")
            end
        end
    end)
    run(client, "a cast that fails at its end takes no power", function(ctx)
        for _, fail in ipairs({ "moving", "line-of-sight", "bad-target", "no-power" }) do
            ctx.character(caster()); ctx.server.plan("castend", { fail = fail })
            local got = heard(); CastSpellByID(9); ctx.settle()
            T.eq(UnitPower("player"), 50); T.eq((UnitCastingInfo("player")), nil); T.eq(got[3]:match("INTERRUPTED"), "INTERRUPTED"); T.eq(got[4]:match("STOP"), "STOP")
        end
    end)
    run(client, "the player stops a cast, and its end changes nothing", function(ctx)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.1); local got = heard(); SpellStopCasting(); ctx.settle()
        T.eq(table.concat(got, ", "), "0 STOP"); T.eq(UnitPower("player"), 50); T.eq(ctx.server.log()[2].result, "stopped")
    end)
end
for order, want in pairs({ ["interrupted-stop-repeated"] = "0 INTERRUPTED , 0 STOP , 0 INTERRUPTED , 0 INTERRUPTED ",
    ["interrupted-again-200ms"] = "0 INTERRUPTED , 0 STOP , 200 INTERRUPTED , 200 INTERRUPTED , 200 INTERRUPTED " }) do
    run("forever", "an interrupt is told more than once and counts once: " .. order, function(ctx)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.1)
        ctx.server.plan("interrupt", { order = order, delay = 0 })
        local got = heard(function() return UnitCastingInfo("player") and "casting" or "" end)
        ctx.server.happen("interrupt", { by = "Creature-0-1-1-1-1-1" }); for _ = 1, 700 do ctx.advance(0.001) end; ctx.settle()
        T.eq(table.concat(got, ", "), want); T.eq(UnitPower("player"), 50)
        T.eq(ctx.server.log()[2].result .. " " .. ctx.server.log()[3].result, "stopped interrupted")
    end)
end

-- Every refusal of the rule sheet that follows from the state of the character, and the ones that only a plan can cause.
local function spell8(more, player)
    local c = caster(player)
    for k, v in pairs(more) do c.spellbook.tabs[1].spells[1][k] = v end
    return c
end
local FORMS = { { name = "Battle Stance", spellID = 2457 }, { name = "Bear Form", spellID = 5487 } }
local STATES = {
    { "not-standing", spell8({ needsStanding = true }, { sitting = true }), "SPELL_FAILED_NOT_STANDING" },
    { "in-combat", spell8({ outOfCombat = true }, { combat = true }), "SPELL_FAILED_AFFECTING_COMBAT" },
    { "wrong-stance", spell8({ needsForm = 2 }, { forms = FORMS, form = 1 }), "SPELL_FAILED_ONLY_SHAPESHIFT", "Bear Form" },
    { "not-stealthed", spell8({ needsStealth = true }), "SPELL_FAILED_ONLY_STEALTHED" },
}
for _, client in ipairs({ "era", "forever" }) do
    run(client, "the state of the character refuses a cast", function(ctx)
        for _, x in ipairs(STATES) do
            ctx.character(x[2]); local got = heard(); CastSpellByID(8); ctx.settle()
            T.eq(ctx.server.log()[#ctx.server.log()].result, x[1]); T.eq(UnitPower("player"), 50)
            T.eq(got[3]:match("UI_ERROR_MESSAGE:(.*)"), (_G[x[3]]:gsub("%%s", x[4] or "")), x[1])
        end
        ctx.character(spell8({ needsForm = 2, needsStealth = true, needsStanding = true, outOfCombat = true }, { forms = FORMS, form = 2, stealthed = true }))
        CastSpellByID(8); ctx.settle(); T.eq(ctx.server.log()[#ctx.server.log()].result, "cast")
    end)
    run(client, "the other refusals of the rule sheet come from a plan, each with its own text", function(ctx)
        for fail, text in pairs({ ["spell-disabled"] = "SPELL_UNAVAILABLE", ["caster-state"] = "CASTER_AURASTATE", ["stronger-buff"] = "AURA_BOUNCED", ["target-not-dead"] = "TARGET_NOT_DEAD",
            tapped = "CANT_CAST_ON_TAPPED", ["on-taxi"] = "NOT_ON_TAXI", ["too-close"] = "TOO_CLOSE", ["no-combo-points"] = "NO_COMBO_POINTS", ["wrong-weapon"] = "EQUIPPED_ITEM_CLASS",
            ["no-reagents"] = "REAGENTS", stunned = "STUNNED", confused = "CONFUSED", fleeing = "FLEEING", charmed = "CHARMED", silenced = "SILENCED", pacified = "PACIFIED",
            ["nothing-to-dispel"] = "NOTHING_TO_DISPEL", ["only-above-water"] = "ONLY_ABOVEWATER", ["only-underwater"] = "ONLY_UNDERWATER",
            ["only-outdoors"] = "ONLY_OUTDOORS", ["only-indoors"] = "ONLY_INDOORS" }) do
            ctx.character(spell8({ needs = "Thing" })); ctx.server.plan("cast", { fail = fail }); local got = heard(); CastSpellByID(8); ctx.settle()
            T.eq(got[3]:match("UI_ERROR_MESSAGE:(.*)"), (_G["SPELL_FAILED_" .. text]:gsub("%%s", "Thing")), fail); T.eq(UnitPower("player"), 50)
        end
    end)
    run(client, "the global cooldown starts with the cast, and a stopped cast gives it back", function(ctx)
        local c = caster({ power = 100 }); c.spellbook.tabs[1].spells[1].gcd, c.spellbook.tabs[1].spells[2].gcd = 1.5, 1.5; c.spellbook.tabs[1].spells[1].cooldown = nil
        local function wait(id) if C_Spell.GetSpellCooldown then return C_Spell.GetSpellCooldown(id).duration end; return (select(2, GetSpellCooldown(id))) end
        ctx.character(c); CastSpellByID(8); CastSpellByID(8); ctx.settle()
        T.eq(ctx.server.log()[2].result, "not-ready"); T.eq(wait(8), 1.5); T.eq(wait(9), 1.5)
        CastSpellByID(9); T.eq(#ctx.server.log(), 2); ctx.advance(1.6); T.eq(wait(9), 0)
        CastSpellByID(9); ctx.advance(1.1); T.eq(wait(8), 1.5); SpellStopCasting(); T.eq(wait(8), 0)
    end)
    run(client, "damage pushes the cast back, and its end comes later", function(ctx)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(3) -- started at 1, so 2 s are done
        local _, _, _, first, last = UnitCastingInfo("player")
        local steps = client == "era" and { 1000, 800, 600 } or { 500, 500, 500 }
        local total = 0
        for _, more in ipairs(steps) do
            ctx.server.plan("hit", { delay = 0 }); ctx.server.happen("hit", { damage = 5 }); ctx.advance(0)
            total = total + more; local _, _, _, start, stop = UnitCastingInfo("player"); near(start, first + total, 2); near(stop, last + total, 2)
        end
        T.eq(UnitHealth("player"), 85); T.eq(UnitPower("player"), 50)
        local got = heard(); ctx.advance(1 + total / 1000 - 0.1); T.eq(#got, 0); ctx.advance(0.2); T.eq(got[1]:match("SUCCEEDED"), "SUCCEEDED"); T.eq(UnitPower("player"), 20)
    end)
    run(client, "walking stops a cast with a cast time", function(ctx)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.1); MoveForwardStart(); T.eq((UnitCastingInfo("player")), nil); MoveForwardStop(); ctx.settle(); T.eq(UnitPower("player"), 50)
        ctx.character(caster(nil, 3000)); MoveForwardStart(); CastSpellByID(9); ctx.settle(); T.eq((UnitCastingInfo("player")), nil); T.eq(UnitPower("player"), 50)
        local results = {}; for _, x in ipairs(ctx.server.log()) do results[#results + 1] = x.result end
        T.eq(table.concat(results, " "), client == "forever" and "started stopped moving" or "started stopped started stopped"); MoveForwardStop()
    end)
    run(client, "a player offers life: the first offer stays, and one answer counts", function(ctx)
        local c = graveyard(); ctx.character(c); local got = {}
        on("RESURRECT_REQUEST PLAYER_ALIVE PLAYER_UNGHOST", function(event, name) got[#got + 1] = event .. ":" .. tostring(name) .. (UnitIsDeadOrGhost("player") and " dead" or " alive") end)
        ctx.server.happen("offer", { name = "Ann", health = 40 }); ctx.settle(); T.eq(ctx.server.log()[1].result, "not-dead")
        ctx.server.happen("death"); ctx.settle(); ctx.server.happen("offer", { name = "Ann", health = 40 }); ctx.server.happen("offer", { name = "Bob", health = 90 }); ctx.settle()
        T.eq(ResurrectGetOfferer(), "Ann"); AcceptResurrect(); AcceptResurrect(); T.eq(UnitIsDeadOrGhost("player"), true); ctx.settle()
        T.eq(UnitHealth("player"), 40); T.eq(table.concat(got, ", "), "RESURRECT_REQUEST:Ann dead, PLAYER_ALIVE:nil alive")
        local log = ctx.server.log(); T.eq(log[4].result .. " " .. log[5].result .. " " .. log[6].result, "already-offered revived no-offer")
        ctx.server.happen("death"); ctx.settle(); ctx.server.happen("offer", { name = "Bob" }); ctx.settle(); DeclineResurrect(); AcceptResurrect(); ctx.settle(); T.eq(UnitIsDead("player"), true)
    end)
    run(client, "the spirit healer takes a quarter of the durability and leaves a sickness", function(ctx)
        local c = graveyard(); c.player.level, c.player.dead, c.player.ghost, c.player.health = 15, false, true, 1
        c.interaction = { type = Enum.PlayerInteractionType.SpiritHealer }
        c.equipment = { [1] = { id = 100, name = "Helm", durability = 40, maxDurability = 40 } }
        c.bags = { [0] = { size = 4, slots = { { id = 101, name = "Sword", count = 1, durability = 20, maxDurability = 20 } } } }; ctx.character(c)
        local slot, before, most; for i = 1, 18 do local now, max = GetInventoryItemDurability(i); if max then slot, before, most = i, now, max break end end
        C_PlayerInteractionManager.ConfirmationInteraction(Enum.PlayerInteractionType.SpiritHealer); T.eq(UnitIsGhost("player"), true); ctx.settle()
        T.eq(UnitIsGhost("player"), false); T.eq(UnitHealth("player"), math.floor(UnitHealthMax("player") / 2)); T.eq((GetInventoryItemDurability(slot)), before - math.floor(most / 4)); T.eq((C_Container.GetContainerItemDurability(0, 1)), 15)
        local sick; for i = 1, 40 do local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HARMFUL"); if a and a.spellId == 15007 then sick = a end end
        T.eq(sick.duration, 300) -- one minute for each level above 10, at most 10
        C_PlayerInteractionManager.ConfirmationInteraction(Enum.PlayerInteractionType.SpiritHealer); ctx.settle(); T.eq(ctx.server.log()[2].result, "not-a-ghost")
    end)
    run(client, "a player who does not release is released after 6 minutes", function(ctx)
        ctx.character(graveyard()); ctx.server.happen("death"); ctx.settle(); near(GetReleaseTimeRemaining(), 360, 2)
        ctx.advance(355); T.eq(UnitIsGhost("player"), false); ctx.advance(10); T.eq(UnitIsGhost("player"), true)
    end)
    run(client, "a swing that cannot land says so once", function(ctx)
        local c = caster(); c.actionbars = { { type = "spell", id = 6603, attack = true } }; ctx.character(c)
        ctx.server.happen("swing", { damage = 3 }); ctx.settle(); T.eq(ctx.server.log()[1].result, "not-attacking")
        StartAttack(); local got = heard()
        for _, fail in ipairs({ "not-in-range", "not-in-range", "not-facing" }) do ctx.server.plan("swing", { fail = fail }); ctx.server.happen("swing", { damage = 3 }); ctx.settle() end
        T.eq(#got, 2); T.eq(got[1]:match("UI_ERROR_MESSAGE:(.*)"), ERR_BADATTACKPOS); T.eq(got[2]:match("UI_ERROR_MESSAGE:(.*)"), ERR_BADATTACKFACING); T.eq(UnitHealth("target"), 10)
        ctx.server.happen("swing", { damage = 3 }); ctx.settle(); T.eq(UnitHealth("target"), 7)
        ctx.server.plan("swing", { fail = "not-in-range" }); ctx.server.happen("swing", { damage = 3 }); ctx.settle(); T.eq(#got, 3) -- a hit makes the next error new
        ctx.server.plan("swing", { fail = "attack-dead" }); ctx.server.happen("swing", { damage = 3 }); ctx.settle(); ctx.server.happen("swing", { damage = 3 }); ctx.settle()
        T.eq(ctx.server.log()[#ctx.server.log()].result, "not-attacking")
    end)
end

-- Two changes on their way at once: the server decides with what it did already, not with what the client heard.
local function results(ctx) local out = {}; for _, x in ipairs(ctx.server.log()) do out[#out + 1] = tostring(x.result) end; return table.concat(out, " ") end
local function power() return UnitPower("player") end
local function helm(c) c.equipment = { [1] = { id = 100, name = "Helm", durability = 40, maxDurability = 40 } }; return c end
local function healerNear(c) c.interaction = { type = Enum.PlayerInteractionType.SpiritHealer }; return c end
local function confirmHealer() C_PlayerInteractionManager.ConfirmationInteraction(Enum.PlayerInteractionType.SpiritHealer) end
for _, client in ipairs({ "era", "forever" }) do
    run(client, "overlap: two kills share the rest, the level and the rank", function(ctx)
        ctx.character(hunter()); ctx.character({ rest = { exhaustion = 100 } })
        for _ = 1, 2 do ctx.server.happen("kill", { name = "Wolf", xp = 100 }) end; ctx.settle(); T.eq(UnitXP("player"), 300); T.eq(GetXPExhaustion(), nil)
        ctx.character(hunter({ xpMax = 100 })); ctx.server.happen("kill", { level = 20 }); ctx.server.happen("kill", { level = 21 }); ctx.settle(); T.eq(UnitLevel("player"), 21); T.eq(UnitXP("player"), 195)
        ctx.character(hunter()); if client == "forever" then ctx.server.plan("kill", { order = "experience-141ms" }) end
        ctx.server.happen("kill", { reputation = { [72] = 25 }, upTo = 4 }); ctx.server.happen("kill", { reputation = { [72] = -10 } }); for _ = 1, 1600 do ctx.advance(0.001) end; T.eq(standing(), "4/2989")
    end)
    run(client, "overlap: death with a second death, a cast, a hit and a kill", function(ctx)
        ctx.character(helm(graveyard())); local deaths = 0; on("PLAYER_DEAD", function() deaths = deaths + 1 end)
        ctx.server.happen("death"); ctx.server.happen("death"); ctx.settle(); T.eq(results(ctx), "died already-dead"); T.eq((GetInventoryItemDurability(1)), 36)
        ctx.character(caster()); ctx.server.happen("death"); CastSpellByID(9); CastSpellByID(8); ctx.server.happen("hit", { damage = 5 }); ctx.server.happen("kill", { xp = 5, name = "Wolf" }); ctx.settle()
        T.eq(results(ctx):match("died caster%-dead caster%-dead already%-dead credited$") ~= nil, true); T.eq(power(), 50); T.eq(UnitXP("player"), 0)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.5); ctx.server.happen("death"); ctx.settle(); T.eq(power(), 50); T.eq(results(ctx):match("%S+ %S+ %S+$"), "started stopped died")
    end)
    run(client, "overlap: an interrupt that the server took first stops the cast, also when the client hears of it late", function(ctx)
        ctx.character(caster(nil, 1000)); CastSpellByID(9); ctx.advance(0.6) -- the server started at 0.5 and ends at 1.5
        ctx.server.plan("interrupt", { delay = 1.7 }); ctx.server.happen("interrupt"); ctx.server.plan("interrupt", { delay = 1.7 }); ctx.server.happen("interrupt"); ctx.advance(3)
        T.eq(results(ctx), "started stopped interrupted not-casting"); T.eq(power(), 50); T.eq((UnitCastingInfo("player")), nil)
    end)
    run(client, "overlap: one way back to life wins", function(ctx)
        local c = healerNear(helm(graveyard({ ghost = true, health = 1 }))); ctx.character(c); RetrieveCorpse(); confirmHealer(); ctx.settle()
        T.eq(results(ctx), "revived not-a-ghost"); T.eq((GetInventoryItemDurability(1)), 40)
        ctx.character(graveyard()); ctx.server.happen("death"); ctx.settle(); ctx.server.happen("offer", { name = "Ann", health = 40 }); ctx.settle(); AcceptResurrect(); RepopMe(); ctx.settle()
        T.eq(UnitIsDeadOrGhost("player"), false); T.eq(UnitHealth("player"), 40)
        ctx.character(healerNear(graveyard({ ghost = true, health = 1 }))); confirmHealer(); ctx.character({ interaction = { type = Enum.PlayerInteractionType.Binder } }); ctx.settle()
        T.eq(results(ctx):match("%S+$"), "healer-unreachable"); T.eq(UnitIsGhost("player"), true)
        ctx.character(graveyard({ ghost = true, health = 1, cannotBeResurrected = true })); RetrieveCorpse(); ctx.settle(); T.eq(results(ctx):match("%S+$"), "cannot-revive")
    end)
    run(client, "a lost start does not stop the server: the cast ends", function(ctx)
        ctx.character(caster()); ctx.server.plan("caststart", { drop = true }); CastSpellByID(9); for _ = 1, 30 do ctx.advance(0.1) end
        T.eq(results(ctx), "started cast"); T.eq(power(), 20)
        ctx.character(caster(nil, 2000)); CastSpellByID(9); ctx.advance(1.5); ctx.server.plan("castend", { drop = true }); ctx.server.happen("hit", { damage = 5 }); for _ = 1, 40 do ctx.advance(0.1) end
        T.eq(results(ctx):match("started.-$"):match("cast$"), "cast")
    end)
    run(client, "a cast keeps the target that it started with", function(ctx)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.1); ClearTarget(); ctx.settle(); T.eq(results(ctx), "started cast"); T.eq(power(), 20)
        ctx.character(caster(nil, 3000)); CastSpellByID(9); ctx.advance(1.1); ctx.character({ target = { name = "Ann", reaction = 5, health = 10, maxHealth = 10 } }); ctx.settle(); T.eq(results(ctx), "started cast started cast")
    end)
    run(client, "stopping a cast gives back only its own global cooldown", function(ctx)
        local c = caster({ power = 100 }, 3000); c.spellbook.tabs[1].spells[1].gcd = 5; c.spellbook.tabs[1].spells[1].cooldown = nil; ctx.character(c)
        local function left() return C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(8).duration or select(2, GetSpellCooldown(8)) end
        CastSpellByID(8); ctx.settle(); CastSpellByID(9); ctx.advance(1.1); SpellStopCasting(); T.eq(left(), 5); ctx.advance(6); T.eq(left(), 0)
        ctx.character(caster()); CastSpellByID(8); ctx.settle(); T.eq(left(), 6); ctx.advance(8); T.eq(left(), 0)
    end)
    run(client, "a stop that comes too late: the server finished the cast already", function(ctx)
        ctx.character(caster(nil, 1000)); CastSpellByID(9); ctx.advance(1.7); local got = heard(); SpellStopCasting(); ctx.settle()
        T.eq((table.concat(got, ", "):gsub("%d+ ", "")), "STOP, SUCCEEDED"); T.eq(power(), 20)
    end)
    run(client, "power that the test does not give is full", function(ctx)
        local c = caster(); c.player.power = nil; ctx.character(c); CastSpellByID(8); ctx.settle(); T.eq(power(), 90)
    end)
    run(client, "the way back to life brings half of the mana", function(ctx)
        ctx.character(graveyard({ ghost = true, health = 1, class = "MAGE", powerType = 0, power = 10, maxPower = 100 })); RetrieveCorpse(); ctx.settle(); T.eq(UnitHealth("player"), 50); T.eq(power(), 50)
        ctx.character(graveyard({ ghost = true, health = 1, class = "WARRIOR", powerType = 1, power = 30, maxPower = 100 })); RetrieveCorpse(); ctx.settle(); T.eq(power(), 0)
    end)
    run(client, "a reload keeps death, power, cooldowns, standing and rest", function(ctx)
        ctx.character(graveyard()); ctx.server.happen("death"); ctx.settle(); ctx.reload(); T.eq(UnitIsDead("player"), true); T.eq(UnitHealth("player"), 0)
        for _ = 1, 37 do ctx.advance(10) end; T.eq(UnitIsGhost("player"), true)
        ctx.character(caster()); CastSpellByID(8); ctx.settle(); ctx.reload(); T.eq(power(), 40); T.eq((C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(8).duration or select(2, GetSpellCooldown(8))), 6)
        ctx.character(hunter()); ctx.character({ rest = { exhaustion = 500 } }); ctx.server.happen("kill", { level = 20, reputation = { [72] = 25 } }); ctx.settle(); ctx.reload()
        T.eq(standing(), "5/3015"); T.eq(GetXPExhaustion(), 355)
    end)
    run(client, "another character has its own waits", function(ctx)
        ctx.character(graveyard()); ctx.server.happen("death"); ctx.settle(); ctx.reload({ character = { name = "Second", realm = "Here" } })
        ctx.character(graveyard()); ctx.server.happen("death"); ctx.settle(); RepopMe(); ctx.settle(); near(GetCorpseRecoveryDelay(), 30, 1)
        ctx.character({ location = { mapID = 1, x = 0.5, y = 0.5, corpse = { mapID = 1, x = 0.5, y = 0.5, inRange = true } } }); near(GetCorpseRecoveryDelay(), 30, 1)
        RetrieveCorpse(); ctx.settle(); T.eq(results(ctx):match("%S+$"), "too-soon")
    end)
end
run("era", "a kill tells the experience first, and the level before its change", function(ctx)
    ctx.character(hunter({ xpMax = 100 })); local got = {}; on("UNIT_DIED CHAT_MSG_COMBAT_XP_GAIN PLAYER_LEVEL_UP PLAYER_LEVEL_CHANGED UNIT_LEVEL PLAYER_XP_UPDATE", function(event) got[#got + 1] = event end)
    ctx.server.happen("kill", { name = "Wolf", level = 20 }); ctx.settle(); T.eq(table.concat(got, " "), "CHAT_MSG_COMBAT_XP_GAIN UNIT_DIED PLAYER_LEVEL_UP PLAYER_LEVEL_CHANGED UNIT_LEVEL PLAYER_XP_UPDATE")
end)

-- Death. Two of the three recorded deaths on Era had a second PLAYER_DEAD, 584 and 779 ms after the first one.
for order, late in pairs({ ["dead-twice-584ms"] = 584, ["dead-twice-779ms"] = 779 }) do
    run("era", "the second PLAYER_DEAD of one death changes nothing: " .. order, function(ctx)
        ctx.character(graveyard()); ctx.character({ equipment = { [5] = { id = 5, durability = 50, maxDurability = 50 } } })
        ctx.server.plan("death", { order = order })
        local got, from = {}, GetTime()
        on("PLAYER_DEAD UPDATE_INVENTORY_DURABILITY", function(event)
            got[#got + 1] = ("%d %s %d %d"):format(math.floor((GetTime() - from - 1) * 1000 + 0.5), event, UnitHealth("player"), (GetInventoryItemDurability(5)))
        end)
        ctx.server.happen("death", { by = "creature" })
        for _ = 1, 2000 do ctx.advance(0.001) end
        T.eq(table.concat(got, ", "), ("0 PLAYER_DEAD 0 45, 0 UPDATE_INVENTORY_DURABILITY 0 45, %d PLAYER_DEAD 0 45"):format(late))
    end)
end
test("event orders: era a second PLAYER_DEAD that comes too early fails the check", function()
    local ok = play("era", function(ctx)
        ctx.character(graveyard()); ctx.server.plan("death", { order = "dead-twice-584ms" })
        local n = 0
        on("PLAYER_DEAD", function() n = n + 1 end)
        ctx.server.happen("death"); ctx.advance(1.5); T.eq(n, 1); ctx.advance(0.1); T.eq(n, 2)
    end, function(M) M.orders.era.death[2].events = "0 PLAYER_DEAD | 84 PLAYER_DEAD" end)
    T.eq(ok, false)
end)
run("era", "a release before the second PLAYER_DEAD ends the death", function(ctx)
    ctx.character(graveyard()); ctx.server.plan("death", { order = "dead-twice-779ms" }); ctx.server.plan("release", { delay = 0.1 })
    local got = {}
    on("PLAYER_DEAD PLAYER_ALIVE PLAYER_UNGHOST", function(event) got[#got + 1] = event .. (UnitIsGhost("player") and " ghost" or " body") end)
    ctx.server.happen("death"); ctx.advance(1.2); RepopMe(); ctx.settle()
    T.eq(table.concat(got, ", "), "PLAYER_DEAD body, PLAYER_ALIVE ghost")
end)
for _, client in ipairs({ "era", "forever" }) do
    run(client, "death, release and corpse: each step and each refusal", function(ctx)
        ctx.character(graveyard())
        local function last() local log = ctx.server.log(); return log[#log].result end
        local got = {}
        on("PLAYER_DEAD PLAYER_ALIVE PLAYER_UNGHOST", function(event) got[#got + 1] = event end)
        RepopMe(); T.eq(#ctx.server.log(), 0) -- alive: the client asks nothing
        ctx.server.happen("death"); ctx.settle(); T.eq(last(), "died")
        ctx.server.happen("death"); ctx.settle(); T.eq(last(), "already-dead")
        RetrieveCorpse(); T.eq(#ctx.server.log(), 2) -- not a ghost yet
        RepopMe(); RepopMe(); T.eq(UnitIsGhost("player"), false); ctx.settle()
        T.eq(ctx.server.log()[3].result, "released"); T.eq(last(), "not-dead"); T.eq(UnitIsGhost("player"), true)
        T.eq(math.floor(GetCorpseRecoveryDelay() + 0.5), 30)
        RetrieveCorpse(); ctx.settle(); T.eq(last(), "too-soon"); T.eq(UnitIsGhost("player"), true)
        ctx.advance(31); RetrieveCorpse(); ctx.settle(); T.eq(last(), "too-far") -- the ghost stands at the graveyard
        ctx.character({ location = { mapID = 1, x = 0.5, y = 0.5, corpse = { mapID = 1, x = 0.5, y = 0.5, inRange = true } } })
        RetrieveCorpse(); ctx.settle(); T.eq(last(), "revived"); T.eq(UnitIsDeadOrGhost("player"), false); T.eq(UnitHealth("player"), 50)
        T.eq(table.concat(got, " "), "PLAYER_DEAD PLAYER_ALIVE PLAYER_UNGHOST")
        -- A second death soon after the first one makes the wait longer.
        ctx.server.happen("death"); ctx.settle(); RepopMe(); ctx.settle(); T.eq(math.floor(GetCorpseRecoveryDelay() + 0.5), 60)
        for _, kind in ipairs({ "death", "release", "corpse" }) do T.eq(#ctx.server.orders(kind) > 0, client == "forever" or kind == "death", kind) end
    end)
    run(client, "death stops a cast, closes the loot window and drops a resurrection offer", function(ctx)
        ctx.character(graveyard()); ctx.character({ loot = { { id = 50, name = "Shell", count = 1 } }, casting = { player = { name = "Bolt", spellID = 9, startTime = GetTime(), duration = 5 } } })
        local got = {}
        on("LOOT_CLOSED UNIT_SPELLCAST_STOP PLAYER_DEAD", function(event) got[event] = (got[event] or 0) + 1 end)
        ctx.server.happen("death"); ctx.settle()
        T.eq(got.LOOT_CLOSED, 1); T.eq(got.UNIT_SPELLCAST_STOP, 1); T.eq(got.PLAYER_DEAD, 1); T.eq((UnitCastingInfo("player")), nil)
        T.raises(function() ctx.server.happen("buy") end, "buy starts with the player. The server alone starts: auctionend, bgexpire, bginvite, death")
    end)
end

-- Replies that overlap.
run("forever", "a purchase before late loot money cannot make money", function(ctx)
    ctx.character({ money = 5, merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 10, quantity = 1 } } }, bags = empty(), loot = { { money = 7 } } })
    ctx.server.plan("loot", { order = "money" })
    ctx.server.plan("buy", { order = "money-first", delay = 0.01 })
    local seen = {}
    on("PLAYER_MONEY", function() seen[#seen + 1] = GetMoney() end)
    LootSlot(1); ctx.advance(1.01)
    T.eq(GetMoney(), 5) -- the money of the loot comes 218 ms after the slot
    BuyMerchantItem(1); ctx.advance(2)
    T.eq(GetMoney(), 2); T.eq(count(42), 1); T.eq(table.concat(seen, " "), "2")
end)
run("forever", "an item that is still on its way is spent once", function(ctx)
    ctx.character({ money = 100, bags = empty(), loot = { { id = 60, name = "Token", count = 1 } },
        merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 0, extendedCost = true, costs = { { id = 60, count = 1, link = "item:60" } } } } } })
    ctx.server.plan("loot", { order = "slot-first" }); ctx.server.plan("buy", { delay = 0.05 })
    LootSlot(1); ctx.advance(1.05); T.eq(count(60), 0) -- the bags change 119 ms after the slot
    BuyMerchantItem(1); ctx.settle()
    T.eq(ctx.server.log()[2].result, "bought"); T.eq(count(60), 0); T.eq(count(42), 1)
end)
run("forever", "a refused accept closes the page once", function(ctx)
    ctx.character(FLOWS.questaccept[1]); SelectAvailableQuest(1); ctx.server.plan("questaccept", { fail = "log-full" })
    local n = 0
    on("QUEST_FINISHED", function() n = n + 1 end)
    AcceptQuest(); ctx.settle(); T.eq(n, 2)
end)
run("forever", "a request from inside a request event is handled second", function(ctx)
    ctx.character(FLOWS.questaccept[1]); SelectAvailableQuest(1)
    ctx.character({ money = 100, merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 10, quantity = 1 } } }, bags = empty() })
    local once
    on("QUEST_FINISHED", function() if not once then once = true; BuyMerchantItem(1) end end)
    AcceptQuest(); ctx.settle()
    local rows = ctx.server.log()
    T.eq(#rows, 2); T.eq(rows[1].kind .. " " .. rows[2].kind, "questaccept buy"); T.eq(rows[1].result .. " " .. rows[2].result, "accepted bought")
end)
for _, wait in ipairs({ "advance", "settle" }) do
    run("forever", "two replies that overlap keep their order with ctx." .. wait, function(ctx)
        ctx.character({ money = 100, merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 10, quantity = 1 } } }, bags = empty() })
        ctx.server.plan("buy", { order = "money-late" })
        ctx.server.plan("buy", { order = "money-first", delay = 1.05 })
        local seen = {}
        on("PLAYER_MONEY", function() seen[#seen + 1] = GetMoney() .. "/" .. count(42) end)
        BuyMerchantItem(1); BuyMerchantItem(1)
        if wait == "advance" then ctx.advance(2) else ctx.settle() end
        -- The second reply brings the true total, so the late money of the first one has nothing new to tell.
        T.eq(table.concat(seen, " "), "80/2")
    end)
end
run("forever", "the window still counts its single slot inside LOOT_CLOSED", function(ctx)
    ctx.character(FLOWS.loot[1])
    ctx.character({ loot = { { id = 51, name = "Claw", count = 1 } } })
    ctx.server.plan("loot", { order = "window-closes" })
    local seen = {}
    on("LOOT_CLOSED", function() seen[#seen + 1] = GetNumLootItems() end)
    LootSlot(1); ctx.settle()
    T.eq(table.concat(seen, " "), "1 1"); T.eq(GetNumLootItems(), 0) -- measured in game: gap I9
end)

-- ForeverAPI, timeline of 1.60.1.70862, scenario "mailbox open", window 3, positions 104 to 111. The offsets are the source's own.
local MAILBOX_3 = { { 3039, "MAIL_INBOX_UPDATE" }, { 3039, "MAIL_SUCCESS" }, { 3039, "ITEM_PUSH" }, { 3039, "CHAT_MSG_LOOT" }, { 3039, "BAG_NEW_ITEMS_UPDATED" },
    { 3084, "BAG_UPDATE" }, { 3085, "BAG_UPDATE" }, { 3086, "BAG_UPDATE_DELAYED" } }
local function mailbox3(ctx)
    ctx.character(FLOWS.mailtake[1])
    ctx.server.plan("mailtake", { order = "bags-45ms" })
    local got, want, zero = {}, {}, nil
    on("MAIL_INBOX_UPDATE MAIL_SUCCESS ITEM_PUSH CHAT_MSG_LOOT BAG_NEW_ITEMS_UPDATED BAG_UPDATE BAG_UPDATE_DELAYED", function(event)
        zero = zero or GetTime()
        got[#got + 1] = ("+%d %s %d"):format(math.floor((GetTime() - zero) * 1000 + 0.5), event, count(60))
    end)
    -- The rule "with-event", which the source does not measure: the item is in the bags from the first BAG_UPDATE on.
    for i, e in ipairs(MAILBOX_3) do want[i] = ("+%d %s %d"):format(e[1] - 3039, e[2], e[1] >= 3084 and 1 or 0) end
    T.eq(count(60), 0)
    TakeInboxItem(1, 1); ctx.advance(1.5)
    T.eq(table.concat(got, ", "), table.concat(want, ", "))
end
run("forever", "mailbox window 3, positions 104 to 111, with the state of each callback", mailbox3)
-- The same check against a broken simulator.
local function fails(name, fn, text, broken)
    test("event orders: forever " .. name .. " fails the check", function()
        local ok, err = play("forever", fn, broken)
        T.eq(ok, false); T.eq(tostring(err):find(text, 1, true) ~= nil, true, tostring(err))
    end)
end
fails("an early state change", mailbox3, "+0 MAIL_INBOX_UPDATE 1", function(M) M.frameOf = function() return 1 end end)
local function edited(kind, name, from, to)
    return function(M)
        for _, o in ipairs(M.orders.forever[kind]) do
            if o.name == name then
                local a, b = o.events:find(from, 1, true)
                o.events = o.events:sub(1, a - 1) .. to .. o.events:sub(b + 1)
            end
        end
    end
end
fails("a lost second BAG_UPDATE", mailbox3, "+45 BAG_UPDATE 1, +47 BAG_UPDATE_DELAYED 1\"", edited("mailtake", "bags-45ms", " | 46 BAG_UPDATE", ""))
fails("a rounded offset", mailbox3, "+45 BAG_UPDATE 1, +45 BAG_UPDATE 1", edited("mailtake", "bags-45ms", "| 46 BAG_UPDATE", "BAG_UPDATE"))
fails("the wrong place of MAIL_SUCCESS", mailbox3, "+0 MAIL_SUCCESS 0, +0 MAIL_INBOX_UPDATE 0", edited("mailtake", "bags-45ms", "MAIL_INBOX_UPDATE MAIL_SUCCESS", "MAIL_SUCCESS MAIL_INBOX_UPDATE"))

-- Between two frames of one reply the player goes on.
run("forever", "race: the server knows the price before the client does", function(ctx)
    ctx.character({ money = 15, bags = empty(), merchant = { name = "V", items = { { id = 42, name = "Pelt", price = 10 } } } })
    ctx.server.plan("buy", { order = "money-late" })
    local again
    on("BAG_UPDATE", function() if not again then again = GetMoney(); BuyMerchantItem(1) end end)
    BuyMerchantItem(1); ctx.settle()
    T.eq(again, 15); T.eq(ctx.server.log()[2].result, "not-enough-money"); T.eq(GetMoney(), 5); T.eq(count(42), 1)
end)
run("forever", "race: a quest between its two events cannot be turned in again", function(ctx)
    ctx.character(FLOWS.questreward[1]); SelectActiveQuest(1)
    ctx.server.plan("questreward", { order = "experience-late" }); ctx.server.plan("questreward", { delay = 0 })
    on("QUEST_TURNED_IN", function() GetQuestReward() end)
    GetQuestReward(); ctx.settle()
    T.eq(ctx.server.log()[2].result, "not-on-quest"); T.eq(GetMoney(), 140); T.eq(UnitXP("player"), 100)
end)
run("forever", "race: a reload between two frames keeps the whole change", function(ctx)
    ctx.character(FLOWS.buy[1]); ctx.server.plan("buy", { order = "money-late" })
    BuyMerchantItem(1); ctx.advance(1.05); T.eq(purse(42)(), "100/1")
    ctx.reload(); T.eq(purse(42)(), "90/1"); ctx.settle(); T.eq(purse(42)(), "90/1")
end)
run("forever", "race: two replies overlap and nothing is lost or doubled", function(ctx)
    ctx.character(FLOWS.buy[1])
    ctx.server.plan("buy", { order = "money-late" }); ctx.server.plan("buy", { order = "money-first", delay = 1.05 })
    BuyMerchantItem(1); BuyMerchantItem(1)
    ctx.advance(1.06); T.eq(purse(42)(), "80/2"); ctx.settle(); T.eq(purse(42)(), "80/2")
end)
run("forever", "a failure and a lost reply have no recorded order", function(ctx)
    ctx.character(FLOWS.buy[1]); ctx.server.plan("buy", { fail = "sold-out" }); ctx.server.plan("buy", { drop = true })
    BuyMerchantItem(1); BuyMerchantItem(1); ctx.settle()
    T.eq(ctx.server.log()[1].order, nil); T.eq(ctx.server.log()[2].order, nil); T.eq(GetMoney(), 100)
end)
run("forever", "the list names each order and where it comes from", function(ctx)
    local list = ctx.server.orders("questreward")
    T.eq(#list, 6); T.eq(list[1].name, "experience-late"); T.eq(list[1].kind, "game"); T.eq(list[6].kind, "earlier build")
    T.eq(list[1].frames, "recorded"); T.eq(list[6].frames, "inferred"); T.eq(list[1].state, "inferred"); T.eq(list[6].state, "inferred")
    T.eq(#ctx.server.orders("gossip"), 0)
    T.raises(function() ctx.server.plan("buy", { order = "sideways" }) end, "buy has no recorded order sideways on forever. Use one of: goods-first, money-first, money-late")
end)
finish()
