-- Chat on the shared offline server (#1141, tests/fake_chatserver.lua, tools/server-rules/chat.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "CHANNEL_UI_UPDATE", "CHANNEL_LEFT", "CHANNEL_PASSWORD_REQUEST", "CHANNEL_INVITE_REQUEST", "PLAYER_FLAGS_CHANGED", "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED" }
for kind in ("SYSTEM SAY YELL EMOTE WHISPER WHISPER_INFORM PARTY PARTY_LEADER RAID RAID_LEADER RAID_WARNING INSTANCE_CHAT INSTANCE_CHAT_LEADER GUILD OFFICER CHANNEL AFK DND IGNORED CHANNEL_NOTICE CHANNEL_NOTICE_USER CHANNEL_JOIN CHANNEL_LEAVE"):gmatch("%S+") do EVENTS[#EVENTS + 1] = "CHAT_MSG_" .. kind end
-- fn gets ctx, heard(), the events since its last call, and the client. seen is what a handler reads at the moment of an event.
local function on(clients, name, server, fn, stock)
    if stock and (os.getenv("CT_UI_SOURCE_ERA") or "") == "" then return end -- the window is Blizzard's code
    for client in clients:gmatch("%a+") do
        test("chat server: " .. client .. " " .. name, function()
            local ok, err
            local opts = {}
            if not stock then opts.uiSource = false end
            opts.hooks = { t = function(ctx)
                local got = {}
                local f = CreateFrame("Frame")
                for _, e in ipairs(EVENTS) do f:RegisterEvent(e) end
                f:SetScript("OnEvent", function(_, e, a, b, third, c, two)
                    if e == "CHAT_MSG_SYSTEM" then e = a
                    elseif e:find("^CHAT_MSG_ADDON") then e = e:sub(10) .. ":" .. table.concat({ a, b, third or "", c }, ",")
                    elseif e:find("^CHAT_MSG_CHANNEL") then e = e:sub(10) .. ":" .. table.concat({ a, b, c, two }, ",")
                    elseif e:find("^CHAT_MSG_") then e = e:sub(10) .. ":" .. b .. ":" .. a
                    elseif e:find("^CHANNEL_") and a then e = e .. ":" .. tostring(a) .. "," .. tostring(b) end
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
local function result(ctx) return row(ctx).result end
local function alone(ctx) ctx.character({ group = false, guild = false, channels = false, target = false, player = { name = "Me" } }); ctx.state({ chat = { addonRestricted = false } }); ctx.settle() end
-- fn sends something: the server says want, and the client hears line
local function ask(ctx, heard, fn, want, line) heard(); fn(); T.eq(heard(), ""); ctx.settle(); T.eq(result(ctx), want); T.eq(heard(), line or "") end
local function say(text, kind, target) return function() C_ChatInfo.SendChatMessage(text, kind, nil, target) end end

on(BOTH, "a line near the player comes back as an echo", { delay = 1 }, function(ctx, heard)
    alone(ctx); ask(ctx, heard, say("Hi"), "sent", "SAY:Me:Hi"); ask(ctx, heard, say("Hey", "yell"), "sent", "YELL:Me:Hey"); ask(ctx, heard, say("waves", "EMOTE"), "sent", "EMOTE:Me:waves"); T.eq(ctx.sent()[1].message, "Hi")
    ctx.server.act("Ann", "chatsend", { text = "Yo" }); ctx.settle(); T.eq(heard(), "SAY:Ann:Yo"); local n = #ctx.server.log(); say("")(); T.eq(#ctx.server.log(), n); ask(ctx, heard, say("  "), "ignored-silently"); ask(ctx, heard, say(("x"):rep(256)), "ignored-silently")
    ctx.character({ player = { name = "Me", dead = true } }); ask(ctx, heard, say("Boo"), "ignored-silently")
end)
on(BOTH, "whispers: to a player, to oneself, and the ones that find nobody", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); ask(ctx, heard, say("Hi", "WHISPER", "Ann "), "sent", "WHISPER_INFORM:Ann:Hi"); ask(ctx, heard, say("Note", "WHISPER", "me"), "sent", "WHISPER:Me:Note | WHISPER_INFORM:Me:Note"); ctx.server.act("Ann", "chatsend", { type = "WHISPER", text = "Yes?" }); ctx.settle(); T.eq(heard(), "WHISPER:Ann:Yes?")
    ask(ctx, heard, say("Hi", "WHISPER", " "), "player-not-found", ERR_CHAT_PLAYER_NOT_FOUND_S:format(" ")); ctx.character({ target = { name = "Gone", player = true, connected = false } }); ask(ctx, heard, say("Hi", "WHISPER", "gone"), "player-not-found", ERR_CHAT_PLAYER_NOT_FOUND_S:format("Gone"))
    ctx.character({ target = { name = "Orc", player = true, cooperative = false } }); ask(ctx, heard, say("Hi", "WHISPER", "Orc"), client == "era" and "wrong-faction" or "player-not-found", client == "era" and ERR_CHAT_WRONG_FACTION or ERR_CHAT_PLAYER_NOT_FOUND_S:format("Orc"))
    ctx.server.plan("chatsend", { fail = "ignored" }); ask(ctx, heard, say("Hi", "WHISPER", "Ann"), "ignored", "WHISPER_INFORM:Ann:Hi | IGNORED:Ann:" .. CHAT_IGNORED:format("Ann"))
    ctx.character({ target = { name = "Ann", player = true, afk = true } }); ask(ctx, heard, say("Hi", "WHISPER", "Ann"), "sent", "WHISPER_INFORM:Ann:Hi | AFK:Ann:" .. DEFAULT_AFK_MESSAGE)
    ctx.character({ guild = { name = "Club", members = { { name = "Me", isSelf = true }, { name = "Dan", online = false } } } }); ask(ctx, heard, say("Hi", "WHISPER", "dan"), "player-not-found", ERR_CHAT_PLAYER_NOT_FOUND_S:format("Dan"))
end)
on(BOTH, "a party and a raid: who may say what, and who hears it", { delay = 1 }, function(ctx, heard)
    alone(ctx); ask(ctx, heard, say("Hi", "PARTY"), "ignored-silently"); ctx.character({ group = { members = { { name = "Ann", leader = true }, { name = "Ben" } } } }); ask(ctx, heard, say("Hi", "PARTY"), "sent", "PARTY:Me:Hi"); ask(ctx, heard, say("Hi", "RAID"), "ignored-silently"); ask(ctx, heard, say("Hi", "INSTANCE_CHAT"), "ignored-silently")
    ctx.server.act("Ann", "chatsend", { type = "PARTY", text = "Go" }); ctx.settle(); T.eq(heard(), "PARTY_LEADER:Ann:Go"); T.eq(ctx.server.act("Zed", "chatsend", { type = "PARTY", text = "Go" }), "ignored-silently")
    ctx.character({ group = false }); ctx.character({ group = { type = "raid", members = { { name = "Ann", leader = true, subgroup = 2 }, { name = "Ben", assist = true, subgroup = 1 } } } }); ask(ctx, heard, say("Hi", "RAID"), "sent", "RAID:Me:Hi"); ask(ctx, heard, say("Hi", "RAID_WARNING"), "ignored-silently")
    ctx.server.act("Ann", "chatsend", { type = "RAID", text = "Go" }); ctx.server.act("Ben", "chatsend", { type = "RAID_WARNING", text = "Now" }); ctx.server.act("Ann", "chatsend", { type = "PARTY", text = "Mine" }); ctx.server.act("Ben", "chatsend", { type = "PARTY", text = "Ours" }); ctx.settle(); T.eq(heard(), "RAID_LEADER:Ann:Go | RAID_WARNING:Ben:Now | PARTY:Ben:Ours")
    ctx.character({ group = false }); ctx.character({ group = { category = 2, members = { { name = "Ann" } } } }); ask(ctx, heard, say("Hi", "INSTANCE_CHAT"), "sent", "INSTANCE_CHAT_LEADER:Me:Hi"); ask(ctx, heard, say("Hi", "PARTY"), "ignored-silently")
end)
on(BOTH, "the guild and its officers", true, function(ctx, heard)
    local function club(rank, more) local g = { name = "Club", rankIndex = rank, members = { { name = "Me", isSelf = true, rankIndex = rank, online = true }, { name = "Ann", rankIndex = 0, online = true }, { name = "Cat", rankIndex = 3, online = true } } }; for key, v in pairs(more or {}) do g[key] = v end; ctx.character({ guild = false }); ctx.character({ guild = g }); heard() end
    alone(ctx); ask(ctx, heard, say("Hi", "GUILD"), "ignored-silently"); club(3); ask(ctx, heard, say("Hi", "GUILD"), "sent", "GUILD:Me:Hi"); ask(ctx, heard, say("Hi", "OFFICER"), "ignored-silently")
    T.eq(ctx.server.act("Ann", "chatsend", { type = "OFFICER", text = "Psst" }), "sent"); ctx.server.act("Cat", "chatsend", { type = "GUILD", text = "Hey" }); ctx.settle(); T.eq(heard(), "GUILD:Cat:Hey"); T.eq(ctx.server.act("Zed", "chatsend", { type = "GUILD", text = "Hey" }), "ignored-silently")
    club(3, { canSpeak = false }); ask(ctx, heard, say("Hi", "GUILD"), "ignored-silently"); club(1); ask(ctx, heard, say("Hi", "OFFICER"), "sent", "OFFICER:Me:Hi"); ctx.server.act("Ann", "chatsend", { type = "OFFICER", text = "Psst" }); ctx.settle(); T.eq(heard(), "OFFICER:Ann:Psst"); T.eq(ctx.server.act("Cat", "chatsend", { type = "OFFICER", text = "x" }), "ignored-silently")
end)
on(BOTH, "quick lines mute the player for ten seconds", true, function(ctx, heard, client)
    alone(ctx); heard(); local most = client == "era" and 11 or 10; for i = 1, most do say("a" .. i)() end; ctx.settle(); T.eq(result(ctx), "sent"); T.eq(select(2, heard():gsub("SAY:", "")), most); ask(ctx, heard, say("more"), "muted", ERR_CHAT_THROTTLED)
    T.eq(ctx.server.act("Ann", "chatsend", { text = "Hi" }), "sent"); ctx.advance(9); ask(ctx, heard, say("more"), "muted", ERR_CHAT_THROTTLED); ctx.advance(2); ask(ctx, heard, say("back"), "sent", "SAY:Me:back"); for i = 1, 12 do ctx.advance(1.1); say("slow")() end; ctx.settle(); T.eq(result(ctx), "sent")
end)
on(BOTH, "away and busy", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); ask(ctx, heard, say("", "AFK"), "sent", "PLAYER_FLAGS_CHANGED | " .. MARKED_AFK); T.eq(UnitIsAFK("player"), true); ask(ctx, heard, say("Tea", "AFK"), "sent", "PLAYER_FLAGS_CHANGED | " .. MARKED_AFK_MESSAGE:format("Tea")); ask(ctx, heard, say("Work", "DND"), "sent", "PLAYER_FLAGS_CHANGED | " .. MARKED_DND:format("Work")); T.eq(UnitIsAFK("player"), false); T.eq(IsChatDND(), true)
    ask(ctx, heard, say("", "DND"), "sent", "PLAYER_FLAGS_CHANGED | " .. CLEARED_DND); T.eq(IsChatDND(), false); ctx.character({ player = { name = "Me", combat = true } }); ask(ctx, heard, say("", "AFK"), "ignored-silently"); say("", "DND")(); ctx.settle(); T.eq(result(ctx), client == "era" and "sent" or "ignored-silently")
end)

on(BOTH, "a channel: join, talk, leave", { delay = 1 }, function(ctx, heard)
    alone(ctx); heard(); local zone, name = JoinPermanentChannel("Club", nil, 1); T.eq(zone, 0); T.eq(name, "Club"); T.eq((GetChannelName("Club")), 0); ctx.settle(); T.eq(heard(), "CHANNEL_NOTICE:YOU_JOINED,,1. Club, | CHANNEL_UI_UPDATE"); T.eq((GetChannelName("Club")), 1); T.eq((GetChatWindowChannels(1)), "Club")
    ask(ctx, heard, say("Hi", "CHANNEL", 1), "sent", "CHANNEL:Hi,Me,1. Club,"); ctx.server.act("Ann", "chatjoin", { channel = "club" }); ctx.server.act("Ann", "chatsend", { type = "CHANNEL", target = "Club", text = "Yo" }); ctx.settle(); T.eq(heard(), "CHANNEL_JOIN:,Ann,1. Club, | CHANNEL:Yo,Ann,1. Club,"); T.eq(GetNumChannelMembers(1), 2)
    T.eq(ctx.server.act("Zed", "chatsend", { type = "CHANNEL", target = "Club", text = "Yo" }), "not-member"); ctx.server.act("Ann", "chatleave", { channel = "Club" }); ctx.settle(); T.eq(heard(), "CHANNEL_LEAVE:,Ann,1. Club,"); ask(ctx, heard, function() JoinTemporaryChannel("club") end, "already-member", "CHANNEL_NOTICE_USER:PLAYER_ALREADY_MEMBER,Me,1. Club,")
    ask(ctx, heard, function() LeaveChannelByName("Club") end, "left", "CHANNEL_NOTICE:YOU_LEFT,,1. Club, | CHANNEL_LEFT:1,Club | CHANNEL_UI_UPDATE"); T.eq((GetChannelName("Club")), 0); ask(ctx, heard, function() LeaveChannelByName("Club") end, "not-member", "CHANNEL_NOTICE:NOT_MEMBER,,Club,"); ask(ctx, heard, say("Hi", "CHANNEL", "Club"), "not-member", "CHANNEL_NOTICE:NOT_MEMBER,,Club,")
end)
on(BOTH, "a channel of another player: password, ban, and names that are no names", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); heard(); T.eq(ctx.server.act("Ann", "chatjoin", { channel = "Club", password = "Pw" }), "joined"); ctx.settle(); T.eq(heard(), ""); local function join(pw, name) return function() JoinPermanentChannel(name or "Club", pw) end end
    ask(ctx, heard, join(), "wrong-password", "CHANNEL_PASSWORD_REQUEST:Club,nil | CHANNEL_NOTICE:WRONG_PASSWORD,,Club,"); ask(ctx, heard, join("pw"), "wrong-password", "CHANNEL_PASSWORD_REQUEST:Club,nil | CHANNEL_NOTICE:WRONG_PASSWORD,,Club,"); T.eq(#(ctx.character().channels or {}), 0)
    ask(ctx, heard, join("Pw"), "joined", "CHANNEL_NOTICE:YOU_JOINED,,1. Club, | CHANNEL_UI_UPDATE"); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Club", what = "ban" }), "done"); T.eq((GetChannelName("Club")), 1); ctx.settle(); T.eq(heard(), "CHANNEL_NOTICE_USER:PLAYER_BANNED,Me,1. Club,Ann | CHANNEL_UI_UPDATE"); T.eq((GetChannelName("Club")), 0)
    ask(ctx, heard, join("Pw"), "banned", "CHANNEL_NOTICE:BANNED,,Club,"); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Club", what = "invite" }), "target-banned"); ctx.server.act("Ann", "chatmod", { channel = "Club", what = "unban" }); ctx.settle(); T.eq(heard(), ""); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Club", what = "invite" }), "done"); ctx.settle(); T.eq(heard(), "CHANNEL_INVITE_REQUEST:Club,Ann"); ask(ctx, heard, join("Pw"), "joined", "CHANNEL_NOTICE:YOU_JOINED,,1. Club, | CHANNEL_UI_UPDATE")
    ask(ctx, heard, join(nil, "9lives"), "invalid-name", "CHANNEL_NOTICE:INVALID_NAME,,9lives,"); ask(ctx, heard, join(nil, ("x"):rep(32)), client == "era" and "joined" or "invalid-name", client == "era" and "CHANNEL_NOTICE:YOU_JOINED,,2. " .. ("x"):rep(32) .. ", | CHANNEL_UI_UPDATE" or "CHANNEL_NOTICE:INVALID_NAME,," .. ("x"):rep(32) .. ",")
end)
on(BOTH, "who may run a channel", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); JoinPermanentChannel("Club"); ctx.settle(); for _, name in ipairs({ "Ann", "Ben" }) do ctx.server.act(name, "chatjoin", { channel = "Club" }) end; ctx.settle()
    ask(ctx, heard, function() ChannelModerator("Club", "Ann") end, "done", "CHANNEL_NOTICE_USER:SET_MODERATOR,Ann,1. Club,"); T.eq(select(3, C_ChatInfo.GetChannelRosterInfo(1, 2)), true); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Club", what = "kick" }), "not-owner"); T.eq(ctx.server.act("Ben", "chatmod", { channel = "Club", what = "kick", name = "Ann" }), "not-moderator"); T.eq(ctx.server.act("Zed", "chatmod", { channel = "Club", what = "kick", name = "Ann" }), "not-member")
    ask(ctx, heard, function() ChannelUnmoderator("Club", "Ann") end, "done", "CHANNEL_NOTICE_USER:UNSET_MODERATOR,Ann,1. Club,"); ask(ctx, heard, function() SetChannelPassword("Club", "x") end, "done", "CHANNEL_NOTICE_USER:PASSWORD_CHANGED,Me,1. Club,"); T.eq(ctx.server.act("Cat", "chatjoin", { channel = "Club" }), "wrong-password")
    ask(ctx, heard, function() ChannelKick("Club", "Ben") end, "done", "CHANNEL_NOTICE_USER:PLAYER_KICKED,Ben,1. Club,Me"); ask(ctx, heard, function() ChannelKick("Club", "Ben") end, "target-not-found", "CHANNEL_NOTICE_USER:PLAYER_NOT_FOUND,Ben,1. Club,"); ask(ctx, heard, function() ChannelUnban("Club", "Ben") end, client == "era" and "not-banned" or "target-not-found", "CHANNEL_NOTICE_USER:" .. (client == "era" and "PLAYER_NOT_BANNED" or "PLAYER_NOT_FOUND") .. ",Ben,1. Club,")
    ask(ctx, heard, function() ChannelInvite("Club", "Ann") end, "already-member", "CHANNEL_NOTICE_USER:PLAYER_ALREADY_MEMBER,Ann,1. Club,"); ask(ctx, heard, function() ChannelInvite("Club", "Dan") end, "done", "CHANNEL_NOTICE_USER:PLAYER_INVITED,Dan,1. Club,"); ask(ctx, heard, function() ChannelToggleAnnouncements("Club") end, "done", "CHANNEL_NOTICE_USER:ANNOUNCEMENTS_OFF,Me,1. Club,"); ctx.server.act("Dan", "chatjoin", { channel = "Club", password = "x" }); ctx.settle(); T.eq(heard(), "")
    ask(ctx, heard, function() SetChannelOwner("Club", "Ann") end, "done", "CHANNEL_NOTICE_USER:OWNER_CHANGED,Ann,1. Club,"); ask(ctx, heard, function() SetChannelOwner("Club", "Me") end, "not-owner", "CHANNEL_NOTICE:NOT_OWNER,,1. Club,"); ctx.server.act("Ann", "chatleave", { channel = "Club" }); ctx.settle(); T.eq(heard(), "CHANNEL_NOTICE_USER:OWNER_CHANGED,Me,1. Club,")
    ask(ctx, heard, function() ChannelBan("Club", "Dan") end, "done", "CHANNEL_NOTICE_USER:PLAYER_BANNED,Dan,1. Club,Me"); T.eq(ctx.server.act("Dan", "chatjoin", { channel = "Club", password = "x" }), "banned"); ask(ctx, heard, function() ChannelInvite("Club", "Dan") end, "target-banned", "CHANNEL_NOTICE_USER:PLAYER_INVITE_BANNED,Dan,1. Club,")
