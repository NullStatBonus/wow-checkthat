# Party and raid groups
A player invites others, answers an invite, leaves or removes members, hands over the lead, turns a party into a raid, arranges raid subgroups and assistants, and runs ready checks.

Reading guide: "Era" rules come from two 1.12 emulators ([V] and [C]). Each is a **1.12 rule, not confirmed for 1.15**. "Forever" rules come from ForeverCore [F]. No check here is confirmed by a live recording. The order of a few events is (see "Recorded").

## Request
| Action | Era (client 1.15) | Forever (client 1.60) |
|---|---|---|
| Invite | `C_PartyInfo.InviteUnit(name)`, `/invite`, unit menu | same |
| Answer | popup `PARTY_INVITE`: `AcceptGroup()`, `DeclineGroup()` | same |
| Leave | `C_PartyInfo.LeaveParty()` / `LeaveParty()` | `C_PartyInfo.LeaveParty(category)`; `ConfirmLeaveParty` for special cases |
| Remove | `C_PartyInfo.UninviteUnit(name)`, `/uninvite`, unit menu | `C_PartyInfo.UninviteUnit(name, reason, exactNameMatch)` |
| New leader | `C_PartyInfo.PromoteToLeader(unitOrName, exact)` | same |
| Assistant | `C_PartyInfo.PromoteToAssistant`, `DemoteAssistant` | same |
| Raid | `ConvertToRaid()` / `C_PartyInfo.ConvertToRaid()`; `ConvertToParty` exists in the UI code | `C_PartyInfo.ConvertToRaid()`, `ConvertToParty()` |
| Subgroups | `SetRaidSubgroup(raidIndex, subgroup)`, `SwapRaidSubgroup(index1, index2)` (raid window drag) | same |
| Ready check | `C_PartyInfo.DoReadyCheck()`, answer `C_PartyInfo.ConfirmReadyCheck(bool)` | same |
| Loot method | `C_PartyInfo.SetLootMethod(method, name, threshold)`, `/ffa`-style commands, unit menu | `C_PartyInfo.SetLootMethod(method, name)`, returns a success flag |

Client-side checks before sending:
- `/invite` with no name uses the target's name; with no target it shows ERR_NO_TARGET_OR_NAME; a too long name shows ERR_NAME_TOO_LONG2. (Era, [U1])
- `/readycheck` sends only if the player is leader or assistant. (Era and Forever, [U4])
- Forever marks most group calls as restricted (protected) functions: convert, promote, demote, ready check, answer, loot method, uninvite. Invite and leave are not marked. [U5]
- Forever can show a `CONVERT_TO_RAID` popup when an invite needs a raid (seen in the group finder path). Whether a plain invite to a full party triggers it is unknown. [U5]
- Other checks made inside the client engine are unknown.

Invite popup: it lasts 60 seconds in the UI code. Closing it any way other than Accept calls `DeclineGroup()`, including timeout and a cancel event. So a timeout reaches the server as a decline. [U2][U3]

## Checks

### Invite (order as the server makes them)
Era, two emulators:
1. Name not valid or not online: `no-such-player`, ERR_BAD_PLAYER_NAME_S. Both. [V1][C1]
2. Inviting yourself: [C] gives `no-such-player`. [V] has no explicit check: with no group nothing happens and no message shows; in a group, or holding a pending invite, it gives `target-busy`. [V1][C1]
3. Other faction (normal server): `wrong-faction`, ERR_PLAYER_WRONG_FACTION. Both. [V1][C1]
4. [C] only: both are in different copies of the same instance map: `target-busy`, ERR_ALREADY_IN_GROUP_S. [C1]
5. Target ignores the inviter: `ignored`, ERR_IGNORING_YOU_S. Both. [V1][C1]
6. Target is in a group or holds a pending invite: `target-busy`, ERR_ALREADY_IN_GROUP_S. Both. A battleground group does not count. [V1][C1]
7. Inviter is in a group but is not leader or assistant: `not-leader`, ERR_NOT_LEADER. Both. [V1][C1]
8. Group already holds its maximum (5 party, 40 raid): `group-full`, ERR_GROUP_FULL. Both. Only members count, not pending invites. [V1][C1]
9. Inviter has no group yet but already has a pending invite out:
   - [V]: the second invite does nothing and shows nothing. [V1][V3]
   - [C] and [F]: the second invite joins the same pending group. [C1][F1]
