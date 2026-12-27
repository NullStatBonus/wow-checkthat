# Mail

The player sends a letter at a mailbox, with money, items or a cash-on-delivery (C.O.D.) price. Later the player lists the inbox, takes money or items, returns or deletes letters.

The vanilla emulators model the 1.12 client, which attaches 1 item to a letter. The Era 1.15 and Forever clients attach up to 12 [G1]. Rules about several items therefore come only from ForeverCore and TrinityCore.

## Request

Era and Forever use the same calls unless noted.

| Action | Call | Notes |
|---|---|---|
| Open | click a mailbox | `MAIL_SHOW`. The client then calls `CheckInbox()`. Forever also registers the mailbox as a player interaction [B2]. |
| List | `CheckInbox()` | No arguments. Only works with the mailbox open [W1]. |
| Attach, money | `SetSendMailMoney(copper)`, `SetSendMailCOD(copper)`, item drops on the slots | Money and C.O.D. are one box with a switch. The client sets the unused one to 0 [B1]. |
| Send | Era: `SendMail(name, subject, body)`. Forever: the stock frame adds a reply mail ID as a fourth argument [B2]. | |
| Take | `TakeInboxMoney(index)`, `TakeInboxItem(index, attachment)` | Attachment 1 to 16 [W2]. |
| Return, delete | `ReturnInboxItem(index)`, `DeleteInboxItem(index)` | |
| Keep the text | `TakeInboxTextItem(index)` | Makes a letter item in the bags. |

Client checks before it sends (stock frame, Era [B1]):
- The Send button stays off without a recipient and a subject, and with a C.O.D. above 10,000 gold.
- Money sent with a letter goes through a secure confirmation first [B1].
- Opening a C.O.D. attachment asks for confirmation. Without enough money it shows an alert and sends nothing.
- The stock frame offers Delete or Return for a letter according to `InboxItemCanDelete`. Delete on a letter with items or money asks first. The server does not ask [W3].
- On close, the stock frame deletes a letter that has no money, no items and whose text was already taken.
- Repeated `SendMail` calls are ignored until a result event arrives [W4].

## Checks

### Send

Order below follows vmangos [V1]. cmangos and ForeverCore differ; see the notes.

1. The player cannot reach the mailbox. Result `no-mailbox`. vmangos answers with the internal mail error (ERR_MAIL_DATABASE_ERROR, "Internal mail database error."). cmangos and ForeverCore answer nothing. Both. [V1][C1][F1]
2. More than 12 attachments. Result `too-many-attachments`, ERR_MAIL_TOO_MANY_ATTACHMENTS. ForeverCore checks this first. Both (Era assumed). [F1]
3. Subject longer than 64 bytes or body longer than 500 bytes. Result `text-too-long`, silent drop. 1.12 rule, not confirmed for 1.15. [V1]
4. C.O.D. above 10,000 gold. Result `cod-too-high`, silent drop. Era (the client blocks it first). [V1][B1]
5. Empty recipient. Result `no-recipient`, silent. Both. [V1][C1][F1]
6. ForeverCore only: the sender is below a configured level (default 1). Result `sender-level`, a system text. [F1]
7. No character has that name. Result `recipient-not-found`, ERR_MAIL_TARGET_NOT_FOUND. Both. [V1][C1][F1]
   - The name is normalised first (capital first letter).
   - Forever: ForeverCore also accepts "Name Surname" and "Name-Realm" with its own realm suffix. A given surname must match, unless the character has none. Its own design for Forever surnames; low confidence. [F1]
8. The recipient is the sender. Result `to-self`, ERR_MAIL_TO_SELF. Both. [V1][C1][F1]
9. Money and C.O.D. both set. cmangos answers the internal mail error here. Other sources do not check it; the stock client cannot send both. [C1]
10. Money plus postage is more than the player has. Result `not-enough-money`, ERR_NOT_ENOUGH_MONEY. Both. [V1][C1][F1]
    - Postage is 30 copper. ForeverCore charges 30 copper for each attached item, and 30 with no item. For Era with 12 slots, assume the same. [F1] assumed for Era.
