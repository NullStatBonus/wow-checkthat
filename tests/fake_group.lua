-- Parties and raids on the shared offline server (#1141, tools/server-rules/group.md). Written new for CheckThat. No emulator code is copied or translated.
-- The server keeps the group in st.server.mine.group: the leader, the members in the order they joined, and the open invitations. The client keeps
-- S.group, the last roster it heard. So a member can be gone on the server while the client still shows them.
-- The others are players of the test (ctx.server.act). The order of the events when the player leaves, and of an invitation, comes from published
-- observations of Forever (tests/fake_orders.lua). Every other order is assumed (gap R8).
-- S is the state of tests/fake_character.lua. d holds its functions of the game, k its helpers.
return function(st, client, d, k)
    local S = setmetatable({}, { __index = function(_, key) return k.state()[key] end, __newindex = function(_, key, v) k.state()[key] = v end })
    local srv, forever = st.server, client == "forever"
    local fire = k.fire
    local PARTY, RAID, SUBGROUP = 5, 40, 5
    local function me() return (d.UnitName("player")) end
    local function group() return srv.mine.group end
    local function text(key, ...) local t = _G[key] or key; return select("#", ...) > 0 and t:format(...) or t end
    local function say(key, ...) fire("CHAT_MSG_SYSTEM", text(key, ...)) end
    local function copy(t) local c = {}; for key, v in pairs(t) do c[key] = v end; return c end

    -- ===== what the server keeps =====
    local function member(g, name) for i, m in ipairs(g.members) do if m.name == name then return m, i end end end
    local function officer(g, name) local m = member(g, name); return g.leader == name or g.raid and m ~= nil and (m.assist or g.everyone) == true end
    local function online(m) return not m.offline end
    local function count(g, subgroup) local n = 0; for _, m in ipairs(g.members) do if m.subgroup == subgroup then n = n + 1 end end; return n end
    -- taken counts the places of members who are still to be added.
    local function room(g) for i = 1, 8 do if count(g, i) + (g.taken and g.taken[i] or 0) < SUBGROUP then return i end end end
    local function full(g) return #g.members >= (g.raid and RAID or PARTY) end
    -- given is what the test said of a member who was there before.
    local function add(g, name, rec, given)
        local joins = given == nil
        given = given or {}
        local n = g.raid and (given.subgroup or room(g)) or 1
        if g.taken and given.subgroup then g.taken[n] = g.taken[n] - 1 end
        g.members[#g.members + 1] = { name = name, rec = rec, subgroup = n, assist = g.raid and given.assist or nil, offline = given.connected == false or nil }
        if joins and full(g) then st.groupFull() end -- the group finder ends its listing
    end
    -- A group without other members is only the open invitations of its leader.
    local function begin(leader) local g = { leader = leader, members = {}, invites = {} }; srv.mine.group = g; return g end
    local function formed() local g = group(); return g and #g.members > 0 and g or nil end
    -- The server knows a name in any case. what is the name as the group or an invitation has it.
    local function proper(name)
        local g, asked = group(), srv.mine.asked
        local function same(other) return type(other) == "string" and other:lower() == name:lower() and other end
        if type(name) ~= "string" then return name end
        for _, m in ipairs(g and g.members or {}) do if same(m.name) then return m.name end end
        for other in pairs(g and g.invites or {}) do if same(other) then return other end end
        return same(me()) or asked and same(asked.from) or name
    end
    -- What the test knows of a player: a unit of that name, or only the name.
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function unit(name)
        for _, token in ipairs(TOKENS) do if d.UnitName(token) == name then return token end end
    end
    -- A player keeps the GUID of the last group.
    local function record(name, given)
        local token = unit(name)
        local r = type(given) == "table" and st.newMember(given) or token and copy((k.unitRec(token))) or st.newMember({ name = name })
        local known = srv.mine.guids or {}
        srv.mine.guids = known
        if not token and not (given and given.guid) then r.guid = known[name] or r.guid end
        known[name] = r.guid
        return r
    end
    -- The group that ctx.character set is new to the server. served marks the ones that the server told the client of.
    local function adopt()
        local shown = S.group
        if shown and not shown.served then
            shown.served, srv.mine.groupEpoch = true, (srv.mine.groupEpoch or 0) + 1
            local g = begin(me())
            g.raid, g.everyone, g.loot, g.master = shown.type == "raid", shown.everyoneAssist, shown.lootMethod, shown.lootMaster
            for _, e in ipairs(k.roster()) do
                g.members[#g.members + 1] = { name = e.rec.name, rec = e.rec, assist = e.assist, subgroup = e.subgroup or 1, offline = e.rec.connected == false }
                if e.leader then g.leader = e.rec.name end
                srv.mine.guids = srv.mine.guids or {}
                srv.mine.guids[e.rec.name] = e.rec.guid
            end
            srv.mine.groupShown = true
        elseif not shown and srv.mine.groupShown then -- the test took it away
            srv.mine.group, srv.mine.groupShown, srv.mine.groupEpoch = nil, nil, (srv.mine.groupEpoch or 0) + 1
        end
        local asked = S.invitation
        if asked and not asked.served then
            asked.served, srv.mine.askedShown = true, true
            srv.mine.asked = { from = asked.name, rec = asked, others = {} }
        elseif not asked and srv.mine.askedShown then srv.mine.asked, srv.mine.askedShown = nil, nil end
    end

    st.adoptGroup = adopt

    -- ===== what the client hears =====
    local function snapshot(p)
        local g = formed()
        p.roster = g and { raid = g.raid, leader = g.leader, everyone = g.everyone, loot = g.loot, master = g.master, members = {} } or false
        for i, m in ipairs(g and g.members or {}) do p.roster.members[i] = copy(m) end
    end
    local function show(p)
        local g = p.roster
        if not g then S.group, srv.mine.groupShown = nil, nil return end
        local shown = S.group
        if not shown then
            shown = { category = 1, partyGUID = "Party-0-" .. ("%012X"):format(srv.world.accepted or 0), served = true }
            S.group = shown
        end
        shown.type, shown.everyoneAssist, shown.members, shown.lootMethod, shown.lootMaster = g.raid and "raid" or "party", g.everyone, {}, g.loot, g.master
        for _, m in ipairs(g.members) do
            local r = m.rec
            if m.name == me() then shown.player = shown.player or {}; r = shown.player
            else shown.members[#shown.members + 1], r.connected = r, not m.offline end
            r.leader, r.assist, r.subgroup = m.name == g.leader, m.assist, g.raid and m.subgroup or nil
            for _, token in ipairs({ "target", "focus", "mouseover" }) do -- the same player under another token
                local other = d.UnitName(token) == m.name and k.unitRec(token)
                if other and other ~= r then other.connected = not m.offline end
            end
        end
        srv.mine.groupShown = true
    end
    -- The client ends a ready check when no member has an answer open.
    local function closeReady()
        local g = S.group
        if not g or not g.readyUntil then return end
        for _, e in ipairs(k.roster()) do if g.answers[e.rec.guid] == "waiting" then return end end
        k.finishReady(g)
    end
    local function tell(p)
        if p.newLeader then
            if p.newLeader == me() then say("ERR_NEW_LEADER_YOU") else say("ERR_NEW_LEADER_S", p.newLeader) end
            fire("PARTY_LEADER_CHANGED")
        end
        fire("GROUP_ROSTER_UPDATE")
    end
    local LINES = { ["no-such-player"] = "ERR_BAD_PLAYER_NAME_S", ["wrong-faction"] = "ERR_PLAYER_WRONG_FACTION", ignored = "ERR_IGNORING_YOU_S",
        ["target-busy"] = "ERR_ALREADY_IN_GROUP_S", ["not-leader"] = "ERR_NOT_LEADER", ["group-full"] = "ERR_GROUP_FULL",
        ["not-in-group"] = "ERR_NOT_IN_GROUP", ["not-member"] = "ERR_TARGET_NOT_IN_GROUP_S", ["not-in-instance"] = "ERR_TARGET_NOT_IN_INSTANCE_S",
        ["invite-restricted"] = "ERR_INVITE_RESTRICTED" }

    -- ===== flows =====
    local function known(kind, args, names)
        for key in pairs(args) do
            if not (" " .. names .. " "):find(" " .. tostring(key) .. " ", 1, true) then
                error(kind .. " has an unknown key " .. tostring(key) .. " (" .. (names == "" and "it has none" or names:gsub(" ", ", ")) .. ")", 0)
            end
        end
    end
    -- names: the keys another player's request may have. Every flow of a formed group tells the roster, unless it says something else.
    local function define(kind, names, flow)
        local failures = {}
        for name in flow.failures:gmatch("%S+") do failures[name] = true end
        flow.failures, flow.line = failures, "group"
        flow.done = flow.done or "done"
        -- A request to a group that the test replaced is dropped.
        local accepted, stage = flow.accepted, flow.stage
        flow.stage = function(v, p)
            adopt()
            if p.sentTo and p.sentTo ~= (srv.mine.groupEpoch or 0) then return flow.failures["ignored-silently"] and "ignored-silently" or flow.failures["not-in-group"] and "not-in-group" or "no-invite" end
            return stage(v, p)
        end
        flow.accepted = function(p) accepted(p); snapshot(p) end
        flow.commit = flow.commit or show
        flow.events = flow.events or tell
        flow.failed = flow.failed or function(p, result)
            local line = not p.who and LINES[result]
            if line then say(line, p.name) end
        end
        flow.direct = function(args, who)
            known(kind, args, names)
            adopt()
            who = proper(who)
            args.name = proper(args.name)
            if flow.args then flow.args(args, who) end
            local m = formed() and member(formed(), who)
            if m and not online(m) and kind ~= "grouponline" then error(kind .. ": " .. who .. " is offline. Send grouponline first", 0) end
            local p = copy(args)
            p.who = who
            return srv.send(kind, p, args, who, true)
        end
        srv.define(kind, flow)
    end
    local function actor(p) return p.who or me() end
    local function inGroup(kind, who)
        local g = formed()
        if not g or not member(g, who) then error(kind .. ": " .. who .. " is not in the player's group", 0) end
    end
    local function needGroup(kind) return function(_, who) inGroup(kind, who) end end

    define("groupinvite", "name members raid unit", {
        failures = "no-such-player wrong-faction ignored target-busy not-leader group-full ignored-silently" .. (forever and " not-in-instance invite-restricted" or ""),
        done = "invited",
        at = "PARTY_INVITE_REQUEST",
        plain = function(p) return not p.mine end,
        args = function(args, who)
            if args.members ~= nil and type(args.members) ~= "table" then error("groupinvite: members is a list of names or units", 0) end
            args.name = args.name or me()
            if args.name ~= me() then return inGroup("groupinvite", who) end
            local seen, places = { [who:lower()] = true, [me():lower()] = true }, {}
            for _, v in ipairs(args.members or {}) do
                local name = type(v) == "table" and v.name or v
                if type(name) ~= "string" or seen[name:lower()] then error("groupinvite: each of the members needs a name of their own", 0) end
                seen[name:lower()] = true
                local n = type(v) == "table" and v.subgroup
                if n and (type(n) ~= "number" or n < 1 or n > 8 or n % 1 ~= 0) then error("groupinvite: a subgroup is 1 to 8", 0) end
                if n then places[n] = (places[n] or 0) + 1 end
                if n and places[n] > SUBGROUP then error("groupinvite: a subgroup holds 5 players", 0) end
            end
        end,
        stage = function(_, p)
            local g, asked = group(), srv.mine.asked
            p.name = proper(p.name)
            if p.who and p.name == me() then
                if g or asked then return "target-busy" end -- open invitations of the player count too
                p.others = {}
                for i, v in ipairs(p.members or {}) do p.others[i] = type(v) == "table" and v or { name = v } end
                if #p.others + 1 >= (p.raid and RAID or PARTY) then return "group-full" end
                p.mine = true
                return
            end
            if p.name == actor(p) then return "no-such-player" end
            local token = unit(p.name)
            if token and not d.UnitIsConnected(token) then return "no-such-player" end
            if token and not d.UnitCanCooperate("player", token) then return "wrong-faction" end
            if asked and not g then return #asked.others > 0 and "not-leader" or "ignored-silently" end
            if g and (member(g, p.name) or g.invites[p.name]) then return "target-busy" end
            if formed() and not officer(g, actor(p)) then return "not-leader" end
            if g and full(g) then return "group-full" end
        end,
        accepted = function(p)
            if p.mine then srv.mine.asked = { from = p.who, rec = record(p.who, p.unit), others = p.others, raid = p.raid }
            else (group() or begin(me())).invites[p.name] = actor(p) end
        end,
        commit = function(p)
            if not p.mine then return end
            S.invitation = srv.mine.asked and srv.mine.asked.rec
            if S.invitation then S.invitation.served, srv.mine.askedShown = true, true end
        end,
        events = function(p)
            if p.mine then
                fire("PARTY_INVITE_REQUEST", st.inviteArgs(S.invitation or record(p.who, p.unit)))
                say("ERR_INVITED_TO_GROUP_SS", p.who, p.who)
            elseif not p.who then say("ERR_INVITE_PLAYER_S", p.name) end
        end,
    })

    define("groupanswer", "answer unit", {
        failures = "no-invite group-full",
        done = "answered",
        args = function(args, who)
            args.answer = args.answer or "yes"
            if args.answer ~= "yes" and args.answer ~= "no" then error("groupanswer needs answer: yes or no", 0) end
            local g = group()
            if not g or not g.invites[who] then error("groupanswer: " .. who .. " has no invitation to the player's group", 0) end
        end,
        stage = function(_, p)
            if p.who then
                local g = group()
                if not g or not g.invites[p.who] then return "no-invite" end
                p.inviter, g.invites[p.who] = g.invites[p.who], nil -- the invitation is gone, whatever follows
                if p.answer == "yes" and full(g) then return "group-full" end
                return
            end
            local asked = srv.mine.asked
            srv.mine.asked = nil
            if not asked or formed() then return "no-invite" end
            p.asked = asked
            if p.answer == "yes" and #asked.others + 1 >= (asked.raid and RAID or PARTY) then return "group-full" end
        end,
        -- A refusal uses up the invitation too.
        refused = function(p)
            local g = group()
            if not p.who then srv.mine.asked = nil
            elseif g then
                g.invites[p.who] = nil
                if #g.members == 0 and not next(g.invites) then srv.mine.group = nil end
            end
        end,
        accepted = function(p)
            local g = group()
            if p.answer == "no" then
                if p.who and #g.members == 0 and not next(g.invites) then srv.mine.group = nil end
                return
            end
            if p.who then
                p.new = #g.members == 0
                if p.new then add(g, me(), {}) end
                add(g, p.who, record(p.who, p.unit))
            else
                g = begin(p.asked.from)
                g.raid, g.taken = p.asked.raid, {}
                for _, v in ipairs(p.asked.others) do if v.subgroup then g.taken[v.subgroup] = (g.taken[v.subgroup] or 0) + 1 end end
                add(g, p.asked.from, p.asked.rec)
                for _, v in ipairs(p.asked.others) do add(g, v.name, record(v.name, v), v) end
                add(g, me(), {})
                g.taken = nil
            end
        end,
        commit = function(p) if p.answer == "yes" then show(p) end end,
        events = function(p)
            if p.answer == "no" then
                if p.who and p.inviter == me() then say("ERR_DECLINE_GROUP_S", p.who) end
                return
            end
            -- The members heard the line before the roster.
            if p.who and p.new then fire("GROUP_FORMED", 1, S.group.partyGUID) end
            if p.who then say(p.roster.raid and "ERR_RAID_MEMBER_ADDED_S" or "ERR_JOINED_GROUP_S", p.who)
            else
                fire("GROUP_JOINED", 1, S.group.partyGUID)
                if p.roster.raid then say("ERR_RAID_YOU_JOINED") end
            end
            fire("GROUP_ROSTER_UPDATE")
        end,
    })

    -- A ready check ends when nobody is left to answer.
    local function settleReady(g)
        local r = g.ready
        if not r then return end
        for _, m in ipairs(g.members) do if r.asked[m.name] and not r.answered[m.name] then return end end
        g.ready = nil
    end
    -- One member goes. The rest may lose the group or get a new leader.
    local function drop(p, name)
        local g = group()
        local _, at = member(g, name)
        table.remove(g.members, at)
        p.gone, p.wasRaid = name, g.raid
        local here, assistant = nil, nil
        local active = 0
        for _, m in ipairs(g.members) do
            if online(m) then
                active, here = active + 1, here or m
                if m.assist then assistant = assistant or m end
            end
        end
        if #g.members < 2 or forever and active < 2 then p.disbanded = true
        elseif g.leader == name then
            local new = not forever and g.raid and assistant or here or g.members[1]
            g.leader, p.newLeader = new.name, new.name
        end
        p.out = name == me() and (p.who and "removed" or "left") or p.disbanded and "disbanded" or nil
        if p.out then srv.mine.group, p.newLeader = nil, nil else settleReady(g) end
    end
    local function commitExit(p)
        p.left = p.left or S.group
        show(p)
    end
    -- Assumed: which line comes for a pair on Forever, where the server also sends that the group is disbanded. A pair on Era ends without a line.
    local OUT = { left = "ERR_LEFT_GROUP_YOU", removed = "ERR_UNINVITE_YOU", disbanded = "ERR_GROUP_DISBANDED" }
    local function tellExit(p)
        if p.withdrawn then
            if p.withdrawn == "left" then say("ERR_LEFT_GROUP_YOU") end
            return
        end
        if not p.out then
            say(p.wasRaid and "ERR_RAID_MEMBER_REMOVED_S" or "ERR_LEFT_GROUP_S", p.gone)
            tell(p)
            closeReady()
            return
        end
        p.left = p.left or S.group or {} -- with a recorded order the events are made before the change
        fire("GROUP_LEFT", p.left.category or 1, p.left.partyGUID)
        if forever then fire("CHANNEL_UI_UPDATE") end
        fire("GROUP_ROSTER_UPDATE")
        if forever or p.out == "left" or not p.disbanded then say(p.out == "left" and p.wasRaid and "ERR_RAID_YOU_LEFT" or OUT[p.out]) end
    end
    define("groupleave", "", {
        failures = "not-in-group",
        done = "left",
        at = "GROUP_ROSTER_UPDATE",
        plain = function(p) return not p.out end,
        args = needGroup("groupleave"),
        stage = function() if not group() or not formed() and not forever then return "not-in-group" end end,
        accepted = function(p)
            if formed() then drop(p, actor(p)) else srv.mine.group, p.withdrawn = nil, "left" end
        end,
        commit = commitExit,
        events = tellExit,
        failed = function() end,
    })
    define("groupremove", "name", {
        failures = "ignored-silently not-in-group not-leader not-member",
        done = "removed",
        at = "GROUP_ROSTER_UPDATE",
        plain = function(p) return not p.out end,
        args = function(args, who) inGroup("groupremove", who); args.name = args.name or me() end,
        stage = function(_, p)
            local g = formed()
            if p.name == actor(p) then return "ignored-silently" end
            if not g then return "not-in-group" end
            if not officer(g, actor(p)) or g.leader == p.name then return "not-leader" end
            if not member(g, p.name) and not g.invites[p.name] then return "not-member" end
        end,
        accepted = function(p)
            local g = group()
            if member(g, p.name) then drop(p, p.name) else g.invites[p.name], p.withdrawn = nil, true end
        end,
        commit = commitExit,
        events = tellExit,
    })
    -- The rest changes the roster, or nothing happens and nobody is told.
    local function quiet(kind, names, may, change, more)
        local flow = { failures = "ignored-silently", args = needGroup(kind), accepted = change,
            stage = function(_, p) local g = formed(); if not g or not may(g, p, actor(p)) then return "ignored-silently" end end }
        for key, v in pairs(more or {}) do flow[key] = v end
        define(kind, names, flow)
    end
    quiet("groupleader", "name", function(g, p, by)
        p.name = p.name or me()
        local m = member(g, p.name)
        return g.leader == by and p.name ~= by and m ~= nil and online(m)
    end, function(p)
        local g = group()
        g.leader, p.newLeader = p.name, p.name
        if forever then member(g, p.name).assist = nil end
    end)
    -- everyone: true or false for the whole raid.
    quiet("groupassist", "name on everyone", function(g, p, by)
        if not g.raid or g.leader ~= by then return false end
        if p.everyone ~= nil then return (g.everyone == true) ~= p.everyone end
        return p.name ~= by and member(g, p.name or me()) ~= nil
    end, function(p)
        if p.everyone ~= nil then group().everyone = p.everyone or nil return end
        member(group(), p.name or me()).assist = p.on ~= false or nil
    end)
    quiet("groupconvert", "raid", function(g, p, by) return g.leader == by and (p.raid ~= false) ~= (g.raid == true) and (p.raid ~= false or #g.members <= PARTY) end,
        function(p)
            local g = group()
            g.raid, g.everyone = p.raid ~= false, nil
            for _, m in ipairs(g.members) do m.subgroup = 1; if not g.raid then m.assist = nil end end
        end, { events = function(p) -- the line of a raid is recorded on Forever, the other one is assumed
            say(p.roster.raid and "ERR_PARTY_CONVERTED_TO_RAID" or "ERR_RAID_CONVERTED_TO_PARTY")
            tell(p)
        end })
    quiet("groupmove", "name subgroup with", function(g, p, by)
        local a, b = member(g, p.name), p.with and member(g, p.with)
        if not g.raid or not officer(g, by) or not a then return false end
        if p.with then return b ~= nil and a.subgroup ~= b.subgroup end
        local n = p.subgroup
        return type(n) == "number" and n >= 1 and n <= 8 and n % 1 == 0 and n ~= a.subgroup and count(g, n) < SUBGROUP
    end, function(p)
        local a, b = member(group(), p.name), p.with and member(group(), p.with)
        if b then a.subgroup, b.subgroup = b.subgroup, a.subgroup else a.subgroup = p.subgroup end
    end)
    quiet("grouploot", "method master", function(g, p, by)
        local known = false
        for _, method in pairs(_G.Enum.LootMethod) do known = known or method == p.method end
        return g.leader == by and known and (p.method ~= _G.Enum.LootMethod.Masterlooter or member(g, p.master or by) ~= nil)
    end, function(p)
        local g = group()
        g.loot, g.master = p.method, nil
        if p.method == _G.Enum.LootMethod.Masterlooter then g.master = p.master or actor(p) end
        if g.master == me() then g.master = "player" end
    end, { events = function(p)
        for name, key in pairs({ Freeforall = "FREEFORALL", Roundrobin = "ROUNDROBIN", Masterlooter = "MASTER", Group = "GROUP", Needbeforegreed = "NBG", Personal = "PERSONAL" }) do
            if _G.Enum.LootMethod[name] == p.method then say("ERR_SET_LOOT_" .. key) end
        end
        fire("PARTY_LOOT_METHOD_CHANGED"); fire("GROUP_ROSTER_UPDATE") end })
    -- A member logs out or comes back. The lead stays: the time until it passes on is not modeled.
    quiet("grouponline", "online", function(g, p, by) return by ~= me() and online(member(g, by)) ~= (p.online ~= false) end,
        function(p) member(group(), p.who).offline = p.online == false end,
        { events = function(p)
            for _, token in ipairs({ "party", "raid" }) do
                for i = 1, 40 do if d.UnitName(token .. i) == p.who then fire("UNIT_CONNECTION", token .. i, p.online ~= false) break end end
            end
            fire("GROUP_ROSTER_UPDATE")
        end })
    -- ===== ready check =====
    local function guidOf(name) for _, e in ipairs(k.roster()) do if e.rec.name == name then return e.rec.guid, e end end end
    local function ready() local r = formed() and formed().ready; return r and st.now < r.ends and r or nil end
    local function heardAnswer(name, value)
        local g, id, e = S.group, guidOf(name)
        if not g or not g.answers or g.answers[id] ~= "waiting" then return end
        g.answers[id] = value and "ready" or "notready"
        fire("READY_CHECK_CONFIRM", e.isPlayer and "player" or g.type == "raid" and "raid" .. e.index or "party" .. e.party, value)
        closeReady()
    end
    quiet("groupready", "", function(g, _, by) return officer(g, by) and not ready() end, function(p)
        p.offline = {}
        local r = { ends = st.now + (S.group and S.group.readyDuration or 30), answered = { [actor(p)] = true }, asked = {} }
        for _, m in ipairs(group().members) do r.asked[m.name] = true; if not online(m) then r.answered[m.name] = true; p.offline[#p.offline + 1] = m.name end end
        group().ready = r
        settleReady(group())
    end, { commit = function() end, events = function(p)
        if S.group and S.group.readyUntil then k.finishReady(S.group) end -- the server knows that the last one is over
        k.startReady(actor(p), fire)
        for _, name in ipairs(p.offline) do heardAnswer(name, false) end
    end })
    quiet("groupreadyanswer", "ready", function(_, p, by) local r = ready(); return r ~= nil and r.asked[by] and not r.answered[by] end, function(p)
        local r = ready()
        r.answered[actor(p)] = true
        settleReady(group())
    end, { commit = function() end, events = function(p) heardAnswer(actor(p), p.ready ~= false) end })

    -- ===== the functions of the game =====
    -- With the server option each request goes out. Without it the older model answers, as before.
    local function request(names, fn)
        for name in names:gmatch("%S+") do
            local older = d[name]
            if older then
                d[name] = function(...)
                    if not srv.on then return older(...) end
                    adopt()
                    return fn(...)
                end
            end
        end
    end
    local function send(kind, p)
        local shown = copy(p)
        p.sentTo = srv.mine.groupEpoch or 0
        srv.send(kind, p, shown)
    end
    -- A unit token, or a name with or without its realm.
    local function named(who)
        if type(who) ~= "string" or who == "" then return end
        local name = d.UnitName(who)
        if name then return name end
        for _, e in ipairs(k.roster()) do
            if who:lower() == e.rec.name:lower() or e.rec.realm and who:lower() == (e.rec.name .. "-" .. e.rec.realm):lower() then return e.rec.name end
        end
        return who
    end
    local function byIndex(i) local e = k.roster()[i]; return e and e.rec.name end
    -- C_PartyInfo.InviteUnit is in tests/fake_capi_state.lua, which keeps a list of the invitations too.
    function st.sendInvite(who)
        adopt()
        local name = named(who)
        if name then send("groupinvite", { name = name }) end
    end
    local function answer(value)
        if not S.invitation then return end
        S.invitation, srv.mine.askedShown = nil, nil
        send("groupanswer", { answer = value })
    end
    request("AcceptGroup", function() answer("yes") end)
    request("DeclineGroup", function() answer("no") end)
    request("SetEveryoneIsAssistant C_PartyInfo.SetEveryoneIsAssistant", function(value)
        if d.IsInRaid() and d.UnitIsGroupLeader("player") then send("groupassist", { everyone = value and true or false }) end
    end)
    request("LeaveParty C_PartyInfo.LeaveParty C_PartyInfo.ConfirmLeaveParty", function(category)
        if S.group and category ~= nil and category ~= S.group.category then return end
        send("groupleave", {})
    end)
    request("UninviteUnit C_PartyInfo.UninviteUnit", function(who) local name = named(who); if name then send("groupremove", { name = name }) end end)
    request("PromoteToLeader C_PartyInfo.PromoteToLeader", function(who) local name = named(who); if name then send("groupleader", { name = name }) end end)
    request("PromoteToAssistant C_PartyInfo.PromoteToAssistant", function(who) local name = named(who); if name then send("groupassist", { name = name, on = true }) end end)
    request("DemoteAssistant C_PartyInfo.DemoteAssistant", function(who) local name = named(who); if name then send("groupassist", { name = name, on = false }) end end)
    request("ConvertToRaid C_PartyInfo.ConvertToRaid", function()
        local session = _G.C_QuestSession
        if forever and session and session.HasJoined and session.HasJoined() then fire("CONVERT_TO_RAID_CONFIRMATION") return end
        send("groupconvert", { raid = true })
    end)
    request("C_PartyInfo.ConfirmConvertToRaid", function() send("groupconvert", { raid = true }) end)
    request("ConvertToParty C_PartyInfo.ConvertToParty", function() send("groupconvert", { raid = false }) end)
    request("SetRaidSubgroup", function(i, n) if byIndex(i) then send("groupmove", { name = byIndex(i), subgroup = n }) end end)
    request("SwapRaidSubgroup", function(i, j) if byIndex(i) and byIndex(j) then send("groupmove", { name = byIndex(i), with = byIndex(j) }) end end)
    request("C_PartyInfo.SetLootMethod SetLootMethod", function(method, master)
        if d["C_PartyInfo.IsLootMethodAvailable"](method) then send("grouploot", { method = method, master = master and named(master) }) end
    end)
    request("DoReadyCheck C_PartyInfo.DoReadyCheck", function()
        if d.UnitIsGroupLeader("player") or d.UnitIsGroupAssistant("player") then send("groupready", {}) end -- the client checks it first
    end)
    request("ConfirmReadyCheck C_PartyInfo.ConfirmReadyCheck", function(value) send("groupreadyanswer", { ready = value and true or false }) end)
end
