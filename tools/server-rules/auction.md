# Auction house

The player talks to an auctioneer, searches, posts items, bids or buys, and cancels own auctions. Results and money move by mail.

---

# Part 1: Era (1.15)

## Request
| Action | Call | Arguments |
|---|---|---|
| Search | `QueryAuctionItems` | name, min level, max level, page, usable only, rarity, get-all, exact match, category filters |
| Own / bid lists | `GetOwnerAuctionItems`, `GetBidderAuctionItems` | page (assumed) |
| Post | `PostAuction` | start price, buyout (0 = none), duration (1, 2, 3 = 2, 8, 24 hours), stack size, number of stacks, confirmed |
| Bid or buyout | `PlaceAuctionBid` | list name, row index, price (price = buyout means buy) |
| Cancel | `CancelAuction` | owner row index |
Protected calls need a real click (assumed for post, bid, cancel).

Client checks before sending (Blizzard_AuctionUI) [U1]:
- The search button waits for `CanSendAuctionQuery("list")`.
- Post is disabled when: no item; buyout set and below start price; start price below 1 copper; start or buyout above 2,000,000,000 copper; stack size 0 or above the stack maximum; stack count 0; size × count above what you own.
- The server may ask for confirmation: `AUCTION_HOUSE_POST_WARNING`.
- The client shows the deposit with `GetAuctionDeposit`.

## Checks
A request while you cannot reach the auctioneer (too far, not an auctioneer) does nothing for lists and cancel. vmangos answers a post with a general auction error [V2] and a bid with "item not found" [V4]; cmangos drops both silently [C1][C2]. Reach test: [V1].

### Post
1. Start price 0 or duration 0: silent drop. [V2]
2. `price-too-high`. vmangos: above 2,000,000,000, "not enough money" [V2]. cmangos: above 2,147,483,646, "auction error", checked after auctioneer and duration [C1]. **Disagreement.**
3. `bid-above-buyout`: buyout set and below start price. vmangos only, with the "higher bid" error [V2]; cmangos has no such check [C1].
4. `restricted-account`: trial or restricted account. ERR_RESTRICTED_ACCOUNT. vmangos only. [V2]
5. `no-auctioneer`: vmangos answers [V2]; cmangos silently drops the post [C1].
6. `too-many-auctions`: account limit, if the server sets one (default none). vmangos only. [V2]
7. `bad-duration`: not 2, 8 or 24 hours. vmangos answers [V2]; cmangos silently drops the post [C1].
8. `item-not-found`: the item is not yours, is already listed, is in the bank (vmangos only), is soulbound or otherwise not tradeable, is conjured, or has a timed life. Item error text. [V3][C1]
9. `no-money`: cannot pay the deposit. ERR_NOT_ENOUGH_MONEY. [V3]

### Bid or buyout
1. Restricted account. vmangos only. [V4]
2. Auction id or price 0, or no auctioneer. vmangos: `item-not-found` [V4]; cmangos: silent [C2].
3. Auction gone: `item-not-found` (ERR_ITEM_NOT_FOUND). cmangos answers `bid-own` here. **Disagreement.** [V4][C2]
4. `bid-own`: your auction, or another character of your account (ERR_AUCTION_BID_OWN). [V4][C2]
5. Price below start price: `bid-too-low`; vmangos answers with the increment error, cmangos checks it last and stays silent. [V4][C2]
6. `higher-bid`: price not above the current bid (ERR_AUCTION_HIGHER_BID). [V5]
7. `bid-increment`: below current bid + increment, unless it reaches the buyout (ERR_AUCTION_BID_INCREMENT). [V5]
8. Not enough money for the whole price: silent drop (the client is expected to block it). [V5][C2]
The increment is 5% of the current bid, rounded down to a "neat" number (two leading digits; under 100 copper to a step of 5), at least 1 copper. [V6][C3]

### Cancel
1. No auctioneer: silent. [V7]
2. Not found or not yours: auction error. [V7][C4]
3. Item missing: item error. [V7]
4. With a bid, you must pay the house cut on that bid. Cannot pay: silent. [V7][C4]

## Success
- **Post:** deposit taken, item leaves the bags, auction created. All at once. Live 1.15 posts several stacks in one action, one after another (`AUCTION_MULTISELL_*`); the 1.12 emulators post one item stack per request. [V3][U1]
- **Bid:** you pay the price (if you already lead, only the difference). The previous bidder gets their money back by mail and an "outbid" notice. The seller gets a bid notice. [V5]
- **Buyout** (price ≥ buyout): you pay the buyout (or the difference), not more. The item is mailed to you; the seller gets mail with final bid + deposit − cut. The auction is removed. If someone else was leading, they get their money back by mail and an "outbid" notice. [V5][V8][C5]
- **Cancel:** the item comes back by mail; a bidder gets the bid back by mail; you pay the cut if there was a bid; the deposit is lost. [V7]
- **Expiry without bid:** item mailed back; deposit lost. **With bid:** same as a sale. [V9]

