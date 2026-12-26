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

1. The player is dead or charmed: `cannot-loot`, silent or "player not found". [V1]
2. Not standing: `not-standing`, ERR_LOOT_NOTSTANDING. Stunned: `stunned`, ERR_LOOT_STUNNED. 1.12 source. [V1]
3. A spell being cast is interrupted. It is not an error.
4. Opening a second target closes the first.
5. The target is missing or alive: `no-permission`, ERR_LOOT_DIDNT_KILL. [V2]
6. Too far: `too-far`, ERR_LOOT_TOO_FAR. Range is melee reach. Ground objects use about 5 yards. [V2][F2]
7. Nobody has a claim on the kill: the window closes. [V2]
8. Not the tapper or the tapper's group: the server sends an empty view. The client shows nothing to take. [V2]

ForeverCore answers nothing for a dead player or a bad target. [F2]

### Take a slot

1. No open loot, dead or charmed: the window is released. [V1]
2. Range again. Too far: ERR_LOOT_TOO_FAR. [V1]
3. The slot is already taken: `already-looted`, ERR_LOOT_GONE. [V1]
4. The player may not have this item: ERR_LOOT_DIDNT_KILL. [V1]
5. A roll is running on the item: `roll-pending`. vmangos answers ERR_LOOT_DIDNT_KILL. The client has ERR_LOOT_ROLL_PENDING; which one live sends is unknown. [V1][G1]
6. Master loot and the item is at or above the threshold: refused for a direct take. [V1]
7. The bags: `bags-full` (ERR_INV_FULL) or `unique` (ERR_ITEM_MAX_COUNT). The item stays. [V1]

### Money

1. Dead or charmed or no open loot: nothing. Out of range: nothing. [V1]
2. In a group the money is split. See Success.

### Loot roll answer

1. No group: nothing. [V3][C1]
2. Choice out of range: nothing.
3. No roll for this player, or already answered: nothing. The first answer is final. [V3][C2][F1]
4. The choice is not offered (need on a greed-only item, disenchant without the skill): nothing. [C2][F1]
5. A play-time restriction turns any choice into pass (vmangos).

### Set the loot method

1. Not the group leader: nothing. [V4][C1]
2. Master loot: the named master must be in the group. vmangos checks this. [V4]
3. The client has ERR_SET_LOOT_METHOD_FAILED_COMBAT ("a party member is in combat") [G1]. The vanilla sources do not check combat. Unknown for Era and Forever.

### Master loot give

In order:
1. The giver is not the master looter: ERR_LOOT_DIDNT_KILL. [V1][C1][F2]
2. The target is not online: `no-player`, ERR_LOOT_PLAYER_NOT_FOUND. [V1][C1][F2]
3. The target is not in the group or raid, or is on another map: `cannot-assign`, ERR_LOOT_MASTER_OTHER. [V1][C1][F2]
4. The giver does not have this corpse open. [V1]
5. The giver is beyond group reward range (vmangos only): ERR_LOOT_TOO_FAR. [V1]
6. Bad slot, or already taken: "item not found" (vanilla) or ERR_LOOT_MASTER_OTHER (ForeverCore). [V1][F2]
7. The target was not eligible at the kill: ERR_LOOT_MASTER_OTHER. [V1][C1][F2]
8. The target's bags: ERR_LOOT_MASTER_INV_FULL, ERR_LOOT_MASTER_UNIQUE_ITEM, or ERR_LOOT_MASTER_OTHER. The target also sees the inventory error in vmangos. The item stays. [V1][C1][F2]

## Group rules

The threshold is an item quality. The usual default is uncommon (green); assumed.

| Method | At or above the threshold | Below the threshold |
|---|---|---|
| Free for all | anyone in the tapping group takes anything | same |
| Round robin | only the current looter | only the current looter |
| Group loot | a roll among eligible members | the current looter first |
| Need before greed | a roll; see below | the current looter first |
| Master loot | only the master gives it | the current looter first |

