-- CTJournal (#1133) in the fake client: normal play, a patch, a crash, damaged and large files, and three characters. Run by tools/test_journal.py.
local ct = ...
local function build() local v, n = GetBuildInfo(); return v .. "." .. n end
local function last() return CTJournalDB.sessions[#CTJournalDB.sessions] end
local function walk(v, fn, path)
    if type(v) == "table" then for k, x in pairs(v) do walk(k, fn, path); walk(x, fn, (path or "") .. "." .. tostring(k)) end else fn(v, path) end
end
local function never(ctx, words)
    walk(CTJournalDB, function(v, path)
        if type(v) == "string" then for _, w in ipairs(words) do ctx.ok(not v:lower():find(w:lower(), 1, true), "saved text at " .. tostring(path) .. " has " .. w .. ": " .. v) end end
    end)
end
local function rows(name) local n = 0; for _, s in ipairs(CTJournalDB.sessions) do n = n + #(s.calls[name] or {}) end return n end
local function said(ctx, words) for _, line in ipairs(ctx.said()) do if line:find(words, 1, true) then return true end end return false end
local function shop()
    return { money = 5000, merchant = { name = "Test vendor", items = { { id = 44, price = 110, name = "Test water" } } },
        bags = { [0] = { size = 4, slots = { { id = 42, name = "Test pelt", count = 3, sellPrice = 5 } } } } }
end

ct.test("it starts by itself, reads its safe list and says what is wanted", { level = 9 }, function(ctx)
    ctx.advance(60)
    local s = last()
    ctx.eq(CTJournalDB.format, 1); ctx.eq(s.build, build()); ctx.eq(s.client, ct.client); ctx.eq(s.character, 1); ctx.eq(s.class, (select(2, UnitClass("player"))))
    ctx.ok(s.events.PLAYER_LOGIN, "the login event is noted"); ctx.ok(s.calls.UnitHealthMax or s.calls.UnitLevel or s.calls.UnitClass, "own reads")
    ctx.ok(said(ctx, "situations are noted for this version"), "the login line")
    ctx.eq(CTJournal.Done("login"), true); ctx.eq(CTJournal.Done("vendor"), false)
    ctx.eq(s.problem, nil)
    ctx.assertClean()
end)

ct.test("a purchase becomes one episode with its events in order, and money only as a change", { level = 9, server = { delay = 1 } }, function(ctx)
    ctx.advance(20); ctx.character(shop()); ctx.advance(1)
    BuyMerchantItem(1); ctx.advance(5)
    local e = last().episodes[1]
    ctx.eq(e.action, "BuyMerchantItem"); ctx.eq(e.args[1], 1); ctx.eq(e.before.at, "vendor")
    ctx.eq(e.after.money - e.before.money, -110)
    local order = {}
    for _, f in ipairs(e.follow) do order[#order + 1] = f.event; ctx.ok(f.after >= 1, "after the reply: " .. f.event) end
    local all = table.concat(order, " ")
    ctx.ok(all:find("PLAYER_MONEY.*BAG_UPDATE"), all)
    walk(CTJournalDB, function(v) ctx.ok(v ~= 5000 and v ~= 4890, "the sum of money is not saved") end)
    ctx.eq(CTJournalDB.done[build()].vendor.BuyMerchantItem, UnitLevel("player"))
end)

ct.test("a read that somebody else makes is repeated and noted once", { level = 9 }, function(ctx)
    ctx.advance(20); ctx.character(shop()); ctx.advance(1)
    for _ = 1, 10 do C_Item.GetItemCount(42) end
    C_Item.GetItemCount(43)
    local found = {}
    for _, row in ipairs(last().calls["C_Item.GetItemCount"]) do if not row.own then found[#found + 1] = row end end
    ctx.eq(#found, 2)
    ctx.eq(found[1].args[1], 42); ctx.eq(found[1].returns[1], 3); ctx.eq(found[1].at, "vendor"); ctx.eq(found[2].args[1], 43)
end)

ct.test("no name, realm, guild or chat is saved", { level = 9 }, function(ctx)
    ctx.character({ player = { name = "Zorblat", realm = "Quuxrealm", guild = { name = "Wibble Club", rank = "Member", rankIndex = 1 } } })
    ctx.reload(); ctx.advance(20)
    ctx.fire("CHAT_MSG_SAY", "psst meet at the inn", "Zorblat-Quuxrealm", "", "", "Zorblat", "", 0, 0, "", 0, 7, "Player-1-0000ABCD", 0, false, false, false, false, unpack(ct.client == "forever" and { 0 } or {}))
    UnitName("player"); GetRealmName(); GetGuildInfo("player"); UnitGUID("player"); ctx.advance(5)
    ctx.ok(last().events.CHAT_MSG_SAY, "the event is noted")
    ctx.eq(CTJournal.Done("chat"), true)
    never(ctx, { "Zorblat", "Quuxrealm", "Wibble", "psst", "ABCD" })
end)

ct.test("a second session asks for nothing that is noted, and a new build starts again", { level = 9 }, function(ctx)
    ctx.advance(60)
    local first, name = 0, nil
    for n, r in pairs(last().calls) do first = first + #r; name = name or n end
    ctx.quit(); ctx.advance(60)
    local again = 0
    for _, r in pairs(last().calls) do again = again + #r end
    ctx.eq(#CTJournalDB.sessions, 2)
    ctx.ok(first > 100 and again < first / 20, ("%d rows first, %d in the second session"):format(first, again))
    ctx.eq(CTJournalDB.sessions[1].ended, true)
    local old, v, n, d, i = build(), GetBuildInfo()
    ctx.mock("GetBuildInfo", { returns = { v, tostring(tonumber(n) + 7), d, i } })
    ctx.quit(); ctx.advance(60)
    ctx.ok(build() ~= old, "a new build")
    local fresh = 0
    for _, r in pairs(last().calls) do fresh = fresh + #r end
    ctx.ok(fresh > first * 0.9, ("%d rows on the new build"):format(fresh))
    ctx.ok(CTJournalDB.done[old] and CTJournalDB.done[build()], "both builds are kept")
    ctx.eq(#CTJournalDB.sessions, 3)
end)

ct.test("after a patch only what changed is wanted again", { level = 9 }, function(ctx)
    ctx.advance(60)
    local old = build()
    ctx.ok(CTJournal.Done("login"), "login is noted")
    local v, n, d, i = GetBuildInfo()
    local function patch(more) ctx.mock("GetBuildInfo", { returns = { v, tostring(tonumber(n) + more), d, i } }); ctx.quit() end
    -- The player did the vendor before the patch.
    local function vendor(b) CTJournalDB.done[b].vendor = { MERCHANT_SHOW = 5, BuyMerchantItem = 5, SELL = 5, BuybackItem = 5, RepairAllItems = 5 } end
    vendor(old)
    local function wanted() local o = {}; local list, older = CTJournal.Left(); for _, w in ipairs(list) do o[w.name] = true end return o, older end
    patch(1); ctx.advance(60)
    local w, older = wanted()
    ctx.eq(w.vendor, nil, "no change is seen"); ctx.ok(older >= 1); ctx.eq(CTJournal.Done("vendor"), false, "but it is not current")
    ctx.ok(w.bank, "never noted")
    CTJournalDB.prints[old].vendor = 1; w = wanted()
    ctx.eq(w.vendor, true, "a function came or went")
    CTJournalDB.prints[old].vendor = CTJournalDB.prints[build()].vendor; CTJournalDB.changed[build()].vendor = true; w = wanted()
    ctx.eq(w.vendor, true, "a read changed")
end)

ct.test("a read that answers with another number of values marks its situation", { level = 9 }, function(ctx)
    ctx.advance(60)
    local v, n, d, i = GetBuildInfo()
    local place, name
    ctx.eq(next(CTJournalDB.changed[build()]), nil)
    for one, list in pairs(last().calls) do if list[1].own and one:find("^GetNum") and list[1].returns.n == 1 and (not name or one < name) then name = one end end
    ctx.mock(name, { returns = { 1, 2, 3, 4, 5, 6 } })
    ctx.mock("GetBuildInfo", { returns = { v, tostring(tonumber(n) + 1), d, i } })
    ctx.quit(); ctx.advance(60)
    for where in pairs(CTJournalDB.changed[build()]) do place = where end
    ctx.ok(place, "the situation of " .. name .. " is wanted again")
end)

ct.test("a busy function is looked at a limited number of times", { level = 9 }, function(ctx)
    ctx.advance(60)
    -- Each call gives a new answer, so without a limit each would be compared and noted.
    for i = 1, 2000 do C_Item.GetItemCount(i) end
    ctx.eq(rows("C_Item.GetItemCount"), 12)
    for i = 1, 2000 do IsSpellKnown(1) end
    ctx.ok(rows("IsSpellKnown") <= 3)
    ctx.assertClean()
end)

ct.test("a text of the game with the player's name in it is not saved, and an identifier keeps only its kind", { level = 9,
    mocks = { ["C_Item.GetItemSpell"] = { returns = { "Water of Zorblat", 5 } }, ["C_Item.GetItemSubClassInfo"] = { returns = { "Plain water" } } } }, function(ctx)
    ctx.character({ player = { name = "Zorblat", realm = "Quuxrealm" } }); ctx.reload(); ctx.advance(60)
    local row = function(name, arg) for _, r in ipairs(last().calls[name] or {}) do if r.args[1] == arg or type(r.args[1]) == "table" and r.args[1].guid == arg then return r end end end
    C_Item.GetItemCount("Item-77-0-0000BEEF")
    ctx.ok(row("C_Item.GetItemCount", "Item"), "the kind is noted"); never(ctx, { "BEEF" })
    C_Item.GetItemSpell(900042); C_Item.GetItemSubClassInfo(97, 1)
    ctx.eq(row("C_Item.GetItemSpell", 900042).returns[1].len, 16); ctx.eq(row("C_Item.GetItemSubClassInfo", 97).returns[1], "Plain water")
    never(ctx, { "Zorblat" })
end)

ct.test("reads of an item wait until there is one", { level = 9 }, function(ctx)
    ctx.character({ bags = { [0] = { size = 2, slots = {} } } }); ctx.quit(); ctx.advance(60)
    ctx.eq(last().calls["C_Item.GetItemLink"], nil)
    ctx.character({ bags = { [0] = { size = 2, slots = { { id = 42, name = "Plain water", count = 1 } } } } })
    ctx.fire("ITEM_LOCK_CHANGED", 0, 1); ctx.advance(30)
    ctx.eq(last().calls["C_Item.GetItemLink"][1].own, true)
end)

ct.test("a crash loses only the session that was not saved", { level = 9 }, function(ctx)
    ctx.advance(30); ctx.quit(); ctx.advance(5)
    local kept = #CTJournalDB.sessions
    ctx.character(shop()); ctx.advance(2)
    ctx.crash(); ctx.advance(30)
    ctx.eq(#CTJournalDB.sessions, kept, "the crashed one is gone, this one is new")
    ctx.eq(CTJournalDB.sessions[1].ended, true)
end)

ct.test("a crash before the first save starts clean", { level = 9 }, function(ctx)
    ctx.advance(10); ctx.crash(); ctx.advance(30)
    ctx.eq(#CTJournalDB.sessions, 1); ctx.ok(next(last().calls), "it reads again")
end)

ct.test("a damaged file is kept aside and a new one starts", { level = 9, savedVariables = { CTJournalDB = { format = 1, sessions = "broken" } } }, function(ctx)
    ctx.advance(30)
    ctx.eq(CTJournalDB.unread.sessions, "broken"); ctx.eq(#CTJournalDB.sessions, 1)
    ctx.ok(said(ctx, "could not be read"), "the player is told")
end)

local big = {}
for i = 1, 130 do big[i] = { build = "0.0.0.1", character = 1, text = ("x"):rep(100000) } end
ct.test("a full file stops the notes and says so", { level = 9, savedVariables = { CTJournalDB = { format = 1, salt = 5, characters = {}, done = {}, prints = {}, changed = {}, sessions = big } } }, function(ctx)
    ctx.advance(60)
    ctx.ok(said(ctx, "The file is full"), "the player is told")
    ctx.eq(next(last().calls), nil); ctx.eq(#CTJournalDB.sessions, 131)
end)

ct.test("three characters get three numbers, and each one is asked again", { level = 9 }, function(ctx)
    -- The fake client gives each character the same GUID, so the test gives each its own.
    local function become(n) ctx.mock("UnitGUID", { returns = { "Player-1-0000ABC" .. n } }) end
    become(1); ctx.quit(); ctx.advance(40)
    local start = last().character
    local first = 0
    for _, r in pairs(last().calls) do first = first + #r end
    for i, name in ipairs({ "Zorblat", "Quuxly" }) do
        become(i + 1); ctx.reload({ character = { name = name } }); ctx.character({ player = { level = 10 * i } }); ctx.advance(40)
        ctx.eq(last().character, start + i)
        local n = 0
        for _, r in pairs(last().calls) do n = n + #r end
        ctx.ok(n > first / 2, name .. " has its own rows: " .. n)
    end
    become(2); ctx.reload({ character = { name = "Zorblat" } }); ctx.advance(5)
    ctx.eq(last().character, start + 1); ctx.eq(#CTJournalDB.characters, start + 2)
    never(ctx, { "Zorblat", "Quuxly", "0000ABC" })
end)