**Deposit:** vendor sell price × count × (duration ÷ 2 hours) × the house's deposit percent, rounded down. A server minimum may apply. [V10]
**Cut:** house percent of the final bid. [V11]
Percent values come from game data, not from the server code: faction houses 5% deposit and 5% cut; neutral goblin houses 25% and 15% (documented by ForeverCore for deposit; cut is assumed). [F1]

## Client view
Event names are from Blizzard's UI [U1]. Order is **assumed**.
| Case | Events |
|---|---|
| Open / close | `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED` |
| Search answer | `AUCTION_ITEM_LIST_UPDATE` (maybe again as item data arrives) |
| Own / bid list | `AUCTION_OWNED_LIST_UPDATE` / `AUCTION_BIDDER_LIST_UPDATE` |
| Item put in sell slot | `NEW_AUCTION_UPDATE` |
| Post ok | chat "Auction created", `PLAYER_MONEY`, bag updates, `NEW_AUCTION_UPDATE`, owned list update |
| Multi-stack | `AUCTION_MULTISELL_START(total)`, `..._UPDATE(done,total)`, or `..._FAILURE` |
| Bid ok | chat "Bid accepted", `PLAYER_MONEY`, list updates |
| Cancel ok | chat "Auction cancelled", list updates |
| Outbid / won / sold / expired | chat notice; mail |
| Refusal | `UI_ERROR_MESSAGE` with the error text; post errors may use `AUCTION_HOUSE_POST_ERROR` |
Silent drops give no event.

**Game recordings** (contracts.md): `GetAuctionItemInfo("list", i)` returned 18 values on Era; bidder and seller names were nil on list rows; `GetNumAuctionItems("list")` returned page count and total (for example 50 and 155).

## Limits and timing
- 50 rows per page. [V12][U1]
- One list query at a time: vmangos ignores a new one while one is pending. [V13]
- Client query throttle: about 0.3 s; get-all about 15 minutes. Assumed.
- Durations 2, 8, 24 hours. [V14] Expiry is processed about once a minute. [V15]
- Time left is shown as bands 1 to 4 (short to very long). Band edges: unknown.
- Seller money: the live game delays it about 1 hour (assumed). vmangos and cmangos deliver auction mail at once. Item mail to the buyer: at once. [V8]
- vmangos hides a new auction from other network addresses for 5 minutes. This is a server anti-bot rule, not a game rule. [V16]

**The offline server** (`tests/fake_auction.lua`) follows vmangos where the two disagree, with these choices: a silent refusal when the money is short, a post of the wrong length and a price over the limit only when a test asks for them, and the client itself refuses a price below the start price of a post. A row that brings its own `minIncrement` keeps it for the next bid. Bidder and seller names follow the test's rows.

## Races
- Two buyers: the first request wins; the second gets "item not found" (cmangos: `bid-own`) or "higher bid".
- Bid on a list that is out of date: same answers. Refresh the list.
- Cancel while someone bids: whichever arrives first. After a bid, cancel costs the cut.
- Lost reply: money and item are already moved. A later list query and mail show the truth.
- Closing the window or logging out does not undo anything. Offline sellers and bidders get mail.

---

# Part 2: Forever (1.60)

The client uses the modern `C_AuctionHouse`. Rules are from ForeverCore (mixed sources; medium to low confidence). TrinityCore is retail.

## Request
| Action | Call | Arguments |
|---|---|---|
| Browse | `SendBrowseQuery` | text, sorts, level range, filters |
| One item's auctions | `SendSearchQuery` | item key, sorts, separate own items |
| Own / bids | `QueryOwnedAuctions`, `QueryBids` | sorts |
| Post a single item | `PostItem` | item location, duration (1-3), quantity, bid, buyout |
| Post stackable goods | `PostCommodity` | item location, duration, quantity, unit price |
| Bid / buy an item | `PlaceBid` | auction id, amount |
| Buy goods | `StartCommoditiesPurchase` (item, quantity), then `ConfirmCommoditiesPurchase` (item, quantity, unit price), or cancel | |
| Cancel | `CancelAuction` | auction id |
| Full scan | `ReplicateItems` | none |
`PostItem`, `PlaceBid` and `CancelAuction` are marked restricted in Blizzard's documentation (need a player action). [U2]

