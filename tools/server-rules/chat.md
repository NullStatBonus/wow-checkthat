# Chat
The player sends a message (say, yell, emote, whisper, party, raid, guild, channel), sets AFK or DND, manages chat channels, or lets an addon send a hidden message.

Read this first:
- "Both" means Era and Forever. Era rules here come from 1.12 emulators. Treat each as **1.12 rule, not confirmed for 1.15**.
- Forever rules come from ForeverCore. Its chat and channel handling is mostly unchanged TrinityCore (TC, a modern-retail server). So they are **not confirmed for the live game** unless marked.
- Numbers from a server setting are emulator defaults. The live values are unknown.
- Our recordings (docs/contracts.md) cover only the drawn chat line, not server answers. See "Client view" [R1].

## Request

| Action | Era | Forever |
|---|---|---|
| Send text | `C_ChatInfo.SendChatMessage(msg, chatType, languageID, target)`; `SendChatMessage` forwards to it [UI1] | same [UI1] |
| Addon message | `C_ChatInfo.SendAddonMessage(prefix, msg, chatType, target)` returns a result; `SendAddonMessageLogged` | same [UI2] |
| Register prefix | `C_ChatInfo.RegisterAddonMessagePrefix(prefix)` returns a result | same [UI2] |
| Join / leave | `JoinPermanentChannel(name, password, frameID, hasVoice)`, `JoinTemporaryChannel`, `LeaveChannelByName` | same [UI3] |
| Emote | `C_ChatInfo.PerformEmote(token, target)` | same [UI1][UI2] |

- `chatType` defaults to SAY for chat and to PARTY for addon messages [UI2].
- For CHANNEL the target is the channel number. For WHISPER it is the name [UI1][W1].
- `/join name password` splits at the first space. An empty name prints help and sends nothing. If the join call returns no channel type, the UI prints CHAT_INVALID_NAME_NOTICE itself [UI3]. A temporary channel is left at logout [W3].
- A channel name must not contain "-" [W3].
- Chat edit box: at most 255 visible bytes. Raw buffer 512 bytes on Era, 1280 on Forever [UI4]. It does not send text that is only spaces [UI1].
- Channel name popups allow 31 letters; the channel password popup also 31 [UI5].
- Era allows 20 chat channels (the client constant) [UI6].
- SAY, YELL and CHANNEL need a key press or click from the player. For SAY and YELL this is outdoors only; CHANNEL is everywhere (wiki) [W2]. A call without it is blocked (assumed: ADDON_ACTION_BLOCKED).
- A lone "|" or bad escape code in chat text raises a Lua error in the client (assumed).
- Forever: `C_ChatInfo.InChatMessagingLockdown()` can be true in restricted content [UI2][W4]. Addon sends then give AddOnMessageLockdown (assumed from the enum name). The Lua docs forbid secret arguments to `SendAddonMessage` [UI2].
- The Era Lua docs list `InChatMessagingLockdown` too. Whether it ever returns true on Era is unknown [UI2].

## Checks

