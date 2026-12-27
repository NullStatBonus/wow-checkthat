-- Guilds on the shared offline server (#1141, tests/fake_guild.lua, tools/server-rules/guild.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "GUILD_INVITE_REQUEST", "GUILD_INVITE_CANCEL", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_MOTD", "GUILD_RANKS_UPDATE", "CHAT_MSG_SYSTEM" }
-- fn gets ctx, heard(), the events since its last call, and the client. seen is what a handler reads at the moment of an event.
local function on(clients, name, server, fn, stock)
    if stock and (os.getenv("CT_UI_SOURCE_ERA") or "") == "" then return end -- the window is Blizzard's code
    for client in clients:gmatch("%a+") do
        test("guild server: " .. client .. " " .. name, function()
            local ok, err
            local opts = {}
            if not stock then opts.uiSource = false end
            opts.hooks = { t = function(ctx)
                local got = {}
                local f = CreateFrame("Frame")
                for _, e in ipairs(EVENTS) do f:RegisterEvent(e) end
                f:SetScript("OnEvent", function(_, e, a, b)
                    if e == "CHAT_MSG_SYSTEM" then e = a elseif e == "GUILD_ROSTER_UPDATE" then e = "ROSTER:" .. tostring(a) elseif e == "GUILD_MOTD" then e = "MOTD:" .. tostring(a) end
                    got[#got + 1] = e
                end)
                local function heard() local text = table.concat(got, " | "); got = {}; return text end
                ok, err = pcall(fn, ctx, heard, client)
                return true
            end }
            local r = Runner.run({ toc = TOC[client], level = stock and 10 or 9, server = server, steps = { { hook = "t" } } }, opts)
            if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
            if not ok then error(err, 0) end
            if stock then T.eq(r.ok, true) end
        end)
    end
end
local BOTH = "era forever"
local function row(ctx, n) local log = ctx.server.log(); return log[n or #log] end
local RANKS = { "Master", "Officer", "Veteran", "Member", "Initiate" }
local function names() local out = {}; for i = 1, GetNumGuildMembers() do local name, _, rank = GetGuildRosterInfo(i); out[i] = name .. rank end; return table.concat(out, ",") end
local function alone(ctx) ctx.character({ guild = false, guildInvitation = false, player = { name = "Me" } }); ctx.settle() end
-- a guild with Ann (leader), Ben (officer), Cat (member) and Dan (lowest). rank: the rank index of the player, with every right on the first two
local function club(ctx, rank, more)
    local g = { name = "Club", rank = RANKS[rank + 1], rankIndex = rank, ranks = { unpack(RANKS) }, members = { { name = "Me", rankIndex = rank, isSelf = true, online = true },
        { name = "Ann", rankIndex = rank == 0 and 1 or 0, online = true, guid = "Player-1-A" }, { name = "Ben", rankIndex = 1, online = true, guid = "Player-1-B" },
        { name = "Cat", rankIndex = 3, online = true, guid = "Player-1-C" }, { name = "Dan", rankIndex = 4, online = false, guid = "Player-1-D" } } }
    if rank <= 1 then for _, key in ipairs({ "canInvite", "canRemove", "canPromote", "canDemote", "canEditMOTD", "canEditPublicNote", "canEditOfficerNote", "canEditGuildInfo" }) do g[key] = true end end
    for k, v in pairs(more or {}) do g[k] = v end
    ctx.character({ guild = false, player = { name = "Me" } }); ctx.character({ guild = g })
end
local function result(ctx) return row(ctx).result end
-- fn asks for something: the server says want, and the client hears line
local function ask(ctx, heard, fn, want, line) heard(); fn(); T.eq(heard(), ""); ctx.settle(); T.eq(result(ctx), want); T.eq(heard(), line or "") end

on(BOTH, "an invitation, a yes and a no", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1); ask(ctx, heard, function() C_GuildInfo.Invite("Eve") end, "invited", ERR_GUILD_INVITE_S:format("Eve")); T.eq(GetNumGuildMembers(), 5)
    T.eq(ctx.server.act("Eve", "guildanswer", { unit = { level = 12, class = "MAGE" } }), "answered"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), ERR_GUILD_JOIN_S:format("Eve") .. " | ROSTER:true")
    T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4,Eve4"); T.eq(select(4, GetGuildRosterInfo(6)), 12)
    C_GuildInfo.Invite("Fay"); ctx.settle(); heard(); ctx.server.act("Fay", "guildanswer", { answer = "no" }); ctx.settle(); T.eq(heard(), client == "era" and ERR_GUILD_DECLINE_S:format("Fay") or ""); T.eq(GetNumGuildMembers(), 6)
    ask(ctx, heard, function() C_GuildInfo.Invite("Fay") end, "invited", ERR_GUILD_INVITE_S:format("Fay"))
    ctx.server.act("Ben", "guildinvite", { name = "Gus" }); ctx.settle(); T.eq(heard(), ""); ctx.server.act("Gus", "guildanswer", { answer = "no" }); ctx.settle(); T.eq(heard(), "")
end)
on(BOTH, "the refusals of an invitation, each with its text", { delay = 1 }, function(ctx, heard, client)
    local function invite(name, want, line) ask(ctx, heard, function() GuildInvite(name) end, want, line) end
    alone(ctx); invite("Eve", "not-in-guild", client == "era" and ERR_GUILD_PLAYER_NOT_IN_GUILD or "")
    club(ctx, 1); ctx.character({ target = { name = "Orc", player = true, cooperative = false } }); invite("Orc", "not-allied", ERR_GUILD_NOT_ALLIED)
    ctx.character({ target = { name = "Gone", player = true, connected = false } }); invite("Gone", "target-not-found", ERR_GUILD_PLAYER_NOT_FOUND_S:format("Gone"))
    ctx.character({ target = { name = "Hal", player = true, guildName = "Other" } }); invite("Hal", "target-in-guild", ERR_ALREADY_IN_GUILD_S:format("Hal")); invite("cat", "target-in-guild", ERR_ALREADY_IN_GUILD_S:format("Cat"))
    invite("Eve", "invited", ERR_GUILD_INVITE_S:format("Eve")); invite("Eve", "target-already-invited", ERR_ALREADY_INVITED_TO_GUILD_S:format("Eve"))
    ctx.server.plan("guildinvite", { fail = "ignored" }); invite("Fay", "ignored", client == "era" and ERR_IGNORING_YOU_S:format("Fay") or "")
    club(ctx, 3); invite("Fay", "no-permission", ERR_GUILD_PERMISSIONS); invite("Cat", "target-in-guild", ERR_ALREADY_IN_GUILD_S:format("Cat"))
end)
on(BOTH, "the player is invited and joins at the lowest rank", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); heard(); local new = { name = "Club", ranks = RANKS, motd = "Hi", members = { { name = "Ann", rankIndex = 0, online = true } } }
    T.eq(ctx.server.act("Ann", "guildinvite", { guild = new }), "invited"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), "GUILD_INVITE_REQUEST"); T.eq(ctx.server.act("Eve", "guildinvite", { guild = new }), "target-already-invited")
    ctx.settle(); T.eq(heard(), ""); AcceptGuild(); T.eq(IsInGuild(), false); ctx.settle()
    T.eq(heard(), "PLAYER_GUILD_UPDATE | " .. ERR_GUILD_JOIN_S:format("Me") .. " | ROSTER:false" .. (client == "forever" and " | MOTD:Hi" or "")); T.eq(names(), "Ann0,Me4"); T.eq(table.concat({ GetGuildInfo("player") }, ","), "Club,Initiate,4")
    T.eq(ctx.server.act("Eve", "guildinvite", { guild = new }), "target-in-guild"); local n = #ctx.server.log(); AcceptGuild(); T.eq(#ctx.server.log(), n)
