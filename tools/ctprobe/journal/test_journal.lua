-- CTJournal (#1133) in the fake client: normal play, a patch, a crash, damaged and large files, and three characters. Run by tools/test_journal.py.
local ct = ...
local READS = { "forever" } -- where the journal reads by itself. On Classic Era it only listens
local reads = ct.client == "forever"
local function build() local v, n = GetBuildInfo(); return v .. "." .. n end
local function last() return CTJournalDB.sessions[#CTJournalDB.sessions] end
local function walk(v, fn, path)
    if type(v) == "table" then for k, x in pairs(v) do walk(k, fn, path); walk(x, fn, (path or "") .. "." .. tostring(k)) end else fn(v, path) end
end
-- No saved text, key or number holds one of these.
local function never(ctx, words)
    walk(CTJournalDB, function(v, path)
        for _, w in ipairs(words) do ctx.ok(not tostring(v):lower():find(tostring(w):lower(), 1, true), "saved at " .. tostring(path) .. " has " .. w .. ": " .. tostring(v)) end
    end)
end
local function count(s) local n = 0; for _, r in pairs(s.calls) do n = n + #r end return n end
local function row(name, arg, at) for _, r in ipairs(last().calls[name] or {}) do if r.args[1] == arg and (not at or r.at == at) then return r end end end
local function said(ctx, words) for _, line in ipairs(ctx.said()) do if line:find(words, 1, true) then return true end end return false end
local function shop(money)
    return { money = money, merchant = { name = "Test vendor", items = { { id = 44, price = 110, name = "Test water" } } },
        bags = { [0] = { size = 4, slots = { { id = 42, name = "Test pelt", count = 3, sellPrice = 5 } } } } }
end
local function patch(ctx)
    local v, n, d, i = GetBuildInfo()
    ctx.mock("GetBuildInfo", { returns = { v, tostring(tonumber(n) + 1), d, i } }); ctx.quit(); ctx.advance(60)
end
local function complete(b, place, group)
    CTJournalDB.done[b][group or "high"][place] = { MERCHANT_SHOW = 5, BuyMerchantItem = 5, SELL = 5, BuybackItem = 5, RepairAllItems = 5 }
end
local function wanted() local o = {}; local list, older = CTJournal.Left(); for _, w in ipairs(list) do o[w.name] = true end return o, older end

ct.test("it starts by itself, reads its safe list and says what is wanted", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    local s = last()
    ctx.eq(CTJournalDB.format, 1); ctx.eq(s.build, build()); ctx.eq(s.client, ct.client); ctx.eq(s.character, CTJournalMe.id); ctx.eq(s.group, "high")
    ctx.ok(s.events.PLAYER_LOGIN, "the login event is noted"); ctx.eq(row("UnitClass", "player").returns.n, 3); ctx.eq(row("UnitClass", "player").own, true)
    ctx.ok(said(ctx, "situations are noted for this character and version"), "the login line")
    ctx.eq(CTJournal.Done("login"), true); ctx.eq(CTJournal.Done("vendor"), false); ctx.eq(CTJournalDB.status.version, 2); ctx.eq(CTJournalDB.status.login, true); ctx.eq(CTJournalDB.status.vendor, nil)
    ctx.eq(CTJournal.Build, build()); ctx.eq(CTJournal.Session(), s); ctx.eq(type(CTJournal.Report), "function")
    ctx.eq(s.problems, nil)
    ctx.assertClean()
end)

-- Classic Era 1.15.9.71313 crashed twice in one of the journal's own reads. So there it only listens.
ct.test("on Classic Era it calls nothing by itself and repeats nothing", { level = 9, clients = { "era" } }, function(ctx)
    local quiet = { "GetNumShapeshiftForms", "UnitXPMax", "UnitXP", "GetMoney", "IsMounted", "IsSwimming", "UnitOnTaxi", "GetCursorInfo", "C_Map.GetBestMapForUnit", "C_Item.GetItemCount" }
    for _, name in ipairs(quiet) do ctx.mock(name, { returns = { 1 } }) end
    ctx.reload()
    local before = {}
    for _, name in ipairs(quiet) do before[name] = ctx.mockCalls(name) end
    ctx.advance(60); ctx.fire("MERCHANT_SHOW"); ctx.advance(5); ctx.fire("ITEM_LOCK_CHANGED", 0, 1); BuybackItem(1); ctx.fire("BAG_UPDATE", 0); ctx.advance(5)
    for _, name in ipairs(quiet) do ctx.eq(ctx.mockCalls(name) - before[name], 0, name .. " is not called") end
    C_Item.GetItemCount(42)
    ctx.eq(ctx.mockCalls("C_Item.GetItemCount") - before["C_Item.GetItemCount"], 1, "the call of another addon is not repeated")
    ctx.eq(next(last().calls), nil); ctx.eq(next(last().frames), nil); ctx.eq(last().problems, nil)
end)

ct.test("on Classic Era it still notes events and actions, and the login needs no reads", { level = 9, clients = { "era" } }, function(ctx)
    ctx.advance(1); ctx.eq(CTJournalDB.status.login, true); ctx.eq(CTJournal.Done("login"), true)
    ctx.fire("MERCHANT_SHOW"); ctx.advance(1); BuyMerchantItem(1); ctx.fire("PLAYER_MONEY"); ctx.advance(4)
    local e = last().episodes[1]
    ctx.eq(e.action, "BuyMerchantItem"); ctx.eq(e.before.at, "vendor"); ctx.eq(e.before.level, UnitLevel("player")); ctx.eq(e.before.money, nil); ctx.eq(e.after.money, nil)
    ctx.eq(e.follow[1].event, "PLAYER_MONEY"); ctx.eq(CTJournalDB.done[build()].high.vendor.BuyMerchantItem, UnitLevel("player")); ctx.eq(last().problems, nil)
    ctx.assertClean()
end)

ct.test("a purchase becomes one episode, with the state before it, its events in order and money only as a change", { level = 9, clients = READS, server = { delay = 1 } }, function(ctx)
    ctx.character({ money = 5000 }); ctx.quit(); ctx.advance(60); ctx.character(shop(5000)); ctx.advance(2)
    BuyMerchantItem(1); ctx.advance(0.5); BuyMerchantItem(1); ctx.advance(8)
    local e, f = last().episodes[1], last().episodes[2]
    ctx.eq(e.action, "BuyMerchantItem"); ctx.eq(e.args[1], 1); ctx.eq(e.before.at, "vendor"); ctx.ok(e.beforeAge <= 0.6, "the age of the state")
    ctx.eq(e.before.money, 0); ctx.eq(e.with[1], "BuyMerchantItem"); ctx.eq(f.with[1], "BuyMerchantItem"); ctx.eq(f.after.money, -220)
    local order = {}
    for i, x in ipairs(e.follow) do order[i] = x.event; ctx.ok(x.after >= 1 and x.after < 3, "after the reply: " .. x.event) end
    local all = table.concat(order, " ")
    ctx.ok(all:find("PLAYER_MONEY.*BAG_UPDATE"), all)
    walk(CTJournalDB, function(v) ctx.ok(v ~= 5000 and v ~= 4890 and v ~= 4780, "the sum of money is not saved") end)
    ctx.eq(CTJournalDB.done[build()].high.vendor.BuyMerchantItem, UnitLevel("player")); ctx.eq(last().problems, nil)
end)

ct.test("before is the state before the call, and an event during the call is marked", { level = 9, clients = READS }, function(ctx)
    ctx.character(shop(100)); ctx.advance(60)
    ctx.fire("BAG_UPDATE", 0); C_Container.PickupContainerItem(0, 1); ctx.advance(4)
    local e = last().episodes[1]
    ctx.eq(e.action, "C_Container.PickupContainerItem"); ctx.eq(e.before.cursor, nil); ctx.eq(e.after.cursor, "item")
    ctx.eq(e.follow[1].event, "BAG_UPDATE"); ctx.eq(e.follow[1].same, true); ctx.eq(e.follow[2].same, nil)
end)

ct.test("an event after a long frame is not a result", { level = 9, mocks = { GetTimePreciseSec = { returns = { 1 } } } }, function(ctx)
    local function clock(t) ctx.mock("GetTimePreciseSec", { returns = { t } }) end
    ctx.advance(1); clock(100); ctx.advance(0.1)
    BuybackItem(1); clock(101); ctx.fire("BAG_UPDATE", 1); clock(105); ctx.fire("BAG_UPDATE", 2); ctx.advance(0.1)
    local e = last().episodes[1]
    ctx.eq(#e.follow, 1); ctx.eq(e.follow[1].args[1], 1); ctx.eq(e.follow[1].after, 1)
end)

ct.test("an action without any result answers no need", { level = 9 }, function(ctx)
    ctx.advance(60); BuybackItem(1); ctx.advance(5)
    ctx.eq(#last().episodes[1].follow, 0); ctx.eq((CTJournalDB.done[build()].high.vendor or {}).BuybackItem, nil)
end)

ct.test("a result of something else gives no credit, and money from nothing is not the sum", { level = 9, clients = READS }, function(ctx)
    ctx.character(shop(0)); ctx.quit(); ctx.advance(60); ctx.character(shop(0)); ctx.advance(2)
    ctx.fire("MERCHANT_SHOW"); ctx.character({ money = 7357 }); ctx.advance(1)
    BuybackItem(1); ctx.fire("GLOBAL_MOUSE_UP", "LeftButton"); ctx.advance(4)
    local e = last().episodes[#last().episodes]
    ctx.eq(e.action, "BuybackItem"); ctx.ok(#e.follow > 0, "the click is noted"); ctx.eq((CTJournalDB.done[build()].high.vendor or {}).BuybackItem, nil)
    ctx.eq(e.after.money, 0); walk(CTJournalDB, function(v) ctx.ok(v ~= 7357, "the sum of money is not saved") end)
end)

ct.test("a situation is noted only with a row", { level = 9 }, function(ctx)
    ctx.advance(5); ctx.fire("DUEL_FINISHED"); ctx.advance(1)
    ctx.eq(CTJournalDB.status.battleground, true); ctx.eq(#last().events.DUEL_FINISHED.rows, 1)
end)

ct.test("a sale counts after many other uses of items, and stays noted after a relog", { level = 9 }, function(ctx)
    ctx.character(shop(500)); ctx.quit(); ctx.advance(60); ctx.character(shop(500)); ctx.advance(2)
    ctx.fire("MERCHANT_CLOSED"); ctx.advance(1)
    for _ = 1, 8 do C_Container.UseContainerItem(0, 4); ctx.advance(4) end
    ctx.eq(#last().episodes, 6, "the limit for other uses")
    ctx.fire("MERCHANT_SHOW"); ctx.advance(1); C_Container.UseContainerItem(0, 1); ctx.fire("PLAYER_MONEY"); ctx.advance(4)
    ctx.eq(CTJournalDB.done[build()].high.vendor.SELL, UnitLevel("player"))
    complete(build(), "vendor"); ctx.quit(); ctx.advance(5)
    ctx.eq(CTJournalDB.status.vendor, true, "what was noted before stays noted"); ctx.eq(CTJournalDB.status.mail, nil)
end)

ct.test("the login is noted when the reads are done, and what happens to others answers nothing", { level = 9, clients = READS }, function(ctx)
    ctx.advance(0.5); ctx.eq(CTJournalDB.status.login, nil); ctx.advance(60); ctx.eq(CTJournalDB.status.login, true)
    ctx.fire("UNIT_PET", "party1"); ctx.advance(1); ctx.eq(CTJournalDB.status.pet, nil)
    ctx.fire("UNIT_PET", "player"); ctx.advance(1); ctx.eq(CTJournalDB.status.pet, true)
end)

ct.test("nobody is asked to die where that is for ever", { level = 9, mocks = { ["C_GameRules.IsHardcoreActive"] = { returns = { true } } } }, function(ctx)
    ctx.advance(60); ctx.eq(wanted().death, nil); ctx.eq(wanted().combat, true)
end)

ct.test("a set name and the guild among the factions are not saved", { level = 9, mocks = { GetActionInfo = { returns = { "equipmentset", "TANKBOB" } }, GetGuildInfo = { returns = {} },
    GetFactionInfo = ct.client == "era" and { returns = { "Zqx Raiders", "" } } or nil,
    ["C_Reputation.GetFactionDataByIndex"] = ct.client == "forever" and { returns = { { name = "Zqx Raiders", factionID = 1 } } } or nil } }, function(ctx)
    ctx.advance(60); GetActionInfo(1); ctx.advance(1); never(ctx, { "tankbob", "zqx" })
end)

ct.test("a read that somebody else makes is repeated and noted once", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60); ctx.character(shop(100)); ctx.advance(1)
    for _ = 1, 10 do C_Item.GetItemCount(42) end
    C_Item.GetItemCount(43)
    local found = {}
    for _, r in ipairs(last().calls["C_Item.GetItemCount"]) do if not r.own then found[#found + 1] = r end end
    ctx.eq(#found, 2)
    ctx.eq(found[1].args[1], 42); ctx.eq(found[1].returns[1], 3); ctx.eq(found[1].at, "vendor"); ctx.eq(found[2].args[1], 43)
end)

ct.test("incoming texts, names, realm and guild are not saved", { level = 9 }, function(ctx)
    ctx.character({ player = { name = "Zorblat", realm = "Quuxrealm", guild = { name = "Wibble Club", rank = "Member", rankIndex = 1 } } })
    ctx.reload(); ctx.advance(60)
    ctx.fire("CHAT_MSG_SAY", "PSST meet at the inn", "Zorblat-Quuxrealm", "", "", "Zorblat", "", 0, 0, "", 0, 7, "Player-1-0000ABCD", 0, false, false, false, false, unpack(ct.client == "forever" and { 0 } or {}))
    ctx.fire("CHAT_MSG_SAY", "PSST", "Zorblat-Quuxrealm", "", "", "Zorblat", "", 0, 0, "", 0, 7, "Player-1-0000ABCD", 0, false, false, false, false, unpack(ct.client == "forever" and { 0 } or {}))
    UnitName("player"); GetRealmName(); GetGuildInfo("player"); UnitGUID("player"); ctx.advance(5)
    ctx.ok(last().events.CHAT_MSG_SAY, "the event is noted"); ctx.eq(CTJournal.Done("chat"), true)
    never(ctx, { "Zorblat", "Quuxrealm", "Wibble", "psst", "ABCD" })
end)

ct.test("what the player sends, and to whom, is not saved", { level = 9 }, function(ctx)
    ctx.advance(60)
    local send = SendChatMessage or C_ChatInfo.SendChatMessage
    send("ZQXWORD", "WHISPER", nil, "ZQXBOB"); send("5559871", "SAY")
    if C_BattleNet and C_BattleNet.SendWhisper then C_BattleNet.SendWhisper(987654321, "zqxhello") end
    pcall(BNSendGameData, 987654321, "ZQXPREFIX", "zqxdata")
    if SendMail then pcall(SendMail, "ZQXBOB", "ZQXCASH", "zqxbody") end
    ctx.advance(5)
    ctx.ok(#last().episodes >= 2, "the actions are noted"); ctx.eq(last().episodes[1].args[1].type, "string")
    never(ctx, { "zqx", "5559871", "987654321" })
end)

ct.test("money, sellers, macro names and typed settings are not saved", { level = 9, clients = READS, mocks = { ["C_ActionBar.GetActionText"] = { returns = { "ZQXMACRO" } }, GetActionText = { returns = { "ZQXMACRO" } },
    GetAuctionItemInfo = ct.client == "era" and { returns = { "Test water", 5, 1, 1, true, 1, "", 1, 1, 1, 0, false, "", "Zqxseller", "Zqxseller-Farrealm", 0, 7 } } or nil,
    ["C_CVar.GetCVar"] = { returns = { "ZQXACCOUNT" } } } }, function(ctx)
    ctx.advance(60)
    local coin = GetCoinTextureString or C_CurrencyInfo.GetCoinTextureString
    coin(71717171)
    if GetActionText then GetActionText(1) end
    if C_ActionBar.GetActionText then C_ActionBar.GetActionText(1) end
    if GetAuctionItemInfo then GetAuctionItemInfo("list", 1); ctx.ok(last().calls.GetAuctionItemInfo) end
    C_CVar.GetCVar("accountName")
    never(ctx, { "71717171", "zqx", "farrealm", "accountName" })
end)

ct.test("a text of the game with the player's name in it is not saved, and an identifier keeps only its kind", { level = 9, clients = READS,
    mocks = { ["C_Item.GetItemSpell"] = { returns = { "Water of Zorblat", 5 } }, ["C_Item.GetItemSubClassInfo"] = { returns = { "Plain water", "Item-77-0-0000BEEF" } } } }, function(ctx)
    ctx.character({ player = { name = "Zorblat", realm = "Quuxrealm" } }); ctx.reload(); ctx.advance(60)
    C_Item.GetItemCount("Item-77-0-0000BEEF"); C_Item.GetItemCount("Zqxbob-77-0-0000BEEF")
    local kinds = {}
    for _, r in ipairs(last().calls["C_Item.GetItemCount"]) do if type(r.args[1]) == "table" then kinds[#kinds + 1] = r.args[1].guid or "len" end end
    ctx.eq(table.concat(kinds, " "), "Item len")
    C_Item.GetItemSpell(900042); C_Item.GetItemSubClassInfo(97, 1)
    ctx.eq(row("C_Item.GetItemSpell", 900042).returns[1].len, 16); ctx.eq(row("C_Item.GetItemSubClassInfo", 97).returns[1], "Plain water")
    ctx.eq(row("C_Item.GetItemSubClassInfo", 97).returns[2].guid, "Item")
    never(ctx, { "Zorblat", "BEEF", "zqx" })
end)

ct.test("a table keeps the game's field names only, and a table of another addon is never passed on", { level = 9, clients = READS,
    mocks = { ["C_FriendList.GetFriendInfoByIndex"] = { returns = { { connected = true, Zqxfriend = 42, [987651] = 1 } } } } }, function(ctx)
    ctx.advance(60)
    C_FriendList.GetFriendInfoByIndex(1)
    local t = last().calls["C_FriendList.GetFriendInfoByIndex"][1].returns[1]
    ctx.eq(t.t.connected.type, "boolean"); ctx.eq(t.other, 2)
    local calls = ctx.mockCalls("C_FriendList.GetFriendInfoByIndex")
    local bad = setmetatable({}, { __tostring = function() error("no") end, __index = function() error("no") end })
    pcall(C_FriendList.GetFriendInfoByIndex, bad)
    ctx.eq(ctx.mockCalls("C_FriendList.GetFriendInfoByIndex"), calls + 1, "not repeated")
    C_FriendList.GetFriendInfoByIndex(0)
    ctx.eq(ctx.mockCalls("C_FriendList.GetFriendInfoByIndex"), calls + 2, "index 0 can crash the game, so it is not repeated")
    C_FriendList.GetFriendInfoByIndex(2)
    ctx.eq(ctx.mockCalls("C_FriendList.GetFriendInfoByIndex"), calls + 4, "index 2 is")
    C_Item.GetItemCount(4242); ctx.ok(row("C_Item.GetItemCount", 4242), "the next read is still noted")
    if GetQuestsCompleted then local mine = { note = "Zqxnote" }; GetQuestsCompleted(mine) end
    never(ctx, { "zqx", "987651" })
end)

ct.test("a hidden value is never touched", { level = 9 }, function(ctx)
    ctx.advance(60)
    local real = issecretvalue
    issecretvalue = function(v) return v == "Zqxhidden" end
    ctx.mock("UnitXPMax", { returns = { "Zqxhidden", 5 } }); ctx.mock("GetRealmName", { returns = { "Zqxhidden" } })
    ctx.mock("IsInInstance", { returns = { true, "Zqxhidden" } }); ctx.advance(1); BuybackItem(1); ctx.fire("BAG_UPDATE", 0); ctx.advance(4)
    ctx.eq(#last().episodes, 1); ctx.eq(last().episodes[1].before.instance, nil)
    C_Item.GetItemCount("Zqxhidden"); ctx.fire("UNIT_SPELLCAST_SENT", "player", "Zqxhidden", "Cast-3-0-0-0-1-0000000001", 133); ctx.advance(3)
    local sent = last().events.UNIT_SPELLCAST_SENT.rows[1].args
    issecretvalue = real
    ctx.eq(sent[2].secret, true); ctx.eq(sent[1], "player"); ctx.eq(sent[4], 133); ctx.eq(last().problems, nil); never(ctx, { "zqx" })
end)

ct.test("a second session asks for nothing that is noted, and a new build starts again", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    local first, old = count(last()), build()
    ctx.quit(); ctx.advance(60)
    ctx.eq(#CTJournalDB.sessions, 2)
    ctx.ok(first > 100 and count(last()) < first / 20, ("%d rows first, %d in the second session"):format(first, count(last())))
    ctx.eq(CTJournalDB.sessions[1].ended, true)
    patch(ctx)
    ctx.ok(count(last()) > first * 0.9, ("%d rows on the new build"):format(count(last())))
    ctx.ok(CTJournalDB.done[old] and CTJournalDB.done[build()], "both builds are kept"); ctx.eq(#CTJournalDB.sessions, 3)
end)

ct.test("equal events of many sessions leave room for a new one", { level = 9 }, function(ctx)
    for _ = 1, 14 do ctx.fire("BAG_UPDATE", 1); ctx.reload(); ctx.advance(1) end
    ctx.fire("BAG_UPDATE", 3)
    local found = {}
    for _, s in ipairs(CTJournalDB.sessions) do for _, r in ipairs((s.events.BAG_UPDATE or { rows = {} }).rows) do found[r.args[1]] = (found[r.args[1]] or 0) + 1 end end
    ctx.eq(found[1], 1); ctx.eq(found[3], 1)
end)

ct.test("after a patch only what changed is wanted again", { level = 9 }, function(ctx)
    ctx.advance(60)
    local old = build()
    complete(old, "vendor") -- the player did the vendor before the patch
    patch(ctx)
    local w, older = wanted()
    ctx.eq(w.vendor, nil, "no change is seen"); ctx.ok(older >= 1); ctx.eq(CTJournal.Done("vendor"), false, "but it is not current")
    ctx.ok(w.bank, "never noted")
    local same = CTJournalDB.prints[old].vendor
    CTJournalDB.prints[old].vendor = 1; ctx.eq(wanted().vendor, true, "a function came or went"); CTJournalDB.prints[old].vendor = same
    CTJournalDB.changed[build()].vendor = true; ctx.eq(wanted().vendor, true, "a read changed")
    patch(ctx)
    ctx.eq(wanted().vendor, true, "the change stays open over another patch")
end)

ct.test("a repeated read that answers with another number of values marks its situation", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    ctx.mock("GetNumShapeshiftForms", { returns = { 1, 2, 3, 4, 5, 6 } })
    patch(ctx)
    ctx.eq(CTJournalDB.changed[build()].auras, true); ctx.eq(CTJournalDB.changed[build()].login, nil)
end)

ct.test("a busy function keeps a limited number of answers, and every argument counts", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    for i = 1, 2000 do C_Item.GetItemCount(i) end
    ctx.eq(#last().calls["C_Item.GetItemCount"], 12)
    for _ = 1, 8 do C_UnitAuras.GetAuraDataByIndex("target", 1, "HELPFUL") end
    C_UnitAuras.GetAuraDataByIndex("target", 1, "HARMFUL")
    local filters = {}
    for _, r in ipairs(last().calls["C_UnitAuras.GetAuraDataByIndex"]) do if r.args[3] then filters[r.args[3]] = true end end
    ctx.ok(filters.HELPFUL and filters.HARMFUL, "both filters")
    ctx.assertClean()
end)

ct.test("reads of an item wait until there is one", { level = 9, clients = READS }, function(ctx)
    ctx.character({ bags = { [0] = { size = 2, slots = {} } } }); ctx.quit(); ctx.advance(60)
    ctx.eq(last().calls["C_Item.GetItemLink"], nil)
    ctx.character({ bags = { [0] = { size = 2, slots = { { id = 42, name = "Plain water", count = 1 } } } } })
    ctx.fire("ITEM_LOCK_CHANGED", 0, 1); ctx.advance(30)
    ctx.eq(last().calls["C_Item.GetItemLink"][1].own, true)
end)

ct.test("a read of a window runs only while it is open, and the next visit asks again", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    local function own() local n = 0; for _, r in ipairs(last().calls.GetMerchantNumItems or {}) do if r.own then n = n + 1 end end return n end
    ctx.fire("MERCHANT_SHOW"); ctx.fire("MERCHANT_CLOSED"); ctx.advance(30)
    ctx.eq(own(), 0)
    ctx.fire("MERCHANT_SHOW"); ctx.advance(30)
    ctx.eq(own(), 1); ctx.eq(last().calls.GetMerchantNumItems[1].at, "vendor")
    ctx.fire("MERCHANT_CLOSED"); ctx.fire("TAXIMAP_OPENED", 0); ctx.fire("TAXIMAP_CLOSED"); C_Item.GetItemCount(4242)
    ctx.eq(row("C_Item.GetItemCount", 4242).at, nil, "no window is open")
end)

ct.test("a read just before the window event belongs to the window", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    C_Item.GetItemCount(4242); ctx.fire("MERCHANT_SHOW")
    ctx.eq(row("C_Item.GetItemCount", 4242).at, "vendor")
    ctx.fire("MERCHANT_CLOSED"); ctx.advance(1); C_Item.GetItemCount(4242); ctx.fire("MERCHANT_SHOW"); ctx.advance(1)
    local rows = 0
    for _, r in ipairs(last().calls["C_Item.GetItemCount"]) do if r.args[1] == 4242 then rows = rows + 1 end end
    ctx.eq(rows, 1, "the same answer in the same window is one row")
    C_Item.GetItemCount(4343); ctx.fire("MERCHANT_CLOSED"); ctx.advance(1); C_Item.GetItemCount(4343); ctx.fire("MERCHANT_SHOW"); ctx.advance(1); rows = 0
    for _, r in ipairs(last().calls["C_Item.GetItemCount"]) do if r.args[1] == 4343 then rows = rows + 1 end end
    ctx.eq(rows, 1, "also when the window had it first")
end)

ct.test("windows are noted while events keep coming", { level = 9, clients = READS }, function(ctx)
    ctx.advance(60)
    local f = CreateFrame("Frame", "MerchantFrame", UIParent); f:SetSize(50, 40); f:Show()
    ctx.fire("MERCHANT_SHOW")
    for _ = 1, 40 do ctx.fire("BAG_UPDATE", 0); ctx.advance(0.1) end
    ctx.ok(last().frames.MerchantFrame, "the frame is noted")
end)

ct.test("a crash loses only the session that was not saved", { level = 9 }, function(ctx)
    ctx.advance(30); ctx.quit(); ctx.advance(5)
    local kept = #CTJournalDB.sessions
    ctx.character(shop(100)); ctx.advance(2)
    ctx.crash(); ctx.advance(30)
    ctx.eq(#CTJournalDB.sessions, kept, "the crashed one is gone, this one is new")
    ctx.eq(CTJournalDB.sessions[1].ended, true)
end)

ct.test("a crash before the first save starts clean", { level = 9 }, function(ctx)
    ctx.advance(10); ctx.crash(); ctx.advance(30)
    ctx.eq(#CTJournalDB.sessions, 1); ctx.eq(next(last().calls) ~= nil, reads, "it reads again"); ctx.ok(last().events.PLAYER_LOGIN, "it notes again")
end)

ct.test("a file that cannot be read stays as it is", { level = 9, savedVariables = { CTJournalDB = { format = 1, sessions = "broken" } } }, function(ctx)
    ctx.advance(30); ctx.fire("MERCHANT_SHOW"); C_Item.GetItemCount(42); ctx.advance(5)
    ctx.eq(CTJournalDB.sessions, "broken"); ctx.eq(CTJournalDB.characters, nil)
    ctx.ok(said(ctx, "cannot be read"), "the player is told")
end)

local hurt = {}
for _, b in ipairs(ct.client == "era" and { "1.15.9.71313" } or { "1.60.1.71427" }) do
    hurt = { { build = b, character = 1 }, { build = b, character = 1, calls = { UnitClass = { { args = 5 } } }, events = { BAG_UPDATE = {} }, episodes = {}, frames = {} }, { build = "0.0.0.1", calls = { UnitClass = { { own = true } } } }, 7 }
end
ct.test("a damaged session does not stop the next one", { level = 9, savedVariables = { CTJournalMe = { id = 1 }, CTJournalDB = { format = 1, characters = {}, done = {}, prints = {}, changed = {}, sessions = hurt } } }, function(ctx)
    ctx.advance(60)
    ctx.eq(#CTJournalDB.sessions, 5); ctx.eq(count(last()) > 100, reads, "it reads"); ctx.ok(last().events.PLAYER_LOGIN, "it notes")
end)

local big = {}
for i = 1, 130 do big[i] = { build = "0.0.0.1", character = 1, text = ("x"):rep(100000) } end
ct.test("a full file stops the notes, gives no credit and says so", { level = 9, savedVariables = { CTJournalDB = { format = 1, characters = {}, done = {}, prints = {}, changed = {}, sessions = big } } }, function(ctx)
    ctx.advance(60); ctx.fire("BANKFRAME_OPENED"); ctx.advance(5)
    ctx.ok(said(ctx, "The file is full"), "the player is told")
    ctx.eq(#CTJournalDB.sessions, 130); ctx.eq(next(CTJournalDB.done[build()].high), nil)
end)

ct.test("three characters get their own numbers and groups, and each one is asked again", { level = 9 }, function(ctx)
    ctx.advance(60)
    local first, ids = count(last()), { [last().character] = true }
    for i, name in ipairs({ "Zorblat", "Quuxly" }) do
        ctx.character({ player = { level = i == 1 and 3 or 20 } }); ctx.reload({ character = { name = name } }); ctx.advance(60)
        ctx.eq(ids[last().character], nil, "a new number"); ids[last().character] = true
        ctx.eq(last().group, i == 1 and "new" or "low"); ctx.ok(CTJournalDB.done[build()][last().group].login, "its own table")
        ctx.eq(wanted().taxi, i == 2 or nil, "a new character is not asked to fly")
        ctx.ok(last().events.PLAYER_LOGIN and (not reads or count(last()) > first / 2), name .. " has its own rows: " .. count(last()))
    end
    local before = last().character
    ctx.reload({ character = { name = "Quuxly" } }); ctx.advance(5)
    ctx.eq(last().character, before)
    never(ctx, { "Zorblat", "Quuxly" })
end)
