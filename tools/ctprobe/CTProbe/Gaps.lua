-- CTProbe v19 (#424): the gap readers. Each reader measures one gap of tools/ctprobe/gaps.json (its id is the key) and writes
-- CTProbeDB.gaps[build][character][id] = { v = value } or { err = text }. "character" is the class token, race token and level
-- ("WARRIOR-Human-60"), never a name. ct.py gaps reads every key into tools/clients/measured-gaps.json.
-- Kinds of reader: G.idle(id, fn) runs in the "gaps" stage of /ctp collect, a few a frame; G.async(id, fn) is an idle reader that calls
-- finish(value) itself (a timer, an event); G.scene(id, spec) waits for game events the player causes (targeting, a vendor, the bank).
-- PRIVACY: a value goes through G.keep, which keeps numbers, booleans, enum tokens, game paths and global strings and redacts every
-- other string ({ redacted = true, len = n }); G.text keeps game text (help text, error text, tooltip lines) unless it holds the name of
-- a unit in use, the realm, the guild or the BattleTag; G.mask hides the digits of a GUID or a cast id. No reader calls a function that
-- acts on the world, spends money, changes the player's configuration or reads a loadout.
local ns = select(2, ...) or {}
local G = {}
ns.gaps = G
local say, pack = ns.say, ns.pack
local readers, order = {}, {}
G.readers, G.order = readers, order
G.IDLE_PER_FRAME = 3
-- Readers that describe the run itself (values and shapes coverage): they run in the last stage, after the values.
G.LATE = { V1 = true, V2 = true, M14 = true }
G.AFTER_RELOAD = { "H3", "H5", "H10", "M10", "I14" } -- read again after each login until collected: saved state (companions, the budget log), and I14, added to Forever after its collection
-- Readers that may crash the game get a part of their own, so /ctp collect crashed skips them at once (H4 loads Blizzard add-ons,
-- S4 reads the Forever trait trees). Readers that call Blizzard UI code from the addon (menus, popups, settings, panels) and may leave
-- taint share the last part: the /reload that ends it clears the taint before the player does anything else.
G.SOLO = { H4 = true, S4 = true, W15 = "ui", W16 = "ui", W21 = "ui", W24 = "ui", I17 = "ui" }

local function add(id, r)
    assert(type(id) == "string" and id:find("^%u%d+$"), "a gap id")
    assert(not readers[id], "one reader per gap: " .. id)
    r.id = id
    readers[id] = r
    order[#order + 1] = id
end
function G.idle(id, fn) add(id, { kind = "idle", fn = fn }) end
-- An idle reader returns G.WAIT when what it reads has not happened yet (no /ctp budget force run): nothing is written, so the report
-- keeps the gap under its step.
G.WAIT = setmetatable({}, { __tostring = function() return "G.WAIT" end })
function G.async(id, fn) add(id, { kind = "async", fn = fn }) end
-- spec.events: the events that may start a reading; spec.read(event, ...) returns variant, value when this event is a reading (variant
-- names the case: "hostile", "dead"); nil to wait for the next. spec.max: the readings kept per variant (1). spec.setup(): runs once when
-- the scenes are turned on (a frame to hover, a hook).
function G.scene(id, spec) add(id, { kind = "scene", spec = spec }) end
-- fn runs once when the scenes turn on, like a scene's setup, for a reader that is not a scene (v20: I17 on Edit Mode).
local sceneHooks = {}
function G.onScenes(fn) sceneHooks[#sceneHooks + 1] = fn end

function G.client() local _, _, _, toc = GetBuildInfo(); return (tonumber(toc) or 0) >= 16000 and "forever" or "era" end
function G.build() local v, b = GetBuildInfo(); return tostring(v) .. "." .. tostring(b) end
function G.refreshBuild()
    local build = G.build()
    if select(4, GetBuildInfo()) == 16001 and (build == "1.60.1.71346" or build == "1.60.1.71427") then
        return build
    end
end
function G.charKey() -- tokens only; UNKNOWN, Unknown and 0 where the client answers nothing
    local _, class = pcall(function() return select(2, UnitClass("player")) end)
    local _, race = pcall(function() return select(2, UnitRace("player")) end)
    local _, level = pcall(UnitLevel, "player")
    class = type(class) == "string" and class:find("^[A-Z_]+$") and class or "UNKNOWN"
    race = type(race) == "string" and race:find("^%a+$") and race or "Unknown"
    level = type(level) == "number" and level >= 0 and math.floor(level) or 0
    return ("%s-%s-%d"):format(class, race, level)
end

-- Strings: the sets ns.valueAllowed and ns.valueForbidden build, refreshed once a stage or scene starts.
local allowed, forbidden
function G.refresh()
    allowed = ns.valueAllowed and ns.valueAllowed() or {}
    forbidden = {}
    if ns.valueForbidden then ns.valueForbidden(forbidden) end
end
function G.forbiddenSet() if not forbidden then G.refresh() end return forbidden end
function G.allow(s) if not allowed then G.refresh() end if type(s) == "string" then allowed[s] = true end end
function G.keep(v)
    if not allowed then G.refresh() end
    if v == nil then return nil end
    local e, why = ns.valueEncode(v, 1, { left = 2000 }, allowed, forbidden)
    if e == nil then return { err = why or "encode" } end
    return e
end
local function holdsForbidden(s)
    for f in pairs(G.forbiddenSet()) do if #f >= 2 and s:find(f, 1, true) then return true end end
    return false
end
G.MAX_TEXT = 400
function G.text(s) -- game text: kept unless a forbidden name is in it
    if type(s) ~= "string" then return G.keep(s) end
    if #s > G.MAX_TEXT or holdsForbidden(s) then return { redacted = true, len = #s } end
    return s
end
function G.mask(s) if type(s) ~= "string" then return s end if holdsForbidden(s) then return { redacted = true, len = #s } end return (s:gsub("%x%x%x%x+", function(h) return ("0"):rep(#h) end):gsub("%d", "0")) end
function G.resolve(name) -- a dotted name, read table by table; nil when missing
    local t = _G
    for part in name:gmatch("[^%.]+") do if type(t) ~= "table" then return nil end t = t[part] end
    return t
end
function G.sameValue(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do
        if not G.sameValue(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end

-- { n = count, v = { [i] = kept value } } of a call, or { err = text } when it is missing or raises. kept: G.keep unless given.
function G.ret(name, ...)
    local fn = G.resolve(name)
    if type(fn) ~= "function" then return { missing = true } end
    local r = pack(pcall(fn, ...))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local out = {}
    for i = 2, r.n do out[i - 1] = G.keep(r[i]) end
    return { n = r.n - 1, v = out }
end
-- The same, keeping strings as game text.
function G.retText(name, ...)
    local fn = G.resolve(name)
    if type(fn) ~= "function" then return { missing = true } end
    local r = pack(pcall(fn, ...))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local out = {}
    for i = 2, r.n do out[i - 1] = type(r[i]) == "string" and G.text(r[i]) or G.keep(r[i]) end
    return { n = r.n - 1, v = out }
end
-- An error raised by fn, as game text ("" when it did not raise).
function G.errText(fn, ...) local ok, e = pcall(fn, ...); if ok then return false end return G.text(tostring(e)) end

-- Storage.
function G.db()
    CTProbeDB = CTProbeDB or {}
    CTProbeDB.gaps = CTProbeDB.gaps or {}
    CTProbeDB.gapsInfo = CTProbeDB.gapsInfo or {}
    local b = G.build()
    local _, _, _, toc = GetBuildInfo()
    CTProbeDB.gapsInfo[b] = { toc = toc, locale = GetLocale and GetLocale() or nil, version = ns.VERSION }
    CTProbeDB.gaps[b] = CTProbeDB.gaps[b] or {}
    local k = G.charKey()
    CTProbeDB.gaps[b][k] = CTProbeDB.gaps[b][k] or {}
    return CTProbeDB.gaps[b][k]
end
-- CTProbeDB.gapsStatus: a flat table of what this character has read on this build (U6 = true, U6_hostile = true), so a CheckThat
-- plan step can check a reading with a global-value assertion (plans/collect-*.yaml). It is rebuilt at login from CTProbeDB.gaps.
local function mark(id, variant)
    CTProbeDB.gapsStatus = CTProbeDB.gapsStatus or {}
    CTProbeDB.gapsStatus[id] = true
    if variant ~= nil then CTProbeDB.gapsStatus[id .. "_" .. tostring(variant)] = true end
end
function G.rebuildStatus()
    CTProbeDB.gapsStatus = {}
    local b = CTProbeDB.gaps and CTProbeDB.gaps[G.build()]
    local recs = b and b[G.charKey()]
    if G.fixStale then G.fixStale(recs) end
    for id, rec in pairs(recs or {}) do
        mark(id)
        if type(rec) == "table" and type(rec.v) == "table" and readers[id] and readers[id].kind == "scene" then
            for variant in pairs(rec.v) do if type(variant) == "string" then mark(id, variant) end end
        end
        if id == "W13" and type(rec) == "table" and type(rec.v) == "table" and rec.v.complete == true then
            mark("W13", "complete")
        end
    end
end
function G.put(id, value, variant)
    local db = G.db()
    mark(id, variant)
    if variant == nil then
        db[id] = { v = value }
        if id == "W13" and type(value) == "table" and value.complete == true then mark("W13", "complete") end
        return
    end
    local rec = db[id]
    if type(rec) ~= "table" or type(rec.v) ~= "table" or rec.err then rec = { v = {} }; db[id] = rec end
    rec.v[variant] = value
end
function G.fail(id, err) G.db()[id] = { err = G.text(tostring(err)) }; mark(id) end
function G.has(id, variant)
    local rec = G.db()[id]
    if not rec then return false end
    if variant == nil then return true end
    return type(rec.v) == "table" and rec.v[variant] ~= nil
end

-- The idle stage: every idle and async reader of this client, a few a frame; finish() when all have written. A reader that raises
-- writes { err = text }. An async reader that never calls finish is written as { err = "timeout" } after 20 seconds.
G.ASYNC_TIMEOUT = 20
local function forClient(id)
    for _, g in ipairs(ns.gapList or {}) do if g.id == id then return (" " .. g.clients .. " "):find(" " .. G.client() .. " ", 1, true) ~= nil end end
    return true -- a reader the list does not know runs, and the manifest test reports it
end
function G.idleIds(late) -- the idle and async readers of this client, in order: the late ones when late is true, else the others
    local out = {}
    for _, id in ipairs(order) do
        local r = readers[id]
        if (r.kind == "idle" or r.kind == "async") and forClient(id) and (G.LATE[id] or false) == (late or false) then out[#out + 1] = id end
    end
    return out
end
function G.lateIds() return G.idleIds(true) end
-- The C gaps (a fresh character): /ctp gaps fresh reads only these.
function G.freshIds()
    local cat = {}
    for _, g in ipairs(ns.gapList or {}) do cat[g.id] = g.cat end
    local out = {}
    -- a reader that may crash the game (G.SOLO true) is left out: /ctp gaps read <id> reads it in a step of its own
    for _, id in ipairs(G.idleIds()) do if cat[id] == "C" and G.SOLO[id] ~= true then out[#out + 1] = id end end
    return out
end
-- ids: only these readers (a part of the collect stage); all of this client's when nil.
function G.idleStage(finish, ids)
    G.refresh()
    local queue = {}
    for _, id in ipairs(ids or G.idleIds()) do if readers[id] then queue[#queue + 1] = readers[id] end end
    local i, pending = 0, 0
    local function maybeDone() if i >= #queue and pending == 0 then local f = finish; finish = nil; if f then say(("gaps: %d idle readings done"):format(#queue)); f() end end end
    local function step()
        if InCombatLockdown() then C_Timer.After(1, step) return end
        for _ = 1, G.IDLE_PER_FRAME do
            i = i + 1
            local r = queue[i]
            if not r then break end
            if r.kind == "idle" then
                local ok, v = pcall(r.fn)
                if not ok then G.fail(r.id, v) elseif v ~= G.WAIT then G.put(r.id, v) end
            else
                pending = pending + 1
                local done = false
                local function fin(v) if done then return end done = true; if v ~= G.WAIT then G.put(r.id, v) end; pending = pending - 1; maybeDone() end
                C_Timer.After(G.ASYNC_TIMEOUT, function() if not done then done = true; G.fail(r.id, "timeout"); pending = pending - 1; maybeDone() end end)
                local ok, err = pcall(r.fn, fin)
                if not ok and not done then done = true; G.fail(r.id, err); pending = pending - 1 end
            end
        end
        if i < #queue then C_Timer.After(0, step) else maybeDone() end
    end
    step()
end

-- Explicit Forever calibration. Keep the original baseline and starter synchronous.
-- Separate commands opt in to higher-volume, timed and widget reads.
local batches = {
    baseline = { "U3", "U7", "U11", "U13", "U14", "S6", "S8", "I15", "I16", "I19", "C4", "C6",
        "H6", "H9", "H12", "M1", "M5", "M6", "M8", "M11", "M12", "M13", "M15", "W1" },
    character = { "U1", "S3", "I14" },
    starter = { "U2", "U4", "U12", "S2", "I12" },
    catalogs = { "M4", "C3", "M3", "M17" },
    bindings = { "C5" },
    slots = { "S1", "S11", "U9" },
    links = { "I20" },
    contracts = { "W19", "W23" },
    panel = { "W24" },
    controls = { "W15" },
    templates = { "W12" },
    tooltip = { "T3" },
    cache = { "I4", "T2" },
    helpers = { "M7" },
    widgets = { "W7", "W11", "W10", "W9" },
    timing = { "M16", "T1", "T4", "P9" },
}
function G.isBatch(name) return batches[name] ~= nil end
function G.startBatch(name)
    if name == "links" and UnitLevel("player") ~= 10 then say("links: requires level 10") return end
    if (name == "starter" or name == "bindings") and UnitLevel("player") ~= 1 then say(name .. ": requires level 1") return end
    local key, build, db, missing = G.charKey(), G.build(), G.db(), {}
    local index = 0
    local function valid(id, v)
        if type(v) ~= "table" or v == G.WAIT or not next(v) or v.err or v.missing == true then return false end
        if id == "H12" then
            if v.loggedIn ~= false then return false end
            for _, field in ipairs({ "meta", "secrets", "gamePad", "createSecureDelegate", "issecretvalue" }) do
                if type(v[field]) ~= "table" or not next(v[field]) then return false end
            end
        end
        if id == "I4" then return type(v.events) == "table" and #v.events >= 2 end
        if id == "I20" then return v.missing == 0 and type(v.samples) == "table" and #v.samples == 18 end
        if id == "U9" then return v.itemIDByGUID and v.itemIDByGUID.v and v.itemIDByGUID.v[1] == 6948 end
        if id == "M7" then return type(v.secureCallFunctionError) == "table" end
        if id == "W10" then return type(v.layouts) == "table" and next(v.layouts) ~= nil end
        return true
    end
    G.refresh()
    local function changed()
        if key == G.charKey() and build == G.build() then return false end
        G.batch = nil
        say(name .. ": build or character changed. Scan stopped")
        return true
    end
    local function step()
        if G.batch ~= step or changed() then return end
        if InCombatLockdown() then C_Timer.After(1, step) return end
        local id
        repeat
            index = index + 1
            id = batches[name][index]
        until not id or not valid(id, db[id] and db[id].v)
        if not id then
            G.batch = nil
            if #missing == 0 then say(name .. ": readings saved in memory. /reload to save")
            else say(name .. ": missing " .. table.concat(missing, " ") .. ". /reload to save other readings") end
            return
        end
        local r = readers[id]
        if r and r.kind == "async" and forClient(id)
            and (not G.SOLO[id] or name == "panel" and id == "W24" or name == "controls" and id == "W15")
            and name ~= "baseline" and name ~= "starter" then
            -- A stop discards this callback. Wait for it to drain before starting
            -- any other reader that might use the same tooltip, timer or event.
            local function done(value)
                if G.pendingBatch ~= done then return end
                G.pendingBatch = nil
                if G.batch ~= step or changed() then return end
                if not valid(id, value) or InCombatLockdown() then
                    G.batch = nil
                    say(name .. ": missing " .. id .. ". Scan stopped")
                    return
                end
                G.put(id, value)
                C_Timer.After(1, step)
            end
            G.pendingBatch = done
            C_Timer.After(G.ASYNC_TIMEOUT, function()
                if G.pendingBatch ~= done then return end
                G.batch, G.pendingBatch = nil, true
                say(name .. ": timeout on " .. id .. ". /reload before continuing")
            end)
            if not pcall(r.fn, done) then done(nil) end
            return
        end
        local value
        if r and r.kind == "idle" and forClient(id) and not G.SOLO[id] then
            local fn = r.fn
            if id == "T3" then fn = G.publicTooltip end
            local ok, result
            if id == "M7" then ok, result = pcall(fn, "refresh") else ok, result = pcall(fn) end
            if ok and valid(id, result) then value = result end
        end
        if value then G.put(id, value) else missing[#missing+1] = id end
        C_Timer.After(1, step)
    end
    G.batch = step
    say(name .. ": reading one group per second. Combat pauses the scan. /ctp gaps stop to pause")
    step()
end

-- Scenes: on from the first v19 /ctp collect (CTProbeDB.gapsScenes), off with /ctp gaps off.
local watched = { U6 = true, I3 = true, I7 = true, I9 = true, I13 = true, I18 = true, W6 = true }
local play = { U8 = true, U10 = true, I10 = true, C7 = true, W17 = true, W18 = true, W22 = true }
local publicChat = { CHAT_MSG_SAY = true, CHAT_MSG_YELL = true, CHAT_MSG_CHANNEL = true, CHAT_MSG_SYSTEM = true }
local sceneFrame, narrow
local installed = {}
function G.scenesOn(focused)
    G.watching = focused and { selected = focused == "selection" and {} or focused == "play" and play or watched } or nil
    if G.hoverUpdate then G.hoverUpdate() end
    if sceneFrame and narrow == focused and focused ~= "play" then return end
    narrow = focused
    if sceneFrame then sceneFrame:UnregisterAllEvents() else sceneFrame = CreateFrame("Frame") end
    if focused == "selection" then
        G.sceneEvents = {}
        sceneFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
        sceneFrame:SetScript("OnEvent", function() if G.watching then G.readSelection() end end)
        return
    end
    local by = {}
    for _, id in ipairs(order) do
        local r = readers[id]
        if r.kind == "scene" and forClient(id) and (not focused or G.watching.selected[id]) then
            if r.spec.setup and not installed[id] then
                local ok, ready = pcall(r.spec.setup)
                installed[id] = ok and ready ~= false
            end
            for _, e in ipairs(r.spec.events or {}) do
                if not focused or id ~= "C7" or publicChat[e] then
                    if not by[e] then
                        by[e] = {}
                        local ok, registered = pcall(sceneFrame.RegisterEvent, sceneFrame, e)
                        if focused == "play" and publicChat[e] and (not ok or registered == false) then
                            say("C7: cannot register " .. e)
                        end
                    end
                    by[e][#by[e] + 1] = r
                end
            end
        end
    end
    if not focused then
        for _, fn in ipairs(sceneHooks) do if not installed[fn] then installed[fn] = pcall(fn) end end
    end
    G.sceneEvents = by
    if focused == "play" then G.chatProgress() end
    sceneFrame:SetScript("OnEvent", function(_, e, ...) G.onScene(e, ...) end)
end
function G.onScene(e, ...)
    if not (CTProbeDB and (G.watching or CTProbeDB.gapsScenes)) then return end
    for _, r in ipairs(G.sceneEvents and G.sceneEvents[e] or {}) do
        local ok, variant, v = pcall(r.spec.read, e, ...)
        if not ok then
            if not G.watching then G.fail(r.id, variant)
            elseif r.id == "U6" then G.friendlyNotice("target reader failed")
            elseif r.id == "C7" and publicChat[e] then G.chatMiss(G.watching, e:sub(10), "reader failed") end
        elseif variant ~= nil then
            G.refresh()
            G.put(r.id, v, variant)
            if G.watching and r.id == "I13" and variant == "quests" and not G.watching.questMenu then
                G.watching.questMenu = true
                say("I13: quest-only menu saved. /reload to write it to disk.")
            end
        end
    end
end
-- A scene a reader drives itself (a hover check, a hooked function): it calls G.sceneRead(id, variant, value).
function G.sceneEnabled(id, variant)
    if G.watching then return G.watching.selected[id] and (id ~= "W6" or variant == "ReputationFrame") end
    return CTProbeDB and CTProbeDB.gapsScenes
end
function G.sceneRead(id, variant, v)
    if G.sceneEnabled(id, variant) then G.put(id, v, variant) end
end

-- A gap whose reading counts as collected only when it holds a case (v20: I17 needs the Edit Mode reading; v21: W13 needs complete = true).
local function observed(rec, key)
    local value = type(rec.v) == "table" and rec.v[key]
    return type(value) == "table" and next(value) ~= nil
end
G.DONE = {
    I3 = function(rec) return observed(rec, "repair") and (G.client() == "era" or observed(rec, "norepair")) end,
    I7 = function(rec)
        return observed(rec, "BANKFRAME_OPENED") and (G.client() == "forever" or observed(rec, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"))
    end,
    I10 = function(rec)
        return observed(rec, "pickup1") and observed(rec, "pickup2") and observed(rec, "putdownEmpty")
            and (G.client() == "era" or observed(rec, "putdownSame"))
    end,
    I18 = function(rec) return observed(rec, "BREATH") end,
    I6 = function(rec)
        local v = rec.v
        return type(v) == "table" and v.complete == true and type(v.items) == "table" and next(v.items) ~= nil
    end,
    I17 = function(rec) return type(rec.v) == "table" and rec.v.open ~= nil end,
    W13 = function(rec) return type(rec.v) == "table" and rec.v.complete == true end,
}
-- The readiness report: what this client still needs, by session step.
local scenesByClient = {
    era = { I13 = { "options" }, C7 = { "SAY" }, U6 = { "dead", "friendly", "hostile", "neutralAttackable" } },
    forever = { I13 = { "options", "quests", "empty" }, C7 = { "SAY", "CHANNEL", "SYSTEM", "YELL" },
        U6 = { "dead", "friendly", "hostile", "neutralAttackable", "player", "tapped" } },
}
local function missingScenes(b, id, scenes)
    local missing = {}
    for _, variant in ipairs(scenes) do
        local found = false
        for _, recs in pairs(b or {}) do
            if recs[id] and observed(recs[id], variant) then found = true; break end
        end
        if not found then missing[#missing + 1] = variant end
    end
    return missing
end
function G.chatProgress()
    if not installed.C7 then say("C7: chat hook unavailable. Repeat /ctp gaps play after login.") return end
    local b = CTProbeDB.gaps and CTProbeDB.gaps[G.build()]
    local missing = missingScenes(b, "C7", scenesByClient[G.client()].C7)
    if #missing == 0 then say("C7: complete. /reload to save when finished.")
    else say("C7: waiting for " .. table.concat(missing, " ") .. " in the first chat window.") end
end
local mainFields = { U1 = "stats", S3 = "specs", S4 = "treeIDs" }
local function collected(g)
    local b = CTProbeDB and CTProbeDB.gaps and CTProbeDB.gaps[G.build()]
    if not b then return false end
    local scenes = scenesByClient[G.client()][g.id]
    if scenes then return #missingScenes(b, g.id, scenes) == 0 end
    local field = g.cat == "C" and G.refreshBuild() and mainFields[g.id]
    for key, recs in pairs(b) do
        local rec = recs[g.id]
        if field then
            if rec and observed(rec, field) then return true end
        elseif rec and (g.cat ~= "C" or key:find("%-1$")) and (not G.DONE[g.id] or G.DONE[g.id](rec)) then return true end
    end
    return false
end
G.collected = collected
function G.report()
    local client = G.client()
    local done, total, byStep, idle, errs, plan = 0, 0, {}, {}, {}, {}
    for _, g in ipairs(ns.gapList or {}) do
        local on = (" " .. g.clients .. " "):find(" " .. client .. " ", 1, true)
        if on and g.source and g.cat ~= "D" and g.cat ~= "X" then
            if g.source == "plan:selftest" then plan[#plan + 1] = g.id
            else
                total = total + 1
                if collected(g) then
                    done = done + 1
                    local b = CTProbeDB.gaps[G.build()]
                    for _, recs in pairs(b) do if recs[g.id] and recs[g.id].err then errs[#errs + 1] = g.id; break end end
                elseif g.step then byStep[g.step] = byStep[g.step] or {}; table.insert(byStep[g.step], g.id)
                else idle[#idle + 1] = g.id end
            end
        end
    end
    say(("gaps: %d of %d collected on this client"):format(done, total))
    if #idle > 0 then say("gaps: not read yet: " .. table.concat(idle, " ")) end
    for _, s in ipairs(ns.gapSteps or {}) do
        if s.step == 12 and byStep[12] and G.refreshBuild() then
            local actions, ids = {}, {}
            for _, id in ipairs(byStep[12]) do
                local action = "level 1, /ctp gaps starter"
                if id == "C5" then action = "level 1 with default keys only, /ctp gaps bindings"
                elseif mainFields[id] then action = "main character, /ctp gaps " .. (id == "S4" and "nodes" or "character") end
                if not ids[action] then actions[#actions + 1] = action; ids[action] = {} end
                table.insert(ids[action], id)
            end
            for _, action in ipairs(actions) do
                say("gaps: step 12, waiting for " .. table.concat(ids[action], " ") .. ": " .. action)
            end
        elseif byStep[s.step] then say(("gaps: step %d%s, waiting for %s: %s"):format(s.step, s.optional and " (optional)" or "", table.concat(byStep[s.step], " "), s.text)) end
    end
    if #errs > 0 then say("gaps: read with an error (kept): " .. table.concat(errs, " ")) end
    if #plan > 0 then say("gaps: the CheckThat self-test plan covers " .. table.concat(plan, " ")) end
    local crashed = CTProbeDB and CTProbeDB.collect and CTProbeDB.collect.crashed
    if type(crashed) == "table" and next(crashed) then
        local names = {}
        for n in pairs(crashed) do names[#names + 1] = n end
        table.sort(names)
        say("gaps: skipped because the game crashed on them: " .. table.concat(names, " "))
    end
    return done, total
end

-- Crash-tolerant parts (V1, V2): a list of function names read in parts of size; after a crash /ctp collect crashed splits the part that
-- was running in two, and a part of one name is skipped and named in the report. st is CTProbeDB.collect; kind names the list.
function G.buildList(names, size, solo)
    local L = { queue = {} }
    local cur, groups, last = nil, {}, {}
    for _, n in ipairs(names()) do
        local s = solo and solo[n]
        if s == true then L.queue[#L.queue + 1] = { n }
        elseif s then
            if not groups[s] then groups[s] = {}; last[#last + 1] = groups[s] end
            table.insert(groups[s], n)
        else
            if not cur or #cur >= size then cur = {}; L.queue[#L.queue + 1] = cur end
            cur[#cur + 1] = n
        end
    end
    for _, part in ipairs(last) do L.queue[#L.queue + 1] = part end
    L.total = #L.queue -- the parts this list makes; a split after a crash adds one
    return L
end
-- solo: names that get a part of their own (true), or share one part per group name, after the others.
function G.listStage(kind, names, size, runPart, solo)
    return function(st, done, again)
        st.lists = st.lists or {}
        local L = st.lists[kind]
        if not L then
            L = G.buildList(names, size, solo)
            st.lists[kind] = L
        end
        st.pos = st.pos or 1 -- the stage has begun: collect names it once, not before each part
        local part = L.queue[1]
        if not part then done() return end
        L.running = true
        say(("collect: %s part reads %s"):format(kind, table.concat(part, " ")))
        runPart(part, L.first == nil, function()
            L.first = false
            L.running = nil
            table.remove(L.queue, 1)
            if L.queue[1] then again() else done() end
        end)
    end
end
-- The game crashed in the part that starts at the stage st.stage names (stage): split the head part of its list in two, or skip it
-- when it is one name. A crash in a list's first part saved no list (the game saves nothing when it crashes), so build makes it here.
-- A stage that is not a list (build is nil) is skipped whole and named in the report.
function G.crashed(st, stage, build)
    if not (st and stage) then return false end
    st.lists = st.lists or {}
    local L = st.lists[stage]
    if not L and build then L = build(); st.lists[stage] = L end
    if not L then
        st.crashed = st.crashed or {}
        st.crashed[stage] = "stage"
        st.skip = st.skip or {}
        st.skip[stage] = true
        say(("collect: the %s stage is skipped: the game crashed in it"):format(stage))
        return true
    end
    local part = L.queue and L.queue[1]
    if not part then return false end
    if #part == 1 then
        st.crashed = st.crashed or {}
        st.crashed[part[1]] = stage
        table.remove(L.queue, 1)
        say(("collect: %s is skipped: the game crashed on it"):format(part[1]))
    else
        local half = math.ceil(#part / 2)
        local a, b = {}, {}
        for i, n in ipairs(part) do if i <= half then a[#a + 1] = n else b[#b + 1] = n end end
        L.queue[1] = a
        table.insert(L.queue, 2, b)
        L.total = (L.total or #L.queue - 1) + 1
        say(("collect: the %s part that crashed runs again in two halves of %d and %d"):format(stage, #a, #b))
    end
    L.running = nil
    return true
end

function G.command(arg)
    if arg == "" or arg == "status" then G.report()
    elseif arg == "on" then CTProbeDB.gapsScenes = true; G.scenesOn(); say("gaps: scenes on")
    elseif arg == "off" then
        G.watching = nil
        CTProbeDB.gapsScenes = nil
        if G.hoverUpdate then G.hoverUpdate() end
        say("gaps: scenes off")
    elseif arg == "idle" then G.idleStage(function() G.report() end)
    elseif arg == "fresh" then -- a new level 1 character: only the C gaps, in one go
        G.watching = nil
        CTProbeDB.gapsScenes = nil
        G.idleStage(function() say("gaps: fresh character readings done; /reload to save") end, G.freshIds())
    elseif arg:match("^read %S+$") then -- one reader, by its gap id
        local id = arg:match("^read (%S+)$"):upper()
        if not readers[id] or not forClient(id) or readers[id].kind == "scene" then say(("gaps: %s is not a reader of this client"):format(id)) return end
        G.idleStage(function()
            if id == "W13" then return end -- Reports completion, partial progress or enumeration failure itself.
            say(("gaps: %s read; /reload to save"):format(id))
        end, { id })
    else say("gaps: /ctp gaps (status), on, off, idle, fresh, read <id>") end
end
-- At login: the scenes come back on when a v19 collect turned them on.
function G.loaded()
    if not CTProbeDB then return end
    pcall(G.rebuildStatus)
    if CTProbeDB.gapsScenes then G.scenesOn() end
    -- the level and race can still be unknown at ADDON_LOADED on a cold login: build the status again at PLAYER_LOGIN
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        pcall(G.rebuildStatus); pcall(self.UnregisterAllEvents, self)
        -- during a session the readers of saved state (G.AFTER_RELOAD) read again after each login, until they are collected
        if not CTProbeDB.gapsScenes then return end
        local ids = {}
        for _, id in ipairs(G.AFTER_RELOAD) do if readers[id] and forClient(id) and not G.has(id) then ids[#ids + 1] = id end end
        if #ids > 0 and C_Timer and C_Timer.After then C_Timer.After(2, function() G.idleStage(function() end, ids) end) end
    end)
end