end)
on(BOTH, "the player declines, or declines every invitation", true, function(ctx, heard)
    alone(ctx); ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }); ctx.settle(); heard(); DeclineGuild(); ctx.settle(); T.eq(result(ctx), "answered"); T.eq(heard(), ""); T.eq(IsInGuild(), false)
    ctx.character({ guildInvitation = { inviter = "Ann", guild = { name = "Club", ranks = RANKS } } }); AcceptGuild(); ctx.settle(); T.eq(IsInGuild(), true)
    alone(ctx); ctx.character({ guildInvitation = { inviter = "Ann", guild = { name = "Club" } } }); T.eq(ctx.server.act("Eve", "guildinvite", { guild = { name = "New" } }), "target-already-invited"); ctx.character({ guildInvitation = false }); T.eq(ctx.server.act("Eve", "guildinvite", { guild = { name = "New" } }), "invited"); ctx.settle(); DeclineGuild(); ctx.settle()
    SetAutoDeclineGuildInvites(true); heard(); T.eq(ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }), "invited"); ctx.settle(); T.eq(heard(), ""); T.eq(ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }), "invited")
end)
on(BOTH, "members leave, and the player leaves", { delay = 1 }, function(ctx, heard)
    club(ctx, 1); heard(); T.eq(ctx.server.act("Ann", "guildleave"), "leader-cannot-leave"); T.eq(ctx.server.act("Cat", "guildleave"), "left"); T.eq(GetNumGuildMembers(), 5); ctx.settle(); T.eq(heard(), ERR_GUILD_LEAVE_S:format("Cat") .. " | ROSTER:true"); T.eq(names(), "Me1,Ann0,Ben1,Dan4")
    ask(ctx, heard, C_GuildInfo.Leave, "left", ERR_GUILD_QUIT_S:format("Club") .. " | PLAYER_GUILD_UPDATE | ROSTER:false"); T.eq(IsInGuild(), false); ctx.server.plan("guildinvite", { fail = "ignored" })
    club(ctx, 0); ask(ctx, heard, C_GuildInfo.Leave, "leader-cannot-leave", ERR_GUILD_LEADER_LEAVE); T.eq(IsInGuild(), true)
    club(ctx, 0, { members = { { name = "Me", rankIndex = 0, isSelf = true } } }); ask(ctx, heard, C_GuildInfo.Leave, "left", ERR_GUILD_DISBANDED .. " | PLAYER_GUILD_UPDATE | ROSTER:false"); T.eq(IsInGuild(), false)
end)
on(BOTH, "removing a member, and being removed", { delay = 1 }, function(ctx, heard, client)
    local function remove(name, want, line) ask(ctx, heard, function() C_GuildInfo.Uninvite(name) end, want, line) end
    club(ctx, 1); remove("Cat", "removed", ERR_GUILD_REMOVE_SS:format("Cat", "Me") .. " | ROSTER:true"); T.eq(names(), "Me1,Ann0,Ben1,Dan4")
    remove("Zoe", "not-a-member", client == "era" and ERR_GUILD_PLAYER_NOT_IN_GUILD_S:format("Zoe") or ""); remove("Ann", "target-is-leader", ERR_GUILD_LEADER_LEAVE); remove("Ben", "rank-too-high", ERR_GUILD_RANK_TOO_HIGH_S:format("Ben"))
    ask(ctx, heard, function() C_GuildInfo.RemoveFromGuild("Player-1-D") end, "removed", ERR_GUILD_REMOVE_SS:format("Dan", "Me") .. " | ROSTER:true")
    club(ctx, 3); remove("Dan", "no-permission", ERR_GUILD_PERMISSIONS); T.eq(ctx.server.act("Cat", "guildremove"), "no-permission"); T.eq(ctx.server.act("Ben", "guildremove"), "removed"); T.eq(IsInGuild(), true); ctx.settle()
    T.eq(heard(), ERR_GUILD_REMOVE_SELF .. " | PLAYER_GUILD_UPDATE | ROSTER:false"); T.eq(IsInGuild(), false)
end)
on(BOTH, "ranks go up and down one step", { delay = 1 }, function(ctx, heard)
    local function up(name, want, line) ask(ctx, heard, function() C_GuildInfo.Promote(name) end, want, line) end
    local function down(name, want, line) ask(ctx, heard, function() C_GuildInfo.Demote(name) end, want, line) end
    club(ctx, 1); up("Dan", "done", ERR_GUILD_PROMOTE_SSS:format("Me", "Dan", "Member") .. " | ROSTER:true"); up("Dan", "done", ERR_GUILD_PROMOTE_SSS:format("Me", "Dan", "Veteran") .. " | ROSTER:true"); up("Dan", "rank-too-high", ERR_GUILD_RANK_TOO_HIGH_S:format("Dan"))
    T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan2"); down("Cat", "done", ERR_GUILD_DEMOTE_SSS:format("Me", "Cat", "Initiate") .. " | ROSTER:true"); down("Cat", "rank-too-low", ERR_GUILD_RANK_TOO_LOW_S:format("Cat")); down("Ben", "rank-too-high", ERR_GUILD_RANK_TOO_HIGH_S:format("Ben"))
    up("Me", "self-target", ERR_GUILD_NAME_INVALID); club(ctx, 3); up("Dan", "no-permission", ERR_GUILD_PERMISSIONS); down("Dan", "no-permission", ERR_GUILD_PERMISSIONS)
    ctx.server.act("Ann", "guildrank", { step = "up" }); ctx.settle(); T.eq(heard(), ERR_GUILD_PROMOTE_SSS:format("Ann", "Me", "Veteran") .. " | ROSTER:true | GUILD_RANKS_UPDATE"); T.eq(select(3, GetGuildInfo("player")), 2)
end)
on("forever", "a jump to a rank", true, function(ctx, heard)
    club(ctx, 1); C_GuildInfo.SetGuildRankOrder("Player-1-D", 3); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan2"); C_GuildInfo.SetGuildRankOrder("Player-1-D", 5); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4")
    heard(); C_GuildInfo.SetGuildRankOrder("Player-1-D", 1); ctx.settle(); T.eq(result(ctx), "ignored-silently"); C_GuildInfo.SetGuildRankOrder("Player-1-D", 9); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(heard(), "")
