# Group finder (looking-for-group listing)

The player posts a listing for some activities, or searches other listings and invites or whispers a leader. There is no dungeon teleport in this flow.

Both clients load the "Vanilla style" group finder window [UE1][UF1]. vmangos and cmangos only have meeting stones, which this window does not use [V0][C0]. TrinityCore ignores the listing requests [T0]. So the Era server rules are almost all unknown. For Forever, the only source is ForeverCore's own reverse-engineered handler [F1]. It is not unchanged TrinityCore. Trust its packet order a little. Do not trust its missing checks.

## Request

Both clients (client Lua) [UE1][UF1][UE2][UF2]:
- Post: `C_LFGList.CreateListing(table)`. The table has `activityIDs` and `newPlayerFriendly`. Forever adds `generalPlaystyle` and `voiceMode`. Returns a boolean.
- Change: `C_LFGList.UpdateListing(table)`. The same button does this when a listing exists.
- Remove: `C_LFGList.RemoveListing()`. The button does this when an update has no activity ticked. The minimap eye menu also does it.
- Search: `C_LFGList.Search(categoryID, filter, preferredFilters, languageFilter, crossFaction, advancedFilter, activityIDs)`. The window passes 0, 0, nil, false, nil for the middle five.
- Invite from a result: Era `InviteToGroup(leaderName)`. Forever `C_PartyInfo.InviteUnit(leaderName)`. This is an ordinary party invite.
- Create, update and search are marked restricted (they need a real click) in Blizzard's API docs.

Client checks before it sends:
- In a party or raid and not the leader: the post button is off (both).
- More than 16 activities ticked: off (both).
- Forever only: the play style dropdown exists and nothing is chosen: off.
- Nothing changed since the last load, or a new listing with no activity: off (both).
- Search: needs a category. It is not sent while another search is pending. With no activity ticked it sends all activities of the category.
- Invite button: only when the result has exactly 1 member, and the player is solo, leader or assistant.
- A comment box may ask for an authenticator first (popup `GROUP_FINDER_AUTHENTICATOR_POPUP`).

## Checks

Server side, in order:
1. Post: no check at all. A second post replaces the first and keeps its id (the creation time starts again). Result `listed`. Forever [F1]. Real servers surely check more (assumed).
2. Update with no listing: ignored, no reply. Result `no-listing`. Forever [F1].
3. Remove with no listing: ignored, no reply. Forever [F1].
4. Search: results are limited to the searcher's faction (unless the server allows cross-faction groups), the same category, and at least one shared activity when activities were sent. A listing whose leader is offline is dropped. Forever [F1].
5. Era: unknown. The client has the event `LFG_LIST_ENTRY_CREATION_FAILED`, but no source says when it fires.

## Success

- Post: the listing is stored. The reply is a join result, then a status "listed" with 1800 seconds left [F1].
- Update: the stored listing is replaced. Id and creation time stay. A status "listed" follows [F1].
- Remove: the listing is deleted. A status "not listed" follows [F1].
- When a member joins and the group becomes full (5 in a party, 40 in a raid), the server delists it and sends "not listed". It does not come back when a member leaves [F1].
- Logout of the leader deletes the listing [F1].
- ForeverCore does not really handle applications for player listings [F1].

## Client view

- Post: `LFG_LIST_ACTIVE_ENTRY_UPDATE` with a truthy first argument (created). The window plays a sound and opens the browse tab with a search (both; Blizzard code) [UE1]. Documented.
- Update or remove: `LFG_LIST_ACTIVE_ENTRY_UPDATE` again. After removal `C_LFGList.HasActiveEntryInfo()` is false [UE1]. Documented.
- Search: `LFG_LIST_SEARCH_RESULTS_RECEIVED` or `LFG_LIST_SEARCH_FAILED` [UE1]. Documented. A single row change sends `LFG_LIST_SEARCH_RESULT_UPDATED`.
- Expiry: `LFG_LIST_ENTRY_EXPIRED_TIMEOUT` or `LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS`. The leader sees a popup with the same name [UE1]. Documented. ForeverCore never sends these. It only sends the "not listed" status.
- Order between the create call's return and the event: assumed (return first, event later).