11. The recipient already holds more than 100 letters. Result `recipient-full`, probably ERR_MAIL_REACHED_CAP (assumed mapping; that string speaks of a recipient cap). Exactly 100 still accepts one more. Both. [V1][C1][F1]
12. The recipient is of the other faction. Result `wrong-faction`, ERR_PLAYER_WRONG_FACTION. Both. ForeverCore lets it pass when every attachment is account-bound. [V1][C1][F1]
13. ForeverCore only: the recipient is below the mail level. Result `recipient-level`, system text. [F1]
14. A trade window is open. Result `trading`, internal mail error. 1.12 rule (vmangos only). [V1]
15. For each attachment, in this order:
    1. The item is not in the player's bags (or, in vmangos, sits in the bank). Result `bad-attachment`, ERR_MAIL_INVALID_ATTACHMENT (vmangos: internal mail error). [V1][C1][F1]
    2. A bag that is not empty. Result `full-bag`. ForeverCore sends the general "You can only do that with empty bags." inventory error, not ERR_MAIL_BAG. vmangos: internal mail error. cmangos: invalid attachment. Which string the live server sends is unknown. [V1][C1][F1]
    3. The item cannot be traded (soulbound, quest-bound). Result `bound-item`, ERR_MAIL_BOUND_ITEM (cmangos: invalid attachment; vmangos: internal mail error). Both. [V1][C1][F1]
    4. ForeverCore and TrinityCore only: an account-bound, soulbound item sent to a character on another account. Result `other-account`, its own "not the same account" inventory error. A Battle.net-bound item passes when both accounts share the Battle.net account. [F1][T1]
    5. Conjured, or has a limited duration. Result `temporary-item`. ForeverCore and TrinityCore answer ERR_MAIL_BOUND_ITEM; vmangos the internal mail error; cmangos invalid attachment. The client has its own strings ERR_MAIL_CONJURED_ITEM and ERR_MAIL_LIMITED_DURATION_ITEM; which one the live server sends is unknown. [V1][C1][F1][T1][G1]
    6. A wrapped item with a C.O.D. price. Result `wrapped-cod`, ERR_MAIL_WRAPPED_COD. [C1][F1]
    7. The same item twice. Result `bad-attachment`. ForeverCore. [F1]
16. vmangos has an anti-spam limit on how many different accounts one account mails in a period. Over it, the server answers success but sends nothing and takes nothing. The limit does not apply to an account already mailed since the server started. The built-in defaults are 2 accounts and a period of 0 seconds, so the default limit barely acts. Live behaviour unknown. Do not model by default. [V1][V4]
17. C.O.D. without any item: vmangos and ForeverCore set the C.O.D. to 0 and send the letter. cmangos keeps the price on the letter. [V1][C1][F1]

### List

1. No reachable mailbox: no answer. [V1][C1][F1]
2. The list leaves out deleted letters and letters not yet delivered. vmangos also leaves out expired ones. [V1][C1][F1]
3. The list is capped: cmangos 50 (1.12 client limit), vmangos 254, TrinityCore/ForeverCore 100 plus a total count. The wiki says the client shows the first 100 [W5]. For Era and Forever use 100 shown and a separate total (assumed for Era).

### Take money

1. No reachable mailbox: no answer.
2. The letter is missing, deleted or not yet delivered. Result `no-such-mail`, internal mail error. [V1][C1][F1]
3. ForeverCore only: the client sends an amount above 0 that differs from the amount in the letter. Same result. [F1]
4. The new total would pass the money limit. Result `money-cap`. ForeverCore and TrinityCore: ERR_TOO_MUCH_GOLD. vmangos: internal mail error. cmangos does not check. [V1][C1][F1]

Note: the server does not look at the C.O.D. price when the player takes money. The stock client never makes a letter with both. [V1][C1][F1]

### Take item

1. No reachable mailbox: no answer.
2. The letter is missing, deleted or not delivered: `no-such-mail`. [V1][C1][F1]
3. The letter has no item, or not the asked one: `no-such-mail`. [V1][F1]
4. The player has less money than the C.O.D. price: `not-enough-money`, ERR_NOT_ENOUGH_MONEY. [V1][C1][F1]
5. The item does not fit in the bags: `bags-full`, the usual inventory error (ERR_INV_FULL, or ERR_ITEM_MAX_COUNT for a unique item). Nothing changes. [V1][C1][F1]

### Delete

1. No reachable mailbox: no answer (vmangos, cmangos). ForeverCore does not check the mailbox; TrinityCore does. [V1][C1][F1][T1]
2. The letter has a C.O.D. price: `cod-mail`, internal mail error. All sources. [V1][C1][F1]
3. Otherwise the letter goes, even with items or money in it. Those are lost. No server check [W3]. If the letter is not there, the server still answers success. [V1][C1][F1][T1]

### Return

1. No reachable mailbox: no answer.
2. Missing, deleted or not delivered: `no-such-mail`. ForeverCore also checks that the sender the client names matches. [V1][C1][F1]
3. A letter from a player goes back with its items and money. A letter not from a player is simply destroyed. The server does not check whether the letter was already returned; the client decides which button it shows.

### Keep the text

1. No reachable mailbox: no answer.
2. No text, deleted, not delivered, already taken, or (vmangos) a game master letter: internal mail error. cmangos does not check "already taken". [V1][C1][F1]
3. No bag space: the inventory error.

## Success

### Send