### A. Any chat line (not addon)
1. Language must exist and be learned by the sender. Else `unknown-language` / `language-not-learned`; a red notice. Both. [V1][C1][T1]
2. The universal language sent by a player is refused. TC: for every type except emote, guild and officer (`unknown-language`). vmangos: for every type except AFK and DND, with no message. cmangos accepts it. [V1][C1][T1]
3. The server may change the language: universal for GMs, for cross-faction settings, or by a language aura. Whispers are always universal. Both. [V1][V4][T1]
4. Muted sender: `muted`, a notice with the time left. AFK and DND updates skip this. In vmangos a whisper checks the mute later and a muted player can still whisper staff. Both. [V1][C1][T1]
5. The flood counter is updated (see Limits). The message that triggers the mute still goes out. Both. [V4][C4][T3]
6. Length: cmangos disconnects the player above 255 bytes. vmangos rejects above 255 when link checking is on (default). TC drops above 511 bytes silently. Sources disagree. [V1][V9][C1][T1]
7. Empty text: nothing happens, no message. Both. [V1][C1][T1]
8. Text starting as a server command is consumed. Not player-visible on a live realm (assumed). [V1][C1][T1]
9. Text cleaning. vmangos strips invisible characters and rejects bad links (both on by default). cmangos can strip them and reject bad escape sequences (both off by default). TC cuts at the first line break, rejects control characters (tab allowed; a line that starts with a break is dropped), checks links; a setting also collapses double spaces (off by default, on in ForeverCore's config file). Both. [V1][V8][C1][C2][T1][T5][F3]

### B. Say, yell, emote
10. vmangos and TC: the sender must be alive, else silently nothing. cmangos shows no such check. Sources disagree. [V2][C1][T2]
11. A minimum level may apply (`level-too-low`, a text line or notice). Default off (vmangos 0, TC 1). Both. [V2][V8][T5]
12. Who hears: say and text emote 25 yards, yell 300 yards (TC, vmangos, cmangos). ForeverCore's config file ships 40 / 300 / 40. The live Forever range is unknown. [V5][V8][C2][T5][F3]
13. Text emote (`/e`): vmangos, cmangos and TC send it to the other faction only if cross-faction chat is allowed. [V5][C4][T4]
14. A built-in emote (`/dance`) is ignored when dead. A muted player gets `muted`. vmangos also ignores it when charmed or emote-locked. Forever (ForeverCore): the sit emote also sits the character down when standing, unmounted and out of combat. [V3][T2][F1]

### C. Whisper
15. Bad or empty name: `player-not-found`; the client line is ERR_CHAT_PLAYER_NOT_FOUND_S. Both. [V2][C2][T2]
16. Target offline: `player-not-found`. Nothing is queued. Both. [V2][C2][T2]
17. Target is staff that does not accept whispers: `player-not-found`. Both. [V2][C2][T2]
18. vmangos: optional minimum level to whisper (off by default). TC: `level-too-low` notice, default 1. TC skips this when the target already allows the sender. [V2][T2]
19. Other faction. vmangos and cmangos: `wrong-faction` (client text assumed ERR_CHAT_WRONG_FACTION). TC and ForeverCore: the same "not found" answer as offline. Sources disagree; Era likely vanilla, Forever unknown. [V2][C2][T2]
20. Target restricts whispers to friends, guild and group. cmangos: the target's own setting; the sender gets a system line that the message was not received. vmangos: works only when a server option is also on; no message at all, and also no sent-echo. [V2][C2]
21. Ignore: the servers above still deliver. The recipient's client drops it and reports back; the sender then gets CHAT_MSG_IGNORED (shown with CHAT_IGNORED). Both. [V3][T6][UI7]
22. Name lookup trims trailing spaces on ForeverCore only (the unit menu passes "Name "). [F1]
23. Whispering yourself works (assumed; no source forbids it).

### D. Party, raid, guild, officer
24. PARTY: needs a group. In a battleground the home group is used; with none, nothing happens. In a raid it reaches only the sender's subgroup. Silent failure. Both. [V2][C2][T2]
25. TC sends the leader's party line as the leader type and the raid leader's raid line as raid leader. The vanilla servers use whatever type the client asked for; raid-leader type needs leadership. Both. [V2][C3][T2]
26. RAID: needs a raid group, not the battleground one. Silent failure. Both. [V2][C3][T2]
27. RAID_WARNING: in a raid, needs leader or assistant. In a party: vmangos refuses; cmangos and TC allow or refuse by setting (cmangos default refuses, TC default refuses). Silent failure. Both. [V2][C3][T2][T5]
28. GUILD / OFFICER: needs a guild and the rank's speak right. No server message on failure in vmangos. Only members with the listen right receive it. Members who ignore the sender do not. Both. [V6][T7]
29. Forever also has instance chat: needs a group; silent failure otherwise. [T2]

### E. Channel message
30. Optional minimum level (`level-too-low`; TC default 1). [V2][T2]
31. Channel not found: `not-member` (CHAT_NOT_MEMBER_NOTICE) in vmangos and cmangos. TC finds only joined channels, by name prefix or id, and otherwise does nothing. [V7][C5][T2][T8]
32. TC: a read-only built-in channel drops the message. [T2]
33. Public channels may be refused to trial accounts, or have a cooldown, or a language filter (server options, off by default). [V2][C7]
34. Sender not in the channel: `not-member`. [V7][C7][T10]
35. Sender muted in this channel: `channel-muted` (CHAT_MUTED_NOTICE). Both. [V7][C7][T10]
36. WorldDefense needs a high honor rank (`channel-muted`). vmangos: internal rank 15. cmangos: displayed rank 11 (the two number ranks differently). LocalDefense has no floor. 1.12 rule, not confirmed for 1.15. [V7][C7]
37. Moderated channel and sender is not a moderator: `not-moderator`. vmangos and cmangos only. TC has no moderated mode in its message path. [V7][C7][T10]

### F. Join and leave
38. Name checks. vmangos: empty or first character not a letter (non-ASCII allowed) gives `invalid-name`. TC: empty or starts with a digit, or over 31 characters, gives `invalid-name`. cmangos: empty is ignored; long names are cut at 128; escape codes give `invalid-name`. Sources disagree. [V10][C6][T9]
39. Password too long: TC drops the request above 127; cmangos answers `wrong-password` above 128. [C6][T9]
40. TC: a built-in channel joins only where the zone allows it (trade in cities, no guild recruitment for guild members). Otherwise nothing happens. [T9][T11]
41. Already in: `already-member` for custom channels; silent for built-in. Both. [V7][C5][T12]
42. Banned: `banned`. Both. [V7][C5][T12]
43. Wrong password: `wrong-password`. Passwords are case-sensitive. Both. [V7][C5][T12]
44. TC: the looking-for-group channel may refuse a grouped player (`not-in-lfg`, on by default). [T12][T5]
45. Leave: not a member gives `not-member`. Both. [V7][C5][T12]

### G. Channel management (vmangos, cmangos; TC the same unless said)
Order: actor is a member (`not-member`), then actor's right (`not-moderator`, or `not-owner` for owner change), then target online and in the channel (`target-not-found`). [V7][C5][T13]
46. Kick, ban, unban, password, mute, moderator, announce toggle, moderate toggle: need moderator. Owner change needs the owner. [V7][C5][T13]
47. A non-owner cannot kick, ban or change the owner's flags (`not-owner`). [V7][C5][T13]
48. Unban of a player who is not banned: `not-banned` in vmangos and cmangos; TC answers `target-not-found`. The target must be online. [V7][C5][T13]
49. Invite order. vmangos and cmangos: member, target online, already in, banned, faction. TC: member, online, banned, faction, already in. An ignoring target gets nothing, but the inviter still sees "invited". vmangos needs level 10 to invite (default) and drops it silently. [V7][C7][V10][V8][T14]

### H. Addon message
50. Client side (before sending): prefix at most 16 bytes; message at most 255, no zero byte [W1][W5]. Bad input gives a result value, not an event: InvalidPrefix, InvalidMessage, InvalidChatType, TargetRequired, NotInGroup, NotInGuild, InvalidChannel [UI6]. Which input gives which value is assumed from the names. Both.
51. Client throttle (wiki): each prefix has 10 sends and regains 1 per second. Above that the call returns AddonMessageThrottle and nothing is sent. Whispers outside instances are exempt. Clients are not named; assumed both. [W1]
52. Era: CHANNEL addon messages were removed (patch 1.13.3). SAY and YELL exist with heavy throttling. The result for CHANNEL is assumed InvalidChatType. [W1]
53. Forever: trial and veteran accounts cannot send addon messages (wiki). [W1]
54. Server: addon channel switched off, or bad prefix length: silent drop. TC: a muted sender is dropped silently. [V1][T15]
55. Server: TC counts addon messages in their own flood counter, and a muted sender cannot send them. Vanilla servers do not count addon messages or apply the mute to them. [V1][C1][T15][T3]
56. Server: text above 255 bytes is dropped silently (TC). cmangos disconnects. vmangos has no length test for addon text. In 1.12 the prefix is part of the text. [V1][T15][C1]
57. Route rules are those of checks 16, 24 to 28 and 34 to 35, with no error text for whisper (TC). Offline whisper target: silent drop in TC; cmangos sends the not-found notice. Client result TargetOffline exists on the enum; whether either client returns it is unknown. TC's addon party, raid and instance routes differ: any group will do (no raid needed), and party reaches only the sender's subgroup. vmangos drops addon whispers, say and yell with no message; it takes addon text only for party, raid, raid warning, battleground, guild, officer and channel. [V1][T15][C2][UI6]
58. Delivery filter (TC/Forever): a recipient gets it only if it registered the prefix. Above 64 registered prefixes the server stops filtering. In 1.12 there is no registration. [T15][T16][T17]

Forever extras in ForeverCore that are its own work, not game rules: a self-whisper used by one trade addon is swallowed; script hooks may block chat; a Discord bridge channel has no owner and no join notices; kicking yourself as owner picks a new owner safely. [F1][F2]

## Success
Delivery is one message to each recipient. There is nothing to roll back.
1. Say, yell, emote, party, raid, guild, channel: the sender also receives the line (the echo). Both. [V5][V6][V7][T4][T10]
2. Ignore: guild and channel lines are filtered by the server. Say, yell and group lines are filtered by the client (assumed). A channel moderator's lines are not filtered by the server. [V6][V7][T10]
3. Whisper, in this order: recipient gets the whisper; sender gets the "sent" copy; then, if the target is AFK or DND, the sender gets the auto-reply. vmangos and cmangos send it as an AFK or DND chat message. TC sends a system line instead. If the sender's own "accept whispers" was off, it is switched on: cmangos and TC do this before the auto-reply and add a system line; vmangos does it after the auto-reply, with no line. [V4][C4][T4]
4. AFK / DND: vmangos ignores AFK in combat; TC ignores both in combat. Empty text while flagged clears the flag. Text while flagged replaces the reply. Setting one clears the other. TC and cmangos use a default reply when none is given. [V3][C3][T18]
5. Join: announce to members first (custom channels with announcements), then add the player, then "you joined" to the joiner. The first member of a custom channel becomes owner and moderator. Built-in channels announce nothing and have no owner. [V7][C5][T12]
6. Leave: "you left" to the leaver, remove, "left" to the others, then a new owner if the owner left. An empty custom channel is deleted with its password and bans (vmangos, cmangos; cmangos may keep busy channels as permanent). TC saves custom channels, passwords and bans to disk. [V7][V11][C5][C8][T12][T19]
7. Ban: add to ban list, notify all (the target included), then remove the target. [V7][C5][T13]
8. Addon whisper (cmangos, TC): only the recipient gets it; no sent copy, no auto-reply. vmangos does not deliver addon whispers (check 57). [V1][C4][T17]
9. Addon to group or guild: vanilla servers also send it back to the sender. TC's group path leaves the sender out. Sources disagree; live clients are widely reported to echo it (assumed). [V2][C2][T15]

## Client view
Order comes from server send order plus client docs. No event order or failure below is from our recordings.

Measured (game) [R1]:
- A drawn SAY, YELL or CHANNEL line has the sender's class colour and a player link. A channel line has a channel link before it.
- Forever 71427 recorded all four public line types across profiles.
- The system line after a roll had no prefix, no links and no colour codes.
- The timestamp is the player's own setting: the Forever recording used hour and minute, the Era one had none.

Not measured: raid icons and other line kinds.

| Case | Events | Basis |
|---|---|---|
| Say, yell, /e | CHAT_MSG_SAY / _YELL / _EMOTE | documented [UI7] |
| Party, raid, guild | CHAT_MSG_PARTY, _PARTY_LEADER, _RAID, _RAID_LEADER, _RAID_WARNING, _GUILD, _OFFICER, _INSTANCE_CHAT(_LEADER) | documented |
| Whisper sent | CHAT_MSG_WHISPER_INFORM, then CHAT_MSG_AFK or _DND (vanilla) or CHAT_MSG_SYSTEM (TC) | assumed from server order |
| Whisper to self | CHAT_MSG_WHISPER, then CHAT_MSG_WHISPER_INFORM | assumed |
| Whisper received | CHAT_MSG_WHISPER | documented |
| Ignored by target | CHAT_MSG_WHISPER_INFORM, later CHAT_MSG_IGNORED | assumed |
| Not found, wrong faction, restricted | CHAT_MSG_SYSTEM with the ERR_ text; no INFORM | assumed (the UI matches ERR_CHAT_PLAYER_NOT_FOUND_S in system lines [UI7]) |
| Server notices (muted, level) | UI_INFO_MESSAGE or CHAT_MSG_SYSTEM | assumed |
| You joined / left | CHAT_MSG_CHANNEL_NOTICE with YOU_JOINED / YOU_LEFT, then CHANNEL_UI_UPDATE | notice documented [UI7][W6]; order assumed |
| Others join / leave | CHAT_MSG_CHANNEL_JOIN / _LEAVE | assumed |
| Channel errors | CHAT_MSG_CHANNEL_NOTICE, first argument = token (NOT_MEMBER, WRONG_PASSWORD, BANNED, MUTED, NOT_MODERATOR, NOT_OWNER, INVALID_NAME, NOT_IN_LFG) | documented text CHAT_<token>_NOTICE [UI7] |
| Notices naming players | CHAT_MSG_CHANNEL_NOTICE_USER (kicked, banned, owner, mode, password changed, invite) | handler documented [UI7]; which tokens go here is assumed |
| Wrong password | CHANNEL_PASSWORD_REQUEST may show popup CHAT_CHANNEL_PASSWORD; while it is open the chat frame hides the notice | documented [UI7][UI8]; when the client fires it is assumed |
| Invited | CHANNEL_INVITE_REQUEST and/or notice INVITE | assumed |
| Channel message | CHAT_MSG_CHANNEL | documented |
| Addon received | CHAT_MSG_ADDON(prefix, text, channel, sender, …), or _LOGGED; only for a registered prefix | documented [W7] |
| Addon failure | no event; the return value only | documented [UI6] |

**The offline server** (`tests/fake_chatserver.lua`) picks these where the sources disagree or are silent. A line to a party, a raid, a guild or a channel comes back to its sender, an addon message too. A whisper to an AFK or DND player gives CHAT_MSG_AFK or _DND on both clients. The 11th quick line mutes on Era and the 10th on Forever, and that line still goes out. The mute text is ERR_CHAT_THROTTLED. A whisper to the other faction gives `wrong-faction` on Era and `player-not-found` on Forever. An unban of a player who is not banned gives `not-banned` on Era and `target-not-found` on Forever. A wrong password gives CHANNEL_PASSWORD_REQUEST and then the notice. An invitation gives CHANNEL_INVITE_REQUEST only. A refused join names the channel without a number, so the chat window of Blizzard does not show its notice [UI7]; what the game sends there is unknown. A name that no unit, group or guild knows is a player who is online. The chat requests of the player arrive in the order they were sent. A line whose reply is lost stays lost. A logout leaves the temporary channels only. On Forever an addon message to RAID or INSTANCE_CHAT reaches any group. Every order of events is assumed.

Chat lines go to filters first; the chat frame hides channel lines for channels it does not list [UI7].

Client result values [UI6]:
- SendAddonMessage: 0 Success, 1 InvalidPrefix, 2 InvalidMessage, 3 AddonMessageThrottle, 4 InvalidChatType, 5 NotInGroup, 6 TargetRequired, 7 InvalidChannel, 8 ChannelThrottle, 9 GeneralError, 10 NotInGuild, 11 AddOnMessageLockdown, 12 TargetOffline.
- RegisterAddonMessagePrefix: 0 Success, 1 DuplicatePrefix, 2 InvalidPrefix, 3 MaxPrefixes.
- Success means "queued", not "delivered" [W1]. Registrations are lost on /reload [W5].

## Limits and timing
- Chat flood: each message opens a 1 s window. A message inside the window adds to a count. At 10 the player is muted 10 s. A gap resets it. Whole seconds. Staff exempt. Vanilla servers: the 11th quick message mutes; TC: the 10th. [V4][C4][T3][T5]
- AFK and DND do not count. Whispers do. [V1][C1][T1]
- Addon flood (TC and ForeverCore): 100 in the same kind of window, mute 10 s. The mute also stops normal chat. [T3][T5][F3]
- Client addon throttle: burst 10 per prefix, 1 per second [W1].
- Community guidance: chat text over 255 is unsafe; about 2000 bytes per second is safe, about 3000 disconnects. A library uses 800 with a 4000 burst. These are not server rules. [W8]
- Lengths: chat 255 bytes (client box); addon prefix 16, text 255.
- Channel name 31 (client popups, TC). Password 31 in popups, 127 on TC.
- Channels per player: 20 (Era client constant). Server limit unknown.
- Registered prefixes: 64 on TC before filtering stops. The client's MaxPrefixes number is unknown.
- Expiry: a flood mute ends after its time. Channel bans and passwords last as long as the channel.

## Races
- Target logs out before the whisper arrives: `player-not-found`, no INFORM. [V2][T2]
- Group or guild left just before sending: silent drop (group), nothing (guild). [V2][T2]
- Kicked just before sending to a channel: `not-member` (vanilla). [V7]
- Two players create the same custom channel: the first becomes owner; the second joins it and needs its password. Names compare without case. [V11][T9]
- Join repeated: `already-member` or silent. Leave repeated: `not-member`. [V7]
- A repeated chat send is a new message and counts for flood.
- Lost reply: chat has no confirmation beyond the echo. Addon whisper has none.
- Logout: leaves temporary channels; AFK/DND and flood state on relog are unknown.
- Closing the chat box sends nothing.

## Not settled
The probe only records what the player types or clicks. Record every CHAT_MSG_*, CHANNEL_*, UI_ERROR_MESSAGE, UI_INFO_MESSAGE and ADDON_ACTION_BLOCKED event with all arguments, GetTime(), and each call's return values. Run on both clients.
1. Whisper an offline name. Record events, text, and whether INFORM fires.
2. Whisper the other faction (if possible). Same record.
3. Whisper a character who ignores you, and one who is AFK, then DND. Record order.
4. Whisper yourself. Record order.
5. Send quick say or self-whisper lines. Record which one mutes, the text, the event, and how long.
6. Type a line longer than the box allows; call SendChatMessage from a player-run script with 256+ bytes. Record what happens (this may disconnect; let the player choose).
7. The player runs one script that sends 12 addon messages to self with one prefix, then one more each second. Record every return value and received event.
8. Addon send with: unregistered prefix, 17-byte prefix, empty message, 256 bytes, no group, no guild, CHANNEL, SAY, offline whisper target. Record return values and events.
9. Addon message to PARTY and GUILD while grouped/guilded: does the sender receive it?
10. Register the same prefix twice; a 17-byte and empty prefix. Record results.
11. Join a new custom channel, rejoin it, leave twice. Record events, order, and GetChannelName before and after.
12. Join with a wrong password. Record notice, CHANNEL_PASSWORD_REQUEST and order.
13. Join names starting with a digit, with "-", of 32 characters.
14. Join an 11th and 21st channel if the player wants to.
15. /p, /ra, /rw, /g without group or guild: which text, and is it printed by the client?
16. /say while dead or a ghost. Record.
17. Forever, in a dungeon or raid: InChatMessagingLockdown and addon send results.
18. Say and yell range: two characters record the distance at which lines stop.

## Sources
- [R1] docs/contracts.md line 300 (C7). Recorded game data, Era and Forever. Read 2026-12-25.
All read 2026-12-25. Line ranges are the blocks read; a single number is where a named function or line starts.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era, 1.12), under src/game:
- [V1] Handlers/ChatHandler.cpp 30-240
- [V2] Handlers/ChatHandler.cpp 240-590
- [V3] Handlers/ChatHandler.cpp 590-780
- [V4] Chat/MasterPlayerChat.cpp 1-99
- [V5] Objects/Player.cpp 17339-17373
- [V6] Guild/Guild.cpp 595-643
- [V7] Chat/Channel.cpp 1-949
- [V8] World.cpp 552-607, 730-755, 1031-1045
- [V9] Chat/Chat.cpp 2166-2182
- [V10] Handlers/ChannelHandler.cpp 20-243
- [V11] Chat/ChannelMgr.cpp 1-134

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era, 1.12), under src/game:
- [C1] Chat/ChatHandler.cpp 30-219
- [C2] Chat/ChatHandler.cpp 220-429
- [C3] Chat/ChatHandler.cpp 430-695
- [C4] Entities/Player.cpp 16434-16467, 16661-16734
- [C5] Chat/Channel.cpp 20-319
- [C6] Chat/ChannelHandler.cpp 20-79
- [C7] Chat/Channel.cpp 319-752
- [C8] Chat/ChannelMgr.cpp 65-103
- World/World.cpp 464-480, 656-685 (cited with [C2])

