-- The order of the events after a reply of the server, as recorded in the game (#1130). Facts only: event names, times and where they come from.
-- One order is one recording. It is a possible order, not the only one, and it does not say why an event came. An event that the model sends and
-- the recording does not name stays behind the event that the model sends before it, unless M.places says where another recording has it.
--
-- A recorded frame has one time: GetTime() does not change inside a frame. The journal also has the time inside the frame, which is the time
-- that the client worked (up to 50 ms). It is not a wait, so it is not here. The rows of ForeverAPI have no frames and keep each time.
-- events: frames divided by |. Each starts with its time in ms after the first frame of the reply. X*2 is X two times. Each X gets the next event
-- of that name that the model has to tell, such as another bag. When all are told, X tells them again from the first one. What the answer of a
-- stock window adds counts as a repeat. X? is left out when the model has nothing new to tell, such as the
-- message of a second item. BAG_UPDATE? is the update of container -1 (Era: -2) that the game sends after the one of bag 0 only.
-- +X is an event without arguments that the model does not send itself. It comes with the event before it. asked: what the client says at once, before the server knows of the request.
-- rows: scenario, window, first and last position in the timeline of 70862. Its times and the order of its rows are kept as they are.
-- lines: session, first and last line of a published log.
-- from: a key of M.sources. episode: the place in that build's list (tools/test_event_orders.py compares the order with it).
-- The first order of a flow is the default. tools/server-rules/README.md says what each kind of evidence is worth.
local M = {}
-- What is recorded and what is inferred. The times and the order are recorded. A source with frames = "recorded" numbered its frames, and events of one
-- frame have one time here. With frames = "inferred" there are only times, and each time is a step of its own.
-- No source read the game's functions between the events. So what a callback reads is inferred for every source, by one rule:
-- "with-event": money, items, experience, the quest log and the lists of a window change right before the first event that tells of them.
M.visibility = { model = "with-event", evidence = "inferred" }
M.sources = {
    ["forever-71619"] = { kind = "game", build = "1.60.1.71619", at = "tools/clients/journal.json", frames = "recorded" },
    ["era-71313"] = { kind = "game", build = "1.15.9.71313", at = "tools/clients/journal.json", frames = "recorded" },
    -- An earlier build of the same client. Only event names and times were taken, from a file that others recorded and published.
    ["forever-70862"] = { kind = "earlier build", build = "1.60.1.70862",
        at = "ForeverAPI commit d7ba56e51d12ad74b18ef3b1cc80ac855ce75427, dumps/1.60.1.70862/timeline_20261108-200900.json.gz", frames = "inferred" },
    -- Logs of an addon's own tests, published with it. Only event names, times and line numbers were taken.
    ["era-70003"] = { kind = "earlier build", build = "1.15.9.70003",
        at = "LibClassicSwingTimerAPI commit 4312a585eaa12c036d784d27f915f1ab6232002a, docs/evidence/SwingTestLog-classic-era-2026-10-02.lua", frames = "inferred" },
    ["forever-70170"] = { kind = "earlier build", build = "1.60.1.70170",
        at = "LibClassicSwingTimerAPI commit 4312a585eaa12c036d784d27f915f1ab6232002a, docs/evidence/SwingTestLog-forever-2026-10-02.lua", frames = "inferred" },
    ["forever-70235"] = { kind = "earlier build", build = "1.60.1.70235",
        at = "LibClassicSwingTimerAPI commit 4312a585eaa12c036d784d27f915f1ab6232002a, docs/evidence/SwingTestLog-forever-2026-10-06.lua", frames = "inferred" },
    -- Observations of two players on both sides of a trade, published in the comments of an addon's tests. Only event names and times were taken.
    -- The published sample is of builds 70938, 70959 and 71037. It does not say which of them a trade is from.
    ["forever-wuber"] = { kind = "earlier build", build = "1.60.1.70938-71037",
        at = "WuberAddon/wuber commit 922acd6a4506807cd0964c3232270ba63cd9964b, tests/rec/real_trade_test.lua", frames = "inferred" },
    ["forever-wuber-group"] = { kind = "earlier build", build = "1.60.1.70938-71037",
        at = "WuberAddon/wuber commit 922acd6a4506807cd0964c3232270ba63cd9964b, tests/rec/real_group_test.lua", frames = "inferred" },
    ["forever-wuber-invite"] = { kind = "earlier build", build = "1.60.1.70938-71037",
        at = "WuberAddon/wuber commit 922acd6a4506807cd0964c3232270ba63cd9964b, tests/rec/real_invite_test.lua", frames = "inferred" },
    -- 14 accepted summons. Lines 5 to 11 give the time from the call of ConfirmSummon to each event. Only line 11 gives both events of one far summon.
    ["forever-wuber-summon"] = { kind = "earlier build", build = "1.60.1.70938-71037",
        at = "WuberAddon/wuber commit 922acd6a4506807cd0964c3232270ba63cd9964b, tests/rec/real_summon_test.lua", frames = "inferred" },
    inferred = { kind = "inferred", build = "none", at = "no recording", frames = "inferred" },
}
M.orders = {
    forever = {
        -- The end of a trade. The one who accepted last hears of the money a little later than the other. Every one of the eight finished trades closed twice.
        tradeaccept = {
            { name = "accepted-last", from = "forever-wuber", lines = { 2, 30, 32 }, events = "0 TRADE_CLOSED*2 | 253 PLAYER_MONEY" },
            { name = "accepted-first", from = "forever-wuber", lines = { 1, 31, 33 }, events = "0 TRADE_CLOSED*2 | 219 PLAYER_MONEY" },
        },
        -- The player's own group ends. In 18 of 20 exits the empty roster came 37 to 157 ms before the line, in the other two with it or 50 ms later.
        -- CANCEL_SUMMON came with the line each time, also without a summon. Both examples are of a removal. The source says it of every kind of exit.
        groupleave = {
            { name = "roster-first", from = "forever-wuber-group", lines = { 1, 45, 46 }, events = "0 GROUP_ROSTER_UPDATE | 150 CHAT_MSG_SYSTEM +CANCEL_SUMMON" },
            { name = "line-first", from = "forever-wuber-group", lines = { 2, 47, 48 }, events = "0 CHAT_MSG_SYSTEM +CANCEL_SUMMON | 50 GROUP_ROSTER_UPDATE" },
        },
        groupremove = {
            { name = "roster-first", from = "forever-wuber-group", lines = { 1, 45, 46 }, events = "0 GROUP_ROSTER_UPDATE | 150 CHAT_MSG_SYSTEM +CANCEL_SUMMON" },
            { name = "line-first", from = "forever-wuber-group", lines = { 2, 47, 48 }, events = "0 CHAT_MSG_SYSTEM +CANCEL_SUMMON | 50 GROUP_ROSTER_UPDATE" },
        },
        -- The arrival after an accepted summon. Within one zone (a city and the zone around it) the world does not load again.
        -- The far example is Undercity to Orgrimmar. In the other far ones the zone came 240 to 2730 ms after the world.
        summonarrive = {
            { name = "far", from = "forever-wuber-summon", lines = { 1, 11, 11 }, events = "0 PLAYER_ENTERING_WORLD | 620 ZONE_CHANGED_NEW_AREA" },
            { name = "near", from = "forever-wuber-summon", lines = { 2, 7, 7 }, events = "0 ZONE_CHANGED_NEW_AREA" },
        },
        -- The one who is invited: 41 of 41.
        groupinvite = {
            { name = "request-first", from = "forever-wuber-invite", lines = { 1, 20, 24 }, events = "0 PARTY_INVITE_REQUEST CHAT_MSG_SYSTEM" },
        },
        -- One cancelled trade, seen from both sides. The source does not say who cancelled. The money did not change.
        tradeclose = {
            { name = "all-together", from = "forever-wuber", lines = { 3, 90, 90 }, events = "0 PLAYER_MONEY TRADE_REQUEST_CANCEL TRADE_CLOSED*2" },
            { name = "closed-first", from = "forever-wuber", lines = { 4, 91, 92 }, events = "0 TRADE_CLOSED*2 | 107 PLAYER_MONEY TRADE_REQUEST_CANCEL" },
        },
        -- The events of the start and of the result share a frame with UNIT_SPELLCAST_SENT in every complete recording. The recordings do not say which key press they answer.
        cast = {
            { name = "sent-with-result", from = "forever-71619", episode = 144, events = "0 UNIT_SPELLCAST_SENT CURRENT_SPELL_CAST_CHANGED UNIT_SPELLCAST_SUCCEEDED CURRENT_SPELL_CAST_CHANGED UNIT_POWER_UPDATE? ACTIONBAR_UPDATE_COOLDOWN +ACTIONBAR_UPDATE_STATE SPELL_UPDATE_COOLDOWN*2" },
        },
        caststart = {
            { name = "sent-with-start", from = "forever-71619", episode = 181, events = "0 UNIT_SPELLCAST_SENT UNIT_SPELLCAST_START CURRENT_SPELL_CAST_CHANGED ACTIONBAR_UPDATE_COOLDOWN +ACTIONBAR_UPDATE_STATE SPELL_UPDATE_COOLDOWN" },
        },
        castend = {
            { name = "succeeded-stop", from = "forever-71619", episode = 154, events = "0 UNIT_SPELLCAST_SUCCEEDED UNIT_SPELLCAST_STOP ACTIONBAR_UPDATE_COOLDOWN +ACTIONBAR_UPDATE_STATE" },
            { name = "power-first", from = "forever-71619", episode = 331, events = "0 UNIT_SPELLCAST_SUCCEEDED UNIT_SPELLCAST_STOP CURRENT_SPELL_CAST_CHANGED UNIT_POWER_UPDATE? ACTIONBAR_UPDATE_COOLDOWN +ACTIONBAR_UPDATE_STATE SPELL_UPDATE_COOLDOWN" },
        },
        hit = {
            { name = "delayed-health", from = "forever-71619", episode = 330, events = "0 UNIT_SPELLCAST_DELAYED? UNIT_HEALTH" },
        },
        kill = {
            { name = "experience-at-once", from = "forever-71619", episode = 331, events = "0 UNIT_DIED CHAT_MSG_COMBAT_XP_GAIN PLAYER_XP_UPDATE" },
            { name = "experience-141ms", from = "forever-70862", rows = { "boss end", 1, 150, 232 },
                events = "0 CHAT_MSG_COMBAT_XP_GAIN | 13 UNIT_DIED | 24 CHAT_MSG_COMBAT_FACTION_CHANGE COMBAT_TEXT_UPDATE FACTION_STANDING_CHANGED UPDATE_FACTION | 141 PLAYER_XP_UPDATE*2" },
            { name = "died-after-reputation", from = "forever-70862", rows = { "boss end", 3, 171, 208 },
                events = "0 CHAT_MSG_COMBAT_XP_GAIN | 19 CHAT_MSG_COMBAT_FACTION_CHANGE COMBAT_TEXT_UPDATE FACTION_STANDING_CHANGED UPDATE_FACTION UNIT_DIED | 22 PLAYER_XP_UPDATE" },
            { name = "level-before-experience", from = "forever-70862", rows = { "level up", 2, 38, 132 },
                events = "0 CHAT_MSG_COMBAT_XP_GAIN | 7 PLAYER_LEVEL_UP | 107 PLAYER_LEVEL_CHANGED UNIT_LEVEL | 108 PLAYER_XP_UPDATE*2" },
        },
        interrupt = {
            { name = "interrupted-stop-repeated", from = "forever-70235", lines = { 11, 1919, 1922 }, events = "0 UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_STOP UNIT_SPELLCAST_INTERRUPTED*2" },
            { name = "interrupted-again-200ms", from = "forever-70235", lines = { 13, 3473, 3477 }, events = "0 UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_STOP | 200 UNIT_SPELLCAST_INTERRUPTED*3" },
        },
        buy = {
            { name = "goods-first", from = "forever-71619", episode = 270, events = "0 CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED BAG_UPDATE PLAYER_MONEY BAG_UPDATE_DELAYED" },
            { name = "money-first", from = "forever-71619", episode = 206, events = "0 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED BAG_UPDATE_DELAYED" },
            { name = "money-late", from = "forever-71619", episode = 274, events = "0 BAG_UPDATE CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED BAG_UPDATE_DELAYED | 103 PLAYER_MONEY" },
        },
        sell = {
            { name = "money-first", from = "forever-71619", episode = 436, events = "0 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "bag-first", from = "forever-71619", episode = 429, events = "0 BAG_UPDATE PLAYER_MONEY BAG_UPDATE_DELAYED" },
            { name = "update-soon", from = "forever-70862", rows = { "vendor open", 2, 82, 94 },
                events = "0 PLAYER_MONEY | 1 MERCHANT_UPDATE | 3 BAG_UPDATE | 5 BAG_UPDATE_DELAYED" },
            { name = "update-between", from = "forever-70862", rows = { "vendor open", 2, 96, 108 },
                events = "0 PLAYER_MONEY | 3 BAG_UPDATE | 5 BAG_UPDATE MERCHANT_UPDATE | 7 BAG_UPDATE_DELAYED" },
            { name = "update-after", from = "forever-70862", rows = { "vendor open", 2, 122, 134 },
                events = "0 PLAYER_MONEY | 3 BAG_UPDATE | 4 BAG_UPDATE | 5 MERCHANT_UPDATE | 7 BAG_UPDATE_DELAYED" },
        },
        buyback = {
            { name = "money-first", from = "forever-71619", episode = 376, events = "0 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "bag-first", from = "forever-71619", episode = 287, events = "0 BAG_UPDATE PLAYER_MONEY BAG_UPDATE_DELAYED" },
        },
        repair = {
            { name = "money-between", from = "forever-70862", rows = { "vendor open", 3, 169, 186 },
                events = "0 UPDATE_INVENTORY_DURABILITY*7 PLAYER_MONEY UPDATE_INVENTORY_DURABILITY*2 | 1 UPDATE_INVENTORY_DURABILITY*8" },
        },
        train = {
            { name = "money-between", from = "forever-71619", episode = 396, events = "0 TRAINER_UPDATE*2 PLAYER_MONEY TRAINER_UPDATE +SPELLS_CHANGED" },
            { name = "money-late", from = "forever-71619", episode = 381, events = "0 TRAINER_UPDATE +SPELLS_CHANGED | 129 TRAINER_UPDATE PLAYER_MONEY TRAINER_UPDATE*3" },
        },
        mailtake = {
            { name = "bags-late", from = "forever-71619", episode = 228, events = "0 MAIL_INBOX_UPDATE MAIL_SUCCESS CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED | 157 BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "bags-45ms", from = "forever-70862", rows = { "mailbox open", 3, 104, 111 },
                events = "0 MAIL_INBOX_UPDATE MAIL_SUCCESS ITEM_PUSH CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED | 45 BAG_UPDATE | 46 BAG_UPDATE | 47 BAG_UPDATE_DELAYED" },
            { name = "bags-2ms", from = "forever-70862", rows = { "mailbox open", 3, 117, 124 },
                events = "0 MAIL_INBOX_UPDATE MAIL_SUCCESS ITEM_PUSH CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED | 2 BAG_UPDATE | 3 BAG_UPDATE | 4 BAG_UPDATE_DELAYED" },
        },
        mailsend = {
            { name = "money-late", from = "forever-71619", episode = 234, events = "0 MAIL_SEND_SUCCESS +MAIL_SUCCESS | 189 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "together", from = "forever-71619", episode = 190, events = "0 MAIL_SEND_SUCCESS +MAIL_SUCCESS PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
        },
        questreward = {
            { name = "experience-late", from = "forever-71619", episode = 394, events = "0 QUEST_TURNED_IN | 42 QUEST_LOG_UPDATE | 143 PLAYER_XP_UPDATE BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED QUEST_LOG_UPDATE | 151 QUEST_REMOVED QUEST_LOG_UPDATE | 204 QUEST_FINISHED*2" },
            { name = "experience-first", from = "forever-71619", episode = 357, events = "0 PLAYER_XP_UPDATE BAG_UPDATE BAG_UPDATE? CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED QUEST_TURNED_IN BAG_UPDATE_DELAYED QUEST_LOG_UPDATE | 19 QUEST_REMOVED QUEST_LOG_UPDATE | 114 BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED | 198 QUEST_FINISHED*2" },
            { name = "finished-first", from = "forever-71619", episode = 121, events = "0 QUEST_TURNED_IN QUEST_FINISHED*2 | 59 PLAYER_MONEY QUEST_LOG_UPDATE | 93 QUEST_REMOVED QUEST_LOG_UPDATE | 226 BAG_UPDATE BAG_UPDATE_DELAYED" },
            { name = "finished-between", from = "forever-70862", rows = { "quest turned in", 1, 120, 217 },
                events = "0 QUEST_TURNED_IN | 96 ITEM_PUSH CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED | 97 ITEM_PUSH? CHAT_MSG_LOOT? | 100 BAG_UPDATE | 101 BAG_UPDATE_DELAYED | 190 QUEST_FINISHED*2 | 258 BAG_UPDATE | 259 BAG_UPDATE | 260 PLAYER_MONEY PLAYER_XP_UPDATE | 262 BAG_UPDATE_DELAYED QUEST_LOG_UPDATE | 264 QUEST_REMOVED | 270 QUEST_LOG_UPDATE" },
            { name = "removed-first", from = "forever-70862", rows = { "quest turned in", 3, 33, 79 },
                events = "0 PLAYER_MONEY PLAYER_XP_UPDATE | 4 QUEST_LOG_UPDATE | 5 QUEST_REMOVED | 10 QUEST_LOG_UPDATE | 63 BAG_UPDATE | 65 BAG_UPDATE BAG_UPDATE_DELAYED | 134 QUEST_TURNED_IN | 144 QUEST_FINISHED*2 | 184 ITEM_PUSH CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? | 185 CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED | 187 BAG_UPDATE | 188 BAG_UPDATE | 189 BAG_UPDATE_DELAYED" },
            { name = "removed-just-before", from = "forever-70862", rows = { "quest turned in", 2, 165, 206 },
                events = "0 PLAYER_MONEY PLAYER_XP_UPDATE | 2 BAG_UPDATE | 3 BAG_UPDATE | 4 BAG_UPDATE | 5 BAG_UPDATE | 6 BAG_UPDATE_DELAYED | 7 QUEST_LOG_UPDATE | 8 QUEST_REMOVED | 13 QUEST_LOG_UPDATE | 28 BAG_UPDATE ITEM_PUSH | 29 CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? | 30 CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED ITEM_PUSH? CHAT_MSG_LOOT? +BAG_NEW_ITEMS_UPDATED | 32 QUEST_TURNED_IN | 33 QUEST_FINISHED*2 | 34 BAG_UPDATE_DELAYED" },
        },
        questaccept = {
            { name = "log-first", from = "forever-71619", episode = 151, asked = "QUEST_FINISHED*2", events = "0 QUEST_ACCEPTED QUEST_LOG_UPDATE" },
        },
        loot = {
            { name = "slot-first", from = "forever-71619", episode = 336, events = "0 LOOT_SLOT_CLEARED*2 CHAT_MSG_LOOT | 119 BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "window-closes", from = "forever-71619", episode = 327, events = "0 LOOT_SLOT_CLEARED LOOT_CLOSED*2 | 58 BAG_UPDATE BAG_UPDATE? CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED BAG_UPDATE_DELAYED" },
            { name = "money", from = "forever-71619", episode = 52, events = "0 LOOT_SLOT_CLEARED*2 | 218 PLAYER_MONEY" },
            { name = "window-closes-40ms", from = "forever-70862", rows = { "loot window", 1, 10, 17 },
                events = "0 LOOT_SLOT_CLEARED LOOT_CLOSED*2 | 40 ITEM_PUSH | 41 CHAT_MSG_LOOT +BAG_NEW_ITEMS_UPDATED | 43 BAG_UPDATE | 44 BAG_UPDATE_DELAYED" },
        },
        death = {
            { name = "dead-once", from = "forever-70170", lines = { 2, 79, 84 }, events = "0 PLAYER_DEAD" },
        },
        release = {
            { name = "released", from = "forever-71619", episode = 278, events = "0 PLAYER_ALIVE PLAYER_FLAGS_CHANGED*2 UNIT_HEALTH" },
        },
        corpse = {
            { name = "revived", from = "forever-71619", episode = 279, events = "0 PLAYER_FLAGS_CHANGED PLAYER_UNGHOST UNIT_HEALTH" },
        },
        taxi = {
            { name = "money-last", from = "forever-71619", episode = 275, events = "0 PLAYER_CONTROL_LOST PLAYER_MONEY" },
        },
    },
    era = {
        -- No recorded kill of this client gave reputation. The events of it stay behind the event that the model sends before them.
        kill = {
            { name = "experience-101ms", from = "era-71313", episode = 57, events = "0 CHAT_MSG_COMBAT_XP_GAIN UNIT_DIED | 101 PLAYER_XP_UPDATE" },
            { name = "level-89ms", from = "era-71313", episode = 70, events = "0 CHAT_MSG_COMBAT_XP_GAIN PLAYER_LEVEL_UP | 89 UNIT_DIED PLAYER_LEVEL_CHANGED UNIT_LEVEL PLAYER_XP_UPDATE*2" },
        },
        death = {
            { name = "dead-once", from = "era-70003", lines = { 2, 870, 878 }, events = "0 PLAYER_DEAD" },
            { name = "dead-twice-584ms", from = "era-70003", lines = { 8, 1315, 1325 }, events = "0 PLAYER_DEAD | 584 PLAYER_DEAD" },
            { name = "dead-twice-779ms", from = "era-70003", lines = { 10, 1504, 1514 }, events = "0 PLAYER_DEAD | 779 PLAYER_DEAD" },
        },
        release = {
            { name = "released", from = "era-71313", episode = 135, events = "0 PLAYER_ALIVE PLAYER_FLAGS_CHANGED*2 UNIT_HEALTH" },
        },
        corpse = {
            { name = "revived", from = "era-71313", episode = 136, events = "0 PLAYER_FLAGS_CHANGED PLAYER_UNGHOST UNIT_HEALTH" },
        },
        cast = {
            { name = "sent-with-result", from = "era-71313", episode = 51, events = "0 UNIT_SPELLCAST_SENT CURRENT_SPELL_CAST_CHANGED UNIT_POWER_UPDATE UNIT_SPELLCAST_SUCCEEDED CURRENT_SPELL_CAST_CHANGED UNIT_POWER_UPDATE ACTIONBAR_UPDATE_COOLDOWN +ACTIONBAR_UPDATE_STATE SPELL_UPDATE_COOLDOWN" },
        },
        buy = {
            { name = "goods-late", from = "era-71313", episode = 115, events = "0 CHAT_MSG_LOOT | 397 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
            { name = "goods-234ms", from = "era-71313", episode = 119, events = "0 CHAT_MSG_LOOT | 234 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
        },
        repair = {
            { name = "money-first", from = "era-71313", episode = 121, events = "0 PLAYER_MONEY UPDATE_INVENTORY_DURABILITY*3" },
        },
        train = {
            { name = "money-66ms", from = "era-71313", episode = 114, events = "0 TRAINER_UPDATE +SPELLS_CHANGED | 66 TRAINER_UPDATE PLAYER_MONEY TRAINER_UPDATE" },
        },
        loot = {
            { name = "bag-first", from = "era-71313", episode = 9, events = "0 BAG_UPDATE BAG_UPDATE? LOOT_SLOT_CLEARED LOOT_CLOSED*2 CHAT_MSG_LOOT BAG_UPDATE_DELAYED" },
            { name = "window-closes", from = "era-71313", episode = 62, events = "0 LOOT_SLOT_CLEARED LOOT_CLOSED*2 | 40 BAG_UPDATE BAG_UPDATE? CHAT_MSG_LOOT BAG_UPDATE_DELAYED" },
            { name = "money-closes", from = "era-71313", episode = 63, events = "0 LOOT_SLOT_CLEARED LOOT_CLOSED*2 PLAYER_MONEY" },
        },
        sell = {
            -- The second reply of the episode: one item was locked before it. The first reply has four pairs, because it answers several sales.
            { name = "money-first", from = "era-71313", episode = 18, events = "0 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
        },
        buyback = {
            { name = "money-first", from = "era-71313", episode = 19, events = "0 PLAYER_MONEY BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED" },
        },
        questreward = {
            { name = "removed-last", from = "era-71313", episode = 25, events = "0 QUEST_TURNED_IN QUEST_FINISHED CHAT_MSG_LOOT | 185 BAG_UPDATE BAG_UPDATE? QUEST_REMOVED PLAYER_XP_UPDATE BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED QUEST_LOG_UPDATE" },
            { name = "removed-before-goods", from = "era-71313", episode = 132, events = "0 QUEST_TURNED_IN QUEST_FINISHED CHAT_MSG_LOOT | 233 QUEST_REMOVED PLAYER_XP_UPDATE BAG_UPDATE BAG_UPDATE? BAG_UPDATE_DELAYED QUEST_LOG_UPDATE" },
            { name = "finished-between", from = "era-71313", episode = 92, events = "0 QUEST_TURNED_IN | 191 QUEST_FINISHED | 366 QUEST_REMOVED PLAYER_MONEY PLAYER_XP_UPDATE QUEST_LOG_UPDATE | 382 QUEST_LOG_UPDATE" },
        },
        questaccept = {
            { name = "log-late", from = "era-71313", episode = 89, asked = "QUEST_FINISHED", events = "0 QUEST_ACCEPTED QUEST_LOG_UPDATE" },
        },
    },
}
-- Where another recording has an event that the recording of the order does not name. In the order of the list.
M.places = {
    forever = {
        { event = "MERCHANT_UPDATE", after = "PLAYER_MONEY", from = "forever-70862" },
        { event = "ITEM_PUSH", before = "BAG_UPDATE", from = "forever-70862" },
        { event = "PLAYER_MONEY", before = "PLAYER_XP_UPDATE", from = "forever-70862" },
        { event = "PLAYER_XP_UPDATE", after = "PLAYER_MONEY", from = "forever-70862" },
        { event = "PLAYER_LEVEL_UP", before = "PLAYER_XP_UPDATE", from = "forever-70862" },
        { event = "PLAYER_LEVEL_CHANGED", before = "PLAYER_XP_UPDATE", from = "forever-70862" },
        { event = "UNIT_LEVEL", before = "PLAYER_XP_UPDATE", from = "forever-70862" },
        { event = "GROUP_LEFT", before = "GROUP_ROSTER_UPDATE", from = "forever-wuber-group" },
        { event = "CHANNEL_UI_UPDATE", before = "GROUP_ROSTER_UPDATE", from = "forever-wuber-group" },
    },
    era = {
        { event = "PLAYER_MONEY", before = "PLAYER_XP_UPDATE", from = "era-71313" }, -- episode 92
        { event = "PLAYER_LEVEL_UP", after = "CHAT_MSG_COMBAT_XP_GAIN", from = "era-71313" }, -- episode 70, also the next three
        { event = "PLAYER_LEVEL_UP", before = "PLAYER_XP_UPDATE", from = "era-71313" }, -- when the order does not name the message
        { event = "PLAYER_LEVEL_CHANGED", before = "PLAYER_XP_UPDATE", from = "era-71313" },
        { event = "UNIT_LEVEL", before = "PLAYER_XP_UPDATE", from = "era-71313" },
        { event = "MERCHANT_UPDATE", after = "BAG_UPDATE_DELAYED", from = "inferred" }, -- the journal does not listen to it
    },
}

-- "0 A B*2 | 9 +C" as { { at = 0, { event = "A", times = 1 }, { event = "B", times = 2 } }, { at = 9, { event = "C", times = 1, added = true } } }
function M.parse(text)
    local frames = {}
    for part in (text .. "|"):gmatch("([^|]*)|") do
        local at, rest = part:match("^%s*(%d+)%s+(.-)%s*$")
        if not at then error("no time in the frame: " .. part, 0) end
        local frame = { at = tonumber(at) }
        for word in rest:gmatch("%S+") do
            local added, event, times, optional = word:match("^(%+?)([%u_]+)%*?(%d*)(%??)$")
            if not event then error("not an event: " .. word, 0) end
            frame[#frame + 1] = { event = event, times = tonumber(times) or 1, added = added == "+", optional = optional == "?" }
        end
        frames[#frames + 1] = frame
    end
    return frames
end
-- The first frame from index i that names an event, and the step. A place of M.places counts when the order does not name it.
function M.find(client, frames, event, i)
    for n = i or 1, #frames do
        for at, step in ipairs(frames[n]) do if step.event == event then return n, at, step end end
    end
end
function M.frameOf(client, frames, event)
    local n = event and M.find(client, frames, event)
    if n or not event then return n or 1 end
    for _, p in ipairs(M.places[client]) do
        if p.event == event then
            n = M.find(client, frames, p.after or p.before)
            if n then return n end
        end
    end
    return 1
end
-- The events that the model sent just now get their places in the frames from index i on. frames.told holds each event of a name so far, with
-- done = true when the client heard it. step.sent is what a step tells: { event =, again = true for a repeat }.
function M.add(client, frames, i, heard, asked)
    local silent, seen, previous = {}, {}, nil
    frames.told = frames.told or {}
    for word in (asked or ""):gmatch("[%u_]+") do silent[word] = true end
    for _, e in ipairs(heard) do
        local event = e[1]
        if not silent[event] then
            frames.told[event] = frames.told[event] or {}
            table.insert(frames.told[event], e)
            if not seen[event] and not M.find(client, frames, event, i) then
                local n, at
                for _, p in ipairs(M.places[client]) do
                    if p.event == event then
                        n, at = M.find(client, frames, p.after or p.before, i)
                        if n then at = p.after and at + 1 or at break end
                    end
                end
                if not n and previous then n, at = M.find(client, frames, previous, i); at = at + 1 end
                table.insert(frames[n or i], n and at or 1, { event = event, times = 1 })
            end
            seen[event], previous = true, event
        end
    end
    for event in pairs(seen) do
        local all, new, again, last = frames.told[event], {}, 0, nil
        for _, e in ipairs(all) do if not e.done then new[#new + 1] = e end end
        local function companion(e) return event == "BAG_UPDATE" and e[2] < 0 end
        for n = i, #frames do
            for _, step in ipairs(frames[n]) do
                if step.event == event then
                    step.sent = {}
                    for _ = 1, step.times do
                        local e, repeated = new[1], false
                        if not e then e, repeated = all[again % #all + 1], true end
                        if not step.optional or companion(e) or event ~= "BAG_UPDATE" and not repeated then
                            if repeated then again = again + 1 else table.remove(new, 1) end
                            table.insert(step.sent, { event = e, again = repeated })
                            last = step
                        end
                    end
                    last = last or step
                end
            end
        end
        for _, e in ipairs(new) do table.insert(last.sent, { event = e }) end -- more than the recording had
    end
end
return M