## Limits and timing

- 16 activities per listing (client constant) [UE2][UF2].
- Listing lifetime: ForeverCore reports 1800 s but never removes on time. Live lifetime: unknown.
- Search throttle: unknown.

## Races

- Two posts: the last one wins [F1].
- A leader logs out: the listing is removed at once, or at the next search [F1].
- A listed player joins another group: unknown. The client drops the category it remembered when it leaves a group and has no listing [UE1].
- A lost reply: the window keeps its "pending update" flag until the next entry event [UE1].

## Not settled

1. Events and order for post, change, remove. Probe: record the call arguments, the return value, every `LFG_LIST_*` event with arguments, and `GetActiveEntryInfo()` before and after.
2. Lifetime. Probe: the time of posting, the time of the expiry event, and the status fields (duration).
3. What makes a post fail. Probe: the player tries a post in the failing state by hand. Record events and `UI_ERROR_MESSAGE`.
4. Whether a full group or a relog delists. Probe: entry info and events at the roster change and after login.

# Battleground queue

The player talks to a battlemaster, joins the queue, gets an invitation, then enters or leaves.

## Request

Era [UE3][UE4]:
- Talking to a battlemaster opens the list (`BATTLEFIELDS_SHOW`).
- Join: `C_PvP.JoinBattlefield(listID, asGroup, instanceIndex)`. Instance index 1 is selected by default ("first available").
- Join as group button: shown if `CanJoinBattlefieldAsGroup()`. Enabled only for a party leader.
- Enter: `AcceptBattlefieldPort(index, true)` from the ready dialog, or `AcceptBattlefieldPort(index, 1)` from the minimap menu.
- Leave queue: `AcceptBattlefieldPort(index)` with no second value, from the minimap menu. Disabled for a group member who queued as a group and is not leader.
- The ready dialog's Hide button only hides it. The queue entry stays.
- Leave a running match: `LeaveBattlefield()`.

Forever [UF3][UF4][UF5]:
- Join: `C_PvP.JoinBattlefield(battlemasterListId)`. There is one argument only.
- Forever excludes Blizzard_PVPUI. So on `BATTLEFIELDS_SHOW` the client queues at once, with no list window. In a party and not leader, it shows `ERR_NOT_LEADER` and sends nothing.
- Ready dialog and popup `CONFIRM_BATTLEFIELD_ENTRY` call `AcceptBattlefieldPort(index, true or false)`. False leaves the queue. The popup disables the leave button for arenas.
- Queue status menu also calls `AcceptBattlefieldPort`.

The wiki says `AcceptBattlefieldPort` needs a hardware event [W2]. `JoinBattlefield` is marked restricted on Forever [UF3].

## Checks

Join, 1.12 servers (all 1.12 rules, not confirmed for 1.15):
1. Unknown battleground: ignored. Silent. (vmangos, cmangos)
2. vmangos only: a group join for Alterac Valley is ignored.
3. The player must be at a valid battlemaster. vmangos checks interaction distance (or a battleground portal within 50 yards). cmangos only checks that the creature is a battlemaster on the same map. [V1][C1]
4. Already inside a battleground: ignored. Silent. [V1][C1]
5. No level bracket for this level: vmangos is silent [V1]. cmangos does not check at join and puts a low level in the first bracket [C1][C2]. Talking to a battlemaster below the level shows a level warning first. [V1][C1]
6. Solo, deserter: result `deserter`. The client gets the group-joined failure "deserters" (`ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS`, global assumed). [V1][C1]
7. Solo, already in this queue: silent `already-queued`. [V1][C1]
8. Solo, 3 queues already used: silent `queues-full`. [V1][C1]
9. Group, not in a group: silent. Neither 1.12 server checks leadership. [V1][C1]
10. Group, too many members for one side: `group-too-large`. [V3][C3]
11. Group, per member, in this order: offline `member-offline`; other faction `mixed-faction`; other level bracket; already in this queue `member-queued`; deserter `member-deserter`; no free queue slot `member-queues-full`. Each failure is a battleground system chat line to the player who asked (vmangos also sends the "deserters" join failure for a deserter member). [V1][V3][C1][C3]
    - Sources disagree on brackets. vmangos skips the out-of-bracket members (each gets a "join failed" result, no chat line) and queues the rest. cmangos rejects the whole group (`mixed-levels`). TrinityCore and ForeverCore also reject.

