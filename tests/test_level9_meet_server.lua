-- Group finder, battleground queue, duel and summon on the shared offline server (#1141, tests/fake_meetserver.lua, tools/server-rules/finder.md).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = W.Runner or dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local EVENTS = { "LFG_LIST_ACTIVE_ENTRY_UPDATE", "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_ENTRY_EXPIRED_TIMEOUT", "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS",
    "UPDATE_BATTLEFIELD_STATUS", "PLAYER_ENTERING_BATTLEGROUND", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE",
    "DUEL_REQUESTED", "DUEL_TO_THE_DEATH_REQUESTED", "DUEL_FINISHED", "DUEL_OUTOFBOUNDS", "DUEL_INBOUNDS", "CONFIRM_SUMMON", "CANCEL_SUMMON", "INCOMING_SUMMON_CHANGED", "UNIT_AURA" }
local SHORT = { CHAT_MSG_SYSTEM = true, CHAT_MSG_BG_SYSTEM_NEUTRAL = true, UI_ERROR_MESSAGE = true }
-- fn gets ctx, heard(), the events since its last call, and the client. see(event, fn) keeps what fn reads at the moment of an event.
local function on(clients, name, server, fn, stock)
    if stock and (os.getenv("CT_UI_SOURCE_ERA") or "") == "" then return end -- the window is Blizzard's code
    for client in clients:gmatch("%a+") do
        test("meet server: " .. client .. " " .. name, function()
            local ok, err
            local opts = {}
            if not stock then opts.uiSource = false end
            opts.hooks = { t = function(ctx)
                local got, look = {}, {}
                local f = CreateFrame("Frame")
                for _, e in ipairs(EVENTS) do pcall(f.RegisterEvent, f, e) end
                f:SetScript("OnEvent", function(_, e, a, b)
                    if look[e] then look[e](a, b) end
                    if SHORT[e] then e = e == "UI_ERROR_MESSAGE" and "!" .. tostring(b) or a
                    elseif a ~= nil and e ~= "UNIT_AURA" then e = e .. ":" .. tostring(a) end
                    got[#got + 1] = e
                end)
                local function heard() local text = table.concat(got, " | "); got = {}; return text end
                ok, err = pcall(fn, ctx, heard, client, function(e, with) look[e] = with end)
                return true
            end }
            local r = Runner.run({ toc = TOC[client], level = stock and 10 or 9, server = server, steps = { { hook = "t" } } }, opts)
            if ok == nil then error("the test did not run: " .. tostring(r.steps[#r.steps].detail), 0) end
            if not ok then error(err, 0) end
            T.eq(r.ok, true)
        end)
    end
end
local BOTH = "era forever"
local function last(ctx, kind) local found; for _, r in ipairs(ctx.server.log()) do if r.kind == kind then found = r.result end end; return found end
local function result(ctx) local log = ctx.server.log(); return log[#log].result end
-- fn sends something: the server says want, and the client hears line
local function ask(ctx, heard, fn, want, line) local n = #ctx.server.log(); heard(); fn(); T.eq(#ctx.server.log() > n, true, "a request went out"); T.eq(heard(), ""); ctx.settle(); T.eq(result(ctx), want); T.eq(heard(), line or "") end
-- The server starts it. The reply is there after a settle.
local function happen(ctx, kind, args, want) ctx.server.happen(kind, args); ctx.settle(); T.eq(result(ctx), want) end
local function alone(ctx, more)
    local me = { name = "Me", level = 20 }
    for key, v in pairs(more or {}) do me[key] = v end
    ctx.character({ group = false, target = false, auras = { player = {} }, player = me }); ctx.settle()
end

-- ===== duel =====
local function rival(ctx, more) local u = { name = "Ann", player = true, level = 21 }; for key, v in pairs(more or {}) do u[key] = v end; ctx.character({ target = u }) end
on(BOTH, "a duel that the other player accepts, wins and loses", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); rival(ctx); ask(ctx, heard, function() StartDuel("target") end, "asked", ERR_DUEL_REQUESTED); if client == "era" then local guid, level = GetDuelerInfo(); T.eq(guid, UnitGUID("target")); T.eq(level, 21) end
    ask(ctx, heard, function() StartDuel("target") end, "already-dueling"); ask(ctx, heard, AcceptDuel, "own-challenge")
    T.eq(ctx.server.act("Zed", "duelanswer"), "no-duel"); T.eq(ctx.server.act("Ann", "duelanswer"), "accepted"); T.eq(ctx.server.act("Ann", "duelanswer"), "already-started"); happen(ctx, "duelend", { winner = "Me" }, "no-duel"); ctx.advance(5)
    T.eq(heard(), DUEL_COUNTDOWN:format(3) .. " | " .. DUEL_COUNTDOWN:format(2) .. " | " .. DUEL_COUNTDOWN:format(1))
    happen(ctx, "duelend", { winner = "me" }, "ended"); ctx.settle(); T.eq(heard(), "DUEL_FINISHED | " .. DUEL_WINNER_KNOCKOUT:format("Me", "Ann"))
    StartDuel("Ann"); ctx.settle(); ctx.server.act("Ann", "duelanswer"); ctx.advance(5); heard(); ctx.server.happen("duelend", { winner = "Ann" }); ctx.settle(); T.eq(UnitHealth("player"), 1); T.eq(heard(), "DUEL_FINISHED | " .. DUEL_WINNER_KNOCKOUT:format("Ann", "Me"))
end)
on(BOTH, "a duel that another player asks for", { delay = 1 }, function(ctx, heard)
    alone(ctx); heard(); T.eq(ctx.server.act("Ann", "duelask"), "asked"); T.eq(heard(), ""); ctx.settle(); T.eq(heard(), "DUEL_REQUESTED:Ann"); T.eq(ctx.server.act("Ben", "duelask"), "target-dueling")
    ask(ctx, heard, AcceptDuel, "accepted", DUEL_COUNTDOWN:format(3)); ctx.advance(5); heard(); ask(ctx, heard, CancelDuel, "ended", "DUEL_FINISHED | " .. DUEL_WINNER_KNOCKOUT:format("Ann", "Me")); ask(ctx, heard, CancelDuel, "no-duel"); ask(ctx, heard, AcceptDuel, "no-duel")
    ctx.server.act("Ann", "duelask"); ctx.settle(); ask(ctx, heard, CancelDuel, "ended", "DUEL_FINISHED | " .. ERR_DUEL_CANCELLED); T.raises(function() ctx.server.act("Me", "duelask") end, "name another player")
end)
on(BOTH, "a duel during the countdown, and one that is left by distance", { delay = 1 }, function(ctx, heard)
    alone(ctx); ctx.server.act("Ann", "duelask"); ctx.settle(); AcceptDuel(); ctx.settle(); ctx.server.act("Ann", "duelcancel"); heard(); ctx.advance(5); T.eq(heard():find(DUEL_COUNTDOWN:format(1), 1, true), nil)
    ctx.server.act("Ann", "duelask"); ctx.settle(); AcceptDuel(); ctx.advance(6); heard(); happen(ctx, "duelrange", { out = false }, "no-duel"); happen(ctx, "duelrange", { out = true }, "told"); ctx.settle(); T.eq(heard(), "DUEL_OUTOFBOUNDS"); happen(ctx, "duelrange", { out = true }, "no-duel")
    ctx.server.happen("duelrange", { out = false }); ctx.settle(); T.eq(heard(), "DUEL_INBOUNDS"); ctx.advance(12); T.eq(heard(), ""); ctx.server.happen("duelrange", { out = true }); ctx.advance(8); T.eq(heard(), "DUEL_OUTOFBOUNDS"); ctx.advance(5); T.eq(heard(), "DUEL_FINISHED | " .. DUEL_WINNER_RETREAT:format("Ann", "Me"))
end)
on(BOTH, "duels that cannot start", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); ask(ctx, heard, function() StartDuel("target") end, "bad-target", "!" .. SPELL_FAILED_BAD_TARGETS); ctx.character({ target = { name = "Boar" } }); ask(ctx, heard, function() StartDuel("target") end, "bad-target", "!" .. SPELL_FAILED_BAD_TARGETS)
    rival(ctx); ctx.server.plan("duelask", { fail = "target-dueling" }); ask(ctx, heard, function() StartDuel("target") end, "target-dueling", client == "era" and "!" .. SPELL_FAILED_TARGET_DUELING or ""); ctx.server.plan("duelask", { fail = "out-of-range" }); ask(ctx, heard, function() StartDuel("target") end, "out-of-range", "!" .. SPELL_FAILED_OUT_OF_RANGE)
    ctx.character({ instance = { type = "party", name = "Mine" } }); ctx.settle(); ask(ctx, heard, function() StartDuel("target") end, "no-dueling-here", "!" .. SPELL_FAILED_NO_DUELING); T.eq(ctx.server.act("Ann", "duelask"), "no-dueling-here")
    ctx.character({ instance = false, social = { ignores = { "Zed" } } }); ctx.settle(); heard(); T.eq(ctx.server.act("Zed", "duelask"), "ignored-silently"); ctx.settle(); T.eq(heard(), "")
end)

on("era", "a duel to the death", { delay = 1 }, function(ctx, heard)
    alone(ctx); heard(); ctx.server.act("Ann", "duelask", { toTheDeath = true }); ctx.settle(); T.eq(heard(), "DUEL_TO_THE_DEATH_REQUESTED:Ann"); T.eq(ctx.state().duel.toTheDeath, true); CancelDuel(); ctx.settle(); rival(ctx); StartDuel("target", false, true); ctx.settle(); T.eq(ctx.state().duel.toTheDeath, true)
end)
on("forever", "no duel to the death", { delay = 1 }, function(ctx) alone(ctx); T.raises(function() ctx.server.act("Ann", "duelask", { toTheDeath = true }) end, "only on Era") end)

-- ===== summon =====
local function offer(ctx, more) local p = { by = "Ann", area = "Orgrimmar" }; for key, v in pairs(more or {}) do p[key] = v end; happen(ctx, "summon", p, "offered"); ctx.settle() end
on(BOTH, "a summon to a far place", { delay = 0.1 }, function(ctx, heard, client, see)
    alone(ctx); heard(); offer(ctx, { location = { zone = "Orgrimmar" } }); T.eq(heard(), "INCOMING_SUMMON_CHANGED:player | CONFIRM_SUMMON:0"); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), "Ann"); T.eq(C_SummonInfo.GetSummonConfirmAreaName(), "Orgrimmar"); T.eq(C_SummonInfo.GetSummonConfirmTimeLeft() > 118, true)
    local world, zone; see("PLAYER_ENTERING_WORLD", function(a, b) T.eq(a, false); T.eq(b, false); world = GetTime() end); see("ZONE_CHANGED_NEW_AREA", function() zone = GetTime(); T.eq(GetRealZoneText(), "Orgrimmar") end)
    local from = GetTime(); C_SummonInfo.ConfirmSummon(); ctx.advance(2); T.eq(world, nil); ctx.advance(4); T.eq(math.abs(world - from - 2.88) < 0.06, true); T.eq(math.abs(zone - world - (client == "forever" and 0.62 or 0)) < 0.06, true)
end)
on(BOTH, "a summon within the zone", { delay = 0.1 }, function(ctx, heard, _, see)
    alone(ctx); offer(ctx, { far = false }); heard(); local zone; see("ZONE_CHANGED_NEW_AREA", function() zone = GetTime() end); local from = GetTime(); C_SummonInfo.ConfirmSummon(); ctx.advance(3); T.eq(heard():find("PLAYER_ENTERING_WORLD"), nil); T.eq(math.abs(zone - from - 0.62) < 0.06, true)
end)
on(BOTH, "a summon that is refused, forgotten or cannot be taken", { delay = 1 }, function(ctx, heard)
    local function travels() heard(); ctx.advance(6); return heard():find("ZONE_CHANGED_NEW_AREA") ~= nil end
    alone(ctx); offer(ctx); C_SummonInfo.CancelSummon(); ctx.settle(); T.eq(result(ctx), "answered"); T.eq(travels(), false); alone(ctx, { combat = true }); offer(ctx); C_SummonInfo.ConfirmSummon(); ctx.advance(2); T.eq(result(ctx), "in-combat"); T.eq(travels(), false)
    alone(ctx, { dead = true }); offer(ctx); C_SummonInfo.ConfirmSummon(); ctx.advance(2); T.eq(result(ctx), "player-dead"); alone(ctx); offer(ctx, { seconds = 5 }); ctx.advance(4.7); C_SummonInfo.ConfirmSummon(); ctx.advance(2); T.eq(result(ctx), "expired"); T.eq(travels(), false)
    offer(ctx); ctx.server.plan("summonanswer", { fail = "no-summon" }); C_SummonInfo.ConfirmSummon(); ctx.advance(2); T.eq(result(ctx), "no-summon"); T.eq(travels(), false); T.raises(function() ctx.server.happen("summon", {}) end, "needs by")
end)

on(BOTH, "a duel ends with a death by someone else and with a far summon", { delay = 0.1 }, function(ctx, heard)
    local function fight() alone(ctx); ctx.server.act("Ann", "duelask"); ctx.settle(); AcceptDuel(); ctx.advance(5); heard() end
    fight(); ctx.server.happen("death"); ctx.settle(); T.eq(heard(), "DUEL_FINISHED"); T.eq(ctx.state().duel, nil); ctx.advance(1); ctx.server.act("Ann", "duelcancel"); T.eq(result(ctx), "no-duel")
    alone(ctx); heard(); ctx.server.happen("death"); ctx.settle(); T.eq(heard(), "")
    fight(); offer(ctx, { far = false }); C_SummonInfo.ConfirmSummon(); ctx.advance(3); T.eq(heard():find("DUEL_FINISHED"), nil)
    for _, pending in ipairs({ false, true }) do
        if pending then alone(ctx); ctx.server.act("Ann", "duelask"); ctx.settle(); heard() end
        offer(ctx); C_SummonInfo.ConfirmSummon(); ctx.advance(6); T.eq(heard():find("DUEL_FINISHED | " .. DUEL_WINNER_RETREAT:format("Ann", "Me"), 1, true) ~= nil, true)
    end
    ctx.server.act("Ann", "duelask"); ctx.settle(); ctx.state({ duel = false }); T.eq(ctx.server.act("Ben", "duelask"), "asked")
end)

-- ===== battleground =====
local function gulch(ctx, more)
    local rows = { { id = 12, battlegroundID = 2, name = "Gulch", mapID = 1460, minLevel = 10, maxLevel = 29, teamSize = 10, instances = { 21 } }, { id = 13, battlegroundID = 3, name = "Basin", minLevel = 20, maxLevel = 60, teamSize = 15 },
        { id = 14, battlegroundID = 1, name = "Valley", minLevel = 51, maxLevel = 60, teamSize = 40 }, { id = 15, battlegroundID = 4, name = "Isle", minLevel = 1, maxLevel = 60, teamSize = 2 }, { id = 16, battlegroundID = 5, name = "Eye", minLevel = 1, maxLevel = 60 } }
    ctx.character({ pvp = { battlegrounds = rows, queueLimit = more } }); ctx.settle()
end
local function join(id, group) return function() C_PvP.JoinBattlefield(id, group) end end
local function status(slot) return (GetBattlefieldStatus(slot)) end
on(BOTH, "a battleground: queue, invitation, enter, leave", { delay = 1 }, function(ctx, heard, client, see)
    alone(ctx); gulch(ctx); local at; see("UPDATE_BATTLEFIELD_STATUS", function(slot) at = status(slot) end); ask(ctx, heard, join(2), "queued", "UPDATE_BATTLEFIELD_STATUS:1"); T.eq(at, "queued"); ask(ctx, heard, join(2), "already-queued")
    ask(ctx, heard, function() AcceptBattlefieldPort(1, true) end, "no-invitation"); happen(ctx, "bginvite", { slot = 2 }, "not-queued"); ctx.server.happen("bginvite"); T.eq(status(1), "queued"); ctx.settle(); T.eq(result(ctx), "invited"); T.eq(status(1), "confirm"); T.eq(math.abs(GetBattlefieldPortExpiration(1) - (client == "era" and 79 or 89)) <= 1, true); heard()
    AcceptBattlefieldPort(1, true); T.eq(heard(), ""); ctx.settle(); T.eq(result(ctx), "entered"); T.eq(status(1), "active"); T.eq(select(2, IsInInstance()), "pvp"); T.eq(heard(), "UPDATE_BATTLEFIELD_STATUS:1 | PLAYER_LEAVING_WORLD | PLAYER_ENTERING_BATTLEGROUND | PLAYER_ENTERING_WORLD:false | ZONE_CHANGED_NEW_AREA")
    ask(ctx, heard, join(3), "in-battleground"); LeaveBattlefield(); ctx.settle(); T.eq(result(ctx), "left"); T.eq((IsInInstance()), false); T.eq(heard():find("UNIT_AURA") ~= nil, true); ask(ctx, heard, join(3), "deserter", client == "forever" and "!" .. ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS or ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS); LeaveBattlefield(); ctx.settle(); T.eq(result(ctx), "not-in-battleground")
end)
on(BOTH, "an invitation that is refused or forgotten", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); gulch(ctx); join(2)(); ctx.settle(); ask(ctx, heard, function() AcceptBattlefieldPort(1, false) end, "left", "UPDATE_BATTLEFIELD_STATUS:1"); T.eq(status(1), "none"); ask(ctx, heard, function() AcceptBattlefieldPort(1, false) end, "not-queued"); happen(ctx, "bgexpire", nil, "not-invited"); join(2)(); ctx.settle(); happen(ctx, "bgexpire", nil, "not-invited"); ctx.server.happen("bginvite"); happen(ctx, "bgexpire", nil, "removed"); T.eq(status(1), "none")
    join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); heard(); ctx.advance(client == "era" and 76 or 86); T.eq(status(1), "confirm"); ctx.advance(6); T.eq(status(1), "none"); T.eq(heard(), "UPDATE_BATTLEFIELD_STATUS:1"); ask(ctx, heard, function() AcceptBattlefieldPort(1, true) end, "not-queued")
    join(2)(); ctx.settle(); ctx.server.plan("bgenter", { fail = "expired" }); ctx.server.happen("bginvite", { seconds = 30 }); ctx.settle(); heard(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "expired")
