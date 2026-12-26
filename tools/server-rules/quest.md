# Quest

The player accepts a quest from a giver, makes progress, turns it in for rewards, abandons it, or shares it with the group.

The vanilla rules come from 1.12 emulators. Rows marked Forever come from ForeverCore, which mixes modern TrinityCore logic with its own work. Treat those with less confidence.

## Request

| Action | Era | Forever | Client checks first |
|---|---|---|---|
| Talk to giver | click the NPC or object | same | Range is the server's job too. |
| Pick a quest | `SelectAvailableQuest(i)`, `SelectActiveQuest(i)` or the gossip calls | gossip calls | |
| Accept | `AcceptQuest()` after `QUEST_DETAIL` | same | The stock frame calls `AcknowledgeAutoAcceptQuest()` for an auto-accepted quest [B1]. |
| Decline, close | `DeclineQuest()`, `CloseQuest()` | same | |
| Continue at turn-in | `CompleteQuest()` on the progress page | same | |
| Take reward | `GetQuestReward(choice)` | same | With several choices and none picked, the client shows ERR_QUEST_MUST_CHOOSE style error and sends nothing [B1]. With one choice it picks it. |
| Abandon | `SetAbandonQuest()`, then `AbandonQuest()` | same (also `C_QuestLog` forms) | Always a confirmation dialog, a second wording when quest items will be destroyed [B2]. |
| Share | `QuestLogPushQuest()` on the selected quest | same | The Share button needs a pushable quest and a group [B3]. |
| Confirm a group quest | `ConfirmAcceptQuest()` after `QUEST_ACCEPT_CONFIRM` | same | With a full log the stock UI shows a "log full" popup instead [B4]. |

Log size, as the clients report it: Era 20, Forever 40 (`C_QuestLog.GetMaxNumQuestsCanAccept`, client census, game) [G1]. The vmangos and cmangos log is 20; ForeverCore 40.

## Checks

### Accept

Order is vmangos [V1]. cmangos checks reach first.