end)
on(BOTH, "the lead changes hands", { delay = 1 }, function(ctx, heard, client)
    local function lead(name, want, line) ask(ctx, heard, function() C_GuildInfo.SetLeader(name) end, want, line) end
    club(ctx, 1); lead("Ben", "no-permission", ERR_GUILD_PERMISSIONS); club(ctx, 0); lead("Zoe", "not-a-member", client == "era" and ERR_GUILD_PLAYER_NOT_IN_GUILD_S:format("Zoe") or ""); lead("Me", "ignored-silently")
    lead("Cat", "done", ERR_GUILD_LEADER_CHANGED_SS:format("Me", "Cat") .. " | ROSTER:true | GUILD_RANKS_UPDATE"); T.eq(IsGuildLeader(), false); T.eq(select(3, GetGuildInfo("player")), client == "era" and 1 or 4); T.eq(CanGuildInvite(), client == "era")
    ctx.server.act("Cat", "guildleader"); ctx.settle(); T.eq(heard(), ERR_GUILD_LEADER_CHANGED_SS:format("Cat", "Me") .. " | ROSTER:true | GUILD_RANKS_UPDATE"); T.eq(IsGuildLeader(), true)
end)
on(BOTH, "a guild ends", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1); ask(ctx, heard, C_GuildInfo.Disband, "no-permission", client == "era" and ERR_GUILD_PERMISSIONS or ""); T.eq(ctx.server.act("Ann", "guilddisband"), "disbanded"); T.eq(IsInGuild(), true); ctx.settle(); T.eq(heard(), ERR_GUILD_DISBANDED .. " | PLAYER_GUILD_UPDATE | ROSTER:false"); T.eq(IsInGuild(), false)
    club(ctx, 0); ask(ctx, heard, C_GuildInfo.Disband, "disbanded", ERR_GUILD_DISBANDED .. " | PLAYER_GUILD_UPDATE | ROSTER:false")
