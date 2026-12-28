# Loot

The player opens a corpse, chest or container and takes items and money. In a group, loot rules decide who may take what, with rolls or a master looter.

The vanilla sources disagree in places. vmangos keeps the older 1.12 group code. cmangos has a rewritten loot system. ForeverCore uses the modern TrinityCore design with a vanilla goal.

## Request

| Action | Call | Client notes |
|---|---|---|
| Open | right-click the corpse or object | Auto-loot follows the setting and modifier key. |
| Take a slot | `LootSlot(slot)` | |
| Take a bind-on-pickup slot | `ConfirmLootSlot(slot)` after `LOOT_BIND_CONFIRM` | Confirmation is a client step [B1][B2]. |
| Money | `LootSlot` on the money slot | |
| Close | `CloseLoot()` | The stock frame also closes when it cannot show [B3]. |
| Roll | `RollOnLoot(rollID, choice)`; then `ConfirmLootRoll(rollID, choice)` after `CONFIRM_LOOT_ROLL` | Choice: 0 pass, 1 need, 2 greed. Forever also has 3 disenchant and 4 transmog in its enum [G1]. |
| Master loot | `GiveMasterLoot(slot, candidateIndex)` | Only after `OPEN_MASTER_LOOT_LIST` [B3]. |
| Set rules | loot method, master, threshold calls on the party API | Leader only. |

## Checks

### Open a corpse

Order is vmangos [V1][V2].

1. The player is dead or charmed: `cannot-loot`. vmangos: ERR_LOOT_PLAYER_NOT_FOUND [V1]. cmangos: a dead player gets no answer, and charm is not checked [C1].
2. Not standing: `not-standing`, ERR_LOOT_NOTSTANDING. Stunned: `stunned`, ERR_LOOT_STUNNED. 1.12 source. [V1]
3. A spell being cast is interrupted. It is not an error.
4. Opening a second target closes the first.
5. The target is missing or alive: `no-permission`, ERR_LOOT_DIDNT_KILL. vmangos. [V2]
6. Too far: `too-far`. vmangos: a corpse beyond melee reach gives ERR_LOOT_TOO_FAR; an object out of range closes the window with no error. An object's range comes from its opening spell when it has one. [V2][V6] cmangos: a corpse beyond its reach (at least 5 yards) gives ERR_LOOT_TOO_FAR [C1]. ForeverCore: a corpse beyond 30 yards gets no answer [F2].
7. Nobody has a claim on the kill: the window closes. [V2]
8. Not the tapper or the tapper's group: the server sends an empty view. The client shows nothing to take. [V2]

ForeverCore answers nothing for a dead player or a bad target. [F2]

### Take a slot

1. No open loot, dead or charmed: the window is released. vmangos. [V1]
2. Range again. vmangos: creature missing or in the wrong state, ERR_LOOT_DIDNT_KILL; creature too far, ERR_LOOT_TOO_FAR; object too far, the window closes [V1]. ForeverCore: creature missing, a "no loot" error; creature beyond 30 yards, ERR_LOOT_TOO_FAR; object too far, the window closes [F2].
3. The slot is already taken: `already-looted`. vmangos: ERR_LOOT_GONE [V1]. cmangos: the window closes with no error [C1]. ForeverCore: no answer; ERR_LOOT_GONE only for a slot that does not exist [F3].
4. The player may not have this item: ERR_LOOT_DIDNT_KILL. [V1]
5. A roll is running on the item: `roll-pending`. vmangos answers ERR_LOOT_DIDNT_KILL. cmangos and ForeverCore close the window with no error. The client has ERR_LOOT_ROLL_PENDING; which one live sends is unknown. [V1][C1][F3][G1]
6. Master loot and the item is at or above the threshold: refused for a direct take. [V1]
7. The bags: `bags-full` (ERR_INV_FULL) or `unique` (ERR_ITEM_MAX_COUNT). The item stays. [V1]

### Money

1. Dead or charmed or no open loot: nothing. Out of range: nothing. [V1]
2. In a group the money is split. See Success.

### Loot roll answer

1. No group: nothing. [V4][C1]
2. Choice out of range: nothing. [V4][C1]
3. No roll for this player, or already answered: nothing. The first answer is final. [V3][C2][F1]
4. A choice the roll does not offer: ForeverCore ignores need on a greed-only item, and disenchant when nobody eligible has the skill [F1]. cmangos ignores only disenchant [C2]. Neither checks again whether this player may need the item.
5. A play-time restriction turns any choice into pass (vmangos). [V4]