end)
on(BOTH, "who may enter: no deserter, nobody above the level, the dead come alive", { delay = 1 }, function(ctx, heard, client)
    local function invited() alone(ctx); gulch(ctx); join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); heard() end
    invited(); ctx.character({ auras = { player = { { name = "Deserter", spellId = 26013, harmful = true } } } }); ctx.settle(); heard(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "deserter"); T.eq(status(1), "none")
    invited(); ctx.character({ player = { name = "Me", level = 30 } }); ctx.settle(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "level-too-high"); T.eq(status(1), "none")
    invited(); ctx.character({ player = { name = "Me", level = 20, dead = true } }); ctx.settle(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "entered"); T.eq(UnitIsDeadOrGhost("player"), false); ctx.character({ instance = false })
    invited(); ctx.character({ location = { mapID = 1, taxi = true } }); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(UnitOnTaxi("player"), false)
    ctx.character({ instance = false }); invited(); alone(ctx, { level = 30 }); ctx.server.plan("bgenter", { drop = true }); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(status(1), "confirm"); ctx.reload(); T.eq(status(1), "none"); alone(ctx); gulch(ctx); invited(); AcceptBattlefieldPort(1, true); ctx.settle()
    ctx.character({ player = { name = "Me", level = 20, combat = true } }); ctx.settle(); LeaveBattlefield(); ctx.settle(); T.eq(result(ctx), "in-combat"); T.eq((IsInInstance()), true)
