-- Group finder listings, battleground queues, duels and summons on the shared offline server (#1141, tools/server-rules/finder.md).
-- Written new for CheckThat. No emulator code is copied or translated.
-- The server keeps st.server.mine.listing, .queues, .duel and .summon, and the listings of other players in st.server.world.listings. The client keeps
-- S.lfg, S.pvp.queues, S.player.summon and the duel of ctx.state, what it heard of. Only the arrival after a summon has a recorded order (Forever). Every other
-- order is assumed (gap R8).
-- S is the state of tests/fake_character.lua. d holds its functions of the game, k its helpers.
return function(st, client, d, k)
    local S = setmetatable({}, { __index = function(_, key) return k.state()[key] end, __newindex = function(_, key, v) k.state()[key] = v end })
    local srv, forever = st.server, client == "forever"
    local fire = k.fire
    -- The time to answer an invitation to a battleground differs by source: 80 s on the 1.12 servers, 90 s on the modern one.
    local ENTER, SUMMON, COUNTDOWN, RETURN = forever and 90 or 80, 120, 3, 10
    local DESERTER = 26013
    local function screen() return st.capi.get() end -- the duel is in ctx.state, not in ctx.character
    local function me() return (d.UnitName("player")) end
    local function copy(t) local c = {}; for key, v in pairs(t or {}) do c[key] = v end; return c end
    local function text(key, ...) local t = _G[key] or key; return select("#", ...) > 0 and t:format(...) or t end
    local function say(key, ...) fire("CHAT_MSG_SYSTEM", k.payload(text(key, ...))) end
    local function later(seconds, fn) _G.C_Timer.After(seconds, fn) end
    local function alive() return not (S.player.dead or S.player.ghost) end
    local function set(list) local out = { ["ignored-silently"] = true }; for name in list:gmatch("%S+") do out[name] = true end; return out end
    local function check(kind, names, args)
        for key in pairs(args) do
            if not (" " .. names .. " "):find(" " .. tostring(key) .. " ", 1, true) then error(kind .. " has an unknown key " .. tostring(key) .. " (" .. names:gsub(" ", ", ") .. ")", 0) end
        end
        return copy(args)
    end
    -- names are the keys that a test can give. by = "other": another player can send it. by = "server": the server starts it.
    local function define(kind, line, names, failures, flow)
        local stage, args = flow.stage, flow.args or function() end
        flow.failures, flow.line, flow.done = set(failures), line, flow.done or "done"
        flow.accepted = flow.accepted or function() end
        flow.stage = function(_, p) st.adoptMeetings(); return stage(p) end
        if flow.by == "other" then
            flow.direct = function(given, who)
                local p = check(kind, names, given)
                if st.sameName(who, me()) then error(kind .. ": name another player. The player's own request comes from the addon", 0) end
                st.adoptMeetings()
                args(p, who)
                p.who = who
                return srv.send(kind, p, given, who, true)
            end
        elseif flow.by == "server" then
            flow.world = function(given) st.adoptMeetings(); local p = check(kind, names, given); args(p); return p end
        end
        srv.define(kind, flow)
    end
    local function send(kind, p, by) srv.send(kind, p, copy(p), by) end
    -- The screen of a change of the map. apply changes the place while the client is not in the world.
    local function travel(apply, event)
        fire("LOADING_SCREEN_ENABLED")
        fire("PLAYER_LEAVING_WORLD")
        apply()
        if event then fire(event) end
        fire("PLAYER_ENTERING_WORLD", false, false)
        fire("ZONE_CHANGED_NEW_AREA")
        fire("LOADING_SCREEN_DISABLED")
    end

    -- ===== the group finder =====
    local function listings() srv.world.listings = srv.world.listings or {}; return srv.world.listings end
    local function lfg() S.lfg = S.lfg or {}; return S.lfg end
    local function shownResult(id) for i, r in ipairs(lfg().results or {}) do if r.searchResultID == id then return r, i end end end
    local function resultOf(who, l)
        return { searchResultID = l.id, activityIDs = copy(l.activities), name = l.name or "", comment = l.comment or "", leaderName = who, numMembers = l.members or 1,
            members = { { name = who, isLeader = true } }, isDelisted = l.gone == true, served = true }
    end
    local function tellResult(p)
        local r, i = shownResult(p.listing.id)
        if r and r.served then
            lfg().results[i] = resultOf(p.who, p.listing)
            fire("LFG_LIST_SEARCH_RESULT_UPDATED", p.listing.id)
        end
    end
    define("finderlist", "finder", "activities name comment members otherFaction", "no-listing", {
        by = "other", done = "listed",
        args = function(p) if type(p.activities) ~= "table" or #p.activities == 0 then error("finderlist needs activities, a list of activity IDs", 0) end end,
        stage = function(p) if p.update and not srv.mine.listing then return "no-listing" end end,
        accepted = function(p)
            if p.who then
                local world, old = srv.world, listings()[p.who]
                if not old then
                    repeat world.listingID = (world.listingID or 1000) + 1 until not shownResult(world.listingID)
                end
                p.listing = { id = old and old.id or world.listingID, activities = p.activities, name = p.name, comment = p.comment, members = p.members, otherFaction = p.otherFaction }
                listings()[p.who] = p.listing
                return
            end
            p.created = srv.mine.listing == nil -- a second post replaces the first
            srv.mine.listing, p.entry.served = p.entry, true
        end,
        commit = function(p)
            if p.who then return end
            p.entry.heard = true
            lfg().activeEntry = copy(p.entry)
        end,
        events = function(p) if p.who then tellResult(p) else fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", p.created) end end,
    })
    local function delist() srv.mine.listing = nil end
    local function unlisted() lfg().activeEntry, lfg().applicants = nil, nil end
    define("finderremove", "finder", "", "no-listing", {
        by = "other", done = "removed",
        stage = function(p)
            p.listing = listings()[p.who or ""]
            if not (p.who and p.listing or not p.who and srv.mine.listing) then return "no-listing" end
        end,
        accepted = function(p)
            if not p.who then return delist() end
            listings()[p.who], p.listing.gone = nil, true
        end,
        commit = function(p) if not p.who then unlisted() end end,
        events = function(p) if p.who then tellResult(p) else fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false) end end,
    })
    -- The server ends the listing: after its time, or when the group is full.
    local ENDS = { timeout = "LFG_LIST_ENTRY_EXPIRED_TIMEOUT", full = "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS" }
    define("finderend", "finder", "reason", "no-listing", {
        by = "server", done = "removed",
        args = function(p) p.reason = p.reason or "timeout"; if not ENDS[p.reason] then error("finderend: reason is timeout or full", 0) end end,
        stage = function() if not srv.mine.listing then return "no-listing" end end,
        accepted = delist,
        commit = unlisted,
        events = function(p) fire(ENDS[p.reason]); fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false) end,
    })
    function st.groupFull() if srv.mine.listing or S.lfg and S.lfg.activeEntry then send("finderend", { reason = "full" }, "server") end end
    define("findersearch", "finder", "", "failed", {
        done = "found",
        stage = function(p)
            if lfg().searchFailure then return "failed" end
            local wanted, found = {}, {}
            for _, id in ipairs(p.activities) do if type(id) == "number" and id == id then wanted[id] = true end end
            for who, l in pairs(listings()) do
                local fits = false
                for _, id in ipairs(l.activities) do
                    if next(wanted) == nil or wanted[id] then fits = true end -- the client leaves out the other categories
                end
                if fits and (not l.otherFaction or p.crossFaction) then found[#found + 1] = resultOf(who, l) end
            end
            table.sort(found, function(a, b) return a.searchResultID < b.searchResultID end)
            p.found = found
        end,
        commit = function(p)
            local l, rows = lfg(), {}
            for _, r in ipairs(l.results or {}) do if not r.served then rows[#rows + 1] = r end end
            for _, r in ipairs(p.found) do rows[#rows + 1] = r end
            l.results = rows
        end,
        events = function(p) p.show() end,
        failed = function(_, result)
            local reason = lfg().searchFailure
            if result == "failed" then fire("LFG_LIST_SEARCH_FAILED", type(reason) == "string" and reason or nil) end
        end,
    })

    -- ===== the queue of a battleground =====
    local function queues() srv.mine.queues = srv.mine.queues or {}; return srv.mine.queues end
    local function most() return (S.pvp or {}).queueLimit or _G.MAX_BATTLEFIELD_QUEUES or 3 end
    local function show(slot, q)
        S.pvp = S.pvp or {}
        S.pvp.snapshotTime = S.pvp.snapshotTime or st.now
        S.pvp.queues = S.pvp.queues or {}
        local row = q and copy(q) or nil
        if q then
            if q.since then row.joinedMS = math.floor((q.since - S.pvp.snapshotTime) * 1000 + 0.5) end
            if q.due then row.portSeconds = q.due - S.pvp.snapshotTime end
        end
        S.pvp.queues[slot] = row
    end
    -- live is the queue that the server keeps. The client is shown it as it was when the server answered.
    local function reveal(p) p.live.heard = true; show(p.slot, p.queue) end
    local function deserterAura()
        for i, a in ipairs(S.auras.player or {}) do if a.spellId == DESERTER and (not a.expires or a.expires == 0 or a.expires > st.now) then return a, i end end
    end
    local function deserter() return srv.mine.deserter ~= nil and srv.mine.deserter.ends > st.now or deserterAura() ~= nil end
    local function fade() -- the client drops an aura when its time is over
        local mark = srv.mine.deserter
        if not mark then return end
        later(math.max(0, mark.ends - st.now), function()
            if srv.mine.deserter ~= mark then return end
            srv.mine.deserter = nil
            for i, a in ipairs(S.auras.player or {}) do if a.spellId == DESERTER and a.expires == mark.ends then table.remove(S.auras.player, i); fire("UNIT_AURA", "player", { isFullUpdate = true }) break end end
        end)
    end
    -- The older servers tell a failed join in the chat, the modern client as an error.
    local function tellJoin(key)
        if not key then return end
        if forever then srv.sayError(key) else fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", k.payload(text(key))) end
    end
    local JOIN = { deserter = "ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS", ["queues-full"] = forever and "ERR_BATTLEGROUND_TOO_MANY_QUEUES" or nil,
        ["group-too-large"] = "ERR_GROUP_JOIN_BATTLEGROUND_TOO_MANY", ["member-offline"] = "ERR_LFG_MEMBERS_NOT_PRESENT",
        ["mixed-levels"] = "ERR_BATTLEGROUND_JOIN_RANGE_INDEX", ["member-queued"] = "ERR_BATTLEGROUND_DUPE_QUEUE",
        ["member-deserter"] = "ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS", ["member-queues-full"] = "ERR_BATTLEGROUND_TOO_MANY_QUEUES" }
    define("bgjoin", "battleground", "", "unknown-battleground in-battleground no-bracket deserter already-queued queues-full not-in-group group-too-large member-offline mixed-levels member-queued member-deserter member-queues-full" .. (forever and " not-leader" or ""), {
        done = "queued",
        stage = function(p)
            local r, level, slot = p.row, S.player.level or d.UnitLevel("player"), nil
            if not r then return "unknown-battleground" end
            if srv.mine.inside then return "in-battleground" end
            if level < (r.minLevel or 0) or level > (r.maxLevel or math.huge) then return "no-bracket" end
            if p.group then
                local g = srv.mine.group
                if not g or #g.members == 0 then return "not-in-group" end
                if forever and g.leader ~= me() then return "not-leader" end
                if r.teamSize and #g.members > r.teamSize then return "group-too-large" end
                for _, m in ipairs(g.members) do if m.offline then return "member-offline" end end
                for _, m in ipairs(g.members) do
                    local n = m.name ~= me() and m.rec and m.rec.level
                    if n and (n < (r.minLevel or 0) or n > (r.maxLevel or math.huge)) then return "mixed-levels" end
                end
            end
            if deserter() then return p.group and "member-deserter" or "deserter" end
            for i = most(), 1, -1 do
                local q = queues()[i]
                if not q then slot = i elseif q.queueID == p.id then return p.group and "member-queued" or "already-queued" end
            end
            if not slot then return p.group and "member-queues-full" or "queues-full" end
            p.slot = slot
        end,
        accepted = function(p)
            local r = p.row
            p.live = { status = "queued", kind = "bg", queueID = p.id, mapName = r.name, mapID = r.mapID, instanceID = (r.instances or {})[p.instance], joinAsGroup = p.group, asGroup = p.group,
                minLevel = r.minLevel, maxLevel = r.maxLevel, teamSize = r.teamSize, estimatedWaitMS = r.estimatedWaitMS, since = st.now, served = true }
            queues()[p.slot], p.queue = p.live, copy(p.live)
        end,
        commit = reveal,
        events = function(p)
            if p.group and not forever then fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", k.payload(text("ERR_GROUP_JOIN_BATTLEGROUND_S", p.row.name))) end
            fire("UPDATE_BATTLEFIELD_STATUS", p.slot)
        end,
        failed = function(_, result) tellJoin(JOIN[result]) end,
    })
    local function slotOf(kind, p) p.slot = p.slot or 1; if type(p.slot) ~= "number" then error(kind .. ": slot is the number of the queue", 0) end end
    local function clearSlot(p) show(p.slot, nil) end
    local function tellSlot(p) fire("UPDATE_BATTLEFIELD_STATUS", p.slot) end
    local function watch(slot, q) -- an invitation that nobody answers ends
        later(math.max(0, q.due - st.now), function() if queues()[slot] == q and q.status == "confirm" then send("bgexpire", { slot = slot }, "server") end end)
    end
    define("bginvite", "battleground", "slot seconds", "not-queued", {
        by = "server", done = "invited",
        args = function(p) slotOf("bginvite", p); if p.seconds ~= nil and (type(p.seconds) ~= "number" or p.seconds <= 0) then error("bginvite: seconds is the time to answer", 0) end end,
        stage = function(p) local q = queues()[p.slot]; if not q or q.status ~= "queued" then return "not-queued" end end,
        accepted = function(p)
            local q = queues()[p.slot]
            q.status, q.due = "confirm", st.now + (p.seconds or ENTER)
            p.live, p.queue = q, copy(q)
            watch(p.slot, q)
        end,
        commit = reveal,
        events = tellSlot,
    })
    define("bgexpire", "battleground", "slot", "not-invited", {
        by = "server", done = "removed", args = function(p) slotOf("bgexpire", p) end,
        stage = function(p) local q = queues()[p.slot]; if not q or q.status ~= "confirm" then return "not-invited" end end,
        accepted = function(p) queues()[p.slot] = nil end,
        commit = clearSlot, events = tellSlot,
    })
    -- The place outside waits in back until the player leaves.
    local function enter(inside)
        S.instance = { type = "pvp", name = inside.name, instanceID = inside.instanceID, maxPlayers = inside.maxPlayers, served = true }
        if not inside.mapID or S.location and S.location.mapID == inside.mapID then return end
        inside.back = inside.back or S.location
        srv.quietly(function() st.character.set({ location = { mapID = inside.mapID, zone = inside.name } }) end)
    end
    local function leave(inside)
        S.instance = nil
        if inside and inside.back then S.location = inside.back end
    end
    local REMOVES = { deserter = true, ["level-too-high"] = true }
    define("bgenter", "battleground", "", "not-queued no-invitation expired deserter level-too-high", {
        done = "entered",
        stage = function(p)
            local q = queues()[p.slot]
            if not q then return "not-queued" end
            if q.status ~= "confirm" then return "no-invitation" end
            if st.now > q.due then return "expired" end
            if deserter() then return "deserter" end
            if (S.player.level or d.UnitLevel("player")) > (q.maxLevel or math.huge) then return "level-too-high" end
        end,
        refused = function(p, result) if REMOVES[result] and p.slot then p.live, queues()[p.slot] = queues()[p.slot], nil end end,
        accepted = function(p)
            local q = queues()[p.slot]
            for i, other in pairs(copy(queues())) do if other.status == "active" then queues()[i], p.left = nil, i end end
            q.status, q.due = "active", nil
            p.live, p.queue = q, copy(q)
            srv.mine.inside = { type = "pvp", name = q.mapName or "", instanceID = q.instanceID, maxPlayers = q.teamSize, mapID = q.mapID, back = srv.mine.inside and srv.mine.inside.back, served = true }
            p.inside = srv.mine.inside
        end,
        commit = function(p)
            if p.left then show(p.left, nil) end
            reveal(p)
            p.inside.heard = true
            p.revived = not alive()
            if p.revived then st.revived(p, nil, 0.5) end
            if S.location then S.location.taxi = nil end
        end,
        events = function(p)
            if p.revived then st.tellLife(p) end
            if p.left then fire("UPDATE_BATTLEFIELD_STATUS", p.left) end
            tellSlot(p)
            travel(function() enter(p.inside) end, "PLAYER_ENTERING_BATTLEGROUND")
        end,
        failed = function(p, result)
            local row = p.live and S.pvp and (S.pvp.queues or {})[p.slot]
            if not row or row.queueID ~= p.live.queueID or row.since ~= p.live.since then return end -- the slot has a newer queue
            show(p.slot, nil)
            if result == "deserter" then tellJoin(JOIN.deserter) end
            tellSlot(p)
        end,
    })
    define("bgleave", "battleground", "", "not-queued", {
        done = "left",
        stage = function(p) local q = queues()[p.slot]; if not q or q.status == "active" then return "not-queued" end end,
        accepted = function(p) queues()[p.slot] = nil end,
        commit = clearSlot, events = tellSlot,
    })
    define("bgexit", "battleground", "", "not-in-battleground in-combat", {
        done = "left",
        stage = function(p)
            if not srv.mine.inside then return "not-in-battleground" end
            for i, q in pairs(queues()) do if q.status == "active" then p.slot = i end end
            p.over = d.GetBattlefieldWinner() ~= nil
            if S.player.combat and not p.over then return "in-combat" end
        end,
        accepted = function(p)
            if p.slot then queues()[p.slot] = nil end
            p.inside, srv.mine.inside = srv.mine.inside, nil
            -- The rules give no length that was read from a source. 15 minutes is assumed (gap R8).
            if not p.over then p.mark = { ends = st.now + 900 }; srv.mine.deserter = p.mark end
        end,
        commit = function(p)
            if p.over then return end
            p.mark.heard = true
            local id, list = 0, S.auras.player or {}
            S.auras.player = list
            for _, auras in pairs(S.auras) do for _, a in ipairs(auras) do id = math.max(id, a.instanceID or 0) end end
            list[#list + 1] = { instanceID = id + 1, spellId = DESERTER, name = "Deserter", harmful = true, duration = 900, expires = p.mark.ends }
            fade()
        end,
        events = function(p)
            p.leave()
            if not p.over then fire("UNIT_AURA", "player", { isFullUpdate = true }) end
            travel(function() leave(p.inside) end)
        end,
    })

    -- ===== a duel =====
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function unit(name)
        if d.UnitExists(name) then return name end
        for _, token in ipairs(TOKENS) do if d.UnitName(token) and st.sameName(d.UnitName(token), name) then return token end end
    end
    local function running(duel) return duel ~= nil and duel.startAt ~= nil and st.now >= duel.startAt end
    local function ignores(name) local fn = _G.C_FriendList and _G.C_FriendList.IsIgnored; return fn ~= nil and fn(name) == true end
    local function theirs(p) local duel = srv.mine.duel; return duel and (not p.who or st.sameName(p.who, duel.with)) and duel or nil end
    local function showDuel(duel)
        screen().duel = { name = duel.with, target = duel.target, guid = duel.guid, level = duel.level, toTheDeath = duel.toTheDeath, accepted = duel.startAt and true or nil,
            outOfBounds = duel.out and true or nil, served = true }
    end
    define("duelask", "duel", "toTheDeath level", "bad-target out-of-range target-dueling already-dueling no-dueling-here", {
        by = "other", done = "asked",
        args = function(p) if p.toTheDeath and forever then error("duelask: a duel to the death is only on Era", 0) end end,
        stage = function(p)
            if srv.mine.inside or S.instance and S.instance.type and S.instance.type ~= "none" then return "no-dueling-here" end
            if p.who then
                if srv.mine.duel then return "target-dueling" end
                if ignores(p.who) then return "ignored-silently" end
                p.with = p.who
            else
                local token = unit(p.target)
                if not token or not d.UnitIsPlayer(token) or st.sameName(d.UnitName(token), me()) or not d.UnitIsConnected(token) then return "bad-target" end
                if srv.mine.duel then return "already-dueling" end
                p.with, p.level = d.UnitName(token), d.UnitLevel(token)
            end
        end,
        accepted = function(p)
            p.duel = { with = p.with, by = p.who or me(), target = not p.who and p.with or nil, toTheDeath = p.toTheDeath, level = p.level }
            srv.mine.duel = p.duel
        end,
        commit = function(p)
            local token = unit(p.with)
            p.duel.guid, p.duel.heard = token and d.UnitGUID(token) or nil, true
            showDuel(p.duel)
        end,
        events = function(p)
            if p.who then fire(p.toTheDeath and "DUEL_TO_THE_DEATH_REQUESTED" or "DUEL_REQUESTED", p.who) else say("ERR_DUEL_REQUESTED") end
        end,
        failed = function(p, result)
            if p.who then return end
            -- The modern server asks first if the target can duel, and then casts nothing.
            srv.sayError(result == "target-dueling" and not forever and "SPELL_FAILED_TARGET_DUELING" or result == "no-dueling-here" and "SPELL_FAILED_NO_DUELING"
                or result == "bad-target" and "SPELL_FAILED_BAD_TARGETS" or result == "out-of-range" and "SPELL_FAILED_OUT_OF_RANGE")
        end,
    })
    define("duelanswer", "duel", "", "no-duel own-challenge already-started", {
        by = "other", done = "accepted",
        stage = function(p)
            local duel = theirs(p)
            if not duel then return "no-duel" end
            if st.sameName(duel.by, p.who or me()) then return "own-challenge" end
            if duel.startAt then return "already-started" end
        end,
        accepted = function(p) srv.mine.duel.startAt = st.now + COUNTDOWN; p.duel = srv.mine.duel end,
        commit = function() if screen().duel then screen().duel.accepted = true end end,
        events = function(p)
            say("DUEL_COUNTDOWN", COUNTDOWN)
            for i = 1, COUNTDOWN - 1 do later(i, function() if srv.mine.duel == p.duel then say("DUEL_COUNTDOWN", COUNTDOWN - i) end end) end
        end,
    })
    -- winner and loser are names. Without them nobody wins.
    local function finish(p)
        fire("DUEL_FINISHED")
        if p.hurt then fire("UNIT_HEALTH", "player"); if not forever then fire("UNIT_HEALTH_FREQUENT", "player") end end
        if p.winner then say(p.fled and "DUEL_WINNER_RETREAT" or "DUEL_WINNER_KNOCKOUT", p.winner, p.loser) else say("ERR_DUEL_CANCELLED") end
    end
    define("duelcancel", "duel", "", "no-duel", {
        by = "other", done = "ended",
        stage = function(p)
            local duel = theirs(p)
            if not duel then return "no-duel" end
            if running(duel) then
                p.loser = p.who or me()
                p.winner = p.who and me() or duel.with
            end
        end,
        accepted = function() srv.mine.duel = nil end,
        commit = function() screen().duel = nil end,
        events = finish,
    })
    define("duelend", "duel", "winner fled", "no-duel", {
        by = "server", done = "ended",
        args = function(p) if type(p.winner) ~= "string" then error("duelend needs winner, the name of the one who won", 0) end end,
        stage = function(p)
            local duel = srv.mine.duel
            if not (running(duel) or duel and p.flight) then return "no-duel" end
            local mine = st.sameName(p.winner, me())
            if not mine and not st.sameName(p.winner, duel.with) then return "no-duel" end
            p.winner, p.loser = mine and me() or duel.with, mine and duel.with or me()
            p.hurt = not mine and not p.fled
        end,
        accepted = function() srv.mine.duel = nil end,
        commit = function(p)
            screen().duel = nil
            if p.hurt then S.player.health = 1 end -- the loser stays at 1 health
        end,
        events = finish,
    })
    -- A death by someone else ends the duel without a winner.
    function st.duelDies()
        st.adoptMeetings()
        local had = srv.mine.duel ~= nil
        srv.mine.duel, screen().duel = nil, nil
        return had
    end
    local function watchRange(duel)
        local ends = duel.out
        later(math.max(0, ends - st.now), function() if srv.mine.duel == duel and duel.out == ends then send("duelend", { winner = duel.with, fled = true }, "server") end end)
    end
    define("duelrange", "duel", "out", "no-duel", {
        by = "server", done = "told",
        args = function(p) if type(p.out) ~= "boolean" then error("duelrange needs out = true or false", 0) end end,
        stage = function(p)
            local duel = srv.mine.duel
            if not running(duel) or (duel.out ~= nil) ~= not p.out then return "no-duel" end
        end,
        accepted = function(p)
            local duel = srv.mine.duel
            duel.out = p.out and st.now + RETURN or nil
            if duel.out then watchRange(duel) end
        end,
        commit = function(p) if screen().duel then screen().duel.outOfBounds = p.out end end,
        events = function(p) fire(p.out and "DUEL_OUTOFBOUNDS" or "DUEL_INBOUNDS") end,
    })

    -- ===== a summon =====
    local function showSummon(offer) S.player.summon = { timeLeft = offer.due - st.now, expires = offer.due, summoner = offer.by, areaName = offer.area, reason = 0, served = true } end
    define("summon", "summon", "by area far location seconds", "", {
        by = "server", done = "offered",
        args = function(p)
            if type(p.by) ~= "string" or p.by == "" then error("summon needs by, the name of the one who summons", 0) end
            if p.location ~= nil and type(p.location) ~= "table" then error("summon: location is what ctx.character takes, such as { zone = \"Orgrimmar\" }", 0) end
            p.area = p.area or p.location and p.location.zone or ""
        end,
        stage = function() end,
        accepted = function(p) p.offer = { by = p.by, area = p.area, far = p.far ~= false, location = p.location, due = st.now + (p.seconds or SUMMON) }; srv.mine.summon = p.offer end,
        commit = function(p) p.offer.heard = true; showSummon(p.offer) end,
        events = function() fire("INCOMING_SUMMON_CHANGED", "player"); fire("CONFIRM_SUMMON", 0, false) end,
    })
    define("summonanswer", "summon", "", "no-summon expired player-dead in-combat", {
        done = "answered",
        stage = function(p)
            local offer = srv.mine.summon
            if not alive() then return "player-dead" end
            if S.player.combat then return "in-combat" end
            if not offer then return "no-summon" end
            if p.accept and st.now > offer.due then return "expired" end
        end,
        accepted = function(p)
            local offer = srv.mine.summon
            srv.mine.summon = nil
            local duel = srv.mine.duel
            if p.accept and offer.far and duel then send("duelend", { winner = duel.with, fled = true, flight = true }, "server") end -- also before the fight starts
            if p.accept then send("summonarrive", { far = offer.far, location = offer.location }, "server") end
        end,
        -- The offer stays, so the client can answer again. What the real client shows then is not measured (gap R8).
        failed = function(p, result)
            if (result == "in-combat" or result == "player-dead") and p.row == S.player.summon then p.row.reply = nil end
        end,
    })
    -- Recorded on Forever from ConfirmSummon to the event: 2.88 s for a far place, 0.62 s within one zone. The request itself takes 0.1 s of that.
    define("summonarrive", "travel", "far location", "", {
        by = "server", done = "arrived", at = "ZONE_CHANGED_NEW_AREA",
        wait = function(p) return p.far == false and 0.52 or 2.78 end,
        order = function(p) return p.far == false and "near" or "far" end,
        stage = function() end,
        commit = function(p)
            if p.location then srv.quietly(function() st.character.set({ location = p.location }) end) end
            if S.location then S.location.taxi = nil end -- a flight stops
        end,
        events = function(p)
            if p.far ~= false then fire("PLAYER_ENTERING_WORLD", false, false) end
            fire("ZONE_CHANGED_NEW_AREA")
        end,
    })

    -- What ctx.character set is new to the server. The rows that the server made carry served = true.
    function st.adoptMeetings()
        if st.adoptGroup then st.adoptGroup() end
        local mine, entry = srv.mine, S.lfg and S.lfg.activeEntry
        if entry and not entry.served then
            entry.served, entry.heard = true, true
            mine.listing = copy(entry)
        elseif not entry and mine.listing and mine.listing.heard then mine.listing = nil end
        local shown = S.pvp and S.pvp.queues or {}
        for slot = 1, most() do
            local row, q = shown[slot], queues()[slot]
            if row and (row.status or "none") == "none" then row = nil end
            if row and not row.served then
                row.served = true
                row.since = (S.pvp.snapshotTime or st.now) + (row.joinedMS or 0) / 1000
                q = copy(row)
                queues()[slot], q.heard = q, true
                if q.status == "confirm" then
                    q.due = row.portSeconds and (S.pvp.snapshotTime or st.now) + row.portSeconds or st.now + ENTER
                    watch(slot, q)
                end
            elseif not row and q and q.heard then queues()[slot] = nil end
        end
        local instance = S.instance and S.instance.type == "pvp" and S.instance or nil
        if instance and not instance.served then
            instance.served = true
            mine.inside = { type = "pvp", name = instance.name or "", instanceID = instance.instanceID, maxPlayers = instance.maxPlayers, served = true, heard = true }
        elseif not instance and mine.inside and mine.inside.heard then mine.inside = nil end
        if mine.deserter and mine.deserter.heard and not deserterAura() then mine.deserter = nil end
        local duel, summon = screen().duel, S.player.summon
        if duel and duel.name and not duel.served then
            duel.served = true
            mine.duel = { with = duel.name, by = duel.name, guid = duel.guid, toTheDeath = duel.toTheDeath, level = duel.level, startAt = duel.accepted and st.now or nil, heard = true }
        elseif not duel and mine.duel and mine.duel.heard then mine.duel = nil end
        if summon and not summon.served and not summon.reply and summon.expires > st.now then
            summon.served = true
            mine.summon = { by = summon.summoner, area = summon.areaName, far = true, due = summon.expires, heard = true }
        elseif not summon and mine.summon and mine.summon.heard then mine.summon = nil end
    end
    -- A reload shows again what the server keeps. A logout ends it, except the match in a battleground. The client loses what the server no longer has.
    srv.flows.finderlist.start = function()
        local mine = srv.mine
        if srv.world.loggedOut then
            mine.listing, mine.duel, mine.summon = nil, nil, nil
            for slot, q in pairs(copy(mine.queues)) do if q.status ~= "active" then mine.queues[slot] = nil end end
        end
        local l = S.lfg
        if mine.listing then lfg().activeEntry = copy(mine.listing) elseif l and l.activeEntry and l.activeEntry.served then unlisted() end
        for i = #(l and l.results or {}), 1, -1 do if l.results[i].served then table.remove(l.results, i) end end -- a new client has not searched yet
        for slot = 1, most() do
            local q, row = queues()[slot], S.pvp and (S.pvp.queues or {})[slot]
            if q then
                q.heard = true
                show(slot, q)
                if q.status == "confirm" then watch(slot, q) end
            elseif row and row.served then show(slot, nil) end
        end
        if mine.inside then mine.inside.heard = true; enter(mine.inside) elseif S.instance and S.instance.served then S.instance = nil end
        fade()
        if mine.duel then
            mine.duel.heard = true
            showDuel(mine.duel)
            if mine.duel.out then watchRange(mine.duel) end
        elseif screen().duel and screen().duel.served then screen().duel = nil end
        if mine.summon and mine.summon.due > st.now then mine.summon.heard = true; showSummon(mine.summon)
        elseif S.player.summon and S.player.summon.served then S.player.summon, mine.summon = nil, nil end
    end

    -- ===== the functions of the game =====
    -- With the server option each request goes out. Without it the older model answers, as before.
    function st.sendListing(entry, update) send("finderlist", { entry = entry, update = update or nil }) end
    function st.sendDuel(kind, target, toTheDeath)
        if kind ~= "duelask" then return send(kind, {}) end
        if type(target) == "number" then target = tostring(target) end
        if target == nil or target == "" then target = "target" end
        if type(target) ~= "string" then return end
        send(kind, { target = target, toTheDeath = not forever and toTheDeath == true or nil })
    end
    local function request(name, fn)
        local older = d[name]
        if not older then return end
        d[name] = function(...)
            if srv.on then st.adoptMeetings(); return fn(older, ...) end
            return older(...)
        end
    end
    request("C_LFGList.RemoveListing", function() send("finderremove", {}) end)
    request("C_LFGList.Search", function(older, category, filter, preferred, languages, crossFaction, advanced, activities)
        local p = { category = category, crossFaction = crossFaction, activities = type(activities) == "table" and activities or {} }
        local shown = copy(p)
        p.show = function() older(category, filter, preferred, languages, crossFaction, advanced, activities) end
        srv.send("findersearch", p, shown)
    end)
    request("C_PvP.JoinBattlefield", function(_, id, group, instance)
        local row
        for _, r in ipairs((S.pvp or {}).battlegrounds or {}) do if r.battlegroundID == id then row = r end end
        if row and (row.canQueue == false or row.canEnter == false or group and row.groupsAllowed == false) then return end
        srv.send("bgjoin", { id = id, group = group == true or nil, instance = instance, row = row }, { id = id, group = group == true or nil, instance = instance })
    end)
    request("AcceptBattlefieldPort", function(older, slot, accept)
        if accept ~= true and accept ~= 1 and accept ~= false and accept ~= nil and accept ~= 0 then return older(slot, accept) end
        local yes = accept == true or accept == 1
        send(yes and "bgenter" or "bgleave", { slot = tonumber(slot) })
        return queues()[tonumber(slot)] ~= nil
    end)
    request("LeaveBattlefield", function(older) srv.send("bgexit", { leave = older }, {}) end)
    for name, accept in pairs({ ConfirmSummon = true, CancelSummon = false }) do
        request("C_SummonInfo." .. name, function(older)
            local row = S.player.summon
            if not row or row.reply or row.expires <= st.now then return end
            older() -- the client shows its own answer at once
            srv.send("summonanswer", { accept = accept, row = row }, { accept = accept })
        end)
    end
end
