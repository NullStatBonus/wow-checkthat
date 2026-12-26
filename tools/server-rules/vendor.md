# Vendor
The player talks to a merchant, then buys, sells, buys back or repairs.

Client names below: Era = 1.15.x. Forever = 1.60.x. "Game" facts come from docs/contracts.md. A rule marked [V] or [C] only is a 1.12 rule, not confirmed for 1.15.

## Request

| Action | Era | Forever | Arguments |
|---|---|---|---|
| Open | interact with the NPC, or a gossip choice | same | none |
| Read list | GetMerchantNumItems, GetMerchantItemInfo (9 values; number available -1 = unlimited) [game] | C_MerchantFrame.GetItemInfo returns a table; GetMerchantItemInfo does not exist [game] | list index from 1 |
| Buy | BuyMerchantItem(index, quantity) | same | quantity optional. Without it the client buys one vendor batch |
| Sell | C_Container.UseContainerItem on a bag item while the merchant is open, or drop a carried item on the merchant | same | bag, slot |
| Buy back | BuybackItem(slot) | same | 1 to 12 |
| Repair all | RepairAllItems() | same, plus a guild-money flag | |
| Repair one | repair cursor, then click the item | same | |
| Sell all grey items | does not exist | C_MerchantFrame.SellAllJunkItems, if IsSellAllJunkEnabled | |
| Close | CloseMerchant | same | |

What a quantity means:
- 1.15 and 1.60 client: the number of single items. The stock split window works out what you can afford per single item [U1, W1].
- vmangos and cmangos (1.12 protocol): the number of vendor batches. Items = batch size x quantity [V1, C1].
- Sources differ. For the simulator use single items on both clients (documented). Confirm with a probe.

Checks in the client before it sends:
- Right-click on an item priced 150 gold or more asks for confirmation first. An item with a non-money cost also asks [U1, U2]. A direct BuyMerchantItem call asks nothing.
- The split window limits the amount to the smaller of the maximum stack and what the money allows [U1].
- The repair-all button is disabled when GetRepairAllCost says repair is not possible [U1].
- Repair controls show only when CanMerchantRepair is true [U1].

## Checks

### Reaching the merchant (every action)
1. vendor-unreachable: the NPC must exist, have the vendor role (repair role for repair), be alive, not hostile or unfriendly, not in combat, not charmed, and close enough. The player must be in control and not on a flight. Distance: about 5 yards in 1.12 [V2, C2]; its combat reach plus 4 yards on Forever [F2]. Seen: for buy, "too far" buy error; for sell and buy back, a sell error "can't find vendor"; for repair, nothing at all. Both [V1, V4, F1].
2. A dead player can talk only to a few special NPCs [V2, F2]. A buy while dead does nothing and sends no error [V1, C1, F1]. Both.

### Buy, Era (order of vmangos [V1]; cmangos is the same except where noted [C1])
1. player-dead: nothing happens, no message.
2. unknown-item: the item does not exist. Buy error "item not found".
3. vendor-unreachable: buy error "too far".
4. not-sold-here: the vendor list is empty, or the item is not on it, or it is hidden from this player. Hidden means: wrong class for a bind-on-pickup item, wrong race, reputation too low for a vendor-faction rank item, or a special condition. Buy error "item not found".
5. sold-out: a limited item has fewer left than the amount asked. vmangos sends "already sold" when none are left (the client then shows 0 for that row) and "sold out" when some are left but too few [V1]. cmangos sends "already sold" for both [C1]. UI error is probably ERR_VENDOR_SOLD_OUT (assumed).
6. reputation-too-low: buy error for reputation.
7. rank-too-low: the item needs a PvP rank (highest rank reached, or current rank on some patches) and a level. 1.12 rule, not confirmed for 1.15.
8. not-enough-money: the price is above the money held. Buy error, ERR_NOT_ENOUGH_MONEY.
9. cannot-store: no room, or a carry limit such as a unique item. Inventory error such as ERR_INV_FULL or ERR_ITEM_MAX_COUNT. Nothing is taken. If the buy targets an equipment slot, the amount must be exactly one and the player must be able to equip it.

Note the order: stock is checked before money, and money before bag room.

### Buy, Forever (ForeverCore [F1])
1. bad-target-slot: an impossible bag or slot. Silent.
2. player-dead: silent.
3. unknown-item, then wrong-class (bind-on-pickup item for another class): "item not found".
4. wrong-faction item: silent.
5. vendor-unreachable: "too far".
6. not-sold-here: a vendor condition fails, the list is empty, or the row does not hold that item.
7. locked-row: a per-row player condition fails. Inventory error "item locked".
8. sold-out: fewer left than asked. Always "already sold".
9. reputation-too-low.
10. Non-money cost (rank or token items): quantity must be a multiple of the batch size; then tokens, currencies, rating, reputation, guild and achievement. Mostly the inventory error "missing turn-ins".
11. not-enough-money.
12. cannot-store: inventory error.
ForeverCore has no separate 1.12 honor-rank check here; it uses cost records and row conditions. How sure: low to medium. It is emulator work, not a recording.

