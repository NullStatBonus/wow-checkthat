-- Chat on the shared offline server (#1141, tools/server-rules/chat.md). Written new for CheckThat. No emulator code is copied or translated.
-- The server decides who hears a line, keeps the channels (st.server.world.channels: name, password, owner, members, moderators, bans) and counts
-- quick lines. The client keeps S.channels, the channels it heard of. Addon messages use the same routes and give their result at once.
-- No recording of chat has an order of events, so every order here is assumed (gap R8).
-- S is the state of tests/fake_character.lua. d holds its functions of the game, k its helpers.
return function(st, client, d, k)
    local S = setmetatable({}, { __index = function(_, key) return k.state()[key] end, __newindex = function(_, key, v) k.state()[key] = v end })
    local srv, forever = st.server, client == "forever"
    local fire = k.fire
    -- Era mutes at the 11th quick line, Forever at the 10th. A line is quick when it comes within a second of the one before.
    local LONGEST, FLOOD, MUTE, MOST_CHANNELS, PREFIX, BURST = 255, forever and 10 or 11, 10, 20, 16, 10
    local function me() return (d.UnitName("player")) end
    local function copy(t) local c = {}; for key, v in pairs(t) do c[key] = v end; return c end
    local function text(key, ...) local t = _G[key] or key; return select("#", ...) > 0 and t:format(...) or t end
    local function say(key, ...) fire("CHAT_MSG_SYSTEM", k.payload(text(key, ...))) end
    local same = st.sameName

    -- ===== who is who =====
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function unitName(token)
        local name, realm = d.UnitName(token)
        return name and realm and realm ~= "" and name .. "-" .. realm or name
    end
    local function unit(name) for _, token in ipairs(TOKENS) do if unitName(token) and same(unitName(token), name) then return token end end end
    local function guidOf(name)
        if name == me() then return d.UnitGUID("player") end
        local token, guids = unit(name), srv.mine.guids or {}
        srv.mine.guids = guids
        local id = token and d.UnitGUID(token) or guids[name] or st.newMember({ name = name }).guid
        guids[name] = id
        return id
    end
    local function proper(name)
        name = name:match("^%s*(.-)%s*$")
        if same(name, me()) then return me() end
        local token = unit(name)
        if token then return unitName(token) end
        for _, g in ipairs({ srv.mine.group or {}, srv.mine.guild or {} }) do
            for _, m in ipairs(g.members or {}) do if same(m.name, name) then return m.name end end
        end
        -- One player has one name, however a request writes it.
        local people = srv.world.people or {}
        srv.world.people = people
        for _, known in ipairs(people) do if same(known, name) then return known end end
        people[#people + 1] = name
        return name
    end
    local function inGroup(name) for _, m in ipairs((srv.mine.group or {}).members or {}) do if m.name == name then return m end end end
    local function inGuild(name)
        local g = srv.mine.guild
        if name == me() then return g end
        for _, m in ipairs(g and g.members or {}) do if m.name == name then return m end end
    end
    local function offline(name)
        if name == me() then return false end
        local token, m, g = unit(name), inGroup(name), inGuild(name)
        return token ~= nil and not d.UnitIsConnected(token) or m ~= nil and m.offline == true or g ~= nil and g.online == false
    end
    local function actor(p) return p.who or me() end

    -- ===== channels =====
    local function channels() srv.world.channels = srv.world.channels or {}; return srv.world.channels end
    local function shownRow(name)
        for i, c in ipairs(S.channels or {}) do
            if type(c) == "table" and (c.name:lower() == name:lower() or c.shortcut and c.shortcut:lower() == name:lower()) then return c, i end
        end
    end
    -- which is a name, or the number that the client shows.
    local function nameOf(which)
        local c = k.findChannel(S.channels or {}, which)
        return c and c.name or type(which) == "string" and which or nil
    end
    local function at(list, name) for i, v in ipairs(list) do if v == name then return i end end end
    local function make(name) return { name = name, members = {}, moderators = {}, banned = {}, temporary = {}, announce = true } end
    local function enter(c, name)
        c.members[#c.members + 1] = name
        if #c.members == 1 and not c.zone then c.owner, c.moderators[name] = name, true end
    end
    local function leaveChannel(c, name)
        table.remove(c.members, at(c.members, name))
        c.moderators[name], c.temporary[name] = nil, nil
        if #c.members == 0 and not c.zone then channels()[c.name:lower()] = nil
        elseif c.owner == name then c.owner = c.members[1]; c.moderators[c.owner] = true; return c.owner end
    end
    -- What ctx.character set is new to the server, for the channels, the group and the guild. heard has the channels that the client shows.
    local function adopt()
        st.adoptGroup()
        st.adoptGuild()
        local heard, before = srv.mine.channels or {}, srv.mine.chatName
        srv.mine.channels, srv.mine.chatName = heard, me()
        if before and before ~= me() then -- the test gave the player another name
            for _, c in pairs(channels()) do
                local i = at(c.members, before)
                if i then
                    c.members[i], c.owner = me(), c.owner == before and me() or c.owner
                    for _, list in ipairs({ c.moderators, c.temporary }) do list[me()], list[before] = list[before], nil end
                end
            end
        end
        for _, row in ipairs(S.channels or {}) do
            local id = type(row) == "table" and row.name and row.name:lower()
            if id and not row.served then -- the server marks the rows it knows, so a row without the mark is of the test
                heard[id], row.served = true, true
                local c = channels()[id]
                if not c or row.roster then c = make(row.name) end
                channels()[id] = c
                c.zone, c.password = (row.zoneChannelID or 0) > 0 and row.zoneChannelID or nil, row.password or c.password
                for _, m in ipairs(row.roster or {}) do
                    local name = proper(m.name)
                    if not at(c.members, name) then c.members[#c.members + 1] = name end
                    if m.owner then c.owner = name end
                    if m.owner or m.moderator then c.moderators[name] = true end
                end
                if not at(c.members, me()) then c.members[#c.members + 1] = me() end
                if row.owner then c.owner = me() end
                if row.owner or row.moderator then c.moderators[me()] = true end
            end
        end
        for id in pairs(heard) do
            if not shownRow(id) then -- the test took it away
                heard[id] = nil
                if channels()[id] and at(channels()[id].members, me()) then leaveChannel(channels()[id], me()) end
            end
        end
    end
    -- A notice of a channel. names: the players in it, first the one it is about.
    local function notice(token, name, one, two)
        local row, i = shownRow(name)
        fire(one and "CHAT_MSG_CHANNEL_NOTICE_USER" or "CHAT_MSG_CHANNEL_NOTICE", k.payload(token, row or { name = name }, i, { name = one, playerName2 = two }))
    end
    -- What the server tells of a channel at this moment. The reply brings it later, and by then the channel can be another one.
    local function picture(c)
        local moderators = copy(c.moderators)
        return { name = c.name, zone = c.zone, owner = c.owner, announce = c.announce, members = copy(c.members), moderators = moderators }
    end
    local function refresh(c)
        local row = shownRow(c.name)
        if not row then return end
        row.owner, row.moderator = c.owner == me(), c.moderators[me()] == true
        local roster = {}
        for i, name in ipairs(c.members) do roster[i] = { name = name, owner = c.owner == name, moderator = c.moderators[name] == true, guid = guidOf(name) } end
        row.roster = roster
    end
    local function unshow(name)
        local row, i = shownRow(name)
        srv.mine.channels[name:lower()] = nil
        if row then table.remove(S.channels, i) end
        for id in pairs(S.chatWindows or {}) do
            d.RemoveChatWindowChannel(id, name)
            if row and row.shortcut then d.RemoveChatWindowChannel(id, row.shortcut) end
        end
        return row ~= nil
    end

    -- ===== flows =====
    local function define(kind, names, flow)
        local failures, stage = {}, flow.stage
        for name in ("ignored-silently " .. flow.failures):gmatch("%S+") do failures[name] = true end
        flow.failures, flow.line, flow.done = failures, "chat", flow.done or "done"
        flow.stage = function(_, p) adopt(); return stage(p, actor(p)) end
        flow.accepted = flow.accepted or function() end
        flow.direct = function(args, who)
            for key in pairs(args) do
                if not (" " .. names .. " "):find(" " .. tostring(key) .. " ", 1, true) then error(kind .. " has an unknown key " .. tostring(key) .. " (" .. names:gsub(" ", ", ") .. ")", 0) end
            end
            adopt()
            who = proper(who)
            if who == me() then error(kind .. ": name another player. The player's own lines come from the addon", 0) end
            if offline(who) then error(kind .. ": " .. who .. " is offline", 0) end
            if flow.args then flow.args(args, who) end
            local p = copy(args)
            p.who = who
            return srv.send(kind, p, args, who, true)
        end
        srv.define(kind, flow)
    end
    local function send(kind, p) srv.send(kind, p, copy(p)) end

    -- Who hears a line of this type. Returns a refusal, or nil and the kind of the line for the player.
    local function route(p, by)
        local kind, group = p.type, srv.mine.group
        local player = S.player
        if kind == "SAY" or kind == "YELL" or kind == "EMOTE" then
            if by == me() and (player.dead or player.ghost) then return "ignored-silently" end
            return nil, kind
        elseif kind == "WHISPER" then
            if by ~= me() then return nil, "WHISPER" end
            if type(p.target) ~= "string" or not p.target:find("%S") then return "player-not-found" end
            p.target = proper(p.target)
            local token = unit(p.target)
            if offline(p.target) then return "player-not-found" end
            if token and not d.UnitCanCooperate("player", token) and p.target ~= me() then return forever and "player-not-found" or "wrong-faction" end
            return nil, "WHISPER_INFORM"
        elseif kind == "GUILD" or kind == "OFFICER" then
            local g = srv.mine.guild
            if not g or not inGuild(by) then return "ignored-silently" end
            local officer = g.isOfficer == true or (g.rankIndex or 1) <= 1
            if by == me() then
                if g.canSpeak == false or kind == "OFFICER" and not officer then return "ignored-silently" end
            elseif kind == "OFFICER" then
                if (inGuild(by).rankIndex or 1) > 1 then return "ignored-silently" end
                return nil, officer and kind or nil
            end
            return nil, kind
        elseif kind == "PARTY" or kind == "RAID" or kind == "RAID_WARNING" or kind == "INSTANCE_CHAT" then
            local sender = group and #group.members > 0 and inGroup(by)
            if not sender then return "ignored-silently" end
            local instance = (S.group or {}).category == 2
            if forever and p.prefix then return nil, kind ~= "PARTY" and kind or sender.subgroup == (inGroup(me()) or {}).subgroup and kind or nil end -- any group will do
            if kind ~= "PARTY" and kind ~= "INSTANCE_CHAT" and not group.raid or (kind == "INSTANCE_CHAT") ~= instance then return "ignored-silently" end
            local leader = group.leader == by
            if kind == "RAID_WARNING" then
                if not (leader or sender.assist or group.everyone) then return "ignored-silently" end
                return nil, kind
            end
            if kind == "PARTY" and sender.subgroup ~= (inGroup(me()) or {}).subgroup then return nil end -- the server sends it to one subgroup of a raid
            return nil, leader and kind .. "_LEADER" or kind
        elseif kind == "CHANNEL" then
            local c = p.target and channels()[tostring(p.target):lower()]
            if not c or not at(c.members, by) then return "not-member" end
            p.target = c.name
            return nil, at(c.members, me()) and kind or nil
        end
        return "ignored-silently"
    end
    local TYPES = { SAY = true, YELL = true, EMOTE = true, WHISPER = true, GUILD = true, OFFICER = true, PARTY = true, RAID = true, RAID_WARNING = true, INSTANCE_CHAT = true, CHANNEL = true }
    local function checkType(kind, args, who)
        if not TYPES[args.type] then error(kind .. ": unknown type " .. tostring(args.type), 0) end
        if args.type == "CHANNEL" and type(args.target) ~= "string" then error(kind .. ": a line in a channel needs target, the name of the channel", 0) end
        if args.type == "WHISPER" and args.target ~= nil and proper(args.target) ~= me() then error(kind .. ": a whisper of " .. who .. " goes to the player", 0) end
        if type(args.text) ~= "string" then error(kind .. " needs text", 0) end
    end
    -- One line in the chat. about is the player that the line names.
    local function line(kind, message, about, channel)
        local world = srv.world
        local chat = st.capi.get().chat
        chat.lines = chat.lines or {}
        repeat world.chatLine = (world.chatLine or 0) + 1 until not chat.lines[world.chatLine] -- a test can bring lines of its own
        local row, i
        if channel then row, i = shownRow(channel) end
        local r = { name = about, guid = guidOf(about), text = message, lineID = world.chatLine, distribution = kind }
        chat.lines[r.lineID] = r
        fire("CHAT_MSG_" .. kind, k.payload(message, row, i, r))
    end
    local function ignores(name) local fn = _G.C_FriendList and _G.C_FriendList.IsIgnored; return fn ~= nil and fn(name) == true end
    -- Counts the quick lines of the player. The line that reaches the limit still goes out.
    local function flood()
        local f = srv.mine.flood or { count = 0, last = -MUTE }
        srv.mine.flood = f
        f.count = st.now - f.last < 1 and f.count + 1 or 1
        f.last = st.now
        if f.count >= FLOOD then f.muted, f.count = st.now + MUTE, 0 end
    end
    local function muted() local f = srv.mine.flood; return f ~= nil and f.muted ~= nil and st.now < f.muted end
    define("chatsend", "text type target", {
        failures = "muted player-not-found wrong-faction ignored not-member",
        done = "sent",
        fleeting = function(p) return not p.flag end,
        args = function(args, who) args.type = args.type or "SAY"; checkType("chatsend", args, who) end,
        stage = function(p, by)
            if by == me() then
                if p.type == "AFK" or p.type == "DND" then
                    if S.player.combat and (forever or p.type == "AFK") then return "ignored-silently" end
                    p.flag = true
                    return
                end
                if muted() then return "muted" end
                flood()
            end
            if #p.text > LONGEST or not p.text:find("%S") then return "ignored-silently" end
            local why
            why, p.kind = route(p, by)
            return why
        end,
        commit = function(p)
            if not p.flag then return end
            local key, other = p.type:lower(), p.type == "AFK" and "dnd" or "afk"
            local player = S.player
            p.was = player[key] == true
            p.on = p.text ~= "" or not p.was
            player[key], player[other] = p.on or nil, nil
        end,
        events = function(p)
            if p.flag then
                fire("PLAYER_FLAGS_CHANGED", "player")
                if not p.on then return say("CLEARED_" .. p.type) end
                if p.type == "AFK" and p.text == "" then return say("MARKED_AFK") end
                return say(p.type == "AFK" and "MARKED_AFK_MESSAGE" or "MARKED_DND", p.text ~= "" and p.text or text("DEFAULT_DND_MESSAGE"))
            end
            if not p.kind or p.who and ignores(p.who) then return end -- the client drops the lines of players it ignores
            if p.type ~= "WHISPER" or p.who then return line(p.kind, p.text, actor(p), p.type == "CHANNEL" and p.target or nil) end
            if p.target == me() then line("WHISPER", p.text, me()) end
            line("WHISPER_INFORM", p.text, p.target)
            local token = unit(p.target)
            local r = token and k.unitRec(token) or {}
            if p.target ~= me() and (r.afk or r.dnd) then
                local flag = r.afk and "AFK" or "DND"
                local reply = r.afk or r.dnd
                line(flag, type(reply) == "string" and reply or text("DEFAULT_" .. flag .. "_MESSAGE"), p.target)
            end
        end,
        failed = function(p, result)
            if p.who then return end
            if result == "muted" then say("ERR_CHAT_THROTTLED")
            elseif result == "player-not-found" then say("ERR_CHAT_PLAYER_NOT_FOUND_S", tostring(p.target or ""))
            elseif result == "wrong-faction" then say("ERR_CHAT_WRONG_FACTION")
            elseif result == "not-member" then notice("NOT_MEMBER", tostring(p.target or ""))
            elseif result == "ignored" and p.type == "WHISPER" then -- the client of the other player dropped it and said so
                line("WHISPER_INFORM", p.text, p.target)
                line("IGNORED", text("CHAT_IGNORED", p.target), p.target)
            end
        end,
    })
    define("chataddon", "text type target prefix logged", {
        failures = "muted player-not-found not-member",
        done = "sent",
        fleeting = function() return true end,
        args = function(args, who)
            args.type = args.type or "PARTY"
            checkType("chataddon", args, who)
            if type(args.prefix) ~= "string" or args.prefix == "" or #args.prefix > PREFIX then error("chataddon needs a prefix of 1 to 16 bytes", 0) end
            if args.type == "EMOTE" or args.type == "RAID_WARNING" or args.type == "CHANNEL" and not forever then error("chataddon: the client has no addon message of the type " .. args.type, 0) end
            if #args.text > LONGEST then error("chataddon: the text has at most 255 bytes", 0) end
        end,
        stage = function(p, by)
            if forever and by == me() and muted() then return "muted" end
            local why
            why, p.kind = route(p, by)
            return why == "wrong-faction" and "player-not-found" or why
        end,
        events = function(p)
            -- The sender hears a line to a group, a guild or a channel too, and a whisper only as its target.
            if not p.kind or not st.prefixes[p.prefix] or not p.who and p.type == "WHISPER" and p.target ~= me() then return end
            local row, i
            if p.type == "CHANNEL" then row, i = shownRow(p.target) end
            fire(p.logged and "CHAT_MSG_ADDON_LOGGED" or "CHAT_MSG_ADDON", p.prefix, p.text, p.type, actor(p), p.type == "WHISPER" and me() or "",
                row and row.zoneChannelID or 0, i or 0, row and row.name or "", 0)
        end,
        failed = function() end, -- an addon message has no error text
    })

    -- ===== joining and leaving a channel =====
    local function badName(name)
        if type(name) ~= "string" or name == "" or name:find("-", 1, true) then return true end
        if forever then return name:find("^%d") ~= nil or #name > 31 end
        return not name:find("^[%a\128-\255]")
    end
    local function needName(kind) return function(args) if type(args.channel) ~= "string" then error(kind .. " needs channel, the name of the channel", 0) end end end
    -- Joins on their way count for the most channels of the client.
    local function joining(n) st.joining = math.max(0, (st.joining or 0) + n) end
    define("chatjoin", "channel password", {
        -- A logout ends the temporary channels, a reload does not.
        start = function()
            local world = srv.world
            if not world.loggedOut then return end
            world.loggedOut = nil
            for _, c in pairs(copy(channels())) do
                for name in pairs(copy(c.temporary)) do leaveChannel(c, name) end
            end
            local mine = S.channels or {}
            for i = #mine, 1, -1 do if mine[i].temporary then table.remove(mine, i) end end
        end,
        failures = "invalid-name already-member banned wrong-password",
        done = "joined",
        args = needName("chatjoin"),
        stage = function(p, by)
            local c = channels()[p.channel:lower()]
            if not c then return badName(p.channel) and "invalid-name" or nil end
            p.channel = c.name
            if at(c.members, by) then return c.zone and "ignored-silently" or "already-member" end
            if c.banned[by] then return "banned" end
            if c.password and c.password ~= (p.password or "") then return "wrong-password" end
        end,
        accepted = function(p)
            local id = p.channel:lower()
            local c = channels()[id] or make(p.channel)
            if #c.members == 0 and p.password and p.password ~= "" then c.password = p.password end
            channels()[id] = c
            enter(c, actor(p))
            c.temporary[actor(p)] = p.temporary
            p.at = picture(c)
        end,
        commit = function(p)
            if p.who then return refresh(p.at) end
            joining(-1)
            S.channels = S.channels or {}
            if not shownRow(p.channel) then S.channels[#S.channels + 1] = { name = p.channel, zoneChannelID = p.at.zone, temporary = p.temporary, served = true } end
            srv.mine.channels[p.channel:lower()] = true
            refresh(p.at)
            if p.frame then d.AddChatWindowChannel(p.frame, p.channel) end
        end,
        events = function(p)
            if p.who then
                local row, i = shownRow(p.channel)
                if row and p.at.announce and not p.at.zone then fire("CHAT_MSG_CHANNEL_JOIN", k.payload("", row, i, { name = p.who, guid = guidOf(p.who) })) end
                return
            end
            notice("YOU_JOINED", p.channel)
            fire("CHANNEL_UI_UPDATE")
        end,
        failed = function(p, result)
            if not p.who then joining(-1) end
            if p.who or result == "ignored-silently" then return end
            if result == "already-member" then return notice("PLAYER_ALREADY_MEMBER", p.channel, me()) end
            if result == "wrong-password" then fire("CHANNEL_PASSWORD_REQUEST", p.channel) end
            notice(({ ["invalid-name"] = "INVALID_NAME", banned = "BANNED", ["wrong-password"] = "WRONG_PASSWORD" })[result], p.channel)
        end,
    })
    define("chatleave", "channel", {
        failures = "not-member",
        done = "left",
        args = needName("chatleave"),
        stage = function(p, by)
            local c = channels()[p.channel:lower()]
            if not c or not at(c.members, by) then return "not-member" end
            p.at, p.channel = c, c.name
        end,
        accepted = function(p)
            p.owner = leaveChannel(p.at, actor(p))
            p.at = picture(p.at)
        end,
        commit = function(p)
            p.row, p.index = shownRow(p.channel)
            if p.who then return refresh(p.at) end
            for i = 1, d.GetNumDisplayChannels() do if select(4, d.GetChannelDisplayInfo(i)) == p.index then p.display = i break end end
            unshow(p.channel)
        end,
        events = function(p)
            if not p.row then return end
            if p.who then
                if p.at.announce and not p.at.zone then fire("CHAT_MSG_CHANNEL_LEAVE", k.payload("", p.row, p.index, { name = p.who, guid = guidOf(p.who) })) end
                if p.owner then notice("OWNER_CHANGED", p.channel, p.owner) end
                return
            end
            fire("CHAT_MSG_CHANNEL_NOTICE", k.payload("YOU_LEFT", p.row, p.index, {}))
            if p.display then fire("CHANNEL_LEFT", p.display, p.channel) end
            fire("CHANNEL_UI_UPDATE")
        end,
        failed = function(p, result) if not p.who and result == "not-member" then notice("NOT_MEMBER", p.channel) end end,
    })
    -- The owner and the moderators run a channel. what is one of these, name the player it is about.
    local ACTS = { kick = "PLAYER_KICKED", ban = "PLAYER_BANNED", unban = "PLAYER_UNBANNED", invite = "PLAYER_INVITED", owner = "OWNER_CHANGED", moderator = "SET_MODERATOR",
        unmoderator = "UNSET_MODERATOR", password = "PASSWORD_CHANGED", announce = "ANNOUNCEMENTS_ON" }
    define("chatmod", "channel what name password", {
        failures = "not-member not-moderator not-owner target-not-found not-banned already-member target-banned",
        args = function(args)
            needName("chatmod")(args)
            if not ACTS[args.what] then error("chatmod: what is kick, ban, unban, invite, owner, moderator, unmoderator, password or announce", 0) end
            if args.what ~= "password" and args.what ~= "announce" then args.name = args.name or me() end
        end,
        stage = function(p, by)
            local c, what = channels()[p.channel:lower()], p.what
            if not c or not at(c.members, by) then return "not-member" end
            p.at, p.channel, p.name = c, c.name, p.name and proper(p.name)
            if what == "invite" then
                if offline(p.name) then return "target-not-found" end
                if at(c.members, p.name) then return "already-member" end
                return c.banned[p.name] and "target-banned" or nil
            end
            if what == "owner" and c.owner ~= by then return "not-owner" end
            if what ~= "owner" and not c.moderators[by] then return "not-moderator" end
            if what == "password" or what == "announce" then return end
            if offline(p.name) then return "target-not-found" end
            if what == "unban" then return not c.banned[p.name] and (forever and "target-not-found" or "not-banned") or nil end
            if not at(c.members, p.name) then return "target-not-found" end
            if p.name == c.owner and by ~= c.owner then return "not-owner" end
        end,
        accepted = function(p)
            local c, what = p.at, p.what
            if what == "password" then c.password = p.password ~= "" and p.password or nil
            elseif what == "announce" then c.announce = not c.announce
            elseif what == "unban" then c.banned[p.name] = nil
            elseif what == "owner" then c.owner, c.moderators[p.name] = p.name, true
            elseif what == "moderator" then c.moderators[p.name] = true
            elseif what == "unmoderator" then c.moderators[p.name] = nil
            elseif what == "kick" or what == "ban" then
                if what == "ban" then c.banned[p.name] = true end
                p.owner = leaveChannel(c, p.name)
            end
            p.at = picture(c)
        end,
        commit = function(p)
            p.mine = p.name == me()
            p.row, p.index = shownRow(p.channel)
            p.unheard = p.what == "invite" and p.mine and ignores(p.who) -- the client drops an invitation of a player it ignores
            if p.unheard then return end
            if p.what == "invite" and p.mine then
                S.channels = S.channels or {}
                S.channels.invites = S.channels.invites or {}
                table.insert(S.channels.invites, { channel = p.channel, inviter = p.who })
            elseif p.mine and (p.what == "kick" or p.what == "ban") then unshow(p.channel)
            else refresh(p.at) end
        end,
        events = function(p)
            local what = p.what
            if what == "invite" then
                if p.unheard then return end
                if p.mine then fire("CHANNEL_INVITE_REQUEST", p.channel, p.who) elseif not p.who then notice("PLAYER_INVITED", p.channel, p.name) end
                return
            end
            if not p.row then return end
            local token = what == "announce" and not p.at.announce and "ANNOUNCEMENTS_OFF" or ACTS[what]
            local both = what == "kick" or what == "ban" or what == "unban"
            fire("CHAT_MSG_CHANNEL_NOTICE_USER", k.payload(token, p.row, p.index, { name = p.name or actor(p), playerName2 = both and actor(p) or nil }))
            if p.mine and (what == "kick" or what == "ban") then fire("CHANNEL_UI_UPDATE")
            elseif p.owner then notice("OWNER_CHANGED", p.channel, p.owner) end
        end,
        failed = function(p, result)
            if p.who or result == "ignored-silently" then return end
            local about = { ["target-not-found"] = "PLAYER_NOT_FOUND", ["not-banned"] = "PLAYER_NOT_BANNED", ["already-member"] = "PLAYER_ALREADY_MEMBER", ["target-banned"] = "PLAYER_INVITE_BANNED" }
            notice(about[result] or ({ ["not-member"] = "NOT_MEMBER", ["not-moderator"] = "NOT_MODERATOR", ["not-owner"] = "NOT_OWNER" })[result], p.channel, about[result] and p.name)
        end,
    })

    -- ===== the functions of the game =====
    -- With the server option each request goes out. Without it the older model answers, as before.
    -- SendChatMessage is in tests/harness.lua, and the addon messages are in tests/fake_defaults.lua.
    function st.sendChat(message, chatType, target)
        adopt()
        chatType = type(chatType) == "string" and chatType:upper() or "SAY"
        message = message == nil and "" or tostring(message)
        if message == "" and chatType ~= "AFK" and chatType ~= "DND" then return end
        if chatType == "CHANNEL" then target = nameOf(target) or tostring(target) end
        send("chatsend", { text = message, type = chatType, target = target })
    end
    -- Returns the result of the client. Success means that the message is on its way.
    function st.sendAddon(prefix, message, chatType, target, logged)
        adopt()
        local r = _G.Enum.SendAddonMessageResult
        chatType = type(chatType) == "string" and chatType:upper() or "PARTY"
        if type(prefix) ~= "string" or prefix == "" or #prefix > PREFIX then return r.InvalidPrefix end
        if type(message) ~= "string" or #message > LONGEST or message:find("%z") then return r.InvalidMessage end
        if not TYPES[chatType] or chatType == "EMOTE" or chatType == "RAID_WARNING" or chatType == "CHANNEL" and not forever then return r.InvalidChatType end
        if chatType == "WHISPER" and (type(target) ~= "string" or not target:find("%S")) then return r.TargetRequired end
        if chatType == "CHANNEL" then
            target = nameOf(target)
            if not target or not shownRow(target) then return r.InvalidChannel end
        end
        if (chatType == "PARTY" or chatType == "RAID" or chatType == "INSTANCE_CHAT") and not S.group then return r.NotInGroup end
        if (chatType == "GUILD" or chatType == "OFFICER") and not S.guild then return r.NotInGuild end
        if chatType ~= "WHISPER" or S.instance and S.instance.type and S.instance.type ~= "none" then
            local all = st.addonBudget or {}
            st.addonBudget = all
            local b = all[prefix] or { left = BURST, at = st.now }
            all[prefix] = b
            b.left, b.at = math.min(BURST, b.left + (st.now - b.at)), st.now
            if b.left < 1 then return r.AddonMessageThrottle end
            b.left = b.left - 1
        end
        send("chataddon", { prefix = prefix, text = message, type = chatType, target = target, logged = logged or nil })
        return r.Success
    end
    local function request(names, fn)
        for name in names:gmatch("%S+") do
            local older = d[name]
            d[name] = function(...)
                if srv.on then adopt(); return fn(older, ...) end
                if older then return older(...) end
                if st.onEmpty then st.onEmpty(name, ...) end
            end
        end
    end
    local function join(temporary)
        return function(_, name, password, frame)
            if type(name) ~= "string" or not name:find("%S") or #(S.channels or {}) + (st.joining or 0) >= MOST_CHANNELS then return end
            d.DeclineChannelInvite(name)
            joining(1)
            local shown = shownRow(name)
            send("chatjoin", { channel = shown and shown.name or name, password = password, frame = frame, temporary = temporary })
            local row = shownRow(name)
            return row and row.zoneChannelID or 0, row and row.name or name
        end
    end
    request("JoinPermanentChannel JoinChannelByName", join())
    request("JoinTemporaryChannel", join(true))
    request("LeaveChannelByName", function(older, which)
        local c = k.findChannel(S.channels or {}, which)
        if c and c.leavePrevented then return older(which) end
        send("chatleave", { channel = c and c.name or tostring(which) })
    end)
    -- Without the option tests/fake_channelactions.lua answers these.
    local WHAT = { ChannelKick = "kick", ChannelBan = "ban", ChannelUnban = "unban", ChannelInvite = "invite", SetChannelOwner = "owner",
        ChannelModerator = "moderator", ChannelUnmoderator = "unmoderator", ChannelToggleAnnouncements = "announce", SetChannelPassword = "password" }
    function st.channelRequest(name, which, value)
        adopt()
        local p = { channel = nameOf(which) or tostring(which), what = WHAT[name] }
        if p.what == "password" then p.password = value or ""
        elseif p.what ~= "announce" then
            if type(value) ~= "string" or not value:find("%S") then return end
            p.name = value
        end
        send("chatmod", p)
    end
end