10. Inviter holds an unanswered invite from someone else and invites. [V]: nothing happens, no message. [C] and [F]: nothing if that group is not made yet; else `not-leader`. [V1][C1][F1]

Forever [F1], in order: `no-such-player` (also for yourself, and for a game master on some setups); `wrong-faction`; other copy of the same instance map: ERR_TARGET_NOT_IN_INSTANCE_S; target inside an instance on another dungeon difficulty, or ignoring you: ERR_IGNORING_YOU_S; inviter below a minimum level and not on the target's friend list: ERR_INVITE_RESTRICTED (the default minimum is 1, so it never fires by default); `target-busy`; `not-leader`; `group-full`. For a grouped target, Forever also sends that target an "you were invited but cannot accept" notice (unchanged TrinityCore). The name may arrive as Name-Realm or as a unit id.

### Accept
1. No pending invite: ignored silently. All. [V2][C2][F2]
2. The invite is removed first, whatever follows.
3. Group full: `group-full`, ERR_GROUP_FULL shown to the accepter. All. [V2][C2][F2]
4. First accept (group not made yet) and leader offline: [F] drops the whole pending group silently. [V] and [C] would still make it, but a leader logout has normally removed the invite already (see Races). [V2][C2][F2]

### Decline
No pending invite: ignored. Otherwise the invite is removed. The inviter, if online, is told (ERR_DECLINE_GROUP_S, client mapping assumed). A group that was never made is destroyed when no invitee is left. All. [V2][C2][C6][F2][F6]

### Leave
1. Not in a group and no own pending invite: ignored.
2. Inside a battleground: refused ([V] silent, [C] shows ERR_NOT_LEADER, [F] silent). [V4][C4][F3]
3. Leader with only a pending invite out: [C] and [F] cancel the pending group and report a normal leave. [V] ignores it. [V4][C4][F3]

### Remove a member
1. Aiming at yourself: ignored. All. [V5][C3][F3]
2. Not in a group: ERR_NOT_IN_GROUP.
3. Not leader or assistant: ERR_NOT_LEADER.
4. Target is the leader: ERR_NOT_LEADER (an assistant cannot remove the leader).
5. Battleground: refused with an error. [V]: an internal battleground error; [C]: ERR_NOT_IN_GROUP; [F]: ERR_INVITE_RESTRICTED. [V6][C5][F7]
6. Target is a member: removed. Target holds a pending invite from this group: the invite is withdrawn. Otherwise `not-member`, ERR_TARGET_NOT_IN_GROUP_S.
Order of 2 to 5 differs a little between sources: [V] checks leader-target before permission, [C] and [F] check permission first. [V6][C5][F7]
- Before the group exists no source can withdraw an invite. All answer ERR_NOT_IN_GROUP, except [V] removing by name, which is silent. [V5][V6][C3][C5][F3][F7]
- [V], removing by name: a name that is neither member nor invitee gets `not-member` before any permission check. [V5]

### Promote leader
Not in a group, not the leader, target offline, or target not in the same group: silently ignored. All. [V5][C3][F3] Promoting yourself: ignored in [V]; [C] and [F] do not check it (the client UI does not offer it, assumed).

### Assistant
- Sender must be leader; the group must be a raid, else nothing. All. [V7][C7][F5]
- Target: [V] must be online, in the group, and not the sender. [C] and [F] accept any member, offline too. [V8][C4][F8]

### Convert to raid
Not in a group, in a battleground, not the leader, or fewer than 2 members: silently ignored. All. No level check in any source. [V7][C4][F4]

### Move or swap subgroups
1. Not leader or assistant: ignored.
2. Move: subgroup must be 1 to 8 and have fewer than 5 members, else ignored.
3. Swap: both must be members in different subgroups, else ignored.
4. Not a raid: ignored.
Offline members can be moved and swapped. All failures are silent. [V7][V9][C4][C8][F5][F9]

### Ready check
- Start: in a group, and leader or assistant; else silently ignored. Works in a 5-player party in all three servers (no raid test). [V10][C9][F5]
- Answer: any group member. No check that a check is running in [V] and [C]; [F] ignores answers when none runs. [V10][C9][F10]
- [F] ignores a new start while one is running. [F10]