end)
on(BOTH, "the message of the day, the info text and notes", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1); local function motd(text, want, line) ask(ctx, heard, function() C_GuildInfo.SetMOTD(text) end, want, line) end
    motd("Raid", "done", "MOTD:Raid"); T.eq(C_GuildInfo.GetMOTD(), "Raid"); motd("Raid", client == "era" and "done" or "ignored-silently", client == "era" and "MOTD:Raid" or ""); motd(("x"):rep(129), "ignored-silently"); T.eq(C_GuildInfo.GetMOTD(), "Raid")
    ctx.server.act("Ann", "guildmotd", { text = "Rest" }); ctx.settle(); T.eq(heard(), "MOTD:Rest"); T.eq(C_GuildInfo.GetMOTD(), "Rest")
    ask(ctx, heard, function() C_GuildInfo.SetInfoText("Rules") end, "done"); T.eq(C_GuildInfo.GetInfoText(), "Rules"); ask(ctx, heard, function() C_GuildInfo.SetInfoText(("x"):rep(501)) end, "ignored-silently")
    ask(ctx, heard, function() C_GuildInfo.SetNote("Player-1-C", "Tank", true) end, "done", "ROSTER:true"); T.eq(select(7, GetGuildRosterInfo(4)), "Tank"); ask(ctx, heard, function() C_GuildInfo.SetNote("Player-1-C", "Alt", false) end, "done", "ROSTER:true"); T.eq(select(8, GetGuildRosterInfo(4)), "Alt")
    ask(ctx, heard, function() C_GuildInfo.SetNote("Player-1-C", ("x"):rep(32), true) end, "ignored-silently"); T.eq(ctx.server.act("Ann", "guildnote", { name = "Zoe", text = "", public = true }), "not-a-member")
    club(ctx, 3); motd("No", "no-permission", ERR_GUILD_PERMISSIONS); ask(ctx, heard, function() C_GuildInfo.SetInfoText("No") end, "no-permission", client == "era" and ERR_GUILD_PERMISSIONS or ""); ask(ctx, heard, function() C_GuildInfo.SetNote("Player-1-C", "No", true) end, "no-permission", ERR_GUILD_PERMISSIONS)
