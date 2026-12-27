-- Parties and raids on the shared offline server (#1141, tests/fake_group.lua, tools/server-rules/group.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "PARTY_INVITE_REQUEST", "PARTY_INVITE_CANCEL", "GROUP_FORMED", "GROUP_JOINED", "GROUP_LEFT", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "CANCEL_SUMMON",
    "CHAT_MSG_SYSTEM", "PARTY_LOOT_METHOD_CHANGED", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "UNIT_CONNECTION" }
-- fn gets ctx, heard(), the events since its last call, and the client. seen is what a handler reads at the moment of an event.
local function on(clients, name, server, fn, stock)
    if stock and (os.getenv("CT_UI_SOURCE_ERA") or "") == "" then return end -- the window is Blizzard's code
    for client in clients:gmatch("%a+") do
        test("group server: " .. client .. " " .. name, function()
            local ok, err
            local opts = {}
            if not stock then opts.uiSource = false end
            opts.hooks = { t = function(ctx)
                local got = {}
                local f = CreateFrame("Frame")
                for _, e in ipairs(EVENTS) do f:RegisterEvent(e) end
                f:SetScript("OnEvent", function(_, e, a, b)
                    if e == "CHAT_MSG_SYSTEM" then e = a elseif e == "READY_CHECK" or e == "READY_CHECK_CONFIRM" or e == "UNIT_CONNECTION" then e = e .. ":" .. tostring(a) .. "," .. tostring(b) end
                    got[#got + 1] = (e:gsub("^GROUP_ROSTER_UPDATE$", "ROSTER"))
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
local function api(name) return C_PartyInfo[name] or _G[name] end
local function names() local out = {}; for i = 1, GetNumGroupMembers() - (IsInRaid() and 0 or 1) do out[i] = UnitName((IsInRaid() and "raid" or "party") .. i) end; return table.concat(out, ",") end
local function solo(ctx) ctx.character({ group = false, invitation = false, player = { name = "Me" } }); ctx.settle() end
-- a party with Ann and Ben. leader = nil: the player leads
local function party(ctx, leader, more)
    local g = { members = { { name = "Ann", leader = leader == "Ann" }, { name = "Ben", leader = leader == "Ben" } }, partyGUID = "Party-1" }
    for k, v in pairs(more or {}) do g[k] = v end
    ctx.character({ group = false, player = { name = "Me" } }); ctx.character({ group = g })
end
local function pair(ctx, leader) party(ctx, leader, { members = { { name = "Ann", leader = leader == "Ann" } } }) end
local function result(ctx) return row(ctx).result end

on(BOTH, "an invitation, a yes and a no", { delay = 1 }, function(ctx, heard)
    solo(ctx); heard(); C_PartyInfo.InviteUnit("Ann"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), ERR_INVITE_PLAYER_S:format("Ann")); T.eq(IsInGroup(), false)
    T.eq(ctx.server.act("Ann", "groupanswer"), "answered"); T.eq(IsInGroup(), false); ctx.settle()
    T.eq(heard(), "GROUP_FORMED | " .. ERR_JOINED_GROUP_S:format("Ann") .. " | ROSTER"); T.eq(names(), "Ann"); T.eq(UnitIsGroupLeader("player"), true)
    C_PartyInfo.InviteUnit("Ben"); ctx.settle(); heard(); ctx.server.act("Ben", "groupanswer", { answer = "no" }); ctx.settle(); T.eq(heard(), ERR_DECLINE_GROUP_S:format("Ben")); T.eq(names(), "Ann")
    C_PartyInfo.InviteUnit("Ben"); ctx.settle(); heard(); ctx.server.act("Ben", "groupanswer", { unit = { name = "Ben", class = "MAGE", level = 12 } }); ctx.settle()
    T.eq(heard(), ERR_JOINED_GROUP_S:format("Ben") .. " | ROSTER"); T.eq(names(), "Ann,Ben"); T.eq(UnitLevel("party2"), 12); T.eq(select(2, UnitClass("party2")), "MAGE")
end)
on(BOTH, "the refusals of an invitation, each with its text", true, function(ctx, heard, client)
    local function ask(name, want, line) C_PartyInfo.InviteUnit(name); ctx.settle(); T.eq(result(ctx), want); T.eq(heard(), line or "") end
    solo(ctx); heard(); ask("Me", "no-such-player", ERR_BAD_PLAYER_NAME_S:format("Me"))
    ctx.character({ target = { name = "Orc", player = true, cooperative = false } }); ask("target", "wrong-faction", ERR_PLAYER_WRONG_FACTION)
    ctx.character({ target = { name = "Gone", player = true, connected = false } }); ask("target", "no-such-player", ERR_BAD_PLAYER_NAME_S:format("Gone"))
    C_PartyInfo.InviteUnit("Cat"); ctx.settle(); heard(); ask("Cat", "target-busy", ERR_ALREADY_IN_GROUP_S:format("Cat"))
    ctx.server.plan("groupinvite", { fail = "ignored" }); ask("Dan", "ignored", ERR_IGNORING_YOU_S:format("Dan")); ctx.server.plan("groupanswer", { fail = "no-invite" }); T.eq(ctx.server.act("Cat", "groupanswer"), "no-invite")
    if client == "forever" then
        ctx.server.plan("groupinvite", { fail = "not-in-instance" }); ask("Dan", "not-in-instance", ERR_TARGET_NOT_IN_INSTANCE_S:format("Dan")); ctx.server.plan("groupinvite", { fail = "invite-restricted" }); ask("Dan", "invite-restricted", ERR_INVITE_RESTRICTED)
    end
    party(ctx, "Ann"); heard(); ask("Cat", "not-leader", ERR_NOT_LEADER); ask("Ben", "target-busy", ERR_ALREADY_IN_GROUP_S:format("Ben"))
    party(ctx, nil, { members = { { name = "Ann" }, { name = "Ben" }, { name = "Cat" }, { name = "Dan" } } }); heard(); ask("Eve", "group-full", ERR_GROUP_FULL)
end)
on(BOTH, "the player is invited and accepts", { delay = 1 }, function(ctx, heard, client)
    solo(ctx); heard(); T.eq(ctx.server.act("Ann", "groupinvite", { members = { "Ben" }, unit = { name = "Ann", level = 33 } }), "invited"); T.eq(heard(), ""); ctx.settle()
    T.eq(heard(), "PARTY_INVITE_REQUEST | " .. ERR_INVITED_TO_GROUP_SS:format("Ann", "Ann")); T.eq(row(ctx).order, client == "forever" and "request-first" or nil)
    T.eq(ctx.server.act("Cat", "groupinvite"), "target-busy"); ctx.settle(); T.eq(heard(), "")
    AcceptGroup(); T.eq(IsInGroup(), false); ctx.settle(); T.eq(heard(), "GROUP_JOINED | ROSTER"); T.eq(names(), "Ann,Ben"); T.eq(UnitIsGroupLeader("party1"), true); T.eq(UnitLevel("party1"), 33)
    T.eq(ctx.server.act("Cat", "groupinvite"), "target-busy"); local n = #ctx.server.log(); AcceptGroup(); T.eq(#ctx.server.log(), n)
end)
on("forever era", "the invitation tells the arguments of its client", true, function(ctx, _, client)
    solo(ctx); local n; local f = CreateFrame("Frame"); f:RegisterEvent("PARTY_INVITE_REQUEST"); f:SetScript("OnEvent", function(_, _, ...) n = select("#", ...) end)
    ctx.server.act("Ann", "groupinvite"); ctx.settle(); T.eq(n, client == "forever" and 9 or 7)
end)
on(BOTH, "the player declines, and accepts a group that filled up", true, function(ctx, heard)
    solo(ctx); ctx.server.act("Ann", "groupinvite"); ctx.settle(); heard(); DeclineGroup(); ctx.settle(); T.eq(result(ctx), "answered"); T.eq(heard(), ""); T.eq(IsInGroup(), false)
    T.eq(ctx.server.act("Ann", "groupinvite"), "invited"); ctx.settle(); heard(); ctx.server.plan("groupanswer", { fail = "group-full" }); AcceptGroup(); ctx.settle(); T.eq(heard(), ERR_GROUP_FULL); T.eq(IsInGroup(), false)
end)
on(BOTH, "a set invitation can be accepted", true, function(ctx)
    solo(ctx); ctx.character({ invitation = { name = "Ann" } }); AcceptGroup(); ctx.settle(); T.eq(names(), "Ann"); T.eq(result(ctx), "answered")
end)
on(BOTH, "too many accept, and the last one is refused", true, function(ctx, heard)
    party(ctx, nil, { members = { { name = "Ann" }, { name = "Ben" }, { name = "Cat" } } })
    C_PartyInfo.InviteUnit("Dan"); C_PartyInfo.InviteUnit("Eve"); ctx.settle(); heard(); T.eq(ctx.server.act("Dan", "groupanswer"), "answered"); T.eq(ctx.server.act("Eve", "groupanswer"), "group-full")
    ctx.settle(); T.eq(names(), "Ann,Ben,Cat,Dan"); T.eq(heard(), ERR_JOINED_GROUP_S:format("Dan") .. " | ROSTER"); T.eq((pcall(ctx.server.act, "Eve", "groupanswer")), false)
end)

on("forever", "the player leaves: the roster is empty before the line, or after it", true, function(ctx, heard)
    local at, seen = nil, {}
    local f = CreateFrame("Frame"); f:RegisterEvent("GROUP_ROSTER_UPDATE"); f:RegisterEvent("CHAT_MSG_SYSTEM"); f:RegisterEvent("CANCEL_SUMMON")
    f:SetScript("OnEvent", function(_, e) at = at or GetTime(); seen[#seen + 1] = ("%s %.0f %d"):format(e, (GetTime() - at) * 1000, GetNumGroupMembers()) end)
    party(ctx, "Ann"); ctx.settle(); heard(); at, seen = nil, {}; api("LeaveParty")(); ctx.advance(1)
    T.eq(row(ctx).order, "roster-first"); T.eq(heard(), "GROUP_LEFT | ROSTER | " .. ERR_LEFT_GROUP_YOU .. " | CANCEL_SUMMON"); T.eq(#seen, 3)
    T.eq(seen[1], "GROUP_ROSTER_UPDATE 0 0"); T.eq(tonumber(seen[2]:match("SYSTEM (%d+) 0")) >= 140, true); T.eq(seen[3]:gsub("CANCEL_SUMMON", ""), seen[2]:gsub("CHAT_MSG_SYSTEM", ""))
    party(ctx, "Ann"); ctx.settle(); heard(); at, seen = nil, {}; ctx.server.plan("groupremove", { order = "line-first" }); ctx.server.act("Ann", "groupremove"); ctx.advance(1)
    T.eq(heard(), ERR_UNINVITE_YOU .. " | CANCEL_SUMMON | GROUP_LEFT | ROSTER"); T.eq(seen[1], "CHAT_MSG_SYSTEM 0 3"); T.eq(seen[3]:match(" (%d)$"), "0")
end)
on("era", "the player leaves or is removed", true, function(ctx, heard)
    party(ctx, "Ann"); heard(); api("LeaveParty")(); ctx.settle(); T.eq(heard(), "GROUP_LEFT | ROSTER | " .. ERR_LEFT_GROUP_YOU); T.eq(IsInGroup(), false)
    party(ctx, "Ann"); heard(); ctx.server.act("Ann", "groupremove"); ctx.settle(); T.eq(heard(), "GROUP_LEFT | ROSTER | " .. ERR_UNINVITE_YOU); T.eq(IsInGroup(), false)
end)
on(BOTH, "another member leaves, and the lead passes on", true, function(ctx, heard)
    party(ctx, "Ann", { members = { { name = "Ann", leader = true }, { name = "Ben" }, { name = "Cat" } } }); heard(); ctx.server.act("Cat", "groupleave"); ctx.settle()
    T.eq(heard(), ERR_LEFT_GROUP_S:format("Cat") .. " | ROSTER"); T.eq(names(), "Ann,Ben")
    ctx.server.act("Ann", "groupleave"); ctx.settle(); T.eq(heard(), ERR_LEFT_GROUP_S:format("Ann") .. " | " .. ERR_NEW_LEADER_YOU .. " | PARTY_LEADER_CHANGED | ROSTER"); T.eq(UnitIsGroupLeader("player"), true)
end)
on(BOTH, "in a raid an assistant gets the lead on Era, the first member on Forever", true, function(ctx, _, client)
    party(ctx, "Ann", { type = "raid", members = { { name = "Ann", leader = true }, { name = "Ben" }, { name = "Cat", assist = true } } }); ctx.server.act("Ann", "groupleave"); ctx.settle()
    T.eq(UnitIsGroupLeader("player"), client == "forever"); T.eq(GetRaidRosterInfo(1), client == "forever" and "Me" or "Cat")
end)
on(BOTH, "a pair ends", true, function(ctx, heard, client)
    pair(ctx); heard(); ctx.server.act("Ann", "groupleave"); ctx.advance(1); T.eq(IsInGroup(), false)
    T.eq(heard(), client == "forever" and "GROUP_LEFT | ROSTER | " .. ERR_GROUP_DISBANDED .. " | CANCEL_SUMMON" or "GROUP_LEFT | ROSTER"); T.eq((pcall(ctx.server.act, "Ann", "groupleave")), false)
    pair(ctx); api("UninviteUnit")("Ann"); ctx.advance(1); T.eq(result(ctx), "removed"); T.eq(IsInGroup(), false)
end)
on(BOTH, "who joined counts once, and a pair is left when the third goes", true, function(ctx)
    solo(ctx); for _, name in ipairs({ "Ann", "Ben" }) do C_PartyInfo.InviteUnit(name); ctx.settle(); ctx.server.act(name, "groupanswer"); ctx.settle() end
    ctx.server.act("Ben", "groupleave"); ctx.settle(); T.eq(names(), "Ann"); ctx.server.act("Ann", "groupleave"); ctx.advance(1); T.eq(IsInGroup(), false)
end)
on(BOTH, "an assistant invites, and only the assistant hears the no", true, function(ctx, heard)
    party(ctx, nil, { type = "raid", members = { { name = "Ann", assist = true }, { name = "Ben" } } }); heard(); T.eq(ctx.server.act("Ben", "groupinvite", { name = "Cat" }), "not-leader")
    T.eq(ctx.server.act("Ann", "groupinvite", { name = "Cat" }), "invited"); ctx.settle(); ctx.server.act("Cat", "groupanswer", { answer = "no" }); ctx.settle(); T.eq(heard(), "")
end)
on(BOTH, "a full subgroup takes nobody, and a leader cannot get the lead again", true, function(ctx, heard)
    local members = {}; for i = 1, 5 do members[i] = { name = "M" .. i, subgroup = 2 } end; members[6] = { name = "Zoe" }
    party(ctx, nil, { type = "raid", members = members }); SetRaidSubgroup(7, 2); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(select(3, GetRaidRosterInfo(7)), 1)
    heard(); PromoteToLeader("Me"); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(heard(), "")
end)
on("forever", "a group with one member online ends", true, function(ctx)
    party(ctx, nil, { members = { { name = "Ann" }, { name = "Ben", connected = false } } }); ctx.server.act("Ann", "groupleave"); ctx.advance(1); T.eq(IsInGroup(), false)
end)
on(BOTH, "the refusals of a removal", true, function(ctx, heard)
    local function kick(name, want, line) api("UninviteUnit")(name); ctx.settle(); T.eq(result(ctx), want); T.eq(heard(), line or "") end
    solo(ctx); heard(); kick("Ann", "not-in-group", ERR_NOT_IN_GROUP); party(ctx, "Ann"); heard(); kick("Ben", "not-leader", ERR_NOT_LEADER)
    party(ctx); heard(); kick("Zed", "not-member", ERR_TARGET_NOT_IN_GROUP_S:format("Zed")); kick("Me", "ignored-silently"); kick("Ben", "removed", ERR_LEFT_GROUP_S:format("Ben") .. " | ROSTER")
    party(ctx, "Ann", { type = "raid", player = { assist = true } }); heard(); kick("Ann", "not-leader", ERR_NOT_LEADER); kick("Ben", "removed", ERR_RAID_MEMBER_REMOVED_S:format("Ben") .. " | ROSTER")
    party(ctx); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); heard(); kick("Cat", "removed", ""); T.eq((pcall(ctx.server.act, "Cat", "groupanswer")), false)
end)
on(BOTH, "a leave with only an open invitation", true, function(ctx, heard, client)
    solo(ctx); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); heard(); api("LeaveParty")(); ctx.settle(); T.eq(heard(), client == "forever" and ERR_LEFT_GROUP_YOU or "")
    T.eq(result(ctx), client == "forever" and "left" or "not-in-group"); T.eq((pcall(ctx.server.act, "Ann", "groupanswer")), client == "era")
end)

on(BOTH, "a new leader, by the player and by another member", { delay = 1 }, function(ctx, heard)
    party(ctx); heard(); PromoteToLeader("Ann"); T.eq(UnitIsGroupLeader("player"), true); ctx.settle(); T.eq(heard(), ERR_NEW_LEADER_S:format("Ann") .. " | PARTY_LEADER_CHANGED | ROSTER"); T.eq(UnitIsGroupLeader("party1"), true)
    PromoteToLeader("Ben"); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(heard(), "")
    T.eq(ctx.server.act("Ben", "groupleader"), "ignored-silently"); T.eq(ctx.server.act("Ann", "groupleader"), "done"); ctx.settle(); T.eq(heard(), ERR_NEW_LEADER_YOU .. " | PARTY_LEADER_CHANGED | ROSTER"); T.eq(UnitIsGroupLeader("player"), true)
    party(ctx, nil, { members = { { name = "Ann", connected = false }, { name = "Ben" } } }); heard(); PromoteToLeader("Ann"); ctx.settle(); T.eq(result(ctx), "ignored-silently")
end)
on(BOTH, "a raid: convert, subgroups, assistants, and back", true, function(ctx, heard)
    party(ctx); heard(); api("ConvertToRaid")(); T.eq(IsInRaid(), false); ctx.settle(); T.eq(IsInRaid(), true); T.eq(heard(), ERR_PARTY_CONVERTED_TO_RAID .. " | ROSTER")
    SetRaidSubgroup(2, 3); ctx.settle(); T.eq(select(3, GetRaidRosterInfo(2)), 3); SwapRaidSubgroup(1, 2); ctx.settle(); T.eq(select(3, GetRaidRosterInfo(1)), 3); T.eq(select(3, GetRaidRosterInfo(2)), 1)
    heard(); SetRaidSubgroup(2, 9); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(heard(), "")
    api("PromoteToAssistant")("Ann"); ctx.settle(); T.eq(select(2, GetRaidRosterInfo(2)), 1); api("DemoteAssistant")("Ann"); ctx.settle(); T.eq(select(2, GetRaidRosterInfo(2)), 0)
    T.eq(ctx.server.act("Ann", "groupassist", { name = "Ben" }), "ignored-silently")
    C_PartyInfo.InviteUnit("Cat"); ctx.settle(); heard(); ctx.server.act("Cat", "groupanswer"); ctx.settle(); T.eq(heard(), ERR_RAID_MEMBER_ADDED_S:format("Cat") .. " | ROSTER"); T.eq(GetNumGroupMembers(), 4)
    heard(); api("ConvertToParty")(); ctx.settle(); T.eq(IsInRaid(), false); T.eq(heard(), ERR_RAID_CONVERTED_TO_PARTY .. " | ROSTER"); party(ctx, "Ann"); api("ConvertToRaid")(); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(IsInRaid(), false)
end)
on(BOTH, "the loot method", true, function(ctx, heard)
    local m = Enum.LootMethod
    party(ctx); heard(); api("SetLootMethod")(m.Masterlooter, "Ben"); ctx.settle(); T.eq(heard(), ERR_SET_LOOT_MASTER .. " | PARTY_LOOT_METHOD_CHANGED | ROSTER"); local method, index = C_PartyInfo.GetLootMethod(); T.eq(method, m.Masterlooter); T.eq(index, 2)
    api("SetLootMethod")(m.Masterlooter, "Zed"); ctx.settle(); T.eq(result(ctx), "ignored-silently"); api("SetLootMethod")(m.Freeforall); ctx.settle(); T.eq((C_PartyInfo.GetLootMethod()), m.Freeforall)
    party(ctx, "Ann"); api("SetLootMethod")(m.Freeforall); ctx.settle(); T.eq(result(ctx), "ignored-silently")
end)
-- count players M1, M2 ... and their subgroups, from the raid list
local function crowd(count, more) local out = {}; for i = 1, count do out[i] = { name = "M" .. i }; for key, v in pairs(more or {}) do out[i][key] = v end end; return out end
local function subgroupOf(name) for i = 1, GetNumGroupMembers() do local n, _, sub = GetRaidRosterInfo(i); if n == name then return sub end end end
on(BOTH, "subgroups: who may move whom, and where a new member goes", true, function(ctx)
    party(ctx, "Ann", { type = "raid" }); T.eq(ctx.server.act("Ben", "groupmove", { name = "Me", subgroup = 2 }), "ignored-silently"); T.eq(ctx.server.act("Ann", "groupmove", { name = "Me", with = "Ben" }), "ignored-silently")
    ctx.server.act("Ann", "groupassist", { name = "Ben" }); T.eq(ctx.server.act("Ben", "groupmove", { name = "Me", subgroup = 2 }), "done"); ctx.settle(); T.eq(subgroupOf("Me"), 2)
    ctx.server.act("Ann", "groupconvert", { raid = false }); ctx.server.act("Ann", "groupconvert"); ctx.settle(); T.eq(subgroupOf("Me"), 1)
    party(ctx, nil, { type = "raid", members = crowd(4) }); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); ctx.server.act("Cat", "groupanswer"); ctx.settle(); T.eq(subgroupOf("Cat"), 2); api("ConvertToParty")(); ctx.settle(); T.eq(result(ctx), "ignored-silently"); T.eq(IsInRaid(), true)
end)
on(BOTH, "how many a party and a raid hold", true, function(ctx, heard)
    local members = crowd(38); for i, m in ipairs(members) do m.subgroup = math.floor(i / 5) + 1 end
    party(ctx, nil, { type = "raid", members = members }); for _, name in ipairs({ "Cat", "Dan" }) do C_PartyInfo.InviteUnit(name) end; ctx.settle(); T.eq(ctx.server.act("Cat", "groupanswer"), "answered"); T.eq(ctx.server.act("Dan", "groupanswer"), "group-full"); ctx.settle(); T.eq(GetNumGroupMembers(), 40)
    solo(ctx); T.eq(ctx.server.act("Ann", "groupinvite", { members = { "B", "C", "D", "E" } }), "group-full"); T.eq(ctx.server.act("Ann", "groupinvite", { raid = true, members = crowd(38) }), "invited"); ctx.settle(); heard(); AcceptGroup(); ctx.settle()
    T.eq(IsInRaid(), true); T.eq(GetNumGroupMembers(), 40); T.eq(heard():find(ERR_RAID_YOU_JOINED, 1, true) ~= nil, true); api("LeaveParty")(); ctx.advance(1); T.eq(heard():find(ERR_RAID_YOU_LEFT, 1, true) ~= nil, true)
end)
on(BOTH, "a player who holds an invitation invites nobody", true, function(ctx)
    solo(ctx); ctx.server.act("Ann", "groupinvite"); ctx.settle(); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); T.eq(result(ctx), "ignored-silently")
    solo(ctx); ctx.server.act("Ann", "groupinvite", { members = { "Ben" } }); ctx.settle(); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); T.eq(result(ctx), "not-leader")
end)
on(BOTH, "an assistant who gets the lead", true, function(ctx, _, client)
    party(ctx, nil, { type = "raid" }); api("PromoteToAssistant")("Ann"); ctx.settle(); PromoteToLeader("Ann"); ctx.settle(); ctx.server.act("Ann", "groupleader"); ctx.settle(); local rank; for i = 1, 3 do local n, r = GetRaidRosterInfo(i); if n == "Ann" then rank = r end end; T.eq(rank, client == "era" and 1 or 0)
end)
on(BOTH, "a member who comes back is the same player, and limits count group requests", { limits = { groupinvite = { count = 2, seconds = 10 } } }, function(ctx)
    solo(ctx); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); ctx.server.act("Ann", "groupanswer"); ctx.settle(); local id = UnitGUID("party1"); ctx.server.act("Ann", "groupleave"); ctx.advance(1); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); ctx.server.act("Ann", "groupanswer"); ctx.settle(); T.eq(UnitGUID("party1"), id)
    C_PartyInfo.InviteUnit("Ben"); ctx.settle(); T.eq(result(ctx), "over-limit")
