# Gossip, flight paths and innkeeper
The player talks to an NPC, picks a choice, flies from a flight master, or sets the hearthstone at an innkeeper.

## Request
| Step | Both clients |
|---|---|
| Talk | interact with the NPC (secure action; an addon cannot do it for the player) |
| Choose | C_GossipInfo.SelectOption(optionID) or SelectOptionByIndex(orderIndex). A choice with a cost or code asks first (GOSSIP_CONFIRM, GOSSIP_ENTER_CODE) |
| Quest row | C_GossipInfo.SelectAvailableQuest / SelectActiveQuest |
| Close | C_GossipInfo.CloseGossip |
| Fly | TakeTaxiNode(index) on the flight map; CloseTaxiMap |
| Bind | ConfirmBinder() after the CONFIRM_BINDER popup |

Client checks before sending:
- With exactly one choice, no quests and no forced gossip, the stock window picks it by itself if the choice is marked to auto-select [U1].
- An NPC with one service and no gossip role can open that service directly, without a gossip window (assumed).
- Flight map: the client lists node types (current, reachable, distant) and cost through TaxiNodeGetType and TaxiNodeCost [U2].

## Checks
### Talk
1. npc-unreachable: player alive (unless the NPC is special) and not flying; NPC neutral or better, not in combat, in range. Silent. Both [V1, F1, F8]. 1.12 also needs the player in control [V1].
2. Forever: the NPC needs the gossip role [F1]. 1.12 accepts any reachable NPC [V1].
3. Talking breaks some buffs (stealth-like states) and makes the NPC stop walking.

### Menu contents (1.12 [V2])
A choice is listed only if the NPC has the matching role and: vendor has items; trainer is for this player; stable only for hunters; spirit healer only when dead; battle master may serve the player; other conditions hold. Quests of the NPC are added to the default menu. An NPC with quests, no gossip role and no vendor role goes straight to the quest window.

### Pick a choice
1. bad-choice: index or ID not in the current menu. Silent. Both [V3, F2].
2. Forever: the gossip window for this NPC must still be open; a stale menu ID is ignored [F2].
3. npc-unreachable: silent.
4. code-missing: a coded choice without a code does nothing [V3].
5. Forever: cost above money: buy error "not enough money" and the window closes [F3]. Otherwise the cost is taken after the choice runs; some choices that fail are not charged [F3].
Success: the service window opens (vendor, trainer, bank, flight map, auction), or a new menu, or a point of interest mark on the map, or a popup.

### Flight
Learn a node first:
- Talking to a flight master whose node is unknown, or asking for the flight map there, learns it, shows "new flight path" (ERR_NEWTAXIPATH) and does NOT open the flight map that time [V4, C4, F4]. vmangos still opens the gossip or quest window if the NPC has quests [V2].

Take a flight, Era, in order [V5, C1, C4]:
1. flight-master-unreachable: silent.
2. busy: logging out or in combat. ERR_TAXIPLAYERBUSY.
3. no-control (stunned or feared states): silent.
4. unknown-node: a node the player has not learned. vmangos is silent at this point. cmangos checks it right after reach, before busy, and answers ERR_TAXINOTVISITED.
5. mounted: ERR_TAXIPLAYERALREADYMOUNTED. shapeshifted: ERR_TAXIPLAYERSHAPESHIFTED (some forms). casting: busy.
6. Unknown starting node: ERR_TAXINOSUCHPATH. Too far from it: ERR_TAXITOOFARAWAY. No path between two stops: vmangos is silent; cmangos answers ERR_TAXIUNSPECIFIEDSERVERERROR for the first hop, or flies a shortened trip when a later hop is missing.
7. not-enough-money: total of all hops is checked. ERR_TAXINOTENOUGHMONEY.

Take a flight, Forever [F4, F5]:
1. flight-master-unreachable: ERR_TAXITOOFARAWAY.
2. not-visited: ERR_TAXINOTVISITED.
3. no route at all: ERR_TAXINOSUCHPATH.
4. busy: logout, combat, stunned or rooted. ERR_TAXIPLAYERBUSY. Other loss of control: silent.
5. Stances end automatically; mounts are removed; a disguise gives "shapeshifted"; casting gives busy.
6. A broken hop inside a route: silent.
7. not-enough-money (ERR_TAXINOTENOUGHMONEY).
The player also need not pick hops: the server builds the route [F4].

### Bind (innkeeper)
1. Choosing the innkeeper choice closes gossip and sends a confirm question. Nothing changes yet [V6, C2].
2. ConfirmBinder, checks: player alive; innkeeper reachable; not inside an instance. Failure is silent [V7, F6].
3. 1.12 has no "already bound here" check in these handlers. The client has ERR_DEATHBINDALREADYBOUND; when the live server uses it is unknown.

## Success
- Flight: the pet is put away, trade is cancelled, money goes out, the flight starts and the player loses control until it ends. vmangos also ends stealth, and ends PvP status unless the player chose it [V5, V10]; cmangos does not end stealth [C1]. 1.12 charges the first hop now [V5] and each later hop when the flight reaches it [V10]. ForeverCore does the same [F5, F7].
- Flight price: path price x discount. 1.12: 10% Honored, plus 5% at PvP rank 2 and 5% more at rank 4 at capital factions, rounded to nearest [V8]; cmangos is the same ranks, but only at PvP-flagged flight masters [C3]. Forever: Honored 10% only, rounded up, plus a perk modifier [F5]. Sources differ.
- Bind: the home location becomes where the player stands; the message "... is now your home" (ERR_DEATHBIND_SUCCESS_S) shows [V9]. ForeverCore also gives a new Hearthstone if the player has none and has room [F6].

