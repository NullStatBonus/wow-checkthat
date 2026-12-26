-- CTJournal (#1133): one lasting probe. It starts by itself, notes how the game answers during normal play and says what is still wanted.
-- It never buys, sells, sends, deletes or changes anything: it listens to events, listens to calls that the game's windows and the player
-- make, and repeats only reads that a person reviewed (tools/ctprobe/journal.json). It saves no names, realms or chat.
-- CTJournalDB = { format, characters = { [id] = {...} }, sessions = { {...}, ... }, done = { [build] = { [situation] = { [need] = level } } },
-- prints, changed }.
-- A session is one login or reload and is never changed later. tools/journal.py reads it.
local _, ns = ...
local FORMAT = 1
local VERSION = 1
local ROWS, EPISODES = 12, 6             -- different answers kept for each call, and episodes for each action, on one build
local EVENT_ROWS = 12                    -- full rows for each event and build; the rest is counted
local WARN, STOP = 6e6, 12e6             -- characters of saved text, estimated
-- db.prints[build][situation] is a sum over the listed functions that exist. db.changed[build][situation] is true when a repeated read differs.
local EPISODE_SECONDS, EPISODE_EVENTS = 3, 80
local DEPTH, ENTRIES, RETURNS = 4, 200, 40
local LOOKS = 300                        -- calls of one function that are looked at in one place, so that a busy function costs nothing after that

local now = GetTimePreciseSec or GetTime
local function pack(...) return { n = select("#", ...), ... } end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff33bbffCTJournal|r " .. text) end
local function lookup(path)
    local owner, t, last = nil, _G, nil
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return end
        owner, last, t = t, part, t[part]
    end
    if type(t) == "function" then return t, owner, last end
end
local busy = false -- true while the journal itself calls the game, so that its own hooks stay quiet
local function try(fn, ...)
    if type(fn) ~= "function" then return end
    local was = busy
    busy = true
    local r = pack(pcall(fn, ...))
    busy = was
    if r[1] then return unpack(r, 2, r.n) end
end
local InCombatLockdown, UnitLevel, UnitClass, UnitRace, GetTime = InCombatLockdown, UnitLevel, UnitClass, UnitRace, GetTime -- from before the hooks
local version, buildNumber, _, interface = GetBuildInfo()
local BUILD = version .. "." .. buildNumber
local client = (tonumber(interface) or 0) >= 16000 and "forever" or "era"
local lists = ns.lists[client]

---------------------------------------------------------------- what may be saved
-- A number, true, false and nil are kept. A text is kept when the game wrote it: a token, a color, a path, a unit token, a global text, or the
-- answer of a function on the content list. Everything else is kept as its length. A text with the name of a person in it is never kept.
local private, gameText, privateAt = {}, nil, -10
local function names(...) for i = 1, select("#", ...) do local s = select(i, ...); if type(s) == "string" and #s > 1 then private[s:lower()] = true end end end
local UNITS = { "player", "target", "focus", "mouseover", "pet", "npc", "party1", "party2", "party3", "party4" }
local function notePrivate()
    if now() - privateAt < 1 then return end
    privateAt = now()
    for _, unit in ipairs(UNITS) do
        if unit == "player" or try(UnitIsPlayer, unit) == true then names(try(UnitName, unit)); names(try(UnitFullName, unit)) end
    end
    names(try(GetRealmName)); names(try(GetNormalizedRealmName)); names(try(GetGuildInfo, "player"))
end
local function isPrivate(s)
    s = s:lower()
    for word in pairs(private) do if s:find(word, 1, true) then return true end end
    return false
end
local function isSecret(v)
    if type(issecretvalue) ~= "function" then return false end
    local ok, secret = pcall(issecretvalue, v)
    return not ok or secret == true
end
local function gameTexts()
    if gameText then return gameText end
    gameText = {}
    for k, v in pairs(_G) do if type(k) == "string" and type(v) == "string" and #v <= 400 and k:find("^[A-Z][A-Z0-9_]+$") then gameText[v] = true end end
    return gameText
end
local function unitToken(s)
    local base = s:gsub("target$", ""):gsub("target$", ""):gsub("pet$", ""):gsub("%d+$", "")
    return base == "" and s ~= "" or base == "player" or base == "party" or base == "raid" or base == "partypet" or base == "raidpet" or base == "focus" or base == "mouseover"
        or base == "vehicle" or base == "npc" or base == "none" or base == "boss" or base == "nameplate" or base == "arena" or base == "softenemy"
        or base == "softfriend" or base == "softinteract"
end
local function text(s, content)
    if s == "" then return s end
    if s:find("^%a+%-%d+%-[%x%-]+$") then return { guid = s:match("^%a+") } end
    if #s <= 400 and not isPrivate(s) then
        if s:find("^[A-Z][A-Z0-9_]+$") or s:find("^|c%x%x%x%x%x%x%x%x$") or s == "|r" or unitToken(s) or gameTexts()[s] then return s end
        if s:find("^[%w_%-%.\\/ ]+$") and (s:find("^[Ii]nterface[\\/]") or s:find("^[Ff]onts[\\/]") or s:find("^[Ss]ound[\\/]")) then return s end
        if content then return (s:gsub("Player%-%d+%-%x+", "Player-0-00000000")) end
    end
    return { len = #s }
end
-- One value for the file. budget counts what is left of one answer. A frame or a function is only named.
local function encode(v, flag, depth, budget)
    if isSecret(v) then return { secret = true } end
    local kind = type(v)
    if kind == "boolean" then return flag == "t" and { type = "boolean" } or v end
    if kind == "nil" then return nil end
    if flag == "t" and kind ~= "table" then return { type = kind } end
    if kind == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return { number = tostring(v) } end
        return v
    end
    if kind == "string" then return text(v, flag == "c") end
    if kind ~= "table" then return { type = kind } end
    if type(rawget(v, 0)) == "userdata" then return { type = "frame" } end
    if depth > DEPTH then return { type = "table" } end
    local out = {}
    for k, x in pairs(v) do
        if isSecret(k) then return { secret = true } end
        budget.left = budget.left - 1
        if budget.left < 0 then out.cut = true break end
        if type(k) == "number" then out["#" .. k] = encode(x, flag, depth + 1, budget) -- "#1" stays apart from a field named "1"
        elseif type(k) == "string" and #k <= 40 and k:find("^[%a_][%w_]*$") and not isPrivate(k) then
            if type(x) ~= "function" then out[k] = encode(x, flag, depth + 1, budget) end
        end
    end
    return { t = out }
end
-- { n = count, [i] = value }. A nil in the middle stays a gap, and n tells how many there were.
-- flag "i" is for the arguments of a call about people: a large number can be an account, so only its type stays.
local function encodeAll(flag, r, first)
    local out, budget = { n = r.n - first + 1 }, { left = ENTRIES }
    for i = first, math.min(r.n, first + RETURNS - 1) do
        local v = r[i]
        if flag == "i" and not isSecret(v) and type(v) == "number" and (v > 1000 or v < -1000) then out[i - first + 1] = { type = "number" }
        else out[i - first + 1] = encode(v, flag, 1, budget) end
    end
    return out
end
-- A short text that is equal for equal answers.
local function signature(v)
    if type(v) ~= "table" then return type(v):sub(1, 1) .. tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) if type(a) == type(b) then return a < b end return type(a) == "number" end)
    for i, k in ipairs(keys) do keys[i] = tostring(k) .. "=" .. signature(v[k]) end
    return "{" .. table.concat(keys, ",") .. "}"