- The current looter rotates to the next group member in range after each corpse. [V3]
- When the current looter closes the window with items left (not master loot), the rest is free for the group. [V1][C3]
- Eligible means: in the group, online, in range (74 yards in vmangos) at the kill, and allowed to have the item. [V3]
- Need before greed: vmangos 1.12 puts only players who can use the item into the roll. cmangos and ForeverCore let all roll, but those who cannot use it get no Need button (ForeverCore's mechanism may differ by item). [V3][C2][F1]
- With one eligible player there is no roll. vmangos gives the item to that player at once. cmangos and ForeverCore leave it on the corpse as an ordinary item. [V3][C2][F1]
- Quest items and "one for each" items skip rolls. Each eligible player sees an own copy. A quest item shows only to players whose quest still needs it. [V1][V5]
- ForeverCore: a player with "pass on loot" set is passed automatically. [F1]

## Rolls

1. vmangos starts all rolls on a corpse when a group member first opens it. When the other sources start them was not checked. [V2]
2. A roll lasts 60 seconds in all three sources. It ends early when all have answered. [V3][C2][F1]
3. Any need beats any greed (and disenchant). The highest number of the winning kind wins. Numbers run 1 to 100.
4. Who does not answer counts as not taking part.
5. Everyone passes or times out: the item stays on the corpse, free to take under the looting rules (cmangos: released to all). [V3][C2]
6. vmangos draws the numbers at the end. cmangos and ForeverCore draw at each answer. All three show the numbers when the roll ends (assumed for ForeverCore).
7. The winner gets the item at once, with no click.
8. The winner's bags are full: the item stays on the corpse, kept for the winner. The winner takes it later by looting. [V3][C4][F1]

## Success

- Take a slot: one item stack moves to the bags, all or nothing. Others who see the corpse are told the slot is gone.
- Money, alone: all of it goes to the player.
- Money, in a group: split in equal parts, whole copper, rest lost. vmangos splits among members in range. cmangos splits among all who own the loot. ForeverCore splits among those allowed. The taker sees "You loot ..." alone and "Your share of the loot is ..." in a group. [V1][C5]
- Master give: the item goes to the target.
- When everything is taken the corpse stops being lootable and then decays.

## Client view

| Step | Events | Source |
|---|---|---|
| Window opens | `LOOT_READY(autoloot)`, `LOOT_OPENED(autoloot, isFromItem)` | game (I9, one Forever 71427 capture) |
| Slot taken | `LOOT_SLOT_CLEARED(slot)`, then bag events and `CHAT_MSG_LOOT` | `LOOT_SLOT_CLEARED` game; rest assumed |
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
- Reward range: 74 yards (vmangos default).
- Corpse decay: emulator defaults are 300 seconds for normal and 600 for elite creatures (vmangos). Live values unknown.
- Money split drops the remainder.
- Loot throttles: none found.

## Races

- Two players take the same slot: the first wins; the second gets "already looted".
- The same request twice: the second finds the slot empty.
- The window closes while a request is on the way: the server ignores a take with no open loot.
- A roller leaves the group or logs out: assumed their vote is dropped. A winner who is offline keeps the claim; the item stays on the corpse.
- The corpse decays during a roll: should not happen, as the roll time is much shorter than decay (assumed).
- Lost reply: the client still shows the slot; a second take answers "already looted".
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

- [V1] vmangos/core ca6630b65421dc142b380503c24b046da55dfb79, src/game/Handlers/LootHandler.cpp 43-753. Era.
- [V2] same commit, src/game/Objects/Player.cpp 7604-8001. Era.
- [V3] same commit, src/game/Group/Group.cpp 854-1250, 2456-2555. Era.
- [V4] same commit, src/game/Handlers/GroupHandler.cpp 336-389. Era.
- [V5] same commit, src/game/LootMgr.cpp 370-400, 829-990. Era.
- [C1] cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff, src/game/Loot/LootHandler.cpp 150-283. Era.
- [C2] same commit, src/game/Loot/LootMgr.cpp 648-950. [C3] same file 1127-1163, 1273-1295. [C4] same file 2069-2135. [C5] same file 2337-2385. Era.
- [F1] Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6, src/server/game/Loot/Loot.cpp 214-277, 470-758; Loot.h 34, 139-152. Forever.
- [F2] same commit, src/server/game/Handlers/LootHandler.cpp 78-540. Forever.
- [B1] Blizzard UI classic_era: Blizzard_UIParent/Vanilla/UIParent.lua. [B2] Blizzard_StaticPopup_Game/GameDialogDefs.lua. [B3] Blizzard_UIPanels_Game/Classic/LootFrame.lua.
- [G1] client census strings and enums (tools/clients/era.json, forever.json). [G2] tools/events/era.json, forever.json.
- Game captures: docs/contracts.md (gap I9) and tools/clients/measured-gaps.json.