## Checks
Every request first:
1. `busy`: more than 100 auction requests in one minute. "Auction house busy"; nothing happens. [F2]
2. Auctioneer not reachable: silent. For posts this comes after the item count and price checks (single item checks 1-3, goods check 1). The full scan is not counted in the 100 requests. [F3][F4][F14]

### Post a single item
1. Exactly one item of count 1, else `item-not-found`. [F3]
2. No bid and no buyout: `no-money` error. [F3]
3. Price above the money cap: "too much gold". [F3]
4. Duration not 2, 8 or 24 hours: `busy`. TrinityCore: 12, 24, 48 hours. [F3][T1]
5. Item not found; stackable items are refused here. [F3]
6. Already listed, not tradeable, non-empty bag, conjured, timed, or count not 1: auction error. [F3]
7. Deposit not affordable: `no-money`. [F3]

### Post goods
1. Unit price 0 or above the cap: auction error. 2. Duration as above. 3. Every listed stack exists and is a stackable item of the same kind, else `item-not-found`. 4. Item state as above; enough count in each stack. 5. Total count above 0. 6. Deposit. All or nothing. [F4]

### Bid on an item
1. Auction gone: `item-not-found`. [F5]
2. Your own or your account's: `bid-own`. [F5]
3. Buyout-only auction with another amount: `bid-increment`. [F5]
4. Below current bid + 5% of it (5% of the whole silver, rounded down to whole silver, so zero under 20 silver): `higher-bid`. The start price counts as the current bid, so even the first bid must be start + 5%, and a buyout below that amount is refused too. Only the exact buyout price buys; a higher amount is a plain bid. [F3][F5][F6]
5. Cannot pay (only the difference if you already lead): `no-money`. The previous bidder's outbid notice is already sent at this point. [F5][F15]

### Buy goods
1. Quote: no quote if the item has no auctions, too few units excluding your own, or you cannot pay. [F7]
2. Confirm: `purchase-failed` if no quote is stored, too few units are left, the total is above the quoted total, or you cannot pay. The quantity is not compared with the quote. [F7][F14]
Cheapest units are bought first; at equal unit price the newest listing goes first. [F7][F13]

### Cancel
1. Not yours or gone: auction error. 2. With a bid: fee 5% of the bid; cannot pay: `no-money`. [F8]

## Success
- Money, item and auction change in one transaction, then the reply is sent. [F3][F5]
- **Deposit:** single item: max(1 copper, percent × vendor price, rounded down) × (duration ÷ 2 hours). Goods: max(1 copper, percent × vendor price × quantity, rounded down) × (duration ÷ 2 hours). 5% faction, 25% neutral. TrinityCore: 15%, minimum 1 silver, retail durations. **Disagreement** by design. [F1][T2]
- Full buyout removes the auction; buyer gets the item by mail, seller gets money by mail after a delay (1 hour by default). An online seller gets a sold notice at once. No invoice mail is sent. [F9]
- Outbid money returns by mail. Expiry is as in Era. [F10]

## Client view
Event names are documented [U2]. Order **assumed**.
| Case | Events |
|---|---|
| Open | `AUCTION_HOUSE_SHOW` |
| Each request | `AUCTION_HOUSE_THROTTLED_MESSAGE_SENT` (or `..._QUEUED` then sent; `..._DROPPED`), then `..._RESPONSE_RECEIVED`, `..._SYSTEM_READY` |
| Browse | `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` / `..._ADDED`; failure `..._BROWSE_FAILURE` |
| Item search | `ITEM_SEARCH_RESULTS_UPDATED(itemKey)` |
| Goods search | `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)` |
| Own / bids | `OWNED_AUCTIONS_UPDATED` / `BIDS_UPDATED` |
| Post ok | `AUCTION_HOUSE_AUCTION_CREATED(id)`; goods over several stacks may show multisell events |
| Post refused / needs confirm | `AUCTION_HOUSE_POST_ERROR` / `..._POST_WARNING` |
| Bid or buy ok | `AUCTION_HOUSE_PURCHASE_COMPLETED(id)` or `BID_ADDED` |
| Goods quote | `COMMODITY_PRICE_UPDATED` or `COMMODITY_PRICE_UNAVAILABLE`; then `COMMODITY_PURCHASE_SUCCEEDED` / `..._FAILED` |
| Cancel ok | `AUCTION_CANCELED(id)` |
| Refusal | `AUCTION_HOUSE_SHOW_ERROR(code)` |

