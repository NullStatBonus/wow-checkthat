# Trade between two players

One player asks another to trade, both put up items and money, both press Trade, and the server swaps everything at once.

## Request

**Lua calls (same names on Era and Forever, checked in Blizzard's UI code)**

| Step | Call |
|---|---|
| Ask | `InitiateTrade(unit)` from the unit menu "Trade" entry. Dropping a cursor item on a player with `DropItemOnUnit(unit)` also opens a trade (assumed). |
| Answer yes / no | `BeginTrade()` / `CancelTrade()` from the StaticPopup `TRADE` |
| Put or take an item | `ClickTradeButton(slot)`, slots 1-6 are traded, slot 7 is the will-not-be-traded slot |
| Money | `C_TradeInfo.SetTradeMoney(copper)`, `C_TradeInfo.AddTradeMoney()`, `C_TradeInfo.PickupTradeMoney(copper)` |
| Accept / take back accept | `AcceptTrade()` (the wiki says it needs a hardware event) / `CancelTradeAccept()` |
| Close | `CloseTrade()` (called by the window's OnHide) |

**What the client does before or around sending**

- The unit menu shows "Trade" only for a player you can cooperate with. It uses interact distance index 2 (trade range). It is disabled when you or the target is dead, or you lack control.
- The `TRADE` popup times out after 60 s. A timed-out popup runs its cancel handler, so it calls `CancelTrade()` (assumed from the shared popup code).
- The money box does not accept more than you have. It restores the old amount and disables the Trade button.
- If the window cannot be shown on `TRADE_SHOW`, the client calls `CloseTrade()`.
- Ignored players and the `blockTrades` setting: the server sources show no ignore check. The client answers an incoming request itself with an "ignored" or "busy" message. Which case sends which is assumed.
- A potential soulbinding enchant shows the `TRADE_POTENTIAL_BIND_ENCHANT` popup. The Trade button stays off while it is open.

## Checks

Sources differ by step, so the list is split by step. "Era" means the vanilla 1.12 emulators. All Era rules here are **1.12 rules, not confirmed for 1.15**.

### Asking to trade

1. The asker already has a trade (including an unanswered request). Result: `ignored-silently`, nothing is sent. Era [V1][C1], also TrinityCore. **ForeverCore differs:** it cancels the old trade and goes on [F1].
2. Asker is dead: `you-dead`. ERR_PLAYER_DEAD (assumed text). Both.
3. Asker is stunned: `you-stunned`. ERR_GENERIC_STUNNED (assumed). Both.
4. Asker is logging out: `you-logging-out`. Both. No certain text.
5. Asker is on a flight path: `too-far`. ERR_TRADE_TOO_FAR (assumed). Both.
6. ForeverCore only: asker is below the trade level: `failed` plus a server notice. The shipped default level is 1, so it never fires by default [F1][F6].
7. Target not found: `no-target`. vmangos also answers this for a target on another map [V1]; cmangos and ForeverCore go on to the later checks and normally end at `too-far` [C1][F1].
8. Target is yourself, or the target already has a trade: `target-busy`. ERR_PLAYER_BUSY_S (assumed). Both. The client also has ERR_TRADE_SELF, but these sources do not use it.
9. Target is dead: `target-dead`. ERR_TRADE_TARGET_DEAD (assumed). Both.
10. Target is on a flight path: `too-far`. Both.
11. Target is stunned: `target-stunned`. ERR_TARGET_STUNNED (assumed). Both.
12. Target is logging out: `target-logging-out`. ERR_TARGET_LOGGING_OUT (assumed). Both.
13. Faction: `wrong-faction`. ERR_PLAYER_WRONG_FACTION (assumed). Era vmangos: either player is charmed, or the factions differ (server option can allow it) [V1]. Era cmangos: the two cannot cooperate, and one is charmed or they are neither grouped nor allowed cross-faction [C1]. Forever: factions differ (or mercenary mode) and cross-faction trade is off [F1].
14. Distance more than 11.11 yards: `too-far`. ERR_TRADE_TOO_FAR (assumed). Both, but they measure differently. vmangos measures center to center in three dimensions [V11]. cmangos and ForeverCore measure flat distance and add both characters' reach, so the real limit is larger [C11][F10].
15. vmangos only: a trial account: `restricted-account` [V1].
16. ForeverCore only: target below the trade level: `failed` [F1].

If all pass, both players now count as trading. The target gets the request. The asker waits. ForeverCore also sends the asker a "proposed" status that names the target [F1]; it says this comes from a capture of the official beta.

The self-found (Hardcore) refusals ERR_PLAYER_IS_SELF_FOUND_CANNOT_TRADE and ERR_TARGET_IS_SELF_FOUND_CANNOT_TRADE exist in both clients. No source implements them.

### Answering

- Yes: both get "window open". No range or state check is made again. vmangos accepts a repeated answer and reopens; cmangos ignores a repeat [V2][C2].
- No answer / busy / ignore: the trade ends for both with `partner-busy` or `partner-ignores-you`. Texts ERR_PLAYER_BUSY_S / ERR_IGNORING_YOU_S (assumed). **ForeverCore maps the two the other way round from TrinityCore and the Era emulators** (its "ignore" message yields busy, its "busy" message yields ignored) [F1][T1]. Also, ForeverCore drops the first "busy" message the asker's own client sends after proposing [F1].

### Placing an item

1. No trade: nothing happens. Both.
2. Trade slot out of range: `trade-cancelled` status to the sender. Both.
3. No item at that bag position, or (slots 1-6 only) the item cannot be traded: `trade-cancelled` status. Both. See "Cannot be traded" below.
4. vmangos only: the item is in the bank: `trade-cancelled` [V3].
5. The item is already in a trade slot: `trade-cancelled`. Both.
6. ForeverCore only, slots 1-6: the item is bound to someone else than the partner: `not-on-loot-list`, names the slot. ERR_TRADE_NOT_ON_TAPLIST (assumed) [F2].

In checks 2-5 the server only sends the status; it does not destroy its trade record. What the client then does is not settled.

**Cannot be traded** (slots 1-6):
- soulbound (ForeverCore: except an item still in a loot trade window);
- an equipped bag, or a bag that is not empty;
- an item the owner cannot unequip right now (for example in combat);
- the item that is being looted, or one that already has generated loot;
- bound by one of its enchants.

Slot 7 takes any item, soulbound too. It never changes owner. It is the target of the partner's enchant, lockpick and similar spells.

### Setting money

- Same amount as now: ForeverCore does nothing [F3]. cmangos only refreshes the owner's own view [C3]. vmangos still clears the partner's accept, tells the partner "back to trade" and restarts the accept delay [V4].
- More than you own: vmangos ignores it silently [V4]. cmangos and ForeverCore refuse at once with `not-enough-money`, ERR_NOT_ENOUGH_MONEY (assumed), and keep the old amount [C3][F3].

### Any change to an offer

Item set or cleared, money changed, or spell chosen:
- both accepts are cleared;
- a spell aimed at the changed side is dropped (an item change clears your own chosen spell; a slot 7 change also clears the partner's);
- the partner gets the new offer;
- in ForeverCore a change of the stack count of an offered item also counts as a change [F4].

### Pressing Trade (accept)

Checks in order. "Me" is the player who presses.

1. No trade: nothing.
2. vmangos only: the offer changed, or you already pressed accept, in the current clock second (nominally 200 ms, but the timer counts whole seconds): `back-to-trade`. This press is not recorded, but an earlier accept stays [V5]. 1.12 emulator anti-scam rule; not seen in the other sources.
3. The client's accept refers to an older version of the partner's offer: `offer-changed`, accept not recorded. vmangos and cmangos both send the presser "back to trade" [V5][C4]; Forever sends "state changed" then "unaccepted" [F5].
4. Distance more than 11.11 yards, measured as in asking check 14: `too-far`. vmangos leaves the accept recorded here; cmangos and ForeverCore clear it.
5. My offered money is more than I own: `not-enough-money`, my accept cleared. Then the same for the partner's money, told to the partner. vmangos shows a server notice; the others send the money error.
6. Money cap. vmangos: fails if money after the swap (own, plus theirs, minus mine) would exceed the cap, for either side: `trade-cancelled` [V5]. ForeverCore: fails if current money plus incoming money would exceed the cap (outgoing not subtracted): `too-much-gold`, ERR_TOO_MUCH_GOLD (assumed), accept cleared [F5]. cmangos has no check and clamps the total to the cap, so the excess is lost [C5].
7. vmangos only: a game master is involved and GM trades are off: `trade-cancelled`.
8. Every offered item is checked again with "Cannot be traded", slot by slot (mine, then theirs): `trade-cancelled`. ForeverCore also checks here that my items are not bound against the partner (`bound-item`, ERR_TRADE_BOUND_ITEM) and that no item sits in the account bank (ERR_CANT_TRADE_ACCOUNT_ITEM) [F5].
9. Partner has not accepted yet: the partner is told "other side accepted". Stop. My accept stays recorded.
10. Spells chosen on slot 7: mine first, then theirs. Each must still be castable and have a target item. If the cast check fails, the caster gets the spell error. If the target item or the casting item is missing, no spell error is sent. In both cases the chosen spell is removed, both are unaccepted, nothing is traded and the window stays [V6][C6][F5].
11. The partner is told "accepted".
12. **My** space: can I store all incoming items? Offered items count as gone, so their slots are free. Stacking, special bags, keyring and carry limits (unique items) are counted. An offered item still counts toward its owner's carry limit, so swapping a unique item for another copy of it fails [V12][C12][F9]. Fail: `no-room` or `too-many-unique`.
13. **Partner's** space, same test.

In refusals at check 6 (vmangos), 7 and 8, ForeverCore's bound-item and account-item refusals among them, only the presser is told, and the presser's accept stays recorded. ForeverCore's `too-much-gold` is the exception: it goes to the player who would be over the cap and clears that player's accept [V5][C5][F5].

Failure texts for 12-13: bag full ERR_TRADE_BAG_FULL (you) / ERR_TRADE_TARGET_BAG_FULL (partner); unique limit ERR_TRADE_MAX_COUNT_EXCEEDED / ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED. The mapping is assumed from the names. vmangos instead sends its own server notices about free slots.

After a failure in 12-13 the sources disagree:
- vmangos: window stays open, both unaccepted [V6].
- cmangos: the trade is closed for both, with the failure reason [C6].
- ForeverCore/TrinityCore: the trade record stays, both unaccepted, both get a "failed" status with the reason [F5]. Whether the Forever client closes the window on it is not known.

## Success

The second accept does all of it in one server step [V7][C7][F7]:

1. Every offered item leaves its owner.
2. Every item is stored in the other player's bags, merging into stacks where it fits.
3. Money moves: each loses their offer and gains the other's.
4. Chosen slot 7 spells are cast on the other player's slot 7 item. That item stays with its owner.
5. The trade record is destroyed and both characters are saved, as one unit in cmangos and ForeverCore [C7][F7], separately in vmangos [V7].
6. Both get "trade complete", the partner of the last accepter first.

All checks run before anything moves, so the trade is all-or-nothing. (If storing still fails afterwards, the emulators try to give the item back to its owner.) cmangos and ForeverCore record the giver on every traded item [C7][F7]; vmangos only on items that already carry a giver [V7].

## Client view

`docs/contracts.md` has one published recording, of an earlier Forever build (see "Recorded" below). Nothing else below is "game".

**Events and their arguments** (documented, Blizzard API documentation and UI code, both clients):

| Event | Meaning |
|---|---|
| `TRADE_REQUEST(name)` | someone asks you; UI shows popup `TRADE` |
| `TRADE_REQUEST_CANCEL` | request withdrawn; UI hides the popup |
| `TRADE_SHOW` | window opens |
| `TRADE_UPDATE` | UI redraws the whole window |
| `TRADE_PLAYER_ITEM_CHANGED(slot)` | your slot (the UI uses it for your side; the wiki text says "target's window", which looks wrong) |
| `TRADE_TARGET_ITEM_CHANGED(slot)` | partner's slot |
| `PLAYER_TRADE_MONEY` | your offered money (UI registers it on your money box) |
| `TRADE_MONEY_CHANGED` | partner's offered money (assumed) |
| `TRADE_ACCEPT_UPDATE(playerAccepted, targetAccepted)` | each 0 or 1 |
| `TRADE_CLOSED` | window closes, success or cancel |
| `TRADE_POTENTIAL_BIND_ENCHANT(bool)`, `TRADE_REPLACE_ENCHANT`, `TRADE_UPDATE_WARNINGS` | enchant and warning prompts |

Forever adds currency and transmog events. ForeverCore does nothing for trade currency.

**Order** (all assumed unless marked):

- Request: target gets `TRADE_REQUEST`. Asker sees ERR_TRADE_REQUEST_S / ERR_INITIATE_TRADE_S style lines (which player sees which is assumed).
- Open: `TRADE_SHOW` on both (the wiki says it fires when the request is accepted or auto-accepted: documented).
- Offer change: the owner gets `TRADE_PLAYER_ITEM_CHANGED` or `PLAYER_TRADE_MONEY`; the partner gets `TRADE_TARGET_ITEM_CHANGED` or `TRADE_MONEY_CHANGED`. If someone had accepted, `TRADE_ACCEPT_UPDATE(0,0)` follows.
- First accept: presser `TRADE_ACCEPT_UPDATE(1,0)`, partner `(0,1)`. The wiki says (1,1) shows only to the player who accepts second (documented).
- Take back: both get `TRADE_ACCEPT_UPDATE` with that side 0. The server only tells the partner.
- Success: accept update, then ERR_TRADE_COMPLETE (info message) and `TRADE_CLOSED`. Forever fires `TRADE_CLOSED` twice in the recording. The order is unknown on Era.
- Cancel: ERR_TRADE_CANCELLED to both and `TRADE_CLOSED`, or `TRADE_REQUEST_CANCEL` if the window never opened.
- Refusals when asking (checks 2-16): an error line only, no trade events.
- No-room failure: the error line, then `TRADE_ACCEPT_UPDATE(0,0)` if the window stays (vmangos, ForeverCore) or `TRADE_CLOSED` (cmangos).
- Cancel button behavior (documented in UI code): if you had accepted, the button only takes the accept back; otherwise it hides the window, which calls `CloseTrade()`.
- The client may show the "offer changed" warning (`C_TradeInfo.ShouldShowTradeOfferWarning`). This is client logic.

## Limits and timing

- 6 traded slots plus 1 will-not-be-traded slot, per side.
- Trade range 11.11 yards, checked when asking and at each accept. vmangos measures center to center in three dimensions; cmangos and ForeverCore measure flat distance and add both characters' reach [V11][C11][F10].
- Range while the window is open: vmangos cancels beyond 5 yards as you move, height included, plus both body sizes [V8][V11]; cmangos and ForeverCore cancel beyond 11.11 yards of flat distance plus both reaches [C8][F8][C11][F10]. ForeverCore says "too far", the others "cancelled".
- Request popup: 60 s. No server expiry in any source.
- Money cap: Era 214748 g 36 s 46 c (2147483646 copper). ForeverCore uses the modern 99999999999 copper; a real Forever cap is unknown.
- Server delay before accept: only vmangos (see accept check 2). Live delay unknown.
- No request throttle in these sources. Live throttle unknown.
- Loot trade window for soulbound drops: exists in ForeverCore and in both clients' UI (`END_BOUND_TRADEABLE`). Whether Era 1.15 allows it is unknown.

**The offline server** (`tests/fake_trade.lua`) picks these where the sources disagree or are silent. A full bag leaves the window open with both accepts back. Unique items are not checked, so `too-many-unique` comes only when a test plans it. A press from too far away, or without the money, is not recorded. The accept delay of vmangos is not modeled. An item that cannot be traded gives ERR_TRADE_CANCELLED and the trade goes on. The client shows its own press at once. All requests of a trade arrive in the order they were sent. On Forever a refused request also ends the asker's old trade. A purchase can spend money that is on offer, and the accept then fails. On Era the same amount of money again counts as a change, as in vmangos. A `/reload` ends the trade like a logout, which no source confirms.

**Recorded** (Forever 1.60.1.70938 to 71037, an earlier build, published by an addon author): `TRADE_CLOSED` fires twice at the end of a trade, and `PLAYER_MONEY` follows 100 to 450 ms later. The one who accepted first never hears `TRADE_ACCEPT_UPDATE(1,1)`. A cancelled trade also tells of the money and of `TRADE_REQUEST_CANCEL`, before the two closes on one side and 107 ms after them on the other. The publisher assumes that the first is the side that cancelled. The recording does not say it. Era has no recording.

## Races

- Two players ask the same person: the first one wins; the second gets `target-busy`.
- Two players ask each other: the first request the server handles wins. The other request is dropped silently (Era) or cancels the first (ForeverCore, check 1).
- A change that crosses the partner's accept: the accept carries the old offer version and is refused (all sources). ForeverCore uses a random version number, the others a counter.
- Repeated accept before the partner accepts: harmless in cmangos and ForeverCore. In vmangos a repeat in the same second answers "back to trade", although the first accept still counts [V5]. After completion there is no trade, so nothing happens.
- Closing the window, or `CancelTrade()`: cancels for both.
- Logout, leaving the world, or a flight path: cancels. The leaving player may get no message; the partner gets "cancelled" [V9][C9].
- Death or stun during an open trade: no server-side cancel found. The client may close the window (unknown).
- Offered item vanishes or becomes untradeable: the accept re-check catches it. vmangos, ForeverCore and TrinityCore silently refuse to split a stack that is offered; cmangos has no such check [V10][C10][F11][T2].
- Lost reply: not handled. The server state is the truth; a relog removes the trade.

## Not settled

Each probe only records what the player does: events with arguments, `UI_ERROR_MESSAGE` / `UI_INFO_MESSAGE` text, system chat lines, and before/after money, bag contents and `GetTradePlayerItemInfo` / `GetTradeTargetItemInfo`. Record on both characters with timestamps, on Era and Forever.

1. Request lines: one player uses the Trade menu, the other says yes. Record all messages and events on both sides.
2. Decline, 60 s timeout, ignore list, `blockTrades` on: one request each. Record the asker's error text.
3. Busy and self: ask a player who is already trading. Record the text.
4. Range while open: open a trade, walk apart slowly. Record the distance band (`CheckInteractDistance` indexes) and message when it closes.
5. Offer change after accept: A accepts, B changes money. Record `TRADE_ACCEPT_UPDATE` and the warning event on both.
6. Fast accept: B changes an item and A presses Trade at once. Record whether the accept holds.
7. Success with items and money: record the exact order of accept update, ERR_TRADE_COMPLETE, `TRADE_CLOSED` (count), `BAG_UPDATE`, `PLAYER_MONEY`.
8. Full bags: A has no free slot, B offers one non-stacking item, both accept. Record the texts and whether the window stays open.
9. Unique item: B offers a unique item A already owns. Record the same.
10. Untradeable item: the player clicks a soulbound item and then a quest item into slot 1. Record the message, and whether the window stays.
11. Cancel by button, by Escape, by the partner, and by logout: record events and messages for each.
12. Death in an open trade (if it happens naturally): record whether it closes.
13. Money cap and trade level cannot be probed safely; leave them as source-only.

## Sources

All read 2026-12-25. Paths are under the named repository.

vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e (Era, 1.12 rules), under src/game:
- [V1] Handlers/TradeHandler.cpp 44-52, 568-672
- [V2] Handlers/TradeHandler.cpp 543-552
- [V3] Handlers/TradeHandler.cpp 692-756; Objects/TradeData.cpp 20-128
- [V4] Handlers/TradeHandler.cpp 673-691; Objects/TradeData.cpp 110-122
- [V5] Handlers/TradeHandler.cpp 239-330; Objects/TradeData.cpp 130-150
- [V6] Handlers/TradeHandler.cpp 347-461; Objects/Player.cpp 9430-9640, 8778-8805
- [V7] Handlers/TradeHandler.cpp 97-195, 460-533
- [V8] Objects/Player.cpp 5960-5968; Objects/ObjectDefines.h 24-27
- [V9] Objects/Player.cpp 2188-2196, 11607-11626, 18008-18014; Handlers/TradeHandler.cpp 553-567
- [V10] Objects/Player.cpp 11015-11030; also Objects/Item.cpp 933-955 (cannot be traded), Objects/Player.cpp 14246-14252 and Objects/Player.h 656 (cap)
- [V11] Objects/Object.h 578, 599-603; Objects/Object.cpp 1653-1661, 1733-1747
- [V12] Objects/Player.cpp 8404-8424, 8781-8806

cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff (Era, 1.12 rules), under src/game:
- [C1] Trade/TradeHandler.cpp 572-678
- [C2] Trade/TradeHandler.cpp 58-70, 539-553
- [C3] Trade/TradeHandler.cpp 679-694; Entities/Player.cpp 422-447
- [C4] Trade/TradeHandler.cpp 242-270
- [C5] Trade/TradeHandler.cpp 271-333; Entities/Player.h 729, 1408
- [C6] Trade/TradeHandler.cpp 333-455
- [C7] Trade/TradeHandler.cpp 456-528
- [C8] Entities/Player.cpp 6180-6181; Entities/ObjectDefines.h 25-30
- [C9] Entities/Player.cpp 11266-11285, 17262-17270; also 695-758 of the handler (items), Entities/Item.cpp 793-815
- [C10] Entities/Player.cpp 10698-10805 (split, no trade check); Entities/ItemHandler.cpp (searched, none)
- [C11] Entities/Object.h 1005-1008; Entities/Object.cpp 1364-1371
- [C12] Entities/Player.cpp 8300-8321, 8685-8710

Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6 (Forever), under src/server/game. Checks, order and item rules are mostly unchanged TrinityCore. ForeverCore's own parts seen here: the swapped busy/ignore replies, the "proposed" copy to the asker, and cancelling a stale trade on a new request.
- [F1] Handlers/TradeHandler.cpp 45-61, 615-741
- [F2] Handlers/TradeHandler.cpp 753-800
- [F3] Entities/Player/TradeData.cpp 100-125
- [F4] Entities/Player/TradeData.cpp 55-100; Entities/Item/Item.cpp 1352-1400
- [F5] Handlers/TradeHandler.cpp 249-500; Entities/Player/Player.cpp 11924-12010
- [F6] World/World.cpp 793; src/server/worldserver/worldserver.conf.dist 3911-3915
- [F7] Handlers/TradeHandler.cpp 501-576
- [F8] Entities/Player/Player.cpp 14816-14841; Entities/Player/Player.h 1071
- [F9] Entities/Player/Player.cpp 10733-10757, 11282-11310
- [F10] Entities/Object/Object.cpp 410-430, 501-504
- [F11] Entities/Player/Player.cpp 14053-14059

TrinityCore master 9ad22a3cd49c58a18dedb8a2c0835e4918faafec (modern):
- [T1] src/server/game/Handlers/TradeHandler.cpp, compared line by line with ForeverCore; Miscellaneous/SharedDefines.h 7101-7128
- [T2] src/server/game/Entities/Player/Player.cpp 12534-12540

Client and wiki:
- Blizzard UI code (both clients): Blizzard_UIPanels_Game TradeFrame.lua/.xml, Blizzard_StaticPopup_Game GameDialogDefs.lua, Blizzard_StaticPopup/StaticPopup.lua, Blizzard_UnitPopupShared, Blizzard_APIDocumentationGenerated (TradeInfo, PlayerScript), Blizzard_UIParent/Vanilla, Blizzard_Game.
- tools/clients/era.json and forever.json: the ERR_ names exist on those clients.
- warcraft.wiki.gg: "Trade", "API:InitiateTrade", "API:AcceptTrade", "Event:TRADE_ACCEPT_UPDATE", "Event:TRADE_SHOW", "Event:TRADE_REQUEST", "Event:TRADE_CLOSED", "Event:TRADE_PLAYER_ITEM_CHANGED".
