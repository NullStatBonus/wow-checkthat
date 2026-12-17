-- Shared CTProbe recording commands and measurements. The entry supplies ns.say and owns saved-variable setup.
local _, ns = ...
local function say(msg) ns.say(msg) end

local opened = {} -- window kind -> the scene this opening fills; its _SHOW and _CLOSED events clear it, so one window fills one scene
local windowEvents = {} -- window event -> true when this client has it

-- Issue 153: what do read-only calls return in this client? /ctp record writes CTProbeDB.fixtures[label] = { n, values }. A value
-- that is personal (money, names, counts) is recorded by its type only.
local FIXTURES = {
    { "GetBuildInfo()", function() return GetBuildInfo() end },
    { "GetLocale()", function() return GetLocale() end },
    { "C_ColorUtil.ConvertRGBToHSV(0,1,0)", function() return C_ColorUtil.ConvertRGBToHSV(0, 1, 0) end },
    { "C_ColorUtil.ConvertRGBToHSV(0,0,0)", function() return C_ColorUtil.ConvertRGBToHSV(0, 0, 0) end },
    { "C_ColorUtil.ConvertHSVToHSL(0,0.5,0.5)", function() return C_ColorUtil.ConvertHSVToHSL(0, 0.5, 0.5) end },
    { "GetCurrentRegion()", function() return GetCurrentRegion() end },
    { "GetItemInfo(6948)", function() return GetItemInfo(6948) end },
    { "C_Item.GetItemInfo(6948)", function() return C_Item.GetItemInfo(6948) end },
    { "GetContainerNumSlots(0)", function() return GetContainerNumSlots(0) end },
    { "C_Container.GetContainerNumSlots(0)", function() return C_Container.GetContainerNumSlots(0) end },
    { "UnitClass(player)", function() return UnitClass("player") end },
    { "UnitRace(player)", function() return UnitRace("player") end },
    { "UnitFactionGroup(player)", function() return UnitFactionGroup("player") end },
    { "IsLoggedIn()", function() return IsLoggedIn() end },
    { "InCombatLockdown()", function() return InCombatLockdown() end },
    { "GetMoney()", function() return GetMoney() end, true },
    { "GetItemCount(6948)", function() return GetItemCount(6948) end, true },
    { "GetTime()", function() return GetTime() end, true },
    { "GetServerTime()", function() return GetServerTime() end, true },
    { "UnitName(player)", function() return UnitName("player") end, true },
    { "GetRealmName()", function() return GetRealmName() end, true },
}
local ITEMS = { 12640, 12784 } -- candidate armor (Lionheart Helm) and weapon (Arcanite Reaper); the reviewer keeps those that sell for more than 1 silver
local ITEM_FIXTURES = {}
for _, id in ipairs(ITEMS) do
    ITEM_FIXTURES[id] = {
        { ("GetItemInfo(%d)"):format(id), function() return GetItemInfo(id) end },
        { ("C_Item.GetItemInfo(%d)"):format(id), function() return C_Item.GetItemInfo(id) end },
    }
    for _, f in ipairs(ITEM_FIXTURES[id]) do FIXTURES[#FIXTURES + 1] = f end
end
-- A table is copied three levels deep with up to 32 keys each (an auction result's itemKey is the third level). cut marks a table that
-- was copied in part, so ct.py does not mistake a sample for the whole answer.
local function shape(v, typeOnly, depth)
    local t = type(v)
    if typeOnly or t == "function" or t == "userdata" or t == "thread" then return { type = t } end
    if t == "table" then
        depth = depth or 1
        if depth > 3 then return { type = t, cut = true } end
        local copy, n, cut = {}, 0, nil
        for k, x in pairs(v) do
            n = n + 1
            if n > 32 then cut = true; break end
            local s = shape(x, nil, depth + 1)
            if s.cut then cut = true end
            copy[tostring(k)] = s
        end
        return { type = t, value = copy, cut = cut }
    end
    return { type = t, value = v }
end
local function pack(...) return { n = select("#", ...), ... } end
-- Runs fn once and stores what it returned under label. n counts the nils too, so a nil before a value is kept. window tags a call that
-- was recorded with a window open; ct.py recordings carries the tag into the recording.
local function store(label, fn, typeOnly, window, scene, args)
    local r = pack(pcall(fn))
    local values = {}
    for i = 2, r.n do values[#values + 1] = shape(r[i], typeOnly) end
    local entry = r[1] and { n = math.max(r.n - 1, 0), values = values, typeOnly = typeOnly or nil, window = window, scene = scene } or { error = tostring(r[2]), window = window, scene = scene }
    if args then -- a table argument (an auction itemKey) cannot be read back from the label, so the arguments are stored with the call
        entry.args = {}
        for i = 1, args.n or #args do entry.args[i] = shape(args[i]) end
    end
    CTProbeDB.fixtures[label] = entry
    return entry
end
local function record()
    if not CTProbeDB then say("record: saved variables are not loaded yet") return end
    local kept = {}
    for label, entry in pairs(CTProbeDB.fixtures or {}) do if entry.window or entry.picked then kept[label] = entry end end -- what the windows and /ctp record <call> recorded stays
    CTProbeDB.fixtures = kept
    local good, bad = 0, 0
    for _, id in ipairs(ITEMS) do
        local request = C_Item and C_Item.RequestLoadItemDataByID
        if request then pcall(request, id) end -- an uncached item returns nothing until the client has loaded it
    end
    for _, f in ipairs(FIXTURES) do
        if store(f[1], f[2], f[3]).error then bad = bad + 1 else good = good + 1 end
    end
    CTProbeDB.fixturesBuild = table.concat({ GetBuildInfo() }, " ")
    say(("record: %d calls recorded, %d raised an error (see CTProbeDB.fixtures); build %s"):format(good, bad, CTProbeDB.fixturesBuild))
end

-- Armed window capture. Vendor, trainer and auction calls return nothing unless their window is open, so /ctp record arm waits for the
-- window's events and records the count and the first rows then. Only read-only calls are made: the probe never calls anything that
-- changes state. A call the client lacks is stored as an error entry, which ct.py recordings reports as left out.
-- Scenes: each window kind has slots, one per kind of NPC. A vendor that sells armor or weapons fills gear, any other vendor the plain
-- vendor scene; a class trainer (IsTradeskillTrainer() answers nil or false) fills class, a profession trainer the plain trainer scene;
-- the auction list has one scene. The plain scene keeps the v4 labels; another scene's labels start with its name
-- ("gear:GetMerchantItemInfo(1)"). One opening of a window fills one scene, and every later update of that opening records it again
-- (the last one wins), so names and links that arrive late are kept. Each scene stores the balance ("<scene>:GetMoney()"), and each
-- vendor row's item gets GetItemInfo and C_Item.GetItemInfo.
local ROWS = 3
local WINDOWS = {
    merchant = { count = "GetMerchantNumItems", rows = { "GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantItemID", "C_MerchantFrame.GetItemInfo" },
        money = true, scenes = { "gear", "merchant" } },
    trainer = { count = "GetNumTrainerServices", rows = { "GetTrainerServiceInfo", "GetTrainerServiceCost", "GetTrainerServiceSkillReq", "GetTrainerServiceLevelReq" },
        money = true, scenes = { "class", "trainer" } },
    auction = { count = "GetNumAuctionItems", arg = "list", rows = { "GetAuctionItemInfo", "GetAuctionItemLink" }, scenes = { "auction" } }, -- the plain word list, so the label reads back
}
-- Forever's auction house (C_AuctionHouse): three windows, each one scene with plain labels, tagged auction. Their events carry the search.
local MODERN = {
    browse = { event = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", calls = function() return { { "C_AuctionHouse.HasFullBrowseResults" }, { "C_AuctionHouse.GetBrowseResults" } } end },
    itemsearch = { event = "ITEM_SEARCH_RESULTS_UPDATED", calls = function(key)
        local list = { { "C_AuctionHouse.GetNumItemSearchResults", key }, { "C_AuctionHouse.HasFullItemSearchResults", key }, { "C_AuctionHouse.GetItemKeyInfo", key } }
        for i = 1, ROWS do list[#list + 1] = { "C_AuctionHouse.GetItemSearchResultInfo", key, i } end
        return list
    end },
    commodity = { event = "COMMODITY_SEARCH_RESULTS_UPDATED", calls = function(id)
        local list = { { "C_AuctionHouse.GetNumCommoditySearchResults", id }, { "C_AuctionHouse.HasFullCommoditySearchResults", id } }
        for i = 1, ROWS do list[#list + 1] = { "C_AuctionHouse.GetCommoditySearchResultInfo", id, i } end
        return list
    end },
}
local MODERN_EVENT = {}
for scene, m in pairs(MODERN) do MODERN_EVENT[m.event] = scene end
local SCENE_ROWS = { class = 10 } -- a class trainer lists several ranks of one spell, so more rows are kept
local FILTERS = { "available", "unavailable", "used" } -- the trainer window's filter boxes; a hidden row is not in the count
local WINDOW_EVENT = { MERCHANT_SHOW = "merchant", MERCHANT_UPDATE = "merchant", MERCHANT_CLOSED = "merchant", TRAINER_SHOW = "trainer",
    TRAINER_UPDATE = "trainer", TRAINER_CLOSED = "trainer", AUCTION_ITEM_LIST_UPDATE = "auction" } -- an auction list exists only after a search
local function call(name, ...) -- a dotted name such as C_Item.GetItemInfo is looked up table by table
    local f = _G
    for part in name:gmatch("[^.]+") do f = type(f) == "table" and f[part] or nil end
    return f(...)
end
local function label(prefix, name, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...); if v ~= nil then parts[#parts + 1] = tostring(v) end end -- a missing argument is not written
    return prefix .. name .. "(" .. table.concat(parts, ",") .. ")"
end
local function recordCall(win, scene, prefix, name, ...)
    local args = { ... }
    return store(label(prefix, name, ...), function() return call(name, unpack(args)) end, nil, win, scene)
end
local function try(name, ...) local r = pack(pcall(call, name, ...)); if r[1] then return unpack(r, 2, r.n) end end -- r.n keeps the values after a nil
local function itemId(i)
    local id = try("GetMerchantItemID", i) -- both clients' own vendor frames read the id this way; a currency row has none
    if type(id) == "number" then return id end
    local link = try("GetMerchantItemLink", i)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end
local function isGear(n) -- any row a weapon (class 2) or armor (class 4); the class comes from the item id and needs no cache
    local instant = C_Item and C_Item.GetItemInfoInstant and "C_Item.GetItemInfoInstant" or "GetItemInfoInstant"
    for i = 1, n do
        local id = itemId(i)
        local classID = id and select(6, try(instant, id))
        if classID == 2 or classID == 4 then return true end
    end
    return false
end
local function recordItem(id)
    if ITEM_FIXTURES[id] then for _, f in ipairs(ITEM_FIXTURES[id]) do store(f[1], f[2], f[3], f[4]) end return end
    local request = C_Item and C_Item.RequestLoadItemDataByID
    if request then pcall(request, id) end
    local list = {}
    for _, name in ipairs({ "GetItemInfo", "C_Item.GetItemInfo" }) do
        local f = { ("%s(%d)"):format(name, id), function() return call(name, id) end, nil, "merchant" }
        list[#list + 1] = f
        store(f[1], f[2], f[3], f[4]) -- an uncached item records nothing now and is replaced when GET_ITEM_INFO_RECEIVED arrives
    end
    ITEM_FIXTURES[id] = list
end
-- The scene this window's opening fills, or nil and the reason. The plain scene takes only its own kind of NPC.
local function sceneFor(win, n)
    local armed = CTProbeDB.armed
    if win == "merchant" then
        local gear = isGear(n)
        if gear then return armed.gear and "gear" or nil, "a gear vendor, and the gear scene is recorded already" end
        return armed.merchant and "merchant" or nil, "a vendor, and the vendor scene is recorded already"
    elseif win == "trainer" then
        local ok, tradeskill = pcall(IsTradeskillTrainer)
        if ok and not tradeskill then return armed.class and "class" or nil, "a class trainer, and the class scene is recorded already" end -- Era answers 1 or nil
        return armed.trainer and "trainer" or nil, "a profession trainer, and the trainer scene is recorded already"
    end
    return armed.auction and "auction" or nil, "the auction scene is recorded already"
end
-- The row indices to record: a trainer's header rows are skipped (type is return 3 on Era, return 2 on Forever) and the real index is kept.
local function rowsFor(win, scene, n)
    local limit, rows = SCENE_ROWS[scene] or ROWS, {}
    for i = 1, n do
        if #rows >= limit then break end
        if win ~= "trainer" then rows[#rows + 1] = i
        else
            local _, a, b = try("GetTrainerServiceInfo", i)
            if a ~= "header" and b ~= "header" then rows[#rows + 1] = i end
        end
    end
    return rows
end
local function complete(rows) -- an auction row is complete when hasAllInfo (return 18) is not false; Blizzard's list hides the others
    for _, i in ipairs(rows) do if select(18, try("GetAuctionItemInfo", "list", i)) == false then return false end end
    return true
end
local function capture(win, e)
    local w = WINDOWS[win]
    local scene = opened[win]
    local free = scene
    for _, s in ipairs(w.scenes) do if CTProbeDB.armed[s] then free = true end end
    if not free then return end
    local countLabel = label("", w.count, w.arg)
    local ok, n = pcall(call, w.count, w.arg) -- read first: the scene decides the label it is stored under
    say(("window %s: %s, count %s"):format(win, e or "update", ok and tostring(n) or "error")) -- every armed event, so the order shows
    if not ok then
        store(countLabel, function() return call(w.count, w.arg) end, nil, win) -- the error entry tells ct.py why the window is missing
        for _, s in ipairs(w.scenes) do CTProbeDB.armed[s] = nil end
        say(("window %s: %s raised an error, so nothing more is recorded"):format(win, w.count))
        return
    end
    if type(n) ~= "number" or n < 1 then
        if win == "trainer" then
            local f = {}
            for _, t in ipairs(FILTERS) do f[#f + 1] = t .. "=" .. tostring((try("GetTrainerServiceTypeFilter", t))) end
            local shown = try("GetTrainerServiceTypeFilter", "available") or try("GetTrainerServiceTypeFilter", "unavailable")
            if shown then say(("window trainer: no rows yet (filter %s); waiting for the next update"):format(table.concat(f, " "))) -- the first event comes before the rows
            else say(("window trainer: no rows (filter %s); tick Available and Unavailable in the trainer's filter"):format(table.concat(f, " "))) end
        else say(("window %s: no rows yet; waiting for the next update"):format(win)) end
        return
    end
    local why
    if not scene then scene, why = sceneFor(win, n) end
    if not scene then say(("window %s: %s"):format(win, why)) return end
    local rows = rowsFor(win, scene, n)
    if win == "trainer" and #rows == 0 then say("window trainer: only header rows; open the categories or tick Unavailable and Used in the filter") return end
    if win == "auction" and not complete(rows) then say("window auction: rows not complete yet; waiting for the next update") return end
    local prefix = scene == w.scenes[#w.scenes] and "" or scene .. ":"
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.scene == scene then CTProbeDB.fixtures[l] = nil end end -- the last update wins
    store(prefix .. countLabel, function() return call(w.count, w.arg) end, nil, win, scene)
    for _, i in ipairs(rows) do
        for _, name in ipairs(w.rows) do
            if w.arg then recordCall(win, scene, prefix, name, w.arg, i) else recordCall(win, scene, prefix, name, i) end -- a nil first argument would end the list
        end
    end
    if w.money then recordCall(win, scene, scene .. ":", "GetMoney") end
    if win == "trainer" then
        recordCall(win, scene, scene .. ":", "IsTradeskillTrainer") -- what told the scene, and the client's 1 or nil
        for _, t in ipairs(FILTERS) do recordCall(win, scene, scene .. ":", "GetTrainerServiceTypeFilter", t) end
    end
    if win == "merchant" then for _, i in ipairs(rows) do local id = itemId(i); if id then recordItem(id) end end end
    CTProbeDB.armed[scene] = nil
    if win ~= "auction" then opened[win] = scene end
    say(("window %s: recorded the count and %d rows as %s"):format(win, #rows, scene))
end
-- An itemKey argument is written as itemKey:<itemID> in the label and stored whole with the call. The results stay until the search changes:
-- the last event of an armed scene wins, and the scene counts as recorded after its first event with rows.
local function argText(v) return type(v) == "table" and ("itemKey:" .. tostring(v.itemID)) or tostring(v) end
local function captureModern(scene, ...)
    if not (CTProbeDB and CTProbeDB.armed and (CTProbeDB.armed[scene] or opened[scene])) then return end
    local first = ...
    if scene ~= "browse" and first == nil then return end
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.scene == scene then CTProbeDB.fixtures[l] = nil end end
    local n = 0
    for _, c in ipairs(MODERN[scene].calls(first)) do
        local name, args, parts, hasTable = c[1], { n = #c - 1 }, {}, false
        for i = 2, #c do args[i - 1] = c[i]; parts[i - 1] = argText(c[i]); if type(c[i]) == "table" then hasTable = true end end
        local e = store(name .. "(" .. table.concat(parts, ",") .. ")", function() return call(name, unpack(args, 1, args.n)) end, nil, "auction", scene, hasTable and args or nil)
        if e.values and e.values[1] and e.values[1].type == "table" then n = n + 1 end
    end
    if n > 0 then CTProbeDB.armed[scene] = nil; opened[scene] = true end
    say(("window auction: %s, %d table results recorded as %s"):format(MODERN[scene].event, n, scene))
end
local function arm(only)
    if not CTProbeDB then say("record arm: saved variables are not loaded yet") return end
    CTProbeDB.fixtures = CTProbeDB.fixtures or {}
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.window then CTProbeDB.fixtures[l] = nil end end -- a new run starts with no old window rows
    CTProbeDB.armed = { merchant = true, gear = true, trainer = true, class = true, auction = true }
    for k in pairs(opened) do opened[k] = nil end -- a window left open from before arming counts as a new opening
    if rawget(_G, "C_AuctionHouse") and C_AuctionHouse.GetBrowseResults then -- Forever's auction house; Era has the list calls instead
        for scene, m in pairs(MODERN) do if windowEvents[m.event] then CTProbeDB.armed[scene] = true end end
    end
    if not windowEvents.AUCTION_ITEM_LIST_UPDATE then
        CTProbeDB.armed.auction = nil
        CTProbeDB.fixtures["GetNumAuctionItems(list)"] = { error = "AUCTION_ITEM_LIST_UPDATE is not an event on this client", window = "auction" }
    end
    if only and only ~= "" then -- /ctp record arm class browse: only the named scenes, so a focused run ends with nothing left
        local want, unknown = {}, {}
        for w in only:gmatch("%S+") do if CTProbeDB.armed[w] then want[w] = true else unknown[#unknown + 1] = w end end
        for s in pairs(CTProbeDB.armed) do if not want[s] then CTProbeDB.armed[s] = nil end end
        if #unknown > 0 then say("record arm: not a scene on this client: " .. table.concat(unknown, ", ")) end
    end
    CTProbeDB.armedList = {}
    for _, s in ipairs({ "gear", "merchant", "class", "trainer", "auction", "browse", "itemsearch", "commodity" }) do
        if CTProbeDB.armed[s] then CTProbeDB.armedList[#CTProbeDB.armedList + 1] = s end
    end
    say("armed: open an armor or weapon vendor and another vendor, a class trainer and a profession trainer, and search the auction house; /ctp record status shows what is left; then /reload. Run /ctp record first")
end
local function status()
    if not (CTProbeDB and CTProbeDB.armed) then say("record status: not armed") return end
    local left, done = {}, {}
    for _, s in ipairs(CTProbeDB.armedList or {}) do -- only what this arm asked for
        if CTProbeDB.armed[s] then left[#left + 1] = s else done[#done + 1] = s end
    end
    say(("record status: recorded %s; still waiting for %s"):format(#done > 0 and table.concat(done, ", ") or "nothing", #left > 0 and table.concat(left, ", ") or "nothing"))
end

-- /ctp record <call> (#214): one call a developer names, such as /ctp record GetItemInfo(6948). The last part of the name must read as a
-- query (Get, Is, Has, Can or Num, or a Unit read, then a capital letter) and not be on ACTS, the query-named calls that act. Each
-- argument is a literal (a number, true, false, nil, quoted text or a bare word read as text): nothing in the command runs as code.
local QUERY = { "Get", "Is", "Has", "Can", "Num", "Unit" }
local ACTS = { GetQuestReward = true } -- takes the quest reward the argument names
local function literal(s)
    s = s:match("^%s*(.-)%s*$")
    local n = s:match("^%-?%d+%.?%d*$") and tonumber(s)
    if n then return true, n end
    if s == "true" then return true, true elseif s == "false" then return true, false elseif s == "nil" then return true, nil end
    local q = s:sub(1, 1)
    if (q == '"' or q == "'") and #s >= 2 and s:sub(-1) == q and not s:sub(2, -2):find(q, 1, true) and not s:find("\\", 1, true) then return true, s:sub(2, -2) end
    if s:match("^[%a_][%w_]*$") then return true, s end
    return false
end
local function splitArgs(text) -- commas inside quotes stay in the argument; nil when a quote is not closed
    local parts, cur, quote = {}, "", nil
    for i = 1, #text do
        local c = text:sub(i, i)
        if quote then cur = cur .. c; if c == quote then quote = nil end
        elseif c == '"' or c == "'" then quote = c; cur = cur .. c
        elseif c == "," then parts[#parts + 1] = cur; cur = ""
        else cur = cur .. c end
    end
    if quote then return nil end
    if #parts > 0 or cur:match("%S") then parts[#parts + 1] = cur end
    return parts
end
local function argText(v)
    if type(v) == "string" then return v:match("^[%a_][%w_]*$") and v or ("%q"):format(v) end
    return tostring(v)
end
-- A personal call: an argument that names a player unit, or a return that is or holds the character's name, realm, GUID or money.
local function personal(args, r)
    for i = 1, args.n do
        local a = args[i]
        if type(a) == "string" and UnitIsPlayer then local ok, p = pcall(UnitIsPlayer, a); if ok and p then return true end end
    end
    local function get(f, ...) if type(f) == "function" then local ok, v = pcall(f, ...); if ok then return v end end end
    local words, money = {}, get(GetMoney)
    for _, w in ipairs({ get(UnitName, "player"), get(GetRealmName), get(GetNormalizedRealmName), get(UnitGUID, "player") }) do
        if type(w) == "string" and w ~= "" then words[#words + 1] = w end
    end
    local function holds(v, depth)
        if type(v) == "string" then for _, w in ipairs(words) do if v:find(w, 1, true) then return true end end
        elseif type(v) == "number" then return money ~= nil and v == money
        elseif type(v) == "table" and depth < 4 then for k, x in pairs(v) do if holds(k, depth + 1) or holds(x, depth + 1) then return true end end end
        return false
    end
    for i = 2, r.n do if holds(r[i], 1) then return true end end
    return false
end
local function recordOne(text)
    if not CTProbeDB then say("record: saved variables are not loaded yet") return end
    local name, inner = text:match("^%s*([%a_][%w_%.]*)%s*%((.*)%)%s*$")
    if not name then say("record: write one call, such as /ctp record GetItemInfo(6948)") return end
    local last, query = name:match("([^.]+)$"), false
    for _, p in ipairs(QUERY) do if last:match("^" .. p .. "%u") then query = true end end
    if not query or ACTS[last] then say(("record: %s is not a read-only call; the name must start with Get, Is, Has, Can, Num or Unit"):format(name)) return end
    local parts = splitArgs(inner)
    if not parts then say("record: a quote is not closed") return end
    local args, shown = { n = #parts }, {}
    for i, p in ipairs(parts) do
        local ok, v = literal(p)
        if not ok then say(("record: argument %d (%s) is not a number, true, false, nil or text"):format(i, p)) return end
        args[i], shown[i] = v, argText(v)
    end
    CTProbeDB.fixtures = CTProbeDB.fixtures or {}
    if not CTProbeDB.fixtures["GetBuildInfo()"] then store("GetBuildInfo()", function() return GetBuildInfo() end) end -- ct.py reads the client from it
    local label = name .. "(" .. table.concat(shown, ", ") .. ")"
    local r = pack(pcall(call, name, unpack(args, 1, args.n)))
    local typeOnly = r[1] and personal(args, r) or nil
    local entry = store(label, function() if not r[1] then error(r[2], 0) end; return unpack(r, 2, r.n) end, typeOnly, nil, nil, args)
    entry.picked = true
    if entry.error then say(("record: %s raised an error: %s"):format(label, entry.error))
    else say(("record: %s recorded, %d values%s; /reload to save it"):format(label, entry.n, typeOnly and ", by type only (it holds a personal value)" or "")) end
end

ns.pack = pack
ns.tryRead = try

function ns.registerRecorderEvents(frame)
    for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED", "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "AUCTION_ITEM_LIST_UPDATE", "GET_ITEM_INFO_RECEIVED",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_CLOSED" }) do
        windowEvents[e] = pcall(frame.RegisterEvent, frame, e) -- a client without the event raises here; arm() stores why that window is missing
    end
end

function ns.handleRecorderEvent(e, ...)
    if e == "AUCTION_HOUSE_CLOSED" then
        for _, scene in pairs(MODERN_EVENT) do opened[scene] = nil end
    elseif MODERN_EVENT[e] then
        captureModern(MODERN_EVENT[e], ...)
    elseif WINDOW_EVENT[e] then
        local win = WINDOW_EVENT[e]
        if e == "MERCHANT_SHOW" or e == "TRAINER_SHOW" or e == "MERCHANT_CLOSED" or e == "TRAINER_CLOSED" then opened[win] = nil end
        if CTProbeDB and CTProbeDB.armed and not e:find("_CLOSED$") then capture(win, e) end -- capture checks the window's scenes: a filled plain scene leaves the other armed
    elseif e == "GET_ITEM_INFO_RECEIVED" then
        local id = ...
        if CTProbeDB and CTProbeDB.fixtures and ITEM_FIXTURES[id] then
            for _, f in ipairs(ITEM_FIXTURES[id]) do store(f[1], f[2], f[3], f[4]) end
            say(("item %d delivered; its GetItemInfo records are replaced"):format(id))
            if opened.merchant and CTProbeDB.armed then capture("merchant", e) end -- the open vendor's rows now have the name and link
        end
    else return false end
    return true
end

function ns.recordCommand(msg)
    if msg == "record arm" or msg:match("^record arm ") then arm(msg:match("^record arm%s+(.+)$"))
    elseif msg == "record status" then status()
    elseif msg == "record" then record()
    elseif msg:match("^record%s+[%a_][%w_%.]*%s*%(") then recordOne(msg:match("^record%s+(.+)$"))
    else return false end
    return true
end

function ns.measureBehavior()
    CTProbeDB.measure = CTProbeDB.measure or {}
    local version, build, _, interface = GetBuildInfo()
    local out = { build = version .. "." .. build, interface = interface, clickOrder = {}, editOrder = {} }
    CTProbeDB.measure.behavior = out
    local btn = CreateFrame("Button", nil, UIParent)
    btn:SetSize(40, 20); btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    btn:SetMovable(true)
    for _, ev in ipairs({ "OnMouseDown", "OnMouseUp", "PreClick", "OnClick", "PostClick" }) do
        btn:SetScript(ev, function(_, button) out.clickOrder[#out.clickOrder + 1] = ev .. ":" .. tostring(button) end)
    end
    local clicked = pcall(btn.Click, btn, "LeftButton", false)
    local started = pcall(btn.StartMoving, btn)
    local stopped = pcall(btn.StopMovingOrSizing, btn)
    local pt = btn.GetPoint and select(1, btn:GetPoint(1))
    out.dragAnchor = pt
    local eb = CreateFrame("EditBox", nil, UIParent)
    eb:SetAutoFocus(false)
    eb:SetScript("OnTextChanged", function(self, user) out.editOrder[#out.editOrder + 1] = "changed:" .. tostring(self:GetText()) .. ":" .. tostring(user) end)
    local set = pcall(eb.SetText, eb, "a")
    local inserted = pcall(eb.Insert, eb, "b")
    out.insertedText = (eb:GetText() or ""):find("b", 1, true) ~= nil
    out.complete = clicked and started and stopped and set and inserted and pt ~= nil and #out.clickOrder > 0
    btn:Hide()
    eb:Hide()
    if not out.complete then say("behavior incomplete"); return end
    say("behavior measured: clicks=" .. #out.clickOrder .. " anchor=" .. tostring(out.dragAnchor) .. " edits=" .. #out.editOrder)
end

-- #388: compare the frames and times of nested timers and timers started from OnUpdate.
function ns.measureTimers(M, frameNo, now, onDone)
    local timers = {}
    M.timers = timers
    local function record(key, first)
        local frame, time = frameNo(), now()
        timers[key] = { frame1 = first.frame, frame2 = frame, time1 = first.time, time2 = time,
            sameFrame = first.frame == frame, sameTime = first.time == time }
        if onDone and timers.afterInAfter and timers.afterInOnUpdate then onDone() end
    end
    C_Timer.After(0, function()
        local first = { frame = frameNo(), time = now() }
        C_Timer.After(0, function() record("afterInAfter", first) end)
    end)
    local once = CreateFrame("Frame")
    once:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        local first = { frame = frameNo(), time = now() }
        C_Timer.After(0, function() record("afterInOnUpdate", first) end)
    end)
end