end)
on(BOTH, "a channel that the test sets or takes away, and a reload", { delay = 1 }, function(ctx, heard)
    alone(ctx); ctx.character({ channels = { { name = "Trade", zoneChannelID = 2 }, { name = "Club", roster = { { name = "Ann", owner = true } } } } }); heard(); T.eq(ctx.server.act("Ann", "chatsend", { type = "CHANNEL", target = "Club", text = "Yo" }), "sent"); ctx.settle(); T.eq(heard(), "CHANNEL:Yo,Ann,2. Club,"); ask(ctx, heard, function() ChannelKick("Club", "Ann") end, "not-moderator", "CHANNEL_NOTICE:NOT_MODERATOR,,2. Club,")
    ctx.server.act("Cat", "chatjoin", { channel = "Trade" }); ctx.settle(); T.eq(heard(), ""); ask(ctx, heard, function() JoinPermanentChannel("Trade") end, "ignored-silently"); ctx.reload(); T.eq((GetChannelName("Club")), 2); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Club", what = "kick" }), "done")
    ctx.settle(); ctx.character({ channels = false }); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Trade", what = "kick" }), "not-member"); JoinPermanentChannel("Trade"); ctx.settle(); T.eq(result(ctx), "joined"); T.eq((select(4, GetChannelName("Trade"))) ~= nil or ctx.character().channels[1].zoneChannelID == 2, true); T.eq(ctx.character().channels[1].owner, false)
end)

