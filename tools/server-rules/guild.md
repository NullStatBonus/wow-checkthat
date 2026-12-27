# Guild

A player invites others, answers an invite, leaves, removes, promotes or demotes members, edits ranks, the message of the day and notes, hands over or disbands the guild, and asks for the roster.

"Vanilla servers" below means vmangos [V] and cmangos [C] (1.12 rules). Every rule tagged only [V] or [C] is a **1.12 rule, not confirmed for 1.15**. "Modern servers" means TrinityCore [T] and ForeverCore [F]. ForeverCore's guild handling is mostly unchanged TrinityCore; the differences used here are named.

Client tags on the checks: a rule tagged [V] or [C] applies to **Era**, a rule tagged [T] or [F] applies to **Forever**, and a rule with both kinds of tag applies to **both**. Forever rules from [T] are medium to low confidence, because the live 1.60 server may keep vanilla behaviour.

## Request

Both clients use the C_GuildInfo namespace for most actions. Names come from Blizzard's UI code [B].

| Action | Call | Era UI | Forever UI |
|---|---|---|---|
| Invite | C_GuildInfo.Invite(name) | /ginvite, popup ADD_GUILDMEMBER (48 letters) | same |
| Accept / decline | AcceptGuild(), DeclineGuild() | popup GUILD_INVITE | GuildInviteFrame (assumed from TOC load rules) |
| Leave | C_GuildInfo.Leave() | /gquit calls it at once; the menu asks CONFIRM_GUILD_LEAVE first | same |
| Remove | C_GuildInfo.Uninvite(name) | /gremove, popup REMOVE_GUILDMEMBER | also C_GuildInfo.RemoveFromGuild(guid) |
| Promote / demote | C_GuildInfo.Promote(name), Demote(name) | /gpromote, /gdemote, roster buttons | also C_GuildInfo.SetGuildRankOrder(guid, rankOrder) |
| New leader | C_GuildInfo.SetLeader(name) | /gleader; menu asks CONFIRM_GUILD_PROMOTE | same |
| Disband | C_GuildInfo.Disband() | /gdisband only for the leader, popup CONFIRM_GUILD_DISBAND | same |
| Message of the day | C_GuildInfo.SetMOTD(text) | /gmotd, popup SET_GUILDMOTD (128 letters) | guild info panel |
| Info text | C_GuildInfo.SetInfoText(text) | info box (500 letters) | guild info panel |
| Notes | C_GuildInfo.SetNote(guid, text, isPublic) | popups SET_GUILDPLAYERNOTE, SET_GUILDOFFICERNOTE (31 letters) | same |
| Ranks | GuildControlAddRank, GuildControlDelRank, GuildControlSetRank, GuildControlSetRankFlag, GuildControlSaveRank | guild control popup in the Friends frame | Blizzard_GuildControlUI, also GuildControlShiftRankUp/Down |
| Roster | C_GuildInfo.GuildRoster() | on opening the guild tab | same |

Client checks before it sends anything:
- Slash commands reject a name that is longer than the maximum name length (ERR_NAME_TOO_LONG2). Invite and remove fall back to the target's name when none is typed. Both [B].
- Era roster buttons (both clients may differ) [B Era]: promote needs the right, target rank index above 1 (0 is the leader) and at least two steps below your own. Demote needs the right, a target below you and not on the lowest rank. Remove needs the right and a target below you.
- Era guild control opens only for the leader. Add rank is disabled at 10 ranks. Remove rank shows only for the bottom rank with more than 5 ranks, and is disabled while that rank has members [B Era].
- The wiki marks Invite as needing a hardware event, and Leave and Uninvite as protected [W]. Blizzard's generated docs on both clients only mark SetMOTD and SetNote (and, on Forever, GetMOTD and GetInfoText) as restricted [B]. Not settled.

## Checks

The server checks in this order. "Silent" means no reply at all. A "vanilla" tag means [V] and [C] agree.

On modern servers, any action by a player in no guild is silent, except the roster request [T]. Read "not-in-guild" below as a vanilla reply. Modern servers also name the target of remove, promote, demote and note by GUID, so "not a member" is silent there.

Names are first put into normal capitalisation. An unusable name is silent for remove, promote, demote, leader and notes [V][C]. For invite it counts as not found.