### Loot method
1. Sender must be the group leader; else ignored. All. [V11][C10][F3]
2. [V]: method number must be known; for master loot the chosen looter must be a member. No threshold check. [C]: no checks at all. [F]: known method, threshold between uncommon and artifact, master looter a member, and not a dungeon finder group. [V11][C10][F3]
- TrinityCore has loot method changes switched off; ForeverCore switches them on. [T1][F3]

## Success

### Invite
Target gets the invite. Inviter gets an "ok" result (chat line ERR_INVITE_PLAYER_S, assumed). No group exists yet: it is made on the first accept.

### First accept (all-or-nothing: group creation plus the accepter)
Group is made with the inviter as leader and member 1. Defaults: party, group loot, uncommon threshold. The accepter joins as member 2. Every member gets the new roster. Forever: a setting keeps group loot; without it the TrinityCore default is personal loot. [V3][F11]

### Later accept
Member is added at the end of the join order. In a raid, into the lowest subgroup with room. Everyone gets the roster. [V3][F12]

### Leave or remove, more than 2 members
Member is dropped; the leaver gets an empty "not in a group" roster. A removed (kicked) player also gets a "you were removed" notice (ERR_UNINVITE_YOU, mapping assumed): [C] and [F] yes; **[V] sends no notice**, only the empty roster. If the leaver was leader, a new leader is named (below). Others get the roster. [F]: if fewer than 2 online members remain, the group disbands, even with offline members still listed. [V12][C11][F13]

### Leave or remove, exactly 2 members
The group disbands. Both lose it. [V] and [C] send only the empty roster: no "group disbanded" notice and no "you were removed" notice. [F] sends a "group disbanded" notice (ERR_GROUP_DISBANDED) to both, also on a kick. **Sources disagree.** [V12][C11][F13][F14]
A plain leave also returns an "ok" leave result to the leaver (ERR_LEFT_GROUP_YOU, assumed), in all three.

### Who leads after the leader leaves
- [V], [C]: online members only; in a raid the first online assistant in join order, else the first online member. If nobody is online, the first member in the list. Others are told the new leader's name. [V13][C12]
- [F]: the first online member in join order, assistants not preferred. If nobody is online, the group disbands. [F13]

### Promote
Leader changes; all get a "new leader" notice (ERR_NEW_LEADER_S / ERR_NEW_LEADER_YOU, assumed) and the roster. [F] also removes the assistant mark from the new leader. [V] and [C] do not. The old leader becomes a normal member. [V5][V13][F15]

### Convert to raid
Group becomes a raid; all current members are in subgroup 1. Sender gets an "ok" result. For its text see "Recorded". All get the roster. [V7][V14][F4]

### Convert back to party (Forever only)
Leader only, at most 5 members; all go back to subgroup 1. The battleground and 2-member checks of convert to raid apply. More than 5: the sender still gets the "ok" result, but nothing changes and no roster follows. 1.12 has no such request. [F4][F16]

### Subgroups and assistants
The flag or subgroup changes; all get the roster. A swap changes both or neither. [F] also has "everyone is assistant", leader only. [F5]

### Ready check
- [V], [C]: the request goes to all members (the starter too). Each answer goes **only to the leader**, so an assistant who started it sees no answers. No finish message, no timer, nothing for offline members. **1.15 almost surely differs** (its client shows answers per unit). [V10][C9]
- [F]: first a "not ready" answer for each offline member, then "started" with a 35 s duration to all. If everyone but the starter is offline, "finished" also goes out before "started". The starter counts as answered but no answer message is sent for them. Each answer goes to all. It ends when everyone has answered, or after 35 s; all get "finished". [F10]

## Client view
Events below are not recorded in the game. Payloads: **documented** (Blizzard UI docs, wiki). Which fire and in what order: **assumed**.

