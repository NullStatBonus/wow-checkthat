# Trainer
The player talks to a trainer and learns a spell, ability or profession rank for money.

## Request
| Step | Era | Forever |
|---|---|---|
| Open | interact, or gossip choice | same |
| List | GetNumTrainerServices, GetTrainerServiceInfo(i): name, subText, type (header, available, unavailable, used), a fourth value [game] | GetTrainerServiceInfo(i): name, type, texture, required level, subText, category [game] |
| Price | GetTrainerServiceCost(i): copper; for a profession also true [game] | same; class row returns cost only [game] |
| Learn | BuyTrainerService(i) | same |
| Close | CloseTrainer | same |

Client checks before sending:
- The stock window enables Train only for a selected available row. For a new primary profession it first shows the CONFIRM_PROFESSION popup [U1].
- Both stock windows set the filters on every show: available on, unavailable on, used off. A hidden row is not counted [game].
- Money check in the window: the button is disabled when money is short (assumed; confirm).

## Checks
### Open (list)
1. trainer-unreachable: NPC has the trainer role and is reachable. Silent.
2. not-your-trainer: the class trainer is for another class, pet trainer needs a hunter, mount trainer needs the race (or Exalted), profession trainer needs a base spell. vmangos answers with a gossip text instead of a list [V1]. A learn request to the wrong trainer sends that gossip text as well as the failure [V1, V2]; cmangos sends the gossip text only [C1, C4]. 1.12 rule, not confirmed for 1.15.
3. Rows not for this class or race are left out. cmangos and ForeverCore also hide rows that fail a condition [C1, F2]; vmangos does not.

### Learn, Era (vmangos [V2])
1. trainer-unreachable, not-your-trainer, or no line of sight: failure "unavailable".
2. not-in-list: failure "unavailable".
3. not-available: failure "not enough skill" for any of these, checked in this order [V3]: already known; wrong class or race; level too low; previous rank or required spell missing; profession skill too low; no free primary profession slot.
4. not-enough-money: failure "not enough money".
5. cast-fails: failure "unavailable". No money taken.
cmangos: the same conditions, except no line-of-sight check and no cast-fails step. Failures are silent, but not-your-trainer sends the gossip text [C1, C2, C4].

### Learn, Forever (ForeverCore [F1])
1. trainer-unreachable: silent.
2. no open trainer window for this NPC, or wrong trainer list: silent.
3. not-available (not in the list, known, wrong class or race, skill line too low, required spell missing, level too low, no profession slot): failure "unavailable".
4. not-enough-money: failure "not enough money".

## Success
- vmangos: casts the teaching spell, takes the money, reports success [V2]. cmangos: takes the money, reports success, then teaches [C1]. ForeverCore: takes the money, teaches, sends no success report [F1]. Only vmangos guarantees no charge when the teaching fails.
- Price: base price x reputation factor. 10% off from Honored. 10% more for PvP rank 3+: vmangos at capital factions [V4], cmangos at any trainer friendly to the player's side [C3] (see vendor.md). Rounding: vmangos nearest [V2], cmangos down [C1], ForeverCore down [F1].
- A profession rank also raises the skill cap. A new primary profession uses one of the two profession slots.
- The list does not arrive again from the server by itself; the client refreshes rows (assumed). ForeverCore resends the list only for pet training [F1].

## Client view
| Case | Events |
|---|---|
| Open | TRAINER_SHOW with 0 rows, then TRAINER_UPDATE with the rows (game: first event had a count of 0, rows one update later) |
| Success | Forever (game): TRAINER_UPDATE, PLAYER_MONEY, TRAINER_UPDATE, SPELLS_CHANGED; or the money 129 ms later. Era (game): TRAINER_UPDATE, SPELLS_CHANGED, and 66 ms later TRAINER_UPDATE, PLAYER_MONEY, TRAINER_UPDATE |
| Failure | maybe UI_ERROR_MESSAGE; or nothing (assumed) |
| Close | TRAINER_CLOSED (documented) |
Events TRAINER_DESCRIPTION_UPDATE and TRAINER_SERVICE_INFO_NAME_UPDATE can fire when text loads (documented).
Era class trainer rows have no subText in one recording; Forever has 148 rows and Era 115 at a class trainer [game].

## Limits and timing
- Server throttle: unknown. vmangos notes that very fast clicks could once charge twice and it finishes the cast at once to stop that [V2].
- IsTradeskillTrainer returns a boolean; false at a class trainer [game].

## Races
- Two players do not share anything.
- Repeated request: the second finds the spell known: "not enough skill" (vmangos), "unavailable" (Forever) or silent (cmangos). No second charge.
- Closing the window: Forever ignores a later request. Era only needs the NPC in reach.
- Logout: learned spells stay.

## Not settled
1. Event order on a successful learn and its arguments. Record events, money and row types before and after the player trains one spell.
2. Failure messages. Record UI_ERROR_MESSAGE when the player uses a macro on a row that is unavailable or unaffordable.
3. Does TRAINER_UPDATE fire once or more after a learn? Record.
4. Does the client send anything for a disabled row? Record BuyTrainerService on an unavailable row the player runs.
5. Rounding of discounted prices. Record price and standing.

## Sources
All sources read 2026-12-25. Line numbers are of that commit.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era 1.12):
- [V1] src/game/Objects/Creature.cpp 1359-1487
- [V2] src/game/Handlers/NPCHandler.cpp 137-229, 248-329
- [V3] src/game/Objects/Player.cpp 4206-4272, 19601-19648
- [V4] src/game/Objects/Player.cpp 19549-19590

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era 1.12):
- [C1] src/game/Entities/NPCHandler.cpp 129-321
- [C2] src/game/Entities/Player.cpp 4066-4124
- [C3] src/game/Entities/Player.cpp 18774-18798
- [C4] src/game/Entities/Creature.cpp 953-1047

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), under src/server/game:
- [F1] Handlers/NPCHandler.cpp 153-182; Entities/Creature/Trainer.cpp 185-248, 391-489
- [F2] Entities/Creature/Trainer.cpp 133-183

Blizzard UI:
- [U1] Era Blizzard_TrainerUI/Blizzard_TrainerUI.lua; Forever Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua

Wiki: "API BuyTrainerService", "Event TRAINER UPDATE".
Game: docs/contracts.md (vendor, trainer and auction section).
