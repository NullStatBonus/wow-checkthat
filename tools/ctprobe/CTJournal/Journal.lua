-- CTJournal (#1133): one lasting probe. It starts by itself, notes how the game answers during normal play and says what is still wanted.
-- It never buys, sells, sends, deletes or changes anything: it listens to events, listens to calls that the game's windows and the player
-- make, and repeats only reads that a person reviewed (tools/ctprobe/journal.json).
-- Where lists.listens is set (Classic Era) it makes and repeats no read at all, because one of them crashed the game (1.15.9.71313). There it
-- notes events, actions and their arguments. What it still calls there: build, language, class, race, level, combat and clock, whether death is
-- for ever, the payload of the combat log event, the names around the player, which it needs to leave them out of the file, and the two checks
-- for a hidden value (issecretvalue, canaccesstable).
-- What may be saved is decided for each name in that file, never by a pattern. Names, realms, guilds, chat and money are never saved.
-- CTJournalDB = { format, characters = { [id] = { class, race } }, sessions = { {...}, ... }, status = { [situation] = true },
--   done = { [build] = { [group] = { [situation] = { [need] = level } } } }, prints, changed = { [build] = { [situation] = ... } } }.
-- A session is one login or reload and is never changed later. tools/journal.py reads it. CTJournalMe.id is a random number for this character.
local _, ns = ...
local FORMAT, VERSION = 1, 2
local ROWS, EPISODES = 12, 6             -- different answers kept for each call, and episodes for each action, on one build
local EVENT_ROWS = 12                    -- different rows for each event and build; the rest is counted
local WARN, STOP = 6e6, 12e6             -- characters of saved text, estimated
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
-- Forever hides some values from addons. Nothing may be done with such a value, not even a comparison.
local function isSecret(v)
    if type(issecretvalue) ~= "function" then return false end
    local ok, secret = pcall(issecretvalue, v)
    return not ok or secret == true
end
local db, session, seen, group
local busy = false -- true while the journal itself works, so that its own hooks stay quiet
-- Call one of the game's functions for the journal itself. A hidden result becomes nil.
local function try(fn, ...)
    if type(fn) ~= "function" then return end
    local was = busy
    busy = true
    local r = pack(pcall(fn, ...))
    busy = was
    if not r[1] then return end
    for i = 2, r.n do if isSecret(r[i]) then r[i] = nil end end
    return unpack(r, 2, r.n)
end
-- Run one piece of the journal. An error costs that piece only and is counted under a fixed word.
local function guarded(code, fn, ...)
    local was = busy
    busy = true
    local ok = pcall(fn, ...)
    busy = was
    if not ok and session then session.problems = session.problems or {}; session.problems[code] = (session.problems[code] or 0) + 1 end
end
local InCombatLockdown, UnitLevel, UnitClass, UnitRace, GetTime = InCombatLockdown, UnitLevel, UnitClass, UnitRace, GetTime -- from before the hooks
local version, buildNumber, _, interface = GetBuildInfo()
local BUILD = version .. "." .. buildNumber
local client = (tonumber(interface) or 0) >= 16000 and "forever" or "era"
local lists = ns.lists[client]

---------------------------------------------------------------- what may be saved
local private, privateAt = {}, -10 -- names that this character can see, only used to leave out a text that holds one
local function names(...) for i = 1, select("#", ...) do local s = select(i, ...); if type(s) == "string" and #s > 1 then private[s:lower()] = true end end end
local UNITS = { "player", "target", "focus", "mouseover", "pet", "npc", "party1", "party2", "party3", "party4" }
local function notePrivate()
    if now() - privateAt < 1 then return end
    privateAt = now()
    names(try(GetRealmName)); names(try(GetNormalizedRealmName)); names(try(GetGuildInfo, "player"))
    for _, unit in ipairs(UNITS) do
        if unit == "player" or unit == "pet" or try(UnitIsPlayer, unit) == true then names(try(UnitName, unit)); names(try(UnitFullName, unit)) end
    end
end
local function isPrivate(s)
    s = s:lower()
    for word in pairs(private) do if s:find(word, 1, true) then return true end end
    return false
end
local BASES = { player = true, pet = true, npc = true, none = true, target = true, focus = true, mouseover = true, vehicle = true, softenemy = true, softfriend = true, softinteract = true }
local COUNTED = { party = true, raid = true, partypet = true, raidpet = true, boss = true, arena = true, nameplate = true }
local function unitToken(s)
    local base, number = s:match("^(%l+)(%d*)$")
    if not base then return false end
    while #base > 6 and base:sub(-6) == "target" and not BASES[base] do base = base:sub(1, -7) end
    if number == "" then return BASES[base] or base == "playerpet" or false end
    return COUNTED[base] or false
end
local GUIDS = { Player = true, Creature = true, Pet = true, Item = true, GameObject = true, Vehicle = true, Vignette = true, Cast = true, Corpse = true, Party = true, DynamicObject = true }
local KINDS = { normal = true, elite = true, rare = true, rareelite = true, worldboss = true, trivial = true, minus = true }
local function guidKind(s) local kind = s:match("^(%a+)%-%d[%d%-]*%-%x+$") return GUIDS[kind] and { guid = kind } end
local function text(s, flag)
    if s == "" then return s end
    local guid = guidKind(s)
    if guid then return guid end
    if #s > 400 then return { len = #s } end
    if flag == "c" or flag == "o" then
        if not isPrivate(s) then return (s:gsub("Player%-%d+%-%x+", "Player-0-00000000")) end
    elseif s:find("^[A-Z][A-Z0-9_]+$") or s:find("^|c%x%x%x%x%x%x%x%x$") or s == "|r" or KINDS[s] or unitToken(s)
        or s:find("^[Ii]nterface[\\/][%w_%-%.\\/ ]+$") or s:find("^[Ff]onts[\\/][%w_%-%.\\/ ]+$") or s:find("^[Ss]ound[\\/][%w_%-%.\\/ ]+$") then return s end
    return { len = #s }
end
-- One value for the file. budget counts what is left of one answer. A frame or a function is only named.
local function encode(v, flag, depth, budget)
    if isSecret(v) then return { secret = true } end
    local kind = type(v)
    if kind == "nil" then return nil end
    if flag == "t" and kind ~= "table" then return { type = kind } end
    if kind == "boolean" then return v end
    if kind == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return { number = tostring(v) } end
        return v
    end
    if kind == "string" then return text(v, flag) end
    if kind ~= "table" then return { type = kind } end
    if canaccesstable and not try(canaccesstable, v) then return { secret = true } end
    if type(rawget(v, 0)) == "userdata" then return { type = "frame" } end
    if depth > DEPTH then return { type = "table" } end
    local out, other = {}, 0
    for k, x in next, v do
        if isSecret(k) then return { secret = true } end
        budget.left = budget.left - 1
        if budget.left < 0 then return { t = out, cut = true } end
        -- Field names of the game start with a small letter, and its stat names are capitals. A key can also be a name that somebody wrote.
        if type(k) == "number" and (flag ~= "t" or k >= 1 and k <= 100) then out["#" .. k] = encode(x, flag, depth + 1, budget)
        elseif type(k) == "string" and #k <= 40 and (k:find("^%l[%w_]*$") or flag ~= "t" and k:find("^[A-Z][A-Z0-9_]+$")) and not isPrivate(k) then
            if isSecret(x) or type(x) ~= "function" then out[k] = encode(x, flag, depth + 1, budget) end
        else other = other + 1 end
    end
    return { t = out, other = other > 0 and other or nil }
end
-- { n = count, [i] = value }. A nil in the middle stays a gap, and n tells how many there were.
local function encodeAll(flag, r, first)
    local out, budget = { n = r.n - first + 1 }, { left = ENTRIES }
    for i = first, math.min(r.n, first + RETURNS - 1) do out[i - first + 1] = encode(r[i], flag, 1, budget) end
    return out
end
local function place3(v) -- an item location: the only table that may be an argument of a repeated read
    if type(v) ~= "table" then return end
    local bag, slot, worn = rawget(v, "bagID"), rawget(v, "slotIndex"), rawget(v, "equipmentSlotIndex")
    if isSecret(bag) or isSecret(slot) or isSecret(worn) then return end
    if type(bag) == "number" and type(slot) == "number" or type(worn) == "number" then return { t = { bagID = bag, slotIndex = slot, equipmentSlotIndex = worn } } end
end
-- The arguments of a call. A text stays only when it is a unit or a word from the reviewed list.
local function encodeArgs(flag, args)
    local out = { n = args.n }
    for i = 1, math.min(args.n, RETURNS) do
        local v = args[i]
        if flag == "t" or isSecret(v) then out[i] = encode(v, "t", 1, { left = ENTRIES })
        elseif type(v) == "string" then out[i] = (v == "" or unitToken(v) or ns.words[v]) and v or guidKind(v) or { len = #v }
        elseif type(v) == "table" then out[i] = place3(v) or { type = "table" }
        else out[i] = encode(v, "", 1, { left = 1 }) end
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
local function short(key) -- a sum instead of a long signature
    if #key <= 120 then return key end
    local sum = 7
    for i = 1, #key do sum = (sum * 33 + key:byte(i)) % 4294967291 end
    return #key .. ":" .. sum
end

---------------------------------------------------------------- the file
local prints = {} -- by situation, filled by hook()
local size, stopped, warned = 0, false, false
local function weigh(v) -- about how long the game writes it
    if type(v) == "table" then local n = 8; for k, x in pairs(v) do n = n + weigh(k) + weigh(x) + 8 end return n end
    return type(v) == "string" and #v + 2 or 8
end
local function full()
    stopped = true
    say("The file is full, so nothing new is noted. Log out, move CTJournal.lua out of SavedVariables and keep it for the import.")
end
local function room(row)
    if stopped then return false end
    size = size + weigh(row)
    if size > STOP then full() return false end
    if size > WARN and not warned then
        warned = true
        say("The file is getting large. Import it soon, then move CTJournal.lua out of SavedVariables.")
    end
    return true
end
local function buildOf(build) return tonumber(build:match("(%d+)$")) or 0 end
-- What earlier sessions on this build hold already, so nothing is noted twice. Another character and another situation count as new.
local function remember(s)
    if s.build ~= BUILD then -- how many values each own read gave on the last build that has it
        for name, rows in pairs(s.calls) do for _, row in ipairs(rows) do
            if row.own then
                local key, build = name .. signature(row.args) .. (row.at or ""), buildOf(s.build)
                local old = seen.counts[key]
                if not old or old.build < build then old = { build = build }; seen.counts[key] = old end
                if old.build == build then old[row.returns.n or "error"] = true end
            end
        end end
    elseif s.character == CTJournalMe.id then
        for name, rows in pairs(s.calls) do
            local known = seen.calls[name] or { count = 0 }
            seen.calls[name] = known
            for _, row in ipairs(rows) do if row.key and not known[row.key] then known[row.key] = true; known.count = known.count + 1 end end
        end
        for name, e in pairs(s.events) do
            local known = seen.events[name] or { count = 0 }
            seen.events[name] = known
            for _, row in ipairs(e.rows) do if row.key and not known[row.key] then known[row.key] = true; known.count = known.count + 1 end end
        end
        for _, e in ipairs(s.episodes) do seen.episodes[e.action] = (seen.episodes[e.action] or 0) + 1 end
        for name in pairs(s.frames) do seen.frames[name] = true end
    end
end
local function open()
    if CTJournalDB == nil then CTJournalDB = { format = FORMAT, characters = {}, sessions = {}, done = {}, prints = {}, changed = {}, status = {} } end
    local file = CTJournalDB
    local good = type(file) == "table" and file.format == FORMAT
    for _, key in ipairs({ "characters", "sessions", "done", "prints", "changed" }) do good = good and type(file[key]) == "table" end
    if not good then
        stopped = true
        say("The saved file cannot be read, so nothing is noted and nothing is changed. Log out, move CTJournal.lua out of SavedVariables, then log in again.")
        return
    end
    size = weigh(file)
    local level = UnitLevel("player")
    group = level <= 5 and "new" or level < 40 and "low" or "high"
    db = file
    db.status = { version = VERSION } -- what the tours look at: this character on this build
    db.done[BUILD], db.changed[BUILD], db.prints[BUILD] = db.done[BUILD] or {}, db.changed[BUILD] or {}, prints
    db.done[BUILD][group] = db.done[BUILD][group] or {}
    if size > STOP then full() return end
    if type(CTJournalMe) ~= "table" or type(CTJournalMe.id) ~= "number" then CTJournalMe = { id = math.random(1, 2147483646) } end
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    db.characters[CTJournalMe.id] = { class = class, race = race }
    seen = { calls = {}, events = {}, episodes = {}, frames = {}, counts = {} }
    for _, s in ipairs(db.sessions) do pcall(remember, s) end -- a damaged session is only skipped
    session = { probe = VERSION, client = client, build = BUILD, interface = interface, locale = GetLocale(), character = CTJournalMe.id, level = level, group = group,
        class = class, race = race, calls = {}, events = {}, episodes = {}, frames = {} }
    db.sessions[#db.sessions + 1] = session
end

---------------------------------------------------------------- where the player is
local WINDOWS = { MERCHANT_SHOW = "vendor", TRAINER_SHOW = "trainer", BANKFRAME_OPENED = "bank", MAIL_SHOW = "mail", AUCTION_HOUSE_SHOW = "auction", TRADE_SKILL_SHOW = "craft",
    CRAFT_SHOW = "craft", GOSSIP_SHOW = "gossip", TAXIMAP_OPENED = "taxi", LOOT_OPENED = "loot", TRADE_SHOW = "trade", QUEST_DETAIL = "quest", QUEST_PROGRESS = "quest",
    QUEST_COMPLETE = "quest", QUEST_GREETING = "quest", GUILDBANKFRAME_OPENED = "guild", PET_STABLE_SHOW = "pet" }
local CLOSES = { MERCHANT_CLOSED = "vendor", TRAINER_CLOSED = "trainer", BANKFRAME_CLOSED = "bank", MAIL_CLOSED = "mail", AUCTION_HOUSE_CLOSED = "auction", TRADE_SKILL_CLOSE = "craft",
    CRAFT_CLOSE = "craft", GOSSIP_CLOSED = "gossip", TAXIMAP_CLOSED = "taxi", LOOT_CLOSED = "loot", TRADE_CLOSED = "trade", QUEST_FINISHED = "quest", GUILDBANKFRAME_CLOSED = "guild",
    PET_STABLE_CLOSED = "pet" }
local isWindow = {}
for _, where in pairs(WINDOWS) do isWindow[where] = true end
local places, turn = {}, 0 -- the open windows, with the order in which they opened
local window, here = "", "" -- the newest window, and one text for it and combat
local fresh = {}            -- reads of this frame that had no window yet: the game's own window reads before the journal hears that it opened
local snap                  -- the state a moment ago
local frameNo, frameAt = 0, nil
local function place(event)
    if WINDOWS[event] then
        turn = turn + 1
        if not places[WINDOWS[event]] then frameAt = frameAt or { now() + 0.5, 1 } end
        places[WINDOWS[event]] = turn
        for _, move in ipairs(fresh) do move(WINDOWS[event]) end
        fresh = {}
    elseif CLOSES[event] then places[CLOSES[event]] = nil
    elseif event == "PLAYER_LEAVING_WORLD" then places = {} end
    window = ""
    for name, order in pairs(places) do if window == "" or order > places[window] then window = name end end
    here = window .. ((event == "PLAYER_REGEN_DISABLED" or event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown()) and "+combat" or "")
end
local function where() return InCombatLockdown() and "combat" or window ~= "" and window or nil end
-- The state beside an action. The sum of money in it is never saved: begin and close make it the change during the action.
local function state()
    local open = {}
    for name in pairs(places) do open[#open + 1] = name end
    table.sort(open)
    if lists.listens then return { at = table.concat(open, " "), level = UnitLevel("player"), combat = InCombatLockdown() or nil } end
    local money, free = try(GetMoney), 0
    for bag = 0, 4 do free = free + (tonumber((try(C_Container and C_Container.GetContainerNumFreeSlots, bag))) or 0) end
    local s = { at = table.concat(open, " "), money = money, free = free, level = try(UnitLevel, "player"),
        xp = try(UnitXP, "player"), combat = try(InCombatLockdown), dead = try(UnitIsDeadOrGhost, "player"),
        map = try(C_Map and C_Map.GetBestMapForUnit, "player"), group = try(GetNumGroupMembers), instance = select(2, try(IsInInstance)),
        resting = try(IsResting), mounted = try(IsMounted), swimming = try(IsSwimming), stealth = try(IsStealthed), form = try(GetShapeshiftForm),
        cursor = (try(GetCursorInfo)), taxi = try(UnitOnTaxi, "player"),
        target = try(UnitExists, "target") and (try(UnitIsPlayer, "target") and "player" or try(UnitCanAttack, "player", "target") and "hostile" or "friendly") or nil }
    for k, v in pairs(s) do if v == false then s[k] = nil end end
    return s
end

---------------------------------------------------------------- situations
local needs, wanted = {}, {} -- needs[name of an event or action] = { { situation, need }, ... }
for line in lists.situations:gmatch("[^\n]+") do
    local name, all = line:match("^(%w+)=(.+)$")
    wanted[#wanted + 1] = { name = name, needs = {} }
    wanted[name] = wanted[#wanted]
    for need in all:gmatch("%S+") do
        table.insert(wanted[name].needs, need)
        for one in need:gmatch("[^|]+") do needs[one] = needs[one] or {}; table.insert(needs[one], { name, need }) end
    end
end
local function openNeeds(w, build)
    local open, done = {}, db and db.done[build] and db.done[build][group] and db.done[build][group][w.name] or {}
    for _, need in ipairs(w.needs) do if not done[need] then open[#open + 1] = need end end
    return open
end
-- After a patch a situation is wanted again when its functions came or went, when a repeated read answers with another number of values, or
-- when the list says that Blizzard's code around it changed. Else the older notes stand, marked as older. A change stays open until the
-- situation is noted again, also over several patches.
local function unchanged(w)
    if lists.again[w.name] or db.changed[BUILD][w.name] then return false end
    local builds = {}
    for build in pairs(db.done) do if build ~= BUILD then builds[#builds + 1] = build end end
    table.sort(builds, function(a, b) return buildOf(a) > buildOf(b) end)
    for _, build in ipairs(builds) do
        if #openNeeds(w, build) == 0 then return db.prints[build] ~= nil and db.prints[build][w.name] == prints[w.name] end
        if db.changed[build] and db.changed[build][w.name] then return false end
    end
    return false
end
-- What this character is asked for. Nobody is asked to die where that is for ever.
local function isAsked(name) return ns.groups[group][name] and not (name == "death" and try(C_GameRules and C_GameRules.IsHardcoreActive) == true) end
local function left()
    local out, older = {}, 0
    if not db then return out, older end
    for _, w in ipairs(wanted) do
        local open = openNeeds(w, BUILD)
        if #open > 0 and isAsked(w.name) then
            if unchanged(w) then older = older + 1 else out[#out + 1] = { name = w.name, needs = open, begun = #open < #w.needs } end
        end
    end
    return out, older
end
local reportAt
local function report()
    if not session then return end
    local open, older = left()
    local few, asked = {}, 0
    for _, w in ipairs(wanted) do if isAsked(w.name) then asked = asked + 1 end end
    if older > 0 then say(("%d situations are noted on an older version of the game. No change is seen in them."):format(older)) end
    if #open == 0 then say("Nothing more is wanted from this character on this version of the game. Thank you.") return end
    for i = 1, math.min(3, #open) do few[i] = ns.situationText[open[i].name] end
    say(("%d of %d situations are noted for this character and version. Next, if you like: %s"):format(asked - #open - older, asked, table.concat(few, " ")))
end
local readPlace
-- One need is met. Only called when something about it is in the file.
local function reach(name)
    if not needs[name] or not session or stopped then return end
    for _, n in ipairs(needs[name]) do
        local done = db.done[BUILD][group]
        done[n[1]] = done[n[1]] or {}
        if not done[n[1]][n[2]] then
            done[n[1]][n[2]] = UnitLevel("player")
            reportAt = now() + 20 -- one line after things have calmed down
        end
        if #openNeeds(wanted[n[1]], BUILD) == 0 then db.status[n[1]] = true end
        readPlace(n[1])
    end
end
local function isNeeded(name)
    for _, n in ipairs(needs[name] or {}) do
        for _, need in ipairs(openNeeds(wanted[n[1]], BUILD)) do if need == n[2] then return true end end
    end
    return false
end

---------------------------------------------------------------- calls
local reads, readsAt = {}, {}
for line in lists.reads:gmatch("[^\n]+") do
    local name, at, flag, templates = line:match("^(.-)|(.-)|(.-)|(.*)$")
    local row = { name = name, place = at, flag = flag, templates = {}, looks = {}, tried = {} }
    for t in templates:gmatch("[^;]+") do row.templates[#row.templates + 1] = t end
    reads[#reads + 1] = row
    readsAt[at] = readsAt[at] or {}
    table.insert(readsAt[at], row)
end
-- One answer of a read. own marks a call that the journal made with its own arguments, which are always safe to save.
local function note(row, own, args, result)
    if not session or stopped then return end
    local known = seen.calls[row.name]
    if not known then known = { count = 0 }; seen.calls[row.name] = known end
    if known.count >= ROWS then return end
    notePrivate()
    local a, at = encodeArgs(own and "" or row.flag, args), where()
    local r = result[1] and encodeAll(row.flag, result, 2) or { error = true }
    local counts = own and seen.counts[row.name .. signature(a) .. (at or "")]
    if counts and not counts[r.n or "error"] then db.changed[BUILD][row.place] = true end
    local key = short(signature(a) .. signature(r) .. (at or ""))
    if known[key] then return end
    local e = { key = key, args = a, returns = r, at = at, own = own or nil, level = UnitLevel("player") }
    if not room(e) then return end
    known[key], known.count = true, known.count + 1
    session.calls[row.name] = session.calls[row.name] or {}
    table.insert(session.calls[row.name], e)
    if not at and not own then fresh[#fresh + 1] = function(place)
        local rows, moved = session.calls[row.name], short(signature(a) .. signature(r) .. place)
        if known[moved] then -- noted in this window before
            known.count = known.count - 1
            for i = #rows, 1, -1 do if rows[i] == e then table.remove(rows, i) end end
        else known[moved], e.at, e.key = true, place, moved end
    end end
end
local function again(row, ...)
    local known = seen.calls[row.name]
    if known and known.count >= ROWS then return end
    local bags = row.name:find("^C_Container%.") or row.name:find("^C_Item%.GetItemClass") or row.name:find("^C_Item%.GetItemSubClass")
    local args, id = pack(...), here
    for i = 1, args.n do
        local v = args[i]
        if isSecret(v) then return end
        if not bags and type(v) == "number" and v <= 0 then return end -- index 0 can crash the game (docs/contracts.md, Client crash evidence)
        local kind, spot = type(v), type(v) == "table" and place3(v)
        if spot then id = id .. "," .. signature(spot)
        elseif kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then id = id .. "," .. tostring(v)
        else return end -- a table of another addon can be an output, and a function can do anything
    end
    -- A call that comes again and again with the same answer must not cost time in each frame.
    local tried = (row.tried[id] or 0) + 1
    row.tried[id] = tried
    local reading = row.name -- for the crash report of the game, as in readNext
    if tried <= 4 or tried % 32 == 0 then note(row, false, args, pack(pcall(row.fn, ...))) end
end
local function repeatCall(row, ...)
    if busy or not session or stopped or row.name:find("IsItemInRange") and InCombatLockdown() then return end -- the game blocks that one in combat
    local looks = row.looks[here] or 0
    if looks >= LOOKS then return end
    row.looks[here] = looks + 1
    guarded("repeat", again, row, ...)
end
-- Words for the first item in the bags. ItemLocation is Blizzard's own table for one place. Only an item that the character holds is asked
-- for, so the game has its data and sends no request.
local function firstItem(word)
    for bag = 0, 4 do for slot = 1, tonumber((try(C_Container.GetContainerNumSlots, bag))) or 0 do
        local id = try(C_Container.GetContainerItemID, bag, slot)
        if type(id) == "number" then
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
local queue, queued, asked = {}, {}, {}
local function ask(row, there)
    if lists.listens then return end
    for _, t in ipairs(row.templates) do
        local bound = t:sub(1, 1) == "@"
        if not bound or there then
            local id = row.name .. "|" .. t .. "|" .. here
            if not queued[id] then queued[id] = true; queue[#queue + 1] = { row = row, words = bound and t:sub(2) or t, bound = bound and isWindow[row.place], id = id, here = here } end
        end
    end
end
readPlace = function(at)
    if InCombatLockdown() or asked[at] == here then return end
    asked[at] = here
    for _, row in ipairs(readsAt[at] or {}) do ask(row, true) end
end
local function drop(job) queued[job.id] = nil; asked[job.row.place] = nil end -- so a later visit asks again
local function readNext()
    local job = table.remove(queue, 1)
    local reading = job.row.name .. "(" .. job.words .. ")" -- a crash of the game cannot be caught, but its report shows the texts of this function
    local row, args = job.row, { n = 0 }
    if not row.fn then return end
    if job.bound and not places[row.place] then drop(job) return end
    if job.words ~= "-" then for word in job.words:gmatch("[^,]+") do
        args.n = args.n + 1; args[args.n] = argument(word)
        if args[args.n] == nil then drop(job) return end -- no item or no unit yet
    end end
    note(row, true, args, pack(pcall(row.fn, unpack(args, 1, args.n))))
end

---------------------------------------------------------------- actions and what follows them
local events = {}   -- the listed events with their policy
local episodes = {} -- the open ones, oldest first
local recent = {}   -- the events of this frame
local SALES = { ["C_Container.UseContainerItem"] = true, SellCursorItem = true }
local function put(e, event, args, after, same)
    if #e.row.follow >= EPISODE_EVENTS then e.row.cut = true return end
    table.insert(e.row.follow, { event = event, after = after, frame = frameNo - e.frame, args = args, same = same })
end
-- The hook runs after the call. So before comes from the last look at the state, beforeAge seconds earlier, and the events of the same frame
-- are added with same = true: they came during the call or shortly before it.
local function begin(name, flag, ...)
    local sale = SALES[name] and places.vendor and isNeeded("SELL") -- the same calls also use and equip items, and those must not use up the limit
    if stopped or #episodes >= 8 or not sale and (seen.episodes[name] or 0) >= (isNeeded(name) and 2 or 1) * EPISODES then return end
    notePrivate()
    seen.episodes[name] = (seen.episodes[name] or 0) + 1
    local before = {}
    for k, v in pairs(snap and snap.state or state()) do before[k] = v end
    local money = before.money
    before.money = money and 0
    local e = { money = money, row = { action = name, args = encodeArgs(flag, pack(...)), before = before, beforeAge = snap and math.floor((now() - snap.at) * 1000 + 0.5) / 1000 or nil,
        follow = {}, level = UnitLevel("player") }, start = now(), frame = frameNo }
    for _, other in ipairs(episodes) do -- their results can mix
        other.row.with = other.row.with or {}; e.row.with = e.row.with or {}
        table.insert(other.row.with, name); table.insert(e.row.with, other.row.action)
    end
    episodes[#episodes + 1] = e
    for _, r in ipairs(recent) do if events[r[1]] and not ns.noisy[r[1]] then put(e, r[1], encodeAll(events[r[1]], r, 2), 0, true) end end
end
local function follow(event, args)
    for _, e in ipairs(episodes) do
        local after = now() - e.start
        if after < EPISODE_SECONDS then put(e, event, args, math.floor(after * 1000 + 0.5) / 1000) end
    end
end
local function close(e, why)
    e.row.after, e.row.ended = state(), why
    e.row.after.money = e.money and e.row.after.money and e.row.after.money - e.money
    if not room(e.row) then return end
    table.insert(session.episodes, e.row)
    local results = " " .. (ns.results[e.row.action] or "") .. " "
    for _, f in ipairs(e.row.follow) do if results:find(" " .. f.event .. " ", 1, true) then reach(e.row.action) break end end
    if SALES[e.row.action] then
        for _, f in ipairs(e.row.follow) do if f.event == "PLAYER_MONEY" and e.row.before.at:find("vendor", 1, true) then reach("SELL") break end end
    end
end
local function finish(all)
    local still, done = {}, {}
    for _, e in ipairs(episodes) do table.insert((all or now() - e.start >= EPISODE_SECONDS) and done or still, e) end
    episodes = still
    for _, e in ipairs(done) do close(e, all and "logout" or nil) end
end

---------------------------------------------------------------- events and windows
for line in lists.events:gmatch("[^\n]+") do local name, _, flag = line:match("^(.-)|(.-)|(.*)$"); events[name] = flag end
local combatLog = CombatLogGetCurrentEventInfo or C_CombatLog and C_CombatLog.GetCurrentEventInfo
local function noteRow(name, args, limit)
    local known, e = seen.events[name] or { count = 0 }, session.events[name]
    seen.events[name] = known
    if not e then e = { count = 0, rows = {} }; session.events[name] = e end
    e.count = e.count + 1
    if known.count >= limit then return end
    local key = short(signature(args()))
    if known[key] then return end
    local row = { key = key, args = args(), time = GetTime(), at = where() }
    if not room(row) then return end
    known[key], known.count = true, known.count + 1
    table.insert(e.rows, row)
end
local function noteEvent(event, r)
    if ns.noisy[event] then -- one row for each kind of combat log line, with the values and without the names
        local line = type(combatLog) == "function" and pack(pcall(combatLog)) or {}
        if not line[1] or isSecret(line[3]) or type(line[3]) ~= "string" or not line[3]:find("^[A-Z_]+$") then return end
        noteRow(event .. ":" .. line[3], function() return encodeAll("", line, 2) end, 3)
        return
    end
    local made
    local function args() if not made then notePrivate(); made = encodeAll(events[event], r, 2) end return made end
    noteRow(event, args, EVENT_ROWS)
    if #episodes > 0 then follow(event, args()) end
end
local frames, listed = {}, { UIParent = true }
for name in lists.frames:gmatch("[^\n]+") do frames[#frames + 1] = name; listed[name] = true end
local function noteFrames(from, count)
    if lists.listens then return end
    for i = from, math.min(#frames, from + count - 1) do
        local name = frames[i]
        local f = not seen.frames[name] and rawget(_G, name)
        if type(f) == "table" and type(rawget(f, 0)) == "userdata" and not try(f.IsForbidden, f) and try(f.IsVisible, f) == true then
            local parent = try(f.GetParent, f)
            local parentName = type(parent) == "table" and try(parent.GetName, parent)
            local row = { width = try(f.GetWidth, f), height = try(f.GetHeight, f), type = try(f.GetObjectType, f), points = try(f.GetNumPoints, f), strata = try(f.GetFrameStrata, f),
                level = try(f.GetFrameLevel, f), alpha = try(f.GetAlpha, f), scale = try(f.GetScale, f), mouse = try(f.IsMouseEnabled, f), at = where(),
                parent = type(parentName) == "string" and listed[parentName] and parentName or nil }
            if room(row) then seen.frames[name], session.frames[name] = true, row end
        end
    end
    return from + count <= #frames and from + count or nil
end

---------------------------------------------------------------- start
local function hook()
    local function exists(name, at)
        local sum = prints[at] or 7
        for i = 1, #name do sum = (sum * 33 + name:byte(i)) % 4294967291 end
        prints[at] = sum
    end
    for _, row in ipairs(reads) do
        local fn, owner, key = lookup(row.name)
        row.fn = fn -- the game's own function, from before the hook
        if fn then
            exists(row.name, row.place)
            if row.flag ~= "o" and not lists.listens then pcall(hooksecurefunc, owner, key, function(...) repeatCall(row, ...) end) end
        end
    end
    for line in lists.watch:gmatch("[^\n]+") do
        local name, at, flag = line:match("^(.-)|(.-)|(.*)$")
        local fn, owner, key = lookup(name)
        if fn then
            exists(name, at)
            pcall(hooksecurefunc, owner, key, function(...) if session and not busy then guarded("action", begin, name, flag, ...) end end)
        end
    end
end
local main = CreateFrame("Frame")
local function listen(name) pcall(main.RegisterEvent, main, name) end
for name in pairs(events) do listen(name) end
for name in pairs(WINDOWS) do listen(name) end
for name in pairs(CLOSES) do listen(name) end
for name in pairs(needs) do if name:find("^[A-Z][A-Z0-9_]+$") and name ~= "SELL" and name ~= "READS" then listen(name) end end
for _, name in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do listen(name) end
local early = {} -- events before the saved file is there
local function heard(event, r)
    recent[#recent + 1] = r
    if events[event] then noteEvent(event, r) end
    if not event:find("^UNIT_") or not isSecret(r[2]) and r[2] == "player" then reach(event) end -- what happens to others answers no need
end
main:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and (...) == "CTJournal" then guarded("hook", hook) end
    if event == "PLAYER_LOGIN" then
        guarded("open", open)
        if not session then return end
        guarded("status", function() for _, w in ipairs(wanted) do if #openNeeds(w, BUILD) == 0 then db.status[w.name] = true end end end)
        for _, r in ipairs(early) do guarded("event", heard, r[1], r) end
        early = {}
        for _, row in ipairs(reads) do ask(row) end -- the short safe set, again on each build
        reportAt, frameAt = now() + 10, { now() + 0.5, 1 }
    end
    if not session then
        if not stopped and #early < 200 and events[event] then early[#early + 1] = pack(event, ...) end
        return
    end
    guarded("place", place, event)
    guarded("event", heard, event, pack(event, ...))
    if event == "PLAYER_LOGOUT" then guarded("finish", finish, true); session.ended = true end
end)
main:SetScript("OnUpdate", function()
    if not session then return end
    frameNo = frameNo + 1
    if #recent > 0 then recent = {} end
    if #fresh > 0 then fresh = {} end
    if stopped then return end
    if not snap or now() - snap.at >= 0.5 then guarded("state", function() snap = { at = now(), state = state() } end) end
    if #episodes > 0 then guarded("finish", finish) end
    if frameAt and now() >= frameAt[1] then
        local from = frameAt[2]
        frameAt = nil
        guarded("frames", function() local nextOne = noteFrames(from, 60); if nextOne then frameAt = { 0, nextOne } end end)
    end
    if #queue > 0 and not InCombatLockdown() then -- one call in a frame
        guarded("read", readNext)
        if #queue == 0 then guarded("read", reach, "READS") end
    end
    if reportAt and now() >= reportAt and not InCombatLockdown() then reportAt = nil; guarded("report", report) end
end)

-- For the CheckThat plan (#1134) and for a curious player. Left gives the wanted situations and how many stand on an older version.
CTJournal = {
    Left = left, Report = report, Build = BUILD,
    Session = function() return session end,
    Done = function(situation) return db ~= nil and wanted[situation] ~= nil and #openNeeds(wanted[situation], BUILD) == 0 end,
}
SLASH_CTJOURNAL1 = "/ctj"
SlashCmdList.CTJOURNAL = function()
    for _, w in ipairs((left())) do say((w.begun and "Partly noted: " or "Still wanted: ") .. ns.situationText[w.name]) end
    report()
end