| Case | Events (assumed order) |
|---|---|
| Invite received | `PARTY_INVITE_REQUEST(name, isTank, isHealer, isDamage, ..., inviterGUID, questSessionActive)` (documented). Era handler reads fewer arguments than Forever, which has one more (cross-shard) [U2][U3] |
| Invite sent | system chat line only |
| Invite refused | error line only; no roster events |
| Invitee declines | inviter: system line; no roster events |
| Invite withdrawn or pending group destroyed | none in the three servers: the popup stays until the player closes it or it times out. `PARTY_INVITE_CANCEL` exists in the client (documented) but no source read sends it |
| Join | joiner: `GROUP_JOINED(category, guid)`, `GROUP_ROSTER_UPDATE`; others: `GROUP_ROSTER_UPDATE`; first member of a new group may also get `GROUP_FORMED` |
| Leave, kick, disband | `GROUP_LEFT(category, guid)`, `GROUP_ROSTER_UPDATE` for the one leaving; others `GROUP_ROSTER_UPDATE` |
| New leader | `PARTY_LEADER_CHANGED`, `GROUP_ROSTER_UPDATE` |
| Loot method | `PARTY_LOOT_METHOD_CHANGED`, `GROUP_ROSTER_UPDATE` |
| Convert, subgroup, assistant | `GROUP_ROSTER_UPDATE` |
| Ready check | `READY_CHECK(initiatorName, timeLeft)` (documented), then `READY_CHECK_CONFIRM(unit, isReady)` per answer, then `READY_CHECK_FINISHED(preempted)` |
| Silent failures above | no event at all |

Documented notes:
- `READY_CHECK_CONFIRM` fires twice for a player in your own subgroup (raid token and party token). [W1]
- The wiki says the time left is usually 30 s. [F] uses 35 s. **Disagreement.**
- The starter's own UI does not show the answer buttons. At finish without preemption, a non-starter whose answer frame is still open (no answer) gets the chat line READY_CHECK_YOU_WERE_AFK; unit frames still waiting turn to "away". `GROUP_LEFT` closes the frame. (Era and Forever UI, [U6])

**The offline server** (`tests/fake_group.lua`) picks these where the sources disagree or are silent. An invitation of yourself gives `no-such-player`. A second invitation joins the same pending group. On Era a removed player hears ERR_UNINVITE_YOU, and a pair ends without a line. On Forever the player who leaves a pair hears only ERR_LEFT_GROUP_YOU, and the one who stays hears ERR_GROUP_DISBANDED. A leave with only open invitations tells ERR_LEFT_GROUP_YOU there, and does nothing on Era. A player with open invitations of their own cannot be invited. A ready check asks the members of that moment and lasts 30 seconds and every member hears each answer. It ends when nobody who is still in the group has an answer open. The client itself ends the check, and forgets it at a reload. All requests of a group arrive in the order they were sent.

**Recorded** (Forever 1.60.1.70938 to 71037, an earlier build, published by an addon author): an invitation tells `PARTY_INVITE_REQUEST` and then the system line in one frame. At the end of the player's group `CANCEL_SUMMON` always comes with the system line. The empty roster came 37 to 157 ms earlier in 18 of 20 cases. `GROUP_LEFT` came first, then `CHANNEL_UI_UPDATE`, then the roster. The recording shows `<->` as its second argument, which can be a placeholder. The simulator gives the GUID of the group. Others hear the line of a new member before the roster. "Party converted to Raid" was heard 3 times and "Looting set to Group Loot." 49 times, without a note of what caused each. The simulator tells them for a conversion and a change of the loot method, before the events. The line for the way back to a party is assumed. Era has no recording.

## Limits and timing
- Party 5, raid 40, 8 subgroups of 5. All.
- Pending invites are not counted against the size, so extra accepts fail with ERR_GROUP_FULL.
- Server invite expiry: none found in any source. The only limit seen is the client popup's 60 s.
- Invite rate throttle: none found in the handlers read. The live game: unknown.
- Offline leader handover:
  - [V], [C]: after 300 s offline (server setting, default) the lead passes to an online member (assistant first in a raid) and is announced. If nobody is online, nothing happens. [V13][V15][C12][C13]
  - [F]: after 120 s; same preference; the timer stops if the leader returns. TrinityCore base. [F17][F18]
  - Live value: unknown.
- Ready check length: [F] 35 s, wiki about 30 s, 1.12 servers none. Live: unknown.