Join, modern servers (Forever; unchanged TrinityCore in the main logic; ForeverCore adds its own messages and bot cases) [T1][F2]:
1. Invalid or disabled queue: ignored or a system message.
2. Already in a battleground: silent.
3. No level bracket: TrinityCore is silent. ForeverCore sends a system message (also when the battleground is not available or lacks map data).
4. Solo: in dungeon finder; not allowed to join (a "join timed out" failure); deserter (`ERR_GROUP_JOIN_BATTLEGROUND_DESERTERS`); in a random queue; random asked while queued; already in this queue (silent); no free slot (`ERR_BATTLEGROUND_TOO_MANY_QUEUES`).
5. Group: not leader is silent. Then the group checks. Every member gets the failure. ForeverCore also sends the leader a system line with the reason.
6. ForeverCore says the 1.60 client shuts the window after a failure and gives no reason, hence its own messages [F2]. Not confirmed on live.

Enter (accept):
1. Not queued, or no such queue: ignored. [V1][C1][T1] ForeverCore differs for a wrong queue slot: an accept goes to the queue that sent the invitation, and a leave removes the player from all queues [F2].
2. Accept without an invitation: ignored. [V1][C1][T1]
3. Deserter: result `deserter`. The player is removed from the queue instead. (vmangos, cmangos, TrinityCore, ForeverCore)
4. vmangos, TrinityCore and ForeverCore: level now above the battleground maximum: removed from the queue instead [V1][T1][F2]. vmangos and cmangos also refuse a match that has ended (vmangos removes the entry; cmangos ignores) [V1][C1].

Leave a running match: in combat and the match is not over: ignored. Result `in-combat`. [V1][C1][T1]

## Success

- Join: one of 3 queue slots is taken. Status `queued` with an average wait. The place to return to is saved (vmangos and cmangos at join; TrinityCore and ForeverCore at entry). A group join also sends "you joined" to each member (1.12). All or nothing per group, except vmangos's bracket skip. [V1][C1][T1][F2]
- Invite: status `confirm` with the time left.
- Enter: a dead player is revived. A taxi flight stops. Status `active`. The queue entry goes. A previous battleground is left without penalty. Then the teleport. [V1][C1][T1]
- Leave queue: the slot is freed. Status `none`. No deserter. [V1][C1][T1]
- Leave a running match (also during warm-up): the player gets Deserter and is teleported back. After the match ends there is no penalty. It is a server setting, on by default in vmangos, cmangos, TrinityCore and ForeverCore. [V3][C3][T1][F2]
- Invitation not answered: removed from the queue, status `none`. No deserter in any of the four emulators. [V2][C2][T1][F2]

## Client view

- Every change arrives as `UPDATE_BATTLEFIELD_STATUS(index)`. Read `GetBattlefieldStatus(index)`: `none`, `queued`, `confirm`, `active`, `error`. Documented [W1][W3].
- Success order: `queued`, `confirm`, `active`; or `queued`, `none`. Assumed from the server status order.
- On `confirm` the ready dialog shows and a sound plays. If the status changes, it hides [UE5][UF6]. Documented.
- `GetBattlefieldPortExpiration(index)` gives the seconds left. Documented.
- Failures: silent cases send no event. 1.12 group failures are chat lines (`CHAT_MSG_BG_SYSTEM_NEUTRAL`; assumed event for the Era client). Modern failures use a "status failed" message with an error code. The Lua event it raises is unknown (likely `UI_ERROR_MESSAGE`, assumed).
- Game data: idle `GetBattlefieldStatus` returned 15 fields on Era and 12 on Forever. No live match was recorded [R].