end)
on(BOTH, "a member who joins during a ready check is not asked", true, function(ctx, heard)
    party(ctx); DoReadyCheck(); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); ctx.server.act("Cat", "groupanswer"); T.eq(ctx.server.act("Cat", "groupreadyanswer"), "ignored-silently"); ctx.server.act("Ann", "groupreadyanswer"); ctx.server.act("Ben", "groupreadyanswer"); ctx.settle(); T.eq(heard():match("READY_CHECK_FINISHED$") ~= nil, true); DoReadyCheck(); ctx.settle(); T.eq(result(ctx), "done")
    ctx.advance(29); ctx.server.plan("groupready", { delay = 3 }); ctx.advance(2); heard(); DoReadyCheck(); ctx.advance(4); T.eq(heard(), "READY_CHECK:Me,30")
    ctx.advance(28); DoReadyCheck(); ctx.settle(); T.eq(heard(), "READY_CHECK_FINISHED | READY_CHECK:Me,30")
end)
on(BOTH, "a member goes offline and comes back", true, function(ctx, heard)
    party(ctx); heard(); ctx.server.act("Ann", "grouponline", { online = false }); ctx.settle(); T.eq(UnitIsConnected("party1"), false); T.eq(heard(), "UNIT_CONNECTION:party1,false | ROSTER"); ctx.server.act("Ann", "grouponline"); ctx.settle(); T.eq(UnitIsConnected("party1"), true)
end)