All in one step:
1. Money falls by postage plus the money sent. C.O.D. does not cost the sender money.
2. Attached items leave the bags and belong to the recipient.
3. The letter is created. It expires 30 days after delivery, or 3 days with a C.O.D. price. ForeverCore gives game master letters 90 days. [V2][F2]
4. Delivery delay:
   - vmangos: 1 hour with items or money, at once without. [V1][V3]
   - cmangos: 1 hour for every letter from a player. [C1]
   - ForeverCore: 1 hour with items or money, at once without. [F1]
   - TrinityCore: 1 hour only with items, and only to another account. Money alone arrives at once. Mail between guild members arrives at once. [T1]
   - The wiki (modern clients): at once for text only, same account and guild mail; 1 hour for items or money to another account. [W5]
   Era and Forever live most likely follow the wiki rule (assumed).

### Take money

Money rises by the letter's amount. The letter's money becomes 0. The letter stays.

### Take item

All in one step:
1. With a C.O.D. price: the price leaves the taker. A new letter carries that money to the original sender, delivered at once, marked as a C.O.D. payment. It has the same subject. It is not sent back at expiry. vmangos, cmangos and ForeverCore do not refuse a return request for it. Whether the client offers Return is a client matter. The letter's C.O.D. becomes 0.
2. The item moves to the bags.
3. The letter stays, with one item fewer.

### Delete

The letter disappears.

### Return

The letter disappears from the inbox. A new letter goes to the sender with the same subject, text, items and money, marked as returned, with no C.O.D. Delivery waits 1 hour only when it has items and the accounts differ (vmangos, cmangos by its delay setting, ForeverCore). It expires 30 days later. [V2][C3][F2]

### Read

Opening a letter (`GetInboxText`) marks it read [W6]. vmangos also cuts its remaining life to at most 3 days. That is a 1.12 rule [V1]; the wiki says it ended in patch 2.1.3 [W5]. Do not apply it to 1.15 or 1.60 (assumed).

## Client view

| Step | Events | Source |
|---|---|---|
| Open mailbox | `MAIL_SHOW` | documented [B1] |
| Inbox arrives | `MAIL_INBOX_UPDATE` | documented [W1][B1] |
| Send succeeds | Forever (game): `MAIL_SEND_SUCCESS`, `MAIL_SUCCESS`, then `PLAYER_MONEY` and the bag updates in the same frame or 189 ms later. Before `MAIL_SEND_SUCCESS`, each attached slot tells `ITEM_LOCK_CHANGED` and `ITEM_UNLOCKED`. Until then the item is in the bag, locked (inferred from the unlock). Era: order assumed | game on Forever (`tests/fake_orders.lua`) |
| Send fails | `UI_ERROR_MESSAGE` with the string, then `MAIL_FAILED` | `MAIL_FAILED` documented [W4]; order assumed |
| Take succeeds | Forever (game): `MAIL_INBOX_UPDATE`, `MAIL_SUCCESS(itemID?)`, item message, then the bag updates 2 to 157 ms later. A delete also has `CLOSE_INBOX_ITEM(index)` when the open letter goes away. Era: order assumed | game on Forever (`tests/fake_orders.lua`); names and payloads documented [B3] |
| Take item fails | `MAIL_FAILED(itemID?)` and the error text | documented: the stock Open All skips that item ID on `MAIL_FAILED` [B1] |
| Money or items change | `PLAYER_MONEY`, `BAG_UPDATE`, `BAG_UPDATE_DELAYED` | assumed |
| New mail arrives | `UPDATE_PENDING_MAIL` | name documented [B3]; timing assumed |
| Close or walk away | `MAIL_CLOSED` | documented name; our probe list has it, no recorded order |

Server order: on a send, vmangos, cmangos and ForeverCore answer success before the money and items change. On a money take, vmangos and cmangos answer first and ForeverCore changes the money first. On an item take, all three answer last. [V1][C1][F1]

The stock frame reacts to these: `MAIL_SEND_SUCCESS` clears the form. `MAIL_FAILED` and `MAIL_SUCCESS` turn the Send button on again.

The client may also ask about a refundable item when it is attached: `MAIL_LOCK_SEND_ITEMS(slot, link)`, later `MAIL_UNLOCK_SEND_ITEMS` [B1].

docs/contracts.md records no mail measurement.

## Limits and timing

