-- CTProbe v19 gap readers: addons, TOC, events, console, CVars, chat, sound and misc (gaps H, C, M, P and V of tools/ctprobe/gaps.json). See Gaps.lua for the rules every reader follows.
local ns = select(2, ...) or {}
local G = ns.gaps
local pack = ns.pack

-- Helpers ------------------------------------------------------------------------------------------------------------------------------
-- A value of a companion addon or of Lua itself: strings are ours (type names, folder names), so they pass as game text.
local function own(v) if type(v) == "string" then return G.text(v) end return G.keep(v) end
-- A table of a companion addon, copied three levels deep with every value through own().
local function copy(t, depth)
    if type(t) ~= "table" then return own(t) end
    if depth > 3 then return { deep = true } end
    local out, n = {}, 0
    for k, v in pairs(t) do
        n = n + 1
        if n > 80 then out.more = true break end
        if type(k) == "string" or type(k) == "number" then out[k] = copy(v, depth + 1) end
    end
    return out
end
-- One call of fn: { ok = true, n = count, v = { kept returns } } or { ok = false, err = text }. Strings are Lua's own results (own()).
local function try(fn, ...)
    if type(fn) ~= "function" then return { missing = true } end
    local r = pack(pcall(fn, ...))
    if not r[1] then return { ok = false, err = G.text(tostring(r[2])) } end
    local out = {}
    for i = 2, r.n do out[i - 1] = own(r[i]) end
    return { ok = true, n = r.n - 1, v = out }
end
-- The first return of a game call, kept; { isNil = true } for nil, { err = true } when it raises, { missing = true } without the function.
local function first(name, ...)
    local fn = G.resolve(name)
    if type(fn) ~= "function" then return { missing = true } end
    local ok, v = pcall(fn, ...)
    if not ok then return { err = true } end
    if v == nil then return { isNil = true } end
    return own(v)