on(BOTH, "a ready check with every answer", { delay = 1 }, function(ctx, heard)
    party(ctx); heard(); DoReadyCheck(); T.eq(heard(), ""); ctx.advance(1); T.eq(heard(), "READY_CHECK:Me,30"); T.eq(GetReadyCheckStatus("party1"), "waiting")
    T.eq(ctx.server.act("Ann", "groupreadyanswer"), "done"); T.eq(ctx.server.act("Ann", "groupreadyanswer"), "ignored-silently"); ctx.advance(1); T.eq(heard(), "READY_CHECK_CONFIRM:party1,true"); T.eq(GetReadyCheckStatus("party1"), "ready")
    ctx.server.act("Ben", "groupreadyanswer", { ready = false }); ctx.advance(1); T.eq(heard(), "READY_CHECK_CONFIRM:party2,false | READY_CHECK_FINISHED"); T.eq(ctx.server.act("Ben", "groupreadyanswer"), "ignored-silently")
end)
on(BOTH, "a ready check of the leader that the player answers, and one that nobody answers", { delay = 1 }, function(ctx, heard)
    party(ctx, "Ann", { members = { { name = "Ann", leader = true }, { name = "Ben", connected = false } } }); heard(); ctx.server.act("Ann", "groupready"); ctx.advance(1); T.eq(heard(), "READY_CHECK:Ann,30 | READY_CHECK_CONFIRM:party2,false")
    api("ConfirmReadyCheck")(true); T.eq(heard(), ""); ctx.advance(1); T.eq(heard(), "READY_CHECK_CONFIRM:player,true | READY_CHECK_FINISHED")
    party(ctx, "Ann"); ctx.advance(1); heard(); T.eq(ctx.server.act("Ben", "groupready"), "ignored-silently"); ctx.server.act("Ann", "groupready"); T.eq(ctx.server.act("Ann", "groupready"), "ignored-silently"); ctx.advance(29); T.eq(heard(), "READY_CHECK:Ann,30"); ctx.advance(2); T.eq(heard(), "READY_CHECK_FINISHED")
    api("ConfirmReadyCheck")(true); ctx.settle(); T.eq(result(ctx), "ignored-silently")
end)

