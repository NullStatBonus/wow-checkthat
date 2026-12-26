# Bank
The player talks to a banker, moves items between bags and bank, and buys more bank space.

## Request
| Action | Era | Forever |
|---|---|---|
| Open | interact with a banker or pick the gossip choice | same |
| Deposit or withdraw | use (right-click) or drag an item while the bank is open: C_Container.UseContainerItem(bag, slot), PickupContainerItem | same, into bank tabs |
| Buy space | PurchaseSlot() after the CONFIRM_BUY_BANK_SLOT popup. Cost and count from GetBankSlotCost and GetNumBankSlots | C_Bank.PurchaseBankTab(bankType) after the CONFIRM_BUY_BANK_TAB popup |
| Close | CloseBankFrame | same |

Client checks before sending:
- The buy popup is the only confirmation. The stock window hides the buy controls when all slots are owned (GetNumBankSlots "full") [U1].
- The Forever window asks C_Bank for the next tab and its cost, and whether this bank type can be viewed [U2].
- Forever unavailable event: PLAYERBANKBAGSLOTS_CHANGED was refused at registration in three Forever starts [game]. Do not depend on it there.

## Checks
### Open
1. banker-unreachable: NPC with the banker role, alive, friendly, in range (see vendor.md check 1). Failure is silent. Both [V1, C1, F1].
2. Forever: the request names the kind of bank. The general bank needs both the banker and the account banker role. The character bank needs only the banker role. ForeverCore ignores a request for the account bank alone. All failures are silent. [F1]
3. Forever only, ForeverCore: a character with a certain perk can use an innkeeper as a banker, with a cooldown [F6]. Low confidence.

### Move an item
1. item-gone: empty source slot. Silent. Both.
2. bank-closed: the banker must still be reachable. Era: vmangos sends the "too far from the bank" inventory error [V2]. cmangos does not check the banker for moves, so the move succeeds away from the banker [C2]. Forever: silent, and checked before the bank type and the empty slot [F2].
3. Forever only: the request must name the character bank; other types are ignored by this path [F2].
4. cannot-store, deposit (vmangos, ForeverCore), with an inventory error. In order: item has a pending loot; item bound to another player; unique carry limit; wrong slot type; a bag into a bank bag slot that was not bought ("you must purchase that bag slot"); a non-empty bag into another bag; no free room (ERR_BANK_FULL) [V3, F5]. Forever: a currency token is also refused, before the carry limit, and "not bought" counts the bought tabs [F5].
5. cannot-store, withdraw: no bag room or carry limit. Inventory error. Both [V2, F2].
6. same-place: deposit that would land where it is: Era sends an empty error; Forever sends "can't swap" [V2, F2].

### Buy space
Era, in order:
1. not-a-banker: result "not a banker" (vmangos [V4]); silent in cmangos [C4].
2. all-owned: result "too many" (ERR_BANKSLOT_FAILED_TOO_MANY). vmangos answers this only when the client price data has no next row; whether that data has rows past slot 6 was not checked [V4]. cmangos is silent above the slot maximum [C4].
3. not-enough-money: result "insufficient funds" (ERR_BANKSLOT_INSUFFICIENT_FUNDS).

Forever (ForeverCore [F3]), in order:
1. banker unreachable: silent.
2. wrong bank type: silent.
3. no next tab in data: silent.
4. not-enough-money: silent.
5. no room for the slot: inventory error "bank full".

## Success
- Deposit and withdraw move the whole stack. All or nothing when no room. Era (vmangos): top up stacks in the main slots, then in specialty bags, then in other bags; then use free slots in specialty bags, then the main slots, then other bags [V3]. Forever (ForeverCore): top up stacks in tab order, then take free slots in tab order [F5].
- Withdraw updates quest objective counts up; deposit lowers them (Forever does this on both [F2]; vmangos only on withdraw [V2]).
- Era buy: owned bank bag slots +1, money minus the price. The price rises per slot and comes from client data. Maximum 6 bag slots. 24 item slots in the main bank [V4, V5].
- Forever buy: a new tab, money minus its cost. ForeverCore says a new character owns no tab and the first one costs 0, taken from a beta recording it cites [F4]. Medium-low confidence. Later purchases are bag-slot style tabs [F3].