## Races
- Two people invite the same player: the first wins; the second gets `target-busy`.
- Repeated invite of a player who already holds your invite: `target-busy`.
- Repeated accept or decline: the second is ignored.
- Two invitees accept for the last slot: the later one gets `group-full` and loses the invite.
- Leader logs out with an unanswered first invite: the leader's own entry is dropped. [V] destroys the pending group. [C] and [F] destroy it only if at most one invitee remains; with several, [C] can still form it with an offline leader, [F] drops it at the first accept. The invitee is told nothing. [V16][C6][F6]
- Invitee logs out: the invite is dropped as if declined, with no message to the inviter. [V16][C14][F19]
- Member logs out: stays in the group and shows offline; others get an update. Exception: **[C] (standard build) removes a member who logs out cleanly from a non-raid party**; a lost connection does not remove them. [V] and [F] keep them. **Disagreement**, 1.15 keeps them (assumed). [C14][V16][F19]
- Login: the returning member gets the roster; others see them online. [V17][C15][F18]
- Lost reply: nothing is resent. The roster sent at the next change or login is the truth (assumed).
- Closing the invite popup declines (see Request). Closing the ready check window does not answer (assumed).

## Not settled
The probe only records. Record for each: the Lua call seen (hook it), every event with arguments and order, system and error messages, and before and after: `GetNumGroupMembers`, `IsInGroup`, `IsInRaid`, `GetRaidRosterInfo` for each index, `UnitIsGroupLeader`, `GetLootMethod`. Do on both clients.

1. Event order on join: the player accepts an invite. Also record it on the inviter for the first and for a later member.
2. Invite errors: the player invites an unknown name, themselves, an ignoring player, a grouped player, and as a plain member. Record the exact message.
3. Two invites before the first answer: the player invites two people. Record whether both get the popup.
4. Two-member group ends: one leaves, then in a new group the leader removes the other. Record the messages on both sides (disbanded? removed?).
5. Kick from a group of 3: does the kicked player see ERR_UNINVITE_YOU?
6. Pending invite cancelled: the inviter leaves or logs out before an answer. Record on the invitee whether `PARTY_INVITE_CANCEL` fires and whether the popup stays, and timestamps.
7. Popup timeout: the invitee waits. Record the seconds to hide and the inviter's message.
8. Leader offline: the leader logs out. Record time until `PARTY_LEADER_CHANGED` and who leads; in a raid with an assistant who joined later than another member.
9. Clean logout from a party of 3: is the member still listed, offline?
10. Ready check: started by the leader, and by an assistant. Record `READY_CHECK` time left, each `READY_CHECK_CONFIRM` unit token on the starter and on a bystander, the `READY_CHECK_FINISHED` time and flag, with one offline member and one who does not answer.
11. Convert to raid as leader, with a party of 2, and invite a sixth person without converting. Record popup, messages, minimum level effects.
12. Loot method change: record events, chat lines, and the threshold after a change to and from master loot; and what happens when the master looter leaves or goes offline. [V] reassigns an offline master looter at the group's next kill, to an online leader or assistant, or falls back to group loot at uncommon. [C] uses group loot for that corpse only when the master has no claim on it. [F]: none found in the lines read. [V18][C16]
13. New leader who was an assistant: is the assistant mark gone?
14. Forever only: whether an invite to a grouped player shows any message to that player.