end)
on(BOTH, "the leader adds, names and removes ranks", { delay = 1 }, function(ctx, heard)
    club(ctx, 0); GuildControlAddRank("Trial"); T.eq(GuildControlGetNumRanks(), 5); ctx.settle(); T.eq(GuildControlGetNumRanks(), 6); T.eq(result(ctx), "done"); ctx.server.act("Cat", "guildleave"); ctx.settle(); T.eq(GuildControlGetRankName(6), "Trial")
    GuildControlSetRank(6); GuildControlSaveRank("New"); ctx.settle(); T.eq(GuildControlGetRankName(6), "New"); GuildControlDelRank(6); ctx.settle(); T.eq(GuildControlGetNumRanks(), 5); local n = #ctx.server.log(); GuildControlDelRank(5); T.eq(#ctx.server.log(), n)
    GuildControlSetRank(1); GuildControlSaveRank(("x"):rep(16)); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(GuildControlGetRankName(1), "Master"); club(ctx, 1); GuildControlAddRank("No"); ctx.settle(); T.eq(result(ctx), "no-permission"); T.eq(GuildControlGetNumRanks(), 5)
end)
on(BOTH, "how many ranks a guild has, and members move up with a rank that goes", true, function(ctx, _, client)
    local ten = { unpack(RANKS) }; for i = 6, 10 do ten[i] = "R" .. i end
    club(ctx, 0, { ranks = ten }); GuildControlAddRank("Eleven"); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(GuildControlGetNumRanks(), 10)
    club(ctx, 0); ctx.server.act("Cat", "guildleave"); ctx.server.act("Me", "guildremove", { name = "Dan" }); ctx.settle(); GuildControlDelRank(5); ctx.settle(); T.eq(result(ctx), client == "era" and "ignored-silently" or "done"); T.eq(GuildControlGetNumRanks(), client == "era" and 5 or 4)
    club(ctx, 0); GuildControlDelRank(3); ctx.settle(); T.eq(result(ctx), client == "era" and "ignored-silently" or "done"); T.eq(GuildControlGetNumRanks(), client == "era" and 5 or 4)
    ctx.server.act("Ben", "guildonline", { online = false }); ctx.settle(); T.eq(names(), client == "era" and "Me0,Ann1,Ben1,Cat3,Dan4" or "Me0,Ann1,Ben1,Cat2,Dan3")
end)
on(BOTH, "a player is a member once, in any case of the name, and an offline member does nothing", true, function(ctx)
    club(ctx, 1); C_GuildInfo.Invite("Eve"); ctx.settle(); C_GuildInfo.Invite("EVE"); ctx.settle(); T.eq(result(ctx), "target-already-invited"); T.eq(ctx.server.act("ann", "guildmotd", { text = "x" }), "done"); T.eq(ctx.server.act("eve", "guildanswer"), "answered"); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4,Eve4")
    T.eq(ctx.server.act("Ann", "guildnote", { name = "cat", text = "Hi", public = true }), "done"); T.raises(function() ctx.server.act("Dan", "guildleave") end, "is offline")
end)
on(BOTH, "a refusal uses up an invitation, and a player who is gone is not found", true, function(ctx, _, client)
    alone(ctx); ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }); ctx.settle(); ctx.server.plan("guildanswer", { fail = "ignored-silently" }); AcceptGuild(); ctx.settle(); T.eq(ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }), "invited")
    alone(ctx); ctx.character({ target = { name = "Gone", player = true, connected = false } }); C_GuildInfo.Invite("Gone"); ctx.settle(); T.eq(result(ctx), client == "era" and "target-not-found" or "not-in-guild")
    club(ctx, 1); C_GuildInfo.Invite("Eve"); ctx.settle(); ctx.server.plan("guildanswer", { fail = "ignored-silently" }); ctx.server.act("Eve", "guildanswer"); T.raises(function() ctx.server.act("Eve", "guildanswer") end, "no invitation")
end)
on(BOTH, "each kind of note needs its own right", true, function(ctx)
    club(ctx, 3, { canEditPublicNote = true }); C_GuildInfo.SetNote("Player-1-C", "Tank", true); ctx.settle(); T.eq(result(ctx), "done"); C_GuildInfo.SetNote("Player-1-C", "Alt", false); ctx.settle(); T.eq(result(ctx), "no-permission")
end)
on(BOTH, "a member replaces a leader who is away", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1, { canReplaceMaster = true }); C_GuildInfo.Invite("Eve"); ctx.settle(); C_GuildInfo.SetInfoText("i"); ask(ctx, heard, ReplaceGuildMaster, "done", ERR_GUILD_LEADER_REPLACED:format("Ann", "Me") .. " | ROSTER:true | GUILD_RANKS_UPDATE")
    T.eq(IsGuildLeader(), true); T.eq(names(), "Me0,Ann4,Ben1,Cat3,Dan4"); T.eq(ctx.server.act("Eve", "guildanswer"), "answered"); ctx.settle(); T.eq(IsGuildLeader(), true); local n = #ctx.server.log(); ReplaceGuildMaster(); T.eq(#ctx.server.log(), n); C_GuildInfo.SetLeader("Cat"); ctx.settle(); T.eq(CanReplaceGuildMaster(), false)