## Limits and timing

| Item | Value | Source |
|---|---|---|
| Queues at once | 3 | [V3][C3][T1] |
| Time to accept, 1.12 servers | 80 s, resend at 60 s | [V3][C3] |
| Time to accept, TrinityCore and ForeverCore | 90 s, resend at 20 s | [T1][F2] |
| Offline while queued | vmangos keeps the place 60 s. cmangos, TrinityCore and ForeverCore remove it at logout | [V2][C3][T1][F2] |
| Offline inside a match | vmangos removes the player at logout (with Deserter, if the match is not over). cmangos, TrinityCore and ForeverCore keep the place 300 s | [V3][C3][T1][F2] |
| Deserter length | 15 minutes (assumed; not read from a source) | - |

The accept times disagree. Era 1.15 and Forever live values are unknown.

## Races

- Join twice alone: the second is ignored without a message [V1][C1][T1]. A group gets "member already queued".
- The match ends while invited: the entry is removed, status `none` (vmangos) [V2]. cmangos ignores a late accept [C1].
- Accept after the timer: the entry is gone, so it is ignored.
- Level up while queued: accept may be refused (vmangos, TrinityCore, ForeverCore).
- Relog within 60 s (vmangos only): status `queued` is sent again. An open invitation keeps its old deadline but is not sent again until the client asks for statuses [V2].
- Lost reply: the client can ask for all statuses again. The server answers for each used slot, with the time left when invited [V1][C1][T1].
- Closing the list window changes nothing.

## Not settled

1. Time to accept. Probe: at `confirm`, record `GetTime()` and `GetBattlefieldPortExpiration`; record the event that ends it.
2. Events on a failed join (deserter, full queues, group member). Probe: record all `CHAT_MSG_*`, `UI_ERROR_MESSAGE`, `UI_INFO_MESSAGE` and status after the player's click.
3. Does Forever really queue on talking to the battlemaster? Probe: hook `JoinBattlefield`, record `BATTLEFIELDS_SHOW` arguments and the next status.
4. Deserter length and whether an ignored invitation gives it. Probe: the player's auras before and after, with expiration time.
5. Whether a relog keeps the queue. Probe: statuses before logout and after login, with times.
6. Field values in each state. Probe: full `GetBattlefieldStatus` returns at each event.

# Duel

One player challenges another. The other accepts or declines. They fight until one reaches 1 health, gives up or runs away.

## Request

- Challenge: `StartDuel(unitOrName, exactMatch)` from the unit menu or `/duel` (both) [UE6][UF7]. Era hardcore has a third value for a duel to the death, with its own popups and event `DUEL_TO_THE_DEATH_REQUESTED`.
- The unit menu entry is off while the player lacks control or is dead [UE6].
- Accept: `AcceptDuel()` from popup `DUEL_REQUESTED`.
- Decline or cancel: `CancelDuel()`. The popup also calls it on Escape and on its 60 s timeout [UE7].
- Give up: `ForfeitDuel()` (`/forfeit` and its aliases).
- The 1.12 challenge is a spell cast on the target [V4]. The modern server first asks "can this target duel", then casts the duel spell (a mounted variant if the challenger is mounted). Forever, unchanged TrinityCore [F3].

## Checks