### Invite
1. Vanilla: the target is not online: **target-not-found**, ERR_GUILD_PLAYER_NOT_FOUND_S. Era. [V][C]
2. Sender is in no guild: **not-in-guild**, ERR_GUILD_PLAYER_NOT_IN_GUILD. Modern servers test this first, stay silent, and only then test check 1. [V][C][T]
3. Target ignores the sender. [V]: **ignored**, a named "ignoring you" error (ERR_IGNORING_YOU_S, mapping assumed). [C][T][F]: silent. Disagreement.
4. Other faction: **not-allied**, ERR_GUILD_NOT_ALLIED. Both. [V][C][T]
5. Target is already in a guild: **target-in-guild**, ERR_ALREADY_IN_GUILD_S. Both.
6. Target already holds an unanswered guild invite: **target-already-invited**, ERR_ALREADY_INVITED_TO_GUILD_S. Both.
7. Sender's rank lacks invite: **no-permission**, ERR_GUILD_PERMISSIONS. Both.

The faction test, ignore test and both target-state tests come before the permission test, so a member without the right can learn these facts.

### Accept
1. Modern and vanilla: the player has no guild and the invite's guild still exists. Otherwise silent. [V][C][T]
2. Same faction as the guild leader, else silent.
The sender's rank and presence are not checked again. The player joins at the lowest rank. [V][C][T]

### Decline
1. Player is in a guild, or has no invite: silent.
2. The invite is cleared. Vanilla: the inviter, if online, gets a decline notice (ERR_GUILD_DECLINE_S) [V][C]. The vanilla servers find the inviter in the guild event log and take the oldest invite entry for that player, so after repeated invites the notice can go to an earlier inviter. Modern servers send the inviter nothing [T][F]. Real clients have the string, so this is likely an emulator gap (assumed).

### Leave
1. In no guild: **not-in-guild**.
2. Leader with other members: **leader-cannot-leave**, ERR_GUILD_LEADER_LEAVE. Both. [V][C][T]
3. Leader alone: the guild is disbanded.
There is no rank right for leaving on vanilla servers. Modern servers have a "leave" bit in rank data but do not test it [T].

### Remove
1. In no guild: **not-in-guild**. (Modern: silent.)
2. Rank lacks remove: **no-permission**.
3. Name is not a member: **not-a-member**, ERR_GUILD_PLAYER_NOT_IN_GUILD_S. (Modern: silent.)
4. Target is the leader: **target-is-leader**, ERR_GUILD_LEADER_LEAVE.
5. Target's rank is equal to or above yours: **rank-too-high**, ERR_GUILD_RANK_TOO_HIGH_S.
The target may be offline. [V][C][T]

### Promote
1. In no guild: **not-in-guild**.
2. Rank lacks promote: **no-permission**.
3. Not a member: **not-a-member**.
4. Target is yourself: **self-target**, ERR_GUILD_NAME_INVALID.
5. Target is not at least two ranks below you: **rank-too-high**. So nobody promotes a member to their own rank or above, and nobody becomes leader this way.
Result: the target moves up exactly one rank. [V][C][T]
Modern servers also have a jump-to-rank request (C_GuildInfo.SetGuildRankOrder). It checks only that the target is a member (else silent), that both ranks exist, the promote or demote right for the direction, and self-target. It does not compare the sender's rank. All online members get a rank-change notice. [T][F]

### Demote
1 to 4. As promote, with the demote right.
5. Target's rank is equal to or above yours: **rank-too-high**.
6. Target is on the lowest rank: **rank-too-low**, ERR_GUILD_RANK_TOO_LOW_S.
Result: down exactly one rank. [V][C][T]

### Set leader
1. In no guild: **not-in-guild**.
2. Sender is not the leader: **no-permission**.
3. Name is not a member: **not-a-member** (modern: silent). Offline members are allowed.
Vanilla: the new leader gets rank 0 and the old leader gets rank 1 (officer) [V][C]. Modern: the old leader gets the **lowest** rank [T]. Disagreement.
Vanilla has no self test. Naming yourself leaves the leader on rank 1 (emulator bug; do not copy it). [V][C]
Modern servers also let a rank 1 member take over a leader who has been away 90 days [T].

### Disband
1. In no guild: **not-in-guild** (modern: silent).
2. Not the leader: **no-permission** (modern: silent). [V][C][T]

### Message of the day
1. Vanilla [V]: text over 128 characters: the server treats it as cheating and drops it. [C] does not test.
2. In no guild: **not-in-guild**.
3. Modern: text equals the current one: silent, nothing happens [T].
4. Rank lacks the MOTD right: **no-permission**.
An empty text clears it. Modern servers accept up to 255 characters without hyperlinks [T]; the client popup allows 128.

### Public and officer note
1. In no guild: **not-in-guild**.
2. Rank lacks "edit public note" or "edit officer note": **no-permission**.
3. Not a member: **not-a-member** (modern: silent).
4. Over 31 characters: dropped [V]. [C] does not test.
You may edit your own note with the right. [V][C][T]