end)
on("forever", "a jump never takes the lead away, and the same rank is no change", true, function(ctx, heard)
    club(ctx, 1); for _, x in ipairs({ { "A", 5 }, { "A", 3 }, { "C", 4 } }) do ask(ctx, heard, function() C_GuildInfo.SetGuildRankOrder("Player-1-" .. x[1], x[2]) end, "ignored-silently") end; T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4")
end)
on(BOTH, "an invitation to a guild and one to a group do not touch each other", { delay = 1 }, function(ctx, heard)
    alone(ctx); ctx.server.act("Zed", "groupinvite"); ctx.advance(0.3); ctx.server.act("Ann", "guildinvite", { guild = { name = "Club" } }); ctx.advance(0.3); C_GuildInfo.GuildRoster(); ctx.settle(); T.eq(heard():find("GUILD_INVITE_REQUEST", 1, true) ~= nil, true); T.eq(ctx.server.act("Ben", "groupinvite"), "target-busy")
    ctx.character({ invitation = false }); C_GuildInfo.GuildRoster(); T.eq(ctx.server.act("Ben", "groupinvite"), "invited"); AcceptGuild(); ctx.settle(); T.eq(IsInGuild(), true)
end)
on(BOTH, "a guild without members and ranks gets its leader, the player and the default ranks", true, function(ctx)
    alone(ctx); ctx.server.act("Ann", "guildinvite", { name = "me", guild = { name = "Club" } }); ctx.settle(); AcceptGuild(); ctx.settle(); T.eq(names(), "Ann0,Me4"); T.eq(GuildControlGetNumRanks(), 5); T.eq(CanGuildInvite(), false); T.eq(IsGuildLeader(), false)
end)
on(BOTH, "a rank edit keeps its rank, whatever the player selects meanwhile", { delay = 1 }, function(ctx, heard)
    club(ctx, 0); GuildControlSetRank(3); GuildControlSetRankFlag(5, true); GuildControlSaveRank("Vets"); GuildControlSetRank(5); ctx.settle(); T.eq(GuildControlGetRankName(3), "Vets"); T.eq(GuildControlGetRankName(5), "Initiate"); T.eq(C_GuildInfo.GuildControlGetRankFlags(3)[5], true); T.eq(GuildControlGetRank(), 5)
    heard(); GuildControlShiftRankUp(4); T.eq(names(), "Me0,Ann1,Ben1,Cat3,Dan4"); ctx.settle(); T.eq(GuildControlGetRankName(3), "Member"); T.eq(names(), "Me0,Ann1,Ben1,Cat2,Dan4"); T.eq(heard(), "GUILD_RANKS_UPDATE | ROSTER:false"); C_GuildInfo.SetMOTD("x"); ctx.settle(); T.eq(names(), "Me0,Ann1,Ben1,Cat2,Dan4")
    GuildControlSetRank(3); GuildControlShiftRankDown(3); ctx.settle(); T.eq(GuildControlGetRank(), 4); T.eq(GuildControlGetRankName(4), "Member"); for _, fn in ipairs({ function() GuildControlShiftRankUp(2) end, function() GuildControlShiftRankDown(5) end }) do fn(); ctx.settle(); T.eq(result(ctx), "ignored-silently") end
    local n = #ctx.server.log(); GuildControlAddRank(""); GuildControlAddRank(); T.eq(#ctx.server.log(), n)
end)
on(BOTH, "who may edit ranks, and what a member hears who may not", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1); ask(ctx, heard, function() GuildControlAddRank("New") end, "no-permission", client == "era" and ERR_GUILD_PERMISSIONS or ""); ask(ctx, heard, function() GuildControlSaveRank("New") end, "no-permission", ERR_GUILD_PERMISSIONS)
end)
on(BOTH, "a member who takes a rank that goes ends in the lowest one", { delay = 1 }, function(ctx)
    club(ctx, 0); GuildControlAddRank("Trial"); ctx.settle(); GuildControlDelRank(6); ctx.server.act("Ann", "guildrank", { name = "Dan", step = "down" }); ctx.settle(); T.eq(GuildControlGetNumRanks(), 5); T.eq(names(), "Me0,Ann1,Ben1,Cat3,Dan4"); T.eq(select(2, GetGuildRosterInfo(5)), "Initiate")
end)
on(BOTH, "a guild that the test sets drops what was on its way", { delay = 1 }, function(ctx, heard)
    local other = { name = "Other", ranks = RANKS, members = { { name = "Me", isSelf = true, rankIndex = 4 } } }
    for _, fn in ipairs({ C_GuildInfo.Leave, function() C_GuildInfo.SetMOTD("Old") end }) do for _, wait in ipairs({ 0, 0.7 }) do
        club(ctx, 1); fn(); ctx.advance(wait); ctx.character({ guild = other }); heard(); ctx.settle(); T.eq((GetGuildInfo("player")), "Other"); T.eq(C_GuildInfo.GetMOTD(), ""); T.eq(heard(), "")
    end end
    club(ctx, 1); C_GuildInfo.Promote("Dan"); ctx.character({ guild = false }); ctx.settle(); T.eq(IsInGuild(), false)
end)
on(BOTH, "names with the realm of the player, and GUIDs of members who join", true, function(ctx)
    club(ctx, 1, { ranks = RANKS }); local realm = "-" .. GetRealmName():gsub("%s", ""); C_GuildInfo.Invite("Eve"); ctx.settle(); C_GuildInfo.Invite("Eve" .. realm); ctx.settle(); T.eq(result(ctx), "target-already-invited"); C_GuildInfo.Invite("Me" .. realm); ctx.settle(); T.eq(result(ctx), "target-in-guild"); C_GuildInfo.Invite("Cat" .. realm); ctx.settle(); T.eq(result(ctx), "target-in-guild")
    ctx.server.act("Eve", "guildanswer"); ctx.settle(); local id = select(17, GetGuildRosterInfo(6)); T.eq(type(id), "string"); C_GuildInfo.SetNote(id, "New", true); ctx.settle(); T.eq(select(7, GetGuildRosterInfo(6)), "New"); T.eq(select(7, GetGuildRosterInfo(1)), ""); local n = #ctx.server.log(); C_GuildInfo.SetNote(nil, "x", true); T.eq(#ctx.server.log(), n)
    ctx.server.act("Eve", "guildleave"); ctx.settle(); C_GuildInfo.Invite("Eve"); ctx.settle(); ctx.server.act("Eve", "guildanswer"); ctx.settle(); T.eq(select(17, GetGuildRosterInfo(6)), id)
    club(ctx, 1, { members = { { name = "Me" .. realm, isSelf = true, rankIndex = 1 }, { name = "Ann", rankIndex = 0, online = true } } }); ctx.server.act("Ann", "guildremove", { name = "Me" .. realm }); ctx.settle(); T.eq(IsInGuild(), false)
end)
on(BOTH, "a target who joins and leaves shows it, and a guild elsewhere stops the yes", true, function(ctx)
    club(ctx, 1); ctx.character({ target = { name = "Eve", player = true } }); C_GuildInfo.Invite("Eve"); ctx.settle(); ctx.server.act("Eve", "guildanswer"); ctx.settle(); T.eq((GetGuildInfo("target")), "Club"); ctx.server.act("Eve", "guildleave"); ctx.settle(); T.eq((GetGuildInfo("target")), nil)
    C_GuildInfo.Invite("Eve"); ctx.settle(); ctx.character({ target = { name = "Eve", player = true, guildName = "Other" } }); T.eq(ctx.server.act("Eve", "guildanswer"), "ignored-silently"); ctx.settle(); T.eq(GetNumGuildMembers(), 5)
end)
on(BOTH, "a roster request brings what a lost reply changed", { delay = 1 }, function(ctx, heard, client)
    club(ctx, 1); ctx.server.plan("guildrank", { drop = true }); C_GuildInfo.Promote("Dan"); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4"); ask(ctx, heard, C_GuildInfo.GuildRoster, "done", ERR_GUILD_PROMOTE_SSS:format("Me", "Dan", "Member") .. " | ROSTER:true | ROSTER:false"); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan3")
    alone(ctx); ask(ctx, heard, C_GuildInfo.GuildRoster, "not-in-guild", client == "forever" and ERR_GUILD_PLAYER_NOT_IN_GUILD or "")