on(BOTH, "addon messages: the routes and who hears them", { delay = 1 }, function(ctx, heard, client)
    local r, sendAddon = Enum.SendAddonMessageResult, C_ChatInfo.SendAddonMessage
    alone(ctx); heard(); C_ChatInfo.RegisterAddonMessagePrefix("CT"); T.eq(sendAddon("CT", "x"), r.NotInGroup); T.eq(sendAddon("CT", "x", "GUILD"), r.NotInGuild); T.eq(sendAddon("CT", "x", "WHISPER"), r.TargetRequired); T.eq(sendAddon("CT", "x", "WAVE"), r.InvalidChatType); T.eq(sendAddon("", "x", "SAY"), r.InvalidPrefix); T.eq(sendAddon(("p"):rep(17), "x", "SAY"), r.InvalidPrefix); T.eq(sendAddon("CT", ("x"):rep(256), "SAY"), r.InvalidMessage); T.eq(sendAddon("CT", "x", "CHANNEL", 3), client == "era" and r.InvalidChatType or r.InvalidChannel); T.eq(#ctx.addonSent(), 0); T.eq(#ctx.server.log(), 0)
    T.eq(sendAddon("CT", "x", "WHISPER", "Ann"), r.Success); T.eq(#ctx.addonSent(), 1); ctx.settle(); T.eq(heard(), ""); sendAddon("CT", "x", "WHISPER", "Me"); ctx.settle(); T.eq(heard(), "ADDON:CT,x,WHISPER,Me")
    ctx.character({ group = { members = { { name = "Ann" } } } }); heard(); sendAddon("CT", "hi"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), "ADDON:CT,hi,PARTY,Me"); C_ChatInfo.SendAddonMessageLogged("CT", "hi", "PARTY"); ctx.settle(); T.eq(heard(), "ADDON_LOGGED:CT,hi,PARTY,Me")
    ctx.server.act("Ann", "chataddon", { prefix = "CT", text = "yo" }); ctx.server.act("Ann", "chataddon", { prefix = "Other", text = "yo" }); ctx.server.act("Ann", "chataddon", { prefix = "CT", text = "psst", type = "WHISPER" }); ctx.settle(); T.eq(heard(), "ADDON:CT,yo,PARTY,Ann | ADDON:CT,psst,WHISPER,Ann"); T.eq(ctx.server.act("Zed", "chataddon", { prefix = "CT", text = "yo" }), "ignored-silently")
    ctx.character({ target = { name = "Gone", player = true, connected = false } }); ask(ctx, heard, function() sendAddon("CT", "x", "WHISPER", "Gone") end, "player-not-found")
end)
on(BOTH, "addon messages: ten at once, then one each second", true, function(ctx, _, client)
    local r = Enum.SendAddonMessageResult; alone(ctx); local function burst(prefix) local n = 0; for _ = 1, 15 do if C_ChatInfo.SendAddonMessage(prefix, "x", "SAY") == r.Success then n = n + 1 end end; return n end
    T.eq(burst("A"), 10); T.eq(C_ChatInfo.SendAddonMessage("A", "x", "SAY"), r.AddonMessageThrottle); T.eq(burst("B"), 10); ctx.advance(3); T.eq(burst("A"), 3); for _ = 1, 20 do T.eq(C_ChatInfo.SendAddonMessage("A", "x", "WHISPER", "Ann"), r.Success) end
    for i = 1, 11 do say("a" .. i)() end; ctx.settle(); C_ChatInfo.SendAddonMessage("C", "x", "SAY"); ctx.settle(); T.eq(result(ctx), client == "era" and "sent" or "muted")
end)

on(BOTH, "small rules of chat", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); ctx.character({ target = { name = "Me", player = true, isPlayer = true, afk = true } }); ask(ctx, heard, say("Note", "WHISPER", "Me"), "sent", "WHISPER:Me:Note | WHISPER_INFORM:Me:Note"); ctx.character({ target = false })
    ctx.character({ group = { type = "raid", members = { { name = "Ann", leader = true }, { name = "Off", connected = false } } } }); ask(ctx, heard, say("Hi", "WHISPER", "off"), "player-not-found", ERR_CHAT_PLAYER_NOT_FOUND_S:format("Off")); ctx.server.act("Ann", "groupassist", { everyone = true, on = true }); ctx.settle(); ask(ctx, heard, say("Hi", "RAID_WARNING"), "sent", "RAID_WARNING:Me:Hi")
    T.raises(function() ctx.server.act("Off", "chatsend", { text = "x" }) end, "is offline")
    ctx.character({ target = { name = "Orc", player = true, cooperative = false } }); ctx.settle(); C_ChatInfo.SendAddonMessage("CT", "x", "WHISPER", "Orc"); ctx.settle(); T.eq(result(ctx), "player-not-found")
    ctx.character({ instance = { type = "party", name = "Cave" } }); local r, n = Enum.SendAddonMessageResult, 0; for _ = 1, 15 do if C_ChatInfo.SendAddonMessage("W", "x", "WHISPER", "Ann") == r.Success then n = n + 1 end end; T.eq(n, 10)
end)
on(BOTH, "small rules of a channel", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); heard(); local act = ctx.server.act; act("Ann", "chatjoin", { channel = "Club" }); act("Ben", "chatjoin", { channel = "Club" }); act("Ann", "chatsend", { type = "CHANNEL", target = "Club", text = "Yo" }); ctx.settle(); T.eq(heard(), ""); act("Ann", "chatmod", { channel = "Club", what = "invite" }); ctx.settle(); T.eq(#ctx.character().channels.invites, 1)
    JoinPermanentChannel("Club", "mine", 1); ctx.settle(); T.eq(#(ctx.character().channels.invites or {}), 0); T.eq(act("Cat", "chatjoin", { channel = "Club" }), "joined"); act("Ann", "chatmod", { channel = "Club", what = "moderator", name = "Ben" }); act("Ann", "chatmod", { channel = "Club", what = "unmoderator", name = "Ben" }); T.eq(act("Ben", "chatmod", { channel = "Club", what = "kick", name = "Cat" }), "not-moderator")
    ctx.settle(); heard(); act("Ann", "chatmod", { channel = "Club", what = "kick", name = "Ann" }); ctx.settle(); T.eq(heard(), "CHANNEL_NOTICE_USER:PLAYER_KICKED,Ann,1. Club,Ann | CHANNEL_NOTICE_USER:OWNER_CHANGED,Ben,1. Club,"); T.eq(act("Ben", "chatmod", { channel = "Club", what = "password", password = "x" }), "done"); T.eq(act("Ben", "chatmod", { channel = "Club", what = "password", password = "" }), "done"); T.eq(act("Dan", "chatjoin", { channel = "Club", password = "any" }), "joined")
    ctx.settle(); T.eq((GetChatWindowChannels(1)), "Club"); LeaveChannelByName("Club"); ctx.settle(); T.eq((GetChatWindowChannels(1)), nil); for i = 1, 21 do JoinPermanentChannel("c" .. ("abcdefghijklmnopqrstu"):sub(i, i)); ctx.settle() end; T.eq(#ctx.character().channels, 20)
    if client == "forever" then ctx.character({ channels = { { name = "Stay", leavePrevented = true } } }); local n = #ctx.server.log(); LeaveChannelByName("Stay"); ctx.settle(); T.eq(#ctx.server.log(), n); T.eq((GetChannelName("Stay")), 1) end
end)
on(BOTH, "a player on the ignore list is not heard", true, function(ctx, heard)
    alone(ctx); ctx.character({ social = { ignores = { "Zed" } } }); heard(); T.eq(ctx.server.act("Zed", "chatsend", { type = "WHISPER", text = "Hi" }), "sent"); ctx.server.act("Ann", "chatsend", { type = "WHISPER", text = "Hi" }); ctx.settle(); T.eq(heard(), "WHISPER:Ann:Hi")
end)
on(BOTH, "a slow line holds back the next one, and a lost one stays lost", { delay = 1 }, function(ctx, heard)
    alone(ctx); heard(); ctx.server.plan("chatsend", { delay = 4 }); say("one")(); say("two")(); ctx.advance(10); T.eq(heard(), "SAY:Me:one | SAY:Me:two")
    ctx.server.plan("chatsend", { drop = true }); say("lost")(); ctx.settle(); ask(ctx, heard, say("next"), "sent", "SAY:Me:next"); ctx.server.plan("chatsend", { drop = true }); say("", "DND")(); ctx.settle(); T.eq(IsChatDND(), false); ask(ctx, heard, say("next"), "sent", "PLAYER_FLAGS_CHANGED | " .. MARKED_DND:format(DEFAULT_DND_MESSAGE) .. " | SAY:Me:next"); T.eq(IsChatDND(), true)
end)
on(BOTH, "one player has one name, and who is offline does nothing", { delay = 1 }, function(ctx, heard)
    alone(ctx); JoinPermanentChannel("Club"); ctx.settle(); local act, realm = ctx.server.act, GetRealmName():gsub("%s", ""); act("Ann", "chatjoin", { channel = "Club" }); ctx.settle(); ChannelBan("Club", "ann"); ctx.settle(); T.eq(act("ann", "chatjoin", { channel = "Club" }), "banned"); T.eq(act("Ann-" .. realm, "chatjoin", { channel = "Club" }), "banned")
    ctx.character({ guild = { name = "Club", members = { { name = "Me", isSelf = true }, { name = "Ann", online = false } } } }); T.raises(function() act("Ann", "chatsend", { type = "GUILD", text = "x" }) end, "is offline"); heard(); ask(ctx, heard, function() ChannelUnban("Club", "Ann") end, "target-not-found", "CHANNEL_NOTICE_USER:PLAYER_NOT_FOUND,Ann,1. Club,"); ask(ctx, heard, function() ChannelInvite("Club", "Ann") end, "target-not-found", "CHANNEL_NOTICE_USER:PLAYER_NOT_FOUND,Ann,1. Club,")
    ctx.character({ target = { name = "Scout", realm = "Far", player = true, connected = false } }); ask(ctx, heard, say("Hi", "WHISPER", "scout-far"), "player-not-found", ERR_CHAT_PLAYER_NOT_FOUND_S:format("Scout-Far")); ask(ctx, heard, say("Hi", "WHISPER", "Scout"), "sent", "WHISPER_INFORM:Scout:Hi")
end)
on(BOTH, "a client learns of a channel with each answer, not before", { delay = 1 }, function(ctx, heard)
    alone(ctx); JoinPermanentChannel("Club"); ctx.settle(); local act = ctx.server.act; act("Ann", "chatjoin", { channel = "Club" }); ctx.server.plan("chatjoin", { delay = 5 }); act("Ben", "chatjoin", { channel = "Club" }); ctx.advance(1); T.eq(GetNumChannelMembers(1), 2); ctx.advance(5); T.eq(GetNumChannelMembers(1), 3)
    heard(); ctx.server.plan("chatleave", { fail = "ignored-silently" }); ask(ctx, heard, function() LeaveChannelByName("Club") end, "ignored-silently"); T.eq((GetChannelName("Club")), 1); ctx.character({ channels = { { name = "Club", roster = { { name = "Bob", owner = true } } } } }); T.eq(act("Ann", "chatsend", { type = "CHANNEL", target = "Club", text = "x" }), "not-member"); T.eq(act("Bob", "chatmod", { channel = "Club", what = "password", password = "p" }), "done")
    ctx.settle(); ctx.reload(); T.eq(act("Ann", "chatjoin", { channel = "Club" }), "wrong-password"); T.eq(act("Ann", "chatjoin", { channel = "Club", password = "p" }), "joined"); ctx.settle(); JoinTemporaryChannel("Temp"); ctx.settle(); ctx.reload(); T.eq((GetChannelName("Temp")), 2); ctx.quit(); T.eq((GetChannelName("Temp")), 0); T.eq((GetChannelName("Club")), 1); T.eq(act("Zed", "chatjoin", { channel = "Temp" }), "joined"); T.eq(act("Zed", "chatmod", { channel = "Temp", what = "kick" }), "target-not-found")
end)
on(BOTH, "other cases of chat", { delay = 1 }, function(ctx, heard)
    alone(ctx); heard(); ctx.server.plan("chatsend", { fail = "ignored" }); ask(ctx, heard, say("Hi"), "ignored"); for i = 1, 23 do JoinPermanentChannel("c" .. ("abcdefghijklmnopqrstuvw"):sub(i, i)) end; ctx.settle(); T.eq(#ctx.character().channels, 20); ask(ctx, heard, function() LeaveChannelByName("ca") end, "left", "CHANNEL_NOTICE:YOU_LEFT,,1. ca, | CHANNEL_LEFT:1,ca | CHANNEL_UI_UPDATE"); ask(ctx, heard, function() JoinPermanentChannel("Bad-Name") end, "invalid-name", "CHANNEL_NOTICE:INVALID_NAME,,Bad-Name,"); JoinPermanentChannel("cz"); ctx.settle(); T.eq(#ctx.character().channels, 20)
    ctx.character({ social = { ignores = { "Ann" } } }); ctx.server.act("Ann", "chatjoin", { channel = "Den" }); heard(); T.eq(ctx.server.act("Ann", "chatmod", { channel = "Den", what = "invite" }), "done"); ctx.settle(); T.eq(heard(), ""); T.eq(#(ctx.character().channels.invites or {}), 0); T.raises(function() ctx.server.act("Ben", "chataddon", { prefix = "CT", text = "x", type = "EMOTE" }) end, "no addon message")
    ctx.character({ group = { members = { { name = "Ben" } } } }); say("Hi", "PARTY")(); ctx.settle(); ctx.character({ player = { name = "Alt" } }); ctx.server.act("Ben", "chatsend", { type = "PARTY", text = "x" }); ctx.settle(); heard(); ask(ctx, heard, say("Hi", "CHANNEL", 1), "sent", "CHANNEL:Hi,Alt,1. cb,"); T.eq(ctx.server.act("Ben", "chatmod", { channel = "cb", what = "kick", name = "Alt" }), "not-member")
end)
on(BOTH, "a new name, another character, and lines of the test", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); local act = ctx.server.act; ctx.state({ incomingChat = { distribution = "SAY", text = "old", name = "Ann", guid = "Player-1-0000ABCD", lineID = 1 } }); say("new")(); ctx.settle(); T.eq(C_ChatInfo.GetChatLineText(1), "old"); T.eq(C_ChatInfo.GetChatLineText(2), "new")
    ctx.server.plan("chataddon", { drop = true }); C_ChatInfo.RegisterAddonMessagePrefix("CT"); C_ChatInfo.SendAddonMessage("CT", "gone", "WHISPER", "Me"); ctx.settle(); heard(); ask(ctx, heard, say("next"), "sent", "SAY:Me:next")
    JoinPermanentChannel("Club"); JoinTemporaryChannel("Temp"); ctx.settle(); act("Ann", "chatjoin", { channel = "Club" }); ChannelModerator("Club", "Ann"); ctx.settle(); local function flag() return ctx.character().channels[1].roster[2].moderator end; T.eq(flag(), true); ctx.server.plan("chatmod", { delay = 5 }); ChannelUnmoderator("Club", "Ann"); ctx.server.plan("chatjoin", { delay = 3 }); act("Ben", "chatjoin", { channel = "Club" }); ctx.advance(3.5); T.eq(GetNumChannelMembers(1), 3); T.eq(flag(), true); ctx.advance(3); T.eq(flag(), false)
    ctx.character({ player = { name = "New" } }); ask(ctx, heard, function() SetChannelPassword("Club", "") end, "done", "CHANNEL_NOTICE_USER:PASSWORD_CHANGED,New,1. Club,"); ask(ctx, heard, function() SetChannelOwner("Club", "Ann") end, "done", "CHANNEL_NOTICE_USER:OWNER_CHANGED,Ann,1. Club,"); T.eq(act("Me", "chatmod", { channel = "Club", what = "kick", name = "Ben" }), "not-member")
end)
on(BOTH, "another character is not in the temporary channel", { delay = 1 }, function(ctx)
    alone(ctx); JoinTemporaryChannel("Temp"); ctx.settle(); local act = ctx.server.act; act("Ann", "chatjoin", { channel = "Temp" }); ctx.quit({ character = { name = "Alt" } }); T.eq(act("Ann", "chatmod", { channel = "Temp", what = "kick", name = "Me" }), "target-not-found")
end)
on(BOTH, "a zone channel by its short name, owners without the flag, and addon routes", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); ctx.character({ channels = { { name = "General - Elwynn", shortcut = "General", zoneChannelID = 1 } } }); T.eq((JoinPermanentChannel("General", nil, 1)), 1); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(#ctx.character().channels, 1); AddChatWindowChannel(1, "General"); LeaveChannelByName("General"); ctx.settle(); T.eq(#ctx.character().channels, 0); T.eq((GetChatWindowChannels(1)), nil)
    JoinPermanentChannel("Club"); ctx.settle(); ctx.server.act("Ann", "chatjoin", { channel = "Club" }); ChannelUnmoderator("Club", "Me"); SetChannelOwner("Club", "Ann"); ctx.settle(); T.eq(result(ctx), "done")
    ctx.character({ group = { members = { { name = "Ann" } } } }); C_ChatInfo.RegisterAddonMessagePrefix("CT"); heard(); C_ChatInfo.SendAddonMessage("CT", "x", "RAID", nil, "queue"); ctx.settle(); T.eq(result(ctx), client == "era" and "ignored-silently" or "sent"); T.eq(heard(), client == "era" and "" or "ADDON:CT,x,RAID,Me")
end)
on(BOTH, "a wrong request of a test says what is wrong", true, function(ctx)
    alone(ctx); local act = ctx.server.act; for _, x in ipairs({ { "chatsend", { text = "x", type = "WAVE" }, "unknown type" }, { "chatsend", {}, "needs text" }, { "chatsend", { text = "x", type = "CHANNEL" }, "needs target" }, { "chatsend", { text = "x", type = "WHISPER", target = "Ben" }, "goes to the player" }, { "chatsend", { txt = "x" }, "unknown key" },
        { "chatjoin", {}, "needs channel" }, { "chatmod", { channel = "Club", what = "sing" }, "what is" }, { "chataddon", { text = "x" }, "needs a prefix" } }) do T.raises(function() act("Ann", x[1], x[2]) end, x[3]) end
    T.raises(function() act("Me", "chatsend", { text = "x" }) end, "name another player")
end)
on(BOTH, "Blizzard's chat window shows the answers", { delay = 1 }, function(ctx)
    local function shows(text) for i = 1, ChatFrame1:GetNumMessages() do if (ChatFrame1:GetMessageInfo(i)):find(text, 1, true) then return true end end return false end
    alone(ctx); ctx.character({ group = { members = { { name = "Ann", leader = true } } } }); C_ChatInfo.SendChatMessage("over here", "PARTY"); T.eq(shows("over here"), false); ctx.settle(); T.eq(shows("over here"), true); ctx.server.act("Ann", "chatsend", { type = "WHISPER", text = "secret plan" }); ctx.settle(); T.eq(shows("secret plan"), true)
    C_ChatInfo.SendChatMessage("Hi", "WHISPER", nil, " "); ctx.settle(); T.eq(shows(ERR_CHAT_PLAYER_NOT_FOUND_S:format(" ")), true); ctx.slash("/join Club"); ctx.settle(); T.eq(shows(CHAT_YOU_JOINED_NOTICE_BN:format(1, "1. Club")), true)
end, true)
on(BOTH, "without the server option nothing comes back", nil, function(ctx, heard)
    alone(ctx); heard(); say("Hi")(); C_ChatInfo.SendAddonMessage("CT", "x", "PARTY"); T.eq(#ctx.sent(), 1); T.eq(#ctx.addonSent(), 1); T.eq(heard(), ""); JoinPermanentChannel("Club"); T.eq((GetChannelName("Club")), 1); T.eq(heard(), "CHANNEL_UI_UPDATE"); LeaveChannelByName("Club"); T.eq(heard(), "CHANNEL_LEFT:1,Club | CHANNEL_UI_UPDATE")
end)

finish()