end)
on(BOTH, "queues that nobody can join", { delay = 1 }, function(ctx, heard)
    alone(ctx); gulch(ctx, 2); ask(ctx, heard, join(9), "unknown-battleground"); ask(ctx, heard, join(1), "no-bracket"); join(2)(); join(3)(); ctx.settle(); T.eq(status(2), "queued"); join(4)(); ctx.settle(); T.eq(result(ctx), "queues-full")
end)
on(BOTH, "a group joins a battleground", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); gulch(ctx); local function fails(want) join(2, true)(); ctx.settle(); T.eq(result(ctx), want) end; fails("not-in-group")
    local function party(leader, ...) ctx.character({ group = false }); ctx.character({ group = { members = { ... }, leader = leader } }); ctx.settle(); heard() end
    party(nil, { name = "Ann", level = 20, leader = true }); fails(client == "forever" and "not-leader" or "queued"); alone(ctx); gulch(ctx)
    party("player", { name = "Ann", level = 20, connected = false }); fails("member-offline"); party("player", { name = "Ann", level = 40 }); fails("mixed-levels"); party("player", { name = "Ann", level = 20 }, { name = "Ben", level = 20 }); join(4, true)(); ctx.settle(); T.eq(result(ctx), "group-too-large")
    heard(); fails("queued"); T.eq(heard(), client == "era" and ERR_GROUP_JOIN_BATTLEGROUND_S:format("Gulch") .. " | UPDATE_BATTLEFIELD_STATUS:1" or "UPDATE_BATTLEFIELD_STATUS:1")
    fails("member-queued"); T.eq(heard(), client == "era" and ERR_BATTLEGROUND_DUPE_QUEUE or "!" .. ERR_BATTLEGROUND_DUPE_QUEUE); gulch(ctx, 1); join(3)(); ctx.settle(); fails("member-queues-full"); ctx.character({ auras = { player = { { name = "Deserter", spellId = 26013 } } } }); fails("member-deserter")