end)
on(BOTH, "another member's note reaches the player at once on Forever, with the next roster on Era", true, function(ctx, heard, client)
    club(ctx, 1); heard(); ctx.server.act("Ann", "guildnote", { name = "Cat", text = "Hi", public = true }); ctx.settle(); T.eq(select(7, GetGuildRosterInfo(4)), client == "era" and "" or "Hi"); T.eq(heard(), client == "era" and "" or "ROSTER:true"); C_GuildInfo.GuildRoster(); ctx.settle(); T.eq(select(7, GetGuildRosterInfo(4)), "Hi")
end)
on("forever", "a new name of the guild stays", true, function(ctx)
    club(ctx, 0, { renameRequired = true }); C_GuildInfo.SetMOTD("a"); ctx.settle(); SubmitRequiredGuildRename("Newname"); ctx.settle(); C_GuildInfo.SetMOTD("b"); ctx.settle(); T.eq((GetGuildInfo("player")), "Newname")
end)
on(BOTH, "an invitation of oneself, and the player does not log out here", true, function(ctx)
    alone(ctx); C_GuildInfo.Invite("Me"); ctx.settle(); T.eq(result(ctx), "not-in-guild"); club(ctx, 1); T.eq(ctx.server.act("Me", "guildonline", { online = false }), "ignored-silently")
end)
on(BOTH, "another member's request does not change the order of the player's", { delay = 1 }, function(ctx)
    club(ctx, 1); ctx.server.plan("guildmotd", { delay = 4 }); C_GuildInfo.SetMOTD("first"); ctx.server.plan("guildonline", { delay = 4 }); ctx.server.act("Ben", "guildonline", { online = false }); C_GuildInfo.SetMOTD("second"); ctx.advance(10); T.eq(C_GuildInfo.GetMOTD(), "second")
end)
on(BOTH, "members come online and go", { delay = 1 }, function(ctx, heard)
    club(ctx, 1); heard(); T.eq(select(2, GetNumGuildMembers()), 4); ctx.server.act("Dan", "guildonline"); ctx.settle(); T.eq(heard(), ERR_FRIEND_ONLINE_SS:format("Dan", "Dan") .. " | ROSTER:true"); T.eq(select(2, GetNumGuildMembers()), 5)
    T.eq(ctx.server.act("Dan", "guildonline"), "ignored-silently"); ctx.server.act("Dan", "guildonline", { online = false }); ctx.settle(); T.eq(heard(), ERR_FRIEND_OFFLINE_S:format("Dan") .. " | ROSTER:true"); T.eq(select(2, GetNumGuildMembers()), 4)
end)

