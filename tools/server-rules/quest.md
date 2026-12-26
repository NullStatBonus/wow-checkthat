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
2. The giver is out of reach (NPC about 5 yards), or the player cannot interact. Result `out-of-reach`: the dialog closes. An item as giver needs a living player; a sharing player needs both alive. Both. [V1][C1][F1]
3. The quest is above the player's maximum level (when it has one). Silent. 1.12 rule. [V2]
4. The player already has the quest, or has finished a non-repeatable one. Result `already-on`, ERR_QUEST_ALREADY_ON (modern clients also have ERR_QUEST_ALREADY_DONE). Both. [V2][F1]
5. Then the requirements, first failure wins, in this order (vmangos):
   - another quest of the same exclusive group is in the log: `prereq`, ERR_QUEST_NEED_PREREQS
   - class: `prereq`
   - race: `wrong-race`, ERR_QUEST_FAILED_WRONG_RACE
   - minimum level: `prereq` in vmangos (the client also has ERR_QUEST_FAILED_LOW_LEVEL)
   - skill, a special condition, reputation minimum and maximum: `prereq`
   - a required earlier quest not done: `prereq`
   - a second timed quest: `one-timed`, ERR_QUEST_ONLY_ONE_TIMED
   - a quest chain conflict: `prereq`
   - the quest or its event is not active: silent
   ForeverCore adds daily, weekly, monthly, seasonal and expansion checks. [V2][F1]
6. For a shared quest, the sharer is gone (silent) or too far (`share-too-far`). vmangos 14 yards. ForeverCore only asks for the same raid. [V1][F1]
7. The log is full. Result `log-full`, ERR_QUEST_LOG_FULL. Both. [V2][F1]
8. The quest hands the player an item and it does not fit. Result `bags-full` (inventory error) or `duplicate-item` (ERR_QUEST_FAILED_MAX_COUNT_S). The quest is not added. Items the player already has count towards the amount. ForeverCore accepts the quest if the player already holds the maximum. Both. [V2][F1]

### Progress

- Kill credit goes to the tapper and to group members within reward distance (74 yards in vmangos by default). [V4]
- In a raid group, ordinary quests get no kill credit. Only raid quests do. 1.12 rule. [V2]
- A kill or item counts only while the count is below the need. Counts never pass the need.
- Item objectives follow the bags. Losing, using or destroying items lowers the count and can make a finished quest unfinished again. [V2]
- Accepting a quest counts items the player already carries (bank included in the 1.12 source). [V2]
- A timed quest fails when the time ends. Result `failed`, ERR_QUEST_FAILED_S. The quest stays in the log marked failed. [V2]

### Turn-in: the progress step

1. The NPC or object must finish this quest. Otherwise silent. [V1][C1][F1]
2. The player must be alive (except a ghost-visible giver) and not charmed. vmangos. [V1]
3. An unfinished quest shows the progress page, with the Continue button off. [V1][F1]

### Turn-in: the reward step

1. Choice index of 6 or more (1.12 form) or an item that is not one of the choices (Forever form): silent. [V1][F1]
2. The object does not finish this quest, or cannot be reached. cmangos and ForeverCore check reach here; vmangos does not check distance. Silent. [V1][C1][F1]
3. The quest is not complete, or already rewarded (non-repeatable): silent. [V2]
4. A required item is missing: `missing-items` (ERR_QUEST_FAILED_MISSING_ITEMS or the item-not-found error). [V2]
5. The quest asks for money and the player has less: `not-enough-money`, ERR_QUEST_FAILED_NOT_ENOUGH_MONEY. [V2]
6. The account is in a play-time restriction: `tired`, ERR_QUEST_FAILED_CAIS. Not needed for a simulator. [V2]
7. The chosen reward, then each fixed reward, must fit: `bags-full` (ERR_QUEST_FAILED_BAG_FULL_S) or `duplicate-item` (ERR_QUEST_FAILED_MAX_COUNT_S). Also one free slot is needed for each reward stack in total. Nothing changes; the reward page shows again. [V2][V1]
   - vmangos counts free slots before the required items are handed in. A player with full bags cannot use the slots the turn-in would free. 1.12 rule, not confirmed for 1.15.

### Abandon

1. The log slot is empty: nothing happens. [V1][C1][F1]
2. The quest gave an item that cannot be taken back (for example it is in a state that blocks removal): the abandon fails with an inventory error. [V1][C1][F1]

A finished, unrewarded quest can be abandoned. ForeverCore has a flag that forbids abandoning some quests once an objective is done. [F1]

### Share

For the sharer: the quest must be shareable and in the log. vmangos checks this only when the other player accepts; cmangos and ForeverCore at once (ForeverCore answers ERR_QUEST_PUSH_NOT_ALLOWED_S). Not in a group: nothing (ForeverCore: a message).

Then the server answers once for each other group member. The message names the member. First failure wins.