### Info text
1. Vanilla [V]: text over 500 characters is dropped as cheating, before any other check. [C] does not test.
2. In no guild: **not-in-guild**.
3. Rank lacks "edit info": **no-permission** (modern: silent). [V][C][T] Modern servers accept up to 500 characters without hyperlinks [T].

### Rank edit, add, delete (leader only)
1. In no guild: **not-in-guild**.
2. Not the leader: **no-permission** (modern: add and delete are silent).
3. Edit: name up to 15 characters ([V] drops a longer one, [C] does not test, [T] rejects it). The leader rank always keeps every right. [V][C][T] ForeverCore keeps the old name when the new one is empty [F].
4. Add: silent at 10 ranks. A new rank starts with guild chat listen and speak only, at the bottom ([T] also sets the unused "leave" bit). ForeverCore gives an unnamed new rank a default name [F].
5. Delete: vanilla removes only the bottom rank; at 5 ranks nothing changes, but the editor still gets the guild data and every online member a new roster [V][C]. Modern removes any rank, minimum 2, silent at the minimum [T]; ForeverCore refuses the leader rank [F]. The server does not test whether members hold the rank; the Era client does (see Request).

### Rank rights
Rights exist for: guild chat listen, guild chat speak, officer chat listen, officer chat speak, invite, remove, promote, demote, set MOTD, edit public note, view officer note, edit officer note, edit guild info [V][C][T].

A new guild has five ranks. The top two have every right. The other three have only guild chat listen and speak [V][C][T]. Default names are Guild Master, Officer, Veteran, Member, Initiate (localised).

### Roster request
Vanilla and modern: no guild means no roster (modern sends ERR_GUILD_PLAYER_NOT_IN_GUILD; vanilla is silent). No rank test. Officer notes are blank for a viewer without the view right. [V][C][T]

## Success

Each action is a single server change; there is no partial result.

- **Invite**: the target is marked as invited and gets the invite with inviter and guild name. The roster does not change. Modern servers also tell the inviter ERR_GUILD_INVITE_S [T][F]; vanilla servers send the inviter nothing [V][C] (likely a gap).
- **Accept**: any guild charter signatures removed, member added at the lowest rank with empty notes, the invite cleared, then everyone online (the joiner too) is told (ERR_GUILD_JOIN_S). [V][C][T]
- **Leave**: the leaver gets a leave result with the guild name, is removed, then the remaining online members are told (ERR_GUILD_LEAVE_S). [V][C]
- **Remove**: member removed, then remaining members are told who was removed and by whom (ERR_GUILD_REMOVE_SS). Vanilla emulators send the removed player nothing [V][C]; modern sends them the event too [T], and also sends the remover a success result for the command [T]. The client has ERR_GUILD_REMOVE_SELF for the removed player.
- **Promote / demote**: rank changes, then all online members are told actor, target and new rank name (ERR_GUILD_PROMOTE_SSS, ERR_GUILD_DEMOTE_SSS) [V][C]. On TrinityCore and ForeverCore the one-step promote and demote change the rank but send no notice (a gap left in the source) [T][F].
- **Set leader**: both rank changes together, then all online are told (ERR_GUILD_LEADER_CHANGED_SS). [V][C][T]
- **Disband**: all online members are told first (ERR_GUILD_DISBANDED), then every member is removed and ranks and log are deleted. All or nothing. [V][C][T]
- **MOTD**: saved, then sent to all online members. [V][C][T]
- **Info text**: saved, no notice sent. [V][C][T]
- **Note**: saved. Vanilla sends a fresh roster to the editor only [V][C]. Modern sends a note-changed notice to all online [T].
- **Rank change**: vanilla sends the editor the guild data (rank names) and every online member a new roster, with every officer note blank in that copy [V][C]. Modern sends a ranks-changed notice and clients ask again [T].
- **Login**: the player gets the MOTD; guild members get an "online" notice. **Logout**: level, class, zone and logout time are stored; members get an "offline" notice. [V][C][T]
- **Character deletion**: the member is removed. If it was the leader, the member with the highest rank becomes leader; if none is left, the guild disbands. [V][C][T]

### Charter creation (brief)
The charter costs 10 silver at a guild registrar, needs 9 signatures by default [V], and a free, valid name (up to 24 characters). Signers must be the same faction, not in a guild and not invited. Turning it in creates the guild with the signers on the lowest rank. [V][C]

## Client view

Event names come from Blizzard's documentation on both clients. **No recording of any guild flow exists in docs/contracts.md.** All order below is "assumed" unless marked.