on(BOTH, "requests that cross: the server decides, not what the client still shows", { delay = 1 }, function(ctx)
    party(ctx, "Ann"); ctx.server.act("Ben", "groupleave"); T.eq(names(), "Ann,Ben"); ctx.server.act("Ann", "groupleader"); api("UninviteUnit")("Ben"); ctx.settle(); T.eq(result(ctx), "not-member"); T.eq(names(), "Ann")
    party(ctx, "Ann"); ctx.server.act("Ann", "groupremove"); api("LeaveParty")(); ctx.advance(3); T.eq(result(ctx), "not-in-group"); T.eq(IsInGroup(), false)
end)
on(BOTH, "a slow request holds back the next one", { delay = 1 }, function(ctx)
    party(ctx); ctx.server.plan("groupconvert", { delay = 4 }); api("ConvertToRaid")(); ctx.advance(0.1); api("ConvertToParty")(); ctx.advance(6); T.eq(result(ctx), "done"); T.eq(IsInRaid(), false)
end)
on(BOTH, "a reload keeps the group, and brings what was lost", { delay = 1 }, function(ctx)
    party(ctx); ctx.server.plan("groupconvert", { drop = true }); api("ConvertToRaid")(); ctx.settle(); T.eq(IsInRaid(), false); ctx.reload(); T.eq(IsInRaid(), true); T.eq(GetNumGroupMembers(), 3)
    ctx.server.act("Ann", "groupleave"); ctx.settle(); T.eq(GetNumGroupMembers(), 2)
end)
on(BOTH, "a group that the test takes away is gone on the server", true, function(ctx)
    party(ctx); C_PartyInfo.InviteUnit("Cat"); ctx.settle(); ctx.character({ group = false }); T.eq((pcall(ctx.server.act, "Ann", "groupleave")), false); T.eq(ctx.server.act("Dan", "groupinvite"), "invited")
end)
on(BOTH, "a wrong request of a test says what is wrong", true, function(ctx)
    solo(ctx); T.raises(function() ctx.server.act("Ann", "groupleave") end, "not in the player's group"); T.raises(function() ctx.server.act("Ann", "groupanswer") end, "no invitation")
    T.raises(function() ctx.server.act("Ann", "groupinvite", { text = 1 }) end, "unknown key"); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); T.raises(function() ctx.server.act("Ann", "groupanswer", { answer = "maybe" }) end, "yes or no")