- Attachments: 12 to send, 16 slots to receive [G1].
- Subject 64, body 500 (server, 1.12). The wiki also says 500 for the body [W5].
- C.O.D. up to 10,000 gold [B1].
- Recipient cap: refused above 100 letters.
- Expiry: 30 days; 3 days for C.O.D.
- On expiry: a letter without items and text is deleted. A letter with items from a player that was not already returned and is not a C.O.D. payment goes back to the sender for 30 days, without C.O.D. Other letters are deleted. In all three vanilla and ForeverCore sources a letter that holds only money is deleted and the money is lost. This disagrees with the wiki, which says player mail is returned [W5]. Unknown for live. [V3][C2][F3]
- Expired letters are not processed while the recipient is online; a later pass handles them. Until then cmangos and ForeverCore still list them, and vmangos hides them. [V3][C2][F3]
- ForeverCore also deletes, and does not return, an expired item letter that a game master sent. [F1][F3]
- The server works through expired letters on a timer and at start-up, so expiry is not instant.
- The wiki says the inbox refreshes only once in 15 seconds (a modern-client note) [W5]. Unknown for Era and Forever.
- A daily limit on gold sent is mentioned by the wiki without a source [W5]. Unknown.

## Races

- Two takes of the same item in quick succession: the server handles them in order; the second finds no item and fails. The client also drops a second take while one is pending [W2].
- The sender or recipient is offline: the letter waits. A C.O.D. payment to a deleted character: the taker still pays and the money is lost (the source sends the payment letter only when the sender still exists).
- A return to a deleted sender destroys the items.
- Closing the window does not stop a request. A logout right after a send to an offline recipient can drop the send, which then costs nothing (vmangos, ForeverCore). Sends, takes and returns are saved at once. Deletes are saved at once only in ForeverCore; vmangos, cmangos and TrinityCore mark the letter and save it later. Keeping the text is not saved at once (vmangos, cmangos, ForeverCore). [V1][C1][F1][T1]
- Walking out of range between list and take: the take gets no answer (vmangos, cmangos, ForeverCore). The client should treat it as a lost reply.

## Not settled

1. Event order for send success. Probe: record every event and UI message from a player's own Send click until 2 seconds later, with money before and after and the attached slot.
2. Event order for a failed send (wrong name). Probe: the player sends to a name that does not exist; record events, UI error type and text.
3. Which of `MAIL_SUCCESS`, `MAIL_INBOX_UPDATE`, `CLOSE_INBOX_ITEM` follow a money take, item take and delete. Probe: record them for one of each done by the player, with `GetInboxHeaderInfo` before and after.
4. Postage with several items. Probe: record `GetSendMailPrice()` with 0, 1 and 3 items attached on each client. No send needed.
5. Delivery delay between characters. Probe: record send time and the time the recipient's `UPDATE_PENDING_MAIL` or inbox shows it, noting same account, other account and guild.
6. Listed cap. Probe: record both returns of `GetInboxNumItems()` on a full mailbox.
7. Does reading cut expiry? Probe: record `daysLeft` before and after the player opens an unread letter.
8. Money-only mail at expiry: not practical to probe; leave open.

## Sources

Read 2026-12-25.

- [V1] vmangos/core c7a3a6984ebe73ca7539ac0bc45a1931340dd95e, src/game/Handlers/MailHandler.cpp 45-905. Era.
- [V2] same commit, src/game/Mail/Mail.cpp 150-432. Era.
- [V3] same commit, src/game/ObjectMgr.cpp 6897-7044; src/game/World.cpp 612, 687. Era.
- [V4] same commit, src/game/AccountMgr.cpp 525-543; src/game/World.cpp 1062-1063; src/game/Objects/Item.cpp 933-938. Era.
- [C1] cmangos/mangos-classic 461f86372d16ef5f9863007a4893b638a73f15ff, src/game/Mails/MailHandler.cpp 40-730. Era.
- [C2] same commit, src/game/Globals/ObjectMgr.cpp 6153-6258. Era.
- [C3] same commit, src/game/Mails/Mail.cpp 226-265; src/game/Entities/Item.cpp 793-798. Era.
- [F1] Karrz1/ForeverCore 54d0dfb7a99b44263cabdc0dd9c919d19d4e10b6, src/server/game/Handlers/MailHandler.cpp 40-736. Forever.
- [F2] same commit, src/server/game/Mails/Mail.cpp 172-277. Forever.
- [F3] same commit, src/server/game/Globals/ObjectMgr.cpp, 6850-6973. Forever.
- [T1] TrinityCore/TrinityCore 9ad22a3cd49c58a18dedb8a2c0835e4918faafec, src/server/game/Handlers/MailHandler.cpp 38-63, 183-308, 355-375. Modern.
- [B1] Blizzard UI, classic_era: Blizzard_UIPanels_Game/Classic/MailFrame.lua. Era.
- [B2] Blizzard UI, forever: Blizzard_MailFrame/MailFrame.lua. Forever.
- [B3] Blizzard UI, classic_era: Blizzard_APIDocumentationGenerated/MailInfoDocumentation.lua.
- [G1] Client census strings and constants (tools/clients/era.json, forever.json). Era and Forever.
- [W1] warcraft.wiki.gg API CheckInbox. [W2] API TakeInboxItem. [W3] API DeleteInboxItem. [W4] API SendMail. [W5] Mail. [W6] API GetInboxHeaderInfo.