Events: GUILD_INVITE_REQUEST (inviter, guildName, then achievement points, old guild name, new-guild flag, tabard data), GUILD_INVITE_CANCEL, GUILD_ROSTER_UPDATE (canRequestRosterUpdate), PLAYER_GUILD_UPDATE (unit), GUILD_MOTD (text), GUILD_RANKS_UPDATE, GUILD_EVENT_LOG_UPDATE, CHAT_MSG_SYSTEM. Forever also documents GUILD_RANKS_UPDATE_ACTIVE_PLAYER. [B documented]

| Case | Events, in order (assumed) |
|---|---|
| Receive invite | GUILD_INVITE_REQUEST (documented). Both client UIs close the box after 60 s and that declines (documented, Blizzard code). On Forever, closing the frame in any way but Join calls DeclineGuild (documented). |
| Invite sent | CHAT_MSG_SYSTEM only |
| Join (self) | PLAYER_GUILD_UPDATE "player", CHAT_MSG_SYSTEM, GUILD_ROSTER_UPDATE, GUILD_MOTD on modern [T sends the login data on join] |
| Join, leave, remove of another | CHAT_MSG_SYSTEM, GUILD_ROSTER_UPDATE (true) |
| Leave, removed, disband (self) | CHAT_MSG_SYSTEM, PLAYER_GUILD_UPDATE "player", GUILD_ROSTER_UPDATE |
| Promote, demote, leader | CHAT_MSG_SYSTEM, GUILD_ROSTER_UPDATE; GUILD_RANKS_UPDATE for the affected player |
| MOTD | GUILD_MOTD; the default chat frame prints it with GUILD_MOTD_TEMPLATE (documented, Blizzard code) |
| Note | GUILD_ROSTER_UPDATE |
| Rank edit | GUILD_RANKS_UPDATE, GUILD_ROSTER_UPDATE |
| Roster request | GUILD_ROSTER_UPDATE (documented [W]) |
| Any failure | CHAT_MSG_SYSTEM with the error text; no guild event. Whether it also shows in UIErrorsFrame is unknown. |

**The offline server** (`tests/fake_guild.lua`) picks these where the sources disagree or are silent. On both clients a successful invitation tells the inviter ERR_GUILD_INVITE_S. A decline tells the inviter only on Era. A promotion and a demotion tell the line on Forever too. The removed player hears ERR_GUILD_REMOVE_SELF, and the one who leaves hears ERR_GUILD_QUIT_S. The old leader gets rank 1 on Era and the lowest rank on Forever. A leader who names themselves changes nothing. A jump to a rank cannot move the leader, so a guild always has one. A jump to the present rank changes nothing. A member whose rank is deleted gets the rank that takes its place, or the lowest. A takeover from an absent leader tells ERR_GUILD_LEADER_REPLACED. On Era a note of another member shows with the next roster. After a change of rank, the first two ranks have every right and the others none. All requests of a guild arrive in the order they were sent. Every order of events is assumed.

- The Era guild tab and Blizzard code request the roster again when GUILD_ROSTER_UPDATE arrives with a true argument while shown (documented, Blizzard code).
- PLAYER_GUILD_UPDATE can fire often, including on loading screens, and GetGuildInfo("player") can be nil just after loading [W].
- At login the MOTD can arrive before a chat frame listens, so Blizzard code reads C_GuildInfo.GetMOTD() once itself (documented).

## Limits and timing

- Ranks: 5 to 10 (vanilla), 2 to 10 (modern).
- Lengths: guild name 24, rank name 15, note 31, MOTD 128, info 500. [V][B]
- Member cap: none in vanilla sources. The vanilla roster reply is cut off when it grows past the largest message the client accepts [V].
- Event log: the server keeps 100 entries [V].
- Roster throttle: the client ignores a GuildRoster() call made less than 10 seconds after the previous one [W]. No server throttle found. Whether 10 s holds on 1.15 and Forever is unknown. Whether a change pushed by the server resets it is unknown.
- Invite expiry: the servers have none. Only the client's 60 s box, which sends a decline [B]. The invite lives in server memory, so a logout drops it (assumed from [V][C]).

## Races

- Two guilds invite one player: the first wins. The second gets target-already-invited.
- Repeated invite: target-already-invited until answered. There is no server timeout, so if the client never answers, the mark stays until logout (assumed).
- Invite, then the inviter leaves or loses the right: accept still works. If the guild was disbanded, accept does nothing and sends nothing.
- Accept twice: the second is silent (already in a guild). Decline after accept: silent.
- Double promote or demote: each request moves one step, until a rank check fails.
- Remove of a member who has just left: not-a-member.
- Two officers editing one note or the MOTD: the last write wins. No version check.
- Lost reply or window closed: the change stays; the next roster shows it. Closing the guild window cancels nothing. Closing the Forever invite frame declines.
- Logout between request and reply: requests already received are applied.