end)

-- ===== group finder =====
local function finder(ctx, more)
    local l = { activities = { [7] = { categoryID = 2, name = "Mine" }, [8] = { categoryID = 3, name = "Keep" } } }; for key, v in pairs(more or {}) do l[key] = v end
    ctx.character({ lfg = l }); ctx.settle()
end
on(BOTH, "a listing: posted, replaced, removed", { delay = 1 }, function(ctx, heard)
    alone(ctx); finder(ctx); ask(ctx, heard, function() C_LFGList.RemoveListing() end, "no-listing"); ask(ctx, heard, function() C_LFGList.CreateListing({ activityIDs = { 7 } }) end, "listed", "LFG_LIST_ACTIVE_ENTRY_UPDATE:true"); T.eq(C_LFGList.HasActiveEntryInfo(), true); T.eq(C_LFGList.GetActiveEntryInfo().activityIDs[1], 7)
    ask(ctx, heard, function() C_LFGList.UpdateListing({ activityIDs = { 8 } }) end, "listed", "LFG_LIST_ACTIVE_ENTRY_UPDATE:false"); T.eq(C_LFGList.GetActiveEntryInfo().activityIDs[1], 8); ask(ctx, heard, function() C_LFGList.RemoveListing() end, "removed", "LFG_LIST_ACTIVE_ENTRY_UPDATE:false"); T.eq(C_LFGList.HasActiveEntryInfo(), false)
end)
on(BOTH, "a listing that the server ends", { delay = 1 }, function(ctx, heard)
    alone(ctx); finder(ctx); happen(ctx, "finderend", nil, "no-listing"); local function post() C_LFGList.CreateListing({ activityIDs = { 7 } }); ctx.settle(); heard() end
    post(); happen(ctx, "finderend", nil, "removed"); ctx.settle(); T.eq(heard(), "LFG_LIST_ENTRY_EXPIRED_TIMEOUT | LFG_LIST_ACTIVE_ENTRY_UPDATE:false"); post(); ctx.server.happen("finderend"); C_LFGList.UpdateListing({ activityIDs = { 8 } }); ctx.settle(); T.eq(result(ctx), "no-listing"); T.eq(C_LFGList.HasActiveEntryInfo(), false); T.raises(function() ctx.server.happen("finderend", { reason = "x" }) end, "timeout or full")
    ctx.character({ group = { leader = "player", members = { { name = "Ann" }, { name = "Ben" }, { name = "Cat" } } } }); ctx.settle(); post(); C_PartyInfo.InviteUnit("Dan"); ctx.settle(); ctx.server.act("Dan", "groupanswer", { answer = "yes", unit = { name = "Dan" } }); ctx.settle(); T.eq(heard():find("LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS", 1, true) ~= nil, true); T.eq(C_LFGList.HasActiveEntryInfo(), false)
end)
on(BOTH, "a search finds the listings of other players", { delay = 1 }, function(ctx, heard)
    alone(ctx); finder(ctx); T.eq(ctx.server.act("Ann", "finderlist", { activities = { 7 }, name = "Go" }), "listed"); ctx.server.act("Ben", "finderlist", { activities = { 8 } }); ctx.server.act("Orc", "finderlist", { activities = { 7 }, otherFaction = true }); ctx.settle(); heard()
    ask(ctx, heard, function() C_LFGList.Search(2, 0) end, "found", "LFG_LIST_SEARCH_RESULTS_RECEIVED"); local _, ids = C_LFGList.GetSearchResults(); T.eq(#ids, 1); T.eq(C_LFGList.GetSearchResultInfo(ids[1]).leaderName, "Ann"); T.eq(ctx.server.act("Zed", "finderremove"), "no-listing"); C_LFGList.Search(2, 0, nil, nil, false, nil, { 8 }); ctx.settle(); T.eq(#ctx.character().lfg.results, 1); C_LFGList.Search(2, 0); ctx.settle(); _, ids = C_LFGList.GetSearchResults(); T.eq(#ids, 1); heard()
    ctx.server.act("Ann", "finderremove"); T.eq(C_LFGList.GetSearchResultInfo(ids[1]).isDelisted, false); ctx.settle(); T.eq(heard(), "LFG_LIST_SEARCH_RESULT_UPDATED:" .. ids[1]); T.eq(C_LFGList.GetSearchResultInfo(ids[1]).isDelisted, true); C_LFGList.Search(2, 0); ctx.settle(); _, ids = C_LFGList.GetSearchResults(); T.eq(#ids, 0)
    ctx.server.plan("findersearch", { fail = "failed" }); ask(ctx, heard, function() C_LFGList.Search(2, 0) end, "failed", "LFG_LIST_SEARCH_FAILED")
end)

on(BOTH, "what the test sets is known to the server", { delay = 1 }, function(ctx, heard, client)
    alone(ctx); finder(ctx, { activeEntry = { activityIDs = { 7 } } }); ask(ctx, heard, function() C_LFGList.RemoveListing() end, "removed", "LFG_LIST_ACTIVE_ENTRY_UPDATE:false"); C_LFGList.CreateListing({ activityIDs = { 7 } }); ctx.settle(); finder(ctx, { activeEntry = false }); T.eq(C_LFGList.HasActiveEntryInfo(), false); C_LFGList.RemoveListing(); ctx.settle(); T.eq(result(ctx), "no-listing")
    gulch(ctx); local pvp = ctx.character().pvp; local function queue(rows) ctx.character({ pvp = { battlegrounds = pvp.battlegrounds, queues = rows } }); ctx.settle(); heard() end
    queue({ { status = "queued", queueID = 2, mapName = "Gulch" } }); join(2)(); ctx.settle(); T.eq(result(ctx), "already-queued"); queue({}); join(2)(); ctx.settle(); T.eq(result(ctx), "queued"); queue({ { status = "confirm", queueID = 2, mapName = "Gulch", portSeconds = 20 } }); join(3)(); ctx.settle(); ctx.advance(15); T.eq(status(1), "confirm"); ctx.advance(8); T.eq(status(1), "none")
    ctx.state({ duel = { name = "Ann" } }); ctx.settle(); heard(); ask(ctx, heard, AcceptDuel, "accepted", DUEL_COUNTDOWN:format(3)); ctx.state({ duel = false }); AcceptDuel(); ctx.settle(); T.eq(result(ctx), "no-duel")
    ctx.character({ player = { name = "Me", level = 20, summon = { summoner = "Ann", areaName = "Orgrimmar", timeLeft = 60 } } }); ctx.settle(); C_SummonInfo.ConfirmSummon(); ctx.settle(); T.eq(last(ctx, "summonanswer"), "answered")
end)
on(BOTH, "one battleground at a time, and a queue that the server dropped is free again", { delay = 1 }, function(ctx, heard)
    alone(ctx); gulch(ctx); join(2)(); join(3)(); ctx.settle(); ctx.server.happen("bginvite", { slot = 1 }); ctx.server.happen("bginvite", { slot = 2 }); ctx.settle(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(status(1), "active"); AcceptBattlefieldPort(2, true); ctx.settle(); T.eq(status(1), "none"); T.eq(status(2), "active")
    alone(ctx, { level = 30 }); ctx.character({ instance = false }); gulch(ctx); alone(ctx); join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); alone(ctx, { level = 30 }); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "level-too-high"); alone(ctx); join(2)(); ctx.settle(); T.eq(result(ctx), "queued")
    ctx.server.happen("bginvite", { seconds = 5 }); ctx.settle(); ctx.advance(4.7); AcceptBattlefieldPort(1, true); ctx.advance(2); T.eq(last(ctx, "bgenter"), "expired")
end)
on(BOTH, "a summon ends a flight", { delay = 0.1 }, function(ctx)
    alone(ctx); ctx.character({ location = { mapID = 1, taxi = true } }); T.eq(UnitOnTaxi("player"), true); offer(ctx); C_SummonInfo.ConfirmSummon(); ctx.advance(5); T.eq(UnitOnTaxi("player"), false)
end)

-- ===== what stays =====
on(BOTH, "a reload keeps the queue, the listing and the summon, a logout ends them", { delay = 1 }, function(ctx)
    alone(ctx); gulch(ctx); finder(ctx); join(2)(); C_LFGList.CreateListing({ activityIDs = { 7 } }); ctx.settle(); offer(ctx); ctx.advance(3); local waited = GetBattlefieldTimeWaited(1); T.eq(waited >= 3000 and waited < 5000, true); ctx.reload(); T.eq(status(1), "queued"); T.eq(GetBattlefieldTimeWaited(1) >= waited and GetBattlefieldTimeWaited(1) < waited + 2000, true); T.eq(C_LFGList.HasActiveEntryInfo(), true); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), "Ann")
    T.eq(C_SummonInfo.GetSummonConfirmAreaName(), "Orgrimmar"); ctx.server.act("Ann", "duelask"); ctx.settle(); T.eq(ctx.state().duel.name, "Ann"); ctx.quit(); T.eq(status(1), "none"); T.eq(C_LFGList.HasActiveEntryInfo(), false); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), nil); T.eq(ctx.state().duel, nil); AcceptDuel(); ctx.settle(); T.eq(result(ctx), "no-duel")