## Client view
| Case | Events |
|---|---|
| Open | PLAYER_INTERACTION_MANAGER_FRAME_SHOW, BANKFRAME_OPENED (game: BANKFRAME_OPENED recorded, I7) |
| Item in a main bank slot changes (Era) | PLAYERBANKSLOTS_CHANGED with the slot (documented) |
| Item in a bank bag changes | BAG_UPDATE for that bag, not PLAYERBANKSLOTS_CHANGED (documented wiki) |
| Move | ITEM_LOCK_CHANGED, then the slot events, then BAG_UPDATE_DELAYED (assumed order) |
| Buy slot, Era | PLAYERBANKBAGSLOTS_CHANGED and PLAYER_MONEY (documented use; order assumed). No success answer is sent, only the changed values [C4] |
| Buy tab, Forever | BANK_TABS_CHANGED, PLAYER_MONEY (documented names; order assumed) |
| Failure | UI_ERROR_MESSAGE, or nothing where marked silent |
| Close | BANKFRAME_CLOSED (documented) |

## Limits and timing
- Era: 24 main slots, up to 6 bank bags.
- Throttle: unknown. Confirm popup timing: none.

## Races
- A bank is private. No two-player race.
- Repeated move request: the second finds the source empty or moves whatever is there now.
- Walking away: moves then fail with bank-closed on vmangos and ForeverCore; cmangos still moves the item [V2, F2, C2]. The client closes the frame (assumed).
- Logout: finished moves persist.

## Not settled
1. Event order for one deposit, one withdraw, into a main slot and into a bag. Record events with arguments while the player moves items.
2. Forever tabs: record C_Bank purchased-tab data, money and events before and after the player buys a tab. Record the count on a new character.
3. Era: record GetNumBankSlots, GetBankSlotCost, money, and events around one purchase the player makes.
4. Error text for a full bank and for a purchase with too little money. Record UI_ERROR_MESSAGE.
5. Does CloseBankFrame or walking away fire BANKFRAME_CLOSED once or twice? Record.

## Sources
All sources read 2026-12-25. Line numbers are of that commit.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era 1.12):
- [V1] src/game/Handlers/NPCHandler.cpp 71-81; Handlers/ItemHandler.cpp 719-742
- [V2] src/game/Handlers/ItemHandler.cpp 85-90, 134-139, 783-858; Objects/Player.cpp 2385-2401
- [V3] src/game/Objects/Player.cpp 9863-10043
- [V4] src/game/Handlers/ItemHandler.cpp 744-781
- [V5] src/game/Objects/Player.h 520-527

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era 1.12):
- [C1] src/game/Entities/NPCHandler.cpp 69-89
- [C2] src/game/Entities/ItemHandler.cpp 111-230, 902-975
- [C4] src/game/Entities/ItemHandler.cpp 858-900

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), under src/server/game:
- [F1] Handlers/BankHandler.cpp 66-103
- [F2] Handlers/BankHandler.cpp 30-64, 105-152
- [F3] Handlers/BankHandler.cpp 154-243
- [F4] Handlers/CharacterHandler.cpp 1709-1711
- [F5] Entities/Player/Player.cpp 12469-12615
- [F6] Handlers/ItemHandler.cpp 1265-1283; Entities/Player/Player.cpp 15529-15534, 15727-15731

Blizzard UI:
- [U1] Era Blizzard_UIPanels_Game/Vanilla/BankFrame.lua and .xml; Blizzard_StaticPopup_Game/GameDialogDefs.lua
- [U2] Forever Blizzard_UIPanels_Game/Camelot/BankFrame.lua; BankDocumentation.lua (both)

Wiki: "Event PLAYERBANKSLOTS CHANGED", "API GetNumBankSlots".
Game: docs/contracts.md (I7; unavailable events).