## Limits and timing
- 100 requests per minute per character. [F2]
- Each reply tells the client to wait 0.3 s; 3 s if the request came from addon-tainted code. [F11]
- The reply to the 100th request in a minute gives the rest of the minute as the wait instead. [F2]
- The goods quote is announced as 30 s, but the server removes it only at its next once-a-minute update, so a late confirm can still work. [F7][F10]
- Full scan: once per 15 minutes by default. [F12]
- Auctions closing within 1 minute are processed. [F10]

**The offline server** takes the row's `minBid` as the lowest next bid, so a first bid at the start price is allowed. ForeverCore asks for 5% more there, and Blizzard's window offers the `minBid` that the server sent. After a bid the next one is the bid + 5% of its whole silver, at least 1 copper. The wait after a reply is always 0.3 s: the 3 s for addon code and the longer wait after the 100th request are not modeled. For searches and lists, the order comes from a published recording of build 1.60.1.70862: `AUCTION_HOUSE_NEW_RESULTS_RECEIVED` (searches only), `..._RESPONSE_RECEIVED`, the list event, then `..._SYSTEM_READY` 0.09 to 0.44 s after the response. When a message waits, it is sent instead and no `..._SYSTEM_READY` comes. For a post, a bid, a cancel and a purchase the place of `..._RESPONSE_RECEIVED` is assumed.

## Races
- The quote protects the buyer from a price rise. A price drop costs less than quoted: you pay the current total. [F7]
- Two buyers of one item: second gets `item-not-found`.
- Lost reply or closed window: the transaction stays; results arrive by mail.

## Not settled
The probe records events, arguments, `GetTime()`, `GetMoney()`, bag counts and list contents before and after the player's own actions.
1. Era: event order for post (one stack and several), bid, buyout, cancel; chat and error texts.
2. Era: deposit shown and money taken for a known item at each duration; faction and neutral house.
3. Era: after a sale, when the seller's mail and money arrive.
4. Era: increment shown for several current bids (compare with the next bid price).
5. Forever: throttle event order for one search, post, bid and buy; the value of each error code the player meets.
6. Forever: deposit, cancel fee and cut for a known item; delay before seller money.
7. Forever: whether goods buying always takes the cheapest units.

## Sources
Read 2026-12-25. vmangos/core c7a3a69 (Era), cmangos/mangos-classic 461f863 (Era), Karrz1/ForeverCore 54d0dfb (Forever), TrinityCore 9ad22a3 (modern).
vmangos paths under src/game; [V1]-[V7], [V13] in Handlers/AuctionHouseHandler.cpp: V1 197-227; V2 230-297; V3 299-408; V4 412-480; V5 482-577; V7 581-643; V13 711-790.
- [V6] AuctionHouse/AuctionHouseMgr.cpp 840-858. [V8] 113-236. [V9] 623-677. [V10] 98-110. [V11] 834-838. [V12] 679-805. [V14] AuctionHouseMgr.h 39. [V15] World.cpp about 1785. [V16] AuctionHouseMgr.cpp 635-636, 875-881.
- [C1] mangos-classic src/game/AuctionHouse/AuctionHouseHandler.cpp 224-325. [C2] same file 328-401. [C3] src/game/AuctionHouse/AuctionHouseMgr.cpp 799-815. [C4] AuctionHouseHandler.cpp 404-450. [C5] AuctionHouseMgr.cpp 851-880.
- [F1] ForeverCore src/server/game/AuctionHouse/AuctionHouseMgr.cpp 460-475. [F2] 799-819. [F6] 234-237. [F7] 1554-1668, 1798. [F9] 1783-1795, 1866-1975, 2036-2050 (invoice mail, no caller found), World.cpp 863. [F10] 1132-1192, World.cpp 2194, 2458-2461. [F13] 287-313, 1041-1043. [F15] 1846-1863. [F12] 1487-1546, World.cpp 784.
- [F3] Handlers/AuctionHouseHandler.cpp 816-955. [F4] 610-813. [F5] 356-488. [F8] 490-553. [F14] 123-194, 556-608. [F11] AuctionHouseMgr.cpp 815-818, World.cpp 785-786.
- [T1] TrinityCore src/server/game/AuctionHouse/AuctionHouseMgr.h 53. [T2] AuctionHouseMgr.cpp 444-454.
- [U1] wow-checkthat build/wus-classic_era, Blizzard_AuctionUI (read only). [U2] build/wus-forever, AuctionHouse API documentation.
- Recordings: docs/contracts.md, auction rows.