1. The source does not offer this quest (and is not a player who may share it). Result `not-offered`: the dialog closes, no message. Both.
2. The giver is out of reach (NPC 5 yards in 1.12; the NPC's own reach plus 4 yards in ForeverCore), or the player cannot interact. Result `out-of-reach`: vmangos and ForeverCore close the dialog; cmangos does nothing. An item as giver needs a living player. A shared quest needs both players alive in vmangos and ForeverCore; cmangos checks only the receiver. [V1][V2][C1][F1][F2]
3. The quest is above the player's maximum level (when it has one). Silent. 1.12 rule. [V2]
4. The player already has the quest, or has turned in a non-repeatable one. Result `already-on`. vmangos and cmangos answer ERR_QUEST_ALREADY_ON; a failed quest can be accepted again. ForeverCore refuses a failed quest as already on, and answers ERR_QUEST_ALREADY_DONE for a turned-in one. [V2][C2][F2]
5. Then the requirements, first failure wins, in this order (vmangos):
   - another quest of the same exclusive group is in the log or already done: `prereq`, ERR_QUEST_NEED_PREREQS
   - class: `prereq`
   - race: `wrong-race`, ERR_QUEST_FAILED_WRONG_RACE
   - minimum level: `prereq` in vmangos (the client also has ERR_QUEST_FAILED_LOW_LEVEL)
   - skill, a special condition, reputation minimum and maximum: `prereq`
   - a required earlier quest not done: `prereq`
   - a second timed quest: `one-timed`, ERR_QUEST_ONLY_ONE_TIMED
   - a quest chain conflict: `prereq`
   - a lead-in quest whose main quest cannot be taken, or a main quest while its lead-in is in the log: `prereq` (vmangos, cmangos) [V2][C2]
   - the quest or its event is not active: silent
   ForeverCore adds daily, weekly, monthly, seasonal and expansion checks. [V2][F2]
6. For a shared quest, the sharer is gone (silent) or too far (`share-too-far`). vmangos 14 yards. ForeverCore only asks for the same raid. [V1][F1]
7. The log is full. Result `log-full`, ERR_QUEST_LOG_FULL. All three. In vmangos and cmangos a failed quest that is accepted again keeps its log slot, even with a full log. [V2][C2][F2]
8. The quest hands the player an item and it does not fit. Result `bags-full` or `duplicate-item`. The quest is not added. vmangos uses quest errors (ERR_QUEST_FAILED_MAX_COUNT_S for a duplicate); cmangos and ForeverCore send a plain inventory error. vmangos and cmangos count items already held (bank included) towards the amount. ForeverCore needs room for the full amount, but accepts the quest if the player already holds the maximum. [V2][C2][F2]

### Progress

- Kill credit goes to the tapper and to group members within reward distance (74 yards in vmangos by default), alive, or dead but not released. In a group the tapper must be in range too. [V4]
- In a raid group, ordinary quests get no kill credit. Only raid quests do. 1.12 rule. [V2]
- A kill or item counts only while the count is below the need. Counts never pass the need.
- Item objectives follow the bags. Losing, using or destroying items lowers the count and can make a finished quest unfinished again. [V2]
- Accepting a quest counts items the player already carries (bank included in the 1.12 source). [V2]
- A timed quest fails when the time ends. Result `failed`, ERR_QUEST_FAILED_S. The quest stays in the log marked failed. [V2]

### Turn-in: the progress step

1. Opening the page: vmangos refuses only a charmed player and does not check the giver; cmangos checks reach only; ForeverCore checks reach and that the giver finishes the quest. Silent. [V1][C1][F1]
2. Continue: the NPC or object must finish this quest. cmangos and ForeverCore also check reach. Otherwise silent. [V1][C1][F1]
3. Continue in vmangos also needs the player alive (except a ghost-visible giver) and not charmed. Silent. [V1]
4. An unfinished quest shows the progress page, with the Continue button off. [V1][C1][F1]
5. A complete quest that needs no items skips the progress page and goes straight to the reward page. All three. [V6][C3][F3]

### Turn-in: the reward step

1. Choice index of 6 or more (1.12 form) or an item that is not one of the choices (Forever form): silent. [V1][F1]
2. The object does not finish this quest, or cannot be reached. cmangos and ForeverCore check reach here. vmangos does not check distance, but needs the player alive (except a ghost-visible giver) and not charmed. Silent. [V1][C1][F1]
3. The quest is not complete, or already rewarded (non-repeatable): no error. vmangos and cmangos show the reward page again; ForeverCore does nothing. [V1][C1][F1]
4. A required item is missing: `missing-items` (ERR_QUEST_FAILED_MISSING_ITEMS or the item-not-found error). [V2]
5. The quest asks for money and the player has less: `not-enough-money`, ERR_QUEST_FAILED_NOT_ENOUGH_MONEY. [V2]
6. The account is in a play-time restriction: `tired`. vmangos sends a play-time warning, not a quest error. Not needed for a simulator. [V2]
7. The chosen reward, then each fixed reward, must fit: `bags-full` or `duplicate-item`. Nothing changes. vmangos uses quest errors (ERR_QUEST_FAILED_BAG_FULL_S, ERR_QUEST_FAILED_MAX_COUNT_S) and also needs one free slot for each reward stack in total; that refusal is a plain inventory-full error. cmangos sends plain inventory errors and has no total-slot rule. vmangos and cmangos show the reward page again. ForeverCore sends the error only, with no total-slot rule and no new reward page. [V1][V2][C1][C2][F1][F2]
   - vmangos counts free slots before the required items are handed in. A player with full bags cannot use the slots the turn-in would free. 1.12 rule, not confirmed for 1.15.

### Abandon

1. The log slot is empty: nothing happens. [V1][C1][F1]
2. The quest gave an item that cannot be taken back (for example it is in a state that blocks removal): the abandon fails with an inventory error. [V1][C1][F1]

A finished, unrewarded quest can be abandoned. ForeverCore has a flag that forbids abandoning some quests once an objective is done, but it tests the flag only after it has taken the given item and dropped the quest's active record. Do not copy this as a clean refusal (medium confidence on what the player sees). [F1]

### Share

For the sharer: the quest must be shareable and in the log. vmangos checks this only when the other player accepts; cmangos and ForeverCore at once (ForeverCore answers ERR_QUEST_PUSH_NOT_ALLOWED_S). Not in a group: nothing (ForeverCore: a message).

Then the server answers once for each other group member. The message names the member. First failure wins.

| Order | vmangos 1.12 [V1] | cmangos 1.12 [C1] | ForeverCore [F1] |
|---|---|---|---|
| 0 | "sharing" notice (ERR_QUEST_PUSH_SUCCESS_S) | same | at the end only |
| 1 | farther than 14 yd: `too-far` | farther than 10 yd: `too-far` | busy: ERR_QUEST_PUSH_BUSY_S |
| 2 | all objectives complete, or already turned in: ERR_QUEST_PUSH_ALREADY_DONE_S | has it: ERR_QUEST_PUSH_ONQUEST_S | dead: ERR_QUEST_PUSH_DEAD_S |
| 3 | has it: ERR_QUEST_PUSH_ONQUEST_S | never reached: a finished quest answers ERR_QUEST_PUSH_ONQUEST_S | rewarded: ALREADY_DONE; in log: ONQUEST |
| 4 | not eligible: ERR_QUEST_PUSH_INVALID_S | same | log full: LOG_FULL |
| 5 | log full: ERR_QUEST_PUSH_LOG_FULL_S | same | then daily (ALREADY_DONE), level, class, race, reputation, prerequisite, expansion, each with its own text; anything else: INVALID |
| 6 | busy: ERR_QUEST_PUSH_BUSY_S | same | no distance check |

A member who passes sees the quest detail. Later the sharer gets ERR_QUEST_PUSH_ACCEPTED_S or ERR_QUEST_PUSH_DECLINED_S. The "too far" message has no modern string; its Era text is unknown. Forever also tells the receiver why it failed (the _TO_RECIPIENT_S strings) [G1].

ERR_QUEST_PUSH_ACCEPTED_S goes out after the requirements pass but before the log-full and bag checks. The sharer can see it even when the accept then fails. [V1][C1][F1]

### Group-confirm quests (escorts)

When a member accepts such a quest, vmangos and ForeverCore send `QUEST_ACCEPT_CONFIRM` to each other eligible member on the same map; cmangos sends it on any map. On confirm all three check: an offer is pending; the sharer is online; same group; the log has room. vmangos and ForeverCore also check that the sharer still has the quest (vmangos: shareable quests only) and that the player is eligible; cmangos does not. For the group check, vmangos and cmangos need the same party, or the same raid for raid quests; ForeverCore accepts the same raid. [V1][C1][F1]

## Success

### Accept
1. The quest takes a log slot with zero counts.
2. A timer starts for a timed quest.
3. The quest item, if any, goes to the bags. A starting item that the quest does not need is destroyed.
4. Carried objective items are counted. A quest with nothing left to do is complete at once.
5. A group-confirm quest asks the other members.

### Turn-in (one step, all or nothing)
1. Required items are removed.
2. The chosen item, then the fixed items, are given.
3. Reputation changes.
4. The quest leaves the log.
5. XP is given. At the level cap there is no XP; a quest may give extra money instead.
6. Money changes: a reward adds, a cost takes. Some quests also send a reward letter later.
7. A repeatable quest can be taken again. Others are recorded as done.
8. A follow-up quest offered by the same giver opens its detail page at once. [V1][C1][F2]

ForeverCore order: the quest leaves the log, the required items go, then the fixed items, the chosen item, XP, money, the letter and last reputation. [F2]

XP by level in vanilla: full up to 5 levels above the quest level, then 80, 60, 40, 20 percent for 6 to 9 levels above, then 10 percent. 1.12 rule [V5].

### Abandon
The slot empties. The timer stops. The quest's given item and its quest-bound objective items are destroyed (vmangos for 1.12.1, ForeverCore). cmangos removes only the given item, and always destroys it. vmangos and ForeverCore keep the given item if that item starts the quest. If a different item started the quest, vmangos gives that item back when it takes the given item. The quest can be taken again. [V2][C1][C2][F1][F2]

## Client view

Payloads differ [G2]:

| Event | Era | Forever |
|---|---|---|
| `QUEST_ACCEPTED` | log index, quest ID | quest ID |
| `QUEST_REMOVED` | quest ID | quest ID, replay flag |
| `QUEST_TURNED_IN` | quest ID, XP, money | same |

| Step | Events in order | Source |
|---|---|---|
| Open a giver | `GOSSIP_SHOW` or `QUEST_GREETING`; then `QUEST_DETAIL`, `QUEST_PROGRESS` or `QUEST_COMPLETE` | documented; `GOSSIP_SHOW` and quest lists recorded in game (I13) |
| Accept | Forever (game): `QUEST_FINISHED` at the request, then `QUEST_ACCEPTED`, `QUEST_LOG_UPDATE` with the reply. Era: `QUEST_FINISHED` last | game on Forever (`tests/fake_orders.lua`); order assumed on Era |
| Progress | UI info "name slain: x/y" or "name: x/y", `QUEST_WATCH_UPDATE(questID)`, `UNIT_QUEST_LOG_CHANGED("player")`, `QUEST_LOG_UPDATE`; at the last one "(Complete)" | names documented; order assumed |
| Turn in | `QUEST_REMOVED` comes before or after `QUEST_TURNED_IN`. Six orders are recorded on Forever and one on Era. Money, experience and items can come in other frames than both | game (`tests/fake_orders.lua`) |
| Turn-in refused | `UI_ERROR_MESSAGE`; the reward page stays or shows again (ForeverCore does not send it again for full bags) | assumed |
| Accept refused | `UI_ERROR_MESSAGE` (log full, already on, requirements), `QUEST_FINISHED` | assumed |
| Abandon | `QUEST_REMOVED`, bag updates, `QUEST_LOG_UPDATE` | assumed |
| Share | the answers arrive as system messages for the sharer | assumed |

docs/contracts.md also records that `QUEST_DATA_LOAD_RESULT` answered on Forever for `RequestLoadQuestByID` (game). Era lacks that call.

## Limits and timing

- Log: Era 20, Forever 40.
- Reward choices: up to 6 (1.12 source).
- Daily quest caps exist only in the modern sources. Unknown for Forever.
- One timed quest at a time (vanilla).
- Share distance: 14 yards, 10 yards, or none; the sources disagree.
- A pending share blocks another share to that player ("busy"). It ends on accept, decline or a new dialog. No timeout in the sources.

## Races

- A second reward request after success gives nothing. vmangos and cmangos send the reward page again; ForeverCore ignores it.
- Two accepts: the second gets "already on".
- Closing the dialog sends no change. A reward already sent still happens.
- Logout after accept: the quest is kept. A timed quest keeps counting down (assumed).
- The sharer leaves or logs out before the member accepts: vmangos drops the accept for a shared dialog; no quest is added.
- Items moved or sold between the progress page and the reward click: the reward step checks again.

## Not settled

1. Event order on accept. Probe: from the player's own Accept click record all events and UI messages for 2 seconds, plus log entry count before and after.
2. Event order on turn-in, with and without a reward choice. Probe: record events, `GetMoney()`, `UnitXP("player")`, bag counts before and after.
3. Abandon order and which items go. Probe: record events and bag contents around the player's own abandon.
4. Progress message order. Probe: record one kill and one item pickup for an active objective.
5. Refusal texts. Probe: record `UI_ERROR_MESSAGE` when the player tries to accept with a full log, or turn in with full bags.
6. Does a turn-in with full bags succeed when the hand-in frees a slot? Probe: record free slots, required stacks and the result on such a turn-in.
7. Share distance and answer texts. Probe: in a group, the player shares; record both clients' messages and whether the other is in `CheckInteractDistance` ranges.
8. The quest log index in Era `QUEST_ACCEPTED` counts headers or not. Probe: record the index and `GetQuestLogTitle(index)`.

## Sources

Read 2026-12-25.

- [V1] vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e, src/game/Handlers/QuestHandler.cpp 36-582. Era.
- [V2] same commit, src/game/Objects/Player.cpp 2403-2425, 12590-12965, 13034-13665, 13684-13795, 13860-14095, 14381-14500. Era.
- [V3] same commit, src/game/QuestDef.h 40-75; src/game/Objects/Object.h 72; src/game/Objects/ObjectDefines.h 24. Era.
- [V4] same commit, src/game/World.cpp 556; src/game/Group/Group.cpp 2307-2420; src/game/Objects/Player.cpp 20111-20127. Era.
- [V5] same commit, src/game/QuestDef.cpp 180-200. Era.
- [V6] same commit, src/game/GossipDef.cpp 354-375. Era.
- [C1] cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff, src/game/Quests/QuestHandler.cpp 86-600, 703-732. Era.
- [C2] same commit, src/game/Entities/Player.cpp 12311-12332, 12425-12497, 12507-12515, 13066-13100, 13161-13230, 13291-13362. Era.
- [C3] same commit, src/game/Entities/GossipDef.cpp 510-535. Era.
- [F1] Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6, src/server/game/Handlers/QuestHandler.cpp 60-756. Forever.
- [F2] same commit, src/server/game/Entities/Player/Player.cpp 2001-2073, 16325-16360, 16423-16650, 16889-17195, 17267-17360, 17575-17600, 17772-17882. Forever.
- [F3] same commit, src/server/game/Entities/Creature/GossipDef.cpp 697-706. Forever.
- [B1] Blizzard UI classic_era: Blizzard_UIPanels_Game/Classic/QuestFrame.lua. [B2] Blizzard_StaticPopup_Game/GameDialogDefs.lua and Classic/GameDialogDefs.lua. [B3] Blizzard_UIPanels_Game/Vanilla/QuestLogFrame.lua. [B4] Blizzard_UIParent/Vanilla/UIParent.lua.
- [G1] tools/clients/measured-values.json, constants and strings in era.json and forever.json. [G2] tools/events/era.json, forever.json.
- [W] warcraft.wiki.gg: QUEST_ACCEPTED, QUEST_TURNED_IN, QUEST_REMOVED, API AbandonQuest, API QuestLogPushQuest, API GetQuestReward, API AcceptQuest, API ConfirmAcceptQuest.