end)
on(BOTH, "a reload keeps the battleground and the place of a summon", { delay = 0.1 }, function(ctx)
    alone(ctx); ctx.character({ location = { mapID = 1411, zone = "Durotar" } }); gulch(ctx); join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); ctx.server.plan("bgenter", { drop = true }); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq((IsInInstance()), false); T.eq(ctx.server.act("Ann", "duelask"), "no-dueling-here"); T.eq((IsInInstance()), false); join(3)(); ctx.settle(); T.eq(last(ctx, "bgjoin"), "in-battleground")
    ctx.reload(); T.eq(select(2, IsInInstance()), "pvp"); T.eq(C_Map.GetBestMapForUnit("player"), 1460); T.eq(ctx.server.act("Ann", "duelask"), "no-dueling-here"); join(3)(); ctx.settle(); T.eq(result(ctx), "in-battleground"); ctx.quit(); T.eq(status(1), "active"); T.eq(select(2, IsInInstance()), "pvp")
    ctx.server.plan("bgexit", { drop = true }); LeaveBattlefield(); ctx.settle(); LeaveBattlefield(); ctx.settle(); T.eq(last(ctx, "bgexit"), "not-in-battleground"); ctx.reload(); T.eq((IsInInstance()), false); T.eq(C_Map.GetBestMapForUnit("player"), 1411)
    offer(ctx, { location = { zone = "Orgrimmar" } }); C_SummonInfo.ConfirmSummon(); ctx.advance(5); T.eq(GetRealZoneText(), "Orgrimmar"); ctx.reload(); T.eq(GetRealZoneText(), "Orgrimmar"); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), nil)