end
-- Runs each(item) over list, size items a frame, then done().
local function chunks(list, size, each, done)
    local i, batch, pending = 0, G.batch, type(G.pendingBatch) == "function" and G.pendingBatch
    if pending then size = math.min(size, 20) end
    local function step()
        if pending and (G.batch ~= batch or G.pendingBatch ~= pending or InCombatLockdown()) then
            pending(nil)
            return
        end
        local stop = math.min(i + size, #list)
        while i < stop do i = i + 1; each(list[i], i) end
        if i >= #list then done() else C_Timer.After(0, step) end
    end
    step()
end
local function sortedKeys(t, limit)
    local out = {}
    for k in pairs(t) do out[#out + 1] = tostring(k) end
    table.sort(out)
    while limit and #out > limit do out[#out] = nil end
    return out
end
-- Every entry ConsoleGetAllCommands lists: { command, help, category, commandType }.
local function consoleList()
    local fn = rawget(_G, "ConsoleGetAllCommands")
    if type(fn) ~= "function" then return nil end
    local ok, list = pcall(fn)
    if not ok or type(list) ~= "table" then return nil end
    return list
end
local function cvarType()
    local e = rawget(_G, "Enum")
    local t = type(e) == "table" and type(e.ConsoleCommandType) == "table" and e.ConsoleCommandType or nil
    return t and t.Cvar or 0
end

-- H1: [AllowLoadGameType] values. Reads CTProbeGameTypes, which each file of the CTProbeGameType companion sets (Types\*.lua).
-- Calls C_AddOns.IsAddOnLoaded, C_AddOns.DoesAddOnExist.
G.idle("H1", function()
    local t = rawget(_G, "CTProbeGameTypes")
    if type(t) ~= "table" then return G.WAIT end -- the companion is not enabled: the gap stays open (no reading says "not loaded")
    local out = { loaded = type(t) == "table", addonLoaded = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeGameType"), exists = G.ret("C_AddOns.DoesAddOnExist", "CTProbeGameType") }
    if type(t) == "table" then out.types = copy(t, 2) end
    return out
end)

-- H2: the other TOC directives. Reads CTProbeDirectives, set by CTProbeGameType\Directives\*.lua (one file per directive variant) and
-- by Fam\[Family]\fam.lua and Game\[Game]\game.lua (the folder the game chose for each path token). Calls GetLocale.
G.idle("H2", function()
    local t = rawget(_G, "CTProbeDirectives")
    if type(t) ~= "table" then return G.WAIT end
    local out = { loaded = type(t) == "table", locale = first("GetLocale") }
    if type(t) == "table" then out.fields = copy(t, 2) end
    return out
end)

-- H3: a dependency's saved variables at ADDON_LOADED. Reads CTProbeDepA and CTProbeDepB (companions): what CTProbeDepADB held at the
-- file scope and at ADDON_LOADED of each. The counter in CTProbeDepADB rises each session: read again after a /reload.
G.idle("H3", function()
    local a, b = rawget(_G, "CTProbeDepA"), rawget(_G, "CTProbeDepB")
    if type(a) ~= "table" or type(b) ~= "table" then return G.WAIT end
    -- The counter of CTProbeDepADB rises each session and is saved at a /reload: a value of 2 or more means a /reload happened since it was made.
    local counter = type(rawget(_G, "CTProbeDepADB")) == "table" and CTProbeDepADB.counter or nil
    if type(counter) ~= "number" or counter < 2 then return G.WAIT end
    local out = { loaded = true, depALoaded = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeDepA"),
        depBLoaded = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeDepB"), depB = G.ret("C_AddOns.GetAddOnDependencies", "CTProbeDepB") }
    out.a, out.b = copy(a, 1), copy(b, 1)
    out.depADb = own(type(rawget(_G, "CTProbeDepADB")))
    out.depACounterNow = type(rawget(_G, "CTProbeDepADB")) == "table" and G.keep(CTProbeDepADB.counter) or nil
    out.depBDbLast = type(rawget(_G, "CTProbeDepBDB")) == "table" and copy(CTProbeDepBDB.last, 1) or nil
    return out
end)

-- H4: LoadAddOn of the Blizzard load-on-demand addons. A fixed list of UI addons that open nothing by themselves (no Commentator,
-- no debug windows); each is skipped when this client does not have it. Calls C_AddOns.DoesAddOnExist, IsAddOnLoadOnDemand,
-- IsAddOnLoaded, LoadAddOn (C_AddOns or the global) and counts the new globals and frames after each, one addon a frame.
local LOD_ADDONS = { "Blizzard_AchievementUI", "Blizzard_ArenaUI", "Blizzard_AuctionHouseUI", "Blizzard_AuctionUI", "Blizzard_BattlefieldMap",
    "Blizzard_BindingUI", "Blizzard_Calendar", "Blizzard_ChallengesUI", "Blizzard_ClassTalentUI", "Blizzard_Collections", "Blizzard_CombatText",
    "Blizzard_Communities", "Blizzard_CraftUI", "Blizzard_CUFProfiles", "Blizzard_EncounterJournal", "Blizzard_FlightMap", "Blizzard_GMChatUI",
    "Blizzard_GuildBankUI", "Blizzard_InspectUI", "Blizzard_ItemSocketingUI", "Blizzard_ItemUpgradeUI", "Blizzard_MacroUI", "Blizzard_ObjectiveTracker",
    "Blizzard_PetBattleUI", "Blizzard_PlayerChoice", "Blizzard_ProfessionsBook", "Blizzard_Professions", "Blizzard_PVPUI", "Blizzard_RaidUI",
    "Blizzard_TalentUI", "Blizzard_TimeManager", "Blizzard_TokenUI", "Blizzard_TradeSkillUI", "Blizzard_TrainerUI", "Blizzard_WeeklyRewards",
    "Blizzard_DebugTools", "Blizzard_Minimap", "Blizzard_PetStableUI" }
local function loadAddon(name)
    if G.resolve("C_AddOns.LoadAddOn") then return G.retText("C_AddOns.LoadAddOn", name) end
    return G.retText("LoadAddOn", name)
end
G.async("H4", function(finish)
    local seen = {}
    for k in pairs(_G) do seen[k] = true end
    local out = { addons = {}, absent = {} }
    local todo = {}
    out.skipped = {}
    for _, name in ipairs(LOD_ADDONS) do
        local exists = G.resolve("C_AddOns.DoesAddOnExist") and select(2, pcall(C_AddOns.DoesAddOnExist, name))
        if G.client() == "forever" and (name:find("Talent", 1, true) or name:find("Trait", 1, true)) then
            out.skipped[#out.skipped + 1] = name -- the talent and trait UI touches the trait system that crashed Forever
        elseif exists then todo[#todo + 1] = name else out.absent[#out.absent + 1] = name end
    end
    local at = 0
    local function step()
        if InCombatLockdown() then C_Timer.After(1, step) return end -- no load in combat: the game may refuse or taint
        if at == 0 then out.invented = loadAddon("CTProbeNoSuchAddon") end -- the first step, so it too waits for the combat to end
        at = at + 1
        local name = todo[at]
        if not name then finish(out) return end
        local rec = { lod = G.ret("C_AddOns.IsAddOnLoadOnDemand", name), loadedBefore = G.ret("C_AddOns.IsAddOnLoaded", name) }
        rec.load = loadAddon(name)
        rec.loadedAfter = G.ret("C_AddOns.IsAddOnLoaded", name)
        local news, frames, sample = 0, 0, {}
        for k, v in pairs(_G) do
            if not seen[k] then
                seen[k] = true
                news = news + 1
                if type(k) == "string" and #sample < 8 then sample[#sample + 1] = G.text(k) end
                if type(v) == "table" then
                    local okF, isFrame = pcall(function() return type(v.GetObjectType) == "function" end)
                    if okF and isFrame then frames = frames + 1 end
                end
            end
        end
        rec.newGlobals, rec.newFrames, rec.sample = news, frames, sample
        out.addons[name] = rec
        C_Timer.After(0, step)
    end
    step()
end)

-- H5: a load-on-demand addon with saved variables. Loads CTProbeLoD (companion, ## LoadOnDemand: 1, ## SavedVariables: CTProbeLoDDB)
-- with C_AddOns.LoadAddOn (LoadAddOn on a client without it) and reads CTProbeLoD a second later: the saved variable at file scope, at
-- ADDON_LOADED and at VARIABLES_LOADED, with the event order. Written only after a /reload: the counter (loads) must be 2 or more.
local h5Pending
local function readLoD(finish)
    if h5Pending or (not finish and G.has("H5")) then return G.WAIT end
    local exists = first("C_AddOns.DoesAddOnExist", "CTProbeLoD") == true
    if not exists and type(rawget(_G, "CTProbeLoD")) ~= "table" then return G.WAIT end
    local out = { loadedBefore = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeLoD"), lod = G.ret("C_AddOns.IsAddOnLoadOnDemand", "CTProbeLoD"),
        globalBefore = own(type(rawget(_G, "CTProbeLoD"))) }
    if type(rawget(_G, "CTProbeLoD")) ~= "table" then out.load = loadAddon("CTProbeLoD") end
    if finish and not (out.load and out.load.v and out.load.v[1] == true) then
        return G.WAIT, out.load and out.load.v and out.load.v[2]
    end
    h5Pending = true
    -- Written a second later, and only when the counter says a /reload came between two loads (loads of 2 or more): until then the gap stays open.
    C_Timer.After(1, function()
        h5Pending = nil
        local db = rawget(_G, "CTProbeLoDDB")
        local loads = type(db) == "table" and db.loads or nil
        local record = rawget(_G, "CTProbeLoD")
        if type(record) ~= "table" or type(loads) ~= "number" then
            if finish then finish(nil, false) end
            return
        end
        if loads < 2 then
            if finish then finish(nil, true) end
            return
        end
        out.loaded = true
        out.loadedAfter = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeLoD")
        out.record = copy(record, 1)
        out.dbNow = own(type(db))
        out.counterNow = G.keep(loads)
        G.refresh()
        if finish then finish(out) else G.put("H5", out) end
    end)
    return G.WAIT
end
G.idle("H5", readLoD)

-- H6: the RegisterEvent error text for an unknown event. Calls RegisterEvent and IsEventRegistered on a frame of our own, for an
-- unknown name, a known one, a lower-case one, an empty string and nil.
G.idle("H6", function()
    local f = CreateFrame("Frame")
    local reg = f.RegisterEvent
    local out = { unknown = G.errText(reg, f, "NOT_AN_EVENT"), known = G.errText(reg, f, "PLAYER_LOGIN"), lowerCase = G.errText(reg, f, "player_login"),
        empty = G.errText(reg, f, ""), nilName = G.errText(reg, f, nil), number = G.errText(reg, f, 5) }
    out.unknownRegistered = try(f.IsEventRegistered, f, "NOT_AN_EVENT")
    out.lowerRegistered = try(f.IsEventRegistered, f, "player_login")
    out.unregisterUnknown = G.errText(f.UnregisterEvent, f, "NOT_AN_EVENT")
    out.unitEventUnknown = G.errText(f.RegisterUnitEvent, f, "NOT_AN_EVENT", "player")
    pcall(f.UnregisterAllEvents, f)
    return out
end)

-- H7: TOC and XML quirks. Reads CTProbeQuirks, which each file of the CTProbeQuirks companion adds to when it runs (a TOC line whose file
-- is missing, mixed-case XML tags, an XML file in a folder that names a script by a path from the addon root).
G.idle("H7", function()
    local q = rawget(_G, "CTProbeQuirks")
    if type(q) ~= "table" then return G.WAIT end
    local out = { loaded = type(q) == "table", addonLoaded = G.ret("C_AddOns.IsAddOnLoaded", "CTProbeQuirks") }
    if type(q) == "table" then out.fields = copy(q, 2) end
    return out
end)

function G.companions()
    local say = ns.say
    if InCombatLockdown() then say("companions: leave combat and repeat the command") return end
    if h5Pending then say("companions: LoD reading in progress") return end

    local db = G.db()
    local function saved(id)
        local v = db[id] and db[id].v
        return type(v) == "table" and next(v) ~= nil and not v.err and not v.missing
    end
    local missing = {}
    local function need(name, present)
        if not present then missing[#missing + 1] = name end
    end
    need("CTProbeGameType", (saved("H1") or type(rawget(_G, "CTProbeGameTypes")) == "table")
        and (saved("H2") or type(rawget(_G, "CTProbeDirectives")) == "table"))
    if not saved("H3") then
        need("CTProbeDepA", type(rawget(_G, "CTProbeDepA")) == "table")
        need("CTProbeDepB", type(rawget(_G, "CTProbeDepB")) == "table")
    end
    need("CTProbeQuirks", saved("H7") or type(rawget(_G, "CTProbeQuirks")) == "table")
    need("CTProbeLoD", saved("H5") or (first("C_AddOns.DoesAddOnExist", "CTProbeLoD") == true
        and first("C_AddOns.IsAddOnLoadOnDemand", "CTProbeLoD") == true))
    if #missing > 0 then
        say("companions: enable or install " .. table.concat(missing, " ") .. ", then reload and repeat the command")
        return
    end

    local waiting = {}
    G.refresh()
    for _, id in ipairs({ "H1", "H2", "H3", "H7" }) do
        if not saved(id) then
            local ok, value = pcall(G.readers[id].fn)
            if ok and value == G.WAIT and id == "H3" then
                waiting[#waiting + 1] = id
            elseif ok and type(value) == "table" and value ~= G.WAIT and next(value) ~= nil then
                G.put(id, value)
            else
                missing[#missing + 1] = id
            end
        end
    end

    local function report()
        if #missing > 0 then say("companions: missing " .. table.concat(missing, " ")) end
        if #waiting > 0 then say("companions: waiting for reload: " .. table.concat(waiting, " ") .. ". Repeat the command after reload")
        elseif #missing == 0 then say("companions: readings saved in memory. /reload to save")
        else say("companions: /reload to save available readings") end
    end
    if saved("H5") then report() return end
    if type(rawget(_G, "CTProbeLoD")) == "table" or first("C_AddOns.IsAddOnLoaded", "CTProbeLoD") == true then
        waiting[#waiting + 1] = "H5"
        report()
        return
    end

    local batch, key, build = {}, G.charKey(), G.build()
    G.batch = batch
    local ok, _, reason = pcall(G.readers.H5.fn, function(value, reload)
        if G.batch ~= batch then return end
        G.batch = nil
        if key ~= G.charKey() or build ~= G.build() then say("companions: build or character changed. Scan stopped") return end
        if value then G.put("H5", value)
        elseif reload then waiting[#waiting + 1] = "H5"
        else missing[#missing + 1] = "H5" end
        report()
    end)
    if not ok or not h5Pending then
        G.batch = nil
        if ok and reason == "DISABLED" then
            say("companions: enable CTProbeLoD for this character, then /reload and repeat /ctp gaps companions")
        else
            say("companions: CTProbeLoD did not load. Check that it is enabled for this character. /reload to save other readings")
        end
    end
end

-- H9: GetAddOnInfo and GetAddOnEnableState answers. Calls them for CTProbe, a name in other case, a Blizzard load-on-demand addon and a
-- name that does not exist; never EnableAddOn or DisableAddOn. GetAddOnEnableState is tried in both argument orders (name first,
-- and the older character first).
G.idle("H9", function()
    local out = { info = {}, enable = {}, exists = {}, deps = {} }
    for _, name in ipairs({ "CTProbe", "ctprobe", "Blizzard_Calendar", "Blizzard_Console", "CTProbeNoSuchAddon" }) do
        out.info[name] = G.retText("C_AddOns.GetAddOnInfo", name)
        out.exists[name] = G.ret("C_AddOns.DoesAddOnExist", name)
        out.enable[name] = { nameOnly = G.ret("C_AddOns.GetAddOnEnableState", name), nameNil = G.ret("C_AddOns.GetAddOnEnableState", name, nil),
            nilName = G.ret("C_AddOns.GetAddOnEnableState", nil, name) }
        out.deps[name] = G.retText("C_AddOns.GetAddOnDependencies", name)
    end
    out.index = G.ret("C_AddOns.GetAddOnInfo", 0)
    return out
end)

-- H10: the error handler before any addon sets one, and seterrorhandler. Reads CTEarlyDB (the !CTEarly probe records
-- type(geterrorhandler()) at file scope), then calls geterrorhandler, seterrorhandler with a handler of our own and error inside pcall
-- and xpcall, and puts the handler back.
G.idle("H10", function()
    local early = rawget(_G, "CTEarlyDB")
    local runs = type(early) == "table" and type(early.runs) == "table" and early.runs or {}
    local run = runs[#runs]
    -- !CTEarly retains ten runs across client updates. Never label an old startup with this build.
    if type(run) ~= "table" or type(run.build) ~= "string" or run.build ~= table.concat({ GetBuildInfo() }, " ")
        or type(run.fileScope) ~= "table" or type(run.fileScope.errorHandler) ~= "table"
        or not next(run.fileScope.errorHandler) then return G.WAIT end
    local out = { earlyLoaded = true, early = copy(run.fileScope.errorHandler, 1) }
    local get, set = rawget(_G, "geterrorhandler"), rawget(_G, "seterrorhandler")
    out.get, out.set = own(type(get)), own(type(set))
    if type(get) ~= "function" or type(set) ~= "function" then return out end
    local okOld, old = pcall(get)
    if not okOld or type(old) ~= "function" then return G.WAIT end
    out.now = { ok = okOld, handler = own(type(old)) }
    local called = 0
    local mine = function(m) called = called + 1; return m end
    out.set1 = try(set, mine)
    local okNew, now = pcall(get)
    out.sameAfterSet = okNew and now == mine
    local okE, e = pcall(error, "ctprobe test")
    out.pcallError = { ok = okE, text = own(e), handlerCalled = called }
    local okX, ex = xpcall(function() error("ctprobe test") end, mine)
    out.xpcallError = { ok = okX, text = own(ex), handlerCalled = called }
    out.nonFunction = try(set, 5)
    out.afterNonFunction = own(type(select(2, pcall(get))))
    out.restore = try(set, old)
    out.restored = select(2, pcall(get)) == old
    return out
end)

-- C1: ConsoleGetAllCommands help text and category for every command. Calls ConsoleGetAllCommands once and keeps the field names,
-- counts by type and category, the first 60 non-CVar commands and 5 CVar samples, and every row packed as a string (v21, #418/#468).
G.idle("C1", function()
    local list = consoleList()
    if not list then return { missing = true } end
    local cv = cvarType()
    local packRow = ns.packRow
    local out = { n = #list, types = {}, categories = {}, others = {}, cvarSample = {}, rows = {} }
    local first = list[1]
    out.fields = type(first) == "table" and sortedKeys(first) or nil
    for _, e in ipairs(list) do
        if type(e) == "table" then
            local t, c = tostring(e.commandType), tostring(e.category)
            out.types[t] = (out.types[t] or 0) + 1
            out.categories[c] = (out.categories[c] or 0) + 1
            local row = { command = own(e.command), category = own(e.category), commandType = own(e.commandType), help = type(e.help) == "string" and G.text(e.help) or own(e.help) }
            out.rows[#out.rows + 1] = packRow and packRow(row) or row
            if e.commandType ~= cv then
                if #out.others < 60 then out.others[#out.others + 1] = row end
            elseif #out.cvarSample < 5 then out.cvarSample[#out.cvarSample + 1] = row end
        end
    end
    out.cvarType = own(cv)
    return out
end)

-- C2: the macro icon picker lists. Calls GetMacroIcons, GetMacroItemIcons, GetLooseMacroIcons and GetLooseMacroItemIcons with a
-- table of our own: what they return, how many entries they fill, the first 12 and last 4 entries, and every full list packed into
-- chunk strings of G.C2_CHUNK entries (v21, #418/#468).
G.C2_CHUNK = 200
G.idle("C2", function()
    local out = {}
    local packRow = ns.packRow
    local step = G.C2_CHUNK or 200
    for _, name in ipairs({ "GetMacroIcons", "GetMacroItemIcons", "GetLooseMacroIcons", "GetLooseMacroItemIcons" }) do
        local fn = rawget(_G, name)
        if type(fn) ~= "function" then out[name] = { missing = true }
        else
            local t = {}
            local r = pack(pcall(fn, t))
            if not r[1] then out[name] = { err = G.text(tostring(r[2])) }
            else
                local src = type(r[2]) == "table" and r[2] or t
                local rec = { returnType = own(type(r[2])), filled = #t, returned = type(r[2]) == "table" and #r[2] or nil, first = {}, last = {}, chunks = {} }
                for i = 1, math.min(12, #src) do rec.first[i] = own(src[i]) end
                for i = math.max(13, #src - 3), #src do rec.last[#rec.last + 1] = own(src[i]) end
                for start = 1, #src, step do
                    local chunk = {}
                    for i = start, math.min(start + step - 1, #src) do chunk[#chunk + 1] = own(src[i]) end
                    rec.chunks[#rec.chunks + 1] = packRow and packRow(chunk) or chunk
                end
                out[name] = rec
            end
        end
    end
    out.numIcons = first("GetNumMacroIcons")
    return out
end)

-- C3: C_CVar.GetCVarInfo flags for every CVar ConsoleGetAllCommands lists. Keeps only the default and the five flags (account,
-- character, locked, secure, read-only) as "01000", never the value (the first return is not stored). A hundred a frame.
G.async("C3", function(finish)
    local list = consoleList()
    if not list then finish({ missing = true }) return end
    local cv, names = cvarType(), {}
    for _, e in ipairs(list) do if type(e) == "table" and e.commandType == cv and type(e.command) == "string" then names[#names + 1] = e.command end end
    local out = { n = #names, flags = {}, rows = {}, errors = 0, returns = {}, defaultDiffers = 0 }
    local info, getDefault = G.resolve("C_CVar.GetCVarInfo"), G.resolve("C_CVar.GetCVarDefault")
    if type(info) ~= "function" then finish({ missing = true, n = #names }) return end
    chunks(names, 100, function(name)
        local r = pack(pcall(info, name))
        if not r[1] then out.errors = out.errors + 1 return end
        local bits = {}
        for i = 4, 8 do bits[#bits + 1] = r[i] == true and "1" or (r[i] == false and "0" or "n") end
        local f = table.concat(bits)
        out.flags[f] = (out.flags[f] or 0) + 1
        out.returns[tostring(r.n - 1)] = (out.returns[tostring(r.n - 1)] or 0) + 1
        local d = r[3]
        local text = type(d) == "string" and #d <= 24 and G.text(d) or own(type(d))
        out.rows[name] = { f, text }
        if type(getDefault) == "function" then
            local ok, d2 = pcall(getDefault, name)
            if ok and d2 ~= d then out.defaultDiffers = out.defaultDiffers + 1 end
        end
    end, function() finish(out) end)
end)

-- C4: CVar bitfields. Calls GetCVarBitfield for closedInfoFrames (a bitfield CVar) and for a CVar that is not one; the CVar's own value
-- is only measured by its length.
G.idle("C4", function()
    local out = { closedInfoFrames = {}, notBitfield = {}, unknown = G.ret("C_CVar.GetCVarBitfield", "ctprobeNoSuchCVar", 1) }
    for _, i in ipairs({ 1, 2, 3, 32, 33, 0 }) do
        out.closedInfoFrames[tostring(i)] = G.ret("C_CVar.GetCVarBitfield", "closedInfoFrames", i)
        out.notBitfield[tostring(i)] = G.ret("C_CVar.GetCVarBitfield", "gxVSync", i)
    end
    local v = G.resolve("C_CVar.GetCVar") and select(2, pcall(C_CVar.GetCVar, "closedInfoFrames"))
    out.valueType = own(type(v))
    out.valueLength = type(v) == "string" and #v or nil
    return out
end)

-- C5: default key bindings and modified clicks. Calls GetNumBindings, GetBinding(i) for every row (a hundred a frame), GetBindingByKey for
-- a few clicks and GetModifiedClick for the modified-click actions. Meant for a fresh character; the report knows from the level.
local CLICK_KEYS = { "BUTTON1", "BUTTON2", "SHIFT-BUTTON1", "CTRL-BUTTON1", "ALT-BUTTON1", "SHIFT-BUTTON2", "CTRL-BUTTON2", "ALT-BUTTON2", "BUTTON3",
    "BUTTON4", "BUTTON5", "MOUSEWHEELUP", "MOUSEWHEELDOWN", "SHIFT-MOUSEWHEELUP", "F1", "ESCAPE", "SPACE", "W", "SHIFT-W" }
local MODIFIED = { "SELFCAST", "FOCUSCAST", "AUTOLOOTTOGGLE", "STICKYCAMERA", "SPLITSTACK", "PICKUPACTION", "COMPAREITEMS", "OPENALLBAGS", "QUESTWATCHTOGGLE",
    "TOKENWATCHTOGGLE", "SOCKETITEM", "EXPANDITEM", "DRESSUP", "CHATLINK", "SHOWITEMFLASH", "NOSUCHACTION" }
G.async("C5", function(finish)
    local out = { numBindings = G.ret("GetNumBindings"), currentSet = G.ret("GetCurrentBindingSet"), clicks = {}, modified = {}, rows = {} }
    for _, k in ipairs(CLICK_KEYS) do out.clicks[k] = G.retText("GetBindingByKey", k) end
    for _, a in ipairs(MODIFIED) do out.modified[a] = G.retText("GetModifiedClick", a) end
    local n = out.numBindings.v and tonumber(out.numBindings.v[1]) or 0
    local idx = {}
    for i = 1, math.min(n, 1000) do idx[i] = i end
    local get = rawget(_G, "GetBinding")
    if type(get) ~= "function" then out.getBinding = { missing = true }; finish(out) return end
    chunks(idx, 100, function(i)
        local r = pack(pcall(get, i))
        if not r[1] then out.rows[i] = { err = true } return end
        local row = {}
        for j = 2, r.n do row[j - 1] = own(r[j]) end
        out.rows[i] = row
    end, function() finish(out) end)
end)

-- C6: GetBindingText for modifier forms and mouse buttons. Calls GetBindingText(key), with the "KEY_" prefix and with the abbreviation flag.
local TEXT_KEYS = { "F1", "SHIFT-F1", "CTRL-F1", "ALT-F1", "ALT-CTRL-F1", "ALT-CTRL-SHIFT-F1", "CTRL-SHIFT-F1", "ALT-SHIFT-F1", "BUTTON1", "BUTTON2", "BUTTON3",
    "BUTTON4", "BUTTON5", "SHIFT-BUTTON1", "ALT-CTRL-SHIFT-BUTTON4", "MOUSEWHEELUP", "MOUSEWHEELDOWN", "NUMPAD5", "SPACE", "ESCAPE", "SHIFT-1", "ENTER",
    "LSHIFT", "RCTRL", "ALT-", "-", "SHIFT--", "NOSUCHKEY", "" }
G.idle("C6", function()
    local out = {}
    for _, k in ipairs(TEXT_KEYS) do
        out[k == "" and "(empty)" or k] = { plain = G.retText("GetBindingText", k), prefix = G.retText("GetBindingText", k, "KEY_"), abbreviated = G.retText("GetBindingText", k, "KEY_", true) }
    end
    return out
end)

-- C7: the text ChatFrame1 adds for a chat line. Hooks ChatFrame1.AddMessage once (setup) and, after each CHAT_MSG_ event, reads the first
-- line added since. Only the STRUCTURE is saved: every run of letters becomes "a", every run of digits "9", every non-ASCII run "u",
-- hyperlink labels keep their brackets, and the link types and colour codes are listed. No name, channel name or message text is kept.
-- Either listener can run first. Consume each event and line once, including
-- repeated kinds already saved. Never pair across frames or report raw text.
local chat
local function chatShape(text)
    local colors, links = {}, {}
    local s = text:gsub("|c(%x%x%x%x%x%x%x%x)", function(c) colors[#colors + 1] = c; return "\1" end)
    s = s:gsub("|r", "\2")
    s = s:gsub("|H([^:|]*)[^|]*|h(.-)|h", function(t, label)
        links[#links + 1] = t
        return "\3" .. label:gsub("[%a%d_]+", "a") .. "\4"
    end)
    s = s:gsub("|T[^|]*|t", "\5"):gsub("{rt%d}", "\6"):gsub("|n", "\7")
    s = s:gsub("[\128-\255]+", "u"):gsub("%a[%a_]*", "a"):gsub("%d+", "9")
    s = s:gsub("\1", "<c>"):gsub("\2", "<r>"):gsub("\3", "<link>"):gsub("\4", "</link>"):gsub("\5", "<tex>"):gsub("\6", "<icon>"):gsub("\7", "<nl>")
    local uniq, seen = {}, {}
    for _, c in ipairs(colors) do if not seen[c] then seen[c] = true; uniq[#uniq + 1] = c end end
    while #uniq > 8 do uniq[#uniq] = nil end
    while #links > 8 do links[#links] = nil end
    return { shape = s:sub(1, 240), length = #text, colors = uniq, linkTypes = links, colorCodes = #colors }
end
G.chatShape = chatShape
local function chatRecord(variant, text)
    if G.has("C7", variant) then return end
    local rec = chatShape(text)
    rec.timestampCvar = first("C_CVar.GetCVar", "showTimestamps")
    rec.timestampFormat = type(rawget(_G, "CHAT_TIMESTAMP_FORMAT")) == "string" and G.text(CHAT_TIMESTAMP_FORMAT) or own(type(rawget(_G, "CHAT_TIMESTAMP_FORMAT")))
    G.sceneRead("C7", variant, rec)
    if G.watching and G.sceneEnabled("C7") then
        ns.say("C7: saved " .. variant .. " in memory.")
        G.chatProgress()
    end
end
-- A filtered event and unrelated output can share a frame. For focused
-- public chat, match the body in memory and discard non-unique matches.
function G.chatMiss(watch, kind, reason)
    if watch[kind] or G.has("C7", kind) then return end
    watch[kind] = true
    ns.say("C7: " .. kind .. " event " .. reason .. ".")
end
local function chatNewFrame()
    local watch = G.watching
    if chat and chat.watch == watch then return end
    local frame = { watch = watch, events = {}, lines = {} }
    chat = frame
    C_Timer.After(0, function()
        if chat ~= frame then return end
        chat = nil
        if not watch or watch ~= G.watching or not G.sceneEnabled("C7") then return end
        local events, lines = frame.events, frame.lines
        for _, event in ipairs(events) do
            for _, line in ipairs(lines) do
                if (not event.id or not line.id or event.id == line.id) and line.text:find(event.body, 1, true) then
                    event.matches = event.matches + 1
                    line.matches = line.matches + 1
                    event.line = line
                end
            end
        end
        for _, event in ipairs(events) do
            local kind = event.kind
            if not frame.overflow and event.matches == 1 and event.line.matches == 1 then
                chatRecord(kind, event.line.text)
            elseif frame.overflow then
                G.chatMiss(watch, kind, "exceeded the per-frame limit")
            elseif event.matches > 0 then
                G.chatMiss(watch, kind, "had multiple possible matches")
            elseif frame.unreadable then
                G.chatMiss(watch, kind, "had no match and a line was unreadable")
            elseif #lines == 0 then
                G.chatMiss(watch, kind, "had no line in the first chat window")
            else
                G.chatMiss(watch, kind, "did not match the first chat window")
            end
        end
    end)
end
local function private(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end
G.scene("C7", {
    events = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_RAID", "CHAT_MSG_CHANNEL", "CHAT_MSG_WHISPER",
        "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_EMOTE", "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT" },
    setup = function()
        local cf = rawget(_G, "ChatFrame1")
        if type(cf) ~= "table" or type(cf.AddMessage) ~= "function" then return false end
        hooksecurefunc(cf, "AddMessage", function(_, text, _, _, _, id)
            if not G.sceneEnabled("C7") then return end
            if private(text) or (G.watching and private(id)) then
                if G.watching then chatNewFrame(); chat.unreadable = true end
                return
            end
            if type(text) ~= "string" then return end
            if text:find("|cff66ccffCTProbe|r ", 1, true) then return end
            chatNewFrame()
            if G.watching then
                if #chat.lines >= 5 then chat.overflow = true
                else
                    chat.lines[#chat.lines + 1] = { text = text, id = id, matches = 0 }
                end
                return
            end
            local variant = table.remove(chat.events, 1)
            if variant then chatRecord(variant, text)
            elseif #chat.lines < 5 then chat.lines[#chat.lines + 1] = text end
        end)
    end,
    read = function(event, body)
        local variant = event:gsub("^CHAT_MSG_", "")
        chatNewFrame()
        if G.watching then
            if private(body) or type(body) ~= "string" or body == "" then
                G.chatMiss(G.watching, variant, "text unavailable")
            elseif #chat.events >= 5 then
                chat.overflow = true
                G.chatMiss(G.watching, variant, "exceeded the per-frame limit")
            else
                local info = variant ~= "CHANNEL" and ChatTypeInfo and ChatTypeInfo[variant]
                chat.events[#chat.events + 1] = { kind = variant, body = body, id = info and info.id, matches = 0 }
            end
            return
        end
        local added = table.remove(chat.lines, 1)
        if added then chatRecord(variant, added)
        elseif #chat.events < 5 then chat.events[#chat.events + 1] = variant end
        return nil
    end,
})

-- C8: PlaySoundFile and PlaySound returns. Plays CheckThat's own tick tone (SFX channel), a path that does not exist, a file id, a
-- SOUNDKIT id and an invalid id, and records willPlay and the handle (numbers masked to their type: the handle changes). Audibility is X.
local function played(name, ...)
    local r = G.ret(name, ...)
    if r.v then
        local first = r.v[1]
        if type(first) ~= "boolean" then first = type(first) end
        r.v = { own(first), own(type(r.v[2])) }
    end
    return r
end
G.async("C8", function(finish)
    local soundkit = rawget(_G, "SOUNDKIT")
    local checkbox = type(soundkit) == "table" and soundkit.IG_MAINMENU_OPTION_CHECKBOX_ON or 856
    local out = { file = played("PlaySoundFile", "Interface\\AddOns\\CheckThat\\Media\\Sounds\\tick.ogg", "SFX"),
        missingFile = played("PlaySoundFile", "Interface\\AddOns\\CheckThat\\Media\\Sounds\\nosuch.ogg", "SFX"),
        fileId = played("PlaySoundFile", 567482, "SFX"), kit = played("PlaySound", checkbox, "SFX"), kitNoChannel = played("PlaySound", checkbox),
        invalid = played("PlaySound", 99999999, "SFX"), zero = played("PlaySound", 0, "SFX"), stringId = played("PlaySound", "x", "SFX") }
    -- The original pair changed channel and repeated the same kit in one frame.
    -- Space the two same-channel pairs apart and record actual elapsed game time.
    local started = GetTime()
    out.controls = {}
    local function pair(key, previous, ...)
        local now = GetTime()
        if InCombatLockdown() or now - started >= G.ASYNC_TIMEOUT then
            out.controls.interrupted = true
            finish(out)
            return
        end
        local first = played("PlaySound", checkbox, ...)
        out.controls[key] = { elapsed = now - previous, first = first, repeatCall = played("PlaySound", checkbox, ...) }
        if key == "default" then
            C_Timer.After(2, function() pair("sfx", now, "SFX") end)
        else
            finish(out)
        end
    end
    C_Timer.After(2, function() pair("default", started) end)
end)
-- P7: the same PlaySoundFile for CheckThat's tick tone on each channel; audibility is X.
-- The tick plays once (Master); every other channel is read with a path that does not exist, which makes no sound.
G.idle("P7", function()
    local path = "Interface\\AddOns\\CheckThat\\Media\\Sounds\\tick.ogg"
    local silent = "Interface\\AddOns\\CheckThat\\Media\\Sounds\\nosuch.ogg"
    local out = { tick = { channel = "Master", ret = played("PlaySoundFile", path, "Master") }, missingFile = {} }
    for _, ch in ipairs({ "Master", "SFX", "Music", "Ambience", "Dialog", "none" }) do
        out.missingFile[ch] = ch == "none" and played("PlaySoundFile", silent) or played("PlaySoundFile", silent, ch)
    end
    out.lowerCaseChannel = played("PlaySoundFile", silent, "sfx")
    return out
end)

-- M1: the game clock. Calls GetGameTime, GetServerTime, C_DateAndTime.GetServerTimeLocal and GetCurrentCalendarTime and compares them
-- with Lua's own time() and date(). Saves only the differences (minutes of the day, seconds) and the field names of the calendar table.
G.idle("M1", function()
    local out = {}
    local gh, gm = GetGameTime()
    local lt = date("*t")
    local localMinutes = lt.hour * 60 + lt.min
    local function wrap(m) m = m % 1440; if m > 720 then m = m - 1440 end return m end
    out.gameHourType, out.gameMinuteType = own(type(gh)), own(type(gm))
    if type(gh) == "number" and type(gm) == "number" then out.gameMinusLocalMinutes = wrap(gh * 60 + gm - localMinutes) end
    local st = G.resolve("GetServerTime") and select(2, pcall(GetServerTime))
    out.serverMinusTimeSeconds = type(st) == "number" and st - time() or nil
    local sl = G.resolve("C_DateAndTime.GetServerTimeLocal") and select(2, pcall(C_DateAndTime.GetServerTimeLocal))
    out.serverLocalMinusTimeSeconds = type(sl) == "number" and sl - time() or nil
    local cal = G.resolve("C_DateAndTime.GetCurrentCalendarTime") and select(2, pcall(C_DateAndTime.GetCurrentCalendarTime))
    if type(cal) == "table" then
        out.calendarFields = sortedKeys(cal)
        if type(cal.hour) == "number" and type(cal.minute) == "number" and type(gh) == "number" then out.calendarMinusGameMinutes = wrap(cal.hour * 60 + cal.minute - (gh * 60 + gm)) end
        out.calendarWeekdayRange = type(cal.weekday) == "number" and cal.weekday or nil
    end
    out.localGameTime = G.ret("GetLocalGameTime")
    out.getTimeType = own(type(GetTime()))
    return out
end)

-- M3 (Forever): C_Map.CanSetUserWaypointOnMap for every map id 1 to 2500, counted by map type (C_Map.GetMapInfo mapType). Keeps counts and
-- the ids that answer true; 200 maps a frame.
G.async("M3", function(finish)
    local can, info = G.resolve("C_Map.CanSetUserWaypointOnMap"), G.resolve("C_Map.GetMapInfo")
    if type(can) ~= "function" then finish({ missing = true }) return end
    local ids = {}
    for i = 1, 2500 do ids[i] = i end
    local out = { byType = {}, yesIds = {}, returnTypes = {}, invalid = G.ret("C_Map.CanSetUserWaypointOnMap", 0), nilArg = G.ret("C_Map.CanSetUserWaypointOnMap", nil) }
    chunks(ids, 200, function(id)
        local ok, v = pcall(can, id)
        if not ok then out.errors = (out.errors or 0) + 1 return end
        local rt = type(v)
        out.returnTypes[rt] = (out.returnTypes[rt] or 0) + 1
        local mt = "unknown"
        if type(info) == "function" then
            local okI, mi = pcall(info, id)
            if okI and type(mi) == "table" and mi.mapType ~= nil then mt = tostring(mi.mapType) elseif okI and mi == nil then mt = "noMap" end
        end
        local rec = out.byType[mt] or { yes = 0, no = 0 }
        out.byType[mt] = rec
        if v then rec.yes = rec.yes + 1; if #out.yesIds < 400 then out.yesIds[#out.yesIds + 1] = id end else rec.no = rec.no + 1 end
    end, function() finish(out) end)
end)

-- M4 (Forever): every Enum.GameRule: C_GameRules.IsGameRuleActive and GetGameRuleAsFloat for each value, 60 a frame.
G.async("M4", function(finish)
    local enum = rawget(_G, "Enum")
    local rules = type(enum) == "table" and enum.GameRule
    local active, asFloat = G.resolve("C_GameRules.IsGameRuleActive"), G.resolve("C_GameRules.GetGameRuleAsFloat")
    if type(rules) ~= "table" or type(active) ~= "function" then finish({ missing = true, enum = own(type(rules)) }) return end
    local list = {}
    for name, value in pairs(rules) do if type(name) == "string" and type(value) == "number" then list[#list + 1] = { name, value } end end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    local out = { preservesFalse = true, n = #list, rules = {}, invalid = { active = G.ret("C_GameRules.IsGameRuleActive", 0), float = G.ret("C_GameRules.GetGameRuleAsFloat", 0) } }
    local flags, numbers = {}, {}
    local function read(fn, id, values)
        local r = pack(pcall(fn, id))
        local value
        if not r[1] then value = { err = true }
        elseif type(r[2]) == "nil" then value = { isNil = true }
        else value = own(r[2]) end
        -- Keep the first result for M4, but exclude ambiguous arity or conflicting enum aliases from values.
        if r.n ~= 2 or (values[id] ~= nil and values[id] ~= value) then values[id] = {}
        else values[id] = value end
        return value
    end
    chunks(list, 60, function(item)
        local rec = { active = read(active, item[2], flags) }
        if type(asFloat) == "function" then rec.float = read(asFloat, item[2], numbers) end
        out.rules[item[1]] = rec
    end, function()
        if ns.saveRuleValues then ns.saveRuleValues(flags, numbers) end
        finish(out)
    end)
end)

-- M5: Lua 5.1 against LuaJIT. Compiles and runs fixed snippets with loadstring inside pcall (goto, 64-bit literals, hex and \z escapes,
-- integer division, bit operators) and reads bit, ffi, jit, _VERSION and number formatting.
local LUA_SNIPPETS = { gotoStatement = "goto x ::x::", ll = "return 0x10LL", ull = "return 1ULL", hexEscape = 'return "\\x41"', zEscape = 'return "a\\z\n b"',
    unicodeEscape = 'return "\\u{41}"', decimalEscape = 'return "\\65"', intDiv = "return 7 // 2", shift = "return 1 << 2", bitAnd = "return 3 & 1",
    binary = "return 0b11", exponentHex = "return 0x1p4", underscore = "return 1_000", longString = "return [==[a]==]", ifNilAnd = "return nil and 1", varargLen = "return select('#', ...)",
    tostringBig = "return tostring(2^53)", tostringBigger = "return tostring(2^63)", tostringInt = "return tostring(1e15)", tostringSmall = "return tostring(0.1)",
    tostringNegZero = "return tostring(-0)", tostringNan = "return tostring(0/0)", tostringInf = "return tostring(1/0)", fmtD31 = "return string.format('%d', 2^31)",
    fmtD53 = "return string.format('%d', 2^53)", fmtD63 = "return string.format('%d', 2^63)", fmtDFrac = "return string.format('%d', 1.5)", fmtG = "return string.format('%.14g', 2^53)",
    fmtX = "return string.format('%x', 255)", fmtQ = "return string.format('%q', 'a\\nb')", fmtC = "return string.format('%c', 65)", fmtI = "return string.format('%i', 5)",
    equalIntFloat = "return 1 == 1.0", lenHole = "return #{1, nil, 3}", lenHoleTail = "return #{1, 2, nil}", tonumberHex = "return tonumber('0x10')", tonumberBase = "return tonumber('z', 36)",
    tonumberSpace = "return tonumber(' 5 ')", tonumberExp = "return tonumber('1e2')", maxn = "return table.maxn and table.maxn({1, 2, [5] = 5})", unpackRange = "return select('#', unpack({1, 2, 3}, 2, 3))",
    gsubAnchor = "return ('abc'):gsub('^a', 'x')", gsubFrontier = "return ('THE (quick) fox'):find('%f[%a]%a+%f[%A]')", modNeg = "return -7 % 3", powNeg = "return (-8) ^ (1/3)" }
local LUA_TYPES = { "bit", "bit32", "ffi", "jit", "os", "io", "debug", "package", "coroutine", "loadstring", "load", "setfenv", "getfenv", "newproxy", "gcinfo", "collectgarbage",
    "rawlen", "table.unpack", "table.getn", "table.maxn", "table.pack", "table.foreach", "table.wipe", "math.pow", "math.atan2", "math.log10", "math.mod", "math.fmod", "math.cosh",
    "string.rep", "string.gmatch", "string.reverse", "string.trim", "string.split", "string.join", "bit.band", "bit.lshift", "bit.tohex", "bit.bnot", "bit.bxor", "bit.arshift",
    "unpack", "select", "loadfile", "dofile", "require", "print", "date", "time", "difftime", "clock" }
G.idle("M5", function()
    local out = { snippets = {}, types = {}, version = own(_VERSION) }
    local compile = rawget(_G, "loadstring") or rawget(_G, "load")
    for label, src in pairs(LUA_SNIPPETS) do
        local rec = {}
        if type(compile) ~= "function" then rec.missing = true
        else
            local okC, f, e = pcall(compile, src)
            if not okC then rec.compileRaised = G.text(tostring(f))
            elseif not f then rec.compile = G.text(tostring(e))
            else rec.run = try(f, 1, 2) end
        end
        out.snippets[label] = rec
    end
    for _, name in ipairs(LUA_TYPES) do out.types[name] = own(type(G.resolve(name))) end
    local bit = rawget(_G, "bit")
    if type(bit) == "table" and type(bit.band) == "function" then
        out.bit = { band = try(bit.band, 0xFFFFFFFF, 0x1F), lshift = try(bit.lshift, 1, 31), lshift32 = try(bit.lshift, 1, 32), bnot0 = try(bit.bnot, 0),
            tohex = try(bit.tohex, 255), bandBig = try(bit.band, 2 ^ 32 + 1, 3), bxorNeg = try(bit.bxor, -1, 1) }
    end
    out.jitStatus = type(rawget(_G, "jit")) == "table" and try(jit.status) or nil
    out.hugeInt = try(string.format, "%d", 2 ^ 31) -- Classic Era raises "integer overflow" here
    return out
end)

-- M6: string.format with positional arguments and its error text. Calls string.format on fixed formats inside pcall.
G.idle("M6", function()
    local fmt = string.format
    local cases = { positional = pack("%2$s %1$s", "a", "b"), positionalOne = pack("%1$s", "a"), positionalNumber = pack("%2$d %1$d", 1, 2), positionalWidth = pack("%1$5.1f", 3.14159),
        positionalMissing = pack("%2$s", "a"), positionalMixed = pack("%1$s %s", "a", "b"), zeroPositional = pack("%0$s", "a"),
        plain = pack("%s %s", "a", "b"), missingArg = pack("%s %s", "a"), missingNumber = pack("%d"), badNumber = pack("%d", "x"), numericString = pack("%d", "10"),
        fraction = pack("%d", 1.5), nilArg = pack("%s", nil), boolArg = pack("%s", true), percent = pack("%%"), widthStar = pack("%*d", 5, 1), badSpec = pack("%y", 1),
        trailing = pack("%"), truncated = pack("%5.2s|", "abcdef"), hex = pack("%#x", 255), longFormat = pack(("%s"):rep(5), 1, 2, 3, 4, 5), tableArg = pack("%s", {}),
        funcArg = pack("%s", print), quote = pack("%q", 'a"b'), extra = pack("%s", "a", "b") }
    local out = {}
    for label, args in pairs(cases) do
        local r = pack(pcall(fmt, unpack(args, 1, args.n)))
        if not r[1] then out[label] = { ok = false, err = G.text(tostring(r[2])) }
        else
            local v = r[2]
            if (label == "tableArg" or label == "funcArg") and type(v) == "string" and v:find("^%a+: ") then v = "type: address" end
            out[label] = { ok = true, value = own(v) }
        end
    end
    return out
end)

-- M7: C-side helpers. Calls Clamp, Round, Lerp, tDeleteItem, wipe, strsplit, strtrim, strjoin and securecall with fixed arguments in pcall.
G.idle("M7", function(mode)
    local out = {}
    local function add(label, fn, ...) out[label] = try(rawget(_G, fn) or G.resolve(fn), ...) end
    add("clampIn", "Clamp", 5, 0, 3); add("clampLow", "Clamp", -1, 0, 3); add("clampSwapped", "Clamp", 1, 3, 0); add("clampStrings", "Clamp", "a", 0, 3)
    add("round25", "Round", 2.5); add("roundNeg25", "Round", -2.5); add("round05", "Round", 0.4999); add("round15", "Round", 1.5); add("roundString", "Round", "2")
    add("lerp", "Lerp", 0, 10, 0.5); add("lerpOver", "Lerp", 0, 10, 2); add("lerpNil", "Lerp", 0, 10, nil)
    add("strsplit", "strsplit", ",", "a,b,,c"); add("strsplitMax", "strsplit", ",", "a,b,c", 2); add("strsplitEmpty", "strsplit", ",", ""); add("strsplitNilDelim", "strsplit", nil, "a")
    add("strsplitNumber", "strsplit", ",", 12); add("strsplitMulti", "strsplit", ",;", "a;b,c")
    add("strtrim", "strtrim", "  a  "); add("strtrimNil", "strtrim", nil); add("strtrimNumber", "strtrim", 5); add("strtrimChars", "strtrim", "xxaxx", "x")
    add("strjoin", "strjoin", ",", "a", "b"); add("strjoinNumbers", "strjoin", ",", 1, 2)
    -- The focused refresh skips invalid targets: their native errors have no probe-owned marker.
    if mode ~= "refresh" then
        add("securecallNil", "securecall", nil); add("securecallNumber", "securecall", 5)
    end
    add("securecallName", "securecall", "type", 1)
    if mode ~= "refresh" then add("securecallMissingName", "securecall", "CTProbeNoSuchFunction") end
    add("securecallFunction", "securecall", function(a) return a, a end, 7)
    local t = { 1, 2, 3, 2 }
    local r = try(rawget(_G, "tDeleteItem"), t, 2)
    r.after = copy(t, 1)
    out.tDeleteItem = r
    local t2 = { 1, 2 }
    local w = try(rawget(_G, "wipe"), t2)
    w.sameTable = select(2, pcall(wipe, { 1 })) ~= nil
    w.lengthAfter = #t2
    out.wipe = w
    out.wipeNil = try(rawget(_G, "wipe"), nil)
    out.wipeNumber = try(rawget(_G, "wipe"), 5)
    add("tContains", "tContains", { 1, 2 }, 2); add("tIndexOf", "tIndexOf", { 1, 2 }, 2); add("tIndexOfMissing", "tIndexOf", { 1, 2 }, 9)
    add("copyTable", "CopyTable", { a = { 1 } }); add("mixin", "Mixin", {}, { a = 1 }); add("tInvert", "tInvert", { a = 1 })
    if mode ~= "refresh" then
        add("secureCallFunctionError", "securecall", function() error("ctprobe test") end)
        return out
    end
    local getHandler, setHandler = _G.geterrorhandler, _G.seterrorhandler
    local secure = _G.securecall
    if type(secure) == "function" and type(getHandler) == "function" and type(setHandler) == "function" then
        local previous = getHandler()
        if type(previous) == "function" then
            local marker = "CTProbe M7 intentional securecall error"
            local function scoped(err, ...)
                if err ~= marker then return previous(err, ...) end
            end
            setHandler(scoped)
            if getHandler() ~= scoped then return out end
            local ok, result = pcall(try, secure, function() error(marker, 0) end)
            if getHandler() == scoped then setHandler(previous) end
            if not ok then error(result, 0) end
            out.secureCallFunctionError = result
        end
    end
    return out
end)

-- M8: number and name formatters. Calls AbbreviateNumbers, AbbreviateLargeNumbers, BreakUpLargeNumbers, GetMoneyString,
-- GetCoinTextureString and Ambiguate with fixed numbers and the invented name Foo-Bar (never GetMoney).
G.idle("M8", function()
    local out = { abbreviate = {}, abbreviateLarge = {}, breakUp = {}, money = {}, ambiguate = {}, globals = {} }
    for _, n in ipairs({ 0, 5, 999, 1000, 1234, 12345, 123456, 1234567, 12345678901, -5, -1234567, 1234.5, 0.5, 99999, 100000, 999999, 1e12 }) do
        local k = tostring(n)
        out.abbreviate[k] = try(rawget(_G, "AbbreviateNumbers"), n)
        out.abbreviateLarge[k] = try(rawget(_G, "AbbreviateLargeNumbers"), n)
        out.breakUp[k] = try(rawget(_G, "BreakUpLargeNumbers"), n)
    end
    out.abbreviate.nilArg = try(rawget(_G, "AbbreviateNumbers"), nil)
    out.breakUp.nilArg = try(rawget(_G, "BreakUpLargeNumbers"), nil)
    for _, n in ipairs({ 0, 1, 100, 10000, 12345, 1234567, 123456789, 99999999999 }) do
        local k = tostring(n)
        out.money[k] = { plain = try(rawget(_G, "GetMoneyString"), n), separated = try(rawget(_G, "GetMoneyString"), n, true), coin = try(rawget(_G, "GetCoinTextureString"), n) }
    end
    -- the player's own realm, where the game adds it, is saved as "<realm>", so the reading keeps the shape and not the name
    local realm = G.resolve("GetNormalizedRealmName") and select(2, pcall(GetNormalizedRealmName))
    local function amb(name, ctx)
        local fn = rawget(_G, "Ambiguate")
        if type(fn) ~= "function" then return { missing = true } end
        local ok, s = pcall(fn, name, ctx)
        if not ok then return { err = G.text(tostring(s)) } end
        if type(s) == "string" and type(realm) == "string" and realm ~= "" then s = s:gsub(realm:gsub("%p", "%%%0"), "<realm>") end
        return { v = { G.text(s) } }
    end
    for _, ctx in ipairs({ "all", "guild", "mail", "none", "short", "nosuchcontext" }) do
        out.ambiguate[ctx] = { otherRealm = amb("Foo-Bar", ctx), noRealm = amb("Foo", ctx) }
    end
    if type(realm) == "string" and realm ~= "" then out.ambiguate.ownRealm = { guild = amb("Foo-" .. realm, "guild"), all = amb("Foo-" .. realm, "all") } end
    for _, name in ipairs({ "NUMBER_ABBREVIATION_DATA", "LARGE_NUMBER_SEPERATOR", "DECIMAL_SEPERATOR", "FIRST_NUMBER_CAP", "SECOND_NUMBER_CAP", "THIRD_NUMBER_CAP", "FOURTH_NUMBER_CAP",
        "GOLD_AMOUNT_SYMBOL", "SILVER_AMOUNT_SYMBOL", "COPPER_AMOUNT_SYMBOL" }) do
        local v = rawget(_G, name)
        out.globals[name] = type(v) == "string" and G.text(v) or (type(v) == "table" and { type = "table", n = #v } or own(type(v)))
    end
    return out
end)

-- M10: the script budget. Reads the probe log (CTProbeDB.log) for the last "budget:" run of /ctp budget: the rates, each stage's size and
-- time, the stage that started and wrote no result (the game stopped it) and whether the run finished.
G.idle("M10", function()
    local log = CTProbeDB and CTProbeDB.log or {}
    local start
    for i = #log, 1, -1 do if type(log[i]) == "string" and log[i]:find("budget: start,", 1, true) then start = i break end end
    if not start then return G.WAIT end -- no run yet: M10 stays under its step (14) in the report
    local out = { ran = true, stages = {}, lines = 0 }
    local pending
    for i = start, #log do
        local line = log[i]
        if type(line) == "string" then
            local cap = line:match("budget: start, cap (%d+) ms")
            if cap then out.capMs = tonumber(cap) end
            local fam, n = line:match("budget: starting (%a+) n=(%d+)")
            if fam then pending = { family = fam, n = tonumber(n) } end
            local rfam, rn, ok, ms = line:match("budget: (%a+) n=(%d+) ok=(%a+) (%d+) ms")
            if rfam then
                local err = line:match("ms (.+)$")
                out.stages[#out.stages + 1] = { family = rfam, n = tonumber(rn), ok = ok == "true", ms = tonumber(ms), err = err and G.text(err) or nil }
                pending = nil
            end
            local sfam, sn = line:match("budget: (%a+) stops at n=(%d+)")
            if sfam then out.stoppedByCap = out.stoppedByCap or {}; out.stoppedByCap[sfam] = tonumber(sn) end
            local loop, calls = line:match("budget: done%. loop (%S+) iterations per ms, calls (%S+) per ms")
            if loop then out.done = true; out.loopPerMs, out.callsPerMs = tonumber(loop), tonumber(calls) end
            out.lines = out.lines + 1
        end
    end
    if pending then out.gameStoppedAt = pending end
    if (out.capMs or 0) < 30000 then return G.WAIT end -- only /ctp budget force (a 30 s cap) reaches the 14 to 28 s limit
    return out
end)

-- M11: C_EncodingUtil. Lists the functions it has and the values of Enum.CompressionMethod, then round-trips fixed text through
-- CompressString and DecompressString for each method (and with no method), through the CBOR and JSON serializers and Base64.
G.idle("M11", function()
    local C = rawget(_G, "C_EncodingUtil")
    if type(C) ~= "table" then return { missing = true } end
    local out = { functions = sortedKeys(C), methods = {}, compress = {}, serialize = {} }
    local enum = rawget(_G, "Enum")
    local methods = type(enum) == "table" and enum.CompressionMethod
    if type(methods) == "table" then for k, v in pairs(methods) do out.methods[tostring(k)] = own(v) end end
    out.levels = type(enum) == "table" and type(enum.CompressionLevel) == "table" and copy(enum.CompressionLevel, 2) or nil
    local text = ("hello hello hello hello "):rep(8)
    local function roundTrip(label, ...)
        local c = pack(pcall(C.CompressString, text, ...))
        local rec = { ok = c[1] }
        if not c[1] then rec.err = G.text(tostring(c[2]))
        else
            rec.resultType = own(type(c[2]))
            rec.smaller = type(c[2]) == "string" and #c[2] < #text or nil
            if type(c[2]) == "string" and type(C.DecompressString) == "function" then
                local d = pack(pcall(C.DecompressString, c[2], ...))
                rec.decompressOk = d[1]
                rec.roundTrip = d[1] and d[2] == text or false
                if not d[1] then rec.decompressErr = G.text(tostring(d[2])) end
            end
        end
        out.compress[label] = rec
    end
    roundTrip("default")
    if type(methods) == "table" then for k, v in pairs(methods) do if type(v) == "number" and type(k) == "string" and not k:find("^Num") then roundTrip(k, v) end end end
    local value = { a = 1, b = { true, "x" } }
    local blob
    if type(C.SerializeCBOR) ~= "function" then out.serialize.cbor = { missing = true }
    else
        local okB, b = pcall(C.SerializeCBOR, value)
        blob = okB and b or nil
        out.serialize.cbor = { ok = okB, err = not okB and G.text(tostring(b)) or nil, resultType = own(type(b)), length = type(b) == "string" and #b or nil }
    end
    if type(blob) == "string" and type(C.DeserializeCBOR) == "function" then
        local ok, back = pcall(C.DeserializeCBOR, blob)
        out.serialize.cborRoundTrip = ok and type(back) == "table" and back.a == 1 or false
    end
    out.serialize.json = try(C.SerializeJSON, { 1, 2 })
    out.serialize.jsonObject = try(C.SerializeJSON, { a = 1 })
    out.serialize.base64 = try(C.EncodeBase64, "abc")
    out.serialize.base64Back = try(C.DecodeBase64, "YWJj")
    out.serialize.jsonBack = try(C.DeserializeJSON, '{"a":1}')
    out.serialize.crc = try(C.CRC32 or C.CalculateCRC32, "abc")
    out.serialize.nilArg = try(C.CompressString, nil)
    return out
end)

-- M12: C_UIFileAsset. Lists its functions and calls IsKnownFile (and GetFileIDFromPath where it exists) for game paths, a file id, a path
-- in other case, with slashes, an addon path and paths that do not exist.
local ASSET_PATHS = { icon = "Interface\\Icons\\INV_Misc_QuestionMark", iconBlp = "Interface\\Icons\\INV_Misc_QuestionMark.blp", iconLower = "interface\\icons\\inv_misc_questionmark",
    iconSlash = "Interface/Icons/INV_Misc_QuestionMark", iconTga = "Interface\\Icons\\INV_Misc_QuestionMark.tga", sound = "Sound\\Interface\\iUiInterfaceButtonA.ogg",
    font = "Fonts\\FRIZQT__.TTF", buttonTexture = "Interface\\Buttons\\UI-Panel-Button-Up", unknownIcon = "Interface\\Icons\\NoSuchIcon_ctprobe",
    addonToc = "Interface\\AddOns\\CTProbe\\CTProbe.toc", addonLua = "Interface\\AddOns\\CTProbe\\CTProbe.lua", checkThatTone = "Interface\\AddOns\\CheckThat\\Media\\Sounds\\tick.ogg",
    unknownAddon = "Interface\\AddOns\\CTProbeNoSuchAddon\\x.tga", empty = "", folder = "Interface\\Icons" }
G.idle("M12", function()
    local C = rawget(_G, "C_UIFileAsset")
    if type(C) ~= "table" then return { missing = true } end
    local out = { functions = sortedKeys(C), known = {}, fileId = {} }
    for label, path in pairs(ASSET_PATHS) do
        out.known[label] = try(C.IsKnownFile, path)
        if type(C.GetFileIDFromPath) == "function" then out.fileId[label] = try(C.GetFileIDFromPath, path) end
    end
    out.knownId = try(C.IsKnownFile, 134400)
    out.knownZero = try(C.IsKnownFile, 0)
    out.knownNil = try(C.IsKnownFile, nil)
    return out
end)

-- M13: where the idle character is. Calls UnitGUID("player") (digits masked by G.mask: the shape only), C_Map.GetBestMapForUnit and
-- C_Map.GetMapInfo for it, and for each city map C_Map.GetWorldPosFromMapPos at the corners (0,0) and (1,1) and C_Map.GetMapWorldSize,
-- which gives the world rectangle in yards. The player's own position is not saved.
local CITY_MAPS = { 1453, 1454, 1455, 1456, 1457, 1458, 1947, 1954, 84, 85, 86, 87, 88, 89, 90, 110, 1670 }
local function xy(v)
    if type(v) ~= "table" then return nil end
    if type(v.x) == "number" then return { v.x, v.y } end
    if type(v.GetXY) == "function" then
        local ok, x, y = pcall(v.GetXY, v)
        if ok then return { own(x), own(y) } end
    end
    return nil
end
local function corner(map, x, y)
    local fn, make = G.resolve("C_Map.GetWorldPosFromMapPos"), rawget(_G, "CreateVector2D")
    if type(fn) ~= "function" then return { missing = true } end
    local okV, vec = pcall(make or function(a, b) return { x = a, y = b } end, x, y)
    if not okV then return { err = true } end
    local r = pack(pcall(fn, map, vec))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    return { continent = own(r[2]), pos = xy(r[3]), returns = r.n - 1 }
end
G.idle("M13", function()
    local guid = UnitGUID("player")
    local out = { guid = type(guid) == "string" and G.mask(guid) or own(type(guid)), guidLength = type(guid) == "string" and #guid or nil, cities = {} }
    local ok, best = pcall(C_Map.GetBestMapForUnit, "player")
    out.bestMap = ok and own(best) or { err = true }
    local info = ok and best and G.resolve("C_Map.GetMapInfo") and select(2, pcall(C_Map.GetMapInfo, best))
    if type(info) == "table" then out.bestMapInfo = { mapType = own(info.mapType), parentMapID = own(info.parentMapID), flags = own(info.flags), fields = sortedKeys(info) } end
    out.bestMapNilUnit = G.ret("C_Map.GetBestMapForUnit", "target")
    out.bestMapNoUnit = G.ret("C_Map.GetBestMapForUnit", "notaunit")
    for _, id in ipairs(CITY_MAPS) do
        local mi = G.resolve("C_Map.GetMapInfo") and select(2, pcall(C_Map.GetMapInfo, id))
        if type(mi) == "table" then
            out.cities[tostring(id)] = { mapType = own(mi.mapType), parent = own(mi.parentMapID), topLeft = corner(id, 0, 0), bottomRight = corner(id, 1, 1), size = G.ret("C_Map.GetMapWorldSize", id) }
        end
    end
    return out
end)

-- M14: documented functions answered with typed defaults. The values themselves are read by /ctp values (CTProbeDB.values); this reader
-- summarises that run for this build: rows, templates that raised, templates with no return, and the share of numbers, booleans,
-- strings and tables.
local function valuesSummary()
    local v, b = GetBuildInfo()
    local rows = CTProbeDB and CTProbeDB.values and CTProbeDB.values[tostring(v) .. "." .. tostring(b)]
    if type(rows) ~= "table" then return { saved = false } end
    local out = { saved = true, names = 0, templates = 0, errors = 0, empty = 0, withValues = 0 }
    for _, perName in pairs(rows) do
        out.names = out.names + 1
        if type(perName) == "table" then
            for _, rec in pairs(perName) do
                out.templates = out.templates + 1
                if type(rec) == "table" then
                    if rec.err then out.errors = out.errors + 1
                    elseif rec.n == 0 then out.empty = out.empty + 1
                    else out.withValues = out.withValues + 1 end
                end
            end
        end
    end
    return out
end
G.idle("M14", function() return valuesSummary() end)

-- M15: idle flags, counts and statistics. Calls each of about 60 read-only game functions on the idle character: war mode, pet battle
-- and challenge flags, combat ratings, resistances, social and group counts, state flags. Counts only: no names.
local IDLE_CALLS = { { "C_PvP.IsWarModeDesired" }, { "C_PvP.IsWarModeActive" }, { "C_PetBattles.IsInBattle" }, { "C_ChallengeMode.IsChallengeModeActive" },
    { "C_ChallengeMode.GetActiveKeystoneInfo" }, { "InCombatLockdown" }, { "UnitAffectingCombat", "player" }, { "IsResting" }, { "IsMounted" }, { "IsFlying" }, { "IsSwimming" },
    { "IsStealthed" }, { "IsFalling" }, { "IsIndoors" }, { "IsOutdoors" }, { "IsInInstance" }, { "UnitIsDeadOrGhost", "player" }, { "UnitIsAFK", "player" },
    { "UnitIsPVP", "player" }, { "UnitIsPVPFreeForAll", "player" }, { "IsPVPTimerRunning" }, { "IsInGroup" }, { "IsInRaid" }, { "IsInGuild" }, { "GetNumGroupMembers" },
    { "GetNumSubgroupMembers" }, { "GetNumGuildMembers" }, { "C_FriendList.GetNumFriends" }, { "C_FriendList.GetNumOnlineFriends" }, { "BNGetNumFriends" },
    { "C_FriendList.GetNumIgnores" }, { "GetNumQuestLogEntries" }, { "GetNumSavedInstances" }, { "GetNumShapeshiftForms" }, { "GetNumSpellTabs" }, { "GetNumSkillLines" },
    { "GetNumMacros" }, { "GetNumBindings" }, { "GetNumTalentTabs" }, { "GetNumLanguages" }, { "GetNumBattlefieldScores" }, { "GetNumTrackingTypes" },
    { "GetCombatRating", 1 }, { "GetCombatRating", 2 }, { "GetCombatRating", 6 }, { "GetCombatRating", 9 }, { "GetCombatRatingBonus", 1 }, { "GetCritChance" }, { "GetDodgeChance" },
    { "GetParryChance" }, { "GetBlockChance" }, { "GetHaste" }, { "GetMastery" }, { "GetSpellCritChance", 2 }, { "GetRangedCritChance" },
    { "UnitResistance", "player", 1 }, { "UnitResistance", "player", 2 }, { "UnitResistance", "player", 6 }, { "UnitArmor", "player" }, { "UnitAttackPower", "player" },
    { "UnitStat", "player", 1 }, { "UnitStat", "player", 3 }, { "GetPlayerFacing" }, { "GetXPExhaustion" }, { "UnitXPMax", "player" }, { "GetRestState" },
    { "GetNumLootItems" }, { "GetNumTradeSkills" }, { "GetNumAuctionItems", "list" }, { "GetMerchantNumItems" }, { "GetNumTitles" }, { "GetNumFactions" } }
G.idle("M15", function()
    local out = {}
    for _, call in ipairs(IDLE_CALLS) do
        local label = call[1]
        for i = 2, #call do label = label .. "(" .. tostring(call[i]) .. ")" end
        out[label] = G.ret(unpack(call))
    end
    return out
end)

-- M16: events queued by a C_* call arrive on the next frame. Counts OnUpdate frames on a frame of our own, registers
-- SPELL_DATA_LOAD_RESULT and QUEST_DATA_LOAD_RESULT, and calls C_Spell.RequestLoadSpellData(133) and C_QuestLog.RequestLoadQuestByID(1).
-- Records the frame and seconds between each call and its event. No reader sets a waypoint or a CVar, so their events are not measured.
G.async("M16", function(finish)
    local frames, f = 0, CreateFrame("Frame")
    local start = GetTime()
    local out = { calls = {}, events = {} }
    local registered = {}
    local spellID, questID = 133, 1
    local focused = G.pendingBatch == finish
    local expected = { SPELL_DATA_LOAD_RESULT = spellID, QUEST_DATA_LOAD_RESULT = questID }
    for _, e in ipairs({ "SPELL_DATA_LOAD_RESULT", "QUEST_DATA_LOAD_RESULT" }) do registered[e] = pcall(f.RegisterEvent, f, e) end
    out.registered = registered
    f:SetScript("OnUpdate", function() frames = frames + 1 end)
    f:SetScript("OnEvent", function(_, e, ...)
        local id = ...
        if focused and (type(issecretvalue) == "function" and issecretvalue(id) or id ~= expected[e]) then return end
        local list = out.events[e] or {}
        out.events[e] = list
        local args = {}
        for i = 1, math.min(3, select("#", ...)) do args[i] = own((select(i, ...))) end
        list[#list + 1] = { frame = frames, seconds = GetTime() - start, args = args }
    end)
    local function call(label, fn, ...)
        local at = { frame = frames, seconds = GetTime() - start }
        at.result = try(fn, ...)
        out.calls[label] = at
    end
    call("requestSpell", G.resolve("C_Spell.RequestLoadSpellData") or rawget(_G, "RequestLoadSpellData"), spellID)
    call("requestQuest", G.resolve("C_QuestLog.RequestLoadQuestByID"), questID)
    C_Timer.After(3, function()
        pcall(f.UnregisterAllEvents, f)
        f:SetScript("OnUpdate", nil)
        finish(out)
    end)
end)

-- M17: atlas lookup. Calls C_Texture.GetAtlasInfo for atlas names from the harvested list (ns.atlasNames; the first five this client
-- knows), each as written, in upper, lower and mixed case, and for a name that does not exist. Keeps the size, the coordinates and
-- whether the file is a number or a path.
local ATLAS_FALLBACK = { "common-icon-redx", "bags-glow-white", "Garr_FollowerPortrait_Frame", "UI-HUD-ActionBar-IconFrame", "Fonts-DefaultFont" }
local function atlasShape(info)
    if type(info) ~= "table" then return own(info) end
    local out = { fields = sortedKeys(info) }
    for _, k in ipairs({ "width", "height", "leftTexCoord", "rightTexCoord", "topTexCoord", "bottomTexCoord", "tilesHorizontally", "tilesVertically" }) do out[k] = own(info[k]) end
    out.file = type(info.file) == "string" and G.text(info.file) or own(info.file)
    return out
end
G.idle("M17", function()
    local get = G.resolve("C_Texture.GetAtlasInfo")
    if type(get) ~= "function" then return { missing = true } end
    local names = {}
    local list = type(ns.atlasNames) == "string" and ns.atlasNames or ""
    local tried = 0
    for name in list:gmatch("[^\n]+") do
        tried = tried + 1
        if tried > 400 then break end
        local ok, info = pcall(get, name)
        if ok and info then names[#names + 1] = name end
        if #names >= 5 then break end
    end
    if #names == 0 then names = ATLAS_FALLBACK end
    local out = { atlases = {}, missing = atlasShape(select(2, pcall(get, "ctprobe-no-such-atlas"))), nilArg = try(get, nil), numberArg = try(get, 5), emptyArg = try(get, "") }
    for _, name in ipairs(names) do
        local mixed = name:gsub("(%a)(%a*)", function(a, b) return a:upper() .. b:lower() end)
        local function look(n) return atlasShape(select(2, pcall(get, n))) end
        out.atlases[name] = { asWritten = look(name), upper = look(name:upper()), lower = look(name:lower()), mixed = look(mixed) }
    end
    return out
end)

-- H12: answers a file the TOC loads gets at load time, before PLAYER_LOGIN. This file reads them as it loads (the table below) and the
-- reader saves them: CreateSecureDelegate, issecretvalue, the Enum meta values, C_GamePad and the C_Secrets functions.
local loadTime
do
    local ok, err = pcall(function()
        local out = { loggedIn = IsLoggedIn() and true or false }
        local enum = rawget(_G, "Enum")
        local make = rawget(_G, "CreateSecureDelegate")
        out.createSecureDelegate = { type = type(make) }
        if type(make) == "function" then
            local okM, d = pcall(make, function(a) return a end)
            out.createSecureDelegate.ok = okM
            out.createSecureDelegate.resultType = type(d)
            if okM and type(d) == "function" then
                local r = pack(pcall(d, 5))
                out.createSecureDelegate.call = { ok = r[1], n = r.n - 1, first = r[2] }
            end
            local okN, errN = pcall(make, nil)
            out.createSecureDelegateNil = { ok = okN, err = not okN and tostring(errN):sub(1, 120) or nil }
        end
        local iss = rawget(_G, "issecretvalue")
        out.issecretvalue = { type = type(iss) }
        if type(iss) == "function" then
            out.issecretvalue.plain = { pcall(iss, 5) }
            out.issecretvalue.nilArg = { pcall(iss, nil) }
            out.issecretvalue.string = { pcall(iss, "a") }
            out.issecretvalue.table = { pcall(iss, {}) }
        end
        out.canaccessvalue = type(rawget(_G, "canaccessvalue"))
        out.issecrettable = type(rawget(_G, "issecrettable"))
        out.meta = {}
        if type(enum) == "table" then
            for _, name in ipairs({ "ItemQuality", "GameRule", "CompressionMethod", "UIMapType", "ConsoleCategory", "ConsoleCommandType", "Damageclass", "ItemClass", "LootSlotType" }) do
                local e, m = enum[name], enum[name .. "Meta"]
                out.meta[name] = { enum = type(e), meta = type(m), numValues = type(m) == "table" and m.NumValues or nil, minValue = type(m) == "table" and m.MinValue or nil,
                    maxValue = type(m) == "table" and m.MaxValue or nil, numValuesDirect = type(e) == "table" and rawget(e, "NumValues") or nil }
            end
        end
        local gp = rawget(_G, "C_GamePad")
        out.gamePad = { type = type(gp), isEnabled = type(gp) == "table" and type(gp.IsEnabled) == "function" and { pcall(gp.IsEnabled) } or nil }
        local sec = rawget(_G, "C_Secrets")
        out.secrets = { type = type(sec), calls = {} }
        if type(sec) == "table" then
            for name, fn in pairs(sec) do
                if type(name) == "string" and type(fn) == "function" and (name:find("^Has") or name:find("^Should")) then out.secrets.calls[name] = { pcall(fn) } end
            end
        end
        loadTime = out
    end)
    if not ok then loadTime = { err = tostring(err):sub(1, 200) } end
end
local function loadValue(v)
    if type(v) ~= "table" then return own(v) end
    local out = {}
    for k, x in pairs(v) do if type(k) == "string" or type(k) == "number" then out[k] = loadValue(x) end end
    return out
end
G.idle("H12", function()
    if not loadTime then return { missing = true } end
    return loadValue(loadTime)
end)

-- P9: the cost of busy events. Registers COMBAT_LOG_EVENT_UNFILTERED, UNIT_AURA, BAG_UPDATE, UNIT_POWER_UPDATE (and two more) on a frame of
-- our own, notes whether RegisterEvent raises for each and how long it took, and counts the events for 10 seconds with the time the
-- handler took.
local BUSY_EVENTS = { "COMBAT_LOG_EVENT_UNFILTERED", "UNIT_AURA", "BAG_UPDATE", "UNIT_POWER_UPDATE", "UNIT_HEALTH", "ACTIONBAR_UPDATE_COOLDOWN", "NOT_AN_EVENT" }
G.async("P9", function(finish)
    local clock = debugprofilestop or function() return GetTime() * 1000 end
    local f = CreateFrame("Frame")
    local out = { events = {}, seconds = 10 }
    local counts, handlerMs = {}, 0
    for _, e in ipairs(BUSY_EVENTS) do
        local t0 = clock()
        local ok, err = pcall(f.RegisterEvent, f, e)
        out.events[e] = { registered = ok, err = not ok and G.text(tostring(err)) or nil, registerMs = clock() - t0 }
        counts[e] = 0
    end
    f:SetScript("OnEvent", function(_, e)
        local t0 = clock()
        counts[e] = (counts[e] or 0) + 1
        handlerMs = handlerMs + (clock() - t0)
    end)
    C_Timer.After(10, function()
        pcall(f.UnregisterAllEvents, f)
        for e, rec in pairs(out.events) do rec.count = counts[e] or 0 end
        out.handlerMs = handlerMs
        finish(out)
    end)
end)

-- V1 (Forever): coverage of the /ctp values run. Counts the names, templates and errors saved for this build and lists the names
-- /ctp collect skipped because the game crashed on them (CTProbeDB.collect.crashed) and the part the next run would start at.
G.idle("V1", function()
    local out = valuesSummary()
    local c = CTProbeDB and CTProbeDB.collect
    out.crashed = c and type(c.crashed) == "table" and copy(c.crashed, 2) or nil
    out.collectStage = c and own(c.stage) or nil
    local lists = c and type(c.lists) == "table" and c.lists.values
    out.valuesQueueLeft = type(lists) == "table" and type(lists.queue) == "table" and #lists.queue or nil
    out.valueNamesKnown = type(ns.valueNames) == "table" and #ns.valueNames or nil
    return out
end)

-- V2 (Forever): coverage of the /ctp shapes run: names and templates saved for this build, templates that raised, and the crashed names.
G.idle("V2", function()
    local v, b = GetBuildInfo()
    local rows = CTProbeDB and CTProbeDB.shapes and CTProbeDB.shapes[tostring(v) .. "." .. tostring(b)]
    local out = { saved = type(rows) == "table" }
    if out.saved then
        out.names, out.templates, out.errors = 0, 0, 0
        for _, perName in pairs(rows) do
            out.names = out.names + 1
            if type(perName) == "table" then
                for _, rec in pairs(perName) do
                    out.templates = out.templates + 1
                    if type(rec) == "table" and rec.err then out.errors = out.errors + 1 end
                end
            end
        end
    end
    local c = CTProbeDB and CTProbeDB.collect
    out.crashed = c and type(c.crashed) == "table" and copy(c.crashed, 2) or nil
    return out
end)