end

---------------------------------------------------------------- the file
local db, session, seen, character
local prints = {} -- by situation, filled by hook()
local size, stopped, warned = 0, false, false
local function weigh(v) -- about how long the game writes it
    if type(v) == "table" then local n = 8; for k, x in pairs(v) do n = n + weigh(k) + weigh(x) + 8 end return n end
    return type(v) == "string" and #v + 2 or 8
end
local function room(row)
    if stopped then return false end
    size = size + weigh(row)
    if size > STOP then
        stopped = true
        say("The file is full, so nothing new is noted. Log out, move CTJournal.lua out of SavedVariables and keep it for the import.")
        return false
    elseif size > WARN and not warned then
        warned = true
        say("The file is getting large. Import it soon, then move CTJournal.lua out of SavedVariables.")
    end
    return true
end
-- The character is a number that this file hands out. The GUID only picks it, through a one-way sum with a random part that stays here.
local function characterID()
    local guid, sum = try(UnitGUID, "player") or "?", db.salt
    for i = 1, #guid do sum = (sum * 33 + guid:byte(i)) % 4294967291 end
    for id, c in ipairs(db.characters) do if c.key == sum then return id end end
    db.characters[#db.characters + 1] = { key = sum }
    return #db.characters
end
-- What earlier sessions on this build hold already, so nothing is noted twice. Another character and another situation count as new.
local function remember()
    seen = { calls = {}, events = {}, episodes = {}, frames = {}, counts = {} }
    for _, s in ipairs(db.sessions) do
        if type(s) == "table" and s.build ~= BUILD and type(s.calls) == "table" then -- how many values each own read gave on older builds
            for name, rows in pairs(s.calls) do for _, row in ipairs(rows) do
                if row.own then seen.counts[name] = seen.counts[name] or {}; seen.counts[name][row.returns.n or "error"] = true end
            end end
        end
        if type(s) == "table" and s.build == BUILD and s.character == character then
            for name, rows in pairs(type(s.calls) == "table" and s.calls or {}) do
                seen.calls[name] = seen.calls[name] or { count = 0 }
                for _, row in ipairs(rows) do seen.calls[name][row.key] = true; seen.calls[name].count = seen.calls[name].count + 1 end
            end
            for name, e in pairs(type(s.events) == "table" and s.events or {}) do seen.events[name] = (seen.events[name] or 0) + #e.rows end
            for _, e in ipairs(type(s.episodes) == "table" and s.episodes or {}) do seen.episodes[e.action] = (seen.episodes[e.action] or 0) + 1 end
            for name in pairs(type(s.frames) == "table" and s.frames or {}) do seen.frames[name] = true end
        end
    end
end
local function open()
    local old = CTJournalDB
    if type(old) ~= "table" or old.format ~= FORMAT or type(old.sessions) ~= "table" or type(old.characters) ~= "table" or type(old.salt) ~= "number" or type(old.done) ~= "table"
        or type(old.prints) ~= "table" or type(old.changed) ~= "table" then
        CTJournalDB = { format = FORMAT, salt = math.random(1, 2147483646), characters = {}, sessions = {}, done = {}, prints = {}, changed = {}, unread = old }
        if old ~= nil then say("The old file could not be read. It is kept beside the new one.") end
    end
    db = CTJournalDB
    size = weigh(db)
    character = characterID()
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    db.characters[character].class, db.characters[character].race = class, race
    remember()
    session = { probe = VERSION, client = client, build = BUILD, interface = interface, locale = GetLocale(), character = character, level = UnitLevel("player"),
        class = class, race = race, start = date("%Y-%m-%d"), calls = {}, events = {}, episodes = {}, frames = {} }
    db.sessions[#db.sessions + 1] = session
    db.done[BUILD], db.changed[BUILD], db.prints[BUILD] = db.done[BUILD] or {}, db.changed[BUILD] or {}, prints
end

---------------------------------------------------------------- where the player is
local places = {} -- the open windows, by situation
local here = ""  -- one text for the open window and combat
local OPEN = { MERCHANT = "vendor", TRAINER = "trainer", BANKFRAME = "bank", MAIL = "mail", AUCTION_HOUSE = "auction", TRADE_SKILL = "craft", CRAFT = "craft",
    GOSSIP = "gossip", TAXIMAP = "taxi", LOOT = "loot", TRADE = "trade", QUEST = "quest" }
local function place(event)
    local stem, tail = event:match("^(.+)_(%u+)$")
    local window = stem and OPEN[stem]
    if window then
        if tail == "SHOW" or tail == "OPENED" or tail == "DETAIL" or tail == "PROGRESS" or tail == "COMPLETE" then places[window] = true
        elseif tail == "CLOSED" or tail == "CLOSE" or tail == "FINISHED" then places[window] = nil end
    end
    here = (next(places) or "") .. ((event == "PLAYER_REGEN_DISABLED" or event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown()) and "+combat" or "")
end
local startMoney
local function freeSlots()
    local n, slots = 0, C_Container and C_Container.GetContainerNumFreeSlots
    for bag = 0, 4 do n = n + (tonumber((try(slots, bag))) or 0) end
    return n
end
-- The state beside an action. Money is the change since the login, never the sum.
local function state()
    local money = try(GetMoney)
    if not isSecret(money) then startMoney = startMoney or money end
    local where = {}
    for name in pairs(places) do where[#where + 1] = name end
    table.sort(where)
    local s = { at = table.concat(where, " "), money = not isSecret(money) and money and money - startMoney or nil, free = freeSlots(), level = try(UnitLevel, "player"),
        xp = try(UnitXP, "player"), combat = try(InCombatLockdown) and true or nil, dead = try(UnitIsDeadOrGhost, "player") and true or nil,
        map = try(C_Map and C_Map.GetBestMapForUnit, "player"), group = try(GetNumGroupMembers), instance = select(2, try(IsInInstance)),
        resting = try(IsResting) and true or nil, mounted = try(IsMounted) and true or nil, swimming = try(IsSwimming) and true or nil,
        stealth = try(IsStealthed) and true or nil, form = try(GetShapeshiftForm), cursor = (try(GetCursorInfo)), taxi = try(UnitOnTaxi, "player") and true or nil,
        target = try(UnitExists, "target") and (try(UnitIsPlayer, "target") and "player" or try(UnitCanAttack, "player", "target") and "hostile" or "friendly") or nil }
    for k, v in pairs(s) do if isSecret(v) then s[k] = nil elseif v == false then s[k] = nil end end
    return s
end

---------------------------------------------------------------- situations
local needs, wanted = {}, {} -- needs[name of an event or action] = { { situation, need }, ... }
for line in lists.situations:gmatch("[^\n]+") do
    local name, all = line:match("^(%w+)=(.+)$")
    wanted[#wanted + 1] = { name = name, needs = {} }
    for need in all:gmatch("%S+") do
        table.insert(wanted[#wanted].needs, need)
        for one in need:gmatch("[^|]+") do needs[one] = needs[one] or {}; table.insert(needs[one], { name, need }) end
    end
end
local function openNeeds(w, build)
    local open, done = {}, db and db.done[build] and db.done[build][w.name] or {}
    for _, need in ipairs(w.needs) do if not done[need] then open[#open + 1] = need end end
    return open
end
-- After a patch a situation is wanted again when its functions came or went, when a repeated read answers with another number of values, or
-- when the list says that Blizzard's code around it changed. Else the older notes stand, marked as older.
local function unchanged(w)
    if lists.again[w.name] or db.changed[BUILD] and db.changed[BUILD][w.name] then return false end
    for build in pairs(db.done) do
        if build ~= BUILD and #openNeeds(w, build) == 0 and db.prints[build] and db.prints[build][w.name] == db.prints[BUILD][w.name] then return true end
    end
    return false
end
local function left()
    local out, older = {}, 0
    if not db then return out, older end
    for _, w in ipairs(wanted) do
        local open = openNeeds(w, BUILD)
        if #open > 0 then
            if unchanged(w) then older = older + 1 else out[#out + 1] = { name = w.name, needs = open, begun = #open < #w.needs } end
        end
    end
    return out, older
end
local reportAt
local function report()
    local open, older = left()
    local few = {}
    if older > 0 then say(("%d situations are noted on an older version of the game. No change is seen in them."):format(older)) end
    if #open == 0 then say("Nothing more is wanted on this version of the game. Thank you.") return end
    for i = 1, math.min(3, #open) do few[i] = ns.situationText[open[i].name] end
    say(("%d of %d situations are noted for this version. Next, if you like: %s"):format(#wanted - #open - older, #wanted, table.concat(few, " ")))
end
local readPlace
local function reach(name)
    if not needs[name] or not db then return end
    for _, n in ipairs(needs[name]) do
        local done = db.done[BUILD]
        done[n[1]] = done[n[1]] or {}
        if not done[n[1]][n[2]] then
            done[n[1]][n[2]] = UnitLevel("player")
            reportAt = now() + 20 -- one line after things have calmed down
        end
        if readPlace then readPlace(n[1]) end
    end
end

---------------------------------------------------------------- calls
local reads, readRows = {}, {}
for line in lists.reads:gmatch("[^\n]+") do
    local name, where, flag, templates = line:match("^(.-)|(.-)|(.-)|(.*)$")
    local row = { name = name, place = where, flag = flag, templates = {}, looks = {}, tried = {} }
    for t in templates:gmatch("[^;]+") do row.templates[#row.templates + 1] = t end
    reads[name], readRows[#readRows + 1] = row, row
end
-- One answer of a read. own marks a call that the journal made on its own list of arguments.
local function note(row, own, args, result)
    if not session or stopped then return end
    local known = seen.calls[row.name]
    if not known then known = { count = 0 }; seen.calls[row.name] = known end
    if known.count >= ROWS then return end
    notePrivate()
    local a = encodeAll(row.flag == "t" and "i" or "", args, 1)
    local where = InCombatLockdown() and "combat" or next(places) or ""
    local r = result[1] and encodeAll(row.flag, result, 2) or { error = true }
    if own and seen.counts[row.name] and not seen.counts[row.name][r.n or "error"] then db.changed[BUILD][row.place] = true end
    local key = signature(a) .. signature(r) .. where
    if #key > 120 then -- a short sum instead of the whole answer
        local sum = 7
        for i = 1, #key do sum = (sum * 33 + key:byte(i)) % 4294967291 end
        key = #key .. ":" .. sum
    end
    if known[key] then return end
    local e = { key = key, args = a, returns = r, at = where ~= "" and where or nil, own = own or nil, level = UnitLevel("player") }
    if not room(e) then return end
    known[key], known.count = true, known.count + 1
    session.calls[row.name] = session.calls[row.name] or {}
    table.insert(session.calls[row.name], e)
end
local function repeatCall(row, ...)
    if busy or not session or stopped then return end
    local looks = row.looks[here] or 0
    if looks >= LOOKS then return end
    row.looks[here] = looks + 1
    local known = seen.calls[row.name]
    if known and known.count >= ROWS then return end
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if isSecret(v) or type(v) == "function" or type(v) == "userdata" then return end
    end
    busy = true
    local args = pack(...)
    -- A call that comes again and again with the same answer must not cost time in each frame.
    local tried = row.tried
    local id = tostring(args[1]) .. "," .. tostring(args[2]) .. here
    tried[id] = (tried[id] or 0) + 1
    if tried[id] <= 4 then
        local ok, err = pcall(note, row, false, args, pack(pcall(row.fn, ...)))
        if not ok and session then session.problem = session.problem or encode(tostring(err):match("[^:]+$") or "", "c", 1, { left = 5 }) end
    end
    busy = false
end
-- Words for the first item in the bags. ItemLocation is Blizzard's own table for one place.
local function firstItem(word)
    for bag = 0, 4 do for slot = 1, tonumber((try(C_Container.GetContainerNumSlots, bag))) or 0 do
        local id = try(C_Container.GetContainerItemID, bag, slot)
        if type(id) == "number" and not isSecret(id) then
            if word == "item" then return id elseif word == "link" then return (try(C_Container.GetContainerItemLink, bag, slot)) end
            return ItemLocation and try(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        end
    end end
end
local function argument(word)
    if word == "item" or word == "link" or word == "location" then return firstItem(word) end
    local unit = word:match("^guid:(.+)$")
    if unit then return try(UnitGUID, unit) end
    if word == "true" then return true elseif word == "false" then return false end
    return tonumber(word) or word
end
local queue, queued = {}, {}
local function ask(row, there)
    for _, t in ipairs(row.templates) do
        local id = row.name .. "|" .. t .. "|" .. here
        if t:sub(1, 1) == "@" and there then t = t:sub(2) end
        if t:sub(1, 1) ~= "@" and not queued[id] then queued[id] = true; queue[#queue + 1] = { row, t, id } end
    end
end
readPlace = function(where) for _, row in ipairs(readRows) do if row.place == where then ask(row, true) end end end
local function readNext()
    local job = table.remove(queue, 1)
    if not job then return end
    local row, args = job[1], { n = 0 }
    if job[2] ~= "-" then for word in job[2]:gmatch("[^,]+") do 
        args.n = args.n + 1; args[args.n] = argument(word)
        if args[args.n] == nil then queued[job[3]] = nil return end -- no item or no unit yet, so a later situation asks again
    end end
    if not row.fn then return end
    busy = true
    local ok = pcall(note, row, true, args, pack(pcall(row.fn, unpack(args, 1, args.n))))
    busy = false
    return ok
end

---------------------------------------------------------------- actions and what follows them
local episodes = {} -- the open ones
local function begin(name, ...)
    if not session or stopped then return end
    reach(name)
    if (name == "C_Container.UseContainerItem" or name == "SellCursorItem") and places.vendor then reach("SELL") end
    if (seen.episodes[name] or 0) >= EPISODES or #episodes >= 8 then return end
    notePrivate()
    seen.episodes[name] = (seen.episodes[name] or 0) + 1
    local e = { action = name, args = encodeAll("", pack(...), 1), before = state(), follow = {}, level = UnitLevel("player") }
    episodes[#episodes + 1] = { row = e, start = now(), frame = 0 }
end
local function follow(event, args)
    for _, e in ipairs(episodes) do
        if #e.row.follow < EPISODE_EVENTS then
            table.insert(e.row.follow, { event = event, after = math.floor((now() - e.start) * 1000 + 0.5) / 1000, frame = e.frame, args = args })
        else e.row.cut = true end
    end
end
local function finish(all)
    for i = #episodes, 1, -1 do
        local e = episodes[i]
        if all or now() - e.start >= EPISODE_SECONDS then
            table.remove(episodes, i)
            e.row.after = state()
            e.row.ended = all and "logout" or nil
            if room(e.row) then table.insert(session.episodes, e.row) end
        end
    end
end

---------------------------------------------------------------- events and windows
local events = {}
for line in lists.events:gmatch("[^\n]+") do local name, _, flag = line:match("^(.-)|(.-)|(.*)$"); events[name] = flag end
local combatLog = CombatLogGetCurrentEventInfo or C_CombatLog and C_CombatLog.GetCurrentEventInfo
local function noteEvent(event, ...)
    if not session or stopped then return end
    local flag = events[event] or ""
    local known, e = seen.events[event] or 0, session.events[event]
    if not e then e = { count = 0, rows = {} }; session.events[event] = e end
    e.count = e.count + 1
    if known >= EVENT_ROWS and #episodes == 0 then return end
    notePrivate()
    local args = encodeAll(flag, pack(...), 1)
    if known < EVENT_ROWS and not ns.noisy[event] then
        local key = signature(args)
        e.keys = e.keys or {}
        if not e.keys[key] then
            local row = { args = args, frameTime = GetTime(), at = InCombatLockdown() and "combat" or next(places) or nil }
            if room(row) then e.keys[key] = true; table.insert(e.rows, row); seen.events[event] = known + 1 end
        end
    end
    if not ns.noisy[event] then follow(event, args) end
end
-- One row for each kind of combat log line, with the values and without the names.
local function noteCombat(event)
    if not session or stopped or type(combatLog) ~= "function" then return end
    local r = pack(pcall(combatLog))
    if not r[1] or isSecret(r[3]) or type(r[3]) ~= "string" then return end
    local kind = event .. ":" .. r[3]
    local known = seen.events[kind] or 0
    if known >= 3 then return end
    seen.events[kind] = known + 1
    local e = session.events[kind] or { count = 0, rows = {} }
    session.events[kind] = e
    e.count = e.count + 1
    notePrivate()
    local row = { args = encodeAll("", r, 2) }
    if room(row) then table.insert(e.rows, row) end
end
local frames, frameAt = {}, nil
for name in lists.frames:gmatch("[^\n]+") do frames[#frames + 1] = name end
local function noteFrames(from, count)
    for i = from, math.min(#frames, from + count - 1) do
        local name = frames[i]
        local f = not seen.frames[name] and rawget(_G, name)
        if type(f) == "table" and type(rawget(f, 0)) == "userdata" and not (try(f.IsForbidden, f)) and try(f.IsVisible, f) == true then
            local row = { width = try(f.GetWidth, f), height = try(f.GetHeight, f), type = try(f.GetObjectType, f), points = try(f.GetNumPoints, f), strata = try(f.GetFrameStrata, f),
                level = try(f.GetFrameLevel, f), alpha = try(f.GetAlpha, f), scale = try(f.GetScale, f), mouse = try(f.IsMouseEnabled, f), at = next(places) }
            local parent = try(f.GetParent, f)
            local parentName = type(parent) == "table" and try(parent.GetName, parent)
            row.parent = type(parentName) == "string" and #parentName <= 80 and rawget(_G, parentName) == parent and parentName or nil
            for k, v in pairs(row) do if isSecret(v) then row[k] = { secret = true } end end
            if room(row) then seen.frames[name], session.frames[name] = true, row end
        end
    end
    return from + count <= #frames and from + count or nil
end

---------------------------------------------------------------- start
local function hook()
    local function exists(name, where)
        local sum = prints[where] or 7
        for i = 1, #name do sum = (sum * 33 + name:byte(i)) % 4294967291 end
        prints[where] = sum
    end
    for _, row in ipairs(readRows) do
        local fn, owner, key = lookup(row.name)
        row.fn = fn -- the game's own function, from before the hook
        if fn then exists(row.name, row.place); pcall(hooksecurefunc, owner, key, function(...) repeatCall(row, ...) end) end
    end
    for line in lists.watch:gmatch("[^\n]+") do
        local name, where = line:match("^(.-)|(.*)$")
        local fn, owner, key = lookup(name)
        if fn then exists(name, where); pcall(hooksecurefunc, owner, key, function(...) pcall(begin, name, ...) end) end
    end
end
local main = CreateFrame("Frame")
for name in pairs(events) do pcall(main.RegisterEvent, main, name) end
for name in pairs(needs) do if name:find("^[A-Z][A-Z0-9_]+$") and name ~= "SELL" then pcall(main.RegisterEvent, main, name) end end
main:RegisterEvent("ADDON_LOADED"); main:RegisterEvent("PLAYER_LOGIN"); main:RegisterEvent("PLAYER_LOGOUT")
local early = {} -- events before the saved file is there
main:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and (...) == "CTJournal" then hook() end
    if event == "PLAYER_LOGIN" then
        open()
        for _, e in ipairs(early) do pcall(noteEvent, unpack(e, 1, e.n)); reach(e[1]) end
        early = {}
        for _, row in ipairs(readRows) do ask(row) end -- the short safe set, again on each build
        reportAt = now() + 10
    end
    if not session then
        if events[event] and #early < 200 then early[#early + 1] = pack(event, ...) end
        return
    end
    place(event)
    if ns.noisy[event] then pcall(noteCombat, event) elseif events[event] then pcall(noteEvent, event, ...) end
    reach(event)
    if next(places) or event == "PLAYER_LOGIN" then frameAt = { now() + 0.5, 1 } end
    if event == "PLAYER_LOGOUT" then
        finish(true)
        session.ended = true
        for _, e in pairs(session.events) do e.keys = nil end
    end
end)
main:SetScript("OnUpdate", function()
    if not session then return end
    for _, e in ipairs(episodes) do e.frame = e.frame + 1 end
    if #episodes > 0 then finish() end
    if frameAt and now() >= frameAt[1] then
        local nextOne = noteFrames(frameAt[2], 60)
        if nextOne then frameAt[2] = nextOne else frameAt = nil end
    end
    if #queue > 0 and not InCombatLockdown() then readNext() end -- one call in a frame
    if reportAt and now() >= reportAt and not InCombatLockdown() then reportAt = nil; report() end
end)

-- For the CheckThat plan (#1134) and for a curious player.
CTJournal = { Left = left, -- the wanted situations, and how many stand on an older version Report = report, Build = BUILD, Session = function() return session end,
    Done = function(situation) for _, w in ipairs(wanted) do if w.name == situation then return db ~= nil and #openNeeds(w, BUILD) == 0 end end return false end }
SLASH_CTJOURNAL1 = "/ctj"
SlashCmdList.CTJOURNAL = function()
    for _, w in ipairs((left())) do say((w.begun and "Partly noted: " or "Still wanted: ") .. ns.situationText[w.name]) end
    report()
end