## Client view
| Case | Events |
|---|---|
| Gossip opens | GOSSIP_SHOW (game: options recorded at GOSSIP_SHOW; Forever also recorded an empty menu and a quest menu) |
| Choice opens a service | GOSSIP_CLOSED, then the service event (MERCHANT_SHOW, TRAINER_SHOW, TAXIMAP_OPENED, BANKFRAME_OPENED) (order assumed) |
| New menu | GOSSIP_SHOW again (assumed; GOSSIP_CLOSED may fire between) |
| Close | GOSSIP_CLOSED (documented). CloseGossip from the window hide can follow |
| Flight map | TAXIMAP_OPENED (documented); TAXIMAP_CLOSED |
| Flight starts | Forever (game): PLAYER_CONTROL_LOST, PLAYER_MONEY; the place of TAXIMAP_CLOSED is not recorded. Era: PLAYER_MONEY, TAXIMAP_CLOSED, PLAYER_CONTROL_LOST; at landing PLAYER_CONTROL_GAINED (assumed order) |
| Flight refused | UI_ERROR_MESSAGE (assumed); map stays |
| New node | UI_INFO_MESSAGE with ERR_NEWTAXIPATH (assumed event) |
| Bind asked | GOSSIP_CLOSED, CONFIRM_BINDER with the area name (documented: stock UI shows the popup) |
| Bind done | HEARTHSTONE_BOUND, chat or info message (documented name; order assumed) |

## Limits and timing
- Throttle: unknown. Flight time depends on the path; not set by these rules.
- Forever bank through innkeeper has a cooldown (see bank.md).

## Races
- A repeated choice after the window changed is ignored (Forever checks the menu; 1.12 reads the current menu, so the same index may mean another choice).
- Double TakeTaxiNode: the second finds the player already flying and the NPC check fails. Era: silent (vmangos [V1]; cmangos assumed). ForeverCore: ERR_TAXITOOFARAWAY [F4].
- Walking away: silent failure, except a flight request on ForeverCore, which answers ERR_TAXITOOFARAWAY [F4]; the client closes the window (assumed).
- Logout during flight: 1.12 refuses to start a flight while logging out. Resume after relog: unknown here.
- Confirm popup left open and the player walks away: ConfirmBinder fails silently.

## Not settled
1. Event order choice to service window. Record events while the player picks each choice type.
2. Direct-open NPCs. Record which events fire when the player talks to a one-service NPC.
3. First visit to a flight master: record events and messages.
4. Flight: record money, events and messages for one flight, and for a refused one (too little money, in combat) that the player tries.
5. Bind: record GetBindLocation before and after, and event order. Also what happens when already bound at that inn.
6. Is CONFIRM_BINDER sent on Forever through the interaction manager only? Record events.

## Sources
All sources read 2026-12-25. Line numbers are of that commit.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era 1.12):
- [V1] src/game/Handlers/NPCHandler.cpp 331-354; Objects/Player.cpp 2433-2502
- [V2] src/game/Objects/Player.cpp 11981-12204
- [V3] src/game/Handlers/NPCHandler.cpp 356-400; Objects/Player.cpp 12205-12326
- [V4] src/game/Handlers/TaxiHandler.cpp 61-81, 129-150
- [V5] src/game/Objects/Player.cpp 17894-18153; Handlers/TaxiHandler.cpp 153-181
- [V6] src/game/Objects/Player.cpp 8263-8270
- [V7] src/game/Handlers/NPCHandler.cpp 465-492
- [V8] src/game/Objects/Player.cpp 19549-19590
- [V9] src/game/Spells/SpellEffects.cpp 5882-5909
- [V10] src/game/Movement/WaypointMovementGenerator.cpp 355-431

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era 1.12):
- [C1] src/game/Entities/Player.cpp 17171-17293
- [C2] src/game/Entities/Player.cpp 11963-11969
- [C3] src/game/Entities/Player.cpp 18800-18817
- [C4] src/game/Maps/TaxiHandler.cpp 66-129, 141-226; Entities/Taxi.cpp 193-222

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), under src/server/game:
- [F1] Handlers/NPCHandler.cpp 184-220
- [F2] Handlers/NPCHandler.cpp 222-304
- [F3] Entities/Player/Player.cpp 15761-16030
- [F4] Handlers/TaxiHandler.cpp 94-128, 164-214
- [F5] Entities/Player/Player.cpp 25248-25447
- [F6] Handlers/NPCHandler.cpp 352-393
- [F7] Movement/MovementGenerators/FlightPathMovementGenerator.cpp about line 133
- [F8] Entities/Player/Player.cpp 2019-2073

Blizzard UI:
- [U1] Blizzard_UIPanels_Game/Shared/GossipFrameShared.lua (both)
- [U2] Era Blizzard_UIPanels_Game/Classic/TaxiFrame.lua and .xml
- Event names: GossipInfo, TaxiMap and other generated API documentation (both).

Game: docs/contracts.md (I13 gossip).