on(BOTH, "requests that cross: the server decides, not what the client still shows", { delay = 1 }, function(ctx)
    club(ctx, 1); ctx.server.act("Cat", "guildleave"); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4"); C_GuildInfo.Promote("Cat"); ctx.settle(); T.eq(result(ctx), "not-a-member"); T.eq(names(), "Me1,Ann0,Ben1,Dan4")
    ctx.server.act("Ann", "guildremove"); C_GuildInfo.SetMOTD("Bye"); ctx.settle(); T.eq(result(ctx), "not-in-guild"); T.eq(IsInGuild(), false)
    club(ctx, 1); ctx.server.plan("guildrank", { delay = 4 }); C_GuildInfo.Promote("Dan"); ctx.advance(0.1); C_GuildInfo.SetMOTD("Late"); ctx.advance(1.5); T.eq(C_GuildInfo.GetMOTD(), ""); ctx.advance(6); T.eq(C_GuildInfo.GetMOTD(), "Late"); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan3")
end)
on(BOTH, "the order and the selection of the client stay", true, function(ctx)
    club(ctx, 1); SortGuildRoster("name"); local sorted = names(); SetGuildRosterSelection(2); local chosen = GetGuildRosterInfo(2); ctx.server.act(sorted:match("^(%a+)") == "Ann" and "Cat" or "Ann", "guildonline", { online = false }); ctx.settle(); T.eq(names(), sorted); T.eq(GetGuildRosterInfo(GetGuildRosterSelection()), chosen)
end)
on(BOTH, "a reload keeps the guild, and brings what was lost", { delay = 1 }, function(ctx)
    club(ctx, 1); ctx.server.plan("guildrank", { drop = true }); C_GuildInfo.Promote("Dan"); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan4"); ctx.reload(); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan3"); ctx.server.act("Cat", "guildleave"); ctx.settle(); T.eq(names(), "Me1,Ann0,Ben1,Dan3")
end)
on(BOTH, "a guild that the test takes away is gone on the server", true, function(ctx)
    club(ctx, 1); C_GuildInfo.Invite("Eve"); ctx.settle(); ctx.character({ guild = false }); T.raises(function() ctx.server.act("Ann", "guildleave") end, "not in the player's guild"); T.eq(ctx.server.act("Hal", "guildinvite", { guild = { name = "New" } }), "invited")
    club(ctx, 1); T.raises(function() ctx.server.act("Eve", "guildanswer") end, "no invitation")
end)
on(BOTH, "a wrong request of a test says what is wrong", true, function(ctx)
    alone(ctx); T.raises(function() ctx.server.act("Ann", "guildinvite") end, "needs guild"); club(ctx, 1); T.raises(function() ctx.server.act("Ann", "guildmotd", { txt = "" }) end, "unknown key"); T.raises(function() ctx.server.act("Ann", "guildrank", {}) end, "needs step")
    T.raises(function() ctx.server.act("Ann", "guildranks") end, "another player cannot"); C_GuildInfo.Invite("Eve"); ctx.settle(); T.raises(function() ctx.server.act("Eve", "guildanswer", { answer = "maybe" }) end, "yes or no")
end)
on(BOTH, "without the server option the older model answers at once", nil, function(ctx, heard)
    club(ctx, 1); heard(); C_GuildInfo.Promote("Dan"); T.eq(names(), "Me1,Ann0,Ben1,Cat3,Dan3"); T.eq(heard(), "ROSTER:false"); C_GuildInfo.Leave(); T.eq(IsInGuild(), false); T.eq(heard(), "PLAYER_GUILD_UPDATE | ROSTER:false")
end)

finish()