end)
on(BOTH, "without the server option the older model answers at once", nil, function(ctx, heard)
    party(ctx); heard(); api("ConvertToRaid")(); T.eq(IsInRaid(), true); T.eq(heard(), "ROSTER"); C_PartyInfo.InviteUnit("Cat"); T.eq(heard(), ""); api("LeaveParty")(); T.eq(IsInGroup(), false)
end)

on(BOTH, "an answer after the end of a group waits for the end", { delay = 1 }, function(ctx, heard, client)
    party(ctx, "Ann"); if client == "forever" then ctx.server.plan("groupremove", { order = "line-first" }) end
    ctx.server.act("Ann", "groupremove"); ctx.server.act("Dan", "groupinvite"); ctx.advance(0.51); heard(); ctx.advance(1); AcceptGroup(); ctx.advance(2); T.eq(names(), "Dan"); T.eq(heard():match("GROUP_JOINED | ROSTER$") ~= nil, true)
end)
on("forever", "the end of a group tells all its events before the next answer", { delay = 1 }, function(ctx, heard)
    party(ctx, "Ann"); ctx.server.plan("groupremove", { order = "line-first" }); ctx.server.act("Ann", "groupremove"); ctx.server.plan("groupinvite", { delay = 0.01 }); ctx.server.act("Dan", "groupinvite"); heard(); ctx.advance(2); local text = heard(); T.eq(text:find("ROSTER") < text:find("PARTY_INVITE_REQUEST"), true)
end)
on(BOTH, "an open invitation of the player keeps others out, and crossing answers keep one group", { delay = 1 }, function(ctx)
    solo(ctx); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); T.eq(ctx.server.act("Ben", "groupinvite"), "target-busy"); ctx.character({ invitation = { name = "Ben" } }); AcceptGroup(); ctx.server.act("Ann", "groupanswer"); ctx.advance(3); T.eq(result(ctx, 1) ~= nil, true); T.eq(names(), "Ann")