Challenge, in order:
1. Ordinary spell checks (range, sight, combat and so on; values not read). Range is about 10 yards (assumed).
2. Target is not a player: `bad-target`. [V4]
3. vmangos: not on the same transport: `not-on-transport`. [V4]
4. Target already has a duel, pending or running: vmangos: `target-dueling` (`SPELL_FAILED_TARGET_DUELING`) [V4]. cmangos: silent [C4]. TrinityCore and ForeverCore: the pre-check answers "no" and no spell is cast [F3].
5. Challenger already has a duel:
   - vmangos: a challenge to another player first ends the old duel (the challenger loses a running one; a pending one is cancelled). 1.12 rule, not confirmed. [V4]
   - cmangos, TrinityCore, ForeverCore: silent `already-dueling`. [C4][F3]
6. Target ignores the challenger, or (vmangos) is on another map: silent `ignored`. [V4][C4][F3]
7. Either player stands in an area that forbids duels (capital cities, instances): `no-dueling-here` (`SPELL_FAILED_NO_DUELING`). [V4][C4][F3]

The error reaches the player as a red UI error (assumed).

Accept:
1. No duel, or the sender is the challenger: ignored. [V4][C4][F3]
2. Fight already started: ignored. Countdown already started: cmangos, TrinityCore and ForeverCore ignore it; vmangos starts the countdown again. [V4][C4][F3]
3. TrinityCore and ForeverCore: the flag id in the reply must match the duel [F3].

Cancel, decline, give up:
1. No duel: ignored.
2. Fight running: the sender loses (`forfeit`).
3. Otherwise (pending or in countdown): the duel is cancelled, by either side, with no winner (`cancelled`). [V4][C4][F3]

## Success