### Set the loot method

1. Not the group leader: nothing. [V4][C1]
2. Master loot: the named master must be in the group. vmangos checks this. [V4]
3. The client has ERR_SET_LOOT_METHOD_FAILED_COMBAT ("a party member is in combat") [G1]. The vanilla sources do not check combat. Unknown for Era and Forever.

### Master loot give

The order of the checks differs:
- vmangos: master, target online, same group and map, loot open (ERR_LOOT_DIDNT_KILL), reach, slot, eligibility, bags. [V1]
- cmangos: target online, loot open (silent), master, same group and map, slot, eligibility, bags. [C1]
- ForeverCore: master, target found, loot open (silent), same group, eligibility, slot, bags. [F2]

In vmangos order:
1. The giver is not the master looter: ERR_LOOT_DIDNT_KILL. [V1][C1][F2]
2. The target is not online: `no-player`, ERR_LOOT_PLAYER_NOT_FOUND. [V1][C1][F2]
3. The target is not in the group or raid: `cannot-assign`, ERR_LOOT_MASTER_OTHER in all. On another map: ERR_LOOT_MASTER_OTHER in vmangos and cmangos, ERR_LOOT_PLAYER_NOT_FOUND in ForeverCore. [V1][C1][F2]
4. The giver does not have this corpse open: vmangos ERR_LOOT_DIDNT_KILL, cmangos and ForeverCore silent. [V1][C1][F2]
5. The giver is beyond group reward range (vmangos only): ERR_LOOT_TOO_FAR. [V1]
6. Bad slot: "item not found" in vmangos and cmangos (vmangos also closes the window), ERR_LOOT_MASTER_OTHER in ForeverCore. Already taken: no check in vmangos, silent in cmangos, ERR_LOOT_MASTER_OTHER in ForeverCore. [V1][C1][F2]
7. The target was not eligible at the kill: ERR_LOOT_MASTER_OTHER. [V1][C1][F2]
8. The target's bags: ERR_LOOT_MASTER_INV_FULL, ERR_LOOT_MASTER_UNIQUE_ITEM, or ERR_LOOT_MASTER_OTHER. The target also sees the inventory error in vmangos and cmangos. The item stays. [V1][C1][C4][F2]

## Group rules

The threshold is an item quality. The usual default is uncommon (green); assumed.

| Method | At or above the threshold | Below the threshold |
|---|---|---|
| Free for all | anyone in the tapping group takes anything | same |
| Round robin | only the current looter | only the current looter |
| Group loot | a roll among eligible members | the current looter first |
| Need before greed | a roll; see below | the current looter first |
| Master loot | only the master gives it | vmangos: any eligible member. cmangos and ForeverCore: the current looter first |