end)
on(BOTH, "a reload does not bring back what ended", { delay = 0.1 }, function(ctx)
    alone(ctx); finder(ctx, { activeEntry = { activityIDs = { 7 } } }); C_LFGList.RemoveListing(); ctx.settle(); ctx.state({ duel = { name = "Ann" } }); CancelDuel(); ctx.settle(); ctx.reload(); T.eq(C_LFGList.HasActiveEntryInfo(), false); T.eq(ctx.state().duel, nil)
    gulch(ctx); join(2)(); C_LFGList.CreateListing({ activityIDs = { 7 } }); ctx.settle(); offer(ctx); ctx.server.act("Ann", "duelask"); ctx.settle(); ctx.character({ player = { name = "Me", level = 20 } }); ctx.state({ duel = false }); finder(ctx, { activeEntry = false }); gulch(ctx)
    ctx.reload(); T.eq(status(1), "none"); T.eq(C_LFGList.HasActiveEntryInfo(), false); T.eq(ctx.state().duel, nil); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), nil); T.eq(ctx.server.act("Ben", "duelask"), "asked")
    ctx.settle(); CancelDuel(); ctx.server.act("Ann", "finderlist", { activities = { 7 } }); C_LFGList.Search(2, 0); ctx.settle(); ctx.reload(); T.eq(#(ctx.character().lfg.results or {}), 0)
end)
on(BOTH, "a reload does not stop the way back into the duel", { delay = 0.1 }, function(ctx)
    alone(ctx); ctx.server.act("Ann", "duelask"); ctx.settle(); AcceptDuel(); ctx.advance(5); ctx.server.happen("duelrange", { out = true }); ctx.advance(5); ctx.reload(); T.eq(ctx.state().duel.outOfBounds, true); T.eq(ctx.state().duel.accepted, true); ctx.advance(3); T.eq(ctx.state().duel ~= nil, true); ctx.advance(4); T.eq(ctx.state().duel, nil)
end)
on(BOTH, "Deserter ends after 15 minutes, and a match that is over gives none", { delay = 0.1 }, function(ctx, heard)
    local function inside() join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); AcceptBattlefieldPort(1, true); ctx.settle(); T.eq(result(ctx), "entered") end
    alone(ctx); gulch(ctx); inside(); LeaveBattlefield(); ctx.settle(); ctx.advance(800); ctx.reload(); join(2)(); ctx.settle(); T.eq(result(ctx), "deserter"); heard(); ctx.advance(101); T.eq(#ctx.character().auras.player, 0); inside()
    ctx.server.plan("bgexit", { drop = true }); LeaveBattlefield(); ctx.settle(); join(3)(); ctx.settle(); T.eq(last(ctx, "bgjoin"), "deserter"); alone(ctx); join(3)(); ctx.settle(); T.eq(result(ctx), "queued")
    alone(ctx); gulch(ctx); inside(); local pvp = ctx.character().pvp; pvp.match = { kind = "battleground", state = Enum.PvPMatchState.Complete, winner = 1, duration = 60 }; ctx.character({ pvp = pvp }); T.eq(GetBattlefieldWinner(), 1); LeaveBattlefield(); ctx.settle(); T.eq(result(ctx), "left"); T.eq(#ctx.character().auras.player, 0); ctx.character({ pvp = { battlegrounds = pvp.battlegrounds } }); join(3)(); ctx.settle(); T.eq(result(ctx), "queued")
end)
on(BOTH, "replies that come late or not at all", { delay = 1 }, function(ctx, _, _, see)
    alone(ctx); gulch(ctx); local seen = {}; see("UPDATE_BATTLEFIELD_STATUS", function(slot) seen[#seen + 1] = status(slot) end); ctx.server.plan("bgjoin", { delay = 4 }); join(2)(); ctx.advance(2.2); ctx.server.happen("bginvite"); ctx.advance(6); T.eq(table.concat(seen, " "), "queued confirm")
    finder(ctx); C_LFGList.CreateListing({ activityIDs = { 7 } }); ctx.advance(0.3); ctx.settle(); ctx.server.plan("finderremove", { drop = true }); C_LFGList.RemoveListing(); ctx.settle(); C_LFGList.RemoveListing(); ctx.settle(); T.eq(result(ctx), "no-listing"); ctx.reload(); T.eq(C_LFGList.HasActiveEntryInfo(), false)
end)
on(BOTH, "a new offer replaces the old one, and a refused answer can be given again", { delay = 0.1 }, function(ctx)
    local function mine(left) ctx.character({ player = { name = "Me", level = 20, summon = { summoner = "Ben", areaName = "Camp", timeLeft = left } } }); ctx.settle() end
    alone(ctx); ctx.character({ location = { mapID = 1, zone = "Hill" } }); offer(ctx, { far = false, location = { zone = "Durotar" } }); mine(60); C_SummonInfo.ConfirmSummon(); ctx.advance(5); T.eq(last(ctx, "summonanswer"), "answered"); T.eq(GetRealZoneText(), "Hill"); offer(ctx, { seconds = 5 }); ctx.advance(8); mine(60); C_SummonInfo.ConfirmSummon(); ctx.settle(); T.eq(last(ctx, "summonanswer"), "answered")
    alone(ctx, { combat = true }); offer(ctx); C_SummonInfo.ConfirmSummon(); ctx.settle(); T.eq(result(ctx), "in-combat"); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), "Ann"); C_SummonInfo.CancelSummon(); ctx.settle(); T.eq(result(ctx), "in-combat"); T.eq(C_SummonInfo.GetSummonConfirmSummoner(), "Ann")
end)
on(BOTH, "a listing that the test set ends with a full group, and IDs do not clash", { delay = 0.1 }, function(ctx)
    alone(ctx); ctx.character({ group = { leader = "player", members = { { name = "Ann" }, { name = "Ben" }, { name = "Cat" } } } }); finder(ctx, { activeEntry = { activityIDs = { 7 } }, results = { { searchResultID = 1001, activityIDs = { 7 }, name = "Mine" } } })
    ctx.server.act("Zed", "finderlist", { activities = { 7 } }); C_LFGList.Search(2, 0); ctx.settle(); local ids = select(2, C_LFGList.GetSearchResults()); T.eq(#ids, 2); T.eq(ids[1] ~= ids[2], true); ctx.server.act("Zed", "finderremove"); ctx.settle(); T.eq(C_LFGList.GetSearchResultInfo(1001).isDelisted, false)
    C_PartyInfo.InviteUnit("Dan"); ctx.settle(); ctx.server.act("Dan", "groupanswer", { answer = "yes", unit = { name = "Dan" } }); ctx.settle(); T.eq(C_LFGList.HasActiveEntryInfo(), false)
end)
on(BOTH, "what the test sets in the middle", { delay = 1 }, function(ctx)
    alone(ctx); finder(ctx); ctx.server.act("Ann", "finderlist", { activities = { 7 } }); finder(ctx, { results = { { searchResultID = 1001, activityIDs = { 7 }, name = "Mine" } } }); ctx.server.act("Ann", "finderremove"); ctx.settle(); T.eq(C_LFGList.GetSearchResultInfo(1001).name, "Mine")
    ctx.character({ group = { leader = "player", members = { { name = "Ann" }, { name = "Ben" }, { name = "Cat" } } } }); C_PartyInfo.InviteUnit("Dan"); ctx.settle(); finder(ctx, { activeEntry = { activityIDs = { 7 } } }); ctx.server.act("Dan", "groupanswer", { answer = "yes", unit = { name = "Dan" } }); ctx.settle(); T.eq(C_LFGList.HasActiveEntryInfo(), false)
    alone(ctx); gulch(ctx); ctx.character({ auras = { player = { { name = "Deserter", spellId = 26013, duration = 5, expires = GetTime() + 5 } } } }); join(2)(); ctx.settle(); T.eq(result(ctx), "deserter"); ctx.advance(6); join(2)(); ctx.settle(); T.eq(result(ctx), "queued")
    local pvp = ctx.character().pvp; ctx.character({ pvp = { battlegrounds = pvp.battlegrounds, queues = { { status = "none" } } } }); join(2)(); ctx.settle(); T.eq(result(ctx), "queued"); T.eq(status(1), "queued"); ctx.character({ instance = { type = "pvp", name = "Gulch" } }); join(3)(); ctx.settle(); T.eq(result(ctx), "in-battleground"); LeaveBattlefield(); ctx.settle(); T.eq(result(ctx), "left"); T.eq((IsInInstance()), false)
end)
on(BOTH, "a late refusal does not touch the next queue", { delay = 1 }, function(ctx)
    alone(ctx); gulch(ctx); join(2)(); ctx.settle(); ctx.server.happen("bginvite"); ctx.settle(); alone(ctx, { level = 30 }); ctx.server.plan("bgenter", { delay = 6 }); AcceptBattlefieldPort(1, true); ctx.advance(3.2); join(3)(); ctx.advance(0.7); ctx.character({ money = 5 }); T.eq(last(ctx, "bgenter"), "level-too-high"); T.eq(last(ctx, "bgjoin"), "queued"); ctx.advance(8); T.eq(status(1), "queued")
end)
on(BOTH, "odd arguments", { delay = 0.1 }, function(ctx, _, client)
    alone(ctx); finder(ctx); for _, v in ipairs({ 5, "x", true, { 0 / 0 }, { {} } }) do C_LFGList.Search(2, 0, nil, nil, false, nil, v); ctx.settle(); T.eq(result(ctx), "found") end; rival(ctx); StartDuel(42); ctx.settle(); T.eq(result(ctx), "bad-target"); StartDuel({}); StartDuel("target", false, true); ctx.settle(); T.eq(ctx.state().duel.toTheDeath, client == "era" or nil)
    ctx.server.plan("bgenter", { fail = "deserter" }); AcceptBattlefieldPort(nil, true); ctx.settle(); T.eq(result(ctx), "deserter"); if client == "era" then T.raises(function() ctx.server.plan("bgjoin", { fail = "not-leader" }) end, "not-leader") end
end)
on(BOTH, "a reload keeps the time to answer and the duel", { delay = 1 }, function(ctx)
    alone(ctx); gulch(ctx); join(2)(); ctx.settle(); ctx.server.happen("bginvite", { seconds = 30 }); ctx.settle(); ctx.server.act("Ann", "duelask"); ctx.settle(); ctx.reload(); T.eq(status(1), "confirm"); T.eq(ctx.state().duel and ctx.state().duel.name, "Ann"); AcceptDuel(); ctx.settle(); T.eq(result(ctx), "accepted"); ctx.advance(33); T.eq(status(1), "none")
end)
finish()