- Challenge: a duel flag appears midway between the players. Both get the request message with the challenger's id. [V4][C4][F3]
- Accept: both get a 3000 ms countdown. The fight starts after 3 s. [V4][C4][F3]
- Knockout: damage from the opponent (or the opponent's pet) that would kill leaves the loser at 1 health. The loser does a begging emote. Combat stops for both. [V4][C4][F3]
- Forfeit: combat stops. The one who gave up does the emote and loses. [V4][C4][F3]
- Flight: the player who stayed out too long loses. A teleport to another map is also flight. [V4][C4][F3]
- A killing blow from someone else: the player dies. The duel ends with no winner. [V4][C4][T2]
- At every end: the flag is removed. Debuffs each put on the other since the start are removed. Combo points on the other are cleared. No health or mana reset by default. [V4][C4]

Winner message (`winner`, `loser`, `fled` yes or no) goes to everyone near the loser. It is sent only when the fight had started or the loser fled, never for a cancel.
- Knockout: winner is the opponent of the one at 1 health; not fled.
- Give up: vmangos, cmangos and TrinityCore name the other player as winner, not fled.
- ForeverCore swaps winner and loser when the result is not flight [F3]. This contradicts TrinityCore, vmangos and cmangos, for a knockout and a forfeit. Treat it as a bug.
- ForeverCore says live 1.60 puts "Name Surname" in the names [F3]. Not confirmed here.

## Client view

- Challenged player: `DUEL_REQUESTED(playerName)`, popup shown [UE7][UF8]. Documented.
- Challenger: a system line like `ERR_DUEL_REQUESTED`, no popup (assumed).
- Accept: no Lua event is known. The client shows the countdown itself (`DUEL_COUNTDOWN` lines, assumed).
- Too far: `DUEL_OUTOFBOUNDS` to that player only; popup with a 10 s timer. Return: `DUEL_INBOUNDS`; popup hidden [UE7]. Documented.
- Every end, including decline and cancel: `DUEL_FINISHED` with no arguments, to both; popups hidden [UE7][W4]. Documented.
- Then the winner line in chat as `CHAT_MSG_SYSTEM` (`DUEL_WINNER_KNOCKOUT` or `DUEL_WINNER_RETREAT`, assumed). The server sends "finished" before "winner" [V4][C4].
- A cancel may show `ERR_DUEL_CANCELLED` (assumed).

## Limits and timing

- Countdown 3 s. Times are kept in whole seconds, so allow about 1 s of error.
- Distance from the flag:

| Source | Warning | Back inside | Time to return |
|---|---|---|---|
| vmangos (changed on purpose from 50) | over 75 yd | within 70 yd | 10 s |
| cmangos, TrinityCore, ForeverCore | over 50 yd | within 40 yd | 10 s |

- Popup timeout for a request: 60 s, then the client declines [UE7]. No server timeout was found.

## Races

- Both challenge each other: the second finds the target has a duel (step 4 above).
- Accept after a cancel: ignored.
- Accept sent twice: the second is ignored (vmangos restarts the countdown if it is still running).
- Logout request while a duel exists: cmangos, TrinityCore and ForeverCore refuse it, even for a pending request. vmangos does not check. The sources disagree. [C4][T2][F3][V4]
- Logout or disconnect that removes the character: vmangos and cmangos end it as "fled" (the one leaving loses, with a winner line). TrinityCore and ForeverCore end it with no winner. [V4][C4][T2][F3]
- Closing the popup with Escape declines.

## Not settled

1. Event order for request, accept, countdown, end. Probe: all `DUEL_*`, `CHAT_MSG_SYSTEM`, `UI_ERROR_MESSAGE`, `UI_INFO_MESSAGE` with times, on both characters.
2. Warning distance. Probe: the player walks away; record the position or range checks at `DUEL_OUTOFBOUNDS` and `DUEL_INBOUNDS`, and the time to `DUEL_FINISHED`.
3. Winner line after a forfeit on Forever. Probe: the chat line and which character typed the forfeit.
4. Logout with a pending or running duel. Probe: events and messages after the player's logout click.
5. Challenge while already dueling. Probe: events on all characters after the player's second challenge.

# Summon

A warlock or a meeting stone offers to bring the player to another place. The player accepts or declines.

## Request

- Accept: `C_SummonInfo.ConfirmSummon()`. Decline: `C_SummonInfo.CancelSummon()` (both).

## Checks

The answer, in order:
1. The player is dead or in combat: ignored, and the offer stays. [V5][T4]
2. Declined: the offer ends. TrinityCore tells the group. [V5][C5][T4]
3. The offer is older than 2 minutes: nothing happens. [V5][C5][T4]
4. cmangos also ignores an answer to another summoner than the last one. [C5]

## Success

- The offer ends, a flight stops, and the player goes to the stored place. [V5][C5][T4]
- A new offer replaces the old one. [V5]

## Client view

- Offer: `CONFIRM_SUMMON`. The name, the area and the time left come from `C_SummonInfo`.
- Arrival, game, Forever, an earlier build, 14 accepted summons [R2]:
  - Within one zone (a city and the zone around it): only `ZONE_CHANGED_NEW_AREA`, 0.32 to 0.93 s after the call of `ConfirmSummon`. The start of the one with 0.93 s is unknown.
  - Farther: `PLAYER_ENTERING_WORLD(false, false)` 2.40 to 4.01 s after the call, then `ZONE_CHANGED_NEW_AREA` 0.24 to 2.73 s later.
  - The same continent does not make a place near. A neighbor zone was not recorded.

## Not settled

1. The arrival on Era. No recording exists.
2. The place of the loading screen events among the others. The source lists the names without times.

# The offline server

`tests/fake_meetserver.lua` picks these where the sources disagree or are silent.
- Finder: another post before the answer replaces the first. A full group and a logout end the listing.
- Battleground: 3 queues at once unless the test sets `queueLimit`. The invitation lasts 80 s on Era and 90 s on Forever. A Deserter or a player above the level loses the place on entering. A group join by a member who does not lead is refused on Forever only. Failures are chat lines on Era and red errors on Forever. Deserter lasts 15 minutes. A group join uses the player's own queues and Deserter for the `member-` failures. A logout ends the queue but not the match. A reload ends neither.
- Duel: a second challenge is refused without a message. A second accept does not start the countdown again. The one who gives up loses and did not flee. The time to return is 10 s. A death by someone else ends the duel without a winner.
- Summon: after a refused answer in combat or death the prompt stays. 2.88 s for a far place and 0.62 s for a near one, on both clients. The zone follows the world after 620 ms on Forever, the only pair that the source gives. A far summon is a flight from a duel, also before the fight starts.
- Every other order of events is assumed.

## Sources

All read on 2026-12-25, those of the summon on 2026-12-27. Paths are under the clone roots. vm (vmangos) = vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era, 1.12). cm (cmangos) = cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era, 1.12). fc (ForeverCore) = Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever). tc (TrinityCore) = TrinityCore/TrinityCore 9ad22a3cd49c58a18dedb8a2c0835e4918faafec (modern). UI paths are under Interface/AddOns in build/wus-classic_era (Era) and build/wus-forever (Forever, version 1.60.1.71619).