## Sources
All read 2026-12-25. [V] = vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era rules, 1.12). [C] = cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era rules, 1.12). [F] = Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever). [T] = TrinityCore 9ad22a3cd49c58a18dedb8a2c0835e4918faafec (modern).
Paths: VH = src/game/Handlers/GroupHandler.cpp, VG = src/game/Group/Group.cpp, CH = src/game/Groups/GroupHandler.cpp, CG = src/game/Groups/Group.cpp, FH = src/server/game/Handlers/GroupHandler.cpp, FG = src/server/game/Groups/Group.cpp.
- [V1] VH 55-155 · [V2] VH 156-230 · [V3] VG 123-170, 261-431 · [V4] VH 320-335 · [V5] VH 219-320 · [V6] src/game/Objects/Player.cpp 20369-20385 · [V7] VH 456-500; VG 238-260 · [V8] VH 540-560 · [V9] VH 500-540; VG 1820-2088 · [V10] VH 562-600; VG 1507-1533 · [V11] VH 335-365 · [V12] VG 432-530, 545-646; Player.cpp 2941-2955 · [V13] VG 1460-1485, 1666-1790 · [V14] src/game/Group/Group.h 397-408 · [V15] src/game/World.cpp 807, 2063-2066 · [V16] src/game/Server/WorldSession.cpp 795-815; Player.cpp 2919-2940 · [V17] VG 1435-1458 · [V18] src/game/Objects/Unit.cpp 1039-1083
- [C1] CH 55-184 · [C2] CH 185-228 · [C3] CH 250-363 · [C4] CH 364-546 · [C5] src/game/Entities/Player.cpp 19445-19458 · [C6] Player.cpp 2702-2728 · [C7] CH 527-546; src/game/Groups/Group.h 224-230 · [C8] CH 492-526, 901-944 · [C9] CH 547-582 · [C10] src/game/Loot/LootHandler.cpp 240-261 · [C11] CG 386-560; Player.cpp 2729-2745 · [C12] CG 746-780, 947-991 · [C13] src/game/World/World.cpp 724, 1638 · [C14] src/game/Server/WorldSession.cpp 690-706 · [C15] CG 728-745 · [C16] src/game/Loot/LootMgr.cpp 1698-1704
- [F1] FH 65-207 · [F2] FH 208-280 · [F3] FH 281-435 · [F4] FH 483-508; FG 314-398 · [F5] FH 519-640, 678-689 · [F6] src/server/game/Entities/Player/Player.cpp 2303-2325 · [F7] Player.cpp 29115-29164 · [F8] FG 1811-1850 · [F9] FG 1062-1186 · [F10] FG 1515-1620; src/server/game/Groups/Group.h 57 · [F11] FG 150-200 · [F12] FG 470-530 · [F13] FG 600-715 · [F14] FG 761-830 · [F15] FG 716-760 · [F16] FG 338-398 · [F17] FG 99-149, 1913-1922 · [F18] src/server/game/Handlers/CharacterHandler.cpp 1730-1738 · [F19] src/server/game/Server/WorldSession.cpp 730-745
- [T1] TrinityCore src/server/game/Handlers/GroupHandler.cpp, compared with [F] by diff; the loot method handler body is commented out. Ready check, offline leader timer, invite and leader logic in [F] are TrinityCore's, unchanged in substance. ForeverCore differs in: invite by unit id or Name-Realm, loot method enabled, group loot default for new groups, subgroup reset on convert to party, role setting and group finder or bot hooks.
- Client code (build/wus-classic_era = Era, build/wus-forever = Forever; paths under Interface/AddOns):
  - [U1] Era Blizzard_ChatFrameBase/Classic/SlashCommandsOverrides.lua 161-175
  - [U2] Era Blizzard_UIParent/Vanilla/UIParent.lua 433-445; Blizzard_StaticPopup_Game/GameDialogDefs.lua 1184-1208; Blizzard_StaticPopup/StaticPopup.lua 22, 450-457
  - [U3] Forever Blizzard_Game/Classic/EventImplementation.lua 61-72; Blizzard_StaticPopup_Game/GameDialogDefs.lua 1309-1331
  - [U4] Blizzard_ChatFrameBase/Shared/SlashCommands.lua 1214-1217
  - [U5] Forever Blizzard_APIDocumentationGenerated/PartyInfoDocumentation.lua 60-610; Blizzard_StaticPopup_Game/GameDialogDefs.lua 1916-1925; Blizzard_LFGUtil/Mainline/LFGUtil.lua 115-119
  - [U6] Era Blizzard_ReadyCheck/Classic/ReadyCheck.lua 22-135; Forever Blizzard_FrameXML/Mainline/ReadyCheck.lua 36-60
- [W1] warcraft.wiki.gg pages: "Event:PARTY INVITE REQUEST", "Event:GROUP ROSTER UPDATE", "Event:GROUP JOINED", "Event:GROUP LEFT", "Event:GROUP FORMED", "Event:PARTY LEADER CHANGED", "Event:READY CHECK", "Event:READY CHECK CONFIRM", "Event:READY CHECK FINISHED", "Event:PARTY INVITE CANCEL", "Event:PARTY LOOT METHOD CHANGED", "API C PartyInfo.InviteUnit", "API C PartyInfo.ConvertToRaid".
- Recordings: docs/contracts.md searched; no party or raid flow entries (only that ready check status is nil outside a check).