end)
on(BOTH, "a player is in a group once, in any case of the name", true, function(ctx)
    solo(ctx); for _, list in ipairs({ { "Ann" }, { "me" }, { "Ben", "ben" }, { {} } }) do T.raises(function() ctx.server.act("Ann", "groupinvite", { members = list }) end, "a name of their own") end
    C_PartyInfo.InviteUnit("Ann"); ctx.settle(); C_PartyInfo.InviteUnit("ANN"); ctx.settle(); T.eq(result(ctx), "target-busy"); ctx.server.act("ann", "groupanswer"); ctx.settle(); C_PartyInfo.InviteUnit("ann"); ctx.settle(); T.eq(result(ctx), "target-busy"); T.eq(names(), "Ann")
end)
on(BOTH, "an invitation that the test takes away, and one that a refusal used up, are gone", true, function(ctx)
    solo(ctx); ctx.server.act("Ann", "groupinvite"); ctx.settle(); ctx.character({ invitation = false }); T.eq(ctx.server.act("Ben", "groupinvite"), "invited"); ctx.settle()
    ctx.server.plan("groupanswer", { fail = "group-full" }); AcceptGroup(); ctx.settle(); T.eq(ctx.server.act("Ann", "groupinvite"), "invited")
    solo(ctx); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); ctx.server.plan("groupanswer", { fail = "group-full" }); ctx.server.act("Ann", "groupanswer"); T.raises(function() ctx.server.act("Ann", "groupanswer") end, "no invitation"); T.eq(ctx.server.act("Ben", "groupinvite"), "invited")