- The current looter rotates to the next group member in range after each corpse. [V3]
- Master loot, items below the threshold: see the table. [V2][V5][C6][F1]
- When the current looter closes the window with items left, the rest is free for the group. Items at or above the threshold still need the master. vmangos does not do this under master loot; there the items below the threshold were already free. [V1][C3][F2]
- Eligible means: in the group, online, in range at the kill, and allowed to have the item. The range is 74 yards by default in all three. vmangos ignores it inside a raid instance; cmangos and ForeverCore ignore it inside any dungeon or raid. [V3][V6][C7][F4]
- Need before greed: vmangos 1.12 puts only players who can use the item into the roll. cmangos and ForeverCore let all roll, but those who cannot use it get no Need button (ForeverCore's mechanism may differ by item). [V3][C2][F1]
- With one eligible player there is no roll. vmangos gives the item to that player at once. cmangos and ForeverCore leave it on the corpse as an ordinary item. [V3][C2][F1]
- Quest items and "one for each" items skip rolls. Only "one for each" items give every eligible player a copy. Any other quest item is a single copy: once taken, it is gone for all. In vmangos and cmangos the current looter has first claim on it when that player can take it. A quest item shows only to players whose quest still needs it. [V1][V5][C6][F1]
- ForeverCore: a player with "pass on loot" set is passed automatically. [F1]

## Rolls

1. All three start the rolls on a corpse when a player allowed to loot it first opens it. [V2][C6][F1]
2. A roll lasts 60 seconds in all three sources. It ends early when all have answered. [V3][C2][F1]
3. Any need beats any greed (and disenchant). The highest number of the winning kind wins. Numbers run 1 to 100.
4. Who does not answer counts as not taking part.
5. Everyone passes or times out: the item stays on the corpse and any eligible member can take it, with no first claim for the current looter, in all three. [V3][V5][C2][C6][F1]
6. vmangos draws the numbers at the end. cmangos and ForeverCore draw at each answer. All three show numbers when the roll ends. vmangos and cmangos show only the winning kind, so greed numbers stay hidden when someone needed, and vmangos does not draw them at all. ForeverCore shows every number. cmangos and ForeverCore also report non-voters as passed. [V3][C2][F1]
7. The winner gets the item at once, with no click. In ForeverCore a disenchant winner gets the materials, not the item. [F1]
8. The winner's bags are full: the item stays on the corpse. ForeverCore keeps it for the winner. cmangos keeps it until the winner opens and closes the window. vmangos keeps it for a need winner or a sole eligible player, but a greed winner gets the bag error and the item becomes free for the group. [V3][C3][C4][F1]

## Success

- Take a slot: one item stack moves to the bags, all or nothing. Others who see the corpse are told the slot is gone.
- Money, alone: all of it goes to the player.
- Money, in a group: split in equal parts, whole copper, rest lost. vmangos splits among members in range. cmangos splits among all who own the loot. ForeverCore splits among members who are both allowed and in range. Some money is never split: in vmangos, money from a container item or from pickpocketing; in ForeverCore, everything except corpse money. The taker sees "You loot ..." alone and "Your share of the loot is ..." in a group. [V1][C5][F2]
- Master give: the item goes to the target.
- When everything is taken the corpse stops being lootable and then decays.

## Client view

| Step | Events | Source |
|---|---|---|
| Window opens | `LOOT_READY(autoloot)`, `LOOT_OPENED(autoloot, isFromItem)` | game (I9, one Forever 71427 capture) |
| Slot taken | Forever: `LOOT_SLOT_CLEARED(slot)` once or twice, then `CHAT_MSG_LOOT` and the bag events 43 to 119 ms later. The last thing closes the window: `LOOT_CLOSED` twice. Era: the bag events before `LOOT_SLOT_CLEARED`, or 40 ms after it. `LOOT_SLOT_CLEARED` comes once | game (`tests/fake_orders.lua`) |
| Stack count changes | `LOOT_SLOT_CHANGED(slot)` | documented name |
| Window closes | `LOOT_CLOSED` | game |
| Money | `PLAYER_MONEY`, `CHAT_MSG_MONEY` | assumed |
| Take fails | `UI_ERROR_MESSAGE` | assumed |
| Bind confirm | `LOOT_BIND_CONFIRM(slot)` | documented [B1] |
| Roll starts | `START_LOOT_ROLL(rollID, milliseconds, handle?)` | documented payload [G2] |
| Need or greed on a binding item | `CONFIRM_LOOT_ROLL(rollID, choice, reason)` | documented [G2] |
| Roll ends | chat lines (selected, rolls, won or all passed), `CANCEL_LOOT_ROLL(rollID)` | strings in [G1]; order assumed |
| Forever roll history | `LOOT_HISTORY_UPDATE_DROP`, `LOOT_HISTORY_UPDATE_ENCOUNTER`, `LOOT_ROLLS_COMPLETE` | documented names [G2]; when they fire is unknown |
| Master list | `OPEN_MASTER_LOOT_LIST`, `UPDATE_MASTER_LOOT_LIST` | documented [B3] |

docs/contracts.md (game):
- One Forever capture kept the whole order: ready, opened, slot cleared, closed. `GetNumLootItems()` was still 1 inside `LOOT_SLOT_CLEARED` and inside `LOOT_CLOSED`.
- Other captures show a count of 0 inside `LOOT_CLOSED`. Order for them was not kept.
- Era passed `true` for auto-loot; Forever `false`.
- `LOOT_OPENED` had two booleans on Forever, one recorded argument on Era.

## Limits and timing

- Roll: 60 seconds.
- Reward range: 74 yards by default in vmangos, cmangos and ForeverCore. See Group rules for the dungeon and raid exceptions. [V6][C7][F4]
- Corpse decay: emulator defaults are 300 seconds for normal and 600 for elite creatures (vmangos). Live values unknown.
- Money split drops the remainder.
- Loot throttles: none found.

## Races

- Two players take the same slot: the first wins. The second gets ERR_LOOT_GONE in vmangos, a closed window in cmangos, and no answer in ForeverCore.
- The same request twice: the second finds the slot empty, with the same three answers.
- The window closes while a request is on the way: the server ignores a take with no open loot.
- A roller leaves the group: only vmangos drops the vote. A logout drops it in none, so an open vote lets the roll run to 60 seconds. A winner who is offline keeps the claim in cmangos and ForeverCore. In vmangos the item stays locked, so nobody can take it, not even the winner on return. [V3][C2][F1]
- The corpse decays during a roll: should not happen, as the roll time is much shorter than decay (assumed).
- Lost reply: the client still shows the slot; a second take of it gets vmangos ERR_LOOT_GONE, a closed window in cmangos, or no answer in ForeverCore. [V1][C1][F3]
- Logout with the window open acts like closing it.

## Not settled

1. Full event order for auto-loot and manual loot. Probe: record every event, `GetNumLootItems()` and slot state inside each, for one player-run loot with two or more slots.
2. Events on bags full. Probe: record events and error text when the player clicks a slot with no room.
3. Money events in a group. Probe: record chat messages and `GetMoney()` around the player's loot with a group member near and far.
4. Roll events. Probe: record `START_LOOT_ROLL`, `GetLootRollItemInfo`, chat lines, `CANCEL_LOOT_ROLL` and history events through one roll, with the player's choice; and one with no answer.
5. Winner with full bags. Probe: only if it happens: record events and whether the corpse still shows the item.
6. Need eligibility on Era 1.15. Probe: record the can-need, can-greed and reason returns for items the player cannot equip.
7. Loot method change in combat. Probe: record the message if the player tries it.
8. Single eligible roller. Probe: record whether an above-threshold item needs a click when the other member is far.

## Sources

Read 2026-12-25.

- [V1] vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e, src/game/Handlers/LootHandler.cpp 43-753. Era.
- [V2] same commit, src/game/Objects/Player.cpp 7604-8001. Era.
- [V3] same commit, src/game/Group/Group.cpp 854-1250, 1621-1664, 1792-1818, 2456-2555. Era.
- [V4] same commit, src/game/Handlers/GroupHandler.cpp 336-389. Era.
- [V5] same commit, src/game/LootMgr.cpp 370-400, 435-452, 829-990. Era.
- [V6] same commit, src/game/Objects/Object.cpp 1473-1494; src/game/World.cpp 556; src/game/Objects/GameObject.cpp 2531-2553. Era.
- [C1] cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff, src/game/Loot/LootHandler.cpp 31-283. Era.
- [C2] same commit, src/game/Loot/LootMgr.cpp 648-950. [C3] same file 1127-1163, 1273-1296. [C4] same file 2069-2137; src/game/Loot/LootMgr.h 398. [C5] same file 2337-2385. [C6] same file 499-606, 1524-1619, 1636-1735. [C7] src/game/Entities/Player.cpp 19266-19272; src/game/World/World.cpp 468. Era.
- [F1] Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6, src/server/game/Loot/Loot.cpp 214-277, 388-439, 470-758, 912-957; Loot.h 34, 139-152. Forever.
- [F2] same commit, src/server/game/Handlers/LootHandler.cpp 45-72, 78-540. Forever.
- [F3] same commit, src/server/game/Entities/Player/Player.cpp 29684-29720. Forever.
- [F4] same commit, src/server/game/Entities/Player/Player.cpp 28848-28861; src/server/game/World/World.cpp 1006. Forever.
- [B1] Blizzard UI classic_era: Blizzard_UIParent/Vanilla/UIParent.lua. [B2] Blizzard_StaticPopup_Game/GameDialogDefs.lua. [B3] Blizzard_UIPanels_Game/Classic/LootFrame.lua.
- [G1] client census strings and enums (tools/clients/era.json, forever.json). [G2] tools/events/era.json, forever.json.
- Game captures: docs/contracts.md (gap I9) and tools/clients/measured-gaps.json.