TrinityCore 9ad22a3cd49c58a18dedb8a2c0835e4918faafec (modern base of Forever), under src/server/game:
- [T1] Handlers/ChatHandler.cpp 40-269
- [T2] Handlers/ChatHandler.cpp 270-519
- [T3] Entities/Player/Player.cpp 21815-21854
- [T4] Entities/Player/Player.cpp 22349-22397 (say, yell, emote), 22416-22451 (whisper)
- [T5] World/World.cpp 605-919 (chat settings)
- [T6] Handlers/ChatHandler.cpp 763-772
- [T7] Guilds/Guild.cpp 2727-2757
- [T8] Chat/Channels/ChannelMgr.cpp 149-171
- [T9] Handlers/ChannelHandler.cpp 28-29, 56-100
- [T10] Chat/Channels/Channel.cpp 702-801
- [T11] Entities/Player/Player.cpp 4730 onward
- [T12] Chat/Channels/Channel.cpp 159-325
- [T13] Chat/Channels/Channel.cpp 326-465
- [T14] Chat/Channels/Channel.cpp 802-860
- [T15] Handlers/ChatHandler.cpp 481-600
- [T16] Server/WorldSession.cpp 1192-1215; Server/Packets/ChatPackets.h 284
- [T17] Groups/Group.cpp 945 onward; Entities/Player/Player.cpp 22398-22415
- [T18] Handlers/ChatHandler.cpp 600-700
- [T19] Chat/Channels/ChannelMgr.cpp 44-148, 172-286

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), compared with TC by diff:
- [F1] src/server/game/Handlers/ChatHandler.cpp 260-450, 552-655, 860-875; ChannelHandler.cpp 85-135
- [F2] src/server/game/Chat/Channels/Channel.cpp 390-412; DiscordChannel.cpp 1-57
- [F3] src/server/worldserver/worldserver.conf.dist 2211-2443