### Sell
1. vendor-unreachable: sell error "can't find vendor". Both [V4, C4, F3].
2. vendor-will-not-buy: some Forever NPCs refuse all sales (ERR_VENDOR_DOESNT_BUY, assumed text). Forever [F3].
3. item-gone: the item is not held. vmangos and Forever send "can't find item" [V4, F3]; cmangos is silent [C4].
4. Forever only: a refundable purchase is silently ignored [F3].
5. not-yours: sell error. Both.
6. in-bank: an item in the bank cannot be sold. vmangos only [V4].
7. bag-not-empty: a bag with items cannot be sold. Error "only empty bags" in 1.12; Forever uses the general "can't sell" [F4].
8. being-looted: a container open for loot cannot be sold.
9. too-many: the amount is above the stack size. An amount of 0 means the whole stack.
10. no-value: the item has no sell price. "The merchant doesn't want that item" (assumed: ERR_VENDOR_NOT_INTERESTED).
11. Forever only: money-cap. The sale would pass the gold limit, so it fails [F4]. In 1.12 the money stops at the limit and the sale goes through [V4, C4].

### Buy back
1. vendor-unreachable: any vendor will do; it need not be the one you sold to. Sell error "can't find vendor". Both [V5, C5, F5].
2. empty-slot: buy error "item not found".
3. not-enough-money: buy error.
4. cannot-store: inventory error. The item stays on the buy-back list.

### Repair
1. vendor-unreachable or no repair role: silent. Both [V6, C6, F6].
2. Era (1.12): repair-all goes item by item. An item the player cannot pay for is skipped, and later cheaper items are still repaired. No error message. Order: worn items, equipped bags, backpack, then items inside bags [V7, C7].
3. Forever (ForeverCore): repair-all is all or nothing. The total is added first. If money is short, nothing is repaired and the server says nothing [F7]. Sources differ from 1.12. Not settled for 1.60.
4. Forever guild repair: the player must be in a guild with an allowance. Cheapest items are repaired first until the allowance runs out [F7].
5. Repair one item: that item only; short money means nothing happens.
Items with no durability, or full durability, cost nothing. Bank items are never repaired.

## Success

### Prices
- The 10% reputation discount applies from Honored with the vendor's faction. Higher standing gives no more. All sources agree for Forever and 1.12 [V8, C8, F8].
- 1.12 also gives 10% more for PvP rank 3 (Sergeant) or higher at friendly capital-city factions [V8, C8]. So 20% is possible. cmangos prices repairs differently: 10% Honored, plus 5% at PvP rank 2 and 5% at rank 4, only at PvP-flagged NPCs [C13]; vmangos uses the vendor rule for repairs [V7, V8]. Forever: ForeverCore has no rank discount; it has a perk that changes prices [F8, F1]. 1.12 rule, not confirmed for 1.15.
- Rounding differs. vmangos rounds (batch price x batches) x discount to the nearest copper [V1]. cmangos rounds down [C1]. ForeverCore computes price per amount (rounded up), then discounts and rounds down, never below 1 copper [F1]. The listed price is the discounted price of one batch.

### Buy
All or nothing: money goes out, the item is made and stored, and limited stock drops by the number of items. The server then tells the buyer the row, the new stock (or "unlimited") and the amount, and announces the new item [V1, F9].

### Limited stock (two buyers)
- Stock belongs to one vendor in the world and is shared by all players. It is counted per item, not per row [V9, C9, F10].
- It lives in memory. A respawn or server restart refills it [V9].
- Requests are handled one at a time, so the last item cannot be sold twice.
- The server does not tell other players that the stock changed. Their window keeps the old number until they ask for the list again or a buy fails.
- Example: stock 1. A and B both see 1. A buys: A pays, gets the item, sees 0. B clicks buy: B gets sold-out, pays nothing, gets nothing. vmangos then sets B's row to 0 [V1].
- A request for more than what is left fails in full. No partial sale.
- Restock: after each full restock interval, one batch per interval is added, up to the maximum. It is worked out only when somebody looks at the list or buys. Selling items to the vendor never raises stock.
- Timer details [V9, C9, F10]: when a look adds stock below the maximum, the timer restarts from that moment (the spare part of an interval is lost). Every purchase also restarts the timer, even if no interval passed. So frequent buying delays restock.
- vmangos can vary the interval by up to 20% and shorten it on crowded realms, per item [V9]. Others do not.
- A new list: 1.12 shows a sold-out row with 0 [V10, C10]. ForeverCore and TrinityCore leave a sold-out row out of the list, so later rows move up [F11, T1]. The sources differ. Game data needed. Era live: assumed row stays with 0 (the stock UI greys a row with 0 [U1]).