## Not settled

The probe only records what the player does: the call or click, and GetGuildInfo, GetNumGuildMembers, GetGuildRosterInfo and C_GuildInfo.GetMOTD() before and after, plus every event above and CHAT_MSG_SYSTEM with a timestamp.

1. Event order for invite, join, leave, being removed, promote, demote, leader change, disband. Record each on both clients, from both sides where two testers exist.
2. Inviter's messages: does a successful invite print ERR_GUILD_INVITE_S, and a decline ERR_GUILD_DECLINE_S? Record CHAT_MSG_SYSTEM after the player invites and the other declines.
3. Removed player: record CHAT_MSG_SYSTEM (ERR_GUILD_REMOVE_SELF?) and PLAYER_GUILD_UPDATE on the removed character.
4. Old leader's new rank after /gleader: record both rank indices before and after.
5. Roster throttle: the player opens and closes the guild tab twice within 10 s, then after 10 s; record calls (hooksecurefunc) and GUILD_ROSTER_UPDATE with its argument.
6. Restrictions: record ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN if the player's own addon action calls Invite, Leave, Uninvite or SetMOTD.
7. Ignored invite: record the inviter's CHAT_MSG_SYSTEM when the target ignores them.
8. Whether errors go to CHAT_MSG_SYSTEM or UI_ERROR_MESSAGE: record both after a refused action (for example /gpromote with no right).
9. Forever invite box: record which frame shows and whether the decline is sent after 60 s.
10. Rank limits on Forever: with the guild leader, record GuildControlGetNumRanks and which delete buttons are enabled.
11. Note and MOTD success: record which of GUILD_ROSTER_UPDATE and GUILD_MOTD fire after the player saves.

## Sources

All read 2026-12-25.

- [V] vmangos/core c7a3a698, Era: src/game/Handlers/GuildHandler.cpp 36-676; src/game/Guild/Guild.cpp 20-1008; src/game/Guild/Guild.h 20-380; src/game/Handlers/CharacterHandler.cpp 545-570; src/game/Server/WorldSession.cpp 762-790; src/game/Objects/Player.cpp 4311-4319; src/game/World.cpp 609, 662; src/game/Handlers/PetitionsHandler.cpp 37-38, 73-120, 188, 250-270, 355-375, 459; src/game/ObjectMgr.cpp 9606-9620; src/game/SharedDefines.h 1564.
- [C] cmangos/mangos-classic 461f8637, Era: src/game/Guilds/GuildHandler.cpp 50-771; src/game/Guilds/Guild.cpp 104-266, 494-570, 640-660, 696-790, 876-885; src/game/Guilds/Guild.h 271-274; src/game/Entities/CharacterHandler.cpp 736-750; src/game/Entities/Player.cpp 4160-4164; src/game/Server/WorldSession.cpp 670-680; src/game/Entities/PetitionsHandler.cpp 40-41, 88-120, 356-370, 470-485; src/game/World/World.cpp 590.
- [T] TrinityCore 9ad22a3c, Forever (modern): src/server/game/Handlers/GuildHandler.cpp 48-200, 583-597; src/server/game/Guilds/Guild.cpp 318-334, 589-601, 1199-1240, 1331-1620, 1679-2150, 2291-2312, 2364-2476, 2816-2990, 3131-3190, 3713-3750; Guild.h 57-60, 104-182; src/server/game/Server/Packets/GuildPackets.h (string length lines 149-567).
- [F] Karrz1/ForeverCore 54d0dfb7, Forever: compared with [T] by diff; src/server/game/Guilds/Guild.cpp 268-336, 1706-1735, 1861-2000, 3251-3270; src/server/game/Handlers/GuildHandler.cpp 59-88.
- [B] Blizzard UI, build/wus-classic_era (Era) and build/wus-forever (Forever): APIDocumentationGenerated GuildInfo and PlayerScript; ChatFrameBase SlashCommands and ChatFrameOverrides; StaticPopup_Game dialog definitions; Era UIPanels_Game/Classic FriendsFrame; Forever FrameXML/GuildInviteFrame and TOC files. Global string names checked against tools/clients/era.json and forever.json.
- [W] warcraft.wiki.gg: "API C_GuildInfo.GuildRoster", "GUILD_ROSTER_UPDATE", "API C_GuildInfo.Invite", "API C_GuildInfo.Leave", "API C_GuildInfo.Uninvite", "PLAYER_GUILD_UPDATE", "API GetGuildInfo".