Blizzard UI code (build/wus-classic_era, build/wus-forever):
- [UI1] Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua, SlashCommands.lua; Blizzard_DeprecatedChatInfo/Deprecated_ChatInfo.lua
- [UI2] Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua (both)
- [UI3] Blizzard_ChatFrameBase/Shared/SlashCommands.lua, join and leave commands
- [UI4] Blizzard_ChatFrameBase/Classic/ChatFrameEditBox.xml line 3 (Era); Mainline/ChatFrameEditBox.xml line 3 (Forever)
- [UI5] Blizzard_Channels CreateChannelPopup.xml; Blizzard_StaticPopup_Game/GameDialogDefs.lua
- [UI6] Blizzard_APIDocumentationGenerated/ChatConstantsDocumentation.lua 130-212
- [UI7] Blizzard_ChatFrameBase/Classic/ChatFrameOverrides.lua 185-345 (Mainline twin on Forever)
- [UI8] Blizzard_StaticPopup_Game/GameDialogDefs.lua, CHAT_CHANNEL_PASSWORD

warcraft.wiki.gg pages:
- [W1] API C_ChatInfo.SendAddonMessage
- [W2] API C_ChatInfo.SendChatMessage
- [W3] API JoinTemporaryChannel, API JoinChannelByName
- [W4] API C_ChatInfo.InChatMessagingLockdown, Secret Values
- [W5] API C_ChatInfo.RegisterAddonMessagePrefix
- [W6] CHAT_MSG_CHANNEL_NOTICE
- [W7] CHAT_MSG_ADDON
- [W8] ChatThrottleLib