### Sell
- Item (or split part of the stack) leaves the bags and goes to the buy-back list. Money is added.
- Money in 1.12: unit sell price x amount; scaled down by used charges; minus the repair cost of lost durability (if the repair cost is as big as the price, the result is very small: 1 copper) [V4, C11]. The sources differ on small details of the order of charges, count and repair. Forever: the same idea, per unit, then x amount [F12].
- Quest objective counts drop at once.
- Forever sell-all-grey: sells every poor-quality item with a price in backpack and bags, skips bags set to "do not sell junk", and stops at the first failure [F13].

### Buy back
- Money goes out, the same item (with its durability, charges and count) returns to the bags. All or nothing.
- The price is exactly what the vendor paid [V5, F5].

### Repair
- Durability returns to maximum and money goes out. A broken worn item gives its stats again [V7].
- Cost per item: grows with lost durability, item level, item type and quality, from client data tables. Discounted by reputation, at least 1 copper [V7, F14].

## Client view

Order below is assumed unless marked. The server sends buy and sell answers at once, but money and bag changes reach the client with the next object update. So do not rely on the order between MERCHANT_UPDATE and PLAYER_MONEY.

| Case | Events |
|---|---|
| Open | MERCHANT_SHOW (documented). On a first visit item names and links can be nil until item data loads (game); then MERCHANT_UPDATE or GET_ITEM_INFO_RECEIVED |
| Buy success | chat loot line "You receive item" (CHAT_MSG_LOOT), PLAYER_MONEY, BAG_UPDATE, BAG_UPDATE_DELAYED, MERCHANT_UPDATE for limited stock and buy-back changes (assumed) |
| Buy failure | UI_ERROR_MESSAGE only; MERCHANT_UPDATE also after "already sold" (assumed). No PLAYER_MONEY |
| Sell success | ITEM_LOCK_CHANGED, BAG_UPDATE, PLAYER_MONEY, BAG_UPDATE_DELAYED, MERCHANT_UPDATE (assumed) |
| Sell failure | ITEM_LOCK_CHANGED (unlock), UI_ERROR_MESSAGE (assumed) |
| Buy back success | BAG_UPDATE, PLAYER_MONEY, MERCHANT_UPDATE (assumed) |
| Repair success | PLAYER_MONEY, UPDATE_INVENTORY_DURABILITY, MERCHANT_UPDATE (assumed) |
| Repair not possible | no event |
| Close | MERCHANT_CLOSED (documented) |

Game facts for GetRepairAllCost: at a merchant that cannot repair, with damaged items, it returned a single 0. At a repair merchant it returned the cost and true [contracts I3].

The names MERCHANT_SHOW, MERCHANT_UPDATE, MERCHANT_FILTER_ITEM_UPDATE and MERCHANT_CLOSED are documented [U3]. UI_ERROR_MESSAGE carries an error type number and a text.

## Limits and timing
- Vendor list: at most 128 rows in 1.12, 150 in ForeverCore [V10, F11].
- Buy-back: 12 items. A new sale into a full list replaces the oldest [V11, F15]. cmangos may replace the oldest even when a slot is free [C12]. The merchant page shows the newest one as a shortcut [U1].
- Buy-back is lost on logout (1.12: not saved) [V12]. Forever: unknown. vmangos stamps each entry with a time about 30 hours ahead; no expiry during a session was found.
- Money limit: 2,147,483,646 copper in 1.12 [V13].
- Server throttle for buy or sell: unknown.

## Races
- Two buyers of limited stock: see above.
- Two buy requests in a row: each is a full, separate check. If money covers one, the second fails with not-enough-money.
- Repeated sell of the same item: the second finds no item (silent or "can't find item").
- Lost reply: the client has no confirm step. The truth arrives as money and bag updates. The addon should read state, not count requests (assumed).
- Walking away: the client closes the window (assumed). A request that arrives when too far fails with check 1.
- Logout or closing the window: completed trades stay. Buy-back list is gone after logout (1.12).