- [V0] vm src/game/LFG/LFGHandler.cpp 31-110. Era.
- [C0] cm src/game/LFG/LFGHandler.cpp 34-152. Era.
- [V1] vm src/game/Handlers/BattleGroundHandler.cpp 36-650. Era.
- [V2] vm src/game/Battlegrounds/BattleGroundMgr.cpp 397-449, 625-665, 897-972, 1033-1057, 1731-1800; BattleGroundMgr.h 45. Era.
- [V3] vm src/game/Group/Group.cpp 2089-2181; Objects/Player.cpp 18754-18787; Battlegrounds/BattleGroundDefines.h 120-122; SharedDefines.h 123; Server/WorldSession.cpp 736-750; World.cpp 780. Era.
- [V4] vm Handlers/DuelHandler.cpp 30-71; Spells/SpellEffects.cpp 4653-4766; Spells/Spell.cpp 6180-6205; Objects/Unit.cpp 768-867, 955-989; Objects/Player.cpp 1855-1862, 2207, 6659-6843, 17302-17316; Server/WorldSession.cpp 805-840; Maps/Map.cpp 1214-1232; Objects/Player.cpp 315-324; Handlers/MiscHandler.cpp 280-302. Era.
- [C1] cm src/game/BattleGround/BattleGroundHandler.cpp 36-68, 91-256, 364-680. Era.
- [C2] cm BattleGround/BattleGroundQueue.cpp 452-481, 943-1045; BattleGround/BattleGroundMgr.cpp 884-894. Era.
- [C3] cm Groups/Group.cpp 1246-1288; Entities/Player.cpp 17939-17995; Server/WorldSession.cpp 625-665; BattleGround/BattleGround.h 92-95; BattleGround/BattleGround.cpp 1333-1344; World/World.cpp 708; Globals/SharedDefines.h 110. Era.
- [C4] cm Combat/DuelHandler.cpp 25-93; Spells/SpellEffects.cpp 4241-4323; Entities/Player.cpp 689-700, 2280-2311, 7033-7135, 16637-16653; Entities/Unit.cpp 1180-1188, 1258-1276; Entities/MiscHandler.cpp 270-300; Server/WorldSession.cpp 724-736; Maps/Map.cpp 1220-1232. Era.
- [T0] tc src/server/game/Server/Protocol/Opcodes.cpp 665-667. Modern.
- [T1] tc Handlers/BattleGroundHandler.cpp 67-500; Battlegrounds/BattlegroundQueue.cpp 437-470, 1036-1070; Battlegrounds/Battleground.h 135-138; Battlegrounds/Battleground.cpp 1138-1148; Miscellaneous/SharedDefines.h 206; Server/WorldSession.cpp 590-605; Groups/Group.cpp 1176-1268; Entities/Player/Player.cpp 24376-24401; World/World.cpp 646. Modern.
- [T2] tc Entities/Unit/Unit.cpp 1176-1188, 11554-11559; Entities/Player/Player.cpp 379-383, 7678-7750; Server/WorldSession.cpp 668-676; Handlers/MiscHandler.cpp 243-267. Modern.
- [F1] fc src/server/game/Handlers/GuildHandler.cpp 993-1530; Groups/GroupFinderListings.h 1-45; Groups/Group.cpp 535-560, 1661-1664; Server/Protocol/Opcodes.cpp 653-663, 975; scripts/Custom/Classic/world/classic_discord_commands.cpp 65-92. Forever.
- [F2] fc Handlers/BattleGroundHandler.cpp 69-564; Battlegrounds/Battleground.h 136-139; Server/WorldSession.cpp 676-690; Entities/Player/Player.cpp 26470-26501. Forever.
- [F3] fc Handlers/DuelHandler.cpp 18-106 (same as tc); Spells/SpellEffects.cpp 3418-3497; Entities/Player/Player.cpp 410-416, 1432-1436, 8613-8760, 24097-24109; Server/WorldSession.cpp 761; Entities/Unit/Unit.cpp 989-1001, 1231-1250; Handlers/MiscHandler.cpp 243-290. Forever.
- [V5] vm Handlers/MovementHandler.cpp 970-976; Objects/Player.cpp 19713-19751. Era.
- [C5] cm Entities/Player.cpp 18952-18980. Era.
- [T4] tc Handlers/MovementHandler.cpp 768-774; Entities/Player/Player.cpp 26109-26182. Modern.
- [R2] WuberAddon/wuber 922acd6a4506807cd0964c3232270ba63cd9964b, tests/rec/real_summon_test.lua 4-15. Forever 1.60.1.70938 to 71037.
- [UE1] Era Blizzard_GroupFinder_VanillaStyle: Listing.lua 25-270 and 600-720, Browse.lua 95-265, ParentFrame.lua 10-60.
- [UE2] Era Blizzard_APIDocumentationGenerated: LFGListInfoDocumentation.lua, LFGConstantsDocumentation.lua 129.
- [UE3] Era Blizzard_UIPanels_Game/Classic/BattlefieldFrame.lua 22-180.
- [UE4] Era Blizzard_Minimap/Classic/Minimap.lua 290-350.
- [UE5] Era Blizzard_GroupFinder/Classic/PVPHelper.lua 65-110, PVPHelper.xml 165-184.
- [UE6] Era Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua 380-392; Blizzard_ChatFrameBase/Shared/SlashCommands.lua 645-660.
- [UE7] Era Blizzard_StaticPopup_Game/GameDialogDefs.lua 1894-1915 and Classic/GameDialogDefs.lua 1200-1310; Blizzard_UIParent/Vanilla/UIParent.lua 596-606; Blizzard_StaticPopup/StaticPopup.lua 22, 454-459.
- [UF1] Forever Blizzard_GroupFinder_VanillaStyle: TOC, Listing.lua 264-332, Browse.lua.
- [UF2] Forever LFGListInfoDocumentation.lua, LFGConstantsDocumentation.lua 143.
- [UF3] Forever PvpInfoDocumentation.lua 1152-1161.
- [UF4] Forever Blizzard_PVPUI TOC (excludes camelot); Blizzard_LFGUtil TOC.
- [UF5] Forever Blizzard_StaticPopup_Game/Mainline/GameDialogDefs.lua 83-110; Blizzard_QueueStatusFrame/Mainline/QueueStatusFrame.lua.
- [UF6] Forever Blizzard_LFGUtil/Mainline/PVPHelper.lua 1-60, 325-362.
- [UF7] Forever DuelInfoDocumentation.lua; Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua 449; Blizzard_ChatFrameBase/Shared/SlashCommands.lua 654-658.
- [UF8] Forever Blizzard_Game/Shared/EventImplementation.lua 139-142, 224-232.
- [W1] warcraft.wiki.gg "UPDATE_BATTLEFIELD_STATUS".
- [W2] warcraft.wiki.gg "API AcceptBattlefieldPort".
- [W3] warcraft.wiki.gg "API GetBattlefieldStatus".
- [W4] warcraft.wiki.gg "DUEL_FINISHED".
- [R] docs/contracts.md line 196. No recording of duel or listing events was found there.
