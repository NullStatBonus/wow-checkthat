-- Guilds on the shared offline server (#1141, tools/server-rules/guild.md). Written new for CheckThat. No emulator code is copied or translated.
-- The server keeps the player's guild in st.server.mine.guild, in the shape of S.guild. The client keeps S.guild, what the last answer told it.
-- The other members are players of the test (ctx.server.act). No recording of a guild exists, so every order of events is assumed (gap R8).
-- The rights of the player are the fields of ctx.character({ guild = ... }). Another member has every right on the first two ranks and none below,
-- as in a new guild. The same counts for the player after a change of rank.
-- S is the state of tests/fake_character.lua. d holds its functions of the game, k its helpers.
return function(st, client, d, k)
    local S = setmetatable({}, { __index = function(_, key) return k.state()[key] end, __newindex = function(_, key, v) k.state()[key] = v end })
    local srv, forever = st.server, client == "forever"
    local fire = k.fire
    local RIGHTS = { "canInvite", "canRemove", "canPromote", "canDemote", "canEditMOTD", "canEditPublicNote", "canEditOfficerNote", "canViewOfficerNote",
        "canEditGuildInfo", "isOfficer" }
    local FIELDS = { "name", "rank", "rankIndex", "ranks", "rankFlags", "motd", "infoText", "canReplaceMaster" }
    local DEFAULT = { "Guild Master", "Officer", "Veteran", "Member", "Initiate" }
    local MOTD, NOTE, INFO, RANK, MOST_RANKS, FEWEST_RANKS = 128, 31, 500, 15, 10, forever and 2 or 5
    local function me() return (d.UnitName("player")) end
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for key, v in pairs(t) do c[key] = copy(v) end; return c end
    local function text(key, ...) local t = _G[key] or key; return select("#", ...) > 0 and t:format(...) or t end
    local function say(key, ...) fire("CHAT_MSG_SYSTEM", text(key, ...)) end

    -- ===== what the server keeps =====
    local function guild() return srv.mine.guild end
    local function isMe(m) return m.isSelf or m.name == me() or m.guid ~= nil and m.guid == d.UnitGUID("player") end
    local function member(g, name) for i, m in ipairs(g.members) do if m.name == name or isMe(m) and name == me() then return m, i end end end
    local function belongs(g, name) return name == me() or member(g, name) ~= nil end
    local function rankOf(g, name) if name == me() then return g.rankIndex or 1 end; return member(g, name).rankIndex or 1 end
    local function ranksOf(g) return g.ranks and #g.ranks > 0 and g.ranks or DEFAULT end
    local function lowest(g) return math.max(#ranksOf(g) - 1, 1) end
    local function setRank(g, name, rank)
        local m, label = member(g, name), ranksOf(g)[rank + 1]
        if m then m.rankIndex, m.rank = rank, label end
        if name ~= me() then return end
        g.rankIndex, g.rank = rank, label
        for _, key in ipairs(RIGHTS) do g[key] = rank <= 1 end
    end
    local function can(g, name, right)
        if name == me() then return g.rankIndex == 0 or g[right] == true end
        return rankOf(g, name) <= 1
    end
    local function others(g) local n = 0; for _, m in ipairs(g.members) do if not isMe(m) then n = n + 1 end end; return n end
    local function set(g) srv.mine.guild, srv.mine.guildInvites = g, {} end
    -- The server knows a name in any case, with or without the realm of the player. The player is always me().
    local function key(name)
        local realm = "-" .. (_G.GetRealmName() or ""):gsub("%s", ""):lower()
        name = name:lower()
        return #realm > 1 and name:sub(-#realm) == realm and name:sub(1, -#realm - 1) or name
    end
    function st.sameName(a, b) return key(a) == key(b) end
    local function proper(name)
        if type(name) ~= "string" then return name end
        local g = guild()
        if key(name) == key(me()) then return me() end
        for _, m in ipairs(g and g.members or {}) do if key(m.name) == key(name) then return isMe(m) and me() or m.name end end
        for other in pairs(g and srv.mine.guildInvites or {}) do if key(other) == key(name) then return other end end
        return name
    end
    -- What ctx.character set is new to the server. served marks what the server told the client.
    -- guildShown is the name that the client shows. guildEpoch counts the guilds of the test: a request to an older one is dropped.
    local TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
    local function unit(name) for _, token in ipairs(TOKENS) do if d.UnitName(token) == name then return token end end end
    local function identify(m)
        if isMe(m) then m.guid = m.guid or d.UnitGUID("player") return end
        local guids, token = srv.mine.guids or {}, unit(m.name)
        srv.mine.guids = guids
        m.guid = m.guid or token and d.UnitGUID(token) or guids[m.name] or st.newMember({ name = m.name }).guid
        guids[m.name] = m.guid
    end
    local function adopt()
        local shown, mine = S.guild, srv.mine
        if shown and not shown.served then
            shown.served, shown.members, mine.guildShown = true, shown.members or {}, shown.name
            for _, m in ipairs(shown.members) do identify(m) end
            set(copy(shown))
            mine.guildEpoch = (mine.guildEpoch or 0) + 1
        elseif not shown and mine.guildShown then -- the test took it away
            mine.guild, mine.guildShown, mine.guildEpoch = nil, nil, (mine.guildEpoch or 0) + 1
        elseif shown and shown.name ~= mine.guildShown then -- the older model gave the guild a new name
            if mine.guild and mine.guild.name == mine.guildShown then mine.guild.name = shown.name end
            mine.guildShown = shown.name
        end
        local asked = S.guildInvitation
        if asked and not asked.served then
            asked.served, mine.guildAskedShown = true, true
            mine.guildAsked = { from = asked.inviter, guild = copy(asked.guild) }
        elseif not asked and mine.guildAskedShown then mine.guildAsked, mine.guildAskedShown = nil, nil end
    end

    st.adoptGuild = adopt

    -- ===== what the client hears =====
    -- The client keeps its own order and selection of the members.
    local function show(p)
        local new, shown = p.guild, S.guild
        for _, token in ipairs(TOKENS) do -- the same player as a unit
            local r, name = k.unitRec(token), d.UnitName(token)
            local m = new and r and name and name ~= me() and member(new, name)
            if m then r.guildName, r.guildRank, r.guildRankIndex = new.name, m.rank, m.rankIndex
            elseif r and name and (p.name == name or p.ended) and r.guildName == p.from then r.guildName, r.guildRank, r.guildRankIndex = nil, nil, nil end
        end
        if not new then S.guild, srv.mine.guildShown = nil, nil return end
        srv.mine.guildShown = new.name
        new = copy(new)
        if not shown or shown.name ~= new.name then S.guild = new; new.served = true return end
        local selected = shown.members[shown.selection or 0]
        local rows, list = {}, {}
        for _, m in ipairs(new.members) do rows[m.name] = m end
        for _, m in ipairs(shown.members) do
            local row = rows[m.name]
            if row then
                for key in pairs(m) do if row[key] == nil then m[key] = nil end end
                for key, v in pairs(row) do m[key] = v end
                list[#list + 1], rows[m.name] = m, nil
            end
        end
        for _, m in ipairs(new.members) do if rows[m.name] then list[#list + 1] = m end end
        shown.members, shown.selection = list, 0
        for i, m in ipairs(list) do if m == selected then shown.selection = i end end
        for _, key in ipairs(FIELDS) do shown[key] = new[key] end
        for _, key in ipairs(RIGHTS) do shown[key] = new[key] end
    end
    local LINES = { ["target-not-found"] = "ERR_GUILD_PLAYER_NOT_FOUND_S", ["not-in-guild"] = "ERR_GUILD_PLAYER_NOT_IN_GUILD", ignored = "ERR_IGNORING_YOU_S",
        ["not-allied"] = "ERR_GUILD_NOT_ALLIED", ["target-in-guild"] = "ERR_ALREADY_IN_GUILD_S", ["target-already-invited"] = "ERR_ALREADY_INVITED_TO_GUILD_S",
        ["no-permission"] = "ERR_GUILD_PERMISSIONS", ["leader-cannot-leave"] = "ERR_GUILD_LEADER_LEAVE", ["not-a-member"] = "ERR_GUILD_PLAYER_NOT_IN_GUILD_S",
        ["target-is-leader"] = "ERR_GUILD_LEADER_LEAVE", ["rank-too-high"] = "ERR_GUILD_RANK_TOO_HIGH_S", ["rank-too-low"] = "ERR_GUILD_RANK_TOO_LOW_S",
        ["self-target"] = "ERR_GUILD_NAME_INVALID" }
    local QUIET = forever and { ["not-in-guild"] = true, ["not-a-member"] = true, ignored = true } or {} -- a modern server says nothing then

    -- ===== flows =====
    local function known(kind, args, names)
        for key in pairs(args) do
            if not (" " .. names .. " "):find(" " .. tostring(key) .. " ", 1, true) then
                error(kind .. " has an unknown key " .. tostring(key) .. " (" .. (names == "" and "it has none" or names:gsub(" ", ", ")) .. ")", 0)
            end
        end
    end
    local function actor(p) return p.who or me() end
    local function inGuild(kind, who)
        local g = guild()
        if not g or not member(g, who) then error(kind .. ": " .. who .. " is not in the player's guild", 0) end
    end
    local function define(kind, names, flow)
        local failures, stage, accepted = {}, flow.stage, flow.accepted
        for name in ("not-in-guild ignored-silently " .. (flow.failures or "")):gmatch("%S+") do failures[name] = true end
        flow.failures, flow.line, flow.done = failures, "guild", flow.done or "done"
        flow.stage = function(v, p)
            adopt()
            if p.sentTo and p.sentTo ~= (srv.mine.guildEpoch or 0) then return "ignored-silently" end -- the test set another guild since
            if not flow.outside and not guild() then return "not-in-guild" end
            return stage(p, guild(), actor(p))
        end
        flow.accepted = function(p) accepted(p, guild(), actor(p)); p.guild = guild() and copy(guild()) end
        flow.commit = flow.commit or show
        flow.events = flow.events or function() fire("GUILD_ROSTER_UPDATE", true) end
        flow.failed = flow.failed or function(p, result)
            local line = not p.who and not QUIET[result] and not (flow.silent and flow.silent(p)) and LINES[result]
            if line then say(line, p.name) end
        end
        flow.direct = function(args, who)
            known(kind, args, names)
            adopt()
            who, args.name = proper(who), proper(args.name)
            if flow.args then flow.args(args, who) else inGuild(kind, who) end
            local m = guild() and member(guild(), who)
            if m and not m.online and kind ~= "guildonline" then error(kind .. ": " .. who .. " is offline. Send guildonline first", 0) end
            local p = copy(args)
            p.who = who
            return srv.send(kind, p, args, who, true)
        end
        srv.define(kind, flow)
    end

    define("guildinvite", "name guild", {
        failures = "target-not-found ignored not-allied target-in-guild target-already-invited no-permission",
        done = "invited",
        outside = true,
        args = function(args, who)
            args.name = args.name or me()
            if args.name ~= me() then return inGuild("guildinvite", who) end
            if type(args.guild) ~= "table" or type(args.guild.name) ~= "string" then error("guildinvite needs guild = { name = \"...\" }", 0) end
        end,
        stage = function(p, g, by)
            p.name = proper(p.name)
            if p.name == me() then
                if not p.who then return g and "target-in-guild" or "not-in-guild" end
                p.mine = true
                return g and "target-in-guild" or srv.mine.guildAsked and "target-already-invited" or nil
            end
            local token = unit(p.name)
            local gone = token and not d.UnitIsConnected(token)
            if gone and not forever then return "target-not-found" end
            if not g then return "not-in-guild" end
            if gone then return "target-not-found" end
            if token and not d.UnitCanCooperate("player", token) then return "not-allied" end
            if member(g, p.name) or token and (k.unitRec(token) or {}).guildName then return "target-in-guild" end
            if srv.mine.guildInvites[p.name] then return "target-already-invited" end
            if not can(g, by, "canInvite") then return "no-permission" end
        end,
        accepted = function(p, _, by)
            if p.mine then
                local new = st.newGuild(p.guild)
                new.members = new.members or {}
                if #new.members == 0 then new.members[1] = { name = p.who, rankIndex = 0, online = true } end
                srv.mine.guildAsked = { from = p.who, guild = new }
            else srv.mine.guildInvites[p.name] = by end
        end,
        commit = function(p)
            local asked = srv.mine.guildAsked
            if not p.mine or not asked then return end
            if S.player.autoDeclineGuild then srv.mine.guildAsked, p.mine = nil, nil return end -- the client declines by itself
            S.guildInvitation, srv.mine.guildAskedShown = { inviter = asked.from, guild = copy(asked.guild), served = true }, true
        end,
        events = function(p)
            local v = S.guildInvitation
            if p.mine and v then fire("GUILD_INVITE_REQUEST", v.inviter, v.guild.name, v.guild.achievementPoints or 0, "", nil, nil)
            elseif not p.who then say("ERR_GUILD_INVITE_S", p.name) end
        end,
    })
    define("guildanswer", "answer unit", {
        done = "answered",
        outside = true,
        args = function(args, who)
            args.answer = args.answer or "yes"
            if args.answer ~= "yes" and args.answer ~= "no" then error("guildanswer needs answer: yes or no", 0) end
            if not guild() or not srv.mine.guildInvites[who] then error("guildanswer: " .. who .. " has no invitation to the player's guild", 0) end
        end,
        stage = function(p, g)
            if p.who then
                local token = unit(p.who)
                local elsewhere = token and ((k.unitRec(token) or {}).guildName or not d.UnitCanCooperate("player", token))
                return (not g or not srv.mine.guildInvites[p.who] or p.answer == "yes" and elsewhere) and "ignored-silently" or nil
            end
            if g or not srv.mine.guildAsked then return "ignored-silently" end
        end,
        refused = function(p) if not p.who then srv.mine.guildAsked = nil elseif guild() then srv.mine.guildInvites[p.who] = nil end end,
        accepted = function(p, g)
            if p.who then
                p.inviter, srv.mine.guildInvites[p.who] = srv.mine.guildInvites[p.who], nil
                if p.answer == "no" then return end
                local m = copy(p.unit or {})
                m.name, m.online, m.note = p.who, true, ""
                identify(m)
                g.members[#g.members + 1] = m
                setRank(g, p.who, lowest(g))
            else
                local asked = srv.mine.guildAsked
                srv.mine.guildAsked = nil
                if p.answer == "no" then return end
                g = asked.guild
                g.members = g.members or {}
                if not g.ranks or #g.ranks == 0 then g.ranks = copy(DEFAULT) end
                for _, m in ipairs(g.members) do m.rank = m.rank or g.ranks[(m.rankIndex or 1) + 1]; identify(m) end
                if not member(g, me()) then
                    g.members[#g.members + 1] = { name = me(), guid = d.UnitGUID("player"), isSelf = true, online = true, note = "", level = d.UnitLevel("player"), class = select(2, d.UnitClass("player")) }
                end
                set(g)
                setRank(g, me(), lowest(g))
            end
        end,
        commit = function(p) if p.answer == "yes" then show(p) end end,
        events = function(p)
            if p.answer == "no" then
                if p.who and p.inviter == me() and not forever then say("ERR_GUILD_DECLINE_S", p.who) end -- modern servers tell the inviter nothing
                return
            end
            if not p.who then fire("PLAYER_GUILD_UPDATE", "player") end
            say("ERR_GUILD_JOIN_S", actor(p))
            fire("GUILD_ROSTER_UPDATE", p.who ~= nil)
            if not p.who and forever then fire("GUILD_MOTD", p.guild.motd or "") end
        end,
    })
    -- The player is out of the guild. line tells how.
    local function out(line, ...)
        say(line, ...)
        fire("PLAYER_GUILD_UPDATE", "player")
        fire("GUILD_ROSTER_UPDATE", false)
    end
    local function drop(p, g, name)
        p.name, p.from = name, g.name
        if name == me() then p.mine = true; set(nil) return end
        table.remove(g.members, select(2, member(g, name)))
    end
    define("guildleave", "", {
        failures = "leader-cannot-leave",
        done = "left",
        stage = function(_, g, by)
            if rankOf(g, by) == 0 and (by ~= me() or others(g) > 0) then return "leader-cannot-leave" end
        end,
        accepted = function(p, g, by)
            local ended = rankOf(g, by) == 0
            drop(p, g, by)
            p.ended = ended
        end,
        events = function(p)
            if p.mine then if p.ended then out("ERR_GUILD_DISBANDED") else out("ERR_GUILD_QUIT_S", p.from) end return end
            say("ERR_GUILD_LEAVE_S", p.name)
            fire("GUILD_ROSTER_UPDATE", true)
        end,
    })
    define("guildremove", "name", {
        failures = "no-permission not-a-member target-is-leader rank-too-high",
        done = "removed",
        stage = function(p, g, by)
            p.name = p.name or me()
            if not can(g, by, "canRemove") then return "no-permission" end
            if not belongs(g, p.name) then return "not-a-member" end
            if rankOf(g, p.name) == 0 then return "target-is-leader" end
            if rankOf(g, p.name) <= rankOf(g, by) then return "rank-too-high" end
        end,
        accepted = function(p, g) drop(p, g, p.name) end,
        events = function(p)
            if p.mine then return out("ERR_GUILD_REMOVE_SELF") end
            say("ERR_GUILD_REMOVE_SS", p.name, actor(p))
            fire("GUILD_ROSTER_UPDATE", true)
        end,
    })
    -- One step up or down, or on Forever straight to a rank (rank 1 is the leader).
    define("guildrank", "name step rank", {
        failures = "no-permission not-a-member self-target rank-too-high rank-too-low",
        args = function(args, who)
            inGuild("guildrank", who)
            if args.rank == nil and args.step ~= "up" and args.step ~= "down" then error("guildrank needs step = \"up\" or \"down\"", 0) end
        end,
        stage = function(p, g, by)
            p.name = p.name or me()
            if p.rank and not belongs(g, p.name) then return "ignored-silently" end
            if p.rank then
                if type(p.rank) ~= "number" or p.rank < 2 or not (g.ranks or {})[p.rank] then return "ignored-silently" end
                if rankOf(g, p.name) == 0 or rankOf(g, p.name) == p.rank - 1 then return "ignored-silently" end -- the leader changes with guildleader only
                p.step = p.rank - 1 < rankOf(g, p.name) and "up" or "down"
            end
            if not can(g, by, p.step == "up" and "canPromote" or "canDemote") then return "no-permission" end
            if not belongs(g, p.name) then return "not-a-member" end
            if p.name == by then return "self-target" end
            if p.rank then return end -- the rank of the sender is not compared here
            local from, own = rankOf(g, p.name), rankOf(g, by)
            if p.step == "up" and from - own < 2 or p.step == "down" and from <= own then return "rank-too-high" end
            if p.step == "down" and from >= lowest(g) then return "rank-too-low" end
        end,
        accepted = function(p, g)
            setRank(g, p.name, p.rank and p.rank - 1 or rankOf(g, p.name) + (p.step == "up" and -1 or 1))
            p.label = (g.ranks or {})[rankOf(g, p.name) + 1] or ""
        end,
        events = function(p)
            say(p.step == "up" and "ERR_GUILD_PROMOTE_SSS" or "ERR_GUILD_DEMOTE_SSS", actor(p), p.name, p.label)
            fire("GUILD_ROSTER_UPDATE", true)
            if p.name == me() then fire("GUILD_RANKS_UPDATE") end
        end,
    })
    define("guildleader", "name", {
        failures = "no-permission not-a-member",
        stage = function(p, g, by)
            p.name = p.name or me()
            if rankOf(g, by) ~= 0 then return "no-permission" end
            if not belongs(g, p.name) then return "not-a-member" end
            if p.name == by then return "ignored-silently" end
        end,
        accepted = function(p, g, by)
            setRank(g, by, forever and lowest(g) or 1)
            setRank(g, p.name, 0)
        end,
        events = function(p)
            say("ERR_GUILD_LEADER_CHANGED_SS", actor(p), p.name)
            fire("GUILD_ROSTER_UPDATE", true)
            if p.name == me() or not p.who then fire("GUILD_RANKS_UPDATE") end
        end,
    })
    define("guilddisband", "", {
        failures = "no-permission",
        done = "disbanded",
        stage = function(_, g, by) if rankOf(g, by) ~= 0 then return "no-permission" end end,
        accepted = function(p, g) p.from, p.ended = g.name, true; set(nil) end,
        events = function() out("ERR_GUILD_DISBANDED") end,
        failed = function(p, result) if not p.who and not forever then say(LINES[result]) end end,
    })
    define("guildmotd", "text", {
        failures = "no-permission",
        stage = function(p, g, by)
            if type(p.text) ~= "string" or #p.text > MOTD or forever and p.text == (g.motd or "") then return "ignored-silently" end
            if not can(g, by, "canEditMOTD") then return "no-permission" end
        end,
        accepted = function(p, g) g.motd = p.text end,
        events = function(p) fire("GUILD_MOTD", p.text) end,
    })
    define("guildinfo", "text", {
        failures = "no-permission",
        stage = function(p, g, by)
            if type(p.text) ~= "string" or #p.text > INFO then return "ignored-silently" end
            if not can(g, by, "canEditGuildInfo") then return "no-permission" end
        end,
        accepted = function(p, g) g.infoText = p.text end,
        silent = function() return forever end,
        commit = function(p) if not p.who then show(p) end end, -- the others read it with the next roster
        events = function() end, -- the server sends no notice
    })
    define("guildnote", "name text public", {
        failures = "no-permission not-a-member",
        stage = function(p, g, by)
            if type(p.text) ~= "string" or #p.text > NOTE then return "ignored-silently" end
            if not can(g, by, p.public and "canEditPublicNote" or "canEditOfficerNote") then return "no-permission" end
            if not member(g, p.name) then return "not-a-member" end
        end,
        accepted = function(p, g) member(g, p.name)[p.public and "note" or "officerNote"] = p.text end,
        -- On Era only the one who wrote it gets a new roster.
        commit = function(p) if forever or not p.who then show(p) end end,
        events = function(p) if forever or not p.who then fire("GUILD_ROSTER_UPDATE", true) end end,
    })
    -- The control window of the leader. what is add, delete, save, up or down. index is the rank, from 1.
    define("guildranks", "", {
        failures = "no-permission",
        args = function() error("another player cannot guildranks", 0) end,
        silent = function(p) return forever and p.what ~= "save" end,
        stage = function(p, g)
            if g.rankIndex ~= 0 then return "no-permission" end
            local n, what = #ranksOf(g), p.what
            local named = type(p.text) == "string" and p.text ~= ""
            if named and #p.text > RANK then return "ignored-silently" end
            if what == "add" then return (n >= MOST_RANKS or not named) and "ignored-silently" or nil end
            if type(p.index) ~= "number" or not ranksOf(g)[p.index] then return "ignored-silently" end
            if what == "delete" and (n <= FEWEST_RANKS or p.index == 1 or not forever and p.index ~= n) then return "ignored-silently" end
            p.to = what == "up" and p.index - 1 or what == "down" and p.index + 1 or p.index
            if what ~= "save" and what ~= "delete" and (p.index == 1 or p.to == 1 or p.to > n) then return "ignored-silently" end
        end,
        accepted = function(p, g)
            local index, to = p.index, p.to
            g.ranks, g.rankFlags = g.ranks and #g.ranks > 0 and g.ranks or copy(DEFAULT), g.rankFlags or {}
            local ranks, flags = g.ranks, g.rankFlags
            if p.what == "add" then ranks[#ranks + 1] = p.text
            elseif p.what == "save" then
                if type(p.text) == "string" and p.text ~= "" then ranks[index] = p.text end
                flags[index] = p.flags or flags[index]
            elseif p.what == "delete" then
                for i = index, #ranks do flags[i] = flags[i + 1] end
                table.remove(ranks, index)
                -- A member who still had the rank gets the one that takes its place, or the lowest.
                for _, m in ipairs(g.members) do
                    local rank = m.rankIndex or 1
                    if rank >= index then rank = rank - 1 end
                    m.rankIndex = math.min(rank, #ranks - 1)
                end
            else
                ranks[index], ranks[to], flags[index], flags[to] = ranks[to], ranks[index], flags[to], flags[index]
                for _, m in ipairs(g.members) do
                    local rank = (m.rankIndex or 1) + 1
                    m.rankIndex = (rank == index and to or rank == to and index or rank) - 1
                end
            end
            for _, m in ipairs(g.members) do m.rank = ranks[(m.rankIndex or 1) + 1] end
            g.rank = ranks[1]
        end,
        commit = function(p)
            show(p)
            local g, index = S.guild, p.index
            if not g then return end
            local selected, rights = g.selectedRank or 1, g.bank and g.bank.rankPermissions
            if p.what == "add" then d.GuildControlSetRank(#g.ranks)
            elseif p.what == "save" then if selected == index then g.draftFlags = nil end
            elseif p.what == "delete" then
                if rights then for i = index, #g.ranks + 1 do rights[i] = rights[i + 1] end end
                if selected > index or selected > #g.ranks then g.selectedRank = selected - 1 end
                if selected == index then g.draftFlags = nil end
            else
                if rights then rights[index], rights[p.to] = rights[p.to], rights[index] end
                if selected == index then g.selectedRank = p.to elseif selected == p.to then g.selectedRank = index end
            end
        end,
        events = function() fire("GUILD_RANKS_UPDATE"); fire("GUILD_ROSTER_UPDATE", false) end,
    })
    -- A member of the second rank takes over from a leader who is away. canReplaceMaster of the guild says that it is possible.
    define("guildtakeover", "", {
        failures = "no-permission",
        args = function() error("another player cannot guildtakeover", 0) end,
        stage = function(_, g) if g.rankIndex == 0 or not g.canReplaceMaster then return "no-permission" end end,
        accepted = function(p, g)
            for _, m in ipairs(g.members) do if m.rankIndex == 0 then p.old = m.name; setRank(g, m.name, lowest(g)) end end
            setRank(g, me(), 0)
            g.canReplaceMaster = false
        end,
        events = function(p)
            say("ERR_GUILD_LEADER_REPLACED", p.old or "", me())
            fire("GUILD_ROSTER_UPDATE", true)
            fire("GUILD_RANKS_UPDATE")
        end,
    })
    -- The client asks for the roster. The answer has all that the server knows.
    define("guildroster", "", {
        args = function() error("another player cannot guildroster", 0) end,
        stage = function() end,
        accepted = function() end,
        events = function() fire("GUILD_ROSTER_UPDATE", false) end,
        failed = function(_, result) if forever and result == "not-in-guild" then say(LINES[result]) end end,
    })
    -- A member logs in or out.
    define("guildonline", "online", {
        stage = function(p, g, by) if by == me() or (member(g, by).online == true) == (p.online ~= false) then return "ignored-silently" end end,
        accepted = function(p, g, by) member(g, by).online = p.online ~= false end,
        events = function(p)
            if p.online == false then say("ERR_FRIEND_OFFLINE_S", p.who) else say("ERR_FRIEND_ONLINE_SS", p.who, p.who) end
            fire("GUILD_ROSTER_UPDATE", true)
        end,
    })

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
        p.sentTo = srv.mine.guildEpoch or 0
        srv.send(kind, p, shown)
    end
    -- A name with or without its realm, in any case, as the roster has it. A unit token gives the name of the unit.
    local function named(who)
        if type(who) ~= "string" or who == "" then return end
        for _, m in ipairs(S.guild and S.guild.members or {}) do
            if key(m.name) == key(who) or key(m.name):match("^[^-]+") == key(who) then return isMe(m) and me() or m.name end
        end
        return d.UnitName(who) or who
    end
    local function byGUID(guid)
        for _, m in ipairs(S.guild and S.guild.members or {}) do if m.guid == guid then return isMe(m) and me() or m.name end end
    end
    local function toMember(kind, more)
        return function(who)
            local name = named(who)
            if not name then return end
            local p = { name = name }
            for key, v in pairs(more or {}) do p[key] = v end
            send(kind, p)
        end
    end
    request("GuildInvite C_GuildInfo.Invite", function(who)
        local name = named(who)
        if not name then return end
        if S.guild then S.guild.invites = S.guild.invites or {}; table.insert(S.guild.invites, name) end
        send("guildinvite", { name = name })
    end)
    local function answer(value)
        if not S.guildInvitation then return end
        S.guildInvitation, srv.mine.guildAskedShown = nil, nil
        send("guildanswer", { answer = value })
    end
    request("AcceptGuild", function() answer("yes") end)
    request("DeclineGuild", function() answer("no") end)
    request("GuildLeave C_GuildInfo.Leave", function() send("guildleave", {}) end)
    request("GuildDisband C_GuildInfo.Disband", function() send("guilddisband", {}) end)
    request("GuildUninvite C_GuildInfo.Uninvite", toMember("guildremove"))
    request("GuildPromote C_GuildInfo.Promote", toMember("guildrank", { step = "up" }))
    request("GuildDemote C_GuildInfo.Demote", toMember("guildrank", { step = "down" }))
    request("GuildSetLeader C_GuildInfo.SetLeader", toMember("guildleader"))
    request("C_GuildInfo.RemoveFromGuild", function(guid) if byGUID(guid) then send("guildremove", { name = byGUID(guid) }) end end)
    request("SetGuildMemberRank C_GuildInfo.SetGuildRankOrder", function(guid, rank) if byGUID(guid) then send("guildrank", { name = byGUID(guid), rank = rank }) end end)
    request("GuildSetMOTD C_GuildInfo.SetMOTD", function(message) send("guildmotd", { text = message }) end)
    request("SetGuildInfoText C_GuildInfo.SetInfoText", function(message) send("guildinfo", { text = message }) end)
    request("C_GuildInfo.SetNote", function(guid, message, public) if byGUID(guid) then send("guildnote", { name = byGUID(guid), text = message, public = public == true }) end end)
    for name, what in pairs({ GuildControlAddRank = "add", GuildControlDelRank = "delete", GuildControlSaveRank = "save", GuildControlShiftRankUp = "up", GuildControlShiftRankDown = "down" }) do
        request(name, function(value)
            local selected = d.GuildControlGetRank()
            local index = type(value) == "number" and value or selected
            if what == "add" and (type(value) ~= "string" or value == "") then return end
            if what == "delete" and d.GetNumMembersInRank(index) > 0 then return end -- the client tests this, the server does not
            send("guildranks", { what = what, index = index, text = type(value) == "string" and value or nil, flags = what == "save" and copy(S.guild and S.guild.draftFlags) or nil })
        end)
    end
    request("ReplaceGuildMaster", function() if d.CanReplaceGuildMaster() then send("guildtakeover", {}) end end)
    -- C_GuildInfo.GuildRoster is in tests/fake_capi_state.lua.
    function st.askRoster() adopt(); send("guildroster", {}) end
end