end)
on(BOTH, "a raid that the player joins keeps what its members had", true, function(ctx)
    solo(ctx); ctx.server.act("Ann", "groupinvite", { raid = true, members = { { name = "Ben", subgroup = 4, assist = true, connected = false } } }); ctx.settle(); AcceptGroup(); ctx.settle()
    local _, rank, subgroup, _, _, _, _, here = GetRaidRosterInfo(names():match("^Ben") and 1 or names():match(",Ben$") and 3 or 2); T.eq(rank, 1); T.eq(subgroup, 4); T.eq(here, false); T.raises(function() ctx.server.act("Ben", "groupleave") end, "is offline")
end)
on(BOTH, "everyone becomes an assistant, and a confirmed leave goes to the server", { delay = 1 }, function(ctx, _, client)
    party(ctx, nil, { type = "raid" }); _G.SetEveryoneIsAssistant(true); T.eq(IsEveryoneAssistant() == true, false); ctx.settle(); T.eq(IsEveryoneAssistant(), true); T.eq(ctx.server.act("Ann", "groupready"), "done"); _G.SetEveryoneIsAssistant(false); ctx.settle(); T.eq(IsEveryoneAssistant() == true, false)
    if client == "forever" then C_PartyInfo.ConfirmLeaveParty(); T.eq(IsInGroup(), true); ctx.settle(); T.eq(result(ctx), "left") end
end)
on(BOTH, "a ready check ends with its last answer, and a reload forgets it", true, function(ctx, heard)
    party(ctx); DoReadyCheck(); ctx.settle(); ctx.server.act("Ann", "groupleave"); ctx.settle(); heard(); ctx.server.act("Ben", "groupreadyanswer"); ctx.settle(); T.eq(heard(), "READY_CHECK_CONFIRM:party1,true | READY_CHECK_FINISHED")
    DoReadyCheck(); ctx.settle(); T.eq(heard(), "READY_CHECK:Me,30"); ctx.character({ group = { members = { { name = "Ann", connected = false } } } }); heard(); DoReadyCheck(); ctx.settle(); T.eq(heard():match("READY_CHECK_FINISHED$") ~= nil, true); DoReadyCheck(); ctx.settle(); T.eq(result(ctx), "done")
    party(ctx); DoReadyCheck(); ctx.settle(); ctx.server.act("Ann", "groupreadyanswer"); ctx.settle(); heard(); ctx.server.act("Ben", "groupleave"); ctx.settle(); T.eq(heard():match("READY_CHECK_FINISHED$") ~= nil, true); DoReadyCheck(); ctx.settle(); T.eq(result(ctx), "done")
    party(ctx); DoReadyCheck(); ctx.settle(); ctx.reload(); T.eq(GetReadyCheckTimeLeft(), 0); ctx.advance(35); DoReadyCheck(); ctx.settle(); T.eq(GetReadyCheckTimeLeft() > 0, true)
end)
on("forever", "the end of a group names the group, in both orders", true, function(ctx)
    local got; local f = CreateFrame("Frame"); for _, e in ipairs({ "GROUP_LEFT", "CHANNEL_UI_UPDATE", "GROUP_ROSTER_UPDATE" }) do f:RegisterEvent(e) end; f:SetScript("OnEvent", function(_, e, a, b) got = (got or "") .. (a and a .. "," .. tostring(b) or e) .. " " end)
    for _, order in ipairs({ "roster-first", "line-first" }) do got = nil; party(ctx, "Ann", { category = 2 }); got = nil; ctx.server.plan("groupremove", { order = order }); ctx.server.act("Ann", "groupremove"); ctx.advance(1); T.eq(got, "2,Party-1 CHANNEL_UI_UPDATE GROUP_ROSTER_UPDATE ") end
end)
on(BOTH, "the target is the member it names, and a loot method must exist", true, function(ctx)
    party(ctx, "Ann"); ctx.character({ target = { name = "Ann", player = true } }); ctx.server.act("Ann", "grouponline", { online = false }); ctx.settle(); T.eq(UnitIsConnected("target"), false); T.eq(UnitIsConnected("party1"), false)
    ctx.server.act("Ann", "grouponline"); T.eq(ctx.server.act("Ann", "grouploot", { method = 999 }), "ignored-silently")
end)