| Order | vmangos 1.12 [V1] | cmangos 1.12 [C1] | ForeverCore [F1] |
|---|---|---|---|
| 0 | "sharing" notice (ERR_QUEST_PUSH_SUCCESS_S) | same | at the end only |
| 1 | farther than 14 yd: `too-far` | farther than 10 yd: `too-far` | busy: ERR_QUEST_PUSH_BUSY_S |
| 2 | has it finished: ERR_QUEST_PUSH_ALREADY_DONE_S | has it: ERR_QUEST_PUSH_ONQUEST_S | dead: ERR_QUEST_PUSH_DEAD_S |
| 3 | has it: ERR_QUEST_PUSH_ONQUEST_S | finished: ALREADY_DONE | rewarded: ALREADY_DONE; in log: ONQUEST |
| 4 | not eligible: ERR_QUEST_PUSH_INVALID_S | same | log full: LOG_FULL |
| 5 | log full: ERR_QUEST_PUSH_LOG_FULL_S | same | then daily, level, class, race, reputation, prerequisite, expansion, each with its own text |
| 6 | busy: ERR_QUEST_PUSH_BUSY_S | same | no distance check |

A member who passes sees the quest detail. Later the sharer gets ERR_QUEST_PUSH_ACCEPTED_S or ERR_QUEST_PUSH_DECLINED_S. The "too far" message has no modern string; its Era text is unknown. Forever also tells the receiver why it failed (the _TO_RECIPIENT_S strings) [G1].

### Group-confirm quests (escorts)

When a member accepts such a quest, each other eligible member on the same map gets `QUEST_ACCEPT_CONFIRM`. On confirm the server checks: an offer is pending; the sharer is online; same group (or raid for raid quests); the sharer still has the quest; the player is eligible; the log has room. [V1][C1][F1]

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
8. A follow-up quest offered by the same giver opens its detail page at once. [V1][C1]

XP by level in vanilla: full up to 5 levels above the quest level, then 80, 60, 40, 20 percent for 6 to 9 levels above, then 10 percent. 1.12 rule [V5].

### Abandon
The slot empties. The timer stops. The quest's given item and its quest-bound objective items are destroyed (vmangos for 1.12.1, ForeverCore). cmangos removes only the given item. The quest can be taken again.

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
| Accept | `QUEST_ACCEPTED`, `QUEST_LOG_UPDATE`, "Quest accepted: name", `QUEST_FINISHED` | names documented; order assumed |
| Progress | UI info "name slain: x/y" or "name: x/y", `QUEST_WATCH_UPDATE(questID)`, `UNIT_QUEST_LOG_CHANGED("player")`, `QUEST_LOG_UPDATE`; at the last one "(Complete)" | names documented; order assumed |
| Turn in | `QUEST_TURNED_IN`, `QUEST_REMOVED`, money and XP and loot messages, `PLAYER_MONEY`, `QUEST_LOG_UPDATE`, `QUEST_FINISHED` | names documented [W]; order assumed |
| Turn-in refused | `UI_ERROR_MESSAGE`; the reward page stays or shows again | assumed |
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

- A second reward request after success: the quest is no longer complete, so it is ignored.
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

- [V1] vmangos/core ca6630b65421dc142b380503c24b046da55dfb79, src/game/Handlers/QuestHandler.cpp 36-582. Era.
- [V2] same commit, src/game/Objects/Player.cpp 2403-2425, 12590-12875, 13034-13630, 13684-13760, 13860-14095, 14381-14500. Era.
- [V3] same commit, src/game/QuestDef.h 40-75; src/game/Objects/Object.h 72; ObjectDefines.h 24. Era.
- [V4] same commit, src/game/World.cpp 556; src/game/Group/Group.cpp 1300-1320. Era.
- [V5] same commit, src/game/QuestDef.cpp 180-200. Era.
- [C1] cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff, src/game/Quests/QuestHandler.cpp 86-600. Era.
- [F1] Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6, src/server/game/Handlers/QuestHandler.cpp 60-756; src/server/game/Entities/Player/Player.cpp 16325-16360, 17267-17360, 17808-17882. Forever.
- [B1] Blizzard UI classic_era: Blizzard_UIPanels_Game/Classic/QuestFrame.lua. [B2] Blizzard_StaticPopup_Game/GameDialogDefs.lua and Classic/GameDialogDefs.lua. [B3] Blizzard_UIPanels_Game/Vanilla/QuestLogFrame.lua. [B4] Blizzard_UIParent/Vanilla/UIParent.lua.
- [G1] tools/clients/measured-values.json, constants and strings in era.json and forever.json. [G2] tools/events/era.json, forever.json.
- [W] warcraft.wiki.gg: QUEST_ACCEPTED, QUEST_TURNED_IN, QUEST_REMOVED, API AbandonQuest, API QuestLogPushQuest, API GetQuestReward, API AcceptQuest, API ConfirmAcceptQuest.