## Not settled
1. Unit of BuyMerchantItem quantity on 1.15 and 1.60. Record: the player buys from an item sold in batches (arrows, thread); note batch size, index, quantity passed, bag count and money before and after.
2. Order of MERCHANT_UPDATE, PLAYER_MONEY, BAG_UPDATE, BAG_UPDATE_DELAYED, CHAT_MSG_LOOT for one buy, one sell, one buy back, one repair. Record the event log with times.
3. Error event for each failure. Record UI_ERROR_MESSAGE type and text when the player tries to buy with too little money, with full bags, a second unique item, and sells an item with no price.
4. Sold-out row: does it stay with 0 or leave the list? Record the merchant list before and after the player buys the last of a limited item, and again after reopening.
5. What a second player sees. Record on two characters: list of B after A buys, events on B, and B's error on buy.
6. Restock timing: record stock and time at each visit.
7. Repair-all with too little money: record durability of each slot, money and cost before and after.
8. Discount: record the listed price at a vendor, the character's standing and PvP rank.
9. Buy-back after relog: record GetNumBuybackItems before logout and after.

## Sources
All sources read 2026-12-25. Line numbers are of that commit.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era, 1.12):
- [V1] src/game/Objects/Player.cpp 18417-18603, 18380-18414
- [V2] src/game/Objects/Player.cpp 2433-2502
- [V4] src/game/Handlers/ItemHandler.cpp 320-489
- [V5] src/game/Handlers/ItemHandler.cpp 491-538
- [V6] src/game/Handlers/NPCHandler.cpp 985-1011
- [V7] src/game/Objects/Player.cpp 4880-4959
- [V8] src/game/Objects/Player.cpp 19549-19590
- [V9] src/game/Objects/Creature.cpp 272, 3427-3504
- [V10] src/game/Handlers/ItemHandler.cpp 582-654; src/game/Objects/CreatureDefines.h 624
- [V11] src/game/Objects/Player.cpp 11450-11556
- [V12] src/game/Objects/Player.cpp 8838, 16734
- [V13] src/game/Objects/Player.h 656

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era, 1.12):
- [C1] src/game/Entities/Player.cpp 17640-17808
- [C2] src/game/Entities/Player.cpp 2497-2536; src/game/Entities/ObjectDefines.h 25
- [C4] src/game/Entities/ItemHandler.cpp 470-585
- [C5] src/game/Entities/ItemHandler.cpp 587-628
- [C6] src/game/Entities/NPCHandler.cpp 985-1020
- [C7] src/game/Entities/Player.cpp 4767-4823
- [C8] src/game/Entities/Player.cpp 18774-18817
- [C9] src/game/Entities/Creature.cpp 2645-2715
- [C10] src/game/Entities/ItemHandler.cpp 694-778
- [C11] src/game/Entities/Item.cpp 1130-1154
- [C12] src/game/Entities/Player.cpp 11115-11163
- [C13] src/game/Entities/Player.cpp 18800-18817; src/game/Entities/NPCHandler.cpp 1002

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), paths under src/server/game:
- [F1] Entities/Player/Player.cpp 25826-26055; Handlers/ItemHandler.cpp 584-617
- [F2] Entities/Player/Player.cpp 2019-2074
- [F3] Handlers/ItemHandler.cpp 436-480
- [F4] Entities/Player/Player.cpp 26057-26131, 27113-27137
- [F5] Handlers/ItemHandler.cpp 541-582
- [F6] Handlers/NPCHandler.cpp 447-479
- [F7] Entities/Player/Player.cpp 5213-5329
- [F8] Entities/Player/ReputationDiscount.h; Player.cpp 2642-2650, 28218-28229
- [F9] Entities/Player/Player.cpp 25577-25645
- [F10] Entities/Creature/Creature.cpp 3531-3599
- [F11] Handlers/ItemHandler.cpp 648-778; Entities/Creature/Creature.h 54
- [F12] Entities/Item/Item.cpp 2249-2296
- [F13] Handlers/ItemHandler.cpp 482-539
- [F14] Entities/Item/Item.cpp 1393-1430
- [F15] Entities/Player/Player.cpp 14537-14588; Player.h 810-811

TrinityCore/TrinityCore 9ad22a3cd49c58a18dedb8a2c0835e4918faafec (modern):
- [T1] src/server/game/Handlers/ItemHandler.cpp 575-670

Blizzard UI (Forever build 1.60.1.71619; Era from build/wus-classic_era):
- [U1] Era Blizzard_UIPanels_Game/Vanilla/MerchantFrame.lua
- [U2] Forever Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua
- [U3] Blizzard_APIDocumentationGenerated/MerchantFrameDocumentation.lua (both)

Wiki: [W1] "API BuyMerchantItem", also "API BuybackItem", "API GetRepairAllCost", "API RepairAllItems".
Game: docs/contracts.md (vendor section and entry I3).