on(BOTH, "a group that the test sets drops what was on its way", { delay = 1 }, function(ctx, heard)
    for _, wait in ipairs({ 0, 0.7 }) do party(ctx, "Ann"); api("LeaveParty")(); ctx.advance(wait); ctx.character({ group = { members = { { name = "Zed" } } } }); heard(); ctx.advance(3); T.eq(names(), "Zed"); T.eq(heard(), "") end
end)
on(BOTH, "a subgroup holds five, and the GUID of a unit counts", true, function(ctx)
    solo(ctx); local five = crowd(5, { subgroup = 1 }); ctx.server.act("Ann", "groupinvite", { raid = true, members = five }); ctx.settle(); AcceptGroup(); ctx.settle(); T.eq(subgroupOf("M5"), 1); T.eq(subgroupOf("Ann"), 2); T.eq(subgroupOf("Me"), 2)
    solo(ctx); T.raises(function() ctx.server.act("Ann", "groupinvite", { raid = true, members = crowd(6, { subgroup = 1 }) }) end, "holds 5")
    C_PartyInfo.InviteUnit("Ann"); ctx.settle(); ctx.server.act("Ann", "groupanswer"); ctx.settle(); ctx.server.act("Ann", "groupleave"); ctx.advance(1); ctx.character({ target = { name = "Ann", player = true, guid = "Player-1-ZZ" } }); C_PartyInfo.InviteUnit("Ann"); ctx.settle(); ctx.server.act("Ann", "groupanswer"); ctx.settle(); T.eq(UnitGUID("party1"), "Player-1-ZZ")
end)

-- Blizzard's event routing opens this popup where it is loaded (#1185). Showing it again would decline the invitation, so the test shows it only when it is not open.
local function invitePopup()
    if not StaticPopup_Visible("PARTY_INVITE") then StaticPopup_Show("PARTY_INVITE", "Ann") end
    return StaticPopup_Visible("PARTY_INVITE")
end
on(BOTH, "the stock popup of an invitation joins the group, and closing it declines", true, function(ctx)
    solo(ctx); ctx.server.act("Ann", "groupinvite"); ctx.settle(); _G[invitePopup() .. "Button1"]:Click(); ctx.settle(); T.eq(names(), "Ann"); T.eq(StaticPopup_Visible("PARTY_INVITE") == nil, true)
    solo(ctx); ctx.server.act("Ann", "groupinvite"); ctx.settle(); T.ok(invitePopup()); ctx.advance(2); StaticPopup_Hide("PARTY_INVITE"); ctx.settle(); T.eq(row(ctx).args.answer, "no"); T.eq(#ctx.server.log(), 4); T.eq(IsInGroup(), false)
end, true)

finish()
